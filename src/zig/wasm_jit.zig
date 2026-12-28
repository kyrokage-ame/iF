const builtin = @import("builtin");
const abi = @import("abi.zig");
const wasm = @import("wasm.zig");
const c = abi.c;
extern "c" fn mmap(addr: ?*anyopaque, len: usize, prot: c_int, flags: c_int, fd: c_int, off: i64) ?*anyopaque;
extern "c" fn mprotect(addr: ?*anyopaque, len: usize, prot: c_int) c_int;
extern "c" fn munmap(addr: ?*anyopaque, len: usize) c_int;
extern "c" fn sysconf(name: c_int) c_long;
extern "kernel32" fn VirtualAlloc(addr: ?*anyopaque, size: usize, alloc_type: u32, protect: u32) ?*anyopaque;
extern "kernel32" fn VirtualProtect(addr: ?*anyopaque, size: usize, new_protect: u32, old_protect: *u32) c_int;
extern "kernel32" fn VirtualFree(addr: ?*anyopaque, size: usize, free_type: u32) c_int;
extern "kernel32" fn GetCurrentProcess() ?*anyopaque;
extern "kernel32" fn FlushInstructionCache(process: ?*anyopaque, addr: ?*const anyopaque, size: usize) c_int;
extern "kernel32" fn RtlAddFunctionTable(table: ?*anyopaque, count: u32, base: usize) c_int;
extern "kernel32" fn RtlDeleteFunctionTable(table: ?*anyopaque) c_int;
const is_windows_x64 = builtin.os.tag == .windows and builtin.cpu.arch == .x86_64;
const is_windows_arm64 = builtin.os.tag == .windows and builtin.cpu.arch == .aarch64;
const WasmJitMeta = struct { frame: u32 = 0, epi_off: u32 = 0, arch: u8 = 0 };
extern "c" fn dlsym(handle: ?*anyopaque, symbol: [*:0]const u8) ?*anyopaque;
const JitWriteProtectFn = *const fn (c_int) callconv(.c) void;
var jit_write_protect_state: u32 = 0;
var jit_write_protect_addr: usize = 0;
fn jitWriteProtectFn() ?JitWriteProtectFn {
    if (comptime !(builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos)) return null;
    while (true) {
        const state = @atomicLoad(u32, &jit_write_protect_state, .acquire);
        if (state == 2) {
            const addr = @atomicLoad(usize, &jit_write_protect_addr, .acquire);
            if (addr == 0) return null;
            return @ptrFromInt(addr);
        }
        if (state == 0 and @cmpxchgStrong(u32, &jit_write_protect_state, 0, 1, .acq_rel, .acquire) == null) {
            const rtld_default: ?*anyopaque = @ptrFromInt(@as(usize, @bitCast(@as(isize, -2))));
            const p = dlsym(rtld_default, "pthread_jit_write_protect_np");
            @atomicStore(usize, &jit_write_protect_addr, @intFromPtr(p), .release);
            @atomicStore(u32, &jit_write_protect_state, 2, .release);
        } else {
            _ = sched_yield();
        }
    }
}
fn jitWriteProtectAvailable() bool {
    return jitWriteProtectFn() != null;
}
fn jitWriteProtect(enabled: c_int) void {
    if (jitWriteProtectFn()) |f| f(enabled);
}
extern "c" fn sys_icache_invalidate(start: ?*anyopaque, len: usize) void;
extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_join(thread: usize, retval: ?*?*anyopaque) c_int;
extern "c" fn sched_yield() c_int;
extern "kernel32" fn CreateThread(attr: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, thread_id: ?*u32) ?*anyopaque;
extern "kernel32" fn WaitForSingleObject(handle: ?*anyopaque, ms: u32) u32;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
extern "kernel32" fn Sleep(ms: u32) void;
const Env = extern struct {
    inst: *wasm.Instance,
    trap: u32 = 0,
    pad: u32 = 0,
    mem_data_ptr: ?*?[*]u8 = null,
    mem_len_ptr: ?*u64 = null,
    globals_ptr: ?[*]wasm.V = null,
    call_helper: ?*const fn (*Env, [*]u64, [*]u64, [*]u64, [*]u64) callconv(.c) c_int = null,
    indirect_helper: ?*const fn (*Env, [*]u64, [*]u64, [*]u64, [*]u64) callconv(.c) c_int = null,
    grow_helper: ?*const fn (*Env, u64, u64) callconv(.c) i64 = null,
    intrinsic_helper: ?*const fn (*Env, u32, u64, u64) callconv(.c) u64 = null,
    generic_helper: ?*const fn (*Env, u32, u32) callconv(.c) c_int = null,
    throw_helper: ?*const fn (*Env, u32, [*]u64, [*]u64, u32) callconv(.c) c_int = null,
    catch_helper: ?*const fn (*Env, u32, u32, [*]u64, [*]u64, u32) callconv(.c) c_int = null,
    cast_helper: ?*const fn (*Env, u64, u64) callconv(.c) c_int = null,
    scratch: [4]u64 = @splat(0),
    stack_lo: ?[*]u64 = null,
    stack_hi: ?[*]u64 = null,
    frame_ptr: usize = 0,
    func_idx: u32 = 0,
    pad2: u32 = 0,
    osr_pc: u32 = 0,
    osr_sp: u32 = 0,
    exc_saved: [256]u64 = @splat(0),
    exc_saved_valid: [4]u64 = @splat(0),
    memset_fn: ?*const fn (?*anyopaque, c_int, usize) callconv(.c) ?*anyopaque = null,
    memmove_fn: ?*const fn (?*anyopaque, ?*const anyopaque, usize) callconv(.c) ?*anyopaque = null,
    table_grow_helper: ?*const fn (*Env, u64, u64, u64, u64) callconv(.c) u64 = null,
    atomic_helper: ?*const fn (*Env, u64, u64, u64) callconv(.c) i64 = null,
    gc_alloc_helper: ?*const fn (*Env, u64, u64) callconv(.c) u64 = null,
    funcs_ptr: ?[*]wasm.Func = null,
    table_helper: ?*const fn (*Env, u32, u32) callconv(.c) c_int = null,
    calloc_fn: ?*const fn (usize, usize) callconv(.c) ?*anyopaque = null,
    free_fn: ?*const fn (?*anyopaque) callconv(.c) void = null,
    fuel_ptr: ?*u64 = null,
};
const JitFn = *const fn ([*]u64, [*]u64, *Env) callconv(.c) u64;
const TRAP_VARIANT_CAST: u32 = 1 << 16;
const TRAP_VARIANT_UNALIGNED: u32 = 2 << 16;
const TRAP_VARIANT_TABLE: u32 = 3 << 16;
fn hostArch() u8 {
    if (builtin.cpu.arch == .x86_64) return 1;
    if (builtin.cpu.arch == .aarch64) return 2;
    return 0;
}
const FEAT_FMA: u8 = 1;
const FEAT_POPCNT: u8 = 2;
var host_features_cache: u32 = 0xffffffff;
fn hostFeatures() u8 {
    const cached = @atomicLoad(u32, &host_features_cache, .seq_cst);
    if (cached != 0xffffffff) return @truncate(cached);
    var feats: u8 = 0;
    if (comptime builtin.cpu.arch == .aarch64) {
        feats = FEAT_FMA;
    } else if (comptime builtin.cpu.arch == .x86_64) {
        const max_leaf = asm volatile ("cpuid"
            : [eax] "={eax}" (-> u32),
            : [leaf] "{eax}" (@as(u32, 0)),
              [sub] "{ecx}" (@as(u32, 0)),
            : .{ .ebx = true, .ecx = true, .edx = true });
        if (max_leaf >= 1) {
            const ecx = asm volatile ("cpuid"
                : [ecx] "={ecx}" (-> u32),
                : [leaf] "{eax}" (@as(u32, 1)),
                  [sub] "{ecx}" (@as(u32, 0)),
                : .{ .eax = true, .ebx = true, .edx = true });
            if (ecx & (1 << 23) != 0) feats |= FEAT_POPCNT;
            if (ecx & (1 << 12) != 0 and ecx & (1 << 27) != 0 and ecx & (1 << 28) != 0) {
                const xcr0 = asm volatile ("xgetbv"
                    : [eax] "={eax}" (-> u32),
                    : [idx] "{ecx}" (@as(u32, 0)),
                    : .{ .edx = true });
                if (xcr0 & 0x6 == 0x6) feats |= FEAT_FMA;
            }
        }
    }
    @atomicStore(u32, &host_features_cache, feats, .seq_cst);
    return feats;
}
export fn if_wasm_jit_arch() [*:0]const u8 {
    return switch (hostArch()) {
        1 => "x86_64",
        2 => "arm64",
        else => "unsupported",
    };
}
fn pageSize() usize {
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
fn mapAnonFlag() c_int {
    if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos or builtin.os.tag == .freebsd or builtin.os.tag == .netbsd or builtin.os.tag == .openbsd) return 0x1000;
    return 0x20;
}
fn flushIcache(mem: ?*anyopaque, len: usize) void {
    if (builtin.os.tag == .windows) {
        _ = FlushInstructionCache(GetCurrentProcess(), mem, len);
    } else if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) {
        sys_icache_invalidate(mem, len);
    } else if (builtin.cpu.arch == .aarch64) {
        const start = @intFromPtr(mem.?);
        const end = start + len;
        const ctr = asm volatile ("mrs %[r], ctr_el0"
            : [r] "=r" (-> u64),
        );
        const dline: usize = @as(usize, 4) << @intCast((ctr >> 16) & 0xf);
        const iline: usize = @as(usize, 4) << @intCast(ctr & 0xf);
        var p = start & ~(dline - 1);
        while (p < end) : (p += dline) {
            asm volatile ("dc cvau, %[p]" :: [p] "r" (p) : .{ .memory = true });
        }
        asm volatile ("dsb ish" ::: .{ .memory = true });
        p = start & ~(iline - 1);
        while (p < end) : (p += iline) {
            asm volatile ("ic ivau, %[p]" :: [p] "r" (p) : .{ .memory = true });
        }
        asm volatile ("dsb ish" ::: .{ .memory = true });
        asm volatile ("isb" ::: .{ .memory = true });
    }
}
fn wasmPut32(dst: [*]u8, v: u32) void {
    dst[0] = @truncate(v);
    dst[1] = @truncate(v >> 8);
    dst[2] = @truncate(v >> 16);
    dst[3] = @truncate(v >> 24);
}
fn wasmArm64AllocLen(frame: usize) usize {
    const i = frame / 16;
    if (i < 32) return 1;
    if (i < 2048) return 2;
    return 4;
}
fn wasmArm64WriteAlloc(dst: [*]u8, frame: usize) usize {
    const i = frame / 16;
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
fn wasmArm64Extra(frame: usize) usize {
    if (frame <= 4095) return 0;
    var count: usize = 1;
    var shift: usize = 16;
    while (shift < 64) : (shift += 16) {
        if (((frame >> @intCast(shift)) & 0xffff) != 0) count += 1;
    }
    return count;
}
fn allocExecWinUnwind(code: [*]const u8, len: usize, entry: *wasm.JitEntry, meta: WasmJitMeta) bool {
    var xlen: usize = 0;
    var table_len: usize = 0;
    if (comptime is_windows_x64) {
        if (meta.arch != 1 or meta.frame == 0 or meta.frame % 8 != 0 or len > 0x7fffffff) return false;
        const alloc_slots: usize = if (meta.frame / 8 <= 0xffff) 2 else 3;
        const ncodes: usize = alloc_slots + 7;
        xlen = 4 + ((ncodes + 1) & ~@as(usize, 1)) * 2;
        table_len = 12;
    } else if (comptime is_windows_arm64) {
        if (meta.arch != 2 or meta.frame == 0 or meta.frame % 16 != 0 or meta.frame / 16 > 0xffffff or len % 4 != 0 or len / 4 >= 262144) return false;
        if (meta.epi_off == 0 or meta.epi_off % 4 != 0 or meta.epi_off >= len) return false;
        const extra = wasmArm64Extra(meta.frame);
        const alloc_len = wasmArm64AllocLen(meta.frame);
        const codes = (alloc_len + extra + 6) + (extra + alloc_len + 5);
        xlen = 4 + 4 + ((codes + 3) / 4) * 4;
        table_len = 8;
    } else {
        return false;
    }
    const trailer_off: usize = (len + 3) & ~@as(usize, 3);
    const table_off: usize = (trailer_off + xlen + 3) & ~@as(usize, 3);
    const footer_off: usize = table_off + table_len;
    const total: usize = footer_off + 16;
    const mem = VirtualAlloc(null, total, 0x3000, 0x04) orelse return false;
    _ = c.memcpy(mem, code, len);
    const base: [*]u8 = @ptrCast(mem);
    if (comptime is_windows_x64) {
        const alloc_slots: usize = if (meta.frame / 8 <= 0xffff) 2 else 3;
        const ncodes: usize = alloc_slots + 7;
        const uw: [*]u8 = base + trailer_off;
        uw[0] = 1;
        uw[1] = 20;
        uw[2] = @intCast(ncodes);
        uw[3] = 0;
        var ci: usize = 0;
        const putCode = struct {
            fn f(uw_: [*]u8, idx: *usize, off: u8, op: u8, info: u8) void {
                uw_[4 + idx.* * 2] = off;
                uw_[4 + idx.* * 2 + 1] = op | (info << 4);
                idx.* += 1;
            }
        }.f;
        if (alloc_slots == 2) {
            putCode(uw, &ci, 20, 1, 0);
            const v: u16 = @intCast(meta.frame / 8);
            uw[4 + ci * 2] = @truncate(v);
            uw[4 + ci * 2 + 1] = @truncate(v >> 8);
            ci += 1;
        } else {
            putCode(uw, &ci, 20, 1, 1);
            wasmPut32(uw + 4 + ci * 2, meta.frame);
            ci += 2;
        }
        putCode(uw, &ci, 13, 0, 7);
        putCode(uw, &ci, 12, 0, 6);
        putCode(uw, &ci, 11, 0, 14);
        putCode(uw, &ci, 9, 0, 13);
        putCode(uw, &ci, 7, 0, 12);
        putCode(uw, &ci, 5, 0, 3);
        putCode(uw, &ci, 1, 0, 5);
        while (ci < ((ncodes + 1) & ~@as(usize, 1))) : (ci += 1) {
            uw[4 + ci * 2] = 0;
            uw[4 + ci * 2 + 1] = 0;
        }
        wasmPut32(base + table_off, 0);
        wasmPut32(base + table_off + 4, @intCast(len));
        wasmPut32(base + table_off + 8, @intCast(trailer_off));
    } else if (comptime is_windows_arm64) {
        const extra = wasmArm64Extra(meta.frame);
        const alloc_len = wasmArm64AllocLen(meta.frame);
        const pro_codes = alloc_len + extra + 6;
        const codes = pro_codes + extra + alloc_len + 5;
        const code_words = (codes + 3) / 4;
        const xd: [*]u8 = base + trailer_off;
        var header: u32 = @intCast(len / 4);
        header |= @as(u32, 1) << 22;
        header |= @as(u32, @intCast(code_words)) << 27;
        wasmPut32(xd, header);
        wasmPut32(xd + 4, @as(u32, @intCast(meta.epi_off / 4)) | (@as(u32, @intCast(pro_codes)) << 22));
        var ci: usize = 8;
        ci += wasmArm64WriteAlloc(xd + ci, meta.frame);
        var e: usize = 0;
        while (e < extra) : (e += 1) {
            xd[ci] = 0xe3;
            ci += 1;
        }
        const pro_tail = [_]u8{ 0xcc, 0x81, 0x22, 0xe1, 0x81, 0xe4 };
        for (pro_tail) |b| {
            xd[ci] = b;
            ci += 1;
        }
        e = 0;
        while (e < extra) : (e += 1) {
            xd[ci] = 0xe3;
            ci += 1;
        }
        ci += wasmArm64WriteAlloc(xd + ci, meta.frame);
        const epi_tail = [_]u8{ 0xcc, 0x81, 0x22, 0x81, 0xe4 };
        for (epi_tail) |b| {
            xd[ci] = b;
            ci += 1;
        }
        while (ci < xlen) : (ci += 1) xd[ci] = 0xe3;
        wasmPut32(base + table_off, 0);
        wasmPut32(base + table_off + 4, @intCast(trailer_off));
    }
    const footer: [*]u8 = base + footer_off;
    footer[0] = 'I';
    footer[1] = 'F';
    footer[2] = 'W';
    footer[3] = 'U';
    wasmPut32(footer + 4, @intCast(table_off));
    wasmPut32(footer + 8, @intCast(len));
    wasmPut32(footer + 12, 1);
    var old_protect: u32 = 0;
    if (VirtualProtect(mem, total, 0x20, &old_protect) == 0) {
        _ = VirtualFree(mem, 0, 0x8000);
        return false;
    }
    flushIcache(mem, len);
    const table: ?*anyopaque = @ptrCast(base + table_off);
    if (RtlAddFunctionTable(table, 1, @intFromPtr(mem)) == 0) {
        _ = VirtualFree(mem, 0, 0x8000);
        return false;
    }
    entry.mem = mem;
    entry.mem_size = total;
    entry.kind = 3;
    entry.code = mem;
    return true;
}
fn allocExec(code: [*]const u8, len: usize, entry: *wasm.JitEntry, meta: WasmJitMeta) bool {
    if (len == 0 or len > 0x3fffffffffffffff) return false;
    entry.code = null;
    entry.mem = null;
    entry.mem_size = 0;
    entry.kind = 0;
    if (builtin.os.tag == .windows) {
        if (allocExecWinUnwind(code, len, entry, meta)) return true;
        const mem = VirtualAlloc(null, len, 0x3000, 0x04) orelse return false;
        _ = c.memcpy(mem, code, len);
        var old_protect: u32 = 0;
        if (VirtualProtect(mem, len, 0x20, &old_protect) == 0) {
            _ = VirtualFree(mem, 0, 0x8000);
            return false;
        }
        flushIcache(mem, len);
        entry.mem = mem;
        entry.mem_size = len;
        entry.kind = 2;
        entry.code = mem;
        return true;
    }
    const page = pageSize();
    const size = ((len + page - 1) / page) * page;
    if ((builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) and jitWriteProtectAvailable()) {
        const m = mmap(null, size, 1 | 2 | 4, 0x0002 | 0x1000 | 0x0800, -1, 0);
        if (m != null and @intFromPtr(m.?) != @as(usize, @bitCast(@as(isize, -1)))) {
            jitWriteProtect(0);
            _ = c.memcpy(m, code, len);
            jitWriteProtect(1);
            flushIcache(m, len);
            entry.mem = m;
            entry.mem_size = size;
            entry.kind = 1;
            entry.code = m;
            return true;
        }
    }
    const m = mmap(null, size, 1 | 2, 0x0002 | mapAnonFlag(), -1, 0);
    if (m == null or @intFromPtr(m.?) == @as(usize, @bitCast(@as(isize, -1)))) return false;
    _ = c.memcpy(m, code, len);
    if (mprotect(m, size, 1 | 4) != 0) {
        _ = munmap(m, size);
        return false;
    }
    flushIcache(m, len);
    entry.mem = m;
    entry.mem_size = size;
    entry.kind = 0;
    entry.code = m;
    return true;
}

fn destroyEntry(entry: *wasm.JitEntry) void {
    if (entry.mem) |mem| {
        if (builtin.os.tag == .windows) {
            if (entry.kind == 3 and entry.mem_size >= 16) {
                const base: [*]const u8 = @ptrCast(mem);
                const footer: [*]const u8 = base + entry.mem_size - 16;
                if (footer[0] == 'I' and footer[1] == 'F' and footer[2] == 'W' and footer[3] == 'U') {
                    const table_off: usize = @as(usize, footer[4]) | (@as(usize, footer[5]) << 8) | (@as(usize, footer[6]) << 16) | (@as(usize, footer[7]) << 24);
                    if (table_off < entry.mem_size) {
                        const table: ?*anyopaque = @ptrCast(@constCast(base + table_off));
                        _ = RtlDeleteFunctionTable(table);
                    }
                }
            }
            _ = VirtualFree(mem, 0, 0x8000);
        } else {
            _ = munmap(mem, entry.mem_size);
        }
    }
    entry.code = null;
    entry.mem = null;
    entry.mem_size = 0;
    entry.kind = 0;
}
var probe_state: c_int = -1;
export fn if_wasm_jit_probe() c_int {
    while (true) {
        const state = @atomicLoad(c_int, &probe_state, .acquire);
        if (state >= 0) return state;
        if (state == -1 and @cmpxchgStrong(c_int, &probe_state, -1, -2, .acq_rel, .acquire) == null) break;
        _ = sched_yield();
    }
    defer {
        if (@atomicLoad(c_int, &probe_state, .acquire) == -2) {
            @atomicStore(c_int, &probe_state, 0, .release);
        }
    }
    // A win64 emitter mode exists, but it has only been statically
    // audited; keep the interpreter on Windows x64 until generated code
    // is execution-verified there. Windows arm64 shares the AAPCS64
    // argument/callee-saved layout used by the arm64 emitter.
    if (comptime builtin.os.tag == .windows and builtin.cpu.arch == .x86_64) return 0;
    const arch = hostArch();
    if (arch == 0) return 0;
    const x86_code = [_]u8{ 0xb8, 42, 0, 0, 0, 0xc3 };
    const arm_code = [_]u32{ 0xd2800540, 0xd65f03c0 };
    var entry = wasm.JitEntry{};
    const ok = if (arch == 1) allocExec(&x86_code, x86_code.len, &entry, .{}) else allocExec(@ptrCast(&arm_code), 8, &entry, .{});
    if (!ok) return 0;
    const f: *const fn () callconv(.c) u64 = @ptrCast(@alignCast(entry.code.?));
    const result = f();
    destroyEntry(&entry);
    if (result == 42) {
        @atomicStore(c_int, &probe_state, 1, .release);
        return 1;
    }
    return 0;
}
fn callHelper(env: *Env, args_lo: [*]u64, args_hi: [*]u64, results_lo: [*]u64, results_hi: [*]u64) callconv(.c) c_int {
    const inst = env.inst;
    const m = inst.module;
    const func_idx: u32 = @truncate(env.scratch[0]);
    if (func_idx >= m.nfuncs or m.funcs == null or m.types == null or m.funcs.?[func_idx].type_idx >= m.ntypes) {
        env.trap = wasm.TRAP_TYPE_MISMATCH;
        return wasm.ERR_TRAP;
    }
    const ft = m.types.?[m.funcs.?[func_idx].type_idx];
    if (ft.nparams > 256 or ft.nresults > 256) {
        env.trap = wasm.TRAP_STACK_OVERFLOW;
        return wasm.ERR_TRAP;
    }
    var vargs_local: [32]wasm.V = undefined;
    var vresults_local: [32]wasm.V = undefined;
    var vargs_heap: ?[*]wasm.V = null;
    var vresults_heap: ?[*]wasm.V = null;
    const vargs: [*]wasm.V = if (ft.nparams <= vargs_local.len) &vargs_local else blk: {
        const q = wasm.allocArray(wasm.V, ft.nparams) orelse {
            env.trap = wasm.TRAP_STACK_OVERFLOW;
            return wasm.ERR_TRAP;
        };
        vargs_heap = q;
        break :blk q;
    };
    defer if (vargs_heap) |q| c.free(q);
    const vresults: [*]wasm.V = if (ft.nresults <= vresults_local.len) &vresults_local else blk: {
        const q = wasm.allocArray(wasm.V, ft.nresults) orelse {
            env.trap = wasm.TRAP_STACK_OVERFLOW;
            return wasm.ERR_TRAP;
        };
        vresults_heap = q;
        break :blk q;
    };
    defer if (vresults_heap) |q| c.free(q);
    for (0..ft.nparams) |i| vargs[i] = .{ .lo = args_lo[i], .hi = args_hi[i] };
    var gc_root = wasm.GcRoot{ .v1 = vargs, .n1 = ft.nparams, .v2 = vresults, .cap2 = ft.nresults, .v1_types = ft.params, .v1_heaps = ft.params_heap, .v2_types = ft.results, .v2_heaps = ft.results_heap };
    wasm.gcPushRoot(inst, &gc_root);
    var rc: c_int = undefined;
    if (!m.has_elem_exprs and m.funcs.?[func_idx].import_idx < 0 and inst.jit_entries != null and inst.jit_entries.?[func_idx].code != null) {
        if (inst.depth >= 1024) {
            rc = wasm.setTrap(inst, wasm.TRAP_STACK_OVERFLOW, wasm.trapMsg(wasm.TRAP_STACK_OVERFLOW));
        } else {
            wasm.syncSharedMemories(inst);
            inst.depth += 1;
            wasm.jitInvokeBegin(inst);
            rc = jitInvoke(inst, func_idx, vargs, ft.nparams, vresults, ft.nresults);
            wasm.jitInvokeEnd(inst);
            inst.depth -= 1;
        }
    } else {
        rc = wasm.callFunc(inst, func_idx, vargs, ft.nparams, vresults, ft.nresults);
    }
    wasm.gcPopRoot(inst, &gc_root);
    if (rc == wasm.ERR_EXCEPTION) {
        env.trap = wasm.TRAP_EXCEPTION;
        return rc;
    }
    if (rc != wasm.OK) {
        env.trap = if (inst.trap_code != 0) inst.trap_code else wasm.TRAP_HOST;
        return rc;
    }
    for (0..ft.nresults) |i| {
        results_lo[i] = vresults[i].lo;
        results_hi[i] = vresults[i].hi;
    }
    return wasm.OK;
}
fn indirectHelper(env: *Env, args_lo: [*]u64, args_hi: [*]u64, results_lo: [*]u64, results_hi: [*]u64) callconv(.c) c_int {
    const inst = env.inst;
    const m = inst.module;
    const elem_idx: u64 = env.scratch[0];
    const type_idx: u32 = @truncate(env.scratch[1]);
    const table_idx: u32 = @truncate(env.scratch[2]);
    const is_ref = env.scratch[3] != 0;
    var callee_idx: u32 = 0;
    if (is_ref) {
        const ref = env.scratch[0];
        const fi = wasm.funcRefIndexBits(ref) orelse {
            env.trap = wasm.TRAP_NULL_REF;
            _ = wasm.setTrap(inst, wasm.TRAP_NULL_REF, wasm.trapMsg(wasm.TRAP_NULL_REF));
            return wasm.ERR_TRAP;
        };
        if (fi >= m.nfuncs) {
            env.trap = wasm.TRAP_NULL_REF;
            _ = wasm.setTrap(inst, wasm.TRAP_NULL_REF, wasm.trapMsg(wasm.TRAP_NULL_REF));
            return wasm.ERR_TRAP;
        }
        callee_idx = fi;
    } else {
        if (table_idx >= m.ntables or type_idx >= m.ntypes or elem_idx >= inst.table_len.?[table_idx]) {
            env.trap = wasm.TRAP_OOB;
            _ = wasm.setTrap(inst, wasm.TRAP_OOB, "undefined element: out of bounds table access");
            return wasm.ERR_TRAP;
        }
        const ref = wasm.tableGet(inst, table_idx, elem_idx);
        const fi = wasm.funcRefIndexBits(ref.lo) orelse {
            env.trap = wasm.TRAP_NULL_REF;
            _ = wasm.setTrap(inst, wasm.TRAP_NULL_REF, wasm.trapMsg(wasm.TRAP_NULL_REF));
            return wasm.ERR_TRAP;
        };
        if (fi >= m.nfuncs) {
            env.trap = wasm.TRAP_NULL_REF;
            _ = wasm.setTrap(inst, wasm.TRAP_NULL_REF, wasm.trapMsg(wasm.TRAP_NULL_REF));
            return wasm.ERR_TRAP;
        }
        callee_idx = fi;
    }
    if (type_idx >= m.ntypes) {
        env.trap = wasm.TRAP_TYPE_MISMATCH;
        return wasm.ERR_TRAP;
    }
    const callee_type = m.funcs.?[callee_idx].type_idx;
    if (!wasm.valSubtype(m, wasm.VT_FUNCREF, @intCast(callee_type), wasm.VT_FUNCREF, @intCast(type_idx))) {
        const expected = m.types.?[type_idx];
        const actual = m.types.?[callee_type];
        var same = expected.nparams == actual.nparams and expected.nresults == actual.nresults;
        if (same) {
            for (0..expected.nparams) |i| {
                const eh: i32 = if (expected.params_heap) |h| h[i] else -1;
                const ah: i32 = if (actual.params_heap) |h| h[i] else -1;
                if (!wasm.valSubtype(m, expected.params.?[i], eh, actual.params.?[i], ah)) same = false;
            }
            for (0..expected.nresults) |i| {
                const eh: i32 = if (expected.results_heap) |h| h[i] else -1;
                const ah: i32 = if (actual.results_heap) |h| h[i] else -1;
                if (!wasm.valSubtype(m, actual.results.?[i], ah, expected.results.?[i], eh)) same = false;
            }
        }
        if (!same) {
            env.trap = wasm.TRAP_TYPE_MISMATCH;
            _ = wasm.setTrap(inst, wasm.TRAP_TYPE_MISMATCH, wasm.trapMsg(wasm.TRAP_TYPE_MISMATCH));
            return wasm.ERR_TRAP;
        }
    }
    env.scratch[0] = callee_idx;
    return callHelper(env, args_lo, args_hi, results_lo, results_hi);
}
fn genericHelper(env: *Env, pc: u32, sp_in: u32) callconv(.c) c_int {
    const inst = env.inst;
    const m = inst.module;
    if (env.func_idx >= m.nfuncs or env.stack_lo == null or env.stack_hi == null) {
        env.trap = wasm.TRAP_UNREACHABLE;
        return wasm.ERR_TRAP;
    }
    const func = &m.funcs.?[env.func_idx];
    if (pc >= func.ncode) {
        env.trap = wasm.TRAP_UNREACHABLE;
        return wasm.ERR_TRAP;
    }
    const ins = func.code.?[pc];
    const cap: usize = @as(usize, func.max_stack) + 64;
    const alloc_cap: usize = cap + 256;
    if (sp_in > cap) {
        env.trap = wasm.TRAP_STACK_OVERFLOW;
        return wasm.ERR_TRAP;
    }
    var stack_local: [192]wasm.V = undefined;
    var stack_heap: ?[*]wasm.V = null;
    const stack: [*]wasm.V = if (alloc_cap <= stack_local.len) &stack_local else blk: {
        const q = wasm.allocArray(wasm.V, alloc_cap) orelse {
            env.trap = wasm.TRAP_STACK_OVERFLOW;
            return wasm.ERR_TRAP;
        };
        stack_heap = q;
        break :blk q;
    };
    defer if (stack_heap) |q| c.free(q);
    var sp: u32 = sp_in;
    for (0..sp) |i| stack[i] = .{ .lo = env.stack_lo.?[i], .hi = env.stack_hi.?[i] };
    var root_pc: u32 = pc;
    var kind_base: ?[*]const u8 = func.stack_kinds;
    var kind_offsets: ?[*]const u32 = func.stack_kind_offsets;
    if (kind_base == null or kind_offsets == null) {
        kind_base = null;
        kind_offsets = null;
    } else {
        const off = kind_offsets.?[pc];
        const next_off = kind_offsets.?[pc + 1];
        if (next_off < off or next_off - off != sp_in) {
            kind_base = null;
            kind_offsets = null;
        }
    }
    var gc_root = wasm.GcRoot{ .v2 = stack, .sp2 = &sp, .cap2 = alloc_cap, .v2_kind_base = kind_base, .v2_kind_offsets = kind_offsets, .v2_pc_ptr = &root_pc, .v2_kind_ncode = func.ncode };
    wasm.gcPushRoot(inst, &gc_root);
    var rc: c_int = wasm.OK;
    if (ins.op == 0x25) {
        if (sp < 1) {
            rc = wasm.setTrap(inst, wasm.TRAP_OOB, wasm.trapMsg(wasm.TRAP_OOB));
        } else {
            const tidx: u32 = @truncate(ins.a);
            const idx = if (tidx < m.ntables and m.tables.?[tidx].is64) stack[sp - 1].lo else stack[sp - 1].lo & 0xffffffff;
            if (tidx >= m.ntables or idx >= inst.table_len.?[tidx]) {
                rc = wasm.setTrap(inst, wasm.TRAP_OOB, wasm.trapMsg(wasm.TRAP_OOB));
            } else {
                stack[sp - 1] = wasm.tableGet(inst, tidx, idx);
            }
        }
    } else if (ins.op == 0x26) {
        if (sp < 2) {
            rc = wasm.setTrap(inst, wasm.TRAP_OOB, wasm.trapMsg(wasm.TRAP_OOB));
        } else {
            const val = stack[sp - 1];
            const tidx: u32 = @truncate(ins.a);
            const idx = if (tidx < m.ntables and m.tables.?[tidx].is64) stack[sp - 2].lo else stack[sp - 2].lo & 0xffffffff;
            sp -= 2;
            if (tidx >= m.ntables or idx >= inst.table_len.?[tidx]) {
                rc = wasm.setTrap(inst, wasm.TRAP_OOB, wasm.trapMsg(wasm.TRAP_OOB));
            } else {
                if (!wasm.tableSet(inst, tidx, idx, val)) rc = wasm.setTrap(inst, wasm.TRAP_STACK_OVERFLOW, "out of memory");
            }
        }
    } else if (ins.op >= 0xfb0000 and ins.op < 0xfc0000) {
        rc = wasm.execGcInstr(inst, ins, stack, &sp);
    } else if (ins.op >= 0xfe0000) {
        rc = wasm.execAtomicInstr(inst, ins, stack, &sp);
    } else if (ins.op >= 0xfd0000) {
        rc = wasm.execSimdInstr(inst, ins, stack, &sp);
    } else {
        rc = wasm.execMiscInstr(inst, func, ins, stack, &sp);
    }
    wasm.gcPopRoot(inst, &gc_root);
    if (rc == wasm.OK and sp > cap) {
        env.trap = wasm.TRAP_STACK_OVERFLOW;
        return wasm.setTrap(inst, wasm.TRAP_STACK_OVERFLOW, wasm.trapMsg(wasm.TRAP_STACK_OVERFLOW));
    }
    if (rc == wasm.OK) {
        for (0..sp) |i| {
            env.stack_lo.?[i] = stack[i].lo;
            env.stack_hi.?[i] = stack[i].hi;
        }
        env.scratch[0] = sp;
    } else if (rc == wasm.ERR_EXCEPTION) {
        env.trap = wasm.TRAP_EXCEPTION;
    } else {
        env.trap = if (inst.trap_code != 0) inst.trap_code else wasm.TRAP_UNREACHABLE;
    }
    return rc;
}
fn throwHelper(env: *Env, kind: u32, args_lo: [*]u64, args_hi: [*]u64, nargs: u32) callconv(.c) c_int {
    const inst = env.inst;
    if (kind == 0 and nargs > 256) {
        env.trap = wasm.TRAP_STACK_OVERFLOW;
        return wasm.setTrap(inst, wasm.TRAP_STACK_OVERFLOW, wasm.trapMsg(wasm.TRAP_STACK_OVERFLOW));
    }
    var rc: c_int = wasm.OK;
    if (kind == 0) {
        const tag_idx: u32 = @truncate(env.scratch[0]);
        var vargs_local: [256]wasm.V = undefined;
        var vargs_heap: ?[*]wasm.V = null;
        const vargs: [*]wasm.V = if (nargs <= vargs_local.len) &vargs_local else blk: {
            const q = wasm.allocArray(wasm.V, nargs) orelse {
                env.trap = wasm.TRAP_STACK_OVERFLOW;
                return wasm.setTrap(inst, wasm.TRAP_STACK_OVERFLOW, wasm.trapMsg(wasm.TRAP_STACK_OVERFLOW));
            };
            vargs_heap = q;
            break :blk q;
        };
        defer if (vargs_heap) |q| c.free(q);
        for (0..nargs) |i| vargs[i] = .{ .lo = args_lo[i], .hi = args_hi[i] };
        var gc_root: ?wasm.GcRoot = null;
        if (tag_idx < inst.module.ntags and inst.module.tags != null and inst.module.types != null and inst.module.tags.?[tag_idx].type_idx < inst.module.ntypes) {
            const tt = inst.module.types.?[inst.module.tags.?[tag_idx].type_idx];
            gc_root = .{ .v1 = vargs, .n1 = nargs, .v1_types = tt.params, .v1_heaps = tt.params_heap };
        } else {
            gc_root = .{ .v1 = vargs, .n1 = nargs };
        }
        wasm.gcPushRoot(inst, &gc_root.?);
        rc = wasm.throwTag(inst, tag_idx, vargs, nargs);
        if (gc_root) |*root| wasm.gcPopRoot(inst, root);
    } else if (kind == 1) {
        var ref_val = wasm.V{ .lo = env.scratch[0] };
        var gc_root = wasm.GcRoot{ .v1 = @ptrCast(&ref_val), .n1 = 1 };
        wasm.gcPushRoot(inst, &gc_root);
        rc = wasm.throwRef(inst, ref_val);
        wasm.gcPopRoot(inst, &gc_root);
    } else {
        const sidx: usize = @as(usize, @truncate(env.scratch[0])) & 255;
        const saved = if (env.exc_saved_valid[sidx >> 6] & (@as(u64, 1) << @intCast(sidx & 63)) != 0) env.exc_saved[sidx] else 0;
        if (saved == 0) {
            env.trap = wasm.TRAP_EXCEPTION;
            return wasm.setTrap(inst, wasm.TRAP_EXCEPTION, wasm.trapMsg(wasm.TRAP_EXCEPTION));
        }
        rc = wasm.throwRef(inst, .{ .lo = saved });
    }
    if (rc == wasm.ERR_EXCEPTION) env.trap = wasm.TRAP_EXCEPTION;
    return rc;
}
fn catchHelper(env: *Env, kind: u32, tag_idx: u32, dst_lo: [*]u64, dst_hi: [*]u64, saved_idx: u32) callconv(.c) c_int {
    const inst = env.inst;
    if (kind > 3) return 0;
    const exc = inst.pending_exc orelse return 0;
    const matches = if (kind <= 1) wasm.excTagMatches(inst, tag_idx) else true;
    if (!matches) return 0;
    const ref_bits = wasm.excRefBits(exc);
    if (ref_bits == 0 and (kind == 1 or kind == 3 or saved_idx != 0xffffffff)) return 0;
    const need: usize = (if (kind <= 1) @as(usize, exc.nargs) else 0) +| (if (kind == 1 or kind == 3) @as(usize, 1) else 0);
    if (env.stack_lo == null or env.func_idx >= inst.module.nfuncs) return 0;
    const buf_len: usize = @as(usize, inst.module.funcs.?[env.func_idx].max_stack) + 64;
    const dst_off = @intFromPtr(dst_lo) -% @intFromPtr(env.stack_lo.?);
    if (dst_off % 8 != 0 or dst_off / 8 > buf_len or need > buf_len - dst_off / 8) return 0;
    const hi_off = @intFromPtr(dst_hi) -% @intFromPtr(env.stack_hi orelse return 0);
    if (hi_off != dst_off) return 0;
    var out: usize = 0;
    if (kind <= 1 and exc.nargs > 0) {
        const exc_args = exc.args orelse return 0;
        for (0..exc.nargs) |i| {
            dst_lo[out] = exc_args[i].lo;
            dst_hi[out] = exc_args[i].hi;
            out += 1;
        }
    }
    if (kind == 1 or kind == 3) {
        dst_lo[out] = ref_bits;
        dst_hi[out] = 0;
        out += 1;
    }
    if (saved_idx != 0xffffffff) {
        const sidx: usize = saved_idx & 255;
        env.exc_saved[sidx] = ref_bits;
        env.exc_saved_valid[sidx >> 6] |= @as(u64, 1) << @intCast(sidx & 63);
    }
    inst.pending_exc = null;
    env.trap = 0;
    inst.trap_code = 0;
    return 1;
}
fn castHelper(env: *Env, value: u64, packed_val: u64) callconv(.c) c_int {
    const target_t: u8 = @truncate(packed_val);
    const target_heap: i32 = @bitCast(@as(u32, @truncate(packed_val >> 8)));
    const nullable = (packed_val >> 40) & 1 != 0;
    return if (wasm.castOk(env.inst, .{ .lo = value }, target_t, target_heap, nullable)) 1 else 0;
}
fn growHelper(env: *Env, delta: u64, mem_idx: u64) callconv(.c) i64 {
    return wasm.growMemory(env.inst, @truncate(mem_idx), delta);
}
fn tableGrowHelper(env: *Env, delta: u64, init_lo: u64, init_hi: u64, packed_val: u64) callconv(.c) u64 {
    const inst = env.inst;
    const idx: u32 = @truncate(packed_val);
    if (idx >= inst.module.ntables) return 0xffffffffffffffff;
    var init_val = wasm.V{ .lo = init_lo, .hi = init_hi };
    var gc_root = wasm.GcRoot{ .v1 = @ptrCast(&init_val), .n1 = 1 };
    wasm.gcPushRoot(inst, &gc_root);
    const old_opt = wasm.tableGrow(inst, idx, delta, init_val);
    wasm.gcPopRoot(inst, &gc_root);
    const old = old_opt orelse return 0xffffffffffffffff;
    return if (packed_val >> 32 != 0) old else old & 0xffffffff;
}
fn atomicHelper(env: *Env, a: u64, b: u64, cval: u64) callconv(.c) i64 {
    const inst = env.inst;
    const m = inst.module;
    const sub: u32 = @truncate(env.scratch[0]);
    const mem_idx: u32 = @truncate(env.scratch[1]);
    const offset: u64 = env.scratch[2];
    if (sub > 2 or mem_idx >= m.nmems) {
        env.trap = wasm.TRAP_OOB;
        _ = wasm.setTrap(inst, wasm.TRAP_OOB, wasm.trapMsg(wasm.TRAP_OOB));
        return -1;
    }
    const size: u64 = if (sub == 2) 8 else 4;
    const addr: u64 = if (m.mems.?[mem_idx].memory64) a else a & 0xffffffff;
    if (offset > 0xffffffffffffffff - addr) {
        env.trap = wasm.TRAP_OOB;
        _ = wasm.setTrap(inst, wasm.TRAP_OOB, wasm.trapMsg(wasm.TRAP_OOB));
        return -1;
    }
    const eff = addr + offset;
    if (sub == 0) {
        var result: u32 = 0;
        if (inst.mem_shared) |shared| {
            if (shared[mem_idx]) |sm| result = wasm.sharedNotify(sm, eff, @truncate(b));
        }
        return @intCast(result);
    }
    if (inst.mem_shared) |shared| {
        if (shared[mem_idx]) |sm| {
            const mask: u64 = if (size >= 8) 0xffffffffffffffff else 0xffffffff;
            return @intCast(wasm.sharedWait(sm, eff, @intCast(size), b & mask, @bitCast(cval)));
        }
    }
    env.trap = wasm.TRAP_OOB;
    _ = wasm.setTrap(inst, wasm.TRAP_OOB, "wait on non-shared memory");
    return -1;
}
fn gcAllocHelper(env: *Env, a: u64, b: u64) callconv(.c) u64 {
    const inst = env.inst;
    const sub: u32 = @truncate(a);
    const type_idx: u32 = @truncate(a >> 32);
    const seg_or_count: u32 = @truncate(b);
    const sp: u32 = @truncate(b >> 32);
    if (env.func_idx >= inst.module.nfuncs or sp > inst.module.funcs.?[env.func_idx].max_stack + 64) {
        env.trap = wasm.TRAP_STACK_OVERFLOW;
        return 0;
    }
    if (env.stack_lo == null or env.stack_hi == null) return 0;
    const ptr = wasm.gcAllocSplit(inst, sub, type_idx, seg_or_count, env.stack_lo.?, env.stack_hi.?, sp);
    if (ptr == 0) env.trap = if (inst.trap_code != 0) inst.trap_code else wasm.TRAP_STACK_OVERFLOW;
    return ptr;
}
fn tableHelper(env: *Env, pc: u32, sp_in: u32) callconv(.c) c_int {
    const inst = env.inst;
    const m = inst.module;
    if (env.func_idx >= m.nfuncs or env.stack_lo == null or env.stack_hi == null) return wasm.ERR_TRAP;
    const func = &m.funcs.?[env.func_idx];
    if (pc >= func.ncode or sp_in < 3 or sp_in > func.max_stack + 64) {
        env.trap = wasm.TRAP_OOB;
        return wasm.ERR_TRAP;
    }
    const ins = func.code.?[pc];
    var stack: [3]wasm.V = undefined;
    for (0..3) |i| stack[i] = .{ .lo = env.stack_lo.?[sp_in - 3 + i], .hi = env.stack_hi.?[sp_in - 3 + i] };
    var sp: u32 = 3;
    var gc_root = wasm.GcRoot{ .v2 = &stack, .sp2 = &sp, .cap2 = 3 };
    wasm.gcPushRoot(inst, &gc_root);
    const rc = wasm.execMiscInstr(inst, func, ins, &stack, &sp);
    wasm.gcPopRoot(inst, &gc_root);
    if (rc == wasm.OK) {
        env.scratch[0] = sp_in - 3;
    } else if (rc == wasm.ERR_EXCEPTION) {
        env.trap = wasm.TRAP_EXCEPTION;
    } else {
        env.trap = if (inst.trap_code != 0) inst.trap_code else wasm.TRAP_UNREACHABLE;
    }
    return rc;
}
fn intrinsicHelper(env: *Env, id: u32, a: u64, b: u64) callconv(.c) u64 {
    var ok = true;
    const af: f32 = @bitCast(@as(u32, @truncate(a)));
    const bf: f32 = @bitCast(@as(u32, @truncate(b)));
    const ad: f64 = @bitCast(a);
    const bd: f64 = @bitCast(b);
    const result: u64 = switch (id) {
        0 => @popCount(@as(u32, @truncate(a))),
        1 => @popCount(a),
        2 => @as(u32, @bitCast(wasm.floatMin(f32, af, bf))),
        3 => @as(u32, @bitCast(wasm.floatMax(f32, af, bf))),
        4 => @bitCast(wasm.floatMin(f64, ad, bd)),
        5 => @bitCast(wasm.floatMax(f64, ad, bd)),
        6 => @as(u32, @bitCast(wasm.truncToInt(i32, af, false, &ok))),
        7 => wasm.truncToInt(u32, af, false, &ok),
        8 => @as(u32, @bitCast(wasm.truncToInt(i32, ad, false, &ok))),
        9 => wasm.truncToInt(u32, ad, false, &ok),
        10 => @bitCast(wasm.truncToInt(i64, af, false, &ok)),
        11 => wasm.truncToInt(u64, af, false, &ok),
        12 => @bitCast(wasm.truncToInt(i64, ad, false, &ok)),
        13 => wasm.truncToInt(u64, ad, false, &ok),
        14 => @as(u32, @bitCast(wasm.truncToInt(i32, af, true, &ok))),
        15 => wasm.truncToInt(u32, af, true, &ok),
        16 => @as(u32, @bitCast(wasm.truncToInt(i32, ad, true, &ok))),
        17 => wasm.truncToInt(u32, ad, true, &ok),
        18 => @bitCast(wasm.truncToInt(i64, af, true, &ok)),
        19 => wasm.truncToInt(u64, af, true, &ok),
        20 => @bitCast(wasm.truncToInt(i64, ad, true, &ok)),
        21 => wasm.truncToInt(u64, ad, true, &ok),
        22 => @as(u32, @bitCast(@as(f32, @floatFromInt(@as(u32, @truncate(a)))))),
        23 => @as(u32, @bitCast(@as(f32, @floatFromInt(a)))),
        24 => @bitCast(@as(f64, @floatFromInt(@as(u32, @truncate(a))))),
        25 => @bitCast(@as(f64, @floatFromInt(a))),
        else => 0,
    };
    if (!ok) {
        env.trap = wasm.TRAP_BAD_CONVERSION;
        _ = wasm.setTrap(env.inst, wasm.TRAP_BAD_CONVERSION, wasm.trapMsg(wasm.TRAP_BAD_CONVERSION));
        return 0;
    }
    return result;
}
fn jitInvoke(inst: *wasm.Instance, func_idx: u32, args: [*]const wasm.V, nargs: u32, results: [*]wasm.V, nresults_cap: u32) c_int {
    return jitInvokeInternal(inst, func_idx, args, nargs, results, nresults_cap, 0, null, 0);
}
fn jitOsrInvoke(inst: *wasm.Instance, func_idx: u32, loop_pc: u32, locals: [*]const wasm.V, stack: [*]const wasm.V, sp: u32, results: [*]wasm.V) c_int {
    if (inst.module.funcs == null or func_idx >= inst.module.nfuncs) return wasm.ERR_UNSUPPORTED;
    const func = &inst.module.funcs.?[func_idx];
    return jitInvokeInternal(inst, func_idx, locals, func.nlocals, results, 0, loop_pc + 1, stack, sp);
}
fn jitInvokeInternal(inst: *wasm.Instance, func_idx: u32, args: [*]const wasm.V, nargs: u32, results: [*]wasm.V, nresults_cap: u32, osr_pc: u32, osr_stack: ?[*]const wasm.V, osr_sp: u32) c_int {
    const m = inst.module;
    if (m.has_elem_exprs) return wasm.ERR_UNSUPPORTED;
    if (func_idx >= m.nfuncs or inst.jit_entries == null or m.funcs == null or m.types == null) return wasm.ERR_UNSUPPORTED;
    const func = &m.funcs.?[func_idx];
    if (func.type_idx >= m.ntypes) return wasm.ERR_UNSUPPORTED;
    const ft = m.types.?[func.type_idx];
    if (osr_pc == 0 and nargs < ft.nparams) return wasm.ERR_UNSUPPORTED;
    if (nresults_cap != 0 and nresults_cap < ft.nresults) return wasm.ERR_UNSUPPORTED;
    if (osr_sp > func.max_stack + 64) return wasm.ERR_UNSUPPORTED;
    if (osr_pc > func.ncode) return wasm.ERR_UNSUPPORTED;
    if (ft.nresults > func.max_stack + 64) return wasm.ERR_UNSUPPORTED;
    if (osr_pc == 0 and nargs > ft.nparams + 256) return wasm.ERR_UNSUPPORTED;
    const entry = &inst.jit_entries.?[func_idx];
    if (entry.code == null) return wasm.ERR_UNSUPPORTED;
    const f: JitFn = @ptrCast(@alignCast(entry.code.?));
    const buf_len: usize = @as(usize, func.max_stack) + 64;
    var stack_local: [1280]u64 = undefined;
    var stack_heap: ?[*]u64 = null;
    const stack_buf: [*]u64 = if (buf_len * 2 <= stack_local.len) &stack_local else blk: {
        const q = wasm.allocArray(u64, buf_len * 2) orelse return wasm.setTrap(inst, wasm.TRAP_STACK_OVERFLOW, "out of memory");
        stack_heap = q;
        break :blk q;
    };
    defer if (stack_heap) |q| c.free(q);
    var arg_local: [64]u64 = undefined;
    var arg_heap: ?[*]u64 = null;
    const arg_len: usize = (if (nargs == 0) 1 else nargs) * 2;
    const arg_buf: [*]u64 = if (arg_len <= arg_local.len) &arg_local else blk: {
        const q = wasm.allocArray(u64, arg_len) orelse return wasm.setTrap(inst, wasm.TRAP_STACK_OVERFLOW, "out of memory");
        arg_heap = q;
        break :blk q;
    };
    defer if (arg_heap) |q| c.free(q);
    for (0..nargs) |i| {
        arg_buf[i * 2] = args[i].lo;
        arg_buf[i * 2 + 1] = args[i].hi;
    }
    if (osr_stack) |ostack| {
        for (0..osr_sp) |i| {
            stack_buf[i] = ostack[i].lo;
            stack_buf[buf_len + i] = ostack[i].hi;
        }
    }
    var env: Env = undefined;
    env.inst = inst;
    env.trap = 0;
    env.pad = 0;
    env.mem_data_ptr = if (m.nmems > 0) &inst.mem_data.?[0] else null;
    env.mem_len_ptr = if (m.nmems > 0) &inst.mem_len.?[0] else null;
    env.globals_ptr = inst.globals;
    env.call_helper = &callHelper;
    env.indirect_helper = &indirectHelper;
    env.grow_helper = &growHelper;
    env.intrinsic_helper = &intrinsicHelper;
    env.generic_helper = &genericHelper;
    env.throw_helper = &throwHelper;
    env.catch_helper = &catchHelper;
    env.cast_helper = &castHelper;
    env.scratch = @splat(0);
    env.stack_lo = stack_buf;
    env.stack_hi = stack_buf + buf_len;
    env.frame_ptr = 0;
    env.func_idx = func_idx;
    env.pad2 = 0;
    env.osr_pc = osr_pc;
    env.osr_sp = osr_sp;
    env.exc_saved = @splat(0);
    env.exc_saved_valid = @splat(0);
    env.memset_fn = &c.memset;
    env.memmove_fn = &c.memmove;
    env.table_grow_helper = &tableGrowHelper;
    env.atomic_helper = &atomicHelper;
    env.gc_alloc_helper = &gcAllocHelper;
    env.funcs_ptr = m.funcs;
    env.table_helper = &tableHelper;
    env.calloc_fn = &c.calloc;
    env.free_fn = &c.free;
    env.fuel_ptr = &inst.fuel;
    const arch = hostArch();
    var gc_root = wasm.GcRoot{
        .w1 = stack_buf,
        .nw1 = buf_len,
        .frame_ptr_ptr = &env.frame_ptr,
        .frame_local_off = if (arch == 1 and !is_windows_x64) -40 else -56,
        .frame_nlocals = func.nlocals,
        .frame_types = func.locals,
        .frame_heaps = func.locals_heap,
        .exc_saved = &env.exc_saved,
        .exc_saved_valid = &env.exc_saved_valid,
        .exc_saved_n = env.exc_saved.len,
    };
    wasm.gcPushRoot(inst, &gc_root);
    const ret = f(arg_buf, stack_buf, &env);
    wasm.gcPopRoot(inst, &gc_root);
    if (env.trap == 0xffffffff) return wasm.ERR_UNSUPPORTED;
    if (env.trap == wasm.TRAP_EXCEPTION and inst.pending_exc != null) {
        return wasm.ERR_EXCEPTION;
    }
    if (env.trap != 0) {
        if (inst.trap_code == 0) {
            const code = env.trap & 0xffff;
            const msg: [*:0]const u8 = switch (env.trap & 0xffff0000) {
                TRAP_VARIANT_CAST => "cast failure",
                TRAP_VARIANT_UNALIGNED => "unaligned atomic access",
                TRAP_VARIANT_TABLE => "out of bounds table access",
                else => wasm.trapMsg(code),
            };
            _ = wasm.setTrap(inst, code, msg);
        }
        return wasm.ERR_TRAP;
    }
    _ = ret;
    for (0..ft.nresults) |i| {
        var bits = stack_buf[i];
        if (ft.results.?[i] == wasm.VT_I32 or ft.results.?[i] == wasm.VT_F32) bits &= 0xffffffff;
        results[i] = .{ .lo = bits, .hi = if (ft.results.?[i] == wasm.VT_V128) stack_buf[buf_len + i] else 0 };
    }
    return wasm.OK;
}
const CodeBuf = struct {
    data: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    failed: bool = false,
    fn byte(self: *CodeBuf, b: u8) void {
        if (self.failed) return;
        if (self.len >= 268435456) {
            self.failed = true;
            return;
        }
        if (self.len == self.cap) {
            const ncap = if (self.cap == 0) 256 else self.cap * 2;
            self.data = wasm.growArray(u8, self.data, ncap) orelse {
                self.failed = true;
                return;
            };
            self.cap = ncap;
        }
        self.data.?[self.len] = b;
        self.len += 1;
    }
    fn bytes(self: *CodeBuf, bs: []const u8) void {
        if (self.failed or bs.len == 0) return;
        if (bs.len > 268435456 or self.len > 268435456 - bs.len) {
            self.failed = true;
            return;
        }
        if (self.len + bs.len > self.cap) {
            var ncap: usize = if (self.cap == 0) 256 else self.cap;
            while (ncap < self.len + bs.len) {
                if (ncap > 1073741823) {
                    self.failed = true;
                    return;
                }
                ncap *= 2;
            }
            self.data = wasm.growArray(u8, self.data, ncap) orelse {
                self.failed = true;
                return;
            };
            self.cap = ncap;
        }
        _ = c.memcpy(self.data.? + self.len, bs.ptr, bs.len);
        self.len += bs.len;
    }
    fn u32le(self: *CodeBuf, v: u32) void {
        for (0..4) |i| self.byte(@truncate(v >> @intCast(i * 8)));
    }
    fn u64le(self: *CodeBuf, v: u64) void {
        for (0..8) |i| self.byte(@truncate(v >> @intCast(i * 8)));
    }
    fn word(self: *CodeBuf, v: u32) void {
        self.u32le(v);
    }
};
const Fixup = struct { pos: u32 = 0, label: u32 = 0, kind: u8 = 0 };
const Ctrl = struct {
    op: u32 = 0,
    arity: u32 = 0,
    nparams: u32 = 0,
    base: u32 = 0,
    else_label: u32 = 0,
    end_label: u32 = 0,
    loop_label: u32 = 0,
    has_else: bool = false,
    pool_off: u32 = 0,
    ncatch: u32 = 0,
    in_catch: bool = false,
    delegate: i32 = -1,
    try_pc: u32 = 0,
};
const Emitter = struct {
    arch: u8,
    buf: CodeBuf = .{},
    labels: ?[*]i64 = null,
    nlabels: u32 = 0,
    label_cap: u32 = 0,
    fixups: ?[*]Fixup = null,
    nfixups: u32 = 0,
    fixup_cap: u32 = 0,
    epi: u32 = 0,
    frame: u32 = 0,
    hi_base: u32 = 0,
    nlocals: u32 = 0,
    exc_label: u32 = 0xffffffff,
    ok_label: u32 = 0xffffffff,
    osr_dispatch: u32 = 0xffffffff,
    features: u8 = 0,
    win64: bool = false,
    dispatch_work: usize = 0,
    cast_work: usize = 0,
    emit_work: usize = 0,
    fn chargeDispatch(self: *Emitter, n: usize) bool {
        self.dispatch_work +|= n;
        if (self.dispatch_work > 16000000) {
            self.buf.failed = true;
            return false;
        }
        return true;
    }
    fn chargeCast(self: *Emitter, n: usize) bool {
        self.cast_work +|= n;
        if (self.cast_work > 16000000) {
            self.buf.failed = true;
            return false;
        }
        return true;
    }
    fn newLabel(self: *Emitter) u32 {
        if (self.nlabels == self.label_cap) {
            if (self.label_cap >= 4194304) {
                self.buf.failed = true;
                return 0;
            }
            const ncap = if (self.label_cap == 0) 32 else self.label_cap * 2;
            const nl = wasm.growArray(i64, self.labels, ncap) orelse {
                self.buf.failed = true;
                return 0;
            };
            self.labels = nl;
            self.label_cap = ncap;
        }
        const id = self.nlabels;
        self.labels.?[id] = -1;
        self.nlabels += 1;
        return id;
    }
    fn bind(self: *Emitter, label: u32) void {
        if (label >= self.nlabels) {
            self.buf.failed = true;
            return;
        }
        self.labels.?[label] = @intCast(self.buf.len);
    }
    fn addFixup(self: *Emitter, pos: usize, label: u32, kind: u8) void {
        if (label >= self.nlabels or pos > 0xffffffff) {
            self.buf.failed = true;
            return;
        }
        if (self.nfixups == self.fixup_cap) {
            if (self.fixup_cap >= 4194304) {
                self.buf.failed = true;
                return;
            }
            const ncap = if (self.fixup_cap == 0) 32 else self.fixup_cap * 2;
            const nf = wasm.growArray(Fixup, self.fixups, ncap) orelse {
                self.buf.failed = true;
                return;
            };
            self.fixups = nf;
            self.fixup_cap = ncap;
        }
        self.fixups.?[self.nfixups] = .{ .pos = @intCast(pos), .label = label, .kind = kind };
        self.nfixups += 1;
    }
    fn finish(self: *Emitter) bool {
        if (self.buf.failed) return false;
        var i: u32 = 0;
        while (i < self.nfixups) : (i += 1) {
            const fx = self.fixups.?[i];
            const target = self.labels.?[fx.label];
            if (target < 0) return false;
            const data = self.buf.data.?;
            if (fx.kind == 0) {
                const rel: i64 = target - (@as(i64, fx.pos) + 4);
                if (rel < -2147483648 or rel > 2147483647) return false;
                const v: u32 = @bitCast(@as(i32, @intCast(rel)));
                for (0..4) |j| data[fx.pos + j] = @truncate(v >> @intCast(j * 8));
            } else {
                const diff: i64 = target - @as(i64, fx.pos);
                if ((diff & 3) != 0) return false;
                const imm = @divTrunc(diff, 4);
                var w: u32 = 0;
                for (0..4) |j| w |= @as(u32, data[fx.pos + j]) << @intCast(j * 8);
                if (fx.kind == 1) {
                    if (imm < -33554432 or imm > 33554431) return false;
                    w = (w & 0xfc000000) | (@as(u32, @bitCast(@as(i32, @intCast(imm)))) & 0x03ffffff);
                } else {
                    if (imm < -262144 or imm > 262143) return false;
                    w = (w & 0xff00001f) | ((@as(u32, @bitCast(@as(i32, @intCast(imm)))) & 0x7ffff) << 5);
                }
                for (0..4) |j| data[fx.pos + j] = @truncate(w >> @intCast(j * 8));
            }
        }
        return true;
    }
    fn jmp(self: *Emitter, label: u32) void {
        if (self.arch == 1) {
            self.buf.byte(0xe9);
            self.addFixup(self.buf.len, label, 0);
            self.buf.u32le(0);
        } else {
            self.addFixup(self.buf.len, label, 1);
            self.buf.word(0x14000000);
        }
    }
    fn jmpCond(self: *Emitter, cond: u8, label: u32) void {
        if (self.arch == 1) {
            const cc: u8 = switch (cond) {
                0 => 0x84,
                1 => 0x85,
                2 => 0x82,
                3 => 0x83,
                4 => 0x86,
                5 => 0x87,
                6 => 0x8c,
                7 => 0x8d,
                8 => 0x8e,
                else => 0x8f,
            };
            self.buf.bytes(&.{ 0x0f, cc });
            self.addFixup(self.buf.len, label, 0);
            self.buf.u32le(0);
        } else {
            const cc: u32 = switch (cond) {
                0 => 0,
                1 => 1,
                2 => 3,
                3 => 2,
                4 => 9,
                5 => 8,
                6 => 11,
                7 => 10,
                8 => 13,
                else => 12,
            };
            self.addFixup(self.buf.len, label, 2);
            self.buf.word(0x54000000 | cc);
        }
    }
    fn loadSlot(self: *Emitter, reg: u8, slot: u32) void {
        if (self.arch == 1) {
            const modrm: u8 = switch (reg) {
                0 => 0x83,
                1 => 0x8b,
                else => 0x93,
            };
            self.buf.bytes(&.{ 0x48, 0x8b, modrm });
            self.buf.u32le(slot * 8);
        } else if (slot <= 4095) {
            self.buf.word(0xf9400000 | (slot << 10) | (19 << 5) | @as(u32, reg));
        } else {
            self.addStackPtr(11, slot);
            self.buf.word(0xf9400000 | (11 << 5) | @as(u32, reg));
        }
    }
    fn storeSlot(self: *Emitter, slot: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x89, 0x83 });
            self.buf.u32le(slot * 8);
        } else if (slot <= 4095) {
            self.buf.word(0xf9000000 | (slot << 10) | (19 << 5) | 0);
        } else {
            self.addStackPtr(11, slot);
            self.buf.word(0xf9000000 | (11 << 5) | 0);
        }
    }
    fn loadSlotHi(self: *Emitter, reg: u8, slot: u32) void {
        self.loadSlot(reg, self.hi_base + slot);
    }
    fn storeSlotHi(self: *Emitter, slot: u32) void {
        self.storeSlot(self.hi_base + slot);
    }
    fn zeroSlotHi(self: *Emitter, slot: u32) void {
        self.zeroA();
        self.storeSlotHi(slot);
    }
    fn localOffset(self: *Emitter, idx: u32) u32 {
        if (self.arch == 1 and !self.win64) return 40 + idx * 8;
        return 56 + idx * 8;
    }
    fn loadLocalOff(self: *Emitter, off: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x8b, 0x85 });
            self.buf.u32le(@bitCast(-@as(i32, @intCast(off))));
        } else if (off <= 256) {
            const imm9: u32 = @as(u32, @bitCast(-@as(i32, @intCast(off)))) & 0x1ff;
            self.buf.word(0xf8400000 | (imm9 << 12) | (29 << 5) | 0);
        } else if (off <= 4095) {
            self.buf.word(0xd1000000 | (off << 10) | (29 << 5) | 9);
            self.buf.word(0xf9400000 | (9 << 5) | 0);
        } else {
            self.constReg(9, off);
            self.buf.word(0xcb0903a9);
            self.buf.word(0xf9400000 | (9 << 5) | 0);
        }
    }
    fn storeLocalOff(self: *Emitter, off: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x89, 0x85 });
            self.buf.u32le(@bitCast(-@as(i32, @intCast(off))));
        } else if (off <= 256) {
            const imm9: u32 = @as(u32, @bitCast(-@as(i32, @intCast(off)))) & 0x1ff;
            self.buf.word(0xf8000000 | (imm9 << 12) | (29 << 5) | 0);
        } else if (off <= 4095) {
            self.buf.word(0xd1000000 | (off << 10) | (29 << 5) | 9);
            self.buf.word(0xf9000000 | (9 << 5) | 0);
        } else {
            self.constReg(9, off);
            self.buf.word(0xcb0903a9);
            self.buf.word(0xf9000000 | (9 << 5) | 0);
        }
    }
    fn loadLocal(self: *Emitter, idx: u32) void {
        self.loadLocalOff(self.localOffset(idx));
    }
    fn storeLocal(self: *Emitter, idx: u32) void {
        self.storeLocalOff(self.localOffset(idx));
    }
    fn loadLocalHi(self: *Emitter, idx: u32) void {
        self.loadLocalOff(self.localOffset(idx) + self.nlocals * 8);
    }
    fn storeLocalHi(self: *Emitter, idx: u32) void {
        self.storeLocalOff(self.localOffset(idx) + self.nlocals * 8);
    }
    fn constReg(self: *Emitter, reg: u32, bits: u64) void {
        self.buf.word(0xd2800000 | (@as(u32, @truncate(bits & 0xffff)) << 5) | @as(u32, reg));
        var shift: u32 = 16;
        while (shift < 64) : (shift += 16) {
            const chunk: u32 = @truncate((bits >> @intCast(shift)) & 0xffff);
            if (chunk != 0) {
                self.buf.word(0xf2800000 | ((@as(u32, shift / 16)) << 21) | (chunk << 5) | @as(u32, reg));
            }
        }
    }
    fn constA(self: *Emitter, bits: u64, is32: bool) void {
        if (self.arch == 1) {
            if (is32) {
                self.buf.byte(0xb8);
                self.buf.u32le(@truncate(bits));
            } else {
                self.buf.bytes(&.{ 0x48, 0xb8 });
                self.buf.u64le(bits);
            }
        } else {
            self.constReg(0, if (is32) bits & 0xffffffff else bits);
        }
    }
    fn constB(self: *Emitter, bits: u64) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0xb9 });
            self.buf.u64le(bits);
        } else {
            self.constReg(1, bits);
        }
    }
    fn zeroA(self: *Emitter) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x31, 0xc0 });
        } else {
            self.buf.word(0xaa1f03e0);
        }
    }
    fn trap(self: *Emitter, code: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x41, 0xc7, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "trap"));
            self.buf.u32le(code);
        } else {
            if (code <= 0xffff) {
                self.buf.word(0x52800000 | (code << 5) | 9);
            } else {
                self.constReg(9, code);
            }
            self.buf.word(0xb9000000 | ((@as(u32, @offsetOf(Env, "trap")) / 4) << 10) | (20 << 5) | 9);
        }
        self.zeroA();
        self.jmp(self.epi);
    }
    fn fuelCheck(self: *Emitter) void {
        self.fuelCheckAmount(16);
    }
    fn fuelCheckAmount(self: *Emitter, amount: u32) void {
        const ok_label = self.newLabel();
        const trap_label = self.newLabel();
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "fuel_ptr"));
            if (amount <= 127) {
                self.buf.bytes(&.{ 0x48, 0x83, 0x28, @truncate(amount) });
            } else {
                self.buf.bytes(&.{ 0x48, 0x81, 0x28 });
                self.buf.u32le(amount);
            }
            self.jmpCond(2, trap_label);
            self.jmp(ok_label);
            self.bind(trap_label);
            if (amount <= 127) {
                self.buf.bytes(&.{ 0x48, 0x83, 0x00, @truncate(amount) });
            } else {
                self.buf.bytes(&.{ 0x48, 0x81, 0x00 });
                self.buf.u32le(amount);
            }
        } else {
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "fuel_ptr")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xf940012a);
            if (amount <= 4095) {
                self.buf.word(0xf1000000 | (amount << 10) | (10 << 5) | 10);
            } else {
                self.constReg(11, amount);
                self.buf.word(0xeb0b014a);
            }
            self.jmpCond(2, trap_label);
            self.buf.word(0xf900012a);
            self.jmp(ok_label);
            self.bind(trap_label);
        }
        self.trap(wasm.TRAP_FUEL);
        self.bind(ok_label);
    }
    fn fuelCheckSlot(self: *Emitter, slot: u32, shift: u5, is64: bool) void {
        const ok_label = self.newLabel();
        const trap_label = self.newLabel();
        if (self.arch == 1) {
            self.loadSlot(0, slot);
            if (!is64) self.buf.bytes(&.{ 0x89, 0xc0 });
            if (shift != 0) {
                self.buf.bytes(&.{ 0x48, 0x83, 0xc0, @truncate((@as(u32, 1) << shift) - 1) });
                self.buf.bytes(&.{ 0x48, 0xc1, 0xe8, shift });
            }
            self.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
            self.jmpCond(0, ok_label);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
            self.buf.u32le(@offsetOf(Env, "fuel_ptr"));
            self.buf.bytes(&.{ 0x48, 0x29, 0x01 });
            self.jmpCond(3, ok_label);
            self.buf.bytes(&.{ 0x48, 0x01, 0x01 });
            self.jmp(trap_label);
        } else {
            self.loadSlot(9, slot);
            if (!is64) self.buf.word(0x2a0903e9);
            if (shift != 0) {
                self.buf.word(0x91000000 | (((@as(u32, 1) << shift) - 1) << 10) | (9 << 5) | 9);
                self.buf.word(0xd3400000 | (@as(u32, shift) << 16) | (63 << 10) | (9 << 5) | 9);
            }
            self.addFixup(self.buf.len, ok_label, 2);
            self.buf.word(0xb4000009);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "fuel_ptr")) / 8) << 10) | (20 << 5) | 10);
            self.buf.word(0xf940014b);
            self.buf.word(0xeb09016b);
            self.jmpCond(2, trap_label);
            self.buf.word(0xf900014b);
            self.jmp(ok_label);
        }
        self.bind(trap_label);
        self.trap(wasm.TRAP_FUEL);
        self.bind(ok_label);
    }
    fn fuelCheckSlotPages(self: *Emitter, slot: u32, is64: bool) void {
        const ok_label = self.newLabel();
        const trap_label = self.newLabel();
        if (self.arch == 1) {
            self.loadSlot(0, slot);
            if (!is64) self.buf.bytes(&.{ 0x89, 0xc0 });
            self.buf.bytes(&.{ 0x48, 0x89, 0xc1 });
            self.buf.bytes(&.{ 0x48, 0xc1, 0xe9, 52 });
            self.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
            self.jmpCond(1, trap_label);
            self.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 12 });
            self.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
            self.jmpCond(0, ok_label);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
            self.buf.u32le(@offsetOf(Env, "fuel_ptr"));
            self.buf.bytes(&.{ 0x48, 0x29, 0x01 });
            self.jmpCond(3, ok_label);
            self.buf.bytes(&.{ 0x48, 0x01, 0x01 });
            self.jmp(trap_label);
        } else {
            self.loadSlot(9, slot);
            if (!is64) self.buf.word(0x2a0903e9);
            self.buf.word(0xd3400000 | (@as(u32, 52) << 16) | (@as(u32, 63) << 10) | (9 << 5) | 10);
            self.addFixup(self.buf.len, trap_label, 2);
            self.buf.word(0xb500000a);
            self.buf.word(0xd3400000 | (@as(u32, 52) << 16) | (@as(u32, 51) << 10) | (9 << 5) | 9);
            self.addFixup(self.buf.len, ok_label, 2);
            self.buf.word(0xb4000009);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "fuel_ptr")) / 8) << 10) | (20 << 5) | 10);
            self.buf.word(0xf940014b);
            self.buf.word(0xeb09016b);
            self.jmpCond(2, trap_label);
            self.buf.word(0xf900014b);
            self.jmp(ok_label);
        }
        self.bind(trap_label);
        self.trap(wasm.TRAP_FUEL);
        self.bind(ok_label);
    }
    fn copySlots(self: *Emitter, dst: u32, src: u32, n: u32) void {
        if (dst == src or self.buf.failed) return;
        self.emit_work +|= n;
        if (self.emit_work > 16000000) {
            self.buf.failed = true;
            return;
        }
        if (dst < src) {
            var i: u32 = 0;
            while (i < n and !self.buf.failed) : (i += 1) {
                self.loadSlot(0, src + i);
                self.storeSlot(dst + i);
                self.loadSlotHi(0, src + i);
                self.storeSlotHi(dst + i);
            }
        } else {
            var i: u32 = n;
            while (i > 0 and !self.buf.failed) {
                i -= 1;
                self.loadSlot(0, src + i);
                self.storeSlot(dst + i);
                self.loadSlotHi(0, src + i);
                self.storeSlotHi(dst + i);
            }
        }
    }
    fn testCZero(self: *Emitter) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x85, 0xd2 });
        } else {
            self.buf.word(0xf1000000 | (2 << 5) | 31);
        }
    }
    fn cmpEnvU32(self: *Emitter, off: usize, imm: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x41, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@intCast(off));
            self.buf.byte(0x3d);
            self.buf.u32le(imm);
        } else {
            self.buf.word(0xb9400000 | ((@as(u32, @intCast(off)) / 4) << 10) | (20 << 5) | 9);
            if (imm <= 4095) {
                self.buf.word(0x71000000 | (imm << 10) | (9 << 5) | 31);
            } else {
                self.constReg(10, imm);
                self.buf.word(0x6b000000 | (10 << 16) | (9 << 5) | 31);
            }
        }
    }
    fn copyArgLocals(self: *Emitter, count: u32) void {
        var i: u32 = 0;
        while (i < count) : (i += 1) {
            if (self.arch == 1) {
                self.buf.bytes(&.{ 0x49, 0x8b, 0x85 });
                self.buf.u32le(i * 16);
                self.storeLocal(i);
                self.buf.bytes(&.{ 0x49, 0x8b, 0x85 });
                self.buf.u32le(i * 16 + 8);
                self.storeLocalHi(i);
            } else {
                if (i * 2 <= 4095) {
                    self.buf.word(0xf9400000 | ((i * 2) << 10) | (21 << 5) | 0);
                } else {
                    self.constReg(11, i * 16);
                    self.buf.word(0x8b0b0000 | (21 << 5) | 11);
                    self.buf.word(0xf9400000 | (11 << 5) | 0);
                }
                self.storeLocal(i);
                if (i * 2 + 1 <= 4095) {
                    self.buf.word(0xf9400000 | ((i * 2 + 1) << 10) | (21 << 5) | 0);
                } else {
                    self.constReg(11, i * 16 + 8);
                    self.buf.word(0x8b0b0000 | (21 << 5) | 11);
                    self.buf.word(0xf9400000 | (11 << 5) | 0);
                }
                self.storeLocalHi(i);
            }
        }
    }
    fn win64Shuffle(self: *Emitter) void {
        if (!self.win64) return;
        self.buf.bytes(&.{ 0x4c, 0x89, 0x44, 0x24, 0x20, 0x4c, 0x89, 0x4c, 0x24, 0x28 });
        self.win64Shuffle4();
    }
    fn win64Shuffle4(self: *Emitter) void {
        if (!self.win64) return;
        self.buf.bytes(&.{ 0x49, 0x89, 0xd3, 0x49, 0x89, 0xca, 0x48, 0x89, 0xf9, 0x48, 0x89, 0xf2, 0x4d, 0x89, 0xd8, 0x4d, 0x89, 0xd1 });
    }
    fn prologue(self: *Emitter, nparams: u32, nlocals: u32) void {
        self.nlocals = nlocals;
        self.frame = ((nlocals * 16 + 64 + 15) / 16) * 16;
        if (self.win64) self.frame += 48;
        if (self.arch == 1) {
            if (self.win64) {
                self.buf.bytes(&.{ 0x55, 0x48, 0x89, 0xe5, 0x53, 0x41, 0x54, 0x41, 0x55, 0x41, 0x56, 0x56, 0x57 });
            } else {
                self.buf.bytes(&.{ 0x55, 0x48, 0x89, 0xe5, 0x53, 0x41, 0x54, 0x41, 0x55, 0x41, 0x56 });
            }
            self.buf.bytes(&.{ 0x48, 0x81, 0xec });
            self.buf.u32le(self.frame);
            if (self.win64) {
                self.buf.bytes(&.{ 0x48, 0x89, 0xd3, 0x4d, 0x89, 0xc4, 0x49, 0x89, 0xcd });
            } else {
                self.buf.bytes(&.{ 0x48, 0x89, 0xf3, 0x49, 0x89, 0xd4, 0x49, 0x89, 0xfd });
            }
            self.buf.bytes(&.{ 0x49, 0x89, 0xac, 0x24 });
            self.buf.u32le(@offsetOf(Env, "frame_ptr"));
        } else {
            self.buf.word(0xa9bf7bfd);
            self.buf.word(0x910003fd);
            self.buf.word(0xa9bf53f3);
            self.buf.word(0xa9bf5bf5);
            if (self.frame <= 4095) {
                self.buf.word(0xd1000000 | (self.frame << 10) | (31 << 5) | 31);
            } else {
                self.constReg(9, self.frame);
                self.buf.word(0xcb0903ff);
            }
            self.buf.word(0xaa0103f3);
            self.buf.word(0xaa0203f4);
            self.buf.word(0xaa0003f5);
            self.buf.word(0xf9000000 | ((@as(u32, @offsetOf(Env, "frame_ptr")) / 8) << 10) | (20 << 5) | 29);
        }
        const osr_locals = self.newLabel();
        const locals_done = self.newLabel();
        self.cmpEnvU32(@offsetOf(Env, "osr_pc"), 0);
        self.jmpCond(1, osr_locals);
        self.copyArgLocals(nparams);
        var j: u32 = nparams;
        while (j < nlocals) : (j += 1) {
            self.zeroA();
            self.storeLocal(j);
            self.storeLocalHi(j);
        }
        self.jmp(locals_done);
        self.bind(osr_locals);
        self.copyArgLocals(nlocals);
        self.bind(locals_done);
        self.cmpEnvU32(@offsetOf(Env, "osr_pc"), 0);
        self.jmpCond(1, self.osr_dispatch);
    }
    fn epilogue(self: *Emitter) void {
        self.bind(self.epi);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x81, 0xc4 });
            self.buf.u32le(self.frame);
            if (self.win64) {
                self.buf.bytes(&.{ 0x5f, 0x5e, 0x41, 0x5e, 0x41, 0x5d, 0x41, 0x5c, 0x5b, 0x5d, 0xc3 });
            } else {
                self.buf.bytes(&.{ 0x41, 0x5e, 0x41, 0x5d, 0x41, 0x5c, 0x5b, 0x5d, 0xc3 });
            }
        } else {
            if (self.frame <= 4095) {
                self.buf.word(0x91000000 | (self.frame << 10) | (31 << 5) | 31);
            } else {
                self.constReg(9, self.frame);
                self.buf.word(0x8b0903ff);
            }
            self.buf.word(0xa8c15bf5);
            self.buf.word(0xa8c153f3);
            self.buf.word(0xa8c17bfd);
            self.buf.word(0xd65f03c0);
        }
    }
    fn addStackPtr(self: *Emitter, reg: u32, slot: u32) void {
        const imm = slot * 8;
        if (imm <= 4095) {
            self.buf.word(0x91000000 | (imm << 10) | (19 << 5) | @as(u32, reg));
        } else {
            self.constReg(11, imm);
            self.buf.word(0x8b0b0000 | (19 << 5) | @as(u32, reg));
        }
    }
    fn setScratch(self: *Emitter, idx: u32, value: u64) void {
        const off: u32 = @intCast(@offsetOf(Env, "scratch") + idx * 8);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0xb8 });
            self.buf.u64le(value);
            self.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
            self.buf.u32le(off);
        } else {
            self.constReg(9, value);
            self.buf.word(0xf9000000 | ((off / 8) << 10) | (20 << 5) | 9);
        }
    }
    fn setScratchFromSlot(self: *Emitter, idx: u32, slot: u32) void {
        const off: u32 = @intCast(@offsetOf(Env, "scratch") + idx * 8);
        self.loadSlot(0, slot);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
            self.buf.u32le(off);
        } else {
            self.buf.word(0xf9000000 | ((off / 8) << 10) | (20 << 5) | 0);
        }
    }
    fn checkRc(self: *Emitter) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x85, 0xc0 });
        } else {
            self.buf.word(0x7100001f);
        }
        if (self.exc_label == 0xffffffff) {
            self.jmpCond(1, self.epi);
        } else {
            self.jmpCond(0, self.ok_label);
            if (self.arch == 1) {
                self.buf.bytes(&.{ 0x83, 0xf8, 0xe9 });
            } else {
                self.constReg(9, @bitCast(@as(i64, wasm.ERR_EXCEPTION)));
                self.buf.word(0xeb09001f);
            }
            self.jmpCond(0, self.exc_label);
            self.jmp(self.epi);
            self.bind(self.ok_label);
        }
    }
    fn leaSlotX86(self: *Emitter, reg: u8, slot: u32) void {
        const modrm: u8 = switch (reg) {
            0 => 0x83,
            1 => 0x8b,
            2 => 0x93,
            6 => 0xb3,
            7 => 0xbb,
            else => 0x83,
        };
        if (reg >= 8) {
            self.buf.bytes(&.{ 0x4c, 0x8d, if (reg == 8) @as(u8, 0x83) else @as(u8, 0x8b) });
        } else {
            self.buf.bytes(&.{ 0x48, 0x8d, modrm });
        }
        self.buf.u32le(slot * 8);
    }
    fn callSeq(self: *Emitter, kind: u8, imm_a: u64, args_slot: u32, elem_slot: u32, dst_slot: u32, is32_result: bool) void {
        if (kind == 2) {
            if (self.arch == 1) {
                self.buf.bytes(&.{ 0x48, 0x8b, 0xb3 });
                self.buf.u32le(args_slot * 8);
                if (is32_result) self.buf.bytes(&.{ 0x89, 0xf6 });
                self.buf.bytes(&.{ 0x4c, 0x89, 0xe7, 0x31, 0xd2 });
                self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
                self.buf.u32le(@offsetOf(Env, "grow_helper"));
                self.win64Shuffle4();
                self.buf.bytes(&.{ 0xff, 0xd0 });
                if (is32_result) self.buf.bytes(&.{ 0x89, 0xc0 });
                self.storeSlot(dst_slot);
                self.zeroSlotHi(dst_slot);
            } else {
                self.loadSlot(1, args_slot);
                if (is32_result) self.buf.word(0x2a0103e1);
                self.buf.word(0xaa1403e0);
                self.buf.word(0xaa1f03e2);
                self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "grow_helper")) / 8) << 10) | (20 << 5) | 9);
                self.buf.word(0xd63f0120);
                if (is32_result) self.buf.word(0x2a0003e0);
                self.storeSlot(dst_slot);
                self.zeroSlotHi(dst_slot);
            }
            return;
        }
        if (kind == 0) {
            self.setScratch(0, imm_a);
        } else if (kind == 1) {
            self.setScratchFromSlot(0, elem_slot);
            self.setScratch(1, imm_a & 0xffffffff);
            self.setScratch(2, imm_a >> 32);
            self.setScratch(3, 0);
        } else {
            self.setScratchFromSlot(0, elem_slot);
            self.setScratch(1, imm_a);
            self.setScratch(3, 1);
        }
        const helper_off: u32 = if (kind == 0) @as(u32, @offsetOf(Env, "call_helper")) else @as(u32, @offsetOf(Env, "indirect_helper"));
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.leaSlotX86(6, args_slot);
            self.leaSlotX86(2, self.hi_base + args_slot);
            self.leaSlotX86(1, args_slot);
            self.leaSlotX86(8, self.hi_base + args_slot);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(helper_off);
            self.win64Shuffle();
                self.buf.bytes(&.{ 0xff, 0xd0 });
        } else {
            self.buf.word(0xaa1403e0);
            self.addStackPtr(1, args_slot);
            self.addStackPtr(2, self.hi_base + args_slot);
            self.buf.word(0xaa0103e3);
            self.buf.word(0xaa0203e4);
            self.buf.word(0xf9400000 | ((helper_off / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
        }
        self.checkRc();
    }
    fn tableGrowSeq(self: *Emitter, sp: u32, idx: u32, is64: bool) void {
        const packed_val: u64 = @as(u64, idx) | (if (is64) @as(u64, 1) << 32 else 0);
        if (self.arch == 1) {
            self.loadSlot(1, sp - 1);
            if (!is64) self.buf.bytes(&.{ 0x89, 0xc9 });
            self.buf.bytes(&.{ 0x48, 0x89, 0xce });
            self.loadSlot(2, sp - 2);
            self.loadSlotHi(1, sp - 2);
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.bytes(&.{ 0x49, 0xb8 });
            self.buf.u64le(packed_val);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "table_grow_helper"));
            self.win64Shuffle();
                self.buf.bytes(&.{ 0xff, 0xd0 });
        } else {
            self.loadSlot(1, sp - 1);
            if (!is64) self.buf.word(0x2a0103e1);
            self.loadSlot(2, sp - 2);
            self.loadSlotHi(3, sp - 2);
            self.buf.word(0xaa1403e0);
            self.constReg(4, packed_val);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "table_grow_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
        }
        self.storeSlot(sp - 2);
        self.zeroSlotHi(sp - 2);
    }
    fn atomicHelperSeq(self: *Emitter, ins: wasm.Instr, sp: u32) void {
        const sub: u32 = ins.op & 0xffff;
        const npops: u32 = if (sub == 0) 2 else 3;
        const addr_slot = sp - npops;
        self.setScratch(0, sub);
        self.setScratch(1, ins.e);
        self.setScratch(2, ins.b);
        if (self.arch == 1) {
            self.loadSlot(2, addr_slot + 1);
            if (npops == 3) {
                self.loadSlot(1, addr_slot + 2);
            } else {
                self.buf.bytes(&.{ 0x31, 0xc9 });
            }
            self.loadSlot(0, addr_slot);
            self.buf.bytes(&.{ 0x48, 0x89, 0xc6 });
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "atomic_helper"));
            self.win64Shuffle4();
                self.buf.bytes(&.{ 0xff, 0xd0 });
            self.buf.bytes(&.{ 0x48, 0x83, 0xf8, 0xff });
            self.jmpCond(0, self.epi);
        } else {
            self.loadSlot(1, addr_slot);
            self.loadSlot(2, addr_slot + 1);
            if (npops == 3) {
                self.loadSlot(3, addr_slot + 2);
            } else {
                self.buf.word(0xaa1f03e3);
            }
            self.buf.word(0xaa1403e0);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "atomic_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
            self.buf.word(0xb100041f);
            self.jmpCond(0, self.epi);
        }
        self.storeSlot(addr_slot);
        self.zeroSlotHi(addr_slot);
    }
    fn genericSeq(self: *Emitter, pc: u32, sp: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.byte(0xbe);
            self.buf.u32le(pc);
            self.buf.byte(0xba);
            self.buf.u32le(sp);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "generic_helper"));
            self.win64Shuffle4();
                self.buf.bytes(&.{ 0xff, 0xd0 });
        } else {
            self.buf.word(0xaa1403e0);
            self.constReg(1, pc);
            self.constReg(2, sp);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "generic_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
        }
        self.checkRc();
    }
    fn tableSeq(self: *Emitter, pc: u32, sp: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.byte(0xbe);
            self.buf.u32le(pc);
            self.buf.byte(0xba);
            self.buf.u32le(sp);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "table_helper"));
            self.win64Shuffle4();
                self.buf.bytes(&.{ 0xff, 0xd0 });
        } else {
            self.buf.word(0xaa1403e0);
            self.constReg(1, pc);
            self.constReg(2, sp);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "table_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
        }
        self.checkRc();
    }
    fn throwSeq(self: *Emitter, kind: u32, scratch0: ?u64, scratch_slot: ?u32, args_slot: u32, nargs: u32) void {
        if (scratch0) |v| self.setScratch(0, v);
        if (scratch_slot) |slot| self.setScratchFromSlot(0, slot);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.byte(0xbe);
            self.buf.u32le(kind);
            self.leaSlotX86(2, args_slot);
            self.leaSlotX86(1, self.hi_base + args_slot);
            self.buf.bytes(&.{ 0x41, 0xb8 });
            self.buf.u32le(nargs);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "throw_helper"));
            self.win64Shuffle();
                self.buf.bytes(&.{ 0xff, 0xd0 });
        } else {
            self.buf.word(0xaa1403e0);
            self.constReg(1, kind);
            self.addStackPtr(2, args_slot);
            self.addStackPtr(3, self.hi_base + args_slot);
            self.constReg(4, nargs);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "throw_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
        }
        self.checkRc();
    }
    fn catchSeq(self: *Emitter, kind: u32, tag_idx: u32, dst_slot: u32, saved_idx: u32, match_label: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.byte(0xbe);
            self.buf.u32le(kind);
            self.buf.byte(0xba);
            self.buf.u32le(tag_idx);
            self.leaSlotX86(1, dst_slot);
            self.leaSlotX86(8, self.hi_base + dst_slot);
            self.buf.bytes(&.{ 0x41, 0xb9 });
            self.buf.u32le(saved_idx);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "catch_helper"));
            self.win64Shuffle();
            self.buf.bytes(&.{ 0xff, 0xd0, 0x85, 0xc0 });
        } else {
            self.buf.word(0xaa1403e0);
            self.constReg(1, kind);
            self.constReg(2, tag_idx);
            self.addStackPtr(3, dst_slot);
            self.addStackPtr(4, self.hi_base + dst_slot);
            self.constReg(5, saved_idx);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "catch_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
            self.buf.word(0x7100001f);
        }
        self.jmpCond(1, match_label);
    }
    fn castSeq(self: *Emitter, slot: u32, packed_val: u64, dst_slot: u32) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x8b, 0xb3 });
            self.buf.u32le(slot * 8);
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.bytes(&.{ 0x48, 0xba });
            self.buf.u64le(packed_val);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "cast_helper"));
            self.win64Shuffle4();
                self.buf.bytes(&.{ 0xff, 0xd0 });
        } else {
            self.loadSlot(1, slot);
            self.buf.word(0xaa1403e0);
            self.constReg(2, packed_val);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "cast_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
        }
        self.storeSlot(dst_slot);
        self.zeroSlotHi(dst_slot);
    }
    fn intrinsicSeq(self: *Emitter, id: u32, a_slot: u32, b_slot: ?u32, dst_slot: u32) void {
        if (self.arch == 1) {
            self.loadSlot(0, a_slot);
            self.buf.bytes(&.{ 0x48, 0x89, 0xc2 });
            if (b_slot) |bs| {
                self.loadSlot(1, bs);
            } else {
                self.buf.bytes(&.{ 0x31, 0xc9 });
            }
            self.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
            self.buf.byte(0xbe);
            self.buf.u32le(id);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
            self.buf.u32le(@offsetOf(Env, "intrinsic_helper"));
            self.win64Shuffle4();
                self.buf.bytes(&.{ 0xff, 0xd0 });
            self.buf.bytes(&.{ 0x41, 0x83, 0xbc, 0x24 });
            self.buf.u32le(@offsetOf(Env, "trap"));
            self.buf.byte(0);
            self.jmpCond(1, self.epi);
            self.storeSlot(dst_slot);
            self.zeroSlotHi(dst_slot);
        } else {
            if (a_slot <= 4095) {
                self.buf.word(0xf9400000 | (a_slot << 10) | (19 << 5) | 2);
            } else {
                self.loadSlot(2, a_slot);
            }
            if (b_slot) |bs| {
                self.loadSlot(3, bs);
            } else {
                self.buf.word(0xaa1f03e3);
            }
            self.buf.word(0xaa1403e0);
            self.constReg(1, id);
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "intrinsic_helper")) / 8) << 10) | (20 << 5) | 9);
            self.buf.word(0xd63f0120);
            self.buf.word(0xb9400000 | ((@as(u32, @offsetOf(Env, "trap")) / 4) << 10) | (20 << 5) | 9);
            self.buf.word(0x7100013f);
            self.jmpCond(1, self.epi);
            self.storeSlot(dst_slot);
            self.zeroSlotHi(dst_slot);
        }
    }
    fn memSize(self: *Emitter, dst_slot: u32, is32: bool) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
            self.buf.u32le(@offsetOf(Env, "mem_len_ptr"));
            self.buf.bytes(&.{ 0x48, 0x8b, 0x01, 0x48, 0xc1, 0xe8, 16 });
            if (is32) self.buf.bytes(&.{ 0x89, 0xc0 });
        } else {
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_len_ptr")) / 8) << 10) | (20 << 5) | 10);
            self.buf.word(0xf9400000 | (10 << 5) | 0);
            self.buf.word(0xd350fc00);
            if (is32) self.buf.word(0x2a0003e0);
        }
        self.storeSlot(dst_slot);
        self.zeroSlotHi(dst_slot);
    }
    fn globalGet(self: *Emitter, dst_slot: u32, idx: u32, is32: bool) void {
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
            self.buf.u32le(@offsetOf(Env, "globals_ptr"));
            self.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
            self.buf.u32le(idx * 16);
            if (is32) self.buf.bytes(&.{ 0x89, 0xc0 });
        } else {
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "globals_ptr")) / 8) << 10) | (20 << 5) | 10);
            if (idx * 2 <= 4095) {
                self.buf.word(0xf9400000 | ((idx * 2) << 10) | (10 << 5) | 0);
            } else {
                self.constReg(11, idx * 16);
                self.buf.word(0x8b0b0000 | (10 << 5) | 10);
                self.buf.word(0xf9400000 | (10 << 5) | 0);
            }
            if (is32) self.buf.word(0x2a0003e0);
        }
        self.storeSlot(dst_slot);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
            self.buf.u32le(idx * 16 + 8);
        } else if (idx * 2 + 1 <= 4095) {
            self.buf.word(0xf9400000 | ((idx * 2 + 1) << 10) | (10 << 5) | 0);
        } else {
            self.buf.word(0xf9400000 | (1 << 10) | (10 << 5) | 0);
        }
        self.storeSlotHi(dst_slot);
    }
    fn globalSet(self: *Emitter, src_slot: u32, idx: u32) void {
        self.loadSlot(0, src_slot);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
            self.buf.u32le(@offsetOf(Env, "globals_ptr"));
            self.buf.bytes(&.{ 0x48, 0x89, 0x81 });
            self.buf.u32le(idx * 16);
            self.loadSlotHi(0, src_slot);
            self.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
            self.buf.u32le(@offsetOf(Env, "globals_ptr"));
            self.buf.bytes(&.{ 0x48, 0x89, 0x81 });
            self.buf.u32le(idx * 16 + 8);
        } else {
            self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "globals_ptr")) / 8) << 10) | (20 << 5) | 10);
            if (idx * 2 + 1 <= 4095) {
                self.buf.word(0xf9000000 | ((idx * 2) << 10) | (10 << 5) | 0);
                self.loadSlotHi(0, src_slot);
                self.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "globals_ptr")) / 8) << 10) | (20 << 5) | 10);
                self.buf.word(0xf9000000 | ((idx * 2 + 1) << 10) | (10 << 5) | 0);
            } else {
                self.constReg(11, idx * 16);
                self.buf.word(0x8b0b0000 | (10 << 5) | 10);
                self.buf.word(0xf9000000 | (10 << 5) | 0);
                self.loadSlotHi(0, src_slot);
                self.buf.word(0xf9000000 | (1 << 10) | (10 << 5) | 0);
            }
        }
    }
    fn selectOp(self: *Emitter, dst_slot: u32, val1: u32, val2: u32, cond: u32) void {
        self.loadSlot(0, val1);
        self.loadSlot(1, val2);
        self.loadSlot(2, cond);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x85, 0xd2, 0x48, 0x0f, 0x44, 0xc1 });
        } else {
            self.buf.word(0xf1000000 | (2 << 5) | 31);
            self.buf.word(0x9a811000);
        }
        self.storeSlot(dst_slot);
        self.loadSlotHi(0, val1);
        self.loadSlotHi(1, val2);
        self.loadSlot(2, cond);
        if (self.arch == 1) {
            self.buf.bytes(&.{ 0x48, 0x85, 0xd2, 0x48, 0x0f, 0x44, 0xc1 });
        } else {
            self.buf.word(0xf1000000 | (2 << 5) | 31);
            self.buf.word(0x9a811000);
        }
        self.storeSlotHi(dst_slot);
    }
};
fn intrinsicId(op: u32) ?u32 {
    return switch (op) {
        0x69 => 0,
        0x7b => 1,
        0x96 => 2,
        0x97 => 3,
        0xa4 => 4,
        0xa5 => 5,
        0xa8 => 6,
        0xa9 => 7,
        0xaa => 8,
        0xab => 9,
        0xae => 10,
        0xaf => 11,
        0xb0 => 12,
        0xb1 => 13,
        0xb3 => 22,
        0xb5 => 23,
        0xb8 => 24,
        0xba => 25,
        else => null,
    };
}
fn isUnaryOp(op: u32) bool {
    return op == 0x45 or op == 0x50 or (op >= 0x67 and op <= 0x69) or (op >= 0x79 and op <= 0x7b) or (op >= 0x8b and op <= 0x91) or (op >= 0x99 and op <= 0x9f) or op >= 0xa7;
}
fn emitNumeric(e: *Emitter, op: u32, a_slot: u32, b_slot: u32, dst_slot: u32) void {
    if (intrinsicId(op)) |id| {
        var native_conv = (op >= 0xa8 and op <= 0xab) or (op >= 0xae and op <= 0xb1) or op == 0xb3 or op == 0xb5 or op == 0xb8 or op == 0xba or op == 0x96 or op == 0x97 or op == 0xa4 or op == 0xa5;
        if (op == 0x69 or op == 0x7b) {
            if (e.arch == 2) {
                native_conv = true;
            } else if (hostFeatures() & FEAT_POPCNT != 0) {
                native_conv = true;
                e.features |= FEAT_POPCNT;
            }
        }
        if (!native_conv) {
            const binary = op == 0x96 or op == 0x97 or op == 0xa4 or op == 0xa5;
            e.intrinsicSeq(id, a_slot, if (binary) b_slot else null, dst_slot);
            return;
        }
    }
    e.loadSlot(0, a_slot);
    if (!isUnaryOp(op)) e.loadSlot(1, b_slot);
    if (e.arch == 1) {
        emitNumericX86(e, op);
    } else {
        emitNumericArm(e, op);
    }
    e.storeSlot(dst_slot);
    e.zeroSlotHi(dst_slot);
}
fn x86SetCc(e: *Emitter, cc: u8) void {
    e.buf.bytes(&.{ 0x0f, cc, 0xc0, 0x0f, 0xb6, 0xc0 });
}

fn emitX86Trunc(e: *Emitter, lo_bits: u64, hi_bits: u64, lo_le: bool, kind: u32) void {
    const b = &e.buf;
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    e.constB(lo_bits);
    b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2f, 0xc1 });
    e.jmpCond(if (lo_le) 4 else 2, trap_label);
    e.constB(hi_bits);
    b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2f, 0xc1 });
    e.jmpCond(3, trap_label);
    if (kind == 3) {
        const small_label = e.newLabel();
        const done_label = e.newLabel();
        e.constB(0x43e0000000000000);
        b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2f, 0xc1 });
        e.jmpCond(2, small_label);
        b.bytes(&.{ 0xf2, 0x0f, 0x5c, 0xc1, 0xf2, 0x48, 0x0f, 0x2c, 0xc0 });
        e.constB(0x8000000000000000);
        b.bytes(&.{ 0x48, 0x09, 0xc8 });
        e.jmp(done_label);
        e.bind(small_label);
        b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2c, 0xc0 });
        e.bind(done_label);
    } else if (kind == 0) {
        b.bytes(&.{ 0xf2, 0x0f, 0x2c, 0xc0 });
    } else {
        b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2c, 0xc0 });
        if (kind == 1) b.bytes(&.{ 0x89, 0xc0 });
    }
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_BAD_CONVERSION);
    e.bind(after_label);
}
fn emitX86Unsigned(e: *Emitter, is64: bool, is_f64: bool) void {
    const b = &e.buf;
    if (!is64) {
        b.bytes(&.{ 0x89, 0xc0 });
        if (is_f64) {
            b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2a, 0xc0, 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
        } else {
            b.bytes(&.{ 0xf3, 0x48, 0x0f, 0x2a, 0xc0, 0x66, 0x0f, 0x7e, 0xc0 });
        }
        return;
    }
    const small_label = e.newLabel();
    const done_label = e.newLabel();
    b.bytes(&.{ 0x48, 0x85, 0xc0 });
    e.jmpCond(7, small_label);
    b.bytes(&.{ 0x48, 0x89, 0xc1, 0x48, 0xd1, 0xe9, 0x48, 0x89, 0xc2, 0x83, 0xe2, 0x01, 0x48, 0x09, 0xd1 });
    if (is_f64) {
        b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2a, 0xc1, 0xf2, 0x0f, 0x58, 0xc0, 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
    } else {
        b.bytes(&.{ 0xf3, 0x48, 0x0f, 0x2a, 0xc1, 0xf3, 0x0f, 0x58, 0xc0, 0x66, 0x0f, 0x7e, 0xc0 });
    }
    e.jmp(done_label);
    e.bind(small_label);
    if (is_f64) {
        b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2a, 0xc0, 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
    } else {
        b.bytes(&.{ 0xf3, 0x48, 0x0f, 0x2a, 0xc0, 0x66, 0x0f, 0x7e, 0xc0 });
    }
    e.bind(done_label);
}

fn emitX86Sat(e: *Emitter, lo_bits: u64, hi_bits: u64, kind: u32, lo_val: u64, hi_val: u64) void {
    const b = &e.buf;
    const nan_label = e.newLabel();
    const lo_label = e.newLabel();
    const hi_label = e.newLabel();
    const after_label = e.newLabel();
    b.bytes(&.{ 0x66, 0x0f, 0x2f, 0xc0 });
    b.bytes(&.{ 0x0f, 0x8a });
    e.addFixup(b.len, nan_label, 0);
    b.u32le(0);
    e.constB(lo_bits);
    b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2f, 0xc1 });
    e.jmpCond(2, lo_label);
    e.constB(hi_bits);
    b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2f, 0xc1 });
    e.jmpCond(3, hi_label);
    if (kind == 3) {
        const small_label = e.newLabel();
        const done_label = e.newLabel();
        e.constB(0x43e0000000000000);
        b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2f, 0xc1 });
        e.jmpCond(2, small_label);
        b.bytes(&.{ 0xf2, 0x0f, 0x5c, 0xc1, 0xf2, 0x48, 0x0f, 0x2c, 0xc0 });
        e.constB(0x8000000000000000);
        b.bytes(&.{ 0x48, 0x09, 0xc8 });
        e.jmp(done_label);
        e.bind(small_label);
        b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2c, 0xc0 });
        e.bind(done_label);
    } else if (kind == 0) {
        b.bytes(&.{ 0xf2, 0x0f, 0x2c, 0xc0 });
    } else {
        b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2c, 0xc0 });
        if (kind == 1) b.bytes(&.{ 0x89, 0xc0 });
    }
    e.jmp(after_label);
    e.bind(nan_label);
    e.zeroA();
    e.jmp(after_label);
    e.bind(lo_label);
    e.constA(lo_val, kind <= 1);
    e.jmp(after_label);
    e.bind(hi_label);
    e.constA(hi_val, kind <= 1);
    e.bind(after_label);
}
fn emitX86MinMax(e: *Emitter, is64: bool, is_max: bool) void {
    const b = &e.buf;
    const nan_label = e.newLabel();
    const done_label = e.newLabel();
    if (is64) {
        b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0, 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2e, 0xc1 });
    } else {
        b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0x66, 0x0f, 0x6e, 0xc9, 0x0f, 0x2e, 0xc1 });
    }
    b.bytes(&.{ 0x0f, 0x8a });
    e.addFixup(b.len, nan_label, 0);
    b.u32le(0);
    b.bytes(&.{ 0x0f, 0x28, 0xd0 });
    const pfx: u8 = if (is64) 0xf2 else 0xf3;
    const opc: u8 = if (is_max) 0x5f else 0x5d;
    b.bytes(&.{ pfx, 0x0f, opc, 0xc1 });
    b.bytes(&.{ pfx, 0x0f, opc, 0xca });
    b.bytes(&.{ 0x0f, if (is_max) @as(u8, 0x54) else @as(u8, 0x56), 0xc1 });
    e.jmp(done_label);
    e.bind(nan_label);
    b.bytes(&.{ pfx, 0x0f, 0x58, 0xc1 });
    e.bind(done_label);
    if (is64) {
        b.bytes(&.{ 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
    } else {
        b.bytes(&.{ 0x66, 0x0f, 0x7e, 0xc0 });
    }
}
fn emitNumericX86(e: *Emitter, op: u32) void {
    const b = &e.buf;
    switch (op) {
        0x45 => {
            b.bytes(&.{ 0x85, 0xc0 });
            x86SetCc(e, 0x94);
        },
        0x46...0x4f => {
            b.bytes(&.{ 0x39, 0xc8 });
            x86SetCc(e, switch (op) {
                0x46 => 0x94,
                0x47 => 0x95,
                0x48 => 0x9c,
                0x49 => 0x92,
                0x4a => 0x9f,
                0x4b => 0x97,
                0x4c => 0x9e,
                0x4d => 0x96,
                0x4e => 0x9d,
                else => 0x93,
            });
        },
        0x50 => {
            b.bytes(&.{ 0x48, 0x85, 0xc0 });
            x86SetCc(e, 0x94);
        },
        0x51...0x5a => {
            b.bytes(&.{ 0x48, 0x39, 0xc8 });
            x86SetCc(e, switch (op) {
                0x51 => 0x94,
                0x52 => 0x95,
                0x53 => 0x9c,
                0x54 => 0x92,
                0x55 => 0x9f,
                0x56 => 0x97,
                0x57 => 0x9e,
                0x58 => 0x96,
                0x59 => 0x9d,
                else => 0x93,
            });
        },
        0x5b...0x60 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0x66, 0x0f, 0x6e, 0xc9, 0x0f, 0x2e, 0xc1 });
            emitFloatCmpX86(e, op - 0x5b);
        },
        0x61...0x66 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0, 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x2e, 0xc1 });
            emitFloatCmpX86(e, op - 0x61);
        },
        0x67, 0x68 => emitClzCtzX86(e, op == 0x67, true),
        0x79, 0x7a => emitClzCtzX86(e, op == 0x79, false),
        0x69 => b.bytes(&.{ 0xf3, 0x0f, 0xb8, 0xc0 }),
        0x7b => b.bytes(&.{ 0xf3, 0x48, 0x0f, 0xb8, 0xc0 }),
        0x96 => emitX86MinMax(e, false, false),
        0x97 => emitX86MinMax(e, false, true),
        0xa4 => emitX86MinMax(e, true, false),
        0xa5 => emitX86MinMax(e, true, true),
        0x6a => b.bytes(&.{ 0x01, 0xc8 }),
        0x6b => b.bytes(&.{ 0x29, 0xc8 }),
        0x6c => b.bytes(&.{ 0x0f, 0xaf, 0xc1 }),
        0x6d, 0x6e, 0x6f, 0x70 => emitDivX86(e, op, true),
        0x71 => b.bytes(&.{ 0x21, 0xc8 }),
        0x72 => b.bytes(&.{ 0x09, 0xc8 }),
        0x73 => b.bytes(&.{ 0x31, 0xc8 }),
        0x74 => b.bytes(&.{ 0xd3, 0xe0 }),
        0x75 => b.bytes(&.{ 0xd3, 0xf8 }),
        0x76 => b.bytes(&.{ 0xd3, 0xe8 }),
        0x77 => b.bytes(&.{ 0xd3, 0xc0 }),
        0x78 => b.bytes(&.{ 0xd3, 0xc8 }),
        0x7c => b.bytes(&.{ 0x48, 0x01, 0xc8 }),
        0x7d => b.bytes(&.{ 0x48, 0x29, 0xc8 }),
        0x7e => b.bytes(&.{ 0x48, 0x0f, 0xaf, 0xc1 }),
        0x7f, 0x80, 0x81, 0x82 => emitDivX86(e, op, false),
        0x83 => b.bytes(&.{ 0x48, 0x21, 0xc8 }),
        0x84 => b.bytes(&.{ 0x48, 0x09, 0xc8 }),
        0x85 => b.bytes(&.{ 0x48, 0x31, 0xc8 }),
        0x86 => b.bytes(&.{ 0x48, 0xd3, 0xe0 }),
        0x87 => b.bytes(&.{ 0x48, 0xd3, 0xf8 }),
        0x88 => b.bytes(&.{ 0x48, 0xd3, 0xe8 }),
        0x89 => b.bytes(&.{ 0x48, 0xd3, 0xc0 }),
        0x8a => b.bytes(&.{ 0x48, 0xd3, 0xc8 }),
        0x8b => {
            e.constB(0x7fffffff);
            b.bytes(&.{ 0x21, 0xc8 });
        },
        0x8c => {
            e.constB(0x80000000);
            b.bytes(&.{ 0x31, 0xc8 });
        },
        0x8d...0x91 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0 });
            if (op == 0x91) {
                b.bytes(&.{ 0xf3, 0x0f, 0x51, 0xc0 });
            } else {
                b.bytes(&.{ 0x66, 0x0f, 0x3a, 0x0a, 0xc0, switch (op) {
                    0x8d => 2,
                    0x8e => 1,
                    0x8f => 3,
                    else => 0,
                } });
            }
            b.bytes(&.{ 0x66, 0x0f, 0x7e, 0xc0 });
        },
        0x92...0x95 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0x66, 0x0f, 0x6e, 0xc9 });
            b.bytes(&.{ 0xf3, 0x0f, switch (op) {
                0x92 => 0x58,
                0x93 => 0x5c,
                0x94 => 0x59,
                else => 0x5e,
            }, 0xc1 });
            b.bytes(&.{ 0x66, 0x0f, 0x7e, 0xc0 });
        },
        0x98 => {
            b.bytes(&.{ 0xd1, 0xe0, 0xd1, 0xe8, 0xc1, 0xe9, 31, 0xc1, 0xe1, 31, 0x09, 0xc8 });
        },
        0x99 => {
            e.constB(0x7fffffffffffffff);
            b.bytes(&.{ 0x48, 0x21, 0xc8 });
        },
        0x9a => {
            e.constB(0x8000000000000000);
            b.bytes(&.{ 0x48, 0x31, 0xc8 });
        },
        0x9b...0x9f => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            if (op == 0x9f) {
                b.bytes(&.{ 0xf2, 0x0f, 0x51, 0xc0 });
            } else {
                b.bytes(&.{ 0x66, 0x0f, 0x3a, 0x0b, 0xc0, switch (op) {
                    0x9b => 2,
                    0x9c => 1,
                    0x9d => 3,
                    else => 0,
                } });
            }
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
        },
        0xa0...0xa3 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0, 0x66, 0x48, 0x0f, 0x6e, 0xc9 });
            b.bytes(&.{ 0xf2, 0x0f, switch (op) {
                0xa0 => 0x58,
                0xa1 => 0x5c,
                0xa2 => 0x59,
                else => 0x5e,
            }, 0xc1 });
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
        },
        0xa6 => {
            b.bytes(&.{ 0x48, 0xd1, 0xe0, 0x48, 0xd1, 0xe8, 0x48, 0xc1, 0xe9, 63, 0x48, 0xc1, 0xe1, 63, 0x48, 0x09, 0xc8 });
        },
        0xa7, 0xad, 0xbc, 0xbe => b.bytes(&.{ 0x89, 0xc0 }),
        0xac => b.bytes(&.{ 0x48, 0x63, 0xc0 }),
        0xa8 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Trunc(e, 0xc1e0000000200000, 0x41e0000000000000, true, 0);
        },
        0xa9 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Trunc(e, 0xbff0000000000000, 0x41f0000000000000, true, 1);
        },
        0xaa => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Trunc(e, 0xc1e0000000200000, 0x41e0000000000000, true, 0);
        },
        0xab => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Trunc(e, 0xbff0000000000000, 0x41f0000000000000, true, 1);
        },
        0xae => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Trunc(e, 0xc3e0000000000000, 0x43e0000000000000, false, 2);
        },
        0xaf => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Trunc(e, 0xbff0000000000000, 0x43f0000000000000, true, 3);
        },
        0xb0 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Trunc(e, 0xc3e0000000000000, 0x43e0000000000000, false, 2);
        },
        0xb1 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Trunc(e, 0xbff0000000000000, 0x43f0000000000000, true, 3);
        },
        0xfc0000 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Sat(e, 0xc1e0000000000000, 0x41e0000000000000, 0, 0x80000000, 0x7fffffff);
        },
        0xfc0001 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Sat(e, 0, 0x41f0000000000000, 1, 0, 0xffffffff);
        },
        0xfc0002 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Sat(e, 0xc1e0000000000000, 0x41e0000000000000, 0, 0x80000000, 0x7fffffff);
        },
        0xfc0003 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Sat(e, 0, 0x41f0000000000000, 1, 0, 0xffffffff);
        },
        0xfc0004 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Sat(e, 0xc3e0000000000000, 0x43e0000000000000, 2, 0x8000000000000000, 0x7fffffffffffffff);
        },
        0xfc0005 => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0 });
            emitX86Sat(e, 0, 0x43f0000000000000, 3, 0, 0xffffffffffffffff);
        },
        0xfc0006 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Sat(e, 0xc3e0000000000000, 0x43e0000000000000, 2, 0x8000000000000000, 0x7fffffffffffffff);
        },
        0xfc0007 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            emitX86Sat(e, 0, 0x43f0000000000000, 3, 0, 0xffffffffffffffff);
        },
        0xb3 => emitX86Unsigned(e, false, false),
        0xb5 => emitX86Unsigned(e, true, false),
        0xb8 => emitX86Unsigned(e, false, true),
        0xba => emitX86Unsigned(e, true, true),
        0xb2 => {
            b.bytes(&.{ 0xf3, 0x0f, 0x2a, 0xc0, 0x66, 0x0f, 0x7e, 0xc0 });
        },
        0xb4 => {
            b.bytes(&.{ 0xf3, 0x48, 0x0f, 0x2a, 0xc0, 0x66, 0x0f, 0x7e, 0xc0 });
        },
        0xb6 => {
            b.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc0, 0xf2, 0x0f, 0x5a, 0xc0, 0x66, 0x0f, 0x7e, 0xc0 });
        },
        0xb7 => {
            b.bytes(&.{ 0xf2, 0x0f, 0x2a, 0xc0, 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
        },
        0xb9 => {
            b.bytes(&.{ 0xf2, 0x48, 0x0f, 0x2a, 0xc0, 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
        },
        0xbb => {
            b.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc0, 0xf3, 0x0f, 0x5a, 0xc0, 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
        },
        0xbd, 0xbf => {},
        0xc0 => b.bytes(&.{ 0x0f, 0xbe, 0xc0 }),
        0xc1 => b.bytes(&.{ 0x0f, 0xbf, 0xc0 }),
        0xc2 => b.bytes(&.{ 0x48, 0x0f, 0xbe, 0xc0 }),
        0xc3 => b.bytes(&.{ 0x48, 0x0f, 0xbf, 0xc0 }),
        0xc4 => b.bytes(&.{ 0x48, 0x63, 0xc0 }),
        else => e.buf.failed = true,
    }
    if (op >= 0x6a and op <= 0x78) b.bytes(&.{ 0x89, 0xc0 });
}
fn emitFloatCmpX86(e: *Emitter, kind: u32) void {
    const b = &e.buf;
    switch (kind) {
        0 => b.bytes(&.{ 0x0f, 0x94, 0xc0, 0x0f, 0x9b, 0xc1, 0x20, 0xc8, 0x0f, 0xb6, 0xc0 }),
        1 => b.bytes(&.{ 0x0f, 0x95, 0xc0, 0x0f, 0x9a, 0xc1, 0x08, 0xc8, 0x0f, 0xb6, 0xc0 }),
        2 => b.bytes(&.{ 0x0f, 0x92, 0xc0, 0x0f, 0x9b, 0xc1, 0x20, 0xc8, 0x0f, 0xb6, 0xc0 }),
        3 => x86SetCc(e, 0x97),
        4 => b.bytes(&.{ 0x0f, 0x96, 0xc0, 0x0f, 0x9b, 0xc1, 0x20, 0xc8, 0x0f, 0xb6, 0xc0 }),
        else => x86SetCc(e, 0x93),
    }
}
fn emitClzCtzX86(e: *Emitter, is_clz: bool, is32: bool) void {
    const zero_label = e.newLabel();
    const done_label = e.newLabel();
    if (is32) {
        e.buf.bytes(&.{ 0x85, 0xc0 });
    } else {
        e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
    }
    e.jmpCond(0, zero_label);
    if (is32) {
        e.buf.bytes(&.{ 0x0f, if (is_clz) 0xbd else 0xbc, 0xc0 });
        if (is_clz) e.buf.bytes(&.{ 0x83, 0xf0, 31 });
    } else {
        e.buf.bytes(&.{ 0x48, 0x0f, if (is_clz) 0xbd else 0xbc, 0xc0 });
        if (is_clz) e.buf.bytes(&.{ 0x48, 0x83, 0xf0, 63 });
    }
    e.jmp(done_label);
    e.bind(zero_label);
    e.constA(if (is32) 32 else 64, true);
    e.bind(done_label);
}
fn emitDivX86(e: *Emitter, op: u32, is32: bool) void {
    const signed = op == 0x6d or op == 0x6f or op == 0x7f or op == 0x81;
    const is_rem = op == 0x6f or op == 0x70 or op == 0x81 or op == 0x82;
    const trap_label = e.newLabel();
    const overflow_label = e.newLabel();
    const done_label = e.newLabel();
    if (is32) {
        e.buf.bytes(&.{ 0x85, 0xc9 });
    } else {
        e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
    }
    e.jmpCond(0, trap_label);
    if (signed) {
        const ok_label = e.newLabel();
        if (is32) {
            e.buf.bytes(&.{ 0x3d, 0x00, 0x00, 0x00, 0x80 });
            e.jmpCond(1, ok_label);
            e.buf.bytes(&.{ 0x83, 0xf9, 0xff });
        } else {
            e.buf.bytes(&.{ 0x48, 0xba, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80, 0x48, 0x39, 0xd0 });
            e.jmpCond(1, ok_label);
            e.buf.bytes(&.{ 0x48, 0x83, 0xf9, 0xff });
        }
        if (is_rem) {
            const rem_zero_label = e.newLabel();
            e.jmpCond(0, rem_zero_label);
            e.jmp(ok_label);
            e.bind(rem_zero_label);
            e.buf.bytes(&.{ 0x31, 0xc0 });
            e.jmp(done_label);
        } else {
            e.jmpCond(0, overflow_label);
        }
        e.bind(ok_label);
    }
    if (is32) {
        if (signed) {
            e.buf.bytes(&.{ 0x99, 0xf7, 0xf9 });
        } else {
            e.buf.bytes(&.{ 0x31, 0xd2, 0xf7, 0xf1 });
        }
        if (is_rem) e.buf.bytes(&.{ 0x89, 0xd0 });
    } else {
        if (signed) {
            e.buf.bytes(&.{ 0x48, 0x99, 0x48, 0xf7, 0xf9 });
        } else {
            e.buf.bytes(&.{ 0x31, 0xd2, 0x48, 0xf7, 0xf1 });
        }
        if (is_rem) e.buf.bytes(&.{ 0x48, 0x89, 0xd0 });
    }
    const after_label = e.newLabel();
    e.jmp(after_label);
    e.bind(done_label);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_DIV_ZERO);
    e.bind(overflow_label);
    e.trap(wasm.TRAP_INT_OVERFLOW);
    e.bind(after_label);
}
fn armCset(e: *Emitter, cond: u32) void {
    e.buf.word(0x9a9f07e0 | ((cond ^ 1) << 12) | 0);
}
fn emitArmTrunc(e: *Emitter, lo_bits: u64, hi_bits: u64, lo_le: bool, conv_word: u32) void {
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    e.constReg(1, lo_bits);
    e.buf.word(0x9e670021);
    e.buf.word(0x1e612000);
    e.jmpCond(if (lo_le) 8 else 6, trap_label);
    e.constReg(1, hi_bits);
    e.buf.word(0x9e670021);
    e.buf.word(0x1e612000);
    e.jmpCond(7, trap_label);
    e.buf.word(conv_word);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_BAD_CONVERSION);
    e.bind(after_label);
}
fn emitNumericArm(e: *Emitter, op: u32) void {
    const b = &e.buf;
    switch (op) {
        0x45 => {
            b.word(0x7100001f);
            armCset(e, 0);
        },
        0x46...0x4f => {
            b.word(0x6b01001f);
            armCset(e, switch (op) {
                0x46 => 0,
                0x47 => 1,
                0x48 => 11,
                0x49 => 3,
                0x4a => 12,
                0x4b => 8,
                0x4c => 13,
                0x4d => 9,
                0x4e => 10,
                else => 2,
            });
        },
        0x50 => {
            b.word(0xf100001f);
            armCset(e, 0);
        },
        0x51...0x5a => {
            b.word(0xeb01001f);
            armCset(e, switch (op) {
                0x51 => 0,
                0x52 => 1,
                0x53 => 11,
                0x54 => 3,
                0x55 => 12,
                0x56 => 8,
                0x57 => 13,
                0x58 => 9,
                0x59 => 10,
                else => 2,
            });
        },
        0x5b...0x60 => {
            b.word(0x1e270000);
            b.word(0x1e270021);
            b.word(0x1e212000);
            armCset(e, switch (op) {
                0x5b => 0,
                0x5c => 1,
                0x5d => 11,
                0x5e => 12,
                0x5f => 13,
                else => 10,
            });
        },
        0x61...0x66 => {
            b.word(0x9e670000);
            b.word(0x9e670021);
            b.word(0x1e612000);
            armCset(e, switch (op) {
                0x61 => 0,
                0x62 => 1,
                0x63 => 11,
                0x64 => 12,
                0x65 => 13,
                else => 10,
            });
        },
        0x67 => b.word(0x5ac01000),
        0x68 => {
            b.word(0x5ac00000);
            b.word(0x5ac01000);
        },
        0x79 => b.word(0xdac01000),
        0x7a => {
            b.word(0xdac00000);
            b.word(0xdac01000);
        },
        0x69 => {
            b.word(0x2a0003e0);
            b.word(0x9e670000);
            b.word(0x0e205800);
            b.word(0x0e31b800);
            b.word(0x0e013c00);
        },
        0x7b => {
            b.word(0x9e670000);
            b.word(0x0e205800);
            b.word(0x0e31b800);
            b.word(0x0e013c00);
        },
        0x96, 0x97 => {
            b.word(0x1e270000);
            b.word(0x1e270021);
            b.word(if (op == 0x96) @as(u32, 0x1e215800) else @as(u32, 0x1e214800));
            b.word(0x1e260000);
        },
        0xa4, 0xa5 => {
            b.word(0x9e670000);
            b.word(0x9e670021);
            b.word(if (op == 0xa4) @as(u32, 0x1e615800) else @as(u32, 0x1e614800));
            b.word(0x9e660000);
        },
        0x6a => b.word(0x0b010000),
        0x6b => b.word(0x4b010000),
        0x6c => b.word(0x1b017c00),
        0x6d, 0x6e, 0x6f, 0x70 => emitDivArm(e, op, true),
        0x71 => b.word(0x0a010000),
        0x72 => b.word(0x2a010000),
        0x73 => b.word(0x4a010000),
        0x74 => b.word(0x1ac12000),
        0x75 => b.word(0x1ac12800),
        0x76 => b.word(0x1ac12400),
        0x77 => {
            b.word(0x4b0103e1);
            b.word(0x1ac12c00);
        },
        0x78 => b.word(0x1ac12c00),
        0x7c => b.word(0x8b010000),
        0x7d => b.word(0xcb010000),
        0x7e => b.word(0x9b017c00),
        0x7f, 0x80, 0x81, 0x82 => emitDivArm(e, op, false),
        0x83 => b.word(0x8a010000),
        0x84 => b.word(0xaa010000),
        0x85 => b.word(0xca010000),
        0x86 => b.word(0x9ac12000),
        0x87 => b.word(0x9ac12800),
        0x88 => b.word(0x9ac12400),
        0x89 => {
            b.word(0xcb0103e1);
            b.word(0x9ac12c00);
        },
        0x8a => b.word(0x9ac12c00),
        0x8b => {
            e.constB(0x7fffffff);
            b.word(0x0a010000);
        },
        0x8c => {
            e.constB(0x80000000);
            b.word(0x4a010000);
        },
        0x8d...0x91 => {
            b.word(0x1e270000);
            b.word(switch (op) {
                0x8d => 0x1e24c000,
                0x8e => 0x1e254000,
                0x8f => 0x1e25c000,
                0x90 => 0x1e244000,
                else => 0x1e21c000,
            });
            b.word(0x1e260000);
        },
        0x92...0x95 => {
            b.word(0x1e270000);
            b.word(0x1e270021);
            b.word(switch (op) {
                0x92 => 0x1e212800,
                0x93 => 0x1e213800,
                0x94 => 0x1e210800,
                else => 0x1e211800,
            });
            b.word(0x1e260000);
        },
        0x98 => {
            b.word(0x531f7800);
            b.word(0x53017c00);
            b.word(0x531f7c21);
            b.word(0x53010021);
            b.word(0x2a010000);
        },
        0x99 => {
            e.constB(0x7fffffffffffffff);
            b.word(0x8a010000);
        },
        0x9a => {
            e.constB(0x8000000000000000);
            b.word(0xca010000);
        },
        0x9b...0x9f => {
            b.word(0x9e670000);
            b.word(switch (op) {
                0x9b => 0x1e64c000,
                0x9c => 0x1e654000,
                0x9d => 0x1e65c000,
                0x9e => 0x1e644000,
                else => 0x1e61c000,
            });
            b.word(0x9e660000);
        },
        0xa0...0xa3 => {
            b.word(0x9e670000);
            b.word(0x9e670021);
            b.word(switch (op) {
                0xa0 => 0x1e612800,
                0xa1 => 0x1e613800,
                0xa2 => 0x1e610800,
                else => 0x1e611800,
            });
            b.word(0x9e660000);
        },
        0xa8 => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            emitArmTrunc(e, 0xc1e0000000200000, 0x41e0000000000000, true, 0x1e780000);
        },
        0xa9 => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            emitArmTrunc(e, 0xbff0000000000000, 0x41f0000000000000, true, 0x1e790000);
        },
        0xaa => {
            b.word(0x9e670000);
            emitArmTrunc(e, 0xc1e0000000200000, 0x41e0000000000000, true, 0x1e780000);
        },
        0xab => {
            b.word(0x9e670000);
            emitArmTrunc(e, 0xbff0000000000000, 0x41f0000000000000, true, 0x1e790000);
        },
        0xae => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            emitArmTrunc(e, 0xc3e0000000000000, 0x43e0000000000000, false, 0x9e780000);
        },
        0xaf => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            emitArmTrunc(e, 0xbff0000000000000, 0x43f0000000000000, true, 0x9e790000);
        },
        0xb0 => {
            b.word(0x9e670000);
            emitArmTrunc(e, 0xc3e0000000000000, 0x43e0000000000000, false, 0x9e780000);
        },
        0xb1 => {
            b.word(0x9e670000);
            emitArmTrunc(e, 0xbff0000000000000, 0x43f0000000000000, true, 0x9e790000);
        },
        0xfc0000 => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            b.word(0x1e780000);
        },
        0xfc0001 => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            b.word(0x1e790000);
        },
        0xfc0002 => {
            b.word(0x9e670000);
            b.word(0x1e780000);
        },
        0xfc0003 => {
            b.word(0x9e670000);
            b.word(0x1e790000);
        },
        0xfc0004 => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            b.word(0x9e780000);
        },
        0xfc0005 => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            b.word(0x9e790000);
        },
        0xfc0006 => {
            b.word(0x9e670000);
            b.word(0x9e780000);
        },
        0xfc0007 => {
            b.word(0x9e670000);
            b.word(0x9e790000);
        },
        0xb3 => {
            b.word(0x1e230000);
            b.word(0x1e260000);
        },
        0xb5 => {
            b.word(0x9e230000);
            b.word(0x1e260000);
        },
        0xb8 => {
            b.word(0x1e630000);
            b.word(0x9e660000);
        },
        0xba => {
            b.word(0x9e630000);
            b.word(0x9e660000);
        },
        0xa6 => {
            b.word(0xd37ff800);
            b.word(0xd341fc00);
            b.word(0xd37ffc21);
            b.word(0xd3410021);
            b.word(0xaa010000);
        },
        0xa7, 0xad, 0xbc, 0xbe => b.word(0x2a0003e0),
        0xac => b.word(0x93407c00),
        0xb2 => {
            b.word(0x1e220000);
            b.word(0x1e260000);
        },
        0xb4 => {
            b.word(0x9e220000);
            b.word(0x1e260000);
        },
        0xb6 => {
            b.word(0x9e670000);
            b.word(0x1e624000);
            b.word(0x1e260000);
        },
        0xb7 => {
            b.word(0x1e620000);
            b.word(0x9e660000);
        },
        0xb9 => {
            b.word(0x9e620000);
            b.word(0x9e660000);
        },
        0xbb => {
            b.word(0x1e270000);
            b.word(0x1e22c000);
            b.word(0x9e660000);
        },
        0xbd, 0xbf => {},
        0xc0 => b.word(0x13001c00),
        0xc1 => b.word(0x13003c00),
        0xc2 => b.word(0x93401c00),
        0xc3 => b.word(0x93403c00),
        0xc4 => b.word(0x93407c00),
        else => e.buf.failed = true,
    }
}
fn emitDivArm(e: *Emitter, op: u32, is32: bool) void {
    const signed = op == 0x6d or op == 0x6f or op == 0x7f or op == 0x81;
    const is_rem = op == 0x6f or op == 0x70 or op == 0x81 or op == 0x82;
    const trap_label = e.newLabel();
    const overflow_label = e.newLabel();
    const after_label = e.newLabel();
    if (is32) {
        e.buf.word(0x7100003f);
    } else {
        e.buf.word(0xf100003f);
    }
    e.jmpCond(0, trap_label);
    if (signed and !is_rem) {
        const ok_label = e.newLabel();
        if (is32) {
            e.constReg(9, 0x80000000);
            e.buf.word(0x6b09001f);
            e.jmpCond(1, ok_label);
            e.buf.word(0x11000429);
            e.buf.word(0x7100013f);
        } else {
            e.constReg(9, 0x8000000000000000);
            e.buf.word(0xeb09001f);
            e.jmpCond(1, ok_label);
            e.buf.word(0x91000429);
            e.buf.word(0xf100013f);
        }
        e.jmpCond(0, overflow_label);
        e.bind(ok_label);
    }
    if (is_rem) {
        if (is32) {
            e.buf.word(if (signed) 0x1ac10c02 else 0x1ac10802);
            e.buf.word(0x1b018040);
        } else {
            e.buf.word(if (signed) 0x9ac10c02 else 0x9ac10802);
            e.buf.word(0x9b018040);
        }
    } else {
        if (is32) {
            e.buf.word(if (signed) 0x1ac10c00 else 0x1ac10800);
        } else {
            e.buf.word(if (signed) 0x9ac10c00 else 0x9ac10800);
        }
    }
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_DIV_ZERO);
    e.bind(overflow_label);
    e.trap(wasm.TRAP_INT_OVERFLOW);
    e.bind(after_label);
}
fn memOpInfo(op: u32, size: *u32, is_store: *bool, signed: *bool, is32: *bool) void {
    is_store.* = op >= 0x36;
    signed.* = op == 0x2c or op == 0x2e or op == 0x30 or op == 0x32 or op == 0x34;
    is32.* = op == 0x28 or op == 0x2a or (op >= 0x2c and op <= 0x2f) or op == 0x36 or op == 0x38 or op == 0x3a or op == 0x3b;
    size.* = switch (op) {
        0x28, 0x2a, 0x34, 0x35, 0x36, 0x38, 0x3e => 4,
        0x29, 0x2b, 0x37, 0x39 => 8,
        0x2c, 0x2d, 0x30, 0x31, 0x3a, 0x3c => 1,
        else => 2,
    };
}
fn emitMem(e: *Emitter, op: u32, offset: u64, addr_slot: u32, val_slot: u32, dst_slot: u32, addr64: bool) void {
    var size: u32 = 0;
    var is_store = false;
    var signed = false;
    var is32 = false;
    memOpInfo(op, &size, &is_store, &signed, &is32);
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    e.loadSlot(0, addr_slot);
    if (is_store) e.loadSlot(2, val_slot);
    if (e.arch == 1) {
        if (!addr64) e.buf.bytes(&.{ 0x89, 0xc0 });
        if (offset != 0) {
            e.constB(offset);
            e.buf.bytes(&.{ 0x48, 0x01, 0xc8 });
            e.jmpCond(2, trap_label);
        }
        e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
        e.buf.u32le(@offsetOf(Env, "mem_len_ptr"));
        e.buf.bytes(&.{ 0x48, 0x8b, 0x09 });
        e.buf.bytes(&.{ 0x48, 0x83, 0xe9, @truncate(size) });
        e.jmpCond(2, trap_label);
        e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
        e.jmpCond(5, trap_label);
        e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
        e.buf.u32le(@offsetOf(Env, "mem_data_ptr"));
        e.buf.bytes(&.{ 0x48, 0x8b, 0x09 });
        if (is_store) {
            switch (size) {
                1 => e.buf.bytes(&.{ 0x88, 0x14, 0x01 }),
                2 => e.buf.bytes(&.{ 0x66, 0x89, 0x14, 0x01 }),
                4 => e.buf.bytes(&.{ 0x89, 0x14, 0x01 }),
                else => e.buf.bytes(&.{ 0x48, 0x89, 0x14, 0x01 }),
            }
        } else {
            if (size == 8) {
                e.buf.bytes(&.{ 0x48, 0x8b, 0x04, 0x01 });
            } else if (size == 4) {
                if (signed) {
                    e.buf.bytes(&.{ 0x48, 0x63, 0x04, 0x01 });
                } else {
                    e.buf.bytes(&.{ 0x8b, 0x04, 0x01 });
                }
            } else if (size == 2) {
                if (signed and is32) {
                    e.buf.bytes(&.{ 0x0f, 0xbf, 0x04, 0x01 });
                } else if (signed) {
                    e.buf.bytes(&.{ 0x48, 0x0f, 0xbf, 0x04, 0x01 });
                } else {
                    e.buf.bytes(&.{ 0x0f, 0xb7, 0x04, 0x01 });
                }
            } else {
                if (signed and is32) {
                    e.buf.bytes(&.{ 0x0f, 0xbe, 0x04, 0x01 });
                } else if (signed) {
                    e.buf.bytes(&.{ 0x48, 0x0f, 0xbe, 0x04, 0x01 });
                } else {
                    e.buf.bytes(&.{ 0x0f, 0xb6, 0x04, 0x01 });
                }
            }
            if (is32) e.buf.bytes(&.{ 0x89, 0xc0 });
            e.storeSlot(dst_slot);
            e.zeroSlotHi(dst_slot);
        }
    } else {
        if (!addr64) e.buf.word(0x2a0003e0);
        if (offset != 0) {
            e.constReg(11, offset);
            e.buf.word(0x8b0b0000);
            e.buf.word(0xeb0b001f);
            e.jmpCond(2, trap_label);
        }
        e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_len_ptr")) / 8) << 10) | (20 << 5) | 10);
        e.buf.word(0xf9400000 | (10 << 5) | 10);
        e.buf.word(0xf1000000 | (size << 10) | (10 << 5) | 10);
        e.jmpCond(2, trap_label);
        e.buf.word(0xeb0a001f);
        e.jmpCond(5, trap_label);
        e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_data_ptr")) / 8) << 10) | (20 << 5) | 10);
        e.buf.word(0xf9400000 | (10 << 5) | 10);
        e.buf.word(0x8b00014a);
        if (is_store) {
            e.buf.word(switch (size) {
                1 => 0x39000142,
                2 => 0x79000142,
                4 => 0xb9000142,
                else => 0xf9000142,
            });
        } else {
            if (size == 8) {
                e.buf.word(0xf9400140);
            } else if (size == 4) {
                e.buf.word(if (signed) 0xb9800140 else 0xb9400140);
            } else if (size == 2) {
                e.buf.word(if (signed) (if (is32) 0x79c00140 else 0x79800140) else 0x79400140);
            } else {
                e.buf.word(if (signed) (if (is32) 0x39c00140 else 0x39800140) else 0x39400140);
            }
            if (is32) e.buf.word(0x2a0003e0);
            e.storeSlot(dst_slot);
            e.zeroSlotHi(dst_slot);
        }
    }
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(after_label);
}
fn emitMemPtrX86(e: *Emitter, comptime field: []const u8, mem_idx: u32) void {
    e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
    e.buf.u32le(@offsetOf(Env, field));
    if (mem_idx == 0) {
        e.buf.bytes(&.{ 0x48, 0x8b, 0x09 });
    } else if (mem_idx * 8 <= 127) {
        e.buf.bytes(&.{ 0x48, 0x8b, 0x49, @truncate(mem_idx * 8) });
    } else {
        e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
        e.buf.u32le(mem_idx * 8);
    }
}
fn emitMemPtrArm(e: *Emitter, comptime field: []const u8, mem_idx: u32) void {
    e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, field)) / 8) << 10) | (20 << 5) | 10);
    if (mem_idx <= 4095) {
        e.buf.word(0xf9400000 | (mem_idx << 10) | (10 << 5) | 10);
    } else {
        e.constReg(11, mem_idx * 8);
        e.buf.word(0x8b0b014a);
        e.buf.word(0xf940014a);
    }
}
fn emitAtomicX86(e: *Emitter, ins: wasm.Instr, sp: u32, addr64: bool, mem_idx: u32) bool {
    const sub: u32 = ins.op & 0xffff;
    if (sub == 3) {
        e.buf.bytes(&.{ 0x0f, 0xae, 0xf0 });
        return true;
    }
    if (sub < 0x10 or sub > 0x4e) return false;
    const sizes = [_]u32{ 4, 8, 1, 2, 1, 2, 4 };
    const size = sizes[(sub - 0x10) % 7];
    const is_load = sub <= 0x16;
    const is_store = sub >= 0x17 and sub <= 0x1d;
    const is_cmpxchg = sub >= 0x48;
    const group: u32 = if (sub >= 0x1e and sub < 0x48) (sub - 0x1e) / 7 else 0;
    const npops: u32 = if (is_load) 1 else if (is_cmpxchg) 3 else 2;
    const addr_slot = sp - npops;
    const trap_label = e.newLabel();
    const unalign_label = e.newLabel();
    const after_label = e.newLabel();
    e.loadSlot(0, addr_slot);
    if (!addr64) e.buf.bytes(&.{ 0x89, 0xc0 });
    if (ins.b != 0) {
        e.constB(ins.b);
        e.buf.bytes(&.{ 0x48, 0x01, 0xc8 });
        e.jmpCond(2, trap_label);
    }
    emitMemPtrX86(e, "mem_len_ptr", mem_idx);
    e.buf.bytes(&.{ 0x48, 0x83, 0xe9, @truncate(size) });
    e.jmpCond(2, trap_label);
    e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
    e.jmpCond(5, trap_label);
    if (size > 1) {
        e.buf.bytes(&.{ 0x48, 0xa9 });
        e.buf.u32le(size - 1);
        e.jmpCond(1, unalign_label);
    }
    emitMemPtrX86(e, "mem_data_ptr", mem_idx);
    e.buf.bytes(&.{ 0x48, 0x8d, 0x0c, 0x01 });
    const pfx = struct {
        fn emit(em: *Emitter, sz: u32) void {
            if (sz == 2) em.buf.byte(0x66);
            if (sz == 8) em.buf.byte(0x48);
        }
    }.emit;
    if (is_load) {
        switch (size) {
            1 => e.buf.bytes(&.{ 0x0f, 0xb6, 0x01 }),
            2 => e.buf.bytes(&.{ 0x0f, 0xb7, 0x01 }),
            4 => e.buf.bytes(&.{ 0x8b, 0x01 }),
            else => e.buf.bytes(&.{ 0x48, 0x8b, 0x01 }),
        }
        e.buf.bytes(&.{ 0x0f, 0xae, 0xf0 });
    } else if (is_store) {
        e.loadSlot(2, addr_slot + 1);
        pfx(e, size);
        e.buf.bytes(&.{ if (size == 1) @as(u8, 0x86) else @as(u8, 0x87), 0x11 });
    } else if (is_cmpxchg) {
        e.loadSlot(0, addr_slot + 1);
        e.loadSlot(2, addr_slot + 2);
        e.buf.byte(0xf0);
        pfx(e, size);
        e.buf.bytes(&.{ 0x0f, if (size == 1) @as(u8, 0xb0) else @as(u8, 0xb1), 0x11 });
        switch (size) {
            1 => e.buf.bytes(&.{ 0x0f, 0xb6, 0xc0 }),
            2 => e.buf.bytes(&.{ 0x0f, 0xb7, 0xc0 }),
            4 => e.buf.bytes(&.{ 0x89, 0xc0 }),
            else => {},
        }
    } else if (group == 0 or group == 1) {
        e.loadSlot(2, addr_slot + 1);
        if (group == 1) {
            pfx(e, size);
            e.buf.bytes(&.{ if (size == 1) @as(u8, 0xf6) else @as(u8, 0xf7), 0xda });
        }
        e.buf.byte(0xf0);
        pfx(e, size);
        e.buf.bytes(&.{ 0x0f, if (size == 1) @as(u8, 0xc0) else @as(u8, 0xc1), 0x11 });
        e.buf.bytes(&.{ 0x48, 0x89, 0xd0 });
        switch (size) {
            1 => e.buf.bytes(&.{ 0x0f, 0xb6, 0xc0 }),
            2 => e.buf.bytes(&.{ 0x0f, 0xb7, 0xc0 }),
            4 => e.buf.bytes(&.{ 0x89, 0xc0 }),
            else => {},
        }
    } else if (group == 5) {
        e.loadSlot(2, addr_slot + 1);
        pfx(e, size);
        e.buf.bytes(&.{ if (size == 1) @as(u8, 0x86) else @as(u8, 0x87), 0x11 });
        e.buf.bytes(&.{ 0x48, 0x89, 0xd0 });
        switch (size) {
            1 => e.buf.bytes(&.{ 0x0f, 0xb6, 0xc0 }),
            2 => e.buf.bytes(&.{ 0x0f, 0xb7, 0xc0 }),
            4 => e.buf.bytes(&.{ 0x89, 0xc0 }),
            else => {},
        }
    } else {
        e.loadSlot(2, addr_slot + 1);
        const retry = e.newLabel();
        e.bind(retry);
        switch (size) {
            1 => e.buf.bytes(&.{ 0x0f, 0xb6, 0x01 }),
            2 => e.buf.bytes(&.{ 0x0f, 0xb7, 0x01 }),
            4 => e.buf.bytes(&.{ 0x8b, 0x01 }),
            else => e.buf.bytes(&.{ 0x48, 0x8b, 0x01 }),
        }
        e.buf.bytes(&.{ 0x49, 0x89, 0xc0 });
        const op_byte: u8 = switch (group) {
            2 => 0x21,
            3 => 0x09,
            else => 0x31,
        };
        e.buf.bytes(&.{ 0x49, op_byte, 0xd0 });
        e.buf.byte(0xf0);
        if (size == 2) e.buf.byte(0x66);
        if (size == 8) e.buf.bytes(&.{ 0x4c, 0x0f, 0xb1, 0x01 }) else e.buf.bytes(&.{ 0x44, 0x0f, if (size == 1) @as(u8, 0xb0) else @as(u8, 0xb1), 0x01 });
        e.jmpCond(1, retry);
        switch (size) {
            1 => e.buf.bytes(&.{ 0x0f, 0xb6, 0xc0 }),
            2 => e.buf.bytes(&.{ 0x0f, 0xb7, 0xc0 }),
            4 => e.buf.bytes(&.{ 0x89, 0xc0 }),
            else => {},
        }
    }
    if (!is_store) {
        e.storeSlot(addr_slot);
        e.zeroSlotHi(addr_slot);
    }
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(unalign_label);
    e.trap(wasm.TRAP_OOB | TRAP_VARIANT_UNALIGNED);
    e.bind(after_label);
    return true;
}
fn scalarShiftA(e: *Emitter, kind: u8, imm: u32) void {
    if (imm == 0) return;
    if (e.arch == 1) {
        const opc: u8 = switch (kind) {
            0 => 0xe8,
            1 => 0xf8,
            else => 0xe0,
        };
        e.buf.bytes(&.{ 0x48, 0xc1, opc, @truncate(imm) });
    } else if (kind == 0) {
        e.buf.word(0xd340fc00 | (imm << 16));
    } else if (kind == 1) {
        e.buf.word(0x9340fc00 | (imm << 16));
    } else {
        e.buf.word(0xd3400000 | ((64 - imm) << 16) | ((63 - imm) << 10));
    }
}
fn scalarAndConstA(e: *Emitter, mask: u64) void {
    if (mask == 0xffffffffffffffff) return;
    if (e.arch == 1) {
        if (mask == 0xffffffff) {
            e.buf.bytes(&.{ 0x89, 0xc0 });
        } else {
            e.buf.byte(0x48);
            e.buf.byte(0x25);
            e.buf.u32le(@truncate(mask));
        }
    } else {
        var k: u32 = 0;
        var v: u64 = mask + 1;
        while (v > 1) : (v >>= 1) k += 1;
        e.buf.word(0x92400000 | ((k - 1) << 10));
    }
}
fn scalarSignExtendA(e: *Emitter, size: u32) void {
    if (e.arch == 1) {
        switch (size) {
            1 => e.buf.bytes(&.{ 0x48, 0x0f, 0xbe, 0xc0 }),
            2 => e.buf.bytes(&.{ 0x48, 0x0f, 0xbf, 0xc0 }),
            else => e.buf.bytes(&.{ 0x48, 0x63, 0xc0 }),
        }
    } else {
        e.buf.word(switch (size) {
            1 => @as(u32, 0x93401c00),
            2 => @as(u32, 0x93403c00),
            else => @as(u32, 0x93407c00),
        });
    }
}
fn scalarOpAB(e: *Emitter, kind: u8) void {
    if (e.arch == 1) {
        switch (kind) {
            0 => e.buf.bytes(&.{ 0x48, 0x09, 0xc8 }),
            1 => e.buf.bytes(&.{ 0x48, 0x21, 0xc8 }),
            2 => e.buf.bytes(&.{ 0x48, 0x31, 0xc8 }),
            else => e.buf.bytes(&.{ 0x48, 0x0f, 0xaf, 0xc1 }),
        }
    } else {
        e.buf.word(switch (kind) {
            0 => @as(u32, 0xaa010000),
            1 => @as(u32, 0x8a010000),
            2 => @as(u32, 0xca010000),
            else => @as(u32, 0x9b017c00),
        });
    }
}
fn loadVec(e: *Emitter, reg: u32, slot: u32) void {
    if (e.arch == 1) {
        e.buf.bytes(&.{ 0xf3, 0x0f, 0x7e, @truncate(0x83 + reg * 8) });
        e.buf.u32le(slot * 8);
        e.buf.bytes(&.{ 0xf3, 0x0f, 0x7e, 0x9b });
        e.buf.u32le((e.hi_base + slot) * 8);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, @truncate(0xc0 + reg * 8 + 3) });
    } else {
        const off: u32 = @intCast(@offsetOf(Env, "scratch"));
        e.loadSlot(9, slot);
        e.buf.word(0xf9000000 | ((off / 8) << 10) | (20 << 5) | 9);
        e.loadSlot(9, e.hi_base + slot);
        e.buf.word(0xf9000000 | (((off + 8) / 8) << 10) | (20 << 5) | 9);
        e.buf.word(0x3cc00000 | (off << 12) | (20 << 5) | reg);
    }
}
fn storeVec(e: *Emitter, slot: u32) void {
    if (e.arch == 1) {
        e.buf.bytes(&.{ 0x66, 0x0f, 0xd6, 0x83 });
        e.buf.u32le(slot * 8);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xd8, 0x4e });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xd6, 0x9b });
        e.buf.u32le((e.hi_base + slot) * 8);
    } else {
        const off: u32 = @intCast(@offsetOf(Env, "scratch"));
        e.buf.word(0x3c800000 | (off << 12) | (20 << 5));
        e.buf.word(0xf9400000 | ((off / 8) << 10) | (20 << 5) | 9);
        e.buf.word(0xaa0903e0);
        e.storeSlot(slot);
        e.buf.word(0xf9400000 | (((off + 8) / 8) << 10) | (20 << 5) | 9);
        e.buf.word(0xaa0903e0);
        e.storeSlotHi(slot);
    }
}
fn x86VecOp(e: *Emitter, pfx: u8, opc: u8) void {
    if (pfx != 0) e.buf.byte(pfx);
    e.buf.bytes(&.{ 0x0f, opc, 0xc1 });
}
fn armVecOp(e: *Emitter, base: u32, size_log: u32) void {
    e.buf.word(base | (size_log << 22) | (1 << 16));
}
fn armVecOp2(e: *Emitter, base: u32, size_log: u32) void {
    e.buf.word(base | (size_log << 22));
}
fn emitAtomicArm(e: *Emitter, ins: wasm.Instr, sp: u32, addr64: bool, mem_idx: u32) bool {
    const sub: u32 = ins.op & 0xffff;
    if (sub == 3) {
        e.buf.word(0xd5033bbf);
        return true;
    }
    if (sub < 0x10 or sub > 0x4e) return false;
    const sizes = [_]u32{ 4, 8, 1, 2, 1, 2, 4 };
    const size = sizes[(sub - 0x10) % 7];
    const size_log: u32 = switch (size) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    const is_load = sub <= 0x16;
    const is_store = sub >= 0x17 and sub <= 0x1d;
    const is_cmpxchg = sub >= 0x48;
    const group: u32 = if (sub >= 0x1e and sub < 0x48) (sub - 0x1e) / 7 else 0;
    const npops: u32 = if (is_load) 1 else if (is_cmpxchg) 3 else 2;
    const addr_slot = sp - npops;
    const trap_label = e.newLabel();
    const unalign_label = e.newLabel();
    const after_label = e.newLabel();
    e.loadSlot(0, addr_slot);
    if (!addr64) e.buf.word(0x2a0003e0);
    if (is_cmpxchg) {
        e.loadSlot(3, addr_slot + 1);
        if (size < 8) {
            e.buf.word(0x92400000 | ((size * 8 - 1) << 10) | (3 << 5) | 3);
        }
        e.loadSlot(2, addr_slot + 2);
    } else if (!is_load) {
        e.loadSlot(2, addr_slot + 1);
    }
    if (ins.b != 0) {
        e.constReg(11, ins.b);
        e.buf.word(0xab0b0000);
        e.jmpCond(3, trap_label);
    }
    emitMemPtrArm(e, "mem_len_ptr", mem_idx);
    e.buf.word(0xf1000000 | (size << 10) | (10 << 5) | 10);
    e.jmpCond(2, trap_label);
    e.buf.word(0xeb0a001f);
    e.jmpCond(5, trap_label);
    if (size > 1) {
        const k: u32 = size_log;
        e.buf.word(0x92400000 | ((k - 1) << 10) | 11);
        e.buf.word(0xf1000000 | (11 << 5) | 31);
        e.jmpCond(1, unalign_label);
    }
    emitMemPtrArm(e, "mem_data_ptr", mem_idx);
    e.buf.word(0x8b000140);
    if (is_load) {
        e.buf.word((size_log << 30) | 0x08dffc00);
    } else if (is_store) {
        e.buf.word((size_log << 30) | 0x089ffc02);
    } else if (is_cmpxchg) {
        const retry = e.newLabel();
        const done = e.newLabel();
        e.bind(retry);
        e.buf.word((size_log << 30) | 0x085ffc04);
        e.buf.word(0xeb03009f);
        e.jmpCond(1, done);
        e.buf.word((size_log << 30) | 0x0809fc02);
        e.addFixup(e.buf.len, retry, 2);
        e.buf.word(0x35000009);
        e.bind(done);
        e.buf.word(0xaa0403e0);
    } else {
        const retry = e.newLabel();
        e.bind(retry);
        e.buf.word((size_log << 30) | 0x085ffc03);
        e.buf.word(switch (group) {
            0 => @as(u32, 0x8b020064),
            1 => @as(u32, 0xcb020064),
            2 => @as(u32, 0x8a020064),
            3 => @as(u32, 0xaa020064),
            4 => @as(u32, 0xca020064),
            else => @as(u32, 0xaa0203e4),
        });
        e.buf.word((size_log << 30) | 0x0809fc04);
        e.addFixup(e.buf.len, retry, 2);
        e.buf.word(0x35000009);
        e.buf.word(0xaa0303e0);
    }
    if (!is_store) {
        e.storeSlot(addr_slot);
        e.zeroSlotHi(addr_slot);
    }
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(unalign_label);
    e.trap(wasm.TRAP_OOB | TRAP_VARIANT_UNALIGNED);
    e.bind(after_label);
    return true;
}
fn emitWaitFast(e: *Emitter, ins: wasm.Instr, sp: u32, addr64: bool, mem_idx: u32, shared: bool) bool {
    const sub: u32 = ins.op & 0xffff;
    if (sub > 2) return false;
    if (sub != 0 and !shared) return false;
    const size: u32 = if (sub == 2) 8 else 4;
    const addr_slot = sp - (if (sub == 0) @as(u32, 2) else @as(u32, 3));
    const trap_label = e.newLabel();
    const unalign_label = e.newLabel();
    const after_label = e.newLabel();
    const done_label = e.newLabel();
    const zero_label = e.newLabel();
    const timeout_label = e.newLabel();
    if (sub == 0) e.fuelCheckSlot(sp - 1, 0, false);
    if (e.arch == 1) {
        e.loadSlot(0, addr_slot);
        if (!addr64) e.buf.bytes(&.{ 0x89, 0xc0 });
        e.loadSlot(1, addr_slot + 1);
        if (size == 4) e.buf.bytes(&.{ 0x89, 0xc9 });
        if (ins.b != 0) {
            e.buf.bytes(&.{ 0x48, 0xba });
            e.buf.u64le(ins.b);
            e.buf.bytes(&.{ 0x48, 0x01, 0xd0 });
            e.jmpCond(2, trap_label);
        }
        e.buf.bytes(&.{ 0x49, 0x8b, 0x94, 0x24 });
        e.buf.u32le(@offsetOf(Env, "mem_len_ptr"));
        if (mem_idx == 0) {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x12 });
        } else if (mem_idx * 8 <= 127) {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x52, @truncate(mem_idx * 8) });
        } else {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x92 });
            e.buf.u32le(mem_idx * 8);
        }
        e.buf.bytes(&.{ 0x48, 0x83, 0xea, @truncate(size) });
        e.jmpCond(2, trap_label);
        e.buf.bytes(&.{ 0x48, 0x39, 0xd0 });
        e.jmpCond(5, trap_label);
        e.buf.bytes(&.{ 0x48, 0xa9 });
        e.buf.u32le(size - 1);
        e.jmpCond(1, unalign_label);
        if (sub == 0) {
            e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
            e.jmpCond(0, zero_label);
            if (!shared) {
                e.jmp(zero_label);
            } else {
                e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
                e.buf.u32le(@offsetOf(Env, "inst"));
                e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
                e.buf.u32le(@intCast(@offsetOf(wasm.Instance, "mem_shared")));
                e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
                e.jmpCond(0, zero_label);
                e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
                e.buf.u32le(mem_idx * 8);
                e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
                e.jmpCond(0, zero_label);
                const woff: u32 = @intCast(@offsetOf(wasm.SharedMemory, "waiter_count"));
                if (woff <= 127) {
                    e.buf.bytes(&.{ 0x83, 0x78, @truncate(woff), 0 });
                } else {
                    e.buf.bytes(&.{ 0x83, 0xb8 });
                    e.buf.u32le(woff);
                    e.buf.byte(0);
                }
                e.jmpCond(0, zero_label);
            }
            e.atomicHelperSeq(ins, sp);
            e.jmp(after_label);
        } else {
        e.buf.bytes(&.{ 0x49, 0x8b, 0x94, 0x24 });
        e.buf.u32le(@offsetOf(Env, "mem_data_ptr"));
        if (mem_idx == 0) {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x12 });
        } else if (mem_idx * 8 <= 127) {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x52, @truncate(mem_idx * 8) });
        } else {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x92 });
            e.buf.u32le(mem_idx * 8);
        }
        e.buf.bytes(&.{ 0x48, 0x8d, 0x14, 0x02 });
        if (size == 4) {
            e.buf.bytes(&.{ 0x8b, 0x02 });
        } else {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x02 });
        }
        e.buf.bytes(&.{ 0x0f, 0xae, 0xf0 });
        e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
        e.jmpCond(1, done_label);
        e.loadSlot(0, addr_slot + 2);
        e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
        e.jmpCond(0, timeout_label);
        }
    } else {
        e.loadSlot(0, addr_slot);
        if (!addr64) e.buf.word(0x2a0003e0);
        e.loadSlot(2, addr_slot + 1);
        if (size == 4) e.buf.word(0x2a0203e2);
        if (ins.b != 0) {
            e.constReg(11, ins.b);
            e.buf.word(0xab0b0000);
            e.jmpCond(3, trap_label);
        }
        emitMemPtrArm(e, "mem_len_ptr", mem_idx);
        e.buf.word(0xf1000000 | (size << 10) | (10 << 5) | 10);
        e.jmpCond(2, trap_label);
        e.buf.word(0xeb0a001f);
        e.jmpCond(5, trap_label);
        const k: u32 = if (size == 4) 2 else 3;
        e.buf.word(0x92400000 | ((k - 1) << 10) | 11);
        e.buf.word(0xf1000000 | (11 << 5) | 31);
        e.jmpCond(1, unalign_label);
        if (sub == 0) {
            a64Cbz(e, 2, zero_label);
            if (!shared) {
                e.jmp(zero_label);
            } else {
                a64Ldr(e, 9, 20, @intCast(@offsetOf(Env, "inst")));
                a64Ldr(e, 9, 9, @intCast(@offsetOf(wasm.Instance, "mem_shared")));
                a64Cbz(e, 9, zero_label);
                if (mem_idx <= 4095) {
                    a64Ldr(e, 9, 9, mem_idx * 8);
                } else {
                    e.constReg(11, mem_idx * 8);
                    a64Add(e, 9, 9, 11);
                    a64Ldr(e, 9, 9, 0);
                }
                a64Cbz(e, 9, zero_label);
                a64LdrW(e, 8, 9, @intCast(@offsetOf(wasm.SharedMemory, "waiter_count")));
                a64Cbz(e, 8, zero_label);
            }
            e.atomicHelperSeq(ins, sp);
            e.jmp(after_label);
        } else {
            emitMemPtrArm(e, "mem_data_ptr", mem_idx);
            e.buf.word(0x8b000140);
            const size_log: u32 = if (size == 4) 2 else 3;
            e.buf.word((size_log << 30) | 0x08dffc03);
            e.buf.word(0xeb02007f);
            e.jmpCond(1, done_label);
            e.loadSlot(0, addr_slot + 2);
            a64Cbz(e, 0, timeout_label);
        }
    }
    e.atomicHelperSeq(ins, sp);
    e.jmp(after_label);
    e.bind(done_label);
    e.constA(1, true);
    e.storeSlot(addr_slot);
    e.zeroSlotHi(addr_slot);
    e.jmp(after_label);
    e.bind(zero_label);
    e.constA(0, true);
    e.storeSlot(addr_slot);
    e.zeroSlotHi(addr_slot);
    e.jmp(after_label);
    e.bind(timeout_label);
    e.constA(2, true);
    e.storeSlot(addr_slot);
    e.zeroSlotHi(addr_slot);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(unalign_label);
    e.trap(wasm.TRAP_OOB | TRAP_VARIANT_UNALIGNED);
    e.bind(after_label);
    return true;
}
fn simdLaneExtract(e: *Emitter, src_slot: u32, dst_slot: u32, size: u32, lane: u32, signed: bool) void {
    const half = (lane * size) / 8;
    const shift = ((lane * size) % 8) * 8;
    if (half == 0) {
        e.loadSlot(0, src_slot);
    } else {
        e.loadSlotHi(0, src_slot);
    }
    scalarShiftA(e, 0, shift);
    if (size < 8) scalarAndConstA(e, (@as(u64, 1) << @intCast(size * 8)) - 1);
    if (signed and size < 8) {
        scalarSignExtendA(e, size);
        scalarAndConstA(e, 0xffffffff);
    }
    e.storeSlot(dst_slot);
    e.zeroSlotHi(dst_slot);
}
fn simdLaneReplace(e: *Emitter, vec_slot: u32, val_slot: u32, dst_slot: u32, tmp_slot: u32, size: u32, lane: u32) void {
    const half = (lane * size) / 8;
    const shift = ((lane * size) % 8) * 8;
    if (dst_slot != vec_slot) {
        if (half == 0) {
            e.loadSlotHi(0, vec_slot);
            e.storeSlotHi(dst_slot);
        } else {
            e.loadSlot(0, vec_slot);
            e.storeSlot(dst_slot);
        }
    }
    if (half == 0) {
        e.loadSlot(0, vec_slot);
    } else {
        e.loadSlotHi(0, vec_slot);
    }
    const lane_mask: u64 = if (size >= 8) 0xffffffffffffffff else ((@as(u64, 1) << @intCast(size * 8)) - 1) << @intCast(shift);
    e.constB(~lane_mask);
    scalarOpAB(e, 1);
    e.storeSlot(tmp_slot);
    e.loadSlot(0, val_slot);
    if (size < 8) scalarAndConstA(e, (@as(u64, 1) << @intCast(size * 8)) - 1);
    scalarShiftA(e, 2, shift);
    e.loadSlot(1, tmp_slot);
    scalarOpAB(e, 0);
    if (half == 0) {
        e.storeSlot(dst_slot);
    } else {
        e.storeSlotHi(dst_slot);
    }
}
fn simdSplat(e: *Emitter, src_slot: u32, dst_slot: u32, sub: u32) void {
    e.loadSlot(0, src_slot);
    switch (sub) {
        15 => {
            scalarAndConstA(e, 0xff);
            e.constB(0x0101010101010101);
            scalarOpAB(e, 3);
        },
        16 => {
            scalarAndConstA(e, 0xffff);
            e.constB(0x0001000100010001);
            scalarOpAB(e, 3);
        },
        17, 19 => {
            scalarAndConstA(e, 0xffffffff);
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x48, 0x89, 0xc1 });
            } else {
                e.buf.word(0xaa0003e1);
            }
            scalarShiftA(e, 2, 32);
            scalarOpAB(e, 0);
        },
        else => {},
    }
    e.storeSlot(dst_slot);
    e.storeSlotHi(dst_slot);
}
fn simdIntBinary(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, dst_slot: u32) bool {
    const size: u32 = if (sub >= 96 and sub <= 123) 1 else if (sub >= 128 and sub <= 155) 2 else if (sub >= 160 and sub <= 191) 4 else if (sub >= 192 and sub <= 223) 8 else return false;
    const base: u32 = if (size == 1) 96 else if (size == 2) 128 else if (size == 4) 160 else 192;
    const rel = sub - base;
    const size_log: u32 = switch (size) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    if (e.arch == 1) {
        const opc: u8 = switch (rel) {
            14 => switch (size) {
                1 => @as(u8, 0xfc),
                2 => @as(u8, 0xfd),
                4 => @as(u8, 0xfe),
                else => @as(u8, 0xd4),
            },
            17 => switch (size) {
                1 => @as(u8, 0xf8),
                2 => @as(u8, 0xf9),
                4 => @as(u8, 0xfa),
                else => @as(u8, 0xfb),
            },
            15 => if (size == 1) @as(u8, 0xec) else if (size == 2) @as(u8, 0xed) else return false,
            16 => if (size == 1) @as(u8, 0xdc) else if (size == 2) @as(u8, 0xdd) else return false,
            18 => if (size == 1) @as(u8, 0xe8) else if (size == 2) @as(u8, 0xe9) else return false,
            19 => if (size == 1) @as(u8, 0xd8) else if (size == 2) @as(u8, 0xd9) else return false,
            21 => if (size == 2) @as(u8, 0xd5) else if (size == 4 or size == 8) @as(u8, 0) else return false,
            22, 23, 24, 25 => if (size == 4) @as(u8, 0) else if (rel == 22 and size == 2) @as(u8, 0xea) else if (rel == 23 and size == 1) @as(u8, 0xda) else if (rel == 24 and size == 2) @as(u8, 0xee) else if (rel == 25 and size == 1) @as(u8, 0xde) else return false,
            27 => if (size == 1) @as(u8, 0xe0) else if (size == 2) @as(u8, 0xe3) else return false,
            else => return false,
        };
        loadVec(e, 0, a_slot);
        loadVec(e, 1, b_slot);
        if (opc == 0 and rel == 21) {
            if (size == 4) x86MulI32(e) else x86MulI64(e);
        } else if (opc == 0) {
            const unsigned = rel == 23 or rel == 25;
            const is_min = rel == 22 or rel == 23;
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe1 });
            if (unsigned) {
                x86ConstVec(e, 5, 0x8000000080000000);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xd5 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xe5 });
            }
            if (is_min) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x66, 0xe2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd4 });
            } else {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x66, 0xd4 });
            }
            e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xc2 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xc2 });
        } else {
            x86VecOp(e, 0x66, opc);
        }
    } else {
        const arm_base: u32 = switch (rel) {
            14 => 0x4e208400,
            17 => 0x6e208400,
            15 => if (size <= 4) @as(u32, 0x4e200c00) else return false,
            16 => if (size <= 4) @as(u32, 0x6e200c00) else return false,
            18 => if (size <= 4) @as(u32, 0x4e202c00) else return false,
            19 => if (size <= 4) @as(u32, 0x6e202c00) else return false,
            21 => if (size <= 4) @as(u32, 0x4e209c00) else return false,
            22 => if (size <= 4) @as(u32, 0x4e206c00) else return false,
            23 => if (size <= 4) @as(u32, 0x6e206c00) else return false,
            24 => if (size <= 4) @as(u32, 0x4e206400) else return false,
            25 => if (size <= 4) @as(u32, 0x6e206400) else return false,
            27 => if (size <= 2) @as(u32, 0x6e201400) else return false,
            else => return false,
        };
        loadVec(e, 0, a_slot);
        loadVec(e, 1, b_slot);
        armVecOp(e, arm_base, size_log);
    }
    storeVec(e, dst_slot);
    return true;
}
fn simdIntCmp(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, dst_slot: u32) bool {
    var size: u32 = 0;
    var kind: u32 = 0;
    if (sub >= 35 and sub <= 64) {
        size = if (sub <= 44) 1 else if (sub <= 54) 2 else 4;
        kind = sub - (if (size == 1) @as(u32, 35) else if (size == 2) @as(u32, 45) else @as(u32, 55));
    } else if (sub >= 214 and sub <= 219) {
        size = 8;
        kind = switch (sub) {
            214 => 0,
            215 => 1,
            216 => 2,
            217 => 4,
            218 => 6,
            else => 8,
        };
    } else return false;
    const size_log: u32 = switch (size) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    if (e.arch == 2) {
        const swapped = kind == 2 or kind == 3 or kind == 6 or kind == 7;
        const arm_base: u32 = switch (kind) {
            0, 1 => 0x6e208c00,
            2, 4 => 0x4e203400,
            3, 5 => 0x6e203400,
            6, 8 => 0x4e203c00,
            else => 0x6e203c00,
        };
        if (swapped) {
            loadVec(e, 0, b_slot);
            loadVec(e, 1, a_slot);
        } else {
            loadVec(e, 0, a_slot);
            loadVec(e, 1, b_slot);
        }
        armVecOp(e, arm_base, size_log);
        if (kind == 1) armVecOp2(e, 0x6e205800, 0);
        storeVec(e, dst_slot);
        return true;
    }
    if (size == 8 and kind != 0 and kind != 1) {
        const lt = kind == 2 or kind == 8;
        const negate = kind == 6 or kind == 8;
        const x_slot = if (lt) a_slot else b_slot;
        const y_slot = if (lt) b_slot else a_slot;
        loadVec(e, 0, y_slot);
        loadVec(e, 1, x_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc0, 0xf5 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc9, 0xf5 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x66, 0xc1 });
        storeVec(e, dst_slot + 2);
        loadVec(e, 0, x_slot);
        loadVec(e, 1, y_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc0, 0xf5 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc9, 0xf5 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x76, 0xc1 });
        storeVec(e, dst_slot + 3);
        loadVec(e, 0, y_slot);
        loadVec(e, 1, x_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc0, 0xa0 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc9, 0xa0 });
        x86ConstVec(e, 2, 0x8000000080000000);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc2 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xca });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x66, 0xc1 });
        storeVec(e, dst_slot + 4);
        loadVec(e, 0, dst_slot + 2);
        loadVec(e, 1, dst_slot + 3);
        loadVec(e, 2, dst_slot + 4);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xca });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xc1 });
        if (negate) {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x76, 0xc9 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc1 });
        }
        storeVec(e, dst_slot);
        return true;
    }
    const unsigned_kind = kind == 3 or kind == 5 or kind == 7 or kind == 9;
    const swapped = kind == 2 or kind == 3 or kind == 8 or kind == 9;
    const negate = kind == 1 or kind == 6 or kind == 7 or kind == 8 or kind == 9;
    if (swapped) {
        loadVec(e, 0, b_slot);
        loadVec(e, 1, a_slot);
    } else {
        loadVec(e, 0, a_slot);
        loadVec(e, 1, b_slot);
    }
    if (unsigned_kind) {
        const sign_mask: u64 = switch (size) {
            1 => 0x8080808080808080,
            2 => 0x8000800080008000,
            else => 0x8000000080000000,
        };
        e.buf.bytes(&.{ 0x48, 0xb8 });
        e.buf.u64le(sign_mask);
        e.buf.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xd0 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xd2 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc2 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xca });
    }
    if (kind == 0 or kind == 1) {
        x86VecOp(e, 0x66, switch (size) {
            1 => @as(u8, 0x74),
            2 => @as(u8, 0x75),
            else => @as(u8, 0x76),
        });
        if (size == 8) {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xd0, 0x4e });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xc2 });
        }
    } else {
        x86VecOp(e, 0x66, switch (size) {
            1 => @as(u8, 0x64),
            2 => @as(u8, 0x65),
            else => @as(u8, 0x66),
        });
    }
    if (negate) {
        e.buf.bytes(&.{ 0x66, 0x0f, 0x76, 0xc9 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc1 });
    }
    storeVec(e, dst_slot);
    return true;
}
fn simdFloatCmp(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, dst_slot: u32) bool {
    if (sub < 65 or sub > 76) return false;
    const is64 = sub >= 71;
    const kind = sub - (if (is64) @as(u32, 71) else @as(u32, 65));
    const swapped = if (e.arch == 1) (kind == 3 or kind == 5) else (kind == 2 or kind == 4);
    if (swapped) {
        loadVec(e, 0, b_slot);
        loadVec(e, 1, a_slot);
    } else {
        loadVec(e, 0, a_slot);
        loadVec(e, 1, b_slot);
    }
    if (e.arch == 1) {
        const imm: u8 = switch (kind) {
            0 => 0,
            1 => 4,
            2, 3 => 1,
            else => 2,
        };
        if (is64) e.buf.byte(0x66);
        e.buf.bytes(&.{ 0x0f, 0xc2, 0xc1, imm });
    } else {
        const arm_base: u32 = switch (kind) {
            0, 1 => 0x4e20e400,
            2, 3 => 0x6ea0e400,
            else => 0x6e20e400,
        };
        armVecOp(e, arm_base + (if (is64) @as(u32, 0x400000) else 0), 0);
        if (kind == 1) armVecOp2(e, 0x6e205800, 0);
    }
    storeVec(e, dst_slot);
    return true;
}
fn x86ConstVec(e: *Emitter, reg: u32, pat: u64) void {
    e.buf.bytes(&.{ 0x48, 0xb8 });
    e.buf.u64le(pat);
    e.buf.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, @truncate(0xc0 + reg * 8) });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, @truncate(0xc0 + reg * 9) });
}
fn x86MulI32(e: *Emitter) void {
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0xf4, 0xd1 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc0, 0xb1 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc9, 0xb1 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0xf4, 0xc1 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xd2, 0x88 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc0, 0x88 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x62, 0xd0 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc2 });
}
fn x86MulI64(e: *Emitter) void {
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0xf4, 0xd1 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x73, 0xd4, 0x20 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0xf4, 0xe1 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe9 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x73, 0xd5, 0x20 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0xf4, 0xe8 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0xd4, 0xe5 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x73, 0xf4, 0x20 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0xd4, 0xd4 });
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc2 });
}
fn x86Extend(e: *Emitter, dst_size: u32, high: bool, signed: bool) void {
    e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xd2 });
    if (signed) {
        if (dst_size == 2) {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x64, 0xd0 });
        } else {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
            if (dst_size == 4) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xe2, 0x0f });
            } else {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xe2, 0x1f });
            }
        }
    }
    const punpck: u8 = switch (dst_size) {
        2 => if (high) @as(u8, 0x68) else @as(u8, 0x60),
        4 => if (high) @as(u8, 0x69) else @as(u8, 0x61),
        else => if (high) @as(u8, 0x6a) else @as(u8, 0x62),
    };
    e.buf.bytes(&.{ 0x66, 0x0f, punpck, 0xc2 });
}
fn simdShift(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, dst_slot: u32) bool {
    const size: u32 = switch (sub) {
        107, 108, 109 => 1,
        139, 140, 141 => 2,
        171, 172, 173 => 4,
        203, 204, 205 => 8,
        else => return false,
    };
    const base: u32 = if (size == 1) 107 else if (size == 2) 139 else if (size == 4) 171 else 203;
    const kind = sub - base;
    const size_log: u32 = switch (size) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    if (e.arch == 1) {
        if (size == 1) {
            loadVec(e, 0, a_slot);
            e.loadSlot(0, b_slot);
            scalarAndConstA(e, 7);
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc8 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xd2 });
            if (kind == 1) e.buf.bytes(&.{ 0x66, 0x0f, 0x64, 0xd0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x60, 0xe2 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x68, 0xea });
            const sopc: u8 = switch (kind) {
                0 => @as(u8, 0xf1),
                1 => @as(u8, 0xe1),
                else => @as(u8, 0xd1),
            };
            e.buf.bytes(&.{ 0x66, 0x0f, sopc, 0xe1 });
            e.buf.bytes(&.{ 0x66, 0x0f, sopc, 0xe9 });
            if (kind == 0) {
                x86ConstVec(e, 2, 0x00ff00ff00ff00ff);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xea });
            }
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc4 });
            e.buf.bytes(&.{ 0x66, 0x0f, if (kind == 1) @as(u8, 0x63) else @as(u8, 0x67), 0xc5 });
            storeVec(e, dst_slot);
            return true;
        }
        if (size == 8 and kind == 1) {
            loadVec(e, 0, a_slot);
            e.loadSlot(0, b_slot);
            scalarAndConstA(e, 63);
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc8 });
            e.buf.bytes(&.{ 0xf7, 0xd8, 0x83, 0xc0, 0x40 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6e, 0xd8 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xe2, 0x1f });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xd2, 0xf5 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xd3, 0xe1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xf3, 0xd3 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xe2 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc4 });
            storeVec(e, dst_slot);
            return true;
        }
        loadVec(e, 0, a_slot);
        e.loadSlot(0, b_slot);
        scalarAndConstA(e, size * 8 - 1);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6e, 0xc8 });
        const opc: u8 = switch (kind) {
            0 => switch (size) {
                2 => @as(u8, 0xf1),
                4 => @as(u8, 0xf2),
                else => @as(u8, 0xf3),
            },
            1 => if (size == 2) @as(u8, 0xe1) else @as(u8, 0xe2),
            else => switch (size) {
                2 => @as(u8, 0xd1),
                4 => @as(u8, 0xd2),
                else => @as(u8, 0xd3),
            },
        };
        x86VecOp(e, 0x66, opc);
    } else {
        loadVec(e, 0, a_slot);
        e.loadSlot(9, b_slot);
        const k: u32 = size_log + 3;
        e.buf.word(0x92400000 | ((k - 1) << 10) | (9 << 5) | 9);
        if (kind != 0) e.buf.word(0xcb0903e9);
        e.buf.word(0x4e000c00 | ((@as(u32, 1) << @intCast(size_log)) << 16) | (9 << 5) | 1);
        armVecOp(e, if (kind == 2) @as(u32, 0x6e204400) else @as(u32, 0x4e204400), size_log);
    }
    storeVec(e, dst_slot);
    return true;
}
fn simdUnaryInt(e: *Emitter, sub: u32, a_slot: u32, dst_slot: u32) bool {
    const size: u32 = switch (sub) {
        96, 97, 98 => 1,
        128, 129 => 2,
        160, 161 => 4,
        192, 193 => 8,
        else => return false,
    };
    const is_abs = sub == 96 or sub == 128 or sub == 160 or sub == 192;
    const is_popcnt = sub == 98;
    const size_log: u32 = switch (size) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    if (is_abs and size == 8) {
        for ([_]bool{ false, true }) |hi| {
            if (hi) e.loadSlotHi(0, a_slot) else e.loadSlot(0, a_slot);
            e.storeSlot(dst_slot + 1);
            scalarShiftA(e, 1, 63);
            e.storeSlot(dst_slot + 2);
            e.loadSlot(1, dst_slot + 1);
            scalarOpAB(e, 2);
            e.loadSlot(1, dst_slot + 2);
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x48, 0x29, 0xc8 });
            } else {
                e.buf.word(0xcb010000);
            }
            if (hi) e.storeSlotHi(dst_slot) else e.storeSlot(dst_slot);
        }
        return true;
    }
    if (is_popcnt and e.arch == 1) {
        loadVec(e, 0, a_slot);
        const pats = [_]u64{ 0x5555555555555555, 0x3333333333333333, 0x0f0f0f0f0f0f0f0f };
        for (pats, 0..) |pat, step| {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc8 });
            if (step < 2) e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xd1, if (step == 0) @as(u8, 1) else @as(u8, 2) });
            if (step == 2) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xd1, 4 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xfc, 0xc1 });
            }
            e.buf.bytes(&.{ 0x48, 0xb8 });
            e.buf.u64le(pat);
            e.buf.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xd0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xd2 });
            if (step == 2) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xc2 });
            } else {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xca });
                if (step == 0) {
                    e.buf.bytes(&.{ 0x66, 0x0f, 0xf8, 0xc1 });
                } else {
                    e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xc2 });
                    e.buf.bytes(&.{ 0x66, 0x0f, 0xfc, 0xc1 });
                }
            }
        }
        storeVec(e, dst_slot);
        return true;
    }
    if (e.arch == 2) {
        loadVec(e, 0, a_slot);
        if (is_popcnt) {
            armVecOp2(e, 0x4e205800, 0);
            storeVec(e, dst_slot);
            return true;
        }
        armVecOp2(e, if (is_abs) @as(u32, 0x4e20b800) else @as(u32, 0x6e20b800), size_log);
        storeVec(e, dst_slot);
        return true;
    }
    if (is_abs) {
        loadVec(e, 0, a_slot);
        if (size == 1) {
            e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc9 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x64, 0xc8 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xf8, 0xc1 });
        } else {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc8 });
            if (size == 2) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xe1, 0x0f });
            } else {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xe1, 0x1f });
            }
            e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc1 });
            x86VecOp(e, 0x66, if (size == 2) @as(u8, 0xf9) else @as(u8, 0xfa));
        }
    } else {
        loadVec(e, 1, a_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc0 });
        x86VecOp(e, 0x66, switch (size) {
            1 => @as(u8, 0xf8),
            2 => @as(u8, 0xf9),
            4 => @as(u8, 0xfa),
            else => @as(u8, 0xfb),
        });
    }
    storeVec(e, dst_slot);
    return true;
}
fn vecBlend(e: *Emitter, mask_slot: u32, true_slot: u32, false_slot: u32, dst_slot: u32) void {
    if (e.arch == 1) {
        loadVec(e, 0, true_slot);
        loadVec(e, 1, false_slot);
        loadVec(e, 2, mask_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xc2 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd1 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xc2 });
    } else {
        loadVec(e, 0, mask_slot);
        loadVec(e, 1, true_slot);
        loadVec(e, 2, false_slot);
        e.buf.word(0x6e621c20);
    }
    storeVec(e, dst_slot);
}
fn vecCmpLt(e: *Emitter, x_slot: u32, y_slot: u32, is64: bool, dst_slot: u32) void {
    if (e.arch == 1) {
        loadVec(e, 0, x_slot);
        loadVec(e, 1, y_slot);
        if (is64) e.buf.byte(0x66);
        e.buf.bytes(&.{ 0x0f, 0xc2, 0xc1, 1 });
    } else {
        loadVec(e, 0, y_slot);
        loadVec(e, 1, x_slot);
        armVecOp(e, 0x6ea0e400 + (if (is64) @as(u32, 0x400000) else 0), 0);
    }
    storeVec(e, dst_slot);
}
fn vecCmpEq(e: *Emitter, x_slot: u32, y_slot: u32, is64: bool, dst_slot: u32) void {
    if (e.arch == 1) {
        loadVec(e, 0, x_slot);
        loadVec(e, 1, y_slot);
        if (is64) e.buf.byte(0x66);
        e.buf.bytes(&.{ 0x0f, 0xc2, 0xc1, 0 });
    } else {
        loadVec(e, 0, x_slot);
        loadVec(e, 1, y_slot);
        armVecOp(e, 0x4e20e400 + (if (is64) @as(u32, 0x400000) else 0), 0);
    }
    storeVec(e, dst_slot);
}
fn vecBinaryOp(e: *Emitter, kind: u8, x_slot: u32, y_slot: u32, is64: bool, dst_slot: u32) void {
    loadVec(e, 0, x_slot);
    loadVec(e, 1, y_slot);
    if (e.arch == 1) {
        if (kind == 2) {
            if (is64) e.buf.byte(0x66);
            e.buf.bytes(&.{ 0x0f, 0x58, 0xc1 });
        } else {
            x86VecOp(e, 0x66, if (kind == 0) @as(u8, 0xdb) else @as(u8, 0xeb));
        }
    } else if (kind == 2) {
        armVecOp(e, 0x4e20d400 + (if (is64) @as(u32, 0x400000) else 0), 0);
    } else {
        armVecOp(e, if (kind == 0) @as(u32, 0x4e201c00) else @as(u32, 0x4ea01c00), 0);
    }
    storeVec(e, dst_slot);
}
fn simdFloatMinMax(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, dst_slot: u32) bool {
    const is64 = (sub >= 244 and sub <= 247) or sub == 271 or sub == 272;
    const is32 = (sub >= 232 and sub <= 235) or sub == 269 or sub == 270;
    if (!is64 and !is32) return false;
    const is_min = sub == 232 or sub == 244 or sub == 269 or sub == 271;
    const is_max = sub == 233 or sub == 245 or sub == 270 or sub == 272;
    const a2 = dst_slot + 2;
    const b2 = dst_slot + 3;
    const mask = dst_slot + 4;
    const val = dst_slot + 5;
    const eq = dst_slot + 6;
    const zero = dst_slot + 7;
    e.loadSlot(0, a_slot);
    e.storeSlot(a2);
    e.loadSlotHi(0, a_slot);
    e.storeSlotHi(a2);
    e.loadSlot(0, b_slot);
    e.storeSlot(b2);
    e.loadSlotHi(0, b_slot);
    e.storeSlotHi(b2);
    if (is_min or sub == 235 or sub == 247) {
        vecCmpLt(e, a2, b2, is64, mask);
    } else {
        vecCmpLt(e, b2, a2, is64, mask);
    }
    if (is_min or is_max) {
        vecBlend(e, mask, a2, b2, dst_slot);
    } else {
        vecBlend(e, mask, b2, a2, dst_slot);
        return true;
    }
    vecBinaryOp(e, 2, a2, b2, is64, val);
    if (e.arch == 1) {
        loadVec(e, 0, a2);
        loadVec(e, 1, b2);
        if (is64) e.buf.byte(0x66);
        e.buf.bytes(&.{ 0x0f, 0xc2, 0xc1, 3 });
        storeVec(e, mask);
    } else {
        vecCmpEq(e, a2, a2, is64, mask);
        vecCmpEq(e, b2, b2, is64, eq);
        vecBinaryOp(e, 0, mask, eq, is64, mask);
        loadVec(e, 0, mask);
        armVecOp2(e, 0x6e205800, 0);
        storeVec(e, mask);
    }
    vecBlend(e, mask, val, dst_slot, dst_slot);
    e.constA(0, false);
    e.storeSlot(zero);
    e.storeSlotHi(zero);
    vecCmpEq(e, a2, zero, is64, mask);
    vecCmpEq(e, b2, zero, is64, eq);
    vecBinaryOp(e, 0, mask, eq, is64, mask);
    vecBinaryOp(e, if (is_min) @as(u8, 1) else @as(u8, 0), a2, b2, is64, val);
    vecBlend(e, mask, val, dst_slot, dst_slot);
    return true;
}
fn simdFloatBinary(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, dst_slot: u32) bool {
    const is64 = sub >= 240 and sub <= 243;
    if (!is64 and !(sub >= 228 and sub <= 231)) return false;
    const kind = sub - (if (is64) @as(u32, 240) else @as(u32, 228));
    loadVec(e, 0, a_slot);
    loadVec(e, 1, b_slot);
    if (e.arch == 1) {
        const opc: u8 = switch (kind) {
            0 => 0x58,
            1 => 0x5c,
            2 => 0x59,
            else => 0x5e,
        };
        x86VecOp(e, if (is64) @as(u8, 0x66) else 0, opc);
    } else {
        const arm_base: u32 = switch (kind) {
            0 => 0x4e20d400,
            1 => 0x4ea0d400,
            2 => 0x6e20dc00,
            else => 0x6e20fc00,
        };
        armVecOp(e, arm_base + (if (is64) @as(u32, 0x400000) else 0), 0);
    }
    storeVec(e, dst_slot);
    return true;
}
fn simdFloatUnary(e: *Emitter, sub: u32, a_slot: u32, dst_slot: u32) bool {
    const is64 = sub == 116 or sub == 117 or sub == 122 or sub == 148 or sub == 236 or sub == 237 or sub == 239;
    const is32 = sub == 103 or sub == 104 or sub == 105 or sub == 106 or sub == 224 or sub == 225 or sub == 227;
    if (!is64 and !is32) return false;
    const kind: u32 = switch (sub) {
        224, 236 => 0,
        225, 237 => 1,
        227, 239 => 2,
        103, 116 => 3,
        104, 117 => 4,
        105, 122 => 5,
        else => 6,
    };
    if (e.arch == 1 and kind >= 3) {
        const pfx: u8 = if (is64) 0x66 else 0;
        const sign_pat: u64 = if (is64) 0x8000000000000000 else 0x8000000080000000;
        const abs_pat: u64 = if (is64) 0x7fffffffffffffff else 0x7fffffff7fffffff;
        const magic_pat: u64 = if (is64) 0x4330000000000000 else 0x4b0000004b000000;
        const one_pat: u64 = if (is64) 0x3ff0000000000000 else 0x3f8000003f800000;
        loadVec(e, 0, a_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
        x86ConstVec(e, 4, sign_pat);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xd4 });
        x86ConstVec(e, 4, magic_pat);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xd4 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
        if (pfx != 0) e.buf.byte(pfx);
        e.buf.bytes(&.{ 0x0f, 0x58, 0xea });
        if (pfx != 0) e.buf.byte(pfx);
        e.buf.bytes(&.{ 0x0f, 0x5c, 0xea });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
        x86ConstVec(e, 3, abs_pat);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe3 });
        x86ConstVec(e, 3, magic_pat);
        if (pfx != 0) e.buf.byte(pfx);
        e.buf.bytes(&.{ 0x0f, 0xc2, 0xe3, 0x01 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xdb });
        if (pfx != 0) e.buf.byte(pfx);
        e.buf.bytes(&.{ 0x0f, 0xc2, 0xd8, 0x04 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe3 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xec });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xe0 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xec });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc5 });
        storeVec(e, dst_slot + 2);
        loadVec(e, 0, dst_slot + 2);
        if (kind != 6) {
            loadVec(e, 1, a_slot);
            if (kind == 3 or kind == 4) {
                if (kind == 3) {
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
                    if (pfx != 0) e.buf.byte(pfx);
                    e.buf.bytes(&.{ 0x0f, 0xc2, 0xd1, 0x01 });
                } else {
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd1 });
                    if (pfx != 0) e.buf.byte(pfx);
                    e.buf.bytes(&.{ 0x0f, 0xc2, 0xd0, 0x01 });
                }
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
                x86ConstVec(e, 5, one_pat);
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, if (kind == 3) @as(u8, 0x58) else @as(u8, 0x5c), 0xe5 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd0 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xe2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc4 });
            } else {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xd2 });
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0xc2, 0xd1, 0x01 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe1 });
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0xc2, 0xe0, 0x01 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xd4 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe1 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xed });
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0xc2, 0xe5, 0x01 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0xc2, 0xe9, 0x01 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe5 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
                x86ConstVec(e, 3, one_pat);
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0x5c, 0xeb });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xea });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd0 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xea });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc5 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
                x86ConstVec(e, 3, one_pat);
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0x58, 0xeb });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xec });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xe0 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xec });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc5 });
            }
        }
        loadVec(e, 1, a_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xe4 });
        if (pfx != 0) e.buf.byte(pfx);
        e.buf.bytes(&.{ 0x0f, 0xc2, 0xd4, 0x00 });
        x86ConstVec(e, 4, sign_pat);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe1 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe2 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd0 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xe2 });
        e.buf.bytes(&.{ 0x0f, 0x28, 0xc4 });
        storeVec(e, dst_slot);
        return true;
    }
    loadVec(e, 0, a_slot);
    if (e.arch == 1) {
        switch (kind) {
            0, 1 => {
                const mask: u64 = if (is64) (if (kind == 0) @as(u64, 0x7fffffffffffffff) else @as(u64, 0x8000000000000000)) else (if (kind == 0) @as(u64, 0x7fffffff7fffffff) else @as(u64, 0x8000000080000000));
                e.buf.bytes(&.{ 0x48, 0xb8 });
                e.buf.u64le(mask);
                e.buf.bytes(&.{ 0x66, 0x48, 0x0f, 0x6e, 0xc8 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xc9 });
                if (is64) e.buf.byte(0x66);
                e.buf.bytes(&.{ 0x0f, if (kind == 0) @as(u8, 0x54) else @as(u8, 0x57), 0xc1 });
            },
            else => {
                if (is64) e.buf.byte(0x66);
                e.buf.bytes(&.{ 0x0f, 0x51, 0xc0 });
            },
        }
    } else {
        const arm_base: u32 = switch (kind) {
            0 => 0x4ea0f800,
            1 => 0x6ea0f800,
            2 => 0x6ea1f800,
            3 => 0x4ea18800,
            4 => 0x4e219800,
            5 => 0x4ea19800,
            else => 0x4e218800,
        };
        armVecOp2(e, arm_base + (if (is64) @as(u32, 0x400000) else 0), 0);
    }
    storeVec(e, dst_slot);
    return true;
}
fn simdNarrowExtend(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, dst_slot: u32) bool {
    if (sub == 101 or sub == 102 or sub == 133 or sub == 134) {
        const src_size: u32 = if (sub <= 102) 2 else 4;
        const signed = sub == 101 or sub == 133;
        if (e.arch == 1) {
            loadVec(e, 0, a_slot);
            loadVec(e, 1, b_slot);
            if (sub == 134) {
                x86ConstVec(e, 2, 0x0000800000008000);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xfa, 0xc2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xfa, 0xca });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6b, 0xc1 });
                x86ConstVec(e, 2, 0x8000800080008000);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc2 });
            } else {
                x86VecOp(e, 0x66, if (src_size == 2) (if (signed) @as(u8, 0x63) else @as(u8, 0x67)) else @as(u8, 0x6b));
            }
        } else {
            loadVec(e, 0, a_slot);
            loadVec(e, 1, b_slot);
            const use_base: u32 = switch (sub) {
                101 => 0x0e214800,
                102 => 0x2e212800,
                133 => 0x0e614800,
                else => 0x2e612800,
            };
            e.buf.word(use_base);
            e.buf.word(use_base | 0x40000000 | (1 << 5));
        }
        storeVec(e, dst_slot);
        return true;
    }
    if ((sub >= 135 and sub <= 138) or (sub >= 167 and sub <= 170) or (sub >= 199 and sub <= 202)) {
        const dst_size: u32 = if (sub <= 138) 2 else if (sub <= 170) 4 else 8;
        const rel = sub - (if (dst_size == 2) @as(u32, 135) else if (dst_size == 4) @as(u32, 167) else @as(u32, 199));
        const high = rel == 1 or rel == 3;
        const signed = rel < 2;
        loadVec(e, 0, a_slot);
        if (e.arch == 2) {
            var base: u32 = 0x0f00a400 + dst_size * 0x40000;
            if (!signed) base += 0x20000000;
            if (high) base += 0x40000000;
            e.buf.word(base);
        } else {
            const punpck: u8 = switch (dst_size) {
                2 => if (high) @as(u8, 0x68) else @as(u8, 0x60),
                4 => if (high) @as(u8, 0x69) else @as(u8, 0x61),
                else => if (high) @as(u8, 0x6a) else @as(u8, 0x62),
            };
            if (signed) {
                if (dst_size == 8) {
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc8 });
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xe1, 0x1f });
                    e.buf.bytes(&.{ 0x66, 0x0f, punpck, 0xc1 });
                } else {
                    e.buf.bytes(&.{ 0x66, 0x0f, punpck, 0xc0 });
                    if (dst_size == 2) {
                        e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xe0, 0x08 });
                    } else {
                        e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xe0, 0x10 });
                    }
                }
            } else {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc9 });
                e.buf.bytes(&.{ 0x66, 0x0f, punpck, 0xc1 });
            }
        }
        storeVec(e, dst_slot);
        return true;
    }
    if ((sub >= 156 and sub <= 159) or (sub >= 188 and sub <= 191) or (sub >= 220 and sub <= 223)) {
        const dst_size: u32 = if (sub <= 159) 2 else if (sub <= 191) 4 else 8;
        const rel = sub - (if (dst_size == 2) @as(u32, 156) else if (dst_size == 4) @as(u32, 188) else @as(u32, 220));
        const high = rel == 1 or rel == 3;
        const signed = rel < 2;
        if (e.arch == 1) {
            loadVec(e, 0, a_slot);
            x86Extend(e, dst_size, high, signed);
            storeVec(e, dst_slot + 2);
            loadVec(e, 0, b_slot);
            x86Extend(e, dst_size, high, signed);
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc8 });
            loadVec(e, 0, dst_slot + 2);
            if (dst_size == 2) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xd5, 0xc1 });
            } else if (dst_size == 4) {
                x86MulI32(e);
            } else {
                x86MulI64(e);
            }
            storeVec(e, dst_slot);
            return true;
        }
        loadVec(e, 0, a_slot);
        loadVec(e, 1, b_slot);
        var base: u32 = switch (dst_size) {
            2 => 0x0e20c000,
            4 => 0x0e60c000,
            else => 0x0ea0c000,
        };
        if (!signed) base += 0x20000000;
        if (high) base += 0x40000000;
        e.buf.word(base | (1 << 16));
        storeVec(e, dst_slot);
        return true;
    }
    if (sub >= 124 and sub <= 127) {
        const dst_size: u32 = if (sub <= 125) 2 else 4;
        const signed = sub == 124 or sub == 126;
        if (e.arch == 1) {
            loadVec(e, 0, a_slot);
            if (dst_size == 2) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xd2 });
                if (signed) e.buf.bytes(&.{ 0x66, 0x0f, 0x64, 0xd0 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x60, 0xe2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x68, 0xea });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd4 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xd2, 0x10 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xfd, 0xe2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xf4, 0x10 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xe4, 0x10 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd5 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xd2, 0x10 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xfd, 0xea });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xf5, 0x10 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x72, 0xe5, 0x10 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc4 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6b, 0xc5 });
            } else if (signed) {
                x86ConstVec(e, 2, 0x0001000100010001);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xf5, 0xc2 });
            } else {
                x86ConstVec(e, 2, 0x8000800080008000);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc2 });
                x86ConstVec(e, 2, 0x0001000100010001);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xf5, 0xc2 });
                x86ConstVec(e, 2, 0x0001000000010000);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xfe, 0xc2 });
            }
            storeVec(e, dst_slot);
            return true;
        }
        loadVec(e, 0, a_slot);
        var base: u32 = 0x4e002800 + (if (dst_size == 2) @as(u32, 0x200000) else @as(u32, 0x600000));
        if (!signed) base += 0x20000000;
        e.buf.word(base);
        storeVec(e, dst_slot);
        return true;
    }
    if (sub == 186) {
        if (e.arch == 2) return false;
        loadVec(e, 0, a_slot);
        loadVec(e, 1, b_slot);
        x86VecOp(e, 0x66, 0xf5);
        storeVec(e, dst_slot);
        return true;
    }
    if (sub == 130 or sub == 273) {
        loadVec(e, 0, a_slot);
        loadVec(e, 1, b_slot);
        if (e.arch == 1) {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xe5, 0xd1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xd5, 0xc1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xd4, 0x0e });
            x86ConstVec(e, 5, 0x0001000100010001);
            e.buf.bytes(&.{ 0x66, 0x0f, 0xfd, 0xe5 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xd4, 0x01 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xf2, 0x01 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xfd, 0xd4 });
            x86ConstVec(e, 5, 0x8000800080008000);
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe2 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x75, 0xe5 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x71, 0xe4, 0x0f });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xfd, 0xd4 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc2 });
            storeVec(e, dst_slot);
            return true;
        }
        e.buf.word(0x6e61b400);
        storeVec(e, dst_slot);
        return true;
    }
    return false;
}
fn simdConvert(e: *Emitter, sub: u32, a_slot: u32, dst_slot: u32) bool {
    if (e.arch == 1) {
        const is64 = sub == 252 or sub == 253 or sub == 259 or sub == 260 or sub == 254 or sub == 255;
        if (sub == 248 or sub == 249 or sub == 252 or sub == 253 or sub == 257 or sub == 258 or sub == 259 or sub == 260) {
            const unsigned = sub == 249 or sub == 253 or sub == 258 or sub == 260;
            const pfx: u8 = if (is64) 0x66 else 0;
            loadVec(e, 0, a_slot);
            if (!unsigned) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
                x86ConstVec(e, 4, if (is64) @as(u64, 0x41e0000000000000) else @as(u64, 0x4f0000004f000000));
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0xc2, 0xd4, 0x05 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
                if (pfx != 0) e.buf.byte(pfx);
                e.buf.bytes(&.{ 0x0f, 0xc2, 0xed, 0x03 });
                e.buf.bytes(&.{ if (is64) @as(u8, 0x66) else @as(u8, 0xf3), 0x0f, if (is64) @as(u8, 0xe6) else @as(u8, 0x5b), 0xc0 });
                if (is64) {
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xd2, 0x88 });
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xed, 0x88 });
                    x86ConstVec(e, 3, 0xffffffffffffffff);
                    e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc9 });
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xd9 });
                    e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xd3 });
                    e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xeb });
                }
                x86ConstVec(e, 4, 0x7fffffff7fffffff);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd0 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xd4 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xea });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc5 });
                storeVec(e, dst_slot);
                return true;
            }
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
            x86ConstVec(e, 4, if (is64) @as(u64, 0x41e0000000000000) else @as(u64, 0x4f0000004f000000));
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0xc2, 0xd4, 0x05 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xda });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0x5c, 0xec });
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0x54, 0xea });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0x55, 0xd4 });
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0x56, 0xea });
            e.buf.bytes(&.{ if (is64) @as(u8, 0x66) else @as(u8, 0xf3), 0x0f, if (is64) @as(u8, 0xe6) else @as(u8, 0x5b), 0xed });
            if (is64) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xdb, 0x88 });
                x86ConstVec(e, 2, 0xffffffffffffffff);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc9 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xd1 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xda });
            }
            x86ConstVec(e, 4, 0x8000000080000000);
            e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xe3 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xec });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xe4 });
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0xc2, 0xd4, 0x01 });
            if (is64) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xd2, 0x88 });
                x86ConstVec(e, 3, 0xffffffffffffffff);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc9 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xd9 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xd3 });
            }
            e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd5 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc2 });
            storeVec(e, dst_slot + 2);
            loadVec(e, 0, a_slot);
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xd0 });
            x86ConstVec(e, 4, if (is64) @as(u64, 0x41f0000000000000) else @as(u64, 0x4f8000004f800000));
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0xc2, 0xd4, 0x05 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
            if (pfx != 0) e.buf.byte(pfx);
            e.buf.bytes(&.{ 0x0f, 0xc2, 0xed, 0x03 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xea });
            if (is64) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xed, 0x88 });
                x86ConstVec(e, 3, 0xffffffffffffffff);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc9 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xd9 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xeb });
            }
            loadVec(e, 1, dst_slot + 2);
            e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xe9 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc5 });
            storeVec(e, dst_slot);
            return true;
        }
        if (sub == 251 or sub == 254 or sub == 255) {
            loadVec(e, 0, a_slot);
            if (sub != 254) {
                x86ConstVec(e, 2, 0x8000000080000000);
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc2 });
            }
            if (sub == 251) {
                e.buf.bytes(&.{ 0x0f, 0x5b, 0xc0 });
                x86ConstVec(e, 2, 0x4f0000004f000000);
                e.buf.bytes(&.{ 0x0f, 0x58, 0xc2 });
            } else {
                e.buf.bytes(&.{ 0xf3, 0x0f, 0xe6, 0xc0 });
                if (sub == 255) {
                    x86ConstVec(e, 2, 0x41e0000000000000);
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x58, 0xc2 });
                }
            }
            storeVec(e, dst_slot);
            return true;
        }
        const seq: ?struct { pfx: u8, opc: u8 } = switch (sub) {
            94 => .{ .pfx = 0x66, .opc = 0x5a },
            95 => .{ .pfx = 0, .opc = 0x5a },
            250 => .{ .pfx = 0, .opc = 0x5b },
            else => null,
        };
        const s = seq orelse return false;
        loadVec(e, 0, a_slot);
        if (s.pfx != 0) e.buf.byte(s.pfx);
        e.buf.bytes(&.{ 0x0f, s.opc, 0xc0 });
        storeVec(e, dst_slot);
        return true;
    }
    const base: u32 = switch (sub) {
        94 => 0x0e616800,
        95 => 0x0e617800,
        248, 257 => 0x4ea1b800,
        249, 258 => 0x6ea1b800,
        250 => 0x4e21d800,
        251 => 0x6e21d800,
        else => return false,
    };
    loadVec(e, 0, a_slot);
    e.buf.word(base);
    storeVec(e, dst_slot);
    return true;
}
fn emitVecMem(e: *Emitter, ins: wasm.Instr, sp: u32, is_store: bool, addr64: bool) void {
    const addr_slot = if (is_store) sp - 2 else sp - 1;
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    if (is_store) loadVec(e, 0, sp - 1);
    e.loadSlot(0, addr_slot);
    if (e.arch == 1) {
        if (!addr64) e.buf.bytes(&.{ 0x89, 0xc0 });
        if (ins.b != 0) {
            e.constB(ins.b);
            e.buf.bytes(&.{ 0x48, 0x01, 0xc8 });
            e.jmpCond(2, trap_label);
        }
        e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
        e.buf.u32le(@offsetOf(Env, "mem_len_ptr"));
        e.buf.bytes(&.{ 0x48, 0x8b, 0x09 });
        e.buf.bytes(&.{ 0x48, 0x83, 0xe9, 16 });
        e.jmpCond(2, trap_label);
        e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
        e.jmpCond(5, trap_label);
        e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
        e.buf.u32le(@offsetOf(Env, "mem_data_ptr"));
        e.buf.bytes(&.{ 0x48, 0x8b, 0x09 });
        e.buf.bytes(&.{ 0xf3, 0x0f, if (is_store) @as(u8, 0x7f) else @as(u8, 0x6f), 0x04, 0x01 });
    } else {
        if (!addr64) e.buf.word(0x2a0003e0);
        if (ins.b != 0) {
            e.constReg(11, ins.b);
            e.buf.word(0xab0b0000);
            e.jmpCond(3, trap_label);
        }
        e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_len_ptr")) / 8) << 10) | (20 << 5) | 10);
        e.buf.word(0xf9400000 | (10 << 5) | 10);
        e.buf.word(0xf1000000 | (16 << 10) | (10 << 5) | 10);
        e.jmpCond(2, trap_label);
        e.buf.word(0xeb0a001f);
        e.jmpCond(5, trap_label);
        e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_data_ptr")) / 8) << 10) | (20 << 5) | 10);
        e.buf.word(0xf9400000 | (10 << 5) | 10);
        e.buf.word(0x8b000140);
        e.buf.word(if (is_store) @as(u32, 0x3d800000) else @as(u32, 0x3dc00000));
    }
    if (!is_store) storeVec(e, addr_slot);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(after_label);
}
fn armExtractSigned(e: *Emitter, dst: u32, src: u32, shift: u32, bits: u32) void {
    e.buf.word(0x93400000 | (shift << 16) | ((shift + bits - 1) << 10) | (src << 5) | dst);
}
fn armBitmask(e: *Emitter, size: u32, a_slot: u32, dst: u32) void {
    e.loadSlot(9, a_slot);
    e.loadSlotHi(10, a_slot);
    e.zeroA();
    const lanes = 16 / size;
    var i: u32 = 0;
    while (i < lanes) : (i += 1) {
        const half = lanes / 2;
        const src: u32 = if (i < half) 9 else 10;
        const shift = (i % half) * size * 8 + size * 8 - 1;
        e.buf.word(0xd3400000 | (shift << 16) | (63 << 10) | (src << 5) | 11);
        e.buf.word(0x92400000 | (11 << 5) | 11);
        e.buf.word(0xaa000000 | (11 << 16) | (i << 10) | 0);
    }
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
}
fn armDot(e: *Emitter, a_slot: u32, b_slot: u32, dst: u32) void {
    e.loadSlot(9, a_slot);
    e.loadSlotHi(10, a_slot);
    e.loadSlot(11, b_slot);
    e.loadSlotHi(12, b_slot);
    var i: u32 = 0;
    while (i < 4) : (i += 1) {
        if (i % 2 == 0) e.buf.word(0xaa1f03ed);
        const asrc: u32 = if (i < 2) 9 else 10;
        const bsrc: u32 = if (i < 2) 11 else 12;
        const base = (i % 2) * 32;
        armExtractSigned(e, 14, asrc, base, 16);
        armExtractSigned(e, 15, bsrc, base, 16);
        e.buf.word(0x9b007c00 | (15 << 16) | (14 << 5) | 14);
        armExtractSigned(e, 15, asrc, base + 16, 16);
        armExtractSigned(e, 16, bsrc, base + 16, 16);
        e.buf.word(0x9b007c00 | (16 << 16) | (15 << 5) | 15);
        e.buf.word(0x8b000000 | (15 << 16) | (14 << 5) | 14);
        e.buf.word(0x92400000 | (31 << 10) | (14 << 5) | 14);
        e.buf.word(0xaa000000 | (14 << 16) | ((i % 2) * 32 << 10) | (13 << 5) | 13);
        if (i == 1) {
            e.buf.word(0xaa0d03e0);
            e.storeSlot(dst);
        }
        if (i == 3) {
            e.buf.word(0xaa0d03e0);
            e.storeSlotHi(dst);
        }
    }
}
fn armRelaxedDot(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, c_slot: u32, dst: u32) void {
    e.loadSlot(9, a_slot);
    e.loadSlotHi(10, a_slot);
    e.loadSlot(11, b_slot);
    e.loadSlotHi(12, b_slot);
    if (sub == 275) {
        e.loadSlot(17, c_slot);
        e.loadSlotHi(18, c_slot);
    }
    const lanes: u32 = if (sub == 274) 8 else 4;
    const per: u32 = if (sub == 274) 2 else 4;
    var i: u32 = 0;
    while (i < lanes) : (i += 1) {
        const per_half = lanes / 2;
        if (i % per_half == 0) e.buf.word(0xaa1f03ed);
        const asrc: u32 = if (i < per_half) 9 else 10;
        const bsrc: u32 = if (i < per_half) 11 else 12;
        const base = (i % per_half) * per * 8;
        e.buf.word(0xaa1f03ee);
        var j: u32 = 0;
        while (j < per) : (j += 1) {
            armExtractSigned(e, 15, asrc, base + j * 8, 8);
            armExtractSigned(e, 16, bsrc, base + j * 8, 8);
            e.buf.word(0x9b007c00 | (16 << 16) | (15 << 5) | 15);
            e.buf.word(0x8b000000 | (15 << 16) | (14 << 5) | 14);
        }
        if (sub == 274) {
            e.constReg(15, 32767);
            e.buf.word(0xeb00001f | (15 << 16) | (14 << 5));
            const skip = e.newLabel();
            e.jmpCond(8, skip);
            e.buf.word(0xaa0f03ee);
            e.bind(skip);
            e.buf.word(0x92400000 | (15 << 10) | (14 << 5) | 14);
            e.buf.word(0xaa000000 | (14 << 16) | ((i % per_half) * 16 << 10) | (13 << 5) | 13);
        } else {
            const csrc: u32 = if (i < 2) 17 else 18;
            e.buf.word(0xd3400000 | ((i % 2) * 32 << 16) | (((i % 2) * 32 + 31) << 10) | (csrc << 5) | 15);
            e.buf.word(0x8b000000 | (15 << 16) | (14 << 5) | 14);
            e.buf.word(0x92400000 | (31 << 10) | (14 << 5) | 14);
            e.buf.word(0xaa000000 | (14 << 16) | ((i % 2) * 32 << 10) | (13 << 5) | 13);
        }
        if (i == per_half - 1) {
            e.buf.word(0xaa0d03e0);
            e.storeSlot(dst);
        }
        if (i == lanes - 1) {
            e.buf.word(0xaa0d03e0);
            e.storeSlotHi(dst);
        }
    }
}
fn x86RelaxedDot(e: *Emitter, sub: u32, a_slot: u32, b_slot: u32, c_slot: u32, dst: u32) void {
    var half: u32 = 0;
    while (half < 2) : (half += 1) {
        loadVec(e, 0, a_slot);
        x86Extend(e, 2, half == 1, true);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe0 });
        loadVec(e, 0, b_slot);
        x86Extend(e, 2, half == 1, true);
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc8 });
        e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc4 });
        if (sub == 274) {
            e.buf.bytes(&.{ 0x66, 0x0f, 0xd5, 0xc1 });
            x86ConstVec(e, 1, 0x0001000100010001);
            e.buf.bytes(&.{ 0x66, 0x0f, 0xf5, 0xc1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6b, 0xc0 });
        } else {
            e.buf.bytes(&.{ 0x66, 0x0f, 0xf5, 0xc1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc8 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x73, 0xd9, 0x04 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0xfe, 0xc1 });
            e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xc0, 0x08 });
        }
        if (half == 0) {
            e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xe8 });
        }
    }
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6c, 0xe8 });
    if (sub == 275) {
        loadVec(e, 1, c_slot);
        e.buf.bytes(&.{ 0x66, 0x0f, 0xfe, 0xe9 });
    }
    e.buf.bytes(&.{ 0x66, 0x0f, 0x6f, 0xc5 });
    storeVec(e, dst);
}
fn emitSimdNative(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, sp: u32) bool {
    const sub: u32 = ins.op & 0xffff;
    const eff = simdEffect(sub) orelse return false;
    if (sp < eff.pops) return false;
    const dst = sp - eff.pops;
    const a_slot = dst;
    const b_slot = dst + 1;
    const c_slot = dst + 2;
    switch (sub) {
        12 => {
            e.constA(ins.a, false);
            e.storeSlot(dst);
            e.constA(ins.b, false);
            e.storeSlotHi(dst);
            return true;
        },
        15...20 => {
            simdSplat(e, a_slot, dst, sub);
            return true;
        },
        21...34 => {
            const size: u32 = switch (sub) {
                21, 22, 23 => 1,
                24, 25, 26 => 2,
                27, 28, 31, 32 => 4,
                else => 8,
            };
            const lane: u32 = @truncate(ins.a);
            if (lane >= 16 / size) return false;
            const is_replace = sub == 23 or sub == 26 or sub == 28 or sub == 30 or sub == 32 or sub == 34;
            if (is_replace) {
                simdLaneReplace(e, a_slot, b_slot, dst, sp, size, lane);
            } else {
                simdLaneExtract(e, a_slot, dst, size, lane, sub == 21 or sub == 24);
            }
            return true;
        },
        77 => {
            loadVec(e, 0, a_slot);
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x76, 0xc9 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc1 });
            } else {
                armVecOp2(e, 0x6e205800, 0);
            }
            storeVec(e, dst);
            return true;
        },
        78, 79, 80, 81 => {
            if (e.arch == 1 and sub == 79) {
                loadVec(e, 0, b_slot);
                loadVec(e, 1, a_slot);
                x86VecOp(e, 0x66, 0xdf);
            } else {
                loadVec(e, 0, a_slot);
                loadVec(e, 1, b_slot);
                if (e.arch == 1) {
                    x86VecOp(e, 0x66, switch (sub) {
                        78 => @as(u8, 0xdb),
                        80 => @as(u8, 0xeb),
                        else => @as(u8, 0xef),
                    });
                } else {
                    armVecOp(e, switch (sub) {
                        78 => @as(u32, 0x4e201c00),
                        79 => @as(u32, 0x4e601c00),
                        80 => @as(u32, 0x4ea01c00),
                        else => @as(u32, 0x6e201c00),
                    }, 0);
                }
            }
            storeVec(e, dst);
            return true;
        },
        82, 265, 266, 267, 268 => {
            if (e.arch == 1) {
                loadVec(e, 0, a_slot);
                loadVec(e, 1, b_slot);
                loadVec(e, 2, c_slot);
            } else {
                loadVec(e, 0, c_slot);
                loadVec(e, 1, a_slot);
                loadVec(e, 2, b_slot);
            }
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xc2 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xdf, 0xd1 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0xeb, 0xc2 });
            } else {
                e.buf.word(0x6e621c20);
            }
            storeVec(e, dst);
            return true;
        },
        83 => {
            e.loadSlot(0, a_slot);
            e.loadSlot(1, a_slot);
            e.loadSlotHi(0, a_slot);
            scalarOpAB(e, 0);
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x48, 0x85, 0xc0, 0x0f, 0x95, 0xc0, 0x0f, 0xb6, 0xc0 });
            } else {
                e.buf.word(0xf100001f);
                e.buf.word(0x9a9f07e0);
            }
            e.storeSlot(dst);
            e.zeroSlotHi(dst);
            return true;
        },
        1, 2, 3, 4, 5, 6 => {
            if (ins.e != 0 or m.nmems == 0) return false;
            emitMem(e, 0x29, ins.b, a_slot, 0, dst, m.mems.?[0].memory64);
            const ext_sub: u32 = switch (sub) {
                1 => 135,
                2 => 137,
                3 => 167,
                4 => 169,
                5 => 199,
                else => 201,
            };
            return simdNarrowExtend(e, ext_sub, dst, dst, dst);
        },
        0, 11 => {
            if (ins.e != 0 or m.nmems == 0) return false;
            emitVecMem(e, ins, sp, sub == 11, m.mems.?[0].memory64);
            return true;
        },
        92, 93 => {
            if (ins.e != 0 or m.nmems == 0) return false;
            emitMem(e, if (sub == 92) @as(u32, 0x28) else @as(u32, 0x29), ins.b, a_slot, 0, dst, m.mems.?[0].memory64);
            return true;
        },
        7, 8, 9, 10 => {
            if (ins.e != 0 or m.nmems == 0) return false;
            const load_op: u32 = switch (sub) {
                7 => 0x2d,
                8 => 0x2f,
                9 => 0x28,
                else => 0x29,
            };
            emitMem(e, load_op, ins.b, a_slot, 0, dst, m.mems.?[0].memory64);
            simdSplat(e, dst, dst, switch (sub) {
                7 => @as(u32, 15),
                8 => @as(u32, 16),
                9 => @as(u32, 17),
                else => @as(u32, 18),
            });
            return true;
        },
        84, 85, 86, 87 => {
            if (ins.e != 0 or m.nmems == 0) return false;
            const size: u32 = @as(u32, 1) << @intCast(sub - 84);
            const lane: u32 = @truncate(ins.d);
            if (lane >= 16 / size) return false;
            const load_op: u32 = switch (size) {
                1 => 0x2d,
                2 => 0x2f,
                4 => 0x28,
                else => 0x29,
            };
            emitMem(e, load_op, ins.b, a_slot, 0, sp, m.mems.?[0].memory64);
            simdLaneReplace(e, b_slot, sp, dst, sp + 1, size, lane);
            return true;
        },
        88, 89, 90, 91 => {
            if (ins.e != 0 or m.nmems == 0) return false;
            const size: u32 = @as(u32, 1) << @intCast(sub - 88);
            const lane: u32 = @truncate(ins.d);
            if (lane >= 16 / size) return false;
            simdLaneExtract(e, b_slot, sp, size, lane, false);
            const store_op: u32 = switch (size) {
                1 => 0x3a,
                2 => 0x3b,
                4 => 0x36,
                else => 0x37,
            };
            emitMem(e, store_op, ins.b, a_slot, sp, 0, m.mems.?[0].memory64);
            return true;
        },
        13 => {
            if (e.arch == 1) {
                const scratch_off: u32 = @intCast(@offsetOf(Env, "scratch"));
                e.loadSlot(0, a_slot);
                e.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
                e.buf.u32le(scratch_off);
                e.loadSlotHi(0, a_slot);
                e.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
                e.buf.u32le(scratch_off + 8);
                e.loadSlot(0, b_slot);
                e.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
                e.buf.u32le(scratch_off + 16);
                e.loadSlotHi(0, b_slot);
                e.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
                e.buf.u32le(scratch_off + 24);
                e.constA(0, false);
                e.storeSlot(sp + 1);
                e.storeSlotHi(sp + 1);
                var i: u32 = 0;
                while (i < 16) : (i += 1) {
                    const lane: u8 = if (i < 8) @truncate(ins.a >> @intCast(i * 8)) else @truncate(ins.b >> @intCast((i - 8) * 8));
                    e.constA(lane, true);
                    e.buf.bytes(&.{ 0x41, 0x0f, 0xb6, 0x84, 0x04 });
                    e.buf.u32le(scratch_off);
                    e.buf.bytes(&.{ 0x88, 0x83 });
                    e.buf.u32le(if (i < 8) (sp + 1) * 8 + i else (e.hi_base + sp + 1) * 8 + (i - 8));
                }
                e.loadSlot(0, sp + 1);
                e.storeSlot(dst);
                e.loadSlotHi(0, sp + 1);
                e.storeSlotHi(dst);
                return true;
            }
            loadVec(e, 0, a_slot);
            loadVec(e, 1, b_slot);
            e.constA(ins.a, false);
            e.storeSlot(sp);
            e.constA(ins.b, false);
            e.storeSlotHi(sp);
            loadVec(e, 2, sp);
            e.buf.word(0x4e022000 | (2 << 16));
            storeVec(e, dst);
            return true;
        },
        14, 256 => {
            if (e.arch == 1) {
                const scratch_off: u32 = @intCast(@offsetOf(Env, "scratch"));
                e.loadSlot(0, a_slot);
                e.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
                e.buf.u32le(scratch_off);
                e.loadSlotHi(0, a_slot);
                e.buf.bytes(&.{ 0x49, 0x89, 0x84, 0x24 });
                e.buf.u32le(scratch_off + 8);
                e.constA(0, false);
                e.storeSlot(sp + 1);
                e.storeSlotHi(sp + 1);
                var i: u32 = 0;
                while (i < 16) : (i += 1) {
                    simdLaneExtract(e, b_slot, sp, 1, i, false);
                    e.loadSlot(0, sp);
                    e.buf.bytes(&.{ 0x48, 0x83, 0xf8, 16 });
                    const zero_label = e.newLabel();
                    const done_label = e.newLabel();
                    e.jmpCond(3, zero_label);
                    e.buf.bytes(&.{ 0x41, 0x0f, 0xb6, 0x84, 0x04 });
                    e.buf.u32le(scratch_off);
                    e.jmp(done_label);
                    e.bind(zero_label);
                    e.zeroA();
                    e.bind(done_label);
                    e.storeSlot(sp);
                    simdLaneReplace(e, sp + 1, sp, sp + 1, sp + 2, 1, i);
                }
                e.loadSlot(0, sp + 1);
                e.storeSlot(dst);
                e.loadSlotHi(0, sp + 1);
                e.storeSlotHi(dst);
                return true;
            }
            loadVec(e, 0, a_slot);
            loadVec(e, 1, b_slot);
            e.buf.word(0x4e010000);
            storeVec(e, dst);
            return true;
        },
        99, 131, 163, 195 => {
            const size: u32 = switch (sub) {
                99 => 1,
                131 => 2,
                163 => 4,
                else => 8,
            };
            loadVec(e, 0, a_slot);
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0xef, 0xc9 });
                x86VecOp(e, 0x66, switch (size) {
                    1 => @as(u8, 0x74),
                    2 => @as(u8, 0x75),
                    else => @as(u8, 0x76),
                });
                if (size == 8) {
                    e.buf.bytes(&.{ 0x66, 0x0f, 0x70, 0xd0, 0x4e });
                    e.buf.bytes(&.{ 0x66, 0x0f, 0xdb, 0xc2 });
                }
                e.buf.bytes(&.{ 0x66, 0x0f, 0xd7, 0xc0 });
                e.buf.bytes(&.{ 0x85, 0xc0, 0x0f, 0x94, 0xc0, 0x0f, 0xb6, 0xc0 });
            } else {
                const size_log: u32 = switch (size) {
                    1 => 0,
                    2 => 1,
                    4 => 2,
                    else => 3,
                };
                _ = size_log;
                e.buf.word(switch (size) {
                    1 => @as(u32, 0x4e209800),
                    2 => @as(u32, 0x4e609800),
                    4 => @as(u32, 0x4ea09800),
                    else => @as(u32, 0x4ee09800),
                });
                e.buf.word(0x6e30a800);
                e.buf.word(0x0e013c00);
                e.buf.word(0x7100001f);
                e.buf.word(0x9a9f17e0);
            }
            e.storeSlot(dst);
            e.zeroSlotHi(dst);
            return true;
        },
        186 => {
            if (e.arch == 2) {
                armDot(e, a_slot, b_slot, dst);
                return true;
            }
        },
        274, 275 => {
            if (e.arch == 1) {
                x86RelaxedDot(e, sub, a_slot, b_slot, c_slot, dst);
            } else {
                armRelaxedDot(e, sub, a_slot, b_slot, c_slot, dst);
            }
            return true;
        },
        100, 132, 164, 196 => {
            if (e.arch == 2) {
                armBitmask(e, switch (sub) {
                    100 => @as(u32, 1),
                    132 => @as(u32, 2),
                    164 => @as(u32, 4),
                    else => @as(u32, 8),
                }, a_slot, dst);
                return true;
            }
            const size: u32 = switch (sub) {
                100 => 1,
                132 => 2,
                164 => 4,
                else => 8,
            };
            loadVec(e, 0, a_slot);
            if (size == 2) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x63, 0xc0 });
            } else if (size == 4) {
                e.buf.bytes(&.{ 0x66, 0x0f, 0x6b, 0xc0 });
                e.buf.bytes(&.{ 0x66, 0x0f, 0x63, 0xc0 });
            }
            e.buf.bytes(&.{ 0x66, 0x0f, 0xd7, 0xc0 });
            if (size == 2) {
                scalarAndConstA(e, 0xff);
            } else if (size == 4) {
                scalarAndConstA(e, 0xf);
            } else if (size == 8) {
                e.buf.bytes(&.{ 0x89, 0xc1 });
                e.buf.bytes(&.{ 0xc1, 0xe8, 7 });
                e.buf.bytes(&.{ 0x83, 0xe0, 1 });
                e.buf.bytes(&.{ 0xc1, 0xe9, 14 });
                e.buf.bytes(&.{ 0x83, 0xe1, 2 });
                e.buf.bytes(&.{ 0x09, 0xc8 });
            }
            e.storeSlot(dst);
            e.zeroSlotHi(dst);
            return true;
        },
        261, 262, 263, 264 => {
            const is64 = sub >= 263;
            const neg = sub == 262 or sub == 264;
            if (e.arch == 1) {
                if (hostFeatures() & FEAT_FMA == 0) return false;
                e.features |= FEAT_FMA;
                loadVec(e, 0, a_slot);
                loadVec(e, 1, c_slot);
                loadVec(e, 2, b_slot);
                e.buf.bytes(&.{ 0xc4, 0xe2, if (is64) @as(u8, 0xf1) else @as(u8, 0x71), if (neg) @as(u8, 0x9c) else @as(u8, 0x98), 0xc2 });
            } else if (e.arch == 2) {
                e.features |= FEAT_FMA;
                loadVec(e, 0, c_slot);
                loadVec(e, 1, a_slot);
                loadVec(e, 2, b_slot);
                e.buf.word(if (is64) (if (neg) @as(u32, 0x4ee2cc20) else @as(u32, 0x4e62cc20)) else (if (neg) @as(u32, 0x4ea2cc20) else @as(u32, 0x4e22cc20)));
            } else return false;
            storeVec(e, dst);
            return true;
        },
        else => {},
    }
    if (simdIntCmp(e, sub, a_slot, b_slot, dst)) return true;
    if (simdFloatCmp(e, sub, a_slot, b_slot, dst)) return true;
    if (simdShift(e, sub, a_slot, b_slot, dst)) return true;
    if (simdUnaryInt(e, sub, a_slot, dst)) return true;
    if (simdFloatMinMax(e, sub, a_slot, b_slot, dst)) return true;
    if (simdFloatBinary(e, sub, a_slot, b_slot, dst)) return true;
    if (simdFloatUnary(e, sub, a_slot, dst)) return true;
    if (simdNarrowExtend(e, sub, a_slot, b_slot, dst)) return true;
    if (simdConvert(e, sub, a_slot, dst)) return true;
    if (simdIntBinary(e, sub, a_slot, b_slot, dst)) return true;
    return false;
}
fn gcNullCheck(e: *Emitter, trap_label: u32) void {
    if (e.arch == 1) {
        e.buf.bytes(&.{ 0x48, 0x83, 0xf8, 0xff });
        e.jmpCond(0, trap_label);
        e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
        e.jmpCond(0, trap_label);
        e.buf.bytes(&.{ 0xa8, 0x07 });
        e.jmpCond(1, trap_label);
    } else {
        e.buf.word(0xb100041f);
        e.jmpCond(0, trap_label);
        e.addFixup(e.buf.len, trap_label, 2);
        e.buf.word(0xb4000000);
        e.buf.word(0xf240081f);
        e.jmpCond(1, trap_label);
    }
}
fn gcLoadLen(e: *Emitter) void {
    const off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
    if (e.arch == 1) {
        if (off < 128) {
            e.buf.bytes(&.{ 0x8b, 0x48, @truncate(off) });
        } else {
            e.buf.bytes(&.{ 0x8b, 0x88 });
            e.buf.u32le(off);
        }
    } else {
        e.buf.word(0xb9400000 | ((off / 4) << 10) | 9);
    }
}
fn gcFieldsPtr(e: *Emitter) void {
    const off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
    if (e.arch == 1) {
        if (off < 128) {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x50, @truncate(off) });
        } else {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x90 });
            e.buf.u32le(off);
        }
    } else {
        e.buf.word(0xf9400000 | ((off / 8) << 10) | 9);
    }
}
fn gcPackedAdjust(e: *Emitter, sub: u32, packed_kind: u8) void {
    if (packed_kind == 1) {
        if (sub == 3 or sub == 12) {
            scalarSignExtendA(e, 1);
            scalarAndConstA(e, 0xffffffff);
        } else {
            scalarAndConstA(e, 0xff);
        }
    } else if (packed_kind == 2) {
        if (sub == 3 or sub == 12) {
            scalarSignExtendA(e, 2);
            scalarAndConstA(e, 0xffffffff);
        } else {
            scalarAndConstA(e, 0xffff);
        }
    }
}
fn castSubtypeOf(m: *wasm.Module, sub: i32, sup: i32) bool {
    return wasm.heapSubtype(m, sub, sup);
}
fn emitCastTypeCmp(e: *Emitter, val: u32) void {
    if (e.arch == 1) {
        e.buf.byte(0x3d);
        e.buf.u32le(val);
    } else if (val <= 4095) {
        e.buf.word(0x71000000 | (val << 10) | (9 << 5) | 31);
    } else {
        e.constReg(10, val);
        e.buf.word(0x6b0a013f);
    }
}
fn emitCastTypeSearch(e: *Emitter, subs: []const u32, true_label: u32, false_label: u32) void {
    if (subs.len == 0) {
        e.jmp(false_label);
        return;
    }
    if (subs.len == 1) {
        emitCastTypeCmp(e, subs[0]);
        e.jmpCond(0, true_label);
        e.jmp(false_label);
        return;
    }
    const mid = subs.len / 2;
    emitCastTypeCmp(e, subs[mid]);
    e.jmpCond(0, true_label);
    const left_label = e.newLabel();
    e.jmpCond(2, left_label);
    emitCastTypeSearch(e, subs[mid + 1 ..], true_label, false_label);
    e.bind(left_label);
    emitCastTypeSearch(e, subs[0..mid], true_label, false_label);
}
fn emitCastTypeMatch(e: *Emitter, subs: []const u32, true_label: u32, false_label: u32) void {
    if (subs.len <= 16) {
        for (subs) |v| {
            emitCastTypeCmp(e, v);
            e.jmpCond(0, true_label);
        }
        e.jmp(false_label);
        return;
    }
    emitCastTypeSearch(e, subs, true_label, false_label);
}
fn emitCastRangeTo(e: *Emitter, lo: u32, hi: u32, true_label: u32) void {
    if (e.arch == 1) {
        e.buf.bytes(&.{ 0x89, 0xc1 });
        e.buf.bytes(&.{ 0x81, 0xe9 });
        e.buf.u32le(lo);
        e.buf.bytes(&.{ 0x81, 0xf9 });
        e.buf.u32le(hi - lo);
    } else {
        e.constReg(10, lo);
        e.buf.word(0x4b0a012b);
        e.constReg(10, hi - lo);
        e.buf.word(0x6b0a017f);
    }
    e.jmpCond(4, true_label);
}
fn emitCastRange(e: *Emitter, lo: u32, hi: u32, true_label: u32, false_label: u32) void {
    emitCastRangeTo(e, lo, hi, true_label);
    e.jmp(false_label);
}
fn emitCastRuns(e: *Emitter, run_lo: []const u32, run_hi: []const u32, true_label: u32, false_label: u32) void {
    if (run_lo.len <= 8) {
        for (0..run_lo.len) |i| emitCastRangeTo(e, run_lo[i], run_hi[i], true_label);
        e.jmp(false_label);
        return;
    }
    const mid = run_lo.len / 2;
    emitCastTypeCmp(e, run_lo[mid]);
    const left_label = e.newLabel();
    e.jmpCond(2, left_label);
    emitCastTypeCmp(e, run_hi[mid]);
    e.jmpCond(4, true_label);
    emitCastRuns(e, run_lo[mid + 1 ..], run_hi[mid + 1 ..], true_label, false_label);
    e.bind(left_label);
    emitCastRuns(e, run_lo[0..mid], run_hi[0..mid], true_label, false_label);
}
fn emitCastInterval(e: *Emitter, m: *wasm.Module, target_heap: i32, true_label: u32, false_label: u32, helper_label: u32) void {
    const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
    const module_off: u32 = @intCast(@offsetOf(wasm.Instance, "module"));
    const tin_off: u32 = @intCast(@offsetOf(wasm.Module, "sub_tin"));
    const tout_off: u32 = @intCast(@offsetOf(wasm.Module, "sub_tout"));
    if (e.arch == 1) {
        e.buf.byte(0x3d);
        e.buf.u32le(m.ntypes);
        e.jmpCond(3, false_label);
        e.buf.bytes(&.{ 0x4d, 0x8b, 0x94, 0x24 });
        e.buf.u32le(inst_off);
        e.buf.bytes(&.{ 0x4d, 0x8b, 0x92 });
        e.buf.u32le(module_off);
        e.buf.bytes(&.{ 0x4d, 0x8b, 0x9a });
        e.buf.u32le(tin_off);
        e.buf.bytes(&.{ 0x4d, 0x85, 0xdb });
        e.jmpCond(0, helper_label);
        e.buf.bytes(&.{ 0x41, 0x8b, 0x0c, 0x83 });
        e.buf.bytes(&.{ 0x83, 0xf9, 0xff });
        e.jmpCond(0, helper_label);
        e.buf.bytes(&.{ 0x45, 0x8b, 0x83 });
        e.buf.u32le(@as(u32, @intCast(target_heap)) * 4);
        e.buf.bytes(&.{ 0x44, 0x39, 0xc1 });
        e.jmpCond(2, false_label);
        e.buf.bytes(&.{ 0x4d, 0x8b, 0x94, 0x24 });
        e.buf.u32le(inst_off);
        e.buf.bytes(&.{ 0x4d, 0x8b, 0x92 });
        e.buf.u32le(module_off);
        e.buf.bytes(&.{ 0x4d, 0x8b, 0x9a });
        e.buf.u32le(tout_off);
        e.buf.bytes(&.{ 0x4d, 0x85, 0xdb });
        e.jmpCond(0, helper_label);
        e.buf.bytes(&.{ 0x45, 0x8b, 0x83 });
        e.buf.u32le(@as(u32, @intCast(target_heap)) * 4);
        e.buf.bytes(&.{ 0x44, 0x39, 0xc1 });
        e.jmpCond(4, true_label);
        e.jmp(false_label);
    } else {
        e.constReg(10, m.ntypes);
        e.buf.word(0x6b0a013f);
        e.jmpCond(3, false_label);
        e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
        e.buf.word(0xf9400000 | ((module_off / 8) << 10) | (10 << 5) | 10);
        e.buf.word(0xf9400000 | ((tin_off / 8) << 10) | (10 << 5) | 11);
        e.addFixup(e.buf.len, helper_label, 2);
        e.buf.word(0xb400000b);
        e.buf.word(0xb869596c);
        e.buf.word(0x1100058d);
        e.addFixup(e.buf.len, helper_label, 2);
        e.buf.word(0x3400000d);
        if (target_heap <= 4095) {
            e.buf.word(0xb9400000 | (@as(u32, @intCast(target_heap)) << 10) | (11 << 5) | 13);
        } else {
            e.constReg(13, @as(u32, @intCast(target_heap)) * 4);
            e.buf.word(0x8b0d016d);
            e.buf.word(0xb94001ad);
        }
        e.buf.word(0x6b0d019f);
        e.jmpCond(2, false_label);
        e.buf.word(0xf9400000 | ((tout_off / 8) << 10) | (10 << 5) | 11);
        e.addFixup(e.buf.len, helper_label, 2);
        e.buf.word(0xb400000b);
        if (target_heap <= 4095) {
            e.buf.word(0xb9400000 | (@as(u32, @intCast(target_heap)) << 10) | (11 << 5) | 13);
        } else {
            e.constReg(13, @as(u32, @intCast(target_heap)) * 4);
            e.buf.word(0x8b0d016d);
            e.buf.word(0xb94001ad);
        }
        e.buf.word(0x6b0d019f);
        e.jmpCond(4, true_label);
        e.jmp(false_label);
    }
}
fn emitCastCheck(e: *Emitter, m: *wasm.Module, target_t: u8, target_heap: i32, nullable: bool, slot: u32, dst: u32) void {
    const packed_val: u64 = @as(u64, target_t) | (@as(u64, @as(u32, @bitCast(target_heap))) << 8) | (if (nullable) @as(u64, 1) << 40 else 0);
    const true_label = e.newLabel();
    const false_label = e.newLabel();
    const helper_label = e.newLabel();
    const after_label = e.newLabel();
    e.loadSlot(0, slot);
    if (e.arch == 1) {
        e.buf.bytes(&.{ 0x48, 0x83, 0xf8, 0xff });
    } else {
        e.buf.word(0xb100041f);
    }
    e.jmpCond(0, if (nullable) true_label else false_label);
    const heap_kind: u8 = if (target_heap >= 0 and target_heap < @as(i32, @intCast(m.ntypes)) and m.typedefs != null) m.typedefs.?[@intCast(target_heap)].kind else 255;
    var subs_heap: ?[*]u32 = null;
    defer if (subs_heap) |p| c.free(p);
    var nsub: u32 = 0;
    var subs_complete = true;
    var sub_total: u64 = 0;
    var sub_lo: u32 = 0xffffffff;
    var sub_hi: u32 = 0;
    const interval_ok = target_heap >= 0 and wasm.subtypeIndexReady(m, target_heap);
    var runs_heap: ?[*]u32 = null;
    defer if (runs_heap) |p| c.free(p);
    var nruns: u32 = 0;
    var runs_overflow = false;
    var memo_state: ?[*]u8 = null;
    defer if (memo_state) |p| c.free(p);
    var memo_path: ?[*]u32 = null;
    defer if (memo_path) |p| c.free(p);
    if (!interval_ok and target_heap >= 0 and target_heap < @as(i32, @intCast(m.ntypes)) and m.typedefs != null) {
        if (m.ntypes > 262144) {
            subs_complete = false;
            runs_overflow = true;
        } else if (!e.chargeCast(m.ntypes)) {
            return;
        } else {
        subs_heap = wasm.allocArray(u32, 4096);
        runs_heap = wasm.allocArray(u32, 4096);
        memo_state = wasm.allocArray(u8, @max(m.ntypes, 1));
        memo_path = wasm.allocArray(u32, @max(m.ntypes, 1));
        if (memo_state) |ms| _ = c.memset(ms, 0, @max(m.ntypes, 1));
        if (subs_heap == null or runs_heap == null or memo_state == null or memo_path == null) {
            subs_complete = false;
            runs_overflow = true;
        } else {
        for (0..m.ntypes) |ti| {
            var is_sub = false;
            {
                var cur: i32 = @intCast(ti);
                var plen: usize = 0;
                while (true) {
                    if (cur == target_heap) {
                        is_sub = true;
                        break;
                    }
                    if (cur < 0 or cur >= @as(i32, @intCast(m.ntypes))) break;
                    const mst = memo_state.?[@intCast(cur)];
                    if (mst == 1) {
                        is_sub = true;
                        break;
                    }
                    if (mst == 2 or mst == 3) break;
                    memo_state.?[@intCast(cur)] = 3;
                    memo_path.?[plen] = @intCast(cur);
                    plen += 1;
                    cur = m.typedefs.?[@intCast(cur)].super;
                }
                var pi2: usize = 0;
                while (pi2 < plen) : (pi2 += 1) memo_state.?[memo_path.?[pi2]] = if (is_sub) 1 else 2;
            }
            if (is_sub) {
                sub_total += 1;
                if (@as(u32, @intCast(ti)) < sub_lo) sub_lo = @intCast(ti);
                if (@as(u32, @intCast(ti)) > sub_hi) sub_hi = @intCast(ti);
                if (nruns > 0 and !runs_overflow and runs_heap.?[2048 + nruns - 1] + 1 == @as(u32, @intCast(ti))) {
                    runs_heap.?[2048 + nruns - 1] = @intCast(ti);
                } else if (nruns < 2048) {
                    runs_heap.?[nruns] = @intCast(ti);
                    runs_heap.?[2048 + nruns] = @intCast(ti);
                    nruns += 1;
                } else {
                    runs_overflow = true;
                }
                if (nsub < 4096) {
                    subs_heap.?[nsub] = @intCast(ti);
                    nsub += 1;
                } else {
                    subs_complete = false;
                }
            }
        }
    }
        }
    }
    const runs_ok = !runs_overflow and nruns > 0 and nruns <= 2048;
    const subs_contiguous = sub_total > 0 and sub_total == @as(u64, sub_hi) - @as(u64, sub_lo) + 1;
    if (target_heap >= 0 and (heap_kind == 1 or heap_kind == 2)) {
        if (e.arch == 1) {
            e.buf.bytes(&.{ 0xa8, 0x07 });
            e.jmpCond(1, false_label);
            e.buf.bytes(&.{ 0x48, 0x3d, 0x00, 0x10, 0x00, 0x00 });
            e.jmpCond(2, false_label);
            const type_off: u32 = @intCast(@offsetOf(wasm.GcObj, "type_idx"));
            if (type_off < 128) {
                e.buf.bytes(&.{ 0x8b, 0x40, @truncate(type_off) });
            } else {
                e.buf.bytes(&.{ 0x8b, 0x80 });
                e.buf.u32le(type_off);
            }
            if (interval_ok) {
                emitCastInterval(e, m, target_heap, true_label, false_label, helper_label);
            } else if (subs_complete) {
                emitCastTypeMatch(e, subs_heap.?[0..nsub], true_label, false_label);
            } else if (subs_contiguous) {
                emitCastRange(e, sub_lo, sub_hi, true_label, false_label);
            } else if (runs_ok) {
                emitCastRuns(e, runs_heap.?[0..nruns], runs_heap.?[2048 .. 2048 + nruns], true_label, false_label);
            } else {
                e.buf.byte(0x3d);
                e.buf.u32le(@intCast(target_heap));
                e.jmpCond(0, true_label);
                e.jmp(helper_label);
            }
        } else {
            e.buf.word(0xf240081f);
            e.jmpCond(1, false_label);
            e.constReg(9, 4096);
            e.buf.word(0xeb09001f);
            e.jmpCond(2, false_label);
            const type_off: u32 = @intCast(@offsetOf(wasm.GcObj, "type_idx"));
            e.buf.word(0xb9400000 | ((type_off / 4) << 10) | 9);
            if (interval_ok) {
                emitCastInterval(e, m, target_heap, true_label, false_label, helper_label);
            } else if (subs_complete) {
                emitCastTypeMatch(e, subs_heap.?[0..nsub], true_label, false_label);
            } else if (subs_contiguous) {
                emitCastRange(e, sub_lo, sub_hi, true_label, false_label);
            } else if (runs_ok) {
                emitCastRuns(e, runs_heap.?[0..nruns], runs_heap.?[2048 .. 2048 + nruns], true_label, false_label);
            } else {
                if (target_heap <= 4095) {
                    e.buf.word(0x71000000 | (@as(u32, @intCast(target_heap)) << 10) | (9 << 5) | 31);
                } else {
                    e.constReg(10, @intCast(target_heap));
                    e.buf.word(0x6b0a013f);
                }
                e.jmpCond(0, true_label);
                e.jmp(helper_label);
            }
        }
    } else if (target_heap >= 0 and heap_kind == 0 and (interval_ok or subs_complete or subs_contiguous or runs_ok) and m.nfuncs <= 0x7fffffff) {
        const stride: u32 = @intCast(@sizeOf(wasm.Func));
        const ftype_off: u32 = @intCast(@offsetOf(wasm.Func, "type_idx"));
        if (e.arch == 1) {
            e.buf.bytes(&.{ 0x48, 0x89, 0xc1, 0x83, 0xe1, 0x07, 0x83, 0xf9, 0x02 });
            e.jmpCond(1, false_label);
            e.buf.bytes(&.{ 0x48, 0xc1, 0xe8, 0x03 });
            e.buf.bytes(&.{ 0x48, 0x3d });
            e.buf.u32le(m.nfuncs);
            e.jmpCond(3, false_label);
            e.buf.bytes(&.{ 0x4d, 0x8b, 0x8c, 0x24 });
            e.buf.u32le(@offsetOf(Env, "funcs_ptr"));
            e.buf.bytes(&.{ 0x48, 0x69, 0xc0 });
            e.buf.u32le(stride);
            e.buf.bytes(&.{ 0x41, 0x8b, 0x84, 0x01 });
            e.buf.u32le(ftype_off);
            if (interval_ok) {
                emitCastInterval(e, m, target_heap, true_label, false_label, helper_label);
            } else if (subs_complete) {
                emitCastTypeMatch(e, subs_heap.?[0..nsub], true_label, false_label);
            } else if (subs_contiguous) {
                emitCastRange(e, sub_lo, sub_hi, true_label, false_label);
            } else {
                emitCastRuns(e, runs_heap.?[0..nruns], runs_heap.?[2048 .. 2048 + nruns], true_label, false_label);
            }
        } else {
            e.buf.word(0x92400809);
            e.buf.word(0xf100093f);
            e.jmpCond(1, false_label);
            e.buf.word(0xd343fc00);
            e.constReg(9, m.nfuncs);
            e.buf.word(0xeb09001f);
            e.jmpCond(3, false_label);
            e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "funcs_ptr")) / 8) << 10) | (20 << 5) | 9);
            e.constReg(10, stride);
            e.buf.word(0x9b0a2409);
            e.buf.word(0xb9400000 | ((ftype_off / 4) << 10) | (9 << 5) | 9);
            if (interval_ok) {
                emitCastInterval(e, m, target_heap, true_label, false_label, helper_label);
            } else if (subs_complete) {
                emitCastTypeMatch(e, subs_heap.?[0..nsub], true_label, false_label);
            } else if (subs_contiguous) {
                emitCastRange(e, sub_lo, sub_hi, true_label, false_label);
            } else {
                emitCastRuns(e, runs_heap.?[0..nruns], runs_heap.?[2048 .. 2048 + nruns], true_label, false_label);
            }
        }
    } else if (target_heap >= 0) {
        e.jmp(helper_label);
    } else switch (target_t) {
        wasm.VT_I31REF => {
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x48, 0x89, 0xc1, 0x83, 0xe1, 0x03, 0x83, 0xf9, 0x01 });
                e.jmpCond(1, false_label);
                e.buf.bytes(&.{ 0x48, 0xb9 });
                e.buf.u64le(0x200000000);
                e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
            } else {
                e.buf.word(0x92400409);
                e.buf.word(0xf100053f);
                e.jmpCond(1, false_label);
                e.constReg(9, 0x200000000);
                e.buf.word(0xeb09001f);
            }
            e.jmpCond(2, true_label);
            e.jmp(false_label);
        },
        wasm.VT_ANYREF, wasm.VT_EQREF => {
            const not_i31_label = e.newLabel();
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x48, 0x89, 0xc1, 0x83, 0xe1, 0x03, 0x83, 0xf9, 0x01 });
                e.jmpCond(1, not_i31_label);
                e.buf.bytes(&.{ 0x48, 0xb9 });
                e.buf.u64le(0x200000000);
                e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
                e.jmpCond(2, true_label);
                e.jmp(false_label);
                e.bind(not_i31_label);
                e.buf.bytes(&.{ 0xa8, 0x07 });
                e.jmpCond(1, false_label);
                e.buf.bytes(&.{ 0x48, 0x3d, 0x00, 0x10, 0x00, 0x00 });
                e.jmpCond(2, false_label);
            } else {
                e.buf.word(0x92400409);
                e.buf.word(0xf100053f);
                e.jmpCond(1, not_i31_label);
                e.constReg(9, 0x200000000);
                e.buf.word(0xeb09001f);
                e.jmpCond(2, true_label);
                e.jmp(false_label);
                e.bind(not_i31_label);
                e.buf.word(0xf240081f);
                e.jmpCond(1, false_label);
                e.constReg(9, 4096);
                e.buf.word(0xeb09001f);
                e.jmpCond(2, false_label);
            }
            e.jmp(true_label);
        },
        wasm.VT_STRUCTREF, wasm.VT_ARRAYREF => {
            const want_kind: u32 = if (target_t == wasm.VT_STRUCTREF) 1 else 2;
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0xa8, 0x07 });
                e.jmpCond(1, false_label);
                e.buf.bytes(&.{ 0x48, 0x3d, 0x00, 0x10, 0x00, 0x00 });
                e.jmpCond(2, false_label);
                const kind_off: u32 = @intCast(@offsetOf(wasm.GcObj, "kind"));
                if (kind_off < 128) {
                    e.buf.bytes(&.{ 0x0f, 0xb6, 0x40, @truncate(kind_off) });
                } else {
                    e.buf.bytes(&.{ 0x0f, 0xb6, 0x80 });
                    e.buf.u32le(kind_off);
                }
                e.buf.bytes(&.{ 0x83, 0xf8, @truncate(want_kind) });
                e.jmpCond(0, true_label);
            } else {
                e.buf.word(0xf240081f);
                e.jmpCond(1, false_label);
                e.constReg(9, 4096);
                e.buf.word(0xeb09001f);
                e.jmpCond(2, false_label);
                const kind_off: u32 = @intCast(@offsetOf(wasm.GcObj, "kind"));
                e.buf.word(0x39400000 | (kind_off << 10) | 9);
                e.buf.word(0x71000000 | (want_kind << 10) | (9 << 5) | 31);
                e.jmpCond(0, true_label);
            }
            e.jmp(false_label);
        },
        wasm.VT_FUNCREF => {
            if (m.nfuncs > 0x7fffffff) {
                e.jmp(helper_label);
            } else {
                if (e.arch == 1) {
                    e.buf.bytes(&.{ 0x48, 0x89, 0xc1, 0x83, 0xe1, 0x07, 0x83, 0xf9, 0x02 });
                    e.jmpCond(1, false_label);
                    e.buf.bytes(&.{ 0x48, 0xc1, 0xe8, 0x03 });
                    e.buf.byte(0x48);
                    e.buf.byte(0x3d);
                    e.buf.u32le(m.nfuncs);
                } else {
                    e.buf.word(0x92400809);
                    e.buf.word(0xf100093f);
                    e.jmpCond(1, false_label);
                    e.buf.word(0xd343fc00);
                    e.constReg(9, m.nfuncs);
                    e.buf.word(0xeb09001f);
                }
                e.jmpCond(2, true_label);
                e.jmp(false_label);
            }
        },
        wasm.VT_EXTERNREF => e.jmp(true_label),
        wasm.VT_EXNREF => e.jmp(helper_label),
        else => e.jmp(false_label),
    }
    e.bind(true_label);
    e.constA(1, true);
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
    e.jmp(after_label);
    e.bind(false_label);
    e.zeroA();
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
    e.jmp(after_label);
    e.bind(helper_label);
    e.castSeq(slot, packed_val, dst);
    e.bind(after_label);
}
fn emitGcAlloc(e: *Emitter, sub: u32, type_idx: u32, seg_or_count: u32, sp: u32, dst: u32) void {
    const a: u64 = @as(u64, sub) | (@as(u64, type_idx) << 32);
    const b: u64 = @as(u64, seg_or_count) | (@as(u64, sp) << 32);
    if (e.arch == 1) {
        e.buf.bytes(&.{ 0x4c, 0x89, 0xe7 });
        e.buf.bytes(&.{ 0x48, 0xbe });
        e.buf.u64le(a);
        e.buf.bytes(&.{ 0x48, 0xba });
        e.buf.u64le(b);
        e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
        e.buf.u32le(@offsetOf(Env, "gc_alloc_helper"));
        e.win64Shuffle4();
        e.buf.bytes(&.{ 0xff, 0xd0, 0x48, 0x85, 0xc0 });
        e.jmpCond(0, e.epi);
    } else {
        e.buf.word(0xaa1403e0);
        e.constReg(1, a);
        e.constReg(2, b);
        e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "gc_alloc_helper")) / 8) << 10) | (20 << 5) | 9);
        e.buf.word(0xd63f0120);
        e.addFixup(e.buf.len, e.epi, 2);
        e.buf.word(0xb4000000);
    }
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
}
fn emitGcBumpX86(e: *Emitter, m: *wasm.Module, sub: u32, type_idx: u32, seg_or_count: u32, sp: u32, dst: u32) bool {
    const def = m.typedefs.?[type_idx];
    const len: u32 = if (sub == 8) seg_or_count else def.nfields;
    if (len > 32) return false;
    if (sub == 1 and def.fields == null and len > 0) return false;
    const nalloc: u32 = if (len == 0) 1 else len;
    const hdr: u32 = (@sizeOf(wasm.GcObj) + @alignOf(wasm.V) - 1) & ~(@as(u32, @alignOf(wasm.V)) - 1);
    const total: u32 = hdr + nalloc * @sizeOf(wasm.V);
    const aligned: u32 = (total + 15) & ~@as(u32, 15);
    if (aligned > 8192) return false;
    const bytes: u32 = @sizeOf(wasm.GcObj) + nalloc * @sizeOf(wasm.V) + 32;
    const kind: u8 = if (sub <= 1) 1 else 2;
    const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
    const gc_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_bytes"));
    const gc_objects_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_objects"));
    const gc_threshold_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_threshold"));
    const gc_hard_cap_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_hard_cap"));
    const gc_list_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_list"));
    const gc_cur_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_cur"));
    const blk_base_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "base"));
    const blk_cap_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "cap"));
    const blk_used_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "used"));
    const blk_live_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "live"));
    const obj_fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
    const obj_next_off: u32 = @intCast(@offsetOf(wasm.GcObj, "next"));
    const obj_bytes_off: u32 = @intCast(@offsetOf(wasm.GcObj, "bytes"));
    const obj_arena_off: u32 = @intCast(@offsetOf(wasm.GcObj, "arena"));
    const obj_type_off: u32 = @intCast(@offsetOf(wasm.GcObj, "type_idx"));
    const obj_len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
    const obj_alloc_off: u32 = @intCast(@offsetOf(wasm.GcObj, "alloc_total"));
    const obj_kind_off: u32 = @intCast(@offsetOf(wasm.GcObj, "kind"));
    const fallback_label = e.newLabel();
    const after_label = e.newLabel();
    const hard_ok_label = e.newLabel();
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x80 });
    e.buf.u32le(gc_bytes_off);
    e.buf.bytes(&.{ 0x48, 0x05 });
    e.buf.u32le(bytes);
    e.jmpCond(2, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x3b, 0x80 });
    e.buf.u32le(gc_threshold_off);
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x88 });
    e.buf.u32le(gc_hard_cap_off);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
    e.jmpCond(0, hard_ok_label);
    e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
    e.jmpCond(5, fallback_label);
    e.bind(hard_ok_label);
    const free_cls: u32 = aligned / 16 - 1;
    const free_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_free"));
    const free_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_free_bytes"));
    const have_obj_label = e.newLabel();
    const bump_label = e.newLabel();
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x90 });
    e.buf.u32le(free_off + free_cls * 8);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xd2 });
    e.jmpCond(0, bump_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x82 });
    e.buf.u32le(obj_next_off);
    e.buf.bytes(&.{ 0x49, 0x89, 0x80 });
    e.buf.u32le(free_off + free_cls * 8);
    e.buf.bytes(&.{ 0x49, 0x81, 0xa8 });
    e.buf.u32le(free_bytes_off);
    e.buf.u32le(aligned);
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x8a });
    e.buf.u32le(obj_arena_off);
    e.buf.bytes(&.{ 0x49, 0xff, 0x81 });
    e.buf.u32le(blk_live_off);
    e.jmp(have_obj_label);
    e.bind(bump_label);
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x88 });
    e.buf.u32le(gc_cur_off);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x89 });
    e.buf.u32le(blk_used_off);
    e.buf.bytes(&.{ 0x48, 0x8d, 0x81 });
    e.buf.u32le(aligned);
    e.buf.bytes(&.{ 0x49, 0x3b, 0x81 });
    e.buf.u32le(blk_cap_off);
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x89, 0x81 });
    e.buf.u32le(blk_used_off);
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x91 });
    e.buf.u32le(blk_base_off);
    e.buf.bytes(&.{ 0x49, 0x01, 0xca });
    e.buf.bytes(&.{ 0x49, 0xff, 0x81 });
    e.buf.u32le(blk_live_off);
    e.bind(have_obj_label);
    e.buf.bytes(&.{ 0x31, 0xc0 });
    var off: u32 = 0;
    while (off < total) : (off += 8) {
        e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
        e.buf.u32le(off);
    }
    e.buf.bytes(&.{ 0x41, 0xc7, 0x82 });
    e.buf.u32le(obj_type_off);
    e.buf.u32le(type_idx);
    e.buf.bytes(&.{ 0x41, 0xc6, 0x82 });
    e.buf.u32le(obj_kind_off);
    e.buf.byte(kind);
    e.buf.bytes(&.{ 0x41, 0xc7, 0x82 });
    e.buf.u32le(obj_len_off);
    e.buf.u32le(len);
    e.buf.bytes(&.{ 0x49, 0x8d, 0x82 });
    e.buf.u32le(hdr);
    e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
    e.buf.u32le(obj_fields_off);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x80 });
    e.buf.u32le(gc_list_off);
    e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
    e.buf.u32le(obj_next_off);
    e.buf.bytes(&.{ 0x49, 0xc7, 0x82 });
    e.buf.u32le(obj_bytes_off);
    e.buf.u32le(bytes);
    e.buf.bytes(&.{ 0x4d, 0x89, 0x8a });
    e.buf.u32le(obj_arena_off);
    e.buf.bytes(&.{ 0x41, 0xc7, 0x82 });
    e.buf.u32le(obj_alloc_off);
    e.buf.u32le(aligned);
    e.buf.bytes(&.{ 0x4d, 0x89, 0x90 });
    e.buf.u32le(gc_list_off);
    e.buf.bytes(&.{ 0x49, 0x81, 0x80 });
    e.buf.u32le(gc_bytes_off);
    e.buf.u32le(bytes);
    e.buf.bytes(&.{ 0x49, 0xff, 0x80 });
    e.buf.u32le(gc_objects_off);
    if (sub == 1) {
        var i: u32 = 0;
        while (i < len) : (i += 1) {
            const ft = def.fields.?[i].type;
            if (ft >= wasm.VT_FUNCREF and ft <= wasm.VT_NOEXN) {
                e.buf.bytes(&.{ 0x49, 0xc7, 0x82 });
                e.buf.u32le(hdr + i * 16);
                e.buf.u32le(0xffffffff);
            }
        }
    } else {
        var i: u32 = 0;
        while (i < len) : (i += 1) {
            e.loadSlot(0, sp - len + i);
            e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
            e.buf.u32le(hdr + i * 16);
            e.loadSlotHi(0, sp - len + i);
            e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
            e.buf.u32le(hdr + i * 16 + 8);
        }
    }
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd0 });
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
    e.jmp(after_label);
    e.bind(fallback_label);
    emitGcAlloc(e, sub, type_idx, seg_or_count, sp, dst);
    e.bind(after_label);
    return true;
}

fn emitGcArrayBumpX86(e: *Emitter, m: *wasm.Module, sub: u32, type_idx: u32, sp: u32, dst: u32) bool {
    const def = m.typedefs.?[type_idx];
    if (def.fields == null or def.nfields < 1) return false;
    const hdr: u32 = (@sizeOf(wasm.GcObj) + @alignOf(wasm.V) - 1) & ~(@as(u32, @alignOf(wasm.V)) - 1);
    const max_len: u32 = (8192 - hdr) / 16;
    const is_ref = def.fields.?[0].type >= wasm.VT_FUNCREF and def.fields.?[0].type <= wasm.VT_NOEXN;
    const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
    const gc_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_bytes"));
    const gc_objects_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_objects"));
    const gc_threshold_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_threshold"));
    const gc_hard_cap_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_hard_cap"));
    const gc_list_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_list"));
    const gc_cur_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_cur"));
    const free_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_free"));
    const free_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_free_bytes"));
    const blk_base_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "base"));
    const blk_cap_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "cap"));
    const blk_used_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "used"));
    const blk_live_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "live"));
    const obj_fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
    const obj_next_off: u32 = @intCast(@offsetOf(wasm.GcObj, "next"));
    const obj_bytes_off: u32 = @intCast(@offsetOf(wasm.GcObj, "bytes"));
    const obj_arena_off: u32 = @intCast(@offsetOf(wasm.GcObj, "arena"));
    const obj_type_off: u32 = @intCast(@offsetOf(wasm.GcObj, "type_idx"));
    const obj_len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
    const obj_alloc_off: u32 = @intCast(@offsetOf(wasm.GcObj, "alloc_total"));
    const obj_kind_off: u32 = @intCast(@offsetOf(wasm.GcObj, "kind"));
    const fallback_label = e.newLabel();
    const after_label = e.newLabel();
    const hard_ok_label = e.newLabel();
    const have_obj_label = e.newLabel();
    const bump_label = e.newLabel();
    const nalloc_label = e.newLabel();
    e.loadSlot(0, sp - 1);
    e.buf.bytes(&.{ 0x41, 0x89, 0xc3 });
    e.buf.bytes(&.{ 0x49, 0x81, 0xfb });
    e.buf.u32le(max_len);
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd8, 0x48, 0x85, 0xc0 });
    e.jmpCond(1, nalloc_label);
    e.buf.bytes(&.{ 0xb8, 1, 0, 0, 0 });
    e.bind(nalloc_label);
    e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 4, 0x48, 0x8d, 0x88 });
    e.buf.u32le(@sizeOf(wasm.GcObj) + 32);
    e.buf.bytes(&.{ 0x4c, 0x8d, 0xb0 });
    e.buf.u32le(hdr + 15);
    e.buf.bytes(&.{ 0x49, 0x83, 0xe6, 0xf0 });
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x80 });
    e.buf.u32le(gc_bytes_off);
    e.buf.bytes(&.{ 0x48, 0x01, 0xc8 });
    e.jmpCond(2, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x3b, 0x80 });
    e.buf.u32le(gc_threshold_off);
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x88 });
    e.buf.u32le(gc_hard_cap_off);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
    e.jmpCond(0, hard_ok_label);
    e.buf.bytes(&.{ 0x48, 0x39, 0xc8 });
    e.jmpCond(5, fallback_label);
    e.bind(hard_ok_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xf0, 0x48, 0xc1, 0xe8, 4, 0x48, 0xff, 0xc8, 0x49, 0x8d, 0x88 });
    e.buf.u32le(free_off);
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x14, 0xc1, 0x4d, 0x85, 0xd2 });
    e.jmpCond(0, bump_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x92 });
    e.buf.u32le(obj_next_off);
    e.buf.bytes(&.{ 0x48, 0x89, 0x14, 0xc1, 0x4d, 0x29, 0xb0 });
    e.buf.u32le(free_bytes_off);
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x8a });
    e.buf.u32le(obj_arena_off);
    e.buf.bytes(&.{ 0x49, 0xff, 0x81 });
    e.buf.u32le(blk_live_off);
    e.jmp(have_obj_label);
    e.bind(bump_label);
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x88 });
    e.buf.u32le(gc_cur_off);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x89 });
    e.buf.u32le(blk_used_off);
    e.buf.bytes(&.{ 0x4a, 0x8d, 0x04, 0x31 });
    e.buf.bytes(&.{ 0x49, 0x3b, 0x81 });
    e.buf.u32le(blk_cap_off);
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x49, 0x89, 0x81 });
    e.buf.u32le(blk_used_off);
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x91 });
    e.buf.u32le(blk_base_off);
    e.buf.bytes(&.{ 0x49, 0x01, 0xca });
    e.buf.bytes(&.{ 0x49, 0xff, 0x81 });
    e.buf.u32le(blk_live_off);
    e.bind(have_obj_label);
    const zero_nalloc = e.newLabel();
    const zero_loop = e.newLabel();
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd8, 0x48, 0x85, 0xc0 });
    e.jmpCond(1, zero_nalloc);
    e.buf.bytes(&.{ 0xb8, 1, 0, 0, 0 });
    e.bind(zero_nalloc);
    e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 4, 0x48, 0x8d, 0x88 });
    e.buf.u32le(hdr);
    e.buf.bytes(&.{ 0x31, 0xc0 });
    e.bind(zero_loop);
    e.buf.bytes(&.{ 0x48, 0x83, 0xe9, 8, 0x49, 0x89, 0x04, 0x0a, 0x48, 0x85, 0xc9 });
    e.jmpCond(1, zero_loop);
    e.buf.bytes(&.{ 0x41, 0xc7, 0x82 });
    e.buf.u32le(obj_type_off);
    e.buf.u32le(type_idx);
    e.buf.bytes(&.{ 0x41, 0xc6, 0x82 });
    e.buf.u32le(obj_kind_off);
    e.buf.byte(2);
    e.buf.bytes(&.{ 0x45, 0x89, 0x9a });
    e.buf.u32le(obj_len_off);
    e.buf.bytes(&.{ 0x49, 0x8d, 0x82 });
    e.buf.u32le(hdr);
    e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
    e.buf.u32le(obj_fields_off);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x80 });
    e.buf.u32le(gc_list_off);
    e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
    e.buf.u32le(obj_next_off);
    const bytes_nalloc = e.newLabel();
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd8, 0x48, 0x85, 0xc0 });
    e.jmpCond(1, bytes_nalloc);
    e.buf.bytes(&.{ 0xb8, 1, 0, 0, 0 });
    e.bind(bytes_nalloc);
    e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 4, 0x48, 0x8d, 0x80 });
    e.buf.u32le(@sizeOf(wasm.GcObj) + 32);
    e.buf.bytes(&.{ 0x49, 0x89, 0x82 });
    e.buf.u32le(obj_bytes_off);
    e.buf.bytes(&.{ 0x4d, 0x89, 0x8a });
    e.buf.u32le(obj_arena_off);
    e.buf.bytes(&.{ 0x45, 0x89, 0xb2 });
    e.buf.u32le(obj_alloc_off);
    e.buf.bytes(&.{ 0x4d, 0x89, 0x90 });
    e.buf.u32le(gc_list_off);
    e.buf.bytes(&.{ 0x49, 0x01, 0x80 });
    e.buf.u32le(gc_bytes_off);
    e.buf.bytes(&.{ 0x49, 0xff, 0x80 });
    e.buf.u32le(gc_objects_off);
    if (sub == 6) {
        const fill_loop = e.newLabel();
        const fill_done = e.newLabel();
        e.buf.bytes(&.{ 0x49, 0x8d, 0x92 });
        e.buf.u32le(hdr);
        e.loadSlot(0, sp - 2);
        e.loadSlotHi(1, sp - 2);
        e.bind(fill_loop);
        e.buf.bytes(&.{ 0x4d, 0x85, 0xdb });
        e.jmpCond(0, fill_done);
        e.buf.bytes(&.{ 0x48, 0x89, 0x02, 0x48, 0x89, 0x4a, 0x08, 0x48, 0x83, 0xc2, 16, 0x49, 0xff, 0xcb });
        e.jmp(fill_loop);
        e.bind(fill_done);
    } else if (is_ref) {
        const fill_loop = e.newLabel();
        const fill_done = e.newLabel();
        e.buf.bytes(&.{ 0x49, 0x8d, 0x92 });
        e.buf.u32le(hdr);
        e.buf.bytes(&.{ 0x48, 0xc7, 0xc0, 0xff, 0xff, 0xff, 0xff });
        e.bind(fill_loop);
        e.buf.bytes(&.{ 0x4d, 0x85, 0xdb });
        e.jmpCond(0, fill_done);
        e.buf.bytes(&.{ 0x48, 0x89, 0x02, 0x48, 0x83, 0xc2, 16, 0x49, 0xff, 0xcb });
        e.jmp(fill_loop);
        e.bind(fill_done);
    }
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd0 });
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
    e.jmp(after_label);
    e.bind(fallback_label);
    emitGcAlloc(e, sub, type_idx, 0, sp, dst);
    e.bind(after_label);
    return true;
}

fn emitGcNative(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, sp: u32) bool {
    const sub: u32 = ins.op & 0xffff;
    switch (sub) {
        28 => {
            e.loadSlot(0, sp - 1);
            scalarAndConstA(e, 0x7fffffff);
            scalarShiftA(e, 2, 2);
            e.constB(1);
            scalarOpAB(e, 0);
            e.storeSlot(sp - 1);
            e.zeroSlotHi(sp - 1);
            return true;
        },
        29, 30 => {
            e.loadSlot(0, sp - 1);
            scalarShiftA(e, 0, 2);
            if (sub == 29) {
                scalarShiftA(e, 2, 1);
                scalarSignExtendA(e, 4);
                scalarShiftA(e, 1, 1);
            }
            scalarAndConstA(e, 0xffffffff);
            e.storeSlot(sp - 1);
            e.zeroSlotHi(sp - 1);
            return true;
        },
        15 => {
            const trap_label = e.newLabel();
            const after_label = e.newLabel();
            e.loadSlot(0, sp - 1);
            gcNullCheck(e, trap_label);
            gcLoadLen(e);
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x89, 0xc8 });
            } else {
                e.buf.word(0x2a0903e0);
            }
            e.storeSlot(sp - 1);
            e.zeroSlotHi(sp - 1);
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_NULL_REF);
            e.bind(after_label);
            return true;
        },
        2, 3, 4, 5 => {
            const type_idx: u32 = @truncate(ins.a);
            const field_idx: u32 = @truncate(ins.b);
            if (type_idx >= m.ntypes or m.typedefs == null) return false;
            const def = m.typedefs.?[type_idx];
            if (field_idx >= def.nfields or def.fields == null) return false;
            const packed_kind = def.fields.?[field_idx].packed_kind;
            const obj_slot = if (sub == 5) sp - 2 else sp - 1;
            const trap_label = e.newLabel();
            const oob_label = e.newLabel();
            const after_label = e.newLabel();
            e.loadSlot(0, obj_slot);
            gcNullCheck(e, trap_label);
            gcLoadLen(e);
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x81, 0xf9 });
                e.buf.u32le(field_idx);
                e.jmpCond(4, oob_label);
            } else {
                if (field_idx <= 4095) {
                    e.buf.word(0x71000000 | (field_idx << 10) | (9 << 5) | 31);
                } else {
                    e.constReg(10, field_idx);
                    e.buf.word(0x6b0a013f);
                }
                e.jmpCond(4, oob_label);
            }
            gcFieldsPtr(e);
            const disp = field_idx * 16;
            if (sub == 5) {
                e.loadSlot(0, sp - 1);
                if (e.arch == 1) {
                    e.buf.bytes(&.{ 0x48, 0x89, 0x82 });
                    e.buf.u32le(disp);
                } else if (disp <= 32760) {
                    e.buf.word(0xf9000000 | ((disp / 8) << 10) | (9 << 5));
                } else {
                    e.constReg(10, disp);
                    e.buf.word(0x8b0a0129);
                    e.buf.word(0xf9000120);
                }
                e.loadSlotHi(0, sp - 1);
                if (e.arch == 1) {
                    e.buf.bytes(&.{ 0x48, 0x89, 0x82 });
                    e.buf.u32le(disp + 8);
                } else if (disp <= 32760) {
                    e.buf.word(0xf9000000 | (((disp + 8) / 8) << 10) | (9 << 5));
                } else {
                    e.buf.word(0xf9000520);
                }
            } else {
                if (e.arch == 1) {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x82 });
                    e.buf.u32le(disp);
                } else if (disp <= 32760) {
                    e.buf.word(0xf9400000 | ((disp / 8) << 10) | (9 << 5));
                } else {
                    e.constReg(10, disp);
                    e.buf.word(0x8b0a0129);
                    e.buf.word(0xf9400120);
                }
                gcPackedAdjust(e, sub, packed_kind);
                e.storeSlot(obj_slot);
                if (packed_kind != 0) {
                    e.zeroSlotHi(obj_slot);
                } else {
                    if (e.arch == 1) {
                        e.buf.bytes(&.{ 0x48, 0x8b, 0x82 });
                        e.buf.u32le(disp + 8);
                    } else if (disp <= 32760) {
                        e.buf.word(0xf9400000 | (((disp + 8) / 8) << 10) | (9 << 5));
                    } else {
                        e.buf.word(0xf9400520);
                    }
                    e.storeSlotHi(obj_slot);
                }
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_NULL_REF);
            e.bind(oob_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        11, 12, 13, 14 => {
            const type_idx: u32 = @truncate(ins.a);
            if (type_idx >= m.ntypes or m.typedefs == null) return false;
            const def = m.typedefs.?[type_idx];
            if (def.nfields < 1 or def.fields == null) return false;
            const packed_kind = def.fields.?[0].packed_kind;
            const obj_slot = if (sub == 14) sp - 3 else sp - 2;
            const idx_slot = obj_slot + 1;
            const trap_label = e.newLabel();
            const oob_label = e.newLabel();
            const after_label = e.newLabel();
            if (e.arch == 1) {
                e.loadSlot(1, idx_slot);
                e.buf.bytes(&.{ 0x89, 0xc9 });
                e.loadSlot(0, obj_slot);
                gcNullCheck(e, trap_label);
                const len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
                if (len_off < 128) {
                    e.buf.bytes(&.{ 0x8b, 0x50, @truncate(len_off) });
                } else {
                    e.buf.bytes(&.{ 0x8b, 0x90 });
                    e.buf.u32le(len_off);
                }
                e.buf.bytes(&.{ 0x48, 0x39, 0xd1 });
                e.jmpCond(3, oob_label);
                gcFieldsPtr(e);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe1, 4 });
                if (sub == 14) {
                    e.loadSlot(0, sp - 1);
                    e.buf.bytes(&.{ 0x48, 0x89, 0x04, 0x0a });
                    e.loadSlotHi(0, sp - 1);
                    e.buf.bytes(&.{ 0x48, 0x89, 0x44, 0x0a, 8 });
                } else {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x04, 0x0a });
                    gcPackedAdjust(e, sub, packed_kind);
                    e.storeSlot(obj_slot);
                    if (packed_kind != 0) {
                        e.zeroSlotHi(obj_slot);
                    } else {
                        e.buf.bytes(&.{ 0x48, 0x8b, 0x44, 0x0a, 8 });
                        e.storeSlotHi(obj_slot);
                    }
                }
            } else {
                e.loadSlot(1, idx_slot);
                e.buf.word(0x2a0103e1);
                e.loadSlot(0, obj_slot);
                gcNullCheck(e, trap_label);
                gcLoadLen(e);
                e.buf.word(0xeb09003f);
                e.jmpCond(3, oob_label);
                gcFieldsPtr(e);
                e.buf.word(0xd3400000 | ((64 - 4) << 16) | ((63 - 4) << 10) | (1 << 5) | 1);
                e.buf.word(0x8b010129);
                if (sub == 14) {
                    e.loadSlot(0, sp - 1);
                    e.buf.word(0xf9000120);
                    e.loadSlotHi(0, sp - 1);
                    e.buf.word(0xf9000520);
                } else {
                    e.buf.word(0xf9400120);
                    gcPackedAdjust(e, sub, packed_kind);
                    e.storeSlot(obj_slot);
                    if (packed_kind != 0) {
                        e.zeroSlotHi(obj_slot);
                    } else {
                        e.buf.word(0xf9400520);
                        e.storeSlotHi(obj_slot);
                    }
                }
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_NULL_REF);
            e.bind(oob_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        16 => {
            e.fuelCheckSlot(sp - 1, 0, false);
            const trap_label = e.newLabel();
            const oob_label = e.newLabel();
            const after_label = e.newLabel();
            const len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
            const fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
            if (e.arch == 1) {
                e.loadSlot(1, sp - 1);
                e.buf.bytes(&.{ 0x89, 0xc9 });
                e.loadSlot(2, sp - 3);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.loadSlot(0, sp - 4);
                gcNullCheck(e, trap_label);
                if (len_off < 128) {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x40, @truncate(len_off) });
                } else {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x80 });
                    e.buf.u32le(len_off);
                }
                e.buf.bytes(&.{ 0x49, 0x89, 0xd1 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xc9 });
                e.buf.bytes(&.{ 0x4d, 0x39, 0xc1 });
                e.jmpCond(5, oob_label);
                if (fields_off < 128) {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x78, @truncate(fields_off) });
                } else {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0xb8 });
                    e.buf.u32le(fields_off);
                }
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xd7 });
                e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
                e.jmpCond(0, after_label);
                e.loadSlot(0, sp - 2);
                e.loadSlotHi(2, sp - 2);
                const loop_label = e.newLabel();
                e.bind(loop_label);
                e.buf.bytes(&.{ 0x48, 0x89, 0x07 });
                e.buf.bytes(&.{ 0x48, 0x89, 0x57, 0x08 });
                e.buf.bytes(&.{ 0x48, 0x83, 0xc7, 0x10 });
                e.buf.bytes(&.{ 0x48, 0xff, 0xc9 });
                e.jmpCond(1, loop_label);
            } else {
                e.loadSlot(2, sp - 1);
                e.buf.word(0x2a0203e2);
                e.loadSlot(3, sp - 3);
                e.buf.word(0x2a0303e3);
                e.loadSlot(0, sp - 4);
                gcNullCheck(e, trap_label);
                gcLoadLen(e);
                e.buf.word(0xab02006a);
                e.buf.word(0xeb09015f);
                e.jmpCond(5, oob_label);
                gcFieldsPtr(e);
                e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (3 << 5) | 3);
                e.buf.word(0x8b030129);
                e.addFixup(e.buf.len, after_label, 2);
                e.buf.word(0xb4000002);
                e.loadSlot(0, sp - 2);
                e.loadSlotHi(1, sp - 2);
                const loop_label = e.newLabel();
                e.bind(loop_label);
                e.buf.word(0xf9000120);
                e.buf.word(0xf9000521);
                e.buf.word(0x91004129);
                e.buf.word(0xf1000442);
                e.jmpCond(1, loop_label);
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_NULL_REF);
            e.bind(oob_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        17 => {
            e.fuelCheckSlot(sp - 1, 0, false);
            const trap_label = e.newLabel();
            const oob_label = e.newLabel();
            const after_label = e.newLabel();
            const len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
            const fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
            if (e.arch == 1) {
                e.loadSlot(1, sp - 1);
                e.buf.bytes(&.{ 0x89, 0xc9 });
                e.loadSlot(0, sp - 5);
                gcNullCheck(e, trap_label);
                if (len_off < 128) {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x40, @truncate(len_off) });
                } else {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x80 });
                    e.buf.u32le(len_off);
                }
                if (fields_off < 128) {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x78, @truncate(fields_off) });
                } else {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0xb8 });
                    e.buf.u32le(fields_off);
                }
                e.loadSlot(2, sp - 4);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x49, 0x89, 0xd1 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xc9 });
                e.buf.bytes(&.{ 0x4d, 0x39, 0xc1 });
                e.jmpCond(5, oob_label);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xd7 });
                e.loadSlot(0, sp - 3);
                gcNullCheck(e, trap_label);
                if (len_off < 128) {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x40, @truncate(len_off) });
                } else {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x80 });
                    e.buf.u32le(len_off);
                }
                if (fields_off < 128) {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x70, @truncate(fields_off) });
                } else {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0xb0 });
                    e.buf.u32le(fields_off);
                }
                e.loadSlot(2, sp - 2);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x49, 0x89, 0xd1 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xc9 });
                e.buf.bytes(&.{ 0x4d, 0x39, 0xc1 });
                e.jmpCond(5, oob_label);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xd6 });
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe1, 0x04 });
                e.buf.bytes(&.{ 0x48, 0x89, 0xca });
                e.win64Shuffle4();
                e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
                e.buf.u32le(@offsetOf(Env, "memmove_fn"));
            } else {
                e.loadSlot(2, sp - 1);
                e.buf.word(0x2a0203e2);
                e.loadSlot(3, sp - 4);
                e.buf.word(0x2a0303e3);
                e.loadSlot(0, sp - 5);
                gcNullCheck(e, trap_label);
                gcLoadLen(e);
                e.buf.word(0xab02006a);
                e.buf.word(0xeb09015f);
                e.jmpCond(5, oob_label);
                gcFieldsPtr(e);
                e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (3 << 5) | 3);
                e.buf.word(0x8b03012d);
                e.loadSlot(4, sp - 2);
                e.buf.word(0x2a0403e4);
                e.loadSlot(0, sp - 3);
                gcNullCheck(e, trap_label);
                gcLoadLen(e);
                e.buf.word(0xab02008a);
                e.buf.word(0xeb09015f);
                e.jmpCond(5, oob_label);
                gcFieldsPtr(e);
                e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (4 << 5) | 4);
                e.buf.word(0x8b040121);
                e.buf.word(0xaa0d03e0);
                e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (2 << 5) | 2);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "memmove_fn")) / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xd63f0120);
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_NULL_REF);
            e.bind(oob_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        19 => {
            e.fuelCheckSlot(sp - 1, 0, false);
            const elem_idx: u32 = @truncate(ins.b);
            if (elem_idx >= m.nelems) return false;
            if (m.nglobals > 0x7fffffff) return false;
            const trap_label = e.newLabel();
            const oob_label = e.newLabel();
            const after_label = e.newLabel();
            const len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
            const fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
            const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
            const seg_off: u32 = elem_idx * @as(u32, @intCast(@sizeOf(wasm.ElemSeg)));
            const items_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "items"));
            const nitems_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "nitems"));
            const dropped_off: u32 = @intCast(@offsetOf(wasm.Instance, "elem_dropped"));
            if (e.arch == 1) {
                e.loadSlot(1, sp - 1);
                e.buf.bytes(&.{ 0x89, 0xc9 });
                e.loadSlot(2, sp - 2);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(@offsetOf(wasm.Instance, "module"));
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(@offsetOf(wasm.Module, "elems"));
                e.buf.bytes(&.{ 0x4d, 0x8d, 0x89 });
                e.buf.u32le(seg_off);
                e.buf.bytes(&.{ 0x45, 0x8b, 0x91 });
                e.buf.u32le(nitems_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9b });
                e.buf.u32le(dropped_off);
                e.buf.bytes(&.{ 0x41, 0x80, 0xbb });
                e.buf.u32le(elem_idx);
                e.buf.byte(0);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.bytes(&.{ 0x45, 0x31, 0xd2 });
                e.bind(not_dropped);
                e.buf.bytes(&.{ 0x49, 0x89, 0xd3 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xcb });
                e.buf.bytes(&.{ 0x4d, 0x39, 0xd3 });
                e.jmpCond(5, oob_label);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xb1 });
                e.buf.u32le(items_off);
                e.buf.bytes(&.{ 0x48, 0x8d, 0x34, 0xd6 });
                e.loadSlot(0, sp - 4);
                gcNullCheck(e, trap_label);
                if (len_off < 128) {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x40, @truncate(len_off) });
                } else {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x80 });
                    e.buf.u32le(len_off);
                }
                if (fields_off < 128) {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x78, @truncate(fields_off) });
                } else {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0xb8 });
                    e.buf.u32le(fields_off);
                }
                e.loadSlot(2, sp - 3);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x49, 0x89, 0xd1 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xc9 });
                e.buf.bytes(&.{ 0x4d, 0x39, 0xc1 });
                e.jmpCond(5, oob_label);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xd7 });
                e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
                e.jmpCond(0, after_label);
                const loop_label = e.newLabel();
                const store_label = e.newLabel();
                const null_label = e.newLabel();
                const next_label = e.newLabel();
                const func_label = e.newLabel();
                e.bind(loop_label);
                e.buf.bytes(&.{ 0x48, 0x8b, 0x06 });
                e.buf.bytes(&.{ 0x48, 0x83, 0xf8, 0xff });
                e.jmpCond(0, store_label);
                e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
                e.jmpCond(7, func_label);
                e.buf.bytes(&.{ 0x48, 0x89, 0xc2 });
                e.buf.bytes(&.{ 0x48, 0x0f, 0xba, 0xf2, 0x3f });
                e.buf.bytes(&.{ 0x48, 0x81, 0xfa });
                e.buf.u32le(m.nglobals);
                e.jmpCond(3, null_label);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
                e.buf.u32le(@offsetOf(Env, "globals_ptr"));
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04 });
                e.buf.bytes(&.{ 0x49, 0x8b, 0x04, 0x10 });
                e.buf.bytes(&.{ 0x48, 0x89, 0x07 });
                e.buf.bytes(&.{ 0x49, 0x8b, 0x54, 0x10, 0x08 });
                e.buf.bytes(&.{ 0x48, 0x89, 0x57, 0x08 });
                e.jmp(next_label);
                e.bind(null_label);
                e.buf.bytes(&.{ 0x48, 0xc7, 0xc0, 0xff, 0xff, 0xff, 0xff });
                e.jmp(store_label);
                e.bind(func_label);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 0x03, 0x48, 0x83, 0xc8, 0x02 });
                e.bind(store_label);
                e.buf.bytes(&.{ 0x48, 0x89, 0x07 });
                e.buf.bytes(&.{ 0x48, 0xc7, 0x47, 0x08, 0, 0, 0, 0 });
                e.bind(next_label);
                e.buf.bytes(&.{ 0x48, 0x83, 0xc6, 0x08 });
                e.buf.bytes(&.{ 0x48, 0x83, 0xc7, 0x10 });
                e.buf.bytes(&.{ 0x48, 0xff, 0xc9 });
                e.jmpCond(1, loop_label);
            } else {
                e.loadSlot(2, sp - 1);
                e.buf.word(0x2a0203e2);
                e.loadSlot(3, sp - 2);
                e.buf.word(0x2a0303e3);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 13);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(wasm.Instance, "module")) / 8) << 10) | (13 << 5) | 13);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(wasm.Module, "elems")) / 8) << 10) | (13 << 5) | 13);
                if (seg_off <= 4095) {
                    e.buf.word(0x91000000 | (seg_off << 10) | (13 << 5) | 13);
                } else {
                    e.constReg(11, seg_off);
                    e.buf.word(0x8b0b01ad);
                }
                e.buf.word(0xb9400000 | ((nitems_off / 4) << 10) | (13 << 5) | 11);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 12);
                e.buf.word(0xf9400000 | ((dropped_off / 8) << 10) | (12 << 5) | 12);
                if (elem_idx <= 4095) {
                    e.buf.word(0x39400000 | (elem_idx << 10) | (12 << 5) | 12);
                } else {
                    e.constReg(9, elem_idx);
                    e.buf.word(0x8b09018c);
                    e.buf.word(0x3940018c);
                }
                e.buf.word(0x7100019f);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.word(0xaa1f03eb);
                e.bind(not_dropped);
                e.buf.word(0xab020069);
                e.buf.word(0xeb0b013f);
                e.jmpCond(5, oob_label);
                e.buf.word(0xf9400000 | ((items_off / 8) << 10) | (13 << 5) | 1);
                e.buf.word(0xd3400000 | (61 << 16) | (60 << 10) | (3 << 5) | 3);
                e.buf.word(0x8b030021);
                e.loadSlot(4, sp - 3);
                e.buf.word(0x2a0403e4);
                e.loadSlot(0, sp - 4);
                gcNullCheck(e, trap_label);
                gcLoadLen(e);
                e.buf.word(0xab02008a);
                e.buf.word(0xeb09015f);
                e.jmpCond(5, oob_label);
                gcFieldsPtr(e);
                e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (4 << 5) | 4);
                e.buf.word(0x8b040120);
                e.addFixup(e.buf.len, after_label, 2);
                e.buf.word(0xb4000002);
                e.constReg(14, 0x7fffffffffffffff);
                e.constReg(15, m.nglobals);
                const loop_label = e.newLabel();
                const store_label = e.newLabel();
                const null_label = e.newLabel();
                const next_label = e.newLabel();
                const func_label = e.newLabel();
                e.bind(loop_label);
                e.buf.word(0xf9400029);
                e.buf.word(0xb100053f);
                e.jmpCond(0, store_label);
                e.buf.word(0xf100013f);
                e.jmpCond(7, func_label);
                e.buf.word(0x8a0e012a);
                e.buf.word(0xeb0f015f);
                e.jmpCond(3, null_label);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "globals_ptr")) / 8) << 10) | (20 << 5) | 11);
                e.buf.word(0x8b0a116b);
                e.buf.word(0xf9400169);
                e.buf.word(0xf9000009);
                e.buf.word(0xf9400569);
                e.buf.word(0xf9000409);
                e.jmp(next_label);
                e.bind(null_label);
                e.buf.word(0x92800009);
                e.jmp(store_label);
                e.bind(func_label);
                a64Lsl(e, 9, 9, 3);
                e.constReg(10, 2);
                e.buf.word(0xaa0a0129);
                e.bind(store_label);
                e.buf.word(0xf9000009);
                e.buf.word(0xf900041f);
                e.bind(next_label);
                e.buf.word(0x91002021);
                e.buf.word(0x91004000);
                e.buf.word(0xf1000442);
                e.jmpCond(1, loop_label);
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_NULL_REF);
            e.bind(oob_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        0, 1, 6, 7, 8, 9, 10 => {
            const type_idx: u32 = @truncate(ins.a);
            if (type_idx >= m.ntypes or m.typedefs == null) return false;
            const def = m.typedefs.?[type_idx];
            const want_kind: u8 = if (sub <= 1) 1 else 2;
            if (def.kind != want_kind) return false;
            const seg_or_count: u32 = if (sub >= 8) @truncate(ins.b) else 0;
            if (sub == 9 and seg_or_count >= m.ndatas) return false;
            if (sub == 10 and seg_or_count >= m.nelems) return false;
            const pops: u32 = switch (sub) {
                0 => def.nfields,
                1 => 0,
                6, 9, 10 => 2,
                7 => 1,
                else => seg_or_count,
            };
            if (sp < pops) return false;
            if (sub == 6 or sub == 7) e.fuelCheckSlot(sp - 1, 0, false);
            if (sub <= 1) e.fuelCheckAmount(def.nfields);
            if (sub == 8) e.fuelCheckAmount(seg_or_count);
            if (e.arch == 1 and (sub == 0 or sub == 1 or sub == 8) and emitGcBumpX86(e, m, sub, type_idx, seg_or_count, sp, sp - pops)) return true;
            if (e.arch == 1 and (sub == 6 or sub == 7) and emitGcArrayBumpX86(e, m, sub, type_idx, sp, sp - pops)) return true;
            if (e.arch == 2 and (sub == 0 or sub == 1 or sub == 8) and emitGcBumpArm(e, m, sub, type_idx, seg_or_count, sp, sp - pops)) return true;
            if (e.arch == 2 and (sub == 6 or sub == 7) and emitGcArrayBumpArm(e, m, sub, type_idx, sp, sp - pops)) return true;
            emitGcAlloc(e, sub, type_idx, seg_or_count, sp, sp - pops);
            return true;
        },
        20, 21 => {
            const target_t: u8 = @truncate(ins.a);
            const target_heap: i32 = @intCast(@as(i64, @bitCast(ins.b)));
            if (sub == 20) {
                emitCastCheck(e, m, target_t, target_heap, ins.d != 0, sp - 1, sp - 1);
            } else {
                emitCastCheck(e, m, target_t, target_heap, ins.d != 0, sp - 1, sp);
                const trap_label = e.newLabel();
                const after_label = e.newLabel();
                e.loadSlot(0, sp);
                if (e.arch == 1) {
                    e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
                } else {
                    e.buf.word(0xf100001f);
                }
                e.jmpCond(0, trap_label);
                e.jmp(after_label);
                e.bind(trap_label);
                e.trap(wasm.TRAP_TYPE_MISMATCH | TRAP_VARIANT_CAST);
                e.bind(after_label);
            }
            return true;
        },
        18 => {
            e.fuelCheckSlot(sp - 1, 0, false);
            const type_idx: u32 = @truncate(ins.a);
            const data_idx: u32 = @truncate(ins.b);
            if (type_idx >= m.ntypes or m.typedefs == null or data_idx >= m.ndatas) return false;
            const def = m.typedefs.?[type_idx];
            if (def.kind != 2 or def.nfields < 1 or def.fields == null) return false;
            const esize = wasm.gcElemSize(def.fields.?[0]);
            const eshift: u32 = switch (esize) {
                1 => 0,
                2 => 1,
                4 => 2,
                8 => 3,
                else => 4,
            };
            const trap_label = e.newLabel();
            const oob_label = e.newLabel();
            const after_label = e.newLabel();
            const len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
            const fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
            const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
            const seg_off: u32 = data_idx * @as(u32, @intCast(@sizeOf(wasm.DataSeg)));
            const data_off: u32 = @intCast(@offsetOf(wasm.DataSeg, "data"));
            const seglen_off: u32 = @intCast(@offsetOf(wasm.DataSeg, "len"));
            const dropped_off: u32 = @intCast(@offsetOf(wasm.Instance, "data_dropped"));
            if (e.arch == 1) {
                e.loadSlot(1, sp - 1);
                e.buf.bytes(&.{ 0x89, 0xc9 });
                e.loadSlot(2, sp - 2);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(@offsetOf(wasm.Instance, "module"));
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(@offsetOf(wasm.Module, "datas"));
                e.buf.bytes(&.{ 0x4d, 0x8d, 0x89 });
                e.buf.u32le(seg_off);
                e.buf.bytes(&.{ 0x45, 0x8b, 0x91 });
                e.buf.u32le(seglen_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9b });
                e.buf.u32le(dropped_off);
                e.buf.bytes(&.{ 0x41, 0x80, 0xbb });
                e.buf.u32le(data_idx);
                e.buf.byte(0);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.bytes(&.{ 0x45, 0x31, 0xd2 });
                e.bind(not_dropped);
                if (esize == 16) {
                    e.buf.bytes(&.{ 0x48, 0x89, 0xc8, 0x48, 0xc1, 0xe0, 0x04, 0x48, 0x01, 0xd0 });
                } else {
                    const sib: u8 = switch (esize) {
                        1 => 0x0a,
                        2 => 0x4a,
                        4 => 0x8a,
                        else => 0xca,
                    };
                    e.buf.bytes(&.{ 0x48, 0x8d, 0x04, sib });
                }
                e.buf.bytes(&.{ 0x4c, 0x39, 0xd0 });
                e.jmpCond(5, oob_label);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xb1 });
                e.buf.u32le(data_off);
                e.buf.bytes(&.{ 0x48, 0x01, 0xd6 });
                e.loadSlot(0, sp - 4);
                gcNullCheck(e, trap_label);
                if (len_off < 128) {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x40, @truncate(len_off) });
                } else {
                    e.buf.bytes(&.{ 0x44, 0x8b, 0x80 });
                    e.buf.u32le(len_off);
                }
                if (fields_off < 128) {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x78, @truncate(fields_off) });
                } else {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0xb8 });
                    e.buf.u32le(fields_off);
                }
                e.loadSlot(2, sp - 3);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x49, 0x89, 0xd1, 0x49, 0x01, 0xc9, 0x4d, 0x39, 0xc1 });
                e.jmpCond(5, oob_label);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04, 0x48, 0x01, 0xd7 });
                e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
                e.jmpCond(0, after_label);
                const loop_label = e.newLabel();
                e.bind(loop_label);
                switch (esize) {
                    1 => e.buf.bytes(&.{ 0x0f, 0xb6, 0x06 }),
                    2 => e.buf.bytes(&.{ 0x0f, 0xb7, 0x06 }),
                    4 => e.buf.bytes(&.{ 0x8b, 0x06 }),
                    else => e.buf.bytes(&.{ 0x48, 0x8b, 0x06 }),
                }
                e.buf.bytes(&.{ 0x48, 0x89, 0x07 });
                if (esize == 16) {
                    e.buf.bytes(&.{ 0x48, 0x8b, 0x56, 0x08, 0x48, 0x89, 0x57, 0x08 });
                } else {
                    e.buf.bytes(&.{ 0x48, 0xc7, 0x47, 0x08, 0, 0, 0, 0 });
                }
                e.buf.bytes(&.{ 0x48, 0x83, 0xc6, @truncate(esize) });
                e.buf.bytes(&.{ 0x48, 0x83, 0xc7, 0x10 });
                e.buf.bytes(&.{ 0x48, 0xff, 0xc9 });
                e.jmpCond(1, loop_label);
            } else {
                e.loadSlot(2, sp - 1);
                e.buf.word(0x2a0203e2);
                e.loadSlot(3, sp - 2);
                e.buf.word(0x2a0303e3);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 13);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(wasm.Instance, "module")) / 8) << 10) | (13 << 5) | 13);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(wasm.Module, "datas")) / 8) << 10) | (13 << 5) | 13);
                if (seg_off <= 4095) {
                    e.buf.word(0x91000000 | (seg_off << 10) | (13 << 5) | 13);
                } else {
                    e.constReg(11, seg_off);
                    e.buf.word(0x8b0b01ad);
                }
                e.buf.word(0xb9400000 | ((seglen_off / 4) << 10) | (13 << 5) | 11);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 12);
                e.buf.word(0xf9400000 | ((dropped_off / 8) << 10) | (12 << 5) | 12);
                if (data_idx <= 4095) {
                    e.buf.word(0x39400000 | (data_idx << 10) | (12 << 5) | 12);
                } else {
                    e.constReg(9, data_idx);
                    e.buf.word(0x8b09018c);
                    e.buf.word(0x3940018c);
                }
                e.buf.word(0x7100019f);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.word(0xaa1f03eb);
                e.bind(not_dropped);
                e.buf.word(0x8b000000 | (2 << 16) | (eshift << 10) | (3 << 5) | 10);
                e.buf.word(0xeb0b015f);
                e.jmpCond(5, oob_label);
                e.buf.word(0xf9400000 | ((data_off / 8) << 10) | (13 << 5) | 1);
                e.buf.word(0x8b030021);
                e.loadSlot(4, sp - 3);
                e.buf.word(0x2a0403e4);
                e.loadSlot(0, sp - 4);
                gcNullCheck(e, trap_label);
                gcLoadLen(e);
                e.buf.word(0xab02008a);
                e.buf.word(0xeb09015f);
                e.jmpCond(5, oob_label);
                gcFieldsPtr(e);
                e.buf.word(0x8b041120);
                e.addFixup(e.buf.len, after_label, 2);
                e.buf.word(0xb4000002);
                const loop_label = e.newLabel();
                e.bind(loop_label);
                switch (esize) {
                    1 => e.buf.word(0x39400029),
                    2 => e.buf.word(0x79400029),
                    4 => e.buf.word(0xb9400029),
                    else => e.buf.word(0xf9400029),
                }
                e.buf.word(0xf9000009);
                if (esize == 16) {
                    e.buf.word(0xf9400429);
                    e.buf.word(0xf9000409);
                } else {
                    e.buf.word(0xf900041f);
                }
                e.buf.word(0x91000000 | (esize << 10) | (1 << 5) | 1);
                e.buf.word(0x91004000);
                e.buf.word(0xf1000442);
                e.jmpCond(1, loop_label);
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_NULL_REF);
            e.bind(oob_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        else => return false,
    }
}
fn miscBoundsCheck(e: *Emitter, trap_label: u32) void {
    if (e.arch == 1) {
        e.buf.bytes(&.{ 0x49, 0x8b, 0xb4, 0x24 });
        e.buf.u32le(@offsetOf(Env, "mem_len_ptr"));
        e.buf.bytes(&.{ 0x48, 0x8b, 0x36 });
        e.buf.bytes(&.{ 0x48, 0x39, 0xf2 });
        e.jmpCond(5, trap_label);
    } else {
        e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_len_ptr")) / 8) << 10) | (20 << 5) | 10);
        e.buf.word(0xf9400000 | (10 << 5) | 10);
        e.buf.word(0xeb0a013f);
        e.jmpCond(5, trap_label);
    }
}
fn emitMiscNative(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, pc: u32, sp: u32) bool {
    const sub: u32 = ins.op & 0xffff;
    switch (sub) {
        9, 13 => {
            const idx: u32 = @truncate(ins.a);
            const dropped_off: u32 = if (sub == 9) @intCast(@offsetOf(wasm.Instance, "data_dropped")) else @intCast(@offsetOf(wasm.Instance, "elem_dropped"));
            const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
                e.buf.u32le(dropped_off);
                e.buf.bytes(&.{ 0xc6, 0x81 });
                e.buf.u32le(idx);
                e.buf.byte(1);
            } else {
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xf9400000 | ((dropped_off / 8) << 10) | (9 << 5) | 9);
                e.buf.word(0x5280002a);
                if (idx <= 4095) {
                    e.buf.word(0x39000000 | (idx << 10) | (9 << 5) | 10);
                } else {
                    e.constReg(11, idx);
                    e.buf.word(0x8b0b0129);
                    e.buf.word(0x3900012a);
                }
            }
            return true;
        },
        16 => {
            const idx: u32 = @truncate(ins.a);
            if (idx >= m.ntables) return false;
            const is64 = m.tables.?[idx].is64;
            const len_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
            const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
                e.buf.u32le(len_off);
                e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
                e.buf.u32le(idx * 8);
                if (!is64) e.buf.bytes(&.{ 0x89, 0xc0 });
            } else {
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xf9400000 | ((len_off / 8) << 10) | (9 << 5) | 9);
                if (idx <= 4095) {
                    e.buf.word(0xf9400000 | (idx << 10) | (9 << 5));
                } else {
                    e.constReg(11, idx * 8);
                    e.buf.word(0x8b0b0129);
                    e.buf.word(0xf9400120);
                }
                if (!is64) e.buf.word(0x2a0003e0);
            }
            e.storeSlot(sp);
            e.zeroSlotHi(sp);
            return true;
        },
        11 => {
            if (ins.a != 0 or m.nmems == 0) return false;
            const addr64 = m.mems.?[0].memory64;
            e.fuelCheckSlot(sp - 1, 4, addr64);
            const trap_label = e.newLabel();
            const after_label = e.newLabel();
            if (e.arch == 1) {
                e.loadSlot(0, sp - 3);
                if (!addr64) e.buf.bytes(&.{ 0x89, 0xc0 });
                e.loadSlot(1, sp - 1);
                if (!addr64) e.buf.bytes(&.{ 0x89, 0xc9 });
                e.buf.bytes(&.{ 0x48, 0x89, 0xc2 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xca });
                e.jmpCond(2, trap_label);
                miscBoundsCheck(e, trap_label);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xbc, 0x24 });
                e.buf.u32le(@offsetOf(Env, "mem_data_ptr"));
                e.buf.bytes(&.{ 0x48, 0x8b, 0x3f });
                e.buf.bytes(&.{ 0x48, 0x01, 0xc7 });
                e.loadSlot(2, sp - 2);
                e.buf.bytes(&.{ 0x89, 0xd6 });
                e.buf.bytes(&.{ 0x48, 0x89, 0xca });
                e.win64Shuffle4();
                e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
                e.buf.u32le(@offsetOf(Env, "memset_fn"));
            } else {
                e.loadSlot(0, sp - 3);
                if (!addr64) e.buf.word(0x2a0003e0);
                e.loadSlot(2, sp - 1);
                if (!addr64) e.buf.word(0x2a0203e2);
                e.buf.word(0xab020009);
                e.jmpCond(3, trap_label);
                miscBoundsCheck(e, trap_label);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_data_ptr")) / 8) << 10) | (20 << 5) | 10);
                e.buf.word(0xf9400000 | (10 << 5) | 10);
                e.buf.word(0x8b000140);
                e.loadSlot(1, sp - 2);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "memset_fn")) / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xd63f0120);
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        10 => {
            if (ins.a != 0 or ins.b != 0 or m.nmems == 0) return false;
            const addr64 = m.mems.?[0].memory64;
            e.fuelCheckSlot(sp - 1, 4, addr64);
            const trap_label = e.newLabel();
            const after_label = e.newLabel();
            if (e.arch == 1) {
                e.loadSlot(0, sp - 3);
                if (!addr64) e.buf.bytes(&.{ 0x89, 0xc0 });
                e.loadSlot(1, sp - 1);
                if (!addr64) e.buf.bytes(&.{ 0x89, 0xc9 });
                e.buf.bytes(&.{ 0x48, 0x89, 0xc2 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xca });
                e.jmpCond(2, trap_label);
                miscBoundsCheck(e, trap_label);
                e.loadSlot(2, sp - 2);
                if (!addr64) e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x49, 0x89, 0xd0 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xc8 });
                e.jmpCond(2, trap_label);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xb4, 0x24 });
                e.buf.u32le(@offsetOf(Env, "mem_len_ptr"));
                e.buf.bytes(&.{ 0x48, 0x8b, 0x36 });
                e.buf.bytes(&.{ 0x49, 0x39, 0xf0 });
                e.jmpCond(5, trap_label);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xbc, 0x24 });
                e.buf.u32le(@offsetOf(Env, "mem_data_ptr"));
                e.buf.bytes(&.{ 0x48, 0x8b, 0x3f });
                e.buf.bytes(&.{ 0x48, 0x89, 0xfe });
                e.buf.bytes(&.{ 0x48, 0x01, 0xc7 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xd6 });
                e.buf.bytes(&.{ 0x48, 0x89, 0xca });
                e.win64Shuffle4();
                e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
                e.buf.u32le(@offsetOf(Env, "memmove_fn"));
            } else {
                e.loadSlot(0, sp - 3);
                if (!addr64) e.buf.word(0x2a0003e0);
                e.loadSlot(2, sp - 1);
                if (!addr64) e.buf.word(0x2a0203e2);
                e.buf.word(0xab020009);
                e.jmpCond(3, trap_label);
                miscBoundsCheck(e, trap_label);
                e.loadSlot(1, sp - 2);
                if (!addr64) e.buf.word(0x2a0103e1);
                e.buf.word(0xab020029);
                e.jmpCond(3, trap_label);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_len_ptr")) / 8) << 10) | (20 << 5) | 10);
                e.buf.word(0xf9400000 | (10 << 5) | 10);
                e.buf.word(0xeb0a013f);
                e.jmpCond(5, trap_label);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_data_ptr")) / 8) << 10) | (20 << 5) | 10);
                e.buf.word(0xf9400000 | (10 << 5) | 10);
                e.buf.word(0x8b000140);
                e.buf.word(0x8b010141);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "memmove_fn")) / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xd63f0120);
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        8 => {
            const idx: u32 = @truncate(ins.a);
            if (ins.b != 0 or m.nmems == 0 or idx >= m.ndatas) return false;
            e.fuelCheckSlot(sp - 1, 4, false);
            const addr64 = m.mems.?[0].memory64;
            const trap_label = e.newLabel();
            const after_label = e.newLabel();
            const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
            const datas_off: u32 = @intCast(@offsetOf(wasm.Module, "datas"));
            const dropped_off: u32 = @intCast(@offsetOf(wasm.Instance, "data_dropped"));
            const seg_off: u32 = idx * @as(u32, @intCast(@sizeOf(wasm.DataSeg)));
            const data_off: u32 = @intCast(@offsetOf(wasm.DataSeg, "data"));
            const len_off: u32 = @intCast(@offsetOf(wasm.DataSeg, "len"));
            if (e.arch == 1) {
                e.loadSlot(0, sp - 3);
                if (!addr64) e.buf.bytes(&.{ 0x89, 0xc0 });
                e.loadSlot(1, sp - 1);
                e.buf.bytes(&.{ 0x89, 0xc9 });
                e.loadSlot(2, sp - 2);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x49, 0x89, 0xd0 });
                e.buf.bytes(&.{ 0x48, 0x89, 0xc2 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xca });
                e.jmpCond(2, trap_label);
                miscBoundsCheck(e, trap_label);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(@offsetOf(wasm.Instance, "module"));
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(datas_off);
                e.buf.bytes(&.{ 0x4d, 0x8d, 0x89 });
                e.buf.u32le(seg_off);
                e.buf.bytes(&.{ 0x45, 0x8b, 0x91 });
                e.buf.u32le(len_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9b });
                e.buf.u32le(dropped_off);
                e.buf.bytes(&.{ 0x41, 0x80, 0xbb });
                e.buf.u32le(idx);
                e.buf.byte(0);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.bytes(&.{ 0x45, 0x31, 0xd2 });
                e.bind(not_dropped);
                e.buf.bytes(&.{ 0x4d, 0x89, 0xc3 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xcb });
                e.jmpCond(2, trap_label);
                e.buf.bytes(&.{ 0x4d, 0x39, 0xd3 });
                e.jmpCond(5, trap_label);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xbc, 0x24 });
                e.buf.u32le(@offsetOf(Env, "mem_data_ptr"));
                e.buf.bytes(&.{ 0x48, 0x8b, 0x3f });
                e.buf.bytes(&.{ 0x48, 0x01, 0xc7 });
                e.buf.bytes(&.{ 0x49, 0x8b, 0xb1 });
                e.buf.u32le(data_off);
                e.buf.bytes(&.{ 0x4c, 0x01, 0xc6 });
                e.buf.bytes(&.{ 0x48, 0x89, 0xca });
                e.win64Shuffle4();
                e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
                e.buf.u32le(@offsetOf(Env, "memmove_fn"));
            } else {
                e.loadSlot(14, sp - 3);
                if (!addr64) e.buf.word(0x2a0e03ee);
                e.loadSlot(15, sp - 2);
                e.buf.word(0x2a0f03ef);
                e.loadSlot(2, sp - 1);
                e.buf.word(0x2a0203e2);
                e.buf.word(0xab0201c9);
                e.jmpCond(3, trap_label);
                miscBoundsCheck(e, trap_label);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(wasm.Instance, "module")) / 8) << 10) | (10 << 5) | 10);
                e.buf.word(0xf9400000 | ((datas_off / 8) << 10) | (10 << 5) | 10);
                if (seg_off <= 4095) {
                    e.buf.word(0x91000000 | (seg_off << 10) | (10 << 5) | 10);
                } else {
                    e.constReg(11, seg_off);
                    e.buf.word(0x8b0b014a);
                }
                e.buf.word(0xb9400000 | ((len_off / 4) << 10) | (10 << 5) | 11);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 12);
                e.buf.word(0xf9400000 | ((dropped_off / 8) << 10) | (12 << 5) | 12);
                if (idx <= 4095) {
                    e.buf.word(0x39400000 | (idx << 10) | (12 << 5) | 12);
                } else {
                    e.constReg(13, idx);
                    e.buf.word(0x8b0d018c);
                    e.buf.word(0x3940018c);
                }
                e.buf.word(0x7100019f);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.word(0xaa1f03eb);
                e.bind(not_dropped);
                e.buf.word(0xab0201ed);
                e.jmpCond(3, trap_label);
                e.buf.word(0xeb0b01bf);
                e.jmpCond(5, trap_label);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "mem_data_ptr")) / 8) << 10) | (20 << 5) | 0);
                e.buf.word(0xf9400000 | 0);
                e.buf.word(0x8b0e0000);
                e.buf.word(0xf9400000 | ((data_off / 8) << 10) | (10 << 5) | 1);
                e.buf.word(0x8b0f0021);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "memmove_fn")) / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xd63f0120);
            }
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        15 => {
            const idx: u32 = @truncate(ins.a);
            if (idx >= m.ntables) return false;
            e.fuelCheckSlot(sp - 1, 0, m.tables.?[idx].is64);
            e.tableGrowSeq(sp, idx, m.tables.?[idx].is64);
            return true;
        },
        12 => {
            const elem_idx: u32 = @truncate(ins.a);
            const tbl_idx: u32 = @truncate(ins.b);
            if (elem_idx >= m.nelems or tbl_idx >= m.ntables) return false;
            e.fuelCheckSlot(sp - 1, 0, false);
            if (m.nglobals > 0x7fffffff) return false;
            const dst64 = m.tables.?[tbl_idx].is64;
            const trap_label = e.newLabel();
            const after_label = e.newLabel();
            const fallback_label = e.newLabel();
            const nosparse_label = e.newLabel();
            const sparse_label = e.newLabel();
            const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
            const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
            const tdata_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_data"));
            const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
            const dropped_off: u32 = @intCast(@offsetOf(wasm.Instance, "elem_dropped"));
            const seg_off: u32 = elem_idx * @as(u32, @intCast(@sizeOf(wasm.ElemSeg)));
            const items_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "items"));
            const nitems_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "nitems"));
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x80 });
                e.buf.u32le(sparse_off);
                e.buf.bytes(&.{ 0x4d, 0x85, 0xc0 });
                e.jmpCond(0, nosparse_label);
                e.buf.bytes(&.{ 0x49, 0x83, 0xb8 });
                e.buf.u32le(tbl_idx * 8);
                e.buf.byte(0);
                e.jmpCond(1, sparse_label);
                e.bind(nosparse_label);
                e.loadSlot(0, sp - 3);
                if (!dst64) e.buf.bytes(&.{ 0x89, 0xc0 });
                e.loadSlot(1, sp - 1);
                e.buf.bytes(&.{ 0x89, 0xc9 });
                e.loadSlot(2, sp - 2);
                e.buf.bytes(&.{ 0x89, 0xd2 });
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(@offsetOf(wasm.Instance, "module"));
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(@offsetOf(wasm.Module, "elems"));
                e.buf.bytes(&.{ 0x4d, 0x8d, 0x89 });
                e.buf.u32le(seg_off);
                e.buf.bytes(&.{ 0x45, 0x8b, 0x91 });
                e.buf.u32le(nitems_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x9b });
                e.buf.u32le(dropped_off);
                e.buf.bytes(&.{ 0x41, 0x80, 0xbb });
                e.buf.u32le(elem_idx);
                e.buf.byte(0);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.bytes(&.{ 0x45, 0x31, 0xd2 });
                e.bind(not_dropped);
                e.buf.bytes(&.{ 0x49, 0x89, 0xd3 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xcb });
                e.jmpCond(2, trap_label);
                e.buf.bytes(&.{ 0x4d, 0x39, 0xd3 });
                e.jmpCond(5, trap_label);
                e.buf.bytes(&.{ 0x49, 0x89, 0xc3 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xcb });
                e.jmpCond(2, trap_label);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x80 });
                e.buf.u32le(tlen_off);
                e.buf.bytes(&.{ 0x4d, 0x3b, 0x98 });
                e.buf.u32le(tbl_idx * 8);
                e.jmpCond(5, trap_label);
                e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
                e.jmpCond(0, after_label);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x80 });
                e.buf.u32le(tdata_off);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xb8 });
                e.buf.u32le(tbl_idx * 8);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 0x04 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xc7 });
                e.buf.bytes(&.{ 0x49, 0x8b, 0xb1 });
                e.buf.u32le(items_off);
                e.buf.bytes(&.{ 0x48, 0x8d, 0x34, 0xd6 });
                const loop_label = e.newLabel();
                const store_label = e.newLabel();
                const null_label = e.newLabel();
                const next_label = e.newLabel();
                const func_label = e.newLabel();
                e.bind(loop_label);
                e.buf.bytes(&.{ 0x48, 0x8b, 0x06 });
                e.buf.bytes(&.{ 0x48, 0x83, 0xf8, 0xff });
                e.jmpCond(0, store_label);
                e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
                e.jmpCond(7, func_label);
                e.buf.bytes(&.{ 0x48, 0x89, 0xc2 });
                e.buf.bytes(&.{ 0x48, 0x0f, 0xba, 0xf2, 0x3f });
                e.buf.bytes(&.{ 0x48, 0x81, 0xfa });
                e.buf.u32le(m.nglobals);
                e.jmpCond(3, null_label);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
                e.buf.u32le(@offsetOf(Env, "globals_ptr"));
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04 });
                e.buf.bytes(&.{ 0x49, 0x8b, 0x04, 0x10 });
                e.buf.bytes(&.{ 0x48, 0x89, 0x07 });
                e.buf.bytes(&.{ 0x49, 0x8b, 0x54, 0x10, 0x08 });
                e.buf.bytes(&.{ 0x48, 0x89, 0x57, 0x08 });
                e.jmp(next_label);
                e.bind(null_label);
                e.buf.bytes(&.{ 0x48, 0xc7, 0xc0, 0xff, 0xff, 0xff, 0xff });
                e.jmp(store_label);
                e.bind(func_label);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 0x03, 0x48, 0x83, 0xc8, 0x02 });
                e.bind(store_label);
                e.buf.bytes(&.{ 0x48, 0x89, 0x07 });
                e.buf.bytes(&.{ 0x48, 0xc7, 0x47, 0x08, 0, 0, 0, 0 });
                e.bind(next_label);
                e.buf.bytes(&.{ 0x48, 0x83, 0xc6, 0x08 });
                e.buf.bytes(&.{ 0x48, 0x83, 0xc7, 0x10 });
                e.buf.bytes(&.{ 0x48, 0xff, 0xc9 });
                e.jmpCond(1, loop_label);
            } else {
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xf9400000 | ((sparse_off / 8) << 10) | (9 << 5) | 9);
                e.addFixup(e.buf.len, nosparse_label, 2);
                e.buf.word(0xb4000009);
                if (tbl_idx <= 4095) {
                    e.buf.word(0xf9400000 | (tbl_idx << 10) | (9 << 5) | 10);
                } else {
                    e.constReg(11, tbl_idx * 8);
                    e.buf.word(0x8b0b0129);
                    e.buf.word(0xf940012a);
                }
                e.addFixup(e.buf.len, sparse_label, 2);
                e.buf.word(0xb500000a);
                e.bind(nosparse_label);
                e.loadSlot(14, sp - 3);
                if (!dst64) e.buf.word(0x2a0e03ee);
                e.loadSlot(15, sp - 2);
                e.buf.word(0x2a0f03ef);
                e.loadSlot(2, sp - 1);
                e.buf.word(0x2a0203e2);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 13);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(wasm.Instance, "module")) / 8) << 10) | (13 << 5) | 13);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(wasm.Module, "elems")) / 8) << 10) | (13 << 5) | 13);
                if (seg_off <= 4095) {
                    e.buf.word(0x91000000 | (seg_off << 10) | (13 << 5) | 13);
                } else {
                    e.constReg(11, seg_off);
                    e.buf.word(0x8b0b01ad);
                }
                e.buf.word(0xb9400000 | ((nitems_off / 4) << 10) | (13 << 5) | 11);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 12);
                e.buf.word(0xf9400000 | ((dropped_off / 8) << 10) | (12 << 5) | 12);
                if (elem_idx <= 4095) {
                    e.buf.word(0x39400000 | (elem_idx << 10) | (12 << 5) | 12);
                } else {
                    e.constReg(9, elem_idx);
                    e.buf.word(0x8b09018c);
                    e.buf.word(0x3940018c);
                }
                e.buf.word(0x7100019f);
                const not_dropped = e.newLabel();
                e.jmpCond(0, not_dropped);
                e.buf.word(0xaa1f03eb);
                e.bind(not_dropped);
                e.buf.word(0xab0201e9);
                e.jmpCond(3, trap_label);
                e.buf.word(0xeb0b013f);
                e.jmpCond(5, trap_label);
                e.buf.word(0xab0201c9);
                e.jmpCond(3, trap_label);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 12);
                e.buf.word(0xf9400000 | ((tlen_off / 8) << 10) | (12 << 5) | 12);
                if (tbl_idx <= 4095) {
                    e.buf.word(0xf9400000 | (tbl_idx << 10) | (12 << 5) | 12);
                } else {
                    e.constReg(9, tbl_idx * 8);
                    e.buf.word(0x8b09018c);
                    e.buf.word(0xf940018c);
                }
                e.buf.word(0xeb0c013f);
                e.jmpCond(5, trap_label);
                e.addFixup(e.buf.len, after_label, 2);
                e.buf.word(0xb4000002);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
                e.buf.word(0xf9400000 | ((tdata_off / 8) << 10) | (10 << 5) | 10);
                if (tbl_idx <= 4095) {
                    e.buf.word(0xf9400000 | (tbl_idx << 10) | (10 << 5) | 0);
                } else {
                    e.constReg(9, tbl_idx * 8);
                    e.buf.word(0x8b09014a);
                    e.buf.word(0xf9400140);
                }
                e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (14 << 5) | 14);
                e.buf.word(0x8b0e0000);
                e.buf.word(0xf9400000 | ((items_off / 8) << 10) | (13 << 5) | 1);
                e.buf.word(0xd3400000 | (61 << 16) | (60 << 10) | (15 << 5) | 15);
                e.buf.word(0x8b0f0021);
                e.constReg(14, 0x7fffffffffffffff);
                e.constReg(15, m.nglobals);
                const loop_label = e.newLabel();
                const store_label = e.newLabel();
                const null_label = e.newLabel();
                const next_label = e.newLabel();
                const func_label = e.newLabel();
                e.bind(loop_label);
                e.buf.word(0xf9400029);
                e.buf.word(0xb100053f);
                e.jmpCond(0, store_label);
                e.buf.word(0xf100013f);
                e.jmpCond(7, func_label);
                e.buf.word(0x8a0e012a);
                e.buf.word(0xeb0f015f);
                e.jmpCond(3, null_label);
                e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "globals_ptr")) / 8) << 10) | (20 << 5) | 11);
                e.buf.word(0x8b0a116b);
                e.buf.word(0xf9400169);
                e.buf.word(0xf9000009);
                e.buf.word(0xf9400569);
                e.buf.word(0xf9000409);
                e.jmp(next_label);
                e.bind(null_label);
                e.buf.word(0x92800009);
                e.jmp(store_label);
                e.bind(func_label);
                a64Lsl(e, 9, 9, 3);
                e.constReg(10, 2);
                e.buf.word(0xaa0a0129);
                e.bind(store_label);
                e.buf.word(0xf9000009);
                e.buf.word(0xf900041f);
                e.bind(next_label);
                e.buf.word(0x91002021);
                e.buf.word(0x91004000);
                e.buf.word(0xf1000442);
                e.jmpCond(1, loop_label);
            }
            e.jmp(after_label);
            e.bind(sparse_label);
            if (e.arch == 1) emitTableInitSparseX86(e, m, ins, sp, trap_label, after_label, fallback_label);
            if (e.arch == 2) emitTableInitSparseArm(e, m, ins, sp, trap_label, after_label, fallback_label);
            e.jmp(after_label);
            e.bind(fallback_label);
            e.tableSeq(pc, sp);
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        14, 17 => {
            if (@as(u32, @truncate(ins.a)) < m.ntables) e.fuelCheckSlot(sp - 1, 0, m.tables.?[@truncate(ins.a)].is64);
            if (sub == 17 and e.arch == 1) return emitTableFillX86(e, m, ins, pc, sp);
            if (sub == 17 and e.arch == 2) return emitTableFillArm(e, m, ins, pc, sp);
            if (sub == 14 and e.arch == 2) return emitTableCopyArm(e, m, ins, pc, sp);
            if (sub == 14 and e.arch == 1) return emitTableCopyX86(e, m, ins, pc, sp);
            const dst_idx: u32 = @truncate(ins.a);
            const src_idx: u32 = @truncate(ins.b);
            if (dst_idx >= m.ntables) return false;
            if (sub == 14 and src_idx >= m.ntables) return false;
            const dst64 = m.tables.?[dst_idx].is64;
            const src64 = if (sub == 14) m.tables.?[src_idx].is64 else false;
            const trap_label = e.newLabel();
            const after_label = e.newLabel();
            const fallback_label = e.newLabel();
            const nosparse_label = e.newLabel();
            const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
            const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
            const tdata_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_data"));
            const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
            if (e.arch == 1) {
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x84, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x80 });
                e.buf.u32le(sparse_off);
                e.buf.bytes(&.{ 0x4d, 0x85, 0xc0 });
                e.jmpCond(0, nosparse_label);
                e.buf.bytes(&.{ 0x49, 0x83, 0xb8 });
                e.buf.u32le(dst_idx * 8);
                e.buf.byte(0);
                e.jmpCond(1, fallback_label);
                if (sub == 14) {
                    e.buf.bytes(&.{ 0x49, 0x83, 0xb8 });
                    e.buf.u32le(src_idx * 8);
                    e.buf.byte(0);
                    e.jmpCond(1, fallback_label);
                }
                e.bind(nosparse_label);
                e.loadSlot(0, sp - 3);
                if (!dst64) e.buf.bytes(&.{ 0x89, 0xc0 });
                e.loadSlot(1, sp - 1);
                if (!dst64) e.buf.bytes(&.{ 0x89, 0xc9 });
                if (sub == 14) {
                    e.loadSlot(2, sp - 2);
                    if (!src64) e.buf.bytes(&.{ 0x89, 0xd2 });
                }
                e.buf.bytes(&.{ 0x49, 0x89, 0xc0 });
                e.buf.bytes(&.{ 0x49, 0x01, 0xc8 });
                e.jmpCond(2, trap_label);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(tlen_off);
                e.buf.bytes(&.{ 0x4d, 0x3b, 0x81 });
                e.buf.u32le(dst_idx * 8);
                e.jmpCond(5, trap_label);
                if (sub == 14) {
                    e.buf.bytes(&.{ 0x49, 0x89, 0xd0 });
                    e.buf.bytes(&.{ 0x49, 0x01, 0xc8 });
                    e.jmpCond(2, trap_label);
                    e.buf.bytes(&.{ 0x4d, 0x3b, 0x81 });
                    e.buf.u32le(src_idx * 8);
                    e.jmpCond(5, trap_label);
                }
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x8c, 0x24 });
                e.buf.u32le(inst_off);
                e.buf.bytes(&.{ 0x4d, 0x8b, 0x89 });
                e.buf.u32le(tdata_off);
                e.buf.bytes(&.{ 0x49, 0x8b, 0xb9 });
                e.buf.u32le(dst_idx * 8);
                e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 0x04 });
                e.buf.bytes(&.{ 0x48, 0x01, 0xc7 });
                if (sub == 14) {
                    e.buf.bytes(&.{ 0x49, 0x8b, 0xb1 });
                    e.buf.u32le(src_idx * 8);
                    e.buf.bytes(&.{ 0x48, 0xc1, 0xe2, 0x04 });
                    e.buf.bytes(&.{ 0x48, 0x01, 0xd6 });
                    e.buf.bytes(&.{ 0x48, 0xc1, 0xe1, 0x04 });
                    e.buf.bytes(&.{ 0x48, 0x89, 0xca });
                    e.win64Shuffle4();
                    e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
                    e.buf.u32le(@offsetOf(Env, "memmove_fn"));
                } else {
                    e.buf.bytes(&.{ 0x4c, 0x8b, 0x83 });
                    e.buf.u32le((sp - 2) * 8);
                    e.buf.bytes(&.{ 0x4c, 0x8b, 0x8b });
                    e.buf.u32le((e.hi_base + sp - 2) * 8);
                    e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
                    e.jmpCond(0, after_label);
                    const loop_label = e.newLabel();
                    e.bind(loop_label);
                    e.buf.bytes(&.{ 0x4c, 0x89, 0x07 });
                    e.buf.bytes(&.{ 0x4c, 0x89, 0x4f, 0x08 });
                    e.buf.bytes(&.{ 0x48, 0x83, 0xc7, 0x10 });
                    e.buf.bytes(&.{ 0x48, 0xff, 0xc9 });
                    e.jmpCond(1, loop_label);
                }
            } else {
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 9);
                e.buf.word(0xf9400000 | ((sparse_off / 8) << 10) | (9 << 5) | 9);
                e.addFixup(e.buf.len, nosparse_label, 2);
                e.buf.word(0xb4000009);
                if (dst_idx <= 4095) {
                    e.buf.word(0xf9400000 | (dst_idx << 10) | (9 << 5) | 10);
                } else {
                    e.constReg(11, dst_idx * 8);
                    e.buf.word(0x8b0b0129);
                    e.buf.word(0xf940012a);
                }
                e.addFixup(e.buf.len, fallback_label, 2);
                e.buf.word(0xb500000a);
                if (sub == 14) {
                    if (src_idx <= 4095) {
                        e.buf.word(0xf9400000 | (src_idx << 10) | (9 << 5) | 10);
                    } else {
                        e.constReg(11, src_idx * 8);
                        e.buf.word(0x8b0b0129);
                        e.buf.word(0xf940012a);
                    }
                    e.addFixup(e.buf.len, fallback_label, 2);
                    e.buf.word(0xb500000a);
                }
                e.bind(nosparse_label);
                e.loadSlot(14, sp - 3);
                if (!dst64) e.buf.word(0x2a0e03ee);
                e.loadSlot(2, sp - 1);
                if (!dst64) e.buf.word(0x2a0203e2);
                if (sub == 14) {
                    e.loadSlot(15, sp - 2);
                    if (!src64) e.buf.word(0x2a0f03ef);
                }
                e.buf.word(0xab0201c9);
                e.jmpCond(3, trap_label);
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
                e.buf.word(0xf9400000 | ((tlen_off / 8) << 10) | (10 << 5) | 10);
                if (dst_idx <= 4095) {
                    e.buf.word(0xf9400000 | (dst_idx << 10) | (10 << 5) | 11);
                } else {
                    e.constReg(12, dst_idx * 8);
                    e.buf.word(0x8b0c014c);
                    e.buf.word(0xf940018b);
                }
                e.buf.word(0xeb0b013f);
                e.jmpCond(5, trap_label);
                if (sub == 14) {
                    e.buf.word(0xab0201e9);
                    e.jmpCond(3, trap_label);
                    if (src_idx <= 4095) {
                        e.buf.word(0xf9400000 | (src_idx << 10) | (10 << 5) | 11);
                    } else {
                        e.constReg(12, src_idx * 8);
                        e.buf.word(0x8b0c014c);
                        e.buf.word(0xf940018b);
                    }
                    e.buf.word(0xeb0b013f);
                    e.jmpCond(5, trap_label);
                }
                e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
                e.buf.word(0xf9400000 | ((tdata_off / 8) << 10) | (10 << 5) | 10);
                if (dst_idx <= 4095) {
                    e.buf.word(0xf9400000 | (dst_idx << 10) | (10 << 5) | 0);
                } else {
                    e.constReg(12, dst_idx * 8);
                    e.buf.word(0x8b0c014c);
                    e.buf.word(0xf9400180);
                }
                e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (14 << 5) | 14);
                e.buf.word(0x8b0e0000);
                if (sub == 14) {
                    if (src_idx <= 4095) {
                        e.buf.word(0xf9400000 | (src_idx << 10) | (10 << 5) | 1);
                    } else {
                        e.constReg(12, src_idx * 8);
                        e.buf.word(0x8b0c014c);
                        e.buf.word(0xf9400181);
                    }
                    e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (15 << 5) | 15);
                    e.buf.word(0x8b0f0021);
                    e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (2 << 5) | 2);
                    e.buf.word(0xf9400000 | ((@as(u32, @offsetOf(Env, "memmove_fn")) / 8) << 10) | (20 << 5) | 9);
                    e.buf.word(0xd63f0120);
                } else {
                    e.loadSlot(9, sp - 2);
                    e.loadSlotHi(10, sp - 2);
                    e.addFixup(e.buf.len, after_label, 2);
                    e.buf.word(0xb4000002);
                    const loop_label = e.newLabel();
                    e.bind(loop_label);
                    e.buf.word(0xf9000009);
                    e.buf.word(0xf900040a);
                    e.buf.word(0x91004000);
                    e.buf.word(0xf1000442);
                    e.jmpCond(1, loop_label);
                }
            }
            e.jmp(after_label);
            e.bind(fallback_label);
            e.tableSeq(pc, sp);
            e.jmp(after_label);
            e.bind(trap_label);
            e.trap(wasm.TRAP_OOB);
            e.bind(after_label);
            return true;
        },
        else => return false,
    }
}
const StackEffect = struct { pops: u32 = 0, pushes: u32 = 0 };
fn simdEffect(sub: u32) ?StackEffect {
    if (sub <= 11 or sub == 92 or sub == 93) {
        if (sub == 11) return .{ .pops = 2, .pushes = 0 };
        return .{ .pops = 1, .pushes = 1 };
    }
    if (sub >= 84 and sub <= 91) {
        if (sub >= 88) return .{ .pops = 2, .pushes = 0 };
        return .{ .pops = 2, .pushes = 1 };
    }
    if (sub == 12) return .{ .pops = 0, .pushes = 1 };
    if (sub >= 15 and sub <= 34) {
        if (sub <= 20) return .{ .pops = 1, .pushes = 1 };
        const is_replace = sub == 23 or sub == 26 or sub == 28 or sub == 30 or sub == 32 or sub == 34;
        if (is_replace) return .{ .pops = 2, .pushes = 1 };
        return .{ .pops = 1, .pushes = 1 };
    }
    const ternary = sub == 82 or (sub >= 261 and sub <= 268) or sub == 275;
    const shift_op = sub == 107 or sub == 108 or sub == 109 or sub == 139 or sub == 140 or sub == 141 or sub == 171 or sub == 172 or sub == 173 or sub == 203 or sub == 204 or sub == 205;
    const unary = sub == 77 or sub == 83 or sub == 94 or sub == 95 or sub == 96 or sub == 97 or sub == 98 or sub == 99 or sub == 100 or (sub >= 103 and sub <= 106) or sub == 116 or sub == 117 or sub == 122 or (sub >= 124 and sub <= 129) or sub == 131 or sub == 132 or (sub >= 135 and sub <= 138) or sub == 148 or sub == 160 or sub == 161 or sub == 163 or sub == 164 or (sub >= 167 and sub <= 170) or sub == 192 or sub == 193 or sub == 195 or sub == 196 or (sub >= 199 and sub <= 202) or sub == 224 or sub == 225 or sub == 227 or sub == 236 or sub == 237 or sub == 239 or ((sub >= 248 and sub <= 255) or (sub >= 257 and sub <= 260));
    if (ternary) return .{ .pops = 3, .pushes = 1 };
    if (shift_op) return .{ .pops = 2, .pushes = 1 };
    if (unary) return .{ .pops = 1, .pushes = 1 };
    if (sub <= 275) return .{ .pops = 2, .pushes = 1 };
    return null;
}
fn gcEffect(m: *wasm.Module, ins: wasm.Instr) ?StackEffect {
    const sub: u32 = ins.op & 0xffff;
    const type_idx: u32 = @as(u32, @truncate(ins.a));
    return switch (sub) {
        0 => blk: {
            if (type_idx >= m.ntypes or m.typedefs == null) break :blk null;
            break :blk .{ .pops = m.typedefs.?[type_idx].nfields, .pushes = 1 };
        },
        1 => .{ .pops = 0, .pushes = 1 },
        2, 3, 4 => .{ .pops = 1, .pushes = 1 },
        5 => .{ .pops = 2, .pushes = 0 },
        6 => .{ .pops = 2, .pushes = 1 },
        7 => .{ .pops = 1, .pushes = 1 },
        8 => .{ .pops = @truncate(ins.b), .pushes = 1 },
        9, 10 => .{ .pops = 2, .pushes = 1 },
        11, 12, 13 => .{ .pops = 2, .pushes = 1 },
        14 => .{ .pops = 3, .pushes = 0 },
        15 => .{ .pops = 1, .pushes = 1 },
        16 => .{ .pops = 4, .pushes = 0 },
        17 => .{ .pops = 5, .pushes = 0 },
        18, 19 => .{ .pops = 4, .pushes = 0 },
        20, 21, 22, 23 => .{ .pops = 1, .pushes = 1 },
        26, 27, 28, 29, 30 => .{ .pops = 1, .pushes = 1 },
        else => null,
    };
}
fn miscEffect(ins: wasm.Instr) ?StackEffect {
    const sub: u32 = ins.op & 0xffff;
    return switch (sub) {
        0...7 => .{ .pops = 1, .pushes = 1 },
        8 => .{ .pops = 3, .pushes = 0 },
        9 => .{ .pops = 0, .pushes = 0 },
        10 => .{ .pops = 3, .pushes = 0 },
        11 => .{ .pops = 3, .pushes = 0 },
        12 => .{ .pops = 3, .pushes = 0 },
        13 => .{ .pops = 0, .pushes = 0 },
        14 => .{ .pops = 3, .pushes = 0 },
        15 => .{ .pops = 2, .pushes = 1 },
        16 => .{ .pops = 0, .pushes = 1 },
        17 => .{ .pops = 3, .pushes = 0 },
        else => null,
    };
}
fn atomicEffect(ins: wasm.Instr) ?StackEffect {
    const sub: u32 = ins.op & 0xffff;
    if (sub == 3) return .{ .pops = 0, .pushes = 0 };
    if (sub == 0) return .{ .pops = 2, .pushes = 1 };
    if (sub == 1 or sub == 2) return .{ .pops = 3, .pushes = 1 };
    if (sub >= 0x10 and sub <= 0x16) return .{ .pops = 1, .pushes = 1 };
    if (sub >= 0x17 and sub <= 0x1d) return .{ .pops = 2, .pushes = 0 };
    if (sub >= 0x1e and sub <= 0x47) return .{ .pops = 2, .pushes = 1 };
    if (sub >= 0x48 and sub <= 0x4e) return .{ .pops = 3, .pushes = 1 };
    return null;
}
fn eligible(m: *wasm.Module, func: *wasm.Func) bool {
    const arch = hostArch();
    if (arch == 0 or func.import_idx >= 0) return false;
    if (m.has_elem_exprs) return false;
    if (m.types == null or m.funcs == null) return false;
    if (m.nglobals > 0 and m.globals == null) return false;
    if (m.ntables > 0 and m.tables == null) return false;
    if (m.nmems > 0 and m.mems == null) return false;
    if (m.ntags > 0 and m.tags == null) return false;
    var has_exc = false;
    if (func.type_idx >= m.ntypes) return false;
    const ft = m.types.?[func.type_idx];
    if (ft.nparams > 256 or ft.nresults > 256) return false;
    if (arch == 2 and (func.nlocals > 480 or func.max_stack > 3000)) return false;
    if (func.nlocals > 8192 or func.max_stack > 100000) return false;
    if (func.ncode > 1000000) return false;
    const code = func.code orelse return false;
    var depth: u32 = 0;
    var pc: u32 = 0;
    while (pc < func.ncode) : (pc += 1) {
        const ins = code[pc];
        const op = ins.op;
        switch (op) {
            0x00...0x04, 0x05, 0x06, 0x07, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1f, 0x20, 0x21, 0x22, 0x41, 0x42, 0x43, 0x44, 0x45...0xc4, 0xd0, 0xd1, 0xd2 => {
                if (op == 0x06 or op == 0x1f or op == 0x07 or op == 0x19 or op == 0x18) has_exc = true;
                if (op == 0x02 or op == 0x03 or op == 0x04 or op == 0x06 or op == 0x1f) {
                    if (ins.a > 8192 or ins.b > 8192) return false;
                }
                if (op == 0x1f) {
                    if ((ins.f > 0 and func.pool == null) or ins.e > func.npool or ins.f > (func.npool - @as(u64, @truncate(ins.e))) / 3) return false;
                    var ci: u64 = 0;
                    while (ci < ins.f) : (ci += 1) {
                        const kind = func.pool.?[@as(u32, @truncate(ins.e + ci * 3))];
                        const tag_idx = func.pool.?[@as(u32, @truncate(ins.e + ci * 3 + 1))];
                        const label = func.pool.?[@as(u32, @truncate(ins.e + ci * 3 + 2))];
                        if (kind > 3 or label > depth + 1) return false;
                        if (kind <= 1 and tag_idx >= m.ntags) return false;
                    }
                }
                if (op == 0xd2 and ins.a >= m.nfuncs) return false;
                if (op == 0x07 and ins.a >= m.ntags) return false;
                if ((op == 0x0c or op == 0x0d) and ins.a > depth) return false;
                if (op == 0x18 and ins.a > depth) return false;
                if (op == 0x20 or op == 0x21 or op == 0x22) {
                    if (ins.a >= func.nlocals) return false;
                }
                if (op == 0x0e) {
                    if (ins.b > 1023 or ins.d > depth) return false;
                    if ((ins.b > 0 and func.pool == null) or ins.a > func.npool or ins.b > func.npool - @as(u64, @truncate(ins.a))) return false;
                    var ti: u64 = 0;
                    while (ti < ins.b) : (ti += 1) {
                        if (func.pool.?[@as(u32, @truncate(ins.a + ti))] > depth) return false;
                    }
                }
                if (op == 0x02 or op == 0x03 or op == 0x04 or op == 0x06 or op == 0x1f) {
                    depth += 1;
                    if (depth > 200) return false;
                } else if (op == 0x0b or op == 0x18) {
                    if (depth > 0) depth -= 1;
                }
            },
            0x08 => {
                has_exc = true;
                if (ins.a >= m.ntags or m.tags.?[@as(u32, @truncate(ins.a))].type_idx >= m.ntypes) return false;
                const tt = m.types.?[m.tags.?[@as(u32, @truncate(ins.a))].type_idx];
                if (tt.nparams > 256) return false;
            },
            0x09, 0x0a => {
                has_exc = true;
                if (op == 0x09 and ins.a >= depth) return false;
            },
            0x10, 0x12 => {
                if (ins.a >= m.nfuncs or m.funcs.?[@as(u32, @truncate(ins.a))].type_idx >= m.ntypes) return false;
                const callee = m.types.?[m.funcs.?[@as(u32, @truncate(ins.a))].type_idx];
                if (callee.nparams > 256 or callee.nresults > 256) return false;
            },
            0x11, 0x13 => {
                if (ins.a >= m.ntypes or ins.b >= m.ntables) return false;
                const callee = m.types.?[@as(u32, @truncate(ins.a))];
                if (callee.nparams > 256 or callee.nresults > 256) return false;
            },
            0x14, 0x15 => {
                if (ins.a >= m.ntypes) return false;
                const callee = m.types.?[@as(u32, @truncate(ins.a))];
                if (callee.nparams > 256 or callee.nresults > 256) return false;
            },
            0x23, 0x24 => {
                if (ins.a >= m.nglobals) return false;
            },
            0x25, 0x26 => {
                if (ins.a >= m.ntables) return false;
            },
            0x28...0x3e => {
                if (m.nmems == 0 or ins.e != 0) return false;
            },
            0x3f, 0x40 => {
                if (ins.a != 0 or m.nmems == 0) return false;
            },
            0xfb0018, 0xfb0019 => {
                if (ins.a > depth) return false;
                if (ins.d > 3) return false;
            },
            else => {
                if (op >= 0xfb0000 and op < 0xfc0000) {
                    if (gcEffect(m, ins) == null) return false;
                } else if (op >= 0xfc0000 and op < 0xfd0000) {
                    if (miscEffect(ins) == null) return false;
                } else if (op >= 0xfe0000) {
                    if (atomicEffect(ins) == null or ins.e >= m.nmems) return false;
                } else if (op >= 0xfd0000) {
                    if (simdEffect(op & 0xffff) == null) return false;
                } else return false;
            },
        }
    }
    if (has_exc) {
        if (m.tags) |tags| {
            for (0..m.ntags) |ti| {
                if (tags[ti].type_idx >= m.ntypes) return false;
                if (m.types.?[tags[ti].type_idx].nparams > 256) return false;
            }
        }
    }
    return true;
}
fn isHandlerCtrl(ctrls: [*]Ctrl, idx: i32) bool {
    if (idx < 0) return false;
    const fr = ctrls[@intCast(idx)];
    return (fr.op == 0x06 or fr.op == 0x1f) and !fr.in_catch;
}
fn emitHandlerClauses(e: *Emitter, m: *wasm.Module, func: *wasm.Func, ctrls: [*]Ctrl, catch_labels: [*]u32, catch_pcs: []const u32, idx: i32) void {
    _ = m;
    const fr = ctrls[@intCast(idx)];
    if (!e.chargeDispatch(if (fr.op == 0x06) catch_pcs.len + 1 else @as(usize, fr.ncatch) + 1)) return;
    if (fr.op == 0x1f) {
        var ci: u32 = 0;
        while (ci < fr.ncatch and !e.buf.failed) : (ci += 1) {
            const kind = func.pool.?[fr.pool_off + ci * 3];
            const tag_idx = func.pool.?[fr.pool_off + ci * 3 + 1];
            const label = func.pool.?[fr.pool_off + ci * 3 + 2];
            const target_idx: i32 = idx - @as(i32, @intCast(label));
            if (target_idx < -1) continue;
            const match_label = e.newLabel();
            if (target_idx == -1) {
                e.catchSeq(kind, tag_idx, 0, 0xffffffff, match_label);
                const next_label = e.newLabel();
                e.jmp(next_label);
                e.bind(match_label);
                e.jmp(e.epi);
                e.bind(next_label);
                continue;
            }
            const target = ctrls[@intCast(target_idx)];
            e.catchSeq(kind, tag_idx, target.base, 0xffffffff, match_label);
            const next_label = e.newLabel();
            e.jmp(next_label);
            e.bind(match_label);
            e.jmp(if (target.op == 0x03) target.loop_label else target.end_label);
            e.bind(next_label);
        }
    } else if (fr.op == 0x06) {
        const code = func.code.?;
        for (catch_pcs) |pc| {
            if (e.buf.failed) break;
            const ins = code[pc];
            if ((ins.op == 0x07 or ins.op == 0x19) and catch_labels[pc] != 0xffffffff) {
                if (ins.end_idx != fr.try_pc) continue;
                const kind: u32 = if (ins.op == 0x07) 0 else 2;
                const match_label = e.newLabel();
                e.catchSeq(kind, @as(u32, @truncate(ins.a)), fr.base, @intCast(idx), match_label);
                const next_label = e.newLabel();
                e.jmp(next_label);
                e.bind(match_label);
                e.jmp(catch_labels[pc]);
                e.bind(next_label);
            }
        }
    }
}
fn emitDispatchRange(e: *Emitter, m: *wasm.Module, func: *wasm.Func, ctrls: [*]Ctrl, nctrl: u32, catch_labels: [*]u32, catch_pcs: []const u32, max_exclusive: i32, only_ctrl: i32) void {
    if (!e.chargeDispatch(8)) return;
    var idx: i32 = @min(@as(i32, @intCast(nctrl)), max_exclusive) - 1;
    while (idx >= 0 and !e.buf.failed) : (idx -= 1) {
        if (only_ctrl >= 0 and idx != only_ctrl) continue;
        if (!isHandlerCtrl(ctrls, idx)) continue;
        const fr = ctrls[@intCast(idx)];
        if (fr.op == 0x06 and fr.delegate >= 0) {
            const target: i32 = idx - 1 - fr.delegate;
            if (isHandlerCtrl(ctrls, target)) {
                emitDispatchRange(e, m, func, ctrls, nctrl, catch_labels, catch_pcs, target + 1, target);
                emitDispatchRange(e, m, func, ctrls, nctrl, catch_labels, catch_pcs, target, -1);
            } else {
                emitDispatchRange(e, m, func, ctrls, nctrl, catch_labels, catch_pcs, target, -1);
            }
            return;
        }
        emitHandlerClauses(e, m, func, ctrls, catch_labels, catch_pcs, idx);
    }
    e.jmp(e.epi);
}


fn emitSparseHashRaxX86(e: *Emitter, temp_rdi: bool) void {
    if (temp_rdi) {
        e.buf.bytes(&.{ 0x48, 0xbf });
        e.buf.u64le(0x9e3779b97f4a7c15);
        e.buf.bytes(&.{ 0x48, 0x01, 0xf8 });
    } else {
        e.buf.bytes(&.{ 0x48, 0xb9 });
        e.buf.u64le(0x9e3779b97f4a7c15);
        e.buf.bytes(&.{ 0x48, 0x01, 0xc8 });
    }
    for ([_]u8{ 30, 27, 31 }, [_]u64{ 0xbf58476d1ce4e5b9, 0x94d049bb133111eb, 0 }) |shift, mul| {
        if (temp_rdi) {
            e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xef, shift, 0x48, 0x31, 0xf8 });
            if (mul != 0) {
                e.buf.bytes(&.{ 0x48, 0xbf });
                e.buf.u64le(mul);
                e.buf.bytes(&.{ 0x48, 0x0f, 0xaf, 0xc7 });
            }
        } else {
            e.buf.bytes(&.{ 0x48, 0x89, 0xc1, 0x48, 0xc1, 0xe9, shift, 0x48, 0x31, 0xc8 });
            if (mul != 0) {
                e.buf.bytes(&.{ 0x48, 0xb9 });
                e.buf.u64le(mul);
                e.buf.bytes(&.{ 0x48, 0x0f, 0xaf, 0xc1 });
            }
        }
    }
}
fn emitSparseGrowX86(e: *Emitter, entries_off: u32, cap_off: u32, count_off: u32, setup_label: u32, fallback_label: u32) void {
    const used_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "used"));
    const grow_loop = e.newLabel();
    const dbl_label = e.newLabel();
    const have_label = e.newLabel();
    const rehash_label = e.newLabel();
    const rehash_next = e.newLabel();
    const rehash_done = e.newLabel();
    const probe_label = e.newLabel();
    const copy_label = e.newLabel();
    const skip_free = e.newLabel();
    const grow_done = e.newLabel();
    const grow_fallback = e.newLabel();
    e.buf.bytes(&.{ 0x41, 0x50, 0x41, 0x51, 0x41, 0x52, 0x41, 0x53 });
    e.buf.bytes(&.{ 0x49, 0x89, 0xce });
    e.bind(grow_loop);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x86 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
    e.jmpCond(1, dbl_label);
    e.buf.bytes(&.{ 0xb8, 64, 0, 0, 0 });
    e.jmp(have_label);
    e.bind(dbl_label);
    e.buf.bytes(&.{ 0x48, 0x01, 0xc0 });
    e.bind(have_label);
    e.buf.bytes(&.{ 0x48, 0x3d });
    e.buf.u32le(@intCast(wasm.TABLE_SPARSE_ENTRY_MAX * 2));
    e.jmpCond(5, grow_fallback);
    if (e.win64) {
        e.buf.bytes(&.{ 0x48, 0x83, 0xec, 64, 0x48, 0x89, 0x44, 0x24, 48, 0x48, 0x89, 0xc7, 0xbe, 32, 0, 0, 0 });
    } else {
        e.buf.bytes(&.{ 0x48, 0x83, 0xec, 16, 0x48, 0x89, 0x04, 0x24, 0x48, 0x89, 0xc7, 0xbe, 32, 0, 0, 0 });
    }
    e.win64Shuffle4();
    e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
    e.buf.u32le(@offsetOf(Env, "calloc_fn"));
    if (e.win64) {
        e.buf.bytes(&.{ 0x48, 0x8b, 0x74, 0x24, 48, 0x48, 0x83, 0xc4, 64, 0x48, 0x85, 0xc0 });
    } else {
        e.buf.bytes(&.{ 0x48, 0x8b, 0x34, 0x24, 0x48, 0x83, 0xc4, 16, 0x48, 0x85, 0xc0 });
    }
    e.jmpCond(0, grow_fallback);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x4d, 0x8b, 0x96 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x4d, 0x8b, 0x8e });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x45, 0x31, 0xc0 });
    e.bind(rehash_label);
    e.buf.bytes(&.{ 0x4d, 0x39, 0xc8 });
    e.jmpCond(3, rehash_done);
    e.buf.bytes(&.{ 0x4d, 0x89, 0xc3, 0x49, 0xc1, 0xe3, 5, 0x4d, 0x01, 0xd3, 0x41, 0x80, 0x7b, used_off, 0 });
    e.jmpCond(0, rehash_next);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x03 });
    emitSparseHashRaxX86(e, false);
    e.buf.bytes(&.{ 0x48, 0x8d, 0x4e, 0xff, 0x48, 0x21, 0xc8 });
    e.bind(probe_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc1, 0x48, 0xc1, 0xe1, 5, 0x48, 0x01, 0xf9, 0x80, 0x79, used_off, 0 });
    e.jmpCond(0, copy_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0xc0, 0x48, 0x8d, 0x56, 0xff, 0x48, 0x21, 0xd0 });
    e.jmp(probe_label);
    e.bind(copy_label);
    e.buf.bytes(&.{ 0x41, 0x0f, 0x10, 0x03, 0x0f, 0x11, 0x01, 0x41, 0x0f, 0x10, 0x43, 16, 0x0f, 0x11, 0x41, 16 });
    e.bind(rehash_next);
    e.buf.bytes(&.{ 0x49, 0xff, 0xc0 });
    e.jmp(rehash_label);
    e.bind(rehash_done);
    e.buf.bytes(&.{ 0x49, 0x89, 0xbe });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x49, 0x89, 0xb6 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd7, 0x48, 0x85, 0xff });
    e.jmpCond(0, skip_free);
    if (e.win64) e.buf.bytes(&.{ 0x48, 0x83, 0xec, 32 });
    e.win64Shuffle4();
    e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
    e.buf.u32le(@offsetOf(Env, "free_fn"));
    if (e.win64) e.buf.bytes(&.{ 0x48, 0x83, 0xc4, 32 });
    e.bind(skip_free);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x86 });
    e.buf.u32le(count_off);
    e.buf.bytes(&.{ 0x48, 0x03, 0x44, 0x24, 16, 0x48, 0x6b, 0xc0, 10, 0x49, 0x8b, 0x8e });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0x6b, 0xc9, 7, 0x48, 0x39, 0xc8 });
    e.jmpCond(4, grow_done);
    e.jmp(grow_loop);
    e.bind(grow_done);
    e.buf.bytes(&.{ 0x41, 0x5b, 0x41, 0x5a, 0x41, 0x59, 0x41, 0x58, 0x4c, 0x89, 0xf1 });
    e.jmp(setup_label);
    e.bind(grow_fallback);
    e.buf.bytes(&.{ 0x41, 0x5b, 0x41, 0x5a, 0x41, 0x59, 0x41, 0x58 });
    e.jmp(fallback_label);
}
fn emitSparseDeleteX86(e: *Emitter, count_off: u32, tail_label: u32) void {
    const used_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "used"));
    const probe_label = e.newLabel();
    const found_label = e.newLabel();
    const outer_label = e.newLabel();
    const inner_label = e.newLabel();
    const hole_lt_label = e.newLabel();
    const movable_label = e.newLabel();
    const done_label = e.newLabel();
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0 });
    emitSparseHashRaxX86(e, true);
    e.buf.bytes(&.{ 0x48, 0x21, 0xf0 });
    e.bind(probe_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7, 0x80, 0x7f, used_off, 0 });
    e.jmpCond(0, tail_label);
    e.buf.bytes(&.{ 0x4c, 0x39, 0x07 });
    e.jmpCond(0, found_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0xc0, 0x48, 0x21, 0xf0 });
    e.jmp(probe_label);
    e.bind(found_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0x89 });
    e.buf.u32le(count_off);
    e.buf.bytes(&.{ 0x41, 0x51 });
    e.bind(outer_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7, 0xc6, 0x47, used_off, 0, 0x49, 0x89, 0xc1 });
    e.bind(inner_label);
    e.buf.bytes(&.{ 0x49, 0xff, 0xc1, 0x49, 0x21, 0xf1, 0x4c, 0x89, 0xcf, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7, 0x80, 0x7f, used_off, 0 });
    e.jmpCond(0, done_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x3f, 0x50, 0x41, 0x51, 0x48, 0x89, 0xf8 });
    emitSparseHashRaxX86(e, true);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x41, 0x59, 0x58, 0x48, 0x21, 0xf7, 0x4c, 0x39, 0xc8 });
    e.jmpCond(2, hole_lt_label);
    e.buf.bytes(&.{ 0x48, 0x39, 0xc7 });
    e.jmpCond(5, inner_label);
    e.buf.bytes(&.{ 0x4c, 0x39, 0xcf });
    e.jmpCond(4, inner_label);
    e.jmp(movable_label);
    e.bind(hole_lt_label);
    e.buf.bytes(&.{ 0x48, 0x39, 0xc7 });
    e.jmpCond(4, movable_label);
    e.buf.bytes(&.{ 0x4c, 0x39, 0xcf });
    e.jmpCond(5, movable_label);
    e.jmp(inner_label);
    e.bind(movable_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xcf, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7, 0x48, 0xc1, 0xe0, 5, 0x48, 0x01, 0xd0, 0x0f, 0x10, 0x07, 0x0f, 0x11, 0x00, 0x0f, 0x10, 0x47, 16, 0x0f, 0x11, 0x40, 16, 0x4c, 0x89, 0xc8 });
    e.jmp(outer_label);
    e.bind(done_label);
    e.buf.bytes(&.{ 0x41, 0x59 });
    e.jmp(tail_label);
}

fn emitTableInitSparseX86(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, sp: u32, trap_label: u32, after_label: u32, fallback_label: u32) void {
    const elem_idx: u32 = @truncate(ins.a);
    const tbl_idx: u32 = @truncate(ins.b);
    const dst64 = m.tables.?[tbl_idx].is64;
    const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
    const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
    const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
    const dropped_off: u32 = @intCast(@offsetOf(wasm.Instance, "elem_dropped"));
    const module_off: u32 = @intCast(@offsetOf(wasm.Instance, "module"));
    const elems_off: u32 = @intCast(@offsetOf(wasm.Module, "elems"));
    const seg_off: u32 = elem_idx * @as(u32, @intCast(@sizeOf(wasm.ElemSeg)));
    const items_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "items"));
    const nitems_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "nitems"));
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const fill_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "fill"));
    const val_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "val"));
    const used_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "used"));
    const setup_label = e.newLabel();
    const grow_label = e.newLabel();
    const loop_label = e.newLabel();
    const probe_label = e.newLabel();
    const insert_label = e.newLabel();
    const update_label = e.newLabel();
    const delete_label = e.newLabel();
    const tail_label = e.newLabel();
    const null_label = e.newLabel();
    const func_label = e.newLabel();
    const have_label = e.newLabel();
    const not_dropped = e.newLabel();
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x83 });
    e.buf.u32le((sp - 3) * 8);
    if (!dst64) e.buf.bytes(&.{ 0x45, 0x89, 0xc0 });
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x8b });
    e.buf.u32le((sp - 1) * 8);
    e.buf.bytes(&.{ 0x45, 0x89, 0xc9, 0x4c, 0x8b, 0x93 });
    e.buf.u32le((sp - 2) * 8);
    e.buf.bytes(&.{ 0x45, 0x89, 0xd2, 0x49, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(module_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(elems_off);
    e.buf.bytes(&.{ 0x48, 0x8d, 0x80 });
    e.buf.u32le(seg_off);
    e.buf.bytes(&.{ 0x44, 0x8b, 0x98 });
    e.buf.u32le(nitems_off);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
    e.buf.u32le(dropped_off);
    e.buf.bytes(&.{ 0x80, 0xb9 });
    e.buf.u32le(elem_idx);
    e.buf.byte(0);
    e.jmpCond(0, not_dropped);
    e.buf.bytes(&.{ 0x45, 0x31, 0xdb });
    e.bind(not_dropped);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd0, 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, trap_label);
    e.buf.bytes(&.{ 0x4c, 0x39, 0xd8 });
    e.jmpCond(5, trap_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0, 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, trap_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
    e.buf.u32le(tlen_off);
    e.buf.bytes(&.{ 0x48, 0x3b, 0x81 });
    e.buf.u32le(tbl_idx * 8);
    e.jmpCond(5, trap_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(module_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(elems_off);
    e.buf.bytes(&.{ 0x48, 0x8d, 0x80 });
    e.buf.u32le(seg_off);
    e.buf.bytes(&.{ 0x4c, 0x8b, 0xb0 });
    e.buf.u32le(items_off);
    e.buf.bytes(&.{ 0x4f, 0x8d, 0x34, 0xd6, 0x49, 0x8b, 0x8c, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
    e.buf.u32le(sparse_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
    e.buf.u32le(tbl_idx * 8);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, after_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
    e.buf.u32le(count_off);
    e.buf.bytes(&.{ 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, fallback_label);
    e.buf.bytes(&.{ 0x48, 0x3d });
    e.buf.u32le(@intCast(wasm.TABLE_SPARSE_ENTRY_MAX));
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x48, 0x6b, 0xc0, 10, 0x48, 0x8b, 0x91 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0x6b, 0xd2, 7, 0x48, 0x39, 0xd0 });
    e.jmpCond(5, grow_label);
    e.bind(setup_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb1 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0xff, 0xce });
    e.bind(loop_label);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, after_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x06, 0x48, 0x83, 0xf8, 0xff });
    e.jmpCond(0, null_label);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
    e.jmpCond(7, func_label);
    e.buf.bytes(&.{ 0x49, 0x89, 0xc2, 0x48, 0xb8 });
    e.buf.u64le(0x7fffffffffffffff);
    e.buf.bytes(&.{ 0x49, 0x21, 0xc2, 0x49, 0x81, 0xfa });
    e.buf.u32le(m.nglobals);
    e.jmpCond(3, null_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
    e.buf.u32le(@offsetOf(Env, "globals_ptr"));
    e.buf.bytes(&.{ 0x49, 0xc1, 0xe2, 4, 0x4c, 0x01, 0xd0, 0x4c, 0x8b, 0x58, 8, 0x4c, 0x8b, 0x10 });
    e.jmp(have_label);
    e.bind(func_label);
    e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 0x03, 0x48, 0x83, 0xc8, 0x02 });
    e.buf.bytes(&.{ 0x49, 0x89, 0xc2, 0x45, 0x31, 0xdb });
    e.jmp(have_label);
    e.bind(null_label);
    e.buf.bytes(&.{ 0x49, 0xc7, 0xc2, 0xff, 0xff, 0xff, 0xff, 0x45, 0x31, 0xdb });
    e.bind(have_label);
    e.buf.bytes(&.{ 0x4c, 0x3b, 0x91 });
    e.buf.u32le(fill_off);
    const insert_check = e.newLabel();
    e.jmpCond(1, insert_check);
    e.buf.bytes(&.{ 0x4c, 0x3b, 0x99 });
    e.buf.u32le(fill_off + 8);
    e.jmpCond(0, delete_label);
    e.bind(insert_check);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0 });
    emitSparseHashRaxX86(e, true);
    e.buf.bytes(&.{ 0x48, 0x21, 0xf0 });
    e.bind(probe_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7, 0x80, 0x7f, used_off, 0 });
    e.jmpCond(0, insert_label);
    e.buf.bytes(&.{ 0x4c, 0x39, 0x07 });
    e.jmpCond(0, update_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0xc0, 0x48, 0x21, 0xf0 });
    e.jmp(probe_label);
    e.bind(insert_label);
    e.buf.bytes(&.{ 0xc6, 0x47, used_off, 1, 0x4c, 0x89, 0x07, 0x48, 0xff, 0x81 });
    e.buf.u32le(count_off);
    e.bind(update_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0x57, val_off, 0x4c, 0x89, 0x5f, val_off + 8 });
    e.jmp(tail_label);
    e.bind(delete_label);
    emitSparseDeleteX86(e, count_off, tail_label);
    e.bind(tail_label);
    e.buf.bytes(&.{ 0x49, 0x83, 0xc6, 8, 0x49, 0xff, 0xc0, 0x49, 0xff, 0xc9 });
    e.jmp(loop_label);
    e.bind(grow_label);
    const grow_done_label = e.newLabel();
    const grow_fb_label = e.newLabel();
    e.buf.bytes(&.{ 0x41, 0x56, 0x50 });
    emitSparseGrowX86(e, entries_off, cap_off, count_off, grow_done_label, grow_fb_label);
    e.bind(grow_done_label);
    e.buf.bytes(&.{ 0x58, 0x41, 0x5e });
    e.jmp(setup_label);
    e.bind(grow_fb_label);
    e.buf.bytes(&.{ 0x58, 0x41, 0x5e });
    e.jmp(fallback_label);
}

fn a64Ldr(e: *Emitter, d: u32, n: u32, off: u32) void {
    e.buf.word(0xf9400000 | ((off / 8) << 10) | (n << 5) | d);
}
fn a64Str(e: *Emitter, s: u32, n: u32, off: u32) void {
    e.buf.word(0xf9000000 | ((off / 8) << 10) | (n << 5) | s);
}
fn a64LdrW(e: *Emitter, d: u32, n: u32, off: u32) void {
    e.buf.word(0xb9400000 | ((off / 4) << 10) | (n << 5) | d);
}
fn a64StrW(e: *Emitter, s: u32, n: u32, off: u32) void {
    e.buf.word(0xb9000000 | ((off / 4) << 10) | (n << 5) | s);
}
fn a64Ldrb(e: *Emitter, d: u32, n: u32, off: u32) void {
    e.buf.word(0x39400000 | (off << 10) | (n << 5) | d);
}
fn a64Strb(e: *Emitter, s: u32, n: u32, off: u32) void {
    e.buf.word(0x39000000 | (off << 10) | (n << 5) | s);
}
fn a64Mov(e: *Emitter, d: u32, n: u32) void {
    e.buf.word(0xaa0003e0 | (n << 16) | d);
}
fn a64MovW(e: *Emitter, d: u32, n: u32) void {
    e.buf.word(0x2a0003e0 | (n << 16) | d);
}
fn a64Add(e: *Emitter, d: u32, n: u32, m: u32) void {
    e.buf.word(0x8b000000 | (m << 16) | (n << 5) | d);
}
fn a64Adds(e: *Emitter, d: u32, n: u32, m: u32) void {
    e.buf.word(0xab000000 | (m << 16) | (n << 5) | d);
}
fn a64Sub(e: *Emitter, d: u32, n: u32, m: u32) void {
    e.buf.word(0xcb000000 | (m << 16) | (n << 5) | d);
}
fn a64Subs(e: *Emitter, d: u32, n: u32, m: u32) void {
    e.buf.word(0xeb000000 | (m << 16) | (n << 5) | d);
}
fn a64AddImm(e: *Emitter, d: u32, n: u32, imm: u32) void {
    e.buf.word(0x91000000 | (imm << 10) | (n << 5) | d);
}
fn a64SubImm(e: *Emitter, d: u32, n: u32, imm: u32) void {
    e.buf.word(0xd1000000 | (imm << 10) | (n << 5) | d);
}
fn a64CmpImm(e: *Emitter, n: u32, imm: u32) void {
    e.buf.word(0xf1000000 | (imm << 10) | (n << 5) | 31);
}
fn a64And(e: *Emitter, d: u32, n: u32, m: u32) void {
    e.buf.word(0x8a000000 | (m << 16) | (n << 5) | d);
}
fn a64Eor(e: *Emitter, d: u32, n: u32, m: u32) void {
    e.buf.word(0xca000000 | (m << 16) | (n << 5) | d);
}
fn a64Mul(e: *Emitter, d: u32, n: u32, m: u32) void {
    e.buf.word(0x9b007c00 | (m << 16) | (n << 5) | d);
}
fn a64Lsl(e: *Emitter, d: u32, n: u32, shift: u32) void {
    e.buf.word(0xd3400000 | ((64 - shift) << 16) | ((63 - shift) << 10) | (n << 5) | d);
}
fn a64Lsr(e: *Emitter, d: u32, n: u32, shift: u32) void {
    e.buf.word(0xd3400000 | (shift << 16) | (63 << 10) | (n << 5) | d);
}
fn a64Cbz(e: *Emitter, r: u32, label: u32) void {
    e.addFixup(e.buf.len, label, 2);
    e.buf.word(0xb4000000 | r);
}
fn a64Cbnz(e: *Emitter, r: u32, label: u32) void {
    e.addFixup(e.buf.len, label, 2);
    e.buf.word(0xb5000000 | r);
}
fn a64Blr(e: *Emitter, r: u32) void {
    e.buf.word(0xd63f0000 | (r << 5));
}
fn a64StpPre(e: *Emitter, a: u32, b: u32) void {
    e.buf.word(0xa9bf0000 | (b << 10) | (31 << 5) | a);
}
fn a64LdpPost(e: *Emitter, a: u32, b: u32) void {
    e.buf.word(0xa8c10000 | (b << 10) | (31 << 5) | a);
}
fn a64Hash(e: *Emitter, src: u32, dst: u32) void {
    e.constReg(8, 0x9e3779b97f4a7c15);
    a64Add(e, dst, src, 8);
    for ([_]u32{ 30, 27, 31 }, [_]u64{ 0xbf58476d1ce4e5b9, 0x94d049bb133111eb, 0 }) |shift, mul| {
        a64Lsr(e, 8, dst, shift);
        a64Eor(e, dst, dst, 8);
        if (mul != 0) {
            e.constReg(8, mul);
            a64Mul(e, dst, dst, 8);
        }
    }
}
fn a64LoadInstField(e: *Emitter, d: u32, off: u32) void {
    a64Ldr(e, d, 20, @intCast(@offsetOf(Env, "inst")));
    a64Ldr(e, d, d, off);
}
fn a64LoadTablePtr(e: *Emitter, d: u32, field_off: u32, tbl: u32) void {
    a64LoadInstField(e, d, field_off);
    if (tbl <= 4095) {
        e.buf.word(0xf9400000 | (tbl << 10) | (d << 5) | d);
    } else {
        e.constReg(8, tbl * 8);
        a64Add(e, d, d, 8);
        a64Ldr(e, d, d, 0);
    }
}
fn emitSparseGrowArm(e: *Emitter, setup_label: u32, fallback_label: u32) void {
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const used_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "used"));
    const val_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "val"));
    const grow_loop = e.newLabel();
    const dbl_label = e.newLabel();
    const have_label = e.newLabel();
    const rehash_label = e.newLabel();
    const rehash_next = e.newLabel();
    const rehash_done = e.newLabel();
    const probe_label = e.newLabel();
    const copy_label = e.newLabel();
    const skip_free = e.newLabel();
    const grow_done = e.newLabel();
    const grow_fb = e.newLabel();
    a64StpPre(e, 30, 9);
    a64StpPre(e, 12, 13);
    a64StpPre(e, 14, 15);
    a64StpPre(e, 10, 11);
    a64Mov(e, 22, 10);
    e.bind(grow_loop);
    a64Ldr(e, 0, 22, cap_off);
    a64Cbnz(e, 0, dbl_label);
    e.constReg(0, 64);
    e.jmp(have_label);
    e.bind(dbl_label);
    a64Add(e, 0, 0, 0);
    e.bind(have_label);
    e.constReg(8, wasm.TABLE_SPARSE_ENTRY_MAX * 2);
    a64Subs(e, 31, 0, 8);
    e.jmpCond(5, grow_fb);
    a64SubImm(e, 31, 31, 16);
    a64Str(e, 0, 31, 0);
    e.constReg(1, 32);
    a64Ldr(e, 8, 20, @intCast(@offsetOf(Env, "calloc_fn")));
    a64Blr(e, 8);
    a64Ldr(e, 11, 31, 0);
    a64AddImm(e, 31, 31, 16);
    a64Cbz(e, 0, grow_fb);
    a64Mov(e, 7, 0);
    a64Ldr(e, 6, 22, entries_off);
    a64Ldr(e, 5, 22, cap_off);
    e.constReg(4, 0);
    e.bind(rehash_label);
    a64Subs(e, 31, 4, 5);
    e.jmpCond(3, rehash_done);
    a64Lsl(e, 3, 4, 5);
    a64Add(e, 3, 6, 3);
    a64Ldrb(e, 2, 3, used_off);
    a64Cbz(e, 2, rehash_next);
    a64Ldr(e, 0, 3, 0);
    a64Hash(e, 0, 0);
    a64SubImm(e, 1, 11, 1);
    a64And(e, 0, 0, 1);
    e.bind(probe_label);
    a64Lsl(e, 2, 0, 5);
    a64Add(e, 2, 7, 2);
    a64Ldrb(e, 8, 2, used_off);
    a64Cbz(e, 8, copy_label);
    a64AddImm(e, 0, 0, 1);
    a64And(e, 0, 0, 1);
    e.jmp(probe_label);
    e.bind(copy_label);
    a64Ldr(e, 8, 3, 0);
    a64Str(e, 8, 2, 0);
    a64Ldr(e, 8, 3, val_off);
    a64Str(e, 8, 2, val_off);
    a64Ldr(e, 8, 3, val_off + 8);
    a64Str(e, 8, 2, val_off + 8);
    e.constReg(8, 1);
    a64Strb(e, 8, 2, used_off);
    e.bind(rehash_next);
    a64AddImm(e, 4, 4, 1);
    e.jmp(rehash_label);
    e.bind(rehash_done);
    a64Str(e, 7, 22, entries_off);
    a64Str(e, 11, 22, cap_off);
    a64Mov(e, 0, 6);
    a64Cbz(e, 0, skip_free);
    a64Ldr(e, 8, 20, @intCast(@offsetOf(Env, "free_fn")));
    a64Blr(e, 8);
    e.bind(skip_free);
    a64Ldr(e, 0, 22, count_off);
    a64Ldr(e, 9, 31, 56);
    a64Add(e, 0, 0, 9);
    e.constReg(8, 10);
    a64Mul(e, 0, 0, 8);
    a64Ldr(e, 1, 22, cap_off);
    e.constReg(8, 7);
    a64Mul(e, 1, 1, 8);
    a64Subs(e, 31, 0, 1);
    e.jmpCond(4, grow_done);
    e.jmp(grow_loop);
    e.bind(grow_done);
    a64LdpPost(e, 10, 11);
    a64LdpPost(e, 14, 15);
    a64LdpPost(e, 12, 13);
    a64LdpPost(e, 30, 9);
    e.jmp(setup_label);
    e.bind(grow_fb);
    a64LdpPost(e, 10, 11);
    a64LdpPost(e, 14, 15);
    a64LdpPost(e, 12, 13);
    a64LdpPost(e, 30, 9);
    e.jmp(fallback_label);
}
fn emitSparseDeleteArm(e: *Emitter, tail_label: u32) void {
    emitSparseDeleteArmSt(e, 10, tail_label);
}
fn emitSparseDeleteArmSt(e: *Emitter, st_reg: u32, tail_label: u32) void {
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const used_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "used"));
    const val_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "val"));
    const probe_label = e.newLabel();
    const found_label = e.newLabel();
    const outer_label = e.newLabel();
    const inner_label = e.newLabel();
    const hole_lt_label = e.newLabel();
    const movable_label = e.newLabel();
    const done_label = e.newLabel();
    a64Ldr(e, 5, st_reg, entries_off);
    a64Ldr(e, 9, st_reg, cap_off);
    a64SubImm(e, 9, 9, 1);
    a64Hash(e, 12, 0);
    a64And(e, 0, 0, 9);
    e.bind(probe_label);
    a64Lsl(e, 2, 0, 5);
    a64Add(e, 2, 5, 2);
    a64Ldrb(e, 8, 2, used_off);
    a64Cbz(e, 8, tail_label);
    a64Ldr(e, 8, 2, 0);
    a64Subs(e, 31, 8, 12);
    e.jmpCond(0, found_label);
    a64AddImm(e, 0, 0, 1);
    a64And(e, 0, 0, 9);
    e.jmp(probe_label);
    e.bind(found_label);
    a64Ldr(e, 8, st_reg, count_off);
    a64SubImm(e, 8, 8, 1);
    a64Str(e, 8, st_reg, count_off);
    e.bind(outer_label);
    a64Lsl(e, 2, 0, 5);
    a64Add(e, 2, 5, 2);
    e.constReg(8, 0);
    a64Strb(e, 8, 2, used_off);
    a64Mov(e, 1, 0);
    e.bind(inner_label);
    a64AddImm(e, 1, 1, 1);
    a64And(e, 1, 1, 9);
    a64Lsl(e, 2, 1, 5);
    a64Add(e, 2, 5, 2);
    a64Ldrb(e, 8, 2, used_off);
    a64Cbz(e, 8, done_label);
    a64Ldr(e, 3, 2, 0);
    a64Hash(e, 3, 4);
    a64And(e, 4, 4, 9);
    a64Subs(e, 31, 0, 1);
    e.jmpCond(2, hole_lt_label);
    a64Subs(e, 31, 4, 0);
    e.jmpCond(5, inner_label);
    a64Subs(e, 31, 4, 1);
    e.jmpCond(4, inner_label);
    e.jmp(movable_label);
    e.bind(hole_lt_label);
    a64Subs(e, 31, 4, 0);
    e.jmpCond(4, movable_label);
    a64Subs(e, 31, 4, 1);
    e.jmpCond(5, movable_label);
    e.jmp(inner_label);
    e.bind(movable_label);
    a64Lsl(e, 2, 1, 5);
    a64Add(e, 2, 5, 2);
    a64Lsl(e, 3, 0, 5);
    a64Add(e, 3, 5, 3);
    a64Ldr(e, 8, 2, 0);
    a64Str(e, 8, 3, 0);
    a64Ldr(e, 8, 2, val_off);
    a64Str(e, 8, 3, val_off);
    a64Ldr(e, 8, 2, val_off + 8);
    a64Str(e, 8, 3, val_off + 8);
    e.constReg(8, 1);
    a64Strb(e, 8, 3, used_off);
    a64Mov(e, 0, 1);
    e.jmp(outer_label);
    e.bind(done_label);
    e.jmp(tail_label);
}
fn emitTableFillArm(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, pc: u32, sp: u32) bool {
    const tbl: u32 = @truncate(ins.a);
    if (tbl >= m.ntables or tbl > 0x0fffffff) return false;
    if (@sizeOf(wasm.SparseEntry) != 32) return false;
    const is64 = m.tables.?[tbl].is64;
    const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
    const tdata_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_data"));
    const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const fill_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "fill"));
    const val_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "val"));
    const used_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "used"));
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    const dense_label = e.newLabel();
    const fallback_label = e.newLabel();
    const delete_setup_label = e.newLabel();
    const setup_label = e.newLabel();
    const grow_label = e.newLabel();
    e.loadSlot(12, sp - 3);
    if (!is64) a64MovW(e, 12, 12);
    e.loadSlot(13, sp - 1);
    if (!is64) a64MovW(e, 13, 13);
    e.loadSlot(14, sp - 2);
    e.loadSlotHi(15, sp - 2);
    a64Adds(e, 8, 12, 13);
    e.jmpCond(3, trap_label);
    a64LoadTablePtr(e, 9, tlen_off, tbl);
    a64Subs(e, 31, 8, 9);
    e.jmpCond(5, trap_label);
    a64LoadInstField(e, 10, sparse_off);
    a64Cbz(e, 10, dense_label);
    a64LoadTablePtr(e, 10, sparse_off, tbl);
    a64Cbz(e, 10, dense_label);
    a64Ldr(e, 8, 10, fill_off);
    a64Subs(e, 31, 14, 8);
    const notfill_label = e.newLabel();
    e.jmpCond(1, notfill_label);
    a64Ldr(e, 8, 10, fill_off + 8);
    a64Subs(e, 31, 15, 8);
    e.jmpCond(0, delete_setup_label);
    e.bind(notfill_label);
    a64Ldr(e, 0, 10, count_off);
    a64Adds(e, 0, 0, 13);
    e.jmpCond(3, fallback_label);
    e.constReg(8, wasm.TABLE_SPARSE_ENTRY_MAX);
    a64Subs(e, 31, 0, 8);
    e.jmpCond(5, fallback_label);
    e.constReg(8, 10);
    a64Mul(e, 0, 0, 8);
    a64Ldr(e, 1, 10, cap_off);
    e.constReg(8, 7);
    a64Mul(e, 1, 1, 8);
    a64Subs(e, 31, 0, 1);
    e.jmpCond(5, grow_label);
    e.bind(setup_label);
    a64Ldr(e, 6, 10, entries_off);
    a64Ldr(e, 7, 10, cap_off);
    a64SubImm(e, 7, 7, 1);
    const loop_label = e.newLabel();
    const probe_label = e.newLabel();
    const insert_label = e.newLabel();
    const update_label = e.newLabel();
    e.bind(loop_label);
    a64Cbz(e, 13, after_label);
    a64Hash(e, 12, 0);
    a64And(e, 0, 0, 7);
    e.bind(probe_label);
    a64Lsl(e, 2, 0, 5);
    a64Add(e, 2, 6, 2);
    a64Ldrb(e, 8, 2, used_off);
    a64Cbz(e, 8, insert_label);
    a64Ldr(e, 8, 2, 0);
    a64Subs(e, 31, 8, 12);
    e.jmpCond(0, update_label);
    a64AddImm(e, 0, 0, 1);
    a64And(e, 0, 0, 7);
    e.jmp(probe_label);
    e.bind(insert_label);
    e.constReg(8, 1);
    a64Strb(e, 8, 2, used_off);
    a64Str(e, 12, 2, 0);
    a64Ldr(e, 8, 10, count_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 10, count_off);
    e.bind(update_label);
    a64Str(e, 14, 2, val_off);
    a64Str(e, 15, 2, val_off + 8);
    a64AddImm(e, 12, 12, 1);
    a64SubImm(e, 13, 13, 1);
    e.jmp(loop_label);
    e.bind(grow_label);
    a64Mov(e, 9, 13);
    emitSparseGrowArm(e, setup_label, fallback_label);
    e.bind(delete_setup_label);
    a64Ldr(e, 8, 10, cap_off);
    a64Cbz(e, 8, after_label);
    const del_per_key_label = e.newLabel();
    const del_rebuild_label = e.newLabel();
    a64CmpImm(e, 13, 16);
    e.jmpCond(2, del_per_key_label);
    a64Ldr(e, 8, 10, cap_off);
    a64Lsr(e, 8, 8, 2);
    a64Subs(e, 31, 13, 8);
    e.jmpCond(2, del_per_key_label);
    a64Ldr(e, 8, 10, count_off);
    a64Lsl(e, 8, 8, 3);
    a64Ldr(e, 9, 10, cap_off);
    a64Subs(e, 31, 8, 9);
    e.jmpCond(2, del_per_key_label);
    e.jmp(del_rebuild_label);
    e.bind(del_per_key_label);
    const del_loop_label = e.newLabel();
    const dnext_label = e.newLabel();
    e.bind(del_loop_label);
    a64Cbz(e, 13, after_label);
    emitSparseDeleteArm(e, dnext_label);
    e.bind(dnext_label);
    a64AddImm(e, 12, 12, 1);
    a64SubImm(e, 13, 13, 1);
    e.jmp(del_loop_label);
    e.bind(del_rebuild_label);
    a64StpPre(e, 30, 9);
    a64StpPre(e, 12, 13);
    a64StpPre(e, 14, 15);
    a64StpPre(e, 10, 11);
    a64Ldr(e, 0, 10, cap_off);
    e.constReg(1, 32);
    a64Ldr(e, 8, 20, @intCast(@offsetOf(Env, "calloc_fn")));
    a64Blr(e, 8);
    const rb_fb_label = e.newLabel();
    a64Cbz(e, 0, rb_fb_label);
    a64Mov(e, 7, 0);
    a64Ldr(e, 10, 31, 0);
    a64Ldr(e, 6, 10, entries_off);
    a64Ldr(e, 5, 10, cap_off);
    e.constReg(4, 0);
    e.constReg(3, 0);
    const rb_loop_label = e.newLabel();
    const rb_next_label = e.newLabel();
    const rb_probe_label = e.newLabel();
    const rb_copy_label = e.newLabel();
    const rb_done_label = e.newLabel();
    e.bind(rb_loop_label);
    a64Subs(e, 31, 4, 5);
    e.jmpCond(3, rb_done_label);
    a64Lsl(e, 11, 4, 5);
    a64Add(e, 11, 6, 11);
    a64Ldrb(e, 8, 11, used_off);
    a64Cbz(e, 8, rb_next_label);
    a64Ldr(e, 0, 11, 0);
    a64Ldr(e, 8, 31, 32);
    a64Sub(e, 1, 0, 8);
    a64Ldr(e, 8, 31, 40);
    a64Subs(e, 31, 1, 8);
    e.jmpCond(2, rb_next_label);
    a64Hash(e, 0, 0);
    a64SubImm(e, 1, 5, 1);
    a64And(e, 0, 0, 1);
    e.bind(rb_probe_label);
    a64Lsl(e, 9, 0, 5);
    a64Add(e, 9, 7, 9);
    a64Ldrb(e, 8, 9, used_off);
    a64Cbz(e, 8, rb_copy_label);
    a64AddImm(e, 0, 0, 1);
    a64And(e, 0, 0, 1);
    e.jmp(rb_probe_label);
    e.bind(rb_copy_label);
    a64Ldr(e, 8, 11, 0);
    a64Str(e, 8, 9, 0);
    a64Ldr(e, 8, 11, val_off);
    a64Str(e, 8, 9, val_off);
    a64Ldr(e, 8, 11, val_off + 8);
    a64Str(e, 8, 9, val_off + 8);
    e.constReg(8, 1);
    a64Strb(e, 8, 9, used_off);
    a64AddImm(e, 3, 3, 1);
    e.bind(rb_next_label);
    a64AddImm(e, 4, 4, 1);
    e.jmp(rb_loop_label);
    e.bind(rb_done_label);
    a64Ldr(e, 10, 31, 0);
    a64Str(e, 7, 10, entries_off);
    a64Str(e, 3, 10, count_off);
    a64Mov(e, 0, 6);
    const rb_skip_free = e.newLabel();
    a64Cbz(e, 0, rb_skip_free);
    a64Ldr(e, 8, 20, @intCast(@offsetOf(Env, "free_fn")));
    a64Blr(e, 8);
    e.bind(rb_skip_free);
    a64LdpPost(e, 10, 11);
    a64LdpPost(e, 14, 15);
    a64LdpPost(e, 12, 13);
    a64LdpPost(e, 30, 9);
    e.jmp(after_label);
    e.bind(rb_fb_label);
    a64LdpPost(e, 10, 11);
    a64LdpPost(e, 14, 15);
    a64LdpPost(e, 12, 13);
    a64LdpPost(e, 30, 9);
    e.jmp(del_per_key_label);
    e.bind(dense_label);
    a64LoadTablePtr(e, 6, tdata_off, tbl);
    a64Lsl(e, 8, 12, 4);
    a64Add(e, 6, 6, 8);
    const dloop_label = e.newLabel();
    e.bind(dloop_label);
    a64Cbz(e, 13, after_label);
    a64Str(e, 14, 6, 0);
    a64Str(e, 15, 6, 8);
    a64AddImm(e, 6, 6, 16);
    a64SubImm(e, 13, 13, 1);
    e.jmp(dloop_label);
    e.bind(fallback_label);
    e.tableSeq(pc, sp);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(after_label);
    return true;
}
fn emitTableInitSparseArm(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, sp: u32, trap_label: u32, after_label: u32, fallback_label: u32) void {
    const elem_idx: u32 = @truncate(ins.a);
    const tbl_idx: u32 = @truncate(ins.b);
    const dst64 = m.tables.?[tbl_idx].is64;
    const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
    const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
    const dropped_off: u32 = @intCast(@offsetOf(wasm.Instance, "elem_dropped"));
    const module_off: u32 = @intCast(@offsetOf(wasm.Instance, "module"));
    const elems_off: u32 = @intCast(@offsetOf(wasm.Module, "elems"));
    const seg_off: u32 = elem_idx * @as(u32, @intCast(@sizeOf(wasm.ElemSeg)));
    const items_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "items"));
    const nitems_off: u32 = @intCast(@offsetOf(wasm.ElemSeg, "nitems"));
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const fill_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "fill"));
    const val_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "val"));
    const used_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "used"));
    const setup_label = e.newLabel();
    const grow_label = e.newLabel();
    const loop_label = e.newLabel();
    const probe_label = e.newLabel();
    const insert_label = e.newLabel();
    const update_label = e.newLabel();
    const delete_label = e.newLabel();
    const tail_label = e.newLabel();
    const null_label = e.newLabel();
    const func_label = e.newLabel();
    const have_label = e.newLabel();
    const not_dropped = e.newLabel();
    e.loadSlot(12, sp - 3);
    if (!dst64) a64MovW(e, 12, 12);
    e.loadSlot(13, sp - 1);
    a64MovW(e, 13, 13);
    e.loadSlot(14, sp - 2);
    a64MovW(e, 14, 14);
    a64Ldr(e, 9, 20, @intCast(@offsetOf(Env, "inst")));
    a64Ldr(e, 9, 9, module_off);
    a64Ldr(e, 9, 9, elems_off);
    if (seg_off <= 4095) {
        a64AddImm(e, 9, 9, seg_off);
    } else {
        e.constReg(8, seg_off);
        a64Add(e, 9, 9, 8);
    }
    a64LdrW(e, 11, 9, nitems_off);
    a64LoadInstField(e, 9, dropped_off);
    if (elem_idx <= 4095) {
        a64Ldrb(e, 8, 9, elem_idx);
    } else {
        e.constReg(8, elem_idx);
        a64Add(e, 9, 9, 8);
        a64Ldrb(e, 8, 9, 0);
    }
    a64CmpImm(e, 8, 0);
    e.jmpCond(0, not_dropped);
    e.constReg(11, 0);
    e.bind(not_dropped);
    a64Adds(e, 8, 14, 13);
    e.jmpCond(3, trap_label);
    a64Subs(e, 31, 8, 11);
    e.jmpCond(5, trap_label);
    a64Adds(e, 8, 12, 13);
    e.jmpCond(3, trap_label);
    a64LoadTablePtr(e, 9, tlen_off, tbl_idx);
    a64Subs(e, 31, 8, 9);
    e.jmpCond(5, trap_label);
    a64Cbz(e, 13, after_label);
    a64Ldr(e, 9, 20, @intCast(@offsetOf(Env, "inst")));
    a64Ldr(e, 9, 9, module_off);
    a64Ldr(e, 9, 9, elems_off);
    if (seg_off <= 4095) {
        a64AddImm(e, 9, 9, seg_off);
    } else {
        e.constReg(8, seg_off);
        a64Add(e, 9, 9, 8);
    }
    a64Ldr(e, 15, 9, items_off);
    a64Lsl(e, 8, 14, 3);
    a64Add(e, 15, 15, 8);
    a64LoadTablePtr(e, 10, sparse_off, tbl_idx);
    a64Cbz(e, 10, after_label);
    a64Ldr(e, 0, 10, count_off);
    a64Adds(e, 0, 0, 13);
    e.jmpCond(3, fallback_label);
    e.constReg(8, wasm.TABLE_SPARSE_ENTRY_MAX);
    a64Subs(e, 31, 0, 8);
    e.jmpCond(5, fallback_label);
    e.constReg(8, 10);
    a64Mul(e, 0, 0, 8);
    a64Ldr(e, 1, 10, cap_off);
    e.constReg(8, 7);
    a64Mul(e, 1, 1, 8);
    a64Subs(e, 31, 0, 1);
    e.jmpCond(5, grow_label);
    e.bind(setup_label);
    a64Ldr(e, 6, 10, entries_off);
    a64Ldr(e, 7, 10, cap_off);
    a64SubImm(e, 7, 7, 1);
    e.bind(loop_label);
    a64Cbz(e, 13, after_label);
    a64Ldr(e, 0, 15, 0);
    e.constReg(8, 0xffffffffffffffff);
    a64Subs(e, 31, 0, 8);
    e.jmpCond(0, null_label);
    a64Subs(e, 31, 0, 31);
    e.jmpCond(7, func_label);
    a64Mov(e, 2, 0);
    e.constReg(8, 0x7fffffffffffffff);
    a64And(e, 2, 2, 8);
    e.constReg(8, m.nglobals);
    a64Subs(e, 31, 2, 8);
    e.jmpCond(3, null_label);
    a64Ldr(e, 0, 20, @intCast(@offsetOf(Env, "globals_ptr")));
    a64Lsl(e, 2, 2, 4);
    a64Add(e, 0, 0, 2);
    a64Ldr(e, 3, 0, 8);
    a64Ldr(e, 2, 0, 0);
    e.jmp(have_label);
    e.bind(func_label);
    a64Mov(e, 2, 0);
    a64Lsl(e, 2, 2, 3);
    e.constReg(8, 2);
    e.buf.word(0xaa080042);
    e.constReg(3, 0);
    e.jmp(have_label);
    e.bind(null_label);
    e.constReg(2, 0xffffffffffffffff);
    e.constReg(3, 0);
    e.bind(have_label);
    a64Ldr(e, 8, 10, fill_off);
    a64Subs(e, 31, 2, 8);
    const insert_check = e.newLabel();
    e.jmpCond(1, insert_check);
    a64Ldr(e, 8, 10, fill_off + 8);
    a64Subs(e, 31, 3, 8);
    e.jmpCond(0, delete_label);
    e.bind(insert_check);
    a64Hash(e, 12, 0);
    a64And(e, 0, 0, 7);
    e.bind(probe_label);
    a64Lsl(e, 4, 0, 5);
    a64Add(e, 4, 6, 4);
    a64Ldrb(e, 8, 4, used_off);
    a64Cbz(e, 8, insert_label);
    a64Ldr(e, 8, 4, 0);
    a64Subs(e, 31, 8, 12);
    e.jmpCond(0, update_label);
    a64AddImm(e, 0, 0, 1);
    a64And(e, 0, 0, 7);
    e.jmp(probe_label);
    e.bind(insert_label);
    e.constReg(8, 1);
    a64Strb(e, 8, 4, used_off);
    a64Str(e, 12, 4, 0);
    a64Ldr(e, 8, 10, count_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 10, count_off);
    e.bind(update_label);
    a64Str(e, 2, 4, val_off);
    a64Str(e, 3, 4, val_off + 8);
    e.jmp(tail_label);
    e.bind(delete_label);
    emitSparseDeleteArm(e, tail_label);
    e.bind(tail_label);
    a64AddImm(e, 15, 15, 8);
    a64AddImm(e, 12, 12, 1);
    a64SubImm(e, 13, 13, 1);
    e.jmp(loop_label);
    e.bind(grow_label);
    a64Mov(e, 9, 13);
    emitSparseGrowArm(e, setup_label, fallback_label);
}
fn a64StrReg(e: *Emitter, s: u32, n: u32, m: u32) void {
    e.buf.word(0xf8206000 | (m << 16) | (n << 5) | s);
}
fn emitGcBumpArm(e: *Emitter, m: *wasm.Module, sub: u32, type_idx: u32, seg_or_count: u32, sp: u32, dst: u32) bool {
    const def = m.typedefs.?[type_idx];
    const len: u32 = if (sub == 8) seg_or_count else def.nfields;
    if (len > 32) return false;
    if (sub == 1 and def.fields == null and len > 0) return false;
    const nalloc: u32 = if (len == 0) 1 else len;
    const hdr: u32 = (@sizeOf(wasm.GcObj) + @alignOf(wasm.V) - 1) & ~(@as(u32, @alignOf(wasm.V)) - 1);
    const total: u32 = hdr + nalloc * @sizeOf(wasm.V);
    const aligned: u32 = (total + 15) & ~@as(u32, 15);
    if (aligned > 8192) return false;
    const bytes: u32 = @sizeOf(wasm.GcObj) + nalloc * @sizeOf(wasm.V) + 32;
    const kind: u8 = if (sub <= 1) 1 else 2;
    const gc_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_bytes"));
    const gc_objects_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_objects"));
    const gc_threshold_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_threshold"));
    const gc_hard_cap_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_hard_cap"));
    const gc_list_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_list"));
    const gc_cur_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_cur"));
    const free_cls: u32 = aligned / 16 - 1;
    const free_off: u32 = @as(u32, @intCast(@offsetOf(wasm.Instance, "gc_arena_free"))) + free_cls * 8;
    const free_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_free_bytes"));
    if (gc_bytes_off > 32760 or gc_objects_off > 32760 or gc_threshold_off > 32760 or gc_hard_cap_off > 32760 or gc_list_off > 32760 or gc_cur_off > 32760 or free_off > 32760 or free_bytes_off > 32760) return false;
    const blk_base_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "base"));
    const blk_cap_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "cap"));
    const blk_used_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "used"));
    const blk_live_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "live"));
    const obj_fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
    const obj_next_off: u32 = @intCast(@offsetOf(wasm.GcObj, "next"));
    const obj_bytes_off: u32 = @intCast(@offsetOf(wasm.GcObj, "bytes"));
    const obj_arena_off: u32 = @intCast(@offsetOf(wasm.GcObj, "arena"));
    const obj_type_off: u32 = @intCast(@offsetOf(wasm.GcObj, "type_idx"));
    const obj_len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
    const obj_alloc_off: u32 = @intCast(@offsetOf(wasm.GcObj, "alloc_total"));
    const obj_kind_off: u32 = @intCast(@offsetOf(wasm.GcObj, "kind"));
    const fallback_label = e.newLabel();
    const after_label = e.newLabel();
    const hard_ok_label = e.newLabel();
    const have_obj_label = e.newLabel();
    const bump_label = e.newLabel();
    a64Ldr(e, 10, 20, @intCast(@offsetOf(Env, "inst")));
    a64Ldr(e, 0, 10, gc_bytes_off);
    e.constReg(8, bytes);
    a64Adds(e, 0, 0, 8);
    e.jmpCond(3, fallback_label);
    a64Ldr(e, 1, 10, gc_threshold_off);
    a64Subs(e, 31, 0, 1);
    e.jmpCond(5, fallback_label);
    a64Ldr(e, 1, 10, gc_hard_cap_off);
    a64Cbz(e, 1, hard_ok_label);
    a64Subs(e, 31, 0, 1);
    e.jmpCond(5, fallback_label);
    e.bind(hard_ok_label);
    a64Ldr(e, 12, 10, free_off);
    a64Cbz(e, 12, bump_label);
    a64Ldr(e, 8, 12, obj_next_off);
    a64Str(e, 8, 10, free_off);
    a64Ldr(e, 8, 10, free_bytes_off);
    e.constReg(9, aligned);
    a64Sub(e, 8, 8, 9);
    a64Str(e, 8, 10, free_bytes_off);
    a64Ldr(e, 13, 12, obj_arena_off);
    a64Ldr(e, 8, 13, blk_live_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 13, blk_live_off);
    e.jmp(have_obj_label);
    e.bind(bump_label);
    a64Ldr(e, 13, 10, gc_cur_off);
    a64Cbz(e, 13, fallback_label);
    a64Ldr(e, 0, 13, blk_used_off);
    e.constReg(8, aligned);
    a64Add(e, 1, 0, 8);
    a64Ldr(e, 2, 13, blk_cap_off);
    a64Subs(e, 31, 1, 2);
    e.jmpCond(5, fallback_label);
    a64Str(e, 1, 13, blk_used_off);
    a64Ldr(e, 12, 13, blk_base_off);
    a64Add(e, 12, 12, 0);
    a64Ldr(e, 8, 13, blk_live_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 13, blk_live_off);
    e.bind(have_obj_label);
    e.constReg(8, 0);
    var off: u32 = 0;
    while (off < total) : (off += 8) {
        a64Str(e, 8, 12, off);
    }
    e.constReg(8, type_idx);
    a64StrW(e, 8, 12, obj_type_off);
    e.constReg(8, kind);
    a64Strb(e, 8, 12, obj_kind_off);
    e.constReg(8, len);
    a64StrW(e, 8, 12, obj_len_off);
    a64AddImm(e, 8, 12, hdr);
    a64Str(e, 8, 12, obj_fields_off);
    a64Ldr(e, 8, 10, gc_list_off);
    a64Str(e, 8, 12, obj_next_off);
    e.constReg(8, bytes);
    a64Str(e, 8, 12, obj_bytes_off);
    a64Str(e, 13, 12, obj_arena_off);
    e.constReg(8, aligned);
    a64StrW(e, 8, 12, obj_alloc_off);
    a64Str(e, 12, 10, gc_list_off);
    a64Ldr(e, 8, 10, gc_bytes_off);
    e.constReg(9, bytes);
    a64Add(e, 8, 8, 9);
    a64Str(e, 8, 10, gc_bytes_off);
    a64Ldr(e, 8, 10, gc_objects_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 10, gc_objects_off);
    if (sub == 1) {
        var i: u32 = 0;
        while (i < len) : (i += 1) {
            const ft = def.fields.?[i].type;
            if (ft >= wasm.VT_FUNCREF and ft <= wasm.VT_NOEXN) {
                e.constReg(8, 0xffffffffffffffff);
                a64Str(e, 8, 12, hdr + i * 16);
            }
        }
    } else {
        var i: u32 = 0;
        while (i < len) : (i += 1) {
            e.loadSlot(0, sp - len + i);
            a64Str(e, 0, 12, hdr + i * 16);
            e.loadSlotHi(0, sp - len + i);
            a64Str(e, 0, 12, hdr + i * 16 + 8);
        }
    }
    a64Mov(e, 0, 12);
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
    e.jmp(after_label);
    e.bind(fallback_label);
    emitGcAlloc(e, sub, type_idx, seg_or_count, sp, dst);
    e.bind(after_label);
    return true;
}
fn emitGcArrayBumpArm(e: *Emitter, m: *wasm.Module, sub: u32, type_idx: u32, sp: u32, dst: u32) bool {
    const def = m.typedefs.?[type_idx];
    if (def.fields == null or def.nfields < 1) return false;
    const hdr: u32 = (@sizeOf(wasm.GcObj) + @alignOf(wasm.V) - 1) & ~(@as(u32, @alignOf(wasm.V)) - 1);
    const max_len: u32 = (8192 - hdr) / 16;
    const is_ref = def.fields.?[0].type >= wasm.VT_FUNCREF and def.fields.?[0].type <= wasm.VT_NOEXN;
    const gc_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_bytes"));
    const gc_objects_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_objects"));
    const gc_threshold_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_threshold"));
    const gc_hard_cap_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_hard_cap"));
    const gc_list_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_list"));
    const gc_cur_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_cur"));
    const free_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_free"));
    const free_bytes_off: u32 = @intCast(@offsetOf(wasm.Instance, "gc_arena_free_bytes"));
    if (gc_bytes_off > 32760 or gc_objects_off > 32760 or gc_threshold_off > 32760 or gc_hard_cap_off > 32760 or gc_list_off > 32760 or gc_cur_off > 32760 or free_off > 32760 or free_bytes_off > 32760) return false;
    const blk_base_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "base"));
    const blk_cap_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "cap"));
    const blk_used_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "used"));
    const blk_live_off: u32 = @intCast(@offsetOf(wasm.GcArenaBlock, "live"));
    const obj_fields_off: u32 = @intCast(@offsetOf(wasm.GcObj, "fields"));
    const obj_next_off: u32 = @intCast(@offsetOf(wasm.GcObj, "next"));
    const obj_bytes_off: u32 = @intCast(@offsetOf(wasm.GcObj, "bytes"));
    const obj_arena_off: u32 = @intCast(@offsetOf(wasm.GcObj, "arena"));
    const obj_type_off: u32 = @intCast(@offsetOf(wasm.GcObj, "type_idx"));
    const obj_len_off: u32 = @intCast(@offsetOf(wasm.GcObj, "len"));
    const obj_alloc_off: u32 = @intCast(@offsetOf(wasm.GcObj, "alloc_total"));
    const obj_kind_off: u32 = @intCast(@offsetOf(wasm.GcObj, "kind"));
    const fallback_label = e.newLabel();
    const after_label = e.newLabel();
    const hard_ok_label = e.newLabel();
    const have_obj_label = e.newLabel();
    const bump_label = e.newLabel();
    const nalloc_label = e.newLabel();
    e.loadSlot(0, sp - 1);
    a64MovW(e, 12, 0);
    e.constReg(8, max_len);
    a64Subs(e, 31, 12, 8);
    e.jmpCond(5, fallback_label);
    a64Mov(e, 0, 12);
    a64Cbnz(e, 0, nalloc_label);
    e.constReg(0, 1);
    e.bind(nalloc_label);
    a64Lsl(e, 14, 0, 4);
    a64AddImm(e, 14, 14, @sizeOf(wasm.GcObj) + 32);
    a64Lsl(e, 13, 0, 4);
    a64AddImm(e, 13, 13, hdr + 15);
    e.constReg(8, 0xfffffffffffffff0);
    a64And(e, 13, 13, 8);
    a64Ldr(e, 10, 20, @intCast(@offsetOf(Env, "inst")));
    a64Ldr(e, 1, 10, gc_bytes_off);
    a64Adds(e, 1, 1, 14);
    e.jmpCond(3, fallback_label);
    a64Ldr(e, 2, 10, gc_threshold_off);
    a64Subs(e, 31, 1, 2);
    e.jmpCond(5, fallback_label);
    a64Ldr(e, 2, 10, gc_hard_cap_off);
    a64Cbz(e, 2, hard_ok_label);
    a64Subs(e, 31, 1, 2);
    e.jmpCond(5, fallback_label);
    e.bind(hard_ok_label);
    a64Lsr(e, 0, 13, 1);
    a64Add(e, 0, 10, 0);
    e.constReg(8, free_off - 8);
    a64Add(e, 0, 0, 8);
    a64Ldr(e, 11, 0, 0);
    a64Cbz(e, 11, bump_label);
    a64Ldr(e, 8, 11, obj_next_off);
    a64Str(e, 8, 0, 0);
    a64Ldr(e, 8, 10, free_bytes_off);
    a64Sub(e, 8, 8, 13);
    a64Str(e, 8, 10, free_bytes_off);
    a64Ldr(e, 15, 11, obj_arena_off);
    a64Ldr(e, 8, 15, blk_live_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 15, blk_live_off);
    e.jmp(have_obj_label);
    e.bind(bump_label);
    a64Ldr(e, 15, 10, gc_cur_off);
    a64Cbz(e, 15, fallback_label);
    a64Ldr(e, 0, 15, blk_used_off);
    a64Add(e, 1, 0, 13);
    a64Ldr(e, 2, 15, blk_cap_off);
    a64Subs(e, 31, 1, 2);
    e.jmpCond(5, fallback_label);
    a64Str(e, 1, 15, blk_used_off);
    a64Ldr(e, 11, 15, blk_base_off);
    a64Add(e, 11, 11, 0);
    a64Ldr(e, 8, 15, blk_live_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 15, blk_live_off);
    e.bind(have_obj_label);
    const zero_nalloc = e.newLabel();
    const zero_loop = e.newLabel();
    a64Mov(e, 0, 12);
    a64Cbnz(e, 0, zero_nalloc);
    e.constReg(0, 1);
    e.bind(zero_nalloc);
    a64Lsl(e, 1, 0, 4);
    a64AddImm(e, 1, 1, hdr);
    e.constReg(8, 0);
    e.bind(zero_loop);
    a64SubImm(e, 1, 1, 8);
    a64StrReg(e, 8, 11, 1);
    a64CmpImm(e, 1, 0);
    e.jmpCond(1, zero_loop);
    e.constReg(8, type_idx);
    a64StrW(e, 8, 11, obj_type_off);
    e.constReg(8, 2);
    a64Strb(e, 8, 11, obj_kind_off);
    a64StrW(e, 12, 11, obj_len_off);
    a64AddImm(e, 8, 11, hdr);
    a64Str(e, 8, 11, obj_fields_off);
    a64Ldr(e, 8, 10, gc_list_off);
    a64Str(e, 8, 11, obj_next_off);
    a64Str(e, 14, 11, obj_bytes_off);
    a64Str(e, 15, 11, obj_arena_off);
    a64StrW(e, 13, 11, obj_alloc_off);
    a64Str(e, 11, 10, gc_list_off);
    a64Ldr(e, 8, 10, gc_bytes_off);
    a64Add(e, 8, 8, 14);
    a64Str(e, 8, 10, gc_bytes_off);
    a64Ldr(e, 8, 10, gc_objects_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 10, gc_objects_off);
    if (sub == 6) {
        const fill_loop = e.newLabel();
        const fill_done = e.newLabel();
        a64AddImm(e, 2, 11, hdr);
        a64Mov(e, 3, 12);
        e.loadSlot(0, sp - 2);
        e.loadSlotHi(1, sp - 2);
        e.bind(fill_loop);
        a64Cbz(e, 3, fill_done);
        a64Str(e, 0, 2, 0);
        a64Str(e, 1, 2, 8);
        a64AddImm(e, 2, 2, 16);
        a64SubImm(e, 3, 3, 1);
        e.jmp(fill_loop);
        e.bind(fill_done);
    } else if (is_ref) {
        const fill_loop = e.newLabel();
        const fill_done = e.newLabel();
        a64AddImm(e, 2, 11, hdr);
        a64Mov(e, 3, 12);
        e.constReg(0, 0xffffffffffffffff);
        e.bind(fill_loop);
        a64Cbz(e, 3, fill_done);
        a64Str(e, 0, 2, 0);
        a64AddImm(e, 2, 2, 16);
        a64SubImm(e, 3, 3, 1);
        e.jmp(fill_loop);
        e.bind(fill_done);
    }
    a64Mov(e, 0, 11);
    e.storeSlot(dst);
    e.zeroSlotHi(dst);
    e.jmp(after_label);
    e.bind(fallback_label);
    emitGcAlloc(e, sub, type_idx, 0, sp, dst);
    e.bind(after_label);
    return true;
}
fn emitTableCopyArm(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, pc: u32, sp: u32) bool {
    const dst: u32 = @truncate(ins.a);
    const src: u32 = @truncate(ins.b);
    if (dst >= m.ntables or src >= m.ntables or dst > 0x0fffffff or src > 0x0fffffff) return false;
    if (@sizeOf(wasm.SparseEntry) != 32) return false;
    const dst64 = m.tables.?[dst].is64;
    const src64 = m.tables.?[src].is64;
    const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
    const tdata_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_data"));
    const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const fill_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "fill"));
    const val_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "val"));
    const used_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "used"));
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    const fallback_label = e.newLabel();
    const setup_label = e.newLabel();
    const grow_label = e.newLabel();
    const loop_label = e.newLabel();
    const get_sparse_label = e.newLabel();
    const get_done_label = e.newLabel();
    const set_sparse_label = e.newLabel();
    const set_done_label = e.newLabel();
    const delete_label = e.newLabel();
    const tail_label = e.newLabel();
    const probe_label = e.newLabel();
    const insert_label = e.newLabel();
    const update_label = e.newLabel();
    const sget_probe_label = e.newLabel();
    const sget_found_label = e.newLabel();
    const sget_fill_label = e.newLabel();
    const dense_copy_label = e.newLabel();
    const fwd_label = e.newLabel();
    e.loadSlot(12, sp - 3);
    if (!dst64) a64MovW(e, 12, 12);
    e.loadSlot(14, sp - 2);
    if (!src64) a64MovW(e, 14, 14);
    e.loadSlot(13, sp - 1);
    if (!dst64) a64MovW(e, 13, 13);
    a64Adds(e, 8, 12, 13);
    e.jmpCond(3, trap_label);
    a64LoadTablePtr(e, 9, tlen_off, dst);
    a64Subs(e, 31, 8, 9);
    e.jmpCond(5, trap_label);
    a64Adds(e, 8, 14, 13);
    e.jmpCond(3, trap_label);
    a64LoadTablePtr(e, 9, tlen_off, src);
    a64Subs(e, 31, 8, 9);
    e.jmpCond(5, trap_label);
    a64Cbz(e, 13, after_label);
    a64LoadInstField(e, 15, sparse_off);
    const dst_dense_label = e.newLabel();
    a64Cbz(e, 15, dst_dense_label);
    a64LoadTablePtr(e, 15, sparse_off, dst);
    e.bind(dst_dense_label);
    a64Cbz(e, 15, setup_label);
    a64Ldr(e, 0, 15, count_off);
    a64Adds(e, 0, 0, 13);
    e.jmpCond(3, fallback_label);
    e.constReg(8, wasm.TABLE_SPARSE_ENTRY_MAX);
    a64Subs(e, 31, 0, 8);
    e.jmpCond(5, fallback_label);
    e.constReg(8, 10);
    a64Mul(e, 0, 0, 8);
    a64Ldr(e, 1, 15, cap_off);
    e.constReg(8, 7);
    a64Mul(e, 1, 1, 8);
    a64Subs(e, 31, 0, 1);
    e.jmpCond(5, grow_label);
    e.bind(setup_label);
    a64LoadInstField(e, 15, sparse_off);
    const dst_dense2_label = e.newLabel();
    a64Cbz(e, 15, dst_dense2_label);
    a64LoadTablePtr(e, 15, sparse_off, dst);
    e.bind(dst_dense2_label);
    a64LoadInstField(e, 10, sparse_off);
    const src_dense_label = e.newLabel();
    a64Cbz(e, 10, src_dense_label);
    a64LoadTablePtr(e, 10, sparse_off, src);
    e.bind(src_dense_label);
    a64Cbnz(e, 15, fwd_label);
    a64Cbnz(e, 10, fwd_label);
    e.jmp(dense_copy_label);
    e.bind(fwd_label);
    e.constReg(11, 1);
    if (dst == src) {
        const no_overlap_label = e.newLabel();
        a64Subs(e, 31, 12, 14);
        e.jmpCond(4, no_overlap_label);
        a64Add(e, 8, 14, 13);
        a64Subs(e, 31, 12, 8);
        e.jmpCond(3, no_overlap_label);
        a64SubImm(e, 8, 13, 1);
        a64Add(e, 12, 12, 8);
        a64Add(e, 14, 14, 8);
        e.constReg(11, 0xffffffffffffffff);
        e.bind(no_overlap_label);
    }
    const dst_base_label = e.newLabel();
    a64Cbz(e, 15, dst_base_label);
    a64Ldr(e, 6, 15, entries_off);
    a64Ldr(e, 7, 15, cap_off);
    a64SubImm(e, 7, 7, 1);
    const src_base_label = e.newLabel();
    e.jmp(src_base_label);
    e.bind(dst_base_label);
    a64LoadTablePtr(e, 6, tdata_off, dst);
    e.bind(src_base_label);
    const src_entries_label = e.newLabel();
    a64Cbz(e, 10, src_entries_label);
    a64Ldr(e, 22, 10, entries_off);
    e.jmp(loop_label);
    e.bind(src_entries_label);
    a64LoadTablePtr(e, 22, tdata_off, src);
    e.bind(loop_label);
    a64Cbz(e, 13, after_label);
    a64Cbnz(e, 10, get_sparse_label);
    a64Lsl(e, 8, 14, 4);
    a64Add(e, 8, 22, 8);
    a64Ldr(e, 2, 8, 0);
    a64Ldr(e, 3, 8, 8);
    e.jmp(get_done_label);
    e.bind(get_sparse_label);
    a64Ldr(e, 4, 10, cap_off);
    a64Cbz(e, 4, sget_fill_label);
    a64SubImm(e, 4, 4, 1);
    a64Hash(e, 14, 0);
    a64And(e, 0, 0, 4);
    e.bind(sget_probe_label);
    a64Lsl(e, 8, 0, 5);
    a64Add(e, 8, 22, 8);
    a64Ldrb(e, 9, 8, used_off);
    a64Cbz(e, 9, sget_fill_label);
    a64Ldr(e, 9, 8, 0);
    a64Subs(e, 31, 9, 14);
    e.jmpCond(0, sget_found_label);
    a64AddImm(e, 0, 0, 1);
    a64And(e, 0, 0, 4);
    e.jmp(sget_probe_label);
    e.bind(sget_found_label);
    a64Ldr(e, 2, 8, val_off);
    a64Ldr(e, 3, 8, val_off + 8);
    e.jmp(get_done_label);
    e.bind(sget_fill_label);
    a64Ldr(e, 2, 10, fill_off);
    a64Ldr(e, 3, 10, fill_off + 8);
    e.bind(get_done_label);
    a64Cbnz(e, 15, set_sparse_label);
    a64Lsl(e, 8, 12, 4);
    a64Add(e, 8, 6, 8);
    a64Str(e, 2, 8, 0);
    a64Str(e, 3, 8, 8);
    e.jmp(set_done_label);
    e.bind(set_sparse_label);
    a64Ldr(e, 8, 15, fill_off);
    a64Subs(e, 31, 2, 8);
    const insert_check_label = e.newLabel();
    e.jmpCond(1, insert_check_label);
    a64Ldr(e, 8, 15, fill_off + 8);
    a64Subs(e, 31, 3, 8);
    e.jmpCond(0, delete_label);
    e.bind(insert_check_label);
    a64Hash(e, 12, 0);
    a64And(e, 0, 0, 7);
    e.bind(probe_label);
    a64Lsl(e, 4, 0, 5);
    a64Add(e, 4, 6, 4);
    a64Ldrb(e, 8, 4, used_off);
    a64Cbz(e, 8, insert_label);
    a64Ldr(e, 8, 4, 0);
    a64Subs(e, 31, 8, 12);
    e.jmpCond(0, update_label);
    a64AddImm(e, 0, 0, 1);
    a64And(e, 0, 0, 7);
    e.jmp(probe_label);
    e.bind(insert_label);
    e.constReg(8, 1);
    a64Strb(e, 8, 4, used_off);
    a64Str(e, 12, 4, 0);
    a64Ldr(e, 8, 15, count_off);
    a64AddImm(e, 8, 8, 1);
    a64Str(e, 8, 15, count_off);
    e.bind(update_label);
    a64Str(e, 2, 4, val_off);
    a64Str(e, 3, 4, val_off + 8);
    e.jmp(set_done_label);
    e.bind(delete_label);
    a64Ldr(e, 8, 15, cap_off);
    a64Cbz(e, 8, set_done_label);
    emitSparseDeleteArmSt(e, 15, tail_label);
    e.bind(tail_label);
    e.jmp(set_done_label);
    e.bind(set_done_label);
    a64Add(e, 12, 12, 11);
    a64Add(e, 14, 14, 11);
    a64SubImm(e, 13, 13, 1);
    e.jmp(loop_label);
    e.bind(dense_copy_label);
    a64LoadTablePtr(e, 0, tdata_off, dst);
    a64Lsl(e, 8, 12, 4);
    a64Add(e, 0, 0, 8);
    a64LoadTablePtr(e, 1, tdata_off, src);
    a64Lsl(e, 8, 14, 4);
    a64Add(e, 1, 1, 8);
    a64Lsl(e, 2, 13, 4);
    a64StpPre(e, 30, 9);
    a64Ldr(e, 8, 20, @intCast(@offsetOf(Env, "memmove_fn")));
    a64Blr(e, 8);
    a64LdpPost(e, 30, 9);
    e.jmp(after_label);
    e.bind(grow_label);
    a64Mov(e, 9, 13);
    a64Mov(e, 10, 15);
    emitSparseGrowArm(e, setup_label, fallback_label);
    e.bind(fallback_label);
    e.tableSeq(pc, sp);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(after_label);
    return true;
}
fn emitTableFillX86(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, pc: u32, sp: u32) bool {
    const tbl: u32 = @truncate(ins.a);
    if (tbl >= m.ntables or tbl > 0x0fffffff) return false;
    if (@sizeOf(wasm.SparseEntry) != 32) return false;
    const is64 = m.tables.?[tbl].is64;
    const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
    const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
    const tdata_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_data"));
    const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const fill_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "fill"));
    const val_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "val"));
    const used_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "used"));
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    const dense_label = e.newLabel();
    const fallback_label = e.newLabel();
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x83 });
    e.buf.u32le((sp - 3) * 8);
    if (!is64) e.buf.bytes(&.{ 0x45, 0x89, 0xc0 });
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x8b });
    e.buf.u32le((sp - 1) * 8);
    if (!is64) e.buf.bytes(&.{ 0x45, 0x89, 0xc9 });
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x93 });
    e.buf.u32le((sp - 2) * 8);
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x9b });
    e.buf.u32le((e.hi_base + sp - 2) * 8);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0, 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, trap_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x94, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x92 });
    e.buf.u32le(tlen_off);
    e.buf.bytes(&.{ 0x48, 0x3b, 0x82 });
    e.buf.u32le(tbl * 8);
    e.jmpCond(5, trap_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
    e.buf.u32le(sparse_off);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
    e.jmpCond(0, dense_label);
    e.buf.bytes(&.{ 0x48, 0x83, 0xb9 });
    e.buf.u32le(tbl * 8);
    e.buf.byte(0);
    e.jmpCond(0, dense_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
    e.buf.u32le(tbl * 8);
    const delete_setup_label = e.newLabel();
    const setup_label = e.newLabel();
    const grow_label = e.newLabel();
    e.buf.bytes(&.{ 0x4c, 0x3b, 0x91 });
    e.buf.u32le(fill_off);
    const notfill_label = e.newLabel();
    e.jmpCond(1, notfill_label);
    e.buf.bytes(&.{ 0x4c, 0x3b, 0x99 });
    e.buf.u32le(fill_off + 8);
    e.jmpCond(0, delete_setup_label);
    e.bind(notfill_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
    e.buf.u32le(count_off);
    e.buf.bytes(&.{ 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, fallback_label);
    e.buf.bytes(&.{ 0x48, 0x3d });
    e.buf.u32le(@intCast(wasm.TABLE_SPARSE_ENTRY_MAX));
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x48, 0x6b, 0xc0, 10, 0x48, 0x8b, 0x91 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0x6b, 0xd2, 7, 0x48, 0x39, 0xd0 });
    e.jmpCond(5, grow_label);
    e.bind(setup_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb1 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0xff, 0xce });
    const loop_label = e.newLabel();
    const probe_label = e.newLabel();
    const insert_label = e.newLabel();
    const update_label = e.newLabel();
    e.bind(loop_label);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, after_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0, 0x48, 0xbf });
    e.buf.u64le(0x9e3779b97f4a7c15);
    e.buf.bytes(&.{ 0x48, 0x01, 0xf8 });
    for ([_]u8{ 30, 27, 31 }, [_]u64{ 0xbf58476d1ce4e5b9, 0x94d049bb133111eb, 0 }) |shift, mul| {
        e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xef, shift, 0x48, 0x31, 0xf8 });
        if (mul != 0) {
            e.buf.bytes(&.{ 0x48, 0xbf });
            e.buf.u64le(mul);
            e.buf.bytes(&.{ 0x48, 0x0f, 0xaf, 0xc7 });
        }
    }
    e.buf.bytes(&.{ 0x48, 0x21, 0xf0 });
    e.bind(probe_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7 });
    e.buf.bytes(&.{ 0x80, 0x7f, used_off, 0 });
    e.jmpCond(0, insert_label);
    e.buf.bytes(&.{ 0x4c, 0x39, 0x07 });
    e.jmpCond(0, update_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0xc0, 0x48, 0x21, 0xf0 });
    e.jmp(probe_label);
    e.bind(insert_label);
    e.buf.bytes(&.{ 0xc6, 0x47, used_off, 1, 0x4c, 0x89, 0x07, 0x48, 0xff, 0x81 });
    e.buf.u32le(count_off);
    e.bind(update_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0x57, val_off, 0x4c, 0x89, 0x5f, val_off + 8, 0x49, 0xff, 0xc0, 0x49, 0xff, 0xc9 });
    e.jmp(loop_label);
    e.bind(grow_label);
    emitSparseGrowX86(e, entries_off, cap_off, count_off, setup_label, fallback_label);
    e.bind(delete_setup_label);
    e.buf.bytes(&.{ 0x48, 0x83, 0xb9 });
    e.buf.u32le(cap_off);
    e.buf.byte(0);
    e.jmpCond(0, after_label);
    const del_per_key_label = e.newLabel();
    const del_rebuild_label = e.newLabel();
    e.buf.bytes(&.{ 0x49, 0x83, 0xf9, 16 });
    e.jmpCond(2, del_per_key_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0xc1, 0xe8, 2, 0x49, 0x39, 0xc1 });
    e.jmpCond(2, del_per_key_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
    e.buf.u32le(count_off);
    e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 3, 0x48, 0x3b, 0x81 });
    e.buf.u32le(cap_off);
    e.jmpCond(2, del_per_key_label);
    e.jmp(del_rebuild_label);
    e.bind(del_per_key_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb1 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0xff, 0xce });
    const del_loop_label = e.newLabel();
    const dnext_label = e.newLabel();
    e.bind(del_loop_label);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, after_label);
    emitSparseDeleteX86(e, count_off, dnext_label);
    e.bind(dnext_label);
    e.buf.bytes(&.{ 0x49, 0xff, 0xc0, 0x49, 0xff, 0xc9 });
    e.jmp(del_loop_label);
    e.bind(del_rebuild_label);
    e.buf.bytes(&.{ 0x51, 0x41, 0x50, 0x41, 0x51, 0x41, 0x52 });
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb9 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0xbe, 32, 0, 0, 0 });
    if (e.win64) e.buf.bytes(&.{ 0x48, 0x83, 0xec, 32 });
    e.win64Shuffle4();
    e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
    e.buf.u32le(@offsetOf(Env, "calloc_fn"));
    if (e.win64) e.buf.bytes(&.{ 0x48, 0x83, 0xc4, 32 });
    e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
    const del_rebuild_fb = e.newLabel();
    e.jmpCond(0, del_rebuild_fb);
    e.buf.bytes(&.{ 0x49, 0x89, 0xc2, 0x48, 0x8b, 0x4c, 0x24, 24, 0x48, 0x8b, 0x91 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x89 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xce, 0x48, 0xff, 0xce, 0x45, 0x31, 0xc0, 0x45, 0x31, 0xdb });
    const rb_loop_label = e.newLabel();
    const rb_next_label = e.newLabel();
    const rb_keep_label = e.newLabel();
    const rb_probe_label = e.newLabel();
    const rb_copy_label = e.newLabel();
    e.bind(rb_loop_label);
    e.buf.bytes(&.{ 0x4d, 0x39, 0xc8 });
    e.jmpCond(3, rb_next_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc1, 0x48, 0xc1, 0xe1, 5, 0x48, 0x01, 0xd1 });
    e.buf.bytes(&.{ 0x80, 0x79, used_off, 0 });
    const rb_advance_label = e.newLabel();
    e.jmpCond(0, rb_advance_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x01, 0x48, 0x3b, 0x44, 0x24, 16 });
    e.jmpCond(2, rb_keep_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x7c, 0x24, 16, 0x48, 0x03, 0x7c, 0x24, 8, 0x48, 0x39, 0xf8 });
    e.jmpCond(2, rb_advance_label);
    e.bind(rb_keep_label);
    e.buf.bytes(&.{ 0x51 });
    emitSparseHashRaxX86(e, true);
    e.buf.bytes(&.{ 0x48, 0x21, 0xf0 });
    e.bind(rb_probe_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xe7, 5, 0x4c, 0x01, 0xd7 });
    e.buf.bytes(&.{ 0x80, 0x7f, used_off, 0 });
    e.jmpCond(0, rb_copy_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0xc0, 0x48, 0x21, 0xf0 });
    e.jmp(rb_probe_label);
    e.bind(rb_copy_label);
    e.buf.bytes(&.{ 0x59, 0x0f, 0x10, 0x01, 0x0f, 0x11, 0x07, 0x0f, 0x10, 0x41, 16, 0x0f, 0x11, 0x47, 16, 0x49, 0xff, 0xc3 });
    e.bind(rb_advance_label);
    e.buf.bytes(&.{ 0x49, 0xff, 0xc0 });
    e.jmp(rb_loop_label);
    e.bind(rb_next_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x4c, 0x24, 24, 0x48, 0x8b, 0xb9 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x4c, 0x89, 0x91 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x4c, 0x89, 0x99 });
    e.buf.u32le(count_off);
    e.buf.bytes(&.{ 0x48, 0x83, 0xc4, 32, 0x48, 0x85, 0xff });
    const rb_free_done = e.newLabel();
    e.jmpCond(0, rb_free_done);
    e.win64Shuffle4();
    e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
    e.buf.u32le(@offsetOf(Env, "free_fn"));
    e.bind(rb_free_done);
    e.jmp(after_label);
    e.bind(del_rebuild_fb);
    e.buf.bytes(&.{ 0x41, 0x5a, 0x41, 0x59, 0x41, 0x58, 0x59 });
    e.jmp(del_per_key_label);
    e.bind(dense_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x94, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x92 });
    e.buf.u32le(tdata_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x92 });
    e.buf.u32le(tbl * 8);
    e.buf.bytes(&.{ 0x49, 0xc1, 0xe0, 4, 0x48, 0x89, 0xd7, 0x4c, 0x01, 0xc7 });
    const dloop_label = e.newLabel();
    e.bind(dloop_label);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, after_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0x17, 0x4c, 0x89, 0x5f, 8, 0x48, 0x83, 0xc7, 16, 0x49, 0xff, 0xc9 });
    e.jmp(dloop_label);
    e.bind(fallback_label);
    e.tableSeq(pc, sp);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(after_label);
    return true;
}


fn emitTableCopyX86(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, pc: u32, sp: u32) bool {
    const dst: u32 = @truncate(ins.a);
    const src: u32 = @truncate(ins.b);
    if (dst >= m.ntables or src >= m.ntables or dst > 0x0fffffff or src > 0x0fffffff) return false;
    if (@sizeOf(wasm.SparseEntry) != 32) return false;
    const dst64 = m.tables.?[dst].is64;
    const src64 = m.tables.?[src].is64;
    const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
    const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
    const tdata_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_data"));
    const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const fill_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "fill"));
    const val_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "val"));
    const used_off: u8 = @truncate(@offsetOf(wasm.SparseEntry, "used"));
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    const dense_label = e.newLabel();
    const sparse_label = e.newLabel();
    const fallback_label = e.newLabel();
    const setup_label = e.newLabel();
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x83 });
    e.buf.u32le((sp - 3) * 8);
    if (!dst64) e.buf.bytes(&.{ 0x45, 0x89, 0xc0 });
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x93 });
    e.buf.u32le((sp - 2) * 8);
    if (!src64) e.buf.bytes(&.{ 0x45, 0x89, 0xd2 });
    e.buf.bytes(&.{ 0x4c, 0x8b, 0x8b });
    e.buf.u32le((sp - 1) * 8);
    if (!dst64) e.buf.bytes(&.{ 0x45, 0x89, 0xc9 });
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0, 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, trap_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
    e.buf.u32le(tlen_off);
    e.buf.bytes(&.{ 0x48, 0x3b, 0x82 });
    e.buf.u32le(dst * 8);
    e.jmpCond(5, trap_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd0, 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, trap_label);
    e.buf.bytes(&.{ 0x48, 0x3b, 0x82 });
    e.buf.u32le(src * 8);
    e.jmpCond(5, trap_label);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, after_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
    e.buf.u32le(sparse_off);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc0 });
    e.jmpCond(0, dense_label);
    e.buf.bytes(&.{ 0x4c, 0x8b, 0xb0 });
    e.buf.u32le(src * 8);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x88 });
    e.buf.u32le(dst * 8);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
    e.jmpCond(1, sparse_label);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xf6 });
    e.jmpCond(1, sparse_label);
    e.bind(dense_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(tdata_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb8 });
    e.buf.u32le(dst * 8);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0, 0x48, 0xc1, 0xe0, 4, 0x48, 0x01, 0xc7 });
    e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(tdata_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb0 });
    e.buf.u32le(src * 8);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd0, 0x48, 0xc1, 0xe0, 4, 0x48, 0x01, 0xc6 });
    e.buf.bytes(&.{ 0x4c, 0x89, 0xca, 0x48, 0xc1, 0xe2, 4 });
                e.win64Shuffle4();
                e.buf.bytes(&.{ 0x41, 0xff, 0x94, 0x24 });
    e.buf.u32le(@offsetOf(Env, "memmove_fn"));
    e.jmp(after_label);
    e.bind(sparse_label);
    e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
    e.jmpCond(0, setup_label);
    e.buf.bytes(&.{ 0x49, 0x81, 0xf9 });
    e.buf.u32le(@intCast(wasm.TABLE_SPARSE_ENTRY_MAX));
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
    e.buf.u32le(count_off);
    e.buf.bytes(&.{ 0x4c, 0x01, 0xc8 });
    e.jmpCond(2, fallback_label);
    e.buf.bytes(&.{ 0x48, 0x3d });
    e.buf.u32le(@intCast(wasm.TABLE_SPARSE_ENTRY_MAX));
    e.jmpCond(5, fallback_label);
    e.buf.bytes(&.{ 0x48, 0x6b, 0xc0, 10, 0x48, 0x8b, 0x91 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0x6b, 0xd2, 7, 0x48, 0x39, 0xd0 });
    e.jmpCond(4, setup_label);
    const grow_done_label = e.newLabel();
    const grow_fb_label = e.newLabel();
    e.buf.bytes(&.{ 0x41, 0x56, 0x50 });
    emitSparseGrowX86(e, entries_off, cap_off, count_off, grow_done_label, grow_fb_label);
    e.bind(grow_done_label);
    e.buf.bytes(&.{ 0x58, 0x41, 0x5e });
    e.jmp(setup_label);
    e.bind(grow_fb_label);
    e.buf.bytes(&.{ 0x58, 0x41, 0x5e });
    e.jmp(fallback_label);
    e.bind(setup_label);
    const loop_label = e.newLabel();
    if (dst == src) {
        const forward_label = e.newLabel();
        e.buf.bytes(&.{ 0x4d, 0x39, 0xd0 });
        e.jmpCond(4, forward_label);
        e.buf.bytes(&.{ 0x4c, 0x89, 0xd0, 0x4c, 0x01, 0xc8, 0x49, 0x39, 0xc0 });
        e.jmpCond(3, forward_label);
        e.buf.bytes(&.{ 0x4f, 0x8d, 0x44, 0x08, 0xff, 0x4f, 0x8d, 0x54, 0x0a, 0xff, 0x49, 0xc7, 0xc3, 0xff, 0xff, 0xff, 0xff });
        e.jmp(loop_label);
        e.bind(forward_label);
    }
    e.buf.bytes(&.{ 0x49, 0xc7, 0xc3, 1, 0, 0, 0 });
    e.bind(loop_label);
    e.buf.bytes(&.{ 0x4d, 0x85, 0xc9 });
    e.jmpCond(0, after_label);
    const get_dense_label = e.newLabel();
    const get_fill_label = e.newLabel();
    const get_found_label = e.newLabel();
    const get_probe_label = e.newLabel();
    const have_val_label = e.newLabel();
    e.buf.bytes(&.{ 0x4d, 0x85, 0xf6 });
    e.jmpCond(0, get_dense_label);
    e.buf.bytes(&.{ 0x49, 0x83, 0xbe });
    e.buf.u32le(cap_off);
    e.buf.byte(0);
    e.jmpCond(0, get_fill_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd0 });
    emitSparseHashRaxX86(e, true);
    e.buf.bytes(&.{ 0x49, 0x8b, 0xb6 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0xff, 0xce, 0x48, 0x21, 0xf0, 0x49, 0x8b, 0x96 });
    e.buf.u32le(entries_off);
    e.bind(get_probe_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7 });
    e.buf.bytes(&.{ 0x80, 0x7f, used_off, 0 });
    e.jmpCond(0, get_fill_label);
    e.buf.bytes(&.{ 0x4c, 0x3b, 0x17 });
    e.jmpCond(0, get_found_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0xc0, 0x48, 0x21, 0xf0 });
    e.jmp(get_probe_label);
    e.bind(get_found_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x47, val_off, 0x48, 0x8b, 0x57, val_off + 8 });
    e.jmp(have_val_label);
    e.bind(get_fill_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x86 });
    e.buf.u32le(fill_off);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x96 });
    e.buf.u32le(fill_off + 8);
    e.jmp(have_val_label);
    e.bind(get_dense_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(tdata_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(src * 8);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xd2, 0x48, 0xc1, 0xe2, 4, 0x48, 0x01, 0xd0, 0x48, 0x8b, 0x50, 8, 0x48, 0x8b, 0x00 });
    e.bind(have_val_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0x83 });
    e.buf.u32le((sp - 2) * 8);
    e.buf.bytes(&.{ 0x48, 0x89, 0x93 });
    e.buf.u32le((e.hi_base + sp - 2) * 8);
    const put_dense_label = e.newLabel();
    const insert_label = e.newLabel();
    const ins_probe_label = e.newLabel();
    const ins_new_label = e.newLabel();
    const ins_update_label = e.newLabel();
    const tail_label = e.newLabel();
    e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
    e.jmpCond(0, put_dense_label);
    e.buf.bytes(&.{ 0x48, 0x3b, 0x81 });
    e.buf.u32le(fill_off);
    e.jmpCond(1, insert_label);
    e.buf.bytes(&.{ 0x48, 0x3b, 0x91 });
    e.buf.u32le(fill_off + 8);
    e.jmpCond(1, insert_label);
    e.buf.bytes(&.{ 0x48, 0x83, 0xb9 });
    e.buf.u32le(cap_off);
    e.buf.byte(0);
    e.jmpCond(0, tail_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
    e.buf.u32le(entries_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb1 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0xff, 0xce });
    emitSparseDeleteX86(e, count_off, tail_label);
    e.bind(insert_label);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0 });
    emitSparseHashRaxX86(e, true);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb1 });
    e.buf.u32le(cap_off);
    e.buf.bytes(&.{ 0x48, 0xff, 0xce, 0x48, 0x21, 0xf0, 0x48, 0x8b, 0x91 });
    e.buf.u32le(entries_off);
    e.bind(ins_probe_label);
    e.buf.bytes(&.{ 0x48, 0x89, 0xc7, 0x48, 0xc1, 0xe7, 5, 0x48, 0x01, 0xd7 });
    e.buf.bytes(&.{ 0x80, 0x7f, used_off, 0 });
    e.jmpCond(0, ins_new_label);
    e.buf.bytes(&.{ 0x4c, 0x3b, 0x07 });
    e.jmpCond(0, ins_update_label);
    e.buf.bytes(&.{ 0x48, 0xff, 0xc0, 0x48, 0x21, 0xf0 });
    e.jmp(ins_probe_label);
    e.bind(ins_new_label);
    e.buf.bytes(&.{ 0xc6, 0x47, used_off, 1, 0x4c, 0x89, 0x07, 0x48, 0xff, 0x81 });
    e.buf.u32le(count_off);
    e.bind(ins_update_label);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x83 });
    e.buf.u32le((sp - 2) * 8);
    e.buf.bytes(&.{ 0x48, 0x89, 0x47, val_off, 0x48, 0x8b, 0x83 });
    e.buf.u32le((e.hi_base + sp - 2) * 8);
    e.buf.bytes(&.{ 0x48, 0x89, 0x47, val_off + 8 });
    e.jmp(tail_label);
    e.bind(put_dense_label);
    e.buf.bytes(&.{ 0x49, 0x8b, 0x84, 0x24 });
    e.buf.u32le(inst_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0x80 });
    e.buf.u32le(tdata_off);
    e.buf.bytes(&.{ 0x48, 0x8b, 0xb8 });
    e.buf.u32le(dst * 8);
    e.buf.bytes(&.{ 0x4c, 0x89, 0xc0, 0x48, 0xc1, 0xe0, 4, 0x48, 0x01, 0xc7, 0x48, 0x8b, 0x83 });
    e.buf.u32le((sp - 2) * 8);
    e.buf.bytes(&.{ 0x48, 0x89, 0x07, 0x48, 0x8b, 0x83 });
    e.buf.u32le((e.hi_base + sp - 2) * 8);
    e.buf.bytes(&.{ 0x48, 0x89, 0x47, 8 });
    e.bind(tail_label);
    e.buf.bytes(&.{ 0x4d, 0x01, 0xd8, 0x4d, 0x01, 0xda, 0x49, 0xff, 0xc9 });
    e.jmp(loop_label);
    e.bind(fallback_label);
    e.tableSeq(pc, sp);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB);
    e.bind(after_label);
    return true;
}

fn emitTableGetSet(e: *Emitter, m: *wasm.Module, ins: wasm.Instr, pc: u32, sp: u32) bool {
    const tbl: u32 = @truncate(ins.a);
    if (tbl >= m.ntables or tbl > 0x0fffffff) return false;
    if (@sizeOf(wasm.SparseEntry) != 32) return false;
    const is_set = ins.op == 0x26;
    const is64 = m.tables.?[tbl].is64;
    const inst_off: u32 = @intCast(@offsetOf(Env, "inst"));
    const sparse_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_sparse"));
    const tdata_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_data"));
    const tlen_off: u32 = @intCast(@offsetOf(wasm.Instance, "table_len"));
    const entries_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "entries"));
    const cap_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "cap"));
    const count_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "count"));
    const fill_off: u32 = @intCast(@offsetOf(wasm.SparseTable, "fill"));
    const val_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "val"));
    const used_off: u32 = @intCast(@offsetOf(wasm.SparseEntry, "used"));
    if (inst_off % 8 != 0 or sparse_off % 8 != 0 or tdata_off % 8 != 0 or tlen_off % 8 != 0) return false;
    if (entries_off % 8 != 0 or cap_off % 8 != 0 or count_off % 8 != 0 or fill_off % 8 != 0 or val_off % 8 != 0) return false;
    const trap_label = e.newLabel();
    const after_label = e.newLabel();
    const dense_label = e.newLabel();
    const fallback_label = e.newLabel();
    const empty_label = e.newLabel();
    const found_label = e.newLabel();
    const store_label = e.newLabel();
    const loop_label = e.newLabel();
    const cap0_label = if (is_set) fallback_label else empty_label;
    if (e.arch == 1) {
        e.loadSlot(0, if (is_set) sp - 2 else sp - 1);
        if (!is64) e.buf.bytes(&.{ 0x89, 0xc0 });
        if (is_set) {
            e.loadSlot(1, sp - 1);
            e.loadSlotHi(2, sp - 1);
            e.buf.bytes(&.{ 0x48, 0x89, 0xce });
            e.buf.bytes(&.{ 0x48, 0x89, 0xd7 });
        }
        e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
        e.buf.u32le(inst_off);
        e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
        e.buf.u32le(tlen_off);
        e.buf.bytes(&.{ 0x48, 0x3b, 0x81 });
        e.buf.u32le(tbl * 8);
        e.jmpCond(3, trap_label);
        e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
        e.buf.u32le(inst_off);
        e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
        e.buf.u32le(sparse_off);
        e.buf.bytes(&.{ 0x48, 0x85, 0xc9 });
        e.jmpCond(0, dense_label);
        e.buf.bytes(&.{ 0x48, 0x83, 0xb9 });
        e.buf.u32le(tbl * 8);
        e.buf.byte(0);
        e.jmpCond(0, dense_label);
        e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
        e.buf.u32le(tbl * 8);
        e.buf.bytes(&.{ 0x48, 0x83, 0xb9 });
        e.buf.u32le(cap_off);
        e.buf.byte(0);
        e.jmpCond(0, cap0_label);
        if (is_set) {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
            e.buf.u32le(fill_off);
            e.buf.bytes(&.{ 0x48, 0x39, 0xd6 });
            const notfill_label = e.newLabel();
            e.jmpCond(1, notfill_label);
            e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
            e.buf.u32le(fill_off + 8);
            e.buf.bytes(&.{ 0x48, 0x39, 0xd7 });
            e.jmpCond(0, fallback_label);
            e.bind(notfill_label);
        }
        e.buf.bytes(&.{ 0x49, 0x89, 0xc1 });
        e.buf.bytes(&.{ 0x48, 0xba });
        e.buf.u64le(0x9e3779b97f4a7c15);
        e.buf.bytes(&.{ 0x49, 0x01, 0xd1 });
        for ([_]u8{ 30, 27, 31 }, [_]u64{ 0xbf58476d1ce4e5b9, 0x94d049bb133111eb, 0 }) |shift, mul| {
            e.buf.bytes(&.{ 0x4c, 0x89, 0xca });
            e.buf.bytes(&.{ 0x48, 0xc1, 0xea, shift });
            e.buf.bytes(&.{ 0x49, 0x31, 0xd1 });
            if (mul != 0) {
                e.buf.bytes(&.{ 0x48, 0xba });
                e.buf.u64le(mul);
                e.buf.bytes(&.{ 0x4c, 0x0f, 0xaf, 0xca });
            }
        }
        e.buf.bytes(&.{ 0x4c, 0x8b, 0x81 });
        e.buf.u32le(cap_off);
        e.buf.bytes(&.{ 0x49, 0xff, 0xc8 });
        e.buf.bytes(&.{ 0x4d, 0x21, 0xc1 });
        e.buf.bytes(&.{ 0x48, 0x8b, 0x91 });
        e.buf.u32le(entries_off);
        e.bind(loop_label);
        e.buf.bytes(&.{ 0x4d, 0x89, 0xca });
        e.buf.bytes(&.{ 0x49, 0xc1, 0xe2, 5 });
        e.buf.bytes(&.{ 0x49, 0x01, 0xd2 });
        e.buf.bytes(&.{ 0x41, 0x80, 0x7a, @truncate(used_off), 0 });
        e.jmpCond(0, empty_label);
        e.buf.bytes(&.{ 0x49, 0x3b, 0x02 });
        e.jmpCond(0, found_label);
        e.buf.bytes(&.{ 0x49, 0xff, 0xc1 });
        e.buf.bytes(&.{ 0x4d, 0x21, 0xc1 });
        e.jmp(loop_label);
        e.bind(found_label);
        if (is_set) {
            e.buf.bytes(&.{ 0x49, 0x89, 0x72, @truncate(val_off) });
            e.buf.bytes(&.{ 0x49, 0x89, 0x7a, @truncate(val_off + 8) });
            e.jmp(after_label);
        } else {
            e.buf.bytes(&.{ 0x49, 0x8b, 0x42, @truncate(val_off) });
            e.buf.bytes(&.{ 0x49, 0x8b, 0x72, @truncate(val_off + 8) });
            e.jmp(store_label);
        }
        e.bind(empty_label);
        if (is_set) {
            e.buf.bytes(&.{ 0x4c, 0x8b, 0x99 });
            e.buf.u32le(count_off);
            e.buf.bytes(&.{ 0x49, 0x81, 0xfb });
            e.buf.u32le(@intCast(wasm.TABLE_SPARSE_ENTRY_MAX));
            e.jmpCond(3, fallback_label);
            e.buf.bytes(&.{ 0x4c, 0x89, 0xda });
            e.buf.bytes(&.{ 0x48, 0xff, 0xc2 });
            e.buf.bytes(&.{ 0x48, 0x6b, 0xd2, 10 });
            e.buf.bytes(&.{ 0x4c, 0x8b, 0x99 });
            e.buf.u32le(cap_off);
            e.buf.bytes(&.{ 0x4d, 0x6b, 0xdb, 7 });
            e.buf.bytes(&.{ 0x4c, 0x39, 0xda });
            e.jmpCond(5, fallback_label);
            e.buf.bytes(&.{ 0x41, 0xc6, 0x42, @truncate(used_off), 1 });
            e.buf.bytes(&.{ 0x49, 0x89, 0x02 });
            e.buf.bytes(&.{ 0x49, 0x89, 0x72, @truncate(val_off) });
            e.buf.bytes(&.{ 0x49, 0x89, 0x7a, @truncate(val_off + 8) });
            e.buf.bytes(&.{ 0x48, 0xff, 0x81 });
            e.buf.u32le(count_off);
            e.jmp(after_label);
        } else {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x81 });
            e.buf.u32le(fill_off);
            e.buf.bytes(&.{ 0x48, 0x8b, 0xb1 });
            e.buf.u32le(fill_off + 8);
            e.jmp(store_label);
        }
        e.bind(dense_label);
        e.buf.bytes(&.{ 0x49, 0x8b, 0x8c, 0x24 });
        e.buf.u32le(inst_off);
        e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
        e.buf.u32le(tdata_off);
        e.buf.bytes(&.{ 0x48, 0x8b, 0x89 });
        e.buf.u32le(tbl * 8);
        e.buf.bytes(&.{ 0x48, 0xc1, 0xe0, 4 });
        e.buf.bytes(&.{ 0x48, 0x01, 0xc1 });
        if (is_set) {
            e.buf.bytes(&.{ 0x48, 0x89, 0x31 });
            e.buf.bytes(&.{ 0x48, 0x89, 0x79, 8 });
            e.jmp(after_label);
        } else {
            e.buf.bytes(&.{ 0x48, 0x8b, 0x01 });
            e.buf.bytes(&.{ 0x48, 0x8b, 0x71, 8 });
            e.jmp(store_label);
        }
        if (!is_set) {
            e.bind(store_label);
            e.storeSlot(sp - 1);
            e.buf.bytes(&.{ 0x48, 0x89, 0xf0 });
            e.storeSlotHi(sp - 1);
            e.jmp(after_label);
        }
        e.bind(fallback_label);
        e.genericSeq(pc, sp);
        e.jmp(after_label);
        e.bind(trap_label);
        e.trap(wasm.TRAP_OOB | TRAP_VARIANT_TABLE);
        e.bind(after_label);
        return true;
    }
    e.loadSlot(9, if (is_set) sp - 2 else sp - 1);
    if (!is64) e.buf.word(0x2a0903e9);
    if (is_set) {
        e.loadSlot(0, sp - 1);
        e.loadSlotHi(1, sp - 1);
    }
    e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
    e.buf.word(0xf9400000 | ((tlen_off / 8) << 10) | (10 << 5) | 11);
    if (tbl <= 4095) {
        e.buf.word(0xf9400000 | (tbl << 10) | (11 << 5) | 11);
    } else {
        e.constReg(15, tbl * 8);
        e.buf.word(0x8b0f016b);
        e.buf.word(0xf940016b);
    }
    e.buf.word(0xeb0b013f);
    e.jmpCond(3, trap_label);
    e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
    e.buf.word(0xf9400000 | ((sparse_off / 8) << 10) | (10 << 5) | 10);
    e.addFixup(e.buf.len, dense_label, 2);
    e.buf.word(0xb400000a);
    if (tbl <= 4095) {
        e.buf.word(0xf9400000 | (tbl << 10) | (10 << 5) | 10);
    } else {
        e.constReg(15, tbl * 8);
        e.buf.word(0x8b0f014a);
        e.buf.word(0xf940014a);
    }
    e.addFixup(e.buf.len, dense_label, 2);
    e.buf.word(0xb400000a);
    e.buf.word(0xf9400000 | ((cap_off / 8) << 10) | (10 << 5) | 11);
    e.addFixup(e.buf.len, cap0_label, 2);
    e.buf.word(0xb400000b);
    if (is_set) {
        const notfill_label = e.newLabel();
        e.buf.word(0xf9400000 | ((fill_off / 8) << 10) | (10 << 5) | 11);
        e.buf.word(0xeb0b001f);
        e.jmpCond(1, notfill_label);
        e.buf.word(0xf9400000 | (((fill_off + 8) / 8) << 10) | (10 << 5) | 11);
        e.buf.word(0xeb0b003f);
        e.jmpCond(0, fallback_label);
        e.bind(notfill_label);
    }
    e.constReg(15, 0x9e3779b97f4a7c15);
    e.buf.word(0x8b0f012d);
    for ([_]u32{ 30, 27, 31 }, [_]u64{ 0xbf58476d1ce4e5b9, 0x94d049bb133111eb, 0 }) |shift, mul| {
        e.buf.word(0xd3400000 | (shift << 16) | (63 << 10) | (13 << 5) | 15);
        e.buf.word(0xca0f01ad);
        if (mul != 0) {
            e.constReg(15, mul);
            e.buf.word(0x9b0f7dad);
        }
    }
    e.buf.word(0xf9400000 | ((cap_off / 8) << 10) | (10 << 5) | 12);
    e.buf.word(0xd100058c);
    e.buf.word(0x8a0c01ad);
    e.buf.word(0xf9400000 | ((entries_off / 8) << 10) | (10 << 5) | 11);
    e.bind(loop_label);
    e.buf.word(0xd3400000 | (59 << 16) | (58 << 10) | (13 << 5) | 14);
    e.buf.word(0x8b0b01ce);
    e.buf.word(0x39400000 | (used_off << 10) | (14 << 5) | 15);
    e.addFixup(e.buf.len, empty_label, 2);
    e.buf.word(0x3400000f);
    e.buf.word(0xf94001cf);
    e.buf.word(0xeb0f013f);
    e.jmpCond(0, found_label);
    e.buf.word(0x910005ad);
    e.buf.word(0x8a0c01ad);
    e.jmp(loop_label);
    e.bind(found_label);
    if (is_set) {
        e.buf.word(0xf9000000 | ((val_off / 8) << 10) | (14 << 5) | 0);
        e.buf.word(0xf9000000 | (((val_off + 8) / 8) << 10) | (14 << 5) | 1);
        e.jmp(after_label);
    } else {
        e.buf.word(0xf9400000 | ((val_off / 8) << 10) | (14 << 5) | 0);
        e.buf.word(0xf9400000 | (((val_off + 8) / 8) << 10) | (14 << 5) | 1);
        e.jmp(store_label);
    }
    e.bind(empty_label);
    if (is_set) {
        e.buf.word(0xf9400000 | ((count_off / 8) << 10) | (10 << 5) | 15);
        e.constReg(11, wasm.TABLE_SPARSE_ENTRY_MAX);
        e.buf.word(0xeb0b01ff);
        e.jmpCond(3, fallback_label);
        e.buf.word(0x910007eb);
        e.constReg(13, 10);
        e.buf.word(0x9b0d7d6b);
        e.buf.word(0xf9400000 | ((cap_off / 8) << 10) | (10 << 5) | 13);
        e.constReg(15, 7);
        e.buf.word(0x9b0f7dad);
        e.buf.word(0xeb0d017f);
        e.jmpCond(5, fallback_label);
        e.buf.word(0x5280002f);
        e.buf.word(0x39000000 | (used_off << 10) | (14 << 5) | 15);
        e.buf.word(0xf90001c9);
        e.buf.word(0xf9000000 | ((val_off / 8) << 10) | (14 << 5) | 0);
        e.buf.word(0xf9000000 | (((val_off + 8) / 8) << 10) | (14 << 5) | 1);
        e.buf.word(0xf9400000 | ((count_off / 8) << 10) | (10 << 5) | 15);
        e.buf.word(0x910007ef);
        e.buf.word(0xf9000000 | ((count_off / 8) << 10) | (10 << 5) | 15);
        e.jmp(after_label);
    } else {
        e.buf.word(0xf9400000 | ((fill_off / 8) << 10) | (10 << 5) | 0);
        e.buf.word(0xf9400000 | (((fill_off + 8) / 8) << 10) | (10 << 5) | 1);
        e.jmp(store_label);
    }
    e.bind(dense_label);
    e.buf.word(0xf9400000 | ((inst_off / 8) << 10) | (20 << 5) | 10);
    e.buf.word(0xf9400000 | ((tdata_off / 8) << 10) | (10 << 5) | 10);
    if (tbl <= 4095) {
        e.buf.word(0xf9400000 | (tbl << 10) | (10 << 5) | 10);
    } else {
        e.constReg(15, tbl * 8);
        e.buf.word(0x8b0f014a);
        e.buf.word(0xf940014a);
    }
    e.buf.word(0xd3400000 | (60 << 16) | (59 << 10) | (9 << 5) | 9);
    e.buf.word(0x8b09014a);
    if (is_set) {
        e.buf.word(0xf9000140);
        e.buf.word(0xf9000541);
        e.jmp(after_label);
    } else {
        e.buf.word(0xf9400140);
        e.buf.word(0xf9400541);
        e.jmp(store_label);
    }
    if (!is_set) {
        e.bind(store_label);
        e.storeSlot(sp - 1);
        e.buf.word(0xaa0103e0);
        e.storeSlotHi(sp - 1);
        e.jmp(after_label);
    }
    e.bind(fallback_label);
    e.genericSeq(pc, sp);
    e.jmp(after_label);
    e.bind(trap_label);
    e.trap(wasm.TRAP_OOB | TRAP_VARIANT_TABLE);
    e.bind(after_label);
    return true;
}

fn emitOsrDispatch(e: *Emitter, pcs: [*]const u32, sps: [*]const u32, labels: [*]const u32, lo: u32, hi: u32, fail: u32) void {
    if (e.buf.failed) return;
    if (lo >= hi) {
        e.jmp(fail);
        return;
    }
    if (hi - lo == 1) {
        e.cmpEnvU32(@offsetOf(Env, "osr_pc"), pcs[lo]);
        e.jmpCond(1, fail);
        e.cmpEnvU32(@offsetOf(Env, "osr_sp"), sps[lo]);
        e.jmpCond(1, fail);
        e.jmp(labels[lo]);
        return;
    }
    const mid = lo + (hi - lo) / 2;
    const left_label = e.newLabel();
    const right_label = e.newLabel();
    e.cmpEnvU32(@offsetOf(Env, "osr_pc"), pcs[mid]);
    e.jmpCond(2, left_label);
    e.jmpCond(5, right_label);
    e.cmpEnvU32(@offsetOf(Env, "osr_sp"), sps[mid]);
    e.jmpCond(1, fail);
    e.jmp(labels[mid]);
    e.bind(left_label);
    emitOsrDispatch(e, pcs, sps, labels, lo, mid, fail);
    e.bind(right_label);
    emitOsrDispatch(e, pcs, sps, labels, mid + 1, hi, fail);
}

fn compileFunc(m: *wasm.Module, func_idx: u32, out_code: *?[*]u8, out_len: *usize, out_features: *u8, out_meta: *WasmJitMeta) bool {
    out_code.* = null;
    out_len.* = 0;
    out_features.* = 0;
    out_meta.* = .{};
    if (m.funcs == null or func_idx >= m.nfuncs) return false;
    const func = &m.funcs.?[func_idx];
    if (!eligible(m, func)) return false;
    const ft = m.types.?[func.type_idx];
    var e = Emitter{ .arch = hostArch(), .win64 = is_windows_x64 };
    defer {
        c.free(e.labels);
        c.free(e.fixups);
    }
    e.hi_base = func.max_stack + 64;
    e.epi = e.newLabel();
    e.osr_dispatch = e.newLabel();
    const osr_cap: u32 = if (func.ncode == 0) 1 else func.ncode;
    const osr_pcs = wasm.allocArray(u32, osr_cap) orelse return false;
    defer c.free(osr_pcs);
    const osr_sps = wasm.allocArray(u32, osr_cap) orelse return false;
    defer c.free(osr_sps);
    const osr_labels = wasm.allocArray(u32, osr_cap) orelse return false;
    defer c.free(osr_labels);
    var nosr: u32 = 0;
    const catch_labels = wasm.allocArray(u32, if (func.ncode == 0) 1 else func.ncode) orelse return false;
    defer c.free(catch_labels);
    for (0..func.ncode) |i| catch_labels[i] = 0xffffffff;
    const catch_pcs_buf = wasm.allocArray(u32, if (func.ncode == 0) 1 else func.ncode) orelse return false;
    defer c.free(catch_pcs_buf);
    var ncatch_pcs: u32 = 0;
    {
        var i: u32 = 0;
        while (i < func.ncode) : (i += 1) {
            if (func.code.?[i].op == 0x07 or func.code.?[i].op == 0x19) {
                catch_labels[i] = e.newLabel();
                catch_pcs_buf[ncatch_pcs] = i;
                ncatch_pcs += 1;
            }
        }
    }
    const catch_pcs = catch_pcs_buf[0..ncatch_pcs];
    e.prologue(ft.nparams, func.nlocals);
    e.fuelCheckAmount(@min(@max(func.ncode, 16), 4096));
    const ctrls = wasm.allocArray(Ctrl, 256) orelse return false;
    defer c.free(ctrls);
    var nctrl: u32 = 0;
    var active_handlers: u32 = 0;
    var sp: u32 = 0;
    const code = func.code.?;
    var pc: u32 = 0;
    while (pc < func.ncode) : (pc += 1) {
        const ins = code[pc];
        const op = ins.op;
        const throwing = op >= 0xfe0000 or op == 0x08 or op == 0x09 or op == 0x0a or op == 0x10 or op == 0x11 or op == 0x12 or op == 0x13 or op == 0x14 or op == 0x15 or op == 0x25 or op == 0x26 or (op >= 0xfb0000 and op != 0xfb0018 and op != 0xfb0019) or op >= 0xfc0008;
        if (throwing and active_handlers > 0) {
            e.exc_label = e.newLabel();
            e.ok_label = e.newLabel();
        } else {
            e.exc_label = 0xffffffff;
        }
        const exc_label = e.exc_label;
        if (pc > 0 and pc % 4096 == 0) e.fuelCheckAmount(4096);
        switch (op) {
            0x00 => e.trap(wasm.TRAP_UNREACHABLE),
            0x01 => {},
            0x02, 0x03, 0x06, 0x1f => {
                if (nctrl >= 256) {
                    e.buf.failed = true;
                    break;
                }
                const nparams: u32 = @as(u32, @truncate(ins.a));
                if (sp < nparams) sp = nparams;
                var delegate: i32 = -1;
                if (op == 0x06 and ins.end_idx < func.ncode and code[ins.end_idx].op == 0x18) {
                    delegate = @intCast(code[ins.end_idx].a);
                }
                ctrls[nctrl] = .{ .op = op, .arity = @truncate(ins.b), .nparams = nparams, .base = sp - nparams, .else_label = e.newLabel(), .end_label = e.newLabel(), .loop_label = e.newLabel(), .pool_off = @truncate(ins.e), .ncatch = @truncate(ins.f), .delegate = delegate, .try_pc = pc };
                if (op == 0x06 or op == 0x1f) active_handlers += 1;
                if (op == 0x03) {
                    e.bind(ctrls[nctrl].loop_label);
                    e.fuelCheck();
                    osr_pcs[nosr] = pc + 1;
                    osr_sps[nosr] = sp;
                    osr_labels[nosr] = ctrls[nctrl].loop_label;
                    nosr += 1;
                }
                nctrl += 1;
            },
            0x04 => {
                if (nctrl >= 256) {
                    e.buf.failed = true;
                    break;
                }
                const nparams: u32 = @as(u32, @truncate(ins.a));
                if (sp < nparams + 1) sp = nparams + 1;
                e.loadSlot(2, sp - 1);
                sp -= 1;
                ctrls[nctrl] = .{ .op = op, .arity = @truncate(ins.b), .nparams = nparams, .base = sp - nparams, .else_label = e.newLabel(), .end_label = e.newLabel(), .loop_label = e.newLabel() };
                nctrl += 1;
                e.testCZero();
                e.jmpCond(0, ctrls[nctrl - 1].else_label);
            },
            0x05 => {
                if (nctrl == 0) {
                    e.buf.failed = true;
                    break;
                }
                const fr = ctrls[nctrl - 1];
                e.copySlots(fr.base, if (sp >= fr.arity) sp - fr.arity else 0, fr.arity);
                e.jmp(fr.end_label);
                e.bind(fr.else_label);
                ctrls[nctrl - 1].has_else = true;
                sp = fr.base + fr.nparams;
            },
            0x07, 0x19 => {
                if (nctrl == 0) {
                    e.buf.failed = true;
                    break;
                }
                const fr = ctrls[nctrl - 1];
                e.copySlots(fr.base, if (sp >= fr.arity) sp - fr.arity else 0, fr.arity);
                e.jmp(fr.end_label);
                e.bind(catch_labels[pc]);
                if (!ctrls[nctrl - 1].in_catch and (ctrls[nctrl - 1].op == 0x06 or ctrls[nctrl - 1].op == 0x1f) and active_handlers > 0) active_handlers -= 1;
                ctrls[nctrl - 1].in_catch = true;
                if (op == 0x07) {
                    const tt = m.types.?[m.tags.?[@as(u32, @truncate(ins.a))].type_idx];
                    sp = fr.base + tt.nparams;
                } else {
                    sp = fr.base;
                }
            },
            0x08 => {
                const tt = m.types.?[m.tags.?[@as(u32, @truncate(ins.a))].type_idx];
                if (sp < tt.nparams) sp = tt.nparams;
                e.throwSeq(0, ins.a, null, sp - tt.nparams, tt.nparams);
                sp -= tt.nparams;
            },
            0x09 => {
                const depth: u32 = @as(u32, @truncate(ins.a));
                if (depth >= nctrl) {
                    e.buf.failed = true;
                    break;
                }
                const handler_idx: i32 = @as(i32, @intCast(nctrl - 1 - depth));
                e.throwSeq(2, @intCast(handler_idx), null, 0, 0);
            },
            0x0a => {
                if (sp < 1) sp = 1;
                e.throwSeq(1, null, sp - 1, 0, 0);
                sp -= 1;
            },
            0x0b, 0x18 => {
                if (nctrl == 0) {
                    if (sp < ft.nresults) sp = ft.nresults;
                    e.copySlots(0, sp - ft.nresults, ft.nresults);
                    e.jmp(e.epi);
                } else {
                    const fr = ctrls[nctrl - 1];
                    if (fr.op == 0x04 and !fr.has_else) e.bind(fr.else_label);
                    e.copySlots(fr.base, if (sp >= fr.arity) sp - fr.arity else 0, fr.arity);
                    e.bind(fr.end_label);
                    sp = fr.base + fr.arity;
                    if ((fr.op == 0x06 or fr.op == 0x1f) and !fr.in_catch and active_handlers > 0) active_handlers -= 1;
                    nctrl -= 1;
                }
            },
            0x0c => {
                const depth: u32 = @as(u32, @truncate(ins.a));
                if (depth > nctrl) {
                    e.buf.failed = true;
                    break;
                }
                if (depth == nctrl) {
                    if (sp < ft.nresults) sp = ft.nresults;
                    e.copySlots(0, sp - ft.nresults, ft.nresults);
                    e.jmp(e.epi);
                    sp = ft.nresults;
                } else {
                    const fr = ctrls[nctrl - 1 - depth];
                    const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                    e.copySlots(fr.base, if (sp >= arity) sp - arity else 0, arity);
                    e.jmp(if (fr.op == 0x03) fr.loop_label else fr.end_label);
                    sp = fr.base + arity;
                }
            },
            0x0d => {
                if (sp < 1) sp = 1;
                e.loadSlot(2, sp - 1);
                sp -= 1;
                const depth: u32 = @as(u32, @truncate(ins.a));
                if (depth > nctrl) {
                    e.buf.failed = true;
                    break;
                }
                const skip = e.newLabel();
                e.testCZero();
                e.jmpCond(0, skip);
                if (depth == nctrl) {
                    const arity = ft.nresults;
                    e.copySlots(0, if (sp >= arity) sp - arity else 0, arity);
                    e.jmp(e.epi);
                } else {
                    const fr = ctrls[nctrl - 1 - depth];
                    const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                    e.copySlots(fr.base, if (sp >= arity) sp - arity else 0, arity);
                    e.jmp(if (fr.op == 0x03) fr.loop_label else fr.end_label);
                }
                e.bind(skip);
            },
            0x0e => {
                if (sp < 1) sp = 1;
                const idx_slot = sp - 1;
                sp -= 1;
                if (e.arch == 1) {
                    e.loadSlot(1, idx_slot);
                } else if (idx_slot <= 2047) {
                    e.buf.word(0xb9400000 | ((idx_slot * 2) << 10) | (19 << 5) | 10);
                } else {
                    e.loadSlot(0, idx_slot);
                    e.buf.word(0x2a0003ea);
                }
                const ntargets: u32 = @truncate(ins.b);
                var trampolines: [1024]u32 = undefined;
                if (ntargets > 1023) {
                    e.buf.failed = true;
                    break;
                }
                var i: u32 = 0;
                while (i <= ntargets) : (i += 1) trampolines[i] = e.newLabel();
                i = 0;
                while (i < ntargets) : (i += 1) {
                    if (e.arch == 1) {
                        e.buf.bytes(&.{ 0x48, 0x81, 0xf9 });
                        e.buf.u32le(i);
                    } else if (i <= 4095) {
                        e.buf.word(0xf1000000 | (i << 10) | (10 << 5) | 31);
                    } else {
                        e.constReg(11, i);
                        e.buf.word(0xeb0b015f);
                    }
                    e.jmpCond(0, trampolines[i]);
                }
                e.jmp(trampolines[ntargets]);
                i = 0;
                while (i <= ntargets) : (i += 1) {
                    const depth: u32 = if (i < ntargets) func.pool.?[@truncate(ins.a + i)] else @truncate(ins.d);
                    e.bind(trampolines[i]);
                    if (depth > nctrl) {
                        e.buf.failed = true;
                        break;
                    }
                    if (depth == nctrl) {
                        const arity = ft.nresults;
                        e.copySlots(0, if (sp >= arity) sp - arity else 0, arity);
                        e.jmp(e.epi);
                    } else {
                        const fr = ctrls[nctrl - 1 - depth];
                        const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                        e.copySlots(fr.base, if (sp >= arity) sp - arity else 0, arity);
                        e.jmp(if (fr.op == 0x03) fr.loop_label else fr.end_label);
                    }
                }
                if (e.buf.failed) break;
                const def_depth: u32 = @truncate(ins.d);
                if (def_depth == nctrl) {
                    sp = ft.nresults;
                } else {
                    const def_fr = ctrls[nctrl - 1 - def_depth];
                    sp = def_fr.base + (if (def_fr.op == 0x03) def_fr.nparams else def_fr.arity);
                }
            },
            0x0f => {
                if (sp < ft.nresults) sp = ft.nresults;
                e.copySlots(0, sp - ft.nresults, ft.nresults);
                e.jmp(e.epi);
                sp = ft.nresults;
            },
            0x10, 0x12 => {
                const callee = m.types.?[m.funcs.?[@as(u32, @truncate(ins.a))].type_idx];
                if (sp < callee.nparams) sp = callee.nparams;
                const args_slot = sp - callee.nparams;
                e.callSeq(0, ins.a, args_slot, 0, 0, false);
                if (op == 0x12) {
                    e.copySlots(0, args_slot, callee.nresults);
                    e.jmp(e.epi);
                    sp = callee.nresults;
                } else {
                    sp = args_slot + callee.nresults;
                }
            },
            0x11, 0x13 => {
                const callee = m.types.?[@as(u32, @truncate(ins.a))];
                if (sp < callee.nparams + 1) sp = callee.nparams + 1;
                const elem_slot = sp - 1;
                const args_slot = sp - 1 - callee.nparams;
                e.callSeq(1, ins.a | (ins.b << 32), args_slot, elem_slot, 0, false);
                if (op == 0x13) {
                    e.copySlots(0, args_slot, callee.nresults);
                    e.jmp(e.epi);
                    sp = callee.nresults;
                } else {
                    sp = args_slot + callee.nresults;
                }
            },
            0x14, 0x15 => {
                const callee = m.types.?[@as(u32, @truncate(ins.a))];
                if (sp < callee.nparams + 1) sp = callee.nparams + 1;
                const ref_slot = sp - 1;
                const args_slot = sp - 1 - callee.nparams;
                e.callSeq(3, ins.a, args_slot, ref_slot, 0, false);
                if (op == 0x15) {
                    e.copySlots(0, args_slot, callee.nresults);
                    e.jmp(e.epi);
                    sp = callee.nresults;
                } else {
                    sp = args_slot + callee.nresults;
                }
            },
            0x1a => {
                if (sp > 0) sp -= 1;
            },
            0x1b, 0x1c => {
                if (sp < 3) sp = 3;
                e.selectOp(sp - 3, sp - 3, sp - 2, sp - 1);
                sp -= 2;
            },
            0x20 => {
                e.loadLocal(@as(u32, @truncate(ins.a)));
                e.storeSlot(sp);
                e.loadLocalHi(@as(u32, @truncate(ins.a)));
                e.storeSlotHi(sp);
                sp += 1;
            },
            0x21 => {
                if (sp < 1) sp = 1;
                e.loadSlot(0, sp - 1);
                e.storeLocal(@as(u32, @truncate(ins.a)));
                e.loadSlotHi(0, sp - 1);
                e.storeLocalHi(@as(u32, @truncate(ins.a)));
                sp -= 1;
            },
            0x22 => {
                if (sp < 1) sp = 1;
                e.loadSlot(0, sp - 1);
                e.storeLocal(@as(u32, @truncate(ins.a)));
                e.loadSlotHi(0, sp - 1);
                e.storeLocalHi(@as(u32, @truncate(ins.a)));
            },
            0x23 => {
                const gt = m.globals.?[@as(u32, @truncate(ins.a))].type;
                e.globalGet(sp, @as(u32, @truncate(ins.a)), gt == wasm.VT_I32 or gt == wasm.VT_F32);
                sp += 1;
            },
            0x24 => {
                if (sp < 1) sp = 1;
                e.globalSet(sp - 1, @as(u32, @truncate(ins.a)));
                sp -= 1;
            },
            0x25, 0x26 => {
                if (op == 0x25 and sp < 1) sp = 1;
                if (op == 0x26 and sp < 2) sp = 2;
                if (!emitTableGetSet(&e, m, ins, pc, sp)) e.genericSeq(pc, sp);
                if (op == 0x26) sp -= 2;
            },
            0x28...0x3e => {
                var size: u32 = 0;
                var is_store = false;
                var signed = false;
                var is32 = false;
                memOpInfo(op, &size, &is_store, &signed, &is32);
                if (is_store) {
                    if (sp < 2) sp = 2;
                    emitMem(&e, op, ins.b, sp - 2, sp - 1, 0, m.mems.?[0].memory64);
                    sp -= 2;
                } else {
                    if (sp < 1) sp = 1;
                    emitMem(&e, op, ins.b, sp - 1, 0, sp - 1, m.mems.?[0].memory64);
                }
            },
            0x3f => {
                e.memSize(sp, !m.mems.?[0].memory64);
                sp += 1;
            },
            0x40 => {
                if (sp < 1) sp = 1;
                e.fuelCheckSlotPages(sp - 1, m.mems.?[0].memory64);
                e.callSeq(2, 0, sp - 1, 0, sp - 1, !m.mems.?[0].memory64);
            },
            0x41, 0x43 => {
                e.constA(ins.a & 0xffffffff, true);
                e.storeSlot(sp);
                e.zeroSlotHi(sp);
                sp += 1;
            },
            0x42, 0x44 => {
                e.constA(ins.a, false);
                e.storeSlot(sp);
                e.zeroSlotHi(sp);
                sp += 1;
            },
            0x45...0xc4, 0xfc0000...0xfc0007 => {
                if (isUnaryOp(op) or op >= 0xfc0000) {
                    if (sp < 1) sp = 1;
                    emitNumeric(&e, op, sp - 1, 0, sp - 1);
                } else {
                    if (sp < 2) sp = 2;
                    emitNumeric(&e, op, sp - 2, sp - 1, sp - 2);
                    sp -= 1;
                }
            },
            0xd0 => {
                e.constA(0xffffffffffffffff, false);
                e.storeSlot(sp);
                e.zeroSlotHi(sp);
                sp += 1;
            },
            0xd1 => {
                if (sp < 1) sp = 1;
                e.loadSlot(0, sp - 1);
                if (e.arch == 1) {
                    e.buf.bytes(&.{ 0x48, 0x83, 0xf8, 0xff, 0x0f, 0x94, 0xc0, 0x0f, 0xb6, 0xc0 });
                } else {
                    e.buf.word(0x92800009);
                    e.buf.word(0xeb09001f);
                    armCset(&e, 0);
                }
                e.storeSlot(sp - 1);
                e.zeroSlotHi(sp - 1);
            },
            0xd2 => {
                e.constA(wasm.funcRefBits(ins.a), false);
                e.storeSlot(sp);
                e.zeroSlotHi(sp);
                sp += 1;
            },
            0xfb0018, 0xfb0019 => {
                if (sp < 1) sp = 1;
                emitCastCheck(&e, m, @truncate(ins.f), @intCast(@as(i64, @bitCast(ins.e))), ins.d & 2 != 0, sp - 1, sp);
                const depth: u32 = @as(u32, @truncate(ins.a));
                if (depth > nctrl) {
                    e.buf.failed = true;
                    break;
                }
                const skip = e.newLabel();
                e.loadSlot(2, sp);
                e.testCZero();
                if (op == 0xfb0018) {
                    e.jmpCond(0, skip);
                } else {
                    e.jmpCond(1, skip);
                }
                if (depth == nctrl) {
                    const arity = ft.nresults;
                    if (sp < arity) sp = arity;
                    e.copySlots(0, sp - arity, arity);
                    e.jmp(e.epi);
                } else {
                    const fr = ctrls[nctrl - 1 - depth];
                    const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                    if (sp < arity) sp = arity;
                    e.copySlots(fr.base, sp - arity, arity);
                    e.jmp(if (fr.op == 0x03) fr.loop_label else fr.end_label);
                }
                e.bind(skip);
            },
            else => {
                const eff: ?StackEffect = if (op >= 0xfb0000 and op < 0xfc0000)
                    gcEffect(m, ins)
                else if (op >= 0xfc0000 and op < 0xfd0000)
                    miscEffect(ins)
                else if (op >= 0xfe0000)
                    atomicEffect(ins)
                else if (op >= 0xfd0000)
                    simdEffect(op & 0xffff)
                else
                    null;
                if (eff == null) {
                    e.buf.failed = true;
                    break;
                }
                const ef = eff.?;
                if (sp < ef.pops) sp = ef.pops;
                const native_done = blk: {
                    if (op >= 0xfe0000) {
                        if (m.nmems == 0 or ins.e >= m.nmems) break :blk false;
                        const mem_idx: u32 = @truncate(ins.e);
                        const addr64 = m.mems.?[mem_idx].memory64;
                        if (e.arch == 1) break :blk emitAtomicX86(&e, ins, sp, addr64, mem_idx) or emitWaitFast(&e, ins, sp, addr64, mem_idx, m.mems.?[mem_idx].shared);
                        break :blk emitAtomicArm(&e, ins, sp, addr64, mem_idx) or emitWaitFast(&e, ins, sp, addr64, mem_idx, m.mems.?[mem_idx].shared);
                    }
                    if (op >= 0xfd0000) break :blk emitSimdNative(&e, m, ins, sp);
                    if (op >= 0xfb0000 and op < 0xfc0000) break :blk emitGcNative(&e, m, ins, sp);
                    if (op >= 0xfc0000 and op < 0xfd0000) break :blk emitMiscNative(&e, m, ins, pc, sp);
                    break :blk false;
                };
                if (native_done) {
                    sp = sp - ef.pops + ef.pushes;
                } else {
                    e.genericSeq(pc, sp);
                    sp = sp - ef.pops + ef.pushes;
                }
            },
        }
        if (sp > func.max_stack + 32) e.buf.failed = true;
        if (exc_label != 0xffffffff and !e.buf.failed) {
            const after_label = e.newLabel();
            e.jmp(after_label);
            e.bind(exc_label);
            if (op == 0x09) {
                const depth: u32 = @as(u32, @truncate(ins.a));
                const handler_idx: i32 = @as(i32, @intCast(nctrl - 1 - depth));
                emitDispatchRange(&e, m, func, ctrls, nctrl, catch_labels, catch_pcs, handler_idx, -1);
            } else {
                emitDispatchRange(&e, m, func, ctrls, nctrl, catch_labels, catch_pcs, @intCast(nctrl), -1);
            }
            e.bind(after_label);
            e.exc_label = 0xffffffff;
        }
        if (e.buf.failed) break;
    }
    e.epilogue();
    {
        e.bind(e.osr_dispatch);
        const osr_fail = e.newLabel();
        var osr_sorted = true;
        var oi: u32 = 1;
        while (oi < nosr) : (oi += 1) {
            if (osr_pcs[oi] <= osr_pcs[oi - 1]) osr_sorted = false;
        }
        if (osr_sorted) {
            emitOsrDispatch(&e, osr_pcs, osr_sps, osr_labels, 0, nosr, osr_fail);
        } else {
            oi = 0;
            while (oi < nosr) : (oi += 1) {
                const next_label = e.newLabel();
                e.cmpEnvU32(@offsetOf(Env, "osr_pc"), osr_pcs[oi]);
                e.jmpCond(1, next_label);
                e.cmpEnvU32(@offsetOf(Env, "osr_sp"), osr_sps[oi]);
                e.jmpCond(1, osr_fail);
                e.jmp(osr_labels[oi]);
                e.bind(next_label);
            }
        }
        e.bind(osr_fail);
        if (e.arch == 1) {
            e.buf.bytes(&.{ 0x41, 0xc7, 0x84, 0x24 });
            e.buf.u32le(@offsetOf(Env, "trap"));
            e.buf.u32le(0xffffffff);
        } else {
            e.constReg(9, 0xffffffff);
            e.buf.word(0xb9000000 | ((@as(u32, @offsetOf(Env, "trap")) / 4) << 10) | (20 << 5) | 9);
        }
        e.zeroA();
        e.jmp(e.epi);
    }
    if (!e.finish()) {
        c.free(e.buf.data);
        return false;
    }
    out_code.* = e.buf.data;
    out_len.* = e.buf.len;
    out_features.* = e.features;
    out_meta.* = .{ .frame = e.frame, .epi_off = if (e.labels.?[e.epi] >= 0) @intCast(e.labels.?[e.epi]) else 0, .arch = e.arch };
    return true;
}
const CacheEntry = struct {
    hash: u64 = 0,
    func_idx: u32 = 0,
    code: ?[*]u8 = null,
    len: usize = 0,
    last_use: u64 = 0,
    frame: u32 = 0,
    epi_off: u32 = 0,
    valid: bool = false,
    next_free: i32 = -1,
    lru_prev: i32 = -1,
    lru_next: i32 = -1,
};
const Cache = struct {
    entries: ?[*]CacheEntry = null,
    n: usize = 0,
    cap: usize = 0,
    budget: usize = 0,
    bytes: usize = 0,
    hits: u64 = 0,
    misses: u64 = 0,
    evictions: u64 = 0,
    tick: u64 = 0,
    lock: u32 = 0,
    features: u8 = 0,
    index: ?[*]u32 = null,
    index_cap: usize = 0,
    valid_count: usize = 0,
    free_head: i32 = -1,
    lru_head: i32 = -1,
    lru_tail: i32 = -1,
    index_tomb: usize = 0,
    index_salt: u64 = 0,
    index_broken: bool = false,
    index_retry_tick: u64 = 0,
    refs: usize = 0,
    dead: bool = false,
    next: ?*Cache = null,
    id: u64 = 0,
};
var cache_next_id: u64 = 1;
var cache_next_id_lock: u32 = 0;
var cache_id_wrapped: bool = false;
fn cacheIdInUse(id: u64) bool {
    cacheRegistryLock();
    defer cacheRegistryUnlock();
    var i: usize = 0;
    while (i < cache_registry_reg.cap) : (i += 1) {
        var cur = if (cache_registry_reg.dyn) |d| d[i] else cache_registry_reg.static[i];
        while (cur) |node| : (cur = node.next) {
            if (node.id == id) return true;
        }
    }
    return false;
}
fn cacheNewId() u64 {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &cache_next_id_lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
        }
    }
    var id = cache_next_id;
    if (cache_id_wrapped) {
        while (cacheIdInUse(id)) {
            id = if (id == 0xffffffffffffffff) 1 else id + 1;
        }
    }
    if (id == 0xffffffffffffffff) cache_id_wrapped = true;
    cache_next_id = if (id == 0xffffffffffffffff) 1 else id + 1;
    @atomicStore(u32, &cache_next_id_lock, 0, .release);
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
var cache_registry_reg: RegTable(Cache, null) = .{};
var cache_registry_lock: u32 = 0;
fn cacheRegistryLock() void {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &cache_registry_lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
        }
    }
}
fn cacheRegistryUnlock() void {
    @atomicStore(u32, &cache_registry_lock, 0, .release);
}
fn cacheAcquire(cache: ?*const Cache) ?*Cache {
    return cacheAcquireMode(cache, false);
}
fn cacheAcquireMode(cache: ?*const Cache, allow_dead: bool) ?*Cache {
    const ptr = cache orelse return null;
    cacheRegistryLock();
    defer cacheRegistryUnlock();
    var prev: ?*Cache = null;
    var cur = cache_registry_reg.slot(ptr).*;
    while (cur) |cc| : (cur = cc.next) {
        if (cc == ptr) {
            if (cc.dead and !allow_dead) return null;
            if (prev) |pr| {
                pr.next = cc.next;
                cc.next = cache_registry_reg.slot(ptr).*;
                cache_registry_reg.slot(ptr).* = cc;
            }
            cc.refs +|= 1;
            return cc;
        }
        prev = cc;
    }
    return null;
}
fn cacheRetain(cache: *Cache) bool {
    cacheRegistryLock();
    defer cacheRegistryUnlock();
    var prev: ?*Cache = null;
    var cur = cache_registry_reg.slot(cache).*;
    while (cur) |cc| : (cur = cc.next) {
        if (cc == cache) {
            if (cc.dead) return false;
            if (prev) |pr| {
                pr.next = cc.next;
                cc.next = cache_registry_reg.slot(cache).*;
                cache_registry_reg.slot(cache).* = cc;
            }
            cc.refs +|= 1;
            return true;
        }
        prev = cc;
    }
    return false;
}
fn cacheRelease(cache: *Cache) bool {
    var should_free = false;
    cacheRegistryLock();
    if (cache.refs > 0 and cache.refs != ~@as(usize, 0)) cache.refs -= 1;
    if (cache.dead and cache.refs == 0) {
        var prev: ?*Cache = null;
        var cur = cache_registry_reg.slot(cache).*;
        while (cur) |node| : (cur = node.next) {
            if (node == cache) {
                if (prev) |pr| pr.next = node.next else cache_registry_reg.slot(node).* = node.next;
                should_free = true;
                cache_registry_reg.noteRemove();
                break;
            }
            prev = node;
        }
    }
    cacheRegistryUnlock();
    if (should_free) {
        for (0..cache.n) |i| c.free(cache.entries.?[i].code);
        c.free(cache.entries);
        c.free(cache.index);
        c.free(cache);
    }
    return should_free;
}
fn cacheLock(cache: *Cache) void {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &cache.lock, .Xchg, 1, .seq_cst) != 0) {
        spins += 1;
        if (spins > 1000) {
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
            spins = 0;
        }
    }
}
fn cacheUnlock(cache: *Cache) void {
    @atomicStore(u32, &cache.lock, 0, .seq_cst);
}
const CacheStats = extern struct {
    entries: usize = 0,
    bytes: usize = 0,
    budget: usize = 0,
    hits: u64 = 0,
    misses: u64 = 0,
    evictions: u64 = 0,
};
fn entryCost(len: usize) usize {
    return len + 64;
}
fn cacheKeyHash(cache: *const Cache, hash: u64, func_idx: u32) u64 {
    var h = hash ^ cache.index_salt ^ (@as(u64, func_idx) *% 0x9e3779b97f4a7c15);
    h ^= h >> 29;
    h *%= 0xbf58476d1ce4e5b9;
    h ^= h >> 32;
    return h;
}
fn cacheFindIdx(cache: *Cache, hash: u64, func_idx: u32) ?usize {
    if (cache.index_cap > 0) {
        const mask = cache.index_cap - 1;
        var pos: usize = @intCast(cacheKeyHash(cache, hash, func_idx) & @as(u64, @intCast(mask)));
        var steps: usize = 0;
        while (steps < cache.index_cap) : (steps += 1) {
            const v = cache.index.?[pos];
            if (v == 0) return null;
            if (v != 0xffffffff) {
                const idx: usize = v - 1;
                if (idx < cache.n and cache.entries.?[idx].valid and cache.entries.?[idx].hash == hash and cache.entries.?[idx].func_idx == func_idx) return idx;
            }
            pos = (pos + 1) & mask;
        }
    }
    for (0..cache.n) |i| {
        if (cache.entries.?[i].valid and cache.entries.?[i].hash == hash and cache.entries.?[i].func_idx == func_idx) return i;
    }
    return null;
}
fn cacheIndexRebuild(cache: *Cache, new_cap: usize) bool {
    if (new_cap == 0 or (new_cap & (new_cap - 1)) != 0) return false;
    const table = wasm.allocArray(u32, new_cap) orelse return false;
    const mask = new_cap - 1;
    for (0..cache.n) |i| {
        if (!cache.entries.?[i].valid) continue;
        var pos: usize = @intCast(cacheKeyHash(cache, cache.entries.?[i].hash, cache.entries.?[i].func_idx) & @as(u64, @intCast(mask)));
        var steps: usize = 0;
        while (table[pos] != 0) {
            steps += 1;
            if (steps >= new_cap) {
                c.free(table);
                return false;
            }
            pos = (pos + 1) & mask;
        }
        table[pos] = @intCast(i + 1);
    }
    c.free(cache.index);
    cache.index = table;
    cache.index_cap = new_cap;
    cache.index_tomb = 0;
    cache.index_broken = false;
    return true;
}
fn cacheIndexRemove(cache: *Cache, hash: u64, func_idx: u32) void {
    if (cache.index_cap == 0) return;
    const mask = cache.index_cap - 1;
    var pos: usize = @intCast(cacheKeyHash(cache, hash, func_idx) & @as(u64, @intCast(mask)));
    var steps: usize = 0;
    while (steps < cache.index_cap) : (steps += 1) {
        const v = cache.index.?[pos];
        if (v == 0) return;
        if (v != 0xffffffff) {
            const idx: usize = v - 1;
            if (idx < cache.n and cache.entries.?[idx].hash == hash and cache.entries.?[idx].func_idx == func_idx) {
                cache.index.?[pos] = 0xffffffff;
                cache.index_tomb += 1;
                return;
            }
        }
        pos = (pos + 1) & mask;
    }
    c.free(cache.index);
    cache.index = null;
    cache.index_cap = 0;
    cache.index_tomb = 0;
    cache.index_broken = true;
    const delay: u64 = @intCast(@max(@as(usize, 1024), cache.valid_count));
    cache.index_retry_tick = if (cache.tick > 0xffffffffffffffff - delay) 0xffffffffffffffff else cache.tick + delay;
}
fn cacheIndexInsert(cache: *Cache, idx: usize) void {
    if (cache.index_cap == 0) return;
    const mask = cache.index_cap - 1;
    const entry = &cache.entries.?[idx];
    var pos: usize = @intCast(cacheKeyHash(cache, entry.hash, entry.func_idx) & @as(u64, @intCast(mask)));
    var first_tomb: ?usize = null;
    var steps: usize = 0;
    while (steps < cache.index_cap) : (steps += 1) {
        const v = cache.index.?[pos];
        if (v == 0) {
            const at = first_tomb orelse pos;
            if (first_tomb != null) cache.index_tomb -= 1;
            cache.index.?[at] = @intCast(idx + 1);
            return;
        }
        if (v == 0xffffffff and first_tomb == null) first_tomb = pos;
        pos = (pos + 1) & mask;
    }
    c.free(cache.index);
    cache.index = null;
    cache.index_cap = 0;
    cache.index_tomb = 0;
    cache.index_broken = true;
    const delay: u64 = @intCast(@max(@as(usize, 1024), cache.valid_count));
    cache.index_retry_tick = if (cache.tick > 0xffffffffffffffff - delay) 0xffffffffffffffff else cache.tick + delay;
}
fn cacheLruUnlink(cache: *Cache, idx: usize) void {
    const entry = &cache.entries.?[idx];
    if (entry.lru_prev >= 0) cache.entries.?[@intCast(entry.lru_prev)].lru_next = entry.lru_next else cache.lru_head = entry.lru_next;
    if (entry.lru_next >= 0) cache.entries.?[@intCast(entry.lru_next)].lru_prev = entry.lru_prev else cache.lru_tail = entry.lru_prev;
    entry.lru_prev = -1;
    entry.lru_next = -1;
}
fn cacheLruPushTail(cache: *Cache, idx: usize) void {
    const entry = &cache.entries.?[idx];
    entry.lru_prev = cache.lru_tail;
    entry.lru_next = -1;
    if (cache.lru_tail >= 0) cache.entries.?[@intCast(cache.lru_tail)].lru_next = @intCast(idx) else cache.lru_head = @intCast(idx);
    cache.lru_tail = @intCast(idx);
}
fn cacheFreeSlot(cache: *Cache, idx: usize) void {
    const entry = &cache.entries.?[idx];
    cacheIndexRemove(cache, entry.hash, entry.func_idx);
    cacheLruUnlink(cache, idx);
    c.free(entry.code);
    entry.code = null;
    entry.len = 0;
    entry.valid = false;
    entry.next_free = cache.free_head;
    cache.free_head = @intCast(idx);
    cache.valid_count -= 1;
}
fn cacheLookup(cache: *Cache, hash: u64, func_idx: u32) ?*CacheEntry {
    if (cache.tick != 0xffffffffffffffff) cache.tick += 1;
    if (cacheFindIdx(cache, hash, func_idx)) |idx| {
        cacheLruUnlink(cache, idx);
        cacheLruPushTail(cache, idx);
        const entry = &cache.entries.?[idx];
        entry.last_use = cache.tick;
        cache.hits +|= 1;
        return entry;
    }
    cache.misses +|= 1;
    return null;
}
fn cacheLookupCopy(cache: *Cache, hash: u64, func_idx: u32, out_code: *?[*]u8, out_len: *usize, out_meta: *WasmJitMeta) bool {
    cacheLock(cache);
    defer cacheUnlock(cache);
    const entry = cacheLookup(cache, hash, func_idx) orelse return false;
    const copy = wasm.allocArray(u8, entry.len) orelse return false;
    _ = c.memcpy(copy, entry.code.?, entry.len);
    out_code.* = copy;
    out_len.* = entry.len;
    out_meta.* = .{ .frame = entry.frame, .epi_off = entry.epi_off, .arch = hostArch() };
    return true;
}
fn cacheInsert(cache: *Cache, hash: u64, func_idx: u32, code: [*]const u8, len: usize, features: u8, meta: WasmJitMeta) bool {
    cacheLock(cache);
    defer cacheUnlock(cache);
    const ok = cacheInsertLocked(cache, hash, func_idx, code, len, meta);
    if (ok) cache.features |= features;
    return ok;
}
fn cacheInsertLocked(cache: *Cache, hash: u64, func_idx: u32, code: [*]const u8, len: usize, meta: WasmJitMeta) bool {
    if (cache.budget < 64 or len > cache.budget - 64) return false;
    if (cache.n >= 1073741823) return false;
    const dup = cacheFindIdx(cache, hash, func_idx);
    var bytes_after = cache.bytes + entryCost(len);
    if (dup) |d| bytes_after -= entryCost(cache.entries.?[d].len);
    if (dup == null and cache.valid_count >= 1048576 and bytes_after <= cache.budget) return false;
    if (bytes_after > cache.budget) {
        const evictable = cache.bytes - (if (dup) |d| entryCost(cache.entries.?[d].len) else 0);
        if (bytes_after - evictable > cache.budget) return false;
    }
    const copy = wasm.allocArray(u8, len) orelse return false;
    _ = c.memcpy(copy, code, len);
    if (cache.free_head < 0 and dup == null and bytes_after <= cache.budget and cache.n == cache.cap) {
        const ncap = if (cache.cap == 0) 16 else cache.cap * 2;
        cache.entries = wasm.growArray(CacheEntry, cache.entries, ncap) orelse {
            c.free(copy);
            return false;
        };
        cache.cap = ncap;
    }
    const index_retry_due = cache.index_broken and cache.tick != 0xffffffffffffffff and cache.tick >= cache.index_retry_tick;
    if (index_retry_due or (!cache.index_broken and (cache.index_cap == 0 or (cache.valid_count + cache.index_tomb + 1) * 2 >= cache.index_cap))) {
        var need_cap: usize = 64;
        while (need_cap < (cache.valid_count + 1) * 2) need_cap *= 2;
        if (!cacheIndexRebuild(cache, if (cache.index_cap / 4 > need_cap) need_cap else @max(need_cap, cache.index_cap))) {
            cache.index_broken = true;
            const delay: u64 = @intCast(@max(@as(usize, 1024), cache.valid_count));
            cache.index_retry_tick = if (cache.tick > 0xffffffffffffffff - delay) 0xffffffffffffffff else cache.tick + delay;
        }
    }
    if (dup) |d| cacheFreeSlot(cache, d);
    while (bytes_after > cache.budget) {
        const victim = cache.lru_head;
        if (victim < 0) {
            c.free(copy);
            return false;
        }
        bytes_after -= entryCost(cache.entries.?[@intCast(victim)].len);
        cacheFreeSlot(cache, @intCast(victim));
        cache.evictions +|= 1;
    }
    var slot: usize = undefined;
    if (cache.free_head >= 0) {
        slot = @intCast(cache.free_head);
        cache.free_head = cache.entries.?[slot].next_free;
    } else {
        slot = cache.n;
        cache.n += 1;
    }
    if (cache.tick != 0xffffffffffffffff) cache.tick += 1;
    cache.entries.?[slot] = .{ .hash = hash, .func_idx = func_idx, .code = copy, .len = len, .last_use = cache.tick, .frame = meta.frame, .epi_off = meta.epi_off, .valid = true };
    cache.valid_count += 1;
    cacheLruPushTail(cache, slot);
    cache.bytes = bytes_after;
    cacheIndexInsert(cache, slot);
    return true;
}
export fn if_wasm_jit_cache_create(budget_bytes: usize) ?*Cache {
    const cache = abi.create(Cache) orelse return null;
    cache.* = .{};
    cache.budget = if (budget_bytes == 0) 16 * 1024 * 1024 else @min(budget_bytes, comptime if (@sizeOf(usize) >= 8) @as(usize, 1) << 60 else @as(usize, 0x3fffffff));
    cache.id = cacheNewId();
    cache.index_salt = regHashAddr(@intFromPtr(cache)) ^ (cache.id *% 0x9e3779b97f4a7c15);
    cache.refs = 1;
    cacheRegistryLock();
    cache.next = cache_registry_reg.slot(cache).*;
    cache_registry_reg.slot(cache).* = cache;
    cache_registry_reg.noteInsert();
    cacheRegistryUnlock();
    return cache;
}
export fn if_wasm_jit_cache_destroy(cache: ?*Cache) void {
    const ptr = cache orelse return;
    cacheRegistryLock();
    var cur = cache_registry_reg.slot(ptr).*;
    var found: ?*Cache = null;
    while (cur) |cc| : (cur = cc.next) {
        if (cc == ptr) {
            found = cc;
            break;
        }
    }
    const cc = found orelse {
        cacheRegistryUnlock();
        return;
    };
    const claimed = !cc.dead;
    cc.dead = true;
    if (claimed) cc.refs +|= 1;
    cacheRegistryUnlock();
    if (claimed) {
        if (!cacheRelease(cc)) _ = cacheRelease(cc);
    }
}
export fn if_wasm_jit_cache_stats(cache: ?*const Cache, out: ?*CacheStats) void {
    const o = out orelse return;
    const cc = cacheAcquire(cache) orelse {
        o.* = .{};
        return;
    };
    defer _ = cacheRelease(cc);
    cacheLock(cc);
    defer cacheUnlock(cc);
    o.* = .{ .entries = cc.valid_count, .bytes = cc.bytes, .budget = cc.budget, .hits = cc.hits, .misses = cc.misses, .evictions = cc.evictions };
}
fn writeU32(buf: *CodeBuf, v: u32) void {
    buf.u32le(v);
}
fn writeU64(buf: *CodeBuf, v: u64) void {
    buf.u64le(v);
}
export fn if_wasm_jit_cache_serialize(cache: ?*const Cache, out: ?*?[*]u8, len_out: ?*usize) c_int {
    const o = out orelse return wasm.ERR_INVALID;
    o.* = null;
    if (len_out) |l| l.* = 0;
    const cc = cacheAcquire(cache) orelse return wasm.ERR_INVALID;
    defer _ = cacheRelease(cc);
    cacheLock(cc);
    defer cacheUnlock(cc);
    {
        var total: usize = 16;
        for (0..cc.n) |i| {
            const entry = cc.entries.?[i];
            if (!entry.valid) continue;
            if (entry.code == null) return wasm.ERR_INVALID;
            total +|= 32 +| entry.len;
            if (total > 268435456) return wasm.ERR_UNSUPPORTED;
        }
    }
    var buf = CodeBuf{};
    buf.bytes("AMWJ");
    writeU32(&buf, 17);
    buf.byte(hostArch());
    buf.byte(cc.features);
    buf.bytes(&.{ 0, 0 });
    if (cc.valid_count > 1000000) {
        c.free(buf.data);
        return wasm.ERR_UNSUPPORTED;
    }
    writeU32(&buf, @intCast(cc.valid_count));
    for (0..cc.n) |i| {
        const entry = cc.entries.?[i];
        if (!entry.valid) continue;
        if (entry.len > 67108864) {
            c.free(buf.data);
            return wasm.ERR_UNSUPPORTED;
        }
        writeU64(&buf, entry.hash);
        writeU32(&buf, entry.func_idx);
        writeU32(&buf, @intCast(entry.len));
        writeU32(&buf, entry.frame);
        writeU32(&buf, entry.epi_off);
        writeU64(&buf, wasm.hashBytes(entry.code.?, entry.len));
        buf.bytes(entry.code.?[0..entry.len]);
    }
    if (buf.failed) {
        c.free(buf.data);
        return wasm.ERR_OOM;
    }
    o.* = buf.data;
    if (len_out) |l| l.* = buf.len;
    return wasm.OK;
}
const ByteReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    fn take(self: *ByteReader, n: usize) ?[*]const u8 {
        if (n > self.len - self.pos) return null;
        const p = self.data + self.pos;
        self.pos += n;
        return p;
    }
    fn u32le(self: *ByteReader) ?u32 {
        const p = self.take(4) orelse return null;
        var v: u32 = 0;
        for (0..4) |i| v |= @as(u32, p[i]) << @intCast(i * 8);
        return v;
    }
    fn u64le(self: *ByteReader) ?u64 {
        const p = self.take(8) orelse return null;
        var v: u64 = 0;
        for (0..8) |i| v |= @as(u64, p[i]) << @intCast(i * 8);
        return v;
    }
};
export fn if_wasm_jit_cache_deserialize(bytes: ?[*]const u8, len: usize, budget_bytes: usize, out: ?*?*Cache, err: ?[*]u8, errcap: usize) c_int {
    const o = out orelse return wasm.ERR_INVALID;
    o.* = null;
    const data = bytes orelse {
        abi.setErr(err, errcap, "null cache bytes");
        return wasm.ERR_INVALID;
    };
    if (len > 268435456) {
        abi.setErr(err, errcap, "AOT cache too large");
        return wasm.ERR_UNSUPPORTED;
    }
    var r = ByteReader{ .data = data, .len = len };
    const magic = r.take(4) orelse {
        abi.setErr(err, errcap, "truncated AOT cache");
        return wasm.ERR_PARSE;
    };
    if (c.memcmp(magic, "AMWJ", 4) != 0) {
        abi.setErr(err, errcap, "bad AOT cache magic");
        return wasm.ERR_PARSE;
    }
    const version = r.u32le() orelse {
        abi.setErr(err, errcap, "truncated AOT cache");
        return wasm.ERR_PARSE;
    };
    if (version != 17) {
        abi.setErr(err, errcap, "unsupported AOT cache version");
        return wasm.ERR_UNSUPPORTED;
    }
    const arch_bytes = r.take(4) orelse {
        abi.setErr(err, errcap, "truncated AOT cache");
        return wasm.ERR_PARSE;
    };
    if (arch_bytes[0] != hostArch()) {
        abi.setErr(err, errcap, "AOT cache architecture mismatch");
        return wasm.ERR_UNSUPPORTED;
    }
    if (arch_bytes[2] != 0 or arch_bytes[3] != 0) {
        abi.setErr(err, errcap, "AOT cache reserved bytes nonzero");
        return wasm.ERR_UNSUPPORTED;
    }
    const cache_features: u8 = arch_bytes[1];
    if (cache_features & ~hostFeatures() != 0) {
        abi.setErr(err, errcap, "AOT cache CPU feature mismatch");
        return wasm.ERR_UNSUPPORTED;
    }
    const count = r.u32le() orelse {
        abi.setErr(err, errcap, "truncated AOT cache");
        return wasm.ERR_PARSE;
    };
    if (count > 1000000) {
        abi.setErr(err, errcap, "AOT cache entry count too large");
        return wasm.ERR_PARSE;
    }
    const cache = if_wasm_jit_cache_create(budget_bytes) orelse return wasm.ERR_OOM;
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const hash = r.u64le() orelse {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "truncated AOT cache entry");
            return wasm.ERR_PARSE;
        };
        const func_idx = r.u32le() orelse {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "truncated AOT cache entry");
            return wasm.ERR_PARSE;
        };
        const code_len = r.u32le() orelse {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "truncated AOT cache entry");
            return wasm.ERR_PARSE;
        };
        var meta: WasmJitMeta = .{ .arch = hostArch() };
        if (version == 17) {
            meta.frame = r.u32le() orelse {
                if_wasm_jit_cache_destroy(cache);
                abi.setErr(err, errcap, "truncated AOT cache entry");
                return wasm.ERR_PARSE;
            };
            meta.epi_off = r.u32le() orelse {
                if_wasm_jit_cache_destroy(cache);
                abi.setErr(err, errcap, "truncated AOT cache entry");
                return wasm.ERR_PARSE;
            };
            if (meta.frame < 64 or meta.frame > 1048576 or meta.frame % 8 != 0 or meta.epi_off >= code_len) {
                if_wasm_jit_cache_destroy(cache);
                abi.setErr(err, errcap, "bad AOT cache unwind metadata");
                return wasm.ERR_PARSE;
            }
        }
        const checksum = r.u64le() orelse {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "truncated AOT cache entry");
            return wasm.ERR_PARSE;
        };
        if (code_len == 0 or code_len > 67108864) {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "bad AOT cache code size");
            return wasm.ERR_PARSE;
        }
        const code = r.take(code_len) orelse {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "truncated AOT cache code");
            return wasm.ERR_PARSE;
        };
        if (wasm.hashBytes(code, code_len) != checksum) {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "AOT cache checksum mismatch");
            return wasm.ERR_PARSE;
        }
        if (cacheFindIdx(cache, hash, func_idx) != null) {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "duplicate AOT cache entry");
            return wasm.ERR_PARSE;
        }
        if (!cacheInsert(cache, hash, func_idx, code, code_len, cache_features, meta)) {
            if_wasm_jit_cache_destroy(cache);
            abi.setErr(err, errcap, "AOT cache entry exceeds budget or out of memory");
            return wasm.ERR_OOM;
        }
    }
    if (r.pos != r.len) {
        if_wasm_jit_cache_destroy(cache);
        abi.setErr(err, errcap, "trailing bytes in AOT cache");
        return wasm.ERR_PARSE;
    }
    o.* = cache;
    return wasm.OK;
}
const MemTrack = struct {
    inst: *wasm.Instance,
    module: *wasm.Module,
    entries: ?[*]wasm.JitEntry = null,
    bytes: usize = 0,
    next: ?*MemTrack = null,
};
const MEM_TRACK_MAX: usize = 65536;
var mem_tracks_reg: RegTable(MemTrack, "inst") = .{};
var mem_tracks_lock: u32 = 0;
fn memTracksLock() void {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &mem_tracks_lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
        }
    }
}
fn memTracksUnlock() void {
    @atomicStore(u32, &mem_tracks_lock, 0, .release);
}
fn memTrackGet(it: *wasm.Instance) ?usize {
    memTracksLock();
    var prev: ?*MemTrack = null;
    var cur = mem_tracks_reg.slot(it).*;
    while (cur) |track| : (cur = track.next) {
        if (track.inst == it) {
            if (track.module != it.module or track.entries != it.jit_entries) {
                if (prev) |pr| pr.next = track.next else mem_tracks_reg.slot(it).* = track.next;
                mem_tracks_reg.noteRemove();
                memTracksUnlock();
                c.free(track);
                return null;
            }
            if (prev) |pr| {
                pr.next = track.next;
                track.next = mem_tracks_reg.slot(it).*;
                mem_tracks_reg.slot(it).* = track;
            }
            const bytes = track.bytes;
            memTracksUnlock();
            return bytes;
        }
        prev = track;
    }
    memTracksUnlock();
    return null;
}
fn memTrackSet(it: *wasm.Instance, bytes: usize) void {
    memTracksLock();
    var cur = mem_tracks_reg.slot(it).*;
    while (cur) |track| : (cur = track.next) {
        if (track.inst == it) {
            track.module = it.module;
            track.entries = it.jit_entries;
            track.bytes = bytes;
            memTracksUnlock();
            return;
        }
    }
    if (mem_tracks_reg.count >= MEM_TRACK_MAX) {
        memTracksUnlock();
        return;
    }
    memTracksUnlock();
    const raw = c.calloc(1, @sizeOf(MemTrack)) orelse return;
    const track: *MemTrack = @ptrCast(@alignCast(raw));
    track.inst = it;
    track.module = it.module;
    track.entries = it.jit_entries;
    track.bytes = bytes;
    memTracksLock();
    var cur2 = mem_tracks_reg.slot(it).*;
    while (cur2) |existing| : (cur2 = existing.next) {
        if (existing.inst == it) {
            existing.module = it.module;
            existing.entries = it.jit_entries;
            existing.bytes = bytes;
            memTracksUnlock();
            c.free(track);
            return;
        }
    }
    if (mem_tracks_reg.count >= MEM_TRACK_MAX) {
        memTracksUnlock();
        c.free(track);
        return;
    }
    track.next = mem_tracks_reg.slot(it).*;
    mem_tracks_reg.slot(it).* = track;
    mem_tracks_reg.noteInsert();
    memTracksUnlock();
}
fn memTrackAdd(it: *wasm.Instance, delta: usize) void {
    memTracksLock();
    var prev: ?*MemTrack = null;
    var cur = mem_tracks_reg.slot(it).*;
    while (cur) |track| : (cur = track.next) {
        if (track.inst == it) {
            if (track.module == it.module and track.entries == it.jit_entries) {
                track.bytes +|= delta;
                memTracksUnlock();
                return;
            }
            if (prev) |pr| pr.next = track.next else mem_tracks_reg.slot(it).* = track.next;
            mem_tracks_reg.noteRemove();
            memTracksUnlock();
            c.free(track);
            return;
        }
        prev = track;
    }
    memTracksUnlock();
}
fn memTrackRemove(it: *wasm.Instance) void {
    memTracksLock();
    var prev: ?*MemTrack = null;
    var cur = mem_tracks_reg.slot(it).*;
    var found: ?*MemTrack = null;
    while (cur) |track| : (cur = track.next) {
        if (track.inst == it) {
            if (prev) |pr| pr.next = track.next else mem_tracks_reg.slot(it).* = track.next;
            mem_tracks_reg.noteRemove();
            found = track;
            break;
        }
        prev = track;
    }
    memTracksUnlock();
    if (found) |track| c.free(track);
}
fn jitMemBytesTracked(it: *wasm.Instance) usize {
    if (memTrackGet(it)) |bytes| return bytes;
    const bytes = jitMemoryBytes(it);
    memTrackSet(it, bytes);
    return bytes;
}
fn jitMemoryBytes(it: *const wasm.Instance) usize {
    const entries = it.jit_entries orelse return 0;
    var total: usize = 0;
    for (0..it.module.nfuncs) |i| total +|= entries[i].mem_size;
    return total;
}
fn roundedExecSize(len: usize) usize {
    if (len > 0x3fffffffffffffff) return 0x7fffffffffffffff;
    if (builtin.os.tag == .windows) return ((len + 512 + 4095) / 4096) * 4096;
    const page = pageSize();
    return ((len + page - 1) / page) * page;
}
fn markRejected(it: *wasm.Instance, func_idx: u32) void {
    if (it.jit_rejected) |rejected| {
        if (func_idx < it.module.nfuncs) rejected[func_idx] = true;
    }
}
fn compileOne(it: *wasm.Instance, cache_in: ?*Cache, func_idx: u32) bool {
    return compileOneMem(it, cache_in, func_idx, null);
}
fn compileOneMem(it: *wasm.Instance, cache_in: ?*Cache, func_idx: u32, mem_inout: ?*usize) bool {
    const cache: ?*Cache = if (cache_in) |cc| cacheAcquire(cc) else null;
    defer if (cache) |cc| {
        _ = cacheRelease(cc);
    };
    const m = it.module;
    if (func_idx >= m.nfuncs) return false;
    if (it.jit_entries == null) return false;
    if (it.jit_entries.?[func_idx].code != null) return true;
    if (it.jit_rejected) |rejected| {
        if (rejected[func_idx]) return false;
    }
    if (!eligible(m, &m.funcs.?[func_idx])) {
        markRejected(it, func_idx);
        return false;
    }
    const mem_bytes = if (mem_inout) |mp| mp.* else if (it.jit_budget_bytes > 0) jitMemBytesTracked(it) else 0;
    if (it.jit_budget_bytes > 0 and mem_bytes >= it.jit_budget_bytes) {
        markRejected(it, func_idx);
        return false;
    }
    var installed = false;
    if (cache) |cc| {
        var cached_code: ?[*]u8 = null;
        var cached_len: usize = 0;
        var cached_meta: WasmJitMeta = .{};
        if (cacheLookupCopy(cc, m.hash, func_idx, &cached_code, &cached_len, &cached_meta)) {
            if (it.jit_budget_bytes == 0 or mem_bytes +| roundedExecSize(cached_len) <= it.jit_budget_bytes) {
                if (allocExec(cached_code.?, cached_len, &it.jit_entries.?[func_idx], cached_meta)) installed = true;
            } else {
                c.free(cached_code);
                markRejected(it, func_idx);
                return false;
            }
            c.free(cached_code);
        }
    }
    if (!installed) {
        var code: ?[*]u8 = null;
        var code_len: usize = 0;
        var code_features: u8 = 0;
        var code_meta: WasmJitMeta = .{};
        if (!compileFunc(m, func_idx, &code, &code_len, &code_features, &code_meta)) {
            markRejected(it, func_idx);
            return false;
        }
        if (it.jit_budget_bytes > 0 and mem_bytes +| roundedExecSize(code_len) > it.jit_budget_bytes) {
            c.free(code);
            markRejected(it, func_idx);
            return false;
        }
        if (cache) |cc| _ = cacheInsert(cc, m.hash, func_idx, code.?, code_len, code_features, code_meta);
        const ok = allocExec(code.?, code_len, &it.jit_entries.?[func_idx], code_meta);
        c.free(code);
        if (!ok) {
            markRejected(it, func_idx);
            return false;
        }
    }
    if (mem_inout) |mp| mp.* +|= it.jit_entries.?[func_idx].mem_size;
    memTrackAdd(it, it.jit_entries.?[func_idx].mem_size);
    it.jit_compiled +|= 1;
    return true;
}
const BgJob = struct {
    next: ?*BgJob = null,
    inst: *wasm.Instance,
    cache: ?*Cache = null,
    func_idx: u32 = 0,
    thread: usize = 0,
    state: u32 = 0,
    ok: bool = false,
    code: ?[*]u8 = null,
    code_len: usize = 0,
    meta: WasmJitMeta = .{},
};
fn bgCompile(job: *BgJob) void {
    const m = job.inst.module;
    if (job.cache) |cc| {
        if (cacheLookupCopy(cc, m.hash, job.func_idx, &job.code, &job.code_len, &job.meta)) {
            job.ok = true;
            @atomicStore(u32, &job.state, 1, .seq_cst);
            return;
        }
    }
    var code: ?[*]u8 = null;
    var code_len: usize = 0;
    var code_features: u8 = 0;
    var code_meta: WasmJitMeta = .{};
    if (compileFunc(m, job.func_idx, &code, &code_len, &code_features, &code_meta)) {
        if (job.cache) |cc| _ = cacheInsert(cc, m.hash, job.func_idx, code.?, code_len, code_features, code_meta);
        job.code = code;
        job.code_len = code_len;
        job.meta = code_meta;
        job.ok = true;
    }
    @atomicStore(u32, &job.state, 1, .seq_cst);
}
fn bgMain(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const job: *BgJob = @ptrCast(@alignCast(arg.?));
    bgCompile(job);
    return null;
}
fn bgMainWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    const job: *BgJob = @ptrCast(@alignCast(arg.?));
    bgCompile(job);
    return 0;
}
fn bgJoin(job: *BgJob) void {
    if (job.thread == 0) return;
    if (comptime builtin.os.tag == .windows) {
        _ = WaitForSingleObject(@ptrFromInt(job.thread), 0xffffffff);
        _ = CloseHandle(@ptrFromInt(job.thread));
    } else {
        _ = pthread_join(job.thread, null);
    }
    job.thread = 0;
}
fn bgJobs(it: *wasm.Instance) ?*BgJob {
    if (it.jit_bg_jobs) |jobs| return @ptrCast(@alignCast(jobs));
    return null;
}
fn bgPoll(it: *wasm.Instance) void {
    var mem_bytes: usize = if (it.jit_budget_bytes > 0) jitMemBytesTracked(it) else 0;
    var prev: ?*BgJob = null;
    var job = bgJobs(it);
    while (job) |j| {
        const next = j.next;
        if (@atomicLoad(u32, &j.state, .seq_cst) != 1) {
            prev = j;
            job = next;
            continue;
        }
        bgJoin(j);
        if (prev) |p| {
            p.next = next;
        } else {
            it.jit_bg_jobs = if (next) |n| @ptrCast(n) else null;
        }
        if (j.ok and j.code != null and it.jit_entries != null and it.jit_entries.?[j.func_idx].code == null) {
            if (it.jit_budget_bytes == 0 or mem_bytes +| roundedExecSize(j.code_len) <= it.jit_budget_bytes) {
                if (allocExec(j.code.?, j.code_len, &it.jit_entries.?[j.func_idx], j.meta)) {
                    mem_bytes +|= it.jit_entries.?[j.func_idx].mem_size;
                    memTrackAdd(it, it.jit_entries.?[j.func_idx].mem_size);
                    it.jit_compiled +|= 1;
                } else {
                    markRejected(it, j.func_idx);
                }
            } else {
                markRejected(it, j.func_idx);
            }
        } else if (!j.ok) {
            markRejected(it, j.func_idx);
        }
        c.free(j.code);
        if (j.cache) |cc| _ = cacheRelease(cc);
        c.free(j);
        job = next;
    }
}
fn bgShutdown(it: *wasm.Instance) void {
    memTrackRemove(it);
    setTierHold(it, null);
    it.jit_tier_compile = null;
    var job = bgJobs(it);
    it.jit_bg_jobs = null;
    while (job) |j| {
        const next = j.next;
        bgJoin(j);
        c.free(j.code);
        if (j.cache) |cc| _ = cacheRelease(cc);
        c.free(j);
        job = next;
    }
}
fn bgQueue(it: *wasm.Instance, cache: ?*Cache, func_idx: u32) bool {
    if (func_idx >= it.module.nfuncs) return false;
    if (it.jit_entries != null and it.jit_entries.?[func_idx].code != null) return false;
    var existing = bgJobs(it);
    var pending: usize = 0;
    while (existing) |j| : (existing = j.next) {
        if (j.func_idx == func_idx) return false;
        pending += 1;
    }
    if (pending >= 8) return false;
    const m = it.module;
    if (!eligible(m, &m.funcs.?[func_idx])) {
        markRejected(it, func_idx);
        return false;
    }
    if (it.jit_budget_bytes > 0 and jitMemBytesTracked(it) >= it.jit_budget_bytes) {
        markRejected(it, func_idx);
        return false;
    }
    const raw = c.calloc(1, @sizeOf(BgJob)) orelse return compileOne(it, cache, func_idx);
    const job: *BgJob = @ptrCast(@alignCast(raw));
    job.inst = it;
    job.cache = if (cache) |cc| (if (cacheRetain(cc)) cc else null) else null;
    job.func_idx = func_idx;
    job.next = bgJobs(it);
    it.jit_bg_jobs = @ptrCast(job);
    var started = false;
    if (comptime builtin.os.tag == .windows) {
        if (CreateThread(null, 0, &bgMainWin, @ptrCast(job), 0, null)) |handle| {
            job.thread = @intFromPtr(handle);
            started = true;
        }
    } else {
        var thread: usize = 0;
        if (pthread_create(&thread, null, &bgMain, @ptrCast(job)) == 0) {
            job.thread = thread;
            started = true;
        }
    }
    if (!started) {
        it.jit_bg_jobs = if (job.next) |n| @ptrCast(n) else null;
        if (job.cache) |cc| _ = cacheRelease(cc);
        c.free(job);
        return compileOne(it, cache, func_idx);
    }
    return false;
}
const TierHold = struct {
    inst: *wasm.Instance,
    cache: *Cache,
    next: ?*TierHold = null,
};
var tier_holds_reg: RegTable(TierHold, "inst") = .{};
var tier_holds_lock: u32 = 0;
const TIER_HOLD_MAX: usize = 65536;
fn tierHoldsLock() void {
    var spins: u32 = 0;
    while (@atomicRmw(u32, &tier_holds_lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) Sleep(0) else _ = sched_yield();
        }
    }
}
fn tierHoldsUnlock() void {
    @atomicStore(u32, &tier_holds_lock, 0, .release);
}
fn setTierHold(it: *wasm.Instance, cache: ?*Cache) void {
    var old: ?*Cache = null;
    tierHoldsLock();
    var prev: ?*TierHold = null;
    var cur = tier_holds_reg.slot(it).*;
    while (cur) |hold| {
        if (hold.inst == it) {
            old = hold.cache;
            if (prev) |pr| pr.next = hold.next else tier_holds_reg.slot(it).* = hold.next;
            tier_holds_reg.noteRemove();
            c.free(hold);
            break;
        }
        prev = hold;
        cur = hold.next;
    }
    it.jit_cache_handle = null;
    tierHoldsUnlock();
    if (old) |cc| _ = cacheRelease(cc);
    const cc = cache orelse return;
    if (!cacheRetain(cc)) return;
    const raw = c.calloc(1, @sizeOf(TierHold)) orelse {
        _ = cacheRelease(cc);
        return;
    };
    const hold: *TierHold = @ptrCast(@alignCast(raw));
    hold.inst = it;
    hold.cache = cc;
    tierHoldsLock();
    {
        var cur2 = tier_holds_reg.slot(it).*;
        while (cur2) |existing| : (cur2 = existing.next) {
            if (existing.inst == it) {
                tierHoldsUnlock();
                c.free(hold);
                _ = cacheRelease(cc);
                return;
            }
        }
    }
    if (tier_holds_reg.count >= TIER_HOLD_MAX) {
        tierHoldsUnlock();
        c.free(hold);
        _ = cacheRelease(cc);
        return;
    }
    hold.next = tier_holds_reg.slot(it).*;
    tier_holds_reg.slot(it).* = hold;
    tier_holds_reg.noteInsert();
    it.jit_cache_handle = @ptrCast(cc);
    tierHoldsUnlock();
}
fn tierCompile(it: *wasm.Instance, func_idx: u32) bool {
    const cache: ?*Cache = if (it.jit_cache_handle) |handle| @ptrCast(@alignCast(handle)) else null;
    if (it.jit_bg) return bgQueue(it, cache, func_idx);
    return compileOne(it, cache, func_idx);
}
fn cacheHandleValid(cache: ?*Cache) bool {
    const cc_in = cache orelse return true;
    const cc = cacheAcquire(cc_in) orelse return false;
    _ = cacheRelease(cc);
    return true;
}
fn clearRejectedUncompiled(it: *wasm.Instance) void {
    if (it.jit_rejected) |rejected| {
        for (0..it.module.nfuncs) |i| {
            if (it.jit_entries == null or it.jit_entries.?[i].code == null) rejected[i] = false;
        }
    }
}
fn ensureJitState(it: *wasm.Instance, err: ?[*]u8, errcap: usize) c_int {
    if (if_wasm_jit_probe() == 0) {
        abi.setErr(err, errcap, "executable memory unavailable or JIT probe failed; interpreter remains active");
        return wasm.ERR_UNSUPPORTED;
    }
    const m = it.module;
    if (it.jit_entries == null) {
        it.jit_entries = wasm.allocArray(wasm.JitEntry, m.nfuncs) orelse {
            abi.setErr(err, errcap, "out of memory");
            return wasm.ERR_OOM;
        };
    }
    if (it.jit_call_counts == null) {
        it.jit_call_counts = wasm.allocArray(u32, m.nfuncs) orelse {
            abi.setErr(err, errcap, "out of memory");
            return wasm.ERR_OOM;
        };
    }
    if (it.jit_rejected == null) {
        it.jit_rejected = wasm.allocArray(bool, m.nfuncs) orelse {
            abi.setErr(err, errcap, "out of memory");
            return wasm.ERR_OOM;
        };
    }
    wasm.excSavedRootsRegistered(it, true);
    it.jit_invoke = &jitInvoke;
    it.jit_destroy_entry = &destroyEntry;
    it.jit_osr_invoke = &jitOsrInvoke;
    it.jit_bg_poll = &bgPoll;
    it.jit_bg_shutdown = &bgShutdown;
    return wasm.OK;
}
export fn if_wasm_instance_enable_jit(inst: ?*wasm.Instance, cache: ?*Cache, compiled_out: ?*usize, err: ?[*]u8, errcap: usize) c_int {
    return if_wasm_instance_enable_jit_budget(inst, cache, 0, compiled_out, err, errcap);
}
export fn if_wasm_instance_enable_jit_budget(inst: ?*wasm.Instance, cache: ?*Cache, budget_bytes: usize, compiled_out: ?*usize, err: ?[*]u8, errcap: usize) c_int {
    const it = inst orelse return wasm.ERR_INVALID;
    if (!cacheHandleValid(cache)) return wasm.ERR_INVALID;
    if (compiled_out) |o| o.* = it.jit_compiled;
    const rc = ensureJitState(it, err, errcap);
    if (rc != wasm.OK) return rc;
    if (budget_bytes > 0) {
        it.jit_budget_bytes = budget_bytes;
        clearRejectedUncompiled(it);
    }
    it.jit_tier_compile = null;
    setTierHold(it, null);
    it.jit_bg = false;
    const tracked_bytes = jitMemBytesTracked(it);
    var mem_bytes: usize = if (it.jit_budget_bytes > 0) tracked_bytes else 0;
    var i: u32 = 0;
    while (i < it.module.nfuncs) : (i += 1) {
        _ = compileOneMem(it, cache, i, &mem_bytes);
    }
    if (compiled_out) |o| o.* = it.jit_compiled;
    if (it.jit_compiled == 0) {
        var has_defined = false;
        var fi: u32 = 0;
        while (fi < it.module.nfuncs) : (fi += 1) {
            if (it.module.funcs.?[fi].import_idx < 0) {
                has_defined = true;
                break;
            }
        }
        if (has_defined) {
            abi.setErr(err, errcap, "no function could be JIT compiled; interpreter remains active");
            return wasm.ERR_UNSUPPORTED;
        }
    }
    return wasm.OK;
}
export fn if_wasm_instance_enable_jit_tiered(inst: ?*wasm.Instance, cache: ?*Cache, threshold: u32, budget_bytes: usize, err: ?[*]u8, errcap: usize) c_int {
    return enableTiered(inst, cache, threshold, budget_bytes, false, err, errcap);
}
fn enableTiered(inst: ?*wasm.Instance, cache: ?*Cache, threshold: u32, budget_bytes: usize, bg: bool, err: ?[*]u8, errcap: usize) c_int {
    const it = inst orelse return wasm.ERR_INVALID;
    if (!cacheHandleValid(cache)) return wasm.ERR_INVALID;
    const rc = ensureJitState(it, err, errcap);
    if (rc != wasm.OK) return rc;
    it.jit_threshold = threshold;
    if (budget_bytes > 0) {
        it.jit_budget_bytes = budget_bytes;
        clearRejectedUncompiled(it);
    }
    setTierHold(it, cache);
    if (cache != null and it.jit_cache_handle == null) {
        it.jit_tier_compile = null;
        it.jit_bg = false;
        abi.setErr(err, errcap, "out of memory");
        return wasm.ERR_OOM;
    }
    it.jit_tier_compile = &tierCompile;
    it.jit_bg = bg;
    return wasm.OK;
}
export fn if_wasm_instance_jit_compile_function(inst: ?*wasm.Instance, cache: ?*Cache, func_index: u32, err: ?[*]u8, errcap: usize) c_int {
    const it = inst orelse return wasm.ERR_INVALID;
    if (func_index >= it.module.nfuncs) return wasm.ERR_NOT_FOUND;
    if (!cacheHandleValid(cache)) return wasm.ERR_INVALID;
    const rc = ensureJitState(it, err, errcap);
    if (rc != wasm.OK) return rc;
    if (it.jit_rejected) |rejected| rejected[func_index] = false;
    return if (compileOne(it, cache, func_index)) wasm.OK else wasm.ERR_UNSUPPORTED;
}
export fn if_wasm_instance_jit_set_budget(inst: ?*wasm.Instance, budget_bytes: usize) void {
    const it = inst orelse return;
    it.jit_budget_bytes = budget_bytes;
    clearRejectedUncompiled(it);
}
export fn if_wasm_instance_jit_budget(inst: ?*const wasm.Instance) usize {
    const it = inst orelse return 0;
    return it.jit_budget_bytes;
}
export fn if_wasm_instance_jit_call_count(inst: ?*const wasm.Instance, func_index: u32) u32 {
    const it = inst orelse return 0;
    if (func_index >= it.module.nfuncs) return 0;
    const counts = it.jit_call_counts orelse return 0;
    return counts[func_index];
}
export fn if_wasm_instance_jit_compiled_count(inst: ?*const wasm.Instance) usize {
    const it = inst orelse return 0;
    return it.jit_compiled;
}
export fn if_wasm_instance_jit_memory_bytes(inst: ?*const wasm.Instance) usize {
    const it = inst orelse return 0;
    if (memTrackGet(@constCast(it))) |bytes| return bytes;
    return jitMemoryBytes(it);
}
export fn if_wasm_instance_disable_jit(inst: ?*wasm.Instance) void {
    const it = inst orelse return;
    bgShutdown(it);
    wasm.excSavedRootsRegistered(it, false);
    setTierHold(it, null);
    it.jit_bg = false;
    if (it.jit_entries) |entries| {
        for (0..it.module.nfuncs) |i| destroyEntry(&entries[i]);
    }
    it.jit_compiled = 0;
    it.jit_invoke = null;
    it.jit_osr_invoke = null;
    it.jit_bg_poll = null;
    it.jit_bg_shutdown = null;
    it.jit_tier_compile = null;
    it.jit_cache_handle = null;
    if (it.jit_rejected) |rejected| {
        for (0..it.module.nfuncs) |i| rejected[i] = false;
    }
}
