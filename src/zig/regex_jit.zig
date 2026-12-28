const builtin = @import("builtin");
const is_windows_x64 = builtin.os.tag == .windows and builtin.cpu.arch == .x86_64;
const is_windows_arm64 = builtin.os.tag == .windows and builtin.cpu.arch == .aarch64;
const abi = @import("abi.zig");
const c = abi.c;

extern "c" fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern "c" fn mmap(addr: ?*anyopaque, len: usize, prot: c_int, flags: c_int, fd: c_int, off: i64) ?*anyopaque;
extern "c" fn mprotect(addr: ?*anyopaque, len: usize, prot: c_int) c_int;
extern "c" fn munmap(addr: ?*anyopaque, len: usize) c_int;
extern "kernel32" fn VirtualAlloc(addr: ?*anyopaque, size: usize, alloc_type: u32, protect: u32) ?*anyopaque;
extern "kernel32" fn VirtualProtect(addr: ?*anyopaque, size: usize, new_protect: u32, old_protect: *u32) c_int;
extern "kernel32" fn VirtualFree(addr: ?*anyopaque, size: usize, free_type: u32) c_int;
extern "kernel32" fn GetCurrentProcess() ?*anyopaque;
extern "kernel32" fn FlushInstructionCache(process: ?*anyopaque, addr: ?*const anyopaque, size: usize) c_int;
extern "kernel32" fn RtlAddFunctionTable(table: ?*anyopaque, count: u32, base: usize) c_int;
extern "kernel32" fn RtlDeleteFunctionTable(table: ?*anyopaque) c_int;
const pthread_jit_write_protect_np_fn = @extern(?*const fn (c_int) callconv(.c) void, .{ .name = "pthread_jit_write_protect_np", .linkage = .weak });
fn jitWriteProtectAvailable() bool {
    if (comptime is_darwin) {
        const f = pthread_jit_write_protect_np_fn orelse return false;
        return @intFromPtr(f) != 0;
    }
    return false;
}
fn jitWriteProtect(enabled: c_int) void {
    if (comptime is_darwin) {
        if (pthread_jit_write_protect_np_fn) |f| {
            if (@intFromPtr(f) != 0) f(enabled);
        }
    }
}
extern "c" fn sys_icache_invalidate(start: ?*anyopaque, len: usize) void;
const is_darwin = builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos;
fn flushIcache(mem: ?*anyopaque, len: usize) void {
    if (comptime builtin.os.tag == .windows) {
        _ = FlushInstructionCache(GetCurrentProcess(), mem, len);
    } else if (comptime is_darwin) {
        sys_icache_invalidate(mem, len);
    } else if (builtin.cpu.arch == .aarch64) {
        const base = @intFromPtr(mem);
        const ctr = asm volatile ("mrs %[r], ctr_el0"
            : [r] "=r" (-> u64),
        );
        const dline: usize = @as(usize, 4) << @intCast((ctr >> 16) & 0xf);
        const iline: usize = @as(usize, 4) << @intCast(ctr & 0xf);
        var addr = base & ~(dline - 1);
        while (addr < base + len) : (addr += dline) {
            asm volatile ("dc cvau, %[a]"
                :
                : [a] "r" (addr),
                : .{ .memory = true });
        }
        asm volatile ("dsb ish" ::: .{ .memory = true });
        addr = base & ~(iline - 1);
        while (addr < base + len) : (addr += iline) {
            asm volatile ("ic ivau, %[a]"
                :
                : [a] "r" (addr),
                : .{ .memory = true });
        }
        asm volatile ("dsb ish" ::: .{ .memory = true });
        asm volatile ("isb" ::: .{ .memory = true });
    }
}
extern "c" fn sysconf(name: c_int) c_long;
fn execPageSize() usize {
    if (builtin.os.tag == .windows) return 4096;
    const sc: c_int = switch (builtin.os.tag) {
        .linux => 30,
        .macos, .ios, .tvos, .watchos, .visionos => 29,
        .freebsd => 47,
        .netbsd, .openbsd => 28,
        else => return 4096,
    };
    const v = sysconf(sc);
    if (v < 4096 or v > 1048576) return 4096;
    const page: usize = @intCast(v);
    if ((page & (page - 1)) != 0) return 4096;
    return page;
}
fn allocExecRaw(code: [*]const u8, len: usize, out_size: *usize) ?*anyopaque {
    out_size.* = 0;
    if (len == 0 or len > 0x3fffffffffffffff) return null;
    const page: usize = execPageSize();
    const size = ((len + page - 1) / page) * page;
    if (comptime builtin.os.tag == .windows) {
        const mem = VirtualAlloc(null, size, 0x3000, 0x04) orelse return null;
        _ = c.memcpy(mem, code, len);
        var old_protect: u32 = 0;
        if (VirtualProtect(mem, size, 0x20, &old_protect) == 0) {
            _ = VirtualFree(mem, 0, 0x8000);
            return null;
        }
        flushIcache(mem, len);
        out_size.* = size;
        return mem;
    }
    if (is_darwin and jitWriteProtectAvailable()) {
        const m = mmap(null, size, 1 | 2 | 4, 0x0002 | 0x1000 | 0x0800, -1, 0);
        if (m != null and @intFromPtr(m.?) != @as(usize, @bitCast(@as(isize, -1)))) {
            jitWriteProtect(0);
            _ = c.memcpy(m, code, len);
            jitWriteProtect(1);
            flushIcache(m, len);
            out_size.* = size;
            return m;
        }
    }
    const anon: c_int = if (builtin.os.tag == .linux) 0x20 else 0x1000;
    const mem = mmap(null, size, 1 | 2, 0x0002 | anon, -1, 0);
    if (mem == null or @intFromPtr(mem.?) == @as(usize, @bitCast(@as(isize, -1)))) return null;
    _ = c.memcpy(mem, code, len);
    if (mprotect(mem, size, 1 | 4) != 0) {
        _ = munmap(mem, size);
        return null;
    }
    flushIcache(mem, len);
    out_size.* = size;
    return mem;
}
fn freeExecRaw(mem: ?*anyopaque, size: usize) void {
    if (mem == null) return;
    if (comptime builtin.os.tag == .windows) {
        _ = VirtualFree(mem, 0, 0x8000);
    } else {
        _ = munmap(mem, size);
    }
}

const AST_EMPTY: c_int = 0;
const AST_CLASS: c_int = 1;
const AST_CONCAT: c_int = 2;
const AST_ALT: c_int = 3;
const AST_STAR: c_int = 4;
const AST_PLUS: c_int = 5;
const AST_QUEST: c_int = 6;
const AST_REPEAT: c_int = 7;
const AST_GROUP: c_int = 8;
const AST_ASSERT_START: c_int = 9;
const AST_ASSERT_END: c_int = 10;
const AST_BACKREF: c_int = 11;
const AST_LOOKAHEAD: c_int = 12;
const AST_LOOKBEHIND: c_int = 13;
const AST_ATOMIC: c_int = 14;
const AST_ASSERT_WORD: c_int = 15;
const AST_ASSERT_NONWORD: c_int = 16;
const FLAG_I: u32 = 1;
const FLAG_S: u32 = 2;
const FLAG_M: u32 = 4;
const FLAG_X: u32 = 8;

const NFA_CHAR: c_int = 0;
const NFA_SPLIT: c_int = 1;
const NFA_JMP: c_int = 2;
const NFA_SAVE: c_int = 3;
const NFA_ASSERT_START: c_int = 4;
const NFA_ASSERT_END: c_int = 5;
const NFA_MATCH: c_int = 6;
const NFA_PROGRESS: c_int = 7;
const NFA_BACKREF: c_int = 8;
const NFA_LOOK: c_int = 9;
const NFA_ATOMIC: c_int = 10;
const NFA_ASSERT_WORD: c_int = 11;
const NFA_ASSERT_NONWORD: c_int = 12;
const NFA_ASSERT_LINE_START: c_int = 13;
const NFA_ASSERT_LINE_END: c_int = 14;

const Ast = struct {
    kind: c_int = 0,
    a: i32 = -1,
    b: i32 = -1,
    cls: i32 = -1,
    group: i32 = -1,
    min: i32 = 0,
    max: i32 = -1,
    lazy: bool = false,
    name: ?[*:0]u8 = null,
    flags: u32 = 0,
};

const NfaInstr = struct {
    op: c_int = 0,
    cls: i32 = -1,
    x: i32 = -1,
    y: i32 = -1,
    slot: i32 = -1,
    loop_id: i32 = -1,
    aux: i32 = 0,
};

const RegexImpl = struct {
    pattern: ?[*:0]u8 = null,
    ast: ?[*]Ast = null,
    nast: usize = 0,
    capast: usize = 0,
    classes: ?[*][4]u64 = null,
    nclasses: usize = 0,
    capclasses: usize = 0,
    nfa: ?[*]NfaInstr = null,
    nnfa: usize = 0,
    capnfa: usize = 0,
    ngroups: usize = 0,
    group_names: ?[*]?[*:0]u8 = null,
    group_names_cap: usize = 0,
    has_complex: bool = false,
    nloops: usize = 0,
    root: i32 = -1,
    jit_mem: ?*anyopaque = null,
    jit_mem_size: usize = 0,
    win_table: ?*anyopaque = null,
    jit_arch: c_int = 0,
    err: c_int = abi.OK,
    lock: u32 = 0,
    refs: usize = 0,
    dead: bool = false,
    next: ?*RegexImpl = null,
    first_set: [4]u64 = .{ 0, 0, 0, 0 },
    first_valid: bool = false,
    bg_state: u32 = 0,
    bg_rc: c_int = abi.OK,
    compile_depth: usize = 0,
    lit_class: [512]i32 = @splat(-1),
    esc_class: [6]i32 = @splat(-1),
    dot_class: [2]i32 = @splat(-1),
    id: u64 = 0,
};
var regex_next_id: u64 = 1;
var regex_next_id_lock: u32 = 0;
var regex_id_wrapped: bool = false;
fn regexIdInUse(id: u64) bool {
    regexRegistryLock();
    defer regexRegistryUnlock();
    var i: usize = 0;
    while (i < regex_registry_reg.cap) : (i += 1) {
        var cur = if (regex_registry_reg.dyn) |d| d[i] else regex_registry_reg.static[i];
        while (cur) |node| : (cur = node.next) {
            if (node.id == id) return true;
        }
    }
    return false;
}
fn regexNewId() u64 {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &regex_next_id_lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
        }
    }
    var id = regex_next_id;
    if (regex_id_wrapped) {
        while (regexIdInUse(id)) {
            id = if (id == 0xffffffffffffffff) 1 else id + 1;
        }
    }
    if (id == 0xffffffffffffffff) regex_id_wrapped = true;
    regex_next_id = if (id == 0xffffffffffffffff) 1 else id + 1;
    @atomicStore(u32, &regex_next_id_lock, 0, .release);
    return id;
}
fn regHashAddr(addr: usize) u64 {
    var h: u64 = @as(u64, @intCast(addr >> 4)) +% 0x9e3779b97f4a7c15;
    h = (h ^ (h >> 30)) *% 0xbf58476d1ce4e5b9;
    h = (h ^ (h >> 27)) *% 0x94d049bb133111eb;
    return h ^ (h >> 31);
}
fn RegTable(comptime T: type, comptime key_field: ?[]const u8) type {
    return struct {
        static: [4096]?*T = @splat(null),
        dyn: ?[*]?*T = null,
        cap: usize = 4096,
        count: usize = 0,
        grow_retry_at: usize = 0,
        shrink_retry_at: usize = 0,
        fn slot(self: *@This(), ptr: anytype) *?*T {
            const shift: u6 = @intCast(@clz(@as(u64, @intCast(self.cap))) + 1);
            const idx: usize = @intCast(regHashAddr(@intFromPtr(ptr)) >> shift);
            if (self.dyn) |d| return &d[idx];
            return &self.static[idx];
        }
        fn keyOf(node: *T) usize {
            if (comptime key_field) |f| return @intFromPtr(@field(node, f));
            return @intFromPtr(node);
        }
        fn resize(self: *@This(), new_cap: usize) bool {
            if (new_cap == self.cap) return true;
            var new_table: [*]?*T = undefined;
            if (new_cap == 4096) {
                @memset(self.static[0..], null);
                new_table = &self.static;
            } else {
                const raw = c.calloc(new_cap, @sizeOf(?*T)) orelse return false;
                new_table = @ptrCast(@alignCast(raw));
            }
            const old_table: [*]?*T = if (self.dyn) |d| d else &self.static;
            const shift: u6 = @intCast(@clz(@as(u64, @intCast(new_cap))) + 1);
            var i: usize = 0;
            while (i < self.cap) : (i += 1) {
                var cur = old_table[i];
                while (cur) |node| {
                    const nxt = node.next;
                    const idx: usize = @intCast(regHashAddr(keyOf(node)) >> shift);
                    node.next = new_table[idx];
                    new_table[idx] = node;
                    cur = nxt;
                }
            }
            if (self.dyn) |d| c.free(@ptrCast(d));
            self.dyn = if (new_cap == 4096) null else new_table;
            self.cap = new_cap;
            return true;
        }
        fn noteInsert(self: *@This()) void {
            self.count += 1;
            if (self.count <= self.cap * 2 or self.cap >= 1048576 or self.count < self.grow_retry_at) return;
            if (!self.resize(self.cap * 2)) self.grow_retry_at = self.count + 4096;
        }
        fn noteRemove(self: *@This()) void {
            if (self.count > 0) self.count -= 1;
            if (self.dyn == null or self.cap <= 4096) return;
            if (self.count >= self.cap / 8) return;
            if (self.shrink_retry_at != 0 and self.count > self.shrink_retry_at) return;
            var target: usize = @max(@as(usize, 4096), self.cap / 4);
            while (target > 4096 and self.count < target / 8) target /= 2;
            if (!self.resize(target)) {
                self.shrink_retry_at = self.count / 2;
            } else {
                self.shrink_retry_at = 0;
            }
        }
    };
}
var regex_registry_reg: RegTable(RegexImpl, null) = .{};
var regex_registry_lock: u32 = 0;
fn regexRegistryLock() void {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &regex_registry_lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
        }
    }
}
fn regexRegistryUnlock() void {
    @atomicStore(u32, &regex_registry_lock, 0, .release);
}
fn regexAcquire(re_in: ?*const anyopaque) ?*RegexImpl {
    return regexAcquireMode(re_in, false);
}
fn regexAcquireMode(re_in: ?*const anyopaque, allow_dead: bool) ?*RegexImpl {
    const ptr = re_in orelse return null;
    regexRegistryLock();
    defer regexRegistryUnlock();
    var prev: ?*RegexImpl = null;
    var cur = regex_registry_reg.slot(ptr).*;
    while (cur) |re| : (cur = re.next) {
        if (@as(*const anyopaque, @ptrCast(re)) == ptr) {
            if (re.dead and !allow_dead) return null;
            if (prev) |pr| {
                pr.next = re.next;
                re.next = regex_registry_reg.slot(ptr).*;
                regex_registry_reg.slot(ptr).* = re;
            }
            re.refs +|= 1;
            return re;
        }
        prev = re;
    }
    return null;
}
fn regexRetain(re: *RegexImpl) bool {
    regexRegistryLock();
    defer regexRegistryUnlock();
    if (re.dead) return false;
    re.refs +|= 1;
    return true;
}
fn regexRelease(re: *RegexImpl) bool {
    var should_free = false;
    regexRegistryLock();
    if (re.refs > 0 and re.refs != ~@as(usize, 0)) re.refs -= 1;
    if (re.dead and re.refs == 0) {
        var prev: ?*RegexImpl = null;
        var cur = regex_registry_reg.slot(re).*;
        while (cur) |node| : (cur = node.next) {
            if (node == re) {
                if (prev) |pr| pr.next = node.next else regex_registry_reg.slot(node).* = node.next;
                should_free = true;
                regex_registry_reg.noteRemove();
                break;
            }
            prev = node;
        }
    }
    regexRegistryUnlock();
    if (should_free) freeRegex(re);
    return should_free;
}

fn regexLock(re: *RegexImpl) void {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &re.lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
        }
    }
}
fn regexUnlock(re: *RegexImpl) void {
    @atomicStore(u32, &re.lock, 0, .release);
}
extern "kernel32" fn Sleep(ms: u32) void;
extern "c" fn sched_yield() c_int;

const Parser = struct {
    re: *RegexImpl,
    pat: [*]const u8,
    len: usize,
    pos: usize = 0,
    err: c_int = abi.OK,
    flags: u32 = 0,
    depth: usize = 0,
};

fn newAst(p: *Parser, kind: c_int) i32 {
    const re = p.re;
    if (re.nast >= 8192) {
        p.err = abi.ERR_INVALID;
        return -1;
    }
    if (re.nast == re.capast) {
        const ncap: usize = if (re.capast != 0) re.capast * 2 else 64;
        const raw = c.realloc(re.ast, ncap * @sizeOf(Ast)) orelse {
            p.err = abi.ERR_OOM;
            return -1;
        };
        re.ast = @ptrCast(@alignCast(raw));
        re.capast = ncap;
    }
    const id: i32 = @intCast(re.nast);
    re.ast.?[re.nast] = .{ .kind = kind };
    re.nast += 1;
    return id;
}

fn newClass(re: *RegexImpl) i32 {
    if (re.nclasses >= 8192) return -1;
    if (re.nclasses == re.capclasses) {
        const ncap: usize = if (re.capclasses != 0) re.capclasses * 2 else 16;
        const raw = c.realloc(re.classes, ncap * @sizeOf([4]u64)) orelse return -1;
        re.classes = @ptrCast(@alignCast(raw));
        re.capclasses = ncap;
    }
    const id: i32 = @intCast(re.nclasses);
    re.classes.?[re.nclasses] = .{ 0, 0, 0, 0 };
    re.nclasses += 1;
    return id;
}

fn classSet(re: *RegexImpl, cls: i32, byte: u8) void {
    re.classes.?[@intCast(cls)][byte >> 6] |= @as(u64, 1) << @intCast(byte & 63);
}

fn classRange(re: *RegexImpl, cls: i32, lo: u8, hi: u8) void {
    var b: u32 = lo;
    while (b <= hi) : (b += 1) classSet(re, cls, @intCast(b));
}

fn classMerge(re: *RegexImpl, dst: i32, src: i32) void {
    var i: usize = 0;
    while (i < 4) : (i += 1) re.classes.?[@intCast(dst)][i] |= re.classes.?[@intCast(src)][i];
}

fn classNegate(re: *RegexImpl, cls: i32) void {
    var i: usize = 0;
    while (i < 4) : (i += 1) re.classes.?[@intCast(cls)][i] = ~re.classes.?[@intCast(cls)][i];
}

fn makeClassAst(p: *Parser, cls: i32) i32 {
    const id = newAst(p, AST_CLASS);
    if (id >= 0) p.re.ast.?[@intCast(id)].cls = cls;
    return id;
}

fn classFoldCase(re: *RegexImpl, cls: i32) void {
    var b: u32 = 0;
    while (b < 256) : (b += 1) {
        const word = re.classes.?[@intCast(cls)][b >> 6];
        if ((word >> @intCast(b & 63)) & 1 == 0) continue;
        if (b >= 'a' and b <= 'z') classSet(re, cls, @intCast(b - 32));
        if (b >= 'A' and b <= 'Z') classSet(re, cls, @intCast(b + 32));
    }
}
fn makeLiteralAst(p: *Parser, byte: u8, fold: bool) i32 {
    const idx: usize = @as(usize, byte) + if (fold) @as(usize, 256) else 0;
    var cls = p.re.lit_class[idx];
    if (cls < 0) {
        cls = newClass(p.re);
        if (cls < 0) {
            p.err = abi.ERR_OOM;
            return -1;
        }
        classSet(p.re, cls, byte);
        if (fold) classFoldCase(p.re, cls);
        p.re.lit_class[idx] = cls;
    }
    return makeClassAst(p, cls);
}
fn dupName(p: *Parser, start: usize, end: usize) ?[*:0]u8 {
    const n = end - start;
    const raw = c.malloc(n + 1) orelse {
        p.err = abi.ERR_OOM;
        return null;
    };
    const buf: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(buf, p.pat + start, n);
    buf[n] = 0;
    return @ptrCast(buf);
}
fn setGroupName(p: *Parser, group: i32, name: [*:0]u8) bool {
    const re = p.re;
    const need: usize = @intCast(group + 1);
    if (need > re.group_names_cap) {
        const raw = c.realloc(@ptrCast(re.group_names), need * @sizeOf(?[*:0]u8)) orelse {
            p.err = abi.ERR_OOM;
            c.free(name);
            return false;
        };
        re.group_names = @ptrCast(@alignCast(raw));
        var i: usize = re.group_names_cap;
        while (i < need) : (i += 1) re.group_names.?[i] = null;
        re.group_names_cap = need;
    }
    var i: usize = 0;
    i = 1;
    while (i < need) : (i += 1) {
        if (re.group_names.?[i] != null and c.strcmp(re.group_names.?[i].?, name) == 0) {
            p.err = abi.ERR_PARSE;
            c.free(name);
            return false;
        }
    }
    re.group_names.?[@intCast(group)] = name;
    return true;
}
fn findGroup(re: *RegexImpl, name: [*:0]const u8) i32 {
    if (re.group_names == null) return -1;
    var i: usize = 1;
    while (i <= re.ngroups and i < re.group_names_cap) : (i += 1) {
        if (re.group_names.?[i] != null and c.strcmp(re.group_names.?[i].?, name) == 0) return @intCast(i);
    }
    return -1;
}
fn escapeClass(p: *Parser, ch: u8) i32 {
    const cache_idx: ?usize = switch (ch) {
        'd' => 0,
        'D' => 1,
        'w' => 2,
        'W' => 3,
        's' => 4,
        'S' => 5,
        else => null,
    };
    if (cache_idx) |ci| {
        const cached = p.re.esc_class[ci];
        if (cached >= 0) return cached;
    }
    const cls = newClass(p.re);
    if (cls < 0) {
        p.err = abi.ERR_OOM;
        return -1;
    }
    switch (ch) {
        'd', 'D' => classRange(p.re, cls, '0', '9'),
        'w', 'W' => {
            classRange(p.re, cls, '0', '9');
            classRange(p.re, cls, 'a', 'z');
            classRange(p.re, cls, 'A', 'Z');
            classSet(p.re, cls, '_');
        },
        's', 'S' => {
            classSet(p.re, cls, ' ');
            classSet(p.re, cls, '\t');
            classSet(p.re, cls, '\n');
            classSet(p.re, cls, '\r');
            classSet(p.re, cls, 0x0b);
            classSet(p.re, cls, 0x0c);
        },
        else => {
            p.err = abi.ERR_INVALID;
            return -1;
        },
    }
    if (ch == 'D' or ch == 'W' or ch == 'S') classNegate(p.re, cls);
    if (cache_idx) |ci| p.re.esc_class[ci] = cls;
    return cls;
}

fn hexVal(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}

fn parseUnicodeEscape(p: *Parser) ?u32 {
    if (p.pos < p.len and p.pat[p.pos] == '{') {
        p.pos += 1;
        var v: u32 = 0;
        var ndig: usize = 0;
        while (p.pos < p.len and p.pat[p.pos] != '}') : (p.pos += 1) {
            const hv = hexVal(p.pat[p.pos]) orelse {
                p.err = abi.ERR_PARSE;
                return null;
            };
            v = v * 16 + hv;
            ndig += 1;
            if (v > 0x10ffff or ndig > 6) {
                p.err = abi.ERR_PARSE;
                return null;
            }
        }
        if (p.pos >= p.len or ndig == 0) {
            p.err = abi.ERR_PARSE;
            return null;
        }
        p.pos += 1;
        return v;
    }
    if (p.pos + 4 > p.len) {
        p.err = abi.ERR_PARSE;
        return null;
    }
    var cp: u32 = 0;
    var t: usize = 0;
    while (t < 4) : (t += 1) {
        const hv = hexVal(p.pat[p.pos + t]) orelse {
            p.err = abi.ERR_PARSE;
            return null;
        };
        cp = cp * 16 + hv;
    }
    p.pos += 4;
    return cp;
}

fn parseEscapeByte(p: *Parser) ?u8 {
    if (p.pos >= p.len) {
        p.err = abi.ERR_PARSE;
        return null;
    }
    const ch = p.pat[p.pos];
    p.pos += 1;
    return switch (ch) {
        'n' => '\n',
        't' => '\t',
        'r' => '\r',
        'f' => 0x0c,
        'v' => 0x0b,
        '0' => 0,
        'b' => 8,
        'x' => blk: {
            if (p.pos < p.len and p.pat[p.pos] == '{') {
                p.pos += 1;
                var v: u32 = 0;
                var ndig: usize = 0;
                while (p.pos < p.len and p.pat[p.pos] != '}') : (p.pos += 1) {
                    const hv = hexVal(p.pat[p.pos]) orelse {
                        p.err = abi.ERR_PARSE;
                        break :blk null;
                    };
                    v = v * 16 + hv;
                    ndig += 1;
                    if (v > 255 or ndig > 6) {
                        p.err = abi.ERR_PARSE;
                        break :blk null;
                    }
                }
                if (p.pos >= p.len or ndig == 0) {
                    p.err = abi.ERR_PARSE;
                    break :blk null;
                }
                p.pos += 1;
                break :blk @as(u8, @intCast(v));
            }
            if (p.pos + 2 > p.len) {
                p.err = abi.ERR_PARSE;
                break :blk null;
            }
            const hi = hexVal(p.pat[p.pos]) orelse {
                p.err = abi.ERR_PARSE;
                break :blk null;
            };
            const lo = hexVal(p.pat[p.pos + 1]) orelse {
                p.err = abi.ERR_PARSE;
                break :blk null;
            };
            p.pos += 2;
            break :blk (hi << 4) | lo;
        },
        'u' => blk: {
            const cp = parseUnicodeEscape(p) orelse break :blk null;
            if (cp > 255) {
                p.err = abi.ERR_PARSE;
                break :blk null;
            }
            break :blk @as(u8, @intCast(cp));
        },
        else => ch,
    };
}

fn parseClass(p: *Parser) i32 {
    p.pos += 1;
    var negated = false;
    if (p.pos < p.len and p.pat[p.pos] == '^') {
        negated = true;
        p.pos += 1;
    }
    const cls = newClass(p.re);
    if (cls < 0) {
        p.err = abi.ERR_OOM;
        return -1;
    }
    var first = true;
    while (p.pos < p.len) {
        if (p.pat[p.pos] == ']' and !first) {
            p.pos += 1;
            if (p.flags & FLAG_I != 0) classFoldCase(p.re, cls);
            if (negated) classNegate(p.re, cls);
            return makeClassAst(p, cls);
        }
        first = false;
        if (p.pat[p.pos] == '[' and p.pos + 1 < p.len and p.pat[p.pos + 1] == ':') {
            var end = p.pos + 2;
            while (end + 1 < p.len and !(p.pat[end] == ':' and p.pat[end + 1] == ']')) : (end += 1) {}
            if (end + 1 < p.len) {
                var name = p.pat[p.pos + 2 .. end];
                var posix_neg = false;
                if (name.len > 0 and name[0] == '^') {
                    posix_neg = true;
                    name = name[1..];
                }
                const tmp = newClass(p.re);
                if (tmp < 0) {
                    p.err = abi.ERR_OOM;
                    return -1;
                }
                if (abi.c.strncmp(@ptrCast(name.ptr), "digit", 5) == 0 and name.len == 5) {
                    classRange(p.re, tmp, '0', '9');
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "alpha", 5) == 0) {
                    classRange(p.re, tmp, 'a', 'z');
                    classRange(p.re, tmp, 'A', 'Z');
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "alnum", 5) == 0) {
                    classRange(p.re, tmp, '0', '9');
                    classRange(p.re, tmp, 'a', 'z');
                    classRange(p.re, tmp, 'A', 'Z');
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "space", 5) == 0) {
                    classSet(p.re, tmp, ' ');
                    classSet(p.re, tmp, '\t');
                    classSet(p.re, tmp, '\n');
                    classSet(p.re, tmp, '\r');
                    classSet(p.re, tmp, 0x0b);
                    classSet(p.re, tmp, 0x0c);
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "upper", 5) == 0) {
                    classRange(p.re, tmp, 'A', 'Z');
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "lower", 5) == 0) {
                    classRange(p.re, tmp, 'a', 'z');
                } else if (name.len == 6 and abi.c.strncmp(@ptrCast(name.ptr), "xdigit", 6) == 0) {
                    classRange(p.re, tmp, '0', '9');
                    classRange(p.re, tmp, 'a', 'f');
                    classRange(p.re, tmp, 'A', 'F');
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "blank", 5) == 0) {
                    classSet(p.re, tmp, ' ');
                    classSet(p.re, tmp, '\t');
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "cntrl", 5) == 0) {
                    classRange(p.re, tmp, 0, 31);
                    classSet(p.re, tmp, 127);
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "graph", 5) == 0) {
                    classRange(p.re, tmp, 33, 126);
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "print", 5) == 0) {
                    classRange(p.re, tmp, 32, 126);
                } else if (name.len == 5 and abi.c.strncmp(@ptrCast(name.ptr), "punct", 5) == 0) {
                    classRange(p.re, tmp, 33, 47);
                    classRange(p.re, tmp, 58, 64);
                    classRange(p.re, tmp, 91, 96);
                    classRange(p.re, tmp, 123, 126);
                } else if (name.len == 4 and abi.c.strncmp(@ptrCast(name.ptr), "word", 4) == 0) {
                    classRange(p.re, tmp, '0', '9');
                    classRange(p.re, tmp, 'a', 'z');
                    classRange(p.re, tmp, 'A', 'Z');
                    classSet(p.re, tmp, '_');
                } else {
                    p.err = abi.ERR_PARSE;
                    return -1;
                }
                if (posix_neg) classNegate(p.re, tmp);
                classMerge(p.re, cls, tmp);
                p.pos = end + 2;
                continue;
            }
        }
        var lo: u8 = 0;
        if (p.pat[p.pos] == '\\') {
            p.pos += 1;
            if (p.pos < p.len and (p.pat[p.pos] == 'd' or p.pat[p.pos] == 'D' or p.pat[p.pos] == 'w' or p.pat[p.pos] == 'W' or p.pat[p.pos] == 's' or p.pat[p.pos] == 'S')) {
                const sub = escapeClass(p, p.pat[p.pos]);
                p.pos += 1;
                if (sub < 0) return -1;
                if (p.pos + 1 < p.len and p.pat[p.pos] == '-' and p.pat[p.pos + 1] != ']') {
                    p.err = abi.ERR_PARSE;
                    return -1;
                }
                classMerge(p.re, cls, sub);
                continue;
            }
            if (p.pos < p.len and p.pat[p.pos] == 'b') {
                p.pos += 1;
                lo = 8;
            } else {
                lo = parseEscapeByte(p) orelse return -1;
            }
        } else {
            lo = p.pat[p.pos];
            p.pos += 1;
        }
        if (p.pos + 1 < p.len and p.pat[p.pos] == '-' and p.pat[p.pos + 1] != ']') {
            p.pos += 1;
            var hi: u8 = 0;
            if (p.pat[p.pos] == '\\') {
                p.pos += 1;
                if (p.pos < p.len and (p.pat[p.pos] == 'd' or p.pat[p.pos] == 'D' or p.pat[p.pos] == 'w' or p.pat[p.pos] == 'W' or p.pat[p.pos] == 's' or p.pat[p.pos] == 'S')) {
                    p.err = abi.ERR_PARSE;
                    return -1;
                }
                hi = parseEscapeByte(p) orelse return -1;
            } else {
                hi = p.pat[p.pos];
                p.pos += 1;
            }
            if (hi < lo) {
                p.err = abi.ERR_PARSE;
                return -1;
            }
            classRange(p.re, cls, lo, hi);
        } else {
            classSet(p.re, cls, lo);
        }
    }
    p.err = abi.ERR_PARSE;
    return -1;
}

fn parseAtom(p: *Parser) i32 {
    if (p.pos >= p.len) {
        p.err = abi.ERR_PARSE;
        return -1;
    }
    const ch = p.pat[p.pos];
    switch (ch) {
        '(' => {
            p.pos += 1;
            var group: i32 = -1;
            var wrap_kind: c_int = -1;
            var wrap_neg: i32 = 0;
            const saved_flags = p.flags;
            defer p.flags = saved_flags;
            if (p.pos < p.len and p.pat[p.pos] == '?') {
                p.pos += 1;
                if (p.pos >= p.len) {
                    p.err = abi.ERR_PARSE;
                    return -1;
                }
                const q = p.pat[p.pos];
                if (q == ':') {
                    p.pos += 1;
                } else if (q == '=') {
                    p.pos += 1;
                    wrap_kind = AST_LOOKAHEAD;
                } else if (q == '!') {
                    p.pos += 1;
                    wrap_kind = AST_LOOKAHEAD;
                    wrap_neg = 1;
                } else if (q == '>') {
                    p.pos += 1;
                    wrap_kind = AST_ATOMIC;
                } else if (q == '<') {
                    p.pos += 1;
                    if (p.pos < p.len and (p.pat[p.pos] == '=' or p.pat[p.pos] == '!')) {
                        wrap_neg = if (p.pat[p.pos] == '!') 1 else 0;
                        p.pos += 1;
                        wrap_kind = AST_LOOKBEHIND;
                    } else {
                        const start = p.pos;
                        while (p.pos < p.len and p.pat[p.pos] != '>') : (p.pos += 1) {}
                        if (p.pos >= p.len or p.pos == start) {
                            p.err = abi.ERR_PARSE;
                            return -1;
                        }
                        const nm = dupName(p, start, p.pos) orelse return -1;
                        p.pos += 1;
                        p.re.ngroups += 1;
                        if (p.re.ngroups > 32) {
                            p.err = abi.ERR_INVALID;
                            c.free(nm);
                            return -1;
                        }
                        group = @intCast(p.re.ngroups);
                        if (!setGroupName(p, group, nm)) return -1;
                    }
                } else if (q == '\'' or (q == 'P' and p.pos + 1 < p.len and p.pat[p.pos + 1] == '<')) {
                    const closer: u8 = if (q == '\'') '\'' else '>';
                    p.pos += if (q == '\'') 1 else 2;
                    const start = p.pos;
                    while (p.pos < p.len and p.pat[p.pos] != closer) : (p.pos += 1) {}
                    if (p.pos >= p.len or p.pos == start) {
                        p.err = abi.ERR_PARSE;
                        return -1;
                    }
                    const nm = dupName(p, start, p.pos) orelse return -1;
                    p.pos += 1;
                    p.re.ngroups += 1;
                    if (p.re.ngroups > 32) {
                        p.err = abi.ERR_INVALID;
                        c.free(nm);
                        return -1;
                    }
                    group = @intCast(p.re.ngroups);
                    if (!setGroupName(p, group, nm)) return -1;
                } else if (q == 'i' or q == 's' or q == 'm' or q == 'x' or q == '-') {
                    var negate = false;
                    var new_flags = p.flags;
                    while (p.pos < p.len) {
                        const fc = p.pat[p.pos];
                        if (fc == '-') {
                            if (negate) {
                                p.err = abi.ERR_PARSE;
                                return -1;
                            }
                            negate = true;
                            p.pos += 1;
                            continue;
                        }
                        const bit: u32 = switch (fc) {
                            'i' => FLAG_I,
                            's' => FLAG_S,
                            'm' => FLAG_M,
                            'x' => FLAG_X,
                            else => 0,
                        };
                        if (bit == 0) break;
                        if (negate) {
                            new_flags &= ~bit;
                        } else {
                            new_flags |= bit;
                        }
                        p.pos += 1;
                    }
                    if (p.pos < p.len and p.pat[p.pos] == ')') {
                        p.pos += 1;
                        p.flags = new_flags;
                        const id = newAst(p, AST_EMPTY);
                        if (id >= 0) {
                            p.re.ast.?[@intCast(id)].flags = new_flags;
                            p.re.ast.?[@intCast(id)].min = 1;
                        }
                        return id;
                    }
                    if (p.pos >= p.len or p.pat[p.pos] != ':') {
                        p.err = abi.ERR_PARSE;
                        return -1;
                    }
                    p.pos += 1;
                    p.flags = new_flags;
                } else {
                    p.err = abi.ERR_UNSUPPORTED;
                    return -1;
                }
            } else {
                p.re.ngroups += 1;
                if (p.re.ngroups > 32) {
                    p.err = abi.ERR_INVALID;
                    return -1;
                }
                group = @intCast(p.re.ngroups);
            }
            const inner = parseAlt(p);
            if (inner < 0) return -1;
            if (p.pos >= p.len or p.pat[p.pos] != ')') {
                p.err = abi.ERR_PARSE;
                return -1;
            }
            p.pos += 1;
            if (wrap_kind >= 0) {
                const id = newAst(p, wrap_kind);
                if (id >= 0) {
                    p.re.ast.?[@intCast(id)].a = inner;
                    p.re.ast.?[@intCast(id)].min = wrap_neg;
                }
                return id;
            }
            if (group < 0) return inner;
            const id = newAst(p, AST_GROUP);
            if (id >= 0) {
                p.re.ast.?[@intCast(id)].a = inner;
                p.re.ast.?[@intCast(id)].group = group;
            }
            return id;
        },
        '[' => return parseClass(p),
        '.' => {
            p.pos += 1;
            const dot_idx: usize = if (p.flags & FLAG_S != 0) 1 else 0;
            var cls = p.re.dot_class[dot_idx];
            if (cls < 0) {
                cls = newClass(p.re);
                if (cls < 0) {
                    p.err = abi.ERR_OOM;
                    return -1;
                }
                classRange(p.re, cls, 0, 255);
                if (p.flags & FLAG_S == 0) {
                    p.re.classes.?[@intCast(cls)]['\n' >> 6] &= ~(@as(u64, 1) << ('\n' & 63));
                    p.re.classes.?[@intCast(cls)]['\r' >> 6] &= ~(@as(u64, 1) << ('\r' & 63));
                }
                p.re.dot_class[dot_idx] = cls;
            }
            return makeClassAst(p, cls);
        },
        '^' => {
            p.pos += 1;
            const id = newAst(p, AST_ASSERT_START);
            if (id >= 0 and p.flags & FLAG_M != 0) p.re.ast.?[@intCast(id)].min = 1;
            return id;
        },
        '$' => {
            p.pos += 1;
            const id = newAst(p, AST_ASSERT_END);
            if (id >= 0 and p.flags & FLAG_M != 0) p.re.ast.?[@intCast(id)].min = 1;
            return id;
        },
        '\\' => {
            p.pos += 1;
            if (p.pos >= p.len) {
                p.err = abi.ERR_PARSE;
                return -1;
            }
            const e = p.pat[p.pos];
            if (e == 'd' or e == 'D' or e == 'w' or e == 'W' or e == 's' or e == 'S') {
                p.pos += 1;
                const cls = escapeClass(p, e);
                if (cls < 0) return -1;
                return makeClassAst(p, cls);
            }
            if (e >= '1' and e <= '9') {
                p.pos += 1;
                var gnum: i32 = e - '0';
                if (p.pos < p.len and p.pat[p.pos] >= '0' and p.pat[p.pos] <= '9') {
                    const two = gnum * 10 + (p.pat[p.pos] - '0');
                    if (two <= 32) {
                        gnum = two;
                        p.pos += 1;
                    }
                }
                const id = newAst(p, AST_BACKREF);
                if (id >= 0) {
                    p.re.ast.?[@intCast(id)].group = gnum;
                    p.re.ast.?[@intCast(id)].flags = p.flags;
                }
                return id;
            }
            if (e == 'k' and p.pos + 1 < p.len and p.pat[p.pos + 1] == '<') {
                p.pos += 2;
                const start = p.pos;
                while (p.pos < p.len and p.pat[p.pos] != '>') : (p.pos += 1) {}
                if (p.pos >= p.len or p.pos == start) {
                    p.err = abi.ERR_PARSE;
                    return -1;
                }
                const nm = dupName(p, start, p.pos) orelse return -1;
                p.pos += 1;
                const id = newAst(p, AST_BACKREF);
                if (id >= 0) {
                    p.re.ast.?[@intCast(id)].name = nm;
                    p.re.ast.?[@intCast(id)].flags = p.flags;
                }
                return id;
            }
            if (e == 'b' or e == 'B') {
                p.pos += 1;
                return newAst(p, if (e == 'b') AST_ASSERT_WORD else AST_ASSERT_NONWORD);
            }
            if (e == 'A' or e == 'z') {
                p.pos += 1;
                return newAst(p, if (e == 'A') AST_ASSERT_START else AST_ASSERT_END);
            }
            if (e == 'u') {
                p.pos += 1;
                var cp: u32 = parseUnicodeEscape(p) orelse return -1;
                if (cp >= 0xd800 and cp <= 0xdbff and p.pos + 1 < p.len and p.pat[p.pos] == '\\' and p.pat[p.pos + 1] == 'u') {
                    const save_pos = p.pos;
                    const save_err = p.err;
                    p.pos += 2;
                    if (parseUnicodeEscape(p)) |lo_cp| {
                        if (lo_cp >= 0xdc00 and lo_cp <= 0xdfff) {
                            cp = 0x10000 + ((cp - 0xd800) << 10) + (lo_cp - 0xdc00);
                        } else {
                            p.pos = save_pos;
                        }
                    } else {
                        p.pos = save_pos;
                        p.err = save_err;
                    }
                }
                var bytes: [4]u8 = undefined;
                var nbytes: usize = 0;
                if (cp < 0x80) {
                    bytes[0] = @intCast(cp);
                    nbytes = 1;
                } else if (cp < 0x800) {
                    bytes[0] = @intCast(0xc0 | (cp >> 6));
                    bytes[1] = @intCast(0x80 | (cp & 0x3f));
                    nbytes = 2;
                } else if (cp < 0x10000) {
                    bytes[0] = @intCast(0xe0 | (cp >> 12));
                    bytes[1] = @intCast(0x80 | ((cp >> 6) & 0x3f));
                    bytes[2] = @intCast(0x80 | (cp & 0x3f));
                    nbytes = 3;
                } else {
                    bytes[0] = @intCast(0xf0 | (cp >> 18));
                    bytes[1] = @intCast(0x80 | ((cp >> 12) & 0x3f));
                    bytes[2] = @intCast(0x80 | ((cp >> 6) & 0x3f));
                    bytes[3] = @intCast(0x80 | (cp & 0x3f));
                    nbytes = 4;
                }
                var result: i32 = -1;
                var t: usize = 0;
                while (t < nbytes) : (t += 1) {
                    const node = makeLiteralAst(p, bytes[t], false);
                    if (node < 0) return -1;
                    if (result < 0) {
                        result = node;
                    } else {
                        const cat = newAst(p, AST_CONCAT);
                        if (cat < 0) return -1;
                        p.re.ast.?[@intCast(cat)].a = result;
                        p.re.ast.?[@intCast(cat)].b = node;
                        result = cat;
                    }
                }
                return result;
            }
            const byte = parseEscapeByte(p) orelse return -1;
            return makeLiteralAst(p, byte, p.flags & FLAG_I != 0);
        },
        '*', '+', '?' => {
            p.err = abi.ERR_PARSE;
            return -1;
        },
        else => {
            p.pos += 1;
            return makeLiteralAst(p, ch, p.flags & FLAG_I != 0);
        },
    }
}

fn parseRepeat(p: *Parser) i32 {
    var atom = parseAtom(p);
    if (atom < 0) return -1;
    while (p.pos < p.len) {
        const ch = p.pat[p.pos];
        var kind: c_int = -1;
        var min: i32 = 0;
        var max: i32 = -1;
        if (ch == '*') {
            kind = AST_STAR;
            p.pos += 1;
        } else if (ch == '+') {
            kind = AST_PLUS;
            p.pos += 1;
        } else if (ch == '?') {
            kind = AST_QUEST;
            p.pos += 1;
        } else if (ch == '{') {
            var scan = p.pos + 1;
            var lo: i32 = 0;
            var have_lo = false;
            while (scan < p.len and p.pat[scan] >= '0' and p.pat[scan] <= '9') : (scan += 1) {
                lo = lo * 10 + (p.pat[scan] - '0');
                have_lo = true;
                if (lo > 1000) {
                    p.err = abi.ERR_INVALID;
                    return -1;
                }
            }
            if (!have_lo) break;
            var hi: i32 = lo;
            if (scan < p.len and p.pat[scan] == ',') {
                scan += 1;
                if (scan < p.len and p.pat[scan] >= '0' and p.pat[scan] <= '9') {
                    hi = 0;
                    while (scan < p.len and p.pat[scan] >= '0' and p.pat[scan] <= '9') : (scan += 1) {
                        hi = hi * 10 + (p.pat[scan] - '0');
                        if (hi > 1000) {
                            p.err = abi.ERR_INVALID;
                            return -1;
                        }
                    }
                } else {
                    hi = -1;
                }
            }
            if (scan >= p.len or p.pat[scan] != '}') break;
            if (hi >= 0 and hi < lo) {
                p.err = abi.ERR_PARSE;
                return -1;
            }
            kind = AST_REPEAT;
            min = lo;
            max = hi;
            p.pos = scan + 1;
        } else {
            break;
        }
        var lazy = false;
        var possessive = false;
        if (p.pos < p.len and p.pat[p.pos] == '?') {
            lazy = true;
            p.pos += 1;
        } else if (p.pos < p.len and p.pat[p.pos] == '+') {
            possessive = true;
            p.pos += 1;
        }
        const id = newAst(p, kind);
        if (id < 0) return -1;
        p.re.ast.?[@intCast(id)].a = atom;
        p.re.ast.?[@intCast(id)].min = min;
        p.re.ast.?[@intCast(id)].max = max;
        p.re.ast.?[@intCast(id)].lazy = lazy;
        atom = id;
        if (possessive) {
            const aid = newAst(p, AST_ATOMIC);
            if (aid < 0) return -1;
            p.re.ast.?[@intCast(aid)].a = atom;
            atom = aid;
        }
    }
    return atom;
}

fn parseConcat(p: *Parser) i32 {
    var result: i32 = -1;
    while (p.pos < p.len and p.pat[p.pos] != ')' and p.pat[p.pos] != '|') {
        if (p.flags & FLAG_X != 0) {
            const ch = p.pat[p.pos];
            if (ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r') {
                p.pos += 1;
                continue;
            }
            if (ch == '#') {
                while (p.pos < p.len and p.pat[p.pos] != '\n') : (p.pos += 1) {}
                continue;
            }
        }
        const node = parseRepeat(p);
        if (node < 0) return -1;
        if (p.re.ast.?[@intCast(node)].kind == AST_EMPTY and p.re.ast.?[@intCast(node)].min != 0) {
            p.flags = p.re.ast.?[@intCast(node)].flags;
        }
        if (result < 0) {
            result = node;
        } else {
            const cat = newAst(p, AST_CONCAT);
            if (cat < 0) return -1;
            p.re.ast.?[@intCast(cat)].a = result;
            p.re.ast.?[@intCast(cat)].b = node;
            result = cat;
        }
    }
    if (result < 0) result = newAst(p, AST_EMPTY);
    return result;
}

fn parseAlt(p: *Parser) i32 {
    if (p.depth >= 512) {
        p.err = abi.ERR_INVALID;
        return -1;
    }
    p.depth += 1;
    defer p.depth -= 1;
    var left = parseConcat(p);
    if (left < 0) return -1;
    while (p.pos < p.len and p.pat[p.pos] == '|') {
        p.pos += 1;
        const right = parseConcat(p);
        if (right < 0) return -1;
        const id = newAst(p, AST_ALT);
        if (id < 0) return -1;
        p.re.ast.?[@intCast(id)].a = left;
        p.re.ast.?[@intCast(id)].b = right;
        left = id;
    }
    return left;
}

const Frag = struct {
    start: i32 = -1,
    outs: ?[*]i32 = null,
    nouts: usize = 0,
    capouts: usize = 0,
};

fn fragOut(re: *RegexImpl, frag: *Frag, instr: i32, field: i32) void {
    if (instr < 0 or field < 0 or field > 1 or @as(usize, @intCast(instr)) >= re.nnfa) return;
    if (frag.nouts == frag.capouts) {
        const ncap: usize = if (frag.capouts != 0) frag.capouts * 2 else 8;
        const raw = c.realloc(frag.outs, ncap * @sizeOf(i32)) orelse {
            re.err = abi.ERR_OOM;
            return;
        };
        frag.outs = @ptrCast(@alignCast(raw));
        frag.capouts = ncap;
    }
    frag.outs.?[frag.nouts] = instr * 2 + field;
    frag.nouts += 1;
}

fn fragMerge(re: *RegexImpl, dst: *Frag, src: *Frag) void {
    if (src.nouts > 0) {
        if (dst.nouts + src.nouts > 65536) {
            re.err = abi.ERR_INVALID;
        } else {
            if (dst.nouts + src.nouts > dst.capouts) {
                var ncap: usize = if (dst.capouts != 0) dst.capouts else 8;
                while (ncap < dst.nouts + src.nouts) ncap *= 2;
                const raw = c.realloc(dst.outs, ncap * @sizeOf(i32)) orelse {
                    re.err = abi.ERR_OOM;
                    c.free(src.outs);
                    src.outs = null;
                    src.nouts = 0;
                    src.capouts = 0;
                    return;
                };
                dst.outs = @ptrCast(@alignCast(raw));
                dst.capouts = ncap;
            }
            _ = c.memcpy(dst.outs.? + dst.nouts, src.outs.?, src.nouts * @sizeOf(i32));
            dst.nouts += src.nouts;
        }
    }
    c.free(src.outs);
    src.outs = null;
    src.nouts = 0;
    src.capouts = 0;
}

fn fragPatch(re: *RegexImpl, frag: *Frag, target: i32) void {
    var i: usize = 0;
    while (i < frag.nouts) : (i += 1) {
        const code = frag.outs.?[i];
        const instr = @divTrunc(code, 2);
        const field = @mod(code, 2);
        if (instr < 0 or @as(usize, @intCast(instr)) >= re.nnfa) continue;
        if (field == 0) {
            re.nfa.?[@intCast(instr)].x = target;
        } else {
            re.nfa.?[@intCast(instr)].y = target;
        }
    }
    c.free(frag.outs);
    frag.outs = null;
    frag.nouts = 0;
    frag.capouts = 0;
}

fn newNfa(re: *RegexImpl, op: c_int) i32 {
    if (re.nnfa >= 16384) {
        re.err = abi.ERR_INVALID;
        return -1;
    }
    if (re.nnfa == re.capnfa) {
        const ncap: usize = if (re.capnfa != 0) re.capnfa * 2 else 64;
        const raw = c.realloc(re.nfa, ncap * @sizeOf(NfaInstr)) orelse {
            re.err = abi.ERR_OOM;
            return -1;
        };
        re.nfa = @ptrCast(@alignCast(raw));
        re.capnfa = ncap;
    }
    const id: i32 = @intCast(re.nnfa);
    re.nfa.?[re.nnfa] = .{ .op = op };
    re.nnfa += 1;
    return id;
}

fn compileRepeat(re: *RegexImpl, child: i32, min: i32, max: i32, lazy: bool) Frag {
    if (re.err != abi.OK) return .{};
    if (min < 0 or (max >= 0 and max < min)) {
        re.err = abi.ERR_INVALID;
        return .{};
    }
    var result: Frag = .{};
    var started = false;
    var i: i32 = 0;
    while (i < min) : (i += 1) {
        const part = compileAst(re, child);
        if (!started) {
            result = part;
            started = true;
        } else {
            fragPatch(re, &result, part.start);
            result.outs = part.outs;
            result.nouts = part.nouts;
            result.capouts = part.capouts;
        }
        if (re.err != abi.OK) return result;
    }
    var rest: Frag = .{};
    if (max >= 0 and max == min) {
        const id = newNfa(re, NFA_JMP);
        rest = .{ .start = id };
        fragOut(re, &rest, id, 0);
    } else if (max < 0) {
        const prog = newNfa(re, NFA_PROGRESS);
        if (prog >= 0) {
            re.nfa.?[@intCast(prog)].loop_id = @intCast(re.nloops);
            re.nloops += 1;
        }
        const split = newNfa(re, NFA_SPLIT);
        var body = compileAst(re, child);
        if (prog >= 0) re.nfa.?[@intCast(prog)].x = split;
        fragPatch(re, &body, prog);
        rest = .{ .start = prog };
        if (split >= 0) {
            if (lazy) {
                re.nfa.?[@intCast(split)].y = body.start;
                fragOut(re, &rest, split, 0);
            } else {
                re.nfa.?[@intCast(split)].x = body.start;
                fragOut(re, &rest, split, 1);
            }
        }
    } else {
        const count = max - min;
        var frag: Frag = .{};
        var prev_body: ?Frag = null;
        var first_start: i32 = -1;
        var k: i32 = 0;
        while (k < count) : (k += 1) {
            const split = newNfa(re, NFA_SPLIT);
            if (first_start < 0) first_start = split;
            if (prev_body) |*pb| fragPatch(re, pb, split);
            const body = compileAst(re, child);
            if (split >= 0) {
                if (lazy) {
                    re.nfa.?[@intCast(split)].y = body.start;
                    fragOut(re, &frag, split, 0);
                } else {
                    re.nfa.?[@intCast(split)].x = body.start;
                    fragOut(re, &frag, split, 1);
                }
            }
            prev_body = body;
            if (re.err != abi.OK) break;
        }
        if (prev_body) |*pb| fragMerge(re, &frag, pb);
        frag.start = first_start;
        rest = frag;
    }
    if (!started) return rest;
    fragPatch(re, &result, rest.start);
    result.outs = rest.outs;
    result.nouts = rest.nouts;
    result.capouts = rest.capouts;
    return result;
}

fn collectSpine(re: *RegexImpl, root: i32, kind: c_int, count_out: *usize) ?[*]i32 {
    var segs: ?[*]i32 = null;
    var n: usize = 0;
    var cap: usize = 0;
    var cur = root;
    while (true) {
        if (cur < 0 or @as(usize, @intCast(cur)) >= re.nast or n > re.nast) {
            c.free(segs);
            re.err = abi.ERR_INVALID;
            return null;
        }
        const node = re.ast.?[@intCast(cur)];
        const seg = if (node.kind == kind) node.b else cur;
        if (n == cap) {
            const ncap: usize = if (cap != 0) cap * 2 else 16;
            const raw = c.realloc(segs, ncap * @sizeOf(i32)) orelse {
                c.free(segs);
                re.err = abi.ERR_OOM;
                return null;
            };
            segs = @ptrCast(@alignCast(raw));
            cap = ncap;
        }
        segs.?[n] = seg;
        n += 1;
        if (node.kind != kind) break;
        cur = node.a;
    }
    count_out.* = n;
    return segs;
}
fn compileConcat(re: *RegexImpl, root: i32) Frag {
    var n: usize = 0;
    const segs = collectSpine(re, root, AST_CONCAT, &n) orelse return .{};
    defer c.free(segs);
    var result: Frag = .{};
    var started = false;
    var i: usize = n;
    while (i > 0) {
        i -= 1;
        const part = compileAst(re, segs[i]);
        if (!started) {
            result = part;
            started = true;
        } else {
            fragPatch(re, &result, part.start);
            result.outs = part.outs;
            result.nouts = part.nouts;
            result.capouts = part.capouts;
        }
        if (re.err != abi.OK) break;
    }
    return result;
}
fn compileAlt(re: *RegexImpl, root: i32) Frag {
    var n: usize = 0;
    const segs = collectSpine(re, root, AST_ALT, &n) orelse return .{};
    defer c.free(segs);
    var result = compileAst(re, segs[0]);
    var i: usize = 1;
    while (i < n) : (i += 1) {
        const split = newNfa(re, NFA_SPLIT);
        var left = compileAst(re, segs[i]);
        if (split >= 0) {
            re.nfa.?[@intCast(split)].x = left.start;
            re.nfa.?[@intCast(split)].y = result.start;
        }
        fragMerge(re, &result, &left);
        result.start = split;
        if (re.err != abi.OK) break;
    }
    return result;
}
fn compileAst(re: *RegexImpl, node_id: i32) Frag {
    if (re.err != abi.OK or node_id < 0) return .{};
    if (@as(usize, @intCast(node_id)) >= re.nast) {
        re.err = abi.ERR_INVALID;
        return .{};
    }
    if (re.compile_depth >= 1024) {
        re.err = abi.ERR_INVALID;
        return .{};
    }
    re.compile_depth += 1;
    defer re.compile_depth -= 1;
    const node = re.ast.?[@intCast(node_id)];
    switch (node.kind) {
        AST_EMPTY => {
            const id = newNfa(re, NFA_JMP);
            var frag: Frag = .{ .start = id };
            fragOut(re, &frag, id, 0);
            return frag;
        },
        AST_CLASS => {
            const id = newNfa(re, NFA_CHAR);
            if (id >= 0) re.nfa.?[@intCast(id)].cls = node.cls;
            var frag: Frag = .{ .start = id };
            fragOut(re, &frag, id, 0);
            return frag;
        },
        AST_ASSERT_START, AST_ASSERT_END => {
            const base_op: c_int = if (node.kind == AST_ASSERT_START) NFA_ASSERT_START else NFA_ASSERT_END;
            const line_op: c_int = if (node.kind == AST_ASSERT_START) NFA_ASSERT_LINE_START else NFA_ASSERT_LINE_END;
            if (node.min != 0) re.has_complex = true;
            const id = newNfa(re, if (node.min != 0) line_op else base_op);
            var frag: Frag = .{ .start = id };
            fragOut(re, &frag, id, 0);
            return frag;
        },
        AST_CONCAT => return compileConcat(re, node_id),
        AST_ALT => return compileAlt(re, node_id),
        AST_STAR => return compileRepeat(re, node.a, 0, -1, node.lazy),
        AST_QUEST => return compileRepeat(re, node.a, 0, 1, node.lazy),
        AST_REPEAT => return compileRepeat(re, node.a, node.min, node.max, node.lazy),
        AST_PLUS => {
            var body = compileAst(re, node.a);
            const prog = newNfa(re, NFA_PROGRESS);
            if (prog >= 0) {
                re.nfa.?[@intCast(prog)].loop_id = @intCast(re.nloops);
                re.nloops += 1;
            }
            const split = newNfa(re, NFA_SPLIT);
            if (prog >= 0) re.nfa.?[@intCast(prog)].x = split;
            fragPatch(re, &body, prog);
            var frag: Frag = .{ .start = body.start };
            if (split >= 0) {
                if (node.lazy) {
                    re.nfa.?[@intCast(split)].y = body.start;
                    fragOut(re, &frag, split, 0);
                } else {
                    re.nfa.?[@intCast(split)].x = body.start;
                    fragOut(re, &frag, split, 1);
                }
            }
            return frag;
        },
        AST_BACKREF => {
            var gnum = node.group;
            if (node.name != null) {
                gnum = findGroup(re, node.name.?);
                if (gnum < 0) {
                    re.err = abi.ERR_PARSE;
                    return .{};
                }
            }
            if (gnum < 1 or gnum > @as(i32, @intCast(re.ngroups))) {
                re.err = abi.ERR_PARSE;
                return .{};
            }
            re.has_complex = true;
            const id = newNfa(re, NFA_BACKREF);
            if (id >= 0) {
                re.nfa.?[@intCast(id)].slot = gnum;
                re.nfa.?[@intCast(id)].aux = if (node.flags & FLAG_I != 0) 1 else 0;
            }
            var frag: Frag = .{ .start = id };
            fragOut(re, &frag, id, 0);
            return frag;
        },
        AST_LOOKAHEAD, AST_LOOKBEHIND, AST_ATOMIC => {
            re.has_complex = true;
            const op: c_int = if (node.kind == AST_ATOMIC) NFA_ATOMIC else NFA_LOOK;
            const id = newNfa(re, op);
            var body = compileAst(re, node.a);
            const match = newNfa(re, NFA_MATCH);
            fragPatch(re, &body, match);
            if (id >= 0) {
                re.nfa.?[@intCast(id)].x = body.start;
                re.nfa.?[@intCast(id)].slot = if (node.kind == AST_LOOKAHEAD) node.min else if (node.kind == AST_LOOKBEHIND) 2 + node.min else 0;
            }
            var frag: Frag = .{ .start = id };
            fragOut(re, &frag, id, 1);
            return frag;
        },
        AST_ASSERT_WORD, AST_ASSERT_NONWORD => {
            re.has_complex = true;
            const id = newNfa(re, if (node.kind == AST_ASSERT_WORD) NFA_ASSERT_WORD else NFA_ASSERT_NONWORD);
            var frag: Frag = .{ .start = id };
            fragOut(re, &frag, id, 0);
            return frag;
        },
        AST_GROUP => {
            const save1 = newNfa(re, NFA_SAVE);
            if (save1 >= 0) re.nfa.?[@intCast(save1)].slot = node.group * 2;
            var body = compileAst(re, node.a);
            const save2 = newNfa(re, NFA_SAVE);
            if (save2 >= 0) re.nfa.?[@intCast(save2)].slot = node.group * 2 + 1;
            if (save1 >= 0) re.nfa.?[@intCast(save1)].x = body.start;
            fragPatch(re, &body, save2);
            var frag: Frag = .{ .start = save1 };
            fragOut(re, &frag, save2, 0);
            return frag;
        },
        else => {
            re.err = abi.ERR_INVALID;
            return .{};
        },
    }
}

fn buildNfa(re: *RegexImpl) c_int {
    const save1 = newNfa(re, NFA_SAVE);
    if (save1 >= 0) re.nfa.?[@intCast(save1)].slot = 0;
    var body = compileAst(re, re.root);
    const save2 = newNfa(re, NFA_SAVE);
    if (save2 >= 0) re.nfa.?[@intCast(save2)].slot = 1;
    const match = newNfa(re, NFA_MATCH);
    if (save1 >= 0) re.nfa.?[@intCast(save1)].x = body.start;
    fragPatch(re, &body, save2);
    if (save2 >= 0) re.nfa.?[@intCast(save2)].x = match;
    return re.err;
}

const InterpCtx = struct {
    re: *RegexImpl,
    s: [*]const u8,
    len: usize,
    caps: [*]usize,
    ncaps: usize,
    prog_ids: [2048]i32 = @splat(-1),
    prog_pos: [2048]usize = @splat(0),
    prog_depth: usize = 0,
    depth: usize = 0,
    live_frames: usize = 0,
    live_snaps: usize = 0,
    steps: usize = 0,
    budget: ?*usize = null,
    must_end: i64 = -1,
    match_end: usize = 0,
};
fn budgetCopyCharge(words: usize) usize {
    return (words + 3) / 4;
}
fn isWordByte(b: u8) bool {
    return (b >= '0' and b <= '9') or (b >= 'a' and b <= 'z') or (b >= 'A' and b <= 'Z') or b == '_';
}
fn foldByte(b: u8) u8 {
    return if (b >= 'A' and b <= 'Z') b + 32 else b;
}

const InterpFrame = struct {
    kind: u8 = 0,
    pc: i32 = -1,
    pos: usize = 0,
    slot: usize = 0,
    old: usize = 0,
    prog_depth: usize = 0,
};
fn interpRun(ctx: *InterpCtx, pc_in: i32, pos_in: usize) bool {
    if (ctx.ncaps > 66) return false;
    if (ctx.depth > 2048) return false;
    ctx.depth += 1;
    defer ctx.depth -= 1;
    const entry_prog_depth = ctx.prog_depth;
    defer ctx.prog_depth = entry_prog_depth;
    var frames: ?[*]InterpFrame = null;
    var nframes: usize = 0;
    var capframes: usize = 0;
    defer c.free(frames);
    var snaps: ?[*]usize = null;
    var nsnaps: usize = 0;
    var capsnaps: usize = 0;
    defer c.free(snaps);
    defer {
        ctx.live_frames -= nframes;
        ctx.live_snaps -= nsnaps;
    }
    var pc = pc_in;
    var pos = pos_in;
    var failed = false;
    while (true) {
        if (failed) {
            if (nframes == 0) return false;
            nframes -= 1;
            ctx.live_frames -= 1;
            const fr = frames.?[nframes];
            ctx.prog_depth = fr.prog_depth;
            if (fr.kind == 0) {
                if (ctx.budget) |budget| {
                    if (budget.* < budgetCopyCharge(ctx.ncaps)) return false;
                    budget.* -= budgetCopyCharge(ctx.ncaps);
                }
                if (nsnaps < ctx.ncaps) return false;
                nsnaps -= ctx.ncaps;
                ctx.live_snaps -= ctx.ncaps;
                var i: usize = 0;
                while (i < ctx.ncaps) : (i += 1) ctx.caps[i] = snaps.?[nsnaps + i];
                pc = fr.pc;
                pos = fr.pos;
                failed = false;
            } else if (fr.kind == 1) {
                ctx.caps[fr.slot] = fr.old;
            }
            continue;
        }
        ctx.steps += 1;
        if (ctx.steps > 20000000) return false;
        if (ctx.budget) |budget| {
            if (budget.* == 0) return false;
            budget.* -= 1;
        }
        if (pc < 0 or @as(usize, @intCast(pc)) >= ctx.re.nnfa) {
            failed = true;
            continue;
        }
        const instr = ctx.re.nfa.?[@intCast(pc)];
        switch (instr.op) {
            NFA_CHAR => {
                if (pos >= ctx.len) {
                    failed = true;
                    continue;
                }
                if (instr.cls < 0 or @as(usize, @intCast(instr.cls)) >= ctx.re.nclasses) {
                    failed = true;
                    continue;
                }
                const byte = ctx.s[pos];
                const word = ctx.re.classes.?[@intCast(instr.cls)][byte >> 6];
                if ((word >> @intCast(byte & 63)) & 1 == 0) {
                    failed = true;
                    continue;
                }
                pos += 1;
                pc = instr.x;
            },
            NFA_SPLIT, NFA_SAVE, NFA_PROGRESS => {
                if (nframes >= 524288 or ctx.live_frames >= 524288) return false;
                if (nframes == capframes) {
                    const ncap: usize = if (capframes != 0) capframes * 2 else 64;
                    const raw = c.realloc(frames, ncap * @sizeOf(InterpFrame)) orelse return false;
                    frames = @ptrCast(@alignCast(raw));
                    capframes = ncap;
                }
                if (instr.op == NFA_SPLIT) {
                    if (ctx.budget) |budget| {
                        if (budget.* < budgetCopyCharge(ctx.ncaps)) return false;
                        budget.* -= budgetCopyCharge(ctx.ncaps);
                    }
                    if (nsnaps + ctx.ncaps > 4194304 or ctx.live_snaps + ctx.ncaps > 4194304) return false;
                    if (nsnaps + ctx.ncaps > capsnaps) {
                        var ncap: usize = if (capsnaps != 0) capsnaps * 2 else 256;
                        while (ncap < nsnaps + ctx.ncaps) ncap *= 2;
                        const raw = c.realloc(snaps, ncap * @sizeOf(usize)) orelse return false;
                        snaps = @ptrCast(@alignCast(raw));
                        capsnaps = ncap;
                    }
                    var i: usize = 0;
                    while (i < ctx.ncaps) : (i += 1) snaps.?[nsnaps + i] = ctx.caps[i];
                    nsnaps += ctx.ncaps;
                    ctx.live_snaps += ctx.ncaps;
                    frames.?[nframes] = .{ .kind = 0, .pc = instr.y, .pos = pos, .prog_depth = ctx.prog_depth };
                    nframes += 1;
                    ctx.live_frames += 1;
                    pc = instr.x;
                } else if (instr.op == NFA_SAVE) {
                    if (instr.slot < 0 or @as(usize, @intCast(instr.slot)) >= ctx.ncaps) {
                        failed = true;
                        continue;
                    }
                    const slot: usize = @intCast(instr.slot);
                    frames.?[nframes] = .{ .kind = 1, .slot = slot, .old = ctx.caps[slot], .prog_depth = ctx.prog_depth };
                    nframes += 1;
                    ctx.live_frames += 1;
                    ctx.caps[slot] = pos;
                    pc = instr.x;
                } else {
                    if (ctx.budget) |budget| {
                        if (budget.* < budgetCopyCharge(ctx.prog_depth)) return false;
                        budget.* -= budgetCopyCharge(ctx.prog_depth);
                    }
                    var dup = false;
                    var i: usize = 0;
                    while (i < ctx.prog_depth) : (i += 1) {
                        if (ctx.prog_ids[i] == instr.loop_id and ctx.prog_pos[i] == pos) dup = true;
                    }
                    if (dup or ctx.prog_depth >= 2048) {
                        failed = true;
                        continue;
                    }
                    frames.?[nframes] = .{ .kind = 2, .prog_depth = ctx.prog_depth };
                    nframes += 1;
                    ctx.live_frames += 1;
                    ctx.prog_ids[ctx.prog_depth] = instr.loop_id;
                    ctx.prog_pos[ctx.prog_depth] = pos;
                    ctx.prog_depth += 1;
                    pc = instr.x;
                }
            },
            NFA_JMP => pc = instr.x,
            NFA_ASSERT_START => {
                if (pos != 0) failed = true else pc = instr.x;
            },
            NFA_ASSERT_END => {
                if (pos != ctx.len) failed = true else pc = instr.x;
            },
            NFA_ASSERT_LINE_START => {
                if (pos != 0 and ctx.s[pos - 1] != '\n') failed = true else pc = instr.x;
            },
            NFA_ASSERT_LINE_END => {
                if (pos != ctx.len and ctx.s[pos] != '\n') failed = true else pc = instr.x;
            },
            NFA_ASSERT_WORD, NFA_ASSERT_NONWORD => {
                const before = pos > 0 and isWordByte(ctx.s[pos - 1]);
                const after = pos < ctx.len and isWordByte(ctx.s[pos]);
                const boundary = before != after;
                if (boundary != (instr.op == NFA_ASSERT_WORD)) failed = true else pc = instr.x;
            },
            NFA_BACKREF => {
                if (instr.slot < 0 or @as(usize, @intCast(instr.slot)) * 2 + 1 >= ctx.ncaps) {
                    failed = true;
                    continue;
                }
                const g: usize = @intCast(instr.slot);
                const cap_start = ctx.caps[g * 2];
                const cap_end = ctx.caps[g * 2 + 1];
                const unset = cap_start == @as(usize, @bitCast(@as(isize, -1))) or cap_end == @as(usize, @bitCast(@as(isize, -1)));
                var ok = true;
                if (!unset and (cap_end < cap_start or cap_start > ctx.len or cap_end > ctx.len)) ok = false;
                if (!unset and ok) {
                    const n = cap_end - cap_start;
                    if (ctx.budget) |budget| {
                        if (budget.* < n) return false;
                        budget.* -= n;
                    }
                    if (pos + n > ctx.len) {
                        ok = false;
                    } else {
                        var i: usize = 0;
                        while (i < n) : (i += 1) {
                            var a = ctx.s[cap_start + i];
                            var b = ctx.s[pos + i];
                            if (instr.aux != 0) {
                                a = foldByte(a);
                                b = foldByte(b);
                            }
                            if (a != b) ok = false;
                        }
                        if (ok) pos += n;
                    }
                }
                if (!ok) failed = true else pc = instr.x;
            },
            NFA_LOOK => {
                if (ctx.budget) |budget| {
                    if (budget.* < 2 * budgetCopyCharge(ctx.ncaps)) return false;
                    budget.* -= 2 * budgetCopyCharge(ctx.ncaps);
                }
                var saved: [66]usize = undefined;
                var i: usize = 0;
                while (i < ctx.ncaps) : (i += 1) saved[i] = ctx.caps[i];
                const saved_must_end = ctx.must_end;
                var sub_ok = false;
                if (instr.slot < 2) {
                    ctx.must_end = -1;
                    sub_ok = interpRun(ctx, instr.x, pos);
                } else {
                    var start: usize = 0;
                    while (start <= pos) : (start += 1) {
                        if (ctx.budget) |budget| {
                            if (budget.* < budgetCopyCharge(ctx.ncaps)) {
                                budget.* = 0;
                                return false;
                            }
                            budget.* -= budgetCopyCharge(ctx.ncaps);
                        }
                        i = 0;
                        while (i < ctx.ncaps) : (i += 1) ctx.caps[i] = saved[i];
                        ctx.must_end = @intCast(pos);
                        if (interpRun(ctx, instr.x, start)) {
                            sub_ok = true;
                            break;
                        }
                    }
                }
                ctx.must_end = saved_must_end;
                const negative = instr.slot == 1 or instr.slot == 3;
                if (negative) {
                    i = 0;
                    while (i < ctx.ncaps) : (i += 1) ctx.caps[i] = saved[i];
                    if (sub_ok) failed = true else pc = instr.y;
                } else if (!sub_ok) {
                    i = 0;
                    while (i < ctx.ncaps) : (i += 1) ctx.caps[i] = saved[i];
                    failed = true;
                } else {
                    pc = instr.y;
                }
            },
            NFA_ATOMIC => {
                if (ctx.budget) |budget| {
                    if (budget.* < 2 * budgetCopyCharge(ctx.ncaps)) return false;
                    budget.* -= 2 * budgetCopyCharge(ctx.ncaps);
                }
                var saved: [66]usize = undefined;
                var i: usize = 0;
                while (i < ctx.ncaps) : (i += 1) saved[i] = ctx.caps[i];
                const saved_must_end = ctx.must_end;
                const sub_ok = interpRun(ctx, instr.x, pos);
                ctx.must_end = saved_must_end;
                if (!sub_ok) {
                    i = 0;
                    while (i < ctx.ncaps) : (i += 1) ctx.caps[i] = saved[i];
                    failed = true;
                } else {
                    pos = ctx.match_end;
                    pc = instr.y;
                }
            },
            NFA_MATCH => {
                if (ctx.must_end >= 0 and pos != @as(usize, @intCast(ctx.must_end))) {
                    failed = true;
                    continue;
                }
                ctx.match_end = pos;
                return true;
            },
            else => failed = true,
        }
    }
}

fn budgetChargeCopy(budget: ?*usize, words: usize) void {
    const b = budget orelse return;
    const charge = budgetCopyCharge(words);
    b.* = if (b.* < charge) 0 else b.* - charge;
}
fn regexLookHelper(re: *RegexImpl, idx: i32, s: [*]const u8, len: usize, caps: [*]usize, pos: usize, out_pos: *usize, budget: ?*usize) callconv(.c) c_int {
    if (idx < 0 or @as(usize, @intCast(idx)) >= re.nnfa) return 0;
    const instr = re.nfa.?[@intCast(idx)];
    const ncaps = 2 * (re.ngroups + 1);
    if (ncaps > 66) return 0;
    if (budget) |b| {
        if (b.* < budgetCopyCharge(ncaps)) return 0;
        b.* -= budgetCopyCharge(ncaps);
    }
    var saved: [66]usize = undefined;
    var i: usize = 0;
    while (i < ncaps and i < saved.len) : (i += 1) saved[i] = caps[i];
    var ctx: InterpCtx = .{ .re = re, .s = s, .len = len, .caps = caps, .ncaps = ncaps, .budget = budget };
    if (instr.op == NFA_ATOMIC) {
        if (interpRun(&ctx, instr.x, pos)) {
            out_pos.* = ctx.match_end;
            return 1;
        }
        budgetChargeCopy(budget, ncaps);
        i = 0;
        while (i < ncaps and i < saved.len) : (i += 1) caps[i] = saved[i];
        return 0;
    }
    var sub_ok = false;
    if (instr.slot < 2) {
        sub_ok = interpRun(&ctx, instr.x, pos);
    } else {
        var start: usize = 0;
        while (start <= pos) : (start += 1) {
            budgetChargeCopy(budget, ncaps);
            i = 0;
            while (i < ncaps and i < saved.len) : (i += 1) caps[i] = saved[i];
            ctx.must_end = @intCast(pos);
            if (interpRun(&ctx, instr.x, start)) {
                sub_ok = true;
                break;
            }
        }
    }
    const negative = instr.slot == 1 or instr.slot == 3;
    if (negative) {
        budgetChargeCopy(budget, ncaps);
        i = 0;
        while (i < ncaps and i < saved.len) : (i += 1) caps[i] = saved[i];
        return if (sub_ok) 0 else 1;
    }
    if (!sub_ok) {
        budgetChargeCopy(budget, ncaps);
        i = 0;
        while (i < ncaps and i < saved.len) : (i += 1) caps[i] = saved[i];
        return 0;
    }
    return 1;
}
fn computeFirstSet(re: *RegexImpl) void {
    re.first_valid = false;
    re.first_set = .{ 0, 0, 0, 0 };
    if (re.nnfa == 0) return;
    const visited_raw = c.calloc(re.nnfa, 1) orelse return;
    defer c.free(visited_raw);
    const visited: [*]u8 = @ptrCast(visited_raw);
    const stack_raw = c.calloc(2 * re.nnfa + 2, @sizeOf(i32)) orelse return;
    defer c.free(stack_raw);
    const stack: [*]i32 = @ptrCast(@alignCast(stack_raw));
    var sp: usize = 0;
    stack[sp] = 0;
    sp += 1;
    var any_char = false;
    while (sp > 0) {
        sp -= 1;
        const pc = stack[sp];
        if (pc < 0 or @as(usize, @intCast(pc)) >= re.nnfa) return;
        if (visited[@intCast(pc)] != 0) continue;
        visited[@intCast(pc)] = 1;
        const instr = re.nfa.?[@intCast(pc)];
        switch (instr.op) {
            NFA_CHAR => {
                any_char = true;
                if (instr.cls < 0 or @as(usize, @intCast(instr.cls)) >= re.nclasses) return;
                var w: usize = 0;
                while (w < 4) : (w += 1) re.first_set[w] |= re.classes.?[@intCast(instr.cls)][w];
            },
            NFA_SPLIT => {
                stack[sp] = instr.x;
                sp += 1;
                stack[sp] = instr.y;
                sp += 1;
            },
            NFA_JMP, NFA_SAVE, NFA_PROGRESS, NFA_ASSERT_START, NFA_ASSERT_LINE_START, NFA_ASSERT_WORD, NFA_ASSERT_NONWORD => {
                stack[sp] = instr.x;
                sp += 1;
            },
            else => return,
        }
    }
    re.first_valid = any_char;
}
fn matchSearch(re: *RegexImpl, s: [*]const u8, len: usize, caps: [*]usize, jit_mem: ?*anyopaque) c_int {
    const ncaps = 2 * (re.ngroups + 1);
    if (ncaps > 66) return abi.ERR_INVALID;
    var budget: usize = 20000000;
    const entry_size: usize = 16 + 8 * ncaps + 8 * re.nloops;
    var bt: ?[*]u8 = null;
    var bt_cap: usize = 0;
    if (jit_mem != null) {
        bt_cap = @min(@min(@as(usize, 16384), @max(@as(usize, 64), (len + 1) * 4)), @max(@as(usize, 1), (16 * 1024 * 1024) / entry_size));
        bt = @ptrCast(c.malloc(bt_cap * entry_size));
        if (bt == null) bt_cap = 0;
    }
    defer c.free(bt);
    var start: usize = 0;
    while (start <= len) : (start += 1) {
        if (re.first_valid) {
            if (start >= len) break;
            const byte = s[start];
            if ((re.first_set[byte >> 6] >> @intCast(byte & 63)) & 1 == 0) continue;
        }
        if (budget < budgetCopyCharge(ncaps)) break;
        budget -= budgetCopyCharge(ncaps);
        var i: usize = 0;
        while (i < ncaps) : (i += 1) caps[i] = @bitCast(@as(isize, -1));
        var matched = false;
        if (jit_mem != null and bt != null) {
            const mem = jit_mem.?;
            const JitFn = *const fn ([*]const u8, usize, [*]usize, usize, *RegexImpl, [*]u8, usize, *usize) callconv(.c) c_int;
            const fn_ptr: JitFn = @ptrCast(@alignCast(mem));
            var rc = fn_ptr(s, len, caps, start, re, bt.?, bt_cap, &budget);
            if (rc == 3) {
                var ri: usize = 0;
                while (ri < ncaps) : (ri += 1) caps[ri] = @bitCast(@as(isize, -1));
                return 0;
            }
            while (rc == 2) {
                const max_cap: usize = @min(@as(usize, 1048576), (64 * 1024 * 1024) / entry_size);
                if (bt_cap >= max_cap) break;
                const new_cap = @min(bt_cap * 2, max_cap);
                const raw = c.realloc(bt, new_cap * entry_size) orelse break;
                bt = @ptrCast(raw);
                bt_cap = new_cap;
                budgetChargeCopy(&budget, ncaps);
                var ri: usize = 0;
                while (ri < ncaps) : (ri += 1) caps[ri] = @bitCast(@as(isize, -1));
                rc = fn_ptr(s, len, caps, start, re, bt.?, bt_cap, &budget);
                if (rc == 3) {
                    var ri2: usize = 0;
                    while (ri2 < ncaps) : (ri2 += 1) caps[ri2] = @bitCast(@as(isize, -1));
                    return 0;
                }
            }
            if (rc == 2) {
                budgetChargeCopy(&budget, ncaps);
                var ri: usize = 0;
                while (ri < ncaps) : (ri += 1) caps[ri] = @bitCast(@as(isize, -1));
                var ctx: InterpCtx = .{ .re = re, .s = s, .len = len, .caps = caps, .ncaps = ncaps, .budget = &budget };
                matched = interpRun(&ctx, 0, start);
            } else {
                matched = rc != 0;
            }
        } else {
            var ctx: InterpCtx = .{ .re = re, .s = s, .len = len, .caps = caps, .ncaps = ncaps, .budget = &budget };
            matched = interpRun(&ctx, 0, start);
        }
        if (matched) return 1;
        if (budget == 0) break;
    }
    var i: usize = 0;
    while (i < ncaps) : (i += 1) caps[i] = @bitCast(@as(isize, -1));
    return 0;
}

const RFix = struct { pos: usize, target: i32, kind: c_int, aux: i32 };
const REmit = struct {
    re: *RegexImpl,
    out: *abi.Buf,
    base: usize,
    arch: c_int,
    offsets: ?[*]usize = null,
    fix: ?[*]RFix = null,
    nfix: usize = 0,
    capfix: usize = 0,
    err: c_int = abi.OK,
    entry_size: usize = 0,
    bt_cap: usize = 0,
    framesize: usize = 0,
    epi_off: usize = 0,
    func_len: usize = 0,
    ncaps: usize = 0,
    label_offs: ?[*]usize = null,
    nlabels: usize = 0,
    caplabels: usize = 0,
};
fn rNewLabel(e: *REmit) i32 {
    if (e.nlabels == e.caplabels) {
        if (e.caplabels >= 262144) {
            e.err = abi.ERR_UNSUPPORTED;
            return 0;
        }
        const ncap: usize = if (e.caplabels != 0) e.caplabels * 2 else 32;
        const raw = c.realloc(e.label_offs, ncap * @sizeOf(usize)) orelse {
            e.err = abi.ERR_OOM;
            return 0;
        };
        e.label_offs = @ptrCast(@alignCast(raw));
        e.caplabels = ncap;
    }
    const id: i32 = @intCast(e.nlabels);
    e.label_offs.?[e.nlabels] = 0;
    e.nlabels += 1;
    return id;
}
fn rBindLabel(e: *REmit, id: i32) void {
    if (id < 0 or @as(usize, @intCast(id)) >= e.nlabels) {
        if (e.err == abi.OK) e.err = abi.ERR_OOM;
        return;
    }
    e.label_offs.?[@intCast(id)] = rpos(e);
}

fn rpos(e: *const REmit) usize {
    return e.out.len - e.base;
}

fn rbytes(e: *REmit, data: ?*const anyopaque, n: usize) void {
    if (e.err != abi.OK) return;
    if (e.out.len < e.base or n > 67108864 or rpos(e) > 67108864 - n) {
        e.err = abi.ERR_UNSUPPORTED;
        return;
    }
    if (if_buf_append(e.out, data, n) != abi.OK) e.err = abi.ERR_OOM;
}

fn r8(e: *REmit, v: u8) void {
    rbytes(e, &v, 1);
}

fn r32(e: *REmit, v: u32) void {
    const b = [4]u8{ @truncate(v), @truncate(v >> 8), @truncate(v >> 16), @truncate(v >> 24) };
    rbytes(e, &b, 4);
}

fn rseq(e: *REmit, bytes: []const u8) void {
    rbytes(e, bytes.ptr, bytes.len);
}

fn rfix(e: *REmit, target: i32, kind: c_int, aux: i32) void {
    if (e.err != abi.OK) return;
    if (e.nfix == e.capfix) {
        const ncap: usize = if (e.capfix != 0) e.capfix * 2 else 32;
        const raw = c.realloc(e.fix, ncap * @sizeOf(RFix)) orelse {
            e.err = abi.ERR_OOM;
            return;
        };
        e.fix = @ptrCast(@alignCast(raw));
        e.capfix = ncap;
    }
    e.fix.?[e.nfix] = .{ .pos = rpos(e), .target = target, .kind = kind, .aux = aux };
    e.nfix += 1;
}

fn xJmpTo(e: *REmit, target: i32) void {
    r8(e, 0xe9);
    rfix(e, target, 0, 0);
    r32(e, 0);
}

fn xJccTo(e: *REmit, cc: u8, target: i32) void {
    rseq(e, &[_]u8{ 0x0f, cc });
    rfix(e, target, 0, 0);
    r32(e, 0);
}
fn xJmpLocal(e: *REmit, label: i32) void {
    r8(e, 0xe9);
    rfix(e, -5, 0, label);
    r32(e, 0);
}
fn xJccLocal(e: *REmit, cc: u8, label: i32) void {
    rseq(e, &[_]u8{ 0x0f, cc });
    rfix(e, -5, 0, label);
    r32(e, 0);
}

fn xEntryPtr(e: *REmit) void {
    rseq(e, &[_]u8{ 0x4c, 0x89, 0xf8, 0x48, 0x69, 0xc0 });
    r32(e, @intCast(e.entry_size));
    rseq(e, &[_]u8{ 0x48, 0x03, 0x85 });
    r32(e, @bitCast(-xBtOff(e)));
}

fn xCopyToEntry(e: *REmit) void {
    var i: usize = 0;
    if (e.err != abi.OK) return;
    while (i < e.ncaps) : (i += 1) {
        const src_off: i32 = @intCast(8 * i);
        const dst_off: i32 = @intCast(16 + 8 * i);
        if (src_off <= 127) {
            rseq(e, &[_]u8{ 0x49, 0x8b, 0x4e });
            r8(e, @intCast(src_off));
        } else {
            rseq(e, &[_]u8{ 0x49, 0x8b, 0x8e });
            r32(e, @bitCast(src_off));
        }
        if (dst_off <= 127) {
            rseq(e, &[_]u8{ 0x48, 0x89, 0x48 });
            r8(e, @intCast(dst_off));
        } else {
            rseq(e, &[_]u8{ 0x48, 0x89, 0x88 });
            r32(e, @bitCast(dst_off));
        }
    }
    var j: usize = 0;
    while (j < e.re.nloops) : (j += 1) {
        const dst_off: i32 = @intCast(16 + 8 * e.ncaps + 8 * j);
        rseq(e, &[_]u8{ 0x48, 0x8b, 0x8d });
        r32(e, @bitCast(@as(i32, @intCast(-(8 + @as(i64, @intCast(8 * j)))))));
        if (dst_off <= 127) {
            rseq(e, &[_]u8{ 0x48, 0x89, 0x48 });
            r8(e, @intCast(dst_off));
        } else {
            rseq(e, &[_]u8{ 0x48, 0x89, 0x88 });
            r32(e, @bitCast(dst_off));
        }
    }
}

fn xCopyFromEntry(e: *REmit) void {
    var i: usize = 0;
    if (e.err != abi.OK) return;
    while (i < e.ncaps) : (i += 1) {
        const src_off: i32 = @intCast(16 + 8 * i);
        const dst_off: i32 = @intCast(8 * i);
        if (src_off <= 127) {
            rseq(e, &[_]u8{ 0x48, 0x8b, 0x48 });
            r8(e, @intCast(src_off));
        } else {
            rseq(e, &[_]u8{ 0x48, 0x8b, 0x88 });
            r32(e, @bitCast(src_off));
        }
        if (dst_off <= 127) {
            rseq(e, &[_]u8{ 0x49, 0x89, 0x4e });
            r8(e, @intCast(dst_off));
        } else {
            rseq(e, &[_]u8{ 0x49, 0x89, 0x8e });
            r32(e, @bitCast(dst_off));
        }
    }
    var j: usize = 0;
    while (j < e.re.nloops) : (j += 1) {
        const src_off: i32 = @intCast(16 + 8 * e.ncaps + 8 * j);
        if (src_off <= 127) {
            rseq(e, &[_]u8{ 0x48, 0x8b, 0x48 });
            r8(e, @intCast(src_off));
        } else {
            rseq(e, &[_]u8{ 0x48, 0x8b, 0x88 });
            r32(e, @bitCast(src_off));
        }
        rseq(e, &[_]u8{ 0x48, 0x89, 0x8d });
        r32(e, @bitCast(@as(i32, @intCast(-(8 + @as(i64, @intCast(8 * j)))))));
    }
}

fn xReOff(e: *REmit) i32 {
    return @intCast(8 + 8 * e.re.nloops);
}
fn xOutOff(e: *REmit) i32 {
    return @intCast(16 + 8 * e.re.nloops);
}
fn xBtOff(e: *REmit) i32 {
    return @intCast(24 + 8 * e.re.nloops);
}
fn xBtCapOff(e: *REmit) i32 {
    return @intCast(32 + 8 * e.re.nloops);
}
fn xOvfOff(e: *REmit) i32 {
    return @intCast(40 + 8 * e.re.nloops);
}
fn xBudgetOff(e: *REmit) i32 {
    return @intCast(48 + 8 * e.re.nloops);
}
fn xBudgetCheck(e: *REmit) void {
    const ok_label = rNewLabel(e);
    const dead_label = rNewLabel(e);
    rseq(e, &[_]u8{ 0x48, 0x8b, 0x85 });
    r32(e, @bitCast(-xBudgetOff(e)));
    rseq(e, &[_]u8{ 0x48, 0x85, 0xc0 });
    xJccLocal(e, 0x84, ok_label);
    rseq(e, &[_]u8{ 0x48, 0x83, 0x38, 0x00 });
    xJccLocal(e, 0x84, dead_label);
    rseq(e, &[_]u8{ 0x48, 0xff, 0x08 });
    xJmpLocal(e, ok_label);
    rBindLabel(e, dead_label);
    rseq(e, &[_]u8{ 0xb8, 0x03, 0x00, 0x00, 0x00 });
    xJmpTo(e, -2);
    rBindLabel(e, ok_label);
}
fn xBudgetCharge(e: *REmit, amount_in: usize) void {
    const amount = budgetCopyCharge(amount_in);
    if (amount == 0) return;
    const ok_label = rNewLabel(e);
    const dead_label = rNewLabel(e);
    rseq(e, &[_]u8{ 0x48, 0x8b, 0x85 });
    r32(e, @bitCast(-xBudgetOff(e)));
    rseq(e, &[_]u8{ 0x48, 0x85, 0xc0 });
    xJccLocal(e, 0x84, ok_label);
    rseq(e, &[_]u8{ 0x48, 0x81, 0x38 });
    r32(e, @intCast(amount));
    xJccLocal(e, 0x82, dead_label);
    rseq(e, &[_]u8{ 0x48, 0x81, 0x28 });
    r32(e, @intCast(amount));
    xJmpLocal(e, ok_label);
    rBindLabel(e, dead_label);
    rseq(e, &[_]u8{ 0xb8, 0x03, 0x00, 0x00, 0x00 });
    xJmpTo(e, -2);
    rBindLabel(e, ok_label);
}
fn xWordCheck(e: *REmit) void {
    // input byte in ecx, result 0/1 in eax, clobbers edx, r8d
    rseq(e, &[_]u8{ 0x8d, 0x51, 0xd0, 0x83, 0xfa, 0x09, 0x0f, 0x96, 0xc0 });
    rseq(e, &[_]u8{ 0x8d, 0x51, 0x9f, 0x83, 0xfa, 0x19, 0x41, 0x0f, 0x96, 0xc0, 0x44, 0x08, 0xc0 });
    rseq(e, &[_]u8{ 0x8d, 0x51, 0xbf, 0x83, 0xfa, 0x19, 0x41, 0x0f, 0x96, 0xc0, 0x44, 0x08, 0xc0 });
    rseq(e, &[_]u8{ 0x83, 0xf9, 0x5f, 0x41, 0x0f, 0x94, 0xc0, 0x44, 0x08, 0xc0, 0x0f, 0xb6, 0xc0 });
}
fn xByteBefore(e: *REmit) void {
    // byte before pos (or s[0] if pos==0) in ecx, validity (pos!=0) in esi
    rseq(e, &[_]u8{ 0x48, 0x89, 0xd9, 0x4d, 0x85, 0xed, 0x4a, 0x8d, 0x54, 0x2b, 0xff, 0x48, 0x0f, 0x45, 0xca, 0x0f, 0xb6, 0x09 });
    rseq(e, &[_]u8{ 0x4d, 0x85, 0xed, 0x0f, 0x95, 0xc6, 0x0f, 0xb6, 0xf6 });
}
fn xByteAfter(e: *REmit) void {
    // byte at pos (or s[0] if pos>=len) in ecx, validity (pos<len) in esi
    rseq(e, &[_]u8{ 0x48, 0x89, 0xd9, 0x4d, 0x39, 0xe5, 0x4a, 0x8d, 0x14, 0x2b, 0x48, 0x0f, 0x42, 0xca, 0x0f, 0xb6, 0x09 });
    rseq(e, &[_]u8{ 0x4d, 0x39, 0xe5, 0x0f, 0x92, 0xc6, 0x0f, 0xb6, 0xf6 });
}
fn emitRegexX86Complex(e: *REmit, instr: NfaInstr, idx: usize) void {
    xBudgetCheck(e);
    switch (instr.op) {
        NFA_ASSERT_LINE_START => {
            xByteBefore(e);
            rseq(e, &[_]u8{ 0x83, 0xf9, 0x0a, 0x0f, 0x94, 0xc0, 0x0f, 0xb6, 0xc0, 0x21, 0xf0 });
            rseq(e, &[_]u8{ 0x4d, 0x85, 0xed, 0x0f, 0x94, 0xc1, 0x0f, 0xb6, 0xc9, 0x09, 0xc8, 0x85, 0xc0 });
            xJccTo(e, 0x84, -1);
        },
        NFA_ASSERT_LINE_END => {
            xByteAfter(e);
            rseq(e, &[_]u8{ 0x83, 0xf9, 0x0a, 0x0f, 0x94, 0xc0, 0x0f, 0xb6, 0xc0, 0x21, 0xf0 });
            rseq(e, &[_]u8{ 0x4d, 0x39, 0xe5, 0x0f, 0x93, 0xc1, 0x0f, 0xb6, 0xc9, 0x09, 0xc8, 0x85, 0xc0 });
            xJccTo(e, 0x84, -1);
        },
        NFA_ASSERT_WORD, NFA_ASSERT_NONWORD => {
            xByteBefore(e);
            rseq(e, &[_]u8{ 0x89, 0xf7 });
            xWordCheck(e);
            rseq(e, &[_]u8{ 0x21, 0xf8, 0x41, 0x89, 0xc2 });
            xByteAfter(e);
            rseq(e, &[_]u8{ 0x89, 0xf7 });
            xWordCheck(e);
            rseq(e, &[_]u8{ 0x21, 0xf8, 0x44, 0x39, 0xd0 });
            if (instr.op == NFA_ASSERT_WORD) {
                xJccTo(e, 0x84, -1);
            } else {
                xJccTo(e, 0x85, -1);
            }
        },
        NFA_BACKREF => {
            const g: i32 = instr.slot;
            rseq(e, &[_]u8{ 0x49, 0x8b, 0x86 });
            r32(e, @intCast(16 * g));
            rseq(e, &[_]u8{ 0x49, 0x8b, 0x8e });
            r32(e, @intCast(16 * g + 8));
            rseq(e, &[_]u8{ 0x48, 0x83, 0xf8, 0xff });
            xJccTo(e, 0x84, instr.x);
            rseq(e, &[_]u8{ 0x48, 0x83, 0xf9, 0xff });
            xJccTo(e, 0x84, instr.x);
            rseq(e, &[_]u8{ 0x48, 0x39, 0xc1 });
            xJccTo(e, 0x82, -1);
            rseq(e, &[_]u8{ 0x48, 0x29, 0xc1 });
            {
                const ok_label = rNewLabel(e);
                const dead_label = rNewLabel(e);
                rseq(e, &[_]u8{ 0x4c, 0x8b, 0x85 });
                r32(e, @bitCast(-xBudgetOff(e)));
                rseq(e, &[_]u8{ 0x4d, 0x85, 0xc0 });
                xJccLocal(e, 0x84, ok_label);
                rseq(e, &[_]u8{ 0x49, 0x39, 0x08 });
                xJccLocal(e, 0x82, dead_label);
                rseq(e, &[_]u8{ 0x49, 0x29, 0x08 });
                xJmpLocal(e, ok_label);
                rBindLabel(e, dead_label);
                rseq(e, &[_]u8{ 0xb8, 0x03, 0x00, 0x00, 0x00 });
                xJmpTo(e, -2);
                rBindLabel(e, ok_label);
            }
            rseq(e, &[_]u8{ 0x49, 0x8d, 0x54, 0x0d, 0x00, 0x4c, 0x39, 0xe2 });
            xJccTo(e, 0x87, -1);
            rseq(e, &[_]u8{ 0x48, 0x8d, 0x34, 0x03, 0x4a, 0x8d, 0x3c, 0x2b, 0x45, 0x31, 0xc0 });
            const loop_label = rNewLabel(e);
            const done_label = rNewLabel(e);
            rBindLabel(e, loop_label);
            rseq(e, &[_]u8{ 0x49, 0x39, 0xc8 });
            xJccLocal(e, 0x83, done_label);
            rseq(e, &[_]u8{ 0x42, 0x0f, 0xb6, 0x14, 0x06 });
            rseq(e, &[_]u8{ 0x46, 0x0f, 0xb6, 0x0c, 0x07 });
            if (instr.aux != 0) {
                rseq(e, &[_]u8{ 0x89, 0xd0, 0x83, 0xc0, 0x20, 0x83, 0xfa, 0x41, 0x0f, 0x42, 0xc2, 0x83, 0xfa, 0x5a, 0x0f, 0x47, 0xc2, 0x89, 0xc2 });
                rseq(e, &[_]u8{ 0x44, 0x89, 0xc8, 0x83, 0xc0, 0x20, 0x41, 0x83, 0xf9, 0x41, 0x0f, 0x42, 0xc1, 0x41, 0x83, 0xf9, 0x5a, 0x41, 0x0f, 0x47, 0xc1, 0x41, 0x89, 0xc1 });
            }
            rseq(e, &[_]u8{ 0x44, 0x39, 0xca });
            xJccTo(e, 0x85, -1);
            rseq(e, &[_]u8{ 0x49, 0xff, 0xc0 });
            xJmpLocal(e, loop_label);
            rBindLabel(e, done_label);
            rseq(e, &[_]u8{ 0x49, 0x01, 0xcd });
        },
        NFA_LOOK, NFA_ATOMIC => {
            const addr: u64 = @intFromPtr(&regexLookHelper);
            if (comptime is_windows_x64) {
                rseq(e, &[_]u8{ 0x48, 0x8d, 0x85 });
                r32(e, @bitCast(-xOutOff(e)));
                rseq(e, &[_]u8{ 0x48, 0x83, 0xec, 0x48, 0x48, 0x89, 0x44, 0x24, 0x30 });
                rseq(e, &[_]u8{ 0x48, 0x8b, 0x85 });
                r32(e, @bitCast(-xBudgetOff(e)));
                rseq(e, &[_]u8{ 0x48, 0x89, 0x44, 0x24, 0x38, 0x4c, 0x89, 0x6c, 0x24, 0x20, 0x4c, 0x89, 0x74, 0x24, 0x28, 0x49, 0x89, 0xd8, 0x4d, 0x89, 0xe1, 0x48, 0x8b, 0x8d });
                r32(e, @bitCast(-xReOff(e)));
                rseq(e, &[_]u8{0xba});
                r32(e, @intCast(idx));
                rseq(e, &[_]u8{ 0x48, 0xb8 });
                var i: u6 = 0;
                while (i < 8) : (i += 1) r8(e, @truncate(addr >> (8 * i)));
                rseq(e, &[_]u8{ 0xff, 0xd0, 0x48, 0x83, 0xc4, 0x48, 0x85, 0xc0 });
            } else {
                rseq(e, &[_]u8{ 0x48, 0x8d, 0x85 });
                r32(e, @bitCast(-xOutOff(e)));
                rseq(e, &[_]u8{ 0x48, 0x83, 0xec, 0x18, 0x48, 0x89, 0x04, 0x24 });
                rseq(e, &[_]u8{ 0x48, 0x8b, 0x85 });
                r32(e, @bitCast(-xBudgetOff(e)));
                rseq(e, &[_]u8{ 0x48, 0x89, 0x44, 0x24, 0x08 });
                rseq(e, &[_]u8{ 0x48, 0x89, 0xda, 0x4c, 0x89, 0xe1, 0x4d, 0x89, 0xe8, 0x4d, 0x89, 0xf1, 0x48, 0x8b, 0xbd });
                r32(e, @bitCast(-xReOff(e)));
                rseq(e, &[_]u8{ 0xbe });
                r32(e, @intCast(idx));
                rseq(e, &[_]u8{ 0x48, 0xb8 });
                var i: u6 = 0;
                while (i < 8) : (i += 1) r8(e, @truncate(addr >> (8 * i)));
                rseq(e, &[_]u8{ 0xff, 0xd0, 0x48, 0x83, 0xc4, 0x18, 0x85, 0xc0 });
            }
            xJccTo(e, 0x84, -1);
            if (instr.op == NFA_ATOMIC) {
                rseq(e, &[_]u8{ 0x4c, 0x8b, 0xad });
                r32(e, @bitCast(-xOutOff(e)));
            }
        },
        else => e.err = abi.ERR_INVALID,
    }
    if (e.err == abi.OK and instr.y != @as(i32, @intCast(idx + 1)) and (instr.op == NFA_LOOK or instr.op == NFA_ATOMIC)) {
        xJmpTo(e, instr.y);
    } else if (e.err == abi.OK and instr.op != NFA_LOOK and instr.op != NFA_ATOMIC and instr.x != @as(i32, @intCast(idx + 1))) {
        xJmpTo(e, instr.x);
    }
}
fn emitRegexX86(e: *REmit) void {
    const re = e.re;
    rseq(e, &[_]u8{ 0x53, 0x41, 0x54, 0x41, 0x55, 0x41, 0x56, 0x41, 0x57, 0x55, 0x48, 0x89, 0xe5 });
    rseq(e, &[_]u8{ 0x48, 0x81, 0xec });
    r32(e, @intCast(e.framesize));
    if (comptime is_windows_x64) {
        rseq(e, &[_]u8{ 0x48, 0x89, 0xcb, 0x49, 0x89, 0xd4, 0x4d, 0x89, 0xcd, 0x4d, 0x89, 0xc6, 0x45, 0x31, 0xff, 0x48, 0x8b, 0x45, 0x58, 0x48, 0x89, 0x85 });
        r32(e, @bitCast(-xReOff(e)));
        rseq(e, &[_]u8{ 0x48, 0x8b, 0x45, 0x60, 0x48, 0x89, 0x85 });
        r32(e, @bitCast(-xBtOff(e)));
        rseq(e, &[_]u8{ 0x48, 0x8b, 0x45, 0x68, 0x48, 0x89, 0x85 });
        r32(e, @bitCast(-xBtCapOff(e)));
        rseq(e, &[_]u8{ 0x48, 0x8b, 0x45, 0x70, 0x48, 0x89, 0x85 });
        r32(e, @bitCast(-xBudgetOff(e)));
    } else {
        rseq(e, &[_]u8{ 0x48, 0x89, 0xfb, 0x49, 0x89, 0xf4, 0x49, 0x89, 0xcd, 0x49, 0x89, 0xd6, 0x45, 0x31, 0xff });
        rseq(e, &[_]u8{ 0x4c, 0x89, 0x85 });
        r32(e, @bitCast(-xReOff(e)));
        rseq(e, &[_]u8{ 0x4c, 0x89, 0x8d });
        r32(e, @bitCast(-xBtOff(e)));
        rseq(e, &[_]u8{ 0x48, 0x8b, 0x45, 0x38, 0x48, 0x89, 0x85 });
        r32(e, @bitCast(-xBtCapOff(e)));
        rseq(e, &[_]u8{ 0x48, 0x8b, 0x45, 0x40, 0x48, 0x89, 0x85 });
        r32(e, @bitCast(-xBudgetOff(e)));
    }
    rseq(e, &[_]u8{ 0x48, 0xc7, 0x85 });
    r32(e, @bitCast(-xOvfOff(e)));
    r32(e, 0);
    var j: usize = 0;
    while (j < re.nloops) : (j += 1) {
        rseq(e, &[_]u8{ 0x48, 0xc7, 0x85 });
        r32(e, @bitCast(@as(i32, @intCast(-(8 + @as(i64, @intCast(8 * j)))))));
        r32(e, 0xffffffff);
    }
    var i: usize = 0;
    while (i < re.nnfa and e.err == abi.OK) : (i += 1) {
        e.offsets.?[i] = rpos(e);
        const instr = re.nfa.?[i];
        switch (instr.op) {
            NFA_CHAR => {
                xBudgetCheck(e);
                rseq(e, &[_]u8{ 0x4d, 0x39, 0xe5 });
                xJccTo(e, 0x83, -1);
                rseq(e, &[_]u8{ 0x42, 0x0f, 0xb6, 0x04, 0x2b, 0x48, 0x8d, 0x0d });
                rfix(e, -3, 0, instr.cls);
                r32(e, 0);
                rseq(e, &[_]u8{ 0x48, 0x0f, 0xa3, 0x01 });
                xJccTo(e, 0x83, -1);
                rseq(e, &[_]u8{ 0x49, 0xff, 0xc5 });
                if (instr.x != @as(i32, @intCast(i + 1))) xJmpTo(e, instr.x);
            },
            NFA_SPLIT => {
                xBudgetCheck(e);
                xBudgetCharge(e, e.ncaps + e.re.nloops - 1);
                rseq(e, &[_]u8{ 0x4c, 0x3b, 0xbd });
                r32(e, @bitCast(-xBtCapOff(e)));
                const ok_label = rNewLabel(e);
                xJccLocal(e, 0x82, ok_label);
                rseq(e, &[_]u8{ 0x48, 0xc7, 0x85 });
                r32(e, @bitCast(-xOvfOff(e)));
                r32(e, 1);
                xJmpTo(e, -1);
                rBindLabel(e, ok_label);
                xEntryPtr(e);
                rseq(e, &[_]u8{ 0x48, 0x8d, 0x0d });
                rfix(e, instr.y, 0, 0);
                r32(e, 0);
                rseq(e, &[_]u8{ 0x48, 0x89, 0x08, 0x4c, 0x89, 0x68, 0x08 });
                xCopyToEntry(e);
                rseq(e, &[_]u8{ 0x49, 0xff, 0xc7 });
                xJmpTo(e, instr.x);
            },
            NFA_JMP => {
                xBudgetCheck(e);
                xJmpTo(e, instr.x);
            },
            NFA_SAVE => {
                xBudgetCheck(e);
                const off: i32 = 8 * instr.slot;
                if (off <= 127) {
                    rseq(e, &[_]u8{ 0x4d, 0x89, 0x6e });
                    r8(e, @intCast(off));
                } else {
                    rseq(e, &[_]u8{ 0x4d, 0x89, 0xae });
                    r32(e, @bitCast(off));
                }
                if (instr.x != @as(i32, @intCast(i + 1))) xJmpTo(e, instr.x);
            },
            NFA_ASSERT_START => {
                xBudgetCheck(e);
                rseq(e, &[_]u8{ 0x4d, 0x85, 0xed });
                xJccTo(e, 0x85, -1);
                if (instr.x != @as(i32, @intCast(i + 1))) xJmpTo(e, instr.x);
            },
            NFA_ASSERT_END => {
                xBudgetCheck(e);
                rseq(e, &[_]u8{ 0x4d, 0x39, 0xe5 });
                xJccTo(e, 0x85, -1);
                if (instr.x != @as(i32, @intCast(i + 1))) xJmpTo(e, instr.x);
            },
            NFA_PROGRESS => {
                xBudgetCheck(e);
                rseq(e, &[_]u8{ 0x4c, 0x39, 0xad });
                r32(e, @bitCast(@as(i32, @intCast(-(8 + 8 * @as(i64, instr.loop_id))))));
                xJccTo(e, 0x84, -1);
                rseq(e, &[_]u8{ 0x4c, 0x89, 0xad });
                r32(e, @bitCast(@as(i32, @intCast(-(8 + 8 * @as(i64, instr.loop_id))))));
                if (instr.x != @as(i32, @intCast(i + 1))) xJmpTo(e, instr.x);
            },
            NFA_MATCH => {
                xBudgetCheck(e);
                rseq(e, &[_]u8{ 0xb8, 0x01, 0x00, 0x00, 0x00 });
                xJmpTo(e, -2);
            },
            NFA_ASSERT_LINE_START, NFA_ASSERT_LINE_END, NFA_ASSERT_WORD, NFA_ASSERT_NONWORD, NFA_BACKREF, NFA_LOOK, NFA_ATOMIC => emitRegexX86Complex(e, instr, i),
            else => e.err = abi.ERR_INVALID,
        }
    }
    const fail_off = rpos(e);
    rseq(e, &[_]u8{ 0x4d, 0x85, 0xff });
    rseq(e, &[_]u8{ 0x75, 0x0b, 0x8b, 0x85 });
    r32(e, @bitCast(-xOvfOff(e)));
    xJmpTo(e, -2);
    xBudgetCharge(e, e.ncaps + e.re.nloops);
    rseq(e, &[_]u8{ 0x49, 0xff, 0xcf });
    xEntryPtr(e);
    rseq(e, &[_]u8{ 0x4c, 0x8b, 0x68, 0x08 });
    xCopyFromEntry(e);
    rseq(e, &[_]u8{ 0x48, 0x8b, 0x00, 0xff, 0xe0 });
    const epi_off = rpos(e);
    e.epi_off = epi_off;
    rseq(e, &[_]u8{ 0x48, 0x81, 0xc4 });
    r32(e, @intCast(e.framesize));
    rseq(e, &[_]u8{ 0x5d, 0x41, 0x5f, 0x41, 0x5e, 0x41, 0x5d, 0x41, 0x5c, 0x5b, 0xc3 });
    const pool_off = rpos(e);
    e.func_len = pool_off;
    var ci: usize = 0;
    while (ci < re.nclasses) : (ci += 1) {
        var w: usize = 0;
        while (w < 4) : (w += 1) {
            const v = re.classes.?[ci][w];
            var b: u6 = 0;
            while (b < 8) : (b += 1) r8(e, @truncate(v >> (8 * b)));
        }
    }
    if (e.err != abi.OK) return;
    const data = e.out.data orelse {
        e.err = abi.ERR_OOM;
        return;
    };
    var fi: usize = 0;
    while (fi < e.nfix) : (fi += 1) {
        const f = e.fix.?[fi];
        if (e.out.len < e.base or f.pos > e.out.len - e.base or e.out.len - e.base - f.pos < 4) {
            e.err = abi.ERR_INVALID;
            return;
        }
        var target: usize = 0;
        if (f.target >= 0) {
            if (@as(usize, @intCast(f.target)) >= re.nnfa) {
                e.err = abi.ERR_INVALID;
                return;
            }
            target = e.offsets.?[@intCast(f.target)];
        } else if (f.target == -1) {
            target = fail_off;
        } else if (f.target == -2) {
            target = epi_off;
        } else if (f.target == -5) {
            if (f.aux < 0 or @as(usize, @intCast(f.aux)) >= e.nlabels) {
                e.err = abi.ERR_INVALID;
                return;
            }
            target = e.label_offs.?[@intCast(f.aux)];
        } else if (f.target == -3) {
            if (f.aux < 0 or @as(usize, @intCast(f.aux)) >= re.nclasses) {
                e.err = abi.ERR_INVALID;
                return;
            }
            target = pool_off + @as(usize, @intCast(f.aux)) * 32;
        } else {
            e.err = abi.ERR_INVALID;
            return;
        }
        const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos + 4));
        const dst: [*]u8 = data + e.base + f.pos;
        const v: u32 = @bitCast(@as(i32, @intCast(rel)));
        dst[0] = @truncate(v);
        dst[1] = @truncate(v >> 8);
        dst[2] = @truncate(v >> 16);
        dst[3] = @truncate(v >> 24);
    }
}

fn aMovImm(e: *REmit, rd: u32, v: u64) void {
    r32(e, 0xd2800000 | (@as(u32, @truncate(v & 0xffff)) << 5) | rd);
    var shift: u32 = 16;
    while (shift < 64) : (shift += 16) {
        const chunk: u32 = @truncate((v >> @as(u6, @intCast(shift))) & 0xffff);
        if (chunk != 0) {
            const base: u32 = if (shift == 16) 0xf2a00000 else if (shift == 32) 0xf2c00000 else 0xf2e00000;
            r32(e, base | (chunk << 5) | rd);
        }
    }
}

fn aAddSpImm(e: *REmit, rd: u32, imm: usize, subtract: bool) void {
    if (imm <= 4095) {
        const base: u32 = if (subtract) 0xd1000000 else 0x91000000;
        r32(e, base | (@as(u32, @intCast(imm)) << 10) | (31 << 5) | rd);
    } else if (imm % 4096 == 0 and imm / 4096 <= 4095) {
        const base: u32 = if (subtract) 0xd1400000 else 0x91400000;
        r32(e, base | (@as(u32, @intCast(imm / 4096)) << 10) | (31 << 5) | rd);
    } else {
        aMovImm(e, 9, imm);
        if (subtract) {
            r32(e, 0xcb296000 | (31 << 5) | rd);
        } else {
            r32(e, 0x8b296000 | (31 << 5) | rd);
        }
    }
}

fn aBranchTo(e: *REmit, target: i32) void {
    rfix(e, target, 1, 0);
    r32(e, 0x14000000);
}

fn aCondTo(e: *REmit, cond: u32, target: i32) void {
    rfix(e, target, 2, @intCast(cond));
    r32(e, 0x54000000 | cond);
}

fn aEntryPtr(e: *REmit) void {
    aMovImm(e, 9, e.entry_size);
    r32(e, 0x9b097ee9);
    r32(e, 0x8b090309);
}

fn aCopyToEntry(e: *REmit) void {
    if (e.err != abi.OK) return;
    var i: usize = 0;
    while (i < e.ncaps) : (i += 1) {
        r32(e, 0xf9400000 | (@as(u32, @intCast(i)) << 10) | (22 << 5) | 10);
        r32(e, 0xf9000000 | (@as(u32, @intCast(2 + i)) << 10) | (9 << 5) | 10);
    }
    var j: usize = 0;
    while (j < e.re.nloops) : (j += 1) {
        r32(e, 0xf9400000 | (@as(u32, @intCast(j)) << 10) | (25 << 5) | 10);
        r32(e, 0xf9000000 | (@as(u32, @intCast(2 + e.ncaps + j)) << 10) | (9 << 5) | 10);
    }
}

fn aCopyFromEntry(e: *REmit) void {
    if (e.err != abi.OK) return;
    var i: usize = 0;
    while (i < e.ncaps) : (i += 1) {
        r32(e, 0xf9400000 | (@as(u32, @intCast(2 + i)) << 10) | (9 << 5) | 10);
        r32(e, 0xf9000000 | (@as(u32, @intCast(i)) << 10) | (22 << 5) | 10);
    }
    var j: usize = 0;
    while (j < e.re.nloops) : (j += 1) {
        r32(e, 0xf9400000 | (@as(u32, @intCast(2 + e.ncaps + j)) << 10) | (9 << 5) | 10);
        r32(e, 0xf9000000 | (@as(u32, @intCast(j)) << 10) | (25 << 5) | 10);
    }
}

fn aBranchLocal(e: *REmit, label: i32) void {
    rfix(e, -5, 1, label);
    r32(e, 0x14000000);
}
fn aCondLocal(e: *REmit, cond: u32, label: i32) void {
    rfix(e, -5, 2, label * 16 + @as(i32, @intCast(cond)));
    r32(e, 0x54000000 | cond);
}
fn aWordCheck(e: *REmit, src: u32, dst: u32) void {
    // dst = isword(src byte), clobbers x9-x11 (w9-w11)
    r32(e, 0x51000000 | (48 << 10) | (src << 5) | 9);
    r32(e, 0x71000000 | (9 << 10) | (9 << 5) | 31);
    r32(e, 0x1a9f87ea);
    r32(e, 0x51000000 | (97 << 10) | (src << 5) | 9);
    r32(e, 0x71000000 | (25 << 10) | (9 << 5) | 31);
    r32(e, 0x1a9f87eb);
    r32(e, 0x2a0a014a);
    r32(e, 0x51000000 | (65 << 10) | (src << 5) | 9);
    r32(e, 0x71000000 | (25 << 10) | (9 << 5) | 31);
    r32(e, 0x1a9f87eb);
    r32(e, 0x2a0b014a);
    r32(e, 0x71000000 | (95 << 10) | (src << 5) | 31);
    r32(e, 0x1a9f17eb);
    r32(e, 0x2a0b0000 | (10 << 5) | dst);
}
fn aByteBefore(e: *REmit) void {
    // w12 = byte before pos (s[0] if pos==0), w13 = pos!=0
    r32(e, 0xaa1303ec);
    r32(e, 0xf10002bf);
    r32(e, 0x8b15026d);
    r32(e, 0xd10005ad);
    r32(e, 0x9a8c11ac);
    r32(e, 0x38606800 | (12 << 16) | (19 << 5) | 12);
    r32(e, 0xf10002bf);
    r32(e, 0x1a9f07ed);
}
fn aByteAfter(e: *REmit) void {
    // w12 = byte at pos (s[0] if pos>=len), w13 = pos<len
    r32(e, 0xaa1303ec);
    r32(e, 0xeb1402bf);
    r32(e, 0x8b15026d);
    r32(e, 0x9a8c31ac);
    r32(e, 0x38606800 | (12 << 16) | (19 << 5) | 12);
    r32(e, 0xeb1402bf);
    r32(e, 0x1a9f27ed);
}
fn emitRegexArmComplex(e: *REmit, instr: NfaInstr, idx: usize) void {
    aBudgetCheck(e);
    switch (instr.op) {
        NFA_ASSERT_LINE_START => {
            aByteBefore(e);
            r32(e, 0x71000000 | (10 << 10) | (12 << 5) | 31);
            r32(e, 0x1a9f17ea);
            r32(e, 0x0a0d014a);
            r32(e, 0xf10002bf);
            r32(e, 0x1a9f17eb);
            r32(e, 0x2a0b014a);
            r32(e, 0x7100015f);
            aCondTo(e, 0, -1);
        },
        NFA_ASSERT_LINE_END => {
            aByteAfter(e);
            r32(e, 0x71000000 | (10 << 10) | (12 << 5) | 31);
            r32(e, 0x1a9f17ea);
            r32(e, 0x0a0d014a);
            r32(e, 0xeb1402bf);
            r32(e, 0x1a9f37eb);
            r32(e, 0x2a0b014a);
            r32(e, 0x7100015f);
            aCondTo(e, 0, -1);
        },
        NFA_ASSERT_WORD, NFA_ASSERT_NONWORD => {
            aByteBefore(e);
            aWordCheck(e, 12, 14);
            r32(e, 0x0a0d01ce);
            aByteAfter(e);
            aWordCheck(e, 12, 15);
            r32(e, 0x0a0d01ef);
            r32(e, 0x6b0f01df);
            if (instr.op == NFA_ASSERT_WORD) {
                aCondTo(e, 0, -1);
            } else {
                aCondTo(e, 1, -1);
            }
        },
        NFA_BACKREF => {
            const g: u32 = @intCast(instr.slot);
            r32(e, 0xf9400000 | ((2 * g) << 10) | (22 << 5) | 9);
            r32(e, 0xf9400000 | ((2 * g + 1) << 10) | (22 << 5) | 10);
            r32(e, 0x9280000b);
            r32(e, 0xeb0b013f);
            aCondTo(e, 0, instr.x);
            r32(e, 0xeb0b015f);
            aCondTo(e, 0, instr.x);
            r32(e, 0xeb09015f);
            aCondTo(e, 3, -1);
            r32(e, 0xcb09014a);
            {
                const ok_label = rNewLabel(e);
                const dead_label = rNewLabel(e);
                r32(e, 0xf9400000 | (@as(u32, @intCast(e.re.nloops + 3)) << 10) | (25 << 5) | 12);
                r32(e, 0xf100019f);
                aCondLocal(e, 0, ok_label);
                r32(e, 0xf940018d);
                r32(e, 0xeb0a01bf);
                aCondLocal(e, 3, dead_label);
                r32(e, 0xcb0a01ad);
                r32(e, 0xf900018d);
                aBranchLocal(e, ok_label);
                rBindLabel(e, dead_label);
                r32(e, 0x52800060);
                aBranchTo(e, -2);
                rBindLabel(e, ok_label);
            }
            r32(e, 0x8b0a02ab);
            r32(e, 0xeb14017f);
            aCondTo(e, 8, -1);
            r32(e, 0xd280000c);
            const loop_label = rNewLabel(e);
            const done_label = rNewLabel(e);
            rBindLabel(e, loop_label);
            r32(e, 0xeb0a019f);
            aCondLocal(e, 2, done_label);
            r32(e, 0x8b0c012d);
            r32(e, 0x38606800 | (13 << 16) | (19 << 5) | 13);
            r32(e, 0x8b0c02ae);
            r32(e, 0x38606800 | (14 << 16) | (19 << 5) | 14);
            if (instr.aux != 0) {
                const skip1 = rNewLabel(e);
                const skip2 = rNewLabel(e);
                r32(e, 0x71000000 | (65 << 10) | (13 << 5) | 31);
                aCondLocal(e, 3, skip1);
                r32(e, 0x71000000 | (90 << 10) | (13 << 5) | 31);
                aCondLocal(e, 8, skip1);
                r32(e, 0x11000000 | (32 << 10) | (13 << 5) | 13);
                rBindLabel(e, skip1);
                r32(e, 0x71000000 | (65 << 10) | (14 << 5) | 31);
                aCondLocal(e, 3, skip2);
                r32(e, 0x71000000 | (90 << 10) | (14 << 5) | 31);
                aCondLocal(e, 8, skip2);
                r32(e, 0x11000000 | (32 << 10) | (14 << 5) | 14);
                rBindLabel(e, skip2);
            }
            r32(e, 0x6b0e01bf);
            aCondTo(e, 1, -1);
            r32(e, 0x9100058c);
            aBranchLocal(e, loop_label);
            rBindLabel(e, done_label);
            r32(e, 0x8b0a02b5);
        },
        NFA_LOOK, NFA_ATOMIC => {
            const re_off: u32 = @intCast(e.re.nloops);
            r32(e, 0xf9400000 | (re_off << 10) | (25 << 5) | 0);
            aMovImm(e, 1, idx);
            r32(e, 0xaa1303e2);
            r32(e, 0xaa1403e3);
            r32(e, 0xaa1603e4);
            r32(e, 0xaa1503e5);
            r32(e, 0x91000000 | ((re_off + 1) * 8 << 10) | (25 << 5) | 6);
            r32(e, 0xf9400000 | (@as(u32, @intCast(re_off + 3)) << 10) | (25 << 5) | 7);
            aMovImm(e, 9, @intFromPtr(&regexLookHelper));
            r32(e, 0xd63f0120);
            r32(e, 0x7100001f);
            aCondTo(e, 0, -1);
            if (instr.op == NFA_ATOMIC) {
                r32(e, 0xf9400000 | ((re_off + 1) << 10) | (25 << 5) | 21);
            }
        },
        else => e.err = abi.ERR_INVALID,
    }
    if (e.err == abi.OK and instr.y != @as(i32, @intCast(idx + 1)) and (instr.op == NFA_LOOK or instr.op == NFA_ATOMIC)) {
        aBranchTo(e, instr.y);
    } else if (e.err == abi.OK and instr.op != NFA_LOOK and instr.op != NFA_ATOMIC and instr.x != @as(i32, @intCast(idx + 1))) {
        aBranchTo(e, instr.x);
    }
}
fn aBudgetCheck(e: *REmit) void {
    const budget_ok = rNewLabel(e);
    const budget_dead = rNewLabel(e);
    r32(e, 0xf9400000 | (@as(u32, @intCast(e.re.nloops + 3)) << 10) | (25 << 5) | 9);
    r32(e, 0xf100013f);
    aCondLocal(e, 0, budget_ok);
    r32(e, 0xf940012a);
    r32(e, 0xf100015f);
    aCondLocal(e, 0, budget_dead);
    r32(e, 0xd100054a);
    r32(e, 0xf900012a);
    aBranchLocal(e, budget_ok);
    rBindLabel(e, budget_dead);
    r32(e, 0x52800060);
    aBranchTo(e, -2);
    rBindLabel(e, budget_ok);
}
fn aBudgetCharge(e: *REmit, amount_in: usize) void {
    const amount = budgetCopyCharge(amount_in);
    if (amount == 0) return;
    const ok_label = rNewLabel(e);
    const dead_label = rNewLabel(e);
    r32(e, 0xf9400000 | (@as(u32, @intCast(e.re.nloops + 3)) << 10) | (25 << 5) | 9);
    r32(e, 0xf100013f);
    aCondLocal(e, 0, ok_label);
    r32(e, 0xf940012a);
    if (amount <= 4095) {
        r32(e, 0xf1000000 | (@as(u32, @intCast(amount)) << 10) | (10 << 5) | 31);
    } else {
        aMovImm(e, 11, amount);
        r32(e, 0xeb0b015f);
    }
    aCondLocal(e, 3, dead_label);
    if (amount <= 4095) {
        r32(e, 0xd1000000 | (@as(u32, @intCast(amount)) << 10) | (10 << 5) | 10);
    } else {
        r32(e, 0xcb0b014a);
    }
    r32(e, 0xf900012a);
    aBranchLocal(e, ok_label);
    rBindLabel(e, dead_label);
    r32(e, 0x52800060);
    aBranchTo(e, -2);
    rBindLabel(e, ok_label);
}
fn emitRegexArm64(e: *REmit) void {
    const re = e.re;
    r32(e, 0xa9bf7bfd);
    r32(e, 0x910003fd);
    r32(e, 0xa9bf53f3);
    r32(e, 0xa9bf5bf5);
    r32(e, 0xa9bf63f7);
    r32(e, 0xa9bf6bf9);
    aAddSpImm(e, 31, e.framesize, true);
    r32(e, 0xaa0003f3);
    r32(e, 0xaa0103f4);
    r32(e, 0xaa0203f6);
    r32(e, 0xaa0303f5);
    r32(e, 0xd2800017);
    r32(e, 0xaa0503f8);
    r32(e, 0xaa0603fa);
    r32(e, 0x910003f9);
    r32(e, 0x92800009);
    var j: usize = 0;
    while (j < re.nloops) : (j += 1) {
        r32(e, 0xf9000000 | (@as(u32, @intCast(j)) << 10) | (25 << 5) | 9);
    }
    r32(e, 0xf9000000 | (@as(u32, @intCast(re.nloops)) << 10) | (25 << 5) | 4);
    r32(e, 0xf9000000 | (@as(u32, @intCast(re.nloops + 2)) << 10) | (25 << 5) | 31);
    r32(e, 0xf9000000 | (@as(u32, @intCast(re.nloops + 3)) << 10) | (25 << 5) | 7);
    var i: usize = 0;
    while (i < re.nnfa and e.err == abi.OK) : (i += 1) {
        e.offsets.?[i] = rpos(e);
        const instr = re.nfa.?[i];
        switch (instr.op) {
            NFA_CHAR => {
                aBudgetCheck(e);
                r32(e, 0xeb1402bf);
                aCondTo(e, 2, -1);
                r32(e, 0x38606800 | (21 << 16) | (19 << 5) | 9);
                rfix(e, -3, 3, instr.cls);
                r32(e, 0x1000000a);
                r32(e, 0xd343fd2b);
                r32(e, 0x38606800 | (11 << 16) | (10 << 5) | 11);
                r32(e, 0x12000929);
                r32(e, 0x1ac9256b);
                r32(e, 0x7200017f);
                aCondTo(e, 0, -1);
                r32(e, 0x910006b5);
                if (instr.x != @as(i32, @intCast(i + 1))) aBranchTo(e, instr.x);
            },
            NFA_SPLIT => {
                aBudgetCheck(e);
                aBudgetCharge(e, e.ncaps + e.re.nloops - 1);
                r32(e, 0xeb1a02ff);
                const ok_label = rNewLabel(e);
                aCondLocal(e, 3, ok_label);
                r32(e, 0xd2800029);
                r32(e, 0xf9000000 | (@as(u32, @intCast(re.nloops + 2)) << 10) | (25 << 5) | 9);
                aBranchTo(e, -1);
                rBindLabel(e, ok_label);
                aEntryPtr(e);
                rfix(e, instr.y, 3, 0);
                r32(e, 0x1000000a);
                r32(e, 0xf900012a);
                r32(e, 0xf9000000 | (1 << 10) | (9 << 5) | 21);
                aCopyToEntry(e);
                r32(e, 0x910006f7);
                aBranchTo(e, instr.x);
            },
            NFA_JMP => {
                aBudgetCheck(e);
                aBranchTo(e, instr.x);
            },
            NFA_SAVE => {
                aBudgetCheck(e);
                r32(e, 0xf9000000 | (@as(u32, @intCast(instr.slot)) << 10) | (22 << 5) | 21);
                if (instr.x != @as(i32, @intCast(i + 1))) aBranchTo(e, instr.x);
            },
            NFA_ASSERT_START => {
                aBudgetCheck(e);
                r32(e, 0xf10002bf);
                aCondTo(e, 1, -1);
                if (instr.x != @as(i32, @intCast(i + 1))) aBranchTo(e, instr.x);
            },
            NFA_ASSERT_END => {
                aBudgetCheck(e);
                r32(e, 0xeb1402bf);
                aCondTo(e, 1, -1);
                if (instr.x != @as(i32, @intCast(i + 1))) aBranchTo(e, instr.x);
            },
            NFA_PROGRESS => {
                aBudgetCheck(e);
                r32(e, 0xf9400000 | (@as(u32, @intCast(instr.loop_id)) << 10) | (25 << 5) | 9);
                r32(e, 0xeb15013f);
                aCondTo(e, 0, -1);
                r32(e, 0xf9000000 | (@as(u32, @intCast(instr.loop_id)) << 10) | (25 << 5) | 21);
                if (instr.x != @as(i32, @intCast(i + 1))) aBranchTo(e, instr.x);
            },
            NFA_MATCH => {
                aBudgetCheck(e);
                r32(e, 0x52800020);
                aBranchTo(e, -2);
            },
            NFA_ASSERT_LINE_START, NFA_ASSERT_LINE_END, NFA_ASSERT_WORD, NFA_ASSERT_NONWORD, NFA_BACKREF, NFA_LOOK, NFA_ATOMIC => emitRegexArmComplex(e, instr, i),
            else => e.err = abi.ERR_INVALID,
        }
    }
    const fail_off = rpos(e);
    rfix(e, -4, 4, 0);
    r32(e, 0xb4000017);
    aBudgetCharge(e, e.ncaps + e.re.nloops);
    r32(e, 0xd10006f7);
    aEntryPtr(e);
    r32(e, 0xf9400000 | (1 << 10) | (9 << 5) | 21);
    aCopyFromEntry(e);
    r32(e, 0xf9400129);
    r32(e, 0xd61f0120);
    const ret0_off = rpos(e);
    r32(e, 0xb9400000 | (@as(u32, @intCast((re.nloops + 2) * 2)) << 10) | (25 << 5) | 0);
    const epi_off = rpos(e);
    e.epi_off = epi_off;
    aAddSpImm(e, 31, e.framesize, false);
    r32(e, 0xa8c16bf9);
    r32(e, 0xa8c163f7);
    r32(e, 0xa8c15bf5);
    r32(e, 0xa8c153f3);
    r32(e, 0xa8c17bfd);
    r32(e, 0xd65f03c0);
    const pool_off = rpos(e);
    e.func_len = pool_off;
    var ci: usize = 0;
    while (ci < re.nclasses) : (ci += 1) {
        var w: usize = 0;
        while (w < 4) : (w += 1) {
            const v = re.classes.?[ci][w];
            var b: u6 = 0;
            while (b < 8) : (b += 1) r8(e, @truncate(v >> (8 * b)));
        }
    }
    if (e.err != abi.OK) return;
    const data = e.out.data orelse {
        e.err = abi.ERR_OOM;
        return;
    };
    var fi: usize = 0;
    while (fi < e.nfix) : (fi += 1) {
        const f = e.fix.?[fi];
        if (e.out.len < e.base or f.pos > e.out.len - e.base or e.out.len - e.base - f.pos < 4) {
            e.err = abi.ERR_INVALID;
            return;
        }
        var target: usize = 0;
        if (f.target >= 0) {
            if (@as(usize, @intCast(f.target)) >= re.nnfa) {
                e.err = abi.ERR_INVALID;
                return;
            }
            target = e.offsets.?[@intCast(f.target)];
        } else if (f.target == -1) {
            target = fail_off;
        } else if (f.target == -2) {
            target = epi_off;
        } else if (f.target == -4) {
            target = ret0_off;
        } else if (f.target == -5) {
            const lbl: i32 = if (f.kind == 2) @divTrunc(f.aux, 16) else f.aux;
            if (lbl < 0 or @as(usize, @intCast(lbl)) >= e.nlabels) {
                e.err = abi.ERR_INVALID;
                return;
            }
            target = e.label_offs.?[@intCast(lbl)];
        } else if (f.target == -3) {
            if (f.aux < 0 or @as(usize, @intCast(f.aux)) >= re.nclasses) {
                e.err = abi.ERR_INVALID;
                return;
            }
            target = pool_off + @as(usize, @intCast(f.aux)) * 32;
        } else {
            e.err = abi.ERR_INVALID;
            return;
        }
        const dst: [*]u8 = data + e.base + f.pos;
        var v: u32 = 0;
        if (f.kind == 1) {
            const rel: i64 = @divTrunc(@as(i64, @intCast(target)) - @as(i64, @intCast(f.pos)), 4);
            v = 0x14000000 | (@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x03ffffff);
        } else if (f.kind == 2 or f.kind == 4) {
            const rel: i64 = @divTrunc(@as(i64, @intCast(target)) - @as(i64, @intCast(f.pos)), 4);
            const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
            v = (old & 0xff00001f) | ((@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x7ffff) << 5);
        } else {
            const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos));
            const u: u32 = @bitCast(@as(i32, @intCast(rel)));
            v = 0x10000000 | ((u & 3) << 29) | (((u >> 2) & 0x7ffff) << 5) | 10;
        }
        dst[0] = @truncate(v);
        dst[1] = @truncate(v >> 8);
        dst[2] = @truncate(v >> 16);
        dst[3] = @truncate(v >> 24);
    }
}

const RegexJitInfo = struct { framesize: usize = 0, epi_off: usize = 0, func_len: usize = 0 };
fn emitRegex(re: *RegexImpl, arch: c_int, out: *abi.Buf, info: ?*RegexJitInfo) c_int {
    var e: REmit = .{ .re = re, .out = out, .base = out.len, .arch = arch };
    defer c.free(e.fix);
    defer c.free(e.label_offs);
    e.ncaps = 2 * (re.ngroups + 1);
    e.entry_size = 16 + 8 * e.ncaps + 8 * re.nloops;
    e.bt_cap = 0;
    e.framesize = if (arch == 1) (56 + 8 * re.nloops + 15) & ~@as(usize, 15) else (8 * (re.nloops + 4) + 15) & ~@as(usize, 15);
    e.offsets = @ptrCast(@alignCast(c.calloc(re.nnfa, @sizeOf(usize)) orelse return abi.ERR_OOM));
    defer c.free(e.offsets);
    if (arch == 1) {
        emitRegexX86(&e);
    } else if (arch == 2) {
        emitRegexArm64(&e);
    } else {
        return abi.ERR_UNSUPPORTED;
    }
    if (e.err != abi.OK) {
        out.len = e.base;
        return e.err;
    }
    if (info) |inf| inf.* = .{ .framesize = e.framesize, .epi_off = e.epi_off, .func_len = e.func_len };
    return e.err;
}

fn regexPut32(dst: [*]u8, v: u32) void {
    dst[0] = @truncate(v);
    dst[1] = @truncate(v >> 8);
    dst[2] = @truncate(v >> 16);
    dst[3] = @truncate(v >> 24);
}
fn regexArm64AllocLen(framesize: usize) usize {
    const i = framesize / 16;
    if (i < 32) return 1;
    if (i < 2048) return 2;
    return 4;
}
fn regexArm64WriteAlloc(dst: [*]u8, framesize: usize) usize {
    const i = framesize / 16;
    if (i < 32) {
        dst[0] = @intCast(i);
        return 1;
    }
    if (i < 2048) {
        dst[0] = @intCast(0xc0 | (i >> 8));
        dst[1] = @truncate(i);
        return 2;
    }
    dst[0] = 0xe0;
    dst[1] = @truncate(i >> 16);
    dst[2] = @truncate(i >> 8);
    dst[3] = @truncate(i);
    return 4;
}
fn regexArm64Extra(framesize: usize) usize {
    if (framesize <= 4095) return 0;
    if (framesize % 4096 == 0 and framesize / 4096 <= 4095) return 0;
    var count: usize = 1;
    var shift: usize = 16;
    while (shift < 64) : (shift += 16) {
        if (((framesize >> @intCast(shift)) & 0xffff) != 0) count += 1;
    }
    return count;
}
fn allocExecRegex(code: [*]const u8, len: usize, re: *RegexImpl, arch: c_int, info: RegexJitInfo, out_size: *usize) ?*anyopaque {
    if (comptime is_windows_x64) {
        if (arch == 1 and info.func_len > 0 and info.func_len <= 0x7fffffff and info.framesize % 8 == 0) {
            const alloc_slots: usize = if (info.framesize / 8 <= 0xffff) 2 else 3;
            const ncodes: usize = alloc_slots + 6;
            const unwind_len: usize = 4 + ((ncodes + 1) & ~@as(usize, 1)) * 2;
            const trailer_off: usize = (len + 3) & ~@as(usize, 3);
            const table_off: usize = trailer_off + unwind_len;
            const total: usize = table_off + 12;
            const page: usize = 4096;
            const size: usize = ((total + page - 1) / page) * page;
            const mem = VirtualAlloc(null, size, 0x3000, 0x04) orelse return allocExecRaw(code, len, out_size);
            _ = c.memcpy(mem, code, len);
            const base: [*]u8 = @ptrCast(mem);
            const uw: [*]u8 = base + trailer_off;
            uw[0] = 1;
            uw[1] = 20;
            uw[2] = @intCast(ncodes);
            uw[3] = 0;
            var ci: usize = 0;
            const putCode = struct {
                fn f(uw_: [*]u8, idx: *usize, off: u8, op: u8, info_: u8) void {
                    uw_[4 + idx.* * 2] = off;
                    uw_[4 + idx.* * 2 + 1] = op | (info_ << 4);
                    idx.* += 1;
                }
            }.f;
            if (alloc_slots == 2) {
                putCode(uw, &ci, 20, 1, 0);
                const v: u16 = @intCast(info.framesize / 8);
                uw[4 + ci * 2] = @truncate(v);
                uw[4 + ci * 2 + 1] = @truncate(v >> 8);
                ci += 1;
            } else {
                putCode(uw, &ci, 20, 1, 1);
                regexPut32(uw + 4 + ci * 2, @intCast(info.framesize));
                ci += 2;
            }
            putCode(uw, &ci, 10, 0, 5);
            putCode(uw, &ci, 9, 0, 15);
            putCode(uw, &ci, 7, 0, 14);
            putCode(uw, &ci, 5, 0, 13);
            putCode(uw, &ci, 3, 0, 12);
            putCode(uw, &ci, 1, 0, 3);
            while (ci < ((ncodes + 1) & ~@as(usize, 1))) : (ci += 1) {
                uw[4 + ci * 2] = 0;
                uw[4 + ci * 2 + 1] = 0;
            }
            regexPut32(base + table_off, 0);
            regexPut32(base + table_off + 4, @intCast(info.func_len));
            regexPut32(base + table_off + 8, @intCast(trailer_off));
            var old_protect: u32 = 0;
            if (VirtualProtect(mem, size, 0x20, &old_protect) == 0) {
                _ = VirtualFree(mem, 0, 0x8000);
                return allocExecRaw(code, len, out_size);
            }
            flushIcache(mem, len);
            const table: ?*anyopaque = @ptrCast(base + table_off);
            if (RtlAddFunctionTable(table, 1, @intFromPtr(mem)) == 0) {
                _ = VirtualFree(mem, 0, 0x8000);
                return allocExecRaw(code, len, out_size);
            }
            re.win_table = table;
            out_size.* = size;
            return mem;
        }
    }
    if (comptime is_windows_arm64) {
        if (arch == 2 and info.func_len > 0 and info.func_len % 4 == 0 and info.func_len / 4 < 262144 and info.framesize % 16 == 0 and info.framesize / 16 <= 0xffffff) {
            const extra = regexArm64Extra(info.framesize);
            const alloc_len = regexArm64AllocLen(info.framesize);
            const pro_codes = alloc_len + extra + 10;
            const epi_codes = extra + alloc_len + 9;
            const codes = pro_codes + epi_codes;
            const code_words = (codes + 3) / 4;
            const xlen: usize = 4 + 4 + code_words * 4;
            const trailer_off: usize = (len + 3) & ~@as(usize, 3);
            const table_off: usize = (trailer_off + xlen + 3) & ~@as(usize, 3);
            const total: usize = table_off + 8;
            const page: usize = 4096;
            const size: usize = ((total + page - 1) / page) * page;
            const mem = VirtualAlloc(null, size, 0x3000, 0x04) orelse return allocExecRaw(code, len, out_size);
            _ = c.memcpy(mem, code, len);
            const base: [*]u8 = @ptrCast(mem);
            const xd: [*]u8 = base + trailer_off;
            var header: u32 = @intCast(info.func_len / 4);
            header |= @as(u32, 1) << 22;
            header |= @as(u32, @intCast(code_words)) << 27;
            regexPut32(xd, header);
            const scope: u32 = @as(u32, @intCast(info.epi_off / 4)) | (@as(u32, @intCast(pro_codes)) << 22);
            regexPut32(xd + 4, scope);
            var ci: usize = 8;
            ci += regexArm64WriteAlloc(xd + ci, info.framesize);
            var e: usize = 0;
            while (e < extra) : (e += 1) {
                xd[ci] = 0xe3;
                ci += 1;
            }
            const pro_tail = [_]u8{ 0xcd, 0x81, 0xcd, 0x01, 0xcc, 0x81, 0x22, 0xe1, 0x81, 0xe4 };
            for (pro_tail) |b| {
                xd[ci] = b;
                ci += 1;
            }
            e = 0;
            while (e < extra) : (e += 1) {
                xd[ci] = 0xe3;
                ci += 1;
            }
            ci += regexArm64WriteAlloc(xd + ci, info.framesize);
            const epi_tail = [_]u8{ 0xcd, 0x81, 0xcd, 0x01, 0xcc, 0x81, 0x22, 0x81, 0xe4 };
            for (epi_tail) |b| {
                xd[ci] = b;
                ci += 1;
            }
            while (ci < xlen) : (ci += 1) xd[ci] = 0xe3;
            regexPut32(base + table_off, 0);
            regexPut32(base + table_off + 4, @intCast(trailer_off));
            var old_protect: u32 = 0;
            if (VirtualProtect(mem, size, 0x20, &old_protect) == 0) {
                _ = VirtualFree(mem, 0, 0x8000);
                return allocExecRaw(code, len, out_size);
            }
            flushIcache(mem, len);
            const table: ?*anyopaque = @ptrCast(base + table_off);
            if (RtlAddFunctionTable(table, 1, @intFromPtr(mem)) == 0) {
                _ = VirtualFree(mem, 0, 0x8000);
                return allocExecRaw(code, len, out_size);
            }
            re.win_table = table;
            out_size.* = size;
            return mem;
        }
    }
    return allocExecRaw(code, len, out_size);
}

fn freeRegex(re: *RegexImpl) void {
    c.free(re.pattern);
    if (re.ast) |ast| {
        var i: usize = 0;
        while (i < re.nast) : (i += 1) c.free(ast[i].name);
    }
    c.free(re.ast);
    if (re.group_names) |names| {
        var i: usize = 0;
        while (i < re.group_names_cap) : (i += 1) c.free(names[i]);
        c.free(@ptrCast(names));
    }
    c.free(re.classes);
    c.free(re.nfa);
    if (comptime is_windows_x64 or is_windows_arm64) {
        if (re.win_table) |table| _ = RtlDeleteFunctionTable(table);
    }
    freeExecRaw(re.jit_mem, re.jit_mem_size);
    c.free(re);
}

export fn if_regex_compile(pattern: ?[*:0]const u8, out: ?*?*anyopaque, err: ?[*]u8, errcap: usize) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    const pat = pattern orelse return abi.ERR_INVALID;
    const len = abi.c.strlen(pat);
    if (len > 4096) {
        abi.setErr(err, errcap, "pattern too long");
        return abi.ERR_INVALID;
    }
    const raw = c.calloc(1, @sizeOf(RegexImpl)) orelse return abi.ERR_OOM;
    const re: *RegexImpl = @ptrCast(@alignCast(raw));
    re.pattern = abi.dupeZ(pat);
    if (re.pattern == null) {
        freeRegex(re);
        return abi.ERR_OOM;
    }
    var parser: Parser = .{ .re = re, .pat = pat, .len = len };
    re.root = parseAlt(&parser);
    if (parser.err == abi.OK and parser.pos != len) parser.err = abi.ERR_PARSE;
    if (parser.err != abi.OK) {
        abi.setErr(err, errcap, if (parser.err == abi.ERR_UNSUPPORTED) "unsupported regex construct" else "regex parse error");
        freeRegex(re);
        return parser.err;
    }
    const rc = buildNfa(re);
    if (rc != abi.OK) {
        abi.setErr(err, errcap, "regex too large");
        freeRegex(re);
        return rc;
    }
    computeFirstSet(re);
    re.id = regexNewId();
    re.refs = 1;
    regexRegistryLock();
    re.next = regex_registry_reg.slot(re).*;
    regex_registry_reg.slot(re).* = re;
    regex_registry_reg.noteInsert();
    regexRegistryUnlock();
    o.* = re;
    return abi.OK;
}

export fn if_regex_destroy(re_in: ?*anyopaque) void {
    const ptr = re_in orelse return;
    regexRegistryLock();
    var cur = regex_registry_reg.slot(ptr).*;
    var found: ?*RegexImpl = null;
    while (cur) |re| : (cur = re.next) {
        if (@as(*anyopaque, @ptrCast(re)) == ptr) {
            found = re;
            break;
        }
    }
    const re = found orelse {
        regexRegistryUnlock();
        return;
    };
    const claimed = !re.dead;
    re.dead = true;
    if (claimed) re.refs +|= 1;
    regexRegistryUnlock();
    if (claimed) {
        if (!regexRelease(re)) _ = regexRelease(re);
    }
}

export fn if_regex_ngroups(re_in: ?*const anyopaque) usize {
    const re = regexAcquire(re_in) orelse return 0;
    defer _ = regexRelease(re);
    return re.ngroups;
}

export fn if_regex_nfa_size(re_in: ?*const anyopaque) usize {
    const re = regexAcquire(re_in) orelse return 0;
    defer _ = regexRelease(re);
    return re.nnfa;
}

export fn if_regex_group_name(re_in: ?*const anyopaque, group: usize) ?[*:0]const u8 {
    const re = regexAcquire(re_in) orelse return null;
    defer _ = regexRelease(re);
    if (re.group_names == null or group >= re.group_names_cap) return null;
    return re.group_names.?[group];
}
export fn if_regex_group_index(re_in: ?*const anyopaque, name: ?[*:0]const u8) c_int {
    const re = regexAcquire(re_in) orelse return -1;
    defer _ = regexRelease(re);
    const nm = name orelse return -1;
    return findGroup(re, nm);
}
export fn if_regex_has_complex(re_in: ?*const anyopaque) bool {
    const re = regexAcquire(re_in) orelse return false;
    defer _ = regexRelease(re);
    return re.has_complex;
}
export fn if_regex_match_interp(re_in: ?*anyopaque, s: ?[*]const u8, len: usize, caps: ?[*]usize, caps_cap: usize) c_int {
    const re = regexAcquire(re_in) orelse return abi.ERR_INVALID;
    defer _ = regexRelease(re);
    const str = s orelse return abi.ERR_INVALID;
    const cp = caps orelse return abi.ERR_INVALID;
    if (caps_cap < 2 * (re.ngroups + 1)) return abi.ERR_INVALID;
    if (len > 65536) return abi.ERR_INVALID;
    return matchSearch(re, str, len, cp, null);
}

export fn if_regex_jit_emit(re_in: ?*anyopaque, arch: c_int, out: ?*abi.Buf) c_int {
    const re = regexAcquire(re_in) orelse return abi.ERR_INVALID;
    defer _ = regexRelease(re);
    const o = out orelse return abi.ERR_INVALID;
    return emitRegex(re, arch, o, null);
}

fn regexHostArch() c_int {
    if (builtin.cpu.arch == .x86_64) return 1;
    if (builtin.cpu.arch == .aarch64) return 2;
    return 0;
}

fn regexJitCompileInternal(re: *RegexImpl) c_int {
    regexLock(re);
    defer regexUnlock(re);
    if (re.jit_mem != null) return abi.OK;
    const arch = regexHostArch();
    if (arch == 0) return abi.ERR_UNSUPPORTED;
    var code: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    var info: RegexJitInfo = .{};
    const rc = emitRegex(re, arch, &code, &info);
    if (rc != abi.OK) {
        c.free(code.data);
        return rc;
    }
    const data = code.data orelse return abi.ERR_OOM;
    var size: usize = 0;
    const mem = allocExecRegex(data, code.len, re, arch, info, &size) orelse {
        c.free(code.data);
        return abi.ERR_UNSUPPORTED;
    };
    c.free(code.data);
    re.jit_mem = mem;
    re.jit_mem_size = size;
    re.jit_arch = arch;
    return abi.OK;
}
export fn if_regex_jit_compile(re_in: ?*anyopaque) c_int {
    const re = regexAcquire(re_in) orelse return abi.ERR_INVALID;
    defer _ = regexRelease(re);
    return regexJitCompileInternal(re);
}
extern "kernel32" fn CreateThread(attrs: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, id: ?*u32) ?*anyopaque;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
fn regexBgRun(re: *RegexImpl) void {
    re.bg_rc = regexJitCompileInternal(re);
    @atomicStore(u32, &re.bg_state, 2, .release);
    _ = regexRelease(re);
}
fn regexBgMain(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    regexBgRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn regexBgMainWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    regexBgRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}

export fn if_regex_jit_native(re_in: ?*const anyopaque) bool {
    const re = regexAcquire(re_in) orelse return false;
    defer _ = regexRelease(re);
    regexLock(re);
    defer regexUnlock(re);
    return re.jit_mem != null;
}
export fn if_regex_match_jit(re_in: ?*anyopaque, s: ?[*]const u8, len: usize, caps: ?[*]usize, caps_cap: usize) c_int {
    const re = regexAcquire(re_in) orelse return abi.ERR_INVALID;
    defer _ = regexRelease(re);
    const str = s orelse return abi.ERR_INVALID;
    const cp = caps orelse return abi.ERR_INVALID;
    if (caps_cap < 2 * (re.ngroups + 1)) return abi.ERR_INVALID;
    if (len > 65536) return abi.ERR_INVALID;
    const rc = regexJitCompileInternal(re);
    if (rc == abi.ERR_UNSUPPORTED) return matchSearch(re, str, len, cp, null);
    if (rc != abi.OK) return rc;
    regexLock(re);
    const mem = re.jit_mem;
    regexUnlock(re);
    return matchSearch(re, str, len, cp, mem);
}
