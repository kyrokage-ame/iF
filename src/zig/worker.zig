const std = @import("std");
const builtin = @import("builtin");
const abi = @import("abi.zig");
const c = abi.c;

extern fn if_js_new() ?*abi.JsRuntime;
extern fn if_js_destroy(rt: ?*abi.JsRuntime) void;
extern fn if_js_eval(rt: ?*abi.JsRuntime, source: ?[*:0]const u8, out: *abi.JsValue, err: ?[*]u8, errcap: usize) c_int;
extern fn if_js_call(rt: ?*abi.JsRuntime, fn_v: ?*abi.JsValue, this_v: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, err: ?[*]u8, errcap: usize) c_int;
extern fn if_js_make_string(rt: ?*abi.JsRuntime, s: ?[*:0]const u8) abi.JsValue;
extern fn if_js_make_number(n: f64) abi.JsValue;
extern fn if_js_make_null() abi.JsValue;
extern fn if_js_make_native(rt: ?*abi.JsRuntime, name: ?[*:0]const u8, fn_ptr: abi.JsNativeFn, ud: ?*anyopaque) abi.JsValue;
extern fn if_js_define_global(rt: ?*abi.JsRuntime, name: ?[*:0]const u8, value: abi.JsValue) c_int;
extern fn if_js_set_mode(rt: ?*abi.JsRuntime, mode: c_int) void;
extern fn if_js_set_console(rt: ?*abi.JsRuntime, fn_ptr: ?*const fn ([*:0]const u8, ?*anyopaque) callconv(.c) void, ud: ?*anyopaque) void;
extern fn if_js_set_worker_stop(rt: ?*abi.JsRuntime, stop: ?*u32) void;
extern fn if_js_pump_timers_nowait(rt: ?*abi.JsRuntime) void;

extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "c" fn nanosleep(req: *const c.Timespec, rem: ?*c.Timespec) c_int;
extern "kernel32" fn CreateThread(attr: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, thread_id: ?*u32) ?*anyopaque;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
extern "kernel32" fn Sleep(ms: u32) void;

const max_workers = 64;
const max_queue = 10000;
const max_payload = 32 * 1024 * 1024;
const max_code = 16 * 1024 * 1024;

const Msg = struct { next: ?*Msg = null, payload: [*:0]u8 };
const Queue = struct {
    head: ?*Msg = null,
    tail: ?*Msg = null,
    count: usize = 0,
    lock: u32 = 0,
};
const Worker = struct {
    id: u64 = 0,
    stop: u32 = 0,
    closed: u32 = 0,
    done: u32 = 0,
    refs: u32 = 0,
    win_handle: ?*anyopaque = null,
    inbox: Queue = .{},
    outbox: Queue = .{},
    code: ?[*:0]u8 = null,
    url: ?[*:0]u8 = null,
    name: ?[*:0]u8 = null,
};

var slots: [max_workers]?*Worker = @splat(null);
var slots_lock: u32 = 0;
var next_id: u64 = 1;

fn spinLock(p: *u32) void {
    while (@cmpxchgWeak(u32, p, 0, 1, .acquire, .monotonic) != null) {
        std.atomic.spinLoopHint();
    }
}
fn spinUnlock(p: *u32) void {
    @atomicStore(u32, p, 0, .release);
}
fn flag(p: *u32) bool {
    return @atomicLoad(u32, p, .acquire) != 0;
}
fn setFlag(p: *u32) void {
    @atomicStore(u32, p, 1, .release);
}
fn sleepMs(ms: u32) void {
    if (comptime builtin.os.tag == .windows) {
        Sleep(ms);
    } else {
        const ts = c.Timespec{ .sec = 0, .nsec = @as(i64, ms) * 1000000 };
        _ = nanosleep(&ts, null);
    }
}
fn dupZ(s: [*:0]const u8) ?[*:0]u8 {
    const n = c.strlen(s);
    const raw = c.malloc(n + 1) orelse return null;
    const out: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(out, s, n + 1);
    return @ptrCast(out);
}
fn dupTagged(tag: u8, s: [*:0]const u8) ?[*:0]u8 {
    const n = c.strlen(s);
    if (n > max_payload) return null;
    const raw = c.malloc(n + 2) orelse return null;
    const out: [*]u8 = @ptrCast(raw);
    out[0] = tag;
    _ = c.memcpy(out + 1, s, n + 1);
    return @ptrCast(out);
}
fn queuePush(q: *Queue, payload: [*:0]u8) bool {
    spinLock(&q.lock);
    defer spinUnlock(&q.lock);
    if (q.count >= max_queue) return false;
    const raw = c.malloc(@sizeOf(Msg)) orelse return false;
    const msg: *Msg = @ptrCast(@alignCast(raw));
    msg.* = .{ .payload = payload };
    if (q.tail) |t| {
        t.next = msg;
    } else {
        q.head = msg;
    }
    q.tail = msg;
    q.count += 1;
    return true;
}
fn queuePop(q: *Queue) ?[*:0]u8 {
    spinLock(&q.lock);
    defer spinUnlock(&q.lock);
    const msg = q.head orelse return null;
    q.head = msg.next;
    if (q.head == null) q.tail = null;
    q.count -= 1;
    const payload = msg.payload;
    c.free(msg);
    return payload;
}
fn queueDrain(q: *Queue) void {
    while (queuePop(q)) |p| c.free(p);
}
fn workerRetain(w: *Worker) void {
    _ = @atomicRmw(u32, &w.refs, .Add, 1, .acq_rel);
}
fn workerRelease(w: *Worker) void {
    if (@atomicRmw(u32, &w.refs, .Sub, 1, .acq_rel) != 1) return;
    queueDrain(&w.inbox);
    queueDrain(&w.outbox);
    if (w.code) |p| c.free(p);
    if (w.url) |p| c.free(p);
    if (w.name) |p| c.free(p);
    if (comptime builtin.os.tag == .windows) {
        if (w.win_handle) |h| _ = CloseHandle(h);
    }
    c.free(w);
}
fn lookup(id: u64) ?*Worker {
    spinLock(&slots_lock);
    defer spinUnlock(&slots_lock);
    for (slots) |slot| {
        if (slot) |w| {
            if (w.id == id) {
                workerRetain(w);
                return w;
            }
        }
    }
    return null;
}
fn sweep() void {
    var dead: [max_workers]?*Worker = @splat(null);
    var n: usize = 0;
    spinLock(&slots_lock);
    for (&slots) |*slot| {
        if (slot.*) |w| {
            if (flag(&w.done) and (flag(&w.stop) or flag(&w.closed))) {
                dead[n] = w;
                n += 1;
                slot.* = null;
            }
        }
    }
    spinUnlock(&slots_lock);
    for (dead[0..n]) |w| workerRelease(w.?);
}
fn queueError(w: *Worker, text: [*:0]const u8) void {
    if (flag(&w.stop)) return;
    const payload = dupTagged('e', text) orelse return;
    if (!queuePush(&w.outbox, payload)) c.free(payload);
}
fn workerConsole(line: [*:0]const u8, ud: ?*anyopaque) callconv(.c) void {
    const w: *Worker = @ptrCast(@alignCast(ud orelse return));
    const err_stream = if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios)
        @extern(*?*anyopaque, .{ .name = "__stderrp" }).*
    else
        @extern(*?*anyopaque, .{ .name = "stderr" }).*;
    _ = c.fprintf(err_stream, "[worker %llu] %s\n", w.id, line);
}
fn nativePostToPage(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = rt;
    _ = this_val;
    const w: *Worker = @ptrCast(@alignCast(ud orelse return 0));
    if (out) |o| o.* = if_js_make_null();
    if (argc < 1 or flag(&w.stop) or flag(&w.closed)) return 0;
    const argv = args orelse return 0;
    if (argv[0].type != 4) return 0;
    const payload = dupTagged('m', argv[0].string orelse "") orelse return 0;
    if (!queuePush(&w.outbox, payload)) c.free(payload);
    return 0;
}
fn nativeClose(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = rt;
    _ = this_val;
    _ = args;
    _ = argc;
    const w: *Worker = @ptrCast(@alignCast(ud orelse return 0));
    if (out) |o| o.* = if_js_make_null();
    if (!flag(&w.closed)) {
        setFlag(&w.closed);
        const payload = dupTagged('x', "") orelse return 0;
        if (!queuePush(&w.outbox, payload)) c.free(payload);
    }
    return 0;
}

const bootstrap =
    \\(function(){
    \\var listeners={};
    \\function b64(bytes){var s="";for(var i=0;i<bytes.length;i+=32768)s+=String.fromCharCode.apply(null,bytes.subarray(i,i+32768));return btoa(s);}
    \\function unb64(s){var bin=atob(s);var out=new Uint8Array(bin.length);for(var i=0;i<bin.length;i++)out[i]=bin.charCodeAt(i);return out;}
    \\function detach(buf,tr){if(!tr)return;for(var i=0;i<tr.length;i++)if(tr[i]===buf){try{Object.defineProperty(buf,"byteLength",{value:0,configurable:true});}catch(e){}try{buf.__ifDetached=true;}catch(e){}}}
    \\function mark(v,seen){
    \\ if(v instanceof ArrayBuffer)return{__ifWorkerBuf:b64(new Uint8Array(v))};
    \\ if(ArrayBuffer.isView(v))return{__ifWorkerView:(v.constructor&&v.constructor.name)||"Uint8Array",__ifWorkerBuf:b64(new Uint8Array(v.buffer,v.byteOffset,v.byteLength))};
    \\ if(!v||typeof v!=="object"||seen.indexOf(v)>=0)return v;
    \\ seen.push(v);
    \\ if(Array.isArray(v)){var a=[];for(var i=0;i<v.length;i++)a.push(mark(v[i],seen));return a;}
    \\ var proto=null;try{proto=Object.getPrototypeOf(v);}catch(e){}
    \\ if(proto!==null&&proto!==Object.prototype)return v;
    \\ var o={};for(var k in v){try{o[k]=mark(v[k],seen);}catch(e){}}
    \\ return o;}
    \\function unmark(v){
    \\ if(!v||typeof v!=="object")return v;
    \\ if(typeof v.__ifWorkerBuf==="string"){
    \\  var bytes=unb64(v.__ifWorkerBuf);
    \\  if(typeof v.__ifWorkerView==="string"){
    \\   if(v.__ifWorkerView==="DataView")return new DataView(bytes.buffer);
    \\   var ctor=globalThis[v.__ifWorkerView];
    \\   return typeof ctor==="function"?new ctor(bytes.buffer):bytes;}
    \\  return bytes.buffer;}
    \\ if(Array.isArray(v)){for(var i=0;i<v.length;i++)v[i]=unmark(v[i]);return v;}
    \\ for(var k in v){try{v[k]=unmark(v[k]);}catch(e){}}
    \\ return v;}
    \\function enc(v,tr){
    \\ if(v instanceof ArrayBuffer){var b=b64(new Uint8Array(v));detach(v,tr);return JSON.stringify({k:"b",v:b});}
    \\ if(ArrayBuffer.isView(v)){var nm=(v.constructor&&v.constructor.name)||"Uint8Array";var b2=b64(new Uint8Array(v.buffer,v.byteOffset,v.byteLength));detach(v.buffer,tr);return JSON.stringify({k:"t",n:nm,v:b2});}
    \\ if(typeof v==="string")return JSON.stringify({k:"s",v:v});
    \\ if(typeof v==="number")return JSON.stringify({k:"n",v:(v!==v?"NaN":v===Infinity?"Infinity":v===-Infinity?"-Infinity":(v===0&&1/v<0)?"-0":String(v))});
    \\ if(v===undefined)return '{"k":"u"}';
    \\ var j=JSON.stringify(mark(v,[]));if(j===undefined)throw new Error("DataCloneError: value could not be cloned.");
    \\ if(tr)for(var ti=0;ti<tr.length;ti++)if(tr[ti] instanceof ArrayBuffer)detach(tr[ti],tr);
    \\ return JSON.stringify({k:"j",v:j});}
    \\function dec(s){var o=JSON.parse(s);
    \\ if(o.k==="s")return o.v;
    \\ if(o.k==="n")return Number(o.v);
    \\ if(o.k==="b")return unb64(o.v).buffer;
    \\ if(o.k==="t"){var bytes=unb64(o.v);if(o.n==="DataView")return new DataView(bytes.buffer);var ctor=globalThis[o.n];return typeof ctor==="function"?new ctor(bytes.buffer):bytes;}
    \\ if(o.k==="u")return undefined;
    \\ return unmark(JSON.parse(o.v));}
    \\function def(k,v){try{Object.defineProperty(globalThis,k,{value:v,writable:true,configurable:true});}catch(e){try{globalThis[k]=v;}catch(e2){}}}
    \\var dead=["window","document","localStorage","sessionStorage","history","screen","parent","top","frames","opener","alert","Worker","SharedWorker","ServiceWorker"];
    \\for(var i=0;i<dead.length;i++)def(dead[i],undefined);
    \\def("name",typeof __if_worker_name==="string"?__if_worker_name:"");
    \\var href=typeof __if_worker_url==="string"?__if_worker_url:"";
    \\var origin="null";try{origin=new URL(href).origin;}catch(e){}
    \\def("location",{href:href,origin:origin});
    \\def("onmessage",null);def("onmessageerror",null);def("onerror",null);
    \\def("WorkerGlobalScope",function(){});
    \\def("DedicatedWorkerGlobalScope",function(){});
    \\def("postMessage",function(data,options){
    \\ var tr=Array.isArray(options)?options:(options&&options.transfer?Array.prototype.slice.call(options.transfer):null);
    \\ __if_worker_post_to_page(enc(data,tr));});
    \\def("close",function(){__if_worker_close();});
    \\def("__if_worker_drain",function(){try{if(typeof __ifDrainTimers==="function")__ifDrainTimers();}catch(e){}});
    \\def("addEventListener",function(type,cb){if(typeof cb!=="function")return;var k=String(type);(listeners[k]=listeners[k]||[]).push(cb);});
    \\def("removeEventListener",function(type,cb){var ls=listeners[String(type)]||[];var i=ls.indexOf(cb);if(i>=0)ls.splice(i,1);});
    \\def("dispatchEvent",function(ev){var ls=(listeners[ev&&ev.type]||[]).slice();for(var i=0;i<ls.length;i++)ls[i].call(globalThis,ev);return true;});
    \\def("importScripts",function(){
    \\ for(var i=0;i<arguments.length;i++){var u=String(arguments[i]);var src=null;
    \\  if(u.indexOf("data:")===0){var comma=u.indexOf(",");var meta=u.slice(0,comma);var data=u.slice(comma+1);
    \\   src=/;base64$/i.test(meta)?atob(data):decodeURIComponent(data);}
    \\  if(src===null)throw new Error("NetworkError: importScripts: failed to load "+u);
    \\  (0,eval)(src);}});
    \\return function(payload){
    \\ var ev={type:"message",data:dec(payload),origin:origin,ports:[],target:globalThis,currentTarget:globalThis,
    \\  preventDefault:function(){},stopPropagation:function(){},stopImmediatePropagation:function(){}};
    \\ if(typeof globalThis.onmessage==="function")globalThis.onmessage(ev);
    \\ var ls=(listeners.message||[]).slice();
    \\ for(var i=0;i<ls.length;i++)ls[i].call(globalThis,ev);};
    \\})()
;

fn workerMain(w: *Worker) void {
    defer {
        setFlag(&w.done);
        workerRelease(w);
    }
    const rt = if_js_new() orelse {
        queueError(w, "Worker: failed to create runtime.");
        return;
    };
    defer if_js_destroy(rt);
    if_js_set_mode(rt, 2);
    if_js_set_worker_stop(rt, &w.stop);
    if_js_set_console(rt, workerConsole, w);
    _ = if_js_define_global(rt, "__if_worker_post_to_page", if_js_make_native(rt, "__if_worker_post_to_page", nativePostToPage, w));
    _ = if_js_define_global(rt, "__if_worker_close", if_js_make_native(rt, "__if_worker_close", nativeClose, w));
    _ = if_js_define_global(rt, "__if_worker_url", if_js_make_string(rt, w.url orelse ""));
    _ = if_js_define_global(rt, "__if_worker_name", if_js_make_string(rt, w.name orelse ""));
    var deliver: abi.JsValue = if_js_make_null();
    var err: [512]u8 = @splat(0);
    if (if_js_eval(rt, bootstrap, &deliver, &err, err.len) != 0) {
        queueError(w, if (err[0] != 0) @ptrCast(&err) else "Worker: bootstrap failed.");
        return;
    }
    var drain: abi.JsValue = if_js_make_null();
    {
        var derr: [128]u8 = @splat(0);
        _ = if_js_eval(rt, "__if_worker_drain", &drain, &derr, derr.len);
    }
    if (w.code) |code| {
        var out: abi.JsValue = if_js_make_null();
        err[0] = 0;
        if (if_js_eval(rt, code, &out, &err, err.len) != 0) {
            queueError(w, if (err[0] != 0) @ptrCast(&err) else "Worker: script error.");
        }
        c.free(code);
        w.code = null;
    }
    while (!flag(&w.stop) and !flag(&w.closed)) {
        var did_work = false;
        while (queuePop(&w.inbox)) |payload| {
            did_work = true;
            if (flag(&w.stop) or flag(&w.closed)) {
                c.free(payload);
                break;
            }
            var arg = if_js_make_string(rt, payload);
            var out: abi.JsValue = if_js_make_null();
            err[0] = 0;
            const rc = if_js_call(rt, &deliver, null, @ptrCast(&arg), 1, &out, &err, err.len);
            c.free(payload);
            if (rc != 0) queueError(w, if (err[0] != 0) @ptrCast(&err) else "Worker: message handler error.");
        }
        if (flag(&w.stop) or flag(&w.closed)) break;
        if_js_pump_timers_nowait(rt);
        {
            var dout: abi.JsValue = if_js_make_null();
            err[0] = 0;
            _ = if_js_call(rt, &drain, null, null, 0, &dout, &err, err.len);
        }
        if_js_pump_timers_nowait(rt);
        if (!did_work) sleepMs(4);
    }
}
fn workerThreadPosix(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const w: *Worker = @ptrCast(@alignCast(arg orelse return null));
    workerMain(w);
    return null;
}
fn workerThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    const w: *Worker = @ptrCast(@alignCast(arg orelse return 0));
    workerMain(w);
    return 0;
}
fn argString(args: ?[*]abi.JsValue, argc: usize, i: usize) ?[*:0]const u8 {
    if (i >= argc) return null;
    const argv = args orelse return null;
    if (argv[i].type != 4) return null;
    return argv[i].string;
}
fn argId(args: ?[*]abi.JsValue, argc: usize) ?u64 {
    if (argc < 1) return null;
    const argv = args orelse return null;
    if (argv[0].type != 3 or argv[0].number < 1) return null;
    return @intFromFloat(argv[0].number);
}

export fn if_worker_native_spawn(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = rt;
    _ = this_val;
    _ = ud;
    const o = out orelse return 0;
    o.* = if_js_make_number(-1);
    const code = argString(args, argc, 0) orelse return 0;
    if (c.strlen(code) > max_code) return 0;
    sweep();
    const raw = c.calloc(1, @sizeOf(Worker)) orelse return 0;
    const w: *Worker = @ptrCast(@alignCast(raw));
    w.* = .{ .refs = 2 };
    w.code = dupZ(code);
    w.url = dupZ(argString(args, argc, 1) orelse "");
    w.name = dupZ(argString(args, argc, 2) orelse "");
    if (w.code == null or w.url == null or w.name == null) {
        w.refs = 1;
        workerRelease(w);
        return 0;
    }
    spinLock(&slots_lock);
    var placed = false;
    for (&slots) |*slot| {
        if (slot.* == null) {
            w.id = next_id;
            next_id += 1;
            slot.* = w;
            placed = true;
            break;
        }
    }
    spinUnlock(&slots_lock);
    if (!placed) {
        w.refs = 1;
        workerRelease(w);
        return 0;
    }
    var started = false;
    if (comptime builtin.os.tag == .windows) {
        w.win_handle = CreateThread(null, 0, workerThreadWin, w, 0, null);
        started = w.win_handle != null;
    } else {
        var thread: usize = 0;
        if (pthread_create(&thread, null, workerThreadPosix, w) == 0) {
            _ = pthread_detach(thread);
            started = true;
        }
    }
    if (!started) {
        setFlag(&w.stop);
        setFlag(&w.done);
        sweep();
        workerRelease(w);
        return 0;
    }
    o.* = if_js_make_number(@floatFromInt(w.id));
    return 0;
}
export fn if_worker_native_post(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = rt;
    _ = this_val;
    _ = ud;
    if (out) |o| o.* = if_js_make_number(-1);
    const id = argId(args, argc) orelse return 0;
    const payload_text = argString(args, argc, 1) orelse return 0;
    if (c.strlen(payload_text) > max_payload) return 0;
    const w = lookup(id) orelse return 0;
    defer workerRelease(w);
    if (flag(&w.stop) or flag(&w.closed) or flag(&w.done)) return 0;
    const payload = dupZ(payload_text) orelse return 0;
    if (!queuePush(&w.inbox, payload)) {
        c.free(payload);
        return 0;
    }
    if (out) |o| o.* = if_js_make_number(0);
    return 0;
}
export fn if_worker_native_poll(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = ud;
    const o = out orelse return 0;
    o.* = if_js_make_null();
    const id = argId(args, argc) orelse return 0;
    const w = lookup(id) orelse return 0;
    defer workerRelease(w);
    if (queuePop(&w.outbox)) |payload| {
        o.* = if_js_make_string(rt, payload);
        c.free(payload);
    }
    sweep();
    return 0;
}
export fn if_worker_native_terminate(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = rt;
    _ = this_val;
    _ = ud;
    if (out) |o| o.* = if_js_make_null();
    const id = argId(args, argc) orelse return 0;
    if (lookup(id)) |w| {
        setFlag(&w.stop);
        queueDrain(&w.inbox);
        workerRelease(w);
    }
    sweep();
    return 0;
}
