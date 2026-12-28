const builtin = @import("builtin");
const is_windows_x64 = builtin.os.tag == .windows and builtin.cpu.arch == .x86_64;
const is_windows_arm64 = builtin.os.tag == .windows and builtin.cpu.arch == .aarch64;
const abi = @import("abi.zig");
const c = abi.c;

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
pub const OP_LOAD_PROP: c_int = 26;
pub const OP_GUARD_SHAPE: c_int = 27;
pub const OP_CALL: c_int = 28;
pub const OP_INT32_CHECK: c_int = 29;
pub const OP_ALLOC: c_int = 30;
pub const SPEC_CAP_INT32: u32 = 1;
pub const SPEC_CAP_SHAPE: u32 = 2;
pub const SPEC_CAP_INLINE: u32 = 4;
pub const SPEC_CAP_ESCAPE: u32 = 8;
pub const DEOPT_REASON_SHAPE: u32 = 1;
pub const DEOPT_REASON_INT32: u32 = 2;
pub const DEOPT_REASON_CALL: u32 = 3;
pub const DEOPT_REASON_ALLOC: u32 = 4;
pub const DEOPT_REASON_PROP: u32 = 5;
pub const OptDepthState = extern struct {
    depth: ?*u32 = null,
    overflow: ?*u32 = null,
    limit: u32 = 8192,
};
const if_jit_depth_state_fn = @extern(?*const fn (*OptDepthState) callconv(.c) void, .{ .name = "if_jit_depth_state", .linkage = .weak });
const if_math_random_fn = @extern(?*const fn () callconv(.c) f64, .{ .name = "if_math_random", .linkage = .weak });
fn optRandomFn() ?*const fn () callconv(.c) f64 {
    const f = if_math_random_fn orelse return null;
    if (@intFromPtr(f) == 0) return null;
    return f;
}
threadlocal var opt_tls_depth: u32 = 0;
threadlocal var opt_tls_overflow: u32 = 0;
pub const IrOpInfo = extern struct {
    supported: u32 = 0,
    need: i32 = -1,
    delta: i32 = -1,
    arg_kind: u32 = 0,
    deopt_reason: u32 = 0,
    spec_cap: u32 = 0,
};

fn optDepthState() ?OptDepthState {
    const f = if_jit_depth_state_fn orelse return null;
    if (@intFromPtr(f) == 0) return null;
    var st: OptDepthState = .{};
    f(&st);
    if (st.depth == null or st.overflow == null) return null;
    if (st.limit == 0 or st.limit > 1048576 or st.depth.? == st.overflow.?) return null;
    if (@intFromPtr(st.depth.?) % 4 != 0 or @intFromPtr(st.overflow.?) % 4 != 0) return null;
    return st;
}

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
    return sgn * (1.0 + fr / 1024.0) * pow(2.0, @floatFromInt(e - 15));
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
        else => null,
    };
}
const ND_CONST: c_int = 100;
const ND_ARG: c_int = 101;
const ND_PHI: c_int = 102;
const ND_CALL: c_int = 104;

pub const OptStats = extern struct {
    ir_instrs: usize = 0,
    ssa_nodes: usize = 0,
    nodes_after: usize = 0,
    folded: usize = 0,
    algebraic: usize = 0,
    cse_merged: usize = 0,
    dce_removed: usize = 0,
    licm_hoisted: usize = 0,
    spills: usize = 0,
    regs_used: usize = 0,
    code_bytes: usize = 0,
    deopt_entries: usize = 0,
    blocks: usize = 0,
};

const Node = struct {
    op: c_int = 0,
    a: i32 = -1,
    b: i32 = -1,
    imm: f64 = 0,
    arg: i32 = -1,
    block: i32 = -1,
    alias: i32 = -1,
    live: bool = false,
    reg: i32 = -1,
    slot: i32 = -1,
    def_pos: i32 = 0,
    end_pos: i32 = 0,
    hash_next: i32 = -1,
    range_lo: f64 = -@as(f64, @bitCast(@as(u64, 0x7ff0000000000000))),
    range_hi: f64 = @as(f64, @bitCast(@as(u64, 0x7ff0000000000000))),
    may_nan: bool = true,
    is_int32: bool = false,
    phi_ops: ?[*]i32 = null,
    phi_nops: usize = 0,
    moved: bool = false,
};

const Block = struct {
    start_pc: usize = 0,
    end_pc: usize = 0,
    term_op: c_int = -1,
    term_target: i32 = -1,
    term_value: i32 = -1,
    call_argc: usize = 0,
    call_args: ?[*]i32 = null,
    call_result: i32 = -1,
    preds: ?[*]i32 = null,
    npreds: usize = 0,
    succs: [2]i32 = .{ -1, -1 },
    nsucc: usize = 0,
    entry_depth: i32 = -1,
    exit_depth: i32 = -1,
    entry_locals: ?[*]i32 = null,
    entry_stack: ?[*]i32 = null,
    exit_locals: ?[*]i32 = null,
    exit_stack: ?[*]i32 = null,
    phi_locals: ?[*]i32 = null,
    phi_stack: ?[*]i32 = null,
    has_phis: bool = false,
    simulated: bool = false,
    idom: i32 = -1,
    dom_tin: i32 = -1,
    dom_tout: i32 = -1,
    has_live_nodes: bool = false,
    node_ids: ?[*]i32 = null,
    nnodes: usize = 0,
    capnodes: usize = 0,
    code_off: usize = 0,
    osr_off: usize = 0,
    has_osr: bool = false,
    start_pos: i32 = 0,
    term_pos: i32 = 0,
};

const Ctx = struct {
    prog: *const abi.BcProgram,
    nargs: c_int = 0,
    nlocals: c_int = 0,
    stackcap: c_int = 0,
    callcap: c_int = 0,
    nodes: ?[*]Node = null,
    nnodes: usize = 0,
    capnodes: usize = 0,
    blocks: ?[*]Block = null,
    nblocks: usize = 0,
    pc_block: ?[*]i32 = null,
    hash: [4096]i32 = @splat(-1),
    dom_valid: bool = false,
    const0: i32 = -1,
    arg_nodes: [256]i32 = @splat(-1),
    stats: OptStats = .{},
    err: c_int = abi.OK,
    nslots: usize = 0,
    max_phis: usize = 0,
    declared_max_stack: c_int = 0,
    osr_omitted: usize = 0,
};

fn growNodes(ctx: *Ctx) bool {
    if (ctx.nnodes < ctx.capnodes) return true;
    const ncap: usize = if (ctx.capnodes != 0) ctx.capnodes * 2 else 64;
    const raw = c.realloc(ctx.nodes, ncap * @sizeOf(Node)) orelse return false;
    ctx.nodes = @ptrCast(@alignCast(raw));
    ctx.capnodes = ncap;
    return true;
}

fn newNode(ctx: *Ctx, op: c_int, block: i32) i32 {
    if (ctx.nnodes >= 2097152) {
        ctx.err = abi.ERR_UNSUPPORTED;
        return -1;
    }
    if (!growNodes(ctx)) {
        ctx.err = abi.ERR_OOM;
        return -1;
    }
    const id: i32 = @intCast(ctx.nnodes);
    ctx.nodes.?[ctx.nnodes] = .{ .op = op, .block = block };
    ctx.nnodes += 1;
    if (block >= 0 and op != ND_PHI) {
        const blk = &ctx.blocks.?[@intCast(block)];
        if (blk.nnodes == blk.capnodes) {
            const ncap: usize = if (blk.capnodes != 0) blk.capnodes * 2 else 16;
            const raw = c.realloc(blk.node_ids, ncap * @sizeOf(i32)) orelse {
                ctx.err = abi.ERR_OOM;
                return id;
            };
            blk.node_ids = @ptrCast(@alignCast(raw));
            blk.capnodes = ncap;
        }
        blk.node_ids.?[blk.nnodes] = id;
        blk.nnodes += 1;
    }
    return id;
}

fn resolve(ctx: *Ctx, id: i32) i32 {
    var cur = id;
    var guard: usize = 0;
    while (cur >= 0 and @as(usize, @intCast(cur)) < ctx.nnodes and ctx.nodes.?[@intCast(cur)].alias >= 0) {
        cur = ctx.nodes.?[@intCast(cur)].alias;
        guard += 1;
        if (guard > ctx.nnodes) return -1;
    }
    if (cur >= 0 and @as(usize, @intCast(cur)) >= ctx.nnodes) return -1;
    if (cur >= 0 and id >= 0 and @as(usize, @intCast(id)) < ctx.nnodes) {
        var walk = id;
        var steps: usize = 0;
        while (walk != cur and steps <= ctx.nnodes) : (steps += 1) {
            const nxt = ctx.nodes.?[@intCast(walk)].alias;
            if (nxt < 0) break;
            ctx.nodes.?[@intCast(walk)].alias = cur;
            walk = nxt;
        }
    }
    return cur;
}

fn dominates(ctx: *Ctx, anc: i32, blk: i32) bool {
    if (anc < 0) return true;
    if (blk < 0) return false;
    if (@as(usize, @intCast(anc)) >= ctx.nblocks or @as(usize, @intCast(blk)) >= ctx.nblocks) return false;
    if (ctx.dom_valid) {
        const a = &ctx.blocks.?[@intCast(anc)];
        const b = &ctx.blocks.?[@intCast(blk)];
        if (a.dom_tin < 0 or b.dom_tin < 0) return false;
        return a.dom_tin <= b.dom_tin and b.dom_tout <= a.dom_tout;
    }
    var cur = blk;
    var guard: usize = 0;
    while (cur >= 0 and guard <= ctx.nblocks + 1) : (guard += 1) {
        if (cur == anc) return true;
        const idom = ctx.blocks.?[@intCast(cur)].idom;
        if (idom == cur) break;
        cur = idom;
    }
    return false;
}

fn hashKey(op: c_int, a: i32, b: i32, imm: f64) usize {
    var h: u64 = @as(u64, @intCast(op + 7)) *% 0x9e3779b97f4a7c15;
    h ^= @as(u64, @bitCast(@as(i64, a + 3))) *% 0xbf58476d1ce4e5b9;
    h ^= @as(u64, @bitCast(@as(i64, b + 5))) *% 0x94d049bb133111eb;
    h ^= @as(u64, @bitCast(imm));
    h ^= h >> 29;
    return @intCast(h & 4095);
}

fn hashInsert(ctx: *Ctx, id: i32) void {
    const n = &ctx.nodes.?[@intCast(id)];
    const h = hashKey(n.op, n.a, n.b, n.imm);
    n.hash_next = ctx.hash[h];
    ctx.hash[h] = id;
}

fn makeConst(ctx: *Ctx, v: f64) i32 {
    const h = hashKey(ND_CONST, -1, -1, v);
    var cur = ctx.hash[h];
    var scan: usize = 0;
    while (cur >= 0 and scan < 64) : (scan += 1) {
        const n = &ctx.nodes.?[@intCast(cur)];
        if (n.op == ND_CONST and @as(u64, @bitCast(n.imm)) == @as(u64, @bitCast(v))) return cur;
        cur = n.hash_next;
    }
    const id = newNode(ctx, ND_CONST, -1);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].imm = v;
    ctx.nodes.?[@intCast(id)].range_lo = v;
    ctx.nodes.?[@intCast(id)].range_hi = v;
    ctx.nodes.?[@intCast(id)].may_nan = v != v;
    ctx.nodes.?[@intCast(id)].is_int32 = v == @trunc(v) and v >= -2147483648.0 and v <= 2147483647.0;
    hashInsert(ctx, id);
    return id;
}

fn makeArg(ctx: *Ctx, idx: c_int) i32 {
    if (idx < 0 or idx >= 256) {
        ctx.err = abi.ERR_INVALID;
        return -1;
    }
    if (ctx.arg_nodes[@intCast(idx)] >= 0) return ctx.arg_nodes[@intCast(idx)];
    const id = newNode(ctx, ND_ARG, -1);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].arg = idx;
    ctx.nodes.?[@intCast(id)].may_nan = true;
    ctx.arg_nodes[@intCast(idx)] = id;
    return id;
}

fn isConst(ctx: *Ctx, id: i32, v: f64) bool {
    if (id < 0 or @as(usize, @intCast(id)) >= ctx.nnodes) return false;
    const n = &ctx.nodes.?[@intCast(id)];
    return n.op == ND_CONST and n.imm == v;
}

fn evalBinop(op: c_int, a: f64, b: f64) f64 {
    return switch (op) {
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
}

fn makeBinop(ctx: *Ctx, op: c_int, a_in: i32, b_in: i32, block: i32) i32 {
    var a = resolve(ctx, a_in);
    var b = resolve(ctx, b_in);
    if (a < 0 or b < 0) {
        if (ctx.err == abi.OK) ctx.err = abi.ERR_INVALID;
        return -1;
    }
    const na = &ctx.nodes.?[@intCast(a)];
    const nb = &ctx.nodes.?[@intCast(b)];
    if (na.op == ND_CONST and nb.op == ND_CONST) {
        ctx.stats.folded +|= 1;
        return makeConst(ctx, evalBinop(op, na.imm, nb.imm));
    }
    if (op == OP_LT or op == OP_LE or op == OP_GT or op == OP_GE or op == OP_EQ or op == OP_NE) {
        const alo = na.range_lo;
        const ahi = na.range_hi;
        const blo = nb.range_lo;
        const bhi = nb.range_hi;
        const finite = alo == alo and ahi == ahi and blo == blo and bhi == bhi and !na.may_nan and !nb.may_nan;
        if (finite) {
            var known: ?f64 = null;
            if (ahi < blo) {
                known = if (op == OP_LT or op == OP_LE or op == OP_NE) 1.0 else 0.0;
            } else if (bhi < alo) {
                known = if (op == OP_GT or op == OP_GE or op == OP_NE) 1.0 else 0.0;
            } else if (alo == ahi and blo == bhi and alo == blo) {
                known = if (op == OP_LE or op == OP_GE or op == OP_EQ) 1.0 else 0.0;
            }
            if (known) |kv| {
                ctx.stats.folded +|= 1;
                return makeConst(ctx, kv);
            }
        }
    }
    if (op == OP_DIV and nb.op == ND_CONST and nb.imm != 0) {
        const bits: u64 = @bitCast(nb.imm);
        const exp_bits: u64 = (bits >> 52) & 0x7ff;
        const mant: u64 = bits & 0xfffffffffffff;
        if (mant == 0 and exp_bits > 64 and exp_bits < 1983) {
            const recip: f64 = @bitCast((bits & 0x8000000000000000) | ((2046 - exp_bits) << 52));
            ctx.stats.algebraic +|= 1;
            return makeBinop(ctx, OP_MUL, a, makeConst(ctx, recip), block);
        }
    }
    if (op == OP_MUL and isConst(ctx, b, 1.0)) {
        ctx.stats.algebraic +|= 1;
        return a;
    }
    if (op == OP_MUL and isConst(ctx, a, 1.0)) {
        ctx.stats.algebraic +|= 1;
        return b;
    }
    if (op == OP_DIV and isConst(ctx, b, 1.0)) {
        ctx.stats.algebraic +|= 1;
        return a;
    }
    if (op == OP_SUB and isConst(ctx, b, 0.0) and @as(u64, @bitCast(ctx.nodes.?[@intCast(b)].imm)) == 0) {
        ctx.stats.algebraic +|= 1;
        return a;
    }
    if (op == OP_MUL and (isConst(ctx, a, -1.0) or isConst(ctx, b, -1.0))) {
        ctx.stats.algebraic +|= 1;
        return makeNeg(ctx, if (isConst(ctx, a, -1.0)) b else a, block);
    }
    if (op == OP_DIV and isConst(ctx, b, -1.0)) {
        ctx.stats.algebraic +|= 1;
        return makeNeg(ctx, a, block);
    }
    if (op == OP_MUL and (isConst(ctx, a, 2.0) or isConst(ctx, b, 2.0))) {
        ctx.stats.algebraic +|= 1;
        const x = if (isConst(ctx, a, 2.0)) b else a;
        return makeBinop(ctx, OP_ADD, x, x, block);
    }
    if (op == OP_MUL and (isConst(ctx, a, 4.0) or isConst(ctx, b, 4.0))) {
        ctx.stats.algebraic +|= 1;
        const x = if (isConst(ctx, a, 4.0)) b else a;
        const x2 = makeBinop(ctx, OP_ADD, x, x, block);
        return makeBinop(ctx, OP_ADD, x2, x2, block);
    }
    if (op == OP_MUL and (isConst(ctx, a, 8.0) or isConst(ctx, b, 8.0))) {
        ctx.stats.algebraic +|= 1;
        const x = if (isConst(ctx, a, 8.0)) b else a;
        const x2 = makeBinop(ctx, OP_ADD, x, x, block);
        const x4 = makeBinop(ctx, OP_ADD, x2, x2, block);
        return makeBinop(ctx, OP_ADD, x4, x4, block);
    }
    // x*k for k in 3,5,6,9,10 via exact doublings + one add: the exact
    // value k*x is rounded once, identical to the multiplication.
    if (op == OP_MUL) {
        const kv: f64 = if (ctx.nodes.?[@intCast(b)].op == ND_CONST) ctx.nodes.?[@intCast(b)].imm else if (ctx.nodes.?[@intCast(a)].op == ND_CONST) ctx.nodes.?[@intCast(a)].imm else 0;
        if (kv == 3.0 or kv == 5.0 or kv == 6.0 or kv == 9.0 or kv == 10.0) {
            const x = if (ctx.nodes.?[@intCast(b)].op == ND_CONST and ctx.nodes.?[@intCast(b)].imm == kv) a else b;
            const x2 = makeBinop(ctx, OP_ADD, x, x, block);
            ctx.stats.algebraic +|= 1;
            if (kv == 3.0) return makeBinop(ctx, OP_ADD, x2, x, block);
            const x4 = makeBinop(ctx, OP_ADD, x2, x2, block);
            if (kv == 5.0) return makeBinop(ctx, OP_ADD, x4, x, block);
            if (kv == 6.0) return makeBinop(ctx, OP_ADD, x4, x2, block);
            const x8 = makeBinop(ctx, OP_ADD, x4, x4, block);
            if (kv == 9.0) return makeBinop(ctx, OP_ADD, x8, x, block);
            return makeBinop(ctx, OP_ADD, x8, x2, block);
        }
    }
    if (op == OP_MOD) {
        const na2 = &ctx.nodes.?[@intCast(a)];
        const nb2 = &ctx.nodes.?[@intCast(b)];
        const inf2 = infConst();
        const a_finite = !na2.may_nan and na2.range_lo > -inf2 and na2.range_hi < inf2;
        if (a_finite and na2.is_int32 and nb2.op == ND_CONST and (nb2.imm == 1.0 or nb2.imm == -1.0)) {
            ctx.stats.algebraic +|= 1;
            return makeBinop(ctx, OP_MUL, a, makeConst(ctx, 0.0), block);
        }
        if (a_finite and !nb2.may_nan) {
            const m: f64 = if (nb2.range_lo > 0) nb2.range_lo else if (nb2.range_hi < 0) -nb2.range_hi else 0;
            if (m > 0 and na2.range_lo > -m and na2.range_hi < m) {
                ctx.stats.algebraic +|= 1;
                return a;
            }
        }
    }
    if (a == b and (op == OP_DIV or op == OP_MOD)) {
        const lo = ctx.nodes.?[@intCast(a)].range_lo;
        const hi = ctx.nodes.?[@intCast(a)].range_hi;
        const inf = @as(f64, @bitCast(@as(u64, 0x7ff0000000000000)));
        if (!ctx.nodes.?[@intCast(a)].may_nan and lo == lo and hi == hi and lo > -inf and hi < inf and (lo > 0 or hi < 0)) {
            ctx.stats.algebraic +|= 1;
            if (op == OP_DIV) return makeConst(ctx, 1.0);
            return makeConst(ctx, if (lo > 0) 0.0 else -0.0);
        }
    }
    if ((op == OP_LT or op == OP_GT) and a == b) {
        ctx.stats.algebraic +|= 1;
        return makeConst(ctx, 0.0);
    }
    if (a == b and (op == OP_EQ or op == OP_NE or op == OP_LE or op == OP_GE or op == OP_SUB)) {
        const lo = ctx.nodes.?[@intCast(a)].range_lo;
        const hi = ctx.nodes.?[@intCast(a)].range_hi;
        const inf = @as(f64, @bitCast(@as(u64, 0x7ff0000000000000)));
        if (!ctx.nodes.?[@intCast(a)].may_nan and lo == lo and hi == hi and lo > -inf and hi < inf) {
            ctx.stats.algebraic +|= 1;
            return makeConst(ctx, if (op == OP_NE or op == OP_SUB) 0.0 else 1.0);
        }
    }
    if (op == OP_GT) {
        ctx.stats.algebraic +|= 1;
        return makeBinop(ctx, OP_LT, b, a, block);
    }
    if (op == OP_GE) {
        ctx.stats.algebraic +|= 1;
        return makeBinop(ctx, OP_LE, b, a, block);
    }
    if (op == OP_ADD and ctx.nodes.?[@intCast(b)].op == OP_NEG) {
        ctx.stats.algebraic +|= 1;
        return makeBinop(ctx, OP_SUB, a, ctx.nodes.?[@intCast(b)].a, block);
    }
    if (op == OP_ADD and ctx.nodes.?[@intCast(a)].op == OP_NEG) {
        ctx.stats.algebraic +|= 1;
        return makeBinop(ctx, OP_SUB, b, ctx.nodes.?[@intCast(a)].a, block);
    }
    if (op == OP_SUB and ctx.nodes.?[@intCast(b)].op == OP_NEG) {
        ctx.stats.algebraic +|= 1;
        return makeBinop(ctx, OP_ADD, a, ctx.nodes.?[@intCast(b)].a, block);
    }
    if (op == OP_ADD or op == OP_MUL or op == OP_EQ or op == OP_NE) {
        if (b < a) {
            const t = a;
            a = b;
            b = t;
        }
    }
    const h = hashKey(op, a, b, 0);
    var cur = ctx.hash[h];
    var scan: usize = 0;
    while (cur >= 0 and scan < 64) : (scan += 1) {
        const n = &ctx.nodes.?[@intCast(cur)];
        if (n.op == op and n.a == a and n.b == b and n.alias < 0) {
            if (n.block == block or dominates(ctx, n.block, block)) {
                ctx.stats.cse_merged +|= 1;
                return cur;
            }
        }
        cur = n.hash_next;
    }
    const id = newNode(ctx, op, block);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].a = a;
    ctx.nodes.?[@intCast(id)].b = b;
    {
        const ra = &ctx.nodes.?[@intCast(a)];
        const rb = &ctx.nodes.?[@intCast(b)];
        var lo: f64 = -@as(f64, @bitCast(@as(u64, 0x7ff0000000000000)));
        var hi: f64 = @as(f64, @bitCast(@as(u64, 0x7ff0000000000000)));
        switch (op) {
            OP_ADD => { lo = ra.range_lo + rb.range_lo; hi = ra.range_hi + rb.range_hi; },
            OP_SUB => { lo = ra.range_lo - rb.range_hi; hi = ra.range_hi - rb.range_lo; },
            OP_MUL => {
                const p1 = ra.range_lo * rb.range_lo;
                const p2 = ra.range_lo * rb.range_hi;
                const p3 = ra.range_hi * rb.range_lo;
                const p4 = ra.range_hi * rb.range_hi;
                lo = @min(@min(p1, p2), @min(p3, p4));
                hi = @max(@max(p1, p2), @max(p3, p4));
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => { lo = 0; hi = 1; },
            OP_DIV => {
                if (!rb.may_nan and (rb.range_lo > 0 or rb.range_hi < 0)) {
                    const q1 = ra.range_lo / rb.range_lo;
                    const q2 = ra.range_lo / rb.range_hi;
                    const q3 = ra.range_hi / rb.range_lo;
                    const q4 = ra.range_hi / rb.range_hi;
                    lo = @min(@min(q1, q2), @min(q3, q4));
                    hi = @max(@max(q1, q2), @max(q3, q4));
                }
            },
            OP_MOD => {
                const m = @max(@abs(rb.range_lo), @abs(rb.range_hi));
                if (m == m and m > 0) {
                    lo = if (ra.range_lo >= 0) 0 else -m;
                    hi = if (ra.range_hi <= 0) 0 else m;
                }
            },
            else => {},
        }
        if (lo != lo) lo = -@as(f64, @bitCast(@as(u64, 0x7ff0000000000000)));
        if (hi != hi) hi = @as(f64, @bitCast(@as(u64, 0x7ff0000000000000)));
        ctx.nodes.?[@intCast(id)].range_lo = lo;
        ctx.nodes.?[@intCast(id)].range_hi = hi;
        ctx.nodes.?[@intCast(id)].may_nan = switch (op) {
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => false,
            OP_DIV => ra.may_nan or rb.may_nan or (rb.range_lo <= 0 and rb.range_hi >= 0) or
                (ra.range_lo == -infConst() or ra.range_hi == infConst()),
            OP_MOD => ra.may_nan or rb.may_nan or (rb.range_lo <= 0 and rb.range_hi >= 0) or
                ra.range_lo == -infConst() or ra.range_hi == infConst(),
            OP_MUL => ra.may_nan or rb.may_nan or
                ((ra.range_lo == 0 and ra.range_hi == 0) and (rb.range_lo == -infConst() or rb.range_hi == infConst())) or
                ((rb.range_lo == 0 and rb.range_hi == 0) and (ra.range_lo == -infConst() or ra.range_hi == infConst())) or
                ra.range_lo == -infConst() or ra.range_hi == infConst() or rb.range_lo == -infConst() or rb.range_hi == infConst(),
            OP_ADD => ra.may_nan or rb.may_nan or
                (ra.range_hi == infConst() and rb.range_lo == -infConst()) or
                (ra.range_lo == -infConst() and rb.range_hi == infConst()),
            OP_SUB => ra.may_nan or rb.may_nan or
                (ra.range_hi == infConst() and rb.range_hi == infConst()) or
                (ra.range_lo == -infConst() and rb.range_lo == -infConst()),
            else => ra.may_nan or rb.may_nan,
        };
        if (op == OP_MUL) {
            const p1 = ra.range_lo * rb.range_lo;
            const p2 = ra.range_lo * rb.range_hi;
            const p3 = ra.range_hi * rb.range_lo;
            const p4 = ra.range_hi * rb.range_hi;
            if (p1 != p1 or p2 != p2 or p3 != p3 or p4 != p4) {
                ctx.nodes.?[@intCast(id)].range_lo = -infConst();
                ctx.nodes.?[@intCast(id)].range_hi = infConst();
            }
        }
        ctx.nodes.?[@intCast(id)].is_int32 = switch (op) {
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => true,
            OP_ADD, OP_SUB, OP_MUL => ra.is_int32 and rb.is_int32 and !ctx.nodes.?[@intCast(id)].may_nan and
                ctx.nodes.?[@intCast(id)].range_lo >= -2147483648.0 and ctx.nodes.?[@intCast(id)].range_hi <= 2147483647.0,
            OP_MOD => ra.is_int32 and rb.is_int32 and !ctx.nodes.?[@intCast(id)].may_nan,
            else => false,
        };
    }
    hashInsert(ctx, id);
    return id;
}

fn infConst() f64 {
    return @bitCast(@as(u64, 0x7ff0000000000000));
}

fn makeNeg(ctx: *Ctx, a_in: i32, block: i32) i32 {
    const a = resolve(ctx, a_in);
    if (a < 0) {
        if (ctx.err == abi.OK) ctx.err = abi.ERR_INVALID;
        return -1;
    }
    const na = &ctx.nodes.?[@intCast(a)];
    if (na.op == ND_CONST) {
        ctx.stats.folded +|= 1;
        return makeConst(ctx, -na.imm);
    }
    if (na.op == OP_NEG) {
        ctx.stats.algebraic +|= 1;
        return resolve(ctx, na.a);
    }
    const h = hashKey(OP_NEG, a, -1, 0);
    var cur = ctx.hash[h];
    var scan: usize = 0;
    while (cur >= 0 and scan < 64) : (scan += 1) {
        const n = &ctx.nodes.?[@intCast(cur)];
        if (n.op == OP_NEG and n.a == a and n.alias < 0) {
            if (n.block == block or dominates(ctx, n.block, block)) {
                ctx.stats.cse_merged +|= 1;
                return cur;
            }
        }
        cur = n.hash_next;
    }
    const id = newNode(ctx, OP_NEG, block);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].a = a;
    ctx.nodes.?[@intCast(id)].range_lo = -ctx.nodes.?[@intCast(a)].range_hi;
    ctx.nodes.?[@intCast(id)].range_hi = -ctx.nodes.?[@intCast(a)].range_lo;
    ctx.nodes.?[@intCast(id)].may_nan = ctx.nodes.?[@intCast(a)].may_nan;
    ctx.nodes.?[@intCast(id)].is_int32 = ctx.nodes.?[@intCast(a)].is_int32 and ctx.nodes.?[@intCast(a)].range_lo > -2147483648.0;
    hashInsert(ctx, id);
    return id;
}

fn makeSqrt(ctx: *Ctx, a_in: i32, block: i32) i32 {
    const a = resolve(ctx, a_in);
    if (a < 0) {
        if (ctx.err == abi.OK) ctx.err = abi.ERR_INVALID;
        return -1;
    }
    const na = &ctx.nodes.?[@intCast(a)];
    if (na.op == ND_CONST) {
        ctx.stats.folded +|= 1;
        return makeConst(ctx, @sqrt(na.imm));
    }
    const h = hashKey(OP_SQRT, a, -1, 0);
    var cur = ctx.hash[h];
    var scan: usize = 0;
    while (cur >= 0 and scan < 64) : (scan += 1) {
        const n = &ctx.nodes.?[@intCast(cur)];
        if (n.op == OP_SQRT and n.a == a and n.alias < 0) {
            if (n.block == block or dominates(ctx, n.block, block)) {
                ctx.stats.cse_merged +|= 1;
                return cur;
            }
        }
        cur = n.hash_next;
    }
    const id = newNode(ctx, OP_SQRT, block);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].a = a;
    const alo = ctx.nodes.?[@intCast(a)].range_lo;
    const ahi = ctx.nodes.?[@intCast(a)].range_hi;
    ctx.nodes.?[@intCast(id)].range_lo = if (alo > 0) @sqrt(alo) else 0;
    ctx.nodes.?[@intCast(id)].range_hi = if (ahi > 0) @sqrt(ahi) else if (ahi == 0) 0 else infConst();
    ctx.nodes.?[@intCast(id)].may_nan = ctx.nodes.?[@intCast(a)].may_nan or alo < 0;
    hashInsert(ctx, id);
    return id;
}

fn makeMath1(ctx: *Ctx, kind: c_int, a_in: i32, block: i32) i32 {
    const a = resolve(ctx, a_in);
    if (a < 0) {
        if (ctx.err == abi.OK) ctx.err = abi.ERR_INVALID;
        return -1;
    }
    const na = &ctx.nodes.?[@intCast(a)];
    if (na.op == ND_CONST) {
        ctx.stats.folded +|= 1;
        return makeConst(ctx, math1Fn(kind).?(na.imm));
    }
    const h = hashKey(OP_MATH1, a, kind, 0);
    var cur = ctx.hash[h];
    var scan: usize = 0;
    while (cur >= 0 and scan < 64) : (scan += 1) {
        const n = &ctx.nodes.?[@intCast(cur)];
        if (n.op == OP_MATH1 and n.a == a and n.arg == kind and n.alias < 0) {
            if (n.block == block or dominates(ctx, n.block, block)) {
                ctx.stats.cse_merged +|= 1;
                return cur;
            }
        }
        cur = n.hash_next;
    }
    const id = newNode(ctx, OP_MATH1, block);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].a = a;
    ctx.nodes.?[@intCast(id)].arg = kind;
    {
        const alo = ctx.nodes.?[@intCast(a)].range_lo;
        const ahi = ctx.nodes.?[@intCast(a)].range_hi;
        const anan = ctx.nodes.?[@intCast(a)].may_nan;
        var lo: f64 = -infConst();
        var hi: f64 = infConst();
        var nan = anan;
        switch (kind) {
            0, 1 => { lo = -1; hi = 1; nan = anan or alo == -infConst() or ahi == infConst(); },
            2 => { nan = anan or alo == -infConst() or ahi == infConst(); },
            3 => { lo = -1.5707963267948966; hi = 1.5707963267948966; nan = anan or alo < -1 or ahi > 1; },
            4 => { lo = 0; hi = 3.141592653589793; nan = anan or alo < -1 or ahi > 1; },
            5 => { lo = -1.5707963267948966; hi = 1.5707963267948966; },
            6, 7 => { if (kind == 7) { lo = 1; } nan = anan; },
            8 => { lo = -1; hi = 1; },
            9 => {},
            10 => { lo = 0; nan = anan or alo < 1; },
            11 => { nan = anan or alo <= -1 or ahi >= 1; },
            12 => { lo = 0; },
            13 => { lo = -1; },
            14, 15, 16 => { nan = anan or alo < 0; },
            17 => { lo = -infConst(); nan = anan or alo < -1; },
            18 => {},
            19 => { lo = 0; hi = 32; nan = false; },
            20 => { lo = if (alo < -3.4028235e38) -infConst() else alo - @abs(alo) * 1.1920928955078125e-7 - 1.0e-45; hi = if (ahi > 3.4028235e38) infConst() else ahi + @abs(ahi) * 1.1920928955078125e-7 + 1.0e-45; },
            21 => { lo = if (alo < -65504.0) -infConst() else alo - @abs(alo) * 9.765625e-4 - 6.0e-8; hi = if (ahi > 65504.0) infConst() else ahi + @abs(ahi) * 9.765625e-4 + 6.0e-8; },
            else => {},
        }
        ctx.nodes.?[@intCast(id)].range_lo = lo;
        ctx.nodes.?[@intCast(id)].range_hi = hi;
        ctx.nodes.?[@intCast(id)].may_nan = nan;
        ctx.nodes.?[@intCast(id)].is_int32 = kind == 19;
    }
    hashInsert(ctx, id);
    return id;
}

fn makeMath2(ctx: *Ctx, kind: c_int, a_in: i32, b_in: i32, block: i32) i32 {
    const a = resolve(ctx, a_in);
    const b = resolve(ctx, b_in);
    if (a < 0 or b < 0) {
        if (ctx.err == abi.OK) ctx.err = abi.ERR_INVALID;
        return -1;
    }
    const na = &ctx.nodes.?[@intCast(a)];
    const nb = &ctx.nodes.?[@intCast(b)];
    if (na.op == ND_CONST and nb.op == ND_CONST) {
        ctx.stats.folded +|= 1;
        return makeConst(ctx, math2Fn(kind).?(na.imm, nb.imm));
    }
    if (kind == 0 and nb.op == ND_CONST) {
        if (nb.imm == 0) {
            ctx.stats.algebraic +|= 1;
            return makeConst(ctx, 1.0);
        }
        if (nb.imm == 1) {
            ctx.stats.algebraic +|= 1;
            return a;
        }
        if (nb.imm == 2) {
            ctx.stats.algebraic +|= 1;
            return makeBinop(ctx, OP_MUL, a, a, block);
        }
    }
    if (kind == 3 and ((na.op == ND_CONST and na.imm == 0) or (nb.op == ND_CONST and nb.imm == 0))) {
        const zero_node = if (na.op == ND_CONST and na.imm == 0) na else nb;
        const other = if (na.op == ND_CONST and na.imm == 0) nb else na;
        if (@as(u64, @bitCast(zero_node.imm)) == 0 and other.range_lo > 0) {
            ctx.stats.algebraic +|= 1;
            return makeConst(ctx, 0.0);
        }
    }
    if (kind == 3 and na.is_int32 and nb.is_int32 and !na.may_nan and !nb.may_nan) {
        const p1 = na.range_lo * nb.range_lo;
        const p2 = na.range_lo * nb.range_hi;
        const p3 = na.range_hi * nb.range_lo;
        const p4 = na.range_hi * nb.range_hi;
        const plo = @min(@min(p1, p2), @min(p3, p4));
        const phi = @max(@max(p1, p2), @max(p3, p4));
        if (plo >= -2147483648.0 and phi <= 2147483647.0) {
            ctx.stats.algebraic +|= 1;
            return makeBinop(ctx, OP_MUL, a, b, block);
        }
    }
    const h = hashKey(OP_MATH2, a, b, @floatFromInt(kind));
    var cur = ctx.hash[h];
    var scan: usize = 0;
    while (cur >= 0 and scan < 64) : (scan += 1) {
        const n = &ctx.nodes.?[@intCast(cur)];
        if (n.op == OP_MATH2 and n.a == a and n.b == b and n.arg == kind and n.alias < 0) {
            if (n.block == block or dominates(ctx, n.block, block)) {
                ctx.stats.cse_merged +|= 1;
                return cur;
            }
        }
        cur = n.hash_next;
    }
    const id = newNode(ctx, OP_MATH2, block);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].a = a;
    ctx.nodes.?[@intCast(id)].b = b;
    ctx.nodes.?[@intCast(id)].arg = kind;
    {
        const anan = ctx.nodes.?[@intCast(a)].may_nan;
        const bnan = ctx.nodes.?[@intCast(b)].may_nan;
        var lo: f64 = -infConst();
        var hi: f64 = infConst();
        var nan = anan or bnan;
        switch (kind) {
            1 => { lo = -3.141592653589793; hi = 3.141592653589793; nan = anan or bnan; },
            2 => { lo = 0; },
            3 => { lo = -2147483648.0; hi = 2147483647.0; nan = false; },
            else => { nan = true; },
        }
        ctx.nodes.?[@intCast(id)].range_lo = lo;
        ctx.nodes.?[@intCast(id)].range_hi = hi;
        ctx.nodes.?[@intCast(id)].may_nan = nan;
        ctx.nodes.?[@intCast(id)].is_int32 = kind == 3;
    }
    hashInsert(ctx, id);
    return id;
}

fn makeRandom(ctx: *Ctx, block: i32) i32 {
    const id = newNode(ctx, OP_RANDOM, block);
    if (id < 0) return id;
    ctx.nodes.?[@intCast(id)].range_lo = 0;
    ctx.nodes.?[@intCast(id)].range_hi = 1.0 - 1.0 / 9007199254740992.0;
    ctx.nodes.?[@intCast(id)].may_nan = false;
    return id;
}

fn allocI32(n: usize) ?[*]i32 {
    const raw = c.calloc(if (n == 0) 1 else n, @sizeOf(i32)) orelse return null;
    return @ptrCast(@alignCast(raw));
}

fn validateProg(ctx: *Ctx, arch: c_int) c_int {
    const p = ctx.prog;
    const instrs = p.instrs orelse return abi.ERR_INVALID;
    if (p.len == 0 or p.len > 100000) return abi.ERR_INVALID;
    if (p.nargs < 0 or p.nargs > 256) return abi.ERR_INVALID;
    if (p.nlocals < 0 or p.nlocals > 1024) return abi.ERR_INVALID;
    if (p.max_stack < 0 or p.max_stack > 4095) return abi.ERR_INVALID;
    var maxargc: c_int = 0;
    var depth_checked = false;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        const in = instrs[i];
        switch (in.op) {
            OP_CONST, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_NEG, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_RET, OP_POP, OP_DUP => {},
            OP_MOD => {
                if ((arch == 3 or arch == 4 or arch == 5) and @intFromPtr(&fmod) > 0xffffffff) return abi.ERR_UNSUPPORTED;
            },
            OP_SQRT => {},
            OP_MATH1 => {
                const f = math1Fn(in.arg) orelse return abi.ERR_UNSUPPORTED;
                if ((arch == 3 or arch == 4 or arch == 5) and @intFromPtr(f) > 0xffffffff) return abi.ERR_UNSUPPORTED;
            },
            OP_MATH2 => {
                const f = math2Fn(in.arg) orelse return abi.ERR_UNSUPPORTED;
                if ((arch == 3 or arch == 4 or arch == 5) and @intFromPtr(f) > 0xffffffff) return abi.ERR_UNSUPPORTED;
            },
            OP_RANDOM => {
                const f = optRandomFn() orelse return abi.ERR_UNSUPPORTED;
                if ((arch == 3 or arch == 4 or arch == 5) and @intFromPtr(f) > 0xffffffff) return abi.ERR_UNSUPPORTED;
            },
            OP_LOAD_ARG => {
                if (in.arg < 0 or in.arg >= p.nargs) return abi.ERR_INVALID;
            },
            OP_LOAD_LOCAL, OP_STORE_LOCAL => {
                if (in.arg < 0 or in.arg >= p.nlocals) return abi.ERR_INVALID;
            },
            OP_JMP, OP_JZ => {
                if (in.arg < 0 or @as(usize, @intCast(in.arg)) > p.len) return abi.ERR_INVALID;
            },
            OP_CALL_SELF => {
                if (in.arg < 0 or in.arg > 256) return abi.ERR_INVALID;
                if (!depth_checked) {
                    depth_checked = true;
                    const st = optDepthState() orelse return abi.ERR_UNSUPPORTED;
                    if (arch == 3 or arch == 4 or arch == 5) {
                        if (@intFromPtr(st.depth.?) > 0xffffffff or @intFromPtr(st.overflow.?) > 0xffffffff) return abi.ERR_UNSUPPORTED;
                    }
                }
                if (in.arg > maxargc) maxargc = in.arg;
            },
            OP_LOAD_PROP, OP_GUARD_SHAPE, OP_CALL, OP_INT32_CHECK, OP_ALLOC => return abi.ERR_UNSUPPORTED,
            else => return abi.ERR_INVALID,
        }
    }
    ctx.declared_max_stack = p.max_stack;
    ctx.nargs = p.nargs;
    ctx.nlocals = p.nlocals;
    ctx.stackcap = if (p.max_stack < 16) 16 else p.max_stack;
    ctx.callcap = if (maxargc > p.nargs) maxargc else p.nargs;
    if (ctx.callcap < 1) ctx.callcap = 1;
    return abi.OK;
}

fn buildBlocks(ctx: *Ctx) c_int {
    const p = ctx.prog;
    const instrs = p.instrs.?;
    const leader = c.calloc(p.len + 1, 1) orelse return abi.ERR_OOM;
    defer c.free(leader);
    const leaders: [*]u8 = @ptrCast(leader);
    leaders[0] = 1;
    leaders[p.len] = 1;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        const in = instrs[i];
        if (in.op == OP_JMP or in.op == OP_JZ) leaders[@intCast(in.arg)] = 1;
        if (in.op == OP_JMP or in.op == OP_JZ or in.op == OP_RET or in.op == OP_CALL_SELF) {
            if (i + 1 <= p.len) leaders[i + 1] = 1;
        }
    }
    var nb: usize = 0;
    i = 0;
    while (i <= p.len) : (i += 1) {
        if (leaders[i] != 0) nb += 1;
    }
    const raw = c.calloc(nb, @sizeOf(Block)) orelse return abi.ERR_OOM;
    ctx.blocks = @ptrCast(@alignCast(raw));
    ctx.nblocks = nb;
    var init_i: usize = 0;
    while (init_i < nb) : (init_i += 1) ctx.blocks.?[init_i] = .{};
    ctx.pc_block = allocI32(p.len + 1) orelse return abi.ERR_OOM;
    var bi: usize = 0;
    i = 0;
    while (i <= p.len) : (i += 1) {
        ctx.pc_block.?[i] = -1;
        if (leaders[i] != 0) {
            ctx.blocks.?[bi].start_pc = i;
            ctx.pc_block.?[i] = @intCast(bi);
            bi += 1;
        }
    }
    bi = 0;
    while (bi < nb) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        blk.end_pc = if (bi + 1 < nb) ctx.blocks.?[bi + 1].start_pc else p.len;
        if (blk.start_pc >= p.len) {
            blk.term_op = OP_RET;
            blk.end_pc = p.len;
        } else {
            const last = instrs[blk.end_pc - 1];
            if (last.op == OP_JMP or last.op == OP_JZ or last.op == OP_RET or last.op == OP_CALL_SELF) {
                blk.term_op = last.op;
                if (last.op == OP_JMP or last.op == OP_JZ) blk.term_target = last.arg;
            } else {
                blk.term_op = -1;
            }
        }
        if (blk.term_op == OP_JMP) {
            blk.succs[0] = ctx.pc_block.?[@intCast(blk.term_target)];
            blk.nsucc = 1;
        } else if (blk.term_op == OP_JZ) {
            blk.succs[0] = if (blk.end_pc <= p.len) ctx.pc_block.?[blk.end_pc] else -1;
            blk.succs[1] = ctx.pc_block.?[@intCast(blk.term_target)];
            blk.nsucc = 2;
        } else if (blk.term_op == OP_CALL_SELF or blk.term_op == -1) {
            blk.succs[0] = ctx.pc_block.?[blk.end_pc];
            blk.nsucc = 1;
        }
    }
    bi = 0;
    while (bi < nb) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        var s: usize = 0;
        while (s < blk.nsucc) : (s += 1) {
            if (blk.succs[s] >= 0) ctx.blocks.?[@intCast(blk.succs[s])].npreds += 1;
        }
    }
    bi = 0;
    while (bi < nb) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        blk.preds = allocI32(blk.npreds) orelse return abi.ERR_OOM;
        blk.npreds = 0;
    }
    bi = 0;
    while (bi < nb) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        var s: usize = 0;
        while (s < blk.nsucc) : (s += 1) {
            if (blk.succs[s] < 0) continue;
            const succ = &ctx.blocks.?[@intCast(blk.succs[s])];
            succ.preds.?[succ.npreds] = @intCast(bi);
            succ.npreds += 1;
        }
    }
    return abi.OK;
}

fn depthDelta(op: c_int, arg: c_int, need: *i32) i32 {
    need.* = 0;
    return switch (op) {
        OP_CONST, OP_LOAD_ARG, OP_LOAD_LOCAL, OP_DUP, OP_RANDOM => blk: {
            if (op == OP_DUP) need.* = 1;
            break :blk 1;
        },
        OP_STORE_LOCAL, OP_POP, OP_JZ => blk: {
            need.* = 1;
            break :blk -1;
        },
        OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_MATH2 => blk: {
            need.* = 2;
            break :blk -1;
        },
        OP_CALL_SELF => blk: {
            need.* = arg;
            break :blk 1 - arg;
        },
        OP_NEG, OP_SQRT, OP_MATH1 => blk: {
            need.* = 1;
            break :blk 0;
        },
        else => 0,
    };
}

fn analyzeDepths(ctx: *Ctx) c_int {
    const p = ctx.prog;
    const instrs = p.instrs.?;
    const queue = allocI32(ctx.nblocks) orelse return abi.ERR_OOM;
    defer c.free(queue);
    var qh: usize = 0;
    var qt: usize = 0;
    ctx.blocks.?[0].entry_depth = 0;
    queue[qt] = 0;
    qt += 1;
    while (qh < qt) {
        const bi: usize = @intCast(queue[qh]);
        qh += 1;
        const blk = &ctx.blocks.?[bi];
        var depth: i32 = blk.entry_depth;
        var pc = blk.start_pc;
        const last_pc = if (blk.term_op == OP_RET and blk.start_pc >= p.len) blk.start_pc else blk.end_pc;
        while (pc < last_pc) : (pc += 1) {
            const in = instrs[pc];
            var need: i32 = 0;
            const delta = depthDelta(in.op, in.arg, &need);
            if (depth < need) return abi.ERR_INVALID;
            depth += delta;
            if (depth < 0 or depth > ctx.declared_max_stack) return abi.ERR_INVALID;
        }
        blk.exit_depth = depth;
        var si: usize = 0;
        while (si < blk.nsucc) : (si += 1) {
            const succ_id = blk.succs[si];
            if (succ_id < 0) continue;
            const succ = &ctx.blocks.?[@intCast(succ_id)];
            if (succ.entry_depth < 0) {
                succ.entry_depth = depth;
                queue[qt] = succ_id;
                qt += 1;
            } else if (succ.entry_depth != depth) {
                return abi.ERR_INVALID;
            }
        }
    }
    return abi.OK;
}

fn computeIdom(ctx: *Ctx) c_int {
    const nb = ctx.nblocks;
    const rpo = allocI32(nb) orelse return abi.ERR_OOM;
    defer c.free(rpo);
    const rpo_num = allocI32(nb) orelse return abi.ERR_OOM;
    defer c.free(rpo_num);
    const stack = allocI32(nb * 2 + 2) orelse return abi.ERR_OOM;
    defer c.free(stack);
    var bi: usize = 0;
    while (bi < nb) : (bi += 1) {
        ctx.blocks.?[bi].idom = -1;
        ctx.blocks.?[bi].dom_tin = -1;
        ctx.blocks.?[bi].dom_tout = -1;
        rpo_num[bi] = -1;
    }
    ctx.dom_valid = false;
    var nrpo: usize = 0;
    var sp: usize = 0;
    stack[sp] = 0;
    sp += 1;
    stack[sp] = 0;
    sp += 1;
    rpo_num[0] = -2;
    while (sp > 0) {
        sp -= 1;
        const state = stack[sp];
        sp -= 1;
        const id = stack[sp];
        if (state == 1) {
            rpo[nrpo] = id;
            nrpo += 1;
            continue;
        }
        stack[sp] = id;
        sp += 1;
        stack[sp] = 1;
        sp += 1;
        const blk = &ctx.blocks.?[@intCast(id)];
        var si: usize = blk.nsucc;
        while (si > 0) {
            si -= 1;
            const succ = blk.succs[si];
            if (succ < 0) continue;
            if (ctx.blocks.?[@intCast(succ)].entry_depth < 0) continue;
            if (rpo_num[@intCast(succ)] != -1) continue;
            rpo_num[@intCast(succ)] = -2;
            stack[sp] = succ;
            sp += 1;
            stack[sp] = 0;
            sp += 1;
        }
    }
    var i: usize = 0;
    while (i < nrpo / 2) : (i += 1) {
        const t = rpo[i];
        rpo[i] = rpo[nrpo - 1 - i];
        rpo[nrpo - 1 - i] = t;
    }
    i = 0;
    while (i < nrpo) : (i += 1) rpo_num[@intCast(rpo[i])] = @intCast(i);
    if (nrpo == 0) return abi.ERR_INVALID;
    ctx.blocks.?[0].idom = 0;
    const intersect = struct {
        fn f(ctx_: *Ctx, rpo_num_: [*]i32, a_in: i32, b_in: i32, work: *usize) i32 {
            var a = a_in;
            var b = b_in;
            while (a != b) {
                work.* +|= 1;
                while (rpo_num_[@intCast(a)] > rpo_num_[@intCast(b)]) {
                    a = ctx_.blocks.?[@intCast(a)].idom;
                    work.* +|= 1;
                }
                while (rpo_num_[@intCast(b)] > rpo_num_[@intCast(a)]) {
                    b = ctx_.blocks.?[@intCast(b)].idom;
                    work.* +|= 1;
                }
            }
            return a;
        }
    }.f;
    var work: usize = 0;
    const work_limit: usize = nrpo *| 32 +| 1024;
    var changed = true;
    while (changed) {
        if (work > work_limit) {
            var ri: usize = 0;
            while (ri < nb) : (ri += 1) ctx.blocks.?[ri].idom = -1;
            ctx.blocks.?[0].idom = 0;
            ctx.dom_valid = false;
            return abi.OK;
        }
        changed = false;
        i = 1;
        while (i < nrpo) : (i += 1) {
            if (work > work_limit) break;
            const id = rpo[i];
            const blk = &ctx.blocks.?[@intCast(id)];
            var new_idom: i32 = -1;
            var pi: usize = 0;
            while (pi < blk.npreds) : (pi += 1) {
                if (work > work_limit) break;
                work +|= 1;
                const pred = blk.preds.?[pi];
                if (pred < 0 or rpo_num[@intCast(pred)] < 0) continue;
                if (ctx.blocks.?[@intCast(pred)].idom < 0) continue;
                if (new_idom < 0) {
                    new_idom = pred;
                } else {
                    new_idom = intersect(ctx, rpo_num, new_idom, pred, &work);
                }
            }
            if (new_idom >= 0 and blk.idom != new_idom) {
                blk.idom = new_idom;
                changed = true;
            }
        }
        if (work > work_limit) changed = true;
    }
    const child_head = allocI32(nb) orelse return abi.ERR_OOM;
    defer c.free(child_head);
    const child_next = allocI32(nb) orelse return abi.ERR_OOM;
    defer c.free(child_next);
    i = 0;
    while (i < nb) : (i += 1) {
        child_head[i] = -1;
        child_next[i] = -1;
    }
    i = 1;
    while (i < nrpo) : (i += 1) {
        const id = rpo[i];
        const parent = ctx.blocks.?[@intCast(id)].idom;
        if (parent < 0) continue;
        child_next[@intCast(id)] = child_head[@intCast(parent)];
        child_head[@intCast(parent)] = id;
    }
    var timer: i32 = 0;
    sp = 0;
    stack[sp] = 0;
    sp += 1;
    stack[sp] = 0;
    sp += 1;
    while (sp > 0) {
        sp -= 1;
        const state = stack[sp];
        sp -= 1;
        const id = stack[sp];
        if (state == 1) {
            ctx.blocks.?[@intCast(id)].dom_tout = timer;
            timer += 1;
            continue;
        }
        ctx.blocks.?[@intCast(id)].dom_tin = timer;
        timer += 1;
        stack[sp] = id;
        sp += 1;
        stack[sp] = 1;
        sp += 1;
        var child = child_head[@intCast(id)];
        while (child >= 0) {
            stack[sp] = child;
            sp += 1;
            stack[sp] = 0;
            sp += 1;
            child = child_next[@intCast(child)];
        }
    }
    ctx.dom_valid = true;
    return abi.OK;
}

fn simulate(ctx: *Ctx) c_int {
    var slot_estimate: usize = 0;
    {
        var ebi: usize = 0;
        while (ebi < ctx.nblocks) : (ebi += 1) {
            const eblk = &ctx.blocks.?[ebi];
            if (eblk.entry_depth < 0) continue;
            const slots = @as(usize, @intCast(ctx.nlocals)) + @as(usize, @intCast(eblk.entry_depth));
            if (slots > 8000000 or eblk.npreds > 8000000) return abi.ERR_UNSUPPORTED;
            slot_estimate +|= slots *| (3 +| eblk.npreds) +| @as(usize, @intCast(ctx.nlocals)) +| @as(usize, @intCast(ctx.declared_max_stack));
            if (slot_estimate > 8000000) return abi.ERR_UNSUPPORTED;
        }
    }
    const p = ctx.prog;
    const instrs = p.instrs.?;
    ctx.const0 = makeConst(ctx, 0.0);
    if (ctx.err != abi.OK) return ctx.err;
    var bi: usize = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        if (blk.entry_depth < 0) continue;
        var reachable_preds: usize = 0;
        var back_edge = false;
        var pi: usize = 0;
        while (pi < blk.npreds) : (pi += 1) {
            const pred = blk.preds.?[pi];
            if (ctx.blocks.?[@intCast(pred)].entry_depth >= 0) reachable_preds += 1;
            if (pred >= @as(i32, @intCast(bi))) back_edge = true;
        }
        blk.has_phis = bi != 0 and (reachable_preds >= 2 or back_edge);
        if (blk.has_phis) {
            blk.phi_locals = allocI32(@intCast(ctx.nlocals)) orelse return abi.ERR_OOM;
            blk.phi_stack = allocI32(@intCast(blk.entry_depth)) orelse return abi.ERR_OOM;
            var j: usize = 0;
            while (j < @as(usize, @intCast(ctx.nlocals))) : (j += 1) {
                blk.phi_locals.?[j] = newNode(ctx, ND_PHI, @intCast(bi));
            }
            j = 0;
            while (j < @as(usize, @intCast(blk.entry_depth))) : (j += 1) {
                blk.phi_stack.?[j] = newNode(ctx, ND_PHI, @intCast(bi));
            }
            const total_phis = @as(usize, @intCast(ctx.nlocals)) + @as(usize, @intCast(blk.entry_depth));
            if (total_phis > ctx.max_phis) ctx.max_phis = total_phis;
        }
    }
    if (ctx.err != abi.OK) return ctx.err;
    const sim_locals = allocI32(@intCast(ctx.nlocals)) orelse return abi.ERR_OOM;
    defer c.free(sim_locals);
    const sim_stack = allocI32(@intCast(ctx.stackcap)) orelse return abi.ERR_OOM;
    defer c.free(sim_stack);
    bi = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        if (blk.entry_depth < 0) continue;
        const nloc: usize = @intCast(ctx.nlocals);
        const depth: usize = @intCast(blk.entry_depth);
        blk.entry_locals = allocI32(nloc) orelse return abi.ERR_OOM;
        blk.entry_stack = allocI32(depth) orelse return abi.ERR_OOM;
        if (bi == 0) {
            var j: usize = 0;
            while (j < nloc) : (j += 1) blk.entry_locals.?[j] = ctx.const0;
        } else if (blk.has_phis) {
            var j: usize = 0;
            while (j < nloc) : (j += 1) blk.entry_locals.?[j] = blk.phi_locals.?[j];
            j = 0;
            while (j < depth) : (j += 1) blk.entry_stack.?[j] = blk.phi_stack.?[j];
        } else {
            var pred_blk: ?*Block = null;
            var pi: usize = 0;
            while (pi < blk.npreds) : (pi += 1) {
                const cand = &ctx.blocks.?[@intCast(blk.preds.?[pi])];
                if (cand.simulated) pred_blk = cand;
            }
            const pb = pred_blk orelse return abi.ERR_INVALID;
            var j: usize = 0;
            while (j < nloc) : (j += 1) blk.entry_locals.?[j] = pb.exit_locals.?[j];
            j = 0;
            while (j < depth) : (j += 1) blk.entry_stack.?[j] = pb.exit_stack.?[j];
        }
        const locals = sim_locals;
        const stack = sim_stack;
        var j: usize = 0;
        while (j < nloc) : (j += 1) locals[j] = blk.entry_locals.?[j];
        j = 0;
        while (j < depth) : (j += 1) stack[j] = blk.entry_stack.?[j];
        var sp: usize = depth;
        var pc = blk.start_pc;
        while (pc < blk.end_pc) : (pc += 1) {
            const in = instrs[pc];
            switch (in.op) {
                OP_CONST => {
                    stack[sp] = makeConst(ctx, in.imm);
                    sp += 1;
                },
                OP_LOAD_ARG => {
                    stack[sp] = makeArg(ctx, in.arg);
                    sp += 1;
                },
                OP_LOAD_LOCAL => {
                    stack[sp] = locals[@intCast(in.arg)];
                    sp += 1;
                },
                OP_STORE_LOCAL => {
                    sp -= 1;
                    locals[@intCast(in.arg)] = stack[sp];
                },
                OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                    sp -= 1;
                    const b = stack[sp];
                    const a = stack[sp - 1];
                    stack[sp - 1] = makeBinop(ctx, in.op, a, b, @intCast(bi));
                },
                OP_NEG => {
                    stack[sp - 1] = makeNeg(ctx, stack[sp - 1], @intCast(bi));
                },
                OP_SQRT => {
                    stack[sp - 1] = makeSqrt(ctx, stack[sp - 1], @intCast(bi));
                },
                OP_MATH1 => {
                    stack[sp - 1] = makeMath1(ctx, in.arg, stack[sp - 1], @intCast(bi));
                },
                OP_MATH2 => {
                    sp -= 1;
                    stack[sp - 1] = makeMath2(ctx, in.arg, stack[sp - 1], stack[sp], @intCast(bi));
                },
                OP_RANDOM => {
                    stack[sp] = makeRandom(ctx, @intCast(bi));
                    sp += 1;
                },
                OP_POP => sp -= 1,
                OP_DUP => {
                    stack[sp] = stack[sp - 1];
                    sp += 1;
                },
                OP_JMP => {},
                OP_JZ => {
                    sp -= 1;
                    blk.term_value = stack[sp];
                },
                OP_RET => {
                    blk.term_value = if (sp > 0) stack[sp - 1] else ctx.const0;
                },
                OP_CALL_SELF => {
                    const argc: usize = @intCast(in.arg);
                    blk.call_argc = argc;
                    blk.call_args = allocI32(argc) orelse return abi.ERR_OOM;
                    var t: usize = 0;
                    while (t < argc) : (t += 1) blk.call_args.?[t] = stack[sp - argc + t];
                    sp -= argc;
                    const res = newNode(ctx, ND_CALL, @intCast(bi));
                    if (res >= 0) ctx.nodes.?[@intCast(res)].arg = @intCast(bi);
                    blk.call_result = res;
                    stack[sp] = res;
                    sp += 1;
                },
                else => return abi.ERR_INVALID,
            }
            if (ctx.err != abi.OK) return ctx.err;
        }
        if (blk.start_pc >= p.len) {
            blk.term_value = if (sp > 0) stack[sp - 1] else ctx.const0;
        }
        blk.exit_locals = allocI32(nloc) orelse return abi.ERR_OOM;
        blk.exit_stack = allocI32(sp) orelse return abi.ERR_OOM;
        j = 0;
        while (j < nloc) : (j += 1) blk.exit_locals.?[j] = locals[j];
        j = 0;
        while (j < sp) : (j += 1) blk.exit_stack.?[j] = stack[j];
        blk.exit_depth = @intCast(sp);
        blk.simulated = true;
    }
    bi = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        if (!blk.has_phis) continue;
        var slot_kind: usize = 0;
        while (slot_kind < 2) : (slot_kind += 1) {
            const count: usize = if (slot_kind == 0) @intCast(ctx.nlocals) else @intCast(blk.entry_depth);
            var j: usize = 0;
            while (j < count) : (j += 1) {
                const phi_id = if (slot_kind == 0) blk.phi_locals.?[j] else blk.phi_stack.?[j];
                const phi = &ctx.nodes.?[@intCast(phi_id)];
                phi.phi_ops = allocI32(blk.npreds) orelse return abi.ERR_OOM;
                phi.phi_nops = blk.npreds;
                var pi: usize = 0;
                while (pi < blk.npreds) : (pi += 1) {
                    const pred = &ctx.blocks.?[@intCast(blk.preds.?[pi])];
                    var v = ctx.const0;
                    if (pred.simulated) {
                        v = if (slot_kind == 0) pred.exit_locals.?[j] else pred.exit_stack.?[j];
                    }
                    phi.phi_ops.?[pi] = v;
                }
            }
        }
    }
    var changed = true;
    var rounds: usize = 0;
    var phi_work: usize = 0;
    while (changed and rounds < 100) : (rounds += 1) {
        changed = false;
        phi_work += ctx.nnodes;
        if (phi_work > 8000000) break;
        var ni: usize = 0;
        while (ni < ctx.nnodes) : (ni += 1) {
            const n = &ctx.nodes.?[ni];
            if (n.op != ND_PHI or n.alias >= 0) continue;
            phi_work += n.phi_nops;
            if (phi_work > 8000000) break;
            var same: i32 = -1;
            var all_same = true;
            var pi: usize = 0;
            while (pi < n.phi_nops) : (pi += 1) {
                const v = resolve(ctx, n.phi_ops.?[pi]);
                if (v == @as(i32, @intCast(ni))) continue;
                if (same < 0) {
                    same = v;
                } else if (same != v) {
                    all_same = false;
                }
            }
            if (all_same and same >= 0) {
                n.alias = same;
                changed = true;
            }
        }
    }
    {
        var pround: usize = 0;
        var range_work: usize = 0;
        while (pround < 100) : (pround += 1) {
            range_work += ctx.nnodes;
            if (range_work > 8000000) pround = 99;
            var pchanged = false;
            var ni: usize = 0;
            while (ni < ctx.nnodes) : (ni += 1) {
                const n = &ctx.nodes.?[ni];
                if (n.op != ND_PHI or n.alias >= 0) continue;
                range_work += n.phi_nops;
                if (range_work > 8000000) {
                    pround = 99;
                    pchanged = true;
                    break;
                }
                var lo: f64 = infConst();
                var hi: f64 = -infConst();
                var nan = false;
                var all_int32 = true;
                var any_op = false;
                var pi: usize = 0;
                while (pi < n.phi_nops) : (pi += 1) {
                    const v = resolve(ctx, n.phi_ops.?[pi]);
                    if (v < 0 or v == @as(i32, @intCast(ni))) continue;
                    const on = &ctx.nodes.?[@intCast(v)];
                    if (on.range_lo < lo) lo = on.range_lo;
                    if (on.range_hi > hi) hi = on.range_hi;
                    if (on.may_nan) nan = true;
                    if (!on.is_int32) all_int32 = false;
                    any_op = true;
                }
                if (lo > hi) {
                    lo = -infConst();
                    hi = infConst();
                    nan = true;
                }
                const phi_int32 = any_op and all_int32 and !nan;
                if (n.range_lo != lo or n.range_hi != hi or n.may_nan != nan or n.is_int32 != phi_int32) {
                    n.range_lo = lo;
                    n.range_hi = hi;
                    n.may_nan = nan;
                    n.is_int32 = phi_int32;
                    pchanged = true;
                }
            }
            if (!pchanged) break;
            if (pround == 99) {
                var wi: usize = 0;
                while (wi < ctx.nnodes) : (wi += 1) {
                    const wn = &ctx.nodes.?[wi];
                    if (wn.op == ND_PHI and wn.alias < 0) {
                        wn.range_lo = -infConst();
                        wn.range_hi = infConst();
                        wn.may_nan = true;
                        wn.is_int32 = false;
                    }
                }
            }
        }
    }
    ctx.stats.ssa_nodes = ctx.nnodes;
    return abi.OK;
}

fn gvn(ctx: *Ctx) void {
    const table_size: usize = 4096;
    const table = allocI32(table_size) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(table);
    const chain = allocI32(ctx.nnodes + 1) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(chain);
    var ti: usize = 0;
    while (ti < table_size) : (ti += 1) table[ti] = -1;
    var ni: usize = 0;
    while (ni < ctx.nnodes) : (ni += 1) chain[ni] = -1;
    ni = 0;
    while (ni < ctx.nnodes) : (ni += 1) {
        if (ctx.err != abi.OK) return;
        const n = &ctx.nodes.?[ni];
        if (n.alias >= 0 or n.block < 0) continue;
        if (ctx.blocks.?[@intCast(n.block)].entry_depth < 0) continue;
        const is_bin = n.op >= OP_ADD and n.op <= OP_NE;
        const is_un = n.op == OP_NEG or n.op == OP_SQRT or n.op == OP_MATH1;
        const is_math2 = n.op == OP_MATH2;
        if (!is_bin and !is_un and !is_math2) continue;
        var a = resolve(ctx, n.a);
        var b: i32 = if (is_bin or is_math2) resolve(ctx, n.b) else -1;
        if (a < 0 or ((is_bin or is_math2) and b < 0)) continue;
        if ((n.op == OP_ADD or n.op == OP_MUL or n.op == OP_EQ or n.op == OP_NE) and b < a) {
            const t = a;
            a = b;
            b = t;
        }
        const na = &ctx.nodes.?[@intCast(a)];
        if (is_bin and (n.op == OP_LT or n.op == OP_LE or n.op == OP_GT or n.op == OP_GE or n.op == OP_EQ or n.op == OP_NE)) {
            const nb = &ctx.nodes.?[@intCast(b)];
            if (!na.may_nan and !nb.may_nan and na.range_lo == na.range_lo and na.range_hi == na.range_hi and nb.range_lo == nb.range_lo and nb.range_hi == nb.range_hi) {
                var known: ?f64 = null;
                if (na.range_hi < nb.range_lo) {
                    known = if (n.op == OP_LT or n.op == OP_LE or n.op == OP_NE) 1.0 else 0.0;
                } else if (nb.range_hi < na.range_lo) {
                    known = if (n.op == OP_GT or n.op == OP_GE or n.op == OP_NE) 1.0 else 0.0;
                } else if (na.range_lo == na.range_hi and nb.range_lo == nb.range_hi and na.range_lo == nb.range_lo) {
                    known = if (n.op == OP_LE or n.op == OP_GE or n.op == OP_EQ) 1.0 else 0.0;
                } else if (a == b) {
                    known = if (n.op == OP_LE or n.op == OP_GE or n.op == OP_EQ) 1.0 else 0.0;
                }
                if (known) |kv| {
                    const cid = makeConst(ctx, kv);
                    if (cid >= 0) {
                        ctx.nodes.?[ni].alias = cid;
                        ctx.stats.folded +|= 1;
                        continue;
                    }
                }
            }
        }
        if (is_bin and a == b and !na.may_nan and na.range_lo > -infConst() and na.range_hi < infConst()) {
            var known: ?f64 = null;
            if (n.op == OP_SUB) known = 0.0;
            if ((n.op == OP_DIV or n.op == OP_MOD) and (na.range_lo > 0 or na.range_hi < 0)) {
                known = if (n.op == OP_DIV) 1.0 else if (na.range_lo > 0) 0.0 else -0.0;
            }
            if (known) |kv| {
                const cid = makeConst(ctx, kv);
                if (cid >= 0) {
                    ctx.nodes.?[ni].alias = cid;
                    ctx.stats.algebraic +|= 1;
                    continue;
                }
            }
        }
        const arg_key: i32 = if (n.op == OP_MATH1 or n.op == OP_MATH2) n.arg else -1;
        var h: u64 = @as(u64, @intCast(n.op + 11)) *% 0x9e3779b97f4a7c15;
        h ^= @as(u64, @bitCast(@as(i64, a + 3))) *% 0xbf58476d1ce4e5b9;
        h ^= @as(u64, @bitCast(@as(i64, b + 5))) *% 0x94d049bb133111eb;
        h ^= @as(u64, @bitCast(@as(i64, arg_key + 7))) *% 0x2545f4914f6cdd1d;
        h ^= h >> 29;
        const bucket: usize = @intCast(h & (table_size - 1));
        var cur = table[bucket];
        var merged = false;
        var scan: usize = 0;
        while (cur >= 0 and scan < 64) : (scan += 1) {
            const e = &ctx.nodes.?[@intCast(cur)];
            if (e.alias < 0 and e.op == n.op) {
                const eb: i32 = if (is_bin or is_math2) resolve(ctx, e.b) else -1;
                var ea = resolve(ctx, e.a);
                var ebb = eb;
                if ((e.op == OP_ADD or e.op == OP_MUL or e.op == OP_EQ or e.op == OP_NE) and ebb < ea) {
                    const t = ea;
                    ea = ebb;
                    ebb = t;
                }
                const earg: i32 = if (e.op == OP_MATH1 or e.op == OP_MATH2) e.arg else -1;
                if (ea == a and ebb == b and earg == arg_key and (e.block == n.block or dominates(ctx, e.block, n.block))) {
                    ctx.nodes.?[ni].alias = cur;
                    ctx.stats.cse_merged +|= 1;
                    merged = true;
                    break;
                }
            }
            cur = chain[@intCast(cur)];
        }
        if (!merged) {
            chain[ni] = table[bucket];
            table[bucket] = @intCast(ni);
        }
    }
    var phi_ids: [512]i32 = undefined;
    var phi_count: usize = 0;
    ni = 0;
    while (ni < ctx.nnodes) : (ni += 1) {
        if (ctx.nodes.?[ni].op == ND_PHI) {
            if (phi_count >= phi_ids.len) return;
            phi_ids[phi_count] = @intCast(ni);
            phi_count += 1;
        }
    }
    var phi_work: usize = 0;
    var phi_i: usize = 0;
    while (phi_i < phi_count) : (phi_i += 1) {
        ni = @intCast(phi_ids[phi_i]);
        const n = &ctx.nodes.?[ni];
        if (n.alias >= 0 or n.block < 0) continue;
        var phi_j: usize = 0;
        while (phi_j < phi_i) : (phi_j += 1) {
            const mj: usize = @intCast(phi_ids[phi_j]);
            const m = &ctx.nodes.?[mj];
            if (m.op != ND_PHI or m.alias >= 0 or m.block != n.block or m.phi_nops != n.phi_nops) continue;
            phi_work += n.phi_nops + 1;
            if (phi_work > 4000000) return;
            var same = true;
            var pi: usize = 0;
            while (pi < n.phi_nops) : (pi += 1) {
                const x = resolve(ctx, n.phi_ops.?[pi]);
                const y = resolve(ctx, m.phi_ops.?[pi]);
                if (x == @as(i32, @intCast(ni)) or y == @as(i32, @intCast(mj)) or x != y) {
                    same = false;
                    break;
                }
            }
            if (same) {
                ctx.nodes.?[ni].alias = @intCast(mj);
                ctx.stats.cse_merged +|= 1;
                break;
            }
        }
    }
}

fn licm(ctx: *Ctx) void {
    var work: usize = 0;
    var bi: usize = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const head = &ctx.blocks.?[bi];
        if (!head.has_phis or head.entry_depth < 0) continue;
        var latch: i32 = -1;
        var preheader: i32 = -1;
        var pi: usize = 0;
        while (pi < head.npreds) : (pi += 1) {
            const pred = head.preds.?[pi];
            if (pred >= @as(i32, @intCast(bi)) and dominates(ctx, @intCast(bi), pred)) {
                latch = pred;
            } else if (ctx.blocks.?[@intCast(pred)].entry_depth >= 0) {
                if (preheader >= 0) {
                    preheader = -2;
                } else if (preheader != -2) {
                    preheader = pred;
                }
            }
        }
        if (latch < 0 or preheader < 0) continue;
        if (!dominates(ctx, preheader, @intCast(bi))) continue;
        var changed = true;
        var rounds: usize = 0;
        while (changed and rounds < 100) : (rounds += 1) {
            changed = false;
            var bj: usize = bi;
            while (bj <= @as(usize, @intCast(latch))) : (bj += 1) {
                work += 1;
                if (work > 4000000) return;
                const blk = &ctx.blocks.?[bj];
                if (blk.entry_depth < 0) continue;
                if (!dominates(ctx, @intCast(bi), @intCast(bj))) continue;
                var t: usize = 0;
                while (t < blk.nnodes) : (t += 1) {
                    work += 1;
                    if (work > 4000000) return;
                    const nid = blk.node_ids.?[t];
                    const n = &ctx.nodes.?[@intCast(nid)];
                    if (n.moved or n.alias >= 0) continue;
                    if (!(n.op >= OP_ADD and n.op <= OP_NE) and n.op != OP_NEG and n.op != OP_SQRT and n.op != OP_MATH1 and n.op != OP_MATH2) continue;
                    if (n.op == OP_DIV or n.op == OP_MOD or n.op == OP_SQRT or n.op == OP_MATH1 or n.op == OP_MATH2) {
                        const pre_blk = &ctx.blocks.?[@intCast(preheader)];
                        if (pre_blk.nsucc != 1 or pre_blk.succs[0] != @as(i32, @intCast(bi))) continue;
                    }
                    const ops = [2]i32{ n.a, n.b };
                    var invariant = true;
                    var oi: usize = 0;
                    while (oi < 2) : (oi += 1) {
                        if (ops[oi] < 0) continue;
                        const rop = resolve(ctx, ops[oi]);
                        if (rop < 0) {
                            invariant = false;
                            continue;
                        }
                        const on = &ctx.nodes.?[@intCast(rop)];
                        if (on.op == ND_CONST or on.op == ND_ARG) continue;
                        if (on.block < 0) continue;
                        if (on.block != preheader and !dominates(ctx, on.block, preheader)) {
                            invariant = false;
                        }
                    }
                    if (!invariant) continue;
                    n.moved = true;
                    n.block = preheader;
                    const pre = &ctx.blocks.?[@intCast(preheader)];
                    if (pre.nnodes == pre.capnodes) {
                        const ncap: usize = if (pre.capnodes != 0) pre.capnodes * 2 else 16;
                        const raw = c.realloc(pre.node_ids, ncap * @sizeOf(i32)) orelse {
                            ctx.err = abi.ERR_OOM;
                            return;
                        };
                        pre.node_ids = @ptrCast(@alignCast(raw));
                        pre.capnodes = ncap;
                    }
                    pre.node_ids.?[pre.nnodes] = nid;
                    pre.nnodes += 1;
                    ctx.stats.licm_hoisted +|= 1;
                    changed = true;
                }
            }
        }
    }
}

fn dce(ctx: *Ctx) void {
    var work_cap: usize = ctx.nnodes * 4 + ctx.nblocks * 2 + 64;
    {
        var ni0: usize = 0;
        while (ni0 < ctx.nnodes) : (ni0 += 1) work_cap += ctx.nodes.?[ni0].phi_nops;
        var bi0: usize = 0;
        while (bi0 < ctx.nblocks) : (bi0 += 1) {
            const blk0 = &ctx.blocks.?[bi0];
            work_cap += blk0.call_argc;
            if (blk0.entry_depth >= 0) work_cap += @intCast(ctx.nlocals + blk0.entry_depth);
        }
    }
    const work = allocI32(work_cap) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(work);
    var sp: usize = 0;
    var bi: usize = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        if (blk.entry_depth < 0) continue;
        if ((blk.term_op == OP_JZ or blk.term_op == OP_RET) and blk.term_value >= 0) {
            work[sp] = blk.term_value;
            sp += 1;
        }
        if (blk.term_op == OP_CALL_SELF and blk.call_result >= 0) {
            work[sp] = blk.call_result;
            sp += 1;
        }
        if (blk.entry_locals) |entry_locals| {
            var j: usize = 0;
            while (j < @as(usize, @intCast(ctx.nlocals))) : (j += 1) {
                work[sp] = entry_locals[j];
                sp += 1;
            }
        }
        if (blk.entry_stack) |entry_stack| {
            var j: usize = 0;
            while (j < @as(usize, @intCast(blk.entry_depth))) : (j += 1) {
                work[sp] = entry_stack[j];
                sp += 1;
            }
        }
    }
    {
        var ni2: usize = 0;
        while (ni2 < ctx.nnodes) : (ni2 += 1) {
            const rn = &ctx.nodes.?[ni2];
            if (rn.op == OP_RANDOM and rn.alias < 0) {
                work[sp] = @intCast(ni2);
                sp += 1;
            }
        }
    }
    while (sp > 0) {
        sp -= 1;
        const id = resolve(ctx, work[sp]);
        if (id < 0) continue;
        const n = &ctx.nodes.?[@intCast(id)];
        if (n.live) continue;
        n.live = true;
        if (n.a >= 0) {
            work[sp] = n.a;
            sp += 1;
        }
        if (n.b >= 0) {
            work[sp] = n.b;
            sp += 1;
        }
        if (n.op == ND_PHI) {
            var pi: usize = 0;
            while (pi < n.phi_nops) : (pi += 1) {
                work[sp] = n.phi_ops.?[pi];
                sp += 1;
            }
        }
        if (n.op == ND_CALL) {
            const blk = &ctx.blocks.?[@intCast(n.arg)];
            var t: usize = 0;
            while (t < blk.call_argc) : (t += 1) {
                work[sp] = blk.call_args.?[t];
                sp += 1;
            }
        }
    }
    var live_count: usize = 0;
    var ni: usize = 0;
    while (ni < ctx.nnodes) : (ni += 1) {
        if (ctx.nodes.?[ni].live) live_count += 1;
    }
    ctx.stats.nodes_after = live_count;
    ctx.stats.dce_removed = ctx.stats.ssa_nodes - live_count;
}

fn assignPositions(ctx: *Ctx) void {
    var pos: i32 = 0;
    var bi: usize = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        blk.start_pos = pos;
        if (blk.has_phis) {
            var j: usize = 0;
            while (j < @as(usize, @intCast(ctx.nlocals))) : (j += 1) {
                const id = resolve(ctx, blk.phi_locals.?[j]);
                if (id >= 0 and id == blk.phi_locals.?[j]) ctx.nodes.?[@intCast(id)].def_pos = pos;
            }
            j = 0;
            while (j < @as(usize, @intCast(blk.entry_depth))) : (j += 1) {
                const id = resolve(ctx, blk.phi_stack.?[j]);
                if (id >= 0 and id == blk.phi_stack.?[j]) ctx.nodes.?[@intCast(id)].def_pos = pos;
            }
        }
        pos += 1;
        var t: usize = 0;
        while (t < blk.nnodes) : (t += 1) {
            const id = blk.node_ids.?[t];
            const n = &ctx.nodes.?[@intCast(id)];
            if (n.block != @as(i32, @intCast(bi))) continue;
            if (n.op == ND_CALL) continue;
            n.def_pos = pos;
            pos += 1;
        }
        blk.term_pos = pos;
        if (blk.term_op == OP_CALL_SELF and blk.call_result >= 0) {
            ctx.nodes.?[@intCast(blk.call_result)].def_pos = pos;
        }
        pos += 1;
    }
    var ni: usize = 0;
    while (ni < ctx.nnodes) : (ni += 1) {
        const n = &ctx.nodes.?[ni];
        n.end_pos = n.def_pos;
    }
    ni = 0;
    while (ni < ctx.nnodes) : (ni += 1) {
        const n = &ctx.nodes.?[ni];
        if (!n.live) continue;
        const ops = [2]i32{ n.a, n.b };
        var oi: usize = 0;
        while (oi < 2) : (oi += 1) {
            if (ops[oi] < 0) continue;
            const rop = resolve(ctx, ops[oi]);
            if (rop < 0) continue;
            const on = &ctx.nodes.?[@intCast(rop)];
            if (n.def_pos > on.end_pos) on.end_pos = n.def_pos;
        }
        if (n.op == ND_PHI) {
            var pi: usize = 0;
            while (pi < n.phi_nops) : (pi += 1) {
                const pred = ctx.blocks.?[@intCast(n.block)].preds.?[pi];
                const use_pos = ctx.blocks.?[@intCast(pred)].term_pos;
                const rop = resolve(ctx, n.phi_ops.?[pi]);
                if (rop < 0) continue;
                const on = &ctx.nodes.?[@intCast(rop)];
                if (use_pos > on.end_pos) on.end_pos = use_pos;
            }
        }
        if (n.op == ND_CALL) {
            const blk = &ctx.blocks.?[@intCast(n.arg)];
            var t: usize = 0;
            while (t < blk.call_argc) : (t += 1) {
                const rop = resolve(ctx, blk.call_args.?[t]);
                if (rop < 0) continue;
                const on = &ctx.nodes.?[@intCast(rop)];
                if (blk.term_pos > on.end_pos) on.end_pos = blk.term_pos;
            }
        }
    }
    bi = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        if (blk.entry_depth < 0) continue;
        if ((blk.term_op == OP_JZ or blk.term_op == OP_RET) and blk.term_value >= 0) {
            const rop = resolve(ctx, blk.term_value);
            if (rop >= 0) {
                const on = &ctx.nodes.?[@intCast(rop)];
                if (blk.term_pos > on.end_pos) on.end_pos = blk.term_pos;
            }
        }
        if (blk.entry_locals) |entry_locals| {
            var j: usize = 0;
            while (j < @as(usize, @intCast(ctx.nlocals))) : (j += 1) {
                const rop = resolve(ctx, entry_locals[j]);
                if (rop < 0) continue;
                const on = &ctx.nodes.?[@intCast(rop)];
                if (blk.start_pos > on.end_pos) on.end_pos = blk.start_pos;
            }
        }
        if (blk.entry_stack) |entry_stack| {
            var j: usize = 0;
            while (j < @as(usize, @intCast(blk.entry_depth))) : (j += 1) {
                const rop = resolve(ctx, entry_stack[j]);
                if (rop < 0) continue;
                const on = &ctx.nodes.?[@intCast(rop)];
                if (blk.start_pos > on.end_pos) on.end_pos = blk.start_pos;
            }
        }
    }
}

fn extendLoopIntervals(ctx: *Ctx) void {
    const heads = allocI32(ctx.nblocks) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(heads);
    const ends = allocI32(ctx.nblocks) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(ends);
    var nloops: usize = 0;
    var bi: usize = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const head = &ctx.blocks.?[bi];
        if (!head.has_phis or head.entry_depth < 0) continue;
        var latch_end: i32 = -1;
        var pi: usize = 0;
        while (pi < head.npreds) : (pi += 1) {
            const pred = head.preds.?[pi];
            if (pred >= @as(i32, @intCast(bi)) and dominates(ctx, @intCast(bi), pred)) {
                const end = ctx.blocks.?[@intCast(pred)].term_pos;
                if (end > latch_end) latch_end = end;
            }
        }
        if (latch_end < 0) continue;
        heads[nloops] = head.start_pos;
        ends[nloops] = latch_end;
        nloops += 1;
    }
    if (nloops == 0) return;
    var max_pos: i32 = 0;
    {
        var bi2: usize = 0;
        while (bi2 < ctx.nblocks) : (bi2 += 1) {
            if (ctx.blocks.?[bi2].term_pos > max_pos) max_pos = ctx.blocks.?[bi2].term_pos;
        }
    }
    var round: usize = 0;
    var loop_work: usize = 0;
    while (round < 8) : (round += 1) {
        var changed = false;
        var ni: usize = 0;
        while (ni < ctx.nnodes) : (ni += 1) {
            const n = &ctx.nodes.?[ni];
            if (!n.live or n.alias >= 0) continue;
            var li: usize = 0;
            while (li < nloops) : (li += 1) {
                loop_work += 1;
                if (loop_work > 8000000) {
                    var wi: usize = 0;
                    while (wi < ctx.nnodes) : (wi += 1) {
                        const wn = &ctx.nodes.?[wi];
                        if (wn.live and wn.alias < 0 and wn.end_pos < max_pos) wn.end_pos = max_pos;
                    }
                    return;
                }
                if (heads[li] > n.end_pos) break;
                if (n.def_pos < heads[li] and n.end_pos >= heads[li] and n.end_pos < ends[li]) {
                    n.end_pos = ends[li];
                    changed = true;
                }
            }
        }
        if (!changed) break;
    }
}

fn regalloc(ctx: *Ctx, arch: c_int) void {
    const order = allocI32(ctx.nnodes) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(order);
    var count: usize = 0;
    var ni: usize = 0;
    while (ni < ctx.nnodes) : (ni += 1) {
        const n = &ctx.nodes.?[ni];
        if (!n.live or n.alias >= 0) continue;
        if (n.op == ND_CONST or n.op == ND_ARG) continue;
        order[count] = @intCast(ni);
        count += 1;
    }
    {
        var max_pos: i32 = 0;
        var ci: usize = 0;
        while (ci < count) : (ci += 1) {
            const dp = ctx.nodes.?[@intCast(order[ci])].def_pos;
            if (dp > max_pos) max_pos = dp;
        }
        const buckets = allocI32(@as(usize, @intCast(max_pos)) + 2) orelse {
            ctx.err = abi.ERR_OOM;
            return;
        };
        defer c.free(buckets);
        ci = 0;
        while (ci < count) : (ci += 1) buckets[@intCast(ctx.nodes.?[@intCast(order[ci])].def_pos)] += 1;
        var sum: i32 = 0;
        var bi2: usize = 0;
        while (bi2 <= @as(usize, @intCast(max_pos))) : (bi2 += 1) {
            const cnt = buckets[bi2];
            buckets[bi2] = sum;
            sum += cnt;
        }
        const sorted = allocI32(count) orelse {
            ctx.err = abi.ERR_OOM;
            return;
        };
        defer c.free(sorted);
        ci = 0;
        while (ci < count) : (ci += 1) {
            const id = order[ci];
            const dp: usize = @intCast(ctx.nodes.?[@intCast(id)].def_pos);
            sorted[@intCast(buckets[dp])] = id;
            buckets[dp] += 1;
        }
        ci = 0;
        while (ci < count) : (ci += 1) order[ci] = sorted[ci];
    }
    var i: usize = 0;
    const call_pos = allocI32(ctx.nnodes + ctx.nblocks + 1) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(call_pos);
    var ncall_pos: usize = 0;
    {
        var cbi: usize = 0;
        while (cbi < ctx.nblocks) : (cbi += 1) {
            const blk = &ctx.blocks.?[cbi];
            var t: usize = 0;
            while (t < blk.nnodes) : (t += 1) {
                const cn = &ctx.nodes.?[@intCast(blk.node_ids.?[t])];
                if (cn.block != @as(i32, @intCast(cbi))) continue;
                if (cn.live and cn.alias < 0 and (cn.op == OP_MATH1 or cn.op == OP_MATH2 or cn.op == OP_RANDOM or cn.op == OP_MOD)) {
                    call_pos[ncall_pos] = cn.def_pos;
                    ncall_pos += 1;
                }
            }
            if (blk.term_op == OP_CALL_SELF) {
                call_pos[ncall_pos] = blk.term_pos;
                ncall_pos += 1;
            }
        }
    }
    var free_regs: [6]bool = @splat(true);
    const free_slots = allocI32(count + 1) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(free_slots);
    var nfree_slots: usize = 0;
    var next_slot: i32 = 0;
    const active = allocI32(count) orelse {
        ctx.err = abi.ERR_OOM;
        return;
    };
    defer c.free(active);
    var nactive: usize = 0;
    i = 0;
    while (i < count) : (i += 1) {
        const id = order[i];
        const n = &ctx.nodes.?[@intCast(id)];
        while (nactive > 0 and ctx.nodes.?[@intCast(active[0])].end_pos < n.def_pos) {
            const an = &ctx.nodes.?[@intCast(active[0])];
            if (an.reg >= 0) free_regs[@intCast(an.reg)] = true;
            if (an.slot >= 0 and an.op != ND_PHI and nfree_slots <= count) {
                free_slots[nfree_slots] = an.slot;
                nfree_slots += 1;
            }
            nactive -= 1;
            if (nactive > 0) {
                active[0] = active[nactive];
                var hole: usize = 0;
                while (true) {
                    var child = hole * 2 + 1;
                    if (child >= nactive) break;
                    if (child + 1 < nactive and ctx.nodes.?[@intCast(active[child + 1])].end_pos < ctx.nodes.?[@intCast(active[child])].end_pos) child += 1;
                    if (ctx.nodes.?[@intCast(active[child])].end_pos >= ctx.nodes.?[@intCast(active[hole])].end_pos) break;
                    const tmp = active[hole];
                    active[hole] = active[child];
                    active[child] = tmp;
                    hole = child;
                }
            }
        }
        var force_slot = n.op == ND_PHI;
        if (!force_slot and ncall_pos > 0) {
            var lo: usize = 0;
            var hi: usize = ncall_pos;
            while (lo < hi) {
                const mid = lo + (hi - lo) / 2;
                if (call_pos[mid] <= n.def_pos) lo = mid + 1 else hi = mid;
            }
            if (lo < ncall_pos and call_pos[lo] < n.end_pos) force_slot = true;
        }
        var got_reg: i32 = -1;
        if (!force_slot) {
            var g: usize = 0;
            const reg_cap: usize = if (arch == 1 and is_windows_x64) 4 else 6;
            while (g < reg_cap) : (g += 1) {
                if (free_regs[g]) {
                    got_reg = @intCast(g);
                    free_regs[g] = false;
                    break;
                }
            }
        }
        if (got_reg >= 0) {
            n.reg = got_reg;
            if (@as(usize, @intCast(got_reg + 1)) > ctx.stats.regs_used) ctx.stats.regs_used = @intCast(got_reg + 1);
        } else {
            if (n.op != ND_PHI and nfree_slots > 0) {
                nfree_slots -= 1;
                n.slot = free_slots[nfree_slots];
            } else {
                n.slot = next_slot;
                next_slot += 1;
            }
            ctx.stats.spills +|= 1;
        }
        active[nactive] = id;
        nactive += 1;
        var hole2: usize = nactive - 1;
        while (hole2 > 0) {
            const parent = (hole2 - 1) / 2;
            if (ctx.nodes.?[@intCast(active[parent])].end_pos <= ctx.nodes.?[@intCast(active[hole2])].end_pos) break;
            const tmp = active[parent];
            active[parent] = active[hole2];
            active[hole2] = tmp;
            hole2 = parent;
        }
    }
    ctx.nslots = @intCast(next_slot);
}

const GFix = struct { pos: usize, block: i32 };
const Gen = struct {
    ctx: *Ctx,
    out: *abi.Buf,
    base: usize,
    arch: c_int,
    framesize: usize = 0,
    total_slots: usize = 0,
    fix: ?[*]GFix = null,
    nfix: usize = 0,
    capfix: usize = 0,
    err: c_int = abi.OK,
    phi_ids: ?[*]i32 = null,
    phi_ops: ?[*]i32 = null,
    seen: ?[*]i32 = null,
    seen_stamp: i32 = 0,
};

fn gpos(g: *const Gen) usize {
    return g.out.len - g.base;
}

fn gbytes(g: *Gen, data: ?*const anyopaque, n: usize) void {
    if (g.err != abi.OK) return;
    if (g.out.len < g.base or n > 268435456 or gpos(g) > 268435456 - n) {
        g.err = abi.ERR_UNSUPPORTED;
        return;
    }
    if (if_buf_append(g.out, data, n) != abi.OK) g.err = abi.ERR_OOM;
}

fn g8(g: *Gen, v: u8) void {
    gbytes(g, &v, 1);
}

fn g32(g: *Gen, v: u32) void {
    const b = [4]u8{ @truncate(v), @truncate(v >> 8), @truncate(v >> 16), @truncate(v >> 24) };
    gbytes(g, &b, 4);
}

fn gseq(g: *Gen, bytes: []const u8) void {
    gbytes(g, bytes.ptr, bytes.len);
}

fn gfix(g: *Gen, block: i32) void {
    if (g.err != abi.OK) return;
    if (g.nfix == g.capfix) {
        if (g.capfix >= 4194304) {
            g.err = abi.ERR_UNSUPPORTED;
            return;
        }
        const ncap: usize = if (g.capfix != 0) g.capfix * 2 else 32;
        const raw = c.realloc(g.fix, ncap * @sizeOf(GFix)) orelse {
            g.err = abi.ERR_OOM;
            return;
        };
        g.fix = @ptrCast(@alignCast(raw));
        g.capfix = ncap;
    }
    g.fix.?[g.nfix] = .{ .pos = gpos(g), .block = block };
    g.nfix += 1;
}

fn slotDispX(g: *const Gen, slot: usize) u32 {
    _ = g;
    return @bitCast(@as(i32, @intCast(-(24 + @as(i64, @intCast(8 * slot))))));
}

fn xMovsdReg(g: *Gen, d: u32, s: u32) void {
    if (d == s) return;
    gseq(g, &[_]u8{ 0xf2, 0x0f, 0x10 });
    g8(g, 0xc0 | @as(u8, @intCast(d << 3)) | @as(u8, @intCast(s)));
}

fn xLoadSlot(g: *Gen, d: u32, slot: usize) void {
    gseq(g, &[_]u8{ 0xf2, 0x0f, 0x10 });
    g8(g, 0x85 | @as(u8, @intCast(d << 3)));
    g32(g, slotDispX(g, slot));
}

fn xStoreSlot(g: *Gen, slot: usize, s: u32) void {
    gseq(g, &[_]u8{ 0xf2, 0x0f, 0x11 });
    g8(g, 0x85 | @as(u8, @intCast(s << 3)));
    g32(g, slotDispX(g, slot));
}

fn aMovImm64(g: *Gen, rd: u32, v: u64) void {
    g32(g, 0xd2800000 | (@as(u32, @truncate(v & 0xffff)) << 5) | rd);
    var shift: u32 = 16;
    while (shift < 64) : (shift += 16) {
        const chunk: u32 = @truncate((v >> @as(u6, @intCast(shift))) & 0xffff);
        if (chunk != 0) {
            const base: u32 = if (shift == 16) 0xf2a00000 else if (shift == 32) 0xf2c00000 else 0xf2e00000;
            g32(g, base | (chunk << 5) | rd);
        }
    }
}

fn aLoadSlot(g: *Gen, d: u32, slot: usize) void {
    const off: usize = 8 * slot;
    if (off <= 32760) {
        g32(g, 0xfd400000 | (@as(u32, @intCast(off / 8)) << 10) | (31 << 5) | d);
    } else {
        aMovImm64(g, 9, off);
        g32(g, 0x8b2963e9);
        g32(g, 0xfd400120 | d);
    }
}

fn aStoreSlot(g: *Gen, slot: usize, s: u32) void {
    const off: usize = 8 * slot;
    if (off <= 32760) {
        g32(g, 0xfd000000 | (@as(u32, @intCast(off / 8)) << 10) | (31 << 5) | s);
    } else {
        aMovImm64(g, 9, off);
        g32(g, 0x8b2963e9);
        g32(g, 0xfd000120 | s);
    }
}

fn oThumb(g: *Gen) bool {
    return g.arch == 5;
}
fn oAw(g: *Gen, arm_word: u32, thumb_word: u32) void {
    g32(g, if (oThumb(g)) thumb_word else arm_word);
}
fn oThumbHw(hw1: u32, hw2: u32) u32 {
    return (hw2 << 16) | hw1;
}
fn oAv32(g: *Gen, word: u32) void {
    if (oThumb(g)) {
        g32(g, (word << 16) | (word >> 16));
    } else {
        g32(g, word);
    }
}
fn oALoadImm(g: *Gen, rd: u32, v: u32) void {
    const lo: u32 = v & 0xffff;
    const hi: u32 = v >> 16;
    oAw(g, 0xe3000000 | ((lo >> 12) << 16) | (rd << 12) | (lo & 0xfff), oThumbHw(0xf240 | (((lo >> 11) & 1) << 10) | ((lo >> 12) & 0xf), (((lo >> 8) & 7) << 12) | (rd << 8) | (lo & 0xff)));
    if (hi != 0) {
        oAw(g, 0xe3400000 | ((hi >> 12) << 16) | (rd << 12) | (hi & 0xfff), oThumbHw(0xf2c0 | ((hi >> 11) & 1) << 10 | ((hi >> 12) & 0xf), (((hi >> 8) & 7) << 12) | (rd << 8) | (hi & 0xff)));
    }
}
fn oAImmRot(v: u32) ?u32 {
    var rot: u32 = 0;
    while (rot < 16) : (rot += 1) {
        const shift: u5 = @intCast(rot * 2);
        const r = if (shift == 0) v else (v << shift) | (v >> @intCast(32 - @as(u32, shift)));
        if (r <= 0xff) return (rot << 8) | r;
    }
    return null;
}
fn oAAddImm(g: *Gen, rd: u32, rn: u32, imm: u32) void {
    if (!oThumb(g)) {
        if (oAImmRot(imm)) |enc| {
            g32(g, 0xe2800000 | (rn << 16) | (rd << 12) | enc);
            return;
        }
    } else if (imm <= 0xff) {
        g32(g, oThumbHw(0xf100 | rn, (rd << 8) | imm));
        return;
    }
    oALoadImm(g, 10, imm);
    oAw(g, 0xe0800000 | (rn << 16) | (rd << 12) | 10, oThumbHw(0xeb00 | rn, (rd << 8) | 10));
}
fn oASubImm(g: *Gen, rd: u32, rn: u32, imm: u32) void {
    if (!oThumb(g)) {
        if (oAImmRot(imm)) |enc| {
            g32(g, 0xe2400000 | (rn << 16) | (rd << 12) | enc);
            return;
        }
    } else if (imm <= 0xff) {
        g32(g, oThumbHw(0xf1a0 | rn, (rd << 8) | imm));
        return;
    }
    oALoadImm(g, 10, imm);
    oAw(g, 0xe0400000 | (rn << 16) | (rd << 12) | 10, oThumbHw(0xeba0 | rn, (rd << 8) | 10));
}
fn oAVldr(g: *Gen, d: u32, rn: u32, off: i32) void {
    if (off > 1020 or off < -1020) {
        if (off >= 0) oAAddImm(g, 10, rn, @intCast(off)) else oASubImm(g, 10, rn, @intCast(-off));
        oAv32(g, 0xed900b00 | (10 << 16) | (d << 12));
        return;
    }
    const mag: u32 = @intCast(if (off < 0) -off else off);
    const base: u32 = if (off < 0) 0xed100b00 else 0xed900b00;
    oAv32(g, base | (rn << 16) | (d << 12) | (mag / 4));
}
fn oAVstr(g: *Gen, d: u32, rn: u32, off: i32) void {
    if (off > 1020 or off < -1020) {
        if (off >= 0) oAAddImm(g, 10, rn, @intCast(off)) else oASubImm(g, 10, rn, @intCast(-off));
        oAv32(g, 0xed800b00 | (10 << 16) | (d << 12));
        return;
    }
    const mag: u32 = @intCast(if (off < 0) -off else off);
    const base: u32 = if (off < 0) 0xed000b00 else 0xed800b00;
    oAv32(g, base | (rn << 16) | (d << 12) | (mag / 4));
}
fn oRI(g: *Gen, op: u32, rd: u32, f3: u32, rs1: u32, imm: i32) void {
    g32(g, ((@as(u32, @bitCast(imm)) & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op);
}
fn oRS(g: *Gen, op: u32, f3: u32, rs1: u32, rs2: u32, imm: i32) void {
    const u: u32 = @bitCast(imm);
    g32(g, ((u >> 5) & 0x7f) << 25 | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (u & 0x1f) << 7 | op);
}
fn oRB(g: *Gen, f3: u32, rs1: u32, rs2: u32, imm: i32) void {
    const u: u32 = @bitCast(imm);
    g32(g, ((u >> 12) & 1) << 31 | ((u >> 5) & 0x3f) << 25 | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((u >> 1) & 0xf) << 8 | ((u >> 11) & 1) << 7 | 0x63);
}
fn oRR(g: *Gen, op: u32, rd: u32, f3: u32, rs1: u32, rs2: u32, f7: u32) void {
    g32(g, (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op);
}
fn oRLi32(g: *Gen, rd: u32, v: i32) void {
    if (v >= -2048 and v <= 2047) {
        oRI(g, 0x13, rd, 0, 0, v);
        return;
    }
    const hi: i32 = @intCast(@divFloor(@as(i64, v) + 0x800, 4096));
    const lo: i32 = @intCast(@as(i64, v) - @as(i64, hi) * 4096);
    g32(g, (@as(u32, @bitCast(hi)) & 0xfffff) << 12 | (rd << 7) | 0x37);
    if (lo != 0) oRI(g, 0x1b, rd, 0, rd, lo);
}
fn oRLi64(g: *Gen, rd: u32, v: u64) void {
    const sv: i64 = @bitCast(v);
    if (sv >= -2147483648 and sv <= 2147483647) {
        oRLi32(g, rd, @intCast(sv));
        return;
    }
    const hi: i64 = sv >> 32;
    const lo: u32 = @truncate(v);
    oRLi32(g, rd, @intCast(hi));
    oRI(g, 0x13, rd, 1, rd, 32);
    if (lo != 0) {
        oRLi32(g, 6, @bitCast(lo));
        oRI(g, 0x13, 6, 1, 6, 32);
        oRI(g, 0x13, 6, 5, 6, 32);
        oRR(g, 0x33, rd, 6, rd, 6, 0);
    }
}
fn oRAddImm(g: *Gen, rd: u32, rn: u32, imm: i32) void {
    if (imm >= -2048 and imm <= 2047) {
        oRI(g, 0x13, rd, 0, rn, imm);
        return;
    }
    oRLi32(g, 7, imm);
    oRR(g, 0x33, rd, 0, rn, 7, 0);
}
fn oRFld(g: *Gen, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        oRI(g, 0x07, fd, 3, base, off);
        return;
    }
    oRAddImm(g, 7, base, off);
    oRI(g, 0x07, fd, 3, 7, 0);
}
fn oRFsd(g: *Gen, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        oRS(g, 0x27, 3, base, fd, off);
        return;
    }
    oRAddImm(g, 7, base, off);
    oRS(g, 0x27, 3, 7, fd, 0);
}
fn oLI(g: *Gen, base: u32, rd: u32, rj: u32, imm: i32) void {
    g32(g, base | ((@as(u32, @bitCast(imm)) & 0xfff) << 10) | (rj << 5) | rd);
}
fn oLR(g: *Gen, base: u32, rd: u32, rj: u32, rk: u32) void {
    g32(g, base | (rk << 10) | (rj << 5) | rd);
}
fn oLLi64(g: *Gen, rd: u32, v: u64) void {
    g32(g, 0x14000000 | (@as(u32, @truncate(v >> 12)) & 0xfffff) << 5 | rd);
    if ((v & 0xfff) != 0) oLI(g, 0x03800000, rd, rd, @intCast(v & 0xfff));
    const hi: u64 = v >> 32;
    const sign_ext: u64 = if ((v >> 31) & 1 != 0) 0xffffffff else 0;
    if (hi != sign_ext) {
        g32(g, 0x16000000 | (@as(u32, @truncate(v >> 32)) & 0xfffff) << 5 | rd);
        oLI(g, 0x03000000, rd, rd, @intCast((v >> 52) & 0xfff));
    }
}
fn oLAddImm(g: *Gen, rd: u32, rn: u32, imm: i32) void {
    if (imm >= -2048 and imm <= 2047) {
        oLI(g, 0x02c00000, rd, rn, imm);
        return;
    }
    oLLi64(g, 14, @bitCast(@as(i64, imm)));
    oLR(g, 0x00108000, rd, rn, 14);
}
fn oLFld(g: *Gen, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        oLI(g, 0x2b800000, fd, base, off);
        return;
    }
    oLAddImm(g, 14, base, off);
    oLI(g, 0x2b800000, fd, 14, 0);
}
fn oLFst(g: *Gen, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        oLI(g, 0x2bc00000, fd, base, off);
        return;
    }
    oLAddImm(g, 14, base, off);
    oLI(g, 0x2bc00000, fd, 14, 0);
}
fn oLoadSlot(g: *Gen, d: u32, slot: usize) void {
    const off: i32 = @intCast(8 * slot);
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0xf2, 0x0f, 0x10 });
            g8(g, 0x85 | @as(u8, @intCast(d << 3)));
            g32(g, @bitCast(@as(i32, -(24 + off))));
        },
        4, 5 => oAVldr(g, d, 13, off),
        6 => oRFld(g, 10 + d, 2, off),
        else => oLFld(g, d, 3, off),
    }
}
fn oStoreSlot(g: *Gen, slot: usize, s: u32) void {
    const off: i32 = @intCast(8 * slot);
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0xf2, 0x0f, 0x11 });
            g8(g, 0x85 | @as(u8, @intCast(s << 3)));
            g32(g, @bitCast(@as(i32, -(24 + off))));
        },
        4, 5 => oAVstr(g, s, 13, off),
        6 => oRFsd(g, 10 + s, 2, off),
        else => oLFst(g, s, 3, off),
    }
}
fn oLoadConst(g: *Gen, d: u32, bits: u64) void {
    switch (g.arch) {
        3 => {
            g8(g, 0xb8);
            g32(g, @truncate(bits));
            g8(g, 0xb9);
            g32(g, @truncate(bits >> 32));
            gseq(g, &[_]u8{ 0x89, 0x45, 0xec, 0x89, 0x4d, 0xf0, 0xf2, 0x0f, 0x10 });
            g8(g, 0x45 | @as(u8, @intCast(d << 3)));
            g8(g, 0xec);
        },
        4, 5 => {
            oALoadImm(g, 2, @truncate(bits));
            oALoadImm(g, 3, @truncate(bits >> 32));
            oAv32(g, 0xec430b10 | (d << 22));
        },
        6 => {
            oRLi64(g, 5, bits);
            oRR(g, 0x53, 10 + d, 0, 5, 0, 0x79);
        },
        else => {
            oLLi64(g, 12, bits);
            g32(g, 0x0114a800 | (12 << 5) | d);
        },
    }
}
fn oLoadArg(g: *Gen, d: u32, arg: i32) void {
    const off: i32 = 8 * arg;
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0xf2, 0x0f, 0x10 });
            g8(g, 0x83 | @as(u8, @intCast(d << 3)));
            g32(g, @bitCast(off));
        },
        4, 5 => oAVldr(g, d, 4, off),
        6 => oRFld(g, 10 + d, 18, off),
        else => oLFld(g, d, 23, off),
    }
}
fn oLoadState(g: *Gen, idx: usize) void {
    const off: i32 = @intCast(8 * idx);
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0xf2, 0x0f, 0x10, 0x86 });
            g32(g, @bitCast(off));
        },
        4, 5 => oAVldr(g, 0, 5, off),
        6 => oRFld(g, 10, 19, off),
        else => oLFld(g, 0, 24, off),
    }
}
fn oZero(g: *Gen, d: u32) void {
    oLoadConst(g, d, 0);
}
fn oBinop(g: *Gen, op: c_int, d: u32) void {
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0xf2, 0x0f });
            g8(g, if (op == OP_ADD) 0x58 else if (op == OP_SUB) 0x5c else if (op == OP_MUL) 0x59 else 0x5e);
            g8(g, 0xc0 | @as(u8, @intCast(d << 3)) | 1);
        },
        4, 5 => {
            const base: u32 = if (op == OP_ADD) 0xee300b00 else if (op == OP_SUB) 0xee300b40 else if (op == OP_MUL) 0xee200b00 else 0xee800b00;
            oAv32(g, base | (d << 16) | (d << 12) | 1);
        },
        6 => {
            const f7: u32 = if (op == OP_ADD) 0x01 else if (op == OP_SUB) 0x05 else if (op == OP_MUL) 0x09 else 0x0d;
            oRR(g, 0x53, 10 + d, 7, 10 + d, 11, f7);
        },
        else => {
            const base: u32 = if (op == OP_ADD) 0x01010000 else if (op == OP_SUB) 0x01030000 else if (op == OP_MUL) 0x01050000 else 0x01070000;
            g32(g, base | (1 << 10) | (d << 5) | d);
        },
    }
}
fn oNeg(g: *Gen, d: u32) void {
    switch (g.arch) {
        3 => {
            oLoadConst(g, 1, 0x8000000000000000);
            gseq(g, &[_]u8{ 0x66, 0x0f, 0x57 });
            g8(g, 0xc0 | @as(u8, @intCast(d << 3)) | 1);
        },
        4, 5 => oAv32(g, 0xeeb10b40 | (d << 12) | d),
        6 => oRR(g, 0x53, 10 + d, 1, 10 + d, 10 + d, 0x11),
        else => g32(g, 0x01141800 | (d << 5) | d),
    }
}
fn oCompare(g: *Gen, op: c_int) void {
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0x31, 0xc0, 0x66, 0x0f, 0x2e, 0xc1, 0x0f });
            g8(g, if (op == OP_LT) 0x92 else if (op == OP_LE) 0x96 else if (op == OP_GT) 0x97 else if (op == OP_GE) 0x93 else if (op == OP_EQ) 0x94 else 0x95);
            g8(g, 0xc0);
            if (op == OP_LT or op == OP_LE or op == OP_GE or op == OP_EQ) {
                gseq(g, &[_]u8{ 0x7b, 0x02, 0x30, 0xc0 });
            }
            if (op == OP_NE) {
                gseq(g, &[_]u8{ 0x7b, 0x02, 0xb0, 0x01 });
            }
            gseq(g, &[_]u8{ 0x0f, 0xb6, 0xc0, 0xf2, 0x0f, 0x2a, 0xc0 });
        },
        4, 5 => {
            oAv32(g, 0xeeb40b41);
            oAv32(g, 0xeef1fa10);
            const cond: u32 = if (op == OP_LT) 4 else if (op == OP_LE) 9 else if (op == OP_GT) 8 else if (op == OP_GE) 2 else if (op == OP_EQ) 0 else 1;
            if (!oThumb(g)) {
                g32(g, 0xe3a02000);
                g32(g, (cond << 28) | 0x03a02001);
                if (op == OP_GT or op == OP_GE) g32(g, 0x63a02000);
            } else if (op == OP_GT or op == OP_GE) {
                g32(g, oThumbHw(0xf04f, 0x0200));
                g32(g, oThumbHw(0xf000 | (cond << 6), 0x8002));
                g32(g, oThumbHw(0xf000, 0xb808));
                g32(g, oThumbHw(0xf04f, 0x0201));
                g32(g, oThumbHw(0xf000 | (6 << 6), 0x8002));
                g32(g, oThumbHw(0xf000, 0xb802));
                g32(g, oThumbHw(0xf04f, 0x0200));
            } else {
                g32(g, oThumbHw(0xf04f, 0x0200));
                g32(g, oThumbHw(0xf000 | (cond << 6), 0x8002));
                g32(g, oThumbHw(0xf000, 0xb802));
                g32(g, oThumbHw(0xf04f, 0x0201));
            }
            oAv32(g, 0xee002a10);
            oAv32(g, 0xeeb80ac0);
        },
        6 => {
            const swap = op == OP_GT or op == OP_GE;
            const f3: u32 = if (op == OP_LT or op == OP_GT) 1 else if (op == OP_LE or op == OP_GE) 0 else 2;
            oRR(g, 0x53, 5, f3, if (swap) 11 else 10, if (swap) 10 else 11, 0x51);
            if (op == OP_NE) oRI(g, 0x13, 5, 4, 5, 1);
            oRR(g, 0x53, 10, 7, 5, 2, 0x69);
        },
        else => {
            const swap = op == OP_GT or op == OP_GE;
            const cond: u32 = if (op == OP_LT or op == OP_GT) 1 else if (op == OP_LE or op == OP_GE) 3 else 2;
            const fj: u32 = if (swap) 1 else 0;
            const fk: u32 = if (swap) 0 else 1;
            g32(g, 0x0c200000 | (cond << 16) | (fk << 10) | (fj << 5));
            g32(g, 0x0114dc00 | 12);
            if (op == OP_NE) oLI(g, 0x03c00000, 12, 12, 1);
            g32(g, 0x0114a800 | (12 << 5) | 8);
            g32(g, 0x011d2800 | (8 << 5) | 0);
        },
    }
}
fn oSqrt(g: *Gen, d: u32) void {
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0xf2, 0x0f, 0x51 });
            g8(g, 0xc0 | @as(u8, @intCast(d << 3)) | @as(u8, @intCast(d)));
        },
        4, 5 => oAv32(g, 0xeeb10bc0 | (d << 12) | d),
        6 => oRR(g, 0x53, 10 + d, 7, 10 + d, 0, 0x2d),
        else => g32(g, 0x01144800 | (d << 5) | d),
    }
}
fn oMod(g: *Gen) void {
    oCallHelper(g, @intFromPtr(&fmod), 2);
}
fn oJump(g: *Gen, target_block: i32) void {
    switch (g.arch) {
        3 => {
            g8(g, 0xe9);
            gfix(g, target_block);
            g32(g, 0);
        },
        4 => {
            gfix(g, target_block);
            g32(g, 0xea000000);
        },
        5 => {
            gfix(g, target_block);
            g32(g, oThumbHw(0xf000, 0x9000));
        },
        6 => {
            gfix(g, target_block);
            g32(g, 0x6f);
        },
        else => {
            gfix(g, target_block);
            g32(g, 0x50000000);
        },
    }
}
fn oPrologue(g: *Gen) void {
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0x55, 0x89, 0xe5, 0x53, 0x56, 0x57, 0x81, 0xec });
            g32(g, @intCast(g.framesize));
            gseq(g, &[_]u8{ 0x8b, 0x5d, 0x08, 0x8b, 0x75, 0x0c });
        },
        4 => {
            g32(g, 0xe92d4030);
            oASubImm(g, 13, 13, @intCast(g.framesize));
            g32(g, 0xe1a04000);
            g32(g, 0xe1a05001);
        },
        5 => {
            g32(g, oThumbHw(0xb530, 0x4604));
            g32(g, oThumbHw(0x460d, 0xbf00));
            oASubImm(g, 13, 13, @intCast(g.framesize));
        },
        6 => {
            oRAddImm(g, 2, 2, -@as(i32, @intCast(g.framesize)));
            oRS(g, 0x23, 3, 2, 1, @as(i32, @intCast(g.framesize)) - 8);
            oRS(g, 0x23, 3, 2, 18, @as(i32, @intCast(g.framesize)) - 16);
            oRS(g, 0x23, 3, 2, 19, @as(i32, @intCast(g.framesize)) - 24);
            oRI(g, 0x13, 18, 0, 10, 0);
            oRI(g, 0x13, 19, 0, 11, 0);
        },
        else => {
            oLAddImm(g, 3, 3, -@as(i32, @intCast(g.framesize)));
            oLI(g, 0x29c00000, 1, 3, @as(i32, @intCast(g.framesize)) - 8);
            oLI(g, 0x29c00000, 23, 3, @as(i32, @intCast(g.framesize)) - 16);
            oLI(g, 0x29c00000, 24, 3, @as(i32, @intCast(g.framesize)) - 24);
            oLR(g, 0x00150000, 23, 4, 0);
            oLR(g, 0x00150000, 24, 5, 0);
        },
    }
}
fn oEpilogue(g: *Gen) void {
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0x81, 0xc4 });
            g32(g, @intCast(g.framesize));
            gseq(g, &[_]u8{ 0x5f, 0x5e, 0x5b, 0x5d, 0xc3 });
        },
        4 => {
            oAAddImm(g, 13, 13, @intCast(g.framesize));
            g32(g, 0xe8bd8030);
        },
        5 => {
            oAAddImm(g, 13, 13, @intCast(g.framesize));
            g32(g, oThumbHw(0xbd30, 0xbf00));
        },
        6 => {
            oRI(g, 0x03, 1, 3, 2, @as(i32, @intCast(g.framesize)) - 8);
            oRI(g, 0x03, 18, 3, 2, @as(i32, @intCast(g.framesize)) - 16);
            oRI(g, 0x03, 19, 3, 2, @as(i32, @intCast(g.framesize)) - 24);
            oRAddImm(g, 2, 2, @intCast(g.framesize));
            g32(g, 0x00008067);
        },
        else => {
            oLI(g, 0x28c00000, 1, 3, @as(i32, @intCast(g.framesize)) - 8);
            oLI(g, 0x28c00000, 23, 3, @as(i32, @intCast(g.framesize)) - 16);
            oLI(g, 0x28c00000, 24, 3, @as(i32, @intCast(g.framesize)) - 24);
            oLAddImm(g, 3, 3, @intCast(g.framesize));
            g32(g, 0x4c000020);
        },
    }
}
fn oCallEntry(g: *Gen) void {
    const off: i32 = @intCast(8 * g.ctx.nslots);
    switch (g.arch) {
        3 => {
            const off3: i32 = @intCast(8 * (g.ctx.nslots + @as(usize, @intCast(g.ctx.callcap)) - 1));
            gseq(g, &[_]u8{ 0x83, 0xec, 0x08, 0x8d, 0x85 });
            g32(g, @bitCast(@as(i32, -(24 + off3))));
            gseq(g, &[_]u8{ 0x50, 0xe8 });
            g32(g, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(gpos(g) + 4))))));
            gseq(g, &[_]u8{ 0x83, 0xc4, 0x0c });
        },
        4 => {
            oAAddImm(g, 0, 13, @intCast(off));
            const rel: i64 = -@as(i64, @intCast(gpos(g))) - 8;
            if (@divTrunc(rel, 4) < -8388608 or @divTrunc(rel, 4) > 8388607) g.err = abi.ERR_INVALID;
            g32(g, 0xeb000000 | (@as(u32, @bitCast(@as(i32, @intCast(@divTrunc(rel, 4))))) & 0x00ffffff));
        },
        5 => {
            oAAddImm(g, 0, 13, @intCast(off));
            const offv: i64 = -@as(i64, @intCast(gpos(g))) - 4;
            if (offv < -16777216 or offv > 16777214) g.err = abi.ERR_INVALID;
            const u: u32 = @bitCast(@as(i32, @intCast(offv)));
            const s: u32 = (u >> 24) & 1;
            const bi1: u32 = (u >> 23) & 1;
            const bi2: u32 = (u >> 22) & 1;
            const j1: u32 = 1 ^ bi1 ^ s;
            const j2: u32 = 1 ^ bi2 ^ s;
            g32(g, oThumbHw(0xf000 | (s << 10) | ((u >> 12) & 0x3ff), 0xd000 | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff)));
        },
        6 => {
            oRAddImm(g, 10, 2, off);
            const rel: i64 = -@as(i64, @intCast(gpos(g)));
            if (rel < -1048576 or rel > 1048574) g.err = abi.ERR_INVALID;
            const u: u32 = @bitCast(@as(i32, @intCast(rel)));
            g32(g, ((u >> 20) & 1) << 31 | ((u >> 1) & 0x3ff) << 21 | ((u >> 11) & 1) << 20 | ((u >> 12) & 0xff) << 12 | (1 << 7) | 0x6f);
        },
        else => {
            oLAddImm(g, 4, 3, off);
            const rel: i64 = -@as(i64, @intCast(gpos(g)));
            const words: i64 = @divTrunc(rel, 4);
            if (words < -33554432 or words > 33554431) g.err = abi.ERR_INVALID;
            const u: u32 = @bitCast(@as(i32, @intCast(words)));
            g32(g, 0x54000000 | ((u & 0xffff) << 10) | ((u >> 16) & 0x3ff));
        },
    }
}
fn oJumpZeroPatch(g: *Gen) usize {
    switch (g.arch) {
        3 => {
            gseq(g, &[_]u8{ 0x66, 0x0f, 0x57, 0xc9, 0x66, 0x0f, 0x2e, 0xc1, 0x7a, 0x06, 0x0f, 0x84 });
            const p = gpos(g);
            g32(g, 0);
            return p;
        },
        4 => {
            oAv32(g, 0xeeb50b40);
            oAv32(g, 0xeef1fa10);
            const p = gpos(g);
            g32(g, 0x0a000000);
            return p;
        },
        5 => {
            oAv32(g, 0xeeb50b40);
            oAv32(g, 0xeef1fa10);
            const p = gpos(g);
            g32(g, oThumbHw(0xf000, 0x8000));
            return p;
        },
        6 => {
            oRR(g, 0x53, 0, 0, 0, 0, 0x79);
            oRR(g, 0x53, 5, 2, 10, 0, 0x51);
            oRB(g, 1, 5, 0, 8);
            const p = gpos(g);
            g32(g, 0x6f);
            return p;
        },
        else => {
            g32(g, 0x0114a800 | 1);
            g32(g, 0x0c200000 | (2 << 16) | (1 << 10) | 0);
            g32(g, 0x0114dc00 | 12);
            g32(g, 0x58000000 | (2 << 10) | (12 << 5) | 0);
            const p = gpos(g);
            g32(g, 0x50000000);
            return p;
        },
    }
}
fn oPatchJumpZero(g: *Gen, patch_pos: usize, target: usize) void {
    if (g.err != abi.OK) return;
    const data = g.out.data orelse {
        g.err = abi.ERR_OOM;
        return;
    };
    if (g.out.len < g.base or patch_pos > g.out.len - g.base or g.out.len - g.base - patch_pos < 4) {
        g.err = abi.ERR_INVALID;
        return;
    }
    const dst: [*]u8 = data + g.base + patch_pos;
    const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(patch_pos));
    const in_range = switch (g.arch) {
        3 => rel - 4 >= -2147483648 and rel - 4 <= 2147483647,
        4 => (rel - 8) & 3 == 0 and @divTrunc(rel - 8, 4) >= -8388608 and @divTrunc(rel - 8, 4) <= 8388607,
        5 => rel - 4 >= -1048576 and rel - 4 <= 1048574 and (rel - 4) & 1 == 0,
        6 => rel >= -1048576 and rel <= 1048574 and rel & 1 == 0,
        else => rel & 3 == 0 and @divTrunc(rel, 4) >= -33554432 and @divTrunc(rel, 4) <= 33554431,
    };
    if (!in_range) {
        g.err = abi.ERR_INVALID;
        return;
    }
    var v: u32 = 0;
    switch (g.arch) {
        3 => {
            v = @bitCast(@as(i32, @intCast(rel - 4)));
        },
        4 => {
            v = 0x0a000000 | (@as(u32, @bitCast(@as(i32, @intCast(@divTrunc(rel - 8, 4))))) & 0x00ffffff);
        },
        5 => {
            const off: i64 = rel - 4;
            const u: u32 = @bitCast(@as(i32, @intCast(off)));
            const s: u32 = (u >> 20) & 1;
            const hw1: u32 = 0xf000 | (s << 10) | ((u >> 12) & 0x3f);
            const hw2: u32 = 0x8000 | (((u >> 18) & 1) << 13) | (((u >> 19) & 1) << 11) | ((u >> 1) & 0x7ff);
            v = (hw2 << 16) | hw1;
        },
        6 => {
            const u: u32 = @bitCast(@as(i32, @intCast(rel)));
            v = ((u >> 20) & 1) << 31 | ((u >> 1) & 0x3ff) << 21 | ((u >> 11) & 1) << 20 | ((u >> 12) & 0xff) << 12 | 0x6f;
        },
        else => {
            const words: i64 = @divTrunc(rel, 4);
            const u: u32 = @bitCast(@as(i32, @intCast(words)));
            v = 0x50000000 | ((u & 0xffff) << 10) | ((u >> 16) & 0x3ff);
        },
    }
    dst[0] = @truncate(v);
    dst[1] = @truncate(v >> 8);
    dst[2] = @truncate(v >> 16);
    dst[3] = @truncate(v >> 24);
}
fn loadValue(g: *Gen, id_in: i32, d: u32) void {
    const ctx = g.ctx;
    const id = resolve(ctx, id_in);
    const n = &ctx.nodes.?[@intCast(id)];
    if (g.arch >= 3) {
        switch (n.op) {
            ND_CONST => oLoadConst(g, d, @bitCast(n.imm)),
            ND_ARG => oLoadArg(g, d, n.arg),
            else => oLoadSlot(g, d, @intCast(n.slot)),
        }
    } else if (g.arch == 1) {
        switch (n.op) {
            ND_CONST => {
                gseq(g, &[_]u8{ 0x48, 0xb8 });
                const bits: u64 = @bitCast(n.imm);
                var i: u6 = 0;
                while (i < 8) : (i += 1) g8(g, @truncate(bits >> (8 * i)));
                gseq(g, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e });
                g8(g, 0xc0 | @as(u8, @intCast(d << 3)));
            },
            ND_ARG => {
                gseq(g, &[_]u8{ 0xf2, 0x49, 0x0f, 0x10 });
                g8(g, 0x84 | @as(u8, @intCast(d << 3)));
                g8(g, 0x24);
                g32(g, @intCast(8 * n.arg));
            },
            else => {
                if (n.reg >= 0) {
                    xMovsdReg(g, d, @intCast(n.reg + 2));
                } else {
                    xLoadSlot(g, d, @intCast(n.slot));
                }
            },
        }
    } else {
        switch (n.op) {
            ND_CONST => {
                aMovImm64(g, 9, @bitCast(n.imm));
                g32(g, 0x9e670000 | (9 << 5) | d);
            },
            ND_ARG => {
                const off: usize = @intCast(8 * n.arg);
                if (off <= 32760) {
                    g32(g, 0xfd400000 | (@as(u32, @intCast(off / 8)) << 10) | (19 << 5) | d);
                } else {
                    aMovImm64(g, 9, off);
                    g32(g, 0x8b090273);
                    g32(g, 0xfd400120 | d);
                }
            },
            else => {
                if (n.reg >= 0) {
                    if (d != @as(u32, @intCast(n.reg + 2))) {
                        g32(g, 0x1e604000 | (@as(u32, @intCast(n.reg + 2)) << 5) | d);
                    }
                } else {
                    aLoadSlot(g, d, @intCast(n.slot));
                }
            },
        }
    }
}

fn storeDest(g: *Gen, id: i32, s: u32) void {
    const n = &g.ctx.nodes.?[@intCast(id)];
    if (g.arch >= 3) {
        oStoreSlot(g, @intCast(n.slot), s);
    } else if (g.arch == 1) {
        if (n.reg >= 0) {
            xMovsdReg(g, @intCast(n.reg + 2), s);
        } else {
            xStoreSlot(g, @intCast(n.slot), s);
        }
    } else {
        if (n.reg >= 0) {
            const d: u32 = @intCast(n.reg + 2);
            if (d != s) g32(g, 0x1e604000 | (s << 5) | d);
        } else {
            aStoreSlot(g, @intCast(n.slot), s);
        }
    }
}

fn destReg(g: *Gen, id: i32) u32 {
    const n = &g.ctx.nodes.?[@intCast(id)];
    if (n.reg >= 0) return @intCast(n.reg + 2);
    return 0;
}

fn oCallHelper(g: *Gen, addr: usize, nargs: usize) void {
    const ctx = g.ctx;
    const t0 = ctx.nslots + @as(usize, @intCast(ctx.callcap)) + ctx.max_phis;
    switch (g.arch) {
        3 => {
            if (nargs == 0) {
                gseq(g, &[_]u8{ 0x83, 0xec, 0x0c });
            } else if (nargs == 1) {
                gseq(g, &[_]u8{ 0x83, 0xec, 0x0c, 0xf2, 0x0f, 0x11, 0x04, 0x24 });
            } else {
                gseq(g, &[_]u8{ 0x83, 0xec, 0x0c, 0xf2, 0x0f, 0x11, 0x04, 0x24, 0xf2, 0x0f, 0x11, 0x4c, 0x24, 0x08 });
            }
            g8(g, 0xb8);
            g32(g, @truncate(addr));
            gseq(g, &[_]u8{ 0xff, 0xd0 });
            gseq(g, &[_]u8{ 0x83, 0xc4, 0x0c });
            gseq(g, &[_]u8{ 0xdd, 0x9d });
            g32(g, @bitCast(@as(i32, @intCast(-24 - 8 * @as(i64, @intCast(t0))))));
            oLoadSlot(g, 0, t0);
        },
        4, 5 => {
            oALoadImm(g, 12, @truncate(addr));
            if (oThumb(g)) {
                g32(g, oThumbHw(0x47e0, 0xbf00));
            } else {
                g32(g, 0xe12fff3c);
            }
        },
        6 => {
            oRLi64(g, 5, addr);
            g32(g, 0x000280e7);
        },
        else => {
            oLLi64(g, 12, addr);
            g32(g, 0x4c000181);
        },
    }
}

fn genNode(g: *Gen, id: i32) void {
    const ctx = g.ctx;
    const n = &ctx.nodes.?[@intCast(id)];
    if (!n.live or n.alias >= 0) return;
    if (n.op == ND_CONST or n.op == ND_ARG or n.op == ND_PHI or n.op == ND_CALL) return;
    const d = destReg(g, id);
    if (n.op == OP_NEG) {
        loadValue(g, n.a, d);
        if (g.arch >= 3) {
            oNeg(g, d);
        } else if (g.arch == 1) {
            gseq(g, &[_]u8{ 0x48, 0xb9 });
            const bits: u64 = 0x8000000000000000;
            var i: u6 = 0;
            while (i < 8) : (i += 1) g8(g, @truncate(bits >> (8 * i)));
            gseq(g, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc9, 0x66, 0x0f, 0x57 });
            g8(g, 0xc0 | @as(u8, @intCast(d << 3)) | 1);
        } else {
            g32(g, 0x1e614000 | (d << 5) | d);
        }
        storeDest(g, id, d);
        return;
    }
    if (n.op == OP_SQRT) {
        loadValue(g, n.a, d);
        if (g.arch >= 3) {
            oSqrt(g, d);
        } else if (g.arch == 1) {
            gseq(g, &[_]u8{ 0xf2, 0x0f, 0x51 });
            g8(g, 0xc0 | @as(u8, @intCast(d << 3)) | @as(u8, @intCast(d)));
        } else {
            g32(g, 0x1e61c000 | (d << 5) | d);
        }
        storeDest(g, id, d);
        return;
    }
    if (n.op == OP_MATH1) {
        loadValue(g, n.a, 0);
        if (g.arch == 1) {
            gseq(g, &[_]u8{ 0x48, 0xb8 });
            const addr: u64 = @intFromPtr(math1Fn(n.arg).?);
            var i: u6 = 0;
            while (i < 8) : (i += 1) g8(g, @truncate(addr >> (8 * i)));
            gseq(g, &[_]u8{ 0xff, 0xd0 });
        } else if (g.arch == 2) {
            aMovImm64(g, 9, @intFromPtr(math1Fn(n.arg).?));
            g32(g, 0xd63f0120);
        } else {
            oCallHelper(g, @intFromPtr(math1Fn(n.arg).?), 1);
        }
        storeDest(g, id, 0);
        return;
    }
    if (n.op == OP_RANDOM) {
        const rf = optRandomFn() orelse {
            g.err = abi.ERR_UNSUPPORTED;
            return;
        };
        if (g.arch == 1) {
            gseq(g, &[_]u8{ 0x48, 0xb8 });
            const addr: u64 = @intFromPtr(rf);
            var i: u6 = 0;
            while (i < 8) : (i += 1) g8(g, @truncate(addr >> (8 * i)));
            gseq(g, &[_]u8{ 0xff, 0xd0 });
        } else if (g.arch == 2) {
            aMovImm64(g, 9, @intFromPtr(rf));
            g32(g, 0xd63f0120);
        } else {
            oCallHelper(g, @intFromPtr(rf), 0);
        }
        storeDest(g, id, 0);
        return;
    }
    if (n.op == OP_MATH2) {
        loadValue(g, n.a, 0);
        loadValue(g, n.b, 1);
        if (g.arch == 1) {
            gseq(g, &[_]u8{ 0x48, 0xb8 });
            const addr: u64 = @intFromPtr(math2Fn(n.arg).?);
            var i: u6 = 0;
            while (i < 8) : (i += 1) g8(g, @truncate(addr >> (8 * i)));
            gseq(g, &[_]u8{ 0xff, 0xd0 });
        } else if (g.arch == 2) {
            aMovImm64(g, 9, @intFromPtr(math2Fn(n.arg).?));
            g32(g, 0xd63f0120);
        } else {
            oCallHelper(g, @intFromPtr(math2Fn(n.arg).?), 2);
        }
        storeDest(g, id, 0);
        return;
    }
    if (n.op == OP_MOD) {
        loadValue(g, n.a, 0);
        loadValue(g, n.b, 1);
        if (g.arch == 1) {
            gseq(g, &[_]u8{ 0x48, 0xb8 });
            const addr: u64 = @intFromPtr(&fmod);
            var i: u6 = 0;
            while (i < 8) : (i += 1) g8(g, @truncate(addr >> (8 * i)));
            gseq(g, &[_]u8{ 0xff, 0xd0 });
        } else if (g.arch == 2) {
            aMovImm64(g, 9, @intFromPtr(&fmod));
            g32(g, 0xd63f0120);
        } else {
            oMod(g);
        }
        storeDest(g, id, 0);
        return;
    }
    if (n.op >= OP_LT and n.op <= OP_NE) {
        loadValue(g, n.a, 0);
        loadValue(g, n.b, 1);
        if (g.arch >= 3) {
            oCompare(g, n.op);
        } else if (g.arch == 1) {
            gseq(g, &[_]u8{ 0x31, 0xc0, 0x66, 0x0f, 0x2e, 0xc1, 0x0f });
            g8(g, if (n.op == OP_LT) 0x92 else if (n.op == OP_LE) 0x96 else if (n.op == OP_GT) 0x97 else if (n.op == OP_GE) 0x93 else if (n.op == OP_EQ) 0x94 else 0x95);
            g8(g, 0xc0);
            if (n.op == OP_LT or n.op == OP_LE or n.op == OP_GE or n.op == OP_EQ) {
                gseq(g, &[_]u8{ 0x7b, 0x02, 0x30, 0xc0 });
            }
            if (n.op == OP_NE) {
                gseq(g, &[_]u8{ 0x7b, 0x02, 0xb0, 0x01 });
            }
            gseq(g, &[_]u8{ 0x0f, 0xb6, 0xc0, 0xf2, 0x0f, 0x2a, 0xc0 });
        } else {
            const cond_inv: u32 = if (n.op == OP_LT or n.op == OP_GT) 2 else if (n.op == OP_LE or n.op == OP_GE) 8 else if (n.op == OP_EQ) 1 else 0;
            const swap = n.op == OP_GT or n.op == OP_GE;
            if (swap) {
                g32(g, 0x1e602000 | (0 << 16) | (1 << 5));
            } else {
                g32(g, 0x1e602000 | (1 << 16) | (0 << 5));
            }
            g32(g, 0x9a9f07e0 | (cond_inv << 12) | 9);
            g32(g, 0x9e620000 | (9 << 5) | 0);
        }
        storeDest(g, id, 0);
        return;
    }
    loadValue(g, n.a, d);
    loadValue(g, n.b, 1);
    if (g.arch >= 3) {
        oBinop(g, n.op, d);
    } else if (g.arch == 1) {
        gseq(g, &[_]u8{ 0xf2, 0x0f });
        g8(g, if (n.op == OP_ADD) 0x58 else if (n.op == OP_SUB) 0x5c else if (n.op == OP_MUL) 0x59 else 0x5e);
        g8(g, 0xc0 | @as(u8, @intCast(d << 3)) | 1);
    } else {
        const base: u32 = if (n.op == OP_ADD) 0x1e602800 else if (n.op == OP_SUB) 0x1e603800 else if (n.op == OP_MUL) 0x1e600800 else 0x1e601800;
        g32(g, base | (1 << 16) | (d << 5) | d);
    }
    storeDest(g, id, d);
}

fn genPhiCopies(g: *Gen, succ_idx: i32, pred_idx: i32) void {
    const ctx = g.ctx;
    if (succ_idx < 0 or @as(usize, @intCast(succ_idx)) >= ctx.nblocks) return;
    const succ = &ctx.blocks.?[@intCast(succ_idx)];
    if (!succ.has_phis) return;
    var pi: i32 = -1;
    var lo: usize = 0;
    var hi: usize = succ.npreds;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (succ.preds.?[mid] < pred_idx) {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    if (lo < succ.npreds and succ.preds.?[lo] == pred_idx) pi = @intCast(lo);
    if (pi < 0) return;
    var t: usize = 0;
    var count: usize = 0;
    var kind: usize = 0;
    while (kind < 2) : (kind += 1) {
        const cnt: usize = if (kind == 0) @intCast(ctx.nlocals) else @intCast(succ.entry_depth);
        var j: usize = 0;
        while (j < cnt) : (j += 1) {
            const phi_id = if (kind == 0) succ.phi_locals.?[j] else succ.phi_stack.?[j];
            const phi = &ctx.nodes.?[@intCast(phi_id)];
            if (phi.alias >= 0 or !phi.live) continue;
            g.phi_ids.?[count] = phi_id;
            g.phi_ops.?[count] = resolve(ctx, phi.phi_ops.?[@intCast(pi)]);
            count += 1;
        }
    }
    const temp_base = ctx.nslots + @as(usize, @intCast(ctx.callcap));
    t = 0;
    while (t < count) : (t += 1) {
        loadValue(g, g.phi_ops.?[t], 0);
        if (g.arch >= 3) {
            oStoreSlot(g, temp_base + t, 0);
        } else if (g.arch == 1) {
            xStoreSlot(g, temp_base + t, 0);
        } else {
            aStoreSlot(g, temp_base + t, 0);
        }
    }
    t = 0;
    while (t < count) : (t += 1) {
        if (g.arch >= 3) {
            oLoadSlot(g, 0, temp_base + t);
        } else if (g.arch == 1) {
            xLoadSlot(g, 0, temp_base + t);
        } else {
            aLoadSlot(g, 0, temp_base + t);
        }
        storeDest(g, g.phi_ids.?[t], 0);
    }
}

fn genJump(g: *Gen, target_block: i32) void {
    if (g.arch >= 3) {
        oJump(g, target_block);
    } else if (g.arch == 1) {
        g8(g, 0xe9);
        gfix(g, target_block);
        g32(g, 0);
    } else {
        gfix(g, target_block);
        g32(g, 0x14000000);
    }
}

fn genPrologue(g: *Gen) void {
    if (g.arch >= 3) {
        oPrologue(g);
    } else if (g.arch == 1) {
        gseq(g, &[_]u8{ 0x55, 0x48, 0x89, 0xe5, 0x53, 0x41, 0x54 });
        gseq(g, &[_]u8{ 0x48, 0x81, 0xec });
        g32(g, @intCast(g.framesize));
        gseq(g, &[_]u8{ 0x49, 0x89, if (is_windows_x64) 0xcc else 0xfc });
    } else {
        g32(g, 0xa9bf7bfd);
        g32(g, 0x910003fd);
        g32(g, 0xa9bf53f3);
        if (g.framesize <= 4095) {
            g32(g, 0xd10003ff | (@as(u32, @intCast(g.framesize)) << 10));
        } else if (g.framesize % 4096 == 0 and g.framesize / 4096 <= 4095) {
            g32(g, 0xd14003ff | (@as(u32, @intCast(g.framesize / 4096)) << 10));
        } else {
            aMovImm64(g, 9, g.framesize);
            g32(g, 0xcb2963ff);
        }
        g32(g, 0xaa0003f3);
    }
}

fn genEpilogue(g: *Gen) void {
    if (g.arch >= 3) {
        oEpilogue(g);
    } else if (g.arch == 1) {
        gseq(g, &[_]u8{ 0x48, 0x81, 0xc4 });
        g32(g, @intCast(g.framesize));
        gseq(g, &[_]u8{ 0x41, 0x5c, 0x5b, 0x5d, 0xc3 });
    } else {
        if (g.framesize <= 4095) {
            g32(g, 0x910003ff | (@as(u32, @intCast(g.framesize)) << 10));
        } else if (g.framesize % 4096 == 0 and g.framesize / 4096 <= 4095) {
            g32(g, 0x914003ff | (@as(u32, @intCast(g.framesize / 4096)) << 10));
        } else {
            aMovImm64(g, 9, g.framesize);
            g32(g, 0x8b2963ff);
        }
        g32(g, 0xa8c153f3);
        g32(g, 0xa8c17bfd);
        g32(g, 0xd65f03c0);
    }
}

fn optAtomicAdd(g: *Gen, addr: usize, delta: i32) void {
    aMovImm64(g, 9, addr);
    g32(g, 0x885ffd2a);
    if (delta >= 0) {
        g32(g, 0x1100054a);
    } else {
        g32(g, 0x5100054a);
    }
    g32(g, 0x880bfd2a);
    g32(g, 0x35ffffab);
}
fn optPatch32(g: *Gen, pos: usize, v: u32) void {
    if (g.err != abi.OK) return;
    const data = g.out.data orelse {
        g.err = abi.ERR_OOM;
        return;
    };
    if (g.out.len < g.base or pos > g.out.len - g.base or g.out.len - g.base - pos < 4) {
        g.err = abi.ERR_INVALID;
        return;
    }
    const dst: [*]u8 = data + g.base + pos;
    dst[0] = @truncate(v);
    dst[1] = @truncate(v >> 8);
    dst[2] = @truncate(v >> 16);
    dst[3] = @truncate(v >> 24);
}
fn oPatchArchJump(g: *Gen, pos: usize, target: usize, cond_branch: bool) void {
    if (g.err != abi.OK) return;
    const data = g.out.data orelse {
        g.err = abi.ERR_OOM;
        return;
    };
    if (g.out.len < g.base or pos > g.out.len - g.base or g.out.len - g.base - pos < 4) {
        g.err = abi.ERR_INVALID;
        return;
    }
    const dst: [*]u8 = data + g.base + pos;
    const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(pos));
    const in_range = switch (g.arch) {
        3 => rel - 4 >= -2147483648 and rel - 4 <= 2147483647,
        4 => (rel - 8) & 3 == 0 and @divTrunc(rel - 8, 4) >= -8388608 and @divTrunc(rel - 8, 4) <= 8388607,
        5 => (rel - 4) & 1 == 0 and (if (cond_branch) rel - 4 >= -1048576 and rel - 4 <= 1048574 else rel - 4 >= -16777216 and rel - 4 <= 16777214),
        6 => rel & 1 == 0 and (if (cond_branch) rel >= -4096 and rel <= 4094 else rel >= -1048576 and rel <= 1048574),
        else => rel & 3 == 0 and @divTrunc(rel, 4) >= -33554432 and @divTrunc(rel, 4) <= 33554431,
    };
    if (!in_range) {
        g.err = abi.ERR_INVALID;
        return;
    }
    var v: u32 = 0;
    switch (g.arch) {
        3 => {
            v = @bitCast(@as(i32, @intCast(rel - 4)));
        },
        4 => {
            const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
            v = (old & 0xff000000) | (@as(u32, @bitCast(@as(i32, @intCast(@divTrunc(rel - 8, 4))))) & 0x00ffffff);
        },
        5 => {
            const off: i64 = rel - 4;
            const u: u32 = @bitCast(@as(i32, @intCast(off)));
            const sbit: u32 = (u >> 24) & 1;
            if (cond_branch) {
                const hw1_old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8);
                const hw1: u32 = (hw1_old & 0xfbc0) | (((u >> 20) & 1) << 10) | ((u >> 12) & 0x3f);
                const hw2: u32 = 0x8000 | (((u >> 18) & 1) << 13) | (((u >> 19) & 1) << 11) | ((u >> 1) & 0x7ff);
                v = (hw2 << 16) | hw1;
            } else {
                const j1: u32 = 1 ^ ((u >> 23) & 1) ^ sbit;
                const j2: u32 = 1 ^ ((u >> 22) & 1) ^ sbit;
                const hw1: u32 = 0xf000 | (sbit << 10) | ((u >> 12) & 0x3ff);
                const hw2: u32 = 0x9000 | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff);
                v = (hw2 << 16) | hw1;
            }
        },
        6 => {
            const u: u32 = @bitCast(@as(i32, @intCast(rel)));
            if (cond_branch) {
                const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
                v = (old & 0x01fff07f) | (((u >> 12) & 1) << 31) | (((u >> 5) & 0x3f) << 25) | (((u >> 1) & 0xf) << 8) | (((u >> 11) & 1) << 7);
            } else {
                v = ((u >> 20) & 1) << 31 | ((u >> 1) & 0x3ff) << 21 | ((u >> 11) & 1) << 20 | ((u >> 12) & 0xff) << 12 | 0x6f;
            }
        },
        else => {
            const words: i64 = @divTrunc(rel, 4);
            const u: u32 = @bitCast(@as(i32, @intCast(words)));
            if (cond_branch) {
                const old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8) | (@as(u32, dst[2]) << 16) | (@as(u32, dst[3]) << 24);
                v = (old & 0xfc0003ff) | ((u & 0xffff) << 10);
            } else {
                v = 0x50000000 | ((u & 0xffff) << 10) | ((u >> 16) & 0x3ff);
            }
        },
    }
    dst[0] = @truncate(v);
    dst[1] = @truncate(v >> 8);
    dst[2] = @truncate(v >> 16);
    dst[3] = @truncate(v >> 24);
}
fn oDepthAtomic(g: *Gen, addr: usize, delta: i32) void {
    switch (g.arch) {
        3 => {
            g8(g, 0xb8);
            g32(g, @truncate(addr));
            gseq(g, if (delta >= 0) &[_]u8{ 0xf0, 0xff, 0x00 } else &[_]u8{ 0xf0, 0xff, 0x08 });
        },
        4, 5 => {
            oALoadImm(g, 0, @truncate(addr));
            const retry = gpos(g);
            oAw(g, 0xe1901f9f, oThumbHw(0xe850, 0x1f00));
            oAw(g, if (delta >= 0) 0xe2811001 else 0xe2411001, if (delta >= 0) oThumbHw(0xf101, 0x0101) else oThumbHw(0xf1a1, 0x0101));
            oAw(g, 0xe1802f91, oThumbHw(0xe840, 0x1200));
            oAw(g, 0xe3520000, oThumbHw(0x2a00, 0xbf00));
            const patch = gpos(g);
            oAw(g, 0x1a000000, oThumbHw(0xf040, 0x8000));
            oPatchArchJump(g, patch, retry, true);
        },
        6 => {
            oRLi64(g, 5, addr);
            oRI(g, 0x13, 6, 0, 0, delta);
            g32(g, 0x0662a3af);
            oRI(g, 0x13, 7, 0, 7, delta);
        },
        else => {
            oLLi64(g, 12, addr);
            oLLi64(g, 14, @bitCast(@as(i64, delta)));
            g32(g, 0x38610000 | (14 << 10) | (12 << 5) | 13);
            oLI(g, 0x02800000, 13, 13, delta);
        },
    }
}
fn oDepthGuardEnter(g: *Gen, st: OptDepthState) usize {
    const depth_addr = @intFromPtr(st.depth.?);
    const overflow_addr = @intFromPtr(st.overflow.?);
    switch (g.arch) {
        3 => {
            oDepthAtomic(g, depth_addr, 1);
            gseq(g, &[_]u8{ 0x81, 0x38 });
            g32(g, st.limit);
            gseq(g, &[_]u8{ 0x0f, 0x86 });
            const patch = gpos(g);
            g32(g, 0);
            oDepthAtomic(g, depth_addr, -1);
            oDepthAtomic(g, overflow_addr, 1);
            oLoadConst(g, 0, 0x7ff8000000000001);
            g8(g, 0xe9);
            const done_patch = gpos(g);
            g32(g, 0);
            oPatchArchJump(g, patch, gpos(g), true);
            return done_patch;
        },
        4, 5 => {
            oDepthAtomic(g, depth_addr, 1);
            if (st.limit <= 0xff) {
                oAw(g, 0xe3510000 | st.limit, oThumbHw(0xf1b1, 0x0f00 | st.limit));
            } else if (!oThumb(g) and oAImmRot(st.limit) != null) {
                g32(g, 0xe3510000 | oAImmRot(st.limit).?);
            } else {
                oALoadImm(g, 3, st.limit);
                oAw(g, 0xe1510003, oThumbHw(0x4299, 0xbf00));
            }
            const patch = gpos(g);
            oAw(g, 0x9a000000, oThumbHw(0xf240, 0x8000));
            oDepthAtomic(g, depth_addr, -1);
            oDepthAtomic(g, overflow_addr, 1);
            oLoadConst(g, 0, 0x7ff8000000000001);
            const done_patch = gpos(g);
            oAw(g, 0xea000000, oThumbHw(0xf000, 0x9000));
            oPatchArchJump(g, patch, gpos(g), true);
            return done_patch;
        },
        6 => {
            oDepthAtomic(g, depth_addr, 1);
            oRLi64(g, 28, st.limit);
            const patch = gpos(g);
            oRB(g, 7, 28, 7, 0);
            oDepthAtomic(g, depth_addr, -1);
            oDepthAtomic(g, overflow_addr, 1);
            oLoadConst(g, 0, 0x7ff8000000000001);
            const done_patch = gpos(g);
            g32(g, 0x6f);
            oPatchArchJump(g, patch, gpos(g), true);
            return done_patch;
        },
        else => {
            oDepthAtomic(g, depth_addr, 1);
            oLLi64(g, 14, st.limit);
            const patch = gpos(g);
            g32(g, 0x6c000000 | (14 << 5) | 13);
            oDepthAtomic(g, depth_addr, -1);
            oDepthAtomic(g, overflow_addr, 1);
            oLoadConst(g, 0, 0x7ff8000000000001);
            const done_patch = gpos(g);
            g32(g, 0x50000000);
            oPatchArchJump(g, patch, gpos(g), true);
            return done_patch;
        },
    }
}
fn oDepthGuardLeave(g: *Gen, st: OptDepthState, done_patch: usize) void {
    oDepthAtomic(g, @intFromPtr(st.depth.?), -1);
    oPatchArchJump(g, done_patch, gpos(g), false);
}

fn optDepthGuardEnter(g: *Gen) usize {
    const st = optDepthState() orelse {
        g.err = abi.ERR_UNSUPPORTED;
        return 0;
    };
    if (g.arch >= 3) {
        return oDepthGuardEnter(g, st);
    } else if (g.arch == 1) {
        gseq(g, &[_]u8{ 0x48, 0xb8 });
        const addr: u64 = @intFromPtr(st.depth.?);
        var i: u6 = 0;
        while (i < 8) : (i += 1) g8(g, @truncate(addr >> (8 * i)));
        gseq(g, &[_]u8{ 0xf0, 0xff, 0x00, 0x81, 0x38 });
        g32(g, st.limit);
        gseq(g, &[_]u8{ 0x0f, 0x86 });
        const patch = gpos(g);
        g32(g, 0);
        gseq(g, &[_]u8{ 0x48, 0xb8 });
        var j: u6 = 0;
        while (j < 8) : (j += 1) g8(g, @truncate(addr >> (8 * j)));
        gseq(g, &[_]u8{ 0xf0, 0xff, 0x08, 0x48, 0xb8 });
        const oaddr: u64 = @intFromPtr(st.overflow.?);
        var k: u6 = 0;
        while (k < 8) : (k += 1) g8(g, @truncate(oaddr >> (8 * k)));
        gseq(g, &[_]u8{ 0xf0, 0xff, 0x00, 0x48, 0xb8 });
        const payload: u64 = 0x7ff8000000000001;
        var m: u6 = 0;
        while (m < 8) : (m += 1) g8(g, @truncate(payload >> (8 * m)));
        gseq(g, &[_]u8{ 0x66, 0x48, 0x0f, 0x6e, 0xc0, 0xe9 });
        const done_patch = gpos(g);
        g32(g, 0);
        const do_call = gpos(g);
        optPatch32(g, patch, @bitCast(@as(i32, @intCast(@as(i64, @intCast(do_call)) - @as(i64, @intCast(patch + 4))))));
        return done_patch;
    } else {
        optAtomicAdd(g, @intFromPtr(st.depth.?), 1);
        if (st.limit <= 4095) {
            g32(g, 0x7100001f | (st.limit << 10) | (10 << 5));
        } else {
            aMovImm64(g, 11, st.limit);
            g32(g, 0x6b0b015f);
        }
        const patch = gpos(g);
        g32(g, 0x54000009);
        optAtomicAdd(g, @intFromPtr(st.depth.?), -1);
        optAtomicAdd(g, @intFromPtr(st.overflow.?), 1);
        aMovImm64(g, 9, 0x7ff8000000000001);
        g32(g, 0x9e670120);
        const done_patch = gpos(g);
        g32(g, 0x14000000);
        const do_call = gpos(g);
        const rel: u32 = @intCast((do_call - patch) / 4);
        optPatch32(g, patch, 0x54000009 | (rel << 5));
        return done_patch;
    }
}
fn optDepthGuardLeave(g: *Gen, done_patch: usize) void {
    const st = optDepthState() orelse {
        g.err = abi.ERR_UNSUPPORTED;
        return;
    };
    if (g.arch >= 3) {
        oDepthGuardLeave(g, st, done_patch);
    } else if (g.arch == 1) {
        gseq(g, &[_]u8{ 0x48, 0xb8 });
        const addr: u64 = @intFromPtr(st.depth.?);
        var i: u6 = 0;
        while (i < 8) : (i += 1) g8(g, @truncate(addr >> (8 * i)));
        gseq(g, &[_]u8{ 0xf0, 0xff, 0x08 });
        const done = gpos(g);
        optPatch32(g, done_patch, @bitCast(@as(i32, @intCast(@as(i64, @intCast(done)) - @as(i64, @intCast(done_patch + 4))))));
    } else {
        optAtomicAdd(g, @intFromPtr(st.depth.?), -1);
        const done = gpos(g);
        const rel: i64 = @divTrunc(@as(i64, @intCast(done)) - @as(i64, @intCast(done_patch)), 4);
        optPatch32(g, done_patch, 0x14000000 | (@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x03ffffff));
    }
}

fn threadedTarget(ctx: *Ctx, start: i32) i32 {
    var cur = start;
    var steps: usize = 0;
    while (cur >= 0 and cur < @as(i32, @intCast(ctx.nblocks)) and steps <= ctx.nblocks) : (steps += 1) {
        const blk = &ctx.blocks.?[@intCast(cur)];
        if (blk.entry_depth < 0 or blk.has_live_nodes) break;
        if (blk.term_op != OP_JMP and blk.term_op != -1) break;
        const nxt = blk.succs[0];
        if (nxt < 0 or nxt == cur or @as(usize, @intCast(nxt)) >= ctx.nblocks) break;
        if (ctx.blocks.?[@intCast(nxt)].has_phis) break;
        cur = nxt;
    }
    return cur;
}
fn genTerminator(g: *Gen, bi: usize) void {
    const ctx = g.ctx;
    const blk = &ctx.blocks.?[bi];
    const epi_block: i32 = @intCast(ctx.nblocks);
    const next_block: i32 = if (bi + 1 < ctx.nblocks) @intCast(bi + 1) else -1;
    switch (blk.term_op) {
        OP_JMP => {
            genPhiCopies(g, blk.succs[0], @intCast(bi));
            const target = threadedTarget(ctx, blk.succs[0]);
            if (target != next_block) genJump(g, target);
        },
        OP_JZ => {
            const fall = blk.succs[0];
            const taken = blk.succs[1];
            if (fall == taken) {
                genPhiCopies(g, fall, @intCast(bi));
                const target = threadedTarget(ctx, fall);
                if (target != next_block) genJump(g, target);
                return;
            }
            {
                const tv_id = resolve(ctx, blk.term_value);
                const tv = if (tv_id >= 0) &ctx.nodes.?[@intCast(tv_id)] else null;
                if (tv != null and tv.?.op == ND_CONST) {
                    const chosen = if (tv.?.imm == 0) taken else fall;
                    genPhiCopies(g, chosen, @intCast(bi));
                    const target = threadedTarget(ctx, chosen);
                    if (target != next_block) genJump(g, target);
                    return;
                }
            }
            loadValue(g, blk.term_value, 0);
            if (g.arch >= 3) {
                const patch_pos = oJumpZeroPatch(g);
                genPhiCopies(g, fall, @intCast(bi));
                genJump(g, threadedTarget(ctx, fall));
                const stub = gpos(g);
                oPatchJumpZero(g, patch_pos, stub);
                genPhiCopies(g, taken, @intCast(bi));
                genJump(g, threadedTarget(ctx, taken));
            } else if (g.arch == 1) {
                gseq(g, &[_]u8{ 0x66, 0x0f, 0x57, 0xc9, 0x66, 0x0f, 0x2e, 0xc1, 0x7a, 0x06, 0x0f, 0x84 });
                const patch_pos = gpos(g);
                g32(g, 0);
                genPhiCopies(g, fall, @intCast(bi));
                genJump(g, threadedTarget(ctx, fall));
                const stub = gpos(g);
                const data = g.out.data.?;
                const rel: i32 = @intCast(@as(i64, @intCast(stub)) - @as(i64, @intCast(patch_pos + 4)));
                const dst: [*]u8 = data + g.base + patch_pos;
                const v: u32 = @bitCast(rel);
                dst[0] = @truncate(v);
                dst[1] = @truncate(v >> 8);
                dst[2] = @truncate(v >> 16);
                dst[3] = @truncate(v >> 24);
                genPhiCopies(g, taken, @intCast(bi));
                genJump(g, threadedTarget(ctx, taken));
            } else {
                g32(g, 0x1e602008);
                const patch_pos = gpos(g);
                g32(g, 0x54000000);
                genPhiCopies(g, fall, @intCast(bi));
                genJump(g, threadedTarget(ctx, fall));
                const stub = gpos(g);
                const data = g.out.data.?;
                const rel: i64 = @divTrunc(@as(i64, @intCast(stub)) - @as(i64, @intCast(patch_pos)), 4);
                const dst: [*]u8 = data + g.base + patch_pos;
                const v: u32 = 0x54000000 | ((@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x7ffff) << 5);
                dst[0] = @truncate(v);
                dst[1] = @truncate(v >> 8);
                dst[2] = @truncate(v >> 16);
                dst[3] = @truncate(v >> 24);
                genPhiCopies(g, taken, @intCast(bi));
                genJump(g, threadedTarget(ctx, taken));
            }
        },
        OP_RET => {
            if (blk.term_value >= 0) {
                loadValue(g, blk.term_value, 0);
            } else if (g.arch >= 3) {
                oZero(g, 0);
            } else if (g.arch == 1) {
                gseq(g, &[_]u8{ 0x66, 0x0f, 0x57, 0xc0 });
            } else {
                g32(g, 0x9e6703e0);
            }
            genJump(g, epi_block);
        },
        OP_CALL_SELF => {
            var t: usize = 0;
            while (t < blk.call_argc) : (t += 1) {
                loadValue(g, blk.call_args.?[t], 0);
                const slot = if (g.arch == 1 or g.arch == 3) ctx.nslots + @as(usize, @intCast(ctx.callcap)) - 1 - t else ctx.nslots + t;
                if (g.arch >= 3) {
                    oStoreSlot(g, slot, 0);
                } else if (g.arch == 1) {
                    xStoreSlot(g, slot, 0);
                } else {
                    aStoreSlot(g, slot, 0);
                }
            }
            t = blk.call_argc;
            while (t < @as(usize, @intCast(ctx.nargs))) : (t += 1) {
                const slot = if (g.arch == 1 or g.arch == 3) ctx.nslots + @as(usize, @intCast(ctx.callcap)) - 1 - t else ctx.nslots + t;
                if (g.arch >= 3) {
                    oZero(g, 0);
                    oStoreSlot(g, slot, 0);
                } else if (g.arch == 1) {
                    gseq(g, &[_]u8{ 0x66, 0x0f, 0x57, 0xc0 });
                    xStoreSlot(g, slot, 0);
                } else {
                    g32(g, 0x9e6703e0);
                    aStoreSlot(g, slot, 0);
                }
            }
            const guard_done: usize = optDepthGuardEnter(g);
            if (g.arch >= 3) {
                oCallEntry(g);
            } else if (g.arch == 1) {
                gseq(g, &[_]u8{ 0x48, 0x8d, if (is_windows_x64) 0x8d else 0xbd });
                g32(g, slotDispX(g, ctx.nslots + @as(usize, @intCast(ctx.callcap)) - 1));
                g8(g, 0xe8);
                g32(g, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(gpos(g) + 4))))));
            } else {
                const off: usize = 8 * ctx.nslots;
                if (off <= 4095) {
                    g32(g, 0x91000000 | (@as(u32, @intCast(off)) << 10) | (31 << 5) | 0);
                } else {
                    aMovImm64(g, 9, off);
                    g32(g, 0x8b2963e0);
                }
                const rel: i64 = -@divTrunc(@as(i64, @intCast(gpos(g))), 4);
                g32(g, 0x94000000 | (@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x03ffffff));
            }
            optDepthGuardLeave(g, guard_done);
            if (blk.call_result >= 0 and ctx.nodes.?[@intCast(blk.call_result)].live) {
                storeDest(g, blk.call_result, 0);
            }
            genPhiCopies(g, blk.succs[0], @intCast(bi));
            const target = threadedTarget(ctx, blk.succs[0]);
            if (target != next_block) genJump(g, target);
        },
        else => {
            genPhiCopies(g, blk.succs[0], @intCast(bi));
            const target = threadedTarget(ctx, blk.succs[0]);
            if (target != next_block) genJump(g, target);
        },
    }
}

fn genOsrStub(g: *Gen, bi: usize) void {
    const ctx = g.ctx;
    const blk = &ctx.blocks.?[bi];
    blk.osr_off = gpos(g);
    blk.has_osr = true;
    genPrologue(g);
    if (g.arch == 2) g32(g, 0xaa0103f4);
    g.seen_stamp += 1;
    var kind: usize = 0;
    while (kind < 2) : (kind += 1) {
        const cnt: usize = if (kind == 0) @intCast(ctx.nlocals) else @intCast(blk.entry_depth);
        var j: usize = 0;
        while (j < cnt) : (j += 1) {
            const raw_id = if (kind == 0) blk.entry_locals.?[j] else blk.entry_stack.?[j];
            const id = resolve(ctx, raw_id);
            if (id < 0) continue;
            const n = &ctx.nodes.?[@intCast(id)];
            if (!n.live or n.op == ND_CONST or n.op == ND_ARG) continue;
            if (g.seen.?[@intCast(id)] == g.seen_stamp) continue;
            g.seen.?[@intCast(id)] = g.seen_stamp;
            const state_idx: usize = if (kind == 0) j else @as(usize, @intCast(ctx.nlocals)) + j;
            if (g.arch >= 3) {
                oLoadState(g, state_idx);
            } else if (g.arch == 1) {
                gseq(g, &[_]u8{ 0xf2, 0x0f, 0x10, if (is_windows_x64) 0x82 else 0x86 });
                g32(g, @intCast(8 * state_idx));
            } else {
                const off: usize = 8 * state_idx;
                if (off <= 32760) {
                    g32(g, 0xfd400000 | (@as(u32, @intCast(off / 8)) << 10) | (20 << 5) | 0);
                } else {
                    aMovImm64(g, 9, off);
                    g32(g, 0x8b090294);
                    g32(g, 0xfd400120);
                }
            }
            storeDest(g, id, 0);
        }
    }
    const rel: i64 = @as(i64, @intCast(blk.code_off)) - @as(i64, @intCast(gpos(g)));
    if (g.arch >= 3) {
        const patch_pos = gpos(g);
        oJump(g, @intCast(bi));
        _ = patch_pos;
    } else if (g.arch == 1) {
        if (rel - 5 < -2147483648 or rel - 5 > 2147483647) g.err = abi.ERR_INVALID;
        g8(g, 0xe9);
        g32(g, @bitCast(@as(i32, @intCast(rel - 5))));
    } else {
        if (rel & 3 != 0 or @divTrunc(rel, 4) < -33554432 or @divTrunc(rel, 4) > 33554431) g.err = abi.ERR_INVALID;
        g32(g, 0x14000000 | (@as(u32, @bitCast(@as(i32, @intCast(@divTrunc(rel, 4))))) & 0x03ffffff));
    }
}

fn generate(ctx: *Ctx, arch: c_int, out: *abi.Buf) c_int {
    var g: Gen = .{ .ctx = ctx, .out = out, .base = out.len, .arch = arch };
    defer c.free(g.fix);
    g.total_slots = ctx.nslots + @as(usize, @intCast(ctx.callcap)) + ctx.max_phis + 2;
    g.framesize = (8 * g.total_slots + 15) & ~@as(usize, 15);
    if (arch >= 3) g.framesize += 64;
    if (arch == 4 or arch == 5) g.framesize += 4;
    if (arch == 1 and is_windows_x64) g.framesize += 32;
    if (g.framesize == 0) g.framesize = 16;
    g.phi_ids = allocI32(ctx.max_phis + 1) orelse return abi.ERR_OOM;
    defer c.free(g.phi_ids);
    g.phi_ops = allocI32(ctx.max_phis + 1) orelse return abi.ERR_OOM;
    defer c.free(g.phi_ops);
    g.seen = allocI32(ctx.nnodes + 1) orelse return abi.ERR_OOM;
    defer c.free(g.seen);
    {
        var hbi: usize = 0;
        while (hbi < ctx.nblocks) : (hbi += 1) {
            const hblk = &ctx.blocks.?[hbi];
            hblk.has_live_nodes = false;
            var ht: usize = 0;
            while (ht < hblk.nnodes) : (ht += 1) {
                const hn = &ctx.nodes.?[@intCast(hblk.node_ids.?[ht])];
                if (hn.block == @as(i32, @intCast(hbi)) and hn.live and hn.alias < 0 and hn.op != ND_CONST and hn.op != ND_ARG and hn.op != ND_PHI and hn.op != ND_CALL) {
                    hblk.has_live_nodes = true;
                    break;
                }
            }
        }
    }
    genPrologue(&g);
    var bi: usize = 0;
    while (bi < ctx.nblocks and g.err == abi.OK) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        blk.code_off = gpos(&g);
        if (blk.entry_depth < 0) {
            genJump(&g, @intCast(ctx.nblocks));
            continue;
        }
        var t: usize = 0;
        while (t < blk.nnodes and g.err == abi.OK) : (t += 1) {
            const id = blk.node_ids.?[t];
            if (ctx.nodes.?[@intCast(id)].block != @as(i32, @intCast(bi))) continue;
            genNode(&g, id);
        }
        genTerminator(&g, bi);
    }
    const epi_off = gpos(&g);
    genEpilogue(&g);
    {
        var osr_budget: usize = 65536;
        bi = 0;
        while (bi < ctx.nblocks and g.err == abi.OK) : (bi += 1) {
            const blk = &ctx.blocks.?[bi];
            if (blk.entry_depth < 0) continue;
            const cost: usize = @as(usize, @intCast(ctx.nlocals)) + @as(usize, @intCast(blk.entry_depth)) + 1;
            if (cost > osr_budget) {
                ctx.osr_omitted += 1;
                continue;
            }
            osr_budget -= cost;
            genOsrStub(&g, bi);
        }
    }
    if (g.err != abi.OK) {
        out.len = g.base;
        return g.err;
    }
    const data = out.data orelse {
        out.len = g.base;
        return abi.ERR_OOM;
    };
    var fi: usize = 0;
    while (fi < g.nfix) : (fi += 1) {
        const f = g.fix.?[fi];
        const target: usize = if (f.block >= @as(i32, @intCast(ctx.nblocks))) epi_off else ctx.blocks.?[@intCast(f.block)].code_off;
        if (out.len < g.base or f.pos > out.len - g.base or out.len - g.base - f.pos < 4) {
            out.len = g.base;
            return abi.ERR_INVALID;
        }
        const dst: [*]u8 = data + g.base + f.pos;
        if (arch == 1 or arch == 3) {
            const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos + 4));
            if (rel < -2147483648 or rel > 2147483647) {
                out.len = g.base;
                return abi.ERR_INVALID;
            }
            const v: u32 = @bitCast(@as(i32, @intCast(rel)));
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (arch == 4) {
            const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos));
            if (@divTrunc(rel - 8, 4) < -8388608 or @divTrunc(rel - 8, 4) > 8388607) { out.len = g.base; return abi.ERR_INVALID; }
            const v: u32 = 0xea000000 | (@as(u32, @bitCast(@as(i32, @intCast(@divTrunc(rel - 8, 4))))) & 0x00ffffff);
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (arch == 5) {
            const off: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos)) - 4;
            if (off < -16777216 or off > 16777214) { out.len = g.base; return abi.ERR_INVALID; }
            const u: u32 = @bitCast(@as(i32, @intCast(off)));
            const sbit: u32 = (u >> 24) & 1;
            const j1: u32 = 1 ^ ((u >> 23) & 1) ^ sbit;
            const j2: u32 = 1 ^ ((u >> 22) & 1) ^ sbit;
            const hw1: u32 = 0xf000 | (sbit << 10) | ((u >> 12) & 0x3ff);
            const hw2: u32 = 0x9000 | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff);
            const v: u32 = (hw2 << 16) | hw1;
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (arch == 6) {
            const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos));
            if (rel < -1048576 or rel > 1048574) { out.len = g.base; return abi.ERR_INVALID; }
            const u: u32 = @bitCast(@as(i32, @intCast(rel)));
            const v: u32 = ((u >> 20) & 1) << 31 | ((u >> 1) & 0x3ff) << 21 | ((u >> 11) & 1) << 20 | ((u >> 12) & 0xff) << 12 | 0x6f;
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else if (arch == 7) {
            const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos));
            const words: i64 = @divTrunc(rel, 4);
            if (words < -33554432 or words > 33554431) { out.len = g.base; return abi.ERR_INVALID; }
            const u: u32 = @bitCast(@as(i32, @intCast(words)));
            const v: u32 = 0x50000000 | ((u & 0xffff) << 10) | ((u >> 16) & 0x3ff);
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        } else {
            const rel: i64 = @divTrunc(@as(i64, @intCast(target)) - @as(i64, @intCast(f.pos)), 4);
            if (rel < -33554432 or rel > 33554431) { out.len = g.base; return abi.ERR_INVALID; }
            const v: u32 = 0x14000000 | (@as(u32, @bitCast(@as(i32, @intCast(rel)))) & 0x03ffffff);
            dst[0] = @truncate(v);
            dst[1] = @truncate(v >> 8);
            dst[2] = @truncate(v >> 16);
            dst[3] = @truncate(v >> 24);
        }
    }
    return abi.OK;
}

const DeoptEntry = struct {
    ir_pc: i32 = 0,
    code_off: usize = 0,
    nlocals: usize = 0,
    depth: usize = 0,
    locals_loc: ?[*]i32 = null,
    stack_loc: ?[*]i32 = null,
    locals_kind: ?[*]i32 = null,
    stack_kind: ?[*]i32 = null,
    locals_val: ?[*]u64 = null,
    stack_val: ?[*]u64 = null,
};

// Deopt location kinds for if_opt_deopt_entry2. loc uses the legacy
// encoding (reg+1, -(slot+1)); val carries const bits or arg index.
pub const DEOPT_UNKNOWN: i32 = 0;
pub const DEOPT_REG: i32 = 1;
pub const DEOPT_SLOT: i32 = 2;
pub const DEOPT_CONST: i32 = 3;
pub const DEOPT_ARG: i32 = 4;

const OsrInfo = struct { ir_pc: i32 = -1, off: usize = 0, has: bool = false };

const OptCodeImpl = struct {
    arch: c_int = 0,
    code: ?[*]u8 = null,
    code_len: usize = 0,
    mem: ?*anyopaque = null,
    mem_size: usize = 0,
    code_in_exec: bool = false,
    stats: OptStats = .{},
    deopt: ?[*]DeoptEntry = null,
    ndeopt: usize = 0,
    osr: ?[*]OsrInfo = null,
    nosr: usize = 0,
    frame_slots: usize = 0,
    nlocals: c_int = 0,
    framesize: usize = 0,
    win_table: ?*anyopaque = null,
    refs: usize = 0,
    dead: bool = false,
    next: ?*OptCodeImpl = null,
    id: u64 = 0,
    meta_flags: u32 = 0,
    osr_omitted: usize = 0,
    deopt_omitted: usize = 0,
};
var opt_next_id: u64 = 1;
var opt_next_id_lock: u32 = 0;
var opt_id_wrapped: bool = false;
fn regIdInUse(comptime T: type, reg: *RegTable(T, null), id: u64) bool {
    var i: usize = 0;
    while (i < reg.cap) : (i += 1) {
        var cur = if (reg.dyn) |d| d[i] else reg.static[i];
        while (cur) |node| : (cur = node.next) {
            if (node.id == id) return true;
        }
    }
    return false;
}
fn optIdInUse(id: u64) bool {
    optSpinLock(&opt_registry_lock);
    const a = regIdInUse(OptCodeImpl, &opt_registry_reg, id);
    optSpinUnlock(&opt_registry_lock);
    if (a) return true;
    optSpinLock(&ic_registry_lock);
    const b = regIdInUse(IcImpl, &ic_registry_reg, id);
    optSpinUnlock(&ic_registry_lock);
    if (b) return true;
    optSpinLock(&cc_registry_lock);
    const c_ = regIdInUse(CcImpl, &cc_registry_reg, id);
    optSpinUnlock(&cc_registry_lock);
    if (c_) return true;
    optSpinLock(&opt_bg_registry_lock);
    const d = regIdInUse(OptBgJob, &opt_bg_registry_reg, id);
    optSpinUnlock(&opt_bg_registry_lock);
    return d;
}
fn optNewId() u64 {
    optSpinLock(&opt_next_id_lock);
    defer optSpinUnlock(&opt_next_id_lock);
    var id = opt_next_id;
    if (opt_id_wrapped) {
        while (optIdInUse(id)) {
            id = if (id == 0xffffffffffffffff) 1 else id + 1;
        }
    }
    if (id == 0xffffffffffffffff) opt_id_wrapped = true;
    opt_next_id = if (id == 0xffffffffffffffff) 1 else id + 1;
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
var opt_registry_reg: RegTable(OptCodeImpl, null) = .{};
var opt_registry_lock: u32 = 0;
fn freeOptImpl(impl: *OptCodeImpl) void {
    if (comptime is_windows_x64 or is_windows_arm64) {
        if (impl.win_table) |table| _ = RtlDeleteFunctionTable(table);
    }
    freeExecRaw(impl.mem, impl.mem_size);
    if (!impl.code_in_exec) c.free(impl.code);
    if (impl.deopt) |deopt| {
        var i: usize = 0;
        while (i < impl.ndeopt) : (i += 1) {
            c.free(deopt[i].locals_loc);
            c.free(deopt[i].stack_loc);
            c.free(deopt[i].locals_kind);
            c.free(deopt[i].stack_kind);
            c.free(deopt[i].locals_val);
            c.free(deopt[i].stack_val);
        }
    }
    c.free(impl.deopt);
    c.free(impl.osr);
    c.free(impl);
}
fn optAcquire(code: ?*const anyopaque, allow_dead: bool) ?*OptCodeImpl {
    const ptr = code orelse return null;
    optSpinLock(&opt_registry_lock);
    defer optSpinUnlock(&opt_registry_lock);
    var prev: ?*OptCodeImpl = null;
    var cur = opt_registry_reg.slot(ptr).*;
    while (cur) |impl| : (cur = impl.next) {
        if (@as(*const anyopaque, @ptrCast(impl)) == ptr) {
            if (impl.dead and !allow_dead) return null;
            if (prev) |pr| {
                pr.next = impl.next;
                impl.next = opt_registry_reg.slot(ptr).*;
                opt_registry_reg.slot(ptr).* = impl;
            }
            impl.refs +|= 1;
            return impl;
        }
        prev = impl;
    }
    return null;
}
fn optRelease(impl: *OptCodeImpl) bool {
    var should_free = false;
    optSpinLock(&opt_registry_lock);
    if (impl.refs > 0 and impl.refs != ~@as(usize, 0)) impl.refs -= 1;
    if (impl.dead and impl.refs == 0) {
        var prev: ?*OptCodeImpl = null;
        var cur = opt_registry_reg.slot(impl).*;
        while (cur) |node| : (cur = node.next) {
            if (node == impl) {
                if (prev) |pr| pr.next = node.next else opt_registry_reg.slot(node).* = node.next;
                should_free = true;
                opt_registry_reg.noteRemove();
                break;
            }
            prev = node;
        }
    }
    optSpinUnlock(&opt_registry_lock);
    if (should_free) freeOptImpl(impl);
    return should_free;
}
// Bit0: int32 internal representation. Shape speculation, general
// inline and escape analysis are not implemented in this tier.

fn locEncode(ctx: *Ctx, id_in: i32) i32 {
    const id = resolve(ctx, id_in);
    const n = &ctx.nodes.?[@intCast(id)];
    if (!n.live or n.op == ND_CONST or n.op == ND_ARG) return 0;
    if (n.reg >= 0) return n.reg + 1;
    if (n.slot >= 0) return -(n.slot + 1);
    return 0;
}

fn locKind(ctx: *Ctx, id_in: i32, val_out: *u64) i32 {
    const id = resolve(ctx, id_in);
    const n = &ctx.nodes.?[@intCast(id)];
    val_out.* = 0;
    if (n.op == ND_CONST) {
        val_out.* = @bitCast(n.imm);
        return DEOPT_CONST;
    }
    if (n.op == ND_ARG) {
        val_out.* = @intCast(n.arg);
        return DEOPT_ARG;
    }
    if (!n.live) return DEOPT_UNKNOWN;
    if (n.reg >= 0) return DEOPT_REG;
    if (n.slot >= 0) return DEOPT_SLOT;
    return DEOPT_UNKNOWN;
}

fn freeCtx(ctx: *Ctx) void {
    var ni: usize = 0;
    while (ni < ctx.nnodes) : (ni += 1) c.free(ctx.nodes.?[ni].phi_ops);
    c.free(ctx.nodes);
    var bi: usize = 0;
    while (bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        c.free(blk.call_args);
        c.free(blk.preds);
        c.free(blk.entry_locals);
        c.free(blk.entry_stack);
        c.free(blk.exit_locals);
        c.free(blk.exit_stack);
        c.free(blk.phi_locals);
        c.free(blk.phi_stack);
        c.free(blk.node_ids);
    }
    c.free(ctx.blocks);
    c.free(ctx.pc_block);
}

fn hostArch() c_int {
    if (builtin.cpu.arch == .x86_64) return 1;
    if (builtin.cpu.arch == .aarch64) return 2;
    if (builtin.cpu.arch == .x86) return 3;
    if (builtin.cpu.arch == .arm) return 4;
    if (builtin.cpu.arch == .thumb) return 5;
    if (builtin.cpu.arch == .riscv64) return 6;
    if (builtin.cpu.arch == .loongarch64) return 7;
    return 0;
}
export fn if_opt_arch_name(arch: c_int) [*:0]const u8 {
    return switch (arch) {
        1 => "x86_64",
        2 => "arm64",
        3 => "x86",
        4 => "armv7",
        5 => "thumb2",
        6 => "riscv64",
        7 => "loongarch64",
        else => "unknown",
    };
}

fn arm64AllocCodeLen(framesize: usize) usize {
    const i = framesize / 16;
    if (i < 32) return 1;
    if (i < 2048) return 2;
    return 4;
}
fn arm64WriteAlloc(dst: [*]u8, framesize: usize) usize {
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
fn arm64MovImmCount(v: usize) usize {
    var count: usize = 1;
    var shift: usize = 16;
    while (shift < 64) : (shift += 16) {
        if (((v >> @intCast(shift)) & 0xffff) != 0) count += 1;
    }
    return count;
}
fn arm64FrameExtra(framesize: usize) usize {
    if (framesize <= 4095) return 0;
    if (framesize % 4096 == 0 and framesize / 4096 <= 4095) return 0;
    return arm64MovImmCount(framesize);
}
fn arm64XdataLen(framesize: usize, has_epi: bool) usize {
    const extra = arm64FrameExtra(framesize);
    const alloc_len = arm64AllocCodeLen(framesize);
    var codes = alloc_len + extra + 4;
    if (has_epi) codes += extra + alloc_len + 3;
    const code_words = (codes + 3) / 4;
    return 4 + (if (has_epi) @as(usize, 4) else 0) + code_words * 4;
}
fn arm64WriteXdata(dst: [*]u8, func_len: usize, epi_off: ?usize, framesize: usize) usize {
    const extra = arm64FrameExtra(framesize);
    const alloc_len = arm64AllocCodeLen(framesize);
    const pro_codes = alloc_len + extra + 4;
    var codes = pro_codes;
    if (epi_off != null) codes += extra + alloc_len + 3;
    const code_words = (codes + 3) / 4;
    var header: u32 = @intCast(func_len / 4);
    if (epi_off != null) header |= @as(u32, 1) << 22;
    header |= @as(u32, @intCast(code_words)) << 27;
    dst[0] = @truncate(header);
    dst[1] = @truncate(header >> 8);
    dst[2] = @truncate(header >> 16);
    dst[3] = @truncate(header >> 24);
    var off: usize = 4;
    if (epi_off) |eo| {
        const scope: u32 = @as(u32, @intCast(eo / 4)) | (@as(u32, @intCast(pro_codes)) << 22);
        dst[off] = @truncate(scope);
        dst[off + 1] = @truncate(scope >> 8);
        dst[off + 2] = @truncate(scope >> 16);
        dst[off + 3] = @truncate(scope >> 24);
        off += 4;
    }
    var ci = off;
    ci += arm64WriteAlloc(dst + ci, framesize);
    var e: usize = 0;
    while (e < extra) : (e += 1) {
        dst[ci] = 0xe3;
        ci += 1;
    }
    dst[ci] = 0x22;
    dst[ci + 1] = 0xe1;
    dst[ci + 2] = 0x81;
    dst[ci + 3] = 0xe4;
    ci += 4;
    if (epi_off != null) {
        e = 0;
        while (e < extra) : (e += 1) {
            dst[ci] = 0xe3;
            ci += 1;
        }
        ci += arm64WriteAlloc(dst + ci, framesize);
        dst[ci] = 0x22;
        dst[ci + 1] = 0x81;
        dst[ci + 2] = 0xe4;
        ci += 3;
    }
    const total = arm64XdataLen(framesize, epi_off != null);
    while (ci < total) : (ci += 1) dst[ci] = 0xe3;
    return total;
}
fn allocExecMemArm64(code: [*]const u8, len: usize, impl: *OptCodeImpl) bool {
    if (impl.arch != 2 or len % 4 != 0 or impl.framesize % 16 != 0) return false;
    if (impl.framesize / 16 > 0xffffff) return false;
    var first_osr: usize = len;
    var nfunc: usize = 0;
    var i: usize = 0;
    while (i < impl.nosr) : (i += 1) {
        if (impl.osr.?[i].has and impl.osr.?[i].off < first_osr) first_osr = impl.osr.?[i].off;
    }
    const entry_ok = first_osr / 4 < 262144 and first_osr >= 16;
    if (entry_ok) nfunc += 1;
    {
        var prev_off: usize = 0;
        var seen_osr = false;
        i = 0;
        while (i < impl.nosr) : (i += 1) {
            if (!impl.osr.?[i].has) continue;
            if (seen_osr and impl.osr.?[i].off <= prev_off) return false;
            seen_osr = true;
            prev_off = impl.osr.?[i].off;
        }
    }
    i = 0;
    var scan_j: usize = 0;
    while (i < impl.nosr) : (i += 1) {
        if (!impl.osr.?[i].has) continue;
        const begin = impl.osr.?[i].off;
        if (scan_j < i + 1) scan_j = i + 1;
        while (scan_j < impl.nosr and !impl.osr.?[scan_j].has) scan_j += 1;
        const end: usize = if (scan_j < impl.nosr) impl.osr.?[scan_j].off else len;
        if ((end - begin) / 4 < 262144) nfunc += 1;
    }
    if (nfunc == 0) return false;
    const entry_xlen = arm64XdataLen(impl.framesize, true);
    const osr_xlen = arm64XdataLen(impl.framesize, false);
    const trailer_off: usize = (len + 3) & ~@as(usize, 3);
    const osr_xoff: usize = trailer_off + entry_xlen;
    const nosr_ok: usize = nfunc - (if (entry_ok) @as(usize, 1) else 0);
    const table_off: usize = (osr_xoff + nosr_ok * osr_xlen + 3) & ~@as(usize, 3);
    const total: usize = table_off + nfunc * 8;
    const page: usize = 4096;
    const size: usize = ((total + page - 1) / page) * page;
    const mem = VirtualAlloc(null, size, 0x3000, 0x04) orelse return false;
    _ = c.memcpy(mem, code, len);
    const base: [*]u8 = @ptrCast(mem);
    const extra = arm64FrameExtra(impl.framesize);
    const epi_len: usize = 4 * (4 + extra);
    const epi_off: usize = if (first_osr >= epi_len) first_osr - epi_len else 0;
    _ = arm64WriteXdata(base + trailer_off, first_osr, epi_off, impl.framesize);
    var osr_xi: usize = 0;
    var fi: usize = 0;
    const putEntry = struct {
        fn f(base_: [*]u8, table_off_: usize, fi_: *usize, begin: usize, xoff: usize) void {
            const entry: [*]u8 = base_ + table_off_ + fi_.* * 8;
            entry[0] = @truncate(begin);
            entry[1] = @truncate(begin >> 8);
            entry[2] = @truncate(begin >> 16);
            entry[3] = @truncate(begin >> 24);
            entry[4] = @truncate(xoff);
            entry[5] = @truncate(xoff >> 8);
            entry[6] = @truncate(xoff >> 16);
            entry[7] = @truncate(xoff >> 24);
            fi_.* += 1;
        }
    }.f;
    if (entry_ok) putEntry(base, table_off, &fi, 0, trailer_off);
    i = 0;
    scan_j = 0;
    while (i < impl.nosr) : (i += 1) {
        if (!impl.osr.?[i].has) continue;
        const begin = impl.osr.?[i].off;
        if (scan_j < i + 1) scan_j = i + 1;
        while (scan_j < impl.nosr and !impl.osr.?[scan_j].has) scan_j += 1;
        const end: usize = if (scan_j < impl.nosr) impl.osr.?[scan_j].off else len;
        if ((end - begin) / 4 >= 262144) continue;
        const xoff: usize = osr_xoff + osr_xi * osr_xlen;
        osr_xi += 1;
        _ = arm64WriteXdata(base + xoff, end - begin, null, impl.framesize);
        putEntry(base, table_off, &fi, begin, xoff);
    }
    var old_protect: u32 = 0;
    if (VirtualProtect(mem, size, 0x20, &old_protect) == 0) {
        _ = VirtualFree(mem, 0, 0x8000);
        return false;
    }
    flushIcache(mem, len);
    const table: ?*anyopaque = @ptrCast(base + table_off);
    if (RtlAddFunctionTable(table, @intCast(fi), @intFromPtr(mem)) == 0) {
        _ = VirtualFree(mem, 0, 0x8000);
        return false;
    }
    impl.win_table = table;
    impl.mem = mem;
    impl.mem_size = size;
    return true;
}

fn allocExecMem(code: [*]const u8, len: usize, impl: *OptCodeImpl) c_int {
    if (comptime is_windows_x64) {
        if (impl.arch == 1 and len <= 0x7fffffff) {
            // Register .pdata/.xdata equivalents so SEH unwinding and
            // stack walks can pass through JIT frames. One
            // RUNTIME_FUNCTION for the entry plus one per OSR stub; all
            // share the same prologue shape:
            // push rbp; mov rbp,rsp; push rbx; push r12; sub rsp,framesize;
            // mov r12,rcx  (17 bytes)
            var nfunc: usize = 1;
            var i: usize = 0;
            while (i < impl.nosr) : (i += 1) {
                if (impl.osr.?[i].has) nfunc += 1;
            }
            const alloc_slots: usize = if (impl.framesize / 8 <= 0xffff) 2 else 3;
            const ncodes: usize = alloc_slots + 3;
            const unwind_len: usize = 4 + ((ncodes + 1) & ~@as(usize, 1)) * 2;
            const trailer_off: usize = (len + 3) & ~@as(usize, 3);
            const table_off: usize = trailer_off + unwind_len;
            const total: usize = table_off + nfunc * 12;
            const page: usize = 4096;
            const size: usize = ((total + page - 1) / page) * page;
            const mem = VirtualAlloc(null, size, 0x3000, 0x04) orelse return abi.ERR_UNSUPPORTED;
            _ = c.memcpy(mem, code, len);
            const base: [*]u8 = @ptrCast(mem);
            const uw: [*]u8 = base + trailer_off;
            uw[0] = 1;
            uw[1] = 17;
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
                putCode(uw, &ci, 14, 1, 0);
                const v: u16 = @intCast(impl.framesize / 8);
                uw[4 + ci * 2] = @truncate(v);
                uw[4 + ci * 2 + 1] = @truncate(v >> 8);
                ci += 1;
            } else {
                putCode(uw, &ci, 14, 1, 1);
                const v: u32 = @intCast(impl.framesize);
                var b: usize = 0;
                while (b < 4) : (b += 1) uw[4 + ci * 2 + b] = @truncate(v >> @intCast(b * 8));
                ci += 2;
            }
            putCode(uw, &ci, 7, 0, 12);
            putCode(uw, &ci, 5, 0, 3);
            putCode(uw, &ci, 1, 0, 5);
            while (ci < ((ncodes + 1) & ~@as(usize, 1))) : (ci += 1) {
                uw[4 + ci * 2] = 0;
                uw[4 + ci * 2 + 1] = 0;
            }
            const put32 = struct {
                fn f(dst: [*]u8, v: u32) void {
                    dst[0] = @truncate(v);
                    dst[1] = @truncate(v >> 8);
                    dst[2] = @truncate(v >> 16);
                    dst[3] = @truncate(v >> 24);
                }
            }.f;
            var fi: usize = 0;
            var begin: usize = 0;
            i = 0;
            while (true) {
                var end: usize = len;
                while (i < impl.nosr) : (i += 1) {
                    if (impl.osr.?[i].has and impl.osr.?[i].off > begin) {
                        end = impl.osr.?[i].off;
                        break;
                    }
                }
                const entry: [*]u8 = base + table_off + fi * 12;
                put32(entry, @intCast(begin));
                put32(entry + 4, @intCast(end));
                put32(entry + 8, @intCast(trailer_off));
                fi += 1;
                if (end >= len) break;
                begin = end;
            }
            var old_protect: u32 = 0;
            if (VirtualProtect(mem, size, 0x20, &old_protect) == 0) {
                _ = VirtualFree(mem, 0, 0x8000);
                return abi.ERR_UNSUPPORTED;
            }
            flushIcache(mem, len);
            const table: ?*anyopaque = @ptrCast(base + table_off);
            if (RtlAddFunctionTable(table, @intCast(fi), @intFromPtr(mem)) == 0) {
                _ = VirtualFree(mem, 0, 0x8000);
                return abi.ERR_UNSUPPORTED;
            }
            impl.win_table = table;
            impl.mem = mem;
            impl.mem_size = size;
            return abi.OK;
        }
    }
    if (comptime is_windows_arm64) {
        if (allocExecMemArm64(code, len, impl)) return abi.OK;
    }
    var size: usize = 0;
    const mem = allocExecRaw(code, len, &size) orelse return abi.ERR_UNSUPPORTED;
    impl.mem = mem;
    impl.mem_size = size;
    return abi.OK;
}

fn optCompileImpl(prog: ?*const abi.BcProgram, arch_in: c_int, out: ?*?*anyopaque, stats_out: ?*OptStats, want_exec: bool) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    const p = prog orelse return abi.ERR_INVALID;
    var arch = arch_in;
    if (arch == 0) arch = hostArch();
    if (arch < 1 or arch > 7) return abi.ERR_UNSUPPORTED;
    const ctx_raw = c.calloc(1, @sizeOf(Ctx)) orelse return abi.ERR_OOM;
    const ctx: *Ctx = @ptrCast(@alignCast(ctx_raw));
    ctx.* = .{ .prog = p };
    defer {
        freeCtx(ctx);
        c.free(ctx);
    }
    var rc = validateProg(ctx, arch);
    if (rc == abi.OK) rc = buildBlocks(ctx);
    if (rc == abi.OK) rc = analyzeDepths(ctx);
    if (rc == abi.OK) rc = computeIdom(ctx);
    if (rc == abi.OK) rc = simulate(ctx);
    if (rc == abi.OK) {
        gvn(ctx);
        rc = ctx.err;
    }
    if (rc == abi.OK) {
        licm(ctx);
        rc = ctx.err;
    }
    if (rc == abi.OK) {
        dce(ctx);
        rc = ctx.err;
    }
    if (rc != abi.OK) return rc;
    assignPositions(ctx);
    extendLoopIntervals(ctx);
    regalloc(ctx, arch);
    if (arch >= 3) {
        var ni: usize = 0;
        while (ni < ctx.nnodes) : (ni += 1) {
            const n = &ctx.nodes.?[ni];
            if (n.live and n.alias < 0 and n.op != ND_CONST and n.op != ND_ARG and n.reg >= 0) {
                n.slot = @intCast(ctx.nslots);
                ctx.nslots += 1;
                n.reg = -1;
            }
        }
    }
    if (ctx.err != abi.OK) return ctx.err;
    var code: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    rc = generate(ctx, arch, &code);
    if (rc != abi.OK) {
        c.free(code.data);
        return rc;
    }
    const impl_raw = c.calloc(1, @sizeOf(OptCodeImpl)) orelse {
        c.free(code.data);
        return abi.ERR_OOM;
    };
    const impl: *OptCodeImpl = @ptrCast(@alignCast(impl_raw));
    impl.arch = arch;
    impl.code = code.data;
    impl.code_len = code.len;
    impl.nlocals = ctx.nlocals;
    impl.frame_slots = ctx.nslots + @as(usize, @intCast(ctx.callcap)) + ctx.max_phis + 2;
    impl.framesize = (8 * impl.frame_slots + 15) & ~@as(usize, 15);
    if (arch == 1 and is_windows_x64) impl.framesize += 32;
    if (impl.framesize == 0) impl.framesize = 16;
    ctx.stats.ir_instrs = p.len;
    ctx.stats.code_bytes = code.len;
    ctx.stats.blocks = ctx.nblocks;
    var deopt_elems: usize = 0;
    if (want_exec) {
        var dbi: usize = 0;
        while (dbi < ctx.nblocks) : (dbi += 1) {
            const dblk = &ctx.blocks.?[dbi];
            if (dblk.entry_depth >= 0) deopt_elems += @as(usize, @intCast(ctx.nlocals)) + @as(usize, @intCast(dblk.entry_depth));
        }
    }
    const want_deopt = want_exec and deopt_elems <= 4194304;
    impl.deopt = if (!want_deopt) null else @ptrCast(@alignCast(c.calloc(ctx.nblocks, @sizeOf(DeoptEntry)) orelse {
        freeOptImpl(impl);
        return abi.ERR_OOM;
    }));
    var bi: usize = 0;
    while (want_deopt and bi < ctx.nblocks) : (bi += 1) {
        const blk = &ctx.blocks.?[bi];
        if (blk.entry_depth < 0) continue;
        const entry = &impl.deopt.?[impl.ndeopt];
        entry.ir_pc = @intCast(blk.start_pc);
        entry.code_off = blk.code_off;
        entry.nlocals = @intCast(ctx.nlocals);
        entry.depth = @intCast(blk.entry_depth);
        entry.locals_loc = allocI32(entry.nlocals);
        entry.stack_loc = allocI32(entry.depth);
        entry.locals_kind = allocI32(entry.nlocals);
        entry.stack_kind = allocI32(entry.depth);
        entry.locals_val = @ptrCast(@alignCast(c.calloc(if (entry.nlocals == 0) 1 else entry.nlocals, @sizeOf(u64))));
        entry.stack_val = @ptrCast(@alignCast(c.calloc(if (entry.depth == 0) 1 else entry.depth, @sizeOf(u64))));
        if (entry.locals_loc == null or entry.stack_loc == null or entry.locals_kind == null or entry.stack_kind == null or entry.locals_val == null or entry.stack_val == null) {
            impl.ndeopt += 1;
            freeOptImpl(impl);
            return abi.ERR_OOM;
        }
        var j: usize = 0;
        while (j < entry.nlocals) : (j += 1) {
            entry.locals_loc.?[j] = locEncode(ctx, blk.entry_locals.?[j]);
            entry.locals_kind.?[j] = locKind(ctx, blk.entry_locals.?[j], &entry.locals_val.?[j]);
        }
        j = 0;
        while (j < entry.depth) : (j += 1) {
            entry.stack_loc.?[j] = locEncode(ctx, blk.entry_stack.?[j]);
            entry.stack_kind.?[j] = locKind(ctx, blk.entry_stack.?[j], &entry.stack_val.?[j]);
        }
        impl.ndeopt += 1;
    }
    ctx.stats.deopt_entries = impl.ndeopt;
    impl.stats = ctx.stats;
    impl.osr = if (!want_exec) null else @ptrCast(@alignCast(c.calloc(ctx.nblocks, @sizeOf(OsrInfo)) orelse {
        freeOptImpl(impl);
        return abi.ERR_OOM;
    }));
    impl.nosr = if (want_exec) ctx.nblocks else 0;
    bi = 0;
    while (want_exec and bi < ctx.nblocks) : (bi += 1) {
        impl.osr.?[bi] = .{ .ir_pc = @intCast(ctx.blocks.?[bi].start_pc), .off = ctx.blocks.?[bi].osr_off, .has = ctx.blocks.?[bi].has_osr };
    }
    if (want_exec and arch == hostArch() and code.data != null) {
        if (allocExecMem(code.data.?, code.len, impl) == abi.OK and impl.mem != null) {
            c.free(code.data);
            impl.code = @ptrCast(impl.mem.?);
            impl.code_in_exec = true;
        }
    }
    if (stats_out) |s| s.* = impl.stats;
    impl.id = optNewId();
    impl.osr_omitted = ctx.osr_omitted;
    if (!want_exec) {
        impl.meta_flags |= 4;
    } else {
        if (impl.mem == null) impl.meta_flags |= 8;
        if (deopt_elems > 4194304) {
            impl.meta_flags |= 1;
            var dbi2: usize = 0;
            while (dbi2 < ctx.nblocks) : (dbi2 += 1) {
                if (ctx.blocks.?[dbi2].entry_depth >= 0) impl.deopt_omitted += 1;
            }
        }
        if (ctx.osr_omitted > 0) impl.meta_flags |= 2;
    }
    impl.refs = 1;
    optSpinLock(&opt_registry_lock);
    impl.next = opt_registry_reg.slot(impl).*;
    opt_registry_reg.slot(impl).* = impl;
    opt_registry_reg.noteInsert();
    optSpinUnlock(&opt_registry_lock);
    o.* = impl;
    return abi.OK;
}

export fn if_opt_compile(prog: ?*const abi.BcProgram, arch_in: c_int, out: ?*?*anyopaque, stats_out: ?*OptStats) c_int {
    return optCompileImpl(prog, arch_in, out, stats_out, true);
}
export fn if_opt_compile_bytes_only(prog: ?*const abi.BcProgram, arch_in: c_int, out: ?*?*anyopaque, stats_out: ?*OptStats) c_int {
    return optCompileImpl(prog, arch_in, out, stats_out, false);
}
const OptFn = *const fn (?[*]const f64) callconv(.c) f64;
const OsrFn = *const fn (?[*]const f64, ?[*]const f64) callconv(.c) f64;

export fn if_opt_fn(code: ?*const anyopaque) ?OptFn {
    const impl = optAcquire(code, false) orelse return null;
    defer _ = optRelease(impl);
    const mem = impl.mem orelse return null;
    return @ptrCast(@alignCast(mem));
}

export fn if_opt_code_bytes(code: ?*const anyopaque, out_ptr: ?*?[*]const u8, out_len: ?*usize) c_int {
    const impl = optAcquire(code, false) orelse return abi.ERR_INVALID;
    defer _ = optRelease(impl);
    if (out_ptr) |p| p.* = impl.code;
    if (out_len) |l| l.* = impl.code_len;
    return abi.OK;
}

export fn if_opt_stats(code: ?*const anyopaque, out: ?*OptStats) c_int {
    const impl = optAcquire(code, false) orelse return abi.ERR_INVALID;
    defer _ = optRelease(impl);
    const o = out orelse return abi.ERR_INVALID;
    o.* = impl.stats;
    return abi.OK;
}

export fn if_opt_deopt_count(code: ?*const anyopaque) usize {
    const impl = optAcquire(code, false) orelse return 0;
    defer _ = optRelease(impl);
    return impl.ndeopt;
}

export fn if_opt_deopt_entry(code: ?*const anyopaque, idx: usize, ir_pc: ?*c_int, code_off: ?*usize, locals_loc: ?[*]i32, locals_cap: usize, stack_loc: ?[*]i32, stack_cap: usize, depth_out: ?*usize) c_int {
    const impl = optAcquire(code, false) orelse return abi.ERR_INVALID;
    defer _ = optRelease(impl);
    if (idx >= impl.ndeopt) return abi.ERR_INVALID;
    const entry = &impl.deopt.?[idx];
    if (ir_pc) |p| p.* = entry.ir_pc;
    if (code_off) |p| p.* = entry.code_off;
    if (depth_out) |p| p.* = entry.depth;
    var truncated = false;
    if (locals_loc) |dst| {
        if (locals_cap < entry.nlocals) truncated = true;
        var j: usize = 0;
        while (j < entry.nlocals and j < locals_cap) : (j += 1) dst[j] = entry.locals_loc.?[j];
    }
    if (stack_loc) |dst| {
        if (stack_cap < entry.depth) truncated = true;
        var j: usize = 0;
        while (j < entry.depth and j < stack_cap) : (j += 1) dst[j] = entry.stack_loc.?[j];
    }
    return if (truncated) abi.ERR_INVALID else abi.OK;
}


export fn if_opt_osr_offset(code: ?*const anyopaque, ir_pc: c_int, out_off: ?*usize) c_int {
    const impl = optAcquire(code, false) orelse return abi.ERR_INVALID;
    defer _ = optRelease(impl);
    if (impl.osr == null) return abi.ERR_NOT_FOUND;
    var lo: usize = 0;
    var hi: usize = impl.nosr;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (impl.osr.?[mid].ir_pc < ir_pc) {
            lo = mid + 1;
        } else if (impl.osr.?[mid].ir_pc > ir_pc) {
            hi = mid;
        } else {
            if (!impl.osr.?[mid].has) return abi.ERR_NOT_FOUND;
            if (out_off) |p| p.* = impl.osr.?[mid].off;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}

export fn if_opt_osr_fn(code: ?*const anyopaque, ir_pc: c_int) ?OsrFn {
    const impl = optAcquire(code, false) orelse return null;
    defer _ = optRelease(impl);
    const mem = impl.mem orelse return null;
    var off: usize = 0;
    if (if_opt_osr_offset(code, ir_pc, &off) != abi.OK) return null;
    const ptr: [*]u8 = @ptrCast(mem);
    return @ptrCast(@alignCast(ptr + off));
}

export fn if_opt_frame_slots(code: ?*const anyopaque) usize {
    const impl = optAcquire(code, false) orelse return 0;
    defer _ = optRelease(impl);
    return impl.frame_slots;
}

export fn if_opt_destroy(code: ?*anyopaque) void {
    const impl = optAcquire(code, true) orelse return;
    optSpinLock(&opt_registry_lock);
    const claimed = !impl.dead;
    impl.dead = true;
    optSpinUnlock(&opt_registry_lock);
    if (!optRelease(impl) and claimed) _ = optRelease(impl);
}

fn optSpinLock(lock: *u32) void {
    var spins: u32 = 0;
    while (@atomicRmw(u32, lock, .Xchg, 1, .acq_rel) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            if (comptime builtin.os.tag == .windows) {
                Sleep(0);
            } else {
                _ = sched_yield();
            }
        }
    }
}
fn optSpinUnlock(lock: *u32) void {
    @atomicStore(u32, lock, 0, .release);
}
extern "kernel32" fn Sleep(ms: u32) void;
extern "kernel32" fn CreateThread(attrs: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, id: ?*u32) ?*anyopaque;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "c" fn sched_yield() c_int;

pub const IcStats = extern struct {
    hits: u64 = 0,
    misses: u64 = 0,
    inserts: u64 = 0,
    evictions: u64 = 0,
    entries: usize = 0,
    capacity: usize = 0,
    megamorphic: bool = false,
};

const IcEntry = struct { shape: u64 = 0, handler: usize = 0, count: u64 = 0, valid: bool = false };
const IcImpl = struct {
    entries: ?[*]IcEntry = null,
    capacity: usize = 0,
    count: usize = 0,
    hits: u64 = 0,
    misses: u64 = 0,
    inserts: u64 = 0,
    evictions: u64 = 0,
    megamorphic: bool = false,
    mono_shape: u64 = 0,
    mono_handler: usize = 0,
    mono_valid: bool = false,
    mono_idx: usize = 0,
    lock: u32 = 0,
    refs: usize = 0,
    dead: bool = false,
    next: ?*IcImpl = null,
    id: u64 = 0,
};
var ic_registry_reg: RegTable(IcImpl, null) = .{};
var ic_registry_lock: u32 = 0;
fn icAcquire(ic: ?*const anyopaque) ?*IcImpl {
    const ptr = ic orelse return null;
    optSpinLock(&ic_registry_lock);
    defer optSpinUnlock(&ic_registry_lock);
    var prev: ?*IcImpl = null;
    var cur = ic_registry_reg.slot(ptr).*;
    while (cur) |impl| : (cur = impl.next) {
        if (@as(*const anyopaque, @ptrCast(impl)) == ptr) {
            if (impl.dead) return null;
            if (prev) |pr| {
                pr.next = impl.next;
                impl.next = ic_registry_reg.slot(ptr).*;
                ic_registry_reg.slot(ptr).* = impl;
            }
            impl.refs +|= 1;
            return impl;
        }
        prev = impl;
    }
    return null;
}
fn icRelease(impl: *IcImpl) bool {
    var should_free = false;
    optSpinLock(&ic_registry_lock);
    if (impl.refs > 0 and impl.refs != ~@as(usize, 0)) impl.refs -= 1;
    if (impl.dead and impl.refs == 0) {
        var prev: ?*IcImpl = null;
        var cur = ic_registry_reg.slot(impl).*;
        while (cur) |node| : (cur = node.next) {
            if (node == impl) {
                if (prev) |pr| pr.next = node.next else ic_registry_reg.slot(node).* = node.next;
                should_free = true;
                ic_registry_reg.noteRemove();
                break;
            }
            prev = node;
        }
    }
    optSpinUnlock(&ic_registry_lock);
    if (should_free) {
        c.free(impl.entries);
        c.free(impl);
    }
    return should_free;
}

export fn if_ic_new(capacity: usize) ?*anyopaque {
    if (capacity == 0 or capacity > 1024) return null;
    const raw = c.calloc(1, @sizeOf(IcImpl)) orelse return null;
    const impl: *IcImpl = @ptrCast(@alignCast(raw));
    impl.entries = @ptrCast(@alignCast(c.calloc(capacity, @sizeOf(IcEntry)) orelse {
        c.free(raw);
        return null;
    }));
    impl.capacity = capacity;
    impl.id = optNewId();
    impl.refs = 1;
    optSpinLock(&ic_registry_lock);
    impl.next = ic_registry_reg.slot(impl).*;
    ic_registry_reg.slot(impl).* = impl;
    ic_registry_reg.noteInsert();
    optSpinUnlock(&ic_registry_lock);
    return impl;
}

export fn if_ic_lookup(ic: ?*anyopaque, shape: u64, handler_out: ?*usize) bool {
    const impl = icAcquire(ic) orelse return false;
    defer _ = icRelease(impl);
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    if (impl.mono_valid and impl.mono_shape == shape and impl.mono_idx < impl.count and impl.entries.?[impl.mono_idx].valid and impl.entries.?[impl.mono_idx].shape == shape and impl.entries.?[impl.mono_idx].handler == impl.mono_handler) {
        impl.entries.?[impl.mono_idx].count +|= 1;
        impl.hits +|= 1;
        if (handler_out) |h| h.* = impl.mono_handler;
        return true;
    }
    if (impl.mono_valid and impl.mono_shape == shape) impl.mono_valid = false;
    var i: usize = 0;
    while (i < impl.count) : (i += 1) {
        const entry = &impl.entries.?[i];
        if (entry.valid and entry.shape == shape) {
            entry.count +|= 1;
            impl.hits +|= 1;
            impl.mono_idx = i;
            impl.mono_shape = shape;
            impl.mono_handler = entry.handler;
            impl.mono_valid = true;
            if (handler_out) |h| h.* = entry.handler;
            return true;
        }
    }
    impl.misses +|= 1;
    return false;
}

export fn if_ic_insert(ic: ?*anyopaque, shape: u64, handler: usize) c_int {
    const impl = icAcquire(ic) orelse return abi.ERR_INVALID;
    defer _ = icRelease(impl);
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    var i: usize = 0;
    while (i < impl.count) : (i += 1) {
        if (impl.entries.?[i].valid and impl.entries.?[i].shape == shape) {
            impl.entries.?[i].handler = handler;
            impl.entries.?[i].count +|= 1;
            impl.mono_idx = i;
            impl.mono_shape = shape;
            impl.mono_handler = handler;
            impl.mono_valid = true;
            impl.inserts +|= 1;
            return abi.OK;
        }
    }
    var reused = false;
    i = 0;
    while (i < impl.count) : (i += 1) {
        if (!impl.entries.?[i].valid) {
            impl.entries.?[i] = .{ .shape = shape, .handler = handler, .count = 1, .valid = true };
            impl.mono_idx = i;
            reused = true;
            break;
        }
    }
    if (reused) {
    } else if (impl.count < impl.capacity) {
        impl.entries.?[impl.count] = .{ .shape = shape, .handler = handler, .count = 1, .valid = true };
        impl.mono_idx = impl.count;
        impl.count += 1;
    } else {
        var victim: usize = 0;
        i = 1;
        while (i < impl.count) : (i += 1) {
            if (impl.entries.?[i].count < impl.entries.?[victim].count) victim = i;
        }
        impl.entries.?[victim] = .{ .shape = shape, .handler = handler, .count = 1, .valid = true };
        impl.mono_idx = victim;
        impl.evictions +|= 1;
        impl.megamorphic = true;
    }
    impl.mono_shape = shape;
    impl.mono_handler = handler;
    impl.mono_valid = true;
    impl.inserts +|= 1;
    return abi.OK;
}

export fn if_ic_invalidate(ic: ?*anyopaque, shape: u64) void {
    const impl = icAcquire(ic) orelse return;
    defer _ = icRelease(impl);
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    if (impl.mono_valid and impl.mono_shape == shape) impl.mono_valid = false;
    var i: usize = 0;
    while (i < impl.count) : (i += 1) {
        if (impl.entries.?[i].shape == shape) impl.entries.?[i].valid = false;
    }
}

export fn if_ic_clear(ic: ?*anyopaque) void {
    const impl = icAcquire(ic) orelse return;
    defer _ = icRelease(impl);
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    impl.count = 0;
    impl.mono_valid = false;
    impl.megamorphic = false;
}

export fn if_ic_stats(ic: ?*const anyopaque, out: ?*IcStats) c_int {
    const impl = icAcquire(ic) orelse return abi.ERR_INVALID;
    defer _ = icRelease(impl);
    const o = out orelse return abi.ERR_INVALID;
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    o.* = .{
        .hits = impl.hits,
        .misses = impl.misses,
        .inserts = impl.inserts,
        .evictions = impl.evictions,
        .entries = blk: {
            var valid_count: usize = 0;
            var vi: usize = 0;
            while (vi < impl.count) : (vi += 1) {
                if (impl.entries.?[vi].valid) valid_count += 1;
            }
            break :blk valid_count;
        },
        .capacity = impl.capacity,
        .megamorphic = impl.megamorphic,
    };
    return abi.OK;
}

export fn if_ic_destroy(ic: ?*anyopaque) void {
    const ptr = ic orelse return;
    optSpinLock(&ic_registry_lock);
    var cur = ic_registry_reg.slot(ptr).*;
    var found: ?*IcImpl = null;
    while (cur) |impl| : (cur = impl.next) {
        if (@as(*anyopaque, @ptrCast(impl)) == ptr) {
            found = impl;
            break;
        }
    }
    const impl = found orelse {
        optSpinUnlock(&ic_registry_lock);
        return;
    };
    const claimed = !impl.dead;
    impl.dead = true;
    if (claimed) impl.refs +|= 1;
    optSpinUnlock(&ic_registry_lock);
    if (claimed) {
        if (!icRelease(impl)) _ = icRelease(impl);
    }
}



pub const CodeCacheStats = extern struct {
    hits: u64 = 0,
    misses: u64 = 0,
    puts: u64 = 0,
    evictions: u64 = 0,
    entries: usize = 0,
    bytes: usize = 0,
    budget: usize = 0,
};

const CcEntry = struct {
    key: u64 = 0,
    code: ?[*]u8 = null,
    len: usize = 0,
    last_used: u64 = 0,
    pins: usize = 0,
    valid: bool = false,
    next_free: i32 = -1,
    lru_prev: i32 = -1,
    lru_next: i32 = -1,
};

const CcImpl = struct {
    entries: ?[*]CcEntry = null,
    count: usize = 0,
    cap: usize = 0,
    budget: usize = 0,
    bytes: usize = 0,
    tick: u64 = 0,
    hits: u64 = 0,
    misses: u64 = 0,
    puts: u64 = 0,
    evictions: u64 = 0,
    lock: u32 = 0,
    index: ?[*]i32 = null,
    index_cap: usize = 0,
    index_tomb: usize = 0,
    index_retry_tick: u64 = 0,
    free_head: i32 = -1,
    valid_count: usize = 0,
    lru_head: i32 = -1,
    lru_tail: i32 = -1,
    pinned_bytes: usize = 0,
    refs: usize = 0,
    dead: bool = false,
    total_pins: usize = 0,
    next: ?*CcImpl = null,
    id: u64 = 0,
};
var cc_registry_reg: RegTable(CcImpl, null) = .{};
var cc_registry_lock: u32 = 0;
fn ccAcquire(cache: ?*const anyopaque, allow_dead: bool) ?*CcImpl {
    const ptr = cache orelse return null;
    optSpinLock(&cc_registry_lock);
    defer optSpinUnlock(&cc_registry_lock);
    var prev: ?*CcImpl = null;
    var cur = cc_registry_reg.slot(ptr).*;
    while (cur) |impl| : (cur = impl.next) {
        if (@as(*const anyopaque, @ptrCast(impl)) == ptr) {
            if (impl.dead and !allow_dead) return null;
            if (prev) |pr| {
                pr.next = impl.next;
                impl.next = cc_registry_reg.slot(ptr).*;
                cc_registry_reg.slot(ptr).* = impl;
            }
            impl.refs +|= 1;
            return impl;
        }
        prev = impl;
    }
    return null;
}
fn ccRelease(impl: *CcImpl) bool {
    var should_free = false;
    optSpinLock(&cc_registry_lock);
    if (impl.refs > 0 and impl.refs != ~@as(usize, 0)) impl.refs -= 1;
    if (impl.dead and impl.refs == 0 and @atomicLoad(usize, &impl.total_pins, .acquire) == 0) {
        var prev: ?*CcImpl = null;
        var cur = cc_registry_reg.slot(impl).*;
        while (cur) |node| : (cur = node.next) {
            if (node == impl) {
                if (prev) |pr| pr.next = node.next else cc_registry_reg.slot(node).* = node.next;
                should_free = true;
                cc_registry_reg.noteRemove();
                break;
            }
            prev = node;
        }
    }
    optSpinUnlock(&cc_registry_lock);
    if (should_free) {
        var i: usize = 0;
        while (i < impl.count) : (i += 1) c.free(impl.entries.?[i].code);
        c.free(impl.entries);
        c.free(impl.index);
        c.free(impl);
    }
    return should_free;
}

export fn if_code_cache_new(budget: usize) ?*anyopaque {
    if (budget == 0) return null;
    const raw = c.calloc(1, @sizeOf(CcImpl)) orelse return null;
    const impl: *CcImpl = @ptrCast(@alignCast(raw));
    impl.* = .{};
    impl.budget = @min(budget, comptime if (@sizeOf(usize) >= 8) @as(usize, 1) << 60 else @as(usize, 0x3fffffff));
    impl.id = optNewId();
    impl.refs = 1;
    optSpinLock(&cc_registry_lock);
    impl.next = cc_registry_reg.slot(impl).*;
    cc_registry_reg.slot(impl).* = impl;
    cc_registry_reg.noteInsert();
    optSpinUnlock(&cc_registry_lock);
    return impl;
}

fn ccHash(key: u64) u64 {
    var h = key *% 0x9e3779b97f4a7c15;
    h ^= h >> 29;
    h *%= 0xbf58476d1ce4e5b9;
    h ^= h >> 32;
    return h;
}
fn ccFindIdx(impl: *CcImpl, key: u64) i32 {
    if (impl.index_cap == 0) {
        var i: usize = 0;
        while (i < impl.count) : (i += 1) {
            if (impl.entries.?[i].valid and impl.entries.?[i].key == key) return @intCast(i);
        }
        return -1;
    }
    const mask = impl.index_cap - 1;
    var pos: usize = @intCast(ccHash(key) & @as(u64, @intCast(mask)));
    var steps: usize = 0;
    while (steps < impl.index_cap) : (steps += 1) {
        const v = impl.index.?[pos];
        if (v == -1) return -1;
        if (v >= 0 and impl.entries.?[@intCast(v)].valid and impl.entries.?[@intCast(v)].key == key) return v;
        pos = (pos + 1) & mask;
    }
    var i: usize = 0;
    while (i < impl.count) : (i += 1) {
        if (impl.entries.?[i].valid and impl.entries.?[i].key == key) return @intCast(i);
    }
    return -1;
}
fn ccFind(impl: *CcImpl, key: u64) ?*CcEntry {
    const idx = ccFindIdx(impl, key);
    if (idx < 0) return null;
    return &impl.entries.?[@intCast(idx)];
}
fn ccRebuildIndex(impl: *CcImpl, new_cap: usize) bool {
    if (new_cap == 0 or (new_cap & (new_cap - 1)) != 0) return false;
    const raw = c.calloc(new_cap, @sizeOf(i32)) orelse return false;
    const table: [*]i32 = @ptrCast(@alignCast(raw));
    var i: usize = 0;
    while (i < new_cap) : (i += 1) table[i] = -1;
    const mask = new_cap - 1;
    i = 0;
    while (i < impl.count) : (i += 1) {
        if (!impl.entries.?[i].valid) continue;
        var pos: usize = @intCast(ccHash(impl.entries.?[i].key) & @as(u64, @intCast(mask)));
        var steps: usize = 0;
        while (table[pos] != -1) {
            steps += 1;
            if (steps >= new_cap) {
                c.free(table);
                return false;
            }
            pos = (pos + 1) & mask;
        }
        table[pos] = @intCast(i);
    }
    c.free(impl.index);
    impl.index = table;
    impl.index_cap = new_cap;
    impl.index_tomb = 0;
    return true;
}
fn ccEnsureIndex(impl: *CcImpl) bool {
    if (impl.valid_count > 1073741823 or impl.index_tomb > 1073741823) return false;
    if (impl.index_retry_tick != 0 and (impl.tick < impl.index_retry_tick or impl.index_retry_tick == 0xffffffffffffffff)) return true;
    var need_cap: usize = 64;
    while (need_cap < (impl.valid_count + 1) * 2) need_cap *= 2;
    if (impl.index_cap != 0 and need_cap <= impl.index_cap and impl.index_tomb <= impl.index_cap / 4) return true;
    if (impl.index_cap > 1073741823) return false;
    const target: usize = need_cap;
    if (ccRebuildIndex(impl, target)) {
        impl.index_retry_tick = 0;
        return true;
    }
    const delay: u64 = @intCast(@max(@as(usize, 1024), impl.valid_count));
    impl.index_retry_tick = if (impl.tick > 0xffffffffffffffff - delay) 0xffffffffffffffff else impl.tick + delay;
    return true;
}
fn ccIndexInsert(impl: *CcImpl, idx: i32) void {
    if (impl.index_cap == 0) return;
    const mask = impl.index_cap - 1;
    const key = impl.entries.?[@intCast(idx)].key;
    var pos: usize = @intCast(ccHash(key) & @as(u64, @intCast(mask)));
    var first_tomb: ?usize = null;
    var steps: usize = 0;
    while (steps < impl.index_cap) : (steps += 1) {
        const v = impl.index.?[pos];
        if (v == -1) {
            const at = first_tomb orelse pos;
            if (first_tomb != null) impl.index_tomb -= 1;
            impl.index.?[at] = idx;
            return;
        }
        if (v == -2 and first_tomb == null) first_tomb = pos;
        pos = (pos + 1) & mask;
    }
    if (ccRebuildIndex(impl, impl.index_cap)) return;
    if (impl.index_cap <= 1073741823 and ccRebuildIndex(impl, impl.index_cap * 2)) return;
    c.free(impl.index);
    impl.index = null;
    impl.index_cap = 0;
    impl.index_tomb = 0;
    impl.index_retry_tick = impl.tick +| 1024;
}
fn ccIndexRemove(impl: *CcImpl, key: u64) void {
    if (impl.index_cap == 0) return;
    const mask = impl.index_cap - 1;
    var pos: usize = @intCast(ccHash(key) & @as(u64, @intCast(mask)));
    var steps: usize = 0;
    while (steps < impl.index_cap) : (steps += 1) {
        const v = impl.index.?[pos];
        if (v == -1) return;
        if (v >= 0 and impl.entries.?[@intCast(v)].key == key) {
            impl.index.?[pos] = -2;
            impl.index_tomb += 1;
            return;
        }
        pos = (pos + 1) & mask;
    }
    c.free(impl.index);
    impl.index = null;
    impl.index_cap = 0;
    impl.index_tomb = 0;
    impl.index_retry_tick = impl.tick +| 1024;
}
fn ccLruUnlink(impl: *CcImpl, idx: i32) void {
    const entry = &impl.entries.?[@intCast(idx)];
    if (entry.lru_prev >= 0) impl.entries.?[@intCast(entry.lru_prev)].lru_next = entry.lru_next else impl.lru_head = entry.lru_next;
    if (entry.lru_next >= 0) impl.entries.?[@intCast(entry.lru_next)].lru_prev = entry.lru_prev else impl.lru_tail = entry.lru_prev;
    entry.lru_prev = -1;
    entry.lru_next = -1;
}
fn ccLruPushTail(impl: *CcImpl, idx: i32) void {
    const entry = &impl.entries.?[@intCast(idx)];
    entry.lru_prev = impl.lru_tail;
    entry.lru_next = -1;
    if (impl.lru_tail >= 0) impl.entries.?[@intCast(impl.lru_tail)].lru_next = idx else impl.lru_head = idx;
    impl.lru_tail = idx;
}
fn ccLruTouch(impl: *CcImpl, idx: i32) void {
    if (impl.lru_tail == idx) return;
    ccLruUnlink(impl, idx);
    ccLruPushTail(impl, idx);
}
fn ccFreeSlot(impl: *CcImpl, idx: i32) void {
    const entry = &impl.entries.?[@intCast(idx)];
    ccIndexRemove(impl, entry.key);
    ccLruUnlink(impl, idx);
    if (entry.pins > 0) impl.pinned_bytes -= entry.len;
    impl.bytes -= entry.len;
    c.free(entry.code);
    entry.code = null;
    entry.len = 0;
    entry.valid = false;
    entry.pins = 0;
    entry.next_free = impl.free_head;
    impl.free_head = idx;
    impl.valid_count -= 1;
}
fn ccTick(impl: *CcImpl) u64 {
    if (impl.tick != 0xffffffffffffffff) impl.tick += 1;
    return impl.tick;
}
fn ccEvict(impl: *CcImpl, need: usize, exclude_idx: i32, exclude_len: usize) bool {
    if (impl.pinned_bytes > impl.bytes or exclude_len > impl.bytes - impl.pinned_bytes) return false;
    if (impl.bytes - exclude_len + need <= impl.budget) return true;
    const evictable = impl.bytes - impl.pinned_bytes - exclude_len;
    if (impl.bytes - exclude_len - evictable + need > impl.budget) return false;
    var cur = impl.lru_head;
    var steps: usize = 0;
    const max_steps = impl.valid_count;
    while (impl.bytes - exclude_len + need > impl.budget) {
        if (cur < 0 or steps > max_steps) return false;
        steps += 1;
        const nxt = impl.entries.?[@intCast(cur)].lru_next;
        const entry = &impl.entries.?[@intCast(cur)];
        if (cur != exclude_idx and entry.valid and entry.pins == 0) {
            ccFreeSlot(impl, cur);
            impl.evictions +|= 1;
        }
        cur = nxt;
    }
    return true;
}

export fn if_code_cache_put(cache: ?*anyopaque, key: u64, code: ?[*]const u8, len: usize) c_int {
    const impl = ccAcquire(cache, false) orelse return abi.ERR_INVALID;
    defer _ = ccRelease(impl);
    const src = code orelse return abi.ERR_INVALID;
    if (len == 0 or len > impl.budget) return abi.ERR_INVALID;
    const copy = abi.allocBytes(len) orelse return abi.ERR_OOM;
    _ = c.memcpy(copy, src, len);
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    if (!ccEnsureIndex(impl)) {
        c.free(copy);
        return abi.ERR_OOM;
    }
    const existing_idx = ccFindIdx(impl, key);
    var existing_len: usize = 0;
    if (existing_idx >= 0) {
        if (impl.entries.?[@intCast(existing_idx)].pins > 0) {
            c.free(copy);
            return abi.ERR_INVALID;
        }
        existing_len = impl.entries.?[@intCast(existing_idx)].len;
    }
    if (existing_idx < 0 and impl.free_head < 0 and impl.count >= 1073741823) {
        c.free(copy);
        return abi.ERR_OOM;
    }
    if (existing_idx < 0 and impl.valid_count >= 1048576 and impl.bytes +| len <= impl.budget) {
        c.free(copy);
        return abi.ERR_OOM;
    }
    if (existing_idx < 0 and impl.free_head < 0 and impl.count == impl.cap) {
        if (impl.cap > 1073741823) {
            c.free(copy);
            return abi.ERR_OOM;
        }
        const ncap: usize = if (impl.cap != 0) impl.cap * 2 else 16;
        const raw = c.realloc(impl.entries, ncap * @sizeOf(CcEntry)) orelse {
            c.free(copy);
            return abi.ERR_OOM;
        };
        impl.entries = @ptrCast(@alignCast(raw));
        var j: usize = impl.cap;
        while (j < ncap) : (j += 1) impl.entries.?[j] = .{};
        impl.cap = ncap;
    }
    if (!ccEvict(impl, len, existing_idx, existing_len)) {
        c.free(copy);
        return abi.ERR_OOM;
    }
    if (existing_idx >= 0) ccFreeSlot(impl, existing_idx);
    var slot_idx: i32 = -1;
    if (impl.free_head >= 0) {
        slot_idx = impl.free_head;
        impl.free_head = impl.entries.?[@intCast(slot_idx)].next_free;
    } else {
        if (impl.count == impl.cap) {
            if (impl.cap > 1073741823) {
                c.free(copy);
                return abi.ERR_OOM;
            }
            const ncap: usize = if (impl.cap != 0) impl.cap * 2 else 16;
            const raw = c.realloc(impl.entries, ncap * @sizeOf(CcEntry)) orelse {
                c.free(copy);
                return abi.ERR_OOM;
            };
            impl.entries = @ptrCast(@alignCast(raw));
            var j: usize = impl.cap;
            while (j < ncap) : (j += 1) impl.entries.?[j] = .{};
            impl.cap = ncap;
        }
        slot_idx = @intCast(impl.count);
        impl.count += 1;
    }
    impl.entries.?[@intCast(slot_idx)] = .{ .key = key, .code = copy, .len = len, .last_used = ccTick(impl), .pins = 0, .valid = true, .next_free = -1 };
    ccLruPushTail(impl, slot_idx);
    ccIndexInsert(impl, slot_idx);
    impl.valid_count += 1;
    impl.bytes += len;
    impl.puts +|= 1;
    return abi.OK;
}

export fn if_code_cache_get(cache: ?*anyopaque, key: u64, out_ptr: ?*?[*]const u8, out_len: ?*usize) bool {
    return if_code_cache_get_pinned(cache, key, out_ptr, out_len, false);
}

// With pin=true the returned pointer stays valid until the caller unpins
// with if_code_cache_pin(cache, key, false); eviction/replacement of a
// pinned entry is refused. pin=false keeps the legacy borrowed pointer,
// which a concurrent put/remove may free.
export fn if_code_cache_get_pinned(cache: ?*anyopaque, key: u64, out_ptr: ?*?[*]const u8, out_len: ?*usize, pin: bool) bool {
    const impl = ccAcquire(cache, false) orelse return false;
    defer _ = ccRelease(impl);
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    const entry_idx = ccFindIdx(impl, key);
    if (entry_idx < 0) {
        impl.misses +|= 1;
        return false;
    }
    const entry = &impl.entries.?[@intCast(entry_idx)];
    if (pin and entry.pins == ~@as(usize, 0)) return false;
    entry.last_used = ccTick(impl);
    ccLruTouch(impl, entry_idx);
    impl.hits +|= 1;
    if (pin) {
        if (entry.pins == 0) impl.pinned_bytes += entry.len;
        entry.pins +|= 1;
        if (@atomicLoad(usize, &impl.total_pins, .acquire) != ~@as(usize, 0)) _ = @atomicRmw(usize, &impl.total_pins, .Add, 1, .acq_rel);
    }
    if (out_ptr) |p| p.* = entry.code;
    if (out_len) |l| l.* = entry.len;
    return true;
}

export fn if_code_cache_pin(cache: ?*anyopaque, key: u64, pin: bool) c_int {
    const impl = ccAcquire(cache, !pin) orelse return abi.ERR_INVALID;
    defer _ = ccRelease(impl);
    if (pin) {
        optSpinLock(&cc_registry_lock);
        const is_dead = impl.dead;
        optSpinUnlock(&cc_registry_lock);
        if (is_dead) return abi.ERR_INVALID;
    }
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    const entry_idx = ccFindIdx(impl, key);
    if (entry_idx < 0) return abi.ERR_NOT_FOUND;
    const entry = &impl.entries.?[@intCast(entry_idx)];
    if (pin) {
        if (entry.pins == ~@as(usize, 0)) return abi.ERR_OOM;
        if (entry.pins == 0) impl.pinned_bytes += entry.len;
        entry.pins +|= 1;
        ccLruTouch(impl, entry_idx);
        if (@atomicLoad(usize, &impl.total_pins, .acquire) != ~@as(usize, 0)) _ = @atomicRmw(usize, &impl.total_pins, .Add, 1, .acq_rel);
    } else if (entry.pins > 0) {
        entry.pins -= 1;
        if (entry.pins == 0) impl.pinned_bytes -= entry.len;
        ccLruTouch(impl, entry_idx);
        const tp = @atomicLoad(usize, &impl.total_pins, .acquire);
        if (tp > 0 and tp != ~@as(usize, 0)) _ = @atomicRmw(usize, &impl.total_pins, .Sub, 1, .acq_rel);
    }
    return abi.OK;
}

export fn if_code_cache_remove(cache: ?*anyopaque, key: u64) c_int {
    const impl = ccAcquire(cache, false) orelse return abi.ERR_INVALID;
    defer _ = ccRelease(impl);
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    const idx = ccFindIdx(impl, key);
    if (idx < 0) return abi.ERR_NOT_FOUND;
    if (impl.entries.?[@intCast(idx)].pins > 0) return abi.ERR_INVALID;
    ccFreeSlot(impl, idx);
    _ = ccEnsureIndex(impl);
    return abi.OK;
}

export fn if_code_cache_stats(cache: ?*const anyopaque, out: ?*CodeCacheStats) c_int {
    const impl = ccAcquire(cache, false) orelse return abi.ERR_INVALID;
    defer _ = ccRelease(impl);
    const o = out orelse return abi.ERR_INVALID;
    optSpinLock(&impl.lock);
    defer optSpinUnlock(&impl.lock);
    const entries: usize = impl.valid_count;
    o.* = .{
        .hits = impl.hits,
        .misses = impl.misses,
        .puts = impl.puts,
        .evictions = impl.evictions,
        .entries = entries,
        .bytes = impl.bytes,
        .budget = impl.budget,
    };
    return abi.OK;
}

export fn if_code_cache_destroy(cache: ?*anyopaque) void {
    const impl = ccAcquire(cache, true) orelse return;
    optSpinLock(&cc_registry_lock);
    const claimed = !impl.dead;
    impl.dead = true;
    optSpinUnlock(&cc_registry_lock);
    if (!ccRelease(impl) and claimed) _ = ccRelease(impl);
}



const OptBgJob = struct {
    state: u32 = 0,
    detached: bool = false,
    lock: u32 = 0,
    rc: c_int = abi.ERR_UNSUPPORTED,
    code: ?*anyopaque = null,
    prog: abi.BcProgram = .{ .instrs = null, .len = 0, .nargs = 0, .nlocals = 0, .max_stack = 0 },
    instrs: ?[*]abi.BcInstr = null,
    arch: c_int = 0,
    id: u64 = 0,
    refs: usize = 0,
    dead: bool = false,
    next: ?*OptBgJob = null,
};
var opt_bg_registry_reg: RegTable(OptBgJob, null) = .{};
var opt_bg_registry_lock: u32 = 0;
fn optBgAcquire(job_in: ?*anyopaque, allow_dead: bool) ?*OptBgJob {
    const ptr = job_in orelse return null;
    optSpinLock(&opt_bg_registry_lock);
    defer optSpinUnlock(&opt_bg_registry_lock);
    var prev: ?*OptBgJob = null;
    var cur = opt_bg_registry_reg.slot(ptr).*;
    while (cur) |job| : (cur = job.next) {
        if (@as(*anyopaque, @ptrCast(job)) == ptr) {
            if (job.dead and !allow_dead) return null;
            if (prev) |pr| {
                pr.next = job.next;
                job.next = opt_bg_registry_reg.slot(ptr).*;
                opt_bg_registry_reg.slot(ptr).* = job;
            }
            job.refs +|= 1;
            return job;
        }
        prev = job;
    }
    return null;
}
fn optBgRelease(job: *OptBgJob) bool {
    var should_free = false;
    var code: ?*anyopaque = null;
    optSpinLock(&opt_bg_registry_lock);
    if (job.refs > 0 and job.refs != ~@as(usize, 0)) job.refs -= 1;
    if (job.dead and job.refs == 0) {
        var prev: ?*OptBgJob = null;
        var cur = opt_bg_registry_reg.slot(job).*;
        while (cur) |node| : (cur = node.next) {
            if (node == job) {
                if (prev) |pr| pr.next = node.next else opt_bg_registry_reg.slot(node).* = node.next;
                should_free = true;
                opt_bg_registry_reg.noteRemove();
                break;
            }
            prev = node;
        }
    }
    optSpinUnlock(&opt_bg_registry_lock);
    if (should_free) {
        optSpinLock(&job.lock);
        code = job.code;
        job.code = null;
        optSpinUnlock(&job.lock);
        if (code) |cd| if_opt_destroy(cd);
        c.free(job.instrs);
        c.free(job);
    }
    return should_free;
}
fn optBgRun(job: *OptBgJob) void {
    var code: ?*anyopaque = null;
    const rc = optCompileImpl(&job.prog, job.arch, &code, null, true);
    optSpinLock(&job.lock);
    job.rc = rc;
    job.code = code;
    job.state = 1;
    optSpinUnlock(&job.lock);
    _ = optBgRelease(job);
}
fn optBgMain(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    optBgRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn optBgMainWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    optBgRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}

