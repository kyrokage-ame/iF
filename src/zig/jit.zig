const builtin = @import("builtin");
const std = @import("std");
const is_windows_x64 = builtin.os.tag == .windows and builtin.cpu.arch == .x86_64;
const is_windows_arm64 = builtin.os.tag == .windows and builtin.cpu.arch == .aarch64;
const x86_has_sse41 = (builtin.cpu.arch == .x86_64 or builtin.cpu.arch == .x86) and std.Target.x86.featureSetHas(builtin.cpu.features, .sse4_1);
const x86_32_has_sse2 = builtin.cpu.arch == .x86 and std.Target.x86.featureSetHas(builtin.cpu.features, .sse2);
const abi = @import("abi.zig");
const c = abi.c;

extern "c" fn if_buf_init(b: *abi.Buf) void;
extern "c" fn if_buf_free(b: *abi.Buf) void;
extern "c" fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern "c" fn fmod(x: f64, y: f64) f64;
extern "c" fn sin(x: f64) f64;
extern "c" fn cos(x: f64) f64;
extern "c" fn tan(x: f64) f64;
extern "c" fn asin(x: f64) f64;
extern "c" fn acos(x: f64) f64;
extern "c" fn atan(x: f64) f64;
extern "c" fn sinh(x: f64) f64;
extern "c" fn cosh(x: f64) f64;
extern "c" fn tanh(x: f64) f64;
extern "c" fn asinh(x: f64) f64;
extern "c" fn acosh(x: f64) f64;
extern "c" fn atanh(x: f64) f64;
extern "c" fn exp(x: f64) f64;
extern "c" fn expm1(x: f64) f64;
extern "c" fn log(x: f64) f64;
extern "c" fn log2(x: f64) f64;
extern "c" fn log10(x: f64) f64;
extern "c" fn log1p(x: f64) f64;
extern "c" fn cbrt(x: f64) f64;
extern "c" fn pow(x: f64, y: f64) f64;
extern "c" fn atan2(y: f64, x: f64) f64;
extern "c" fn hypot(x: f64, y: f64) f64;
extern "c" fn mmap(addr: ?*anyopaque, len: usize, prot: c_int, flags: c_int, fd: c_int, off: i64) ?*anyopaque;
extern "c" fn mprotect(addr: ?*anyopaque, len: usize, prot: c_int) c_int;
extern "c" fn munmap(addr: ?*anyopaque, len: usize) c_int;
extern "c" fn sysconf(name: c_int) c_long;
extern "c" fn getpagesize() c_int;
extern "c" fn sys_icache_invalidate(start: ?*anyopaque, len: usize) void;
extern "kernel32" fn VirtualAlloc(addr: ?*anyopaque, size: usize, alloc_type: u32, protect: u32) ?*anyopaque;
extern "kernel32" fn VirtualProtect(addr: ?*anyopaque, size: usize, new_protect: u32, old_protect: *u32) c_int;
extern "kernel32" fn VirtualFree(addr: ?*anyopaque, size: usize, free_type: u32) c_int;
extern "kernel32" fn GetCurrentProcess() ?*anyopaque;
extern "kernel32" fn FlushInstructionCache(process: ?*anyopaque, addr: ?*const anyopaque, size: usize) c_int;
extern "kernel32" fn RtlDeleteFunctionTable(table: ?*anyopaque) c_int;
extern "kernel32" fn RtlAddFunctionTable(table: ?*anyopaque, count: u32, base: usize) c_int;
extern "c" fn syscall(num: c_long, ...) c_long;
extern "c" fn sched_yield() c_int;
extern "c" fn if_opt_compile(prog: ?*const abi.BcProgram, arch: c_int, out: ?*?*anyopaque, stats: ?*anyopaque) c_int;
extern "c" fn if_opt_compile_bytes_only(prog: ?*const abi.BcProgram, arch: c_int, out: ?*?*anyopaque, stats: ?*anyopaque) c_int;
extern "c" fn if_opt_code_bytes(code: ?*const anyopaque, out_ptr: ?*?[*]const u8, out_len: ?*usize) c_int;
extern "c" fn if_opt_destroy(code: ?*anyopaque) void;
extern "kernel32" fn Sleep(ms: u32) void;
extern "c" fn getpid() c_int;
extern "kernel32" fn GetCurrentProcessId() u32;
extern "kernel32" fn GetTickCount64() u64;
const SystemInfo = extern struct { arch: u16, reserved: u16, page_size: u32, min_addr: ?*anyopaque, max_addr: ?*anyopaque, active_mask: usize, num_processors: u32, processor_type: u32, alloc_granularity: u32, processor_level: u16, processor_revision: u16 };
extern "kernel32" fn GetSystemInfo(info: *SystemInfo) void;
const Timespec = extern struct { sec: if (@sizeOf(usize) == 8) i64 else if (builtin.os.tag == .linux and (builtin.abi == .gnu or builtin.abi == .gnueabi or builtin.abi == .gnueabihf or builtin.abi == .android or builtin.abi == .androideabi)) i32 else i64, nsec: c_long };
extern "c" fn clock_gettime(clk: c_int, ts: *Timespec) c_int;
fn monotonicMs() u64 {
    if (builtin.os.tag == .windows) return GetTickCount64();
    var ts: Timespec = .{ .sec = 0, .nsec = 0 };
    const clk: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) 6 else if (builtin.os.tag == .freebsd or builtin.os.tag == .dragonfly) 4 else if (builtin.os.tag == .netbsd or builtin.os.tag == .openbsd) 3 else 1;
    if (clock_gettime(clk, &ts) != 0) return 0;
    if (ts.sec < 0) return 0;
    const sec: u64 = @intCast(ts.sec);
    if (sec > 18446744073709550) return 18446744073709551615;
    const nsec: u64 = if (ts.nsec < 0) 0 else if (ts.nsec > 999999999) 999999999 else @intCast(ts.nsec);
    return sec * 1000 + nsec / 1000000;
}

const OP_CONST: c_int = 0;
const OP_LOAD_ARG: c_int = 1;
const OP_LOAD_LOCAL: c_int = 2;
const OP_STORE_LOCAL: c_int = 3;
const OP_ADD: c_int = 4;
const OP_SUB: c_int = 5;
const OP_MUL: c_int = 6;
const OP_DIV: c_int = 7;
const OP_MOD: c_int = 8;
const OP_NEG: c_int = 9;
const OP_LT: c_int = 10;
const OP_LE: c_int = 11;
const OP_GT: c_int = 12;
const OP_GE: c_int = 13;
const OP_EQ: c_int = 14;
const OP_NE: c_int = 15;
const OP_JMP: c_int = 16;
const OP_JZ: c_int = 17;
const OP_CALL_SELF: c_int = 18;
const OP_RET: c_int = 19;
const OP_POP: c_int = 20;
const OP_DUP: c_int = 21;
const OP_SQRT: c_int = 22;
const OP_MATH1: c_int = 23;
const OP_MATH2: c_int = 24;
const OP_RANDOM: c_int = 25;

fn mathToUint32(x: f64) u32 {
    if (x >= 0 and x <= 4294967295.0) return @intFromFloat(x);
    if (x != x or x == 0) return 0;
    const inf: f64 = @bitCast(@as(u64, 0x7ff0000000000000));
    if (x == inf or x == -inf) return 0;
    var m = fmod(@trunc(x), 4294967296.0);
    if (m < 0) m += 4294967296.0;
    return @intFromFloat(m);
}
fn mathClz32(x: f64) callconv(.c) f64 {
    const v = mathToUint32(x);
    if (v == 0) return 32;
    return @floatFromInt(@clz(v));
}
fn mathFround(x: f64) callconv(.c) f64 {
    return @floatCast(@as(f32, @floatCast(x)));
}
fn mathF16round(x: f64) callconv(.c) f64 {
    if (x != x) return x;
    const fb: u64 = @bitCast(x);
    const sign: u16 = @intCast((fb >> 48) & 0x8000);
    const expv: i32 = @as(i32, @intCast((fb >> 52) & 2047)) - 1023;
    const frac: u64 = fb & 0xfffffffffffff;
    var h: u16 = undefined;
    if (expv == 1024 or expv > 15) {
        h = sign | 0x7c00;
    } else if (expv >= -14) {
        var t: u32 = @as(u32, @intCast(expv + 15)) << 10;
        t |= @intCast(frac >> 42);
        const rem = frac & 0x3ffffffffff;
        const halfway: u64 = 0x20000000000;
        if (rem > halfway or (rem == halfway and (t & 1) != 0)) t += 1;
        h = if (t >= 0x7c00) sign | 0x7c00 else sign | @as(u16, @intCast(t));
    } else if (expv < -25) {
        h = sign;
    } else {
        const m: u64 = frac | 0x10000000000000;
        const shift: u6 = @intCast(-expv - 14 + 42);
        var t: u64 = m >> shift;
        const rem = m & ((@as(u64, 1) << shift) - 1);
        const halfway: u64 = @as(u64, 1) << (shift - 1);
        if (rem > halfway or (rem == halfway and (t & 1) != 0)) t += 1;
        h = sign | @as(u16, @intCast(t));
    }
    const sgn: f64 = if ((h & 0x8000) != 0) -1 else 1;
    const e: i32 = @intCast((h >> 10) & 31);
    const fr: f64 = @floatFromInt(h & 1023);
    if (e == 31) return sgn * @as(f64, @bitCast(@as(u64, 0x7ff0000000000000)));
    if (e == 0) return sgn * (fr / 1024.0) * 0.00006103515625;
    return sgn * (1.0 + fr / 1024.0) * @as(f64, @bitCast(@as(u64, @intCast(e - 15 + 1023)) << 52));
}
fn mathAbs(x: f64) callconv(.c) f64 {
    return @abs(x);
}
fn mathFloor(x: f64) callconv(.c) f64 {
    return @floor(x);
}
fn mathCeil(x: f64) callconv(.c) f64 {
    return @ceil(x);
}
fn mathTrunc(x: f64) callconv(.c) f64 {
    return @trunc(x);
}
fn mathRound(x: f64) callconv(.c) f64 {
    if (x != x or x == 0) return x;
    const inf: f64 = @bitCast(@as(u64, 0x7ff0000000000000));
    if (x == inf or x == -inf) return x;
    const f = @floor(x);
    const r = if (x - f < 0.5) f else f + 1;
    if (r == 0 and x < 0) return -0.0;
    return r;
}
fn mathSign(x: f64) callconv(.c) f64 {
    if (x != x or x == 0) return x;
    return if (x > 0) 1.0 else -1.0;
}
fn mathMin(a: f64, b: f64) callconv(.c) f64 {
    if (a != a or b != b) return a + b;
    if (a < b) return a;
    if (b < a) return b;
    if (a == 0) {
        const sa: u64 = @bitCast(a);
        const sb: u64 = @bitCast(b);
        return @bitCast(sa | sb);
    }
    return a;
}
fn mathMax(a: f64, b: f64) callconv(.c) f64 {
    if (a != a or b != b) return a + b;
    if (a > b) return a;
    if (b > a) return b;
    if (a == 0) {
        const sa: u64 = @bitCast(a);
        const sb: u64 = @bitCast(b);
        return @bitCast(sa & sb);
    }
    return a;
}
fn mathImul(a: f64, b: f64) callconv(.c) f64 {
    const r = mathToUint32(a) *% mathToUint32(b);
    return @floatFromInt(@as(i32, @bitCast(r)));
}
const Math2Fn = *const fn (f64, f64) callconv(.c) f64;
fn math2Fn(kind: c_int) ?Math2Fn {
    return switch (kind) {
        0 => &pow,
        1 => &atan2,
        2 => &hypot,
        3 => &mathImul,
        4 => &mathMin,
        5 => &mathMax,
        else => null,
    };
}
const Math1Fn = *const fn (f64) callconv(.c) f64;
fn math1Fn(kind: c_int) ?Math1Fn {
    return switch (kind) {
        0 => &sin,
        1 => &cos,
        2 => &tan,
        3 => &asin,
        4 => &acos,
        5 => &atan,
        6 => &sinh,
        7 => &cosh,
        8 => &tanh,
        9 => &asinh,
        10 => &acosh,
        11 => &atanh,
        12 => &exp,
        13 => &expm1,
        14 => &log,
        15 => &log2,
        16 => &log10,
        17 => &log1p,
        18 => &cbrt,
        19 => &mathClz32,
        20 => &mathFround,
        21 => &mathF16round,
        22 => &mathAbs,
        23 => &mathFloor,
        24 => &mathCeil,
        25 => &mathTrunc,
        26 => &mathRound,
        27 => &mathSign,
        else => null,
    };
}

const MAX_NARGS: c_int = 1024;
const MAX_LOCALS: c_int = 4096;
const MAX_STACK: c_int = 4095;
const MAX_DEPTH: i32 = 2048;
const MAX_STEPS: i64 = 200000000;
const MAX_INSTRS: usize = 262144;
const MAX_CODE_BYTES: usize = 64 * 1024 * 1024;
const DEFAULT_DEPTH_LIMIT: u32 = 8192;

const Layout = struct {
    nargs: c_int = 0,
    nlocals: c_int = 0,
    stackcap: c_int = 0,
    callcap: c_int = 0,
    slots: c_int = 0,
    has_self_call: bool = false,
};

const AtomicWord = if (@sizeOf(usize) == 8) u64 else u32;
var jit_depth_counter: u32 align(64) = 0;
var jit_overflow_counter: u32 align(64) = 0;
var jit_overflow_total: AtomicWord align(64) = 0;
var jit_next_depth_limit: u32 = DEFAULT_DEPTH_LIMIT;
var jit_opt_compiles: AtomicWord = 0;
var jit_baseline_compiles: AtomicWord = 0;
var jit_compile_failures: AtomicWord = 0;
var jit_compile_lock: u32 = 0;
var jit_compile_seen_token: u32 = 0;
var jit_compile_seen_since: u32 = 0;
var jit_cache_lock: u32 = 0;
var jit_exec_readers: u32 align(64) = 0;
var jit_exec_writer: AtomicWord align(64) = 0;
var jit_probe_lock: u32 = 0;
var jit_cache_budget: usize = 16 * 1024 * 1024;
var jit_pool_size: usize = 64 * 1024;
var jit_pool_bytes: usize = 0;
var jit_dedicated_bytes: usize = 0;
var jit_live_code_bytes: usize = 0;
var jit_live_blocks: AtomicWord = 0;
var jit_cache_compiles: AtomicWord = 0;
var jit_cache_denials: AtomicWord = 0;

const CodePool = struct {
    mem: ?*anyopaque = null,
    size: usize = 0,
    used: usize = 0,
    kind: c_int = 0,
    live: usize = 0,
    busy: u32 = 0,
    poisoned: bool = false,
    retiring: bool = false,
    orphan: bool = false,
    next: ?*CodePool = null,
    prev: ?*CodePool = null,
};
const FreeBlock = struct {
    pool: *CodePool,
    offset: usize,
    size: usize,
    next: ?*FreeBlock = null,
};
var jit_pools: ?*CodePool = null;
var jit_current_pool: ?*CodePool = null;
var jit_free_blocks: ?*FreeBlock = null;
var jit_free_block_count: u32 = 0;
var jit_pool_count: u32 = 0;
var jit_retired_lock: u32 = 0;
var jit_retired_count: u32 = 0;
const RetiredCode = struct { impl: ?*anyopaque, next: ?*RetiredCode = null };
var jit_retired: ?*RetiredCode = null;
var jit_retired_bytes: usize = 0;

fn poolLive(pool: *CodePool) usize {
    return @atomicLoad(usize, &pool.live, .acquire);
}
fn poolBusy(pool: *CodePool) u32 {
    return @atomicLoad(u32, &pool.busy, .acquire);
}
fn poolPoisoned(pool: *CodePool) bool {
    return @atomicLoad(bool, &pool.poisoned, .acquire);
}
fn poolOrphan(pool: *CodePool) bool {
    return @atomicLoad(bool, &pool.orphan, .acquire);
}
fn atomicSubClampUsize(ptr: *usize, amount: usize) void {
    var cur = @atomicLoad(usize, ptr, .acquire);
    while (cur != 0) {
        const next = if (cur > amount) cur - amount else 0;
        if (@cmpxchgWeak(usize, ptr, cur, next, .acq_rel, .acquire)) |seen| {
            cur = seen;
        } else return;
    }
}
fn atomicDecClampWord(ptr: *AtomicWord) void {
    var cur = @atomicLoad(AtomicWord, ptr, .acquire);
    while (cur != 0) {
        if (@cmpxchgWeak(AtomicWord, ptr, cur, cur - 1, .acq_rel, .acquire)) |seen| {
            cur = seen;
        } else return;
    }
}
fn atomicDecClampU32(ptr: *u32) u32 {
    var cur = @atomicLoad(u32, ptr, .acquire);
    while (cur != 0) {
        if (@cmpxchgWeak(u32, ptr, cur, cur - 1, .seq_cst, .acquire)) |seen| {
            cur = seen;
        } else return cur;
    }
    return 0;
}
fn atomicIncSatU32(ptr: *u32, cap: u32) bool {
    var cur = @atomicLoad(u32, ptr, .acquire);
    while (cur < cap) {
        if (@cmpxchgWeak(u32, ptr, cur, cur + 1, .seq_cst, .acquire)) |seen| {
            cur = seen;
        } else return true;
    }
    return false;
}
fn poolLiveDec(pool: *CodePool) void {
    atomicSubClampUsize(&pool.live, 1);
}
fn poolBusyDec(pool: *CodePool) void {
    _ = atomicDecClampU32(&pool.busy);
}
fn atomicIncSatWord(ptr: *AtomicWord) void {
    var cur = @atomicLoad(AtomicWord, ptr, .acquire);
    while (cur != std.math.maxInt(AtomicWord)) {
        if (@cmpxchgWeak(AtomicWord, ptr, cur, cur + 1, .acq_rel, .acquire)) |seen| {
            cur = seen;
        } else return;
    }
}
fn atomicAddSatUsize(ptr: *usize, amount: usize) void {
    var cur = @atomicLoad(usize, ptr, .acquire);
    while (true) {
        const next = cur +| amount;
        if (next == cur) return;
        if (@cmpxchgWeak(usize, ptr, cur, next, .acq_rel, .acquire)) |seen| {
            cur = seen;
        } else return;
    }
}
var jit_leak_events: AtomicWord = 0;
fn noteLeak() void {
    atomicIncSatWord(&jit_leak_events);
}
fn noteLiveCode(len: usize) void {
    atomicAddSatUsize(&jit_live_code_bytes, len);
    atomicIncSatWord(&jit_live_blocks);
    atomicIncSatWord(&jit_cache_compiles);
}
fn noteDeadCode(code_len: usize) void {
    atomicSubClampUsize(&jit_live_code_bytes, code_len);
    atomicDecClampWord(&jit_live_blocks);
}

fn spinPause(spins: u32) void {
    if (spins <= 64) {
        if (builtin.cpu.arch == .x86_64 or builtin.cpu.arch == .x86) {
            asm volatile ("pause" ::: .{ .memory = true });
        } else if (builtin.cpu.arch == .aarch64) {
            asm volatile ("yield" ::: .{ .memory = true });
        }
    } else if (builtin.os.tag == .windows) {
        Sleep(0);
    } else {
        _ = sched_yield();
    }
}
fn spinTryLockToken(lock: *u32, max_spins: u32, token: u32) bool {
    const cap_ms: u64 = if (max_spins <= 20000) 50 else 2000;
    var start = monotonicMs();
    var spins: u32 = 0;
    while (true) {
        if (@cmpxchgWeak(u32, lock, 0, token, .acquire, .acquire) == null) return true;
        spins += 1;
        if (spins >= max_spins) return false;
        if (spins % 256 == 0) {
            const now = monotonicMs();
            if (start == 0 and now != 0) start = now;
            if (start != 0 and now != 0 and now >= start and now - start >= cap_ms) return false;
        }
        spinPause(spins);
    }
}
var jit_token_gen: u32 = 0;
var jit_token_steals: AtomicWord = 0;
fn tokenLockNext() u32 {
    while (true) {
        const t = @atomicRmw(u32, &jit_token_gen, .Add, 1, .acq_rel) +% 1;
        const masked = t & 0x7fffffff;
        if (masked != 0) return masked;
    }
}
fn tokenLockAcquire(lock: *u32, wait_ms: u64, steal_ms: u64, seen_token_in: ?*u32, seen_since_in: ?*u32) ?u32 {
    const seen_token: ?*u32 = if (seen_since_in != null) seen_token_in else null;
    const seen_since: ?*u32 = if (seen_token_in != null) seen_since_in else null;
    const token = tokenLockNext();
    var start = monotonicMs();
    var spins: u32 = 0;
    var local_seen: u32 = 0;
    var local_since: u64 = 0;
    var claim_seen: u32 = 0;
    var claim_since: u64 = 0;
    var last_sample: u64 = 0;
    var frozen_samples: u32 = 0;
    while (true) {
        const cur = @atomicLoad(u32, lock, .acquire);
        if (cur == 0) {
            if (@cmpxchgStrong(u32, lock, 0, token, .acquire, .acquire) == null) return token;
        } else if (cur != token) {
            const now = monotonicMs();
            if (seen_token) |st| {
                const seen_cur = @atomicLoad(u32, st, .acquire);
                if (seen_cur == cur) {
                    if (now != 0) {
                        const since = @atomicLoad(u32, seen_since.?, .acquire);
                        const elapsed: u32 = @as(u32, @truncate(now)) -% since;
                        if (since != 0 and elapsed >= steal_ms and elapsed < 0x80000000 and @atomicLoad(u32, lock, .acquire) == cur and @atomicLoad(u32, st, .acquire) == cur and @atomicLoad(u32, seen_since.?, .acquire) == since) {
                            if (@cmpxchgStrong(u32, lock, cur, token, .acquire, .acquire) == null) {
                                atomicIncSatWord(&jit_token_steals);
                                return token;
                            }
                            _ = @cmpxchgStrong(u32, st, cur, 0, .acq_rel, .acquire);
                        }
                    }
                } else if (seen_cur == (cur | 0x80000000)) {
                    if (claim_seen != seen_cur) {
                        claim_seen = seen_cur;
                        claim_since = now;
                    } else if (now != 0 and claim_since != 0 and now > claim_since and now - claim_since >= 100) {
                        _ = @cmpxchgStrong(u32, st, seen_cur, 0, .acq_rel, .acquire);
                        claim_seen = 0;
                        claim_since = 0;
                    } else if (now != 0 and claim_since == 0) {
                        claim_since = now;
                    }
                } else if (now != 0) {
                    if (@cmpxchgStrong(u32, st, seen_cur, cur | 0x80000000, .acq_rel, .acquire) == null) {
                        @atomicStore(u32, seen_since.?, if (@as(u32, @truncate(now)) == 0) 1 else @truncate(now), .release);
                        @atomicStore(u32, st, cur, .release);
                    }
                }
            } else {
                if (local_seen != cur) {
                    local_seen = cur;
                    local_since = now;
                } else if (now != 0 and local_since == 0) {
                    local_since = now;
                } else if (now != 0 and local_since != 0 and now > local_since and now - local_since >= steal_ms) {
                    if (@cmpxchgStrong(u32, lock, cur, token, .acquire, .acquire) == null) {
                        atomicIncSatWord(&jit_token_steals);
                        return token;
                    }
                    local_seen = 0;
                }
            }
        }
        spins += 1;
        if (spins % 1024 == 0 and jit_cache_token_tls != 0) cacheHeartbeat();
        if (spins % 256 == 0) {
            const now = monotonicMs();
            if (start == 0 and now != 0) start = now;
            if (start != 0 and now != 0 and now >= start and now - start >= wait_ms) return null;
            if (now == 0 and spins > 8000000) return null;
            if (now != 0 and now == last_sample) {
                frozen_samples += 1;
                if (frozen_samples > 16384) return null;
            } else {
                frozen_samples = 0;
                last_sample = now;
            }
        }
        spinPause(spins);
    }
}
fn tokenLockRelease(lock: *u32, token: u32) void {
    _ = @cmpxchgStrong(u32, lock, token, 0, .release, .acquire);
}
var jit_writer_mem: ?*anyopaque = null;
var jit_writer_size: usize = 0;
var jit_writer_heartbeat: AtomicWord align(64) = 0;
var jit_writer_gen: AtomicWord = 0;
var jit_cache_heartbeat: AtomicWord align(64) = 0;
var jit_icache_gen: AtomicWord align(64) = 0;
threadlocal var jit_icache_seen: AtomicWord = 0;
var jit_cache_broken: u32 = 0;
var jit_cache_broken_hb: AtomicWord = 0;
var jit_cache_broken_since: AtomicWord = 0;
threadlocal var jit_cache_token_tls: u32 = 0;
var jit_owner_pid: u32 = 0;
var jit_fork_resets: AtomicWord = 0;
threadlocal var jit_tls_pid: u32 = 0;
threadlocal var jit_fork_gave_up_pid: u32 = 0;
fn currentPidMasked() u32 {
    const raw: u32 = if (builtin.os.tag == .windows) GetCurrentProcessId() else @bitCast(getpid());
    const masked = raw & 0x7fffffff;
    return if (masked == 0) 1 else masked;
}
fn forkTlsReset() void {
    jit_fork_gave_up_pid = 0;
    jit_cache_token_tls = 0;
    jit_retired_token = 0;
    jit_probe_lock_held_tls = 0;
    jit_probing = 0;
    jit_force_baseline_tls = 0;
    jit_exec_depth_tls = 0;
    jit_exec_uncounted_readers_tls = 0;
    jit_exec_uncounted_depth_tls = 0;
    jit_exec_scope_bits = @splat(0);
    jit_exec_scope_len = 0;
    jit_exec_scope_overflow = 0;
    jit_exec_scope_overflow_adopt = 0;
    jit_exec_enter_scopes_tls = 0;
    jit_exec_adopt_scopes_tls = 0;
    jit_exec_borrowed_reader_tls = 0;
    jit_exec_ever_entered_tls = 0;
    jit_exec_ever_adopted_tls = 0;
    jit_exec_leave_underflows_tls = 0;
    jit_depth_tls = 0;
    jit_depth_leave_underflows = 0;
    jit_overflow_tls = 0;
    jit_steps_tls = 0;
    jit_step_limit_tls = @atomicLoad(AtomicWord, &jit_step_budget, .acquire);
    jit_step_overflowed_tls = 0;
    jit_exec_deadline_tls = 0;
    jit_exec_deadline_tripped_tls = 0;
    jit_exec_tick_calls_tls = 0;
    jit_interp_deadline_tls = 0;
    jit_interp_deadline_tripped_tls = 0;
    jit_interp_iter_tls = 0;
    jit_interp_base_addr = 0;
    jit_rng_state = 0;
    jit_icache_seen = @atomicLoad(AtomicWord, &jit_icache_gen, .acquire);
}
fn forkSharedReset() void {
    @atomicStore(u32, &jit_cache_lock, 0, .release);
    @atomicStore(u32, &jit_compile_lock, 0, .release);
    @atomicStore(u32, &jit_probe_lock, 0, .release);
    @atomicStore(u32, &jit_retired_lock, 0, .release);
    @atomicStore(u32, &jit_compile_seen_token, 0, .release);
    @atomicStore(u32, &jit_compile_seen_since, 0, .release);
    @atomicStore(u32, &jit_probe_seen_token, 0, .release);
    @atomicStore(u32, &jit_probe_seen_since, 0, .release);
    @atomicStore(u32, &jit_retired_seen_token, 0, .release);
    @atomicStore(u32, &jit_retired_seen_since, 0, .release);
    @atomicStore(u32, &jit_exec_readers, 0, .seq_cst);
    if (@atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst) != 0) {
        _ = restoreExec(@atomicLoad(?*anyopaque, &jit_writer_mem, .seq_cst), @atomicLoad(usize, &jit_writer_size, .seq_cst));
    }
    @atomicStore(AtomicWord, &jit_exec_writer, 0, .seq_cst);
    @atomicStore(?*anyopaque, &jit_writer_mem, null, .seq_cst);
    @atomicStore(usize, &jit_writer_size, 0, .seq_cst);
    @atomicStore(u32, &jit_cache_broken, 0, .release);
    @atomicStore(AtomicWord, &jit_cache_broken_hb, 0, .release);
    @atomicStore(AtomicWord, &jit_cache_broken_since, 0, .release);
    @atomicStore(u32, &jit_probe_transient, 0, .release);
    @atomicStore(u32, &jit_depth_counter, 0, .release);
    var pool = jit_pools;
    var scanned: usize = 0;
    while (pool) |pl| {
        scanned += 1;
        if (scanned > 16384) break;
        @atomicStore(u32, &pl.busy, 0, .release);
        pool = pl.next;
    }
    cacheHeartbeat();
    writerHeartbeat();
}
fn forkCheck() void {
    const pid = currentPidMasked();
    if (jit_tls_pid != 0 and jit_tls_pid != pid) forkTlsReset();
    jit_tls_pid = pid;
    const resetting = pid | 0x80000000;
    var start = monotonicMs();
    var spins: u32 = 0;
    while (true) {
        const owner = @atomicLoad(u32, &jit_owner_pid, .acquire);
        if (owner == pid) return;
        if (owner == resetting) {
            if (jit_fork_gave_up_pid == pid) return;
            spins += 1;
            if (spins % 1024 == 0) {
                const now = monotonicMs();
                if (start == 0 and now != 0) start = now;
                if (start != 0 and now != 0 and now >= start and now - start >= 10000) {
                    jit_fork_gave_up_pid = pid;
                    return;
                }
                if (now == 0 and spins > 8000000) {
                    jit_fork_gave_up_pid = pid;
                    return;
                }
            }
            spinPause(spins);
            continue;
        }
        if (owner == 0) {
            if (@cmpxchgStrong(u32, &jit_owner_pid, 0, pid, .acq_rel, .acquire) == null) return;
            continue;
        }
        if (@cmpxchgStrong(u32, &jit_owner_pid, owner, resetting, .acq_rel, .acquire) == null) {
            forkSharedReset();
            forkTlsReset();
            jit_tls_pid = pid;
            atomicIncSatWord(&jit_fork_resets);
            @atomicStore(u32, &jit_owner_pid, pid, .release);
            return;
        }
    }
}
var jit_broken_dedicated_bytes: usize = 0;
fn cacheHeartbeat() void {
    _ = @atomicRmw(AtomicWord, &jit_cache_heartbeat, .Add, 1, .acq_rel);
}
fn cacheBrokenElapsedOk(now: u64) bool {
    const since: u64 = @atomicLoad(AtomicWord, &jit_cache_broken_since, .acquire);
    if (since == 0 or now == 0) return false;
    const elapsed: u32 = @as(u32, @truncate(now)) -% @as(u32, @truncate(since));
    return elapsed >= 20000 and elapsed < 0x80000000;
}
fn cacheTryLock(max_spins: u32) bool {
    forkCheck();
    if (jit_cache_token_tls != 0) return false;
    const token = tokenLockNext();
    if (@atomicLoad(u32, &jit_cache_broken, .acquire) != 0) {
        const held = @atomicLoad(u32, &jit_cache_lock, .acquire);
        const hb = @atomicLoad(AtomicWord, &jit_cache_heartbeat, .acquire);
        if (held != 0) {
            if (held == token) return false;
            const broken_hb = @atomicLoad(AtomicWord, &jit_cache_broken_hb, .acquire);
            if (hb != broken_hb) {
                const now = monotonicMs();
                if (now != 0 and @cmpxchgStrong(AtomicWord, &jit_cache_broken_hb, broken_hb, hb, .acq_rel, .acquire) == null) {
                    const since_trunc: u32 = @truncate(now);
                    @atomicStore(AtomicWord, &jit_cache_broken_since, if (since_trunc == 0) 1 else since_trunc, .release);
                }
                return false;
            }
            if (!cacheBrokenElapsedOk(monotonicMs())) return false;
            if (@atomicLoad(AtomicWord, &jit_cache_heartbeat, .acquire) != hb) return false;
            if (@cmpxchgStrong(u32, &jit_cache_lock, held, token, .acquire, .acquire) != null) return false;
            atomicIncSatWord(&jit_token_steals);
        } else {
            if (hb == @atomicLoad(AtomicWord, &jit_cache_broken_hb, .acquire) and !cacheBrokenElapsedOk(monotonicMs())) return false;
            if (!spinTryLockToken(&jit_cache_lock, max_spins, token)) return false;
        }
        @atomicStore(u32, &jit_cache_broken, 0, .release);
        @atomicStore(AtomicWord, &jit_cache_broken_since, 0, .release);
        jit_cache_token_tls = token;
        cacheHeartbeat();
        return true;
    }
    if (!spinTryLockToken(&jit_cache_lock, max_spins, token)) return false;
    jit_cache_token_tls = token;
    cacheHeartbeat();
    return true;
}
fn cacheTryLockLong() bool {
    if (cacheTryLock(200000)) return true;
    if (@atomicLoad(u32, &jit_cache_broken, .acquire) != 0) return false;
    var hb = @atomicLoad(AtomicWord, &jit_cache_heartbeat, .acquire);
    var stale_since = monotonicMs();
    var deadline: u64 = if (stale_since == 0) 0 else stale_since +| 12000;
    var spins: u32 = 0;
    while (true) {
        if (cacheTryLock(200000)) return true;
        if (@atomicLoad(u32, &jit_cache_broken, .acquire) != 0) return false;
        const now = monotonicMs();
        const cur = @atomicLoad(AtomicWord, &jit_cache_heartbeat, .acquire);
        if (cur != hb) {
            hb = cur;
            stale_since = now;
        } else if (now != 0 and stale_since != 0 and now > stale_since and now - stale_since >= 10000 and @atomicLoad(u32, &jit_cache_lock, .acquire) != 0 and @atomicLoad(AtomicWord, &jit_cache_heartbeat, .acquire) == cur) {
            @atomicStore(AtomicWord, &jit_cache_broken_hb, cur, .release);
            @atomicStore(AtomicWord, &jit_cache_broken_since, if (@as(u32, @truncate(now)) == 0) 1 else @as(u32, @truncate(now)), .release);
            @atomicStore(u32, &jit_cache_broken, 1, .release);
            return false;
        }
        spins += 1;
        if (deadline == 0 and now != 0) {
            deadline = now +| 12000;
            if (stale_since == 0) stale_since = now;
        }
        if (deadline != 0 and now != 0 and now >= deadline) return false;
        if (now == 0 and spins > 8) return false;
        if (spins > 128) return false;
    }
}
fn cacheTryLockEventually() bool {
    return cacheTryLockLong();
}
fn cacheUnlock() void {
    cacheHeartbeat();
    if (jit_cache_token_tls != 0) tokenLockRelease(&jit_cache_lock, jit_cache_token_tls);
    jit_cache_token_tls = 0;
}
fn recoverClaimedWriter() void {
    if (@cmpxchgStrong(AtomicWord, &jit_exec_writer, 3, 4, .seq_cst, .seq_cst) != null) return;
    writerHeartbeat();
    const ok = restoreExec(@atomicLoad(?*anyopaque, &jit_writer_mem, .seq_cst), @atomicLoad(usize, &jit_writer_size, .seq_cst));
    writerHeartbeat();
    _ = @cmpxchgStrong(AtomicWord, &jit_exec_writer, 4, if (ok) @as(AtomicWord, 0) else @as(AtomicWord, 2), .seq_cst, .seq_cst);
}
fn restoreExec(mem: ?*anyopaque, size: usize) bool {
    const m = mem orelse return true;
    if (size == 0) return true;
    if (builtin.os.tag == .windows) {
        var old_protect: u32 = 0;
        return VirtualProtect(m, size, 0x20, &old_protect) != 0;
    }
    return mprotect(m, size, 1 | 4) == 0;
}
fn icacheGenBump() void {
    if (comptime builtin.cpu.arch == .riscv64 or builtin.cpu.arch == .riscv32 or builtin.cpu.arch == .loongarch64 or builtin.cpu.arch == .aarch64 or builtin.cpu.arch == .arm or builtin.cpu.arch == .thumb) {
        var cur = @atomicLoad(AtomicWord, &jit_icache_gen, .acquire);
        while (true) {
            const next: AtomicWord = if (cur == std.math.maxInt(AtomicWord)) 1 else cur + 1;
            if (@cmpxchgWeak(AtomicWord, &jit_icache_gen, cur, next, .acq_rel, .acquire)) |seen| {
                cur = seen;
            } else return;
        }
    }
}
fn icacheSync() void {
    if (comptime builtin.cpu.arch == .riscv64 or builtin.cpu.arch == .riscv32 or builtin.cpu.arch == .loongarch64 or builtin.cpu.arch == .aarch64 or builtin.cpu.arch == .arm or builtin.cpu.arch == .thumb) {
        const gen = @atomicLoad(AtomicWord, &jit_icache_gen, .acquire);
        if (gen != jit_icache_seen) {
            if (comptime builtin.cpu.arch == .riscv64 or builtin.cpu.arch == .riscv32) {
                asm volatile ("fence.i" ::: .{ .memory = true });
            } else if (comptime builtin.cpu.arch == .loongarch64) {
                asm volatile ("ibar 0" ::: .{ .memory = true });
            } else {
                asm volatile ("isb" ::: .{ .memory = true });
            }
            jit_icache_seen = gen;
        }
    }
}
export fn if_jit_cache_broken() c_int {
    return if (@atomicLoad(u32, &jit_cache_broken, .acquire) != 0) 1 else 0;
}
export fn if_jit_exec_poisoned() c_int {
    const w = @atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst);
    return if (w == 2 or w == 3 or w == 4) 1 else 0;
}
threadlocal var jit_exec_depth_tls: u32 = 0;
threadlocal var jit_exec_uncounted_readers_tls: u32 = 0;
threadlocal var jit_exec_uncounted_depth_tls: u32 = 0;
threadlocal var jit_exec_scope_bits: [512]u64 = @splat(0);
threadlocal var jit_exec_scope_len: u32 = 0;
threadlocal var jit_exec_scope_overflow: u32 = 0;
threadlocal var jit_exec_scope_overflow_adopt: u32 = 0;
threadlocal var jit_exec_enter_scopes_tls: u32 = 0;
threadlocal var jit_exec_adopt_scopes_tls: u32 = 0;
threadlocal var jit_exec_borrowed_reader_tls: u32 = 0;
threadlocal var jit_exec_ever_entered_tls: u32 = 0;
threadlocal var jit_exec_ever_adopted_tls: u32 = 0;
threadlocal var jit_exec_leave_underflows_tls: u32 = 0;
fn execScopePush(adopt: bool) void {
    if (adopt) {
        if (jit_exec_adopt_scopes_tls < 0x7fffffff) jit_exec_adopt_scopes_tls += 1;
    } else {
        if (jit_exec_enter_scopes_tls < 0x7fffffff) jit_exec_enter_scopes_tls += 1;
    }
    if (jit_exec_scope_len < 32768) {
        const word = jit_exec_scope_len / 64;
        const bit = @as(u64, 1) << @intCast(jit_exec_scope_len % 64);
        if (adopt) {
            jit_exec_scope_bits[word] |= bit;
        } else {
            jit_exec_scope_bits[word] &= ~bit;
        }
        jit_exec_scope_len += 1;
    } else {
        if (jit_exec_scope_overflow < 0x7fffffff) jit_exec_scope_overflow += 1;
        if (adopt and jit_exec_scope_overflow_adopt < 0x7fffffff) jit_exec_scope_overflow_adopt += 1;
    }
}
fn execScopePopAdopt() bool {
    if (jit_exec_scope_overflow > 0) {
        jit_exec_scope_overflow -= 1;
        if (jit_exec_scope_overflow_adopt > 0) {
            jit_exec_scope_overflow_adopt -= 1;
            if (jit_exec_adopt_scopes_tls > 0) jit_exec_adopt_scopes_tls -= 1;
            return true;
        }
        if (jit_exec_enter_scopes_tls > 0) jit_exec_enter_scopes_tls -= 1;
        return false;
    }
    if (jit_exec_scope_len == 0) {
        if (jit_exec_enter_scopes_tls > 0) jit_exec_enter_scopes_tls -= 1;
        return false;
    }
    jit_exec_scope_len -= 1;
    const word = jit_exec_scope_len / 64;
    const bit = @as(u64, 1) << @intCast(jit_exec_scope_len % 64);
    const adopt = (jit_exec_scope_bits[word] & bit) != 0;
    if (adopt) {
        if (jit_exec_adopt_scopes_tls > 0) jit_exec_adopt_scopes_tls -= 1;
    } else {
        if (jit_exec_enter_scopes_tls > 0) jit_exec_enter_scopes_tls -= 1;
    }
    return adopt;
}
fn execEnterDepthCounted() void {
    if (jit_exec_depth_tls < 0x7fffffff) {
        jit_exec_depth_tls += 1;
    } else if (jit_exec_uncounted_depth_tls < 0x7fffffff) {
        jit_exec_uncounted_depth_tls += 1;
    }
}
fn execEnterBounded(ms_budget: u64, bounded: bool, adopt: bool) bool {
    forkCheck();
    var deadline_ms: u64 = 0;
    var spins: u32 = 0;
    var last_hb = @atomicLoad(AtomicWord, &jit_writer_heartbeat, .acquire);
    var stale_spins: u32 = 0;
    var stale_since = monotonicMs();
    var poison_since: u64 = 0;
    var poison_spins: u32 = 0;
    var poison_tried = false;
    var last_sample: u64 = 0;
    var frozen_samples: u32 = 0;
    while (true) {
        const w = @atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst);
        if (w != 2) poison_tried = false;
        if (w == 0) {
            const counted = atomicIncSatU32(&jit_exec_readers, 0x7fffffff);
            if (@atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst) == 0) {
                if (!counted and jit_exec_uncounted_readers_tls < 0x7fffffff) jit_exec_uncounted_readers_tls += 1;
                if (adopt) {
                    jit_exec_ever_adopted_tls = 1;
                } else {
                    jit_exec_ever_entered_tls = 1;
                }
                if (jit_exec_scope_len == 0 and jit_exec_scope_overflow == 0) stepBudgetResetTls();
                execEnterDepthCounted();
                execScopePush(adopt);
                icacheSync();
                return true;
            }
            if (counted) _ = @atomicRmw(u32, &jit_exec_readers, .Sub, 1, .seq_cst);
        }
        spins += 1;
        if (bounded and (spins == 1 or spins % 64 == 0)) {
            const now = monotonicMs();
            if (now != 0 and deadline_ms == 0) deadline_ms = now +| ms_budget;
            if (deadline_ms != 0 and now != 0 and now >= deadline_ms) return false;
            if (now == 0 and spins > 2000000) return false;
        }
        const hb = @atomicLoad(AtomicWord, &jit_writer_heartbeat, .acquire);
        if (hb != last_hb) {
            last_hb = hb;
            stale_spins = 0;
            stale_since = 0;
        } else {
            stale_spins += 1;
        }
        if (spins % 1024 == 0) {
            const now = monotonicMs();
            if (stale_since == 0) stale_since = now;
            if (w == 2 and poison_since == 0) poison_since = now;
            if (w != 2) poison_since = 0;
            if (now != 0 and now == last_sample) {
                frozen_samples += 1;
            } else {
                frozen_samples = 0;
                last_sample = now;
            }
            if (bounded and frozen_samples > 8192) return false;
        }
        if (w == 2) {
            poison_spins += 1;
            if (!poison_tried) {
                poison_tried = true;
                if (@cmpxchgStrong(AtomicWord, &jit_exec_writer, 2, 3, .seq_cst, .seq_cst) == null) recoverClaimedWriter();
            }
            if (!bounded and spins % 1024 == 0) {
                const now = monotonicMs();
                const poison_dead = (now != 0 and poison_since != 0 and now > poison_since and now - poison_since >= 5000) or ((now == 0 or frozen_samples > 8192) and poison_spins > 5000000);
                if (poison_dead and @atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst) == 2) {
                    if (@cmpxchgStrong(AtomicWord, &jit_exec_writer, 2, 3, .seq_cst, .seq_cst) == null) recoverClaimedWriter();
                    poison_since = 0;
                    poison_spins = 0;
                    frozen_samples = 0;
                    last_sample = 0;
                }
            }
        } else if (w != 0 and w != 2 and stale_spins > 5000000 and spins % 1024 == 0 and blk: {
            const now = monotonicMs();
            break :blk (stale_since != 0 and now > stale_since and now - stale_since >= 10000) or ((now == 0 or frozen_samples > 8192) and stale_spins > 60000000);
        }) {
            if (w == 3 or @cmpxchgStrong(AtomicWord, &jit_exec_writer, w, 3, .seq_cst, .seq_cst) == null) recoverClaimedWriter();
            stale_spins = 0;
            stale_since = 0;
            last_hb = @atomicLoad(AtomicWord, &jit_writer_heartbeat, .acquire);
        }
        spinPause(spins);
    }
}
export fn if_jit_exec_enter() void {
    _ = execEnterBounded(0, false, false);
}
export fn if_jit_exec_try_enter_ms(ms: u32) c_int {
    return if (execEnterBounded(if (ms > 60000) 60000 else ms, true, false)) 1 else 0;
}
fn execReaderRelease() void {
    const prev = atomicDecClampU32(&jit_exec_readers);
    if (prev == 0) return;
    if (prev == 1 and @atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst) == 0) {
        if (cacheTryLock(20000)) {
            jitProcessRetiredLockedLimit(32);
            cacheUnlock();
        }
    }
}
export fn if_jit_exec_leave() void {
    forkCheck();
    if (jit_exec_scope_len == 0 and jit_exec_scope_overflow == 0 and jit_exec_ever_entered_tls == 0 and jit_exec_ever_adopted_tls == 0 and jit_exec_enter_scopes_tls == 0 and jit_exec_adopt_scopes_tls == 0 and jit_exec_borrowed_reader_tls == 0) {
        if (jit_exec_leave_underflows_tls != std.math.maxInt(u32)) jit_exec_leave_underflows_tls += 1;
    }
    if (jit_exec_scope_len == 0 and jit_exec_scope_overflow == 0 and (jit_exec_ever_entered_tls != 0 or jit_exec_ever_adopted_tls != 0) and jit_exec_enter_scopes_tls == 0 and jit_exec_adopt_scopes_tls == 0 and jit_exec_borrowed_reader_tls == 0) {
        if (jit_exec_leave_underflows_tls != std.math.maxInt(u32)) jit_exec_leave_underflows_tls += 1;
        return;
    }
    if (execScopePopAdopt()) {
        if (jit_exec_adopt_scopes_tls > 0) return;
        if (jit_exec_borrowed_reader_tls == 0) return;
        jit_exec_borrowed_reader_tls = 0;
        if (jit_exec_uncounted_depth_tls > 0) {
            jit_exec_uncounted_depth_tls -= 1;
        } else if (jit_exec_depth_tls > 0) jit_exec_depth_tls -= 1;
        if (jit_exec_uncounted_readers_tls > 0) {
            jit_exec_uncounted_readers_tls -= 1;
            return;
        }
        execReaderRelease();
        return;
    }
    if (jit_exec_uncounted_depth_tls > 0) {
        jit_exec_uncounted_depth_tls -= 1;
    } else if (jit_exec_depth_tls > 0) jit_exec_depth_tls -= 1;
    if (jit_exec_uncounted_readers_tls > 0) {
        jit_exec_uncounted_readers_tls -= 1;
        return;
    }
    execReaderRelease();
}
export fn if_jit_overflow_count() u64 {
    return @atomicLoad(u32, &jit_overflow_counter, .acquire);
}
pub const JitDepthState = extern struct {
    depth: ?*u32 = null,
    overflow: ?*u32 = null,
    limit: u32 = 8192,
};
export fn if_jit_depth_state(out: ?*JitDepthState) void {
    const o = out orelse return;
    o.* = .{ .depth = &jit_depth_counter, .overflow = &jit_overflow_counter, .limit = @atomicLoad(u32, &jit_next_depth_limit, .acquire) };
}
threadlocal var jit_depth_tls: u32 = 0;
threadlocal var jit_depth_leave_underflows: u32 = 0;
threadlocal var jit_overflow_tls: u64 = 0;
var jit_step_budget: AtomicWord = 0;
var jit_step_overflows: AtomicWord = 0;
threadlocal var jit_steps_tls: u64 = 0;
threadlocal var jit_step_limit_tls: u64 = 0;
threadlocal var jit_step_overflowed_tls: u32 = 0;
var jit_exec_deadline_ms: AtomicWord = 0;
var jit_exec_deadline_overflows: AtomicWord = 0;
threadlocal var jit_exec_deadline_tls: u64 = 0;
threadlocal var jit_exec_deadline_tripped_tls: u32 = 0;
threadlocal var jit_exec_tick_calls_tls: u64 = 0;
var jit_interp_deadline_ms: AtomicWord = 0;
var jit_interp_deadline_overflows: AtomicWord = 0;
threadlocal var jit_interp_deadline_tls: u64 = 0;
threadlocal var jit_interp_deadline_tripped_tls: u32 = 0;
threadlocal var jit_interp_iter_tls: u32 = 0;
fn stepBudgetResetTls() void {
    jit_steps_tls = 0;
    jit_step_overflowed_tls = 0;
    jit_step_limit_tls = @atomicLoad(AtomicWord, &jit_step_budget, .acquire);
    jit_exec_deadline_tripped_tls = 0;
    jit_exec_tick_calls_tls = 0;
    jit_exec_deadline_tls = 0;
    const dl_ms = @atomicLoad(AtomicWord, &jit_exec_deadline_ms, .acquire);
    if (dl_ms != 0) {
        const now_ms = monotonicMs();
        if (now_ms != 0) jit_exec_deadline_tls = now_ms +| dl_ms;
    }
}
export fn if_jit_step_tick(n: u32) c_int {
    if (jit_exec_deadline_tripped_tls != 0) return 0;
    if (jit_step_limit_tls == 0 and jit_exec_deadline_tls == 0) return 1;
    if (jit_step_limit_tls != 0) {
        jit_steps_tls +|= n;
        if (jit_steps_tls > jit_step_limit_tls) {
            if (jit_step_overflowed_tls == 0) {
                jit_step_overflowed_tls = 1;
                atomicIncSatWord(&jit_step_overflows);
            }
            return 0;
        }
    }
    if (jit_exec_deadline_tls != 0) {
        jit_exec_tick_calls_tls +|= if (n == 0) 1 else n;
        if (jit_exec_tick_calls_tls >= 1024) {
            jit_exec_tick_calls_tls = 0;
            const now_ms = monotonicMs();
            if (now_ms != 0 and now_ms >= jit_exec_deadline_tls) {
                if (jit_exec_deadline_tripped_tls == 0) {
                    jit_exec_deadline_tripped_tls = 1;
                    atomicIncSatWord(&jit_exec_deadline_overflows);
                }
                return 0;
            }
        }
    }
    return 1;
}
fn noteOverflow() void {
    if (jit_overflow_tls != std.math.maxInt(u64)) jit_overflow_tls += 1;
    _ = atomicIncSatU32(&jit_overflow_counter, std.math.maxInt(u32));
    atomicIncSatWord(&jit_overflow_total);
}
fn overflowHelper() callconv(.c) f64 {
    noteOverflow();
    return 0.0;
}
var jit_zero_args: [MAX_NARGS]f64 = @splat(0);
fn depthEnterHelper(args: ?*anyopaque, limit: u32) callconv(.c) ?*anyopaque {
    const lim: u32 = if (limit < 16) 16 else if (limit > 65536) 65536 else limit;
    if (jit_depth_tls >= lim) {
        noteOverflow();
        return null;
    }
    if (jit_depth_tls == 0) stepBudgetResetTls();
    jit_depth_tls += 1;
    return args orelse @ptrCast(&jit_zero_args);
}
fn depthLeaveHelper(x: f64) callconv(.c) f64 {
    if (jit_depth_tls > 0) {
        jit_depth_tls -= 1;
    } else if (jit_depth_leave_underflows != std.math.maxInt(u32)) {
        jit_depth_leave_underflows += 1;
    }
    return x;
}
export fn if_jit_opt_depth_enter(limit: u32) c_int {
    const lim: u32 = if (limit < 16) 16 else if (limit > 65536) 65536 else limit;
    if (jit_depth_tls >= lim) {
        noteOverflow();
        return 0;
    }
    if (jit_depth_tls == 0) stepBudgetResetTls();
    jit_depth_tls += 1;
    return 1;
}
export fn if_jit_opt_depth_leave() void {
    if (jit_depth_tls > 0) {
        jit_depth_tls -= 1;
    } else if (jit_depth_leave_underflows != std.math.maxInt(u32)) {
        jit_depth_leave_underflows += 1;
    }
}
threadlocal var jit_rng_state: u64 = 0;
var jit_rng_seed_counter: AtomicWord align(64) = 0;
export fn if_math_random() callconv(.c) f64 {
    if (jit_rng_state == 0) {
        const n = @atomicRmw(AtomicWord, &jit_rng_seed_counter, .Add, 1, .acq_rel);
        jit_rng_state = @as(u64, @intFromPtr(&jit_rng_state)) ^ 0x9e3779b97f4a7c15 ^ (@as(u64, n) *% 0x2545f4914f6cdd1d) ^ (@as(u64, @atomicLoad(u32, &jit_overflow_counter, .acquire)) << 32) ^ (@as(u64, currentPidMasked()) *% 0x9e3779b97f4a7c15) ^ (monotonicMs() *% 0xbf58476d1ce4e5b9);
        if (jit_rng_state == 0) jit_rng_state = 0x2545f4914f6cdd1d;
    }
    jit_rng_state = jit_rng_state *% 6364136223846793005 +% 1442695040888963407;
    var z = jit_rng_state;
    z = (z ^ (z >> 30)) *% 0xbf58476d1ce4e5b9;
    z = (z ^ (z >> 27)) *% 0x94d049bb133111eb;
    z = z ^ (z >> 31);
    return @as(f64, @floatFromInt(z >> 11)) / 9007199254740992.0;
}
export fn if_jit_set_code_cache_budget(bytes: usize) c_int {
    const cap: usize = if (@sizeOf(usize) == 4) 512 * 1024 * 1024 else 2 * 1024 * 1024 * 1024;
    const clamped = bytes > cap;
    @atomicStore(usize, &jit_cache_budget, if (clamped) cap else bytes, .release);
    if (!cacheTryLockLong()) return if (clamped) abi.ERR_UNSUPPORTED else abi.OK;
    if (bytes == 0) {
        _ = trimLocked(true);
    } else {
        trimForBudgetLocked(0);
    }
    cacheUnlock();
    return if (clamped) abi.ERR_UNSUPPORTED else abi.OK;
}
export fn if_jit_get_code_cache_budget() usize {
    return @atomicLoad(usize, &jit_cache_budget, .acquire);
}
export fn if_jit_set_code_cache_pool_size(bytes: usize) c_int {
    @atomicStore(usize, &jit_pool_size, if (bytes < 4096) 4096 else if (bytes > 1024 * 1024) 1024 * 1024 else bytes, .release);
    return if (bytes < 4096 or bytes > 1024 * 1024) abi.ERR_UNSUPPORTED else abi.OK;
}
pub const IllcaJitCacheStats = extern struct {
    budget: usize = 0,
    pool_size: usize = 0,
    pool_bytes: usize = 0,
    dedicated_bytes: usize = 0,
    allocated_bytes: usize = 0,
    live_code_bytes: usize = 0,
    live_blocks: u64 = 0,
    pools: u64 = 0,
    compiles: u64 = 0,
    budget_denials: u64 = 0,
};
export fn if_jit_code_cache_stats(out: ?*IllcaJitCacheStats) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (!cacheTryLock(200000)) {
        o.* = .{};
        return abi.ERR_UNSUPPORTED;
    }
    jitProcessRetiredLockedLimit(128);
    const pools: u64 = jit_pool_count;
    o.* = .{
        .budget = @atomicLoad(usize, &jit_cache_budget, .acquire),
        .pool_size = @atomicLoad(usize, &jit_pool_size, .acquire),
        .pool_bytes = @atomicLoad(usize, &jit_pool_bytes, .acquire),
        .dedicated_bytes = @atomicLoad(usize, &jit_dedicated_bytes, .acquire),
        .allocated_bytes = satAddUsize(satAddUsize(@atomicLoad(usize, &jit_pool_bytes, .acquire), @atomicLoad(usize, &jit_dedicated_bytes, .acquire)), @atomicLoad(usize, &jit_broken_dedicated_bytes, .acquire)),
        .live_code_bytes = @atomicLoad(usize, &jit_live_code_bytes, .acquire),
        .live_blocks = @atomicLoad(AtomicWord, &jit_live_blocks, .acquire),
        .pools = pools,
        .compiles = @atomicLoad(AtomicWord, &jit_cache_compiles, .acquire),
        .budget_denials = @atomicLoad(AtomicWord, &jit_cache_denials, .acquire),
    };
    cacheUnlock();
    return abi.OK;
}

fn stackNeed(op: c_int, arg: c_int) i32 {
    return switch (op) {
        OP_STORE_LOCAL, OP_POP, OP_JZ, OP_NEG, OP_SQRT, OP_MATH1, OP_DUP => 1,
        OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_MATH2 => 2,
        OP_CALL_SELF => if (arg < 0) 0 else if (arg > MAX_NARGS) MAX_NARGS else arg,
        else => 0,
    };
}
fn stackEffect(op: c_int, arg: c_int) i32 {
    return switch (op) {
        OP_CONST, OP_LOAD_ARG, OP_LOAD_LOCAL, OP_DUP, OP_RANDOM => 1,
        OP_STORE_LOCAL, OP_POP, OP_JZ => -1,
        OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_MATH2 => -1,
        OP_CALL_SELF => 1 - (if (arg < 0) 0 else if (arg > MAX_NARGS) MAX_NARGS else arg),
        else => 0,
    };
}

const DepthMap = struct {
    lo: [*]i32,
    hi: [*]i32,
    base: ?*anyopaque = null,
    max_hi: i32 = 0,
    saturated: bool = false,
    has_new_math: bool = false,
    max_load_arg: c_int = -1,
    underflow_possible: bool = false,
    depth_inconsistent: bool = false,
    opt_limit_exceeded: bool = false,
    has_loop: bool = false,
    emit_work: usize = 0,
    fn free(self: *DepthMap) void {
        if (self.base) |b| {
            c.free(b);
            self.base = null;
        }
    }
    fn reachable(self: *const DepthMap, pc: usize) bool {
        return self.hi[pc] >= 0;
    }
};

fn analyzeDepths(prog: *const abi.BcProgram, stackcap: c_int, out: *DepthMap) c_int {
    const len = prog.len;
    if (len == 0 or len > MAX_INSTRS or prog.instrs == null) return abi.ERR_INVALID;
    const total = len * (@sizeOf(i32) * 2 + @sizeOf(u32) + 4) + 16;
    const raw = c.malloc(total) orelse return abi.ERR_OOM;
    const bytes: [*]u8 = @ptrCast(raw);
    const lo: [*]i32 = @ptrCast(@alignCast(bytes));
    const hi: [*]i32 = @ptrCast(@alignCast(bytes + len * @sizeOf(i32)));
    const work: [*]u32 = @ptrCast(@alignCast(bytes + len * @sizeOf(i32) * 2));
    const queued: [*]u8 = bytes + len * (@sizeOf(i32) * 2 + @sizeOf(u32));
    const back: [*]u8 = queued + len;
    const hi_drops: [*]u8 = back + len;
    const lo_drops: [*]u8 = hi_drops + len;
    _ = c.memset(queued, 0, len * 4);
    const instrs = prog.instrs.?;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        lo[i] = stackcap + 1;
        hi[i] = -1;
        const in = instrs[i];
        if ((in.op == OP_JMP or in.op == OP_JZ) and in.arg >= 0 and @as(usize, @intCast(in.arg)) < len and @as(usize, @intCast(in.arg)) <= i) {
            back[@intCast(in.arg)] = 1;
        }
    }
    lo[0] = 0;
    hi[0] = 0;
    var nwork: usize = 0;
    work[nwork] = 0;
    nwork += 1;
    queued[0] = 1;
    var pops: usize = 0;
    const pop_cap = len * 24 + 16384;
    var max_hi: i32 = 0;
    var saturated = false;
    var widen_all = false;
    while (nwork > 0) {
        nwork -= 1;
        const pc: usize = work[nwork];
        queued[pc] = 0;
        pops += 1;
        if (pops > pop_cap and !widen_all) {
            widen_all = true;
            saturated = true;
        }
        const in = instrs[pc];
        if (hi[pc] > max_hi) max_hi = hi[pc];
        var nlo = lo[pc] + stackEffect(in.op, in.arg);
        var nhi = hi[pc] + stackEffect(in.op, in.arg);
        if (nlo < 0) nlo = 0;
        if (nhi < 0) nhi = 0;
        if (nhi > stackcap) {
            nhi = stackcap;
            saturated = true;
        }
        if (nhi > max_hi) max_hi = nhi;
        var succ: [2]i64 = .{ -1, -1 };
        if (in.op == OP_JMP) {
            succ[0] = in.arg;
        } else if (in.op == OP_JZ) {
            succ[0] = @intCast(pc + 1);
            succ[1] = in.arg;
        } else if (in.op != OP_RET) {
            succ[0] = @intCast(pc + 1);
        }
        for (succ) |t| {
            if (t < 0 or t >= @as(i64, @intCast(len))) continue;
            const ti: usize = @intCast(t);
            var thi = nhi;
            var tlo = nlo;
            if (hi[ti] >= 0 and thi > hi[ti] and (widen_all or back[ti] != 0)) {
                hi_drops[ti] +|= 1;
                if (widen_all or hi_drops[ti] >= 3) {
                    thi = stackcap;
                    saturated = true;
                }
            }
            if (hi[ti] >= 0 and tlo < lo[ti] and (widen_all or back[ti] != 0)) {
                lo_drops[ti] +|= 1;
                if (widen_all or lo_drops[ti] >= 3) tlo = 0;
            }
            var changed = false;
            if (tlo < lo[ti]) {
                lo[ti] = tlo;
                changed = true;
            }
            if (thi > hi[ti]) {
                hi[ti] = thi;
                changed = true;
            }
            if (changed and queued[ti] == 0) {
                if (nwork >= len) {
                    c.free(raw);
                    return abi.ERR_INVALID;
                }
                queued[ti] = 1;
                work[nwork] = @intCast(ti);
                nwork += 1;
            }
        }
    }
    out.* = .{ .lo = lo, .hi = hi, .base = raw, .max_hi = max_hi, .saturated = saturated };
    return abi.OK;
}

fn validateDepths(prog: ?*const abi.BcProgram, layout: ?*Layout, depths_out: ?*DepthMap) c_int {
    const p = prog orelse return abi.ERR_INVALID;
    const instrs = p.instrs orelse return abi.ERR_INVALID;
    if (p.len == 0 or p.len > MAX_INSTRS) return abi.ERR_INVALID;
    if (p.nargs < 0 or p.nargs > MAX_NARGS) return abi.ERR_INVALID;
    if (p.nlocals < 0 or p.nlocals > MAX_LOCALS) return abi.ERR_INVALID;
    if (p.max_stack < 0) return abi.ERR_INVALID;
    const declared: c_int = if (p.max_stack < 16) 16 else if (p.max_stack > MAX_STACK) MAX_STACK else p.max_stack;
    var depths: DepthMap = undefined;
    const drc = analyzeDepths(p, MAX_STACK, &depths);
    if (drc != abi.OK) return drc;
    if (p.len > 100000 or p.nargs > 256 or p.nlocals > 1024 or p.max_stack > MAX_STACK) depths.opt_limit_exceeded = true;
    var maxargc: c_int = 0;
    var has_self_call = false;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        const in = instrs[i];
        if ((in.op == OP_MATH1 and (in.arg < 0 or in.arg > 21)) or (in.op == OP_MATH2 and (in.arg < 0 or in.arg > 3))) depths.has_new_math = true;
        if (in.op == OP_CALL_SELF and in.arg > 256) depths.opt_limit_exceeded = true;
        if (!depths.reachable(i)) {
            const unreachable_bad = switch (in.op) {
                OP_CONST, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_NEG, OP_SQRT, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_RET, OP_POP, OP_DUP, OP_RANDOM => false,
                OP_MATH1 => math1Fn(in.arg) == null,
                OP_MATH2 => math2Fn(in.arg) == null,
                OP_LOAD_ARG => in.arg < 0 or in.arg >= p.nargs,
                OP_LOAD_LOCAL, OP_STORE_LOCAL => in.arg < 0 or in.arg >= p.nlocals,
                OP_JMP, OP_JZ => in.arg < 0 or @as(usize, @intCast(in.arg)) > p.len,
                OP_CALL_SELF => in.arg < 0 or in.arg > MAX_NARGS,
                else => true,
            };
            if (unreachable_bad) depths.has_new_math = true;
            continue;
        }
        depths.emit_work += 1;
        if ((in.op == OP_JMP or in.op == OP_JZ) and in.arg >= 0 and @as(usize, @intCast(in.arg)) <= i) depths.has_loop = true;
        if (in.op == OP_CALL_SELF and in.arg > 0) depths.emit_work += @intCast(if (in.arg > p.nargs) in.arg else p.nargs);
        if (in.op == OP_LOAD_ARG and in.arg > depths.max_load_arg) depths.max_load_arg = in.arg;
        if (depths.lo[i] < stackNeed(in.op, in.arg)) depths.underflow_possible = true;
        if (depths.lo[i] != depths.hi[i]) depths.depth_inconsistent = true;
        const bad = switch (in.op) {
            OP_CONST, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_NEG, OP_SQRT, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_RET, OP_POP, OP_DUP, OP_RANDOM => false,
            OP_MATH1 => math1Fn(in.arg) == null,
            OP_MATH2 => math2Fn(in.arg) == null,
            OP_LOAD_ARG => in.arg < 0 or in.arg >= p.nargs,
            OP_LOAD_LOCAL, OP_STORE_LOCAL => in.arg < 0 or in.arg >= p.nlocals,
            OP_JMP, OP_JZ => in.arg < 0 or @as(usize, @intCast(in.arg)) > p.len,
            OP_CALL_SELF => blk: {
                if (in.arg < 0 or in.arg > MAX_NARGS) break :blk true;
                if (in.arg > maxargc) maxargc = in.arg;
                has_self_call = true;
                break :blk false;
            },
            else => true,
        };
        if (bad) {
            depths.free();
            return abi.ERR_INVALID;
        }
    }
    if (!depths.saturated and p.max_stack < depths.max_hi) depths.opt_limit_exceeded = true;
    var stackcap: c_int = declared;
    if (!depths.saturated) {
        stackcap = depths.max_hi;
        if (stackcap < 1) stackcap = 1;
    }
    if (layout) |l| {
        l.nargs = p.nargs;
        l.nlocals = p.nlocals;
        l.stackcap = stackcap;
        l.callcap = if (maxargc > p.nargs) maxargc else p.nargs;
        if (l.callcap < 1) l.callcap = 1;
        l.slots = l.nlocals + l.stackcap + l.callcap + 10;
        l.has_self_call = has_self_call;
    }
    if (depths_out) |d| {
        d.* = depths;
    } else {
        depths.free();
    }
    return abi.OK;
}
fn emitWorkExceeded(depths: *const DepthMap) bool {
    return depths.emit_work > 16777216;
}
fn optSkipReason(depths: *const DepthMap) c_int {
    var reason: c_int = 0;
    if (depths.has_new_math) reason |= 1;
    if (depths.underflow_possible) reason |= 2;
    if (depths.saturated) reason |= 4;
    if (depths.depth_inconsistent) reason |= 8;
    if (depths.opt_limit_exceeded) reason |= 16;
    return reason;
}
fn effectiveDepthLimit(layout: *const Layout, limit_in: u32) u32 {
    const limit: u32 = if (limit_in < 16) 16 else if (limit_in > 65536) 65536 else limit_in;
    const frame_est: usize = (@as(usize, @intCast(layout.slots)) * 8 + 256 + 15) & ~@as(usize, 15);
    const by_frame: usize = (4 * 1024 * 1024) / frame_est;
    if (by_frame >= limit) return limit;
    return if (by_frame < 16) 16 else @intCast(by_frame);
}

pub const IllcaJitProgramInfo = extern struct {
    opt_skip_reason: c_int = 0,
    frame_bytes: usize = 0,
    effective_depth_limit: u32 = 0,
    stackcap: c_int = 0,
    slots: c_int = 0,
    has_self_call: c_int = 0,
    max_load_arg: c_int = -1,
    nargs: c_int = 0,
};

fn validate(prog: ?*const abi.BcProgram, layout: ?*Layout) c_int {
    return validateDepths(prog, layout, null);
}



threadlocal var jit_interp_base_addr: usize = 0;
fn interpFrameSlots(layout: *const Layout) usize {
    const nloc: usize = if (layout.nlocals > 0) @intCast(layout.nlocals) else 1;
    return nloc + @as(usize, @intCast(layout.stackcap)) + @as(usize, @intCast(layout.callcap));
}
fn interpFrame(prog: *const abi.BcProgram, layout: *const Layout, args: ?[*]const f64, nargs: usize, out: *f64, depth: i32, budget: *i64, loc: [*]f64) c_int {
    if (depth > MAX_DEPTH) return abi.ERR_INVALID;
    budget.* -= @intCast((@as(usize, @intCast(layout.slots)) / 2) + 1);
    if (budget.* < 0) return abi.ERR_INVALID;
    const frame_slots: usize = @intCast(layout.slots + 16);
    if (@as(usize, @intCast(depth + 1)) * frame_slots * @sizeOf(f64) > 64 * 1024 * 1024) return abi.ERR_INVALID;
    if (depth > 0 and jit_interp_base_addr != 0) {
        const here_addr = @frameAddress();
        const native_used = if (here_addr >= jit_interp_base_addr) here_addr - jit_interp_base_addr else jit_interp_base_addr - here_addr;
        if (native_used > 1024 * 1024) return abi.ERR_INVALID;
    }
    const instrs = prog.instrs orelse return abi.ERR_INVALID;
    const nloc: usize = if (layout.nlocals > 0) @intCast(layout.nlocals) else 1;
    _ = c.memset(loc, 0, nloc * @sizeOf(f64));
    const stack: [*]f64 = loc + nloc;
    const stackcap: usize = @intCast(layout.stackcap);
    var sp: usize = 0;
    var pc: usize = 0;
    while (pc < prog.len) {
        if (jit_interp_deadline_tripped_tls != 0 and jit_interp_deadline_tls != 0) return abi.ERR_INVALID;
        const in = instrs[pc];
        budget.* -= 1;
        if (budget.* < 0) return abi.ERR_INVALID;
        jit_interp_iter_tls +%= 1;
        if (jit_interp_iter_tls % 4096 == 0 and jit_interp_deadline_tls != 0) {
            const now_ms = monotonicMs();
            if (now_ms != 0 and now_ms >= jit_interp_deadline_tls) {
                jit_interp_deadline_tripped_tls = 1;
                return abi.ERR_INVALID;
            }
        }
        pc += 1;
        switch (in.op) {
            OP_CONST => {
                if (sp >= stackcap) return abi.ERR_INVALID;
                stack[sp] = in.imm;
                sp += 1;
            },
            OP_LOAD_ARG => {
                const idx: usize = @intCast(in.arg);
                if (sp >= stackcap) return abi.ERR_INVALID;
                stack[sp] = if (idx < nargs) args.?[idx] else 0.0;
                sp += 1;
            },
            OP_LOAD_LOCAL => {
                if (sp >= stackcap) return abi.ERR_INVALID;
                stack[sp] = loc[@intCast(in.arg)];
                sp += 1;
            },
            OP_STORE_LOCAL => {
                if (sp < 1) return abi.ERR_INVALID;
                sp -= 1;
                loc[@intCast(in.arg)] = stack[sp];
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                if (in.op == OP_MOD) {
                    budget.* -= 8;
                    if (budget.* < 0) return abi.ERR_INVALID;
                }
                if (sp < 2) return abi.ERR_INVALID;
                sp -= 1;
                const b = stack[sp];
                const a = stack[sp - 1];
                stack[sp - 1] = switch (in.op) {
                    OP_ADD => a + b,
                    OP_SUB => a - b,
                    OP_MUL => a * b,
                    OP_DIV => a / b,
                    OP_MOD => fmod(a, b),
                    OP_LT => if (a < b) 1.0 else 0.0,
                    OP_LE => if (a <= b) 1.0 else 0.0,
                    OP_GT => if (a > b) 1.0 else 0.0,
                    OP_GE => if (a >= b) 1.0 else 0.0,
                    OP_EQ => if (a == b) 1.0 else 0.0,
                    else => if (a != b) 1.0 else 0.0,
                };
            },
            OP_NEG => {
                if (sp < 1) return abi.ERR_INVALID;
                stack[sp - 1] = -stack[sp - 1];
            },
            OP_SQRT => {
                if (sp < 1) return abi.ERR_INVALID;
                stack[sp - 1] = @sqrt(stack[sp - 1]);
            },
            OP_MATH1 => {
                budget.* -= 8;
                if (budget.* < 0) return abi.ERR_INVALID;
                if (sp < 1) return abi.ERR_INVALID;
                const mf = math1Fn(in.arg) orelse return abi.ERR_INVALID;
                stack[sp - 1] = mf(stack[sp - 1]);
            },
            OP_MATH2 => {
                budget.* -= 16;
                if (budget.* < 0) return abi.ERR_INVALID;
                if (sp < 2) return abi.ERR_INVALID;
                const mf = math2Fn(in.arg) orelse return abi.ERR_INVALID;
                sp -= 1;
                stack[sp - 1] = mf(stack[sp - 1], stack[sp]);
            },
            OP_RANDOM => {
                budget.* -= 8;
                if (budget.* < 0) return abi.ERR_INVALID;
                if (sp >= stackcap) return abi.ERR_INVALID;
                stack[sp] = if_math_random();
                sp += 1;
            },
            OP_JMP => {
                pc = @intCast(in.arg);
            },
            OP_JZ => {
                if (sp < 1) return abi.ERR_INVALID;
                sp -= 1;
                if (stack[sp] == 0.0) pc = @intCast(in.arg);
            },
            OP_CALL_SELF => {
                const argc: usize = @intCast(in.arg);
                const pass: usize = if (argc > @as(usize, @intCast(layout.nargs))) argc else @intCast(layout.nargs);
                if (sp < argc) return abi.ERR_INVALID;
                budget.* -= @intCast(pass);
                if (budget.* < 0) return abi.ERR_INVALID;
                const base_addr = jit_interp_base_addr;
                const here_addr = @frameAddress();
                if (base_addr != 0) {
                    const native_used = if (here_addr >= base_addr) here_addr - base_addr else base_addr - here_addr;
                    if (native_used > 1024 * 1024) return abi.ERR_INVALID;
                }
                const cargs: [*]f64 = stack + stackcap;
                var k: usize = 0;
                while (k < argc) : (k += 1) cargs[k] = stack[sp - argc + k];
                while (k < pass) : (k += 1) cargs[k] = 0.0;
                sp -= argc;
                const child_raw = c.malloc(interpFrameSlots(layout) * @sizeOf(f64)) orelse return abi.ERR_OOM;
                var result: f64 = 0.0;
                const rc = interpFrame(prog, layout, cargs, pass, &result, depth + 1, budget, @ptrCast(@alignCast(child_raw)));
                c.free(child_raw);
                if (rc != abi.OK) return rc;
                if (sp >= stackcap) return abi.ERR_INVALID;
                stack[sp] = result;
                sp += 1;
            },
            OP_RET => {
                out.* = if (sp > 0) stack[sp - 1] else 0.0;
                return abi.OK;
            },
            OP_POP => {
                if (sp < 1) return abi.ERR_INVALID;
                sp -= 1;
            },
            OP_DUP => {
                if (sp < 1 or sp >= stackcap) return abi.ERR_INVALID;
                stack[sp] = stack[sp - 1];
                sp += 1;
            },
            else => return abi.ERR_INVALID,
        }
    }
    out.* = if (sp > 0) stack[sp - 1] else 0.0;
    return abi.OK;
}

export fn if_bc_interp(prog: ?*const abi.BcProgram, args: ?[*]const f64, nargs: usize, out: ?*f64) c_int {
    forkCheck();
    const o = out orelse return abi.ERR_INVALID;
    if (nargs > 0 and args == null) return abi.ERR_INVALID;
    var layout: Layout = .{};
    const rc = validate(prog, &layout);
    if (rc != abi.OK) return rc;
    const step_cap = @atomicLoad(AtomicWord, &jit_step_budget, .acquire);
    const step_capped = step_cap != 0 and step_cap < MAX_STEPS;
    var budget: i64 = if (step_capped) @intCast(step_cap) else MAX_STEPS;
    const raw = c.malloc(interpFrameSlots(&layout) * @sizeOf(f64)) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const saved_base = jit_interp_base_addr;
    jit_interp_base_addr = @frameAddress();
    defer jit_interp_base_addr = saved_base;
    const eff_nargs = if (nargs > @as(usize, @intCast(layout.nargs))) @as(usize, @intCast(layout.nargs)) else nargs;
    const saved_deadline = jit_interp_deadline_tls;
    const saved_tripped = jit_interp_deadline_tripped_tls;
    if (saved_deadline == 0) {
        var dl_ms = @atomicLoad(AtomicWord, &jit_interp_deadline_ms, .acquire);
        if (dl_ms == 0) dl_ms = @atomicLoad(AtomicWord, &jit_exec_deadline_ms, .acquire);
        const now_ms = monotonicMs();
        if (dl_ms != 0 and now_ms != 0) jit_interp_deadline_tls = now_ms +| dl_ms;
        jit_interp_deadline_tripped_tls = 0;
    }
    const irc = interpFrame(prog.?, &layout, args, eff_nargs, o, 0, &budget, @ptrCast(@alignCast(raw)));
    if (saved_deadline == 0) {
        if (jit_interp_deadline_tripped_tls != 0) atomicIncSatWord(&jit_interp_deadline_overflows);
        jit_interp_deadline_tls = 0;
        jit_interp_deadline_tripped_tls = saved_tripped;
    }
    if (irc != abi.OK and step_capped and budget < 0 and jit_step_overflowed_tls == 0) {
        jit_step_overflowed_tls = 1;
        atomicIncSatWord(&jit_step_overflows);
    }
    return irc;
}

const Fixup = struct {
    pos: u32,
    target: c_int,
    kind: c_int,
};

const Emit = struct {
    out: *abi.Buf,
    base: usize,
    fix: ?[*]Fixup = null,
    nfix: usize = 0,
    capfix: usize = 0,
    err: c_int = abi.OK,
};

fn emitPos(e: *const Emit) usize {
    return e.out.len - e.base;
}

fn emitBytes(e: *Emit, data: ?*const anyopaque, n: usize) void {
    if (e.err != abi.OK) return;
    if (data == null and n > 0) {
        e.err = abi.ERR_INVALID;
        return;
    }
    if (e.out.len < e.base or e.out.len - e.base > MAX_CODE_BYTES or n > MAX_CODE_BYTES - (e.out.len - e.base)) {
        e.err = abi.ERR_UNSUPPORTED;
        return;
    }
    if (if_buf_append(e.out, data, n) != abi.OK) e.err = abi.ERR_OOM;
}

fn emitU8(e: *Emit, v: u8) void {
    emitBytes(e, &v, 1);
}

fn emitU32le(e: *Emit, v: u32) void {
    const b = [4]u8{ @truncate(v), @truncate(v >> 8), @truncate(v >> 16), @truncate(v >> 24) };
    emitBytes(e, &b, 4);
}

fn emitU64le(e: *Emit, v: u64) void {
    var b: [8]u8 = undefined;
    var i: u6 = 0;
    while (i < 8) : (i += 1) b[i] = @truncate(v >> (8 * @as(u6, i)));
    emitBytes(e, &b, 8);
}

fn seq(e: *Emit, bytes: []const u8) void {
    emitBytes(e, bytes.ptr, bytes.len);
}

fn emitFixup(e: *Emit, target: c_int, kind: c_int) void {
    if (e.err != abi.OK) return;
    if (e.nfix >= 4194304) {
        e.err = abi.ERR_UNSUPPORTED;
        return;
    }
    if (e.nfix == e.capfix) {
        if (e.capfix > 4194304 / 2) {
            e.err = abi.ERR_UNSUPPORTED;
            return;
        }
        const ncap: usize = if (e.capfix != 0) e.capfix * 2 else 64;
        if (ncap > @divTrunc(@as(usize, @bitCast(@as(isize, -1))), @sizeOf(Fixup))) {
            e.err = abi.ERR_OOM;
            return;
        }
        const nf = c.realloc(e.fix, ncap * @sizeOf(Fixup)) orelse {
            e.err = abi.ERR_OOM;
            return;
        };
        e.fix = @ptrCast(@alignCast(nf));
        e.capfix = ncap;
    }
    e.fix.?[e.nfix] = .{ .pos = @intCast(emitPos(e)), .target = target, .kind = kind };
    e.nfix += 1;
}

fn emitFinish(e: *Emit, prog: *const abi.BcProgram, offsets: [*]const u32, epi_off: usize, ovf_off: usize) c_int {
    return emitFinishEx(e, prog, offsets, epi_off, ovf_off, ovf_off);
}
fn emitFinishEx(e: *Emit, prog: *const abi.BcProgram, offsets: [*]const u32, epi_off: usize, ovf_off: usize, fail_off: usize) c_int {
    if (e.err != abi.OK) return e.err;
    if (e.out.len < e.base) return abi.ERR_INVALID;
    const emit_len = e.out.len - e.base;
    if (epi_off > emit_len or ovf_off > emit_len or fail_off > emit_len) return abi.ERR_INVALID;
    const data = e.out.data orelse return abi.ERR_OOM;
    var i: usize = 0;
    while (i < e.nfix) : (i += 1) {
        const f = e.fix.?[i];
        var target_off: usize = ovf_off;
        if (f.target >= 0 and @as(usize, @intCast(f.target)) < prog.len) {
            target_off = offsets[@intCast(f.target)];
        } else if (f.target >= 0 and @as(usize, @intCast(f.target)) == prog.len) {
            target_off = epi_off;
        } else if (f.target >= 0 and @as(usize, @intCast(f.target)) == prog.len + 1) {
            target_off = ovf_off;
        } else if (f.target >= 0 and @as(usize, @intCast(f.target)) == prog.len + 2) {
            target_off = fail_off;
        } else {
            return abi.ERR_INVALID;
        }
        if (target_off > emit_len) return abi.ERR_INVALID;
        const patch_len: usize = if (f.kind == 3) 8 else 4;
        if (f.pos > emit_len or patch_len > emit_len - f.pos) return abi.ERR_INVALID;
        const dst: [*]u8 = data + e.base + f.pos;
        if (f.kind == 0) {
            const rel: i64 = @as(i64, @intCast(target_off)) - (@as(i64, f.pos) + 4);
            if (rel < -2147483648 or rel > 2147483647) return abi.ERR_UNSUPPORTED;
            const v: u32 = @bitCast(@as(i32, @intCast(rel)));
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (f.kind == 1) {
            const rel_bytes: i64 = @as(i64, @intCast(target_off)) - @as(i64, f.pos);
            if (@rem(rel_bytes, 4) != 0) return abi.ERR_INVALID;
            const rel: i64 = @divTrunc(rel_bytes, 4);
            if (rel < -33554432 or rel > 33554431) return abi.ERR_UNSUPPORTED;
            const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
            const v: u32 = (old & 0xfc000000) | (@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x03ffffff);
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (f.kind == 2) {
            const rel_bytes: i64 = @as(i64, @intCast(target_off)) - @as(i64, f.pos);
            if (@rem(rel_bytes, 4) != 0) return abi.ERR_INVALID;
            const rel: i64 = @divTrunc(rel_bytes, 4);
            if (rel < -262144 or rel > 262143) return abi.ERR_UNSUPPORTED;
            const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
            const v: u32 = (old & 0xff00001f) | ((@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x0007ffff) << 5);
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (f.kind == 3) {
            const rel: i64 = @as(i64, @intCast(target_off)) - @as(i64, f.pos);
            if (rel < -2147483648 or rel > 2147483647) return abi.ERR_UNSUPPORTED;
            const hi: i64 = @divFloor(rel + 0x800, 4096);
            const lo: i64 = rel - hi * 4096;
            const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
            const auipc: u32 = (old & 0x00000fff) | ((@as(u32, @bitCast(@as(i32, @intCast(hi)))) & 0x000fffff) << 12);
            dst[0] = @truncate(auipc);
            dst[1] = @truncate(auipc >> 8);
            dst[2] = @truncate(auipc >> 16);
            dst[3] = @truncate(auipc >> 24);
            const old2: u32 = @as(u32, dst[4]) | (@as(u32, dst[5]) << 8) | (@as(u32, dst[6]) << 16) | (@as(u32, dst[7]) << 24);
            const jalr: u32 = (old2 & 0x000fffff) | ((@as(u32, @bitCast(@as(i32, @intCast(lo)))) & 0x00000fff) << 20);
            dst[4] = @truncate(jalr);
            dst[5] = @truncate(jalr >> 8);
            dst[6] = @truncate(jalr >> 16);
            dst[7] = @truncate(jalr >> 24);
        } else if (f.kind == 4) {
            const rel_bytes: i64 = @as(i64, @intCast(target_off)) - @as(i64, f.pos);
            if (@rem(rel_bytes, 4) != 0) return abi.ERR_INVALID;
            const rel: i64 = @divTrunc(rel_bytes, 4);
            if (rel < -33554432 or rel > 33554431) return abi.ERR_UNSUPPORTED;
            const u: u32 = @as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x03ffffff;
            const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
            const v: u32 = (old & 0xfc000000) | ((u & 0x0000ffff) << 10) | (u >> 16);
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (f.kind == 5) {
            const rel: i64 = @as(i64, @intCast(target_off)) - (@as(i64, f.pos) + 4);
            if (rel < -2147483648 or rel > 2147483647) return abi.ERR_UNSUPPORTED;
            const v: u32 = @bitCast(@as(i32, @intCast(rel)));
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else {
            return abi.ERR_INVALID;
        }
    }
    return abi.OK;
}

fn allocOffsets(len: usize) ?[*]u32 {
    if (len == 0 or len > MAX_INSTRS) return null;
    const raw = c.malloc(len * @sizeOf(u32)) orelse return null;
    return @ptrCast(@alignCast(raw));
}

fn xSlotDisp(layout: *const Layout, slot: c_int) u32 {
    const disp: i32 = -(24 + 8 * (layout.slots - 1 - slot));
    return @bitCast(disp);
}

fn xPushCheck(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    if (layout.stackcap <= 127) {
        seq(e, &[_]u8{ 0x48, 0x83, 0xfb });
        emitU8(e, @intCast(layout.stackcap));
    } else {
        seq(e, &[_]u8{ 0x48, 0x81, 0xfb });
        emitU32le(e, @intCast(layout.stackcap));
    }
    seq(e, &[_]u8{ 0x0f, 0x83 });
    emitFixup(e, @intCast(prog.len + 1), 0);
    emitU32le(e, 0);
}

fn xLeaStack(e: *Emit, layout: *const Layout) void {
    seq(e, &[_]u8{ 0x48, 0x8d, 0x85 });
    emitU32le(e, xSlotDisp(layout, layout.nlocals));
}

fn xStorePushXmm0(e: *Emit, layout: *const Layout) void {
    xLeaStack(e, layout);
    seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x04, 0xd8 });
    seq(e, &[_]u8{ 0x48, 0xff, 0xc3 });
}
fn xPushXmm0(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    xPushCheck(e, prog, layout);
    xStorePushXmm0(e, layout);
}

fn xLoadTop(e: *Emit, layout: *const Layout, from_top: i32) void {
    xLeaStack(e, layout);
    seq(e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8 });
    emitU8(e, @bitCast(@as(i8, @intCast(-8 * from_top))));
}

const x_arith_opc = blk: {
    var t: [22]u8 = @splat(0);
    t[@intCast(OP_ADD)] = 0x58;
    t[@intCast(OP_SUB)] = 0x5c;
    t[@intCast(OP_MUL)] = 0x59;
    t[@intCast(OP_DIV)] = 0x5e;
    break :blk t;
};

const a_arith_opc = blk: {
    var t: [22]u32 = @splat(0);
    t[@intCast(OP_ADD)] = 0x1e612800;
    t[@intCast(OP_SUB)] = 0x1e613800;
    t[@intCast(OP_MUL)] = 0x1e610800;
    t[@intCast(OP_DIV)] = 0x1e611800;
    break :blk t;
};

fn xSubRsp(e: *Emit, framesize: u32, consumed: u32) u32 {
    if (framesize > 4096 - consumed) {
        seq(e, &[_]u8{ 0x48, 0x8d, 0x84, 0x24 });
        emitU32le(e, @bitCast(-@as(i32, @intCast(framesize))));
        seq(e, &[_]u8{ 0x49, 0x89, 0xe3 });
        seq(e, &[_]u8{ 0x49, 0x81, 0xeb });
        emitU32le(e, 4096 - consumed);
        seq(e, &[_]u8{ 0x49, 0x39, 0xc3, 0x76, 0x0c });
        seq(e, &[_]u8{ 0x41, 0x84, 0x03 });
        seq(e, &[_]u8{ 0x49, 0x81, 0xeb, 0x00, 0x10, 0x00, 0x00 });
        seq(e, &[_]u8{ 0xeb, 0xef });
        seq(e, &[_]u8{ 0x84, 0x00, 0x48, 0x89, 0xc4 });
        return 40;
    }
    seq(e, &[_]u8{ 0x48, 0x81, 0xec });
    emitU32le(e, framesize);
    return 7;
}
const XEmitInfo = struct {
    depth_enter: bool = false,
    prologue_len: u32 = 0,
    framesize: u32 = 0,
    push_r13: bool = false,
};
fn xDepthEnterCall(e: *Emit, limit: u32) void {
    seq(e, &[_]u8{ 0x48, 0x83, 0xec, if (is_windows_x64) 0x28 else 0x08 });
    seq(e, &[_]u8{ if (is_windows_x64) 0xba else 0xbe });
    emitU32le(e, limit);
    seq(e, &[_]u8{ 0x48, 0xb8 });
    emitU64le(e, @intFromPtr(&depthEnterHelper));
    seq(e, &[_]u8{ 0xff, 0xd0 });
    seq(e, &[_]u8{ 0x48, 0x83, 0xc4, if (is_windows_x64) 0x28 else 0x08 });
    seq(e, &[_]u8{ 0x48, 0x85, 0xc0 });
    seq(e, &[_]u8{ 0x75, 16 });
    seq(e, &[_]u8{ 0x48, 0xb8 });
    emitU64le(e, 0x7ff8000000000001);
    seq(e, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc0, 0xc3 });
    seq(e, &[_]u8{ 0x48, 0x89, if (is_windows_x64) 0xc1 else 0xc7 });
}
fn xDepthLeaveCall(e: *Emit) void {
    seq(e, &[_]u8{ 0x48, 0xb8 });
    emitU64le(e, @intFromPtr(&depthLeaveHelper));
    seq(e, &[_]u8{ 0xff, 0xd0 });
}
fn xMovaps(e: *Emit, dst: u8, src: u8) void {
    const rex: u8 = 0x40 | (if (dst >= 8) @as(u8, 4) else 0) | (if (src >= 8) @as(u8, 1) else 0);
    if (rex != 0x40) seq(e, &[_]u8{rex});
    seq(e, &[_]u8{ 0x0f, 0x28, 0xc0 | ((dst & 7) << 3) | (src & 7) });
}
fn xXorpsReg(e: *Emit, r: u8) void {
    if (r >= 8) seq(e, &[_]u8{0x45});
    seq(e, &[_]u8{ 0x0f, 0x57, 0xc0 | ((r & 7) << 3) | (r & 7) });
}
fn xStoreRegSlot(e: *Emit, layout: *const Layout, reg: u8, slot: c_int) void {
    seq(e, &[_]u8{0xf2});
    if (reg >= 8) seq(e, &[_]u8{0x44});
    seq(e, &[_]u8{ 0x0f, 0x11, 0x85 | ((reg & 7) << 3) });
    emitU32le(e, xSlotDisp(layout, slot));
}
fn xLoadRegSlot(e: *Emit, layout: *const Layout, reg: u8, slot: c_int) void {
    seq(e, &[_]u8{0xf2});
    if (reg >= 8) seq(e, &[_]u8{0x44});
    seq(e, &[_]u8{ 0x0f, 0x10, 0x85 | ((reg & 7) << 3) });
    emitU32le(e, xSlotDisp(layout, slot));
}
fn xSpillLocals(e: *Emit, layout: *const Layout) void {
    var i: c_int = 0;
    while (i < layout.nlocals) : (i += 1) xStoreRegSlot(e, layout, @intCast(2 + i), i);
}
fn xRestoreLocals(e: *Emit, layout: *const Layout) void {
    var i: c_int = 0;
    while (i < layout.nlocals) : (i += 1) xLoadRegSlot(e, layout, @intCast(2 + i), i);
}
fn xSpillSecondAndLocals(e: *Emit, layout: *const Layout) void {
    const scratch = layout.nlocals + layout.stackcap + layout.callcap;
    xStoreRegSlot(e, layout, 1, scratch + 1);
    xSpillLocals(e, layout);
}
fn xRestoreSecondAndLocals(e: *Emit, layout: *const Layout) void {
    const scratch = layout.nlocals + layout.stackcap + layout.callcap;
    xLoadRegSlot(e, layout, 1, scratch + 1);
    xRestoreLocals(e, layout);
}
fn xCmpImm(e: *Emit, rex: u8, modrm: u8, imm: i32) void {
    if (imm >= -128 and imm <= 127) {
        seq(e, &[_]u8{ rex, 0x83, modrm });
        emitU8(e, @bitCast(@as(i8, @intCast(imm))));
    } else {
        seq(e, &[_]u8{ rex, 0x81, modrm });
        emitU32le(e, @bitCast(imm));
    }
}
fn xRegPushCheck(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout, depth_mode: bool) void {
    if (depth_mode) {
        xCmpImm(e, 0x49, 0xfd, layout.stackcap);
    } else {
        xCmpImm(e, 0x48, 0xfb, layout.stackcap - 2);
    }
    seq(e, &[_]u8{ 0x0f, 0x83 });
    emitFixup(e, @intCast(prog.len + 1), 0);
    emitU32le(e, 0);
}
fn xSpillSecond(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    xRegPushCheck(e, prog, layout, false);
    xLeaStack(e, layout);
    seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x0c, 0xd8 });
    seq(e, &[_]u8{ 0x48, 0xff, 0xc3 });
}
fn xReloadSecond(e: *Emit, layout: *const Layout) void {
    seq(e, &[_]u8{ 0x48, 0xff, 0xcb });
    xLeaStack(e, layout);
    seq(e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x0c, 0xd8 });
}
fn xPushPrep(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout, depth: i32, depth_mode: bool) void {
    if (depth_mode) {
        xRegPushCheck(e, prog, layout, true);
        xLeaStack(e, layout);
        seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x0c, 0xd8 });
        xCmpImm(e, 0x49, 0xfd, 2);
        seq(e, &[_]u8{ 0x72, 0x03, 0x48, 0xff, 0xc3 });
        xMovaps(e, 1, 0);
        seq(e, &[_]u8{ 0x49, 0xff, 0xc5 });
    } else if (depth == 1) {
        xMovaps(e, 1, 0);
    } else if (depth >= 2) {
        xSpillSecond(e, prog, layout);
        xMovaps(e, 1, 0);
    }
}
fn xReloadSecondMaybe(e: *Emit, layout: *const Layout, lo: i32, hi: i32, depth_mode: bool) void {
    if (lo >= 3) {
        xReloadSecond(e, layout);
    } else if (hi >= 3) {
        if (depth_mode) {
            xCmpImm(e, 0x49, 0xfd, 3);
            seq(e, &[_]u8{ 0x72, 0x0f });
        } else {
            seq(e, &[_]u8{ 0x48, 0x85, 0xdb, 0x74, 0x0f });
        }
        xReloadSecond(e, layout);
    }
}
fn xPopTop(e: *Emit, layout: *const Layout, lo: i32, hi: i32, depth_mode: bool) void {
    if (depth_mode or lo >= 2) xMovaps(e, 0, 1);
    xReloadSecondMaybe(e, layout, lo, hi, depth_mode);
}
fn xDecDepth(e: *Emit, depth_mode: bool) void {
    if (depth_mode) seq(e, &[_]u8{ 0x49, 0xff, 0xcd });
}
fn xSaveWindows(e: *Emit, layout: *const Layout, depth_mode: bool) void {
    const scratch = layout.nlocals + layout.stackcap + layout.callcap;
    var r: c_int = 6;
    while (r <= 1 + layout.nlocals and r <= 12) : (r += 1) {
        xStoreRegSlot(e, layout, @intCast(r), scratch + 2 + (r - 6));
    }
    if (layout.nlocals >= 12) xStoreRegSlot(e, layout, 13, if (depth_mode) -1 else scratch + 9);
    if (layout.nlocals > 12) xStoreRegSlot(e, layout, 14, if (depth_mode) -2 else -1);
    if (layout.nlocals > 13) xStoreRegSlot(e, layout, 15, if (depth_mode) -3 else -2);
}
fn xRestoreWindows(e: *Emit, layout: *const Layout, depth_mode: bool) void {
    const scratch = layout.nlocals + layout.stackcap + layout.callcap;
    var r: c_int = 6;
    while (r <= 1 + layout.nlocals and r <= 12) : (r += 1) {
        xLoadRegSlot(e, layout, @intCast(r), scratch + 2 + (r - 6));
    }
    if (layout.nlocals >= 12) xLoadRegSlot(e, layout, 13, if (depth_mode) -1 else scratch + 9);
    if (layout.nlocals > 12) xLoadRegSlot(e, layout, 14, if (depth_mode) -2 else -1);
    if (layout.nlocals > 13) xLoadRegSlot(e, layout, 15, if (depth_mode) -3 else -2);
}
fn xRegTeardown(e: *Emit, layout: *const Layout, framesize: u32, depth_mode: bool) void {
    if (layout.has_self_call) xDepthLeaveCall(e);
    if (is_windows_x64 and layout.nlocals > 4) xRestoreWindows(e, layout, depth_mode);
    seq(e, &[_]u8{ 0x48, 0x81, 0xc4 });
    emitU32le(e, framesize);
    if (depth_mode) seq(e, &[_]u8{ 0x41, 0x5d });
    seq(e, &[_]u8{ 0x41, 0x5c });
    seq(e, &[_]u8{0x5b});
    seq(e, &[_]u8{0x5d});
    seq(e, &[_]u8{0xc3});
}
fn xEmitReg(prog: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, depths: *const DepthMap, limit: u32, info: ?*XEmitInfo) ?c_int {
    if (layout.nlocals > 14 or prog.len == 0) return null;
    const instrs = prog.instrs.?;
    var end_zero = false;
    var end_pos = false;
    var depth_mode = false;
    var i: usize = 0;
    while (i < prog.len) : (i += 1) {
        if (!depths.reachable(i)) continue;
        if (depths.lo[i] < 0 or depths.lo[i] > layout.stackcap) return null;
        const in = instrs[i];
        if (depths.lo[i] < stackNeed(in.op, in.arg)) depth_mode = true;
        if (depths.lo[i] != depths.hi[i] and (depths.lo[i] < 2 or (in.op == OP_CALL_SELF and in.arg > depths.lo[i] - 1))) depth_mode = true;
        const nd = depths.lo[i] + stackEffect(in.op, in.arg);
        const to_end = (in.op == OP_JMP and @as(usize, @intCast(in.arg)) == prog.len) or
            (in.op == OP_JZ and @as(usize, @intCast(in.arg)) == prog.len) or
            (i + 1 == prog.len and in.op != OP_RET and in.op != OP_JMP);
        if (to_end) {
            if (nd == 0) end_zero = true else end_pos = true;
        }
    }
    if (end_zero and end_pos and !depth_mode) return null;
    const offsets = allocOffsets(prog.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    const framesize: u32 = @as(u32, @intCast((layout.slots * 8 + 15) & ~@as(c_int, 15))) + (if (is_windows_x64) @as(u32, 32) else 0) + (if (depth_mode) @as(u32, 8) else 0) + (if (is_windows_x64 and layout.nlocals > 12) @as(u32, 16) else 0);
    if (layout.has_self_call) xDepthEnterCall(&e, limit);
    seq(&e, &[_]u8{0x55});
    seq(&e, &[_]u8{ 0x48, 0x89, 0xe5 });
    seq(&e, &[_]u8{0x53});
    seq(&e, &[_]u8{ 0x41, 0x54 });
    if (depth_mode) seq(&e, &[_]u8{ 0x41, 0x55 });
    const pro_sub_len = xSubRsp(&e, framesize, if (depth_mode) 32 else 24);
    if (info) |inf| inf.* = .{ .depth_enter = layout.has_self_call, .prologue_len = (if (depth_mode) @as(u32, 9) else 7) + pro_sub_len, .framesize = framesize, .push_r13 = depth_mode };
    seq(&e, &[_]u8{ 0x49, 0x89, if (is_windows_x64) 0xcc else 0xfc });
    seq(&e, &[_]u8{ 0x31, 0xdb });
    if (depth_mode) seq(&e, &[_]u8{ 0x45, 0x31, 0xed });
    if (is_windows_x64 and layout.nlocals > 4) xSaveWindows(&e, layout, depth_mode);
    var lk: c_int = 0;
    while (lk < layout.nlocals) : (lk += 1) {
        xXorpsReg(&e, @intCast(2 + lk));
    }
    i = 0;
    while (i < prog.len) : (i += 1) {
        if (e.err != abi.OK) break;
        const in = instrs[i];
        offsets[i] = @intCast(emitPos(&e));
        if (!depths.reachable(i)) continue;
        const d: i32 = depths.lo[i];
        const dh: i32 = depths.hi[i];
        if (depth_mode and d < stackNeed(in.op, in.arg)) {
            xCmpImm(&e, 0x49, 0xfd, stackNeed(in.op, in.arg));
            seq(&e, &[_]u8{ 0x0f, 0x82 });
            emitFixup(&e, @intCast(prog.len + 1), 0);
            emitU32le(&e, 0);
        }
        switch (in.op) {
            OP_CONST => {
                xPushPrep(&e, prog, layout, d, depth_mode);
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @bitCast(in.imm));
                seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            },
            OP_LOAD_ARG => {
                xPushPrep(&e, prog, layout, d, depth_mode);
                seq(&e, &[_]u8{ 0xf2, 0x41, 0x0f, 0x10, 0x84, 0x24 });
                emitU32le(&e, @intCast(8 * in.arg));
            },
            OP_LOAD_LOCAL => {
                xPushPrep(&e, prog, layout, d, depth_mode);
                xMovaps(&e, 0, @intCast(2 + in.arg));
            },
            OP_STORE_LOCAL => {
                xMovaps(&e, @intCast(2 + in.arg), 0);
                xPopTop(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_ADD => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x58, 0xc1 });
                xReloadSecondMaybe(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_MUL => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x59, 0xc1 });
                xReloadSecondMaybe(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_SUB => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x5c, 0xc8 });
                xMovaps(&e, 0, 1);
                xReloadSecondMaybe(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_DIV => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x5e, 0xc8 });
                xMovaps(&e, 0, 1);
                xReloadSecondMaybe(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_MOD => {
                const scratch = layout.nlocals + layout.stackcap + layout.callcap;
                xSpillSecondAndLocals(&e, layout);
                xMovaps(&e, 1, 0);
                xLoadRegSlot(&e, layout, 0, scratch + 1);
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(&fmod));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xRestoreSecondAndLocals(&e, layout);
                xReloadSecondMaybe(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_NEG => {
                seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
                seq(&e, &[_]u8{ 0x48, 0xb9 });
                emitU64le(&e, 0x8000000000000000);
                seq(&e, &[_]u8{ 0x48, 0x31, 0xc8 });
                seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
            },
            OP_SQRT => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x51, 0xc0 });
            },
            OP_MATH1 => {
                if (in.arg == 20) {
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x5a, 0xc0 });
                    seq(&e, &[_]u8{ 0xf3, 0x0f, 0x5a, 0xc0 });
                    continue;
                }
                if (in.arg == 22) {
                    seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
                    seq(&e, &[_]u8{ 0x48, 0xb9 });
                    emitU64le(&e, 0x7fffffffffffffff);
                    seq(&e, &[_]u8{ 0x48, 0x21, 0xc8 });
                    seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
                    continue;
                }
                if (x86_has_sse41 and in.arg >= 23 and in.arg <= 25) {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x3a, 0x0b, 0xc0, if (in.arg == 23) @as(u8, 1) else if (in.arg == 24) @as(u8, 2) else @as(u8, 3) });
                    continue;
                }
                xSpillSecondAndLocals(&e, layout);
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(math1Fn(in.arg).?));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xRestoreSecondAndLocals(&e, layout);
            },
            OP_MATH2 => {
                const scratch = layout.nlocals + layout.stackcap + layout.callcap;
                xSpillLocals(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x85 });
                emitU32le(&e, xSlotDisp(layout, scratch));
                xMovaps(&e, 0, 1);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x8d });
                emitU32le(&e, xSlotDisp(layout, scratch));
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(math2Fn(in.arg).?));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xRestoreLocals(&e, layout);
                xReloadSecondMaybe(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                seq(&e, &[_]u8{ 0x31, 0xc0 });
                if (in.op == OP_LT or in.op == OP_LE) {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc1 });
                } else {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc8 });
                }
                if (in.op == OP_LT or in.op == OP_GT) {
                    seq(&e, &[_]u8{ 0x0f, 0x97, 0xc0 });
                } else if (in.op == OP_LE or in.op == OP_GE) {
                    seq(&e, &[_]u8{ 0x0f, 0x93, 0xc0 });
                } else if (in.op == OP_EQ) {
                    seq(&e, &[_]u8{ 0x0f, 0x94, 0xc0 });
                    seq(&e, &[_]u8{ 0x0f, 0x9b, 0xc1 });
                    seq(&e, &[_]u8{ 0x20, 0xc8 });
                } else {
                    seq(&e, &[_]u8{ 0x0f, 0x95, 0xc0 });
                    seq(&e, &[_]u8{ 0x0f, 0x9a, 0xc1 });
                    seq(&e, &[_]u8{ 0x08, 0xc8 });
                }
                seq(&e, &[_]u8{ 0x0f, 0xb6, 0xc0 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x2a, 0xc0 });
                xReloadSecondMaybe(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_RANDOM => {
                xPushPrep(&e, prog, layout, d, depth_mode);
                xSpillSecondAndLocals(&e, layout);
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(&if_math_random));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xRestoreSecondAndLocals(&e, layout);
            },
            OP_JMP => {
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, in.arg, 0);
                emitU32le(&e, 0);
            },
            OP_JZ => {
                seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x7e, 0xc1 });
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, 0x7fffffffffffffff);
                seq(&e, &[_]u8{ 0x48, 0x21, 0xc1 });
                xPopTop(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
                seq(&e, &[_]u8{ 0x48, 0x85, 0xc9 });
                seq(&e, &[_]u8{ 0x0f, 0x84 });
                emitFixup(&e, in.arg, 0);
                emitU32le(&e, 0);
            },
            OP_CALL_SELF => {
                const callbase = layout.nlocals + layout.stackcap;
                const scratch = callbase + layout.callcap;
                if (depth_mode) {
                    var k2: c_int = 0;
                    while (k2 < in.arg) : (k2 += 1) {
                        const from_top = in.arg - k2;
                        if (from_top == 1) {
                            xStoreRegSlot(&e, layout, 0, callbase + k2);
                        } else if (from_top == 2) {
                            xStoreRegSlot(&e, layout, 1, callbase + k2);
                        } else {
                            xLeaStack(&e, layout);
                            if (from_top <= 16) {
                                seq(&e, &[_]u8{ 0x4a, 0x8b, 0x44, 0xe8 });
                                emitU8(&e, @bitCast(@as(i8, @intCast(-8 * from_top))));
                            } else {
                                seq(&e, &[_]u8{ 0x4a, 0x8b, 0x84, 0xe8 });
                                emitU32le(&e, @bitCast(-8 * from_top));
                            }
                            seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
                            emitU32le(&e, xSlotDisp(layout, callbase + k2));
                        }
                    }
                    if (in.arg < layout.nargs) {
                        seq(&e, &[_]u8{ 0x31, 0xc0 });
                        k2 = in.arg;
                        while (k2 < layout.nargs) : (k2 += 1) {
                            seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
                            emitU32le(&e, xSlotDisp(layout, callbase + k2));
                        }
                    }
                    xSpillLocals(&e, layout);
                    if (in.arg == 1) xStoreRegSlot(&e, layout, 1, scratch + 1);
                    if (in.arg == 0) {
                        xStoreRegSlot(&e, layout, 0, scratch + 1);
                        xRegPushCheck(&e, prog, layout, true);
                        xLeaStack(&e, layout);
                        seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x0c, 0xd8 });
                        xCmpImm(&e, 0x49, 0xfd, 2);
                        seq(&e, &[_]u8{ 0x72, 0x03, 0x48, 0xff, 0xc3 });
                        seq(&e, &[_]u8{ 0x49, 0xff, 0xc5 });
                    }
                    seq(&e, &[_]u8{ 0x48, 0x8d, if (is_windows_x64) 0x8d else 0xbd });
                    emitU32le(&e, xSlotDisp(layout, callbase));
                    seq(&e, &[_]u8{0xe8});
                    emitU32le(&e, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(emitPos(&e) + 4))))));
                    xRestoreLocals(&e, layout);
                    if (in.arg <= 1) {
                        xLoadRegSlot(&e, layout, 1, scratch + 1);
                    } else if (d >= in.arg + 1) {
                        xCmpImm(&e, 0x48, 0xeb, in.arg - 1);
                        xLeaStack(&e, layout);
                        seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x0c, 0xd8 });
                        xCmpImm(&e, 0x49, 0xed, in.arg - 1);
                    } else if (dh <= in.arg) {
                        seq(&e, &[_]u8{ 0x31, 0xdb });
                        xCmpImm(&e, 0x49, 0xed, in.arg - 1);
                    } else {
                        const sub_len: u8 = if (in.arg - 1 <= 127) 4 else 7;
                        xCmpImm(&e, 0x49, 0xfd, in.arg + 1);
                        seq(&e, &[_]u8{ 0x72, sub_len + 14 });
                        xCmpImm(&e, 0x48, 0xeb, in.arg - 1);
                        xLeaStack(&e, layout);
                        seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x0c, 0xd8 });
                        seq(&e, &[_]u8{ 0xeb, 0x02, 0x31, 0xdb });
                        xCmpImm(&e, 0x49, 0xed, in.arg - 1);
                    }
                    continue;
                }
                if (d != dh) {
                    var k2: c_int = 0;
                    while (k2 < in.arg) : (k2 += 1) {
                        const from_top = in.arg - k2;
                        if (from_top == 1) {
                            xStoreRegSlot(&e, layout, 0, callbase + k2);
                        } else if (from_top == 2) {
                            xStoreRegSlot(&e, layout, 1, callbase + k2);
                        } else {
                            xLeaStack(&e, layout);
                            seq(&e, &[_]u8{ 0x48, 0x8b, 0x84, 0xd8 });
                            emitU32le(&e, @bitCast(8 * (2 - from_top)));
                            seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
                            emitU32le(&e, xSlotDisp(layout, callbase + k2));
                        }
                    }
                    if (in.arg < layout.nargs) {
                        seq(&e, &[_]u8{0x31, 0xc0});
                        k2 = in.arg;
                        while (k2 < layout.nargs) : (k2 += 1) {
                            seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
                            emitU32le(&e, xSlotDisp(layout, callbase + k2));
                        }
                    }
                    xSpillLocals(&e, layout);
                    if (in.arg == 1) xStoreRegSlot(&e, layout, 1, scratch + 1);
                    if (in.arg == 0) {
                        xStoreRegSlot(&e, layout, 0, scratch + 1);
                        xRegPushCheck(&e, prog, layout, false);
                        xLeaStack(&e, layout);
                        seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x0c, 0xd8 });
                        seq(&e, &[_]u8{ 0x48, 0xff, 0xc3 });
                    }
                    seq(&e, &[_]u8{ 0x48, 0x8d, if (is_windows_x64) 0x8d else 0xbd });
                    emitU32le(&e, xSlotDisp(layout, callbase));
                    seq(&e, &[_]u8{0xe8});
                    emitU32le(&e, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(emitPos(&e) + 4))))));
                    xRestoreLocals(&e, layout);
                    if (in.arg <= 1) {
                        xLoadRegSlot(&e, layout, 1, scratch + 1);
                    } else {
                        if (in.arg - 1 <= 127) {
                            seq(&e, &[_]u8{ 0x48, 0x83, 0xeb });
                            emitU8(&e, @intCast(in.arg - 1));
                        } else {
                            seq(&e, &[_]u8{ 0x48, 0x81, 0xeb });
                            emitU32le(&e, @intCast(in.arg - 1));
                        }
                        xLeaStack(&e, layout);
                        seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x0c, 0xd8 });
                    }
                    continue;
                }
                var k: c_int = 0;
                while (k < in.arg) : (k += 1) {
                    const idx = d - in.arg + k;
                    if (idx == d - 1) {
                        xStoreRegSlot(&e, layout, 0, callbase + k);
                    } else if (idx == d - 2) {
                        xStoreRegSlot(&e, layout, 1, callbase + k);
                    } else {
                        seq(&e, &[_]u8{ 0x48, 0x8b, 0x85 });
                        emitU32le(&e, xSlotDisp(layout, layout.nlocals + idx));
                        seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
                        emitU32le(&e, xSlotDisp(layout, callbase + k));
                    }
                }
                if (in.arg < layout.nargs) {
                    seq(&e, &[_]u8{ 0x31, 0xc0 });
                    k = in.arg;
                    while (k < layout.nargs) : (k += 1) {
                        seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
                        emitU32le(&e, xSlotDisp(layout, callbase + k));
                    }
                }
                xSpillLocals(&e, layout);
                const nd = d - in.arg + 1;
                if (in.arg == 1 and nd >= 2) xStoreRegSlot(&e, layout, 1, scratch + 1);
                if (in.arg == 0 and nd >= 2) {
                    xStoreRegSlot(&e, layout, 0, scratch + 1);
                    if (d >= 2) xStoreRegSlot(&e, layout, 1, layout.nlocals + (d - 2));
                }
                const newspill: i32 = if (nd >= 3) nd - 2 else 0;
                if (in.arg == 0 and d >= layout.stackcap) {
                    seq(&e, &[_]u8{0xe9});
                    emitFixup(&e, @intCast(prog.len + 1), 0);
                    emitU32le(&e, 0);
                }
                if (newspill == 0) {
                    seq(&e, &[_]u8{ 0x31, 0xdb });
                } else {
                    seq(&e, &[_]u8{0xbb});
                    emitU32le(&e, @intCast(newspill));
                }
                seq(&e, &[_]u8{ 0x48, 0x8d, if (is_windows_x64) 0x8d else 0xbd });
                emitU32le(&e, xSlotDisp(layout, callbase));
                seq(&e, &[_]u8{0xe8});
                emitU32le(&e, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(emitPos(&e) + 4))))));
                xRestoreLocals(&e, layout);
                if (nd >= 2) {
                    if (in.arg <= 1) {
                        xLoadRegSlot(&e, layout, 1, scratch + 1);
                    } else {
                        xLoadRegSlot(&e, layout, 1, layout.nlocals + (nd - 2));
                    }
                }
            },
            OP_RET => {
                if (depth_mode and d == 0 and dh > 0) {
                    xCmpImm(&e, 0x49, 0xfd, 0);
                    seq(&e, &[_]u8{ 0x75, 0x04, 0x66, 0x0f, 0x57, 0xc0 });
                } else if (d == 0) seq(&e, &[_]u8{ 0x66, 0x0f, 0x57, 0xc0 });
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, @intCast(prog.len), 0);
                emitU32le(&e, 0);
            },
            OP_POP => {
                xPopTop(&e, layout, d, dh, depth_mode);
                xDecDepth(&e, depth_mode);
            },
            OP_DUP => {
                xPushPrep(&e, prog, layout, d, depth_mode);
            },
            else => {
                e.err = abi.ERR_INVALID;
            },
        }
    }
    const epi_off = emitPos(&e);
    if (depth_mode) {
        xCmpImm(&e, 0x49, 0xfd, 0);
        seq(&e, &[_]u8{ 0x75, 0x04, 0x66, 0x0f, 0x57, 0xc0 });
    } else if (end_zero) seq(&e, &[_]u8{ 0x66, 0x0f, 0x57, 0xc0 });
    xRegTeardown(&e, layout, framesize, depth_mode);
    const ovf_off = emitPos(&e);
    seq(&e, &[_]u8{ 0x48, 0xb8 });
    emitU64le(&e, @intFromPtr(&overflowHelper));
    seq(&e, &[_]u8{ 0xff, 0xd0 });
    xRegTeardown(&e, layout, framesize, depth_mode);
    return emitFinish(&e, prog, offsets, epi_off, ovf_off);
}

fn xEmitAll(p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap, info: ?*XEmitInfo) c_int {
    const start_len = out.len;
    const rc = xEmitAllInner(p, layout, out, limit, depths, info);
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
fn xStackTeardown(e: *Emit, layout: *const Layout, framesize: u32) void {
    if (layout.has_self_call) xDepthLeaveCall(e);
    seq(e, &[_]u8{ 0x48, 0x81, 0xc4 });
    emitU32le(e, framesize);
    seq(e, &[_]u8{ 0x41, 0x5c });
    seq(e, &[_]u8{0x5b});
    seq(e, &[_]u8{0x5d});
    seq(e, &[_]u8{0xc3});
}
fn xEmitAllInner(p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap, info: ?*XEmitInfo) c_int {
    const reg_start = out.len;
    if (xEmitReg(p, layout, out, depths, limit, info)) |rc2| {
        if (rc2 == abi.OK) return rc2;
        out.len = reg_start;
    }
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    const framesize: u32 = @as(u32, @intCast((layout.slots * 8 + 15) & ~@as(c_int, 15))) + if (is_windows_x64) @as(u32, 32) else 0;
    if (layout.has_self_call) xDepthEnterCall(&e, limit);
    seq(&e, &[_]u8{0x55});
    seq(&e, &[_]u8{ 0x48, 0x89, 0xe5 });
    seq(&e, &[_]u8{0x53});
    seq(&e, &[_]u8{ 0x41, 0x54 });
    const pro_sub_len = xSubRsp(&e, framesize, 24);
    if (info) |inf| inf.* = .{ .depth_enter = layout.has_self_call, .prologue_len = 7 + pro_sub_len, .framesize = framesize, .push_r13 = false };
    seq(&e, &[_]u8{ 0x49, 0x89, if (is_windows_x64) 0xcc else 0xfc });
    seq(&e, &[_]u8{ 0x31, 0xdb });
    if (layout.nlocals > 0) {
        seq(&e, &[_]u8{ 0x31, 0xc0 });
        var k: c_int = 0;
        while (k < layout.nlocals) : (k += 1) {
            seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
            emitU32le(&e, xSlotDisp(layout, k));
        }
    }
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        if (e.err != abi.OK) break;
        const in = instrs[i];
        offsets[i] = @intCast(emitPos(&e));
        if (!depths.reachable(i)) continue;
        const need = stackNeed(in.op, in.arg);
        if (depths.lo[i] < need) {
            if (need <= 127) {
                seq(&e, &[_]u8{ 0x48, 0x83, 0xfb });
                emitU8(&e, @intCast(need));
            } else {
                seq(&e, &[_]u8{ 0x48, 0x81, 0xfb });
                emitU32le(&e, @intCast(need));
            }
            seq(&e, &[_]u8{ 0x0f, 0x82 });
            emitFixup(&e, @intCast(p.len + 1), 0);
            emitU32le(&e, 0);
        }
        switch (in.op) {
            OP_CONST => {
                xPushCheck(&e, p, layout);
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @bitCast(in.imm));
                seq(&e, &[_]u8{ 0x48, 0x8d, 0x8d });
                emitU32le(&e, xSlotDisp(layout, layout.nlocals));
                seq(&e, &[_]u8{ 0x48, 0x89, 0x04, 0xd9 });
                seq(&e, &[_]u8{ 0x48, 0xff, 0xc3 });
            },
            OP_LOAD_ARG => {
                seq(&e, &[_]u8{ 0xf2, 0x41, 0x0f, 0x10, 0x84, 0x24 });
                emitU32le(&e, @intCast(8 * in.arg));
                xPushXmm0(&e, p, layout);
            },
            OP_LOAD_LOCAL => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x85 });
                emitU32le(&e, xSlotDisp(layout, in.arg));
                xPushXmm0(&e, p, layout);
            },
            OP_STORE_LOCAL => {
                xLoadTop(&e, layout, 1);
                seq(&e, &[_]u8{ 0x48, 0xff, 0xcb });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x85 });
                emitU32le(&e, xSlotDisp(layout, in.arg));
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x4c, 0xd8, 0xf8 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, x_arith_opc[@intCast(in.op)], 0xc1 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0x48, 0xff, 0xcb });
            },
            OP_MOD => {
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x4c, 0xd8, 0xf8 });
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(&fmod));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0x48, 0xff, 0xcb });
            },
            OP_NEG => {
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8, 0xf8 });
                seq(&e, &[_]u8{ 0x48, 0xb9 });
                emitU64le(&e, 0x8000000000000000);
                seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc9 });
                seq(&e, &[_]u8{ 0x66, 0x0f, 0x57, 0xc1 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf8 });
            },
            OP_SQRT => {
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8, 0xf8 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x51, 0xc0 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf8 });
            },
            OP_MATH1 => {
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8, 0xf8 });
                if (in.arg == 20) {
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x5a, 0xc0 });
                    seq(&e, &[_]u8{ 0xf3, 0x0f, 0x5a, 0xc0 });
                    xLeaStack(&e, layout);
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf8 });
                    continue;
                }
                if (in.arg == 22) {
                    seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x7e, 0xc0 });
                    seq(&e, &[_]u8{ 0x48, 0xb9 });
                    emitU64le(&e, 0x7fffffffffffffff);
                    seq(&e, &[_]u8{ 0x48, 0x21, 0xc8 });
                    seq(&e, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc0 });
                    xLeaStack(&e, layout);
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf8 });
                    continue;
                }
                if (x86_has_sse41 and in.arg >= 23 and in.arg <= 25) {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x3a, 0x0b, 0xc0, if (in.arg == 23) @as(u8, 1) else if (in.arg == 24) @as(u8, 2) else @as(u8, 3) });
                    xLeaStack(&e, layout);
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf8 });
                    continue;
                }
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(math1Fn(in.arg).?));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf8 });
            },
            OP_MATH2 => {
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x4c, 0xd8, 0xf8 });
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(math2Fn(in.arg).?));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0x48, 0xff, 0xcb });
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                const swap = in.op == OP_LT or in.op == OP_LE;
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x4c, 0xd8, 0xf8 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0x31, 0xc0 });
                if (swap) {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc8 });
                } else {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc1 });
                }
                if (in.op == OP_LT or in.op == OP_GT) {
                    seq(&e, &[_]u8{ 0x0f, 0x97, 0xc0 });
                } else if (in.op == OP_LE or in.op == OP_GE) {
                    seq(&e, &[_]u8{ 0x0f, 0x93, 0xc0 });
                } else if (in.op == OP_EQ) {
                    seq(&e, &[_]u8{ 0x0f, 0x94, 0xc0 });
                    seq(&e, &[_]u8{ 0x0f, 0x9b, 0xc1 });
                    seq(&e, &[_]u8{ 0x20, 0xc8 });
                } else {
                    seq(&e, &[_]u8{ 0x0f, 0x95, 0xc0 });
                    seq(&e, &[_]u8{ 0x0f, 0x9a, 0xc1 });
                    seq(&e, &[_]u8{ 0x08, 0xc8 });
                }
                seq(&e, &[_]u8{ 0x0f, 0xb6, 0xc0 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x2a, 0xc0 });
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xd8, 0xf0 });
                seq(&e, &[_]u8{ 0x48, 0xff, 0xcb });
            },
            OP_RANDOM => {
                xPushCheck(&e, p, layout);
                seq(&e, &[_]u8{ 0x48, 0xb8 });
                emitU64le(&e, @intFromPtr(&if_math_random));
                seq(&e, &[_]u8{ 0xff, 0xd0 });
                xStorePushXmm0(&e, layout);
            },
            OP_JMP => {
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, in.arg, 0);
                emitU32le(&e, 0);
            },
            OP_JZ => {
                xLoadTop(&e, layout, 1);
                seq(&e, &[_]u8{ 0x48, 0xff, 0xcb });
                seq(&e, &[_]u8{ 0x66, 0x0f, 0x57, 0xc9 });
                seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc1 });
                seq(&e, &[_]u8{ 0x7a, 0x06 });
                seq(&e, &[_]u8{ 0x0f, 0x84 });
                emitFixup(&e, in.arg, 0);
                emitU32le(&e, 0);
            },
            OP_CALL_SELF => {
                const callbase = layout.nlocals + layout.stackcap;
                if (in.arg == 0) xPushCheck(&e, p, layout);
                xLeaStack(&e, layout);
                seq(&e, &[_]u8{ 0x48, 0x89, 0xd9 });
                if (in.arg > 127) {
                    seq(&e, &[_]u8{ 0x48, 0x81, 0xe9 });
                    emitU32le(&e, @intCast(in.arg));
                } else if (in.arg > 0) {
                    seq(&e, &[_]u8{ 0x48, 0x83, 0xe9 });
                    emitU8(&e, @intCast(in.arg));
                }
                var k: c_int = 0;
                while (k < in.arg) : (k += 1) {
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x84, 0xc8 });
                    emitU32le(&e, @intCast(8 * k));
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x85 });
                    emitU32le(&e, xSlotDisp(layout, callbase + k));
                }
                if (in.arg < layout.nargs) {
                    seq(&e, &[_]u8{ 0x31, 0xc0 });
                    k = in.arg;
                    while (k < layout.nargs) : (k += 1) {
                        seq(&e, &[_]u8{ 0x48, 0x89, 0x85 });
                        emitU32le(&e, xSlotDisp(layout, callbase + k));
                    }
                }
                if (in.arg > 127) {
                    seq(&e, &[_]u8{ 0x48, 0x81, 0xeb });
                    emitU32le(&e, @intCast(in.arg));
                } else if (in.arg > 0) {
                    seq(&e, &[_]u8{ 0x48, 0x83, 0xeb });
                    emitU8(&e, @intCast(in.arg));
                }
                seq(&e, &[_]u8{ 0x48, 0x8d, if (is_windows_x64) 0x8d else 0xbd });
                emitU32le(&e, xSlotDisp(layout, callbase));
                seq(&e, &[_]u8{0xe8});
                emitU32le(&e, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(emitPos(&e) + 4))))));
                xPushXmm0(&e, p, layout);
            },
            OP_RET => {
                seq(&e, &[_]u8{ 0x48, 0x85, 0xdb });
                seq(&e, &[_]u8{ 0x75, 0x09 });
                seq(&e, &[_]u8{ 0x66, 0x0f, 0x57, 0xc0 });
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, @intCast(p.len), 0);
                emitU32le(&e, 0);
                xLoadTop(&e, layout, 1);
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, @intCast(p.len), 0);
                emitU32le(&e, 0);
            },
            OP_POP => {
                seq(&e, &[_]u8{ 0x48, 0xff, 0xcb });
            },
            OP_DUP => {
                xLoadTop(&e, layout, 1);
                xPushXmm0(&e, p, layout);
            },
            else => {
                e.err = abi.ERR_INVALID;
            },
        }
    }
    const epi_off = emitPos(&e);
    seq(&e, &[_]u8{ 0x48, 0x85, 0xdb });
    seq(&e, &[_]u8{ 0x75, 9 });
    seq(&e, &[_]u8{ 0x66, 0x0f, 0x57, 0xc0 });
    seq(&e, &[_]u8{0xe9});
    emitU32le(&e, 13);
    xLoadTop(&e, layout, 1);
    xStackTeardown(&e, layout, framesize);
    const ovf_off = emitPos(&e);
    seq(&e, &[_]u8{ 0x48, 0xb8 });
    emitU64le(&e, @intFromPtr(&overflowHelper));
    seq(&e, &[_]u8{ 0xff, 0xd0 });
    xStackTeardown(&e, layout, framesize);
    return emitFinish(&e, p, offsets, epi_off, ovf_off);
}

export fn if_jit_emit_x86_64(prog: ?*const abi.BcProgram, out_code: ?*abi.Buf) c_int {
    const out = out_code orelse return abi.ERR_INVALID;
    var layout: Layout = .{};
    var depths: DepthMap = undefined;
    const rc = validateDepths(prog, &layout, &depths);
    if (rc != abi.OK) return rc;
    defer depths.free();
    if (emitWorkExceeded(&depths)) return abi.ERR_UNSUPPORTED;
    return xEmitAll(prog.?, &layout, out, DEFAULT_DEPTH_LIMIT, &depths, null);
}

fn aWord(e: *Emit, w: u32) void {
    emitU32le(e, w);
}

fn aMovImm64(e: *Emit, rd: u32, v: u64) void {
    aWord(e, 0xd2800000 | (@as(u32, @truncate(v & 0xffff)) << 5) | rd);
    var shift: u32 = 16;
    while (shift < 64) : (shift += 16) {
        const chunk: u32 = @truncate((v >> @as(u6, @intCast(shift))) & 0xffff);
        const base: u32 = if (shift == 16) 0xf2a00000 else if (shift == 32) 0xf2c00000 else 0xf2e00000;
        if (chunk != 0) aWord(e, base | (chunk << 5) | rd);
    }
}

fn aAddImm(e: *Emit, rd: u32, rn: u32, imm: c_int) void {
    if (imm >= 0 and imm <= 4095) {
        aWord(e, 0x91000000 | (@as(u32, @intCast(imm)) << 10) | (rn << 5) | rd);
    } else if (imm < 0 and imm >= -4095) {
        aWord(e, 0xd1000000 | (@as(u32, @intCast(-imm)) << 10) | (rn << 5) | rd);
    } else {
        aMovImm64(e, 9, @bitCast(@as(i64, imm)));
        aWord(e, 0x8b090000 | (rn << 5) | rd);
    }
}

fn aPushCheck(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    aWord(e, 0xf1000000 | (@as(u32, @intCast(layout.stackcap)) << 10) | (20 << 5) | 31);
    aWord(e, 0x54000043);
    emitFixup(e, @intCast(prog.len + 1), 1);
    aWord(e, 0x14000000);
}

fn aStorePushD0(e: *Emit) void {
    aWord(e, 0xfc207ac0 | (20 << 16) | (22 << 5) | 0);
    aWord(e, 0x91000694);
}
fn aPushD0(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    aPushCheck(e, prog, layout);
    aStorePushD0(e);
}
fn aSubSp(e: *Emit, framesize: c_int) void {
    if (framesize <= 4032) {
        aWord(e, 0xd10003ff | (@as(u32, @intCast(framesize)) << 10));
    } else {
        aMovImm64(e, 9, @intCast(framesize));
        aWord(e, 0xcb2963e9);
        aWord(e, 0xd13f03ea);
        aWord(e, 0xeb09015f);
        aWord(e, 0x54000089);
        aWord(e, 0x3940015f);
        aWord(e, 0xd140054a);
        aWord(e, 0x17fffffc);
        aWord(e, 0x3940013f);
        aWord(e, 0x9100013f);
    }
}

fn aLoadTop(e: *Emit, dreg: u32, from_top: u32) void {
    aWord(e, 0xd1000000 | (from_top << 10) | (20 << 5) | 9);
    aWord(e, 0xfc607ac0 | (9 << 16) | (22 << 5) | dreg);
}

fn aStoreTopIndexed(e: *Emit, dreg: u32) void {
    aWord(e, 0xfc207ac0 | (9 << 16) | (22 << 5) | dreg);
}

fn aDepthEnterCall(e: *Emit, limit: u32) void {
    aMovImm64(e, 1, limit);
    aMovImm64(e, 9, @intFromPtr(&depthEnterHelper));
    aWord(e, 0xd63f0120);
    aWord(e, 0xb50000c0);
    aMovImm64(e, 9, 0x7ff8000000000001);
    aWord(e, 0x9e670120);
    aWord(e, 0xa8c17bfd);
    aWord(e, 0xd65f03c0);
}
fn aDepthLeaveCall(e: *Emit) void {
    aMovImm64(e, 9, @intFromPtr(&depthLeaveHelper));
    aWord(e, 0xd63f0120);
}
const AEmitInfo = struct {
    depth_enter: bool = false,
    main_start: usize = 0,
    framesize: u32 = 0,
    epi_teardown: usize = 0,
    ovf_teardown: usize = 0,
};
fn aTeardown(e: *Emit, layout: *const Layout, framesize: c_int) usize {
    if (layout.has_self_call) aDepthLeaveCall(e);
    const add_off = emitPos(e);
    if (framesize <= 4095) {
        aWord(e, 0x910003ff | (@as(u32, @intCast(framesize)) << 10));
    } else {
        aMovImm64(e, 9, @intCast(framesize));
        aWord(e, 0x8b2963ff);
    }
    aWord(e, 0xa8c163f7);
    aWord(e, 0xa8c15bf5);
    aWord(e, 0xa8c153f3);
    aWord(e, 0xa8c17bfd);
    aWord(e, 0xd65f03c0);
    return add_off;
}
fn aEmitAll(p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap, info: ?*AEmitInfo) c_int {
    const start_len = out.len;
    const rc = aEmitAllInner(p, layout, out, limit, depths, info);
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
fn aEmitAllInner(p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap, info: ?*AEmitInfo) c_int {
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    const framesize: c_int = (layout.slots * 8 + 15) & ~@as(c_int, 15);
    aWord(&e, 0xa9bf7bfd);
    aWord(&e, 0x910003fd);
    if (layout.has_self_call) aDepthEnterCall(&e, limit);
    if (info) |inf| inf.* = .{ .depth_enter = layout.has_self_call, .main_start = emitPos(&e), .framesize = @intCast(framesize) };
    aWord(&e, 0xa9bf53f3);
    aWord(&e, 0xa9bf5bf5);
    aWord(&e, 0xa9bf63f7);
    aSubSp(&e, framesize);
    aWord(&e, 0xaa0003f3);
    aWord(&e, 0xaa1f03f4);
    aWord(&e, 0x910003f5);
    aAddImm(&e, 22, 21, 8 * layout.nlocals);
    aAddImm(&e, 23, 21, 8 * (layout.nlocals + layout.stackcap));
    if (layout.nlocals > 0) {
        var k: c_int = 0;
        while (k < layout.nlocals) : (k += 1) {
            aWord(&e, 0xf9000000 | (@as(u32, @intCast(k)) << 10) | (21 << 5) | 31);
        }
    }
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        if (e.err != abi.OK) break;
        const in = instrs[i];
        offsets[i] = @intCast(emitPos(&e));
        if (!depths.reachable(i)) continue;
        const need = stackNeed(in.op, in.arg);
        if (depths.lo[i] < need) {
            aWord(&e, 0xf1000000 | (@as(u32, @intCast(need)) << 10) | (20 << 5) | 31);
            aWord(&e, 0x54000042);
            emitFixup(&e, @intCast(p.len + 1), 1);
            aWord(&e, 0x14000000);
        }
        switch (in.op) {
            OP_CONST => {
                aMovImm64(&e, 9, @bitCast(in.imm));
                aPushCheck(&e, p, layout);
                aWord(&e, 0xf8207ac0 | (20 << 16) | (22 << 5) | 9);
                aWord(&e, 0x91000694);
            },
            OP_LOAD_ARG => {
                aWord(&e, 0xfd400000 | (@as(u32, @intCast(in.arg)) << 10) | (19 << 5) | 0);
                aPushD0(&e, p, layout);
            },
            OP_LOAD_LOCAL => {
                aWord(&e, 0xfd400000 | (@as(u32, @intCast(in.arg)) << 10) | (21 << 5) | 0);
                aPushD0(&e, p, layout);
            },
            OP_STORE_LOCAL => {
                aLoadTop(&e, 0, 1);
                aWord(&e, 0xd1000694);
                aWord(&e, 0xfd000000 | (@as(u32, @intCast(in.arg)) << 10) | (21 << 5) | 0);
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                aLoadTop(&e, 1, 1);
                aLoadTop(&e, 0, 2);
                aWord(&e, a_arith_opc[@intCast(in.op)]);
                aStoreTopIndexed(&e, 0);
                aWord(&e, 0xd1000694);
            },
            OP_MOD => {
                aLoadTop(&e, 1, 1);
                aLoadTop(&e, 0, 2);
                aMovImm64(&e, 9, @intFromPtr(&fmod));
                aWord(&e, 0xd63f0120);
                aLoadTop(&e, 1, 2);
                aStoreTopIndexed(&e, 0);
                aWord(&e, 0xd1000694);
            },
            OP_NEG => {
                aLoadTop(&e, 0, 1);
                aWord(&e, 0x1e614000);
                aStoreTopIndexed(&e, 0);
            },
            OP_SQRT => {
                aLoadTop(&e, 0, 1);
                aWord(&e, 0x1e61c000);
                aStoreTopIndexed(&e, 0);
            },
            OP_MATH1 => {
                aLoadTop(&e, 0, 1);
                const inline_op: u32 = switch (in.arg) {
                    20 => 0x1e624000,
                    22 => 0x1e60c000,
                    23 => 0x1e654000,
                    24 => 0x1e64c000,
                    25 => 0x1e65c000,
                    else => 0,
                };
                if (inline_op != 0) {
                    aWord(&e, inline_op);
                    if (in.arg == 20) aWord(&e, 0x1e22c000);
                } else {
                    aMovImm64(&e, 9, @intFromPtr(math1Fn(in.arg).?));
                    aWord(&e, 0xd63f0120);
                    aLoadTop(&e, 1, 1);
                }
                aStoreTopIndexed(&e, 0);
            },
            OP_MATH2 => {
                aLoadTop(&e, 1, 1);
                aLoadTop(&e, 0, 2);
                aMovImm64(&e, 9, @intFromPtr(math2Fn(in.arg).?));
                aWord(&e, 0xd63f0120);
                aLoadTop(&e, 1, 2);
                aStoreTopIndexed(&e, 0);
                aWord(&e, 0xd1000694);
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                const swap = in.op == OP_LT or in.op == OP_LE;
                aLoadTop(&e, 1, 1);
                aLoadTop(&e, 0, 2);
                if (swap) {
                    aWord(&e, 0x1e602020);
                } else {
                    aWord(&e, 0x1e612000);
                }
                const cond_inv: u32 = if (in.op == OP_LT or in.op == OP_GT) 13 else if (in.op == OP_LE or in.op == OP_GE) 11 else if (in.op == OP_EQ) 1 else 0;
                aWord(&e, 0x9a9f07e0 | (cond_inv << 12) | 10);
                aWord(&e, 0x9e620140);
                aStoreTopIndexed(&e, 0);
                aWord(&e, 0xd1000694);
            },
            OP_RANDOM => {
                aPushCheck(&e, p, layout);
                aMovImm64(&e, 9, @intFromPtr(&if_math_random));
                aWord(&e, 0xd63f0120);
                aStorePushD0(&e);
            },
            OP_JMP => {
                emitFixup(&e, in.arg, 1);
                aWord(&e, 0x14000000);
            },
            OP_JZ => {
                aLoadTop(&e, 0, 1);
                aWord(&e, 0xd1000694);
                aWord(&e, 0x1e602008);
                aWord(&e, 0x54000041);
                emitFixup(&e, in.arg, 1);
                aWord(&e, 0x14000000);
            },
            OP_CALL_SELF => {
                if (in.arg == 0) aPushCheck(&e, p, layout);
                var k: c_int = 0;
                while (k < in.arg) : (k += 1) {
                    aLoadTop(&e, 0, @intCast(in.arg - k));
                    aWord(&e, 0xfd000000 | (@as(u32, @intCast(k)) << 10) | (23 << 5) | 0);
                }
                k = in.arg;
                while (k < layout.nargs) : (k += 1) {
                    aWord(&e, 0xf9000000 | (@as(u32, @intCast(k)) << 10) | (23 << 5) | 31);
                }
                if (in.arg > 0) {
                    aWord(&e, 0xd1000000 | (@as(u32, @intCast(in.arg)) << 10) | (20 << 5) | 20);
                }
                aWord(&e, 0xaa1703e0);
                if (emitPos(&e) / 4 > 33554432) e.err = abi.ERR_UNSUPPORTED;
                const rel: i64 = -@as(i64, @intCast(emitPos(&e) / 4));
                aWord(&e, 0x94000000 | (@as(u32, @bitCast(@as(i32, @truncate(rel)))) & 0x03ffffff));
                aPushD0(&e, p, layout);
            },
            OP_RET => {
                aWord(&e, 0xf100029f);
                aWord(&e, 0x54000061);
                aWord(&e, 0x9e6703e0);
                emitFixup(&e, @intCast(p.len), 1);
                aWord(&e, 0x14000000);
                aLoadTop(&e, 0, 1);
                emitFixup(&e, @intCast(p.len), 1);
                aWord(&e, 0x14000000);
            },
            OP_POP => {
                aWord(&e, 0xd1000694);
            },
            OP_DUP => {
                aLoadTop(&e, 0, 1);
                aPushD0(&e, p, layout);
            },
            else => {
                e.err = abi.ERR_INVALID;
            },
        }
    }
    const epi_off = emitPos(&e);
    aWord(&e, 0xf100029f);
    aWord(&e, 0x54000061);
    aWord(&e, 0x9e6703e0);
    aWord(&e, 0x14000003);
    aLoadTop(&e, 0, 1);
    const epi_td = aTeardown(&e, layout, framesize);
    const ovf_off = emitPos(&e);
    aMovImm64(&e, 9, @intFromPtr(&overflowHelper));
    aWord(&e, 0xd63f0120);
    const ovf_td = aTeardown(&e, layout, framesize);
    if (info) |inf| {
        inf.epi_teardown = epi_td;
        inf.ovf_teardown = ovf_td;
    }
    return emitFinish(&e, p, offsets, epi_off, ovf_off);
}

export fn if_jit_emit_arm64(prog: ?*const abi.BcProgram, out_code: ?*abi.Buf) c_int {
    const out = out_code orelse return abi.ERR_INVALID;
    var layout: Layout = .{};
    var depths: DepthMap = undefined;
    const rc = validateDepths(prog, &layout, &depths);
    if (rc != abi.OK) return rc;
    defer depths.free();
    if (emitWorkExceeded(&depths)) return abi.ERR_UNSUPPORTED;
    return aEmitAll(prog.?, &layout, out, DEFAULT_DEPTH_LIMIT, &depths, null);
}

fn cmpLtHelper(a: f64, b: f64) callconv(.c) f64 {
    return if (a < b) 1.0 else 0.0;
}
fn cmpLeHelper(a: f64, b: f64) callconv(.c) f64 {
    return if (a <= b) 1.0 else 0.0;
}
fn cmpGtHelper(a: f64, b: f64) callconv(.c) f64 {
    return if (a > b) 1.0 else 0.0;
}
fn cmpGeHelper(a: f64, b: f64) callconv(.c) f64 {
    return if (a >= b) 1.0 else 0.0;
}
fn cmpEqHelper(a: f64, b: f64) callconv(.c) f64 {
    return if (a == b) 1.0 else 0.0;
}
fn cmpNeHelper(a: f64, b: f64) callconv(.c) f64 {
    return if (a != b) 1.0 else 0.0;
}
fn cmpHelper(op: c_int) usize {
    return switch (op) {
        OP_LT => @intFromPtr(&cmpLtHelper),
        OP_LE => @intFromPtr(&cmpLeHelper),
        OP_GT => @intFromPtr(&cmpGtHelper),
        OP_GE => @intFromPtr(&cmpGeHelper),
        OP_EQ => @intFromPtr(&cmpEqHelper),
        else => @intFromPtr(&cmpNeHelper),
    };
}

const StackBe = enum { riscv64, riscv32, loongarch64, arm32 };
const arm_hard_float = builtin.abi == .eabihf or builtin.abi == .gnueabihf or builtin.abi == .musleabihf;

fn beFrameTotal(comptime be: StackBe, layout: *const Layout) usize {
    const slots: usize = @intCast(layout.slots);
    if (be == .arm32) return (slots * 8 + 7) & ~@as(usize, 7);
    if (be == .riscv32) return (slots * 8 + 24 + 15) & ~@as(usize, 15);
    return (slots * 8 + 48 + 15) & ~@as(usize, 15);
}
fn beWord(e: *Emit, w: u32) void {
    emitU32le(e, w);
}
fn rvAddi(e: *Emit, rd: u32, rs: u32, imm: i32) void {
    beWord(e, (@as(u32, @bitCast(imm)) & 0xfff) << 20 | rs << 15 | rd << 7 | 0x13);
}
fn rvLi(e: *Emit, rd: u32, v: i64) void {
    if (v >= -2048 and v <= 2047) {
        rvAddi(e, rd, 0, @intCast(v));
        return;
    }
    const hi: i64 = @divFloor(v + 0x800, 4096);
    const lo: i64 = v - hi * 4096;
    beWord(e, (@as(u32, @bitCast(@as(i32, @intCast(hi)))) & 0xfffff) << 12 | rd << 7 | 0x37);
    if (lo != 0) rvAddi(e, rd, rd, @intCast(lo));
}
fn rvJal(e: *Emit, rd: u32, off: i32) void {
    const u: u32 = @bitCast(off);
    beWord(e, (u & 0x100000) << 11 | (u & 0x7fe) << 20 | (u & 0x800) << 9 | (u & 0xff000) | rd << 7 | 0x6f);
}
fn rvBranch(e: *Emit, funct3: u32, rs1: u32, rs2: u32, off: i32) void {
    const u: u32 = @bitCast(off);
    beWord(e, (u & 0x1000) << 19 | (u & 0x7e0) << 20 | rs2 << 20 | rs1 << 15 | funct3 << 12 | (u & 0x1e) << 7 | (u & 0x800) >> 4 | 0x63);
}
fn rvLiteralT0(e: *Emit, v: u64) void {
    if (emitPos(e) % 8 != 0) beWord(e, 0x00000013);
    beWord(e, 0x00000297);
    beWord(e, 16 << 20 | 5 << 15 | 3 << 12 | 5 << 7 | 0x03);
    rvJal(e, 0, 16);
    beWord(e, 0x00000013);
    emitU64le(e, v);
}
fn rvCallAddr(e: *Emit, addr: usize) void {
    rvLiteralT0(e, addr);
    beWord(e, 5 << 15 | 1 << 7 | 0x67);
}
fn rvLiteralT0_32(e: *Emit, v: u32) void {
    beWord(e, 0x00000297);
    beWord(e, 12 << 20 | 5 << 15 | 2 << 12 | 5 << 7 | 0x03);
    rvJal(e, 0, 8);
    emitU32le(e, v);
}
fn rvCallAddr32(e: *Emit, addr: usize) void {
    rvLiteralT0_32(e, @truncate(addr));
    beWord(e, 5 << 15 | 1 << 7 | 0x67);
}
fn rvPatchBranch(e: *Emit, pos: usize, funct3: u32, rs1: u32, rs2: u32, off: i32) void {
    if (e.err != abi.OK) return;
    const data = e.out.data orelse return;
    const u: u32 = @bitCast(off);
    const w = (u & 0x1000) << 19 | (u & 0x7e0) << 20 | rs2 << 20 | rs1 << 15 | funct3 << 12 | (u & 0x1e) << 7 | (u & 0x800) >> 4 | 0x63;
    const dst: [*]u8 = data + e.base + pos;
    dst[0] = @truncate(w);
    dst[1] = @truncate(w >> 8);
    dst[2] = @truncate(w >> 16);
    dst[3] = @truncate(w >> 24);
}
fn rvJmpFix(e: *Emit, target: c_int) void {
    emitFixup(e, target, 3);
    beWord(e, 0x00000297);
    beWord(e, 5 << 15 | 0x67);
}
fn laLiD(e: *Emit, rd: u32, v: u64) void {
    beWord(e, 0x14000000 | @as(u32, @truncate((v >> 12) & 0xfffff)) << 5 | rd);
    beWord(e, 0x03800000 | @as(u32, @truncate(v & 0xfff)) << 10 | rd << 5 | rd);
    beWord(e, 0x16000000 | @as(u32, @truncate((v >> 32) & 0xfffff)) << 5 | rd);
    beWord(e, 0x03000000 | @as(u32, @truncate((v >> 52) & 0xfff)) << 10 | rd << 5 | rd);
}
fn laLi(e: *Emit, rd: u32, v: i64) void {
    if (v >= -2048 and v <= 2047) {
        beWord(e, 0x02c00000 | (@as(u32, @bitCast(@as(i32, @intCast(v)))) & 0xfff) << 10 | rd);
    } else if (v >= 0 and v <= 4095) {
        beWord(e, 0x03800000 | @as(u32, @intCast(v)) << 10 | rd);
    } else {
        beWord(e, 0x14000000 | (@as(u32, @bitCast(@as(i32, @intCast(@divFloor(v, 4096))))) & 0xfffff) << 5 | rd);
        beWord(e, 0x03800000 | @as(u32, @intCast(@mod(v, 4096))) << 10 | rd << 5 | rd);
    }
}
fn laCallAddr(e: *Emit, addr: usize) void {
    laLiD(e, 12, addr);
    beWord(e, 0x4c000000 | 12 << 5 | 1);
}
fn laJmpFix(e: *Emit, target: c_int) void {
    emitFixup(e, target, 4);
    beWord(e, 0x50000000);
}
fn a32LiReg(e: *Emit, rd: u32, v: u32) void {
    beWord(e, 0xe3000000 | (v & 0xf000) << 4 | rd << 12 | (v & 0xfff));
    if (v >> 16 != 0) beWord(e, 0xe3400000 | ((v >> 16) & 0xf000) << 4 | rd << 12 | ((v >> 16) & 0xfff));
}
fn a32CallAddr(e: *Emit, addr: usize) void {
    a32LiReg(e, 12, @truncate(addr));
    beWord(e, 0xe12fff3c);
}
fn a32JmpFix(e: *Emit, target: c_int) void {
    beWord(e, 0xe59f0000);
    beWord(e, 0xe08ff000);
    emitFixup(e, target, 5);
    beWord(e, 0);
}
fn beJmp(comptime be: StackBe, e: *Emit, target: c_int) void {
    switch (be) {
        .riscv64, .riscv32 => rvJmpFix(e, target),
        .loongarch64 => laJmpFix(e, target),
        .arm32 => a32JmpFix(e, target),
    }
}
fn beCall(comptime be: StackBe, e: *Emit, addr: usize, arity: u32) void {
    switch (be) {
        .riscv64 => rvCallAddr(e, addr),
        .riscv32 => rvCallAddr32(e, addr),
        .loongarch64 => laCallAddr(e, addr),
        .arm32 => {
            if (!arm_hard_float) {
                if (arity >= 1) beWord(e, 0xec510b10);
                if (arity >= 2) beWord(e, 0xec532b11);
            }
            a32CallAddr(e, addr);
            if (!arm_hard_float) beWord(e, 0xec410b10);
        },
    }
}
fn beConstA(comptime be: StackBe, e: *Emit, bits: u64) void {
    switch (be) {
        .riscv64 => {
            rvLiteralT0(e, bits);
            beWord(e, 0xf2000000 | 5 << 15 | 10 << 7 | 0x53);
        },
        .riscv32 => {
            if (emitPos(e) % 8 != 0) beWord(e, 0x00000013);
            beWord(e, 0x00000297);
            beWord(e, 16 << 20 | 5 << 15 | 3 << 12 | 10 << 7 | 0x07);
            rvJal(e, 0, 16);
            beWord(e, 0x00000013);
            emitU64le(e, bits);
        },
        .loongarch64 => {
            laLiD(e, 12, bits);
            beWord(e, 0x0114a800 | 12 << 5);
        },
        .arm32 => {
            a32LiReg(e, 0, @truncate(bits));
            a32LiReg(e, 1, @truncate(bits >> 32));
            beWord(e, 0xec410b10);
        },
    }
}
fn bePrologue(comptime be: StackBe, e: *Emit, prog: *const abi.BcProgram, layout: *const Layout, limit: u32) void {
    _ = prog;
    const total = beFrameTotal(be, layout);
    const slots: usize = @intCast(layout.slots);
    switch (be) {
        .riscv64, .riscv32 => {
            const save_sz = total - slots * 8;
            const rest = slots * 8;
            const reg_bytes: usize = if (be == .riscv32) 4 else 8;
            const width3: u32 = if (be == .riscv32) 2 else 3;
            rvLi(e, 5, -@as(i64, @intCast(save_sz)));
            beWord(e, 2 << 20 | 5 << 15 | 2 << 7 | 0x33);
            const saves = [_]u32{ 1, 9, 18, 19, 20, 21 };
            for (saves, 0..) |reg, idx| {
                rvLi(e, 5, @intCast(idx * reg_bytes));
                beWord(e, 2 << 20 | 5 << 15 | 5 << 7 | 0x33);
                beWord(e, reg << 20 | 5 << 15 | width3 << 12 | 0x23);
            }
            rvAddi(e, 9, 10, 0);
            if (layout.has_self_call) {
                rvAddi(e, 10, 9, 0);
                rvLi(e, 11, limit);
                if (be == .riscv32) rvCallAddr32(e, @intFromPtr(&depthEnterHelper)) else rvCallAddr(e, @intFromPtr(&depthEnterHelper));
                const branch_pos = emitPos(e);
                rvBranch(e, 1, 10, 0, 0);
                beConstA(be, e, 0x7ff8000000000001);
                for (saves, 0..) |reg, idx| {
                    rvLi(e, 5, @intCast(idx * reg_bytes));
                    beWord(e, 2 << 20 | 5 << 15 | 5 << 7 | 0x33);
                    beWord(e, 5 << 15 | width3 << 12 | reg << 7 | 0x03);
                }
                rvLi(e, 5, @intCast(save_sz));
                beWord(e, 5 << 20 | 2 << 15 | 2 << 7 | 0x33);
                beWord(e, 1 << 15 | 0x67);
                rvPatchBranch(e, branch_pos, 1, 10, 0, @intCast(@as(i64, @intCast(emitPos(e))) - @as(i64, @intCast(branch_pos))));
                rvAddi(e, 9, 10, 0);
            }
            if (rest > 4096 - save_sz) {
                rvLi(e, 6, -@as(i64, @intCast(rest)));
                beWord(e, 6 << 20 | 2 << 15 | 6 << 7 | 0x33);
                rvLi(e, 5, -@as(i64, @intCast(4096 - save_sz)));
                beWord(e, 2 << 20 | 5 << 15 | 5 << 7 | 0x33);
                rvLi(e, 7, -4096);
                rvBranch(e, 7, 6, 5, 16);
                beWord(e, 5 << 15 | 0x03);
                beWord(e, 7 << 20 | 5 << 15 | 5 << 7 | 0x33);
                rvJal(e, 0, -12);
                beWord(e, 6 << 15 | 0x03);
                rvAddi(e, 2, 6, 0);
            } else {
                rvLi(e, 5, -@as(i64, @intCast(rest)));
                beWord(e, 2 << 20 | 5 << 15 | 2 << 7 | 0x33);
            }
            rvAddi(e, 18, 2, 0);
            rvLi(e, 5, 8 * @as(i64, layout.nlocals));
            beWord(e, 5 << 20 | 18 << 15 | 20 << 7 | 0x33);
            rvLi(e, 5, 8 * @as(i64, layout.nlocals + layout.stackcap));
            beWord(e, 5 << 20 | 18 << 15 | 21 << 7 | 0x33);
            rvAddi(e, 19, 0, 0);
            var k: c_int = 0;
            while (k < layout.nlocals) : (k += 1) {
                rvLi(e, 5, 8 * @as(i64, k));
                beWord(e, 18 << 20 | 5 << 15 | 5 << 7 | 0x33);
                if (be == .riscv32) {
                    beWord(e, 0 << 20 | 5 << 15 | 2 << 12 | 0x23);
                    beWord(e, 0 << 20 | 5 << 15 | 2 << 12 | 4 << 7 | 0x23);
                } else {
                    beWord(e, 0 << 20 | 5 << 15 | 3 << 12 | 0x23);
                }
            }
        },
        .loongarch64 => {
            const save_sz = total - slots * 8;
            const rest = slots * 8;
            laLi(e, 12, -@as(i64, @intCast(save_sz)));
            beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 3);
            const saves = [_]u32{ 1, 23, 24, 25, 26, 27 };
            for (saves, 0..) |reg, idx| {
                laLi(e, 12, @intCast(idx * 8));
                beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 12);
                beWord(e, 0x29c00000 | 12 << 5 | reg);
            }
            beWord(e, 0x00150000 | 4 << 10 | 23);
            if (layout.has_self_call) {
                beWord(e, 0x00150000 | 23 << 10 | 4);
                laLi(e, 5, limit);
                laCallAddr(e, @intFromPtr(&depthEnterHelper));
                beWord(e, 0x5c000000 | 27 << 10 | 4 << 5);
                beConstA(.loongarch64, e, 0x7ff8000000000001);
                for (saves, 0..) |reg, idx| {
                    laLi(e, 12, @intCast(idx * 8));
                    beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 12);
                    beWord(e, 0x28c00000 | 12 << 5 | reg);
                }
                laLi(e, 12, @intCast(save_sz));
                beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 3);
                beWord(e, 0x4c000000 | 1 << 5);
                beWord(e, 0x00150000 | 4 << 10 | 23);
            }
            if (rest > 4096 - save_sz) {
                laLi(e, 12, -@as(i64, @intCast(rest)));
                beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 12);
                laLi(e, 13, -@as(i64, @intCast(4096 - save_sz)));
                beWord(e, 0x00108000 | 13 << 10 | 3 << 5 | 13);
                laLi(e, 14, -4096);
                beWord(e, 0x6c000000 | 4 << 10 | 12 << 5 | 13);
                beWord(e, 0x28000000 | 13 << 5);
                beWord(e, 0x00108000 | 14 << 10 | 13 << 5 | 13);
                beWord(e, 0x53fff7ff);
                beWord(e, 0x28000000 | 12 << 5);
                beWord(e, 0x00150000 | 12 << 10 | 3);
            } else {
                laLi(e, 12, -@as(i64, @intCast(rest)));
                beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 3);
            }
            beWord(e, 0x00150000 | 3 << 10 | 24);
            laLi(e, 12, 8 * @as(i64, layout.nlocals));
            beWord(e, 0x00108000 | 12 << 10 | 24 << 5 | 26);
            laLi(e, 12, 8 * @as(i64, layout.nlocals + layout.stackcap));
            beWord(e, 0x00108000 | 12 << 10 | 24 << 5 | 27);
            beWord(e, 0x02c00000 | 25);
            var k: c_int = 0;
            while (k < layout.nlocals) : (k += 1) {
                laLi(e, 12, 8 * @as(i64, k));
                beWord(e, 0x00108000 | 24 << 10 | 12 << 5 | 12);
                beWord(e, 0x29c00000 | 12 << 5);
            }
        },
        .arm32 => {
            beWord(e, 0xe92d41f0);
            beWord(e, 0xe1a04000);
            if (layout.has_self_call) {
                beWord(e, 0xe1a00004);
                a32LiReg(e, 1, limit);
                a32CallAddr(e, @intFromPtr(&depthEnterHelper));
                beWord(e, 0xe3500000);
                beWord(e, 0x1a000004);
                beConstA(.arm32, e, 0x7ff8000000000001);
                beWord(e, 0xe8bd81f0);
                beWord(e, 0xe1a04000);
            }
            a32LiReg(e, 0, @intCast(total));
            if (total > 4072) {
                beWord(e, 0xe04d1000);
                a32LiReg(e, 2, 4072);
                beWord(e, 0xe04d2002);
                beWord(e, 0xe1520001);
                beWord(e, 0x9a000002);
                beWord(e, 0xe5d23000);
                beWord(e, 0xe2422a01);
                beWord(e, 0xeafffffa);
                beWord(e, 0xe5d13000);
                beWord(e, 0xe1a0d001);
            } else {
                beWord(e, 0xe04dd000);
            }
            beWord(e, 0xe1a0500d);
            beWord(e, 0xe3a06000);
            a32LiReg(e, 0, @intCast(8 * layout.nlocals));
            beWord(e, 0xe0857000);
            a32LiReg(e, 0, @intCast(8 * (layout.nlocals + layout.stackcap)));
            beWord(e, 0xe0858000);
            beWord(e, 0xe3a00000);
            var k: c_int = 0;
            while (k < layout.nlocals) : (k += 1) {
                a32LiReg(e, 1, @intCast(8 * k));
                beWord(e, 0xe0851001);
                beWord(e, 0xe5810000);
                beWord(e, 0xe5810004);
            }
        },
    }
}
fn beTeardown(comptime be: StackBe, e: *Emit, layout: *const Layout, leave: bool) void {
    const total = beFrameTotal(be, layout);
    const slots: usize = @intCast(layout.slots);
    if (leave and layout.has_self_call) beCall(be, e, @intFromPtr(&depthLeaveHelper), 1);
    switch (be) {
        .riscv64, .riscv32 => {
            const saves = [_]u32{ 1, 9, 18, 19, 20, 21 };
            const reg_bytes: usize = if (be == .riscv32) 4 else 8;
            const width3: u32 = if (be == .riscv32) 2 else 3;
            for (saves, 0..) |reg, idx| {
                rvLi(e, 5, @intCast(slots * 8 + idx * reg_bytes));
                beWord(e, 2 << 20 | 5 << 15 | 5 << 7 | 0x33);
                beWord(e, 5 << 15 | width3 << 12 | reg << 7 | 0x03);
            }
            rvLi(e, 5, @intCast(total));
            beWord(e, 5 << 20 | 2 << 15 | 2 << 7 | 0x33);
            beWord(e, 1 << 15 | 0x67);
        },
        .loongarch64 => {
            const saves = [_]u32{ 1, 23, 24, 25, 26, 27 };
            for (saves, 0..) |reg, idx| {
                laLi(e, 12, @intCast(slots * 8 + idx * 8));
                beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 12);
                beWord(e, 0x28c00000 | 12 << 5 | reg);
            }
            laLi(e, 12, @intCast(total));
            beWord(e, 0x00108000 | 12 << 10 | 3 << 5 | 3);
            beWord(e, 0x4c000000 | 1 << 5);
        },
        .arm32 => {
            a32LiReg(e, 2, @intCast(total));
            beWord(e, 0xe08dd002);
            if (!arm_hard_float) beWord(e, 0xec510b10);
            beWord(e, 0xe8bd81f0);
        },
    }
}
fn beLoadTop(comptime be: StackBe, e: *Emit, from_top: u32, to_b: bool) void {
    switch (be) {
        .riscv64, .riscv32 => {
            beWord(e, 3 << 20 | 19 << 15 | 1 << 12 | 5 << 7 | 0x13);
            beWord(e, 20 << 20 | 5 << 15 | 5 << 7 | 0x33);
            const fd: u32 = if (to_b) 11 else 10;
            if (from_top <= 256) {
                beWord(e, (@as(u32, @bitCast(-@as(i32, @intCast(8 * from_top)))) & 0xfff) << 20 | 5 << 15 | 3 << 12 | fd << 7 | 0x07);
            } else {
                rvLi(e, 6, -8 * @as(i64, from_top));
                beWord(e, 6 << 20 | 5 << 15 | 5 << 7 | 0x33);
                beWord(e, 5 << 15 | 3 << 12 | fd << 7 | 0x07);
            }
        },
        .loongarch64 => {
            beWord(e, 0x00410000 | 3 << 10 | 25 << 5 | 12);
            beWord(e, 0x00108000 | 26 << 10 | 12 << 5 | 12);
            const fd: u32 = if (to_b) 1 else 0;
            if (from_top <= 256) {
                beWord(e, 0x2b800000 | (@as(u32, @bitCast(-@as(i32, @intCast(8 * from_top)))) & 0xfff) << 10 | 12 << 5 | fd);
            } else {
                laLi(e, 13, -8 * @as(i64, from_top));
                beWord(e, 0x00108000 | 13 << 10 | 12 << 5 | 12);
                beWord(e, 0x2b800000 | 12 << 5 | fd);
            }
        },
        .arm32 => {
            a32LiReg(e, 0, from_top);
            beWord(e, 0xe0460000);
            beWord(e, 0xe0870180);
            beWord(e, if (to_b) 0xed901b00 else 0xed900b00);
        },
    }
}
fn beStoreSlot(comptime be: StackBe, e: *Emit, minus: u32) void {
    switch (be) {
        .riscv64, .riscv32 => {
            beWord(e, 3 << 20 | 19 << 15 | 1 << 12 | 5 << 7 | 0x13);
            beWord(e, 20 << 20 | 5 << 15 | 5 << 7 | 0x33);
            const off: i32 = -@as(i32, @intCast(8 * minus));
            const u: u32 = @bitCast(off);
            beWord(e, (u & 0xfe0) << 20 | 10 << 20 | 5 << 15 | 3 << 12 | (u & 0x1f) << 7 | 0x27);
        },
        .loongarch64 => {
            beWord(e, 0x00410000 | 3 << 10 | 25 << 5 | 12);
            beWord(e, 0x00108000 | 26 << 10 | 12 << 5 | 12);
            beWord(e, 0x2bc00000 | (@as(u32, @bitCast(-@as(i32, @intCast(8 * minus)))) & 0xfff) << 10 | 12 << 5);
        },
        .arm32 => {
            a32LiReg(e, 0, minus);
            beWord(e, 0xe0460000);
            beWord(e, 0xe0870180);
            beWord(e, 0xed800b00);
        },
    }
}
fn bePushCheck(comptime be: StackBe, e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    switch (be) {
        .riscv64, .riscv32 => {
            rvLi(e, 5, layout.stackcap);
            rvBranch(e, 4, 19, 5, 12);
            rvJmpFix(e, @intCast(prog.len + 1));
        },
        .loongarch64 => {
            laLi(e, 12, layout.stackcap);
            beWord(e, 0x60000000 | 2 << 10 | 25 << 5 | 12);
            laJmpFix(e, @intCast(prog.len + 1));
        },
        .arm32 => {
            a32LiReg(e, 0, @intCast(layout.stackcap));
            beWord(e, 0xe1560000);
            beWord(e, 0xba000002);
            a32JmpFix(e, @intCast(prog.len + 1));
        },
    }
}
fn beStorePushA(comptime be: StackBe, e: *Emit) void {
    switch (be) {
        .riscv64, .riscv32 => {
            beWord(e, 3 << 20 | 19 << 15 | 1 << 12 | 5 << 7 | 0x13);
            beWord(e, 20 << 20 | 5 << 15 | 5 << 7 | 0x33);
            beWord(e, 10 << 20 | 5 << 15 | 3 << 12 | 0x27);
            rvAddi(e, 19, 19, 1);
        },
        .loongarch64 => {
            beWord(e, 0x00410000 | 3 << 10 | 25 << 5 | 12);
            beWord(e, 0x00108000 | 26 << 10 | 12 << 5 | 12);
            beWord(e, 0x2bc00000 | 12 << 5);
            beWord(e, 0x02c00000 | 1 << 10 | 25 << 5 | 25);
        },
        .arm32 => {
            beWord(e, 0xe0870186);
            beWord(e, 0xed800b00);
            beWord(e, 0xe2866001);
        },
    }
}
fn bePushA(comptime be: StackBe, e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    bePushCheck(be, e, prog, layout);
    beStorePushA(be, e);
}
fn beUnderflow(comptime be: StackBe, e: *Emit, prog: *const abi.BcProgram, need: i32) void {
    switch (be) {
        .riscv64, .riscv32 => {
            rvLi(e, 5, need);
            rvBranch(e, 5, 19, 5, 12);
            rvJmpFix(e, @intCast(prog.len + 1));
        },
        .loongarch64 => {
            laLi(e, 12, need);
            beWord(e, 0x64000000 | 2 << 10 | 25 << 5 | 12);
            laJmpFix(e, @intCast(prog.len + 1));
        },
        .arm32 => {
            a32LiReg(e, 0, @intCast(need));
            beWord(e, 0xe1560000);
            beWord(e, 0xaa000002);
            a32JmpFix(e, @intCast(prog.len + 1));
        },
    }
}
fn beLoadBaseA(comptime be: StackBe, e: *Emit, which: u32, idx: c_int) void {
    switch (be) {
        .riscv64, .riscv32 => {
            const base: u32 = if (which == 0) 9 else 18;
            rvLi(e, 5, 8 * @as(i64, idx));
            beWord(e, base << 20 | 5 << 15 | 5 << 7 | 0x33);
            beWord(e, 5 << 15 | 3 << 12 | 10 << 7 | 0x07);
        },
        .loongarch64 => {
            const base: u32 = if (which == 0) 23 else 24;
            laLi(e, 12, 8 * @as(i64, idx));
            beWord(e, 0x00108000 | base << 10 | 12 << 5 | 12);
            beWord(e, 0x2b800000 | 12 << 5);
        },
        .arm32 => {
            a32LiReg(e, 0, @intCast(8 * idx));
            beWord(e, if (which == 0) 0xe0840000 else 0xe0850000);
            beWord(e, 0xed900b00);
        },
    }
}
fn beStoreBaseA(comptime be: StackBe, e: *Emit, which: u32, idx: c_int) void {
    switch (be) {
        .riscv64, .riscv32 => {
            const base: u32 = if (which == 0) 18 else 21;
            rvLi(e, 5, 8 * @as(i64, idx));
            beWord(e, base << 20 | 5 << 15 | 5 << 7 | 0x33);
            beWord(e, 10 << 20 | 5 << 15 | 3 << 12 | 0x27);
        },
        .loongarch64 => {
            const base: u32 = if (which == 0) 24 else 27;
            laLi(e, 12, 8 * @as(i64, idx));
            beWord(e, 0x00108000 | base << 10 | 12 << 5 | 12);
            beWord(e, 0x2bc00000 | 12 << 5);
        },
        .arm32 => {
            a32LiReg(e, 0, @intCast(8 * idx));
            beWord(e, if (which == 0) 0xe0850000 else 0xe0880000);
            beWord(e, 0xed800b00);
        },
    }
}
fn beZeroCall(comptime be: StackBe, e: *Emit, k: c_int) void {
    switch (be) {
        .riscv64, .riscv32 => {
            rvLi(e, 5, 8 * @as(i64, k));
            beWord(e, 21 << 20 | 5 << 15 | 5 << 7 | 0x33);
            if (be == .riscv32) {
                beWord(e, 0 << 20 | 5 << 15 | 2 << 12 | 0x23);
                beWord(e, 0 << 20 | 5 << 15 | 2 << 12 | 4 << 7 | 0x23);
            } else {
                beWord(e, 0 << 20 | 5 << 15 | 3 << 12 | 0x23);
            }
        },
        .loongarch64 => {
            laLi(e, 12, 8 * @as(i64, k));
            beWord(e, 0x00108000 | 27 << 10 | 12 << 5 | 12);
            beWord(e, 0x29c00000 | 12 << 5);
        },
        .arm32 => {
            a32LiReg(e, 1, @intCast(8 * k));
            beWord(e, 0xe0881001);
            beWord(e, 0xe3a00000);
            beWord(e, 0xe5810000);
            beWord(e, 0xe5810004);
        },
    }
}
fn beArith(comptime be: StackBe, e: *Emit, op: c_int) void {
    switch (be) {
        .riscv64, .riscv32 => {
            const funct7: u32 = switch (op) {
                OP_ADD => 1,
                OP_SUB => 5,
                OP_MUL => 9,
                else => 13,
            };
            beWord(e, funct7 << 25 | 11 << 20 | 10 << 15 | 7 << 12 | 10 << 7 | 0x53);
        },
        .loongarch64 => {
            const base: u32 = switch (op) {
                OP_ADD => 0x01010000,
                OP_SUB => 0x01030000,
                OP_MUL => 0x01050000,
                else => 0x01070000,
            };
            beWord(e, base | 1 << 10);
        },
        .arm32 => {
            beWord(e, switch (op) {
                OP_ADD => @as(u32, 0xee300b01),
                OP_SUB => @as(u32, 0xee300b41),
                OP_MUL => @as(u32, 0xee200b01),
                else => @as(u32, 0xee800b01),
            });
        },
    }
}
fn beUnary(comptime be: StackBe, e: *Emit, kind: u32) void {
    if (kind >= 4 and be != .riscv64) {
        beCall(be, e, @intFromPtr(if (kind == 4) &mathFloor else if (kind == 5) &mathCeil else &mathTrunc), 1);
        return;
    }
    switch (be) {
        .riscv64, .riscv32 => {
            if (kind >= 4) {
                const rm: u32 = if (kind == 4) 2 else if (kind == 5) 3 else 1;
                beWord(e, 17 << 25 | 10 << 20 | 10 << 15 | 12 << 7 | 0x53);
                beWord(e, 17 << 25 | 10 << 20 | 10 << 15 | 2 << 12 | 11 << 7 | 0x53);
                rvLiteralT0(e, 0x43e0000000000000);
                beWord(e, 0xf2000000 | 5 << 15 | 13 << 7 | 0x53);
                beWord(e, 81 << 25 | 13 << 20 | 11 << 15 | 1 << 12 | 10 << 7 | 0x53);
                rvBranch(e, 0, 10, 0, 16);
                beWord(e, 97 << 25 | 2 << 20 | 10 << 15 | rm << 12 | 10 << 7 | 0x53);
                beWord(e, 105 << 25 | 2 << 20 | 10 << 15 | 7 << 12 | 10 << 7 | 0x53);
                beWord(e, 17 << 25 | 12 << 20 | 10 << 15 | 10 << 7 | 0x53);
                return;
            }
            if (kind == 0) {
                beWord(e, 17 << 25 | 10 << 20 | 10 << 15 | 1 << 12 | 10 << 7 | 0x53);
            } else if (kind == 1) {
                beWord(e, 45 << 25 | 10 << 15 | 7 << 12 | 10 << 7 | 0x53);
            } else if (kind == 2) {
                beWord(e, 17 << 25 | 10 << 20 | 10 << 15 | 2 << 12 | 10 << 7 | 0x53);
            } else {
                beWord(e, 32 << 25 | 1 << 20 | 10 << 15 | 7 << 12 | 10 << 7 | 0x53);
                beWord(e, 33 << 25 | 10 << 15 | 7 << 12 | 10 << 7 | 0x53);
            }
        },
        .loongarch64 => {
            if (kind == 0) {
                beWord(e, 0x01141800);
            } else if (kind == 1) {
                beWord(e, 0x01144800);
            } else if (kind == 2) {
                beWord(e, 0x01140800);
            } else {
                beWord(e, 0x01191800);
                beWord(e, 0x01192400);
            }
        },
        .arm32 => {
            if (kind == 0) {
                beWord(e, 0xeeb10b40);
            } else if (kind == 1) {
                beWord(e, 0xeeb10bc0);
            } else if (kind == 2) {
                beWord(e, 0xeeb00bc0);
            } else {
                beWord(e, 0xeeb70bc0);
                beWord(e, 0xeeb70ac0);
            }
        },
    }
}
fn beCompare(comptime be: StackBe, e: *Emit, op: c_int) void {
    if (be == .riscv64) {
        const funct3: u32 = switch (op) {
            OP_LT, OP_GT => 1,
            OP_LE, OP_GE => 0,
            else => 2,
        };
        const swap = op == OP_GT or op == OP_GE;
        const rs1: u32 = if (swap) 11 else 10;
        const rs2: u32 = if (swap) 10 else 11;
        beWord(e, 81 << 25 | rs2 << 20 | rs1 << 15 | funct3 << 12 | 10 << 7 | 0x53);
        if (op == OP_NE) beWord(e, 1 << 20 | 10 << 15 | 4 << 12 | 10 << 7 | 0x13);
        beWord(e, 105 << 25 | 2 << 20 | 10 << 15 | 7 << 12 | 10 << 7 | 0x53);
        return;
    }
    beCall(be, e, cmpHelper(op), 2);
}
fn beJz(comptime be: StackBe, e: *Emit, target: c_int) void {
    switch (be) {
        .riscv64 => {
            beWord(e, 113 << 25 | 10 << 15 | 5 << 7 | 0x53);
            if (emitPos(e) % 8 != 0) beWord(e, 0x00000013);
            beWord(e, 0x00000317);
            beWord(e, 16 << 20 | 6 << 15 | 3 << 12 | 6 << 7 | 0x03);
            rvJal(e, 0, 16);
            beWord(e, 0x00000013);
            emitU64le(e, 0x7fffffffffffffff);
            beWord(e, 6 << 20 | 5 << 15 | 7 << 12 | 5 << 7 | 0x33);
            rvBranch(e, 1, 5, 0, 12);
            rvJmpFix(e, target);
        },
        .riscv32 => {
            beWord(e, 105 << 25 | 0 << 20 | 0 << 15 | 7 << 12 | 6 << 7 | 0x53);
            beWord(e, 81 << 25 | 6 << 20 | 10 << 15 | 2 << 12 | 5 << 7 | 0x53);
            rvBranch(e, 1, 5, 0, 12);
            rvJmpFix(e, target);
        },
        .loongarch64 => {
            beWord(e, 0x0114b800 | 12);
            laLiD(e, 13, 0x7fffffffffffffff);
            beWord(e, 0x00148000 | 13 << 10 | 12 << 5 | 12);
            beWord(e, 0x5c000000 | 2 << 10 | 12 << 5);
            laJmpFix(e, target);
        },
        .arm32 => {
            beWord(e, 0xec510b10);
            beWord(e, 0xe3c11102);
            beWord(e, 0xe1800001);
            beWord(e, 0xe3500000);
            beWord(e, 0x1a000002);
            a32JmpFix(e, target);
        },
    }
}
fn beAddDepth(comptime be: StackBe, e: *Emit, delta: i32) void {
    switch (be) {
        .riscv64, .riscv32 => rvAddi(e, 19, 19, delta),
        .loongarch64 => beWord(e, 0x02c00000 | (@as(u32, @bitCast(delta)) & 0xfff) << 10 | 25 << 5 | 25),
        .arm32 => {
            if (delta >= 0) {
                a32LiReg(e, 0, @intCast(delta));
                beWord(e, 0xe0866000);
            } else {
                a32LiReg(e, 0, @intCast(-delta));
                beWord(e, 0xe0466000);
            }
        },
    }
}
fn beCallSelf(comptime be: StackBe, e: *Emit) void {
    switch (be) {
        .riscv64, .riscv32 => {
            rvAddi(e, 10, 21, 0);
            const rel: i64 = -@as(i64, @intCast(emitPos(e)));
            const hi: i64 = @divFloor(rel + 0x800, 4096);
            const lo: i64 = rel - hi * 4096;
            beWord(e, (@as(u32, @bitCast(@as(i32, @intCast(hi)))) & 0xfffff) << 12 | 5 << 7 | 0x17);
            beWord(e, (@as(u32, @bitCast(@as(i32, @intCast(lo)))) & 0xfff) << 20 | 5 << 15 | 1 << 7 | 0x67);
        },
        .loongarch64 => {
            beWord(e, 0x00150000 | 27 << 10 | 4);
            const rel: i64 = @divTrunc(-@as(i64, @intCast(emitPos(e))), 4);
            const u: u32 = @as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x03ffffff;
            beWord(e, 0x54000000 | (u & 0xffff) << 10 | u >> 16);
        },
        .arm32 => {
            beWord(e, 0xe1a00008);
            beWord(e, 0xe28fe008);
            beWord(e, 0xe59fc000);
            const add_pos = emitPos(e);
            beWord(e, 0xe08ff00c);
            const rel: i64 = -@as(i64, @intCast(add_pos + 8));
            beWord(e, @bitCast(@as(i32, @intCast(rel))));
        },
    }
}
fn beEpiLoad(comptime be: StackBe, e: *Emit) void {
    switch (be) {
        .riscv64, .riscv32 => {
            rvBranch(e, 1, 19, 0, 12);
            if (be == .riscv32) {
                beWord(e, 105 << 25 | 0 << 20 | 0 << 15 | 7 << 12 | 10 << 7 | 0x53);
            } else {
                beWord(e, 0xf2000000 | 10 << 7 | 0x53);
            }
            rvJal(e, 0, 16);
            beLoadTop(be, e, 1, false);
        },
        .loongarch64 => {
            beWord(e, 0x5c000000 | 3 << 10 | 25 << 5);
            beWord(e, 0x0114a800);
            beWord(e, 0x50000000 | 4 << 10);
            beLoadTop(be, e, 1, false);
        },
        .arm32 => {
            beWord(e, 0xe3560000);
            beWord(e, 0x1a000003);
            beWord(e, 0xe3a00000);
            beWord(e, 0xe3a01000);
            beWord(e, 0xec410b10);
            beWord(e, 0xea000003);
            beLoadTop(be, e, 1, false);
        },
    }
}
fn emitStackBe(comptime be: StackBe, p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap) c_int {
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    bePrologue(be, &e, p, layout, limit);
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        if (e.err != abi.OK) break;
        const in = instrs[i];
        offsets[i] = @intCast(emitPos(&e));
        if (!depths.reachable(i)) continue;
        const need = stackNeed(in.op, in.arg);
        if (depths.lo[i] < need) beUnderflow(be, &e, p, need);
        switch (in.op) {
            OP_CONST => {
                beConstA(be, &e, @bitCast(in.imm));
                bePushA(be, &e, p, layout);
            },
            OP_LOAD_ARG => {
                beLoadBaseA(be, &e, 0, in.arg);
                bePushA(be, &e, p, layout);
            },
            OP_LOAD_LOCAL => {
                beLoadBaseA(be, &e, 1, in.arg);
                bePushA(be, &e, p, layout);
            },
            OP_STORE_LOCAL => {
                beLoadTop(be, &e, 1, false);
                beAddDepth(be, &e, -1);
                beStoreBaseA(be, &e, 0, in.arg);
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                beLoadTop(be, &e, 2, false);
                beLoadTop(be, &e, 1, true);
                beArith(be, &e, in.op);
                beStoreSlot(be, &e, 2);
                beAddDepth(be, &e, -1);
            },
            OP_MOD => {
                beLoadTop(be, &e, 2, false);
                beLoadTop(be, &e, 1, true);
                beCall(be, &e, @intFromPtr(&fmod), 2);
                beStoreSlot(be, &e, 2);
                beAddDepth(be, &e, -1);
            },
            OP_NEG => {
                beLoadTop(be, &e, 1, false);
                beUnary(be, &e, 0);
                beStoreSlot(be, &e, 1);
            },
            OP_SQRT => {
                beLoadTop(be, &e, 1, false);
                beUnary(be, &e, 1);
                beStoreSlot(be, &e, 1);
            },
            OP_MATH1 => {
                beLoadTop(be, &e, 1, false);
                if (in.arg == 20) {
                    beUnary(be, &e, 3);
                } else if (in.arg == 22) {
                    beUnary(be, &e, 2);
                } else if (in.arg >= 23 and in.arg <= 25 and be == .riscv64) {
                    beUnary(be, &e, @intCast(in.arg - 19));
                } else {
                    beCall(be, &e, @intFromPtr(math1Fn(in.arg).?), 1);
                }
                beStoreSlot(be, &e, 1);
            },
            OP_MATH2 => {
                beLoadTop(be, &e, 2, false);
                beLoadTop(be, &e, 1, true);
                beCall(be, &e, @intFromPtr(math2Fn(in.arg).?), 2);
                beStoreSlot(be, &e, 2);
                beAddDepth(be, &e, -1);
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                beLoadTop(be, &e, 2, false);
                beLoadTop(be, &e, 1, true);
                beCompare(be, &e, in.op);
                beStoreSlot(be, &e, 2);
                beAddDepth(be, &e, -1);
            },
            OP_RANDOM => {
                bePushCheck(be, &e, p, layout);
                beCall(be, &e, @intFromPtr(&if_math_random), 0);
                beStorePushA(be, &e);
            },
            OP_JMP => beJmp(be, &e, in.arg),
            OP_JZ => {
                beLoadTop(be, &e, 1, false);
                beAddDepth(be, &e, -1);
                beJz(be, &e, in.arg);
            },
            OP_CALL_SELF => {
                if (in.arg == 0) bePushCheck(be, &e, p, layout);
                var k: c_int = 0;
                while (k < in.arg) : (k += 1) {
                    beLoadTop(be, &e, @intCast(in.arg - k), false);
                    beStoreBaseA(be, &e, 1, k);
                }
                k = in.arg;
                while (k < layout.nargs) : (k += 1) beZeroCall(be, &e, k);
                if (in.arg > 0) beAddDepth(be, &e, -in.arg);
                beCallSelf(be, &e);
                if (comptime be == .arm32) {
                    if (!arm_hard_float) beWord(&e, 0xec410b10);
                }
                bePushA(be, &e, p, layout);
            },
            OP_RET => {
                beEpiLoad(be, &e);
                beJmp(be, &e, @intCast(p.len));
            },
            OP_POP => beAddDepth(be, &e, -1),
            OP_DUP => {
                beLoadTop(be, &e, 1, false);
                bePushA(be, &e, p, layout);
            },
            else => e.err = abi.ERR_INVALID,
        }
    }
    const epi_off = emitPos(&e);
    beEpiLoad(be, &e);
    beTeardown(be, &e, layout, true);
    const ovf_off = emitPos(&e);
    beCall(be, &e, @intFromPtr(&overflowHelper), 0);
    beTeardown(be, &e, layout, true);
    const fail_off = emitPos(&e);
    beConstA(be, &e, 0x7ff8000000000001);
    beTeardown(be, &e, layout, false);
    return emitFinishEx(&e, p, offsets, epi_off, ovf_off, fail_off);
}
fn emitStackBeAll(comptime be: StackBe, p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap) c_int {
    const start_len = out.len;
    const rc = emitStackBe(be, p, layout, out, limit, depths);
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
export fn if_jit_emit_riscv64(prog: ?*const abi.BcProgram, out_code: ?*abi.Buf) c_int {
    const out = out_code orelse return abi.ERR_INVALID;
    var layout: Layout = .{};
    var depths: DepthMap = undefined;
    const rc = validateDepths(prog, &layout, &depths);
    if (rc != abi.OK) return rc;
    defer depths.free();
    if (emitWorkExceeded(&depths)) return abi.ERR_UNSUPPORTED;
    return emitStackBeAll(.riscv64, prog.?, &layout, out, DEFAULT_DEPTH_LIMIT, &depths);
}
export fn if_jit_emit_loongarch64(prog: ?*const abi.BcProgram, out_code: ?*abi.Buf) c_int {
    const out = out_code orelse return abi.ERR_INVALID;
    var layout: Layout = .{};
    var depths: DepthMap = undefined;
    const rc = validateDepths(prog, &layout, &depths);
    if (rc != abi.OK) return rc;
    defer depths.free();
    if (emitWorkExceeded(&depths)) return abi.ERR_UNSUPPORTED;
    return emitStackBeAll(.loongarch64, prog.?, &layout, out, DEFAULT_DEPTH_LIMIT, &depths);
}
fn x32SlotDisp(layout: *const Layout, slot: c_int) u32 {
    const disp: i32 = -(16 + 8 * (layout.slots - slot));
    return @bitCast(disp);
}
fn x32PushCheck(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    if (layout.stackcap <= 127) {
        seq(e, &[_]u8{ 0x83, 0xfb });
        emitU8(e, @intCast(layout.stackcap));
    } else {
        seq(e, &[_]u8{ 0x81, 0xfb });
        emitU32le(e, @intCast(layout.stackcap));
    }
    seq(e, &[_]u8{ 0x0f, 0x83 });
    emitFixup(e, @intCast(prog.len + 1), 0);
    emitU32le(e, 0);
}
fn x32StorePush(e: *Emit) void {
    seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x04, 0xdf, 0x43 });
}
fn x32Push(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    x32PushCheck(e, prog, layout);
    x32StorePush(e);
}
fn x32LoadTop(e: *Emit, from_top: u32, to_b: bool) void {
    const disp: i32 = -@as(i32, @intCast(8 * from_top));
    if (disp >= -128) {
        seq(e, &[_]u8{ 0xf2, 0x0f, 0x10, if (to_b) 0x4c else 0x44, 0xdf });
        emitU8(e, @bitCast(@as(i8, @intCast(disp))));
    } else {
        seq(e, &[_]u8{ 0xf2, 0x0f, 0x10, if (to_b) 0x8c else 0x84, 0xdf });
        emitU32le(e, @bitCast(disp));
    }
}
fn x32StoreMinus(e: *Emit, minus: u32) void {
    seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x44, 0xdf });
    emitU8(e, @bitCast(@as(i8, @intCast(-@as(i32, @intCast(8 * minus))))));
}
fn x32CallHelper(e: *Emit, addr: usize, arity: u32) void {
    if (arity == 2) {
        seq(e, &[_]u8{ 0x83, 0xec, 0x1c });
        seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x04, 0x24 });
        seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x4c, 0x24, 0x08 });
    } else {
        seq(e, &[_]u8{ 0x83, 0xec, 0x0c });
        if (arity == 1) seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x04, 0x24 });
    }
    seq(e, &[_]u8{0xb8});
    emitU32le(e, @truncate(addr));
    seq(e, &[_]u8{ 0xff, 0xd0 });
    seq(e, &[_]u8{ 0x83, 0xc4, if (arity == 2) 0x1c else 0x0c });
    seq(e, &[_]u8{ 0xdd, 0x1c, 0x24 });
    seq(e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x04, 0x24 });
}
fn x32Teardown(e: *Emit, layout: *const Layout, framesize: u32) void {
    if (layout.has_self_call) {
        seq(e, &[_]u8{ 0x83, 0xec, 0x0c });
        seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x04, 0x24 });
        seq(e, &[_]u8{0xb8});
        emitU32le(e, @truncate(@intFromPtr(&depthLeaveHelper)));
        seq(e, &[_]u8{ 0xff, 0xd0 });
        seq(e, &[_]u8{ 0x83, 0xc4, 0x0c });
    } else {
        seq(e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x04, 0x24 });
        seq(e, &[_]u8{ 0xdd, 0x04, 0x24 });
    }
    seq(e, &[_]u8{ 0x81, 0xc4 });
    emitU32le(e, framesize);
    seq(e, &[_]u8{ 0x5f, 0x5e, 0x5b, 0x5d, 0xc3 });
}
fn x32EmitAll(p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap) c_int {
    const start_len = out.len;
    const rc = x32EmitAllInner(p, layout, out, limit, depths);
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
fn x32EmitAllInner(p: *const abi.BcProgram, layout: *const Layout, out: *abi.Buf, limit: u32, depths: *const DepthMap) c_int {
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    const framesize: u32 = @as(u32, @intCast((layout.slots * 8 + 15) & ~@as(c_int, 15))) + 32;
    if (layout.has_self_call) {
        seq(&e, &[_]u8{ 0x8b, 0x44, 0x24, 0x04 });
        seq(&e, &[_]u8{ 0x83, 0xec, 0x04 });
        seq(&e, &[_]u8{0x68});
        emitU32le(&e, limit);
        seq(&e, &[_]u8{0x50});
        seq(&e, &[_]u8{0xb8});
        emitU32le(&e, @truncate(@intFromPtr(&depthEnterHelper)));
        seq(&e, &[_]u8{ 0xff, 0xd0 });
        seq(&e, &[_]u8{ 0x83, 0xc4, 0x0c });
        seq(&e, &[_]u8{ 0x85, 0xc0, 0x75, 0x0e });
        seq(&e, &[_]u8{ 0x68, 0x00, 0x00, 0xf8, 0x7f });
        seq(&e, &[_]u8{ 0x6a, 0x01 });
        seq(&e, &[_]u8{ 0xdd, 0x04, 0x24 });
        seq(&e, &[_]u8{ 0x83, 0xc4, 0x08, 0xc3 });
        seq(&e, &[_]u8{ 0x89, 0x44, 0x24, 0x04 });
    }
    seq(&e, &[_]u8{ 0x55, 0x89, 0xe5, 0x53, 0x56, 0x57 });
    if (framesize > 4080) {
        seq(&e, &[_]u8{ 0x8d, 0x84, 0x24 });
        emitU32le(&e, @bitCast(-@as(i32, @intCast(framesize))));
        seq(&e, &[_]u8{ 0x89, 0xe1 });
        seq(&e, &[_]u8{ 0x81, 0xe9, 0xf0, 0x0f, 0x00, 0x00 });
        seq(&e, &[_]u8{ 0x39, 0xc1, 0x76, 0x0c });
        seq(&e, &[_]u8{ 0x84, 0x01 });
        seq(&e, &[_]u8{ 0x81, 0xe9, 0x00, 0x10, 0x00, 0x00 });
        seq(&e, &[_]u8{ 0xeb, 0xef });
        seq(&e, &[_]u8{ 0x84, 0x00, 0x89, 0xc4 });
    } else {
        seq(&e, &[_]u8{ 0x81, 0xec });
        emitU32le(&e, framesize);
    }
    seq(&e, &[_]u8{ 0x8b, 0x75, 0x08 });
    seq(&e, &[_]u8{ 0x31, 0xdb });
    seq(&e, &[_]u8{ 0x8d, 0xbd });
    emitU32le(&e, x32SlotDisp(layout, layout.nlocals));
    if (layout.nlocals > 0) {
        seq(&e, &[_]u8{ 0x31, 0xc0 });
        var k: c_int = 0;
        while (k < layout.nlocals) : (k += 1) {
            seq(&e, &[_]u8{ 0x89, 0x85 });
            emitU32le(&e, x32SlotDisp(layout, k));
            seq(&e, &[_]u8{ 0x89, 0x85 });
            emitU32le(&e, x32SlotDisp(layout, k) +% 4);
        }
    }
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        if (e.err != abi.OK) break;
        const in = instrs[i];
        offsets[i] = @intCast(emitPos(&e));
        if (!depths.reachable(i)) continue;
        const need = stackNeed(in.op, in.arg);
        if (depths.lo[i] < need) {
            if (need <= 127) {
                seq(&e, &[_]u8{ 0x83, 0xfb });
                emitU8(&e, @intCast(need));
            } else {
                seq(&e, &[_]u8{ 0x81, 0xfb });
                emitU32le(&e, @intCast(need));
            }
            seq(&e, &[_]u8{ 0x0f, 0x82 });
            emitFixup(&e, @intCast(p.len + 1), 0);
            emitU32le(&e, 0);
        }
        switch (in.op) {
            OP_CONST => {
                x32PushCheck(&e, p, layout);
                const bits: u64 = @bitCast(in.imm);
                seq(&e, &[_]u8{0xb8});
                emitU32le(&e, @truncate(bits));
                seq(&e, &[_]u8{ 0x89, 0x04, 0xdf });
                seq(&e, &[_]u8{0xb8});
                emitU32le(&e, @truncate(bits >> 32));
                seq(&e, &[_]u8{ 0x89, 0x44, 0xdf, 0x04 });
                seq(&e, &[_]u8{0x43});
            },
            OP_LOAD_ARG => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x86 });
                emitU32le(&e, @intCast(8 * in.arg));
                x32Push(&e, p, layout);
            },
            OP_LOAD_LOCAL => {
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x85 });
                emitU32le(&e, x32SlotDisp(layout, in.arg));
                x32Push(&e, p, layout);
            },
            OP_STORE_LOCAL => {
                x32LoadTop(&e, 1, false);
                seq(&e, &[_]u8{0x4b});
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x85 });
                emitU32le(&e, x32SlotDisp(layout, in.arg));
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                x32LoadTop(&e, 2, false);
                x32LoadTop(&e, 1, true);
                seq(&e, &[_]u8{ 0xf2, 0x0f, x_arith_opc[@intCast(in.op)], 0xc1 });
                x32StoreMinus(&e, 2);
                seq(&e, &[_]u8{0x4b});
            },
            OP_MOD => {
                x32LoadTop(&e, 2, false);
                x32LoadTop(&e, 1, true);
                x32CallHelper(&e, @intFromPtr(&fmod), 2);
                x32StoreMinus(&e, 2);
                seq(&e, &[_]u8{0x4b});
            },
            OP_NEG, OP_MATH1 => {
                if (in.op == OP_NEG or in.arg == 22) {
                    seq(&e, &[_]u8{ 0x8b, 0x44, 0xdf, 0xf8 });
                    seq(&e, &[_]u8{ 0x8b, 0x54, 0xdf, 0xfc });
                    if (in.op == OP_NEG) {
                        seq(&e, &[_]u8{ 0x81, 0xf2, 0x00, 0x00, 0x00, 0x80 });
                    } else {
                        seq(&e, &[_]u8{ 0x81, 0xe2, 0xff, 0xff, 0xff, 0x7f });
                    }
                    seq(&e, &[_]u8{ 0x89, 0x44, 0xdf, 0xf8 });
                    seq(&e, &[_]u8{ 0x89, 0x54, 0xdf, 0xfc });
                    continue;
                }
                x32LoadTop(&e, 1, false);
                if (in.arg == 20) {
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x5a, 0xc0 });
                    seq(&e, &[_]u8{ 0xf3, 0x0f, 0x5a, 0xc0 });
                } else if (x86_has_sse41 and in.arg >= 23 and in.arg <= 25) {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x3a, 0x0b, 0xc0, if (in.arg == 23) @as(u8, 1) else if (in.arg == 24) @as(u8, 2) else @as(u8, 3) });
                } else {
                    x32CallHelper(&e, @intFromPtr(math1Fn(in.arg).?), 1);
                }
                x32StoreMinus(&e, 1);
            },
            OP_SQRT => {
                x32LoadTop(&e, 1, false);
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x51, 0xc0 });
                x32StoreMinus(&e, 1);
            },
            OP_MATH2 => {
                x32LoadTop(&e, 2, false);
                x32LoadTop(&e, 1, true);
                x32CallHelper(&e, @intFromPtr(math2Fn(in.arg).?), 2);
                x32StoreMinus(&e, 2);
                seq(&e, &[_]u8{0x4b});
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                x32LoadTop(&e, 2, false);
                x32LoadTop(&e, 1, true);
                seq(&e, &[_]u8{ 0x31, 0xc0 });
                if (in.op == OP_LT or in.op == OP_LE) {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc8 });
                } else {
                    seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc1 });
                }
                if (in.op == OP_LT or in.op == OP_GT) {
                    seq(&e, &[_]u8{ 0x0f, 0x97, 0xc0 });
                } else if (in.op == OP_LE or in.op == OP_GE) {
                    seq(&e, &[_]u8{ 0x0f, 0x93, 0xc0 });
                } else if (in.op == OP_EQ) {
                    seq(&e, &[_]u8{ 0x0f, 0x94, 0xc0 });
                    seq(&e, &[_]u8{ 0x0f, 0x9b, 0xc1 });
                    seq(&e, &[_]u8{ 0x20, 0xc8 });
                } else {
                    seq(&e, &[_]u8{ 0x0f, 0x95, 0xc0 });
                    seq(&e, &[_]u8{ 0x0f, 0x9a, 0xc1 });
                    seq(&e, &[_]u8{ 0x08, 0xc8 });
                }
                seq(&e, &[_]u8{ 0x0f, 0xb6, 0xc0 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x2a, 0xc0 });
                x32StoreMinus(&e, 2);
                seq(&e, &[_]u8{0x4b});
            },
            OP_RANDOM => {
                x32PushCheck(&e, p, layout);
                x32CallHelper(&e, @intFromPtr(&if_math_random), 0);
                x32StorePush(&e);
            },
            OP_JMP => {
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, in.arg, 0);
                emitU32le(&e, 0);
            },
            OP_JZ => {
                x32LoadTop(&e, 1, false);
                seq(&e, &[_]u8{0x4b});
                seq(&e, &[_]u8{ 0x0f, 0x57, 0xc9 });
                seq(&e, &[_]u8{ 0x66, 0x0f, 0x2e, 0xc1 });
                seq(&e, &[_]u8{ 0x7a, 0x06 });
                seq(&e, &[_]u8{ 0x0f, 0x84 });
                emitFixup(&e, in.arg, 0);
                emitU32le(&e, 0);
            },
            OP_CALL_SELF => {
                const callbase = layout.nlocals + layout.stackcap;
                if (in.arg == 0) x32PushCheck(&e, p, layout);
                seq(&e, &[_]u8{ 0x89, 0xd9 });
                if (in.arg > 127) {
                    seq(&e, &[_]u8{ 0x81, 0xe9 });
                    emitU32le(&e, @intCast(in.arg));
                } else if (in.arg > 0) {
                    seq(&e, &[_]u8{ 0x83, 0xe9 });
                    emitU8(&e, @intCast(in.arg));
                }
                seq(&e, &[_]u8{ 0x8d, 0x04, 0xcf });
                var k: c_int = 0;
                while (k < in.arg) : (k += 1) {
                    if (8 * k <= 127) {
                        seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x40 });
                        emitU8(&e, @intCast(8 * k));
                    } else {
                        seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x80 });
                        emitU32le(&e, @intCast(8 * k));
                    }
                    seq(&e, &[_]u8{ 0xf2, 0x0f, 0x11, 0x85 });
                    emitU32le(&e, x32SlotDisp(layout, callbase + k));
                }
                if (in.arg < layout.nargs) {
                    k = in.arg;
                    while (k < layout.nargs) : (k += 1) {
                        seq(&e, &[_]u8{ 0xc7, 0x85 });
                        emitU32le(&e, x32SlotDisp(layout, callbase + k));
                        emitU32le(&e, 0);
                        seq(&e, &[_]u8{ 0xc7, 0x85 });
                        emitU32le(&e, x32SlotDisp(layout, callbase + k) +% 4);
                        emitU32le(&e, 0);
                    }
                }
                if (in.arg > 127) {
                    seq(&e, &[_]u8{ 0x81, 0xeb });
                    emitU32le(&e, @intCast(in.arg));
                } else if (in.arg > 0) {
                    seq(&e, &[_]u8{ 0x83, 0xeb });
                    emitU8(&e, @intCast(in.arg));
                }
                seq(&e, &[_]u8{ 0x8d, 0x85 });
                emitU32le(&e, x32SlotDisp(layout, callbase));
                seq(&e, &[_]u8{ 0x83, 0xec, 0x08, 0x50 });
                seq(&e, &[_]u8{0xe8});
                emitU32le(&e, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(emitPos(&e) + 4))))));
                seq(&e, &[_]u8{ 0x83, 0xc4, 0x0c });
                seq(&e, &[_]u8{ 0xdd, 0x1c, 0x24 });
                seq(&e, &[_]u8{ 0xf2, 0x0f, 0x10, 0x04, 0x24 });
                x32Push(&e, p, layout);
            },
            OP_RET => {
                seq(&e, &[_]u8{ 0x85, 0xdb, 0x75, 0x08 });
                seq(&e, &[_]u8{ 0x0f, 0x57, 0xc0 });
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, @intCast(p.len), 0);
                emitU32le(&e, 0);
                x32LoadTop(&e, 1, false);
                seq(&e, &[_]u8{0xe9});
                emitFixup(&e, @intCast(p.len), 0);
                emitU32le(&e, 0);
            },
            OP_POP => seq(&e, &[_]u8{0x4b}),
            OP_DUP => {
                x32LoadTop(&e, 1, false);
                x32Push(&e, p, layout);
            },
            else => e.err = abi.ERR_INVALID,
        }
    }
    const epi_off = emitPos(&e);
    seq(&e, &[_]u8{ 0x85, 0xdb, 0x75, 0x05 });
    seq(&e, &[_]u8{ 0x0f, 0x57, 0xc0 });
    seq(&e, &[_]u8{ 0xeb, 0x06 });
    x32LoadTop(&e, 1, false);
    x32Teardown(&e, layout, framesize);
    const ovf_off = emitPos(&e);
    x32CallHelper(&e, @intFromPtr(&overflowHelper), 0);
    x32Teardown(&e, layout, framesize);
    return emitFinish(&e, p, offsets, epi_off, ovf_off);
}
fn hostStackBe() ?StackBe {
    if (builtin.abi == .gnusf or builtin.abi == .muslsf) return null;
    if (comptime builtin.cpu.arch == .riscv64) {
        if (std.Target.riscv.featureSetHas(builtin.cpu.features, .d)) return .riscv64;
        return null;
    }
    if (comptime builtin.cpu.arch == .riscv32) {
        if (std.Target.riscv.featureSetHas(builtin.cpu.features, .d)) return .riscv32;
        return null;
    }
    if (comptime builtin.cpu.arch == .loongarch64) {
        if (std.Target.loongarch.featureSetHas(builtin.cpu.features, .d)) return .loongarch64;
        return null;
    }
    if (comptime builtin.cpu.arch == .arm or builtin.cpu.arch == .thumb) {
        if (builtin.abi != .eabihf and builtin.abi != .gnueabihf and builtin.abi != .musleabihf and builtin.abi != .androideabi and builtin.abi != .eabi and builtin.abi != .gnueabi and builtin.abi != .musleabi) return null;
        if (std.Target.arm.featureSetHasAny(builtin.cpu.features, &[_]std.Target.arm.Feature{ .vfp3, .vfp3d16, .neon })) return .arm32;
        return null;
    }
    return null;
}

const JitFn = *const fn (?[*]const f64) callconv(.c) f64;

const JitCodeImpl = extern struct {
    mem: ?*anyopaque,
    size: usize,
    fn_ptr: ?JitFn,
    kind: c_int,
    code_len: usize,
    alloc_len: usize,
    pool: ?*CodePool,
    offset: usize,
    broken_accounted: c_int = 0,
    depth_limit: u32 = 0,
    is_opt: c_int = 0,
    frame_bytes: usize = 0,
    has_self_call: c_int = 0,
    unwind_table: ?*anyopaque = null,
};

const clear_cache_fn = @extern(?*const fn (?*anyopaque, ?*anyopaque) callconv(.c) void, .{ .name = "__clear_cache", .linkage = .weak });
var jit_icache_failures: AtomicWord = 0;
fn flushIcache(mem: ?*anyopaque, size: usize) void {
    if (mem == null or size == 0) return;
    if (comptime builtin.cpu.arch == .riscv64 or builtin.cpu.arch == .riscv32) {
        asm volatile ("fence.i" ::: .{ .memory = true });
        icacheGenBump();
        return;
    }
    if (comptime builtin.cpu.arch == .loongarch64) {
        asm volatile ("ibar 0" ::: .{ .memory = true });
        icacheGenBump();
        return;
    }
    if (comptime builtin.cpu.arch == .arm or builtin.cpu.arch == .thumb) {
        var flushed = false;
        if (clear_cache_fn) |f| {
            if (@intFromPtr(f) != 0) {
                f(mem, @ptrFromInt(@intFromPtr(mem) + size));
                flushed = true;
            }
        }
        if (!flushed and builtin.os.tag == .windows) {
            if (FlushInstructionCache(GetCurrentProcess(), mem, size) == 0) atomicIncSatWord(&jit_icache_failures);
            flushed = true;
        }
        if (!flushed and comptime builtin.os.tag == .linux) {
            if (syscall(0xf0002, @intFromPtr(mem), @intFromPtr(mem) + size, @as(c_int, 0)) != 0) atomicIncSatWord(&jit_icache_failures);
            flushed = true;
            asm volatile ("dsb ish" ::: .{ .memory = true });
            asm volatile ("isb" ::: .{ .memory = true });
        }
        if (!flushed) atomicIncSatWord(&jit_icache_failures);
        icacheGenBump();
        return;
    }
    if (builtin.os.tag == .windows) {
        if (FlushInstructionCache(GetCurrentProcess(), mem, size) == 0) atomicIncSatWord(&jit_icache_failures);
        icacheGenBump();
    } else if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) {
        sys_icache_invalidate(mem, size);
        icacheGenBump();
    } else if (builtin.cpu.arch == .aarch64) {
        const base = @intFromPtr(mem);
        const ctr = asm volatile ("mrs %[r], ctr_el0"
            : [r] "=r" (-> u64),
        );
        const dline: usize = @as(usize, 4) << @intCast((ctr >> 16) & 0xf);
        const iline: usize = @as(usize, 4) << @intCast(ctr & 0xf);
        var addr = base & ~(dline - 1);
        while (addr < base + size) : (addr += dline) {
            asm volatile ("dc cvau, %[a]"
                :
                : [a] "r" (addr),
                : .{ .memory = true });
        }
        asm volatile ("dsb ish" ::: .{ .memory = true });
        addr = base & ~(iline - 1);
        while (addr < base + size) : (addr += iline) {
            asm volatile ("ic ivau, %[a]"
                :
                : [a] "r" (addr),
                : .{ .memory = true });
        }
        asm volatile ("dsb ish" ::: .{ .memory = true });
        asm volatile ("isb" ::: .{ .memory = true });
        icacheGenBump();
    }
}

var jit_page_size_cache: usize = 0;
var jit_alloc_gran_cache: usize = 0;
fn validPageSize(v: usize) bool {
    return v >= 1024 and v <= 2 * 1024 * 1024 and (v & (v - 1)) == 0;
}
fn pageSize() usize {
    const cached = @atomicLoad(usize, &jit_page_size_cache, .acquire);
    if (cached != 0) return cached;
    var result: usize = 0;
    if (builtin.os.tag == .windows) {
        var info: SystemInfo = undefined;
        GetSystemInfo(&info);
        if (validPageSize(info.page_size)) result = info.page_size;
    } else {
        const g = getpagesize();
        if (g > 0 and validPageSize(@intCast(g))) result = @intCast(g);
        if (result == 0) {
            var v: c_long = 0;
            if (builtin.os.tag == .linux) {
                v = sysconf(30);
            } else if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) {
                v = sysconf(29);
            }
            if (v > 0 and validPageSize(@intCast(v))) result = @intCast(v);
        }
    }
    if (result == 0) return 4096;
    @atomicStore(usize, &jit_page_size_cache, result, .release);
    return result;
}
fn allocGranularity() usize {
    if (builtin.os.tag != .windows) return pageSize();
    const cached = @atomicLoad(usize, &jit_alloc_gran_cache, .acquire);
    if (cached != 0) return cached;
    var info: SystemInfo = undefined;
    GetSystemInfo(&info);
    const gran: usize = info.alloc_granularity;
    if (gran < pageSize() or gran > 1024 * 1024 or (gran & (gran - 1)) != 0) return 65536;
    @atomicStore(usize, &jit_alloc_gran_cache, gran, .release);
    return gran;
}

fn mapAnonFlag() c_int {
    if (builtin.os.tag == .linux) return 0x20;
    if (builtin.os.tag == .illumos) return 0x100;
    return 0x1000;
}

fn alignUp(v: usize, a: usize) usize {
    if (a == 0 or (a & (a - 1)) != 0) return std.math.maxInt(usize);
    if (v > std.math.maxInt(usize) - (a - 1)) return std.math.maxInt(usize);
    return ((v + a - 1) / a) * a;
}
fn satAddUsize(a: usize, b: usize) usize {
    return a +| b;
}
fn cacheFits(extra: usize) bool {
    const budget = @atomicLoad(usize, &jit_cache_budget, .acquire);
    if (budget == 0) return extra == 0;
    const used = satAddUsize(satAddUsize(@atomicLoad(usize, &jit_pool_bytes, .acquire), @atomicLoad(usize, &jit_dedicated_bytes, .acquire)), @atomicLoad(usize, &jit_broken_dedicated_bytes, .acquire));
    if (used >= budget) return extra == 0 and used == budget;
    return extra <= budget - used;
}
fn writerHeartbeat() void {
    _ = @atomicRmw(AtomicWord, &jit_writer_heartbeat, .Add, 1, .acq_rel);
}
fn waitReadersIdleMs(ms: u64, heartbeat: bool) bool {
    var spins: u32 = 0;
    var start_ms = monotonicMs();
    var last_sample: u64 = 0;
    var frozen_samples: u32 = 0;
    while (@atomicLoad(u32, &jit_exec_readers, .seq_cst) != 0) {
        spins += 1;
        if (spins % 1024 == 0) {
            if (heartbeat) writerHeartbeat();
            const now = monotonicMs();
            if (start_ms == 0 and now != 0) start_ms = now;
            if (start_ms != 0 and now != 0 and now >= start_ms and now - start_ms >= ms) return false;
            if (now == 0 and spins > 2000000) return false;
            if (now != 0 and now == last_sample) {
                frozen_samples += 1;
                if (frozen_samples > 8192) return false;
            } else {
                frozen_samples = 0;
                last_sample = now;
            }
        }
        spinPause(spins);
    }
    return true;
}

fn writeCodeChunks(dst: [*]u8, code: [*]const u8, len: usize) void {
    var done: usize = 0;
    while (done < len) {
        const chunk = if (len - done > 65536) @as(usize, 65536) else len - done;
        _ = c.memcpy(dst + done, code + done, chunk);
        done += chunk;
        writerHeartbeat();
    }
}
fn trimLocked(force: bool) usize {
    jitProcessRetiredLocked();
    var candidates: usize = 0;
    var cur = jit_pools;
    var pool_scanned: usize = 0;
    while (cur) |pool| {
        pool_scanned += 1;
        if (pool_scanned > 16384) break;
        cacheHeartbeat();
        if (poolLive(pool) == 0 and poolBusy(pool) == 0 and !poolReleaseBlocked(pool) and (force or poolPoisoned(pool) or poolOrphan(pool) or pool != jit_current_pool or pool.size > @atomicLoad(usize, &jit_pool_size, .acquire) or pool.retiring)) {
            candidates += 1;
        }
        cur = pool.next;
    }
    if (candidates == 0) return 0;
    var probe = jit_free_blocks;
    var probe_scanned: usize = 0;
    while (probe) |block| {
        probe_scanned += 1;
        if (probe_scanned > 65536) return 0;
        if (probe_scanned % 256 == 0) cacheHeartbeat();
        probe = block.next;
    }
    var marked: usize = 0;
    cur = jit_pools;
    pool_scanned = 0;
    while (cur) |pool| {
        pool_scanned += 1;
        if (pool_scanned > 16384) break;
        cacheHeartbeat();
        if (poolLive(pool) == 0 and poolBusy(pool) == 0 and !poolReleaseBlocked(pool) and (force or poolPoisoned(pool) or poolOrphan(pool) or pool != jit_current_pool or pool.size > @atomicLoad(usize, &jit_pool_size, .acquire) or pool.retiring)) {
            pool.retiring = true;
            marked += 1;
        }
        cur = pool.next;
    }
    if (marked == 0) return 0;
    var fprev: ?*FreeBlock = null;
    var fcur = jit_free_blocks;
    var fscanned: usize = 0;
    while (fcur) |block| {
        fscanned += 1;
        if (fscanned > 65536) return 0;
        if (fscanned % 256 == 0) cacheHeartbeat();
        const next = block.next;
        if (block.pool.retiring) {
            if (fprev) |pv| {
                pv.next = next;
            } else {
                jit_free_blocks = next;
            }
            c.free(block);
            _ = atomicDecClampU32(&jit_free_block_count);
        } else {
            fprev = fcur;
        }
        fcur = next;
    }
    var freed: usize = 0;
    cur = jit_pools;
    pool_scanned = 0;
    while (cur) |pool| {
        pool_scanned += 1;
        if (pool_scanned > 16384) break;
        const next = pool.next;
        if (pool.retiring and poolLive(pool) == 0 and poolBusy(pool) == 0) {
            freed += poolReleaseInner(pool, false);
        }
        cur = next;
    }
    return freed;
}
fn trimForBudgetLocked(extra: usize) void {
    if (@atomicLoad(usize, &jit_cache_budget, .acquire) == 0) {
        _ = trimLocked(true);
        return;
    }
    if (cacheFits(extra)) return;
    _ = trimLocked(false);
    if (cacheFits(extra)) return;
    _ = trimLocked(true);
}
fn poolCreate(needed: usize) ?*CodePool {
    cacheHeartbeat();
    if (needed == 0 or needed > MAX_CODE_BYTES) return null;
    if (jit_pool_count >= 8192) {
        _ = trimLocked(true);
        if (jit_pool_count >= 8192) return null;
    }
    const page = allocGranularity();
    var size = alignUp(@atomicLoad(usize, &jit_pool_size, .acquire), page);
    const need_size = alignUp(needed, page);
    if (need_size > size) size = need_size;
    trimForBudgetLocked(size);
    if (!cacheFits(size)) {
        const budget = @atomicLoad(usize, &jit_cache_budget, .acquire);
        if (budget != 0) {
            const used = satAddUsize(satAddUsize(@atomicLoad(usize, &jit_pool_bytes, .acquire), @atomicLoad(usize, &jit_dedicated_bytes, .acquire)), @atomicLoad(usize, &jit_broken_dedicated_bytes, .acquire));
            if (used < budget) {
                const room = ((budget - used) / page) * page;
                if (room >= need_size and room < size) size = room;
            }
        }
    }
    if (!cacheFits(size)) return null;
    atomicAddSatUsize(&jit_pool_bytes, size);
    const budget_now = @atomicLoad(usize, &jit_cache_budget, .acquire);
    if (budget_now != 0 and satAddUsize(satAddUsize(@atomicLoad(usize, &jit_pool_bytes, .acquire), @atomicLoad(usize, &jit_dedicated_bytes, .acquire)), @atomicLoad(usize, &jit_broken_dedicated_bytes, .acquire)) > budget_now) {
        atomicSubClampUsize(&jit_pool_bytes, size);
        return null;
    }
    const raw = c.calloc(1, @sizeOf(CodePool)) orelse {
        atomicSubClampUsize(&jit_pool_bytes, size);
        return null;
    };
    const pool: *CodePool = @ptrCast(@alignCast(raw));
    if (builtin.os.tag == .windows) {
        const mem = VirtualAlloc(null, size, 0x3000, 0x04) orelse {
            atomicSubClampUsize(&jit_pool_bytes, size);
            c.free(raw);
            return null;
        };
        var old_protect: u32 = 0;
        if (VirtualProtect(mem, size, 0x20, &old_protect) == 0) {
            if (VirtualFree(mem, 0, 0x8000) == 0) noteLeak();
            atomicSubClampUsize(&jit_pool_bytes, size);
            c.free(raw);
            return null;
        }
        pool.mem = mem;
        pool.kind = 2;
    } else {
        var mem: ?*anyopaque = null;
        var kind: c_int = 0;
        if ((builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) and jitWriteProtectAvailable()) {
            const m = mmap(null, size, 1 | 2 | 4, 0x0002 | 0x1000 | 0x0800, -1, 0);
            if (m != null and @intFromPtr(m.?) != @as(usize, @bitCast(@as(isize, -1)))) {
                mem = m;
                kind = 1;
            }
        }
        if (mem == null) {
            const m = mmap(null, size, 1 | 2, 0x0002 | mapAnonFlag(), -1, 0);
            if (m == null or @intFromPtr(m.?) == @as(usize, @bitCast(@as(isize, -1)))) {
                atomicSubClampUsize(&jit_pool_bytes, size);
                c.free(raw);
                return null;
            }
            if (mprotect(m, size, 1 | 4) != 0) {
                if (munmap(m, size) != 0) noteLeak();
                atomicSubClampUsize(&jit_pool_bytes, size);
                c.free(raw);
                return null;
            }
            mem = m;
            kind = 0;
        }
        pool.mem = mem;
        pool.kind = kind;
    }
    pool.size = size;
    pool.next = jit_pools;
    if (jit_pools) |old_head| old_head.prev = pool;
    jit_pools = pool;
    jit_pool_count += 1;
    jit_current_pool = pool;
    return pool;
}
fn writerAcquire() ?AtomicWord {
    var poison_tried = false;
    var spins: u32 = 0;
    var hb = @atomicLoad(AtomicWord, &jit_writer_heartbeat, .acquire);
    var stale_since = monotonicMs();
    const acquire_start = stale_since;
    var last_sample: u64 = 0;
    var frozen_samples: u32 = 0;
    while (true) {
        if (spins % 1024 == 0 and spins != 0) {
            const now0 = monotonicMs();
            if (acquire_start != 0 and now0 != 0 and now0 >= acquire_start and now0 - acquire_start >= 12000) return null;
            if (now0 == 0 and spins > 8000000) return null;
            if (now0 != 0 and now0 == last_sample) {
                frozen_samples += 1;
                if (frozen_samples > 8192) return null;
            } else {
                frozen_samples = 0;
                last_sample = now0;
            }
        }
        const w = @atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst);
        const cur_hb = @atomicLoad(AtomicWord, &jit_writer_heartbeat, .acquire);
        if (cur_hb != hb) {
            hb = cur_hb;
            stale_since = monotonicMs();
        } else if (stale_since == 0) {
            stale_since = monotonicMs();
        }
        if (w != 0 and w != 2 and stale_since != 0 and spins % 1024 == 0 and blk: {
            const now = monotonicMs();
            break :blk now > stale_since and now - stale_since >= 10000;
        }) {
            if (w == 3 or @cmpxchgStrong(AtomicWord, &jit_exec_writer, w, 3, .seq_cst, .seq_cst) == null) recoverClaimedWriter();
            stale_since = 0;
            hb = @atomicLoad(AtomicWord, &jit_writer_heartbeat, .acquire);
            continue;
        }
        if (w == 2) {
            if (poison_tried) return null;
            poison_tried = true;
            if (@cmpxchgStrong(AtomicWord, &jit_exec_writer, 2, 3, .seq_cst, .seq_cst) == null) recoverClaimedWriter();
            stale_since = 0;
            hb = @atomicLoad(AtomicWord, &jit_writer_heartbeat, .acquire);
            continue;
        }
        if (w == 0) {
            const gen = @atomicRmw(AtomicWord, &jit_writer_gen, .Add, 1, .acq_rel) +% 1;
            const token: AtomicWord = (gen % 1073741822) * 2 + 5;
            if (@cmpxchgStrong(AtomicWord, &jit_exec_writer, 0, token, .seq_cst, .seq_cst) == null) {
                writerHeartbeat();
                return token;
            }
        }
        spins += 1;
        spinPause(spins);
    }
    return null;
}
fn writerRelease(token: AtomicWord, poison: bool) void {
    writerHeartbeat();
    _ = @cmpxchgStrong(AtomicWord, &jit_exec_writer, token, if (poison) @as(AtomicWord, 2) else @as(AtomicWord, 0), .seq_cst, .seq_cst);
}
const PoolWriteResult = enum { ok, failed, poisoned };
fn poolWrite(pool: *CodePool, offset: usize, code: [*]const u8, len: usize, need_gate: bool) PoolWriteResult {
    if (len == 0 or offset > pool.size or len > pool.size - offset) return .failed;
    const base: [*]u8 = @ptrCast(pool.mem orelse return .failed);
    if (pool.kind == 1) {
        jitWriteProtect(0);
        writeCodeChunks(base + offset, code, len);
        jitWriteProtect(1);
        flushIcache(base + offset, len);
        return .ok;
    }
    var token: AtomicWord = 0;
    if (need_gate) {
        if (jit_exec_depth_tls > 0) return .failed;
        _ = waitReadersIdleMs(1800, false);
        token = writerAcquire() orelse return .failed;
        @atomicStore(?*anyopaque, &jit_writer_mem, pool.mem, .seq_cst);
        @atomicStore(usize, &jit_writer_size, pool.size, .seq_cst);
        writerHeartbeat();
        if (!waitReadersIdleMs(200, true)) {
            writerRelease(token, false);
            return .failed;
        }
    }
    var restored = false;
    var writable = false;
    if (builtin.os.tag == .windows) {
        var old_protect: u32 = 0;
        writable = VirtualProtect(pool.mem, pool.size, 0x04, &old_protect) != 0;
        if (writable) {
            writeCodeChunks(base + offset, code, len);
            var attempt: u32 = 0;
            while (true) {
                if (VirtualProtect(pool.mem, pool.size, 0x20, &old_protect) != 0) {
                    restored = true;
                    break;
                }
                attempt += 1;
                if (attempt % 1024 == 0) writerHeartbeat();
                if (attempt > 10000) break;
                spinPause(attempt);
            }
        }
    } else {
        writable = mprotect(pool.mem, pool.size, 1 | 2) == 0;
        if (writable) {
            writeCodeChunks(base + offset, code, len);
            var attempt: u32 = 0;
            while (true) {
                if (mprotect(pool.mem, pool.size, 1 | 4) == 0) {
                    restored = true;
                    break;
                }
                attempt += 1;
                if (attempt % 1024 == 0) writerHeartbeat();
                if (attempt > 10000) break;
                spinPause(attempt);
            }
        }
    }
    if (!writable) {
        if (need_gate) writerRelease(token, false);
        return .failed;
    }
    if (!restored) {
        if (need_gate) {
            @atomicStore(?*anyopaque, &jit_writer_mem, pool.mem, .seq_cst);
            @atomicStore(usize, &jit_writer_size, pool.size, .seq_cst);
            writerRelease(token, true);
        }
        return .poisoned;
    }
    flushIcache(base + offset, len);
    if (need_gate) writerRelease(token, false);
    return .ok;
}
fn poolMethod(pool: *CodePool) [*:0]const u8 {
    if (pool.kind == 1) return "code-cache-map-jit";
    if (builtin.os.tag == .windows) return "code-cache-virtualalloc-wx";
    return "code-cache-mmap-wx";
}
const Reservation = struct {
    pool: *CodePool,
    offset: usize,
    alloc_len: usize,
    need_gate: bool,
    busy_counted: bool = false,
};
fn insertFreeLocked(pool: *CodePool, offset_in: usize, size_in: usize) void {
    if (size_in == 0 or offset_in > pool.size or size_in > pool.size - offset_in or offset_in % 16 != 0 or offset_in + size_in > pool.used) {
        noteLeak();
        pool.orphan = true;
        if (poolLive(pool) == 0 and poolBusy(pool) == 0) pool.retiring = true;
        return;
    }
    var adj: [2]?*FreeBlock = .{ null, null };
    var adj_prev: [2]?*FreeBlock = .{ null, null };
    var nadj: usize = 0;
    var fprev: ?*FreeBlock = null;
    var fcur = jit_free_blocks;
    var scanned: usize = 0;
    while (fcur) |fb| {
        scanned += 1;
        if (scanned > 65536) {
            noteLeak();
            pool.orphan = true;
            if (poolLive(pool) == 0 and poolBusy(pool) == 0) pool.retiring = true;
            return;
        }
        if (scanned % 256 == 0) cacheHeartbeat();
        if (fb.pool == pool) {
            if (fb.offset < offset_in + size_in and offset_in < fb.offset + fb.size) {
                noteLeak();
                pool.orphan = true;
                if (poolLive(pool) == 0 and poolBusy(pool) == 0) pool.retiring = true;
                return;
            }
            if (fb.offset + fb.size == offset_in or offset_in + size_in == fb.offset) {
                if (nadj >= 2) {
                    noteLeak();
                    pool.orphan = true;
                    if (poolLive(pool) == 0 and poolBusy(pool) == 0) pool.retiring = true;
                    return;
                }
                adj[nadj] = fb;
                adj_prev[nadj] = fprev;
                nadj += 1;
            }
        }
        fprev = fcur;
        fcur = fb.next;
    }
    var offset = offset_in;
    var size = size_in;
    var spare: ?*FreeBlock = null;
    var ai: usize = 0;
    while (ai < nadj) : (ai += 1) {
        const fb = adj[ai].?;
        if (fb.offset < offset) offset = fb.offset;
        size += fb.size;
        var pv = adj_prev[ai];
        if (ai == 1 and pv != null and pv.? == adj[0].?) pv = adj_prev[0];
        if (pv) |p| {
            p.next = fb.next;
        } else {
            jit_free_blocks = fb.next;
        }
        if (ai == 0) {
            spare = fb;
        } else {
            c.free(fb);
            _ = atomicDecClampU32(&jit_free_block_count);
        }
    }
    if (offset + size == pool.used) {
        if (spare) |sp| {
            c.free(sp);
            _ = atomicDecClampU32(&jit_free_block_count);
        }
        pool.used = offset;
        return;
    }
    if (spare) |sp| {
        sp.pool = pool;
        sp.offset = offset;
        sp.size = size;
        sp.next = jit_free_blocks;
        jit_free_blocks = sp;
        return;
    }
    if (@atomicLoad(u32, &jit_free_block_count, .acquire) >= 32768) {
        noteLeak();
        pool.orphan = true;
        if (poolLive(pool) == 0 and poolBusy(pool) == 0) pool.retiring = true;
        return;
    }
    const raw = c.calloc(1, @sizeOf(FreeBlock)) orelse {
        noteLeak();
        pool.orphan = true;
        if (poolLive(pool) == 0 and poolBusy(pool) == 0) pool.retiring = true;
        return;
    };
    const block: *FreeBlock = @ptrCast(@alignCast(raw));
    block.pool = pool;
    block.offset = offset;
    block.size = size;
    block.next = jit_free_blocks;
    jit_free_blocks = block;
    _ = atomicIncSatU32(&jit_free_block_count, 32768);
}
fn reservePooledLocked(aligned: usize) ?Reservation {
    const readers = @atomicLoad(u32, &jit_exec_readers, .acquire);
    const gated_skip = readers > 0 and cacheFits(alignUp(aligned, pageSize()));
    var pass: u32 = 0;
    while (pass < 2) : (pass += 1) {
        var prev: ?*FreeBlock = null;
        var cur = jit_free_blocks;
        var best: ?*FreeBlock = null;
        var best_prev: ?*FreeBlock = null;
        var scanned: u32 = 0;
        while (cur) |block| {
            if (scanned >= 4096 and best != null) break;
            if (scanned >= 32768) break;
            scanned += 1;
            if (scanned % 256 == 0) cacheHeartbeat();
            const pool = block.pool;
            if (poolBusy(pool) == 0 and !poolPoisoned(pool) and !pool.retiring and block.offset % 16 == 0 and block.offset <= pool.size and block.size <= pool.size - block.offset and block.offset + block.size <= pool.used and block.size >= aligned and (pass == 1 or readers == 0 or poolLive(pool) == 0 or pool.kind == 1) and !(pass == 1 and readers > 0 and poolLive(pool) > 0 and pool.kind != 1 and gated_skip)) {
                if (best == null or block.size < best.?.size) {
                    best = block;
                    best_prev = prev;
                    if (block.size == aligned) break;
                    if (scanned >= 4096) break;
                }
            }
            prev = cur;
            cur = block.next;
        }
        if (best) |block| {
            const pool = block.pool;
            const offset = block.offset;
            const need_gate = pool.kind != 1 and poolLive(pool) > 0;
            if (best_prev) |pv| {
                pv.next = block.next;
            } else {
                jit_free_blocks = block.next;
            }
            var alloc_len = block.size;
            if (offset + block.size == pool.used) {
                alloc_len = aligned;
                pool.used = offset + aligned;
                c.free(block);
                _ = atomicDecClampU32(&jit_free_block_count);
            } else if (block.size - aligned >= 16) {
                alloc_len = aligned;
                block.offset += aligned;
                block.size -= aligned;
                block.next = jit_free_blocks;
                jit_free_blocks = block;
            } else {
                c.free(block);
                _ = atomicDecClampU32(&jit_free_block_count);
            }
            _ = @atomicRmw(usize, &pool.live, .Add, 1, .acq_rel);
            const busy_counted = atomicIncSatU32(&pool.busy, 0x7fffffff);
            return .{ .pool = pool, .offset = offset, .alloc_len = alloc_len, .need_gate = need_gate, .busy_counted = busy_counted };
        }
        var tail: ?*CodePool = null;
        var tail_remain: usize = 0;
        var pool_cur = jit_pools;
        var pool_scanned: u32 = 0;
        while (pool_cur) |pl| {
            if (pool_scanned >= 4096 and tail != null) break;
            if (pool_scanned >= 32768) break;
            pool_scanned += 1;
            if (pool_scanned % 256 == 0) cacheHeartbeat();
            if (poolBusy(pl) == 0 and !poolPoisoned(pl) and !pl.retiring and pl.used <= pl.size and aligned <= pl.size - pl.used and (pass == 1 or readers == 0 or poolLive(pl) == 0 or pl.kind == 1) and !(pass == 1 and readers > 0 and poolLive(pl) > 0 and pl.kind != 1 and gated_skip)) {
                const remain = pl.size - pl.used - aligned;
                if (tail == null or remain < tail_remain) {
                    tail = pl;
                    tail_remain = remain;
                    if (remain == 0) break;
                    if (pool_scanned >= 4096) break;
                }
            }
            pool_cur = pl.next;
        }
        if (tail == null) {
            if (pass == 0 and readers > 0) {
                const budget = @atomicLoad(usize, &jit_cache_budget, .acquire);
                const pool_cap = budget / 2;
                if (@atomicLoad(usize, &jit_pool_bytes, .acquire) >= pool_cap) continue;
                tail = poolCreate(aligned);
                if (tail == null) continue;
            } else {
                tail = poolCreate(aligned);
            }
        }
        const pl = tail orelse {
            if (pass == 0 and readers > 0) continue;
            return null;
        };
        const offset = pl.used;
        const need_gate = pl.kind != 1 and poolLive(pl) > 0;
        pl.used += aligned;
        _ = @atomicRmw(usize, &pl.live, .Add, 1, .acq_rel);
        const busy_counted = atomicIncSatU32(&pl.busy, 0x7fffffff);
        jit_current_pool = pl;
        return .{ .pool = pl, .offset = offset, .alloc_len = aligned, .need_gate = need_gate, .busy_counted = busy_counted };
    }
    return null;
}
fn rollbackReservationLocked(res: Reservation, poisoned: bool) void {
    const pool = res.pool;
    if (poisoned) @atomicStore(bool, &pool.poisoned, true, .release);
    if (res.busy_counted) poolBusyDec(pool);
    poolLiveDec(pool);
    insertFreeLocked(pool, res.offset, res.alloc_len);
    if (poolLive(pool) == 0 and poolPoisoned(pool)) _ = poolRelease(pool);
}

fn allocDedicated(jc: *JitCodeImpl, code: [*]const u8, len: usize, method_out: ?*?[*:0]const u8, err: ?[*]u8, errcap: usize) c_int {
    if (len == 0 or len > MAX_CODE_BYTES) {
        abi.setErr(err, errcap, "JIT code size out of range");
        return abi.ERR_UNSUPPORTED;
    }
    if (builtin.os.tag == .windows) {
        const size = alignUp(len, allocGranularity());
        const mem = VirtualAlloc(null, size, 0x3000, 0x04) orelse {
            abi.setErr(err, errcap, "VirtualAlloc failed");
            return abi.ERR_UNSUPPORTED;
        };
        _ = c.memcpy(mem, code, len);
        var old_protect: u32 = 0;
        if (VirtualProtect(mem, size, 0x20, &old_protect) == 0) {
            if (VirtualFree(mem, 0, 0x8000) == 0) noteLeak();
            abi.setErr(err, errcap, "VirtualProtect to PAGE_EXECUTE_READ failed");
            return abi.ERR_UNSUPPORTED;
        }
        flushIcache(mem, len);
        jc.mem = mem;
        jc.size = size;
        jc.kind = 2;
        jc.code_len = len;
        jc.alloc_len = size;
        if (method_out) |m| m.* = "virtualalloc-wx";
    } else {
        const page = pageSize();
        const size = alignUp(len, page);
        var mem: ?*anyopaque = null;
        var kind: c_int = 0;
        if ((builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) and jitWriteProtectAvailable()) {
            const m = mmap(null, size, 1 | 2 | 4, 0x0002 | 0x1000 | 0x0800, -1, 0);
            if (m != null and @intFromPtr(m.?) != @as(usize, @bitCast(@as(isize, -1)))) {
                jitWriteProtect(0);
                _ = c.memcpy(m, code, len);
                jitWriteProtect(1);
                mem = m;
                kind = 1;
                if (method_out) |mo| mo.* = "map-jit";
            }
        }
        if (mem == null) {
            const m = mmap(null, size, 1 | 2, 0x0002 | mapAnonFlag(), -1, 0);
            if (m == null or @intFromPtr(m.?) == @as(usize, @bitCast(@as(isize, -1)))) {
                abi.setErr(err, errcap, "mmap of writable memory failed");
                return abi.ERR_UNSUPPORTED;
            }
            _ = c.memcpy(m, code, len);
            if (mprotect(m, size, 1 | 4) != 0) {
                if (munmap(m, size) != 0) noteLeak();
                abi.setErr(err, errcap, "mprotect to PROT_READ|PROT_EXEC failed, executable memory is not permitted here");
                return abi.ERR_UNSUPPORTED;
            }
            mem = m;
            kind = 0;
            if (method_out) |mo| mo.* = "mmap-wx";
        }
        flushIcache(mem, len);
        jc.mem = mem;
        jc.size = size;
        jc.kind = kind;
        jc.code_len = len;
        jc.alloc_len = size;
    }
    jc.fn_ptr = @ptrCast(@alignCast(jc.mem));
    return abi.OK;
}
fn allocExecBroken(jc: *JitCodeImpl, code: [*]const u8, len: usize, method_out: ?*?[*:0]const u8, err: ?[*]u8, errcap: usize) c_int {
    const size = alignUp(len, allocGranularity());
    const budget = @atomicLoad(usize, &jit_cache_budget, .acquire);
    const cap = budget;
    if (len == 0 or len > MAX_CODE_BYTES or size > cap) {
        atomicIncSatWord(&jit_cache_denials);
        abi.setErr(err, errcap, "JIT code cache budget exceeded");
        return abi.ERR_UNSUPPORTED;
    }
    while (true) {
        const cur_broken = @atomicLoad(usize, &jit_broken_dedicated_bytes, .acquire);
        const used = satAddUsize(satAddUsize(@atomicLoad(usize, &jit_pool_bytes, .acquire), @atomicLoad(usize, &jit_dedicated_bytes, .acquire)), cur_broken);
        if (used > cap or size > cap - used) {
            atomicIncSatWord(&jit_cache_denials);
            abi.setErr(err, errcap, "JIT code cache budget exceeded");
            return abi.ERR_UNSUPPORTED;
        }
        if (@cmpxchgWeak(usize, &jit_broken_dedicated_bytes, cur_broken, cur_broken + size, .acq_rel, .acquire) == null) break;
    }
    const used_after = satAddUsize(satAddUsize(@atomicLoad(usize, &jit_pool_bytes, .acquire), @atomicLoad(usize, &jit_dedicated_bytes, .acquire)), @atomicLoad(usize, &jit_broken_dedicated_bytes, .acquire));
    if (used_after > cap) {
        atomicSubClampUsize(&jit_broken_dedicated_bytes, size);
        atomicIncSatWord(&jit_cache_denials);
        abi.setErr(err, errcap, "JIT code cache budget exceeded");
        return abi.ERR_UNSUPPORTED;
    }
    const rc = allocDedicated(jc, code, len, method_out, err, errcap);
    if (rc != abi.OK) {
        atomicSubClampUsize(&jit_broken_dedicated_bytes, size);
    } else {
        jc.broken_accounted = 1;
        noteLiveCode(len);
    }
    return rc;
}
fn sehEnabled() bool {
    if (!is_windows_x64 and !is_windows_arm64) return false;
    const v = c.getenv("IF_JIT_SEH") orelse return false;
    return v[0] == '1' and v[1] == 0;
}
fn appendSehTrailer(code: *abi.Buf, info: XEmitInfo, table_off: *usize, table_count: *u32) bool {
    const code_len = code.len;
    if (code_len == 0 or code_len > 0x7fffffff) return false;
    if (info.framesize == 0 or info.framesize % 8 != 0 or info.framesize > 524280) return false;
    if (code_len > MAX_CODE_BYTES - 256) return false;
    if (info.prologue_len == 0 or info.prologue_len > 255) return false;
    if (info.depth_enter and code_len <= 49) return false;
    var buf: [256]u8 = @splat(0);
    var n: usize = 0;
    const pad: usize = (4 - (code_len % 4)) % 4;
    n += pad;
    const info_a_off = code_len + n;
    buf[n] = 1;
    buf[n + 2] = 4;
    buf[n + 3] = 1;
    buf[n + 4] = 4;
    buf[n + 5] = 0x42;
    n += 8;
    const info_leaf_off = code_len + n;
    buf[n] = 1;
    n += 4;
    const info_main_off = code_len + n;
    var codes: [8][2]u8 = @splat(.{ 0, 0 });
    var ncodes: usize = 0;
    if (info.framesize <= 128) {
        codes[ncodes] = .{ @intCast(info.prologue_len), @intCast(((info.framesize / 8 - 1) << 4) | 2) };
        ncodes += 1;
    } else {
        codes[ncodes] = .{ @intCast(info.prologue_len), 1 };
        ncodes += 1;
        const slots16: u16 = @intCast(info.framesize / 8);
        codes[ncodes] = .{ @truncate(slots16), @truncate(slots16 >> 8) };
        ncodes += 1;
    }
    if (info.push_r13) {
        codes[ncodes] = .{ 9, 13 << 4 };
        ncodes += 1;
    }
    codes[ncodes] = .{ 7, 12 << 4 };
    ncodes += 1;
    codes[ncodes] = .{ 5, 3 << 4 };
    ncodes += 1;
    codes[ncodes] = .{ 1, 5 << 4 };
    ncodes += 1;
    buf[n] = 1;
    buf[n + 2] = @intCast(info.prologue_len);
    buf[n + 3] = @intCast(ncodes);
    n += 4;
    var ci: usize = 0;
    while (ci < ncodes) : (ci += 1) {
        buf[n] = codes[ci][0];
        buf[n + 1] = codes[ci][1];
        n += 2;
    }
    if (ncodes % 2 != 0) n += 2;
    table_off.* = code_len + n;
    const ranges: [3][3]u32 = if (info.depth_enter)
        .{ .{ 0, 25, @intCast(info_a_off) }, .{ 25, 49, @intCast(info_leaf_off) }, .{ 49, @intCast(code_len), @intCast(info_main_off) } }
    else
        .{ .{ 0, @intCast(code_len), @intCast(info_main_off) }, .{ 0, 0, 0 }, .{ 0, 0, 0 } };
    table_count.* = if (info.depth_enter) 3 else 1;
    var ri: usize = 0;
    while (ri < table_count.*) : (ri += 1) {
        for (ranges[ri]) |v| {
            buf[n] = @truncate(v);
            buf[n + 1] = @truncate(v >> 8);
            buf[n + 2] = @truncate(v >> 16);
            buf[n + 3] = @truncate(v >> 24);
            n += 4;
        }
    }
    if (if_buf_append(code, &buf, n) != abi.OK) {
        code.len = code_len;
        table_off.* = 0;
        table_count.* = 0;
        return false;
    }
    return true;
}
fn putU32le(buf: []u8, at: usize, v: u32) void {
    buf[at] = @truncate(v);
    buf[at + 1] = @truncate(v >> 8);
    buf[at + 2] = @truncate(v >> 16);
    buf[at + 3] = @truncate(v >> 24);
}
fn getU32le(buf: []const u8, at: usize) u32 {
    return @as(u32, buf[at]) | (@as(u32, buf[at + 1]) << 8) | (@as(u32, buf[at + 2]) << 16) | (@as(u32, buf[at + 3]) << 24);
}
fn arm64AllocCode(buf: []u8, at: usize, framesize: u32) usize {
    if (framesize == 0) return 0;
    const v = framesize / 16;
    if (v <= 31) {
        buf[at] = @intCast(v);
        return 1;
    }
    if (v <= 2047) {
        buf[at] = 0xc0 | @as(u8, @intCast(v >> 8));
        buf[at + 1] = @truncate(v);
        return 2;
    }
    buf[at] = 0xe0;
    buf[at + 1] = @truncate(v);
    buf[at + 2] = @truncate(v >> 8);
    buf[at + 3] = @truncate(v >> 16);
    return 4;
}
fn arm64AllocDecode(buf: []const u8, at: usize) ?u32 {
    const b = buf[at];
    if (b <= 31) return @as(u32, b) * 16;
    if (b >= 0xc0 and b <= 0xc7) return ((@as(u32, b & 7) << 8) | buf[at + 1]) * 16;
    if (b == 0xe0) return (@as(u32, buf[at + 1]) | (@as(u32, buf[at + 2]) << 8) | (@as(u32, buf[at + 3]) << 16)) * 16;
    return null;
}
fn arm64Xdata(buf: []u8, at: usize, len_words: u32, epi_scopes: ?[2]u32, pro_tail: []const u8, framesize: u32, with_alloc: bool) usize {
    var codes: [64]u8 = @splat(0xe3);
    var nc: usize = 0;
    if (with_alloc) nc += arm64AllocCode(&codes, nc, framesize);
    const saves = [_]u8{ 0xcd, 0x01, 0xcc, 0x81, 0x22 };
    if (with_alloc and framesize != 0) {
        for (saves) |b| {
            codes[nc] = b;
            nc += 1;
        }
    }
    for (pro_tail) |b| {
        codes[nc] = b;
        nc += 1;
    }
    const epi_index = nc;
    if (with_alloc and framesize != 0) {
        nc += arm64AllocCode(&codes, nc, framesize);
        for (saves) |b| {
            codes[nc] = b;
            nc += 1;
        }
        codes[nc] = 0x81;
        nc += 1;
        codes[nc] = 0xe4;
        nc += 1;
        codes[nc] = 0xe3;
        nc += 1;
    } else {
        codes[nc] = 0x81;
        nc += 1;
        codes[nc] = 0xe4;
        nc += 1;
        codes[nc] = 0xe3;
        nc += 1;
    }
    const code_words: u32 = @intCast((nc + 3) / 4);
    var n = at;
    if (epi_scopes) |scopes| {
        putU32le(buf, n, len_words | (2 << 22) | (code_words << 27));
        n += 4;
        for (scopes) |sc| {
            putU32le(buf, n, sc | (@as(u32, @intCast(epi_index)) << 22));
            n += 4;
        }
    } else {
        putU32le(buf, n, len_words | (1 << 21) | (@as(u32, @intCast(epi_index)) << 22) | (code_words << 27));
        n += 4;
    }
    var i: usize = 0;
    while (i < code_words * 4) : (i += 1) buf[n + i] = codes[i];
    return n + code_words * 4 - at;
}
fn arm64XdataValid(buf: []const u8, at: usize, len_words: u32, framesize: u32, with_alloc: bool) bool {
    if (at + 4 > buf.len) return false;
    const header = getU32le(buf, at);
    if ((header & 0x3ffff) != len_words) return false;
    if (((header >> 18) & 3) != 0) return false;
    if (((header >> 20) & 1) != 0) return false;
    const code_words = (header >> 27) & 31;
    if (code_words == 0 or code_words > 16) return false;
    const e_bit = (header >> 21) & 1;
    const epi_field = (header >> 22) & 31;
    var codes_at = at + 4;
    if (e_bit == 0) {
        if (epi_field != 2) return false;
        codes_at += 8;
        var i: usize = 0;
        while (i < 2) : (i += 1) {
            const scope = getU32le(buf, at + 4 + i * 4);
            if ((scope & 0x3ffff) >= len_words) return false;
            if (((scope >> 22) & 31) >= code_words * 4) return false;
        }
    } else {
        if (epi_field >= code_words * 4) return false;
    }
    if (codes_at + code_words * 4 > buf.len) return false;
    if (with_alloc and framesize != 0) {
        const decoded = arm64AllocDecode(buf, codes_at) orelse return false;
        if (decoded != framesize) return false;
    }
    return true;
}
fn appendArm64Trailer(code: *abi.Buf, info: AEmitInfo, table_off: *usize, table_count: *u32) bool {
    const code_len = code.len;
    if (code_len == 0 or code_len % 4 != 0) return false;
    if (info.framesize == 0 or info.framesize % 16 != 0) return false;
    if (code_len > MAX_CODE_BYTES - 512) return false;
    if (info.epi_teardown % 4 != 0 or info.ovf_teardown % 4 != 0) return false;
    if (info.epi_teardown >= code_len or info.ovf_teardown >= code_len) return false;
    if (info.depth_enter and (info.main_start == 0 or info.main_start % 4 != 0 or info.main_start >= code_len)) return false;
    const begin: usize = if (info.depth_enter) info.main_start else 0;
    if (info.epi_teardown < begin or info.ovf_teardown < begin) return false;
    if ((code_len - begin) / 4 > 0x3ffff) return false;
    if (info.depth_enter and info.main_start / 4 > 0x3ffff) return false;
    var buf: [512]u8 = @splat(0);
    var n: usize = (4 - (code_len % 4)) % 4;
    var entries: [2][2]u32 = .{ .{ 0, 0 }, .{ 0, 0 } };
    var count: u32 = 0;
    if (info.depth_enter) {
        const xoff = code_len + n;
        const xlen = arm64Xdata(&buf, n, @intCast(info.main_start / 4), null, &[_]u8{0xe3}, 0, false);
        if (!arm64XdataValid(buf[0..512], n, @intCast(info.main_start / 4), 0, false)) return false;
        entries[count] = .{ 0, @intCast(xoff) };
        count += 1;
        n += xlen;
    }
    {
        const xoff = code_len + n;
        const scopes = [2]u32{
            @intCast((info.epi_teardown - begin) / 4),
            @intCast((info.ovf_teardown - begin) / 4),
        };
        const tail: []const u8 = if (info.depth_enter) &[_]u8{0xe4} else &[_]u8{ 0xe3, 0x81, 0xe4 };
        const xlen = arm64Xdata(&buf, n, @intCast((code_len - begin) / 4), scopes, tail, info.framesize, true);
        if (!arm64XdataValid(buf[0..512], n, @intCast((code_len - begin) / 4), info.framesize, true)) return false;
        entries[count] = .{ @intCast(begin), @intCast(xoff) };
        count += 1;
        n += xlen;
    }
    table_off.* = code_len + n;
    table_count.* = count;
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        putU32le(&buf, n, entries[i][0]);
        putU32le(&buf, n + 4, entries[i][1]);
        n += 8;
    }
    if (if_buf_append(code, &buf, n) != abi.OK) {
        code.len = code_len;
        table_off.* = 0;
        table_count.* = 0;
        return false;
    }
    return true;
}
var jit_unwind_failures: AtomicWord = 0;
fn deleteUnwind(jc: *JitCodeImpl) bool {
    if (jc.unwind_table) |table| {
        if (builtin.os.tag == .windows and RtlDeleteFunctionTable(table) == 0) {
            atomicIncSatWord(&jit_unwind_failures);
            return false;
        }
        jc.unwind_table = null;
    }
    return true;
}
fn registerUnwind(jc: *JitCodeImpl, table_off: usize, table_count: u32) void {
    if (table_count == 0 or builtin.os.tag != .windows) return;
    const entry_size: usize = if (is_windows_arm64) 8 else 12;
    if (table_count > 3 or table_off >= jc.code_len or table_count * entry_size > jc.code_len - table_off) {
        atomicIncSatWord(&jit_unwind_failures);
        return;
    }
    const fn_ptr = jc.fn_ptr orelse {
        atomicIncSatWord(&jit_unwind_failures);
        return;
    };
    const base = @intFromPtr(fn_ptr);
    const table: ?*anyopaque = @ptrFromInt(base + table_off);
    if (RtlAddFunctionTable(table, table_count, base) != 0) {
        jc.unwind_table = table;
    } else {
        atomicIncSatWord(&jit_unwind_failures);
    }
}
fn allocExec(code: [*]const u8, len: usize, out: *?*abi.JitCode, method_out: ?*?[*:0]const u8, err: ?[*]u8, errcap: usize, depth_limit: u32, is_opt: bool, frame_bytes: usize, has_self_call: bool, unwind_table_off: usize, unwind_table_count: u32) c_int {
    if (@atomicLoad(usize, &jit_cache_budget, .acquire) == 0) {
        abi.setErr(err, errcap, "JIT code cache budget is zero");
        return abi.ERR_UNSUPPORTED;
    }
    if (len == 0 or len > MAX_CODE_BYTES) {
        abi.setErr(err, errcap, "JIT code size out of range");
        return abi.ERR_UNSUPPORTED;
    }
    const jc_raw = c.calloc(1, @sizeOf(JitCodeImpl)) orelse {
        abi.setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    const jc: *JitCodeImpl = @ptrCast(@alignCast(jc_raw));
    jc.depth_limit = depth_limit;
    jc.is_opt = if (is_opt) 1 else 0;
    jc.frame_bytes = frame_bytes;
    jc.has_self_call = if (has_self_call) 1 else 0;
    const aligned = alignUp(if (len == 0) 16 else len, 16);
    if (!cacheTryLockLong()) {
        const rc = allocExecBroken(jc, code, len, method_out, err, errcap);
        if (rc == abi.OK) {
            registerUnwind(jc, unwind_table_off, unwind_table_count);
            out.* = @ptrCast(jc);
        } else {
            c.free(jc_raw);
        }
        return rc;
    }
    jitProcessRetiredLockedLimit(128);
    if (aligned <= 1024 * 1024) {
        if (reservePooledLocked(aligned)) |res| {
            cacheUnlock();
            const wr = poolWrite(res.pool, res.offset, code, len, res.need_gate);
            if (!cacheTryLockEventually()) {
                if (wr == .ok) {
                    jc.mem = res.pool.mem;
                    jc.size = res.pool.size;
                    jc.kind = 3;
                    jc.code_len = len;
                    jc.alloc_len = res.alloc_len;
                    jc.pool = res.pool;
                    jc.offset = res.offset;
                    jc.fn_ptr = @ptrCast(@alignCast(@as([*]u8, @ptrCast(res.pool.mem.?)) + res.offset));
                    if (method_out) |m| m.* = poolMethod(res.pool);
                    if (res.busy_counted) poolBusyDec(res.pool);
                    noteLiveCode(len);
                    registerUnwind(jc, unwind_table_off, unwind_table_count);
                    out.* = @ptrCast(jc);
                    return abi.OK;
                }
                if (wr == .poisoned) @atomicStore(bool, &res.pool.poisoned, true, .release);
                if (res.busy_counted) poolBusyDec(res.pool);
                const dead_raw = c.calloc(1, @sizeOf(JitCodeImpl));
                var dead_queued = false;
                if (dead_raw) |draw| {
                    const dead: *JitCodeImpl = @ptrCast(@alignCast(draw));
                    dead.mem = res.pool.mem;
                    dead.size = res.pool.size;
                    dead.kind = 4;
                    dead.alloc_len = res.alloc_len;
                    dead.pool = res.pool;
                    dead.offset = res.offset;
                    dead_queued = enqueueRetired(dead);
                    if (!dead_queued) c.free(draw);
                }
                if (!dead_queued) {
                    poolLiveDec(res.pool);
                    @atomicStore(bool, &res.pool.orphan, true, .release);
                    noteLeak();
                }
                const rc = allocExecBroken(jc, code, len, method_out, err, errcap);
                if (rc == abi.OK) {
                    registerUnwind(jc, unwind_table_off, unwind_table_count);
                    out.* = @ptrCast(jc);
                } else {
                    c.free(jc_raw);
                }
                return rc;
            }
            if (wr == .ok) {
                if (res.busy_counted) poolBusyDec(res.pool);
                jc.mem = res.pool.mem;
                jc.size = res.pool.size;
                jc.kind = 3;
                jc.code_len = len;
                jc.alloc_len = res.alloc_len;
                jc.pool = res.pool;
                jc.offset = res.offset;
                jc.fn_ptr = @ptrCast(@alignCast(@as([*]u8, @ptrCast(res.pool.mem.?)) + res.offset));
                if (method_out) |m| m.* = poolMethod(res.pool);
                noteLiveCode(len);
                registerUnwind(jc, unwind_table_off, unwind_table_count);
                out.* = @ptrCast(jc);
                cacheUnlock();
                return abi.OK;
            }
            rollbackReservationLocked(res, wr == .poisoned);
        }
    }
    const dedicated_size = alignUp(len, allocGranularity());
    trimForBudgetLocked(dedicated_size);
    if (!cacheFits(dedicated_size)) {
        atomicIncSatWord(&jit_cache_denials);
        cacheUnlock();
        c.free(jc_raw);
        abi.setErr(err, errcap, "JIT code cache budget exceeded");
        return abi.ERR_UNSUPPORTED;
    }
    atomicAddSatUsize(&jit_dedicated_bytes, dedicated_size);
    const budget_now = @atomicLoad(usize, &jit_cache_budget, .acquire);
    if (budget_now != 0 and satAddUsize(satAddUsize(@atomicLoad(usize, &jit_pool_bytes, .acquire), @atomicLoad(usize, &jit_dedicated_bytes, .acquire)), @atomicLoad(usize, &jit_broken_dedicated_bytes, .acquire)) > budget_now) {
        atomicSubClampUsize(&jit_dedicated_bytes, dedicated_size);
        atomicIncSatWord(&jit_cache_denials);
        cacheUnlock();
        c.free(jc_raw);
        abi.setErr(err, errcap, "JIT code cache budget exceeded");
        return abi.ERR_UNSUPPORTED;
    }
    cacheUnlock();
    const rc = allocDedicated(jc, code, len, method_out, err, errcap);
    if (!cacheTryLockEventually()) {
        if (rc == abi.OK) {
            jc.broken_accounted = 2;
            noteLiveCode(len);
            registerUnwind(jc, unwind_table_off, unwind_table_count);
            out.* = @ptrCast(jc);
            return abi.OK;
        }
        atomicSubClampUsize(&jit_dedicated_bytes, dedicated_size);
        c.free(jc_raw);
        return rc;
    }
    if (rc == abi.OK) {
        noteLiveCode(len);
        registerUnwind(jc, unwind_table_off, unwind_table_count);
        out.* = @ptrCast(jc);
    } else {
        atomicSubClampUsize(&jit_dedicated_bytes, dedicated_size);
        c.free(jc_raw);
    }
    cacheUnlock();
    return rc;
}
fn poolReleaseBlocked(pool: *CodePool) bool {
    const w = @atomicLoad(AtomicWord, &jit_exec_writer, .seq_cst);
    return (w == 2 or w == 3 or w == 4) and pool.mem != null and pool.mem == @atomicLoad(?*anyopaque, &jit_writer_mem, .seq_cst);
}
fn poolRelease(pool: *CodePool) usize {
    return poolReleaseInner(pool, true);
}
fn poolReleaseInner(pool: *CodePool, sweep_free: bool) usize {
    cacheHeartbeat();
    if (poolReleaseBlocked(pool)) {
        pool.retiring = false;
        return 0;
    }
    if (sweep_free) {
        var probe = jit_free_blocks;
        var probe_scanned: usize = 0;
        while (probe) |block| {
            probe_scanned += 1;
            if (probe_scanned > 65536) {
                pool.retiring = false;
                return 0;
            }
            if (probe_scanned % 256 == 0) cacheHeartbeat();
            probe = block.next;
        }
    }
    if (pool.prev) |pv| {
        pv.next = pool.next;
    } else if (jit_pools == pool) {
        jit_pools = pool.next;
    }
    if (pool.next) |nx| nx.prev = pool.prev;
    pool.prev = null;
    pool.next = null;
    if (jit_pool_count > 0) jit_pool_count -= 1;
    if (sweep_free) {
        var fprev: ?*FreeBlock = null;
        var fcur = jit_free_blocks;
        var fscanned: usize = 0;
        while (fcur) |block| {
            fscanned += 1;
            if (fscanned % 256 == 0) cacheHeartbeat();
            const next = block.next;
            if (block.pool == pool) {
                if (fprev) |pv| {
                    pv.next = next;
                } else {
                    jit_free_blocks = next;
                }
                c.free(block);
                _ = atomicDecClampU32(&jit_free_block_count);
            } else {
                fprev = fcur;
            }
            fcur = next;
        }
    }
    if (jit_current_pool == pool) jit_current_pool = null;
    const size = pool.size;
    var unmapped = true;
    if (builtin.os.tag == .windows) {
        if (pool.mem != null and VirtualFree(pool.mem, 0, 0x8000) == 0) unmapped = false;
    } else {
        if (pool.mem != null and munmap(pool.mem, pool.size) != 0) unmapped = false;
    }
    if (!unmapped) {
        noteLeak();
        c.free(pool);
        return 0;
    }
    atomicSubClampUsize(&jit_pool_bytes, size);
    c.free(pool);
    return size;
}
export fn if_jit_code_cache_trim() usize {
    if (!cacheTryLock(200000)) return 0;
    const freed = trimLocked(true);
    cacheUnlock();
    return freed;
}
export fn if_jit_code_bytes(code: ?*const abi.JitCode) usize {
    const p = code orelse return 0;
    const impl: *const JitCodeImpl = @ptrCast(@alignCast(p));
    return impl.code_len;
}

var jit_state: c_int = -1;
var jit_probe_transient: u32 = 0;
var jit_probe_seen_token: u32 = 0;
var jit_probe_seen_since: u32 = 0;
threadlocal var jit_probe_lock_held_tls: u32 = 0;
fn jitEnvDisabled() bool {
    const v = c.getenv("IF_JIT") orelse return false;
    return v[0] == '0' and v[1] == 0;
}
threadlocal var jit_probing: u32 = 0;
var jit_opt_disabled: u32 = 0;
threadlocal var jit_force_baseline_tls: u32 = 0;
fn optDisabled() bool {
    if (@atomicLoad(u32, &jit_opt_disabled, .acquire) != 0) return true;
    const v = c.getenv("IF_JIT_OPT") orelse return false;
    return v[0] == '0' and v[1] == 0;
}
var jit_method: [*:0]const u8 = "none";

fn compileInner(prog: ?*const abi.BcProgram, out: ?*?*abi.JitCode, method_out: ?*?[*:0]const u8, err: ?[*]u8, errcap: usize, limit: u32) c_int {
    forkCheck();
    const o = out orelse {
        abi.setErr(err, errcap, "invalid output pointer");
        return abi.ERR_INVALID;
    };
    o.* = null;
    if (method_out) |m| m.* = "none";
    if (err != null and errcap > 0) err.?[0] = 0;
    if (@atomicLoad(usize, &jit_cache_budget, .acquire) == 0) {
        atomicIncSatWord(&jit_compile_failures);
        abi.setErr(err, errcap, "JIT code cache budget is zero");
        return abi.ERR_UNSUPPORTED;
    }
    var layout: Layout = .{};
    var depths: DepthMap = undefined;
    const vrc = validateDepths(prog, &layout, &depths);
    if (vrc != abi.OK) {
        atomicIncSatWord(&jit_compile_failures);
        abi.setErr(err, errcap, if (vrc == abi.ERR_OOM) "out of memory" else "invalid bytecode program");
        return vrc;
    }
    const p = prog.?;
    const eff_limit: u32 = effectiveDepthLimit(&layout, limit);
    var code: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&code);
    var rc: c_int = abi.OK;
    var opt_done = false;
    const compile_token = tokenLockAcquire(&jit_compile_lock, 250, 60000, &jit_compile_seen_token, &jit_compile_seen_since);
    const compile_locked = compile_token != null;
    @atomicStore(u32, &jit_next_depth_limit, eff_limit, .release);
    if (compile_locked and jit_force_baseline_tls == 0 and !optDisabled() and optSkipReason(&depths) == 0 and (builtin.cpu.arch == .x86_64 or builtin.cpu.arch == .aarch64)) {
        var opt_code: ?*anyopaque = null;
        const arch: c_int = if (builtin.cpu.arch == .x86_64) 1 else 2;
        const opt_rc = if_opt_compile_bytes_only(prog, arch, &opt_code, null);
        if (opt_rc == abi.OK and opt_code != null) {
            var bytes: ?[*]const u8 = null;
            var blen: usize = 0;
            if (if_opt_code_bytes(opt_code, &bytes, &blen) == abi.OK and bytes != null and blen > 0 and blen <= MAX_CODE_BYTES) {
                if (if_buf_append(&code, bytes, blen) == abi.OK) {
                    opt_done = true;
                } else {
                    code.len = 0;
                }
            }
        }
        if (opt_code != null) if_opt_destroy(opt_code);
    }
    if (compile_token) |ct| tokenLockRelease(&jit_compile_lock, ct);
    var xinfo: XEmitInfo = .{};
    var have_xinfo = false;
    var ainfo: AEmitInfo = .{};
    var have_ainfo = false;
    if (!opt_done and emitWorkExceeded(&depths)) {
        rc = abi.ERR_UNSUPPORTED;
        abi.setErr(err, errcap, "JIT code too large or branch out of range");
    } else if (!opt_done) {
        if (builtin.cpu.arch == .x86_64) {
            rc = xEmitAll(p, &layout, &code, eff_limit, &depths, &xinfo);
            have_xinfo = rc == abi.OK;
        } else if (builtin.cpu.arch == .x86 and x86_32_has_sse2) {
            rc = x32EmitAll(p, &layout, &code, eff_limit, &depths);
        } else if (builtin.cpu.arch == .aarch64) {
            rc = aEmitAll(p, &layout, &code, eff_limit, &depths, &ainfo);
            have_ainfo = rc == abi.OK;
        } else if (hostStackBe()) |be| {
            rc = switch (be) {
                .riscv64 => emitStackBeAll(.riscv64, p, &layout, &code, eff_limit, &depths),
                .riscv32 => emitStackBeAll(.riscv32, p, &layout, &code, eff_limit, &depths),
                .loongarch64 => emitStackBeAll(.loongarch64, p, &layout, &code, eff_limit, &depths),
                .arm32 => emitStackBeAll(.arm32, p, &layout, &code, eff_limit, &depths),
            };
        } else {
            rc = abi.ERR_UNSUPPORTED;
            abi.setErr(err, errcap, "no JIT code emitter for this host architecture");
        }
    }
    depths.free();
    if (rc != abi.OK) {
        atomicIncSatWord(&jit_compile_failures);
        if (rc == abi.ERR_INVALID) abi.setErr(err, errcap, "invalid bytecode program");
        if (rc == abi.ERR_OOM) abi.setErr(err, errcap, "out of memory");
        if (rc == abi.ERR_UNSUPPORTED and err != null and errcap > 0 and err.?[0] == 0) abi.setErr(err, errcap, "JIT code too large or branch out of range");
        if_buf_free(&code);
        return rc;
    }
    const data = code.data orelse {
        atomicIncSatWord(&jit_compile_failures);
        if_buf_free(&code);
        abi.setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    var unwind_table_off: usize = 0;
    var unwind_table_count: u32 = 0;
    if (!opt_done and have_xinfo and sehEnabled()) {
        if (!appendSehTrailer(&code, xinfo, &unwind_table_off, &unwind_table_count)) atomicIncSatWord(&jit_unwind_failures);
    }
    if (!opt_done and have_ainfo and sehEnabled()) {
        if (!appendArm64Trailer(&code, ainfo, &unwind_table_off, &unwind_table_count)) atomicIncSatWord(&jit_unwind_failures);
    }
    const code_data = code.data orelse data;
    rc = allocExec(code_data, code.len, o, method_out, err, errcap, eff_limit, opt_done, ((@as(usize, @intCast(layout.slots)) * 8 + 15) & ~@as(usize, 15)) + 128, layout.has_self_call, unwind_table_off, unwind_table_count);
    if_buf_free(&code);
    if (rc == abi.OK) {
        if (opt_done) {
            atomicIncSatWord(&jit_opt_compiles);
        } else {
            atomicIncSatWord(&jit_baseline_compiles);
        }
    } else {
        atomicIncSatWord(&jit_compile_failures);
    }
    return rc;
}

pub const IllcaJitCompileStats = extern struct {
    opt_compiles: u64 = 0,
    baseline_compiles: u64 = 0,
    compile_failures: u64 = 0,
    overflow_deopts: u64 = 0,
    exec_readers: u32 = 0,
};

fn compileEx(prog: ?*const abi.BcProgram, out: ?*?*abi.JitCode, method_out: ?*?[*:0]const u8, err: ?[*]u8, errcap: usize) c_int {
    if (jit_probing == 0 and if_jit_is_enabled() == 0) {
        if (out) |o| o.* = null;
        if (method_out) |m| m.* = "none";
        abi.setErr(err, errcap, "JIT is disabled or executable memory probe failed");
        return abi.ERR_UNSUPPORTED;
    }
    return compileInner(prog, out, method_out, err, errcap, DEFAULT_DEPTH_LIMIT);
}
export fn if_jit_compile_with_depth_limit(prog: ?*const abi.BcProgram, out: ?*?*abi.JitCode, err: ?[*]u8, errcap: usize, depth_limit: u32) c_int {
    if (if_jit_is_enabled() == 0) {
        if (out) |o| o.* = null;
        abi.setErr(err, errcap, "JIT is disabled or executable memory probe failed");
        return abi.ERR_UNSUPPORTED;
    }
    const limit: u32 = if (depth_limit < 16) 16 else if (depth_limit > 65536) 65536 else depth_limit;
    return compileInner(prog, out, null, err, errcap, limit);
}
export fn if_jit_compile(prog: ?*const abi.BcProgram, out: ?*?*abi.JitCode, err: ?[*]u8, errcap: usize) c_int {
    return compileEx(prog, out, null, err, errcap);
}

export fn if_jit_fn(code: ?*const abi.JitCode) ?JitFn {
    const p = code orelse return null;
    const impl: *const JitCodeImpl = @ptrCast(@alignCast(p));
    return impl.fn_ptr;
}

fn jitDestroyLocked(impl: *JitCodeImpl) bool {
    if (!deleteUnwind(impl)) {
        noteLeak();
        return false;
    }
    const was_broken_only = impl.broken_accounted == 1;
    if (was_broken_only) atomicSubClampUsize(&jit_broken_dedicated_bytes, impl.size);
    impl.broken_accounted = 0;
    if (impl.kind != 4) noteDeadCode(impl.code_len);
    if (impl.kind == 3 or impl.kind == 4) {
        if (impl.pool) |pool| {
            poolLiveDec(pool);
            insertFreeLocked(pool, impl.offset, impl.alloc_len);
            const budget = @atomicLoad(usize, &jit_cache_budget, .acquire);
            const retain_cap = budget;
            if (poolLive(pool) == 0 and poolBusy(pool) == 0 and (poolPoisoned(pool) or poolOrphan(pool) or pool.size > @atomicLoad(usize, &jit_pool_size, .acquire) or @atomicLoad(usize, &jit_pool_bytes, .acquire) > retain_cap)) {
                _ = poolRelease(pool);
            }
        }
    } else {
        var unmapped = true;
        if (builtin.os.tag == .windows) {
            if (impl.mem != null and VirtualFree(impl.mem, 0, 0x8000) == 0) unmapped = false;
        } else {
            if (impl.mem != null and munmap(impl.mem, impl.size) != 0) unmapped = false;
        }
        if (unmapped) {
            if (!was_broken_only) atomicSubClampUsize(&jit_dedicated_bytes, impl.size);
        } else {
            noteLeak();
            if (was_broken_only) atomicAddSatUsize(&jit_broken_dedicated_bytes, impl.size);
        }
    }
    c.free(impl);
    return true;
}
threadlocal var jit_retired_token: u32 = 0;
var jit_retired_seen_token: u32 = 0;
var jit_retired_seen_since: u32 = 0;
fn retiredLock() bool {
    const token = tokenLockAcquire(&jit_retired_lock, 2000, 10000, &jit_retired_seen_token, &jit_retired_seen_since) orelse return false;
    jit_retired_token = token;
    return true;
}
fn retiredUnlock() void {
    tokenLockRelease(&jit_retired_lock, jit_retired_token);
    jit_retired_token = 0;
}
fn enqueueRetiredAttempt(impl: *JitCodeImpl) bool {
    if (@atomicLoad(u32, &jit_retired_count, .acquire) >= 32768) return false;
    const raw = c.calloc(1, @sizeOf(RetiredCode)) orelse return false;
    const node: *RetiredCode = @ptrCast(@alignCast(raw));
    node.impl = impl;
    if (!retiredLock()) {
        c.free(raw);
        return false;
    }
    if (@atomicLoad(u32, &jit_retired_count, .acquire) >= 32768) {
        retiredUnlock();
        c.free(raw);
        return false;
    }
    node.next = jit_retired;
    jit_retired = node;
    _ = atomicIncSatU32(&jit_retired_count, 32768);
    atomicAddSatUsize(&jit_retired_bytes, impl.code_len);
    retiredUnlock();
    return true;
}
fn enqueueRetired(impl: *JitCodeImpl) bool {
    if (enqueueRetiredAttempt(impl)) return true;
    if (@atomicLoad(u32, &jit_retired_count, .acquire) < 32768) return false;
    if (jit_cache_token_tls != 0) return false;
    if (!cacheTryLock(20000)) return false;
    jitProcessRetiredLockedLimit(128);
    cacheUnlock();
    return enqueueRetiredAttempt(impl);
}
fn waitReadersBelowTls(ms: u64) bool {
    var start = monotonicMs();
    var spins: u32 = 0;
    var last_sample: u64 = 0;
    var frozen_samples: u32 = 0;
    while (@atomicLoad(u32, &jit_exec_readers, .acquire) > jit_exec_depth_tls) {
        spins += 1;
        if (spins % 1024 == 0) {
            const now = monotonicMs();
            if (start == 0 and now != 0) start = now;
            if (start != 0 and now != 0 and now >= start and now - start >= ms) return false;
            if (now == 0 and spins > 2000000) return false;
            if (now != 0 and now == last_sample) {
                frozen_samples += 1;
                if (frozen_samples > 8192) return false;
            } else {
                frozen_samples = 0;
                last_sample = now;
            }
        }
        spinPause(spins);
    }
    return true;
}
fn jitProcessRetiredLockedLimit(limit: usize) void {
    const readers_active = @atomicLoad(u32, &jit_exec_readers, .acquire) != 0;
    var batch: ?*RetiredCode = null;
    var taken: usize = 0;
    if (!retiredLock()) return;
    if (readers_active) {
        var prev: ?*RetiredCode = null;
        var cur_r = jit_retired;
        var scanned_r: usize = 0;
        while (cur_r) |r| {
            if (taken >= limit or scanned_r >= 4096) break;
            scanned_r += 1;
            const next_r = r.next;
            const impl_r: *JitCodeImpl = @ptrCast(@alignCast(r.impl.?));
            if (impl_r.kind == 4) {
                if (prev) |pv| {
                    pv.next = next_r;
                } else {
                    jit_retired = next_r;
                }
                r.next = batch;
                batch = r;
                taken += 1;
            } else {
                prev = r;
            }
            cur_r = next_r;
        }
    } else {
        while (taken < limit) {
            const r = jit_retired orelse break;
            jit_retired = r.next;
            r.next = batch;
            batch = r;
            taken += 1;
        }
    }
    retiredUnlock();
    var cur = batch;
    var done: usize = 0;
    while (cur) |r| {
        cur = r.next;
        done += 1;
        if (done % 64 == 0) cacheHeartbeat();
        _ = atomicDecClampU32(&jit_retired_count);
        const impl: *JitCodeImpl = @ptrCast(@alignCast(r.impl.?));
        atomicSubClampUsize(&jit_retired_bytes, impl.code_len);
        c.free(r);
        if (!jitDestroyLocked(impl)) {
            if (!enqueueRetired(impl)) noteLeak();
        }
    }
}
fn jitProcessRetiredLocked() void {
    jitProcessRetiredLockedLimit(1024);
}
export fn if_jit_destroy(code: ?*abi.JitCode) void {
    forkCheck();
    const p = code orelse return;
    const impl: *JitCodeImpl = @ptrCast(@alignCast(p));
    if (!cacheTryLockEventually()) {
        const retired_full = @atomicLoad(u32, &jit_retired_count, .acquire) >= 4096 and @atomicLoad(u32, &jit_exec_readers, .acquire) == 0 and @atomicLoad(u32, &jit_cache_broken, .acquire) != 0;
        if (!retired_full and enqueueRetired(impl)) return;
        if (!retired_full and @atomicLoad(u32, &jit_exec_readers, .acquire) != 0) {
            _ = waitReadersBelowTls(2000);
            if (enqueueRetired(impl)) return;
            _ = waitReadersBelowTls(2000);
            if (@atomicLoad(u32, &jit_exec_readers, .acquire) != 0 and enqueueRetired(impl)) return;
        }
        if (@atomicLoad(u32, &jit_exec_readers, .acquire) != 0) noteLeak();
        if (@atomicLoad(u32, &jit_exec_readers, .acquire) == 0) {
            if (!deleteUnwind(impl)) {
                noteLeak();
                return;
            }
            if (impl.kind == 3 or impl.kind == 4) {
                if (impl.pool) |pool| {
                    poolLiveDec(pool);
                    @atomicStore(bool, &pool.orphan, true, .release);
                }
                noteLeak();
            } else {
                var unmapped = true;
                if (builtin.os.tag == .windows) {
                    if (impl.mem != null and VirtualFree(impl.mem, 0, 0x8000) == 0) unmapped = false;
                } else {
                    if (impl.mem != null and munmap(impl.mem, impl.size) != 0) unmapped = false;
                }
                if (unmapped) {
                    if (impl.broken_accounted == 1) atomicSubClampUsize(&jit_broken_dedicated_bytes, impl.size);
                    if (impl.broken_accounted != 1) atomicSubClampUsize(&jit_dedicated_bytes, impl.size);
                } else {
                    noteLeak();
                }
            }
            if (impl.kind != 4) noteDeadCode(impl.code_len);
            c.free(impl);
        }
        return;
    }
    jitProcessRetiredLockedLimit(128);
    if (@atomicLoad(u32, &jit_exec_readers, .acquire) != 0 and @atomicLoad(u32, &jit_retired_count, .acquire) >= 512) {
        cacheUnlock();
        _ = waitReadersBelowTls(2000);
        if (!cacheTryLockEventually()) {
            if (enqueueRetired(impl)) return;
            _ = waitReadersBelowTls(2000);
            if (!enqueueRetired(impl)) noteLeak();
            return;
        }
        jitProcessRetiredLockedLimit(128);
    }
    if (@atomicLoad(u32, &jit_exec_readers, .acquire) != 0) {
        if (!enqueueRetired(impl)) {
            cacheUnlock();
            _ = waitReadersBelowTls(2000);
            if (cacheTryLockEventually()) {
                jitProcessRetiredLockedLimit(128);
                if (@atomicLoad(u32, &jit_exec_readers, .acquire) == 0) {
                    if (!jitDestroyLocked(impl) and !enqueueRetired(impl)) noteLeak();
                    cacheUnlock();
                    return;
                }
                if (enqueueRetired(impl)) {
                    cacheUnlock();
                    return;
                }
                cacheUnlock();
            }
            if (!enqueueRetired(impl)) noteLeak();
            return;
        }
        cacheUnlock();
        return;
    }
    if (!jitDestroyLocked(impl) and !enqueueRetired(impl)) noteLeak();
    cacheUnlock();
}
export fn if_host_arch() [*:0]const u8 {
    if (builtin.cpu.arch == .x86_64) return "x86_64";
    if (builtin.cpu.arch == .aarch64) return "arm64";
    if (builtin.cpu.arch == .x86) return "x86";
    if (builtin.cpu.arch == .arm or builtin.cpu.arch == .armeb or builtin.cpu.arch == .thumb or builtin.cpu.arch == .thumbeb) return "arm";
    if (builtin.cpu.arch == .riscv64) return "riscv64";
    if (builtin.cpu.arch == .riscv32) return "riscv32";
    if (builtin.cpu.arch == .loongarch64) return "loongarch64";
    return "unknown";
}

export fn if_host_os() [*:0]const u8 {
    if (builtin.os.tag == .windows) return "windows";
    if (builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) return "ios";
    if (builtin.os.tag == .macos) return "macos";
    if (builtin.abi == .android or builtin.abi == .androideabi) return "android";
    if (builtin.os.tag == .linux) return "linux";
    if (builtin.os.tag == .freebsd) return "freebsd";
    if (builtin.os.tag == .openbsd) return "openbsd";
    if (builtin.os.tag == .netbsd) return "netbsd";
    return "unknown";
}

fn probeRun(o: *abi.JitProbe, const_result_out: *f64, add_result_out: *f64, method_out: *?[*:0]const u8) bool {
    const const_instrs = [_]abi.BcInstr{
        .{ .op = OP_CONST, .arg = 0, .imm = 42.0 },
        .{ .op = OP_RET, .arg = 0, .imm = 0.0 },
    };
    const add_instrs = [_]abi.BcInstr{
        .{ .op = OP_LOAD_ARG, .arg = 0, .imm = 0.0 },
        .{ .op = OP_LOAD_ARG, .arg = 1, .imm = 0.0 },
        .{ .op = OP_ADD, .arg = 0, .imm = 0.0 },
        .{ .op = OP_RET, .arg = 0, .imm = 0.0 },
    };
    const const_prog = abi.BcProgram{ .instrs = &const_instrs, .len = 2, .nargs = 0, .nlocals = 0, .max_stack = 1 };
    const add_prog = abi.BcProgram{ .instrs = &add_instrs, .len = 4, .nargs = 2, .nlocals = 0, .max_stack = 2 };
    _ = c.memset(o, 0, @sizeOf(abi.JitProbe));
    o.arch = if_host_arch();
    o.method = "none";
    const_result_out.* = 0;
    add_result_out.* = 0;
    method_out.* = "none";
    var code: ?*abi.JitCode = null;
    var method: ?[*:0]const u8 = "none";
    var err: [256]u8 = @splat(0);
    const denials_before = @atomicLoad(AtomicWord, &jit_cache_denials, .acquire);
    var rc = compileEx(&const_prog, &code, &method, &err, err.len);
    if (rc != abi.OK) {
        if (rc == abi.ERR_OOM or @atomicLoad(usize, &jit_cache_budget, .acquire) == 0 or @atomicLoad(AtomicWord, &jit_cache_denials, .acquire) != denials_before or if_jit_exec_poisoned() != 0 or if_jit_cache_broken() != 0) @atomicStore(u32, &jit_probe_transient, 1, .release);
        o.exec_memory_ok = false;
        o.wrote_and_executed = false;
        o.result = 0;
        _ = c.snprintf(&o.detail, o.detail.len, "arch=%.16s os=%.16s executable memory unavailable: %.120s", if_host_arch(), if_host_os(), if (err[0] != 0) @as([*:0]const u8, @ptrCast(&err)) else "unknown error");
        return false;
    }
    o.exec_memory_ok = true;
    o.method = method;
    method_out.* = method;
    var args = [2]f64{ 0.0, 0.0 };
    var const_result: f64 = 0.0;
    if (if_jit_fn(code) == null) @atomicStore(u32, &jit_probe_transient, 1, .release);
    if (if_jit_fn(code)) |f| {
        if (if_jit_exec_try_enter_ms(1000) != 0) {
            const_result = f(&args);
            if_jit_exec_leave();
        } else {
            @atomicStore(u32, &jit_probe_transient, 1, .release);
        }
    }
    if_jit_destroy(code);
    code = null;
    var add_result: f64 = 0.0;
    rc = compileEx(&add_prog, &code, &method, &err, err.len);
    if (rc != abi.OK and (rc == abi.ERR_OOM or @atomicLoad(usize, &jit_cache_budget, .acquire) == 0 or @atomicLoad(AtomicWord, &jit_cache_denials, .acquire) != denials_before or if_jit_exec_poisoned() != 0 or if_jit_cache_broken() != 0)) @atomicStore(u32, &jit_probe_transient, 1, .release);
    if (rc == abi.OK) {
        o.method = method;
        method_out.* = method;
        args[0] = 20.0;
        args[1] = 22.0;
        if (if_jit_fn(code) == null) @atomicStore(u32, &jit_probe_transient, 1, .release);
        if (if_jit_fn(code)) |f| {
            if (if_jit_exec_try_enter_ms(1000) != 0) {
                add_result = f(&args);
                if_jit_exec_leave();
            } else {
                @atomicStore(u32, &jit_probe_transient, 1, .release);
            }
        }
        if_jit_destroy(code);
    }
    const_result_out.* = const_result;
    add_result_out.* = add_result;
    return const_result == 42.0 and add_result == 42.0;
}

export fn if_jit_probe(out: ?*abi.JitProbe) c_int {
    forkCheck();
    const o = out orelse return abi.ERR_INVALID;
    if (jit_probing != 0) {
        _ = c.memset(o, 0, @sizeOf(abi.JitProbe));
        o.arch = if_host_arch();
        o.method = "none";
        _ = c.snprintf(&o.detail, o.detail.len, "arch=%.16s os=%.16s probe reentered", if_host_arch(), if_host_os());
        return abi.ERR_UNSUPPORTED;
    }
    var probe_token: ?u32 = null;
    if (jit_probe_lock_held_tls == 0) {
        probe_token = tokenLockAcquire(&jit_probe_lock, 10000, 30000, &jit_probe_seen_token, &jit_probe_seen_since) orelse {
            _ = c.memset(o, 0, @sizeOf(abi.JitProbe));
            o.arch = if_host_arch();
            o.method = "none";
            @atomicStore(u32, &jit_probe_transient, 1, .release);
            _ = c.snprintf(&o.detail, o.detail.len, "arch=%.16s os=%.16s probe busy", if_host_arch(), if_host_os());
            return abi.ERR_UNSUPPORTED;
        };
        jit_probe_lock_held_tls = 1;
    }
    defer {
        if (probe_token) |t| {
            jit_probe_lock_held_tls = 0;
            tokenLockRelease(&jit_probe_lock, t);
        }
    }
    jit_probing += 1;
    defer jit_probing -= 1;
    @atomicStore(u32, &jit_probe_transient, 0, .release);
    var const_result: f64 = 0.0;
    var add_result: f64 = 0.0;
    var method: ?[*:0]const u8 = "none";
    var wrote = probeRun(o, &const_result, &add_result, &method);
    if (!wrote and (builtin.cpu.arch == .x86_64 or builtin.cpu.arch == .aarch64) and !optDisabled() and jit_force_baseline_tls == 0 and @atomicLoad(u32, &jit_probe_transient, .acquire) == 0) {
        @atomicStore(u32, &jit_probe_transient, 0, .release);
        jit_force_baseline_tls = 1;
        wrote = probeRun(o, &const_result, &add_result, &method);
        jit_force_baseline_tls = 0;
        if (wrote) @atomicStore(u32, &jit_opt_disabled, 1, .release);
    }
    if (!wrote and !o.exec_memory_ok) {
        o.wrote_and_executed = false;
        o.result = 0;
        if (@atomicLoad(c_int, &jit_state, .acquire) != 0 and @atomicLoad(u32, &jit_probe_transient, .acquire) == 0 and if_jit_exec_poisoned() == 0 and if_jit_cache_broken() == 0) @atomicStore(c_int, &jit_state, 0, .release);
        return abi.OK;
    }
    o.wrote_and_executed = wrote;
    if (o.wrote_and_executed and !jitEnvDisabled()) {
        if (@atomicLoad(c_int, &jit_state, .acquire) != 0) @atomicStore(c_int, &jit_state, 1, .release);
    } else if (@atomicLoad(c_int, &jit_state, .acquire) != 0 and @atomicLoad(u32, &jit_probe_transient, .acquire) == 0 and if_jit_exec_poisoned() == 0 and if_jit_cache_broken() == 0) {
        @atomicStore(c_int, &jit_state, 0, .release);
    }
    if (o.wrote_and_executed) @atomicStore(u32, &jit_probe_transient, 0, .release);
    if (o.wrote_and_executed) @atomicStore([*:0]const u8, &jit_method, method orelse "none", .release);
    o.result = if (const_result != const_result) 0 else if (const_result > 1000000000) 1000000000 else if (const_result < -1000000000) -1000000000 else @intFromFloat(const_result);
    _ = c.snprintf(&o.detail, o.detail.len, "arch=%.16s os=%.16s method=%.32s wrote code and executed it: const=%g add(20,22)=%g", if_host_arch(), if_host_os(), o.method orelse "none", const_result, add_result);
    return abi.OK;
}


export fn if_jit_is_enabled() c_int {
    forkCheck();
    const state = @atomicLoad(c_int, &jit_state, .acquire);
    if (state >= 0) return state;
    if (jit_probe_lock_held_tls != 0) return 0;
    const probe_token = tokenLockAcquire(&jit_probe_lock, 10000, 30000, &jit_probe_seen_token, &jit_probe_seen_since) orelse return 0;
    jit_probe_lock_held_tls = 1;
    defer {
        jit_probe_lock_held_tls = 0;
        tokenLockRelease(&jit_probe_lock, probe_token);
    }
    const state2 = @atomicLoad(c_int, &jit_state, .acquire);
    if (state2 >= 0) return state2;
    if (jitEnvDisabled()) {
        @atomicStore(c_int, &jit_state, 0, .release);
        return 0;
    }
    var probe: abi.JitProbe = undefined;
    if (if_jit_probe(&probe) != abi.OK or !probe.wrote_and_executed) {
        if (@atomicLoad(c_int, &jit_state, .acquire) != 0 and @atomicLoad(u32, &jit_probe_transient, .acquire) == 0 and if_jit_exec_poisoned() == 0 and if_jit_cache_broken() == 0) @atomicStore(c_int, &jit_state, 0, .release);
        return 0;
    }
    if (@atomicLoad(c_int, &jit_state, .acquire) == 0) return 0;
    @atomicStore(c_int, &jit_state, 1, .release);
    return 1;
}

const pthread_jit_write_protect_np_fn = @extern(?*const fn (c_int) callconv(.c) void, .{ .name = "pthread_jit_write_protect_np", .linkage = .weak });
fn jitWriteProtectAvailable() bool {
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) {
        const f = pthread_jit_write_protect_np_fn orelse return false;
        return @intFromPtr(f) != 0;
    }
    return false;
}
fn jitWriteProtect(enabled: c_int) void {
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) {
        if (pthread_jit_write_protect_np_fn) |f| {
            if (@intFromPtr(f) != 0) f(enabled);
        }
    }
}
