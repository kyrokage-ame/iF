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
const if_math_random_fn = @extern(?*const fn () callconv(.c) f64, .{ .name = "if_math_random", .linkage = .weak });
pub const ArchDepthState = extern struct { depth: ?*u32 = null, overflow: ?*u32 = null, limit: u32 = 8192 };
threadlocal var arch_tls_depth: u32 = 0;
threadlocal var arch_tls_overflow: u32 = 0;
pub const IrOpInfo = extern struct {
    supported: u32 = 0,
    need: i32 = -1,
    delta: i32 = -1,
    arg_kind: u32 = 0,
    deopt_reason: u32 = 0,
    spec_cap: u32 = 0,
};

pub const SEH_REQ_FS0_CHAIN: u32 = 1;
pub const SEH_REQ_HANDLER_RECORD: u32 = 2;
pub const SEH_REQ_FRAME_LAYOUT: u32 = 4;
pub const SEH_REQ_DEPTH_UNWIND: u32 = 8;
pub const SEH_REQ_SAFE_SEH: u32 = 16;
const if_jit_depth_state_fn = @extern(?*const fn (*ArchDepthState) callconv(.c) void, .{ .name = "if_jit_depth_state", .linkage = .weak });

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

// Helper ABI for OP_MATH1/OP_MATH2/OP_RANDOM in emitted code.
// Addresses are absolute target-process addresses embedded as immediates;
// emitted bytes are therefore not position independent when these ops are
// present. Callers emitting for another process must pass that process's
// helper addresses via if_jit_emit_arch_ex. A null entry makes any program
// using that helper fail with ERR_UNSUPPORTED instead of emitting a bad call.
// math1 kinds 0..21 and math2 kinds 0..3 match jit.zig/jit_opt.zig.
// Calling conventions: x86 cdecl (f64 stack args, st0 return),
// armv7/thumb2 AAPCS hard-float (d0/d1, d0 return),
// riscv64 LP64D (fa0/fa1), loongarch64 LP64D (fa0/fa1).
pub const JitArchHelpers = extern struct {
    version: u32 = 3,
    reserved: u32 = 0,
    math1: [22]usize = @splat(0),
    math2: [4]usize = @splat(0),
    random: usize = 0,
    depth_addr: usize = 0,
    overflow_addr: usize = 0,
    depth_limit: u32 = 8192,
    depth_reserved: u32 = 0,
    fmod: usize = 0,
};

fn defaultHelpers() JitArchHelpers {
    var h: JitArchHelpers = .{};
    h.math1 = .{
        @intFromPtr(&sin), @intFromPtr(&cos), @intFromPtr(&tan),
        @intFromPtr(&asin), @intFromPtr(&acos), @intFromPtr(&atan),
        @intFromPtr(&sinh), @intFromPtr(&cosh), @intFromPtr(&tanh),
        @intFromPtr(&asinh), @intFromPtr(&acosh), @intFromPtr(&atanh),
        @intFromPtr(&exp), @intFromPtr(&expm1), @intFromPtr(&log),
        @intFromPtr(&log2), @intFromPtr(&log10), @intFromPtr(&log1p),
        @intFromPtr(&cbrt), @intFromPtr(&mathClz32), @intFromPtr(&mathFround),
        @intFromPtr(&mathF16round),
    };
    h.math2 = .{ @intFromPtr(&pow), @intFromPtr(&atan2), @intFromPtr(&hypot), @intFromPtr(&mathImul) };
    h.fmod = @intFromPtr(&fmod);
    if (if_math_random_fn) |f| {
        if (@intFromPtr(f) != 0) h.random = @intFromPtr(f);
    }
    if (if_jit_depth_state_fn) |f| {
        if (@intFromPtr(f) != 0) {
            var st: ArchDepthState = .{};
            f(&st);
            if (st.depth != null and st.overflow != null and st.limit != 0 and st.limit <= 1048576 and st.depth.? != st.overflow.? and @intFromPtr(st.depth.?) % 4 == 0 and @intFromPtr(st.overflow.?) % 4 == 0) {
                h.depth_addr = @intFromPtr(st.depth.?);
                h.overflow_addr = @intFromPtr(st.overflow.?);
                h.depth_limit = st.limit;
            }
        }
    }
    return h;
}

fn helperFits(arch: c_int, addr: usize) bool {
    if (addr == 0) return false;
    if (arch == ARCH_X86 or arch == ARCH_ARMV7 or arch == ARCH_THUMB2) return addr <= 0xffffffff;
    return true;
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
pub const HELPERS_V4_LOAD_PROP_OFF: usize = @sizeOf(JitArchHelpers);
pub const HELPERS_V4_GUARD_SHAPE_OFF: usize = HELPERS_V4_LOAD_PROP_OFF + @sizeOf(usize);
pub const HELPERS_V4_CALL_OFF: usize = HELPERS_V4_GUARD_SHAPE_OFF + @sizeOf(usize);
pub const HELPERS_V4_ALLOC_OFF: usize = HELPERS_V4_CALL_OFF + @sizeOf(usize);
pub const HELPERS_V4_SHAPE_BASE_OFF: usize = HELPERS_V4_ALLOC_OFF + @sizeOf(usize);
pub const HELPERS_V4_SIZE: usize = HELPERS_V4_SHAPE_BASE_OFF + @sizeOf(usize);

pub const ARCH_X86: c_int = 1;
pub const ARCH_ARMV7: c_int = 2;
pub const ARCH_THUMB2: c_int = 3;
pub const ARCH_RISCV64: c_int = 4;
pub const ARCH_LOONGARCH64: c_int = 5;

const Layout = struct {
    nargs: c_int = 0,
    nlocals: c_int = 0,
    stackcap: c_int = 0,
    callcap: c_int = 0,
    slots: c_int = 0,
};

fn validate(prog: ?*const abi.BcProgram, layout: *Layout, arch: c_int, helpers: *const JitArchHelpers) c_int {
    const p = prog orelse return abi.ERR_INVALID;
    const instrs = p.instrs orelse return abi.ERR_INVALID;
    if (p.len == 0 or p.len > 1000000) return abi.ERR_INVALID;
    if (p.nargs < 0 or p.nargs > 256) return abi.ERR_INVALID;
    if (p.nlocals < 0 or p.nlocals > 1024) return abi.ERR_INVALID;
    if (p.max_stack < 0 or p.max_stack > 4095) return abi.ERR_INVALID;
    var maxargc: c_int = 0;
    var i: usize = 0;
    while (i < p.len) : (i += 1) {
        const in = instrs[i];
        switch (in.op) {
            OP_CONST, OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_NEG, OP_SQRT, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_RET, OP_POP, OP_DUP => {},
            OP_MOD => {
                if (!helperFits(arch, helpers.fmod)) return abi.ERR_UNSUPPORTED;
            },
            OP_MATH1 => {
                if (in.arg < 0 or in.arg >= 22) return abi.ERR_INVALID;
                if (!helperFits(arch, helpers.math1[@intCast(in.arg)])) return abi.ERR_UNSUPPORTED;
            },
            OP_MATH2 => {
                if (in.arg < 0 or in.arg >= 4) return abi.ERR_INVALID;
                if (!helperFits(arch, helpers.math2[@intCast(in.arg)])) return abi.ERR_UNSUPPORTED;
            },
            OP_RANDOM => {
                if (!helperFits(arch, helpers.random)) return abi.ERR_UNSUPPORTED;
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
                if (!helperFits(arch, helpers.depth_addr) or !helperFits(arch, helpers.overflow_addr)) return abi.ERR_UNSUPPORTED;
                if (helpers.depth_addr % 4 != 0 or helpers.overflow_addr % 4 != 0) return abi.ERR_UNSUPPORTED;
                if (helpers.depth_addr == helpers.overflow_addr or helpers.depth_limit == 0 or helpers.depth_limit > 1048576) return abi.ERR_UNSUPPORTED;
                if (in.arg > maxargc) maxargc = in.arg;
            },
            OP_LOAD_PROP, OP_GUARD_SHAPE, OP_CALL, OP_INT32_CHECK, OP_ALLOC => return abi.ERR_UNSUPPORTED,
            else => return abi.ERR_INVALID,
        }
    }
    layout.nargs = p.nargs;
    layout.nlocals = p.nlocals;
    layout.stackcap = if (p.max_stack < 16) 16 else p.max_stack;
    layout.callcap = if (maxargc > p.nargs) maxargc else p.nargs;
    if (layout.callcap < 1) layout.callcap = 1;
    layout.slots = layout.nlocals + layout.stackcap + layout.callcap + 2;
    return validateDepths(p, p.max_stack);
}

fn validateDepths(p: *const abi.BcProgram, declared_max: c_int) c_int {
    const instrs = p.instrs.?;
    const depths_raw = c.calloc(p.len + 1, @sizeOf(i32)) orelse return abi.ERR_OOM;
    defer c.free(depths_raw);
    const depths: [*]i32 = @ptrCast(@alignCast(depths_raw));
    const queue_raw = c.calloc(p.len + 1, @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(queue_raw);
    const queue: [*]usize = @ptrCast(@alignCast(queue_raw));
    var i: usize = 0;
    while (i <= p.len) : (i += 1) depths[i] = -1;
    depths[0] = 0;
    queue[0] = 0;
    var qh: usize = 0;
    var qt: usize = 1;
    while (qh < qt) {
        const pc = queue[qh];
        qh += 1;
        if (pc >= p.len) continue;
        const in = instrs[pc];
        const depth = depths[pc];
        var need: i32 = 0;
        var delta: i32 = 0;
        switch (in.op) {
            OP_CONST, OP_LOAD_ARG, OP_LOAD_LOCAL, OP_RANDOM => delta = 1,
            OP_DUP => {
                need = 1;
                delta = 1;
            },
            OP_STORE_LOCAL, OP_POP, OP_JZ => {
                need = 1;
                delta = -1;
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD, OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE, OP_MATH2 => {
                need = 2;
                delta = -1;
            },
            OP_NEG, OP_SQRT, OP_MATH1 => need = 1,
            OP_CALL_SELF => {
                need = in.arg;
                delta = 1 - in.arg;
            },
            else => {},
        }
        if (depth < need) return abi.ERR_INVALID;
        const next_depth = depth + delta;
        if (next_depth < 0 or next_depth > declared_max) return abi.ERR_INVALID;
        var succs: [2]usize = .{ pc + 1, pc + 1 };
        var nsucc: usize = 1;
        if (in.op == OP_JMP) {
            succs[0] = @intCast(in.arg);
        } else if (in.op == OP_JZ) {
            succs[1] = @intCast(in.arg);
            nsucc = 2;
        } else if (in.op == OP_RET) {
            nsucc = 0;
        }
        var si: usize = 0;
        while (si < nsucc) : (si += 1) {
            const succ = succs[si];
            if (succ > p.len) return abi.ERR_INVALID;
            if (depths[succ] < 0) {
                depths[succ] = next_depth;
                queue[qt] = succ;
                qt += 1;
            } else if (depths[succ] != next_depth) {
                return abi.ERR_INVALID;
            }
        }
    }
    if (depths[p.len] >= 0) return abi.ERR_INVALID;
    return abi.OK;
}

const Fixup = struct { pos: usize, target: c_int, kind: c_int, aux: u32 };

const Emit = struct {
    out: *abi.Buf,
    base: usize,
    fix: ?[*]Fixup = null,
    nfix: usize = 0,
    capfix: usize = 0,
    err: c_int = abi.OK,
};

fn epos(e: *const Emit) usize {
    return e.out.len - e.base;
}

fn ebytes(e: *Emit, data: ?*const anyopaque, n: usize) void {
    if (e.err != abi.OK) return;
    if (e.out.len < e.base or n > 268435456 or epos(e) > 268435456 - n) {
        e.err = abi.ERR_UNSUPPORTED;
        return;
    }
    if (if_buf_append(e.out, data, n) != abi.OK) e.err = abi.ERR_OOM;
}

fn e8(e: *Emit, v: u8) void {
    ebytes(e, &v, 1);
}

fn e32(e: *Emit, v: u32) void {
    const b = [4]u8{ @truncate(v), @truncate(v >> 8), @truncate(v >> 16), @truncate(v >> 24) };
    ebytes(e, &b, 4);
}

fn eseq(e: *Emit, bytes: []const u8) void {
    ebytes(e, bytes.ptr, bytes.len);
}

fn efix(e: *Emit, target: c_int, kind: c_int, aux: u32) void {
    if (e.err != abi.OK) return;
    if (e.nfix == e.capfix) {
        if (e.capfix >= 4194304) {
            e.err = abi.ERR_OOM;
            return;
        }
        const ncap: usize = if (e.capfix != 0) e.capfix * 2 else 16;
        const nf = c.realloc(e.fix, ncap * @sizeOf(Fixup)) orelse {
            e.err = abi.ERR_OOM;
            return;
        };
        e.fix = @ptrCast(@alignCast(nf));
        e.capfix = ncap;
    }
    e.fix.?[e.nfix] = .{ .pos = epos(e), .target = target, .kind = kind, .aux = aux };
    e.nfix += 1;
}

fn put32(dst: [*]u8, v: u32) void {
    dst[0] = @truncate(v);
    dst[1] = @truncate(v >> 8);
    dst[2] = @truncate(v >> 16);
    dst[3] = @truncate(v >> 24);
}

fn get32(src: [*]const u8) u32 {
    return @as(u32, src[0]) | (@as(u32, src[1]) << 8) | (@as(u32, src[2]) << 16) | (@as(u32, src[3]) << 24);
}

fn efinish(e: *Emit, prog: *const abi.BcProgram, offsets: [*]const usize, epi: usize, ovf: usize) c_int {
    const rc = efinishInner(e, prog, offsets, epi, ovf);
    if (rc != abi.OK) e.out.len = e.base;
    return rc;
}
fn efinishInner(e: *Emit, prog: *const abi.BcProgram, offsets: [*]const usize, epi: usize, ovf: usize) c_int {
    if (e.err != abi.OK) return e.err;
    const data = e.out.data orelse return abi.ERR_OOM;
    var i: usize = 0;
    while (i < e.nfix) : (i += 1) {
        const f = e.fix.?[i];
        var target: usize = ovf;
        if (f.target >= 0 and @as(usize, @intCast(f.target)) < prog.len) {
            target = offsets[@intCast(f.target)];
        } else if (f.target >= 0 and @as(usize, @intCast(f.target)) == prog.len) {
            target = epi;
        }
        if (e.out.len < e.base or f.pos > e.out.len - e.base or e.out.len - e.base - f.pos < 4) return abi.ERR_INVALID;
        const dst: [*]u8 = data + e.base + f.pos;
        const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(f.pos));
        switch (f.kind) {
            0 => {
                const v: i64 = rel - 4;
                if (v < -2147483648 or v > 2147483647) return abi.ERR_INVALID;
                put32(dst, @bitCast(@as(i32, @intCast(v))));
            },
            1 => {
                if ((rel - 8) & 3 != 0) return abi.ERR_INVALID;
                const v: i64 = @divTrunc(rel - 8, 4);
                if (v < -8388608 or v > 8388607) return abi.ERR_INVALID;
                put32(dst, (get32(dst) & 0xff000000) | (@as(u32, @bitCast(@as(i32, @intCast(v)))) & 0x00ffffff));
            },
            2, 3 => {
                const off: i64 = rel - 4;
                if (off & 1 != 0) return abi.ERR_INVALID;
                const hw1_old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8);
                var hw1: u32 = 0;
                var hw2: u32 = 0;
                if (f.kind == 2) {
                    if (off < -16777216 or off > 16777214) return abi.ERR_INVALID;
                    const u: u32 = @bitCast(@as(i32, @intCast(off)));
                    const s: u32 = (u >> 24) & 1;
                    const bi1: u32 = (u >> 23) & 1;
                    const bi2: u32 = (u >> 22) & 1;
                    const j1: u32 = 1 ^ bi1 ^ s;
                    const j2: u32 = 1 ^ bi2 ^ s;
                    hw1 = (hw1_old & 0xf800) | (s << 10) | ((u >> 12) & 0x3ff);
                    hw2 = f.aux | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff);
                } else {
                    if (off < -1048576 or off > 1048574) return abi.ERR_INVALID;
                    const u: u32 = @bitCast(@as(i32, @intCast(off)));
                    const s: u32 = (u >> 20) & 1;
                    const j2: u32 = (u >> 19) & 1;
                    const j1: u32 = (u >> 18) & 1;
                    hw1 = (hw1_old & 0xfbc0) | (s << 10) | ((u >> 12) & 0x3f);
                    hw2 = 0x8000 | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff);
                }
                dst[0] = @truncate(hw1);
                dst[1] = @truncate(hw1 >> 8);
                dst[2] = @truncate(hw2);
                dst[3] = @truncate(hw2 >> 8);
            },
            4 => {
                if (rel & 1 != 0 or rel < -1048576 or rel > 1048574) return abi.ERR_INVALID;
                const u: u32 = @bitCast(@as(i32, @intCast(rel)));
                const v: u32 = ((u >> 20) & 1) << 31 | ((u >> 1) & 0x3ff) << 21 | ((u >> 11) & 1) << 20 | ((u >> 12) & 0xff) << 12;
                put32(dst, (get32(dst) & 0x00000fff) | v);
            },
            5 => {
                if (rel & 3 != 0) return abi.ERR_INVALID;
                const words: i64 = @divTrunc(rel, 4);
                if (words < -33554432 or words > 33554431) return abi.ERR_INVALID;
                const u: u32 = @bitCast(@as(i32, @intCast(words)));
                put32(dst, (get32(dst) & 0xfc000000) | ((u & 0xffff) << 10) | ((u >> 16) & 0x3ff));
            },
            else => return abi.ERR_INVALID,
        }
    }
    return abi.OK;
}

fn patch32At(e: *Emit, pos: usize, v: u32) void {
    if (e.err != abi.OK) return;
    const data = e.out.data orelse {
        e.err = abi.ERR_OOM;
        return;
    };
    if (e.out.len < e.base or pos > e.out.len - e.base or e.out.len - e.base - pos < 4) {
        e.err = abi.ERR_INVALID;
        return;
    }
    put32(data + e.base + pos, v);
}
fn patchRel32Field(e: *Emit, pos: usize, target: usize) void {
    const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(pos + 4));
    if (rel < -2147483648 or rel > 2147483647) {
        e.err = abi.ERR_INVALID;
        return;
    }
    patch32At(e, pos, @bitCast(@as(i32, @intCast(rel))));
}
fn allocOffsets(len: usize) ?[*]usize {
    const raw = c.calloc(len, @sizeOf(usize)) orelse return null;
    return @ptrCast(@alignCast(raw));
}

fn xDisp(layout: *const Layout, slot: c_int) u32 {
    const d: i32 = -(16 + 8 * (layout.slots - 1 - slot));
    return @bitCast(d);
}

fn xCheck(e: *Emit, prog: *const abi.BcProgram, layout: *const Layout) void {
    if (layout.stackcap <= 127) {
        eseq(e, &[_]u8{ 0x83, 0xfb });
        e8(e, @intCast(layout.stackcap));
    } else {
        eseq(e, &[_]u8{ 0x81, 0xfb });
        e32(e, @intCast(layout.stackcap));
    }
    eseq(e, &[_]u8{ 0x0f, 0x83 });
    efix(e, @intCast(prog.len + 1), 0, 0);
    e32(e, 0);
}

fn xPushSt0(e: *Emit) void {
    eseq(e, &[_]u8{ 0xdd, 0x1c, 0xdf, 0x43 });
}

fn emitX86(prog: ?*const abi.BcProgram, out: *abi.Buf, helpers: *const JitArchHelpers) c_int {
    var layout: Layout = .{};
    const rc = validate(prog, &layout, ARCH_X86, helpers);
    if (rc != abi.OK) return rc;
    const p = prog.?;
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    const framesize: u32 = @intCast((layout.slots * 8 + 15) & ~@as(c_int, 15));
    eseq(&e, &[_]u8{ 0x55, 0x89, 0xe5, 0x53, 0x56, 0x57 });
    if (framesize <= 127) {
        eseq(&e, &[_]u8{ 0x83, 0xec });
        e8(&e, @intCast(framesize));
    } else {
        eseq(&e, &[_]u8{ 0x81, 0xec });
        e32(&e, framesize);
    }
    eseq(&e, &[_]u8{ 0x8b, 0x75, 0x08, 0x31, 0xdb, 0x8d, 0xbd });
    e32(&e, xDisp(&layout, layout.nlocals));
    var k: c_int = 0;
    while (k < layout.nlocals) : (k += 1) {
        eseq(&e, &[_]u8{ 0xc7, 0x85 });
        e32(&e, xDisp(&layout, k));
        e32(&e, 0);
        eseq(&e, &[_]u8{ 0xc7, 0x85 });
        e32(&e, xDisp(&layout, k) +% 4);
        e32(&e, 0);
    }
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len and e.err == abi.OK) : (i += 1) {
        const in = instrs[i];
        offsets[i] = epos(&e);
        switch (in.op) {
            OP_CONST => {
                xCheck(&e, p, &layout);
                const bits: u64 = @bitCast(in.imm);
                eseq(&e, &[_]u8{ 0xc7, 0x04, 0xdf });
                e32(&e, @truncate(bits));
                eseq(&e, &[_]u8{ 0xc7, 0x44, 0xdf, 0x04 });
                e32(&e, @truncate(bits >> 32));
                e8(&e, 0x43);
            },
            OP_LOAD_ARG => {
                xCheck(&e, p, &layout);
                if (in.arg == 0) {
                    eseq(&e, &[_]u8{ 0xdd, 0x06 });
                } else if (in.arg <= 15) {
                    eseq(&e, &[_]u8{ 0xdd, 0x46 });
                    e8(&e, @intCast(8 * in.arg));
                } else {
                    eseq(&e, &[_]u8{ 0xdd, 0x86 });
                    e32(&e, @intCast(8 * in.arg));
                }
                xPushSt0(&e);
            },
            OP_LOAD_LOCAL => {
                xCheck(&e, p, &layout);
                eseq(&e, &[_]u8{ 0xdd, 0x85 });
                e32(&e, xDisp(&layout, in.arg));
                xPushSt0(&e);
            },
            OP_STORE_LOCAL => {
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf8, 0x4b, 0xdd, 0x9d });
                e32(&e, xDisp(&layout, in.arg));
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf0, 0xdd, 0x44, 0xdf, 0xf8 });
                e8(&e, 0xde);
                e8(&e, if (in.op == OP_ADD) 0xc1 else if (in.op == OP_SUB) 0xe9 else if (in.op == OP_MUL) 0xc9 else 0xf9);
                eseq(&e, &[_]u8{ 0xdd, 0x5c, 0xdf, 0xf0, 0x4b });
            },
            OP_MOD => {
                eseq(&e, &[_]u8{ 0x83, 0xec, 0x0c, 0x8b, 0x44, 0xdf, 0xfc, 0x50, 0x8b, 0x44, 0xdf, 0xf8, 0x50, 0x8b, 0x44, 0xdf, 0xf4, 0x50, 0x8b, 0x44, 0xdf, 0xf0, 0x50, 0xb9 });
                e32(&e, @truncate(helpers.fmod));
                eseq(&e, &[_]u8{ 0xff, 0xd1, 0x83, 0xc4, 0x1c, 0x4b, 0xdd, 0x5c, 0xdf, 0xf8 });
            },
            OP_NEG => {
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf8, 0xd9, 0xe0, 0xdd, 0x5c, 0xdf, 0xf8 });
            },
            OP_SQRT => {
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf8, 0xd9, 0xfa, 0xdd, 0x5c, 0xdf, 0xf8 });
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf8, 0xdd, 0x44, 0xdf, 0xf0, 0x31, 0xc0, 0xdf, 0xf1, 0xdd, 0xd8, 0x0f });
                e8(&e, if (in.op == OP_LT) 0x92 else if (in.op == OP_LE) 0x96 else if (in.op == OP_GT) 0x97 else if (in.op == OP_GE) 0x93 else if (in.op == OP_EQ) 0x94 else 0x95);
                e8(&e, 0xc0);
                if (in.op == OP_LT or in.op == OP_LE or in.op == OP_GE or in.op == OP_EQ) {
                    eseq(&e, &[_]u8{ 0x7b, 0x02, 0x30, 0xc0 });
                }
                if (in.op == OP_NE) {
                    eseq(&e, &[_]u8{ 0x7b, 0x02, 0xb0, 0x01 });
                }
                eseq(&e, &[_]u8{ 0x0f, 0xb6, 0xc0, 0x50, 0xdb, 0x04, 0x24, 0xdd, 0x5c, 0xdf, 0xf0, 0x83, 0xc4, 0x04, 0x4b });
            },
            OP_JMP => {
                e8(&e, 0xe9);
                efix(&e, in.arg, 0, 0);
                e32(&e, 0);
            },
            OP_JZ => {
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf8, 0x4b, 0xd9, 0xe4, 0xdf, 0xe0, 0xdd, 0xd8, 0x9e, 0x7a, 0x06, 0x0f, 0x84 });
                efix(&e, in.arg, 0, 0);
                e32(&e, 0);
            },
            OP_MATH1 => {
                // esp%16==12 in body; pad 4 + 8-byte arg => 0 before call.
                eseq(&e, &[_]u8{ 0x83, 0xec, 0x04, 0x8b, 0x44, 0xdf, 0xfc, 0x50, 0x8b, 0x44, 0xdf, 0xf8, 0x50, 0xb9 });
                e32(&e, @truncate(helpers.math1[@intCast(in.arg)]));
                eseq(&e, &[_]u8{ 0xff, 0xd1, 0x83, 0xc4, 0x0c, 0xdd, 0x5c, 0xdf, 0xf8 });
            },
            OP_MATH2 => {
                eseq(&e, &[_]u8{ 0x83, 0xec, 0x0c, 0x8b, 0x44, 0xdf, 0xfc, 0x50, 0x8b, 0x44, 0xdf, 0xf8, 0x50, 0x8b, 0x44, 0xdf, 0xf4, 0x50, 0x8b, 0x44, 0xdf, 0xf0, 0x50, 0xb9 });
                e32(&e, @truncate(helpers.math2[@intCast(in.arg)]));
                eseq(&e, &[_]u8{ 0xff, 0xd1, 0x83, 0xc4, 0x1c, 0x4b, 0xdd, 0x5c, 0xdf, 0xf8 });
            },
            OP_RANDOM => {
                xCheck(&e, p, &layout);
                eseq(&e, &[_]u8{ 0x83, 0xec, 0x0c, 0xb9 });
                e32(&e, @truncate(helpers.random));
                eseq(&e, &[_]u8{ 0xff, 0xd1, 0x83, 0xc4, 0x0c });
                xPushSt0(&e);
            },
            OP_CALL_SELF => {
                if (in.arg == 0) xCheck(&e, p, &layout);
                const callbase = layout.nlocals + layout.stackcap;
                eseq(&e, &[_]u8{ 0x89, 0xd9 });
                if (in.arg > 127) {
                    eseq(&e, &[_]u8{ 0x81, 0xe9 });
                    e32(&e, @intCast(in.arg));
                } else if (in.arg > 0) {
                    eseq(&e, &[_]u8{ 0x83, 0xe9 });
                    e8(&e, @intCast(in.arg));
                }
                k = 0;
                while (k < in.arg) : (k += 1) {
                    var half: c_int = 0;
                    while (half < 2) : (half += 1) {
                        const d: c_int = 8 * k + 4 * half;
                        if (d == 0) {
                            eseq(&e, &[_]u8{ 0x8b, 0x04, 0xcf });
                        } else if (d <= 127) {
                            eseq(&e, &[_]u8{ 0x8b, 0x44, 0xcf });
                            e8(&e, @intCast(d));
                        } else {
                            eseq(&e, &[_]u8{ 0x8b, 0x84, 0xcf });
                            e32(&e, @intCast(d));
                        }
                        eseq(&e, &[_]u8{ 0x89, 0x85 });
                        e32(&e, xDisp(&layout, callbase + k) +% @as(u32, @intCast(4 * half)));
                    }
                }
                k = in.arg;
                while (k < layout.nargs) : (k += 1) {
                    eseq(&e, &[_]u8{ 0xc7, 0x85 });
                    e32(&e, xDisp(&layout, callbase + k));
                    e32(&e, 0);
                    eseq(&e, &[_]u8{ 0xc7, 0x85 });
                    e32(&e, xDisp(&layout, callbase + k) +% 4);
                    e32(&e, 0);
                }
                if (in.arg > 127) {
                    eseq(&e, &[_]u8{ 0x81, 0xeb });
                    e32(&e, @intCast(in.arg));
                } else if (in.arg > 0) {
                    eseq(&e, &[_]u8{ 0x83, 0xeb });
                    e8(&e, @intCast(in.arg));
                }
                e8(&e, 0xb8);
                e32(&e, @truncate(helpers.depth_addr));
                eseq(&e, &[_]u8{ 0xf0, 0xff, 0x00, 0x81, 0x38 });
                e32(&e, helpers.depth_limit);
                eseq(&e, &[_]u8{ 0x0f, 0x86 });
                const x_patch = epos(&e);
                e32(&e, 0);
                e8(&e, 0xb8);
                e32(&e, @truncate(helpers.depth_addr));
                eseq(&e, &[_]u8{ 0xf0, 0xff, 0x08, 0xb8 });
                e32(&e, @truncate(helpers.overflow_addr));
                eseq(&e, &[_]u8{ 0xf0, 0xff, 0x00, 0x68, 0x00, 0x00, 0xf8, 0x7f, 0x6a, 0x01, 0xdd, 0x04, 0x24, 0x83, 0xc4, 0x08, 0xe9 });
                const x_done = epos(&e);
                e32(&e, 0);
                patchRel32Field(&e, x_patch, epos(&e));
                eseq(&e, &[_]u8{ 0x83, 0xec, 0x08, 0x8d, 0x85 });
                e32(&e, xDisp(&layout, callbase));
                e8(&e, 0x50);
                e8(&e, 0xe8);
                e32(&e, @bitCast(@as(i32, @intCast(-@as(i64, @intCast(epos(&e) + 4))))));
                eseq(&e, &[_]u8{ 0x83, 0xc4, 0x0c, 0xb8 });
                e32(&e, @truncate(helpers.depth_addr));
                eseq(&e, &[_]u8{ 0xf0, 0xff, 0x08 });
                patchRel32Field(&e, x_done, epos(&e));
                xPushSt0(&e);
            },
            OP_RET => {
                eseq(&e, &[_]u8{ 0x85, 0xdb, 0x75, 0x07, 0xd9, 0xee, 0xe9 });
                efix(&e, @intCast(p.len), 0, 0);
                e32(&e, 0);
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf8, 0xe9 });
                efix(&e, @intCast(p.len), 0, 0);
                e32(&e, 0);
            },
            OP_POP => e8(&e, 0x4b),
            OP_DUP => {
                xCheck(&e, p, &layout);
                eseq(&e, &[_]u8{ 0xdd, 0x44, 0xdf, 0xf8 });
                xPushSt0(&e);
            },
            else => e.err = abi.ERR_INVALID,
        }
    }
    const epi = epos(&e);
    eseq(&e, &[_]u8{ 0x8d, 0x65, 0xf4, 0x5f, 0x5e, 0x5b, 0x5d, 0xc3 });
    const ovf = epos(&e);
    eseq(&e, &[_]u8{ 0xd9, 0xee, 0xe9 });
    efix(&e, @intCast(p.len), 0, 0);
    e32(&e, 0);
    return efinish(&e, p, offsets, epi, ovf);
}

const ArmCtx = struct { e: *Emit, thumb: bool, layout: *const Layout, prog: *const abi.BcProgram };

fn aw(a: *ArmCtx, arm_word: u32, thumb_word: u32) void {
    e32(a.e, if (a.thumb) thumb_word else arm_word);
}

fn aThumbHw(hw1: u32, hw2: u32) u32 {
    return (hw2 << 16) | hw1;
}

fn aImmRot(v: u32) ?u32 {
    var rot: u32 = 0;
    while (rot < 16) : (rot += 1) {
        const shift: u5 = @intCast(rot * 2);
        const r = if (shift == 0) v else (v << shift) | (v >> @intCast(32 - @as(u32, shift)));
        if (r <= 0xff) return (rot << 8) | r;
    }
    return null;
}

fn aLoadImm(a: *ArmCtx, rd: u32, v: u32) void {
    const lo: u32 = v & 0xffff;
    const hi: u32 = v >> 16;
    aw(a, 0xe3000000 | ((lo >> 12) << 16) | (rd << 12) | (lo & 0xfff), aThumbHw(0xf240 | (((lo >> 11) & 1) << 10) | ((lo >> 12) & 0xf), (((lo >> 8) & 7) << 12) | (rd << 8) | (lo & 0xff)));
    if (hi != 0) {
        aw(a, 0xe3400000 | ((hi >> 12) << 16) | (rd << 12) | (hi & 0xfff), aThumbHw(0xf2c0 | ((hi >> 11) & 1) << 10 | ((hi >> 12) & 0xf), (((hi >> 8) & 7) << 12) | (rd << 8) | (hi & 0xff)));
    }
}

fn aMovReg(a: *ArmCtx, rd: u32, rn: u32) void {
    aw(a, 0xe1a00000 | (rd << 12) | rn, aThumbHw(0xea4f, (rd << 8) | rn));
}

fn aAddReg(a: *ArmCtx, rd: u32, rn: u32, rm: u32, shift3: bool) void {
    const sh: u32 = if (shift3) 3 else 0;
    aw(a, 0xe0800000 | (rn << 16) | (rd << 12) | (sh << 7) | rm, aThumbHw(0xeb00 | rn, (rd << 8) | (sh << 6) | rm));
}

fn aAddImm(a: *ArmCtx, rd: u32, rn: u32, imm: u32) void {
    if (!a.thumb) {
        if (aImmRot(imm)) |enc| {
            e32(a.e, 0xe2800000 | (rn << 16) | (rd << 12) | enc);
            return;
        }
    } else if (imm <= 0xff) {
        e32(a.e, aThumbHw(0xf100 | rn, (rd << 8) | imm));
        return;
    }
    aLoadImm(a, 10, imm);
    aAddReg(a, rd, rn, 10, false);
}

fn aSubImm(a: *ArmCtx, rd: u32, rn: u32, imm: u32) void {
    if (!a.thumb) {
        if (aImmRot(imm)) |enc| {
            e32(a.e, 0xe2400000 | (rn << 16) | (rd << 12) | enc);
            return;
        }
    } else if (imm <= 0xff) {
        e32(a.e, aThumbHw(0xf1a0 | rn, (rd << 8) | imm));
        return;
    }
    aLoadImm(a, 10, imm);
    aw(a, 0xe0400000 | (rn << 16) | (rd << 12) | 10, aThumbHw(0xeba0 | rn, (rd << 8) | 10));
}

fn aCmpImm(a: *ArmCtx, rn: u32, imm: u32) void {
    if (!a.thumb) {
        if (aImmRot(imm)) |enc| {
            e32(a.e, 0xe3500000 | (rn << 16) | enc);
            return;
        }
    } else if (imm <= 0xff) {
        e32(a.e, aThumbHw(0xf1b0 | rn, 0x0f00 | imm));
        return;
    }
    aLoadImm(a, 10, imm);
    aw(a, 0xe1500000 | (rn << 16) | 10, aThumbHw(0xebb0 | rn, 0x0f00 | 10));
}

fn aBranch(a: *ArmCtx, cond: u32, target: c_int, link: bool) void {
    if (!a.thumb) {
        efix(a.e, target, 1, 0);
        e32(a.e, (cond << 28) | (if (link) @as(u32, 0x0b000000) else 0x0a000000));
    } else if (cond == 14) {
        efix(a.e, target, 2, if (link) 0xd000 else 0x9000);
        e32(a.e, aThumbHw(0xf000, if (link) 0xd000 else 0x9000));
    } else {
        efix(a.e, target, 3, 0);
        e32(a.e, aThumbHw(0xf000 | (cond << 6), 0x8000));
    }
}

fn av32(a: *ArmCtx, word: u32) void {
    if (a.thumb) {
        e32(a.e, (word << 16) | (word >> 16));
    } else {
        e32(a.e, word);
    }
}

fn aVldr(a: *ArmCtx, d: u32, rn: u32, off: i32) void {
    if (off > 1020 or off < -1020) {
        if (off >= 0) {
            aAddImm(a, 10, rn, @intCast(off));
        } else {
            aSubImm(a, 10, rn, @intCast(-off));
        }
        av32(a, 0xed900b00 | (10 << 16) | (d << 12));
        return;
    }
    const mag: u32 = @intCast(if (off < 0) -off else off);
    const base: u32 = if (off < 0) 0xed100b00 else 0xed900b00;
    av32(a, base | (rn << 16) | (d << 12) | (mag / 4));
}

fn aVstr(a: *ArmCtx, d: u32, rn: u32, off: i32) void {
    if (off > 1020 or off < -1020) {
        if (off >= 0) {
            aAddImm(a, 10, rn, @intCast(off));
        } else {
            aSubImm(a, 10, rn, @intCast(-off));
        }
        av32(a, 0xed800b00 | (10 << 16) | (d << 12));
        return;
    }
    const mag: u32 = @intCast(if (off < 0) -off else off);
    const base: u32 = if (off < 0) 0xed000b00 else 0xed800b00;
    av32(a, base | (rn << 16) | (d << 12) | (mag / 4));
}

fn aStrImm(a: *ArmCtx, rd: u32, rn: u32, off: u32, scratch: u32) void {
    if (off <= 4095) {
        aw(a, 0xe5800000 | (rn << 16) | (rd << 12) | off, aThumbHw(0xf8c0 | rn, (rd << 12) | off));
        return;
    }
    aAddImm(a, scratch, rn, off);
    aw(a, 0xe5800000 | (scratch << 16) | (rd << 12), aThumbHw(0xf8c0 | scratch, rd << 12));
}

fn aThumbBranchRel(a: *ArmCtx, cond: u32, rel: i32) void {
    const u: u32 = @bitCast(rel);
    const s: u32 = (u >> 20) & 1;
    e32(a.e, aThumbHw(0xf000 | (s << 10) | (cond << 6) | ((u >> 12) & 0x3f), 0x8000 | (((u >> 18) & 1) << 13) | (((u >> 19) & 1) << 11) | ((u >> 1) & 0x7ff)));
}

fn aThumbBRel(a: *ArmCtx, rel: i32) void {
    const u: u32 = @bitCast(rel);
    const s: u32 = (u >> 24) & 1;
    const j1: u32 = 1 ^ ((u >> 23) & 1) ^ s;
    const j2: u32 = 1 ^ ((u >> 22) & 1) ^ s;
    e32(a.e, aThumbHw(0xf000 | (s << 10) | ((u >> 12) & 0x3ff), 0x9000 | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff)));
}

fn aCheck(a: *ArmCtx) void {
    aCmpImm(a, 5, @intCast(a.layout.stackcap));
    aBranch(a, 2, @intCast(a.prog.len + 1), false);
}

fn aPushD0(a: *ArmCtx) void {
    aAddReg(a, 9, 7, 5, true);
    aVstr(a, 0, 9, 0);
    aAddImm(a, 5, 5, 1);
}

fn aLoadTop(a: *ArmCtx, d: u32, from_top: u32) void {
    aAddReg(a, 9, 7, 5, true);
    aVldr(a, d, 9, -@as(i32, @intCast(8 * from_top)));
}

fn aStoreTop(a: *ArmCtx, d: u32) void {
    aVstr(a, d, 9, -16);
}

fn aDepthAtomic(a: *ArmCtx, addr: usize, delta: i32) void {
    aLoadImm(a, 0, @truncate(addr));
    const retry = epos(a.e);
    aw(a, 0xe1901f9f, aThumbHw(0xe850, 0x1f00));
    aw(a, if (delta >= 0) 0xe2811001 else 0xe2411001, if (delta >= 0) aThumbHw(0xf101, 0x0101) else aThumbHw(0xf1a1, 0x0101));
    aw(a, 0xe1802f91, aThumbHw(0xe840, 0x1200));
    aw(a, 0xe3520000, aThumbHw(0x2a00, 0xbf00));
    const patch = epos(a.e);
    aw(a, 0x1a000000, aThumbHw(0xf040, 0x8000));
    aPatchBranch(a, patch, retry, true);
}
fn aPatchBranch(a: *ArmCtx, pos: usize, target: usize, cond_branch: bool) void {
    if (a.e.err != abi.OK) return;
    const data = a.e.out.data orelse {
        a.e.err = abi.ERR_OOM;
        return;
    };
    if (a.e.out.len < a.e.base or pos > a.e.out.len - a.e.base or a.e.out.len - a.e.base - pos < 4) {
        a.e.err = abi.ERR_INVALID;
        return;
    }
    const dst: [*]u8 = data + a.e.base + pos;
    const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(pos));
    const in_range = if (!a.thumb) (rel - 8) & 3 == 0 and @divTrunc(rel - 8, 4) >= -8388608 and @divTrunc(rel - 8, 4) <= 8388607 else if (cond_branch) rel - 4 >= -1048576 and rel - 4 <= 1048574 and (rel - 4) & 1 == 0 else rel - 4 >= -16777216 and rel - 4 <= 16777214 and (rel - 4) & 1 == 0;
    if (!in_range) {
        a.e.err = abi.ERR_INVALID;
        return;
    }
    var v: u32 = 0;
    if (!a.thumb) {
        const old = get32(dst);
        v = (old & 0xff000000) | (@as(u32, @bitCast(@as(i32, @intCast(@divTrunc(rel - 8, 4))))) & 0x00ffffff);
    } else {
        const off: i64 = rel - 4;
        const u: u32 = @bitCast(@as(i32, @intCast(off)));
        if (cond_branch) {
            const hw1_old: u32 = @as(u32, dst[0]) | (@as(u32, dst[1]) << 8);
            const hw1: u32 = (hw1_old & 0xfbc0) | (((u >> 20) & 1) << 10) | ((u >> 12) & 0x3f);
            const hw2: u32 = 0x8000 | (((u >> 18) & 1) << 13) | (((u >> 19) & 1) << 11) | ((u >> 1) & 0x7ff);
            v = (hw2 << 16) | hw1;
        } else {
            const sbit: u32 = (u >> 24) & 1;
            const j1: u32 = 1 ^ ((u >> 23) & 1) ^ sbit;
            const j2: u32 = 1 ^ ((u >> 22) & 1) ^ sbit;
            const hw1: u32 = 0xf000 | (sbit << 10) | ((u >> 12) & 0x3ff);
            const hw2: u32 = 0x9000 | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff);
            v = (hw2 << 16) | hw1;
        }
    }
    put32(dst, v);
}
fn aDepthEnter(a: *ArmCtx, helpers: *const JitArchHelpers) usize {
    aDepthAtomic(a, helpers.depth_addr, 1);
    if (helpers.depth_limit <= 0xff) {
        aw(a, 0xe3510000 | helpers.depth_limit, aThumbHw(0xf1b1, 0x0f00 | helpers.depth_limit));
    } else if (!a.thumb and aImmRot(helpers.depth_limit) != null) {
        e32(a.e, 0xe3510000 | aImmRot(helpers.depth_limit).?);
    } else {
        aLoadImm(a, 3, helpers.depth_limit);
        aw(a, 0xe1510003, aThumbHw(0x4299, 0xbf00));
    }
    const patch = epos(a.e);
    aw(a, 0x9a000000, aThumbHw(0xf240, 0x8000));
    aDepthAtomic(a, helpers.depth_addr, -1);
    aDepthAtomic(a, helpers.overflow_addr, 1);
    aLoadImm(a, 2, 1);
    aLoadImm(a, 3, 0x7ff80000);
    av32(a, 0xec430b10);
    const done = epos(a.e);
    aw(a, 0xea000000, aThumbHw(0xf000, 0x9000));
    aPatchBranch(a, patch, epos(a.e), true);
    return done;
}
fn aDepthLeave(a: *ArmCtx, helpers: *const JitArchHelpers, done: usize) void {
    aDepthAtomic(a, helpers.depth_addr, -1);
    aPatchBranch(a, done, epos(a.e), false);
}

fn emitArm(prog: ?*const abi.BcProgram, out: *abi.Buf, thumb: bool, helpers: *const JitArchHelpers) c_int {
    var layout: Layout = .{};
    const rc = validate(prog, &layout, if (thumb) ARCH_THUMB2 else ARCH_ARMV7, helpers);
    if (rc != abi.OK) return rc;
    const p = prog.?;
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    var a: ArmCtx = .{ .e = &e, .thumb = thumb, .layout = &layout, .prog = p };
    const framesize: u32 = @intCast((layout.slots * 8 + 7) & ~@as(c_int, 7));
    aw(&a, 0xe92d47f0, 0x47f0e92d);
    aMovReg(&a, 4, 0);
    aSubImm(&a, 13, 13, framesize);
    aMovReg(&a, 6, 13);
    aAddImm(&a, 7, 13, @intCast(8 * layout.nlocals));
    aAddImm(&a, 8, 13, @intCast(8 * (layout.nlocals + layout.stackcap)));
    aw(&a, 0xe3a05000, aThumbHw(0xf04f, 0x0500));
    var k: c_int = 0;
    while (k < layout.nlocals) : (k += 1) {
        aLoadImm(&a, 9, 0);
        aStrImm(&a, 9, 6, @intCast(8 * k), 10);
        aStrImm(&a, 9, 6, @intCast(8 * k + 4), 10);
    }
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len and e.err == abi.OK) : (i += 1) {
        const in = instrs[i];
        offsets[i] = epos(&e);
        switch (in.op) {
            OP_CONST => {
                aCheck(&a);
                const bits: u64 = @bitCast(in.imm);
                aAddReg(&a, 9, 7, 5, true);
                aLoadImm(&a, 10, @truncate(bits));
                aw(&a, 0xe589a000, aThumbHw(0xf8c9, 0xa000));
                aLoadImm(&a, 10, @truncate(bits >> 32));
                aw(&a, 0xe589a004, aThumbHw(0xf8c9, 0xa004));
                aAddImm(&a, 5, 5, 1);
            },
            OP_LOAD_ARG => {
                aCheck(&a);
                aVldr(&a, 0, 4, 8 * in.arg);
                aPushD0(&a);
            },
            OP_LOAD_LOCAL => {
                aCheck(&a);
                aVldr(&a, 0, 6, 8 * in.arg);
                aPushD0(&a);
            },
            OP_STORE_LOCAL => {
                aLoadTop(&a, 0, 1);
                aSubImm(&a, 5, 5, 1);
                aVstr(&a, 0, 6, 8 * in.arg);
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                aLoadTop(&a, 1, 1);
                aVldr(&a, 0, 9, -16);
                const base: u32 = if (in.op == OP_ADD) 0xee300b00 else if (in.op == OP_SUB) 0xee300b40 else if (in.op == OP_MUL) 0xee200b00 else 0xee800b00;
                av32(&a, base | 1);
                aStoreTop(&a, 0);
                aSubImm(&a, 5, 5, 1);
            },
            OP_MOD => {
                aLoadTop(&a, 1, 1);
                aVldr(&a, 0, 9, -16);
                aLoadImm(&a, 12, @truncate(helpers.fmod));
                if (!thumb) e32(&e, 0xe12fff3c) else e32(&e, aThumbHw(0x47e0, 0xbf00));
                aAddReg(&a, 9, 7, 5, true);
                aVstr(&a, 0, 9, -16);
                aSubImm(&a, 5, 5, 1);
            },
            OP_NEG => {
                aLoadTop(&a, 0, 1);
                av32(&a, 0xeeb10b40);
                aVstr(&a, 0, 9, -8);
            },
            OP_SQRT => {
                aLoadTop(&a, 0, 1);
                av32(&a, 0xeeb10bc0);
                aVstr(&a, 0, 9, -8);
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                aLoadTop(&a, 1, 1);
                aVldr(&a, 0, 9, -16);
                av32(&a, 0xeeb40b41);
                av32(&a, 0xeef1fa10);
                const cond: u32 = if (in.op == OP_LT) 4 else if (in.op == OP_LE) 9 else if (in.op == OP_GT) 8 else if (in.op == OP_GE) 2 else if (in.op == OP_EQ) 0 else 1;
                if (!thumb) {
                    e32(&e, 0xe3a0a000);
                    e32(&e, (cond << 28) | 0x03a0a001);
                    if (in.op == OP_GT or in.op == OP_GE) e32(&e, 0x63a0a000);
                } else if (in.op == OP_GT or in.op == OP_GE) {
                    e32(&e, aThumbHw(0xf04f, 0x0a00));
                    aThumbBranchRel(&a, cond, 4);
                    aThumbBRel(&a, 16);
                    e32(&e, aThumbHw(0xf04f, 0x0a01));
                    aThumbBranchRel(&a, 6, 4);
                    aThumbBRel(&a, 4);
                    e32(&e, aThumbHw(0xf04f, 0x0a00));
                } else {
                    e32(&e, aThumbHw(0xf04f, 0x0a00));
                    aThumbBranchRel(&a, cond, 4);
                    aThumbBRel(&a, 4);
                    e32(&e, aThumbHw(0xf04f, 0x0a01));
                }
                av32(&a, 0xee00aa10);
                av32(&a, 0xeeb80bc0);
                aStoreTop(&a, 0);
                aSubImm(&a, 5, 5, 1);
            },
            OP_JMP => aBranch(&a, 14, in.arg, false),
            OP_JZ => {
                aLoadTop(&a, 0, 1);
                aSubImm(&a, 5, 5, 1);
                aLoadImm(&a, 10, 0);
                av32(&a, 0xee00aa10);
                av32(&a, 0xeeb81bc0);
                av32(&a, 0xeeb40b41);
                av32(&a, 0xeef1fa10);
                aBranch(&a, 0, in.arg, false);
            },
            OP_MATH1 => {
                aLoadTop(&a, 0, 1);
                aLoadImm(&a, 12, @truncate(helpers.math1[@intCast(in.arg)]));
                if (!thumb) e32(&e, 0xe12fff3c) else e32(&e, aThumbHw(0x47e0, 0xbf00));
                aAddReg(&a, 9, 7, 5, true);
                aVstr(&a, 0, 9, -8);
            },
            OP_MATH2 => {
                aLoadTop(&a, 1, 1);
                aVldr(&a, 0, 9, -16);
                aLoadImm(&a, 12, @truncate(helpers.math2[@intCast(in.arg)]));
                if (!thumb) e32(&e, 0xe12fff3c) else e32(&e, aThumbHw(0x47e0, 0xbf00));
                aAddReg(&a, 9, 7, 5, true);
                aVstr(&a, 0, 9, -16);
                aSubImm(&a, 5, 5, 1);
            },
            OP_RANDOM => {
                aCheck(&a);
                aLoadImm(&a, 12, @truncate(helpers.random));
                if (!thumb) e32(&e, 0xe12fff3c) else e32(&e, aThumbHw(0x47e0, 0xbf00));
                aPushD0(&a);
            },
            OP_CALL_SELF => {
                if (in.arg == 0) aCheck(&a);
                k = 0;
                while (k < in.arg) : (k += 1) {
                    aLoadTop(&a, 0, @intCast(in.arg - k));
                    aVstr(&a, 0, 8, 8 * k);
                }
                k = in.arg;
                while (k < layout.nargs) : (k += 1) {
                    aLoadImm(&a, 10, 0);
                    aStrImm(&a, 10, 8, @intCast(8 * k), 9);
                    aStrImm(&a, 10, 8, @intCast(8 * k + 4), 9);
                }
                if (in.arg > 0) aSubImm(&a, 5, 5, @intCast(in.arg));
                const a_done = aDepthEnter(&a, helpers);
                aMovReg(&a, 0, 8);
                if (!thumb) {
                    if (@divTrunc(-@as(i64, @intCast(epos(&e) + 8)), 4) < -8388608) { out.len = e.base; return abi.ERR_INVALID; }
                    e32(&e, 0xeb000000 | (@as(u32, @bitCast(@as(i32, @intCast(@divTrunc(-@as(i64, @intCast(epos(&e) + 8)), 4))))) & 0x00ffffff));
                } else {
                    const off: i64 = -@as(i64, @intCast(epos(&e) + 4));
                    if (off < -16777216) { out.len = e.base; return abi.ERR_INVALID; }
                    const u: u32 = @bitCast(@as(i32, @intCast(off)));
                    const s: u32 = (u >> 24) & 1;
                    const j1: u32 = 1 ^ ((u >> 23) & 1) ^ s;
                    const j2: u32 = 1 ^ ((u >> 22) & 1) ^ s;
                    e32(&e, aThumbHw(0xf000 | (s << 10) | ((u >> 12) & 0x3ff), 0xd000 | (j1 << 13) | (j2 << 11) | ((u >> 1) & 0x7ff)));
                }
                aDepthLeave(&a, helpers, a_done);
                aPushD0(&a);
            },
            OP_RET => {
                aCmpImm(&a, 5, 0);
                if (!thumb) {
                    e32(&e, 0x1a000003);
                    e32(&e, 0xe3a0a000);
                    av32(&a, 0xee00aa10);
                    av32(&a, 0xeeb80bc0);
                    aBranch(&a, 14, @intCast(p.len), false);
                    aLoadTop(&a, 0, 1);
                    aBranch(&a, 14, @intCast(p.len), false);
                } else {
                    aThumbBranchRel(&a, 1, 16);
                    e32(&e, aThumbHw(0xf04f, 0x0a00));
                    av32(&a, 0xee00aa10);
                    av32(&a, 0xeeb80bc0);
                    aBranch(&a, 14, @intCast(p.len), false);
                    aLoadTop(&a, 0, 1);
                    aBranch(&a, 14, @intCast(p.len), false);
                }
            },
            OP_POP => aSubImm(&a, 5, 5, 1),
            OP_DUP => {
                aCheck(&a);
                aLoadTop(&a, 0, 1);
                aPushD0(&a);
            },
            else => e.err = abi.ERR_INVALID,
        }
    }
    const epi = epos(&e);
    aAddImm(&a, 13, 13, framesize);
    aw(&a, 0xe8bd87f0, 0x87f0e8bd);
    const ovf = epos(&e);
    aLoadImm(&a, 10, 0);
    av32(&a, 0xee00aa10);
    av32(&a, 0xeeb80bc0);
    aBranch(&a, 14, @intCast(p.len), false);
    return efinish(&e, p, offsets, epi, ovf);
}

fn rI(e: *Emit, op: u32, rd: u32, f3: u32, rs1: u32, imm: i32) void {
    e32(e, ((@as(u32, @bitCast(imm)) & 0xfff) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op);
}

fn rS(e: *Emit, op: u32, f3: u32, rs1: u32, rs2: u32, imm: i32) void {
    const u: u32 = @bitCast(imm);
    e32(e, ((u >> 5) & 0x7f) << 25 | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (u & 0x1f) << 7 | op);
}

fn rB(e: *Emit, f3: u32, rs1: u32, rs2: u32, imm: i32) void {
    const u: u32 = @bitCast(imm);
    e32(e, ((u >> 12) & 1) << 31 | ((u >> 5) & 0x3f) << 25 | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((u >> 1) & 0xf) << 8 | ((u >> 11) & 1) << 7 | 0x63);
}

fn rR(e: *Emit, op: u32, rd: u32, f3: u32, rs1: u32, rs2: u32, f7: u32) void {
    e32(e, (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op);
}

fn rLi32(e: *Emit, rd: u32, v: i32) void {
    if (v >= -2048 and v <= 2047) {
        rI(e, 0x13, rd, 0, 0, v);
        return;
    }
    const hi: i32 = @intCast(@divFloor(@as(i64, v) + 0x800, 4096));
    const lo: i32 = @intCast(@as(i64, v) - @as(i64, hi) * 4096);
    e32(e, (@as(u32, @bitCast(hi)) & 0xfffff) << 12 | (rd << 7) | 0x37);
    if (lo != 0) rI(e, 0x1b, rd, 0, rd, lo);
}

fn rLi64(e: *Emit, rd: u32, v: u64) void {
    const sv: i64 = @bitCast(v);
    if (sv >= -2147483648 and sv <= 2147483647) {
        rLi32(e, rd, @intCast(sv));
        return;
    }
    const hi: i64 = sv >> 32;
    const lo: u32 = @truncate(v);
    rLi32(e, rd, @intCast(hi));
    rI(e, 0x13, rd, 1, rd, 32);
    if (lo != 0) {
        rLi32(e, 6, @bitCast(lo));
        rI(e, 0x13, 6, 1, 6, 32);
        rI(e, 0x13, 6, 5, 6, 32);
        rR(e, 0x33, rd, 6, rd, 6, 0);
    }
}

fn rAddImm(e: *Emit, rd: u32, rn: u32, imm: i32) void {
    if (imm >= -2048 and imm <= 2047) {
        rI(e, 0x13, rd, 0, rn, imm);
        return;
    }
    rLi32(e, 7, imm);
    rR(e, 0x33, rd, 0, rn, 7, 0);
}

fn rFldOff(e: *Emit, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        rI(e, 0x07, fd, 3, base, off);
        return;
    }
    rAddImm(e, 7, base, off);
    rI(e, 0x07, fd, 3, 7, 0);
}

fn rFsdOff(e: *Emit, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        rS(e, 0x27, 3, base, fd, off);
        return;
    }
    rAddImm(e, 7, base, off);
    rS(e, 0x27, 3, 7, fd, 0);
}

fn rSdOff(e: *Emit, rs: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        rS(e, 0x23, 3, base, rs, off);
        return;
    }
    rAddImm(e, 7, base, off);
    rS(e, 0x23, 3, 7, rs, 0);
}

const RiscCtx = struct { e: *Emit, layout: *const Layout, prog: *const abi.BcProgram };

fn rCheck(r: *RiscCtx) void {
    rLi32(r.e, 5, r.layout.stackcap);
    rB(r.e, 4, 9, 5, 8);
    efix(r.e, @intCast(r.prog.len + 1), 4, 0);
    e32(r.e, 0x6f);
}

fn rTopAddr(r: *RiscCtx) void {
    rI(r.e, 0x13, 7, 1, 9, 3);
    rR(r.e, 0x33, 7, 0, 19, 7, 0);
}

fn rPushFa0(r: *RiscCtx) void {
    rTopAddr(r);
    rS(r.e, 0x27, 3, 7, 10, 0);
    rI(r.e, 0x13, 9, 0, 9, 1);
}

fn rLoadTop(r: *RiscCtx, fd: u32, from_top: u32) void {
    rTopAddr(r);
    rI(r.e, 0x07, fd, 3, 7, -@as(i32, @intCast(8 * from_top)));
}

fn rDepthAtomic(e: *Emit, addr: usize, delta: i32) void {
    rLi64(e, 5, addr);
    rI(e, 0x13, 6, 0, 0, delta);
    e32(e, 0x0662a3af);
    rI(e, 0x13, 7, 0, 7, delta);
}
fn rPatchBranch(e: *Emit, pos: usize, target: usize, cond_branch: bool) void {
    if (e.err != abi.OK) return;
    const data = e.out.data orelse {
        e.err = abi.ERR_OOM;
        return;
    };
    if (e.out.len < e.base or pos > e.out.len - e.base or e.out.len - e.base - pos < 4) {
        e.err = abi.ERR_INVALID;
        return;
    }
    const dst: [*]u8 = data + e.base + pos;
    const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(pos));
    const in_range = rel & 1 == 0 and (if (cond_branch) rel >= -4096 and rel <= 4094 else rel >= -1048576 and rel <= 1048574);
    if (!in_range) {
        e.err = abi.ERR_INVALID;
        return;
    }
    const u: u32 = @bitCast(@as(i32, @intCast(rel)));
    var v: u32 = 0;
    if (cond_branch) {
        v = (get32(dst) & 0x01fff07f) | (((u >> 12) & 1) << 31) | (((u >> 5) & 0x3f) << 25) | (((u >> 1) & 0xf) << 8) | (((u >> 11) & 1) << 7);
    } else {
        v = ((u >> 20) & 1) << 31 | ((u >> 1) & 0x3ff) << 21 | ((u >> 11) & 1) << 20 | ((u >> 12) & 0xff) << 12 | 0x6f;
    }
    put32(dst, v);
}
fn rDepthEnter(e: *Emit, helpers: *const JitArchHelpers) usize {
    rDepthAtomic(e, helpers.depth_addr, 1);
    rLi64(e, 28, helpers.depth_limit);
    const patch = epos(e);
    rB(e, 7, 28, 7, 0);
    rDepthAtomic(e, helpers.depth_addr, -1);
    rDepthAtomic(e, helpers.overflow_addr, 1);
    rLi64(e, 5, 0x7ff8000000000001);
    rR(e, 0x53, 10, 0, 5, 0, 0x79);
    const done = epos(e);
    e32(e, 0x6f);
    rPatchBranch(e, patch, epos(e), true);
    return done;
}
fn rDepthLeave(e: *Emit, helpers: *const JitArchHelpers, done: usize) void {
    rDepthAtomic(e, helpers.depth_addr, -1);
    rPatchBranch(e, done, epos(e), false);
}

fn emitRiscv(prog: ?*const abi.BcProgram, out: *abi.Buf, helpers: *const JitArchHelpers) c_int {
    var layout: Layout = .{};
    const rc = validate(prog, &layout, ARCH_RISCV64, helpers);
    if (rc != abi.OK) return rc;
    const p = prog.?;
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    var r: RiscCtx = .{ .e = &e, .layout = &layout, .prog = p };
    const framesize: i32 = @intCast((48 + layout.slots * 8 + 15) & ~@as(c_int, 15));
    rAddImm(&e, 2, 2, -framesize);
    rAddImm(&e, 7, 2, framesize);
    const save_regs = [6]u32{ 1, 8, 9, 18, 19, 20 };
    var si: usize = 0;
    while (si < 6) : (si += 1) rS(&e, 0x23, 3, 7, save_regs[si], -@as(i32, @intCast(8 * (si + 1))));
    rI(&e, 0x13, 8, 0, 10, 0);
    rI(&e, 0x13, 9, 0, 0, 0);
    rI(&e, 0x13, 18, 0, 2, 0);
    rAddImm(&e, 19, 2, 8 * layout.nlocals);
    rAddImm(&e, 20, 2, 8 * (layout.nlocals + layout.stackcap));
    var k: c_int = 0;
    while (k < layout.nlocals) : (k += 1) rSdOff(&e, 0, 18, 8 * k);
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len and e.err == abi.OK) : (i += 1) {
        const in = instrs[i];
        offsets[i] = epos(&e);
        switch (in.op) {
            OP_CONST => {
                rCheck(&r);
                rLi64(&e, 5, @bitCast(in.imm));
                rTopAddr(&r);
                rS(&e, 0x23, 3, 7, 5, 0);
                rI(&e, 0x13, 9, 0, 9, 1);
            },
            OP_LOAD_ARG => {
                rCheck(&r);
                rFldOff(&e, 10, 8, 8 * in.arg);
                rPushFa0(&r);
            },
            OP_LOAD_LOCAL => {
                rCheck(&r);
                rFldOff(&e, 10, 18, 8 * in.arg);
                rPushFa0(&r);
            },
            OP_STORE_LOCAL => {
                rLoadTop(&r, 10, 1);
                rI(&e, 0x13, 9, 0, 9, -1);
                rFsdOff(&e, 10, 18, 8 * in.arg);
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                rLoadTop(&r, 11, 1);
                rI(&e, 0x07, 10, 3, 7, -16);
                const f7: u32 = if (in.op == OP_ADD) 0x01 else if (in.op == OP_SUB) 0x05 else if (in.op == OP_MUL) 0x09 else 0x0d;
                rR(&e, 0x53, 10, 7, 10, 11, f7);
                rS(&e, 0x27, 3, 7, 10, -16);
                rI(&e, 0x13, 9, 0, 9, -1);
            },
            OP_MOD => {
                rLoadTop(&r, 11, 1);
                rI(&e, 0x07, 10, 3, 7, -16);
                rLi64(&e, 5, helpers.fmod);
                e32(&e, 0x000280e7);
                rTopAddr(&r);
                rS(&e, 0x27, 3, 7, 10, -16);
                rI(&e, 0x13, 9, 0, 9, -1);
            },
            OP_NEG => {
                rLoadTop(&r, 10, 1);
                rR(&e, 0x53, 10, 1, 10, 10, 0x11);
                rS(&e, 0x27, 3, 7, 10, -8);
            },
            OP_SQRT => {
                rLoadTop(&r, 10, 1);
                rR(&e, 0x53, 10, 7, 10, 0, 0x2d);
                rS(&e, 0x27, 3, 7, 10, -8);
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                rLoadTop(&r, 11, 1);
                rI(&e, 0x07, 10, 3, 7, -16);
                const swap = in.op == OP_GT or in.op == OP_GE;
                const f3: u32 = if (in.op == OP_LT or in.op == OP_GT) 1 else if (in.op == OP_LE or in.op == OP_GE) 0 else 2;
                rR(&e, 0x53, 5, f3, if (swap) 11 else 10, if (swap) 10 else 11, 0x51);
                if (in.op == OP_NE) rI(&e, 0x13, 5, 4, 5, 1);
                rR(&e, 0x53, 10, 7, 5, 2, 0x69);
                rS(&e, 0x27, 3, 7, 10, -16);
                rI(&e, 0x13, 9, 0, 9, -1);
            },
            OP_JMP => {
                efix(&e, in.arg, 4, 0);
                e32(&e, 0x6f);
            },
            OP_JZ => {
                rLoadTop(&r, 10, 1);
                rI(&e, 0x13, 9, 0, 9, -1);
                rR(&e, 0x53, 0, 0, 0, 0, 0x79);
                rR(&e, 0x53, 5, 2, 10, 0, 0x51);
                rB(&e, 0, 5, 0, 8);
                efix(&e, in.arg, 4, 0);
                e32(&e, 0x6f);
            },
            OP_MATH1 => {
                rLoadTop(&r, 10, 1);
                rLi64(&e, 5, helpers.math1[@intCast(in.arg)]);
                e32(&e, 0x000280e7);
                rTopAddr(&r);
                rS(&e, 0x27, 3, 7, 10, -8);
            },
            OP_MATH2 => {
                rLoadTop(&r, 11, 1);
                rI(&e, 0x07, 10, 3, 7, -16);
                rLi64(&e, 5, helpers.math2[@intCast(in.arg)]);
                e32(&e, 0x000280e7);
                rTopAddr(&r);
                rS(&e, 0x27, 3, 7, 10, -16);
                rI(&e, 0x13, 9, 0, 9, -1);
            },
            OP_RANDOM => {
                rCheck(&r);
                rLi64(&e, 5, helpers.random);
                e32(&e, 0x000280e7);
                rPushFa0(&r);
            },
            OP_CALL_SELF => {
                if (in.arg == 0) rCheck(&r);
                k = 0;
                while (k < in.arg) : (k += 1) {
                    rLoadTop(&r, 10, @intCast(in.arg - k));
                    rFsdOff(&e, 10, 20, 8 * k);
                }
                k = in.arg;
                while (k < layout.nargs) : (k += 1) rSdOff(&e, 0, 20, 8 * k);
                if (in.arg > 0) rI(&e, 0x13, 9, 0, 9, -in.arg);
                const r_done = rDepthEnter(&e, helpers);
                rI(&e, 0x13, 10, 0, 20, 0);
                const rel: i64 = -@as(i64, @intCast(epos(&e)));
                if (rel < -1048576 or rel > 1048574) { out.len = e.base; return abi.ERR_INVALID; }
                const u: u32 = @bitCast(@as(i32, @intCast(rel)));
                e32(&e, ((u >> 20) & 1) << 31 | ((u >> 1) & 0x3ff) << 21 | ((u >> 11) & 1) << 20 | ((u >> 12) & 0xff) << 12 | (1 << 7) | 0x6f);
                rDepthLeave(&e, helpers, r_done);
                rPushFa0(&r);
            },
            OP_RET => {
                rB(&e, 1, 9, 0, 12);
                rR(&e, 0x53, 10, 0, 0, 0, 0x79);
                efix(&e, @intCast(p.len), 4, 0);
                e32(&e, 0x6f);
                rLoadTop(&r, 10, 1);
                efix(&e, @intCast(p.len), 4, 0);
                e32(&e, 0x6f);
            },
            OP_POP => rI(&e, 0x13, 9, 0, 9, -1),
            OP_DUP => {
                rCheck(&r);
                rLoadTop(&r, 10, 1);
                rPushFa0(&r);
            },
            else => e.err = abi.ERR_INVALID,
        }
    }
    const epi = epos(&e);
    rAddImm(&e, 7, 2, framesize);
    si = 0;
    while (si < 6) : (si += 1) rI(&e, 0x03, save_regs[si], 3, 7, -@as(i32, @intCast(8 * (si + 1))));
    rAddImm(&e, 2, 2, framesize);
    e32(&e, 0x00008067);
    const ovf = epos(&e);
    rR(&e, 0x53, 10, 0, 0, 0, 0x79);
    efix(&e, @intCast(p.len), 4, 0);
    e32(&e, 0x6f);
    return efinish(&e, p, offsets, epi, ovf);
}

fn lI(e: *Emit, base: u32, rd: u32, rj: u32, imm: i32) void {
    e32(e, base | ((@as(u32, @bitCast(imm)) & 0xfff) << 10) | (rj << 5) | rd);
}

fn lR(e: *Emit, base: u32, rd: u32, rj: u32, rk: u32) void {
    e32(e, base | (rk << 10) | (rj << 5) | rd);
}

fn lLi64(e: *Emit, rd: u32, v: u64) void {
    e32(e, 0x14000000 | (@as(u32, @truncate(v >> 12)) & 0xfffff) << 5 | rd);
    if ((v & 0xfff) != 0) lI(e, 0x03800000, rd, rd, @intCast(v & 0xfff));
    const hi: u64 = v >> 32;
    const sign_ext: u64 = if ((v >> 31) & 1 != 0) 0xffffffff else 0;
    if (hi != sign_ext) {
        e32(e, 0x16000000 | (@as(u32, @truncate(v >> 32)) & 0xfffff) << 5 | rd);
        lI(e, 0x03000000, rd, rd, @intCast((v >> 52) & 0xfff));
    }
}

fn lAddImm(e: *Emit, rd: u32, rn: u32, imm: i32) void {
    if (imm >= -2048 and imm <= 2047) {
        lI(e, 0x02c00000, rd, rn, imm);
        return;
    }
    lLi64(e, 14, @bitCast(@as(i64, imm)));
    lR(e, 0x00108000, rd, rn, 14);
}

fn lFldOff(e: *Emit, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        lI(e, 0x2b800000, fd, base, off);
        return;
    }
    lAddImm(e, 14, base, off);
    lI(e, 0x2b800000, fd, 14, 0);
}

fn lFstOff(e: *Emit, fd: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        lI(e, 0x2bc00000, fd, base, off);
        return;
    }
    lAddImm(e, 14, base, off);
    lI(e, 0x2bc00000, fd, 14, 0);
}

fn lStOff(e: *Emit, rs: u32, base: u32, off: i32) void {
    if (off >= -2048 and off <= 2047) {
        lI(e, 0x29c00000, rs, base, off);
        return;
    }
    lAddImm(e, 14, base, off);
    lI(e, 0x29c00000, rs, 14, 0);
}

const LoongCtx = struct { e: *Emit, layout: *const Layout, prog: *const abi.BcProgram };

fn lCheck(l: *LoongCtx) void {
    lAddImm(l.e, 12, 0, l.layout.stackcap);
    e32(l.e, 0x60000000 | (2 << 10) | (24 << 5) | 12);
    efix(l.e, @intCast(l.prog.len + 1), 5, 0);
    e32(l.e, 0x50000000);
}

fn lTopAddr(l: *LoongCtx) void {
    e32(l.e, 0x002c0000 | (2 << 15) | (26 << 10) | (24 << 5) | 13);
}

fn lPushFa0(l: *LoongCtx) void {
    lTopAddr(l);
    lI(l.e, 0x2bc00000, 0, 13, 0);
    lI(l.e, 0x02c00000, 24, 24, 1);
}

fn lLoadTop(l: *LoongCtx, fd: u32, from_top: u32) void {
    lTopAddr(l);
    lI(l.e, 0x2b800000, fd, 13, -@as(i32, @intCast(8 * from_top)));
}

fn lDepthAtomic(e: *Emit, addr: usize, delta: i32) void {
    lLi64(e, 12, addr);
    lLi64(e, 14, @bitCast(@as(i64, delta)));
    e32(e, 0x38610000 | (14 << 10) | (12 << 5) | 13);
    lI(e, 0x02800000, 13, 13, delta);
}
fn lPatchBranch(e: *Emit, pos: usize, target: usize, cond_branch: bool) void {
    if (e.err != abi.OK) return;
    const data = e.out.data orelse {
        e.err = abi.ERR_OOM;
        return;
    };
    if (e.out.len < e.base or pos > e.out.len - e.base or e.out.len - e.base - pos < 4) {
        e.err = abi.ERR_INVALID;
        return;
    }
    const dst: [*]u8 = data + e.base + pos;
    const rel: i64 = @as(i64, @intCast(target)) - @as(i64, @intCast(pos));
    const in_range = rel & 3 == 0 and (if (cond_branch) @divTrunc(rel, 4) >= -32768 and @divTrunc(rel, 4) <= 32767 else @divTrunc(rel, 4) >= -33554432 and @divTrunc(rel, 4) <= 33554431);
    if (!in_range) {
        e.err = abi.ERR_INVALID;
        return;
    }
    const words: i64 = @divTrunc(rel, 4);
    const u: u32 = @bitCast(@as(i32, @intCast(words)));
    var v: u32 = 0;
    if (cond_branch) {
        v = (get32(dst) & 0xfc0003ff) | ((u & 0xffff) << 10);
    } else {
        v = 0x50000000 | ((u & 0xffff) << 10) | ((u >> 16) & 0x3ff);
    }
    put32(dst, v);
}
fn lDepthEnter(e: *Emit, helpers: *const JitArchHelpers) usize {
    lDepthAtomic(e, helpers.depth_addr, 1);
    lLi64(e, 14, helpers.depth_limit);
    const patch = epos(e);
    e32(e, 0x6c000000 | (14 << 5) | 13);
    lDepthAtomic(e, helpers.depth_addr, -1);
    lDepthAtomic(e, helpers.overflow_addr, 1);
    lLi64(e, 12, 0x7ff8000000000001);
    e32(e, 0x0114a800 | (12 << 5) | 0);
    const done = epos(e);
    e32(e, 0x50000000);
    lPatchBranch(e, patch, epos(e), true);
    return done;
}
fn lDepthLeave(e: *Emit, helpers: *const JitArchHelpers, done: usize) void {
    lDepthAtomic(e, helpers.depth_addr, -1);
    lPatchBranch(e, done, epos(e), false);
}

fn emitLoong(prog: ?*const abi.BcProgram, out: *abi.Buf, helpers: *const JitArchHelpers) c_int {
    var layout: Layout = .{};
    const rc = validate(prog, &layout, ARCH_LOONGARCH64, helpers);
    if (rc != abi.OK) return rc;
    const p = prog.?;
    const offsets = allocOffsets(p.len) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    var e: Emit = .{ .out = out, .base = out.len };
    defer c.free(e.fix);
    var l: LoongCtx = .{ .e = &e, .layout = &layout, .prog = p };
    const framesize: i32 = @intCast((48 + layout.slots * 8 + 15) & ~@as(c_int, 15));
    lAddImm(&e, 3, 3, -framesize);
    lAddImm(&e, 14, 3, framesize);
    const save_regs = [6]u32{ 1, 23, 24, 25, 26, 27 };
    var si: usize = 0;
    while (si < 6) : (si += 1) lI(&e, 0x29c00000, save_regs[si], 14, -@as(i32, @intCast(8 * (si + 1))));
    lR(&e, 0x00150000, 23, 4, 0);
    lI(&e, 0x02c00000, 24, 0, 0);
    lR(&e, 0x00150000, 25, 3, 0);
    lAddImm(&e, 26, 3, 8 * layout.nlocals);
    lAddImm(&e, 27, 3, 8 * (layout.nlocals + layout.stackcap));
    var k: c_int = 0;
    while (k < layout.nlocals) : (k += 1) lStOff(&e, 0, 25, 8 * k);
    const instrs = p.instrs.?;
    var i: usize = 0;
    while (i < p.len and e.err == abi.OK) : (i += 1) {
        const in = instrs[i];
        offsets[i] = epos(&e);
        switch (in.op) {
            OP_CONST => {
                lCheck(&l);
                lLi64(&e, 12, @bitCast(in.imm));
                lTopAddr(&l);
                lI(&e, 0x29c00000, 12, 13, 0);
                lI(&e, 0x02c00000, 24, 24, 1);
            },
            OP_LOAD_ARG => {
                lCheck(&l);
                lFldOff(&e, 0, 23, 8 * in.arg);
                lPushFa0(&l);
            },
            OP_LOAD_LOCAL => {
                lCheck(&l);
                lFldOff(&e, 0, 25, 8 * in.arg);
                lPushFa0(&l);
            },
            OP_STORE_LOCAL => {
                lLoadTop(&l, 0, 1);
                lI(&e, 0x02c00000, 24, 24, -1);
                lFstOff(&e, 0, 25, 8 * in.arg);
            },
            OP_ADD, OP_SUB, OP_MUL, OP_DIV => {
                lLoadTop(&l, 1, 1);
                lI(&e, 0x2b800000, 0, 13, -16);
                const base: u32 = if (in.op == OP_ADD) 0x01010000 else if (in.op == OP_SUB) 0x01030000 else if (in.op == OP_MUL) 0x01050000 else 0x01070000;
                e32(&e, base | (1 << 10) | 0);
                lI(&e, 0x2bc00000, 0, 13, -16);
                lI(&e, 0x02c00000, 24, 24, -1);
            },
            OP_MOD => {
                lLoadTop(&l, 1, 1);
                lI(&e, 0x2b800000, 0, 13, -16);
                lLi64(&e, 12, helpers.fmod);
                e32(&e, 0x4c000181);
                lTopAddr(&l);
                lI(&e, 0x2bc00000, 0, 13, -16);
                lI(&e, 0x02c00000, 24, 24, -1);
            },
            OP_NEG => {
                lLoadTop(&l, 0, 1);
                e32(&e, 0x01141800);
                lI(&e, 0x2bc00000, 0, 13, -8);
            },
            OP_SQRT => {
                lLoadTop(&l, 0, 1);
                e32(&e, 0x01144800);
                lI(&e, 0x2bc00000, 0, 13, -8);
            },
            OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE => {
                lLoadTop(&l, 1, 1);
                lI(&e, 0x2b800000, 0, 13, -16);
                const swap = in.op == OP_GT or in.op == OP_GE;
                const cond: u32 = if (in.op == OP_LT or in.op == OP_GT) 1 else if (in.op == OP_LE or in.op == OP_GE) 3 else 2;
                const fj: u32 = if (swap) 1 else 0;
                const fk: u32 = if (swap) 0 else 1;
                e32(&e, 0x0c200000 | (cond << 16) | (fk << 10) | (fj << 5));
                e32(&e, 0x0114dc00 | 12);
                if (in.op == OP_NE) lI(&e, 0x03c00000, 12, 12, 1);
                e32(&e, 0x0114a800 | (12 << 5) | 8);
                e32(&e, 0x011d2800 | (8 << 5) | 0);
                lI(&e, 0x2bc00000, 0, 13, -16);
                lI(&e, 0x02c00000, 24, 24, -1);
            },
            OP_JMP => {
                efix(&e, in.arg, 5, 0);
                e32(&e, 0x50000000);
            },
            OP_JZ => {
                lLoadTop(&l, 0, 1);
                lI(&e, 0x02c00000, 24, 24, -1);
                e32(&e, 0x0114a800 | (0 << 5) | 1);
                e32(&e, 0x0c200000 | (2 << 16) | (1 << 10) | 0);
                e32(&e, 0x0114dc00 | 12);
                e32(&e, 0x58000000 | (2 << 10) | (12 << 5) | 0);
                efix(&e, in.arg, 5, 0);
                e32(&e, 0x50000000);
            },
            OP_MATH1 => {
                lLoadTop(&l, 0, 1);
                lLi64(&e, 12, helpers.math1[@intCast(in.arg)]);
                e32(&e, 0x4c000181);
                lTopAddr(&l);
                lI(&e, 0x2bc00000, 0, 13, -8);
            },
            OP_MATH2 => {
                lLoadTop(&l, 1, 1);
                lI(&e, 0x2b800000, 0, 13, -16);
                lLi64(&e, 12, helpers.math2[@intCast(in.arg)]);
                e32(&e, 0x4c000181);
                lTopAddr(&l);
                lI(&e, 0x2bc00000, 0, 13, -16);
                lI(&e, 0x02c00000, 24, 24, -1);
            },
            OP_RANDOM => {
                lCheck(&l);
                lLi64(&e, 12, helpers.random);
                e32(&e, 0x4c000181);
                lPushFa0(&l);
            },
            OP_CALL_SELF => {
                if (in.arg == 0) lCheck(&l);
                k = 0;
                while (k < in.arg) : (k += 1) {
                    lLoadTop(&l, 0, @intCast(in.arg - k));
                    lFstOff(&e, 0, 27, 8 * k);
                }
                k = in.arg;
                while (k < layout.nargs) : (k += 1) lStOff(&e, 0, 27, 8 * k);
                if (in.arg > 0) lI(&e, 0x02c00000, 24, 24, -in.arg);
                const l_done = lDepthEnter(&e, helpers);
                lR(&e, 0x00150000, 4, 27, 0);
                const rel: i64 = -@as(i64, @intCast(epos(&e)));
                const words: i64 = @divTrunc(rel, 4);
                if (words < -33554432 or words > 33554431) { out.len = e.base; return abi.ERR_INVALID; }
                const u: u32 = @bitCast(@as(i32, @intCast(words)));
                e32(&e, 0x54000000 | ((u & 0xffff) << 10) | ((u >> 16) & 0x3ff));
                lDepthLeave(&e, helpers, l_done);
                lPushFa0(&l);
            },
            OP_RET => {
                e32(&e, 0x5c000000 | (3 << 10) | (24 << 5) | 0);
                e32(&e, 0x0114a800 | (0 << 5) | 0);
                efix(&e, @intCast(p.len), 5, 0);
                e32(&e, 0x50000000);
                lLoadTop(&l, 0, 1);
                efix(&e, @intCast(p.len), 5, 0);
                e32(&e, 0x50000000);
            },
            OP_POP => lI(&e, 0x02c00000, 24, 24, -1),
            OP_DUP => {
                lCheck(&l);
                lLoadTop(&l, 0, 1);
                lPushFa0(&l);
            },
            else => e.err = abi.ERR_INVALID,
        }
    }
    const epi = epos(&e);
    lAddImm(&e, 14, 3, framesize);
    si = 0;
    while (si < 6) : (si += 1) lI(&e, 0x28c00000, save_regs[si], 14, -@as(i32, @intCast(8 * (si + 1))));
    lAddImm(&e, 3, 3, framesize);
    e32(&e, 0x4c000020);
    const ovf = epos(&e);
    e32(&e, 0x0114a800 | (0 << 5) | 0);
    efix(&e, @intCast(p.len), 5, 0);
    e32(&e, 0x50000000);
    return efinish(&e, p, offsets, epi, ovf);
}

export fn if_jit_emit_x86(prog: ?*const abi.BcProgram, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const h = defaultHelpers();
    return emitX86(prog, o, &h);
}

export fn if_jit_emit_armv7(prog: ?*const abi.BcProgram, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const h = defaultHelpers();
    return emitArm(prog, o, false, &h);
}

export fn if_jit_emit_thumb2(prog: ?*const abi.BcProgram, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const h = defaultHelpers();
    return emitArm(prog, o, true, &h);
}

pub fn if_jit_emit_riscv64(prog: ?*const abi.BcProgram, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const h = defaultHelpers();
    return emitRiscv(prog, o, &h);
}

pub fn if_jit_emit_loongarch64(prog: ?*const abi.BcProgram, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const h = defaultHelpers();
    return emitLoong(prog, o, &h);
}

export fn if_jit_emit_arch(arch: c_int, prog: ?*const abi.BcProgram, out: ?*abi.Buf) c_int {
    const h = defaultHelpers();
    return if_jit_emit_arch_ex(arch, prog, out, &h);
}

export fn if_jit_emit_arch_ex(arch: c_int, prog: ?*const abi.BcProgram, out: ?*abi.Buf, helpers: ?*const JitArchHelpers) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const h = helpers orelse return abi.ERR_INVALID;
    if (h.version != 1 and h.version != 2 and h.version != 3) return abi.ERR_UNSUPPORTED;
    if (h.reserved != 0) return abi.ERR_UNSUPPORTED;
    if (h.version >= 2 and h.depth_reserved != 0) return abi.ERR_UNSUPPORTED;
    var norm: JitArchHelpers = .{};
    norm.math1 = h.math1;
    norm.math2 = h.math2;
    norm.random = h.random;
    if (h.version >= 2) {
        norm.depth_addr = h.depth_addr;
        norm.overflow_addr = h.overflow_addr;
        norm.depth_limit = h.depth_limit;
    }
    if (h.version >= 3) {
        norm.fmod = h.fmod;
    }
    return switch (arch) {
        ARCH_X86 => emitX86(prog, o, &norm),
        ARCH_ARMV7 => emitArm(prog, o, false, &norm),
        ARCH_THUMB2 => emitArm(prog, o, true, &norm),
        ARCH_RISCV64 => emitRiscv(prog, o, &norm),
        ARCH_LOONGARCH64 => emitLoong(prog, o, &norm),
        else => abi.ERR_INVALID,
    };
}

// Bitmask of IR extensions this emitter actually implements. Shape
// speculation, general inline and escape analysis need runtime helpers
// and frame reconstruction from the producer side; they are not claimed.

export fn if_jit_arch_name(arch: c_int) [*:0]const u8 {
    return switch (arch) {
        ARCH_X86 => "x86",
        ARCH_ARMV7 => "armv7",
        ARCH_THUMB2 => "thumb2",
        ARCH_RISCV64 => "riscv64",
        ARCH_LOONGARCH64 => "loongarch64",
        else => "unknown",
    };
}
