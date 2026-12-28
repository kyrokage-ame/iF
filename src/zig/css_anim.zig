const std = @import("std");
const abi = @import("abi.zig");
const c = abi.c;
extern fn if_css_parse_color(s: ?[*:0]const u8, out_rgba: ?*u32) bool;
extern "c" fn floor(x: f64) f64;
extern "c" fn fabs(x: f64) f64;

const Timing = extern struct { kind: c_int, x1: f32, y1: f32, x2: f32, y2: f32, steps: c_int, step_pos: c_int };
const TransformFn = extern struct { kind: c_int, v: [6]f32 };
const Value = extern struct { type: c_int, number: f32, color: u32, transform_len: c_int, transform: [8]TransformFn, keyword: [32]u8 };
const KfProp = extern struct { name: [32]u8, value: Value };
const Keyframe = extern struct { offset: f32, prop_count: c_int, timing: Timing, has_timing: bool, props: [6]KfProp };
const Keyframes = extern struct { name: [64]u8, frame_count: c_int, frames: [16]Keyframe };
const Animation = extern struct { name: [64]u8, duration_s: f32, delay_s: f32, timing: Timing, iteration_count: f32, direction: c_int, fill_mode: c_int, play_state: c_int };
const Transition = extern struct { property: [64]u8, duration_s: f32, delay_s: f32, timing: Timing };
const LinearStop = extern struct { pos: f32, value: f32 };
const LinearEntry = struct { count: usize = 0, stops: ?[*]LinearStop = null };
var linear_registry: ?[*]LinearEntry = null;
var linear_registry_len: usize = 0;
var linear_registry_cap: usize = 0;
var linear_index: ?[*]i32 = null;
var linear_index_cap: usize = 0;
fn linearHash(stops: []const LinearStop) usize {
    var h: u64 = 1469598103934665603 ^ stops.len;
    for (stops) |st| {
        h ^= @as(u64, @bitCast(@as(f64, st.pos)));
        h *%= 1099511628211;
        h ^= @as(u64, @bitCast(@as(f64, st.value)));
        h *%= 1099511628211;
    }
    return @intCast(h & 0x3fffffff);
}
fn linearSame(entry: *const LinearEntry, stops: []const LinearStop) bool {
    if (entry.count != stops.len) return false;
    const es = entry.stops orelse return stops.len == 0;
    for (stops, 0..) |st, k| {
        if (es[k].pos != st.pos or es[k].value != st.value) return false;
    }
    return true;
}
fn linearEnsureIndex() bool {
    if (linear_index != null and linear_registry_len * 2 < linear_index_cap) return true;
    if (linear_index != null and linear_index_cap >= 16384) return true;
    const ncap = if (linear_index_cap != 0) linear_index_cap * 2 else 1024;
    const raw = c.malloc(ncap * @sizeOf(i32)) orelse return linear_index != null;
    const nindex: [*]i32 = @ptrCast(@alignCast(raw));
    for (0..ncap) |i| nindex[i] = -1;
    if (linear_registry) |reg| {
        for (0..linear_registry_len) |i| {
            if (reg[i].stops) |stops| {
                var slot = linearHash(stops[0..reg[i].count]) & (ncap - 1);
                while (nindex[slot] >= 0) slot = (slot + 1) & (ncap - 1);
                nindex[slot] = @intCast(i);
            }
        }
    }
    c.free(@ptrCast(linear_index));
    linear_index = nindex;
    linear_index_cap = ncap;
    return true;
}
fn registerLinear(stops: []const LinearStop) c_int {
    if (stops.len == 0 or stops.len > 64) return 0;
    for (stops) |st| {
        if (st.pos != st.pos or st.value != st.value) return 0;
        if (st.pos < -1.0e6 or st.pos > 1.0e6 or st.value < -1.0e6 or st.value > 1.0e6) return 0;
    }
    if (!linearEnsureIndex()) return 0;
    const index = linear_index orelse return 0;
    var slot = linearHash(stops) & (linear_index_cap - 1);
    var probes: usize = 0;
    var insert_slot: ?usize = null;
    while (probes < linear_index_cap) : (probes += 1) {
        const idx = index[slot];
        if (idx == -1) {
            if (insert_slot == null) insert_slot = slot;
            break;
        }
        if (idx >= 0 and @as(usize, @intCast(idx)) < linear_registry_len) {
            if (linear_registry) |reg| {
                if (linearSame(&reg[@intCast(idx)], stops)) return idx + 1;
            }
        }
        slot = (slot + 1) & (linear_index_cap - 1);
    }
    if (linear_registry_len >= 8192) return 0;
    const islot = insert_slot orelse return 0;
    if (linear_registry_len == linear_registry_cap) {
        const ncap = if (linear_registry_cap != 0) linear_registry_cap * 2 else 128;
        const raw = c.realloc(@ptrCast(linear_registry), ncap * @sizeOf(LinearEntry)) orelse return 0;
        linear_registry = @ptrCast(@alignCast(raw));
        linear_registry_cap = ncap;
    }
    const stops_raw = c.malloc(stops.len * @sizeOf(LinearStop)) orelse return 0;
    const stops_dup: [*]LinearStop = @ptrCast(@alignCast(stops_raw));
    for (stops, 0..) |st, k| stops_dup[k] = st;
    const reg = linear_registry orelse {
        c.free(stops_raw);
        return 0;
    };
    const idx = linear_registry_len;
    reg[idx] = .{ .count = stops.len, .stops = stops_dup };
    linear_registry_len += 1;
    index[islot] = @intCast(idx);
    return @intCast(idx + 1);
}
fn evalLinearStops(list: []const LinearStop, progress: f64) f64 {
    if (progress != progress) return 0;
    if (list.len == 0) return progress;
    const p = clamp01(progress);
    if (p <= list[0].pos) return list[0].value;
    if (p >= list[list.len - 1].pos) return list[list.len - 1].value;
    var lo: usize = 0;
    var hi: usize = list.len - 1;
    while (hi - lo > 1) {
        const mid = lo + (hi - lo) / 2;
        if (list[mid].pos <= p) lo = mid else hi = mid;
    }
    const span: f64 = list[hi].pos - list[lo].pos;
    if (span <= 0) return list[hi].value;
    const local = (p - list[lo].pos) / span;
    return list[lo].value + (list[hi].value - list[lo].value) * local;
}
fn startsLinearFn(p: [*]const u8) bool {
    const word = "linear";
    for (word, 0..) |w, i| if (lowerCh(p[i]) != w) return false;
    return p[word.len] == '(';
}
fn parseLinearSlice(s_in: []const u8, out: *[64]LinearStop, out_len: *usize) bool {
    const whole = trimSlice(s_in);
    var buf: [1024]u8 = undefined;
    if (whole.len >= buf.len) return false;
    @memcpy(buf[0..whole.len], whole);
    buf[whole.len] = 0;
    var p: [*]const u8 = &buf;
    skipWs(&p);
    if (!startsLinearFn(p)) return false;
    p += 7;
    var n: usize = 0;
    var has_pos: [64]bool = @splat(false);
    while (true) {
        skipWs(&p);
        if (p[0] == ')') {
            p += 1;
            break;
        }
        if (n >= 64) return false;
        var value: f64 = 0;
        if (!parseNumber(&p, &value)) return false;
        var positions: [2]f64 = .{ 0, 0 };
        var npos: usize = 0;
        while (npos < 2) {
            skipWs(&p);
            const save = p;
            var pct: f64 = 0;
            if (!parseNumber(&p, &pct)) break;
            if (p[0] != '%') {
                p = save;
                break;
            }
            p += 1;
            positions[npos] = pct / 100.0;
            npos += 1;
        }
        out[n] = .{ .pos = @floatCast(if (npos > 0) positions[0] else 0), .value = @floatCast(value) };
        has_pos[n] = npos > 0;
        n += 1;
        if (npos > 1) {
            if (n >= 64) return false;
            out[n] = .{ .pos = @floatCast(positions[1]), .value = @floatCast(value) };
            has_pos[n] = true;
            n += 1;
        }
        skipWs(&p);
        if (p[0] == ',') {
            p += 1;
            continue;
        }
        if (p[0] == ')') {
            p += 1;
            break;
        }
        return false;
    }
    skipWs(&p);
    if (p[0] != 0 or n == 0) return false;
    if (!has_pos[0]) {
        out[0].pos = 0;
        has_pos[0] = true;
    }
    if (n > 1 and !has_pos[n - 1]) {
        out[n - 1].pos = 1;
        has_pos[n - 1] = true;
    }
    var i: usize = 0;
    while (i < n) {
        if (has_pos[i]) {
            i += 1;
            continue;
        }
        var j = i;
        while (j < n and !has_pos[j]) j += 1;
        const from_pos: f64 = if (i == 0) 0 else out[i - 1].pos;
        const to_pos: f64 = if (j >= n) 1 else out[j].pos;
        const span_count: f64 = @floatFromInt(j - i + 1);
        var k = i;
        while (k < j) : (k += 1) {
            const frac = @as(f64, @floatFromInt(k - i + 1)) / span_count;
            out[k].pos = @floatCast(from_pos + (to_pos - from_pos) * frac);
            has_pos[k] = true;
        }
        i = j;
    }
    i = 1;
    while (i < n) : (i += 1) {
        if (out[i].pos < out[i - 1].pos) out[i].pos = out[i - 1].pos;
    }
    out_len.* = n;
    return true;
}

fn isSpace(ch: u8) bool { return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 11 or ch == 12; }
fn isAlpha(ch: u8) bool { return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z'); }
fn isDigit(ch: u8) bool { return ch >= '0' and ch <= '9'; }
fn isIdent(ch: u8) bool { return isAlpha(ch) or isDigit(ch) or ch == '-' or ch == '_' or ch >= 128; }
fn lowerCh(ch: u8) u8 { return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch; }
fn skipWs(p: *[*]const u8) void { while (isSpace(p.*[0])) p.* += 1; }
fn eqCiSlice(s: []const u8, word: []const u8) bool {
    if (s.len != word.len) return false;
    for (s, word) |a, b| if (lowerCh(a) != b) return false;
    return true;
}
fn trimSlice(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and isSpace(s[a])) a += 1;
    while (b > a and isSpace(s[b - 1])) b -= 1;
    return s[a..b];
}
fn copyTo(dst: [*]u8, cap: usize, s: []const u8) void {
    const n = @min(s.len, cap - 1);
    @memcpy(dst[0..n], s[0..n]);
    dst[n] = 0;
}
fn sliceZ(s: [*]const u8) []const u8 {
    var n: usize = 0;
    while (s[n] != 0) n += 1;
    return s[0..n];
}
fn parseNumber(p: *[*]const u8, out: *f64) bool {
    skipWs(p);
    const s = p.*;
    var i: usize = 0;
    if (s[i] == '+' or s[i] == '-') i += 1;
    var digits = false;
    while (isDigit(s[i])) { i += 1; digits = true; }
    if (s[i] == '.') { i += 1; while (isDigit(s[i])) { i += 1; digits = true; } }
    if (!digits) return false;
    if ((s[i] == 'e' or s[i] == 'E') and (isDigit(s[i + 1]) or ((s[i + 1] == '+' or s[i + 1] == '-') and isDigit(s[i + 2])))) {
        i += 1;
        if (s[i] == '+' or s[i] == '-') i += 1;
        while (isDigit(s[i])) i += 1;
    }
    var end: [*]u8 = @constCast(s);
    const v = c.strtod(@ptrCast(s), &end);
    if (v != v or v > 1e15 or v < -1e15) return false;
    p.* = s + i;
    out.* = v;
    return true;
}
fn clamp01(v: f64) f64 { return if (!(v > 0)) 0 else if (v > 1) 1 else v; }
fn defaultTiming() Timing { return .{ .kind = 1, .x1 = 0.25, .y1 = 0.1, .x2 = 0.25, .y2 = 1, .steps = 1, .step_pos = 0 }; }
fn bezierAt(x1_in: f64, y1_in: f64, x2_in: f64, y2_in: f64, x_in: f64) f64 {
    const x1 = clamp01(x1_in);
    const x2 = clamp01(x2_in);
    const y1: f64 = if (y1_in != y1_in) 0 else if (y1_in > 1e6) 1e6 else if (y1_in < -1e6) -1e6 else y1_in;
    const y2: f64 = if (y2_in != y2_in) 0 else if (y2_in > 1e6) 1e6 else if (y2_in < -1e6) -1e6 else y2_in;
    const x = clamp01(x_in);
    if (x == 0 or x == 1) return x;
    var lo: f64 = 0;
    var hi: f64 = 1;
    var t: f64 = x;
    var iter: usize = 0;
    while (iter < 64) : (iter += 1) {
        const mt = 1 - t;
        const bx = 3 * mt * mt * t * x1 + 3 * mt * t * t * x2 + t * t * t;
        const err = bx - x;
        if (fabs(err) < 0.0000001) break;
        if (err > 0) hi = t else lo = t;
        const dx = 3 * mt * mt * x1 + 6 * mt * t * (x2 - x1) + 3 * t * t * (1 - x2);
        var next: f64 = 0;
        if (fabs(dx) > 0.000001) {
            next = t - err / dx;
            if (next <= lo or next >= hi) next = (lo + hi) / 2;
        } else {
            next = (lo + hi) / 2;
        }
        t = next;
    }
    const mt = 1 - t;
    return 3 * mt * mt * t * y1 + 3 * mt * t * t * y2 + t * t * t;
}
export fn if_anim_cubic_bezier(x1: f32, y1: f32, x2: f32, y2: f32, x: f32) callconv(.c) f32 {
    return @floatCast(bezierAt(x1, y1, x2, y2, x));
}
fn evalTiming(t: *const Timing, progress: f64) f64 {
    const p = clamp01(progress);
    switch (t.kind) {
        0 => return p,
        1 => return bezierAt(0.25, 0.1, 0.25, 1, p),
        2 => return bezierAt(0.42, 0, 1, 1, p),
        3 => return bezierAt(0, 0, 0.58, 1, p),
        4 => return bezierAt(0.42, 0, 0.58, 1, p),
        5 => return 1,
        6 => return if (p >= 1) 1 else 0,
        7 => return bezierAt(t.x1, t.y1, t.x2, t.y2, p),
        8 => {
            const n: f64 = @floatFromInt(if (t.steps < 1) 1 else t.steps);
            if (p >= 1) return 1;
            const cur = floor(p * n);
            if (t.step_pos == 1) return clamp01((cur + 1) / n);
            if (t.step_pos == 2) {
                if (n <= 1) return if (p > 0) 1 else 0;
                return clamp01(cur / (n - 1));
            }
            if (t.step_pos == 3) return clamp01((cur + 1) / (n + 1));
            return cur / n;
        },
        9 => {
            if (t.steps >= 1 and t.steps <= @as(c_int, @intCast(linear_registry_len))) {
                if (linear_registry) |reg| {
                    const entry = &reg[@intCast(t.steps - 1)];
                    if (entry.count > 0) {
                        if (entry.stops) |stops| return evalLinearStops(stops[0..entry.count], p);
                    }
                }
            }
            return p;
        },
        else => return p,
    }
}
export fn if_anim_eval_timing(timing: ?*const Timing, progress: f32) callconv(.c) f32 {
    const t = timing orelse return progress;
    return @floatCast(evalTiming(t, progress));
}
fn parseTimingSlice(s_in: []const u8, out: *Timing) bool {
    const s = trimSlice(s_in);
    out.* = defaultTiming();
    const table = [_]struct { name: []const u8, kind: c_int }{
        .{ .name = "linear", .kind = 0 }, .{ .name = "ease", .kind = 1 }, .{ .name = "ease-in", .kind = 2 },
        .{ .name = "ease-out", .kind = 3 }, .{ .name = "ease-in-out", .kind = 4 },
        .{ .name = "step-start", .kind = 5 }, .{ .name = "step-end", .kind = 6 },
    };
    for (table) |e| if (eqCiSlice(s, e.name)) { out.kind = e.kind; return true; };
    var buf: [1024]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    skipWs(&p);
    if (startsLinearFn(p)) {
        var stops: [64]LinearStop = undefined;
        var nstops: usize = 0;
        if (!parseLinearSlice(s, &stops, &nstops)) return false;
        out.kind = 9;
        out.steps = registerLinear(stops[0..nstops]);
        out.step_pos = @intCast(nstops);
        out.x1 = stops[0].value;
        out.y1 = stops[0].pos;
        out.x2 = stops[nstops - 1].value;
        out.y2 = stops[nstops - 1].pos;
        return true;
    }
    const readIdent = struct {
        fn f(pp: *[*]const u8, dst: [*]u8, cap: usize) usize {
            skipWs(pp);
            var n: usize = 0;
            while (isIdent(pp.*[0])) {
                if (n + 1 < cap) { dst[n] = lowerCh(pp.*[0]); n += 1; }
                pp.* += 1;
            }
            dst[n] = 0;
            return n;
        }
    }.f;
    var name_buf: [32]u8 = undefined;
    _ = readIdent(&p, &name_buf, name_buf.len);
    const fname = sliceZ(&name_buf);
    skipWs(&p);
    if (p[0] != '(') return false;
    p += 1;
    if (eqCiSlice(fname, "cubic-bezier")) {
        var vals: [4]f64 = undefined;
        for (0..4) |i| {
            if (!parseNumber(&p, &vals[i])) return false;
            skipWs(&p);
            if (i < 3) {
                if (p[0] != ',') return false;
                p += 1;
            }
        }
        skipWs(&p);
        if (p[0] != ')') return false;
        p += 1;
        skipWs(&p);
        if (p[0] != 0) return false;
        if (vals[0] < 0 or vals[0] > 1 or vals[2] < 0 or vals[2] > 1) return false;
        out.kind = 7;
        out.x1 = @floatCast(vals[0]);
        out.y1 = @floatCast(vals[1]);
        out.x2 = @floatCast(vals[2]);
        out.y2 = @floatCast(vals[3]);
        return true;
    }
    if (eqCiSlice(fname, "steps")) {
        var num: f64 = 0;
        if (!parseNumber(&p, &num)) return false;
        if (num < 1 or num > 100000 or num != floor(num)) return false;
        out.kind = 8;
        out.steps = @intFromFloat(num);
        out.step_pos = 0;
        skipWs(&p);
        if (p[0] == ',') {
            p += 1;
            var pos_buf: [32]u8 = undefined;
            _ = readIdent(&p, &pos_buf, pos_buf.len);
            const pos = sliceZ(&pos_buf);
            if (eqCiSlice(pos, "jump-end") or eqCiSlice(pos, "end")) out.step_pos = 0 else if (eqCiSlice(pos, "jump-start") or eqCiSlice(pos, "start")) out.step_pos = 1 else if (eqCiSlice(pos, "jump-none")) {
                if (out.steps < 2) return false;
                out.step_pos = 2;
            } else if (eqCiSlice(pos, "jump-both")) out.step_pos = 3 else return false;
            skipWs(&p);
        }
        if (p[0] != ')') return false;
        p += 1;
        skipWs(&p);
        return p[0] == 0;
    }
    return false;
}
export fn if_anim_parse_timing(s: ?[*:0]const u8, out: ?*Timing) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!parseTimingSlice(text[0..c.strlen(text)], o)) return abi.ERR_PARSE;
    return abi.OK;
}
fn parseTimeSlice(s_in: []const u8, out: *f64) bool {
    const s = trimSlice(s_in);
    var buf: [64]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    if (eqCiSlice(trimSlice(sliceZ(p)), "s")) { out.* = num; return true; }
    if (eqCiSlice(trimSlice(sliceZ(p)), "ms")) { out.* = num / 1000.0; return true; }
    if (num == 0 and trimSlice(sliceZ(p)).len == 0) { out.* = 0; return true; }
    return false;
}
export fn if_anim_parse_time(s: ?[*:0]const u8, out_seconds: ?*f32) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out_seconds orelse return abi.ERR_INVALID;
    var v: f64 = 0;
    if (!parseTimeSlice(text[0..c.strlen(text)], &v)) return abi.ERR_PARSE;
    o.* = @floatCast(v);
    return abi.OK;
}
fn clamp255(v: f64) u32 {
    if (!(v > 0)) return 0;
    if (v > 255) return 255;
    return @intFromFloat(v + 0.5);
}
fn lerpColor(a: u32, b: u32, t_in: f64) u32 {
    if (t_in != t_in) return a;
    if (t_in > 1.0e15) return b;
    if (t_in < -1.0e15) return a;
    const t = t_in;
    const aa: f64 = @floatFromInt(a & 0xFF);
    const ba: f64 = @floatFromInt(b & 0xFF);
    const out_a = aa + (ba - aa) * t;
    var ch: [3]u32 = undefined;
    for (0..3) |i| {
        const shift: u5 = @intCast(24 - 8 * i);
        const av: f64 = @floatFromInt((a >> shift) & 0xFF);
        const bv: f64 = @floatFromInt((b >> shift) & 0xFF);
        const premul = av * aa / 255.0 + (bv * ba / 255.0 - av * aa / 255.0) * t;
        const v = if (out_a > 0.001) premul * 255.0 / out_a else 0;
        ch[i] = clamp255(v);
    }
    return (ch[0] << 24) | (ch[1] << 16) | (ch[2] << 8) | clamp255(out_a);
}
export fn if_anim_lerp_color(a: u32, b: u32, t: f32) callconv(.c) u32 {
    return lerpColor(a, b, t);
}
const NamedColor = struct { name: []const u8, rgb: u32 };
const named_colors = [_]NamedColor{
    .{ .name = "black", .rgb = 0x000000 }, .{ .name = "silver", .rgb = 0xC0C0C0 }, .{ .name = "gray", .rgb = 0x808080 },
    .{ .name = "grey", .rgb = 0x808080 }, .{ .name = "white", .rgb = 0xFFFFFF }, .{ .name = "maroon", .rgb = 0x800000 },
    .{ .name = "red", .rgb = 0xFF0000 }, .{ .name = "purple", .rgb = 0x800080 }, .{ .name = "fuchsia", .rgb = 0xFF00FF },
    .{ .name = "green", .rgb = 0x008000 }, .{ .name = "lime", .rgb = 0x00FF00 }, .{ .name = "olive", .rgb = 0x808000 },
    .{ .name = "yellow", .rgb = 0xFFFF00 }, .{ .name = "navy", .rgb = 0x000080 }, .{ .name = "blue", .rgb = 0x0000FF },
    .{ .name = "teal", .rgb = 0x008080 }, .{ .name = "aqua", .rgb = 0x00FFFF }, .{ .name = "cyan", .rgb = 0x00FFFF },
    .{ .name = "magenta", .rgb = 0xFF00FF }, .{ .name = "orange", .rgb = 0xFFA500 }, .{ .name = "pink", .rgb = 0xFFC0CB },
    .{ .name = "brown", .rgb = 0xA52A2A }, .{ .name = "gold", .rgb = 0xFFD700 }, .{ .name = "coral", .rgb = 0xFF7F50 },
    .{ .name = "salmon", .rgb = 0xFA8072 }, .{ .name = "khaki", .rgb = 0xF0E68C }, .{ .name = "lavender", .rgb = 0xE6E6FA },
    .{ .name = "violet", .rgb = 0xEE82EE }, .{ .name = "indigo", .rgb = 0x4B0082 }, .{ .name = "turquoise", .rgb = 0x40E0D0 },
    .{ .name = "skyblue", .rgb = 0x87CEEB }, .{ .name = "steelblue", .rgb = 0x4682B4 }, .{ .name = "darkgray", .rgb = 0xA9A9A9 },
    .{ .name = "lightgray", .rgb = 0xD3D3D3 }, .{ .name = "darkblue", .rgb = 0x00008B }, .{ .name = "darkgreen", .rgb = 0x006400 },
    .{ .name = "darkred", .rgb = 0x8B0000 }, .{ .name = "lightblue", .rgb = 0xADD8E6 }, .{ .name = "lightgreen", .rgb = 0x90EE90 },
    .{ .name = "hotpink", .rgb = 0xFF69B4 }, .{ .name = "crimson", .rgb = 0xDC143C }, .{ .name = "tomato", .rgb = 0xFF6347 },
    .{ .name = "royalblue", .rgb = 0x4169E1 }, .{ .name = "rebeccapurple", .rgb = 0x663399 },
    .{ .name = "aliceblue", .rgb = 0xF0F8FF }, .{ .name = "antiquewhite", .rgb = 0xFAEBD7 }, .{ .name = "aquamarine", .rgb = 0x7FFFD4 },
    .{ .name = "azure", .rgb = 0xF0FFFF }, .{ .name = "beige", .rgb = 0xF5F5DC }, .{ .name = "bisque", .rgb = 0xFFE4C4 },
    .{ .name = "blanchedalmond", .rgb = 0xFFEBCD }, .{ .name = "blueviolet", .rgb = 0x8A2BE2 }, .{ .name = "burlywood", .rgb = 0xDEB887 },
    .{ .name = "cadetblue", .rgb = 0x5F9EA0 }, .{ .name = "chartreuse", .rgb = 0x7FFF00 }, .{ .name = "chocolate", .rgb = 0xD2691E },
    .{ .name = "cornflowerblue", .rgb = 0x6495ED }, .{ .name = "cornsilk", .rgb = 0xFFF8DC }, .{ .name = "darkcyan", .rgb = 0x008B8B },
    .{ .name = "darkgoldenrod", .rgb = 0xB8860B }, .{ .name = "darkgrey", .rgb = 0xA9A9A9 }, .{ .name = "darkkhaki", .rgb = 0xBDB76B },
    .{ .name = "darkmagenta", .rgb = 0x8B008B }, .{ .name = "darkolivegreen", .rgb = 0x556B2F }, .{ .name = "darkorange", .rgb = 0xFF8C00 },
    .{ .name = "darkorchid", .rgb = 0x9932CC }, .{ .name = "darksalmon", .rgb = 0xE9967A }, .{ .name = "darkseagreen", .rgb = 0x8FBC8F },
    .{ .name = "darkslateblue", .rgb = 0x483D8B }, .{ .name = "darkslategray", .rgb = 0x2F4F4F }, .{ .name = "darkslategrey", .rgb = 0x2F4F4F },
    .{ .name = "darkturquoise", .rgb = 0x00CED1 }, .{ .name = "darkviolet", .rgb = 0x9400D3 }, .{ .name = "deeppink", .rgb = 0xFF1493 },
    .{ .name = "deepskyblue", .rgb = 0x00BFFF }, .{ .name = "dimgray", .rgb = 0x696969 }, .{ .name = "dimgrey", .rgb = 0x696969 },
    .{ .name = "dodgerblue", .rgb = 0x1E90FF }, .{ .name = "firebrick", .rgb = 0xB22222 }, .{ .name = "floralwhite", .rgb = 0xFFFAF0 },
    .{ .name = "forestgreen", .rgb = 0x228B22 }, .{ .name = "gainsboro", .rgb = 0xDCDCDC }, .{ .name = "ghostwhite", .rgb = 0xF8F8FF },
    .{ .name = "goldenrod", .rgb = 0xDAA520 }, .{ .name = "greenyellow", .rgb = 0xADFF2F }, .{ .name = "honeydew", .rgb = 0xF0FFF0 },
    .{ .name = "indianred", .rgb = 0xCD5C5C }, .{ .name = "ivory", .rgb = 0xFFFFF0 }, .{ .name = "lawngreen", .rgb = 0x7CFC00 },
    .{ .name = "lemonchiffon", .rgb = 0xFFFACD }, .{ .name = "lightcoral", .rgb = 0xF08080 }, .{ .name = "lightcyan", .rgb = 0xE0FFFF },
    .{ .name = "lightgoldenrodyellow", .rgb = 0xFAFAD2 }, .{ .name = "lightgrey", .rgb = 0xD3D3D3 }, .{ .name = "lightpink", .rgb = 0xFFB6C1 },
    .{ .name = "lightsalmon", .rgb = 0xFFA07A }, .{ .name = "lightseagreen", .rgb = 0x20B2AA }, .{ .name = "lightskyblue", .rgb = 0x87CEFA },
    .{ .name = "lightslategray", .rgb = 0x778899 }, .{ .name = "lightslategrey", .rgb = 0x778899 }, .{ .name = "lightsteelblue", .rgb = 0xB0C4DE },
    .{ .name = "lightyellow", .rgb = 0xFFFFE0 }, .{ .name = "limegreen", .rgb = 0x32CD32 }, .{ .name = "linen", .rgb = 0xFAF0E6 },
    .{ .name = "mediumaquamarine", .rgb = 0x66CDAA }, .{ .name = "mediumblue", .rgb = 0x0000CD }, .{ .name = "mediumorchid", .rgb = 0xBA55D3 },
    .{ .name = "mediumpurple", .rgb = 0x9370DB }, .{ .name = "mediumseagreen", .rgb = 0x3CB371 }, .{ .name = "mediumslateblue", .rgb = 0x7B68EE },
    .{ .name = "mediumspringgreen", .rgb = 0x00FA9A }, .{ .name = "mediumturquoise", .rgb = 0x48D1CC }, .{ .name = "mediumvioletred", .rgb = 0xC71585 },
    .{ .name = "midnightblue", .rgb = 0x191970 }, .{ .name = "mintcream", .rgb = 0xF5FFFA }, .{ .name = "mistyrose", .rgb = 0xFFE4E1 },
    .{ .name = "moccasin", .rgb = 0xFFE4B5 }, .{ .name = "navajowhite", .rgb = 0xFFDEAD }, .{ .name = "oldlace", .rgb = 0xFDF5E6 },
    .{ .name = "olivedrab", .rgb = 0x6B8E23 }, .{ .name = "orangered", .rgb = 0xFF4500 }, .{ .name = "orchid", .rgb = 0xDA70D6 },
    .{ .name = "palegoldenrod", .rgb = 0xEEE8AA }, .{ .name = "palegreen", .rgb = 0x98FB98 }, .{ .name = "paleturquoise", .rgb = 0xAFEEEE },
    .{ .name = "palevioletred", .rgb = 0xDB7093 }, .{ .name = "papayawhip", .rgb = 0xFFEFD5 }, .{ .name = "peachpuff", .rgb = 0xFFDAB9 },
    .{ .name = "peru", .rgb = 0xCD853F }, .{ .name = "plum", .rgb = 0xDDA0DD }, .{ .name = "powderblue", .rgb = 0xB0E0E6 },
    .{ .name = "rosybrown", .rgb = 0xBC8F8F }, .{ .name = "saddlebrown", .rgb = 0x8B4513 }, .{ .name = "sandybrown", .rgb = 0xF4A460 },
    .{ .name = "seagreen", .rgb = 0x2E8B57 }, .{ .name = "seashell", .rgb = 0xFFF5EE }, .{ .name = "sienna", .rgb = 0xA0522D },
    .{ .name = "slateblue", .rgb = 0x6A5ACD }, .{ .name = "slategray", .rgb = 0x708090 }, .{ .name = "slategrey", .rgb = 0x708090 },
    .{ .name = "snow", .rgb = 0xFFFAFA }, .{ .name = "springgreen", .rgb = 0x00FF7F }, .{ .name = "tan", .rgb = 0xD2B48C },
    .{ .name = "thistle", .rgb = 0xD8BFD8 }, .{ .name = "wheat", .rgb = 0xF5DEB3 }, .{ .name = "whitesmoke", .rgb = 0xF5F5F5 },
    .{ .name = "yellowgreen", .rgb = 0x9ACD32 },
};
fn hexVal(ch: u8) i32 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return -1;
}
extern "c" fn pow(x: f64, y: f64) f64;
extern "c" fn cos(x: f64) f64;
extern "c" fn sin(x: f64) f64;
fn gammaEncode(v: f64) f64 {
    const x = if (v < 0) 0 else if (v > 1) 1 else v;
    return if (x <= 0.0031308) 12.92 * x else 1.055 * pow(x, 1.0 / 2.4) - 0.055;
}
fn gammaDecode(v: f64) f64 {
    const x = if (v < 0) 0 else if (v > 1) 1 else v;
    return if (x <= 0.04045) x / 12.92 else pow((x + 0.055) / 1.055, 2.4);
}
fn packRgb(r: f64, g: f64, b: f64, a: f64) u32 {
    return (clamp255(r * 255) << 24) | (clamp255(g * 255) << 16) | (clamp255(b * 255) << 8) | clamp255(a * 255);
}
fn packLinearSrgb(r: f64, g: f64, b: f64, a: f64) u32 {
    return colorFToSrgb(.{ .space = CS_SRGB_LINEAR, .c = .{ r, g, b }, .alpha = a });
}
fn xyzD65ToSrgb(x: f64, y: f64, z: f64, a: f64) u32 {
    return colorFToSrgb(.{ .space = CS_XYZ_D65, .c = .{ x, y, z }, .alpha = a });
}
fn labToSrgb(l_pct: f64, a_comp: f64, b_comp: f64, alpha: f64) u32 {
    return colorFToSrgb(.{ .space = CS_LAB, .c = .{ l_pct, a_comp, b_comp }, .alpha = alpha });
}
fn oklabToSrgb(l: f64, a_comp: f64, b_comp: f64, alpha: f64) u32 {
    return colorFToSrgb(.{ .space = CS_OKLAB, .c = .{ l, a_comp, b_comp }, .alpha = alpha });
}
fn hslToSrgb(h_deg: f64, sat: f64, light: f64, alpha: f64) u32 {
    var h: f64 = if (h_deg != h_deg or h_deg > 1.0e15 or h_deg < -1.0e15) 0 else @mod(h_deg, 360.0);
    if (h < 0) h += 360;
    const s_ = clamp01(sat);
    const l = clamp01(light);
    const c_ = (1 - fabs(2 * l - 1)) * s_;
    const x = c_ * (1 - fabs(@mod(h / 60, 2) - 1));
    const m = l - c_ / 2;
    var r: f64 = 0;
    var g: f64 = 0;
    var b: f64 = 0;
    if (h < 60) {
        r = c_; g = x;
    } else if (h < 120) {
        r = x; g = c_;
    } else if (h < 180) {
        g = c_; b = x;
    } else if (h < 240) {
        g = x; b = c_;
    } else if (h < 300) {
        r = x; b = c_;
    } else {
        r = c_; b = x;
    }
    return packRgb(r + m, g + m, b + m, alpha);
}
const ColorParts = struct { vals: [4]f64, pct: [4]bool, n: usize, alpha: f64, space: [24]u8, has_space: bool };
fn parseColorParts(inner: []const u8, out: *ColorParts) bool {
    out.* = .{ .vals = .{ 0, 0, 0, 0 }, .pct = .{ false, false, false, false }, .n = 0, .alpha = 1, .space = @splat(0), .has_space = false };
    var toks: [10][]const u8 = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i < inner.len) {
        while (i < inner.len and (isSpace(inner[i]) or inner[i] == ',')) i += 1;
        if (i >= inner.len) break;
        if (inner[i] == '/') {
            if (n >= 10) return false;
            toks[n] = "/";
            n += 1;
            i += 1;
            continue;
        }
        const start = i;
        while (i < inner.len and !isSpace(inner[i]) and inner[i] != ',' and inner[i] != '/') i += 1;
        if (n >= 10) return false;
        toks[n] = inner[start..i];
        n += 1;
    }
    var idx: usize = 0;
    if (n > 0 and toks[0].len > 0 and isAlpha(toks[0][0]) and !eqCiSlice(toks[0], "none")) {
        var is_number_start = false;
        _ = &is_number_start;
        copyTo(&out.space, 24, toks[0]);
        out.has_space = true;
        idx = 1;
    }
    var alpha_mode = false;
    while (idx < n) : (idx += 1) {
        const tok = toks[idx];
        if (eqCiSlice(tok, "/")) {
            alpha_mode = true;
            continue;
        }
        if (eqCiSlice(tok, "none")) {
            if (alpha_mode) {
                out.alpha = 1;
            } else {
                if (out.n >= 4) return false;
                out.vals[out.n] = 0;
                out.pct[out.n] = false;
                out.n += 1;
            }
            continue;
        }
        var buf: [64]u8 = undefined;
        if (tok.len >= buf.len) return false;
        @memcpy(buf[0..tok.len], tok);
        buf[tok.len] = 0;
        var p: [*]const u8 = &buf;
        var v: f64 = 0;
        if (!parseNumber(&p, &v)) return false;
        const rest = sliceZ(p);
        var is_pct = false;
        if (eqCiSlice(rest, "%")) {
            is_pct = true;
        } else if (eqCiSlice(rest, "deg") or rest.len == 0) {
        } else if (eqCiSlice(rest, "rad")) {
            v = v * 180 / 3.141592653589793;
        } else if (eqCiSlice(rest, "grad")) {
            v = v * 0.9;
        } else if (eqCiSlice(rest, "turn")) {
            v = v * 360;
        } else return false;
        if (alpha_mode) {
            out.alpha = clamp01(if (is_pct) v / 100 else v);
        } else {
            if (out.n >= 4) return false;
            out.vals[out.n] = v;
            out.pct[out.n] = is_pct;
            out.n += 1;
        }
    }
    return out.n >= 3;
}
fn parseColorFunction(s: []const u8, out: *u32) bool {
    const open = blk: {
        for (s, 0..) |ch, i| if (ch == '(') break :blk i;
        return false;
    };
    if (s.len == 0 or s[s.len - 1] != ')') return false;
    const fname = trimSlice(s[0..open]);
    const inner = s[open + 1 .. s.len - 1];
    var parts: ColorParts = undefined;
    if (!parseColorParts(inner, &parts)) return false;
    const v = parts.vals;
    const pct = parts.pct;
    if (eqCiSlice(fname, "hsl") or eqCiSlice(fname, "hsla")) {
        const sat = if (pct[1]) v[1] / 100 else v[1];
        const light = if (pct[2]) v[2] / 100 else v[2];
        const alpha = if (parts.n >= 4) clamp01(if (pct[3]) v[3] / 100 else v[3]) else parts.alpha;
        out.* = hslToSrgb(v[0], sat, light, alpha);
        return true;
    }
    if (eqCiSlice(fname, "hwb")) {
        const white = clamp01(if (pct[1]) v[1] / 100 else v[1]);
        const black = clamp01(if (pct[2]) v[2] / 100 else v[2]);
        if (white + black >= 1) {
            const gray = white / (white + black);
            out.* = packRgb(gray, gray, gray, parts.alpha);
            return true;
        }
        const base = hslToSrgb(v[0], 1, 0.5, 1);
        const r = @as(f64, @floatFromInt((base >> 24) & 0xFF)) / 255;
        const g = @as(f64, @floatFromInt((base >> 16) & 0xFF)) / 255;
        const b = @as(f64, @floatFromInt((base >> 8) & 0xFF)) / 255;
        const f = 1 - white - black;
        out.* = packRgb(r * f + white, g * f + white, b * f + white, parts.alpha);
        return true;
    }
    if (eqCiSlice(fname, "lab")) {
        const l = if (pct[0]) v[0] else v[0];
        const a_comp = if (pct[1]) v[1] * 125 / 100 else v[1];
        const b_comp = if (pct[2]) v[2] * 125 / 100 else v[2];
        out.* = labToSrgb(l, a_comp, b_comp, parts.alpha);
        return true;
    }
    if (eqCiSlice(fname, "lch")) {
        const l = v[0];
        const chroma = if (pct[1]) v[1] * 150 / 100 else v[1];
        const hue = v[2] * 3.141592653589793 / 180;
        out.* = labToSrgb(l, chroma * cos(hue), chroma * sin(hue), parts.alpha);
        return true;
    }
    if (eqCiSlice(fname, "oklab")) {
        const l = if (pct[0]) v[0] / 100 else v[0];
        const a_comp = if (pct[1]) v[1] * 0.4 / 100 else v[1];
        const b_comp = if (pct[2]) v[2] * 0.4 / 100 else v[2];
        out.* = oklabToSrgb(l, a_comp, b_comp, parts.alpha);
        return true;
    }
    if (eqCiSlice(fname, "oklch")) {
        const l = if (pct[0]) v[0] / 100 else v[0];
        const chroma = if (pct[1]) v[1] * 0.4 / 100 else v[1];
        const hue = v[2] * 3.141592653589793 / 180;
        out.* = oklabToSrgb(l, chroma * cos(hue), chroma * sin(hue), parts.alpha);
        return true;
    }
    if (eqCiSlice(fname, "color")) {
        if (!parts.has_space) return false;
        const space = sliceZ(&parts.space);
        var comps: [3]f64 = undefined;
        for (0..3) |k| comps[k] = if (pct[k]) v[k] / 100 else v[k];
        if (eqCiSlice(space, "srgb")) {
            out.* = colorFToSrgb(.{ .space = CS_SRGB, .c = comps, .alpha = parts.alpha });
            return true;
        }
        if (eqCiSlice(space, "srgb-linear")) {
            out.* = packLinearSrgb(comps[0], comps[1], comps[2], parts.alpha);
            return true;
        }
        if (eqCiSlice(space, "display-p3")) {
            out.* = colorFToSrgb(.{ .space = CS_DISPLAY_P3, .c = comps, .alpha = parts.alpha });
            return true;
        }
        if (eqCiSlice(space, "xyz") or eqCiSlice(space, "xyz-d65")) {
            out.* = xyzD65ToSrgb(comps[0], comps[1], comps[2], parts.alpha);
            return true;
        }
        if (eqCiSlice(space, "xyz-d50")) {
            const x = 0.9555766 * comps[0] - 0.0230393 * comps[1] + 0.0631636 * comps[2];
            const y = -0.0282895 * comps[0] + 1.0099416 * comps[1] + 0.0210077 * comps[2];
            const z = 0.0122982 * comps[0] - 0.0204830 * comps[1] + 1.3299098 * comps[2];
            out.* = xyzD65ToSrgb(x, y, z, parts.alpha);
            return true;
        }
        if (eqCiSlice(space, "a98-rgb") or eqCiSlice(space, "prophoto-rgb") or eqCiSlice(space, "rec2020")) {
            const sp: c_int = if (eqCiSlice(space, "a98-rgb")) CS_A98 else if (eqCiSlice(space, "prophoto-rgb")) CS_PROPHOTO else CS_REC2020;
            out.* = colorFToSrgb(.{ .space = sp, .c = comps, .alpha = parts.alpha });
            return true;
        }
        return false;
    }
    return false;
}
const CalcVal = struct { num: f64 = 0, px: f64 = 0, pct: f64 = 0, deg: f64 = 0, sec: f64 = 0 };
const CalcParser = struct {
    s: []const u8,
    i: usize = 0,
    font: f64,
    basis: f64 = 0,
    depth: usize = 0,
    fn skip(self: *CalcParser) void {
        while (self.i < self.s.len and isSpace(self.s[self.i])) self.i += 1;
    }
    fn peekWord(self: *CalcParser, word: []const u8) bool {
        self.skip();
        if (self.i + word.len > self.s.len) return false;
        if (!eqCiSlice(self.s[self.i .. self.i + word.len], word)) return false;
        const after = self.i + word.len;
        return after >= self.s.len or !isIdent(self.s[after]);
    }
    fn resolve(self: *CalcParser, v: CalcVal, basis: f64) f64 {
        _ = self;
        if (v.px != 0 or v.pct != 0) return v.px + v.pct * basis / 100;
        if (v.deg != 0) return v.deg;
        if (v.sec != 0) return v.sec;
        return v.num;
    }
    fn parseExpr(self: *CalcParser) ?CalcVal {
        var left = self.parseTerm() orelse return null;
        while (true) {
            self.skip();
            if (self.i >= self.s.len or (self.s[self.i] != '+' and self.s[self.i] != '-')) break;
            const op = self.s[self.i];
            self.i += 1;
            const right = self.parseTerm() orelse return null;
            const sign: f64 = if (op == '+') 1 else -1;
            left.num += sign * right.num;
            left.px += sign * right.px;
            left.pct += sign * right.pct;
            left.deg += sign * right.deg;
            left.sec += sign * right.sec;
        }
        return left;
    }
    fn parseTerm(self: *CalcParser) ?CalcVal {
        var left = self.parseFactor() orelse return null;
        while (true) {
            self.skip();
            if (self.i >= self.s.len or (self.s[self.i] != '*' and self.s[self.i] != '/')) break;
            const op = self.s[self.i];
            self.i += 1;
            const right = self.parseFactor() orelse return null;
            const right_is_num = right.px == 0 and right.pct == 0 and right.deg == 0 and right.sec == 0;
            const left_is_num = left.px == 0 and left.pct == 0 and left.deg == 0 and left.sec == 0;
            if (op == '*') {
                if (right_is_num) {
                    left.num *= right.num;
                    left.px *= right.num;
                    left.pct *= right.num;
                    left.deg *= right.num;
                    left.sec *= right.num;
                } else if (left_is_num) {
                    const factor = left.num;
                    left = right;
                    left.num *= factor;
                    left.px *= factor;
                    left.pct *= factor;
                    left.deg *= factor;
                    left.sec *= factor;
                } else return null;
            } else {
                if (!right_is_num or right.num == 0) return null;
                left.num /= right.num;
                left.px /= right.num;
                left.pct /= right.num;
                left.deg /= right.num;
                left.sec /= right.num;
            }
        }
        return left;
    }
    fn parseFactor(self: *CalcParser) ?CalcVal {
        if (self.depth >= 128) return null;
        self.depth += 1;
        defer self.depth -= 1;
        self.skip();
        if (self.i < self.s.len and (self.s[self.i] == '+' or self.s[self.i] == '-')) {
            const sign: f64 = if (self.s[self.i] == '-') -1 else 1;
            self.i += 1;
            var v = self.parseFactor() orelse return null;
            v.num *= sign;
            v.px *= sign;
            v.pct *= sign;
            v.deg *= sign;
            v.sec *= sign;
            return v;
        }
        if (self.i < self.s.len and self.s[self.i] == '(') {
            self.i += 1;
            const v = self.parseExpr() orelse return null;
            self.skip();
            if (self.i >= self.s.len or self.s[self.i] != ')') return null;
            self.i += 1;
            return v;
        }
        const words = [_][]const u8{ "calc", "min", "max", "clamp" };
        for (words) |word| {
            if (self.peekWord(word)) {
                self.i += word.len;
                self.skip();
                if (self.i >= self.s.len or self.s[self.i] != '(') return null;
                self.i += 1;
                var args: [8]CalcVal = undefined;
                var nargs: usize = 0;
                while (true) {
                    if (nargs >= 8) return null;
                    args[nargs] = self.parseExpr() orelse return null;
                    nargs += 1;
                    self.skip();
                    if (self.i < self.s.len and self.s[self.i] == ',') {
                        self.i += 1;
                        continue;
                    }
                    break;
                }
                self.skip();
                if (self.i >= self.s.len or self.s[self.i] != ')') return null;
                self.i += 1;
                if (eqCiSlice(word, "calc")) {
                    if (nargs != 1) return null;
                    return args[0];
                }
                var best = args[0];
                var best_resolved = self.resolve(best, self.basis);
                if (eqCiSlice(word, "clamp")) {
                    if (nargs != 3) return null;
                    const lo = self.resolve(args[0], self.basis);
                    const mid = self.resolve(args[1], self.basis);
                    const hi = self.resolve(args[2], self.basis);
                    if (mid < lo) return args[0];
                    if (mid > hi) return args[2];
                    return args[1];
                }
                for (args[1..nargs]) |arg| {
                    const resolved = self.resolve(arg, self.basis);
                    if ((eqCiSlice(word, "min") and resolved < best_resolved) or (eqCiSlice(word, "max") and resolved > best_resolved)) {
                        best = arg;
                        best_resolved = resolved;
                    }
                }
                return best;
            }
        }
        var buf: [128]u8 = undefined;
        const rest = self.s[self.i..];
        if (rest.len >= buf.len) return null;
        @memcpy(buf[0..rest.len], rest);
        buf[rest.len] = 0;
        var p: [*]const u8 = &buf;
        var num: f64 = 0;
        if (!parseNumber(&p, &num)) return null;
        const consumed: usize = @intFromPtr(p) - @intFromPtr(&buf);
        var unit_end = consumed;
        while (unit_end < rest.len and (isAlpha(rest[unit_end]) or rest[unit_end] == '%')) unit_end += 1;
        const unit = rest[consumed..unit_end];
        self.i += unit_end;
        var v = CalcVal{};
        if (unit.len == 0) {
            v.num = num;
        } else if (eqCiSlice(unit, "%")) {
            v.pct = num;
        } else if (eqCiSlice(unit, "px")) {
            v.px = num;
        } else if (eqCiSlice(unit, "em") or eqCiSlice(unit, "rem")) {
            v.px = num * self.font;
        } else if (eqCiSlice(unit, "in")) {
            v.px = num * 96;
        } else if (eqCiSlice(unit, "cm")) {
            v.px = num * 96 / 2.54;
        } else if (eqCiSlice(unit, "mm")) {
            v.px = num * 96 / 25.4;
        } else if (eqCiSlice(unit, "pt")) {
            v.px = num * 96 / 72;
        } else if (eqCiSlice(unit, "pc")) {
            v.px = num * 16;
        } else if (eqCiSlice(unit, "ch") or eqCiSlice(unit, "ex")) {
            v.px = num * self.font * 0.5;
        } else if (eqCiSlice(unit, "deg")) {
            v.deg = num;
        } else if (eqCiSlice(unit, "rad")) {
            v.deg = num * 180 / 3.141592653589793;
        } else if (eqCiSlice(unit, "grad")) {
            v.deg = num * 0.9;
        } else if (eqCiSlice(unit, "turn")) {
            v.deg = num * 360;
        } else if (eqCiSlice(unit, "s")) {
            v.sec = num;
        } else if (eqCiSlice(unit, "ms")) {
            v.sec = num / 1000;
        } else return null;
        return v;
    }
};
fn evalCalcSlice(s: []const u8, font: f64, basis: f64, out: *CalcVal) bool {
    var parser = CalcParser{ .s = trimSlice(s), .font = font, .basis = basis };
    const v = parser.parseExpr() orelse return false;
    parser.skip();
    if (parser.i != parser.s.len) return false;
    for ([_]f64{ v.num, v.px, v.pct, v.deg, v.sec }) |f| {
        if (f != f or f > 1.0e15 or f < -1.0e15) return false;
    }
    out.* = v;
    return true;
}
fn startsCalcFn(s: []const u8) bool {
    const t = trimSlice(s);
    const words = [_][]const u8{ "calc(", "min(", "max(", "clamp(" };
    for (words) |word| {
        if (t.len >= word.len and eqCiSlice(t[0..word.len], word)) return true;
    }
    return false;
}
fn parseColorSlice(s_in: []const u8, out: *u32) bool {
    const s = trimSlice(s_in);
    if (s.len > 0 and s.len < 512) {
        var zbuf: [512]u8 = undefined;
        @memcpy(zbuf[0..s.len], s);
        zbuf[s.len] = 0;
        if (if_css_parse_color(@ptrCast(&zbuf), out)) return true;
    }
    if (eqCiSlice(s, "transparent")) { out.* = 0; return true; }
    for (named_colors) |nc| if (eqCiSlice(s, nc.name)) { out.* = (nc.rgb << 8) | 0xFF; return true; };
    if (s.len > 1 and s[0] == '#') {
        const h = s[1..];
        var vals: [8]u32 = undefined;
        if (h.len != 3 and h.len != 4 and h.len != 6 and h.len != 8) return false;
        for (h, 0..) |ch, i| {
            const v = hexVal(ch);
            if (v < 0) return false;
            vals[i] = @intCast(v);
        }
        if (h.len == 3) { out.* = ((vals[0] * 17) << 24) | ((vals[1] * 17) << 16) | ((vals[2] * 17) << 8) | 0xFF; return true; }
        if (h.len == 4) { out.* = ((vals[0] * 17) << 24) | ((vals[1] * 17) << 16) | ((vals[2] * 17) << 8) | (vals[3] * 17); return true; }
        const r = vals[0] * 16 + vals[1];
        const g = vals[2] * 16 + vals[3];
        const b = vals[4] * 16 + vals[5];
        const a = if (h.len == 8) vals[6] * 16 + vals[7] else 0xFF;
        out.* = (r << 24) | (g << 16) | (b << 8) | a;
        return true;
    }
    var buf: [256]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    var name_buf: [16]u8 = undefined;
    var nn: usize = 0;
    while (isAlpha(p[0])) {
        if (nn + 1 < name_buf.len) { name_buf[nn] = lowerCh(p[0]); nn += 1; }
        p += 1;
    }
    name_buf[nn] = 0;
    const fname = name_buf[0..nn];
    skipWs(&p);
    if (p[0] != '(') return false;
    p += 1;
    if (eqCiSlice(fname, "rgb") or eqCiSlice(fname, "rgba")) {
        var comps: [4]f64 = .{ 0, 0, 0, 255 };
        var idx: usize = 0;
        while (idx < 4) : (idx += 1) {
            skipWs(&p);
            if (p[0] == ',' or p[0] == '/') { p += 1; skipWs(&p); }
            if (p[0] == ')') break;
            var v: f64 = 0;
            if (!parseNumber(&p, &v)) return false;
            if (p[0] == '%') {
                p += 1;
                v = if (idx == 3) v * 255.0 / 100.0 else v * 255.0 / 100.0;
            } else if (idx == 3) {
                v = v * 255.0;
            }
            comps[idx] = v;
            skipWs(&p);
            if (p[0] == ',' or p[0] == '/') p += 1;
        }
        skipWs(&p);
        if (p[0] != ')') return false;
        out.* = (clamp255(comps[0]) << 24) | (clamp255(comps[1]) << 16) | (clamp255(comps[2]) << 8) | clamp255(comps[3]);
        return true;
    }
    return parseColorFunction(s, out);
}
fn parseAngle(p: *[*]const u8, out_deg: *f64) bool {
    var num: f64 = 0;
    if (!parseNumber(p, &num)) return false;
    const rest = sliceZ(p.*);
    var i: usize = 0;
    while (i < rest.len and (isAlpha(rest[i]) or rest[i] == '%')) i += 1;
    const unit = rest[0..i];
    if (unit.len == 0 or eqCiSlice(unit, "deg")) { out_deg.* = num; }
    else if (eqCiSlice(unit, "rad")) { out_deg.* = num * 180.0 / 3.141592653589793; }
    else if (eqCiSlice(unit, "grad")) { out_deg.* = num * 0.9; }
    else if (eqCiSlice(unit, "turn")) { out_deg.* = num * 360.0; }
    else return false;
    if (out_deg.* != out_deg.* or out_deg.* > 1.0e15 or out_deg.* < -1.0e15) return false;
    p.* += i;
    return true;
}
fn parseLength(p: *[*]const u8, font: f64, basis: f64, out: *f64) bool {
    var num: f64 = 0;
    if (!parseNumber(p, &num)) return false;
    const rest = sliceZ(p.*);
    var i: usize = 0;
    while (i < rest.len and (isAlpha(rest[i]) or rest[i] == '%')) i += 1;
    const unit = rest[0..i];
    if (unit.len == 0 or eqCiSlice(unit, "px")) { out.* = num; }
    else if (eqCiSlice(unit, "%")) { out.* = num * basis / 100.0; }
    else if (eqCiSlice(unit, "em") or eqCiSlice(unit, "rem")) { out.* = num * font; }
    else if (eqCiSlice(unit, "in")) { out.* = num * 96; }
    else if (eqCiSlice(unit, "cm")) { out.* = num * 96 / 2.54; }
    else if (eqCiSlice(unit, "mm")) { out.* = num * 96 / 25.4; }
    else if (eqCiSlice(unit, "pt")) { out.* = num * 96 / 72; }
    else if (eqCiSlice(unit, "pc")) { out.* = num * 16; }
    else if (eqCiSlice(unit, "ch") or eqCiSlice(unit, "ex")) { out.* = num * font * 0.5; }
    else return false;
    if (out.* != out.* or out.* > 1.0e15 or out.* < -1.0e15) return false;
    p.* += i;
    return true;
}
fn splitArgs(s: []const u8, args: *[16][]const u8) usize {
    var n: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    var i: usize = 0;
    while (i <= s.len) : (i += 1) {
        if (i == s.len or ((s[i] == ',' or isSpace(s[i])) and depth == 0)) {
            const part = trimSlice(s[start..i]);
            if (part.len > 0) {
                if (n >= 16) return 17;
                args[n] = part;
                n += 1;
            }
            start = i + 1;
            continue;
        }
        if (s[i] == '(') depth += 1;
        if (s[i] == ')') depth -= 1;
    }
    return n;
}
fn argNumber(s: []const u8, out: *f64) bool {
    if (startsCalcFn(s)) {
        var v: CalcVal = .{};
        if (!evalCalcSlice(s, 16, 100, &v)) return false;
        if (v.px != 0 or v.deg != 0 or v.sec != 0) return false;
        out.* = v.num + v.pct / 100;
        if (out.* != out.* or out.* > 1.0e15 or out.* < -1.0e15) return false;
        return true;
    }
    var buf: [64]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    if (!parseNumber(&p, out)) return false;
    if (p[0] == '%') { p += 1; out.* /= 100.0; }
    skipWs(&p);
    return p[0] == 0;
}
fn argLength(s: []const u8, font: f64, basis: f64, out: *f64) bool {
    if (startsCalcFn(s)) {
        var v: CalcVal = .{};
        if (!evalCalcSlice(s, font, basis, &v)) return false;
        if (v.deg != 0 or v.sec != 0) return false;
        out.* = v.px + v.pct * basis / 100 + v.num;
        if (out.* != out.* or out.* > 1.0e15 or out.* < -1.0e15) return false;
        return true;
    }
    var buf: [64]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    if (!parseLength(&p, font, basis, out)) return false;
    skipWs(&p);
    return p[0] == 0;
}
fn argAngle(s: []const u8, out: *f64) bool {
    if (startsCalcFn(s)) {
        var v: CalcVal = .{};
        if (!evalCalcSlice(s, 16, 0, &v)) return false;
        if (v.px != 0 or v.pct != 0 or v.sec != 0) return false;
        out.* = v.deg + v.num;
        if (out.* != out.* or out.* > 1.0e15 or out.* < -1.0e15) return false;
        return true;
    }
    var buf: [64]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    if (!parseAngle(&p, out)) return false;
    skipWs(&p);
    return p[0] == 0;
}
fn parseTransformSlice(s_in: []const u8, font: f64, basis: f64, out: *Value) bool {
    const s = trimSlice(s_in);
    if (eqCiSlice(s, "none")) {
        out.type = 3;
        out.transform_len = 0;
        return true;
    }
    var i: usize = 0;
    var count: usize = 0;
    while (i < s.len) {
        while (i < s.len and isSpace(s[i])) i += 1;
        if (i >= s.len) break;
        const name_start = i;
        while (i < s.len and isIdent(s[i])) i += 1;
        if (i == name_start) return false;
        const fname = s[name_start..i];
        while (i < s.len and isSpace(s[i])) i += 1;
        if (i >= s.len or s[i] != '(') return false;
        const arg_start = i + 1;
        var depth: i32 = 1;
        i += 1;
        while (i < s.len and depth > 0) : (i += 1) {
            if (s[i] == '(') depth += 1;
            if (s[i] == ')') depth -= 1;
        }
        if (depth != 0) return false;
        const arg_str = s[arg_start .. i - 1];
        var args: [16][]const u8 = undefined;
        const na = splitArgs(arg_str, &args);
        if (na > 16) return false;
        if (count >= 8) return false;
        var fnv = TransformFn{ .kind = 0, .v = .{ 0, 0, 0, 0, 0, 0 } };
        var a: f64 = 0;
        var b: f64 = 0;
        var cc: f64 = 0;
        if (eqCiSlice(fname, "translate")) {
            if (na < 1 or na > 2) return false;
            if (!argLength(args[0], font, basis, &a)) return false;
            if (na == 2 and !argLength(args[1], font, basis, &b)) return false;
            fnv.kind = 0; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b);
        } else if (eqCiSlice(fname, "translatex")) {
            if (na != 1 or !argLength(args[0], font, basis, &a)) return false;
            fnv.kind = 0; fnv.v[0] = @floatCast(a);
        } else if (eqCiSlice(fname, "translatey")) {
            if (na != 1 or !argLength(args[0], font, basis, &a)) return false;
            fnv.kind = 0; fnv.v[1] = @floatCast(a);
        } else if (eqCiSlice(fname, "translatez")) {
            if (na != 1 or !argLength(args[0], font, basis, &a)) return false;
            fnv.kind = 0; fnv.v[2] = @floatCast(a);
        } else if (eqCiSlice(fname, "translate3d")) {
            if (na != 3) return false;
            if (!argLength(args[0], font, basis, &a) or !argLength(args[1], font, basis, &b) or !argLength(args[2], font, basis, &cc)) return false;
            fnv.kind = 0; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b); fnv.v[2] = @floatCast(cc);
        } else if (eqCiSlice(fname, "rotate") or eqCiSlice(fname, "rotatez")) {
            if (na != 1 or !argAngle(args[0], &a)) return false;
            fnv.kind = 1; fnv.v[0] = @floatCast(a);
        } else if (eqCiSlice(fname, "rotatex")) {
            if (na != 1 or !argAngle(args[0], &a)) return false;
            fnv.kind = 4; fnv.v[0] = @floatCast(a);
        } else if (eqCiSlice(fname, "rotatey")) {
            if (na != 1 or !argAngle(args[0], &a)) return false;
            fnv.kind = 5; fnv.v[0] = @floatCast(a);
        } else if (eqCiSlice(fname, "scale")) {
            if (na < 1 or na > 2) return false;
            if (!argNumber(args[0], &a)) return false;
            b = a;
            if (na == 2 and !argNumber(args[1], &b)) return false;
            fnv.kind = 2; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b); fnv.v[2] = 1;
        } else if (eqCiSlice(fname, "scalex")) {
            if (na != 1 or !argNumber(args[0], &a)) return false;
            fnv.kind = 2; fnv.v[0] = @floatCast(a); fnv.v[1] = 1; fnv.v[2] = 1;
        } else if (eqCiSlice(fname, "scaley")) {
            if (na != 1 or !argNumber(args[0], &a)) return false;
            fnv.kind = 2; fnv.v[0] = 1; fnv.v[1] = @floatCast(a); fnv.v[2] = 1;
        } else if (eqCiSlice(fname, "scalez")) {
            if (na != 1 or !argNumber(args[0], &a)) return false;
            fnv.kind = 2; fnv.v[0] = 1; fnv.v[1] = 1; fnv.v[2] = @floatCast(a);
        } else if (eqCiSlice(fname, "scale3d")) {
            if (na != 3) return false;
            if (!argNumber(args[0], &a) or !argNumber(args[1], &b) or !argNumber(args[2], &cc)) return false;
            fnv.kind = 2; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b); fnv.v[2] = @floatCast(cc);
        } else if (eqCiSlice(fname, "skew")) {
            if (na < 1 or na > 2) return false;
            if (!argAngle(args[0], &a)) return false;
            if (na == 2 and !argAngle(args[1], &b)) return false;
            fnv.kind = 3; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b);
        } else if (eqCiSlice(fname, "skewx")) {
            if (na != 1 or !argAngle(args[0], &a)) return false;
            fnv.kind = 3; fnv.v[0] = @floatCast(a);
        } else if (eqCiSlice(fname, "skewy")) {
            if (na != 1 or !argAngle(args[0], &a)) return false;
            fnv.kind = 3; fnv.v[1] = @floatCast(a);
        } else if (eqCiSlice(fname, "perspective")) {
            if (na != 1 or !argLength(args[0], font, basis, &a)) return false;
            fnv.kind = 6; fnv.v[0] = @floatCast(a);
        } else if (eqCiSlice(fname, "matrix")) {
            if (na != 6) return false;
            fnv.kind = 7;
            for (0..6) |k| {
                var v: f64 = 0;
                if (!argNumber(args[k], &v)) return false;
                fnv.v[k] = @floatCast(v);
            }
        } else if (eqCiSlice(fname, "rotate3d")) {
            if (na != 4) return false;
            if (!argNumber(args[0], &a) or !argNumber(args[1], &b) or !argNumber(args[2], &cc)) return false;
            var ang: f64 = 0;
            if (!argAngle(args[3], &ang)) return false;
            fnv.kind = 8; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b); fnv.v[2] = @floatCast(cc); fnv.v[3] = @floatCast(ang);
        } else if (eqCiSlice(fname, "matrix3d")) {
            if (na != 16) return false;
            if (count + 3 > 8) return false;
            var vals: [16]f64 = undefined;
            for (0..16) |k| {
                if (!argNumber(args[k], &vals[k])) return false;
            }
            const order = [_]usize{ 0, 4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15 };
            var row_major: [16]f64 = undefined;
            for (order, 0..) |src_idx, dst_idx| row_major[dst_idx] = vals[src_idx];
            out.transform[count] = .{ .kind = 9, .v = .{ @floatCast(row_major[0]), @floatCast(row_major[1]), @floatCast(row_major[2]), @floatCast(row_major[3]), @floatCast(row_major[4]), @floatCast(row_major[5]) } };
            out.transform[count + 1] = .{ .kind = 10, .v = .{ @floatCast(row_major[6]), @floatCast(row_major[7]), @floatCast(row_major[8]), @floatCast(row_major[9]), @floatCast(row_major[10]), @floatCast(row_major[11]) } };
            out.transform[count + 2] = .{ .kind = 11, .v = .{ @floatCast(row_major[12]), @floatCast(row_major[13]), @floatCast(row_major[14]), @floatCast(row_major[15]), 0, 0 } };
            count += 3;
            continue;
        } else {
            return false;
        }
        out.transform[count] = fnv;
        count += 1;
    }
    if (count == 0) return false;
    out.type = 3;
    out.transform_len = @intCast(count);
    return true;
}
fn zeroValue() Value {
    var v: Value = undefined;
    _ = c.memset(&v, 0, @sizeOf(Value));
    return v;
}
fn parseValueSlice(s_in: []const u8, font: f64, basis: f64, out: *Value) bool {
    const s = trimSlice(s_in);
    if (s.len == 0) return false;
    out.* = zeroValue();
    if (startsCalcFn(s)) {
        var v: CalcVal = .{};
        if (!evalCalcSlice(s, font, basis, &v)) return false;
        if (v.px != 0 or v.pct != 0) {
            out.type = 1;
            out.number = @floatCast(v.px + v.pct * basis / 100);
        } else if (v.deg != 0) {
            out.type = 0;
            out.number = @floatCast(v.deg);
        } else if (v.sec != 0) {
            out.type = 0;
            out.number = @floatCast(v.sec);
        } else {
            out.type = 0;
            out.number = @floatCast(v.num);
        }
        return true;
    }
    var color: u32 = 0;
    if (parseColorSlice(s, &color)) {
        out.type = 2;
        out.color = color;
        return true;
    }
    if (parseTransformSlice(s, font, basis, out)) return true;
    out.* = zeroValue();
    var buf: [256]u8 = undefined;
    if (s.len < buf.len) {
        @memcpy(buf[0..s.len], s);
        buf[s.len] = 0;
        var p: [*]const u8 = &buf;
        var num: f64 = 0;
        if (parseNumber(&p, &num)) {
            const rest = trimSlice(sliceZ(p));
            if (rest.len == 0) {
                out.type = 0;
                out.number = @floatCast(num);
                return true;
            }
            var len: f64 = 0;
            var p2: [*]const u8 = &buf;
            if (parseLength(&p2, font, basis, &len) and trimSlice(sliceZ(p2)).len == 0) {
                out.type = 1;
                out.number = @floatCast(len);
                return true;
            }
            var ang: f64 = 0;
            var p3: [*]const u8 = &buf;
            if (parseAngle(&p3, &ang) and trimSlice(sliceZ(p3)).len == 0) {
                out.type = 0;
                out.number = @floatCast(ang);
                return true;
            }
        }
    }
    out.type = 4;
    copyTo(&out.keyword, 32, s);
    return true;
}
export fn if_anim_parse_value(s: ?[*:0]const u8, font_size: f32, percent_basis: f32, out: ?*Value) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    if (!parseValueSlice(text[0..c.strlen(text)], font, percent_basis, o)) return abi.ERR_PARSE;
    return abi.OK;
}
fn interpolate(a: *const Value, b: *const Value, t: f64, out: *Value) void {
    if (t != t) {
        out.* = a.*;
        return;
    }
    if (t > 1.0e15) {
        out.* = b.*;
        return;
    }
    if (t < -1.0e15) {
        out.* = a.*;
        return;
    }
    if (a.type == b.type) {
        if (a.type == 0 or a.type == 1) {
            out.* = zeroValue();
            out.type = a.type;
            out.number = @floatCast(a.number + (b.number - a.number) * t);
            return;
        }
        if (a.type == 2) {
            out.* = zeroValue();
            out.type = 2;
            out.color = lerpColor(a.color, b.color, t);
            return;
        }
        if (a.type == 3 and a.transform_len == b.transform_len and a.transform_len >= 0 and a.transform_len <= 8) {
            var has_matrix = false;
            var mi: usize = 0;
            while (mi < @as(usize, @intCast(@max(0, a.transform_len)))) : (mi += 1) {
                if (a.transform[mi].kind >= 9 or b.transform[mi].kind >= 9) has_matrix = true;
            }
            if (has_matrix) {
                interpolateTransformMatrix(a, b, t, out);
                return;
            }
            var same = true;
            var i: usize = 0;
            while (i < @as(usize, @intCast(@max(0, a.transform_len)))) : (i += 1) {
                if (a.transform[i].kind != b.transform[i].kind) same = false;
            }
            if (same) {
                out.* = zeroValue();
                out.type = 3;
                out.transform_len = a.transform_len;
                i = 0;
                while (i < @as(usize, @intCast(@max(0, a.transform_len)))) : (i += 1) {
                    out.transform[i].kind = a.transform[i].kind;
                    for (0..6) |k| {
                        out.transform[i].v[k] = @floatCast(a.transform[i].v[k] + (b.transform[i].v[k] - a.transform[i].v[k]) * t);
                    }
                }
                return;
            }
            interpolateTransformMatrix(a, b, t, out);
            return;
        }
        if (a.type == 3 and b.type == 3) {
            interpolateTransformMatrix(a, b, t, out);
            return;
        }
    }
    if (a.type == 3 and b.type == 4 and eqCiSlice(sliceZ(&b.keyword), "none")) {
        var identity = zeroValue();
        identity.type = 3;
        identity.transform_len = 0;
        interpolateTransformMatrix(a, &identity, t, out);
        return;
    }
    if (b.type == 3 and a.type == 4 and eqCiSlice(sliceZ(&a.keyword), "none")) {
        var identity = zeroValue();
        identity.type = 3;
        identity.transform_len = 0;
        interpolateTransformMatrix(&identity, b, t, out);
        return;
    }
    if ((a.type == 0 and b.type == 1) or (a.type == 1 and b.type == 0)) {
        out.* = zeroValue();
        out.type = 1;
        out.number = @floatCast(a.number + (b.number - a.number) * t);
        return;
    }
    if (a.type == 4 and b.type == 4) {
        const a_vis = eqCiSlice(sliceZ(&a.keyword), "visible");
        const b_vis = eqCiSlice(sliceZ(&b.keyword), "visible");
        const a_hid = eqCiSlice(sliceZ(&a.keyword), "hidden") or eqCiSlice(sliceZ(&a.keyword), "collapse");
        const b_hid = eqCiSlice(sliceZ(&b.keyword), "hidden") or eqCiSlice(sliceZ(&b.keyword), "collapse");
        if ((a_vis and b_hid) or (b_vis and a_hid)) {
            if (t <= 0) {
                out.* = a.*;
            } else if (t >= 1) {
                out.* = b.*;
            } else {
                out.* = zeroValue();
                out.type = 4;
                copyTo(&out.keyword, 32, "visible");
            }
            return;
        }
    }
    out.* = if (t < 0.5) a.* else b.*;
}
export fn if_anim_interpolate(a: ?*const Value, b: ?*const Value, t: f32, out: ?*Value) callconv(.c) c_int {
    const av = a orelse return abi.ERR_INVALID;
    const bv = b orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    interpolate(av, bv, t, o);
    return abi.OK;
}
fn interpolateForProp(prop: []const u8, a: *const Value, b: *const Value, t: f64, out: *Value) void {
    if (eqCiSlice(prop, "display") or eqCiSlice(prop, "content-visibility")) {
        const a_hidden = (a.type == 4 and (eqCiSlice(sliceZ(&a.keyword), "none") or eqCiSlice(sliceZ(&a.keyword), "hidden"))) or (a.type == 3 and a.transform_len == 0);
        const b_hidden = (b.type == 4 and (eqCiSlice(sliceZ(&b.keyword), "none") or eqCiSlice(sliceZ(&b.keyword), "hidden"))) or (b.type == 3 and b.transform_len == 0);
        if (a_hidden != b_hidden) {
            if (t <= 0) {
                out.* = a.*;
            } else if (t >= 1) {
                out.* = b.*;
            } else {
                out.* = if (a_hidden) b.* else a.*;
            }
            if (out.type == 3 and out.transform_len == 0) {
                out.* = zeroValue();
                out.type = 4;
                copyTo(&out.keyword, 32, "none");
            }
            return;
        }
    }
    interpolate(a, b, t, out);
}
export fn if_anim_interpolate_for(prop: ?[*:0]const u8, a: ?*const Value, b: ?*const Value, t: f32, out: ?*Value) callconv(.c) c_int {
    const name = prop orelse return abi.ERR_INVALID;
    const av = a orelse return abi.ERR_INVALID;
    const bv = b orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    interpolateForProp(name[0..c.strlen(name)], av, bv, t, o);
    return abi.OK;
}
fn findKeyframes(css: []const u8, start: usize, name_out: *[64]u8, block_start: *usize, block_end: *usize, next: *usize) bool {
    var i = start;
    while (i + 2 <= css.len) : (i += 1) {
        if (css[i] != '@') continue;
        var kw_len: usize = 0;
        if (i + 10 <= css.len and eqCiSlice(css[i + 1 .. i + 10], "keyframes")) {
            kw_len = 10;
        } else if (i + 18 <= css.len and eqCiSlice(css[i + 1 .. i + 18], "-webkit-keyframes")) {
            kw_len = 18;
        } else if (i + 14 <= css.len and eqCiSlice(css[i + 1 .. i + 14], "-moz-keyframes")) {
            kw_len = 14;
        } else if (i + 12 <= css.len and eqCiSlice(css[i + 1 .. i + 12], "-o-keyframes")) {
            kw_len = 12;
        } else continue;
        var j = i + kw_len;
        if (j < css.len and isIdent(css[j])) continue;
        while (j < css.len and isSpace(css[j])) j += 1;
        var name: []const u8 = "";
        if (j < css.len and (css[j] == '"' or css[j] == '\'')) {
            const q = css[j];
            j += 1;
            const ns = j;
            while (j < css.len and css[j] != q) j += 1;
            name = css[ns..j];
            if (j < css.len) j += 1;
        } else {
            const ns = j;
            while (j < css.len and isIdent(css[j])) j += 1;
            name = css[ns..j];
        }
        if (name.len == 0) continue;
        while (j < css.len and isSpace(css[j])) j += 1;
        if (j >= css.len or css[j] != '{') continue;
        copyTo(name_out, 64, name);
        block_start.* = j + 1;
        var depth: i32 = 1;
        j += 1;
        while (j < css.len and depth > 0) : (j += 1) {
            if (css[j] == '{') depth += 1;
            if (css[j] == '}') depth -= 1;
        }
        if (depth != 0) return false;
        block_end.* = j - 1;
        next.* = j;
        return true;
    }
    return false;
}
export fn if_anim_keyframes_names(css: ?[*:0]const u8, names: ?[*][64]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    const whole = text[0..c.strlen(text)];
    var pos: usize = 0;
    var n: usize = 0;
    while (true) {
        var name: [64]u8 = undefined;
        @memset(&name, 0);
        var bs: usize = 0;
        var be: usize = 0;
        var next: usize = 0;
        if (!findKeyframes(whole, pos, &name, &bs, &be, &next)) break;
        if (names) |arr| {
            if (n >= cap) return abi.ERR_INVALID;
            arr[n] = name;
        }
        n += 1;
        pos = next;
    }
    len_ptr.* = n;
    return abi.OK;
}
fn zeroKeyframe() Keyframe {
    var kf: Keyframe = undefined;
    _ = c.memset(&kf, 0, @sizeOf(Keyframe));
    kf.timing = defaultTiming();
    return kf;
}
fn setProp(frame: *Keyframe, prop: []const u8, value: *const Value) void {
    var i: usize = 0;
    while (i < @as(usize, @intCast(frame.prop_count))) : (i += 1) {
        if (eqCiSlice(sliceZ(&frame.props[i].name), prop)) {
            frame.props[i].value = value.*;
            return;
        }
    }
    if (frame.prop_count >= 6) return;
    const idx: usize = @intCast(frame.prop_count);
    _ = c.memset(&frame.props[idx], 0, @sizeOf(KfProp));
    copyTo(&frame.props[idx].name, 32, prop);
    frame.props[idx].value = value.*;
    frame.prop_count += 1;
}
const KfCacheEntry = struct { text: ?[*:0]u8 = null, name: [64]u8 = @splat(0), basis_gen: u64 = 0, kf: Keyframes = undefined, valid: bool = false };
var kf_cache: [16]KfCacheEntry = @splat(.{});
var kf_cache_hits: u64 = 0;
export fn if_anim_parse_keyframes(css: ?[*:0]const u8, name: ?[*:0]const u8, out: ?*Keyframes) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const text_len = c.strlen(text);
    const name_len: usize = if (name) |n| c.strlen(n) else 0;
    if (text_len <= 8192 and name_len < 64) {
        var hash: u64 = 1469598103934665603;
        for (0..text_len) |i| { hash ^= text[i]; hash *%= 1099511628211; }
        if (name) |n| {
            var i: usize = 0;
            while (n[i] != 0) : (i += 1) { hash ^= n[i]; hash *%= 1099511628211; }
        }
        var slot = &kf_cache[@intCast(hash % kf_cache.len)];
        for (0..4) |probe| {
            const cand = &kf_cache[@intCast((hash + probe) % kf_cache.len)];
            if (!cand.valid) { slot = cand; break; }
            const name_ok = if (name) |n| c.strcmp(@ptrCast(&cand.name), n) == 0 else cand.name[0] == 0;
            if (name_ok and cand.basis_gen == g_anim_basis_gen and cand.text != null and c.strcmp(cand.text.?, text) == 0) { slot = cand; break; }
        }
        const slot_name_ok = if (name) |n| c.strcmp(@ptrCast(&slot.name), n) == 0 else slot.name[0] == 0;
        if (slot.valid and slot_name_ok and slot.basis_gen == g_anim_basis_gen and slot.text != null and c.strcmp(slot.text.?, text) == 0) {
            o.* = slot.kf;
            kf_cache_hits += 1;
            return abi.OK;
        }
        const rc = parseKeyframesInner(css, name, out);
        if (rc == abi.OK) {
            if (c.malloc(text_len + 1)) |raw| {
                const dup: [*:0]u8 = @ptrCast(raw);
                _ = c.memcpy(dup, text, text_len + 1);
                if (slot.text) |old| c.free(@ptrCast(old));
                slot.text = dup;
                @memset(&slot.name, 0);
                if (name) |n| copyTo(&slot.name, 64, n[0..c.strlen(n)]);
                slot.basis_gen = g_anim_basis_gen;
                slot.kf = o.*;
                slot.valid = true;
            }
        }
        return rc;
    }
    return parseKeyframesInner(css, name, out);
}
fn parseKeyframesInner(css: ?[*:0]const u8, name: ?[*:0]const u8, out: ?*Keyframes) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(o, 0, @sizeOf(Keyframes));
    const whole = text[0..c.strlen(text)];
    const want: ?[]const u8 = if (name) |n| n[0..c.strlen(n)] else null;
    var pos: usize = 0;
    var found = false;
    while (true) {
        var kname: [64]u8 = undefined;
        @memset(&kname, 0);
        var bs: usize = 0;
        var be: usize = 0;
        var next: usize = 0;
        if (!findKeyframes(whole, pos, &kname, &bs, &be, &next)) break;
        pos = next;
        if (want) |w| {
            if (!std.mem.eql(u8, sliceZ(&kname), w)) continue;
        }
        found = true;
        o.frame_count = 0;
        copyTo(&o.name, 64, sliceZ(&kname));
        const block = whole[bs..be];
        var i: usize = 0;
        while (i < block.len) {
            while (i < block.len and (isSpace(block[i]) or block[i] == ';')) i += 1;
            if (i >= block.len) break;
            const sel_start = i;
            while (i < block.len and block[i] != '{') i += 1;
            if (i >= block.len) return abi.ERR_PARSE;
            const selector = block[sel_start..i];
            i += 1;
            const decl_start = i;
            var depth: i32 = 1;
            while (i < block.len and depth > 0) : (i += 1) {
                if (block[i] == '{') depth += 1;
                if (block[i] == '}') depth -= 1;
            }
            if (depth != 0) return abi.ERR_PARSE;
            const decls = block[decl_start .. i - 1];
            var offsets: [16]f64 = undefined;
            var n_offsets: usize = 0;
            var sstart: usize = 0;
            var si: usize = 0;
            while (si <= selector.len) : (si += 1) {
                if (si == selector.len or selector[si] == ',') {
                    const part = trimSlice(selector[sstart..si]);
                    sstart = si + 1;
                    if (part.len == 0) continue;
                    if (n_offsets >= 16) return abi.ERR_INVALID;
                    if (eqCiSlice(part, "from")) {
                        offsets[n_offsets] = 0;
                    } else if (eqCiSlice(part, "to")) {
                        offsets[n_offsets] = 1;
                    } else if (part[part.len - 1] == '%') {
                        var buf: [64]u8 = undefined;
                        if (part.len >= buf.len) {
                            n_offsets = 0;
                            break;
                        }
                        @memcpy(buf[0..part.len], part);
                        buf[part.len] = 0;
                        var p: [*]const u8 = &buf;
                        var num: f64 = 0;
                        if (!parseNumber(&p, &num) or num < 0 or num > 100) {
                            n_offsets = 0;
                            break;
                        }
                        offsets[n_offsets] = num / 100.0;
                    } else {
                        n_offsets = 0;
                        break;
                    }
                    n_offsets += 1;
                }
            }
            if (n_offsets == 0) continue;
            var frame_indices: [16]usize = undefined;
            for (0..n_offsets) |oi| {
                var idx: ?usize = null;
                var fi: usize = 0;
                while (fi < @as(usize, @intCast(o.frame_count))) : (fi += 1) {
                    if (fabs(o.frames[fi].offset - offsets[oi]) < 0.000001) idx = fi;
                }
                if (idx == null) {
                    if (o.frame_count >= 16) return abi.ERR_INVALID;
                    idx = @intCast(o.frame_count);
                    o.frames[idx.?] = zeroKeyframe();
                    o.frames[idx.?].offset = @floatCast(offsets[oi]);
                    o.frame_count += 1;
                }
                frame_indices[oi] = idx.?;
            }
            var dstart: usize = 0;
            var di: usize = 0;
            var pdepth: i32 = 0;
            while (di <= decls.len) : (di += 1) {
                if (di < decls.len and decls[di] == '(') pdepth += 1;
                if (di < decls.len and decls[di] == ')') pdepth -= 1;
                if (di == decls.len or (decls[di] == ';' and pdepth == 0)) {
                    const decl = trimSlice(decls[dstart..di]);
                    dstart = di + 1;
                    if (decl.len == 0) continue;
                    var colon: ?usize = null;
                    var cd: i32 = 0;
                    for (decl, 0..) |ch, ci| {
                        if (ch == '(') cd += 1;
                        if (ch == ')') cd -= 1;
                        if (ch == ':' and cd == 0) { colon = ci; break; }
                    }
                    const ci = colon orelse continue;
                    const prop = trimSlice(decl[0..ci]);
                    var val_str = trimSlice(decl[ci + 1 ..]);
                    if (val_str.len >= 10 and eqCiSlice(val_str[val_str.len - 10 ..], "!important")) {
                        continue;
                    }
                    if (val_str.len >= 11 and eqCiSlice(val_str[val_str.len - 11 ..], "! important")) {
                        continue;
                    }
                    var prop_buf: [32]u8 = undefined;
        @memset(&prop_buf, 0);
                    if (prop.len >= 32) continue;
                    for (prop, 0..) |ch, pi| prop_buf[pi] = lowerCh(ch);
                    const prop_lower = sliceZ(&prop_buf);
                    if (eqCiSlice(prop_lower, "animation-timing-function")) {
                        var tm: Timing = defaultTiming();
                        if (parseTimingSlice(val_str, &tm)) {
                            for (0..n_offsets) |oi| {
                                o.frames[frame_indices[oi]].timing = tm;
                                o.frames[frame_indices[oi]].has_timing = true;
                            }
                        }
                        continue;
                    }
                    if (eqCiSlice(prop_lower, "animation-composition")) continue;
                    var value: Value = zeroValue();
                    if ((eqCiSlice(prop_lower, "display") or eqCiSlice(prop_lower, "content-visibility")) and (eqCiSlice(val_str, "none") or eqCiSlice(val_str, "hidden"))) {
                        value.type = 4;
                        copyTo(&value.keyword, 32, val_str);
                        for (0..n_offsets) |oi| setProp(&o.frames[frame_indices[oi]], prop_lower, &value);
                        continue;
                    }
                    if (eqCiSlice(prop_lower, "translate") or eqCiSlice(prop_lower, "rotate") or eqCiSlice(prop_lower, "scale")) {
                        var fn_buf: [320]u8 = undefined;
                        const fn_name = if (eqCiSlice(prop_lower, "translate")) "translate" else if (eqCiSlice(prop_lower, "rotate")) "rotate" else "scale";
                        if (fn_name.len + val_str.len + 2 >= fn_buf.len) continue;
                        @memcpy(fn_buf[0..fn_name.len], fn_name);
                        fn_buf[fn_name.len] = '(';
                        var wpos = fn_name.len + 1;
                        for (val_str) |ch| {
                            fn_buf[wpos] = if (isSpace(ch)) ',' else ch;
                            wpos += 1;
                        }
                        fn_buf[wpos] = ')';
                        wpos += 1;
                        if (!parseTransformSlice(fn_buf[0..wpos], 16, 0, &value)) continue;
                        for (0..n_offsets) |oi| setProp(&o.frames[frame_indices[oi]], prop_lower, &value);
                        continue;
                    }
                    if (eqCiSlice(prop_lower, "opacity") and val_str.len > 1 and val_str[val_str.len - 1] == '%') {
                        var pct_buf: [64]u8 = undefined;
                        if (val_str.len >= pct_buf.len) continue;
                        @memcpy(pct_buf[0..val_str.len], val_str);
                        pct_buf[val_str.len] = 0;
                        var pp: [*]const u8 = &pct_buf;
                        var pct: f64 = 0;
                        if (!parseNumber(&pp, &pct)) continue;
                        value.type = 0;
                        value.number = @floatCast(pct / 100.0);
                    } else if (!parseValueSlice(val_str, 16, 0, &value)) continue;
                    for (0..n_offsets) |oi| setProp(&o.frames[frame_indices[oi]], prop_lower, &value);
                }
            }
        }
        if (want == null) break;
    }
    if (!found) return abi.ERR_NOT_FOUND;
    var a: usize = 0;
    while (a < @as(usize, @intCast(o.frame_count))) : (a += 1) {
        var b: usize = 0;
        while (b + 1 < @as(usize, @intCast(o.frame_count)) - a) : (b += 1) {
            if (o.frames[b].offset > o.frames[b + 1].offset) {
                const tmp = o.frames[b];
                o.frames[b] = o.frames[b + 1];
                o.frames[b + 1] = tmp;
            }
        }
    }
    return abi.OK;
}
export fn if_anim_sample(kf: ?*const Keyframes, prop: ?[*:0]const u8, progress: f32, timing: ?*const Timing, base: ?*const Value, out: ?*Value) callconv(.c) c_int {
    const k = kf orelse return abi.ERR_INVALID;
    const prop_name = prop orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (progress != progress) return abi.ERR_INVALID;
    if (k.frame_count < 0 or k.frame_count > 16) return abi.ERR_INVALID;
    const want = prop_name[0..c.strlen(prop_name)];
    var offsets: [16]f64 = undefined;
    var values: [16]Value = undefined;
    var frame_idx: [16]usize = undefined;
    var n: usize = 0;
    var fi: usize = 0;
    while (fi < @as(usize, @intCast(k.frame_count))) : (fi += 1) {
        const frame = &k.frames[fi];
        if (frame.prop_count < 0 or frame.prop_count > 6) return abi.ERR_INVALID;
        var pi: usize = 0;
        while (pi < @as(usize, @intCast(frame.prop_count))) : (pi += 1) {
            if (eqCiSlice(sliceZ(&frame.props[pi].name), want)) {
                if (n >= 16) return abi.ERR_INVALID;
                offsets[n] = clamp01(frame.offset);
                values[n] = frame.props[pi].value;
                frame_idx[n] = fi;
                n += 1;
            }
        }
    }
    if (n == 0) return abi.ERR_NOT_FOUND;
    {
        var a: usize = 1;
        while (a < n) : (a += 1) {
            const off = offsets[a];
            const val = values[a];
            const fidx = frame_idx[a];
            var b = a;
            while (b > 0 and offsets[b - 1] > off) : (b -= 1) {
                offsets[b] = offsets[b - 1];
                values[b] = values[b - 1];
                frame_idx[b] = frame_idx[b - 1];
            }
            offsets[b] = off;
            values[b] = val;
            frame_idx[b] = fidx;
        }
        var w: usize = 0;
        var r: usize = 0;
        while (r < n) : (r += 1) {
            if (r + 1 < n and offsets[r + 1] == offsets[r]) continue;
            offsets[w] = offsets[r];
            values[w] = values[r];
            frame_idx[w] = frame_idx[r];
            w += 1;
        }
        n = w;
    }
    const p = clamp01(progress);
    const segTiming = struct {
        fn f(kk: *const Keyframes, idx: usize, fallback: ?*const Timing) Timing {
            if (kk.frames[idx].has_timing) return kk.frames[idx].timing;
            if (fallback) |t| return t.*;
            return .{ .kind = 0, .x1 = 0, .y1 = 0, .x2 = 1, .y2 = 1, .steps = 1, .step_pos = 0 };
        }
    }.f;
    if (p <= offsets[0]) {
        if (offsets[0] > 0) {
            if (base) |bv| {
                const tm = segTiming(k, frame_idx[0], timing);
                const t = evalTiming(&tm, p / offsets[0]);
                interpolateForProp(want, bv, &values[0], t, o);
                return abi.OK;
            }
        }
        o.* = values[0];
        return abi.OK;
    }
    if (p >= offsets[n - 1]) {
        if (offsets[n - 1] < 1) {
            if (base) |bv| {
                const tm = segTiming(k, frame_idx[n - 1], timing);
                const t = evalTiming(&tm, (p - offsets[n - 1]) / (1 - offsets[n - 1]));
                interpolateForProp(want, &values[n - 1], bv, t, o);
                return abi.OK;
            }
        }
        o.* = values[n - 1];
        return abi.OK;
    }
    var i: usize = 0;
    while (i + 1 < n) : (i += 1) {
        if (p >= offsets[i] and p <= offsets[i + 1]) {
            const span = offsets[i + 1] - offsets[i];
            const local = if (span > 0) (p - offsets[i]) / span else 0;
            const tm = segTiming(k, frame_idx[i], timing);
            const t = evalTiming(&tm, local);
            interpolateForProp(want, &values[i], &values[i + 1], t, o);
            return abi.OK;
        }
    }
    o.* = values[n - 1];
    return abi.OK;
}
fn splitTopLevel(s: []const u8, parts: *[16][]const u8) usize {
    var n: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    var i: usize = 0;
    while (i <= s.len) : (i += 1) {
        if (i < s.len and s[i] == '(') depth += 1;
        if (i < s.len and s[i] == ')') depth -= 1;
        if (i == s.len or (s[i] == ',' and depth == 0)) {
            const part = trimSlice(s[start..i]);
            start = i + 1;
            if (part.len == 0) continue;
            if (n >= 16) return 17;
            parts[n] = part;
            n += 1;
        }
    }
    return n;
}
fn tokenize(s: []const u8, tokens: *[32][]const u8) usize {
    var n: usize = 0;
    var i: usize = 0;
    while (i < s.len) {
        while (i < s.len and isSpace(s[i])) i += 1;
        if (i >= s.len) break;
        const start = i;
        var depth: i32 = 0;
        while (i < s.len and (depth > 0 or !isSpace(s[i]))) : (i += 1) {
            if (s[i] == '(') depth += 1;
            if (s[i] == ')') depth -= 1;
        }
        if (n >= 32) return 33;
        tokens[n] = s[start..i];
        n += 1;
    }
    return n;
}
fn parseAnimationSlice(s: []const u8, out: *Animation) bool {
    return parseAnimationSliceTl(s, out, null);
}
fn parseAnimationSliceTl(s: []const u8, out: *Animation, tl_out: ?*AnimTimeline) bool {
    _ = c.memset(out, 0, @sizeOf(Animation));
    out.timing = defaultTiming();
    out.iteration_count = 1;
    var tokens: [32][]const u8 = undefined;
    const n = tokenize(s, &tokens);
    if (n == 0 or n > 32) return false;
    var have_duration = false;
    var have_delay = false;
    var have_name = false;
    var have_timeline = false;
    if (tl_out) |tl| {
        tl.* = .{ .kind = 0, .axis = 0, .scroller = 0, .inset_start_pct = 0, .inset_start_px = 0, .inset_end_pct = 0, .inset_end_px = 0, .name = @splat(0) };
    }
    var dashed_count: usize = 0;
    var plain_name_count: usize = 0;
    for (tokens[0..n]) |tok| {
        if (tok.len > 2 and tok[0] == '-' and tok[1] == '-') {
            dashed_count += 1;
        } else if (isAlpha(tok[0]) or tok[0] == '_' or tok[0] >= 128) {
            var tm_probe: Timing = defaultTiming();
            var time_probe: f64 = 0;
            const is_keyword = parseTimingSlice(tok, &tm_probe) or parseTimeSlice(tok, &time_probe) or eqCiSlice(tok, "infinite") or eqCiSlice(tok, "normal") or eqCiSlice(tok, "reverse") or eqCiSlice(tok, "alternate") or eqCiSlice(tok, "alternate-reverse") or eqCiSlice(tok, "forwards") or eqCiSlice(tok, "backwards") or eqCiSlice(tok, "both") or eqCiSlice(tok, "running") or eqCiSlice(tok, "paused") or eqCiSlice(tok, "none");
            if (!is_keyword) plain_name_count += 1;
        }
    }
    for (tokens[0..n]) |tok| {
        var time_v: f64 = 0;
        if (parseTimeSlice(tok, &time_v) and !(time_v == 0 and eqCiSlice(tok, "0"))) {
            if (!have_duration) {
                if (time_v < 0) return false;
                out.duration_s = @floatCast(time_v);
                have_duration = true;
            } else if (!have_delay) {
                out.delay_s = @floatCast(time_v);
                have_delay = true;
            } else return false;
            continue;
        }
        var tm: Timing = defaultTiming();
        if (parseTimingSlice(tok, &tm)) {
            out.timing = tm;
            continue;
        }
        if ((tok.len >= 7 and eqCiSlice(tok[0..7], "scroll(")) or (tok.len >= 5 and eqCiSlice(tok[0..5], "view("))) {
            if (have_timeline) return false;
            have_timeline = true;
            if (tl_out) |tl| {
                var buf: [256]u8 = undefined;
                if (tok.len >= buf.len) return false;
                @memcpy(buf[0..tok.len], tok);
                buf[tok.len] = 0;
                if (if_anim_parse_animation_timeline(@ptrCast(&buf), tl) != abi.OK) return false;
            }
            continue;
        }
        if (tok.len > 2 and tok[0] == '-' and tok[1] == '-' and (have_name or plain_name_count > 0)) {
            if (have_timeline) return false;
            if (tok.len >= 64) return false;
            have_timeline = true;
            if (tl_out) |tl| {
                tl.kind = 4;
                copyTo(&tl.name, 64, tok);
            }
            continue;
        }
        if (eqCiSlice(tok, "infinite")) { out.iteration_count = -1; continue; }
        if (eqCiSlice(tok, "normal")) { out.direction = 0; continue; }
        if (eqCiSlice(tok, "reverse")) { out.direction = 1; continue; }
        if (eqCiSlice(tok, "alternate")) { out.direction = 2; continue; }
        if (eqCiSlice(tok, "alternate-reverse")) { out.direction = 3; continue; }
        if (eqCiSlice(tok, "forwards")) { out.fill_mode = 1; continue; }
        if (eqCiSlice(tok, "backwards")) { out.fill_mode = 2; continue; }
        if (eqCiSlice(tok, "both")) { out.fill_mode = 3; continue; }
        if (eqCiSlice(tok, "running")) { out.play_state = 0; continue; }
        if (eqCiSlice(tok, "paused")) { out.play_state = 1; continue; }
        if (eqCiSlice(tok, "none")) {
            if (!have_name) {
                copyTo(&out.name, 64, "none");
                have_name = true;
            } else {
                out.fill_mode = 0;
            }
            continue;
        }
        var num: f64 = 0;
        if (argNumber(tok, &num)) {
            if (num < 0) return false;
            out.iteration_count = @floatCast(num);
            continue;
        }
        if (have_name) return false;
        if (tok.len >= 64) return false;
        copyTo(&out.name, 64, tok);
        have_name = true;
    }
    return true;
}
export fn if_anim_parse_animation(s: ?[*:0]const u8, out: ?*Animation) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!parseAnimationSlice(trimSlice(text[0..c.strlen(text)]), o)) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_anim_parse_animation_list(s: ?[*:0]const u8, out: ?[*]Animation, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(text[0..c.strlen(text)], &parts);
    if (n > 16) return abi.ERR_INVALID;
    for (0..n) |i| {
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            if (!parseAnimationSlice(parts[i], &arr[i])) return abi.ERR_PARSE;
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
fn parseTransitionSlice(s: []const u8, out: *Transition) bool {
    var behavior: c_int = 0;
    return parseTransitionSliceEx(s, out, &behavior);
}
fn parseTransitionSliceEx(s: []const u8, out: *Transition, out_behavior: *c_int) bool {
    out_behavior.* = 0;
    _ = c.memset(out, 0, @sizeOf(Transition));
    out.timing = defaultTiming();
    copyTo(&out.property, 64, "all");
    var tokens: [32][]const u8 = undefined;
    const n = tokenize(s, &tokens);
    if (n == 0 or n > 32) return false;
    var have_duration = false;
    var have_delay = false;
    var have_property = false;
    for (tokens[0..n]) |tok| {
        var time_v: f64 = 0;
        if (parseTimeSlice(tok, &time_v) and !(time_v == 0 and eqCiSlice(tok, "0"))) {
            if (!have_duration) {
                if (time_v < 0) return false;
                out.duration_s = @floatCast(time_v);
                have_duration = true;
            } else if (!have_delay) {
                out.delay_s = @floatCast(time_v);
                have_delay = true;
            } else return false;
            continue;
        }
        var tm: Timing = defaultTiming();
        if (parseTimingSlice(tok, &tm)) {
            out.timing = tm;
            continue;
        }
        if (eqCiSlice(tok, "allow-discrete")) {
            out_behavior.* = 1;
            continue;
        }
        if (eqCiSlice(tok, "normal")) {
            out_behavior.* = 0;
            continue;
        }
        if (have_property) return false;
        if (tok.len >= 64) return false;
        var buf: [64]u8 = undefined;
        @memset(&buf, 0);
        for (tok, 0..) |ch, i| buf[i] = lowerCh(ch);
        copyTo(&out.property, 64, sliceZ(&buf));
        have_property = true;
    }
    return true;
}
export fn if_anim_parse_transition(s: ?[*:0]const u8, out: ?*Transition) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!parseTransitionSlice(trimSlice(text[0..c.strlen(text)]), o)) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_anim_parse_transition_list(s: ?[*:0]const u8, out: ?[*]Transition, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(text[0..c.strlen(text)], &parts);
    if (n > 16) return abi.ERR_INVALID;
    for (0..n) |i| {
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            if (!parseTransitionSlice(parts[i], &arr[i])) return abi.ERR_PARSE;
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
fn directedProgress(direction: c_int, iteration: f64, frac: f64) f64 {
    const odd = iteration == iteration and @mod(floor(iteration), 2.0) != 0;
    if (direction == 1) return 1 - frac;
    if (direction == 2) return if (odd) 1 - frac else frac;
    if (direction == 3) return if (odd) frac else 1 - frac;
    return frac;
}
export fn if_anim_progress(anim: ?*const Animation, time_s: f32, out_progress: ?*f32, out_active: ?*bool) callconv(.c) c_int {
    const a = anim orelse return abi.ERR_INVALID;
    const op = out_progress orelse return abi.ERR_INVALID;
    const oa = out_active orelse return abi.ERR_INVALID;
    if (time_s != time_s or a.delay_s != a.delay_s or a.duration_s != a.duration_s or a.iteration_count != a.iteration_count) return abi.ERR_INVALID;
    const local: f64 = @as(f64, time_s) - a.delay_s;
    if (a.iteration_count == 0) {
        op.* = @floatCast(directedProgress(a.direction, 0, 0));
        oa.* = false;
        return abi.OK;
    }
    if (local < 0) {
        if (a.fill_mode == 2 or a.fill_mode == 3) {
            op.* = @floatCast(directedProgress(a.direction, 0, 0));
            oa.* = true;
        } else {
            op.* = @floatCast(directedProgress(a.direction, 0, 0));
            oa.* = false;
        }
        return abi.OK;
    }
    const duration: f64 = a.duration_s;
    if (duration <= 0) {
        if (a.fill_mode == 1 or a.fill_mode == 3) {
            const iters: f64 = if (a.iteration_count < 0) 1 else a.iteration_count;
            const last_iter = if (iters >= 1) ceilIter(iters) - 1 else 0;
            const frac = if (iters == floor(iters) and iters > 0) 1.0 else iters - floor(iters);
            op.* = @floatCast(directedProgress(a.direction, last_iter, frac));
            oa.* = true;
        } else {
            op.* = 1;
            oa.* = false;
        }
        return abi.OK;
    }
    const elapsed_iters = local / duration;
    if (elapsed_iters != elapsed_iters or (elapsed_iters > 1.0e15 and (a.iteration_count < 0 or a.iteration_count > 1.0e15))) return abi.ERR_INVALID;
    if (a.iteration_count >= 0 and elapsed_iters >= a.iteration_count) {
        const iters: f64 = a.iteration_count;
        if (a.fill_mode == 1 or a.fill_mode == 3) {
            if (iters == 0) {
                op.* = @floatCast(directedProgress(a.direction, 0, 0));
            } else {
                const last_iter = ceilIter(iters) - 1;
                const frac = if (iters == floor(iters)) 1.0 else iters - floor(iters);
                op.* = @floatCast(directedProgress(a.direction, last_iter, frac));
            }
            oa.* = true;
        } else {
            op.* = @floatCast(directedProgress(a.direction, 0, 1));
            oa.* = false;
        }
        return abi.OK;
    }
    const iter = floor(elapsed_iters);
    const frac = elapsed_iters - iter;
    op.* = @floatCast(directedProgress(a.direction, iter, frac));
    oa.* = true;
    return abi.OK;
}
fn ceilIter(v: f64) f64 {
    const f = floor(v);
    return if (v == f) v else f + 1;
}
export fn if_anim_value_at(kf: ?*const Keyframes, anim: ?*const Animation, prop: ?[*:0]const u8, time_s: f32, base: ?*const Value, out: ?*Value) callconv(.c) c_int {
    const a = anim orelse return abi.ERR_INVALID;
    var progress: f32 = 0;
    var active = false;
    const rc = if_anim_progress(a, time_s, &progress, &active);
    if (rc != abi.OK) return rc;
    if (!active) return abi.ERR_NOT_FOUND;
    return if_anim_sample(kf, prop, progress, &a.timing, base, out);
}
export fn if_transition_value(transition: ?*const Transition, from: ?*const Value, to: ?*const Value, elapsed_s: f32, out: ?*Value) callconv(.c) c_int {
    const tr = transition orelse return abi.ERR_INVALID;
    const fv = from orelse return abi.ERR_INVALID;
    const tv = to orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (elapsed_s != elapsed_s or tr.delay_s != tr.delay_s or tr.duration_s != tr.duration_s) return abi.ERR_INVALID;
    const local: f64 = @as(f64, elapsed_s) - tr.delay_s;
    if (local < 0) {
        o.* = fv.*;
        return abi.OK;
    }
    if (tr.duration_s <= 0) {
        o.* = tv.*;
        return abi.OK;
    }
    const p = clamp01(local / tr.duration_s);
    const t = evalTiming(&tr.timing, p);
    interpolate(fv, tv, t, o);
    return abi.OK;
}
const FilterFn = extern struct { kind: c_int, amount: f32, dx: f32, dy: f32, blur: f32, color: u32 };
const BoxShadowFn = extern struct { dx: f32, dy: f32, blur: f32, spread: f32, color: u32, inset: bool };
const BorderRadiusFn = extern struct { tl_x: f32, tl_y: f32, tr_x: f32, tr_y: f32, br_x: f32, br_y: f32, bl_x: f32, bl_y: f32 };
extern fn if_filter_parse(s: ?[*:0]const u8, font_size: f32, out: ?[*]FilterFn, cap: usize, out_len: ?*usize) callconv(.c) c_int;
extern fn if_box_shadow_parse(s: ?[*:0]const u8, font_size: f32, out: ?[*]BoxShadowFn, cap: usize, out_len: ?*usize) callconv(.c) c_int;
extern fn if_border_radius_parse(s: ?[*:0]const u8, font_size: f32, width: f32, height: f32, out: ?*BorderRadiusFn) callconv(.c) c_int;
extern "c" fn tan(x: f64) f64;
extern "c" fn sqrt(x: f64) f64;
extern "c" fn atan2(y: f64, x: f64) f64;
fn filterIdentity(kind: c_int) FilterFn {
    var f = FilterFn{ .kind = kind, .amount = 0, .dx = 0, .dy = 0, .blur = 0, .color = 0 };
    if (kind == 1 or kind == 2 or kind == 7 or kind == 8) f.amount = 1;
    return f;
}
export fn if_filter_interpolate(from_css: ?[*:0]const u8, to_css: ?[*:0]const u8, font_size: f32, t: f32, out: ?[*]FilterFn, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    var from_list: [16]FilterFn = undefined;
    var to_list: [16]FilterFn = undefined;
    var from_len: usize = 0;
    var to_len: usize = 0;
    if (from_css) |s| {
        if (if_filter_parse(s, font_size, &from_list, from_list.len, &from_len) != abi.OK) from_len = 0;
    }
    if (to_css) |s| {
        if (if_filter_parse(s, font_size, &to_list, to_list.len, &to_len) != abi.OK) to_len = 0;
    }
    const n = @max(from_len, to_len);
    if (n > cap and out != null) return abi.ERR_INVALID;
    const tt: f64 = t;
    for (0..n) |i| {
        var a = if (i < from_len) from_list[i] else filterIdentity(to_list[i].kind);
        var b = if (i < to_len) to_list[i] else filterIdentity(from_list[i].kind);
        if (a.kind != b.kind) {
            const picked = if (tt < 0.5) a else b;
            if (out) |o| o[i] = picked;
            continue;
        }
        if (i >= from_len) a = filterIdentity(b.kind);
        if (i >= to_len) b = filterIdentity(a.kind);
        if (out) |o| {
            o[i] = .{
                .kind = a.kind,
                .amount = @floatCast(a.amount + (b.amount - a.amount) * tt),
                .dx = @floatCast(a.dx + (b.dx - a.dx) * tt),
                .dy = @floatCast(a.dy + (b.dy - a.dy) * tt),
                .blur = @floatCast(@max(0, a.blur + (b.blur - a.blur) * tt)),
                .color = lerpColor(a.color, b.color, tt),
            };
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_box_shadow_interpolate(from_css: ?[*:0]const u8, to_css: ?[*:0]const u8, font_size: f32, t: f32, out: ?[*]BoxShadowFn, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    var from_list: [8]BoxShadowFn = undefined;
    var to_list: [8]BoxShadowFn = undefined;
    var from_len: usize = 0;
    var to_len: usize = 0;
    if (from_css) |s| {
        if (if_box_shadow_parse(s, font_size, &from_list, from_list.len, &from_len) != abi.OK) from_len = 0;
    }
    if (to_css) |s| {
        if (if_box_shadow_parse(s, font_size, &to_list, to_list.len, &to_len) != abi.OK) to_len = 0;
    }
    const n = @max(from_len, to_len);
    if (n > cap and out != null) return abi.ERR_INVALID;
    const tt: f64 = t;
    for (0..n) |i| {
        const zero = BoxShadowFn{ .dx = 0, .dy = 0, .blur = 0, .spread = 0, .color = 0, .inset = if (i < to_len) to_list[i].inset else from_list[i].inset };
        const a = if (i < from_len) from_list[i] else zero;
        const b = if (i < to_len) to_list[i] else zero;
        if (a.inset != b.inset) {
            if (out) |o| o[i] = if (tt < 0.5) a else b;
            continue;
        }
        if (out) |o| {
            o[i] = .{
                .dx = @floatCast(a.dx + (b.dx - a.dx) * tt),
                .dy = @floatCast(a.dy + (b.dy - a.dy) * tt),
                .blur = @floatCast(@max(0, a.blur + (b.blur - a.blur) * tt)),
                .spread = @floatCast(a.spread + (b.spread - a.spread) * tt),
                .color = lerpColor(a.color, b.color, tt),
                .inset = a.inset,
            };
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_border_radius_interpolate(from_css: ?[*:0]const u8, to_css: ?[*:0]const u8, font_size: f32, width: f32, height: f32, t: f32, out: ?*BorderRadiusFn) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    var a = BorderRadiusFn{ .tl_x = 0, .tl_y = 0, .tr_x = 0, .tr_y = 0, .br_x = 0, .br_y = 0, .bl_x = 0, .bl_y = 0 };
    var b = a;
    if (from_css) |s| _ = if_border_radius_parse(s, font_size, width, height, &a);
    if (to_css) |s| _ = if_border_radius_parse(s, font_size, width, height, &b);
    const tt: f64 = t;
    o.* = .{
        .tl_x = @floatCast(@max(0, a.tl_x + (b.tl_x - a.tl_x) * tt)),
        .tl_y = @floatCast(@max(0, a.tl_y + (b.tl_y - a.tl_y) * tt)),
        .tr_x = @floatCast(@max(0, a.tr_x + (b.tr_x - a.tr_x) * tt)),
        .tr_y = @floatCast(@max(0, a.tr_y + (b.tr_y - a.tr_y) * tt)),
        .br_x = @floatCast(@max(0, a.br_x + (b.br_x - a.br_x) * tt)),
        .br_y = @floatCast(@max(0, a.br_y + (b.br_y - a.br_y) * tt)),
        .bl_x = @floatCast(@max(0, a.bl_x + (b.bl_x - a.bl_x) * tt)),
        .bl_y = @floatCast(@max(0, a.bl_y + (b.bl_y - a.bl_y) * tt)),
    };
    return abi.OK;
}
fn parsePositionPair(s: []const u8, font: f64, width: f64, height: f64, out_x: *f64, out_y: *f64) bool {
    var parts: [4][]const u8 = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i < s.len and n < 4) {
        while (i < s.len and isSpace(s[i])) i += 1;
        if (i >= s.len) break;
        const start = i;
        while (i < s.len and !isSpace(s[i])) i += 1;
        parts[n] = s[start..i];
        n += 1;
    }
    if (n == 0 or n > 2) return false;
    var x: f64 = width / 2;
    var y: f64 = height / 2;
    var x_set = false;
    var y_set = false;
    for (parts[0..n]) |part| {
        if (eqCiSlice(part, "left")) {
            x = 0;
            x_set = true;
        } else if (eqCiSlice(part, "right")) {
            x = width;
            x_set = true;
        } else if (eqCiSlice(part, "top")) {
            y = 0;
            y_set = true;
        } else if (eqCiSlice(part, "bottom")) {
            y = height;
            y_set = true;
        } else if (eqCiSlice(part, "center")) {
            if (!x_set) {
                x = width / 2;
                x_set = true;
            } else {
                y = height / 2;
                y_set = true;
            }
        } else {
            var buf: [64]u8 = undefined;
            if (part.len >= buf.len) return false;
            @memcpy(buf[0..part.len], part);
            buf[part.len] = 0;
            var p: [*]const u8 = &buf;
            var v: f64 = 0;
            const basis = if (!x_set) width else height;
            if (!parseLength(&p, font, basis, &v)) return false;
            if (trimSlice(sliceZ(p)).len != 0) return false;
            if (!x_set) {
                x = v;
                x_set = true;
            } else {
                y = v;
                y_set = true;
            }
        }
    }
    out_x.* = x;
    out_y.* = y;
    return true;
}
export fn if_background_position_interpolate(from_css: ?[*:0]const u8, to_css: ?[*:0]const u8, font_size: f32, width: f32, height: f32, t: f32, out_x: ?*f32, out_y: ?*f32) callconv(.c) c_int {
    const ox = out_x orelse return abi.ERR_INVALID;
    const oy = out_y orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    var ax: f64 = width / 2;
    var ay: f64 = height / 2;
    var bx: f64 = width / 2;
    var by: f64 = height / 2;
    if (from_css) |s| _ = parsePositionPair(s[0..c.strlen(s)], font, width, height, &ax, &ay);
    if (to_css) |s| _ = parsePositionPair(s[0..c.strlen(s)], font, width, height, &bx, &by);
    const tt: f64 = t;
    ox.* = @floatCast(ax + (bx - ax) * tt);
    oy.* = @floatCast(ay + (by - ay) * tt);
    return abi.OK;
}
fn matIdentity() [16]f64 {
    var m: [16]f64 = @splat(0);
    m[0] = 1;
    m[5] = 1;
    m[10] = 1;
    m[15] = 1;
    return m;
}
fn matMul(a: [16]f64, b: [16]f64) [16]f64 {
    var r: [16]f64 = @splat(0);
    for (0..4) |row| for (0..4) |col| {
        var sum: f64 = 0;
        for (0..4) |k| sum += a[row * 4 + k] * b[k * 4 + col];
        r[row * 4 + col] = sum;
    };
    return r;
}
fn transformFnMatrix(fnv: *const TransformFn) [16]f64 {
    var m = matIdentity();
    const deg = 3.141592653589793 / 180.0;
    switch (fnv.kind) {
        0 => {
            m[3] = fnv.v[0];
            m[7] = fnv.v[1];
            m[11] = fnv.v[2];
        },
        1 => {
            const cs = cos(fnv.v[0] * deg);
            const sn = sin(fnv.v[0] * deg);
            m[0] = cs;
            m[1] = -sn;
            m[4] = sn;
            m[5] = cs;
        },
        2 => {
            m[0] = fnv.v[0];
            m[5] = fnv.v[1];
            m[10] = fnv.v[2];
        },
        3 => {
            m[1] = tan(fnv.v[0] * deg);
            m[4] = tan(fnv.v[1] * deg);
        },
        4 => {
            const cs = cos(fnv.v[0] * deg);
            const sn = sin(fnv.v[0] * deg);
            m[5] = cs;
            m[6] = -sn;
            m[9] = sn;
            m[10] = cs;
        },
        5 => {
            const cs = cos(fnv.v[0] * deg);
            const sn = sin(fnv.v[0] * deg);
            m[0] = cs;
            m[2] = sn;
            m[8] = -sn;
            m[10] = cs;
        },
        6 => {
            if (fnv.v[0] > 0) m[14] = -1.0 / fnv.v[0];
        },
        7 => {
            m[0] = fnv.v[0];
            m[4] = fnv.v[1];
            m[1] = fnv.v[2];
            m[5] = fnv.v[3];
            m[3] = fnv.v[4];
            m[7] = fnv.v[5];
        },
        8 => {
            var x: f64 = fnv.v[0];
            var y: f64 = fnv.v[1];
            var z: f64 = fnv.v[2];
            const len = sqrt(x * x + y * y + z * z);
            if (len > 0) {
                x /= len;
                y /= len;
                z /= len;
                const cs = cos(fnv.v[3] * deg);
                const sn = sin(fnv.v[3] * deg);
                const ic = 1 - cs;
                m[0] = cs + x * x * ic;
                m[1] = x * y * ic - z * sn;
                m[2] = x * z * ic + y * sn;
                m[4] = y * x * ic + z * sn;
                m[5] = cs + y * y * ic;
                m[6] = y * z * ic - x * sn;
                m[8] = z * x * ic - y * sn;
                m[9] = z * y * ic + x * sn;
                m[10] = cs + z * z * ic;
            }
        },
        else => {},
    }
    return m;
}
fn valueMatrix(v: *const Value) [16]f64 {
    var result = matIdentity();
    if (v.type != 3) return result;
    var i: usize = 0;
    const n: usize = @intCast(@max(0, @min(8, v.transform_len)));
    while (i < n) {
        if (v.transform[i].kind == 9 and i + 2 < n) {
            var m: [16]f64 = @splat(0);
            for (0..6) |k| m[k] = v.transform[i].v[k];
            for (0..6) |k| m[6 + k] = v.transform[i + 1].v[k];
            for (0..4) |k| m[12 + k] = v.transform[i + 2].v[k];
            result = matMul(result, m);
            i += 3;
            continue;
        }
        result = matMul(result, transformFnMatrix(&v.transform[i]));
        i += 1;
    }
    return result;
}
export fn if_anim_transform_matrix(value: ?*const Value, out: ?[*]f32) callconv(.c) c_int {
    const v = value orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const m = valueMatrix(v);
    for (0..16) |i| o[i] = @floatCast(m[i]);
    return abi.OK;
}
const Decomposed = struct { tx: f64, ty: f64, tz: f64, rotate: f64, sx: f64, sy: f64, sz: f64, skew_x: f64 };
fn decomposeMatrix(m: [16]f64) Decomposed {
    var sx = sqrt(m[0] * m[0] + m[4] * m[4]);
    const det = m[0] * m[5] - m[1] * m[4];
    if (det < 0) sx = -sx;
    const rotate = atan2(m[4], m[0]) * 180.0 / 3.141592653589793;
    var sy: f64 = 1;
    var skew_x: f64 = 0;
    if (@abs(sx) > 1e-9) {
        const cs = cos(rotate * 3.141592653589793 / 180.0);
        const sn = sin(rotate * 3.141592653589793 / 180.0);
        const c1 = cs * m[1] + sn * m[5];
        const d1 = -sn * m[1] + cs * m[5];
        sy = d1;
        if (@abs(sy) > 1e-9) skew_x = atan2(c1, sy) * 180.0 / 3.141592653589793;
    }
    return .{ .tx = m[3], .ty = m[7], .tz = m[11], .rotate = rotate, .sx = sx, .sy = sy, .sz = m[10], .skew_x = skew_x };
}
fn interpolateTransformMatrix(a: *const Value, b: *const Value, t: f64, out: *Value) void {
    const ma = valueMatrix(a);
    const mb = valueMatrix(b);
    const da = decomposeMatrix(ma);
    const db = decomposeMatrix(mb);
    var rotate_delta = db.rotate - da.rotate;
    if (rotate_delta != rotate_delta or rotate_delta > 1.0e15 or rotate_delta < -1.0e15) {
        rotate_delta = 0;
    } else {
        rotate_delta = @mod(rotate_delta + 180, 360);
        if (rotate_delta < 0) rotate_delta += 360;
        rotate_delta -= 180;
    }
    const tx = da.tx + (db.tx - da.tx) * t;
    const ty = da.ty + (db.ty - da.ty) * t;
    const rotate = (da.rotate + rotate_delta * t) * 3.141592653589793 / 180.0;
    const sx = da.sx + (db.sx - da.sx) * t;
    const sy = da.sy + (db.sy - da.sy) * t;
    const skew = tan((da.skew_x + (db.skew_x - da.skew_x) * t) * 3.141592653589793 / 180.0);
    const cs = cos(rotate);
    const sn = sin(rotate);
    var m: [16]f64 = undefined;
    for (0..16) |i| m[i] = ma[i] + (mb[i] - ma[i]) * t;
    m[0] = cs * sx;
    m[4] = sn * sx;
    m[1] = cs * skew * sy - sn * sy;
    m[5] = sn * skew * sy + cs * sy;
    m[3] = tx;
    m[7] = ty;
    out.* = zeroValue();
    out.type = 3;
    out.transform_len = 3;
    out.transform[0] = .{ .kind = 9, .v = .{ @floatCast(m[0]), @floatCast(m[1]), @floatCast(m[2]), @floatCast(m[3]), @floatCast(m[4]), @floatCast(m[5]) } };
    out.transform[1] = .{ .kind = 10, .v = .{ @floatCast(m[6]), @floatCast(m[7]), @floatCast(m[8]), @floatCast(m[9]), @floatCast(m[10]), @floatCast(m[11]) } };
    out.transform[2] = .{ .kind = 11, .v = .{ @floatCast(m[12]), @floatCast(m[13]), @floatCast(m[14]), @floatCast(m[15]), 0, 0 } };
}
export fn if_anim_composite_value(keyframes_list: ?[*]const Keyframes, animations: ?[*]const Animation, count: usize, prop: ?[*:0]const u8, time_s: f32, base: ?*const Value, out: ?*Value) callconv(.c) c_int {
    const kfs = keyframes_list orelse return abi.ERR_INVALID;
    const anims = animations orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var found = false;
    for (0..count) |i| {
        var value: Value = undefined;
        if (if_anim_value_at(&kfs[i], &anims[i], prop, time_s, base, &value) == abi.OK) {
            o.* = value;
            found = true;
        }
    }
    return if (found) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_anim_is_running(anim: ?*const Animation, time_s: f32) callconv(.c) bool {
    const a = anim orelse return false;
    if (a.play_state != 0) return false;
    var progress: f32 = 0;
    var active = false;
    if (if_anim_progress(a, time_s, &progress, &active) != abi.OK) return false;
    return active;
}
pub const RenderProps = extern struct {
    opacity: f32,
    color: u32,
    background_color: u32,
    has_background: bool,
    width: f32,
    height: f32,
    top: f32,
    left: f32,
    right: f32,
    bottom: f32,
    font_size: f32,
    border_radius: f32,
    z_index: c_int,
    visibility_hidden: bool,
    transform: [16]f32,
    has_transform: bool,
    changed_mask: u32,
};
fn renderBaseValue(prop: []const u8, base: *const RenderProps, out: *Value) void {
    out.* = zeroValue();
    if (eqCiSlice(prop, "opacity")) {
        out.type = 0;
        out.number = base.opacity;
    } else if (eqCiSlice(prop, "color")) {
        out.type = 2;
        out.color = base.color;
    } else if (eqCiSlice(prop, "background-color")) {
        out.type = 2;
        out.color = base.background_color;
    } else if (eqCiSlice(prop, "width")) {
        out.type = 1;
        out.number = base.width;
    } else if (eqCiSlice(prop, "height")) {
        out.type = 1;
        out.number = base.height;
    } else if (eqCiSlice(prop, "top")) {
        out.type = 1;
        out.number = base.top;
    } else if (eqCiSlice(prop, "left")) {
        out.type = 1;
        out.number = base.left;
    } else if (eqCiSlice(prop, "right")) {
        out.type = 1;
        out.number = base.right;
    } else if (eqCiSlice(prop, "bottom")) {
        out.type = 1;
        out.number = base.bottom;
    } else if (eqCiSlice(prop, "font-size")) {
        out.type = 1;
        out.number = base.font_size;
    } else if (eqCiSlice(prop, "border-radius")) {
        out.type = 1;
        out.number = base.border_radius;
    } else if (eqCiSlice(prop, "z-index")) {
        out.type = 0;
        out.number = @floatFromInt(base.z_index);
    } else if (eqCiSlice(prop, "visibility")) {
        out.type = 4;
        copyTo(&out.keyword, 32, if (base.visibility_hidden) "hidden" else "visible");
    } else if (eqCiSlice(prop, "transform")) {
        if (base.has_transform) {
            out.type = 3;
            out.transform_len = 3;
            out.transform[0] = .{ .kind = 9, .v = .{ base.transform[0], base.transform[1], base.transform[2], base.transform[3], base.transform[4], base.transform[5] } };
            out.transform[1] = .{ .kind = 10, .v = .{ base.transform[6], base.transform[7], base.transform[8], base.transform[9], base.transform[10], base.transform[11] } };
            out.transform[2] = .{ .kind = 11, .v = .{ base.transform[12], base.transform[13], base.transform[14], base.transform[15], 0, 0 } };
        } else {
            out.type = 4;
            copyTo(&out.keyword, 32, "none");
        }
    }
}
fn renderApplyValue(prop: []const u8, value: *const Value, out: *RenderProps) bool {
    if (eqCiSlice(prop, "opacity") and (value.type == 0 or value.type == 1)) {
        out.opacity = @max(0, @min(1, value.number));
        out.changed_mask |= 1;
        return true;
    }
    if (eqCiSlice(prop, "color") and value.type == 2) {
        out.color = value.color;
        out.changed_mask |= 2;
        return true;
    }
    if (eqCiSlice(prop, "background-color") and value.type == 2) {
        out.background_color = value.color;
        out.has_background = true;
        out.changed_mask |= 4;
        return true;
    }
    const lengths = [_]struct { name: []const u8, bit: u32 }{
        .{ .name = "width", .bit = 8 }, .{ .name = "height", .bit = 16 }, .{ .name = "top", .bit = 32 },
        .{ .name = "left", .bit = 64 }, .{ .name = "right", .bit = 128 }, .{ .name = "bottom", .bit = 256 },
        .{ .name = "font-size", .bit = 512 }, .{ .name = "border-radius", .bit = 1024 },
    };
    for (lengths) |e| {
        if (eqCiSlice(prop, e.name) and (value.type == 0 or value.type == 1)) {
            if (eqCiSlice(prop, "width")) out.width = value.number;
            if (eqCiSlice(prop, "height")) out.height = value.number;
            if (eqCiSlice(prop, "top")) out.top = value.number;
            if (eqCiSlice(prop, "left")) out.left = value.number;
            if (eqCiSlice(prop, "right")) out.right = value.number;
            if (eqCiSlice(prop, "bottom")) out.bottom = value.number;
            if (eqCiSlice(prop, "font-size")) out.font_size = value.number;
            if (eqCiSlice(prop, "border-radius")) out.border_radius = value.number;
            out.changed_mask |= e.bit;
            return true;
        }
    }
    if (eqCiSlice(prop, "z-index") and (value.type == 0 or value.type == 1)) {
        out.z_index = if (value.number != value.number) 0 else if (value.number >= 2147483647.0) 2147483647 else if (value.number <= -2147483648.0) -2147483648 else @intFromFloat(@round(value.number));
        out.changed_mask |= 2048;
        return true;
    }
    if (eqCiSlice(prop, "visibility") and value.type == 4) {
        out.visibility_hidden = eqCiSlice(sliceZ(&value.keyword), "hidden") or eqCiSlice(sliceZ(&value.keyword), "collapse");
        out.changed_mask |= 4096;
        return true;
    }
    if (eqCiSlice(prop, "transform")) {
        if (value.type == 3) {
            var matrix: [16]f32 = undefined;
            if (if_anim_transform_matrix(value, &matrix) == abi.OK) {
                out.transform = matrix;
                out.has_transform = true;
                out.changed_mask |= 8192;
                return true;
            }
        }
        if (value.type == 4 and eqCiSlice(sliceZ(&value.keyword), "none")) {
            out.has_transform = false;
            out.changed_mask |= 8192;
            return true;
        }
    }
    return false;
}
const render_props = [_][]const u8{
    "opacity", "color", "background-color", "width", "height", "top", "left", "right", "bottom",
    "font-size", "border-radius", "z-index", "visibility", "transform",
};
export fn if_anim_render_sample(css_text: ?[*:0]const u8, animation_text: ?[*:0]const u8, time_s: f32, base: ?*const RenderProps, out: ?*RenderProps, out_running: ?*bool) callconv(.c) c_int {
    const css = css_text orelse return abi.ERR_INVALID;
    const anim_text = animation_text orelse return abi.ERR_INVALID;
    const b = base orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = b.*;
    o.changed_mask = 0;
    if (out_running) |r| r.* = false;
    var specs: [16]Animation = undefined;
    var spec_len: usize = 0;
    const rc = if_anim_parse_animation_list(anim_text, &specs, 16, &spec_len);
    if (rc != abi.OK) return rc;
    var any_applied = false;
    for (0..spec_len) |si| {
        const spec = &specs[si];
        if (spec.name[0] == 0 or eqCiSlice(sliceZ(&spec.name), "none")) continue;
        var kf: Keyframes = undefined;
        _ = c.memset(&kf, 0, @sizeOf(Keyframes));
        if (if_anim_parse_keyframes(css, @ptrCast(&spec.name), &kf) != abi.OK) continue;
        if (out_running) |r| {
            if (if_anim_is_running(spec, time_s)) r.* = true;
        }
        for (render_props) |prop| {
            var prop_buf: [32]u8 = undefined;
            copyTo(&prop_buf, 32, prop);
            var base_value: Value = undefined;
            renderBaseValue(prop, b, &base_value);
            var value: Value = undefined;
            _ = c.memset(&value, 0, @sizeOf(Value));
            if (if_anim_value_at(&kf, spec, @ptrCast(&prop_buf), time_s, &base_value, &value) == abi.OK) {
                if (renderApplyValue(prop, &value, o)) any_applied = true;
            }
        }
    }
    return if (any_applied) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_transition_render_sample(transition_text: ?[*:0]const u8, from: ?*const RenderProps, to: ?*const RenderProps, elapsed_s: f32, out: ?*RenderProps) callconv(.c) c_int {
    const text = transition_text orelse return abi.ERR_INVALID;
    const f = from orelse return abi.ERR_INVALID;
    const t = to orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = t.*;
    o.changed_mask = 0;
    var transitions: [16]Transition = undefined;
    var count: usize = 0;
    const rc = if_anim_parse_transition_list(text, &transitions, 16, &count);
    if (rc != abi.OK) return rc;
    var any_applied = false;
    for (0..count) |ti| {
        const tr = &transitions[ti];
        const wanted = sliceZ(&tr.property);
        for (render_props) |prop| {
            if (!eqCiSlice(wanted, "all") and !eqCiSlice(wanted, prop)) continue;
            var from_value: Value = undefined;
            var to_value: Value = undefined;
            renderBaseValue(prop, f, &from_value);
            renderBaseValue(prop, t, &to_value);
            var value: Value = undefined;
            if (if_transition_value(tr, &from_value, &to_value, elapsed_s, &value) == abi.OK) {
                if (renderApplyValue(prop, &value, o)) any_applied = true;
            }
        }
    }
    return if (any_applied) abi.OK else abi.ERR_NOT_FOUND;
}
fn longhandPart(text: ?[*:0]const u8, index: usize, fallback: []const u8, out: *[1024]u8) []const u8 {
    const t = text orelse {
        copyTo(out, 1024, fallback);
        return sliceZ(out);
    };
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(t[0..c.strlen(t)], &parts);
    if (n == 0 or n > 16) {
        copyTo(out, 1024, fallback);
        return sliceZ(out);
    }
    copyTo(out, 1024, parts[index % n]);
    return sliceZ(out);
}
export fn if_anim_longhands(name: ?[*:0]const u8, duration: ?[*:0]const u8, delay: ?[*:0]const u8, timing: ?[*:0]const u8, iteration: ?[*:0]const u8, direction: ?[*:0]const u8, fill: ?[*:0]const u8, play_state: ?[*:0]const u8, out: ?[*]Animation, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const name_text = name orelse return abi.OK;
    var name_parts: [16][]const u8 = undefined;
    const count = splitTopLevel(name_text[0..c.strlen(name_text)], &name_parts);
    if (count > 16) return abi.ERR_INVALID;
    for (0..count) |i| {
        var spec: Animation = undefined;
        _ = c.memset(&spec, 0, @sizeOf(Animation));
        spec.timing = defaultTiming();
        spec.iteration_count = 1;
        copyTo(&spec.name, 64, name_parts[i]);
        var buf: [1024]u8 = undefined;
        var seconds: f64 = 0;
        if (parseTimeSlice(longhandPart(duration, i, "0s", &buf), &seconds)) spec.duration_s = @floatCast(@max(0, seconds));
        if (parseTimeSlice(longhandPart(delay, i, "0s", &buf), &seconds)) spec.delay_s = @floatCast(seconds);
        _ = parseTimingSlice(longhandPart(timing, i, "ease", &buf), &spec.timing);
        const iter_text = longhandPart(iteration, i, "1", &buf);
        if (eqCiSlice(iter_text, "infinite")) {
            spec.iteration_count = -1;
        } else {
            var num: f64 = 0;
            if (argNumber(iter_text, &num) and num >= 0) spec.iteration_count = @floatCast(num);
        }
        const dir_text = longhandPart(direction, i, "normal", &buf);
        spec.direction = if (eqCiSlice(dir_text, "reverse")) 1 else if (eqCiSlice(dir_text, "alternate")) 2 else if (eqCiSlice(dir_text, "alternate-reverse")) 3 else 0;
        const fill_text = longhandPart(fill, i, "none", &buf);
        spec.fill_mode = if (eqCiSlice(fill_text, "forwards")) 1 else if (eqCiSlice(fill_text, "backwards")) 2 else if (eqCiSlice(fill_text, "both")) 3 else 0;
        const play_text = longhandPart(play_state, i, "running", &buf);
        spec.play_state = if (eqCiSlice(play_text, "paused")) 1 else 0;
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i] = spec;
        }
    }
    len_ptr.* = count;
    return abi.OK;
}
export fn if_anim_parse_linear(s: ?[*:0]const u8, out: ?[*]LinearStop, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var stops: [64]LinearStop = undefined;
    var n: usize = 0;
    if (!parseLinearSlice(text[0..c.strlen(text)], &stops, &n)) return abi.ERR_PARSE;
    if (out) |arr| {
        if (n > cap) return abi.ERR_INVALID;
        for (0..n) |k| arr[k] = stops[k];
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_anim_eval_linear(stops: ?[*]const LinearStop, count: usize, progress: f32) callconv(.c) f32 {
    const list = stops orelse return progress;
    if (count == 0) return progress;
    return @floatCast(evalLinearStops(list[0..count], progress));
}
export fn if_transition_applies(transition: ?*const Transition, prop: ?[*:0]const u8) callconv(.c) bool {
    const tr = transition orelse return false;
    const name = prop orelse return false;
    const wanted = sliceZ(&tr.property);
    if (eqCiSlice(wanted, "none")) return false;
    if (eqCiSlice(wanted, "all")) return true;
    return eqCiSlice(wanted, name[0..c.strlen(name)]);
}
export fn if_anim_is_none(anim: ?*const Animation) callconv(.c) bool {
    const a = anim orelse return true;
    return a.name[0] == 0 or eqCiSlice(sliceZ(&a.name), "none");
}
export fn if_anim_parse_composition(s: ?[*:0]const u8, out: ?[*]c_int, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(text[0..c.strlen(text)], &parts);
    if (n == 0 or n > 16) return abi.ERR_PARSE;
    for (0..n) |i| {
        const v: c_int = if (eqCiSlice(parts[i], "replace")) 0 else if (eqCiSlice(parts[i], "add")) 1 else if (eqCiSlice(parts[i], "accumulate")) 2 else return abi.ERR_PARSE;
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i] = v;
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
fn addAnimValue(base: *const Value, value: *const Value, out: *Value) void {
    if ((base.type == 0 or base.type == 1) and (value.type == 0 or value.type == 1)) {
        out.* = zeroValue();
        out.type = if (base.type == 1 or value.type == 1) 1 else 0;
        out.number = base.number + value.number;
        return;
    }
    if (base.type == 2 and value.type == 2) {
        out.* = zeroValue();
        out.type = 2;
        var ch: [4]u32 = undefined;
        for (0..4) |i| {
            const shift: u5 = @intCast(24 - 8 * i);
            const sum = ((base.color >> shift) & 0xFF) + ((value.color >> shift) & 0xFF);
            ch[i] = if (sum > 255) 255 else sum;
        }
        out.color = (ch[0] << 24) | (ch[1] << 16) | (ch[2] << 8) | ch[3];
        return;
    }
    if (base.type == 3 and value.type == 3) {
        const bl: usize = @intCast(@max(0, @min(8, base.transform_len)));
        const vl: usize = @intCast(@max(0, @min(8, value.transform_len)));
        if (bl + vl <= 8) {
            out.* = zeroValue();
            out.type = 3;
            out.transform_len = @intCast(bl + vl);
            for (0..bl) |i| out.transform[i] = base.transform[i];
            for (0..vl) |i| out.transform[bl + i] = value.transform[i];
            return;
        }
        const ma = valueMatrix(base);
        const mb = valueMatrix(value);
        const m = matMul(ma, mb);
        out.* = zeroValue();
        out.type = 3;
        out.transform_len = 3;
        out.transform[0] = .{ .kind = 9, .v = .{ @floatCast(m[0]), @floatCast(m[1]), @floatCast(m[2]), @floatCast(m[3]), @floatCast(m[4]), @floatCast(m[5]) } };
        out.transform[1] = .{ .kind = 10, .v = .{ @floatCast(m[6]), @floatCast(m[7]), @floatCast(m[8]), @floatCast(m[9]), @floatCast(m[10]), @floatCast(m[11]) } };
        out.transform[2] = .{ .kind = 11, .v = .{ @floatCast(m[12]), @floatCast(m[13]), @floatCast(m[14]), @floatCast(m[15]), 0, 0 } };
        return;
    }
    if (base.type == 4 and eqCiSlice(sliceZ(&base.keyword), "none") and value.type == 3) {
        out.* = value.*;
        return;
    }
    out.* = value.*;
}
export fn if_anim_composite_value_ex(keyframes_list: ?[*]const Keyframes, animations: ?[*]const Animation, compositions: ?[*]const c_int, count: usize, prop: ?[*:0]const u8, time_s: f32, base: ?*const Value, out: ?*Value) callconv(.c) c_int {
    const kfs = keyframes_list orelse return abi.ERR_INVALID;
    const anims = animations orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var current: Value = zeroValue();
    var have_current = false;
    if (base) |bv| {
        current = bv.*;
        have_current = true;
    }
    var found = false;
    for (0..count) |i| {
        var value: Value = undefined;
        const sample_base: ?*const Value = if (base) |bv| bv else null;
        if (if_anim_value_at(&kfs[i], &anims[i], prop, time_s, sample_base, &value) != abi.OK) continue;
        const comp: c_int = if (compositions) |list| list[i] else 0;
        if (comp == 1 or comp == 2) {
            if (have_current) {
                var combined: Value = undefined;
                addAnimValue(&current, &value, &combined);
                current = combined;
            } else {
                current = value;
                have_current = true;
            }
        } else {
            current = value;
            have_current = true;
        }
        found = true;
    }
    if (!found) return abi.ERR_NOT_FOUND;
    o.* = current;
    return abi.OK;
}
export fn if_anim_parse_transition_ex(s: ?[*:0]const u8, out: ?*Transition, out_behavior: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var behavior: c_int = 0;
    if (!parseTransitionSliceEx(trimSlice(text[0..c.strlen(text)]), o, &behavior)) return abi.ERR_PARSE;
    if (out_behavior) |b| b.* = behavior;
    return abi.OK;
}
export fn if_transition_longhands(property: ?[*:0]const u8, duration: ?[*:0]const u8, delay: ?[*:0]const u8, timing: ?[*:0]const u8, behavior: ?[*:0]const u8, out: ?[*]Transition, out_behaviors: ?[*]c_int, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const prop_text = property orelse return abi.OK;
    var prop_parts: [16][]const u8 = undefined;
    const count = splitTopLevel(prop_text[0..c.strlen(prop_text)], &prop_parts);
    if (count > 16) return abi.ERR_INVALID;
    for (0..count) |i| {
        var spec: Transition = undefined;
        _ = c.memset(&spec, 0, @sizeOf(Transition));
        spec.timing = defaultTiming();
        var prop_buf: [64]u8 = undefined;
        @memset(&prop_buf, 0);
        const prop = prop_parts[i];
        if (prop.len >= 64) return abi.ERR_PARSE;
        for (prop, 0..) |ch, k| prop_buf[k] = lowerCh(ch);
        copyTo(&spec.property, 64, sliceZ(&prop_buf));
        var buf: [1024]u8 = undefined;
        var seconds: f64 = 0;
        if (parseTimeSlice(longhandPart(duration, i, "0s", &buf), &seconds)) spec.duration_s = @floatCast(@max(0, seconds));
        if (parseTimeSlice(longhandPart(delay, i, "0s", &buf), &seconds)) spec.delay_s = @floatCast(seconds);
        _ = parseTimingSlice(longhandPart(timing, i, "ease", &buf), &spec.timing);
        const beh_text = longhandPart(behavior, i, "normal", &buf);
        const beh: c_int = if (eqCiSlice(beh_text, "allow-discrete")) 1 else 0;
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i] = spec;
        }
        if (out_behaviors) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i] = beh;
        }
    }
    len_ptr.* = count;
    return abi.OK;
}
export fn if_anim_scroll_progress(scroll_top: f32, scroll_height: f32, client_height: f32) callconv(.c) f32 {
    const range: f64 = @as(f64, scroll_height) - client_height;
    if (range <= 0) return 0;
    return @floatCast(clamp01(@as(f64, scroll_top) / range));
}
export fn if_anim_view_progress(element_top: f32, element_height: f32, viewport_height: f32) callconv(.c) f32 {
    const total: f64 = @as(f64, viewport_height) + @max(0, element_height);
    if (total <= 0) return 0;
    return @floatCast(clamp01((@as(f64, viewport_height) - element_top) / total));
}
export fn if_anim_parse_animation_range(s: ?[*:0]const u8, out_start: ?*f32, out_end: ?*f32) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const os = out_start orelse return abi.ERR_INVALID;
    const oe = out_end orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "normal")) {
        os.* = 0;
        oe.* = 100;
        return abi.OK;
    }
    var toks: [8][]const u8 = undefined;
    const n = splitWsParen(whole, &toks, 8) orelse return abi.ERR_PARSE;
    const names = [_][]const u8{ "cover", "contain", "entry", "exit", "entry-crossing", "exit-crossing" };
    var pcts: [2]f64 = .{ 0, 100 };
    var npct: usize = 0;
    var idx: usize = 0;
    while (idx < n) {
        var is_name = false;
        for (names) |nm| if (eqCiSlice(toks[idx], nm)) {
            is_name = true;
        };
        if (is_name) {
            idx += 1;
            if (idx < n and toks[idx].len > 0 and toks[idx][toks[idx].len - 1] == '%') {
                var buf: [32]u8 = undefined;
                if (toks[idx].len >= buf.len) return abi.ERR_PARSE;
                @memcpy(buf[0..toks[idx].len], toks[idx]);
                buf[toks[idx].len] = 0;
                var p: [*]const u8 = &buf;
                var v: f64 = 0;
                if (!parseNumber(&p, &v)) return abi.ERR_PARSE;
                if (npct >= 2) return abi.ERR_PARSE;
                pcts[npct] = v;
                npct += 1;
                idx += 1;
            } else {
                if (npct >= 2) return abi.ERR_PARSE;
                pcts[npct] = if (npct == 0) 0 else 100;
                npct += 1;
            }
            continue;
        }
        if (toks[idx].len > 0 and toks[idx][toks[idx].len - 1] == '%') {
            var buf: [32]u8 = undefined;
            if (toks[idx].len >= buf.len) return abi.ERR_PARSE;
            @memcpy(buf[0..toks[idx].len], toks[idx]);
            buf[toks[idx].len] = 0;
            var p: [*]const u8 = &buf;
            var v: f64 = 0;
            if (!parseNumber(&p, &v)) return abi.ERR_PARSE;
            if (npct >= 2) return abi.ERR_PARSE;
            pcts[npct] = v;
            npct += 1;
            idx += 1;
            continue;
        }
        return abi.ERR_PARSE;
    }
    if (npct == 0) return abi.ERR_PARSE;
    os.* = @floatCast(pcts[0]);
    oe.* = @floatCast(if (npct > 1) pcts[1] else 100);
    return abi.OK;
}
export fn if_anim_range_progress(progress: f32, range_start_pct: f32, range_end_pct: f32) callconv(.c) f32 {
    const start: f64 = range_start_pct / 100;
    const end: f64 = range_end_pct / 100;
    if (end <= start) return if (progress >= end) 1 else 0;
    return @floatCast(clamp01((@as(f64, progress) - start) / (end - start)));
}

const CS_SRGB: c_int = 0;
const CS_SRGB_LINEAR: c_int = 1;
const CS_HSL: c_int = 2;
const CS_HWB: c_int = 3;
const CS_LAB: c_int = 4;
const CS_LCH: c_int = 5;
const CS_OKLAB: c_int = 6;
const CS_OKLCH: c_int = 7;
const CS_DISPLAY_P3: c_int = 8;
const CS_A98: c_int = 9;
const CS_PROPHOTO: c_int = 10;
const CS_REC2020: c_int = 11;
const CS_XYZ_D65: c_int = 12;
const CS_XYZ_D50: c_int = 13;
const ColorF = struct { space: c_int, c: [3]f64, alpha: f64 };
fn signPow(v: f64, e: f64) f64 {
    if (v == 0) return 0;
    const a = if (v < 0) -v else v;
    const r = pow(a, e);
    return if (v < 0) -r else r;
}
fn cbrtSigned(v: f64) f64 {
    return signPow(v, 1.0 / 3.0);
}
fn rgbDecode(space: c_int, v: f64) f64 {
    switch (space) {
        CS_SRGB, CS_DISPLAY_P3 => {
            const a = if (v < 0) -v else v;
            const r = if (a <= 0.04045) a / 12.92 else pow((a + 0.055) / 1.055, 2.4);
            return if (v < 0) -r else r;
        },
        CS_A98 => return signPow(v, 563.0 / 256.0),
        CS_PROPHOTO => {
            const a = if (v < 0) -v else v;
            const r = if (a < 16.0 / 512.0) a / 16.0 else pow(a, 1.8);
            return if (v < 0) -r else r;
        },
        CS_REC2020 => {
            const alpha = 1.09929682680944;
            const beta = 0.018053968510807;
            const a = if (v < 0) -v else v;
            const r = if (a < beta * 4.5) a / 4.5 else pow((a + alpha - 1) / alpha, 1.0 / 0.45);
            return if (v < 0) -r else r;
        },
        else => return v,
    }
}
fn rgbEncode(space: c_int, v: f64) f64 {
    switch (space) {
        CS_SRGB, CS_DISPLAY_P3 => {
            const a = if (v < 0) -v else v;
            const r = if (a <= 0.0031308) 12.92 * a else 1.055 * pow(a, 1.0 / 2.4) - 0.055;
            return if (v < 0) -r else r;
        },
        CS_A98 => return signPow(v, 256.0 / 563.0),
        CS_PROPHOTO => {
            const a = if (v < 0) -v else v;
            const r = if (a < 1.0 / 512.0) 16.0 * a else pow(a, 1.0 / 1.8);
            return if (v < 0) -r else r;
        },
        CS_REC2020 => {
            const alpha = 1.09929682680944;
            const beta = 0.018053968510807;
            const a = if (v < 0) -v else v;
            const r = if (a < beta) 4.5 * a else alpha * pow(a, 0.45) - (alpha - 1);
            return if (v < 0) -r else r;
        },
        else => return v,
    }
}
fn rgbToXyzMatrix(space: c_int) [9]f64 {
    return switch (space) {
        CS_DISPLAY_P3 => .{ 0.4865709, 0.2656677, 0.1982173, 0.2289746, 0.6917385, 0.0792869, 0, 0.0451134, 1.0439444 },
        CS_A98 => .{ 0.5766690, 0.1855582, 0.1882286, 0.2973450, 0.6273636, 0.0752915, 0.0270314, 0.0706889, 0.9913375 },
        CS_PROPHOTO => .{ 0.7977605, 0.1351858, 0.0313493, 0.2880711, 0.7118432, 0.0000857, 0, 0, 0.8251046 },
        CS_REC2020 => .{ 0.6369580, 0.1446169, 0.1688810, 0.2627002, 0.6779981, 0.0593017, 0, 0.0280727, 1.0609851 },
        else => .{ 0.4123908, 0.3575843, 0.1804808, 0.2126390, 0.7151687, 0.0721923, 0.0193308, 0.1191948, 0.9505322 },
    };
}
fn xyzToRgbMatrix(space: c_int) [9]f64 {
    return switch (space) {
        CS_DISPLAY_P3 => .{ 2.4934969, -0.9313836, -0.4027108, -0.8294890, 1.7626641, 0.0236247, 0.0358458, -0.0761724, 0.9568845 },
        CS_A98 => .{ 2.0415879, -0.5650070, -0.3447314, -0.9692436, 1.8759675, 0.0415551, 0.0134443, -0.1183624, 1.0151750 },
        CS_PROPHOTO => .{ 1.3457990, -0.2555801, -0.0511063, -0.5446225, 1.5082327, 0.0205360, 0, 0, 1.2119675 },
        CS_REC2020 => .{ 1.7166512, -0.3556708, -0.2533663, -0.6666844, 1.6164812, 0.0157685, 0.0176399, -0.0427706, 0.9421031 },
        else => .{ 3.2409699, -1.5373832, -0.4986108, -0.9692436, 1.8759675, 0.0415551, 0.0556301, -0.2039770, 1.0569715 },
    };
}
fn applyMat(m: [9]f64, v: [3]f64) [3]f64 {
    return .{
        m[0] * v[0] + m[1] * v[1] + m[2] * v[2],
        m[3] * v[0] + m[4] * v[1] + m[5] * v[2],
        m[6] * v[0] + m[7] * v[1] + m[8] * v[2],
    };
}
fn xyzD50ToD65(v: [3]f64) [3]f64 {
    return applyMat(.{ 0.9555766, -0.0230393, 0.0631636, -0.0282895, 1.0099416, 0.0210077, 0.0122982, -0.0204830, 1.3299098 }, v);
}
fn xyzD65ToD50(v: [3]f64) [3]f64 {
    return applyMat(.{ 1.0478112, 0.0228866, -0.0501270, 0.0295424, 0.9904844, -0.0170491, -0.0092345, 0.0150436, 0.7521316 }, v);
}
fn labToXyzD50(l: f64, a: f64, b: f64) [3]f64 {
    const fy = (l + 16) / 116;
    const fx = fy + a / 500;
    const fz = fy - b / 200;
    const eps = 216.0 / 24389.0;
    const kappa = 24389.0 / 27.0;
    const xr = if (fx * fx * fx > eps) fx * fx * fx else (116 * fx - 16) / kappa;
    const yr = if (l > kappa * eps) fy * fy * fy else l / kappa;
    const zr = if (fz * fz * fz > eps) fz * fz * fz else (116 * fz - 16) / kappa;
    return .{ xr * 0.96422, yr, zr * 0.82521 };
}
fn xyzD50ToLab(v: [3]f64) [3]f64 {
    const eps = 216.0 / 24389.0;
    const kappa = 24389.0 / 27.0;
    const f = struct {
        fn g(t: f64) f64 {
            return if (t > eps) cbrtSigned(t) else (kappa * t + 16) / 116;
        }
    }.g;
    const fx = f(v[0] / 0.96422);
    const fy = f(v[1]);
    const fz = f(v[2] / 0.82521);
    return .{ 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz) };
}
fn linearSrgbToOklab(r: f64, g: f64, b: f64) [3]f64 {
    const l = cbrtSigned(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = cbrtSigned(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const s = cbrtSigned(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return .{
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    };
}
fn oklabToLinearSrgb(l: f64, a: f64, b: f64) [3]f64 {
    const l_ = l + 0.3963377774 * a + 0.2158037573 * b;
    const m_ = l - 0.1055613458 * a - 0.0638541728 * b;
    const s_ = l - 0.0894841775 * a - 1.2914855480 * b;
    const ll = l_ * l_ * l_;
    const mm = m_ * m_ * m_;
    const ss = s_ * s_ * s_;
    return .{
        4.0767416621 * ll - 3.3077115913 * mm + 0.2309699292 * ss,
        -1.2684380046 * ll + 2.6097574011 * mm - 0.3413193965 * ss,
        -0.0041960863 * ll - 0.7034186147 * mm + 1.7076147010 * ss,
    };
}
fn srgbToHsl(r_in: f64, g_in: f64, b_in: f64) [3]f64 {
    const r = if (!(r_in > 0)) 0 else if (r_in > 1) 1 else r_in;
    const g = if (!(g_in > 0)) 0 else if (g_in > 1) 1 else g_in;
    const b = if (!(b_in > 0)) 0 else if (b_in > 1) 1 else b_in;
    const mx = @max(r, @max(g, b));
    const mn = @min(r, @min(g, b));
    const l = (mx + mn) / 2;
    const d = mx - mn;
    if (d == 0) return .{ 0, 0, l };
    const s = if (l == 0 or l == 1) 0 else d / (1 - fabs(2 * l - 1));
    var h: f64 = 0;
    if (mx == r) {
        h = 60 * @mod((g - b) / d, 6);
    } else if (mx == g) {
        h = 60 * ((b - r) / d + 2);
    } else {
        h = 60 * ((r - g) / d + 4);
    }
    if (h < 0) h += 360;
    return .{ h, s, l };
}
fn hslToSrgbComps(h_deg: f64, sat_in: f64, light_in: f64) [3]f64 {
    const sat = if (!(sat_in > 0)) 0 else if (sat_in > 1) 1 else sat_in;
    const light = if (!(light_in > 0)) 0 else if (light_in > 1) 1 else light_in;
    var h: f64 = if (h_deg != h_deg or h_deg > 1.0e15 or h_deg < -1.0e15) 0 else @mod(h_deg, 360);
    if (h < 0) h += 360;
    const c_ = (1 - fabs(2 * light - 1)) * sat;
    const x = c_ * (1 - fabs(@mod(h / 60, 2) - 1));
    const m = light - c_ / 2;
    var rgb: [3]f64 = .{ 0, 0, 0 };
    if (h < 60) {
        rgb = .{ c_, x, 0 };
    } else if (h < 120) {
        rgb = .{ x, c_, 0 };
    } else if (h < 180) {
        rgb = .{ 0, c_, x };
    } else if (h < 240) {
        rgb = .{ 0, x, c_ };
    } else if (h < 300) {
        rgb = .{ x, 0, c_ };
    } else {
        rgb = .{ c_, 0, x };
    }
    return .{ rgb[0] + m, rgb[1] + m, rgb[2] + m };
}
fn colorToXyzD65(cf: ColorF) [3]f64 {
    switch (cf.space) {
        CS_XYZ_D65 => return cf.c,
        CS_XYZ_D50 => return xyzD50ToD65(cf.c),
        CS_LAB => return xyzD50ToD65(labToXyzD50(cf.c[0], cf.c[1], cf.c[2])),
        CS_LCH => {
            const hue = cf.c[2] * 3.141592653589793 / 180;
            return xyzD50ToD65(labToXyzD50(cf.c[0], cf.c[1] * cos(hue), cf.c[1] * sin(hue)));
        },
        CS_OKLAB, CS_OKLCH => {
            var lab = cf.c;
            if (cf.space == CS_OKLCH) {
                const hue = cf.c[2] * 3.141592653589793 / 180;
                lab = .{ cf.c[0], cf.c[1] * cos(hue), cf.c[1] * sin(hue) };
            }
            const lin = oklabToLinearSrgb(lab[0], lab[1], lab[2]);
            return applyMat(rgbToXyzMatrix(CS_SRGB), lin);
        },
        CS_HSL, CS_HWB => {
            var rgb: [3]f64 = undefined;
            if (cf.space == CS_HSL) {
                rgb = hslToSrgbComps(cf.c[0], cf.c[1], cf.c[2]);
            } else {
                const w = cf.c[1];
                const bl = cf.c[2];
                if (w + bl >= 1) {
                    const gray = w / (w + bl);
                    rgb = .{ gray, gray, gray };
                } else {
                    const base = hslToSrgbComps(cf.c[0], 1, 0.5);
                    const f = 1 - w - bl;
                    rgb = .{ base[0] * f + w, base[1] * f + w, base[2] * f + w };
                }
            }
            const lin = [3]f64{ rgbDecode(CS_SRGB, rgb[0]), rgbDecode(CS_SRGB, rgb[1]), rgbDecode(CS_SRGB, rgb[2]) };
            return applyMat(rgbToXyzMatrix(CS_SRGB), lin);
        },
        CS_SRGB_LINEAR => return applyMat(rgbToXyzMatrix(CS_SRGB), cf.c),
        CS_PROPHOTO => {
            const lin = [3]f64{ rgbDecode(cf.space, cf.c[0]), rgbDecode(cf.space, cf.c[1]), rgbDecode(cf.space, cf.c[2]) };
            return xyzD50ToD65(applyMat(rgbToXyzMatrix(cf.space), lin));
        },
        else => {
            const lin = [3]f64{ rgbDecode(cf.space, cf.c[0]), rgbDecode(cf.space, cf.c[1]), rgbDecode(cf.space, cf.c[2]) };
            return applyMat(rgbToXyzMatrix(cf.space), lin);
        },
    }
}
fn xyzD65ToColor(space: c_int, xyz: [3]f64, alpha: f64) ColorF {
    switch (space) {
        CS_XYZ_D65 => return .{ .space = space, .c = xyz, .alpha = alpha },
        CS_XYZ_D50 => return .{ .space = space, .c = xyzD65ToD50(xyz), .alpha = alpha },
        CS_LAB => return .{ .space = space, .c = xyzD50ToLab(xyzD65ToD50(xyz)), .alpha = alpha },
        CS_LCH => {
            const lab = xyzD50ToLab(xyzD65ToD50(xyz));
            var hue = atan2(lab[2], lab[1]) * 180 / 3.141592653589793;
            if (hue < 0) hue += 360;
            const chroma = pow(lab[1] * lab[1] + lab[2] * lab[2], 0.5);
            return .{ .space = space, .c = .{ lab[0], chroma, hue }, .alpha = alpha };
        },
        CS_OKLAB, CS_OKLCH => {
            const lin = applyMat(xyzToRgbMatrix(CS_SRGB), xyz);
            const lab = linearSrgbToOklab(lin[0], lin[1], lin[2]);
            if (space == CS_OKLAB) return .{ .space = space, .c = lab, .alpha = alpha };
            var hue = atan2(lab[2], lab[1]) * 180 / 3.141592653589793;
            if (hue < 0) hue += 360;
            const chroma = pow(lab[1] * lab[1] + lab[2] * lab[2], 0.5);
            return .{ .space = space, .c = .{ lab[0], chroma, hue }, .alpha = alpha };
        },
        CS_HSL, CS_HWB => {
            const lin = applyMat(xyzToRgbMatrix(CS_SRGB), xyz);
            const rgb = [3]f64{ rgbEncode(CS_SRGB, lin[0]), rgbEncode(CS_SRGB, lin[1]), rgbEncode(CS_SRGB, lin[2]) };
            const hsl = srgbToHsl(rgb[0], rgb[1], rgb[2]);
            if (space == CS_HSL) return .{ .space = space, .c = hsl, .alpha = alpha };
            const w = @min(rgb[0], @min(rgb[1], rgb[2]));
            const bl = 1 - @max(rgb[0], @max(rgb[1], rgb[2]));
            return .{ .space = space, .c = .{ hsl[0], w, bl }, .alpha = alpha };
        },
        CS_SRGB_LINEAR => return .{ .space = space, .c = applyMat(xyzToRgbMatrix(CS_SRGB), xyz), .alpha = alpha },
        CS_PROPHOTO => {
            const lin = applyMat(xyzToRgbMatrix(space), xyzD65ToD50(xyz));
            return .{ .space = space, .c = .{ rgbEncode(space, lin[0]), rgbEncode(space, lin[1]), rgbEncode(space, lin[2]) }, .alpha = alpha };
        },
        else => {
            const lin = applyMat(xyzToRgbMatrix(space), xyz);
            return .{ .space = space, .c = .{ rgbEncode(space, lin[0]), rgbEncode(space, lin[1]), rgbEncode(space, lin[2]) }, .alpha = alpha };
        },
    }
}
fn colorConvert(cf: ColorF, space: c_int) ColorF {
    if (cf.space == space) return cf;
    return xyzD65ToColor(space, colorToXyzD65(cf), cf.alpha);
}
fn colorSpaceHasGamut(space: c_int) bool {
    return switch (space) {
        CS_SRGB, CS_SRGB_LINEAR, CS_HSL, CS_HWB, CS_DISPLAY_P3, CS_A98, CS_PROPHOTO, CS_REC2020 => true,
        else => false,
    };
}
fn colorInGamut(cf: ColorF, dest: c_int) bool {
    if (!colorSpaceHasGamut(dest)) return true;
    const d = colorConvert(cf, dest);
    const eps = 0.0000001;
    if (dest == CS_HSL) return d.c[1] >= -eps and d.c[1] <= 1 + eps and d.c[2] >= -eps and d.c[2] <= 1 + eps;
    if (dest == CS_HWB) return d.c[1] >= -eps and d.c[2] >= -eps and d.c[1] + d.c[2] <= 1 + eps;
    for (d.c) |v| {
        if (v != v or v < -eps or v > 1 + eps) return false;
    }
    return true;
}
fn clipColor(cf: ColorF, dest: c_int) ColorF {
    var d = colorConvert(cf, dest);
    if (dest == CS_HSL) {
        d.c[1] = clamp01(d.c[1]);
        d.c[2] = clamp01(d.c[2]);
        return d;
    }
    if (dest == CS_HWB) {
        d.c[1] = clamp01(d.c[1]);
        d.c[2] = clamp01(d.c[2]);
        if (d.c[1] + d.c[2] > 1) {
            const sum = d.c[1] + d.c[2];
            d.c[1] /= sum;
            d.c[2] /= sum;
        }
        return d;
    }
    for (0..3) |i| d.c[i] = clamp01(d.c[i]);
    return d;
}
fn deltaEOK(a: ColorF, b: ColorF) f64 {
    const la = colorConvert(a, CS_OKLAB);
    const lb = colorConvert(b, CS_OKLAB);
    const dl = la.c[0] - lb.c[0];
    const da = la.c[1] - lb.c[1];
    const db = la.c[2] - lb.c[2];
    return pow(dl * dl + da * da + db * db, 0.5);
}
fn gamutMapColor(cf: ColorF, dest: c_int) ColorF {
    if (!colorSpaceHasGamut(dest)) return colorConvert(cf, dest);
    var origin = colorConvert(cf, CS_OKLCH);
    if (origin.c[1] < 0) origin.c[1] = 0;
    if (origin.c[0] >= 1) return colorConvert(.{ .space = CS_SRGB, .c = .{ 1, 1, 1 }, .alpha = cf.alpha }, dest);
    if (origin.c[0] <= 0) return colorConvert(.{ .space = CS_SRGB, .c = .{ 0, 0, 0 }, .alpha = cf.alpha }, dest);
    if (colorInGamut(origin, dest)) return colorConvert(origin, dest);
    const jnd: f64 = 0.02;
    const epsilon: f64 = 0.0001;
    var min_c: f64 = 0;
    var max_c: f64 = origin.c[1];
    var min_in_gamut = true;
    var clipped = clipColor(origin, dest);
    var guard: usize = 0;
    while (max_c - min_c > epsilon and guard < 64) : (guard += 1) {
        const chroma = (min_c + max_c) / 2;
        var current = origin;
        current.c[1] = chroma;
        if (min_in_gamut and colorInGamut(current, dest)) {
            min_c = chroma;
            continue;
        }
        clipped = clipColor(current, dest);
        const e = deltaEOK(clipped, current);
        if (e < jnd) {
            if (jnd - e < epsilon) return clipped;
            min_in_gamut = false;
            min_c = chroma;
        } else {
            max_c = chroma;
        }
    }
    return clipped;
}
fn colorFToSrgb(cf: ColorF) u32 {
    const srgb = gamutMapColor(cf, CS_SRGB);
    return packRgb(srgb.c[0], srgb.c[1], srgb.c[2], srgb.alpha);
}
fn hueIndex(space: c_int) i32 {
    return switch (space) {
        CS_HSL, CS_HWB => 0,
        CS_LCH, CS_OKLCH => 2,
        else => -1,
    };
}
fn huePowerless(cf: ColorF) bool {
    return switch (cf.space) {
        CS_HSL => cf.c[1] <= 0.0000001,
        CS_HWB => cf.c[1] + cf.c[2] >= 1 - 0.0000001,
        CS_LCH => cf.c[1] <= 0.01,
        CS_OKLCH => cf.c[1] <= 0.0001,
        else => false,
    };
}
fn adjustHue(h1: f64, h2: f64, method: c_int, out1: *f64, out2: *f64) void {
    var a = h1;
    var b = h2;
    switch (method) {
        1 => {
            if (b - a > 0 and b - a < 180) {
                a += 360;
            } else if (a - b > 0 and a - b < 180) {
                b += 360;
            }
        },
        2 => {
            if (b < a) b += 360;
        },
        3 => {
            if (a < b) a += 360;
        },
        else => {
            if (b - a > 180) {
                a += 360;
            } else if (a - b > 180) {
                b += 360;
            }
        },
    }
    out1.* = a;
    out2.* = b;
}
fn interpolateColorF(a_in: ColorF, b_in: ColorF, t: f64, space: c_int, hue_method: c_int) u32 {
    var a = colorConvert(a_in, space);
    var b = colorConvert(b_in, space);
    const hi = hueIndex(space);
    if (hi >= 0) {
        const idx: usize = @intCast(hi);
        if (huePowerless(a) and !huePowerless(b)) a.c[idx] = b.c[idx];
        if (huePowerless(b) and !huePowerless(a)) b.c[idx] = a.c[idx];
        var ha: f64 = 0;
        var hb: f64 = 0;
        adjustHue(a.c[idx], b.c[idx], hue_method, &ha, &hb);
        a.c[idx] = ha;
        b.c[idx] = hb;
    }
    const out_alpha = a.alpha + (b.alpha - a.alpha) * t;
    var comps: [3]f64 = undefined;
    for (0..3) |i| {
        if (hi >= 0 and i == @as(usize, @intCast(hi))) {
            comps[i] = a.c[i] + (b.c[i] - a.c[i]) * t;
        } else {
            const pa = a.c[i] * a.alpha;
            const pb = b.c[i] * b.alpha;
            const pm = pa + (pb - pa) * t;
            comps[i] = if (out_alpha > 0.000001) pm / out_alpha else 0;
        }
    }
    return colorFToSrgb(.{ .space = space, .c = comps, .alpha = out_alpha });
}
fn rgbaToColorF(rgba: u32) ColorF {
    return .{
        .space = CS_SRGB,
        .c = .{
            @as(f64, @floatFromInt((rgba >> 24) & 0xFF)) / 255,
            @as(f64, @floatFromInt((rgba >> 16) & 0xFF)) / 255,
            @as(f64, @floatFromInt((rgba >> 8) & 0xFF)) / 255,
        },
        .alpha = @as(f64, @floatFromInt(rgba & 0xFF)) / 255,
    };
}
fn spaceFromName(name: []const u8) ?c_int {
    const table = [_]struct { name: []const u8, space: c_int }{
        .{ .name = "srgb", .space = CS_SRGB },
        .{ .name = "srgb-linear", .space = CS_SRGB_LINEAR },
        .{ .name = "hsl", .space = CS_HSL },
        .{ .name = "hwb", .space = CS_HWB },
        .{ .name = "lab", .space = CS_LAB },
        .{ .name = "lch", .space = CS_LCH },
        .{ .name = "oklab", .space = CS_OKLAB },
        .{ .name = "oklch", .space = CS_OKLCH },
        .{ .name = "display-p3", .space = CS_DISPLAY_P3 },
        .{ .name = "a98-rgb", .space = CS_A98 },
        .{ .name = "prophoto-rgb", .space = CS_PROPHOTO },
        .{ .name = "rec2020", .space = CS_REC2020 },
        .{ .name = "xyz", .space = CS_XYZ_D65 },
        .{ .name = "xyz-d65", .space = CS_XYZ_D65 },
        .{ .name = "xyz-d50", .space = CS_XYZ_D50 },
    };
    for (table) |e| if (eqCiSlice(name, e.name)) return e.space;
    return null;
}
export fn if_anim_parse_color_space(s: ?[*:0]const u8, out_space: ?*c_int, out_hue_method: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var toks: [6][]const u8 = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i < whole.len) {
        while (i < whole.len and isSpace(whole[i])) i += 1;
        if (i >= whole.len) break;
        const start = i;
        while (i < whole.len and !isSpace(whole[i])) i += 1;
        if (n >= 6) return abi.ERR_PARSE;
        toks[n] = whole[start..i];
        n += 1;
    }
    var idx: usize = 0;
    if (idx < n and eqCiSlice(toks[idx], "in")) idx += 1;
    if (idx >= n) return abi.ERR_PARSE;
    const space = spaceFromName(toks[idx]) orelse return abi.ERR_PARSE;
    idx += 1;
    var hue: c_int = 0;
    if (idx < n) {
        if (idx + 1 >= n or !eqCiSlice(toks[idx + 1], "hue")) return abi.ERR_PARSE;
        if (eqCiSlice(toks[idx], "shorter")) {
            hue = 0;
        } else if (eqCiSlice(toks[idx], "longer")) {
            hue = 1;
        } else if (eqCiSlice(toks[idx], "increasing")) {
            hue = 2;
        } else if (eqCiSlice(toks[idx], "decreasing")) {
            hue = 3;
        } else return abi.ERR_PARSE;
        idx += 2;
    }
    if (idx != n) return abi.ERR_PARSE;
    if (out_space) |o| o.* = space;
    if (out_hue_method) |o| o.* = hue;
    return abi.OK;
}
export fn if_anim_lerp_color_space(a: u32, b: u32, t: f32, space: c_int, hue_method: c_int) callconv(.c) u32 {
    if (space < 0 or space > CS_XYZ_D50) return lerpColor(a, b, t);
    return interpolateColorF(rgbaToColorF(a), rgbaToColorF(b), t, space, hue_method);
}
export fn if_anim_color_to_space(rgba: u32, space: c_int, out: ?[*]f32) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (space < 0 or space > CS_XYZ_D50) return abi.ERR_INVALID;
    const cf = colorConvert(rgbaToColorF(rgba), space);
    o[0] = @floatCast(cf.c[0]);
    o[1] = @floatCast(cf.c[1]);
    o[2] = @floatCast(cf.c[2]);
    o[3] = @floatCast(cf.alpha);
    return abi.OK;
}
fn parseColorComponents(s_in: []const u8, out: *ColorF) bool {
    const s = trimSlice(s_in);
    const open = blk: {
        for (s, 0..) |ch, i| if (ch == '(') break :blk i;
        break :blk s.len;
    };
    if (open >= s.len or s[s.len - 1] != ')') {
        var rgba: u32 = 0;
        if (!parseColorSlice(s, &rgba)) return false;
        out.* = rgbaToColorF(rgba);
        return true;
    }
    const fname = trimSlice(s[0..open]);
    if (eqCiSlice(fname, "rgb") or eqCiSlice(fname, "rgba")) {
        var rgba: u32 = 0;
        if (!parseColorSlice(s, &rgba)) return false;
        out.* = rgbaToColorF(rgba);
        return true;
    }
    const inner = s[open + 1 .. s.len - 1];
    var parts: ColorParts = undefined;
    if (!parseColorParts(inner, &parts)) return false;
    const v = parts.vals;
    const pct = parts.pct;
    if (eqCiSlice(fname, "hsl") or eqCiSlice(fname, "hsla")) {
        const alpha = if (parts.n >= 4) clamp01(if (pct[3]) v[3] / 100 else v[3]) else parts.alpha;
        out.* = .{ .space = CS_HSL, .c = .{ v[0], clamp01(if (pct[1]) v[1] / 100 else v[1]), clamp01(if (pct[2]) v[2] / 100 else v[2]) }, .alpha = alpha };
        return true;
    }
    if (eqCiSlice(fname, "hwb")) {
        out.* = .{ .space = CS_HWB, .c = .{ v[0], clamp01(if (pct[1]) v[1] / 100 else v[1]), clamp01(if (pct[2]) v[2] / 100 else v[2]) }, .alpha = parts.alpha };
        return true;
    }
    if (eqCiSlice(fname, "lab")) {
        out.* = .{ .space = CS_LAB, .c = .{ @min(100, @max(0, v[0])), if (pct[1]) v[1] * 125 / 100 else v[1], if (pct[2]) v[2] * 125 / 100 else v[2] }, .alpha = parts.alpha };
        return true;
    }
    if (eqCiSlice(fname, "lch")) {
        out.* = .{ .space = CS_LCH, .c = .{ @min(100, @max(0, v[0])), @max(0, if (pct[1]) v[1] * 150 / 100 else v[1]), v[2] }, .alpha = parts.alpha };
        return true;
    }
    if (eqCiSlice(fname, "oklab")) {
        out.* = .{ .space = CS_OKLAB, .c = .{ clamp01(if (pct[0]) v[0] / 100 else v[0]), if (pct[1]) v[1] * 0.4 / 100 else v[1], if (pct[2]) v[2] * 0.4 / 100 else v[2] }, .alpha = parts.alpha };
        return true;
    }
    if (eqCiSlice(fname, "oklch")) {
        out.* = .{ .space = CS_OKLCH, .c = .{ clamp01(if (pct[0]) v[0] / 100 else v[0]), @max(0, if (pct[1]) v[1] * 0.4 / 100 else v[1]), v[2] }, .alpha = parts.alpha };
        return true;
    }
    if (eqCiSlice(fname, "color")) {
        if (!parts.has_space) return false;
        const space = spaceFromName(sliceZ(&parts.space)) orelse return false;
        var comps: [3]f64 = undefined;
        for (0..3) |k| comps[k] = if (pct[k]) v[k] / 100 else v[k];
        out.* = .{ .space = space, .c = comps, .alpha = parts.alpha };
        return true;
    }
    return false;
}
export fn if_anim_convert_color_css(s: ?[*:0]const u8, space: c_int, out: ?[*]f32) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (space < 0 or space > CS_XYZ_D50) return abi.ERR_INVALID;
    var cf: ColorF = undefined;
    if (!parseColorComponents(text[0..c.strlen(text)], &cf)) return abi.ERR_PARSE;
    const converted = colorConvert(cf, space);
    o[0] = @floatCast(converted.c[0]);
    o[1] = @floatCast(converted.c[1]);
    o[2] = @floatCast(converted.c[2]);
    o[3] = @floatCast(converted.alpha);
    return abi.OK;
}
export fn if_anim_interpolate_color_css(a_css: ?[*:0]const u8, b_css: ?[*:0]const u8, method_css: ?[*:0]const u8, t: f32, out_rgba: ?*u32) callconv(.c) c_int {
    const a_text = a_css orelse return abi.ERR_INVALID;
    const b_text = b_css orelse return abi.ERR_INVALID;
    const out = out_rgba orelse return abi.ERR_INVALID;
    var a: ColorF = undefined;
    var b: ColorF = undefined;
    if (!parseColorComponents(a_text[0..c.strlen(a_text)], &a)) return abi.ERR_PARSE;
    if (!parseColorComponents(b_text[0..c.strlen(b_text)], &b)) return abi.ERR_PARSE;
    var space: c_int = CS_OKLAB;
    var hue: c_int = 0;
    if (method_css) |method| {
        const rc = if_anim_parse_color_space(method, &space, &hue);
        if (rc != abi.OK) return rc;
    } else if (a.space == b.space and a.space != CS_SRGB) {
        space = a.space;
    }
    out.* = interpolateColorF(a, b, t, space, hue);
    return abi.OK;
}
export fn if_anim_interpolate_ex(a: ?*const Value, b: ?*const Value, t: f32, space: c_int, hue_method: c_int, out: ?*Value) callconv(.c) c_int {
    const av = a orelse return abi.ERR_INVALID;
    const bv = b orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (av.type == 2 and bv.type == 2 and space >= 0 and space <= CS_XYZ_D50) {
        o.* = zeroValue();
        o.type = 2;
        o.color = interpolateColorF(rgbaToColorF(av.color), rgbaToColorF(bv.color), t, space, hue_method);
        return abi.OK;
    }
    interpolate(av, bv, t, o);
    return abi.OK;
}

var g_anim_viewport_w: f64 = 0;
var g_anim_viewport_h: f64 = 0;
var g_anim_font_size: f64 = 16;
var g_anim_root_font_size: f64 = 16;
var g_anim_basis_gen: u64 = 1;
fn animBasisBump() void { g_anim_basis_gen +%= 1; if (g_anim_basis_gen == 0) g_anim_basis_gen = 1; }
export fn if_anim_set_viewport(w: f32, h: f32) callconv(.c) void {
    const nw: f64 = if (w >= 0 and w < 1.0e9) w else 0;
    const nh: f64 = if (h >= 0 and h < 1.0e9) h else 0;
    if (nw != g_anim_viewport_w or nh != g_anim_viewport_h) animBasisBump();
    g_anim_viewport_w = nw;
    g_anim_viewport_h = nh;
}
export fn if_anim_set_font_sizes(font_size: f32, root_font_size: f32) callconv(.c) void {
    if (font_size > 0 and font_size < 100000 and font_size != g_anim_font_size) { g_anim_font_size = font_size; animBasisBump(); }
    if (root_font_size > 0 and root_font_size < 100000 and root_font_size != g_anim_root_font_size) { g_anim_root_font_size = root_font_size; animBasisBump(); }
}
const RangeName = struct {
    const cover: c_int = 0;
    const contain: c_int = 1;
    const entry: c_int = 2;
    const exit: c_int = 3;
    const entry_crossing: c_int = 4;
    const exit_crossing: c_int = 5;
    const normal: c_int = 6;
};
const AnimRange = extern struct {
    start_name: c_int,
    start_pct: f32,
    start_offset: f32,
    end_name: c_int,
    end_pct: f32,
    end_offset: f32,
};
const AnimRangeEx = extern struct {
    start_name: c_int,
    start_kind: c_int,
    start_pct: [3]f32,
    start_px: [3]f32,
    end_name: c_int,
    end_kind: c_int,
    end_pct: [3]f32,
    end_px: [3]f32,
};
const ViewGeom = extern struct {
    scroll_offset: f32,
    scrollport_size: f32,
    subject_start: f32,
    subject_size: f32,
    inset_start: f32,
    inset_end: f32,
};
const AnimTimeline = extern struct {
    kind: c_int,
    axis: c_int,
    scroller: c_int,
    inset_start_pct: f32,
    inset_start_px: f32,
    inset_end_pct: f32,
    inset_end_px: f32,
    name: [64]u8,
};
fn rangeNameFromWord(word: []const u8) ?c_int {
    if (eqCiSlice(word, "cover")) return RangeName.cover;
    if (eqCiSlice(word, "contain")) return RangeName.contain;
    if (eqCiSlice(word, "entry")) return RangeName.entry;
    if (eqCiSlice(word, "exit")) return RangeName.exit;
    if (eqCiSlice(word, "entry-crossing")) return RangeName.entry_crossing;
    if (eqCiSlice(word, "exit-crossing")) return RangeName.exit_crossing;
    if (eqCiSlice(word, "normal")) return RangeName.normal;
    return null;
}
fn parsePctOrPxTerm(tok: []const u8, pct: *f64, px: *f64) bool {
    var buf: [96]u8 = undefined;
    if (tok.len == 0 or tok.len >= buf.len) return false;
    @memcpy(buf[0..tok.len], tok);
    buf[tok.len] = 0;
    var p: [*]const u8 = &buf;
    var v: f64 = 0;
    if (!parseNumber(&p, &v)) return false;
    const rest = sliceZ(p);
    if (eqCiSlice(rest, "%")) {
        pct.* = v;
        px.* = 0;
        return true;
    }
    if (eqCiSlice(rest, "px") or rest.len == 0) {
        pct.* = 0;
        px.* = v;
        return true;
    }
    const factor: f64 = if (eqCiSlice(rest, "em")) g_anim_font_size else if (eqCiSlice(rest, "rem")) g_anim_root_font_size else if (eqCiSlice(rest, "vw") or eqCiSlice(rest, "svw") or eqCiSlice(rest, "dvw") or eqCiSlice(rest, "lvw")) g_anim_viewport_w / 100.0 else if (eqCiSlice(rest, "vh") or eqCiSlice(rest, "svh") or eqCiSlice(rest, "dvh") or eqCiSlice(rest, "lvh")) g_anim_viewport_h / 100.0 else if (eqCiSlice(rest, "vmin") or eqCiSlice(rest, "svmin") or eqCiSlice(rest, "dvmin") or eqCiSlice(rest, "lvmin")) @min(g_anim_viewport_w, g_anim_viewport_h) / 100.0 else if (eqCiSlice(rest, "vmax") or eqCiSlice(rest, "svmax") or eqCiSlice(rest, "dvmax") or eqCiSlice(rest, "lvmax")) @max(g_anim_viewport_w, g_anim_viewport_h) / 100.0 else if (eqCiSlice(rest, "pt")) 96.0 / 72.0 else if (eqCiSlice(rest, "pc")) 16.0 else if (eqCiSlice(rest, "in")) 96.0 else if (eqCiSlice(rest, "cm")) 96.0 / 2.54 else if (eqCiSlice(rest, "mm")) 96.0 / 25.4 else if (eqCiSlice(rest, "q")) 96.0 / 101.6 else return false;
    if ((eqCiSlice(rest, "vw") or eqCiSlice(rest, "svw") or eqCiSlice(rest, "dvw") or eqCiSlice(rest, "lvw")) and g_anim_viewport_w <= 0) return false;
    if ((eqCiSlice(rest, "vh") or eqCiSlice(rest, "svh") or eqCiSlice(rest, "dvh") or eqCiSlice(rest, "lvh")) and g_anim_viewport_h <= 0) return false;
    if ((eqCiSlice(rest, "vmin") or eqCiSlice(rest, "svmin") or eqCiSlice(rest, "dvmin") or eqCiSlice(rest, "lvmin") or eqCiSlice(rest, "vmax") or eqCiSlice(rest, "svmax") or eqCiSlice(rest, "dvmax") or eqCiSlice(rest, "lvmax")) and (g_anim_viewport_w <= 0 or g_anim_viewport_h <= 0)) return false;
    pct.* = 0;
    px.* = v * factor;
    return true;
}
fn parsePctOrPx(tok_in: []const u8, pct: *f64, px: *f64) bool {
    return parsePctOrPxDepth(tok_in, pct, px, 0);
}
fn parsePctOrPxDepth(tok_in: []const u8, pct: *f64, px: *f64, rec_depth: usize) bool {
    if (rec_depth > 128) return false;
    const tok = trimSlice(tok_in);
    if (tok.len > 5 and eqCiSlice(tok[0..4], "calc") and tok[4] == '(' and tok[tok.len - 1] == ')') {
        const inner = trimSlice(tok[5 .. tok.len - 1]);
        var total_pct: f64 = 0;
        var total_px: f64 = 0;
        var i: usize = 0;
        var sign: f64 = 1;
        var terms: usize = 0;
        while (i < inner.len) {
            while (i < inner.len and isSpace(inner[i])) i += 1;
            if (i >= inner.len) break;
            if (inner[i] == '+' or inner[i] == '-') {
                sign = if (inner[i] == '-') -1 else 1;
                i += 1;
                continue;
            }
            const start = i;
            var depth: i32 = 0;
            while (i < inner.len and (depth > 0 or (!isSpace(inner[i]) and inner[i] != '+' and inner[i] != '-'))) {
                if (inner[i] == '(') depth += 1 else if (inner[i] == ')') depth -= 1;
                i += 1;
            }
            if (i == start) return false;
            var tp: f64 = 0;
            var tx: f64 = 0;
            if (!parsePctOrPxDepth(inner[start..i], &tp, &tx, rec_depth + 1)) return false;
            total_pct += sign * tp;
            total_px += sign * tx;
            sign = 1;
            terms += 1;
        }
        if (terms == 0) return false;
        pct.* = total_pct;
        px.* = total_px;
        return true;
    }
    if ((tok.len > 4 and eqCiSlice(tok[0..3], "min") and tok[3] == '(') or (tok.len > 4 and eqCiSlice(tok[0..3], "max") and tok[3] == '(') or (tok.len > 7 and eqCiSlice(tok[0..5], "clamp") and tok[5] == '(')) {
        const open = if (tok[3] == '(') @as(usize, 3) else 5;
        if (tok[tok.len - 1] != ')') return false;
        const inner = tok[open + 1 .. tok.len - 1];
        var parts: [16][]const u8 = undefined;
        const n = splitTopLevel(inner, &parts);
        const want: usize = if (open == 5) 3 else 2;
        if (n != want) return false;
        var vals_pct: [3]f64 = .{ 0, 0, 0 };
        var vals_px: [3]f64 = .{ 0, 0, 0 };
        for (0..n) |k| {
            if (!parsePctOrPxDepth(parts[k], &vals_pct[k], &vals_px[k], rec_depth + 1)) return false;
        }
        if (open == 5) {
            pct.* = @max(vals_pct[0], @min(vals_pct[1], vals_pct[2]));
            px.* = @max(vals_px[0], @min(vals_px[1], vals_px[2]));
            if (vals_pct[0] != vals_pct[1] or vals_pct[1] != vals_pct[2]) {
                if (vals_px[0] != 0 or vals_px[1] != 0 or vals_px[2] != 0) {
                    if (vals_pct[0] == 0 and vals_pct[2] == 0) {
                        pct.* = vals_pct[1];
                    } else if (vals_pct[1] == 0) {
                        px.* = vals_px[1];
                    }
                }
            }
            return true;
        }
        const is_min = eqCiSlice(tok[0..3], "min");
        if (vals_pct[0] == vals_pct[1]) {
            pct.* = vals_pct[0];
            px.* = if (is_min) @min(vals_px[0], vals_px[1]) else @max(vals_px[0], vals_px[1]);
            return true;
        }
        if (vals_px[0] == vals_px[1]) {
            pct.* = if (is_min) @min(vals_pct[0], vals_pct[1]) else @max(vals_pct[0], vals_pct[1]);
            px.* = vals_px[0];
            return true;
        }
        return false;
    }
    return parsePctOrPxTerm(tok, pct, px);
}

fn branchKindOf(tok: []const u8) c_int {
    if (tok.len > 4 and eqCiSlice(tok[0..3], "min") and tok[3] == '(' and tok[tok.len - 1] == ')') return 1;
    if (tok.len > 4 and eqCiSlice(tok[0..3], "max") and tok[3] == '(' and tok[tok.len - 1] == ')') return 2;
    if (tok.len > 7 and eqCiSlice(tok[0..5], "clamp") and tok[5] == '(' and tok[tok.len - 1] == ')') return 3;
    return 0;
}
fn flipBranchKind(k: c_int) c_int {
    return switch (k) {
        1 => 2,
        2 => 1,
        4 => 5,
        5 => 4,
        else => k,
    };
}
fn parseBranchTerm(tok_in: []const u8, kind: *c_int, pcts: *[3]f64, pxs: *[3]f64) bool {
    const tok = trimSlice(tok_in);
    var depth: i32 = 0;
    var op_at: ?usize = null;
    var op: u8 = 0;
    for (tok, 0..) |ch, idx| {
        if (ch == '(') depth += 1 else if (ch == ')') depth -= 1 else if (depth == 0 and (ch == '*' or ch == '/') and idx > 0) {
            if (op_at != null) return false;
            op_at = idx;
            op = ch;
        }
    }
    if (op_at) |at| {
        const left = trimSlice(tok[0..at]);
        const right = trimSlice(tok[at + 1 ..]);
        var factor: f64 = 0;
        var base: []const u8 = undefined;
        var lb: [64]u8 = undefined;
        var rb: [64]u8 = undefined;
        if (left.len < lb.len and right.len < rb.len) {
            @memcpy(lb[0..left.len], left);
            lb[left.len] = 0;
            @memcpy(rb[0..right.len], right);
            rb[right.len] = 0;
            var lp2: [*]const u8 = @ptrCast(&lb);
            var lv: f64 = 0;
            const left_num = parseNumber(&lp2, &lv) and lp2[0] == 0;
            var rp2: [*]const u8 = @ptrCast(&rb);
            var rv: f64 = 0;
            const right_num = parseNumber(&rp2, &rv) and rp2[0] == 0;
            if (op == '*') {
                if (left_num and !right_num) {
                    factor = lv;
                    base = right;
                } else if (right_num and !left_num) {
                    factor = rv;
                    base = left;
                } else return false;
            } else {
                if (!right_num or rv == 0 or left_num) return false;
                factor = 1.0 / rv;
                base = left;
            }
        } else return false;
        if (!parseBranchLines(base, kind, pcts, pxs)) return false;
        const cnt: usize = if (kind.* == 0) 1 else if (kind.* == 1 or kind.* == 2) 2 else 3;
        if (factor < 0) {
            if (kind.* == 3) {
                const tp = pcts[0];
                const tx = pxs[0];
                pcts[0] = pcts[2];
                pxs[0] = pxs[2];
                pcts[2] = tp;
                pxs[2] = tx;
            } else {
                kind.* = flipBranchKind(kind.*);
            }
        }
        for (0..cnt) |k| {
            pcts[k] *= factor;
            pxs[k] *= factor;
        }
        return true;
    }
    return parseBranchLines(tok, kind, pcts, pxs);
}
fn parseBranchLines(tok_in: []const u8, kind: *c_int, pcts: *[3]f64, pxs: *[3]f64) bool {
    const tok = trimSlice(tok_in);
    kind.* = 0;
    pcts.* = .{ 0, 0, 0 };
    pxs.* = .{ 0, 0, 0 };
    if (branchKindOf(tok) == 0 and !(tok.len > 5 and eqCiSlice(tok[0..4], "calc") and tok[4] == '(')) {
        var depth0: i32 = 0;
        var has_op = false;
        for (tok, 0..) |ch, idx| {
            if (ch == '(') depth0 += 1 else if (ch == ')') depth0 -= 1 else if (depth0 == 0 and idx > 0 and (ch == '+' or ch == '-' or ch == '*' or ch == '/')) {
                if ((ch == '+' or ch == '-') and (tok[idx - 1] == 'e' or tok[idx - 1] == 'E')) continue;
                has_op = true;
            }
        }
        if (has_op and tok.len + 6 < 512) {
            var buf: [512]u8 = undefined;
            @memcpy(buf[0..5], "calc(");
            @memcpy(buf[5 .. 5 + tok.len], tok);
            buf[5 + tok.len] = ')';
            return parseBranchLines(buf[0 .. 6 + tok.len], kind, pcts, pxs);
        }
    }
    const bk = branchKindOf(tok);
    if (bk != 0) {
        const open: usize = if (bk == 3) 5 else 3;
        var parts: [16][]const u8 = undefined;
        const n = splitTopLevel(tok[open + 1 .. tok.len - 1], &parts);
        if (bk == 3) {
            if (n != 3) return false;
            for (0..n) |k| {
                var lk: c_int = 0;
                var lp: [3]f64 = undefined;
                var lx: [3]f64 = undefined;
                if (!parseBranchTerm(parts[k], &lk, &lp, &lx)) return false;
                if (lk != 0) return false;
                pcts[k] = lp[0];
                pxs[k] = lx[0];
            }
            kind.* = bk;
            return true;
        }
        if (n == 0) return false;
        var lines_pct: [8]f64 = undefined;
        var lines_px: [8]f64 = undefined;
        var nlines: usize = 0;
        for (0..n) |k| {
            var lk: c_int = 0;
            var lp: [3]f64 = undefined;
            var lx: [3]f64 = undefined;
            if (!parseBranchTerm(parts[k], &lk, &lp, &lx)) return false;
            const cnt: usize = if (lk == 0) 1 else if (lk == bk) 2 else if (lk == bk + 3) 3 else return false;
            if (nlines + cnt > lines_pct.len) return false;
            for (0..cnt) |j| {
                lines_pct[nlines] = lp[j];
                lines_px[nlines] = lx[j];
                nlines += 1;
            }
        }
        var kept_pct: [8]f64 = undefined;
        var kept_px: [8]f64 = undefined;
        var nkept: usize = 0;
        for (0..nlines) |i| {
            var dominated = false;
            for (0..nlines) |j| {
                if (i == j) continue;
                const ge = lines_pct[j] >= lines_pct[i] and lines_px[j] >= lines_px[i];
                const le = lines_pct[j] <= lines_pct[i] and lines_px[j] <= lines_px[i];
                if (bk == 1 and le and (lines_pct[j] < lines_pct[i] or lines_px[j] < lines_px[i] or j < i)) dominated = true;
                if (bk == 2 and ge and (lines_pct[j] > lines_pct[i] or lines_px[j] > lines_px[i] or j < i)) dominated = true;
            }
            if (!dominated) {
                kept_pct[nkept] = lines_pct[i];
                kept_px[nkept] = lines_px[i];
                nkept += 1;
            }
        }
        if (nkept == 0 or nkept > 3) return false;
        for (0..nkept) |k| {
            pcts[k] = kept_pct[k];
            pxs[k] = kept_px[k];
        }
        kind.* = if (nkept == 1) 0 else if (nkept == 2) bk else bk + 3;
        return true;
    }
    if (tok.len > 5 and eqCiSlice(tok[0..4], "calc") and tok[4] == '(' and tok[tok.len - 1] == ')') {
        const inner = trimSlice(tok[5 .. tok.len - 1]);
        var off_pct: f64 = 0;
        var off_px: f64 = 0;
        var found_kind: c_int = 0;
        var found_pct: [3]f64 = .{ 0, 0, 0 };
        var found_px: [3]f64 = .{ 0, 0, 0 };
        var i: usize = 0;
        var sign: f64 = 1;
        var terms: usize = 0;
        while (i < inner.len) {
            while (i < inner.len and isSpace(inner[i])) i += 1;
            if (i >= inner.len) break;
            if (inner[i] == '+' or inner[i] == '-') {
                sign = if (inner[i] == '-') -1 else 1;
                i += 1;
                continue;
            }
            const start = i;
            var depth: i32 = 0;
            while (i < inner.len and (depth > 0 or (!isSpace(inner[i]) and inner[i] != '+' and inner[i] != '-'))) {
                if (inner[i] == '(') depth += 1 else if (inner[i] == ')') depth -= 1;
                i += 1;
            }
            if (i == start) return false;
            var term_end = i;
            while (true) {
                var j = term_end;
                while (j < inner.len and isSpace(inner[j])) j += 1;
                if (j >= inner.len or (inner[j] != '*' and inner[j] != '/')) break;
                j += 1;
                while (j < inner.len and isSpace(inner[j])) j += 1;
                if (j < inner.len and (inner[j] == '+' or inner[j] == '-')) j += 1;
                const fstart = j;
                var fdepth: i32 = 0;
                while (j < inner.len and (fdepth > 0 or (!isSpace(inner[j]) and inner[j] != '+' and inner[j] != '-'))) {
                    if (inner[j] == '(') fdepth += 1 else if (inner[j] == ')') fdepth -= 1;
                    j += 1;
                }
                if (j == fstart) break;
                term_end = j;
            }
            i = term_end;
            var lk: c_int = 0;
            var lp: [3]f64 = undefined;
            var lx: [3]f64 = undefined;
            if (!parseBranchTerm(inner[start..term_end], &lk, &lp, &lx)) return false;
            if (lk != 0) {
                if (found_kind != 0) return false;
                found_kind = if (sign < 0) flipBranchKind(lk) else lk;
                if (lk == 3) {
                    const order: [3]usize = if (sign < 0) .{ 2, 1, 0 } else .{ 0, 1, 2 };
                    for (0..3) |k| {
                        found_pct[k] = sign * lp[order[k]];
                        found_px[k] = sign * lx[order[k]];
                    }
                } else {
                    const cnt: usize = if (lk >= 4) 3 else 2;
                    for (0..cnt) |k| {
                        found_pct[k] = sign * lp[k];
                        found_px[k] = sign * lx[k];
                    }
                }
            } else {
                off_pct += sign * lp[0];
                off_px += sign * lx[0];
            }
            sign = 1;
            terms += 1;
        }
        if (terms == 0) return false;
        if (found_kind == 0) {
            pcts[0] = off_pct;
            pxs[0] = off_px;
            return true;
        }
        kind.* = found_kind;
        const nlines: usize = if (found_kind >= 3) 3 else 2;
        for (0..nlines) |k| {
            pcts[k] = found_pct[k] + off_pct;
            pxs[k] = found_px[k] + off_px;
        }
        return true;
    }
    var pct: f64 = 0;
    var px: f64 = 0;
    if (!parsePctOrPx(tok, &pct, &px)) return false;
    pcts[0] = pct;
    pxs[0] = px;
    return true;
}
fn parseRangePointEx(text: []const u8, name: *c_int, kind: *c_int, pcts: *[3]f32, pxs: *[3]f32) bool {
    const whole = trimSlice(text);
    name.* = RangeName.cover;
    kind.* = 0;
    pcts.* = .{ 0, 0, 0 };
    pxs.* = .{ 0, 0, 0 };
    if (eqCiSlice(whole, "normal")) {
        name.* = RangeName.normal;
        return true;
    }
    var toks: [4][]const u8 = undefined;
    const n = splitWsParen(whole, &toks, 4) orelse return false;
    if (n == 0 or n > 2) return false;
    var idx: usize = 0;
    if (rangeNameFromWord(toks[0])) |nm| {
        name.* = nm;
        idx = 1;
    }
    if (idx < n) {
        var lp: [3]f64 = undefined;
        var lx: [3]f64 = undefined;
        if (!parseBranchLines(toks[idx], kind, &lp, &lx)) return false;
        for (0..3) |k| {
            pcts[k] = @floatCast(lp[k]);
            pxs[k] = @floatCast(lx[k]);
        }
        idx += 1;
    }
    return idx == n;
}
fn branchPoint(bounds_start: f64, bounds_end: f64, kind: c_int, pcts: *const [3]f32, pxs: *const [3]f32) f64 {
    const span = bounds_end - bounds_start;
    const v0 = bounds_start + span * pcts[0] / 100 + pxs[0];
    if (kind == 0) return v0;
    const v1 = bounds_start + span * pcts[1] / 100 + pxs[1];
    if (kind == 1) return @min(v0, v1);
    if (kind == 2) return @max(v0, v1);
    const v2 = bounds_start + span * pcts[2] / 100 + pxs[2];
    if (kind == 4) return @min(v0, @min(v1, v2));
    if (kind == 5) return @max(v0, @max(v1, v2));
    return @max(v0, @min(v1, v2));
}
export fn if_anim_parse_animation_range_ex2(start_text: ?[*:0]const u8, end_text: ?[*:0]const u8, out: ?*AnimRangeEx) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .start_name = RangeName.normal, .start_kind = 0, .start_pct = .{ 0, 0, 0 }, .start_px = .{ 0, 0, 0 }, .end_name = RangeName.normal, .end_kind = 0, .end_pct = .{ 100, 0, 0 }, .end_px = .{ 0, 0, 0 } };
    if (start_text) |t| {
        if (!parseRangePointEx(t[0..c.strlen(t)], &o.start_name, &o.start_kind, &o.start_pct, &o.start_px)) return abi.ERR_PARSE;
    }
    if (end_text) |t| {
        const trimmed = trimSlice(t[0..c.strlen(t)]);
        if (!parseRangePointEx(trimmed, &o.end_name, &o.end_kind, &o.end_pct, &o.end_px)) return abi.ERR_PARSE;
        if (eqCiSlice(trimmed, "normal") or rangeNameFromWord(trimmed) != null) {
            o.end_kind = 0;
            o.end_pct = .{ 100, 0, 0 };
            o.end_px = .{ 0, 0, 0 };
        }
    }
    return abi.OK;
}
export fn if_anim_view_progress_ex2(geom: ?*const ViewGeom, range: ?*const AnimRangeEx, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const g = geom orelse return abi.ERR_INVALID;
    const r = range orelse return abi.ERR_INVALID;
    var sb: [2]f64 = undefined;
    var eb: [2]f64 = undefined;
    viewRangeBounds(g, r.start_name, &sb[0], &sb[1]);
    viewRangeBounds(g, r.end_name, &eb[0], &eb[1]);
    const start = branchPoint(sb[0], sb[1], r.start_kind, &r.start_pct, &r.start_px);
    const end = branchPoint(eb[0], eb[1], r.end_kind, &r.end_pct, &r.end_px);
    const pos: f64 = g.scroll_offset;
    var progress: f64 = 0;
    var phase: c_int = 1;
    if (end <= start) {
        progress = if (pos >= end) 1 else 0;
        phase = if (pos < start) 0 else if (pos >= end) 2 else 1;
    } else {
        progress = clamp01((pos - start) / (end - start));
        phase = if (pos < start) 0 else if (pos > end) 2 else 1;
    }
    if (out_progress) |o| o.* = @floatCast(progress);
    if (out_phase) |o| o.* = phase;
    return abi.OK;
}
export fn if_anim_scroll_progress_ex2(scroll_offset: f32, scrollport_size: f32, content_size: f32, range: ?*const AnimRangeEx, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const r = range orelse return abi.ERR_INVALID;
    var sb: [2]f64 = undefined;
    var eb: [2]f64 = undefined;
    scrollRangeBounds(scrollport_size, content_size, r.start_name, &sb[0], &sb[1]);
    scrollRangeBounds(scrollport_size, content_size, r.end_name, &eb[0], &eb[1]);
    const start = branchPoint(sb[0], sb[1], r.start_kind, &r.start_pct, &r.start_px);
    const end = branchPoint(eb[0], eb[1], r.end_kind, &r.end_pct, &r.end_px);
    const pos: f64 = scroll_offset;
    var progress: f64 = 0;
    var phase: c_int = 1;
    if (end <= start) {
        progress = if (pos >= end) 1 else 0;
        phase = if (pos < start) 0 else if (pos >= end) 2 else 1;
    } else {
        progress = clamp01((pos - start) / (end - start));
        phase = if (pos < start) 0 else if (pos > end) 2 else 1;
    }
    if (out_progress) |o| o.* = @floatCast(progress);
    if (out_phase) |o| o.* = phase;
    return abi.OK;
}
fn splitWsParen(text: []const u8, toks: [*][]const u8, cap: usize) ?usize {
    var n: usize = 0;
    var i: usize = 0;
    while (i < text.len) {
        while (i < text.len and isSpace(text[i])) i += 1;
        if (i >= text.len) break;
        const start = i;
        var depth: i32 = 0;
        while (i < text.len and (depth > 0 or !isSpace(text[i]))) {
            if (text[i] == '(') depth += 1 else if (text[i] == ')') {
                if (depth > 0) depth -= 1;
            }
            i += 1;
        }
        if (n >= cap) return null;
        toks[n] = text[start..i];
        n += 1;
    }
    return n;
}
export fn if_anim_parse_animation_range_ex(s: ?[*:0]const u8, out: ?*AnimRange) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .start_name = RangeName.normal, .start_pct = 0, .start_offset = 0, .end_name = RangeName.normal, .end_pct = 100, .end_offset = 0 };
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "normal")) return abi.OK;
    var toks: [8][]const u8 = undefined;
    const n = splitWsParen(whole, &toks, 8) orelse return abi.ERR_PARSE;
    if (n == 0) return abi.ERR_PARSE;
    var ends: [2]struct { name: c_int, pct: f64, px: f64, has_pct: bool } = .{
        .{ .name = RangeName.cover, .pct = 0, .px = 0, .has_pct = false },
        .{ .name = RangeName.cover, .pct = 100, .px = 0, .has_pct = false },
    };
    var nends: usize = 0;
    var idx: usize = 0;
    while (idx < n) {
        if (nends >= 2) return abi.ERR_PARSE;
        if (rangeNameFromWord(toks[idx])) |name| {
            ends[nends].name = name;
            idx += 1;
            if (idx < n and rangeNameFromWord(toks[idx]) == null) {
                var pct: f64 = 0;
                var px: f64 = 0;
                if (!parsePctOrPx(toks[idx], &pct, &px)) return abi.ERR_PARSE;
                ends[nends].pct = pct;
                ends[nends].px = px;
                ends[nends].has_pct = true;
                idx += 1;
            } else {
                ends[nends].pct = if (nends == 0) 0 else 100;
            }
            nends += 1;
            continue;
        }
        var pct: f64 = 0;
        var px: f64 = 0;
        if (!parsePctOrPx(toks[idx], &pct, &px)) return abi.ERR_PARSE;
        ends[nends].name = RangeName.cover;
        ends[nends].pct = pct;
        ends[nends].px = px;
        ends[nends].has_pct = true;
        nends += 1;
        idx += 1;
    }
    if (nends == 1) {
        ends[1].name = ends[0].name;
        ends[1].pct = 100;
        ends[1].px = 0;
        if (ends[0].name == RangeName.normal) {
            ends[0].pct = 0;
            ends[1].pct = 100;
        }
    }
    o.start_name = ends[0].name;
    o.start_pct = @floatCast(ends[0].pct);
    o.start_offset = @floatCast(ends[0].px);
    o.end_name = ends[1].name;
    o.end_pct = @floatCast(ends[1].pct);
    o.end_offset = @floatCast(ends[1].px);
    return abi.OK;
}
fn viewRangeBounds(geom: *const ViewGeom, name: c_int, out_start: *f64, out_end: *f64) void {
    const inset_start: f64 = @max(0, geom.inset_start);
    const inset_end: f64 = @max(0, geom.inset_end);
    var port: f64 = @as(f64, geom.scrollport_size) - inset_start - inset_end;
    if (port < 0) port = 0;
    const ss: f64 = @as(f64, geom.subject_start) - inset_start;
    const h: f64 = @max(0, geom.subject_size);
    const cover_start = ss - port;
    const cover_end = ss + h;
    const contain_start = ss - @max(port - h, 0);
    const contain_end = ss + @max(h - port, 0);
    switch (name) {
        RangeName.contain => {
            out_start.* = contain_start;
            out_end.* = contain_end;
        },
        RangeName.entry => {
            out_start.* = cover_start;
            out_end.* = contain_start;
        },
        RangeName.exit => {
            out_start.* = contain_end;
            out_end.* = cover_end;
        },
        RangeName.entry_crossing => {
            out_start.* = cover_start;
            out_end.* = cover_start + h;
        },
        RangeName.exit_crossing => {
            out_start.* = ss;
            out_end.* = ss + h;
        },
        else => {
            out_start.* = cover_start;
            out_end.* = cover_end;
        },
    }
}
export fn if_anim_view_range_bounds(geom: ?*const ViewGeom, name: c_int, out_start: ?*f32, out_end: ?*f32) callconv(.c) c_int {
    const g = geom orelse return abi.ERR_INVALID;
    var start: f64 = 0;
    var end: f64 = 0;
    viewRangeBounds(g, name, &start, &end);
    if (out_start) |o| o.* = @floatCast(start);
    if (out_end) |o| o.* = @floatCast(end);
    return abi.OK;
}
fn rangePointView(geom: *const ViewGeom, name: c_int, pct: f64, offset: f64) f64 {
    var start: f64 = 0;
    var end: f64 = 0;
    viewRangeBounds(geom, name, &start, &end);
    return start + (end - start) * pct / 100 + offset;
}
export fn if_anim_view_progress_ex(geom: ?*const ViewGeom, range: ?*const AnimRange, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const g = geom orelse return abi.ERR_INVALID;
    const r = range orelse return abi.ERR_INVALID;
    const start = rangePointView(g, r.start_name, r.start_pct, r.start_offset);
    const end = rangePointView(g, r.end_name, r.end_pct, r.end_offset);
    const pos: f64 = g.scroll_offset;
    var progress: f64 = 0;
    var phase: c_int = 1;
    if (end <= start) {
        progress = if (pos >= end) 1 else 0;
        phase = if (pos < start) 0 else if (pos >= end) 2 else 1;
    } else {
        progress = clamp01((pos - start) / (end - start));
        phase = if (pos < start) 0 else if (pos > end) 2 else 1;
    }
    if (out_progress) |o| o.* = @floatCast(progress);
    if (out_phase) |o| o.* = phase;
    return abi.OK;
}
fn scrollRangeBounds(scrollport_size: f64, content_size: f64, name: c_int, out_start: *f64, out_end: *f64) void {
    _ = name;
    const port: f64 = @max(0, scrollport_size);
    out_start.* = 0;
    out_end.* = @max(0, content_size - port);
}
fn rangePointScroll(scrollport_size: f64, content_size: f64, name: c_int, pct: f64, offset: f64) f64 {
    var start: f64 = 0;
    var end: f64 = 0;
    scrollRangeBounds(scrollport_size, content_size, name, &start, &end);
    return start + (end - start) * pct / 100 + offset;
}
export fn if_anim_scroll_progress_ex(scroll_offset: f32, scrollport_size: f32, content_size: f32, range: ?*const AnimRange, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const r = range orelse return abi.ERR_INVALID;
    const start = rangePointScroll(scrollport_size, content_size, r.start_name, r.start_pct, r.start_offset);
    const end = rangePointScroll(scrollport_size, content_size, r.end_name, r.end_pct, r.end_offset);
    const pos: f64 = scroll_offset;
    var progress: f64 = 0;
    var phase: c_int = 1;
    if (end <= start) {
        progress = if (pos >= end) 1 else 0;
        phase = if (pos < start) 0 else if (pos >= end) 2 else 1;
    } else {
        progress = clamp01((pos - start) / (end - start));
        phase = if (pos < start) 0 else if (pos > end) 2 else 1;
    }
    if (out_progress) |o| o.* = @floatCast(progress);
    if (out_phase) |o| o.* = phase;
    return abi.OK;
}
export fn if_anim_parse_animation_timeline(s: ?[*:0]const u8, out: ?*AnimTimeline) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .kind = 0, .axis = 0, .scroller = 0, .inset_start_pct = 0, .inset_start_px = 0, .inset_end_pct = 0, .inset_end_px = 0, .name = @splat(0) };
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "auto")) {
        o.kind = 0;
        return abi.OK;
    }
    if (eqCiSlice(whole, "none")) {
        o.kind = 1;
        return abi.OK;
    }
    if (whole.len > 2 and whole[0] == '-' and whole[1] == '-') {
        o.kind = 4;
        copyTo(&o.name, 64, whole);
        return abi.OK;
    }
    const is_scroll = whole.len >= 7 and eqCiSlice(whole[0..6], "scroll") and whole[6] == '(';
    const is_view = whole.len >= 5 and eqCiSlice(whole[0..4], "view") and whole[4] == '(';
    if (!is_scroll and !is_view) return abi.ERR_PARSE;
    if (whole[whole.len - 1] != ')') return abi.ERR_PARSE;
    o.kind = if (is_scroll) 2 else 3;
    const inner = trimSlice(whole[(if (is_scroll) @as(usize, 7) else @as(usize, 5)) .. whole.len - 1]);
    var toks: [8][]const u8 = undefined;
    const n = splitWsParen(inner, &toks, 8) orelse return abi.ERR_PARSE;
    var insets: [2]struct { pct: f64, px: f64 } = .{ .{ .pct = 0, .px = 0 }, .{ .pct = 0, .px = 0 } };
    var n_insets: usize = 0;
    for (toks[0..n]) |tok| {
        if (eqCiSlice(tok, "block")) {
            o.axis = 0;
        } else if (eqCiSlice(tok, "inline")) {
            o.axis = 1;
        } else if (eqCiSlice(tok, "x")) {
            o.axis = 2;
        } else if (eqCiSlice(tok, "y")) {
            o.axis = 3;
        } else if (eqCiSlice(tok, "nearest")) {
            o.scroller = 0;
        } else if (eqCiSlice(tok, "root")) {
            o.scroller = 1;
        } else if (eqCiSlice(tok, "self")) {
            o.scroller = 2;
        } else {
            var pct: f64 = 0;
            var px: f64 = 0;
            if (!is_view or n_insets >= 2 or !parsePctOrPx(tok, &pct, &px)) return abi.ERR_PARSE;
            insets[n_insets] = .{ .pct = pct, .px = px };
            n_insets += 1;
        }
    }
    if (n_insets >= 1) {
        o.inset_start_pct = @floatCast(insets[0].pct);
        o.inset_start_px = @floatCast(insets[0].px);
        o.inset_end_pct = @floatCast(insets[0].pct);
        o.inset_end_px = @floatCast(insets[0].px);
    }
    if (n_insets >= 2) {
        o.inset_end_pct = @floatCast(insets[1].pct);
        o.inset_end_px = @floatCast(insets[1].px);
    }
    return abi.OK;
}
export fn if_anim_timeline_progress(timeline: ?*const AnimTimeline, range: ?*const AnimRange, scroll_offset: f32, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const tl = timeline orelse return abi.ERR_INVALID;
    const r = range orelse return abi.ERR_INVALID;
    if (tl.kind == 1) return abi.ERR_UNSUPPORTED;
    if (tl.kind == 3) {
        const geom = ViewGeom{
            .scroll_offset = scroll_offset,
            .scrollport_size = scrollport_size,
            .subject_start = subject_start,
            .subject_size = subject_size,
            .inset_start = @floatCast(@as(f64, tl.inset_start_px) + (if (tl.inset_start_pct == tl.inset_start_pct) @as(f64, tl.inset_start_pct) * scrollport_size / 100 else 0)),
            .inset_end = @floatCast(@as(f64, tl.inset_end_px) + (if (tl.inset_end_pct == tl.inset_end_pct) @as(f64, tl.inset_end_pct) * scrollport_size / 100 else 0)),
        };
        return if_anim_view_progress_ex(&geom, r, out_progress, out_phase);
    }
    if (tl.kind == 2 or tl.kind == 0) {
        return if_anim_scroll_progress_ex(scroll_offset, scrollport_size, content_size, r, out_progress, out_phase);
    }
    return abi.ERR_UNSUPPORTED;
}
const VarEntry = extern struct { name: [64]u8, value: [512]u8 };
const VarResolver = struct {
    vars: ?[*]const VarEntry,
    count: usize,
    out: [*]u8,
    cap: usize,
    len: usize = 0,
    stack: [32][64]u8 = @splat(@splat(0)),
    depth: usize = 0,
    registered: ?[*]const RegisteredProperty = null,
    registered_count: usize = 0,
    fn lookupRegistered(self: *VarResolver, name: []const u8) ?*const RegisteredProperty {
        const regs = self.registered orelse return null;
        var i = self.registered_count;
        while (i > 0) {
            i -= 1;
            const entry_name = sliceZ(&regs[i].name);
            if (entry_name.len == name.len) {
                var same = true;
                for (entry_name, name) |a, b| if (a != b) { same = false; };
                if (same) return &regs[i];
            }
        }
        return null;
    }
    fn emit(self: *VarResolver, s: []const u8) bool {
        if (self.len + s.len >= self.cap) return false;
        @memcpy(self.out[self.len .. self.len + s.len], s);
        self.len += s.len;
        return true;
    }
    fn lookup(self: *VarResolver, name: []const u8) ?[]const u8 {
        const vars = self.vars orelse return null;
        var i = self.count;
        while (i > 0) {
            i -= 1;
            const entry_name = sliceZ(&vars[i].name);
            if (entry_name.len == name.len) {
                var same = true;
                for (entry_name, name) |a, b| if (a != b) { same = false; };
                if (same) return sliceZ(&vars[i].value);
            }
        }
        return null;
    }
    fn inStack(self: *VarResolver, name: []const u8) bool {
        for (self.stack[0..self.depth]) |entry| {
            const entry_name = sliceZ(&entry);
            if (entry_name.len == name.len) {
                var same = true;
                for (entry_name, name) |a, b| if (a != b) { same = false; };
                if (same) return true;
            }
        }
        return false;
    }
    fn resolveText(self: *VarResolver, s: []const u8) c_int {
        var i: usize = 0;
        var quote: u8 = 0;
        while (i < s.len) {
            const ch = s[i];
            if (quote != 0) {
                if (!self.emit(s[i .. i + 1])) return abi.ERR_INVALID;
                if (ch == quote) quote = 0;
                i += 1;
                continue;
            }
            if (ch == '"' or ch == '\'') {
                quote = ch;
                if (!self.emit(s[i .. i + 1])) return abi.ERR_INVALID;
                i += 1;
                continue;
            }
            if (i + 4 <= s.len and eqCiSlice(s[i .. i + 3], "var") and s[i + 3] == '(' and (i == 0 or !isIdent(s[i - 1]))) {
                var j = i + 4;
                var depth: i32 = 1;
                var inner_quote: u8 = 0;
                while (j < s.len and depth > 0) : (j += 1) {
                    if (inner_quote != 0) {
                        if (s[j] == inner_quote) inner_quote = 0;
                        continue;
                    }
                    if (s[j] == '"' or s[j] == '\'') inner_quote = s[j];
                    if (s[j] == '(') depth += 1;
                    if (s[j] == ')') depth -= 1;
                }
                if (depth != 0) return abi.ERR_PARSE;
                const inner = s[i + 4 .. j - 1];
                var comma: ?usize = null;
                var d: i32 = 0;
                var q: u8 = 0;
                for (inner, 0..) |c2, k| {
                    if (q != 0) {
                        if (c2 == q) q = 0;
                        continue;
                    }
                    if (c2 == '"' or c2 == '\'') q = c2;
                    if (c2 == '(') d += 1;
                    if (c2 == ')') d -= 1;
                    if (c2 == ',' and d == 0) {
                        comma = k;
                        break;
                    }
                }
                const name = trimSlice(if (comma) |k| inner[0..k] else inner);
                if (name.len < 3 or name[0] != '-' or name[1] != '-') return abi.ERR_PARSE;
                for (name[2..]) |c2| if (!isIdent(c2)) return abi.ERR_PARSE;
                const fallback: ?[]const u8 = if (comma) |k| inner[k + 1 ..] else null;
                var resolved = false;
                const reg = self.lookupRegistered(name);
                if (!self.inStack(name) and self.depth < 32) {
                    if (self.lookup(name)) |value| {
                        const v = trimSlice(value);
                        if (eqCiSlice(v, "initial") or eqCiSlice(v, "inherit") or eqCiSlice(v, "unset") or eqCiSlice(v, "revert")) {
                            if (reg != null and reg.?.has_initial) {
                                const rc = self.resolveText(sliceZ(&reg.?.initial_value));
                                if (rc != abi.OK) return rc;
                                resolved = true;
                            }
                        } else if (reg != null and !containsVarFn(v) and !validateRegisteredValue(reg.?, v, 16, 0)) {
                            if (reg.?.has_initial) {
                                const rc = self.resolveText(sliceZ(&reg.?.initial_value));
                                if (rc != abi.OK) return rc;
                                resolved = true;
                            } else {
                                return abi.ERR_NOT_FOUND;
                            }
                        } else {
                            copyTo(&self.stack[self.depth], 64, name);
                            self.depth += 1;
                            const saved_len = self.len;
                            const rc = self.resolveText(value);
                            self.depth -= 1;
                            if (rc != abi.OK) self.len = saved_len;
                            if (rc == abi.OK) {
                                resolved = true;
                            } else if (reg != null and reg.?.has_initial) {
                                const rc2 = self.resolveText(sliceZ(&reg.?.initial_value));
                                if (rc2 != abi.OK) return rc2;
                                resolved = true;
                            } else if (fallback == null) {
                                return rc;
                            }
                        }
                    }
                }
                if (!resolved and reg != null and reg.?.has_initial) {
                    const rc = self.resolveText(sliceZ(&reg.?.initial_value));
                    if (rc != abi.OK) return rc;
                    resolved = true;
                }
                if (!resolved) {
                    if (fallback) |fb| {
                        const rc = self.resolveText(trimSlice(fb));
                        if (rc != abi.OK) return rc;
                    } else {
                        return abi.ERR_NOT_FOUND;
                    }
                }
                i = j;
                continue;
            }
            if (!self.emit(s[i .. i + 1])) return abi.ERR_INVALID;
            i += 1;
        }
        return abi.OK;
    }
};
export fn if_anim_value_has_var(s: ?[*:0]const u8) callconv(.c) bool {
    const text = s orelse return false;
    const whole = text[0..c.strlen(text)];
    var i: usize = 0;
    while (i + 4 <= whole.len) : (i += 1) {
        if (eqCiSlice(whole[i .. i + 3], "var") and whole[i + 3] == '(' and (i == 0 or !isIdent(whole[i - 1]))) return true;
    }
    return false;
}
export fn if_anim_resolve_vars(s: ?[*:0]const u8, vars: ?[*]const VarEntry, count: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (cap == 0) return abi.ERR_INVALID;
    if (count > 0 and vars == null) return abi.ERR_INVALID;
    var resolver = VarResolver{ .vars = vars, .count = count, .out = o, .cap = cap };
    const rc = resolver.resolveText(text[0..c.strlen(text)]);
    if (rc != abi.OK) {
        o[0] = 0;
        if (out_len) |l| l.* = 0;
        return rc;
    }
    o[resolver.len] = 0;
    if (out_len) |l| l.* = resolver.len;
    return abi.OK;
}
export fn if_anim_parse_value_vars(s: ?[*:0]const u8, font_size: f32, percent_basis: f32, vars: ?[*]const VarEntry, count: usize, out: ?*Value) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var buf: [4096]u8 = undefined;
    var len: usize = 0;
    const rc = if_anim_resolve_vars(text, vars, count, &buf, buf.len, &len);
    if (rc != abi.OK) return rc;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    if (!parseValueSlice(buf[0..len], font, percent_basis, o)) return abi.ERR_PARSE;
    return abi.OK;
}

export fn if_anim_color_in_gamut_css(s: ?[*:0]const u8, dest_space: c_int, out_in_gamut: ?*bool) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out_in_gamut orelse return abi.ERR_INVALID;
    if (dest_space < 0 or dest_space > CS_XYZ_D50) return abi.ERR_INVALID;
    var cf: ColorF = undefined;
    if (!parseColorComponents(text[0..c.strlen(text)], &cf)) return abi.ERR_PARSE;
    o.* = colorInGamut(cf, dest_space);
    return abi.OK;
}
export fn if_anim_gamut_map_components(src_space: c_int, c0: f32, c1: f32, c2: f32, alpha: f32, dest_space: c_int, out: ?[*]f32) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (src_space < 0 or src_space > CS_XYZ_D50 or dest_space < 0 or dest_space > CS_XYZ_D50) return abi.ERR_INVALID;
    const mapped = gamutMapColor(.{ .space = src_space, .c = .{ c0, c1, c2 }, .alpha = alpha }, dest_space);
    o[0] = @floatCast(mapped.c[0]);
    o[1] = @floatCast(mapped.c[1]);
    o[2] = @floatCast(mapped.c[2]);
    o[3] = @floatCast(mapped.alpha);
    return abi.OK;
}
export fn if_anim_gamut_map_css(s: ?[*:0]const u8, dest_space: c_int, out: ?[*]f32) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (dest_space < 0 or dest_space > CS_XYZ_D50) return abi.ERR_INVALID;
    var cf: ColorF = undefined;
    if (!parseColorComponents(text[0..c.strlen(text)], &cf)) return abi.ERR_PARSE;
    const mapped = gamutMapColor(cf, dest_space);
    o[0] = @floatCast(mapped.c[0]);
    o[1] = @floatCast(mapped.c[1]);
    o[2] = @floatCast(mapped.c[2]);
    o[3] = @floatCast(mapped.alpha);
    return abi.OK;
}
export fn if_anim_delta_e_ok_css(a_css: ?[*:0]const u8, b_css: ?[*:0]const u8, out_delta: ?*f32) callconv(.c) c_int {
    const a_text = a_css orelse return abi.ERR_INVALID;
    const b_text = b_css orelse return abi.ERR_INVALID;
    const o = out_delta orelse return abi.ERR_INVALID;
    var a: ColorF = undefined;
    var b: ColorF = undefined;
    if (!parseColorComponents(a_text[0..c.strlen(a_text)], &a)) return abi.ERR_PARSE;
    if (!parseColorComponents(b_text[0..c.strlen(b_text)], &b)) return abi.ERR_PARSE;
    o.* = @floatCast(deltaEOK(a, b));
    return abi.OK;
}
export fn if_anim_scroll_range_bounds(scrollport_size: f32, content_size: f32, name: c_int, out_start: ?*f32, out_end: ?*f32) callconv(.c) c_int {
    var start: f64 = 0;
    var end: f64 = 0;
    scrollRangeBounds(scrollport_size, content_size, name, &start, &end);
    if (out_start) |o| o.* = @floatCast(start);
    if (out_end) |o| o.* = @floatCast(end);
    return abi.OK;
}
export fn if_anim_parse_animation_range_point(s: ?[*:0]const u8, out_name: ?*c_int, out_pct: ?*f32, out_offset: ?*f32) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "normal")) {
        if (out_name) |o| o.* = RangeName.normal;
        if (out_pct) |o| o.* = 0;
        if (out_offset) |o| o.* = 0;
        return abi.OK;
    }
    var toks: [4][]const u8 = undefined;
    const n = splitWsParen(whole, &toks, 4) orelse return abi.ERR_PARSE;
    if (n == 0 or n > 2) return abi.ERR_PARSE;
    var name: c_int = RangeName.cover;
    var pct: f64 = 0;
    var px: f64 = 0;
    var idx: usize = 0;
    if (rangeNameFromWord(toks[0])) |nm| {
        name = nm;
        idx = 1;
    }
    if (idx < n) {
        if (!parsePctOrPx(toks[idx], &pct, &px)) return abi.ERR_PARSE;
        idx += 1;
    }
    if (idx != n) return abi.ERR_PARSE;
    if (out_name) |o| o.* = name;
    if (out_pct) |o| o.* = @floatCast(pct);
    if (out_offset) |o| o.* = @floatCast(px);
    return abi.OK;
}
export fn if_anim_parse_animation_range_longhands(start_text: ?[*:0]const u8, end_text: ?[*:0]const u8, out: ?*AnimRange) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{ .start_name = RangeName.normal, .start_pct = 0, .start_offset = 0, .end_name = RangeName.normal, .end_pct = 100, .end_offset = 0 };
    if (start_text) |t| {
        const rc = if_anim_parse_animation_range_point(t, &o.start_name, &o.start_pct, &o.start_offset);
        if (rc != abi.OK) return rc;
        if (o.start_name == RangeName.normal) o.start_pct = 0;
    }
    if (end_text) |t| {
        const rc = if_anim_parse_animation_range_point(t, &o.end_name, &o.end_pct, &o.end_offset);
        if (rc != abi.OK) return rc;
        const trimmed = trimSlice(t[0..c.strlen(t)]);
        if (eqCiSlice(trimmed, "normal")) {
            o.end_pct = 100;
        } else if (rangeNameFromWord(trimmed) != null) {
            o.end_pct = 100;
            o.end_offset = 0;
        }
    }
    return abi.OK;
}
export fn if_anim_keyframe_range_offset(selector: ?[*:0]const u8, geom: ?*const ViewGeom, range: ?*const AnimRange, out_offset: ?*f32) callconv(.c) c_int {
    const text = selector orelse return abi.ERR_INVALID;
    const g = geom orelse return abi.ERR_INVALID;
    const o = out_offset orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "from")) {
        o.* = 0;
        return abi.OK;
    }
    if (eqCiSlice(whole, "to")) {
        o.* = 1;
        return abi.OK;
    }
    var name: c_int = RangeName.cover;
    var pct: f32 = 0;
    var px: f32 = 0;
    const rc = if_anim_parse_animation_range_point(text, &name, &pct, &px);
    if (rc != abi.OK) return rc;
    const point = rangePointView(g, name, pct, px);
    var start: f64 = 0;
    var end: f64 = 0;
    if (range) |r| {
        start = rangePointView(g, r.start_name, r.start_pct, r.start_offset);
        end = rangePointView(g, r.end_name, r.end_pct, r.end_offset);
    } else {
        viewRangeBounds(g, RangeName.cover, &start, &end);
    }
    if (end <= start) return abi.ERR_UNSUPPORTED;
    o.* = @floatCast((point - start) / (end - start));
    return abi.OK;
}
fn timelineAxisFromWord(word: []const u8) ?c_int {
    if (eqCiSlice(word, "block")) return 0;
    if (eqCiSlice(word, "inline")) return 1;
    if (eqCiSlice(word, "x")) return 2;
    if (eqCiSlice(word, "y")) return 3;
    return null;
}
export fn if_anim_parse_timeline_axis(s: ?[*:0]const u8, out_axis: ?*c_int) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out_axis orelse return abi.ERR_INVALID;
    o.* = timelineAxisFromWord(trimSlice(text[0..c.strlen(text)])) orelse return abi.ERR_PARSE;
    return abi.OK;
}
fn isDashedIdent(s: []const u8) bool {
    if (s.len < 3 or s[0] != '-' or s[1] != '-') return false;
    if (isDigit(s[2])) return false;
    for (s[2..]) |ch| if (!isIdent(ch)) return false;
    return true;
}
export fn if_anim_parse_timeline_names(s: ?[*:0]const u8, out: ?[*][64]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "none")) return abi.OK;
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(whole, &parts);
    if (n == 0 or n > 16) return abi.ERR_PARSE;
    for (0..n) |i| {
        if (!isDashedIdent(parts[i]) or parts[i].len >= 64) return abi.ERR_PARSE;
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            @memset(&arr[i], 0);
            copyTo(&arr[i], 64, parts[i]);
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
fn parseNamedTimelineDef(s: []const u8, kind: c_int, out: *AnimTimeline) bool {
    const nan_bits: u32 = 0x7fc00000;
    const nan_val: f32 = @bitCast(nan_bits);
    out.* = .{ .kind = kind, .axis = 0, .scroller = 2, .inset_start_pct = if (kind == 3) nan_val else 0, .inset_start_px = 0, .inset_end_pct = if (kind == 3) nan_val else 0, .inset_end_px = 0, .name = @splat(0) };
    const whole = trimSlice(s);
    if (eqCiSlice(whole, "none")) {
        out.kind = 1;
        return true;
    }
    var toks: [4][]const u8 = undefined;
    var n: usize = 0;
    var i: usize = 0;
    while (i < whole.len) {
        while (i < whole.len and isSpace(whole[i])) i += 1;
        if (i >= whole.len) break;
        const start = i;
        while (i < whole.len and !isSpace(whole[i])) i += 1;
        if (n >= 4) return false;
        toks[n] = whole[start..i];
        n += 1;
    }
    if (n == 0 or n > 2) return false;
    var idx: usize = 0;
    if (isDashedIdent(toks[0])) {
        if (toks[0].len >= 64) return false;
        copyTo(&out.name, 64, toks[0]);
        idx = 1;
    } else if (timelineAxisFromWord(toks[0]) == null) {
        return false;
    }
    if (idx < n) {
        out.axis = timelineAxisFromWord(toks[idx]) orelse return false;
        idx += 1;
    }
    return idx == n and out.name[0] != 0;
}
export fn if_anim_parse_scroll_timeline(s: ?[*:0]const u8, out: ?*AnimTimeline) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!parseNamedTimelineDef(text[0..c.strlen(text)], 2, o)) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_anim_parse_view_timeline(s: ?[*:0]const u8, out: ?*AnimTimeline) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!parseNamedTimelineDef(text[0..c.strlen(text)], 3, o)) return abi.ERR_PARSE;
    return abi.OK;
}
fn parseTimelineList(s: ?[*:0]const u8, kind: c_int, out: ?[*]AnimTimeline, cap: usize, out_len: ?*usize) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (eqCiSlice(whole, "none")) return abi.OK;
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(whole, &parts);
    if (n == 0 or n > 16) return abi.ERR_PARSE;
    for (0..n) |i| {
        var tl: AnimTimeline = undefined;
        if (!parseNamedTimelineDef(parts[i], kind, &tl)) return abi.ERR_PARSE;
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i] = tl;
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_anim_timeline_scope_allows(scope: ?[*:0]const u8, name: ?[*:0]const u8) callconv(.c) c_int {
    const scope_text = scope orelse return 0;
    const name_text = name orelse return 0;
    const whole = trimSlice(scope_text[0..c.strlen(scope_text)]);
    if (eqCiSlice(whole, "all")) return 1;
    if (eqCiSlice(whole, "none")) return 0;
    var names: [16][64]u8 = undefined;
    var count: usize = 0;
    if (if_anim_parse_timeline_names(scope, &names, 16, &count) != abi.OK) return 0;
    const want = name_text[0..c.strlen(name_text)];
    for (0..count) |i| {
        const got = sliceZ(&names[i]);
        if (got.len == want.len) {
            var same = true;
            for (got, want) |a, b| if (a != b) {
                same = false;
            };
            if (same) return 1;
        }
    }
    return 0;
}
export fn if_anim_timeline_axis_is_horizontal(axis: c_int, writing_vertical: bool) callconv(.c) c_int {
    return switch (axis) {
        2 => 1,
        3 => 0,
        1 => if (writing_vertical) @as(c_int, 0) else 1,
        else => if (writing_vertical) @as(c_int, 1) else 0,
    };
}
export fn if_anim_parse_view_timeline_inset(s: ?[*:0]const u8, out: ?*AnimTimeline) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var toks: [4][]const u8 = undefined;
    const n = splitWsParen(whole, &toks, 4) orelse return abi.ERR_PARSE;
    if (n == 0 or n > 2) return abi.ERR_PARSE;
    const nan_bits: u32 = 0x7fc00000;
    const nan_val: f32 = @bitCast(nan_bits);
    var insets: [2]struct { pct: f32, px: f32 } = .{ .{ .pct = nan_val, .px = 0 }, .{ .pct = nan_val, .px = 0 } };
    for (0..n) |k| {
        if (eqCiSlice(toks[k], "auto")) continue;
        var pct: f64 = 0;
        var px: f64 = 0;
        if (!parsePctOrPx(toks[k], &pct, &px)) return abi.ERR_PARSE;
        insets[k] = .{ .pct = @floatCast(pct), .px = @floatCast(px) };
    }
    o.inset_start_pct = insets[0].pct;
    o.inset_start_px = insets[0].px;
    if (n == 2) {
        o.inset_end_pct = insets[1].pct;
        o.inset_end_px = insets[1].px;
    } else {
        o.inset_end_pct = insets[0].pct;
        o.inset_end_px = insets[0].px;
    }
    return abi.OK;
}
const NamedTimelineEntry = extern struct { name: [64]u8, timeline: AnimTimeline, scope_depth: c_int, source_id: c_int };
export fn if_anim_named_timeline_entry(def: ?*const AnimTimeline, scope_depth: c_int, source_id: c_int, out: ?*NamedTimelineEntry) callconv(.c) c_int {
    const d = def orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (d.name[0] == 0) return abi.ERR_INVALID;
    _ = c.memset(o, 0, @sizeOf(NamedTimelineEntry));
    o.name = d.name;
    o.timeline = d.*;
    o.scope_depth = scope_depth;
    o.source_id = source_id;
    return abi.OK;
}
export fn if_anim_resolve_named_timeline(entries: ?[*]const NamedTimelineEntry, count: usize, name: ?[*:0]const u8, out: ?*AnimTimeline, out_source_id: ?*c_int) callconv(.c) c_int {
    const name_text = name orelse return abi.ERR_INVALID;
    const want = name_text[0..c.strlen(name_text)];
    if (count > 0 and entries == null) return abi.ERR_INVALID;
    var best: ?usize = null;
    for (0..count) |i| {
        const entry_name = sliceZ(&entries.?[i].name);
        if (entry_name.len != want.len) continue;
        var same = true;
        for (entry_name, want) |a, b| if (a != b) { same = false; };
        if (!same) continue;
        if (best == null or entries.?[i].scope_depth <= entries.?[best.?].scope_depth) best = i;
    }
    const idx = best orelse return abi.ERR_NOT_FOUND;
    if (out) |o| o.* = entries.?[idx].timeline;
    if (out_source_id) |o| o.* = entries.?[idx].source_id;
    return abi.OK;
}
export fn if_anim_timeline_progress_named(entries: ?[*]const NamedTimelineEntry, count: usize, timeline: ?*const AnimTimeline, range: ?*const AnimRange, scroll_offset: f32, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const tl = timeline orelse return abi.ERR_INVALID;
    if (tl.kind != 4) {
        return if_anim_timeline_progress(tl, range, scroll_offset, scrollport_size, content_size, subject_start, subject_size, out_progress, out_phase);
    }
    var resolved: AnimTimeline = undefined;
    var name_buf: [64]u8 = tl.name;
    const rc = if_anim_resolve_named_timeline(entries, count, @ptrCast(&name_buf), &resolved, null);
    if (rc != abi.OK) return rc;
    return if_anim_timeline_progress(&resolved, range, scroll_offset, scrollport_size, content_size, subject_start, subject_size, out_progress, out_phase);
}
const AnimationEx = extern struct { anim: Animation, timeline: AnimTimeline, range: AnimRange };
fn defaultAnimRange() AnimRange {
    return .{ .start_name = RangeName.normal, .start_pct = 0, .start_offset = 0, .end_name = RangeName.normal, .end_pct = 100, .end_offset = 0 };
}
export fn if_anim_parse_animation_ex(s: ?[*:0]const u8, out: ?*AnimationEx) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    o.range = defaultAnimRange();
    if (!parseAnimationSliceTl(trimSlice(text[0..c.strlen(text)]), &o.anim, &o.timeline)) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_anim_parse_animation_list_ex(s: ?[*:0]const u8, out: ?[*]AnimationEx, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(text[0..c.strlen(text)], &parts);
    if (n > 16) return abi.ERR_INVALID;
    for (0..n) |i| {
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i].range = defaultAnimRange();
            if (!parseAnimationSliceTl(parts[i], &arr[i].anim, &arr[i].timeline)) return abi.ERR_PARSE;
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_anim_longhands_ex(name: ?[*:0]const u8, duration: ?[*:0]const u8, delay: ?[*:0]const u8, timing: ?[*:0]const u8, iteration: ?[*:0]const u8, direction: ?[*:0]const u8, fill: ?[*:0]const u8, play_state: ?[*:0]const u8, timeline: ?[*:0]const u8, range: ?[*:0]const u8, out: ?[*]AnimationEx, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var anims: [16]Animation = undefined;
    var count: usize = 0;
    const rc = if_anim_longhands(name, duration, delay, timing, iteration, direction, fill, play_state, &anims, 16, &count);
    if (rc != abi.OK) return rc;
    for (0..count) |i| {
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i].anim = anims[i];
            arr[i].timeline = .{ .kind = 0, .axis = 0, .scroller = 0, .inset_start_pct = 0, .inset_start_px = 0, .inset_end_pct = 0, .inset_end_px = 0, .name = @splat(0) };
            arr[i].range = defaultAnimRange();
            var buf: [1024]u8 = undefined;
            if (timeline != null) {
                const part = longhandPart(timeline, i, "auto", &buf);
                var part_buf: [1024]u8 = undefined;
                @memcpy(part_buf[0..part.len], part);
                part_buf[part.len] = 0;
                if (if_anim_parse_animation_timeline(@ptrCast(&part_buf), &arr[i].timeline) != abi.OK) return abi.ERR_PARSE;
            }
            if (range != null) {
                const part = longhandPart(range, i, "normal", &buf);
                var part_buf: [1024]u8 = undefined;
                @memcpy(part_buf[0..part.len], part);
                part_buf[part.len] = 0;
                if (if_anim_parse_animation_range_ex(@ptrCast(&part_buf), &arr[i].range) != abi.OK) return abi.ERR_PARSE;
            }
        }
    }
    len_ptr.* = count;
    return abi.OK;
}

const RegisteredPropertyAlt = extern struct { kind: c_int, multiplier: c_int, ident: [32]u8 };
const RegisteredProperty = extern struct { name: [64]u8, syntax: [128]u8, initial_value: [512]u8, inherits: bool, has_initial: bool, alt_count: c_int, alts: [8]RegisteredPropertyAlt };
fn containsVarFn(s: []const u8) bool {
    if (s.len < 4) return false;
    for (0..s.len - 3) |i| {
        if (eqCiSlice(s[i .. i + 3], "var") and s[i + 3] == '(') return true;
        if (i + 4 < s.len and eqCiSlice(s[i .. i + 4], "env(")) return true;
        if (i + 5 < s.len and eqCiSlice(s[i .. i + 5], "attr(")) return true;
    }
    return false;
}
fn syntaxKindFromName(name: []const u8) ?c_int {
    if (eqCiSlice(name, "length")) return 1;
    if (eqCiSlice(name, "percentage")) return 2;
    if (eqCiSlice(name, "length-percentage")) return 3;
    if (eqCiSlice(name, "number")) return 4;
    if (eqCiSlice(name, "integer")) return 5;
    if (eqCiSlice(name, "angle")) return 6;
    if (eqCiSlice(name, "time")) return 7;
    if (eqCiSlice(name, "frequency")) return 8;
    if (eqCiSlice(name, "resolution")) return 9;
    if (eqCiSlice(name, "color")) return 10;
    if (eqCiSlice(name, "image")) return 11;
    if (eqCiSlice(name, "url")) return 12;
    if (eqCiSlice(name, "transform-function")) return 13;
    if (eqCiSlice(name, "transform-list")) return 14;
    if (eqCiSlice(name, "custom-ident")) return 15;
    return null;
}
fn parsePropertySyntax(syntax: []const u8, out: *RegisteredProperty) bool {
    const whole = trimSlice(syntax);
    out.alt_count = 0;
    if (whole.len == 0) return false;
    if (eqCiSlice(whole, "*")) {
        out.alts[0] = .{ .kind = 0, .multiplier = 0, .ident = @splat(0) };
        out.alt_count = 1;
        return true;
    }
    var start: usize = 0;
    var count: usize = 0;
    while (true) {
        var end = whole.len;
        var i = start;
        while (i < whole.len) : (i += 1) {
            if (whole[i] == '|') {
                end = i;
                break;
            }
        }
        const part = trimSlice(whole[start..end]);
        if (part.len == 0 or count >= 8) return false;
        var body = part;
        var multiplier: c_int = 0;
        if (body[body.len - 1] == '+' or body[body.len - 1] == '#') {
            multiplier = if (body[body.len - 1] == '+') 1 else 2;
            body = trimSlice(body[0 .. body.len - 1]);
            if (body.len == 0) return false;
        }
        var alt = RegisteredPropertyAlt{ .kind = 0, .multiplier = multiplier, .ident = @splat(0) };
        if (body[0] == '<') {
            if (body.len < 3 or body[body.len - 1] != '>') return false;
            alt.kind = syntaxKindFromName(trimSlice(body[1 .. body.len - 1])) orelse return false;
        } else {
            if (eqCiSlice(body, "default") or eqCiSlice(body, "initial") or eqCiSlice(body, "inherit") or eqCiSlice(body, "unset") or eqCiSlice(body, "revert") or eqCiSlice(body, "revert-layer")) return false;
            if (!(isAlpha(body[0]) or body[0] == '_' or body[0] == '-' or body[0] >= 128)) return false;
            for (body) |ch| if (!isIdent(ch)) return false;
            if (body.len >= 32) return false;
            alt.kind = 15;
            copyTo(&alt.ident, 32, body);
        }
        out.alts[count] = alt;
        count += 1;
        if (end >= whole.len) break;
        start = end + 1;
    }
    out.alt_count = @intCast(count);
    return count > 0;
}
fn isLengthUnit(unit: []const u8) bool {
    const units = [_][]const u8{ "px", "em", "rem", "ex", "ch", "cap", "ic", "lh", "rlh", "vw", "vh", "vmin", "vmax", "vi", "vb", "svw", "svh", "lvw", "lvh", "dvw", "dvh", "cqw", "cqh", "cqi", "cqb", "cqmin", "cqmax", "cm", "mm", "q", "in", "pt", "pc" };
    for (units) |u| if (eqCiSlice(unit, u)) return true;
    return false;
}
fn validateLengthPct(value: []const u8, allow_length: bool, allow_pct: bool, font: f64, basis: f64) bool {
    const v = trimSlice(value);
    if (startsCalcFn(v)) {
        var res: CalcVal = .{};
        if (!evalCalcSlice(v, font, basis, &res)) return false;
        if (res.deg != 0 or res.sec != 0) return false;
        if (res.pct != 0 and !allow_pct) return false;
        if (res.px != 0 and !allow_length) return false;
        if (res.num != 0 and (res.px != 0 or res.pct != 0)) return false;
        if (res.num != 0 and res.px == 0 and res.pct == 0) return res.num == 0;
        return true;
    }
    var p: [*]const u8 = @ptrCast(v.ptr);
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    const consumed: usize = @intCast(@intFromPtr(p) - @intFromPtr(v.ptr));
    const unit = trimSlice(v[consumed..]);
    if (unit.len == 0) return num == 0 and allow_length;
    if (eqCiSlice(unit, "%")) return allow_pct;
    return allow_length and isLengthUnit(unit);
}
fn validateNumberValue(value: []const u8, integer: bool, font: f64) bool {
    const v = trimSlice(value);
    if (startsCalcFn(v)) {
        var res: CalcVal = .{};
        if (!evalCalcSlice(v, font, 0, &res)) return false;
        if (res.px != 0 or res.pct != 0 or res.deg != 0 or res.sec != 0) return false;
        if (integer) return res.num == floor(res.num);
        return true;
    }
    var p: [*]const u8 = @ptrCast(v.ptr);
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    const consumed: usize = @intCast(@intFromPtr(p) - @intFromPtr(v.ptr));
    if (trimSlice(v[consumed..]).len != 0) return false;
    if (integer) return num == floor(num);
    return true;
}
fn validateUnitValue(value: []const u8, units: []const []const u8) bool {
    const v = trimSlice(value);
    var p: [*]const u8 = @ptrCast(v.ptr);
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    const consumed: usize = @intCast(@intFromPtr(p) - @intFromPtr(v.ptr));
    const unit = trimSlice(v[consumed..]);
    for (units) |u| if (eqCiSlice(unit, u)) return true;
    return false;
}
fn validateUnitCalc(value: []const u8, units: []const []const u8) bool {
    const v = trimSlice(value);
    if (startsCalcFn(v)) {
        const open = blk: {
            for (v, 0..) |ch, i| if (ch == '(') break :blk i;
            break :blk v.len;
        };
        if (open >= v.len or v[v.len - 1] != ')') return false;
        return validateUnitValue(trimSlice(v[open + 1 .. v.len - 1]), units);
    }
    return validateUnitValue(v, units);
}
fn countTransformFunctions(value: []const u8) usize {
    var count: usize = 0;
    var i: usize = 0;
    var depth: i32 = 0;
    while (i < value.len) : (i += 1) {
        const ch = value[i];
        if (ch == '(') {
            if (depth == 0) count += 1;
            depth += 1;
        } else if (ch == ')') {
            depth -= 1;
        }
    }
    return count;
}
fn validateSingleRegistered(alt: RegisteredPropertyAlt, value: []const u8, font: f64, basis: f64) bool {
    const v = trimSlice(value);
    if (v.len == 0) return false;
    switch (alt.kind) {
        0 => return true,
        1 => return validateLengthPct(v, true, false, font, basis),
        2 => return validateLengthPct(v, false, true, font, basis),
        3 => return validateLengthPct(v, true, true, font, basis),
        4 => return validateNumberValue(v, false, font),
        5 => return validateNumberValue(v, true, font),
        6 => {
            if (startsCalcFn(v)) {
                var res: CalcVal = .{};
                return evalCalcSlice(v, font, 0, &res) and res.px == 0 and res.pct == 0 and res.sec == 0 and res.num == 0;
            }
            return validateUnitValue(v, &[_][]const u8{ "deg", "grad", "rad", "turn" });
        },
        7 => {
            var sec: f64 = 0;
            if (parseTimeSlice(v, &sec)) return true;
            if (startsCalcFn(v)) {
                var res: CalcVal = .{};
                return evalCalcSlice(v, font, 0, &res) and res.px == 0 and res.pct == 0 and res.deg == 0 and res.num == 0;
            }
            return false;
        },
        8 => return validateUnitCalc(v, &[_][]const u8{ "hz", "khz" }),
        9 => return validateUnitCalc(v, &[_][]const u8{ "dpi", "dpcm", "dppx", "x" }),
        10 => {
            if (eqCiSlice(v, "currentcolor") or eqCiSlice(v, "currentColor")) return true;
            var col: u32 = 0;
            if (parseColorSlice(v, &col)) return true;
            var cf: ColorF = undefined;
            return parseColorComponents(v, &cf);
        },
        11 => {
            const fns = [_][]const u8{ "url(", "linear-gradient(", "radial-gradient(", "conic-gradient(", "repeating-linear-gradient(", "repeating-radial-gradient(", "repeating-conic-gradient(", "image-set(", "cross-fade(", "element(", "paint(" };
            for (fns) |f| {
                if (v.len > f.len and eqCiSlice(v[0..f.len], f) and v[v.len - 1] == ')') return true;
            }
            return false;
        },
        12 => return v.len > 5 and eqCiSlice(v[0..4], "url(") and v[v.len - 1] == ')',
        13, 14 => {
            if (eqCiSlice(v, "none")) return false;
            var tval: Value = zeroValue();
            if (!parseTransformSlice(v, font, basis, &tval)) return false;
            if (tval.transform_len <= 0) return false;
            if (alt.kind == 13) return countTransformFunctions(v) == 1;
            return countTransformFunctions(v) >= 1;
        },
        15 => {
            const want = sliceZ(&alt.ident);
            if (want.len > 0) {
                if (v.len != want.len) return false;
                for (v, want) |a, b| if (a != b) return false;
                return true;
            }
            if (eqCiSlice(v, "default") or eqCiSlice(v, "initial") or eqCiSlice(v, "inherit") or eqCiSlice(v, "unset") or eqCiSlice(v, "revert") or eqCiSlice(v, "revert-layer")) return false;
            if (!(isAlpha(v[0]) or v[0] == '_' or v[0] == '-' or v[0] >= 128)) return false;
            for (v) |ch| if (!isIdent(ch)) return false;
            return true;
        },
        else => return false,
    }
}
fn validateRegisteredValue(prop: *const RegisteredProperty, value: []const u8, font: f64, basis: f64) bool {
    const v = trimSlice(value);
    if (v.len == 0) return false;
    const count: usize = if (prop.alt_count > 0) @intCast(prop.alt_count) else 0;
    for (0..@min(count, 8)) |i| {
        const alt = prop.alts[i];
        if (alt.kind == 0) return true;
        if (alt.multiplier == 0) {
            if (validateSingleRegistered(alt, v, font, basis)) return true;
        } else if (alt.multiplier == 1) {
            var toks: [32][]const u8 = undefined;
            const n = tokenize(v, &toks);
            if (n == 0) continue;
            var ok = true;
            for (toks[0..n]) |tok| if (!validateSingleRegistered(alt, tok, font, basis)) { ok = false; };
            if (ok) return true;
        } else {
            var parts: [16][]const u8 = undefined;
            const n = splitTopLevel(v, &parts);
            if (n == 0) continue;
            var ok = true;
            for (parts[0..n]) |part| if (!validateSingleRegistered(alt, part, font, basis)) { ok = false; };
            if (ok) return true;
        }
    }
    return false;
}
fn isComputationallyIndependent(prop: *const RegisteredProperty, value: []const u8) bool {
    _ = prop;
    if (containsVarFn(value)) return false;
    const dependent = [_][]const u8{ "em", "rem", "ex", "ch", "cap", "ic", "lh", "rlh", "vw", "vh", "vmin", "vmax", "vi", "vb", "svw", "svh", "lvw", "lvh", "dvw", "dvh", "cqw", "cqh", "cqi", "cqb", "cqmin", "cqmax" };
    var i: usize = 0;
    while (i < value.len) {
        if (isAlpha(value[i])) {
            const start = i;
            while (i < value.len and (isAlpha(value[i]) or value[i] == '-')) i += 1;
            const word = value[start..i];
            for (dependent) |u| if (eqCiSlice(word, u)) return false;
            continue;
        }
        i += 1;
    }
    return true;
}
fn finishRegisteredProperty(out: *RegisteredProperty, syntax: ?[]const u8, inherits: ?bool, initial: ?[]const u8) bool {
    const syn = syntax orelse return false;
    const inh = inherits orelse return false;
    if (syn.len >= 128) return false;
    copyTo(&out.syntax, 128, syn);
    out.inherits = inh;
    if (!parsePropertySyntax(syn, out)) return false;
    const universal = out.alt_count == 1 and out.alts[0].kind == 0;
    if (initial) |init| {
        const v = trimSlice(init);
        if (v.len == 0 or v.len >= 512) return false;
        copyTo(&out.initial_value, 512, v);
        out.has_initial = true;
        if (!universal) {
            if (!validateRegisteredValue(out, v, 16, 0)) return false;
            if (!isComputationallyIndependent(out, v)) return false;
        }
    } else {
        out.has_initial = false;
        if (!universal) return false;
    }
    return true;
}
fn parsePropertyDescriptors(name: []const u8, block: []const u8, out: *RegisteredProperty) bool {
    if (!isDashedIdent(name) or name.len >= 64) return false;
    _ = c.memset(out, 0, @sizeOf(RegisteredProperty));
    copyTo(&out.name, 64, name);
    var syntax: ?[]const u8 = null;
    var inherits: ?bool = null;
    var initial: ?[]const u8 = null;
    var rest = trimSlice(block);
    if (rest.len >= 2 and rest[0] == '{' and rest[rest.len - 1] == '}') rest = trimSlice(rest[1 .. rest.len - 1]);
    var i: usize = 0;
    while (i < rest.len) {
        while (i < rest.len and (isSpace(rest[i]) or rest[i] == ';')) i += 1;
        if (i >= rest.len) break;
        const decl_start = i;
        var depth: i32 = 0;
        var quote: u8 = 0;
        while (i < rest.len) : (i += 1) {
            const ch = rest[i];
            if (quote != 0) {
                if (ch == quote) quote = 0;
                continue;
            }
            if (ch == '"' or ch == '\'') quote = ch;
            if (ch == '(') depth += 1;
            if (ch == ')') depth -= 1;
            if (ch == ';' and depth == 0) break;
        }
        const decl = trimSlice(rest[decl_start..i]);
        if (i < rest.len and rest[i] == ';') i += 1;
        if (decl.len == 0) continue;
        const colon = indexOfByte(decl, ':') orelse continue;
        const prop = trimSlice(decl[0..colon]);
        const value = trimSlice(decl[colon + 1 ..]);
        if (eqCiSlice(prop, "syntax")) {
            if (value.len < 2 or (value[0] != '"' and value[0] != '\'') or value[value.len - 1] != value[0]) return false;
            syntax = value[1 .. value.len - 1];
        } else if (eqCiSlice(prop, "inherits")) {
            if (eqCiSlice(value, "true")) {
                inherits = true;
            } else if (eqCiSlice(value, "false")) {
                inherits = false;
            } else return false;
        } else if (eqCiSlice(prop, "initial-value")) {
            initial = value;
        }
    }
    return finishRegisteredProperty(out, syntax, inherits, initial);
}
fn indexOfByte(s: []const u8, byte: u8) ?usize {
    for (s, 0..) |ch, i| if (ch == byte) return i;
    return null;
}
export fn if_anim_parse_property_descriptors(name: ?[*:0]const u8, descriptors: ?[*:0]const u8, out: ?*RegisteredProperty) callconv(.c) c_int {
    const name_text = name orelse return abi.ERR_INVALID;
    const desc_text = descriptors orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!parsePropertyDescriptors(trimSlice(name_text[0..c.strlen(name_text)]), desc_text[0..c.strlen(desc_text)], o)) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_anim_parse_property_rule(s: ?[*:0]const u8, out: ?*RegisteredProperty) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    if (whole.len < 10 or !eqCiSlice(whole[0..9], "@property")) return abi.ERR_PARSE;
    var i: usize = 9;
    if (!isSpace(whole[i])) return abi.ERR_PARSE;
    while (i < whole.len and isSpace(whole[i])) i += 1;
    const name_start = i;
    while (i < whole.len and !isSpace(whole[i]) and whole[i] != '{') i += 1;
    const name = whole[name_start..i];
    while (i < whole.len and isSpace(whole[i])) i += 1;
    if (i >= whole.len or whole[i] != '{') return abi.ERR_PARSE;
    const block_start = i;
    var depth: i32 = 0;
    var quote: u8 = 0;
    var block_end: ?usize = null;
    while (i < whole.len) : (i += 1) {
        const ch = whole[i];
        if (quote != 0) {
            if (ch == quote) quote = 0;
            continue;
        }
        if (ch == '"' or ch == '\'') quote = ch;
        if (ch == '{') depth += 1;
        if (ch == '}') {
            depth -= 1;
            if (depth == 0) {
                block_end = i;
                break;
            }
        }
    }
    const end = block_end orelse return abi.ERR_PARSE;
    if (trimSlice(whole[end + 1 ..]).len != 0) return abi.ERR_PARSE;
    if (!parsePropertyDescriptors(name, whole[block_start .. end + 1], o)) return abi.ERR_PARSE;
    return abi.OK;
}
export fn if_anim_parse_property_rules(css: ?[*:0]const u8, out: ?[*]RegisteredProperty, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    const whole = text[0..c.strlen(text)];
    var count: usize = 0;
    var i: usize = 0;
    while (i + 9 <= whole.len) {
        if (eqCiSlice(whole[i .. i + 9], "@property") and (i == 0 or !isIdent(whole[i - 1]))) {
            var j = i;
            var depth: i32 = 0;
            var quote: u8 = 0;
            var started = false;
            var rule_end: ?usize = null;
            while (j < whole.len) : (j += 1) {
                const ch = whole[j];
                if (quote != 0) {
                    if (ch == quote) quote = 0;
                    continue;
                }
                if (ch == '"' or ch == '\'') quote = ch;
                if (ch == '{') {
                    depth += 1;
                    started = true;
                }
                if (ch == '}' and started) {
                    depth -= 1;
                    if (depth == 0) {
                        rule_end = j;
                        break;
                    }
                }
            }
            const end = rule_end orelse break;
            var prop: RegisteredProperty = undefined;
            var buf: [2048]u8 = undefined;
            const rule = whole[i .. end + 1];
            if (rule.len < buf.len) {
                @memcpy(buf[0..rule.len], rule);
                buf[rule.len] = 0;
                if (if_anim_parse_property_rule(@ptrCast(&buf), &prop) == abi.OK) {
                    if (out) |arr| {
                        if (count >= cap) return abi.ERR_INVALID;
                        arr[count] = prop;
                    }
                    count += 1;
                }
            }
            i = end + 1;
            continue;
        }
        i += 1;
    }
    len_ptr.* = count;
    return abi.OK;
}
export fn if_anim_validate_registered_value(prop: ?*const RegisteredProperty, value: ?[*:0]const u8, font_size: f32, percent_basis: f32) callconv(.c) bool {
    const pr = prop orelse return false;
    const text = value orelse return false;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    return validateRegisteredValue(pr, text[0..c.strlen(text)], font, percent_basis);
}
fn writeTextOut(text: []const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (text.len + 1 > cap) return abi.ERR_INVALID;
    @memcpy(o[0..text.len], text);
    o[text.len] = 0;
    if (out_len) |len_ptr| len_ptr.* = text.len;
    return abi.OK;
}
export fn if_anim_registered_initial(prop: ?*const RegisteredProperty, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const pr = prop orelse return abi.ERR_INVALID;
    if (!pr.has_initial) return abi.ERR_NOT_FOUND;
    return writeTextOut(sliceZ(&pr.initial_value), out, cap, out_len);
}
export fn if_anim_registered_value_or_initial(prop: ?*const RegisteredProperty, value: ?[*:0]const u8, inherited_value: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const pr = prop orelse return abi.ERR_INVALID;
    if (value) |v| {
        const text = trimSlice(v[0..c.strlen(v)]);
        if (text.len > 0 and !eqCiSlice(text, "initial") and !eqCiSlice(text, "inherit") and !eqCiSlice(text, "unset") and !eqCiSlice(text, "revert") and validateRegisteredValue(pr, text, 16, 0)) {
            return writeTextOut(text, out, cap, out_len);
        }
        if (eqCiSlice(text, "initial")) {
            if (pr.has_initial) return writeTextOut(sliceZ(&pr.initial_value), out, cap, out_len);
            return abi.ERR_NOT_FOUND;
        }
    }
    if (pr.inherits) {
        if (inherited_value) |iv| {
            const text = trimSlice(iv[0..c.strlen(iv)]);
            if (text.len > 0 and validateRegisteredValue(pr, text, 16, 0)) return writeTextOut(text, out, cap, out_len);
        }
    }
    if (pr.has_initial) return writeTextOut(sliceZ(&pr.initial_value), out, cap, out_len);
    return abi.ERR_NOT_FOUND;
}
export fn if_anim_resolve_vars_registered(s: ?[*:0]const u8, vars: ?[*]const VarEntry, var_count: usize, registered: ?[*]const RegisteredProperty, registered_count: usize, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (cap == 0) return abi.ERR_INVALID;
    var resolver = VarResolver{ .vars = vars, .count = var_count, .out = o, .cap = cap, .registered = registered, .registered_count = registered_count };
    const rc = resolver.resolveText(text[0..c.strlen(text)]);
    if (rc != abi.OK) return rc;
    o[resolver.len] = 0;
    if (out_len) |len_ptr| len_ptr.* = resolver.len;
    return abi.OK;
}

fn extractLengthPct(value: []const u8, font: f64, basis: f64, out_px: *f64, out_pct: *f64) bool {
    const v = trimSlice(value);
    if (startsCalcFn(v)) {
        var res: CalcVal = .{};
        if (!evalCalcSlice(v, font, basis, &res)) return false;
        out_px.* = res.px + res.num;
        out_pct.* = res.pct;
        return true;
    }
    var buf: [128]u8 = undefined;
    if (v.len >= buf.len) return false;
    @memcpy(buf[0..v.len], v);
    buf[v.len] = 0;
    var p: [*]const u8 = &buf;
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    const unit = trimSlice(sliceZ(p));
    if (eqCiSlice(unit, "%")) {
        out_px.* = 0;
        out_pct.* = num;
        return true;
    }
    var p2: [*]const u8 = &buf;
    var len: f64 = 0;
    if (!parseLength(&p2, font, 0, &len)) return false;
    if (trimSlice(sliceZ(p2)).len != 0) return false;
    out_px.* = len;
    out_pct.* = 0;
    return true;
}
fn extractUnitScaled(value: []const u8, units: []const []const u8, scales: []const f64, out: *f64) bool {
    var v = trimSlice(value);
    if (startsCalcFn(v)) {
        const open = blk: {
            for (v, 0..) |ch, i| if (ch == '(') break :blk i;
            break :blk v.len;
        };
        if (open >= v.len or v[v.len - 1] != ')') return false;
        v = trimSlice(v[open + 1 .. v.len - 1]);
    }
    var buf: [128]u8 = undefined;
    if (v.len >= buf.len) return false;
    @memcpy(buf[0..v.len], v);
    buf[v.len] = 0;
    var p: [*]const u8 = &buf;
    var num: f64 = 0;
    if (!parseNumber(&p, &num)) return false;
    const unit = trimSlice(sliceZ(p));
    for (units, scales) |u, sc| {
        if (eqCiSlice(unit, u)) {
            out.* = num * sc;
            return true;
        }
    }
    return false;
}
fn registeredAltMatches(alt: RegisteredPropertyAlt, from: []const u8, to: []const u8, font: f64, basis: f64) bool {
    if (alt.kind == 0) return true;
    if (alt.multiplier == 0) return validateSingleRegistered(alt, from, font, basis) and validateSingleRegistered(alt, to, font, basis);
    if (alt.multiplier == 1) {
        var ta: [32][]const u8 = undefined;
        var tb: [32][]const u8 = undefined;
        const na = tokenize(from, &ta);
        const nb = tokenize(to, &tb);
        if (na == 0 or nb == 0) return false;
        for (ta[0..na]) |tok| if (!validateSingleRegistered(alt, tok, font, basis)) return false;
        for (tb[0..nb]) |tok| if (!validateSingleRegistered(alt, tok, font, basis)) return false;
        return true;
    }
    var pa: [16][]const u8 = undefined;
    var pb: [16][]const u8 = undefined;
    const na = splitTopLevel(from, &pa);
    const nb = splitTopLevel(to, &pb);
    if (na == 0 or nb == 0) return false;
    for (pa[0..na]) |part| if (!validateSingleRegistered(alt, part, font, basis)) return false;
    for (pb[0..nb]) |part| if (!validateSingleRegistered(alt, part, font, basis)) return false;
    return true;
}
fn interpolateRegisteredSingle(alt: RegisteredPropertyAlt, from: []const u8, to: []const u8, font: f64, basis: f64, t: f64, space: c_int, hue_method: c_int, out: *Value, out_kind: *c_int, out_px: *f64, out_pct: *f64) bool {
    out.* = zeroValue();
    out_px.* = 0;
    out_pct.* = 0;
    switch (alt.kind) {
        1, 2, 3 => {
            var apx: f64 = 0;
            var apct: f64 = 0;
            var bpx: f64 = 0;
            var bpct: f64 = 0;
            if (!extractLengthPct(from, font, basis, &apx, &apct)) return false;
            if (!extractLengthPct(to, font, basis, &bpx, &bpct)) return false;
            out_px.* = apx + (bpx - apx) * t;
            out_pct.* = apct + (bpct - apct) * t;
            out.type = 1;
            out.number = @floatCast(out_px.* + if (basis > 0) out_pct.* * basis / 100 else 0);
            out_kind.* = if (alt.kind == 1) 3 else if (alt.kind == 2) 4 else 5;
            return true;
        },
        4, 5 => {
            var a: Value = zeroValue();
            var b: Value = zeroValue();
            if (!parseValueSlice(from, font, basis, &a)) return false;
            if (!parseValueSlice(to, font, basis, &b)) return false;
            out.type = 0;
            out.number = @floatCast(a.number + (b.number - a.number) * t);
            out_px.* = out.number;
            out_kind.* = if (alt.kind == 4) 1 else 2;
            return true;
        },
        6 => {
            var a: f64 = 0;
            var b: f64 = 0;
            if (!argAngle(from, &a) or !argAngle(to, &b)) return false;
            out.type = 0;
            out.number = @floatCast(a + (b - a) * t);
            out_px.* = out.number;
            out_kind.* = 6;
            return true;
        },
        7 => {
            var a: f64 = 0;
            var b: f64 = 0;
            const a_ok = parseTimeSlice(from, &a) or (startsCalcFn(from) and blk: {
                var res: CalcVal = .{};
                break :blk evalCalcSlice(from, font, 0, &res) and blk2: {
                    a = res.sec;
                    break :blk2 true;
                };
            });
            const b_ok = parseTimeSlice(to, &b) or (startsCalcFn(to) and blk: {
                var res: CalcVal = .{};
                break :blk evalCalcSlice(to, font, 0, &res) and blk2: {
                    b = res.sec;
                    break :blk2 true;
                };
            });
            if (!a_ok or !b_ok) return false;
            out.type = 0;
            out.number = @floatCast(a + (b - a) * t);
            out_px.* = out.number;
            out_kind.* = 7;
            return true;
        },
        8 => {
            var a: f64 = 0;
            var b: f64 = 0;
            if (!extractUnitScaled(from, &[_][]const u8{ "hz", "khz" }, &[_]f64{ 1, 1000 }, &a)) return false;
            if (!extractUnitScaled(to, &[_][]const u8{ "hz", "khz" }, &[_]f64{ 1, 1000 }, &b)) return false;
            out.type = 0;
            out.number = @floatCast(a + (b - a) * t);
            out_px.* = out.number;
            out_kind.* = 8;
            return true;
        },
        9 => {
            var a: f64 = 0;
            var b: f64 = 0;
            if (!extractUnitScaled(from, &[_][]const u8{ "dppx", "x", "dpi", "dpcm" }, &[_]f64{ 1, 1, 1.0 / 96.0, 2.54 / 96.0 }, &a)) return false;
            if (!extractUnitScaled(to, &[_][]const u8{ "dppx", "x", "dpi", "dpcm" }, &[_]f64{ 1, 1, 1.0 / 96.0, 2.54 / 96.0 }, &b)) return false;
            out.type = 0;
            out.number = @floatCast(a + (b - a) * t);
            out_px.* = out.number;
            out_kind.* = 9;
            return true;
        },
        10 => {
            var a: ColorF = undefined;
            var b: ColorF = undefined;
            if (!parseColorComponents(from, &a)) return false;
            if (!parseColorComponents(to, &b)) return false;
            const sp: c_int = if (space >= 0 and space <= CS_XYZ_D50) space else CS_OKLAB;
            out.type = 2;
            out.color = interpolateColorF(a, b, t, sp, hue_method);
            out_kind.* = 10;
            return true;
        },
        13, 14 => {
            var a: Value = zeroValue();
            var b: Value = zeroValue();
            if (!parseTransformSlice(from, font, basis, &a)) return false;
            if (!parseTransformSlice(to, font, basis, &b)) return false;
            interpolate(&a, &b, t, out);
            out_kind.* = 11;
            return true;
        },
        else => return false,
    }
}
export fn if_anim_registered_interpolate(prop: ?*const RegisteredProperty, from_css: ?[*:0]const u8, to_css: ?[*:0]const u8, font_size: f32, percent_basis: f32, t: f32, space: c_int, hue_method: c_int, out: ?*Value, out_kind: ?*c_int, out_px: ?*f32, out_pct: ?*f32, out_text: ?[*]u8, text_cap: usize, out_text_len: ?*usize) callconv(.c) c_int {
    const pr = prop orelse return abi.ERR_INVALID;
    const from_text = from_css orelse return abi.ERR_INVALID;
    const to_text = to_css orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    const from = trimSlice(from_text[0..c.strlen(from_text)]);
    const to = trimSlice(to_text[0..c.strlen(to_text)]);
    const count: usize = if (pr.alt_count > 0) @min(@as(usize, @intCast(pr.alt_count)), 8) else 0;
    var chosen: ?RegisteredPropertyAlt = null;
    for (0..count) |i| {
        if (registeredAltMatches(pr.alts[i], from, to, font, percent_basis)) {
            chosen = pr.alts[i];
            break;
        }
    }
    const alt = chosen orelse return abi.ERR_PARSE;
    var kind: c_int = 0;
    var px: f64 = 0;
    var pct: f64 = 0;
    var done = false;
    if (alt.multiplier == 0 and alt.kind != 0) {
        done = interpolateRegisteredSingle(alt, from, to, font, percent_basis, t, space, hue_method, o, &kind, &px, &pct);
    } else if (alt.multiplier != 0) {
        var ta: [32][]const u8 = undefined;
        var tb: [32][]const u8 = undefined;
        var na: usize = 0;
        var nb: usize = 0;
        if (alt.multiplier == 1) {
            na = tokenize(from, &ta);
            nb = tokenize(to, &tb);
        } else {
            var pa: [16][]const u8 = undefined;
            var pb: [16][]const u8 = undefined;
            na = splitTopLevel(from, &pa);
            nb = splitTopLevel(to, &pb);
            for (0..na) |i| ta[i] = pa[i];
            for (0..nb) |i| tb[i] = pb[i];
        }
        if (na == nb and na > 0 and out_text != null) {
            var buf: [2048]u8 = undefined;
            var len: usize = 0;
            var ok = true;
            for (0..na) |i| {
                var v: Value = zeroValue();
                var k: c_int = 0;
                var ipx: f64 = 0;
                var ipct: f64 = 0;
                if (!interpolateRegisteredSingle(alt, ta[i], tb[i], font, percent_basis, t, space, hue_method, &v, &k, &ipx, &ipct)) {
                    ok = false;
                    break;
                }
                var piece: [256]u8 = undefined;
                const plen = formatRegisteredPiece(&piece, alt.kind, v, ipx, ipct);
                if (plen == 0) {
                    ok = false;
                    break;
                }
                const sep: []const u8 = if (i == 0) "" else if (alt.multiplier == 2) ", " else " ";
                if (len + sep.len + plen >= buf.len) {
                    ok = false;
                    break;
                }
                @memcpy(buf[len .. len + sep.len], sep);
                len += sep.len;
                @memcpy(buf[len .. len + plen], piece[0..plen]);
                len += plen;
                if (i == 0) {
                    o.* = v;
                    px = ipx;
                    pct = ipct;
                }
            }
            if (ok) {
                kind = 12;
                done = true;
                const rc = writeTextOut(buf[0..len], out_text, text_cap, out_text_len);
                if (rc != abi.OK) return rc;
            }
        }
    }
    if (!done) {
        kind = 0;
        const pick = if (t < 0.5) from else to;
        if (!parseValueSlice(pick, font, percent_basis, o)) {
            o.* = zeroValue();
            o.type = 4;
            copyTo(&o.keyword, 32, pick);
        }
        if (out_text != null) {
            const rc = writeTextOut(pick, out_text, text_cap, out_text_len);
            if (rc != abi.OK) return rc;
        }
    } else if (kind != 12 and out_text != null) {
        var piece: [256]u8 = undefined;
        const plen = formatRegisteredPiece(&piece, alt.kind, o.*, px, pct);
        if (plen > 0) {
            const rc = writeTextOut(piece[0..plen], out_text, text_cap, out_text_len);
            if (rc != abi.OK) return rc;
        } else {
            const rc = writeTextOut(if (t < 0.5) from else to, out_text, text_cap, out_text_len);
            if (rc != abi.OK) return rc;
        }
    }
    if (out_kind) |k| k.* = kind;
    if (out_px) |v| v.* = @floatCast(px);
    if (out_pct) |v| v.* = @floatCast(pct);
    return abi.OK;
}
fn formatRegisteredPiece(buf: *[256]u8, alt_kind: c_int, v: Value, px: f64, pct: f64) usize {
    var tmp: [256]u8 = undefined;
    var n: c_int = 0;
    switch (alt_kind) {
        1 => n = c.snprintf(&tmp, tmp.len, "%gpx", px),
        2 => n = c.snprintf(&tmp, tmp.len, "%g%%", pct),
        3 => {
            if (pct == 0) {
                n = c.snprintf(&tmp, tmp.len, "%gpx", px);
            } else if (px == 0) {
                n = c.snprintf(&tmp, tmp.len, "%g%%", pct);
            } else if (px > 0) {
                n = c.snprintf(&tmp, tmp.len, "calc(%g%% + %gpx)", pct, px);
            } else {
                n = c.snprintf(&tmp, tmp.len, "calc(%g%% - %gpx)", pct, -px);
            }
        },
        4, 5 => n = c.snprintf(&tmp, tmp.len, "%g", @as(f64, v.number)),
        6 => n = c.snprintf(&tmp, tmp.len, "%gdeg", @as(f64, v.number)),
        7 => n = c.snprintf(&tmp, tmp.len, "%gs", @as(f64, v.number)),
        8 => n = c.snprintf(&tmp, tmp.len, "%gHz", @as(f64, v.number)),
        9 => n = c.snprintf(&tmp, tmp.len, "%gdppx", @as(f64, v.number)),
        10 => n = c.snprintf(&tmp, tmp.len, "#%02x%02x%02x%02x", (v.color >> 24) & 0xFF, (v.color >> 16) & 0xFF, (v.color >> 8) & 0xFF, v.color & 0xFF),
        else => return 0,
    }
    if (n <= 0) return 0;
    const len: usize = @min(@as(usize, @intCast(n)), 255);
    @memcpy(buf[0..len], tmp[0..len]);
    buf[len] = 0;
    return len;
}

const KeyframeEx = extern struct { offset: f32, range_name: c_int, range_pct: f32, range_offset: f32, has_range: bool, prop_count: c_int, timing: Timing, has_timing: bool, props: [6]KfProp };
const KeyframesEx = extern struct { name: [64]u8, frame_count: c_int, frames: [16]KeyframeEx };
fn zeroKeyframeEx() KeyframeEx {
    var kf: KeyframeEx = undefined;
    _ = c.memset(&kf, 0, @sizeOf(KeyframeEx));
    kf.timing = defaultTiming();
    kf.range_name = RangeName.cover;
    return kf;
}
fn setPropEx(frame: *KeyframeEx, prop: []const u8, value: *const Value) void {
    var i: usize = 0;
    while (i < @as(usize, @intCast(frame.prop_count))) : (i += 1) {
        if (eqCiSlice(sliceZ(&frame.props[i].name), prop)) {
            frame.props[i].value = value.*;
            return;
        }
    }
    if (frame.prop_count >= 6) return;
    const idx: usize = @intCast(frame.prop_count);
    _ = c.memset(&frame.props[idx], 0, @sizeOf(KfProp));
    copyTo(&frame.props[idx].name, 32, prop);
    frame.props[idx].value = value.*;
    frame.prop_count += 1;
}
export fn if_anim_parse_keyframes_ex(css: ?[*:0]const u8, name: ?[*:0]const u8, out: ?*KeyframesEx) callconv(.c) c_int {
    const text = css orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(o, 0, @sizeOf(KeyframesEx));
    const whole = text[0..c.strlen(text)];
    const want: ?[]const u8 = if (name) |n| n[0..c.strlen(n)] else null;
    var pos: usize = 0;
    var found = false;
    while (true) {
        var kname: [64]u8 = undefined;
        @memset(&kname, 0);
        var bs: usize = 0;
        var be: usize = 0;
        var next: usize = 0;
        if (!findKeyframes(whole, pos, &kname, &bs, &be, &next)) break;
        pos = next;
        if (want) |w| {
            if (!std.mem.eql(u8, sliceZ(&kname), w)) continue;
        }
        found = true;
        o.frame_count = 0;
        copyTo(&o.name, 64, sliceZ(&kname));
        const block = whole[bs..be];
        var i: usize = 0;
        while (i < block.len) {
            while (i < block.len and (isSpace(block[i]) or block[i] == ';')) i += 1;
            if (i >= block.len) break;
            const sel_start = i;
            while (i < block.len and block[i] != '{') i += 1;
            if (i >= block.len) return abi.ERR_PARSE;
            const selector = block[sel_start..i];
            i += 1;
            const decl_start = i;
            var depth: i32 = 1;
            while (i < block.len and depth > 0) : (i += 1) {
                if (block[i] == '{') depth += 1;
                if (block[i] == '}') depth -= 1;
            }
            if (depth != 0) return abi.ERR_PARSE;
            const decls = block[decl_start .. i - 1];
            const Sel = struct { offset: f64, has_range: bool, range_name: c_int, range_pct: f64 };
            var sels: [16]Sel = undefined;
            var n_sels: usize = 0;
            var rule_ok = true;
            var sstart: usize = 0;
            var si: usize = 0;
            while (si <= selector.len) : (si += 1) {
                if (si == selector.len or selector[si] == ',') {
                    const part = trimSlice(selector[sstart..si]);
                    sstart = si + 1;
                    if (part.len == 0) continue;
                    if (n_sels >= 16) return abi.ERR_INVALID;
                    if (eqCiSlice(part, "from")) {
                        sels[n_sels] = .{ .offset = 0, .has_range = false, .range_name = RangeName.cover, .range_pct = 0 };
                    } else if (eqCiSlice(part, "to")) {
                        sels[n_sels] = .{ .offset = 1, .has_range = false, .range_name = RangeName.cover, .range_pct = 100 };
                    } else {
                        var toks: [4][]const u8 = undefined;
                        var nt: usize = 0;
                        var ti: usize = 0;
                        while (ti < part.len) {
                            while (ti < part.len and isSpace(part[ti])) ti += 1;
                            if (ti >= part.len) break;
                            const ts = ti;
                            while (ti < part.len and !isSpace(part[ti])) ti += 1;
                            if (nt >= 4) break;
                            toks[nt] = part[ts..ti];
                            nt += 1;
                        }
                        if (nt == 1 and toks[0].len > 1 and toks[0][toks[0].len - 1] == '%') {
                            var buf: [64]u8 = undefined;
                            if (toks[0].len >= buf.len) {
                                rule_ok = false;
                                break;
                            }
                            @memcpy(buf[0..toks[0].len], toks[0]);
                            buf[toks[0].len] = 0;
                            var p: [*]const u8 = &buf;
                            var num: f64 = 0;
                            if (!parseNumber(&p, &num) or num < 0 or num > 100) {
                                rule_ok = false;
                                break;
                            }
                            sels[n_sels] = .{ .offset = num / 100.0, .has_range = false, .range_name = RangeName.cover, .range_pct = num };
                        } else if (nt == 2 and rangeNameFromWord(toks[0]) != null and toks[1].len > 1 and toks[1][toks[1].len - 1] == '%') {
                            var buf: [64]u8 = undefined;
                            if (toks[1].len >= buf.len) {
                                rule_ok = false;
                                break;
                            }
                            @memcpy(buf[0..toks[1].len], toks[1]);
                            buf[toks[1].len] = 0;
                            var p: [*]const u8 = &buf;
                            var num: f64 = 0;
                            if (!parseNumber(&p, &num)) {
                                rule_ok = false;
                                break;
                            }
                            sels[n_sels] = .{ .offset = -1, .has_range = true, .range_name = rangeNameFromWord(toks[0]).?, .range_pct = num };
                        } else {
                            rule_ok = false;
                            break;
                        }
                    }
                    n_sels += 1;
                }
            }
            if (!rule_ok or n_sels == 0) continue;
            var frame_indices: [16]usize = undefined;
            for (0..n_sels) |oi| {
                var idx: ?usize = null;
                var fi: usize = 0;
                while (fi < @as(usize, @intCast(o.frame_count))) : (fi += 1) {
                    const fr = o.frames[fi];
                    if (fr.has_range == sels[oi].has_range) {
                        if (sels[oi].has_range) {
                            if (fr.range_name == sels[oi].range_name and fabs(fr.range_pct - sels[oi].range_pct) < 0.000001) idx = fi;
                        } else if (fabs(fr.offset - sels[oi].offset) < 0.000001) idx = fi;
                    }
                }
                if (idx == null) {
                    if (o.frame_count >= 16) return abi.ERR_INVALID;
                    idx = @intCast(o.frame_count);
                    o.frames[idx.?] = zeroKeyframeEx();
                    o.frames[idx.?].offset = @floatCast(sels[oi].offset);
                    o.frames[idx.?].has_range = sels[oi].has_range;
                    o.frames[idx.?].range_name = sels[oi].range_name;
                    o.frames[idx.?].range_pct = @floatCast(sels[oi].range_pct);
                    o.frame_count += 1;
                }
                frame_indices[oi] = idx.?;
            }
            var dstart: usize = 0;
            var di: usize = 0;
            var pdepth: i32 = 0;
            while (di <= decls.len) : (di += 1) {
                if (di < decls.len and decls[di] == '(') pdepth += 1;
                if (di < decls.len and decls[di] == ')') pdepth -= 1;
                if (di == decls.len or (decls[di] == ';' and pdepth == 0)) {
                    const decl = trimSlice(decls[dstart..di]);
                    dstart = di + 1;
                    if (decl.len == 0) continue;
                    var colon: ?usize = null;
                    var cd: i32 = 0;
                    for (decl, 0..) |ch, ci| {
                        if (ch == '(') cd += 1;
                        if (ch == ')') cd -= 1;
                        if (ch == ':' and cd == 0) {
                            colon = ci;
                            break;
                        }
                    }
                    const ci = colon orelse continue;
                    const prop = trimSlice(decl[0..ci]);
                    const val_str = trimSlice(decl[ci + 1 ..]);
                    if (val_str.len >= 10 and eqCiSlice(val_str[val_str.len - 10 ..], "!important")) continue;
                    var prop_buf: [32]u8 = undefined;
                    @memset(&prop_buf, 0);
                    if (prop.len >= 32) continue;
                    for (prop, 0..) |ch, pi| prop_buf[pi] = lowerCh(ch);
                    const prop_lower = sliceZ(&prop_buf);
                    if (eqCiSlice(prop_lower, "animation-timing-function")) {
                        var tm: Timing = defaultTiming();
                        if (parseTimingSlice(val_str, &tm)) {
                            for (0..n_sels) |oi| {
                                o.frames[frame_indices[oi]].timing = tm;
                                o.frames[frame_indices[oi]].has_timing = true;
                            }
                        }
                        continue;
                    }
                    if (eqCiSlice(prop_lower, "animation-composition")) continue;
                    var value: Value = zeroValue();
                    if (eqCiSlice(prop_lower, "opacity") and val_str.len > 1 and val_str[val_str.len - 1] == '%') {
                        var pct_buf: [64]u8 = undefined;
                        if (val_str.len >= pct_buf.len) continue;
                        @memcpy(pct_buf[0..val_str.len], val_str);
                        pct_buf[val_str.len] = 0;
                        var pp: [*]const u8 = &pct_buf;
                        var pct: f64 = 0;
                        if (!parseNumber(&pp, &pct)) continue;
                        value.type = 0;
                        value.number = @floatCast(pct / 100.0);
                    } else if (!parseValueSlice(val_str, 16, 0, &value)) continue;
                    for (0..n_sels) |oi| setPropEx(&o.frames[frame_indices[oi]], prop_lower, &value);
                }
            }
        }
        if (want == null) break;
    }
    if (!found) return abi.ERR_NOT_FOUND;
    return abi.OK;
}
export fn if_anim_resolve_keyframes_ex_offsets(kf: ?*KeyframesEx, geom: ?*const ViewGeom, range: ?*const AnimRange) callconv(.c) c_int {
    const k = kf orelse return abi.ERR_INVALID;
    const g = geom orelse return abi.ERR_INVALID;
    var start: f64 = 0;
    var end: f64 = 0;
    if (range) |r| {
        start = rangePointView(g, r.start_name, r.start_pct, r.start_offset);
        end = rangePointView(g, r.end_name, r.end_pct, r.end_offset);
    } else {
        viewRangeBounds(g, RangeName.cover, &start, &end);
    }
    if (end <= start) return abi.ERR_UNSUPPORTED;
    for (0..@as(usize, @intCast(@max(0, @min(16, k.frame_count))))) |i| {
        if (!k.frames[i].has_range) continue;
        const point = rangePointView(g, k.frames[i].range_name, k.frames[i].range_pct, k.frames[i].range_offset);
        k.frames[i].offset = @floatCast((point - start) / (end - start));
    }
    return abi.OK;
}
export fn if_anim_resolve_keyframes_ex_offsets_scroll(kf: ?*KeyframesEx, scrollport_size: f32, content_size: f32, range: ?*const AnimRange) callconv(.c) c_int {
    const k = kf orelse return abi.ERR_INVALID;
    var start: f64 = 0;
    var end: f64 = 0;
    if (range) |r| {
        start = rangePointScroll(scrollport_size, content_size, r.start_name, r.start_pct, r.start_offset);
        end = rangePointScroll(scrollport_size, content_size, r.end_name, r.end_pct, r.end_offset);
    } else {
        scrollRangeBounds(scrollport_size, content_size, RangeName.cover, &start, &end);
    }
    if (end <= start) return abi.ERR_UNSUPPORTED;
    for (0..@as(usize, @intCast(@max(0, @min(16, k.frame_count))))) |i| {
        if (!k.frames[i].has_range) continue;
        const point = rangePointScroll(scrollport_size, content_size, k.frames[i].range_name, k.frames[i].range_pct, k.frames[i].range_offset);
        k.frames[i].offset = @floatCast((point - start) / (end - start));
    }
    return abi.OK;
}
export fn if_anim_keyframes_ex_to_keyframes(kf: ?*const KeyframesEx, out: ?*Keyframes) callconv(.c) c_int {
    const k = kf orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    _ = c.memset(o, 0, @sizeOf(Keyframes));
    o.name = k.name;
    var n: usize = 0;
    for (0..@as(usize, @intCast(@max(0, @min(16, k.frame_count))))) |i| {
        if (k.frames[i].offset < 0) continue;
        if (n >= 16) return abi.ERR_INVALID;
        o.frames[n] = zeroKeyframe();
        o.frames[n].offset = k.frames[i].offset;
        o.frames[n].prop_count = k.frames[i].prop_count;
        o.frames[n].timing = k.frames[i].timing;
        o.frames[n].has_timing = k.frames[i].has_timing;
        o.frames[n].props = k.frames[i].props;
        n += 1;
    }
    o.frame_count = @intCast(n);
    return abi.OK;
}
export fn if_anim_sample_ex(kf: ?*const KeyframesEx, prop: ?[*:0]const u8, progress: f32, timing: ?*const Timing, base: ?*const Value, out: ?*Value) callconv(.c) c_int {
    const k = kf orelse return abi.ERR_INVALID;
    var plain: Keyframes = undefined;
    const rc = if_anim_keyframes_ex_to_keyframes(k, &plain);
    if (rc != abi.OK) return rc;
    return if_anim_sample(&plain, prop, progress, timing, base, out);
}

export fn if_anim_progress_ex(anim: ?*const Animation, time_s: f32, hold_time_s: f32, out_progress: ?*f32, out_active: ?*bool) callconv(.c) c_int {
    const a = anim orelse return abi.ERR_INVALID;
    const effective: f32 = if (a.play_state != 0) (if (hold_time_s >= 0) hold_time_s else 0) else time_s;
    return if_anim_progress(a, effective, out_progress, out_active);
}
fn valueDistanceRatio(from: *const Value, to: *const Value, current: *const Value) f64 {
    if (from.type != to.type or from.type != current.type) return 1;
    if (from.type == 0 or from.type == 1) {
        const denom: f64 = @as(f64, to.number) - from.number;
        if (denom == 0) return 1;
        return clamp01((@as(f64, current.number) - from.number) / denom);
    }
    if (from.type == 3) {
        var num: f64 = 0;
        var den: f64 = 0;
        const n: usize = @intCast(@max(0, @min(8, @min(from.transform_len, @min(to.transform_len, current.transform_len)))));
        for (0..n) |i| {
            for (0..6) |k| {
                const f: f64 = from.transform[i].v[k];
                const t: f64 = to.transform[i].v[k];
                const cur: f64 = current.transform[i].v[k];
                num += (cur - f) * (t - f);
                den += (t - f) * (t - f);
            }
        }
        if (den == 0) return 1;
        return clamp01(num / den);
    }
    if (from.type == 2) {
        var num: f64 = 0;
        var den: f64 = 0;
        for (0..4) |i| {
            const shift: u5 = @intCast(24 - i * 8);
            const f: f64 = @floatFromInt((from.color >> shift) & 0xff);
            const t: f64 = @floatFromInt((to.color >> shift) & 0xff);
            const cur: f64 = @floatFromInt((current.color >> shift) & 0xff);
            num += (cur - f) * (t - f);
            den += (t - f) * (t - f);
        }
        if (den == 0) return 1;
        return clamp01(num / den);
    }
    return 1;
}
fn scrollDirectedProgress(a: *const Animation, progress: f32, phase: c_int) f32 {
    const p: f64 = clamp01(progress);
    const iters: f64 = a.iteration_count;
    if (iters < 0 or iters != iters) {
        return @floatCast(directedProgress(a.direction, 0, p));
    }
    if (iters == 0) return @floatCast(directedProgress(a.direction, 0, 0));
    if (phase == 2 or p >= 1) {
        const last_iter = ceilIter(iters) - 1;
        const frac = if (iters == floor(iters)) 1.0 else iters - floor(iters);
        return @floatCast(directedProgress(a.direction, last_iter, frac));
    }
    if (phase == 0 or p <= 0) {
        return @floatCast(directedProgress(a.direction, 0, 0));
    }
    if (!(iters < 1.0e15)) return @floatCast(directedProgress(a.direction, 0, p));
    const scaled = p * iters;
    const iter = floor(scaled);
    const frac = scaled - iter;
    return @floatCast(directedProgress(a.direction, iter, frac));
}
export fn if_anim_scroll_sample(kf: ?*const Keyframes, anim_ex: ?*const AnimationEx, prop: ?[*:0]const u8, scroll_offset: f32, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, base: ?*const Value, out: ?*Value, out_progress: ?*f32) callconv(.c) c_int {
    const ex = anim_ex orelse return abi.ERR_INVALID;
    var progress: f32 = 0;
    var phase: c_int = 1;
    const rc = if_anim_timeline_progress(&ex.timeline, &ex.range, scroll_offset, scrollport_size, content_size, subject_start, subject_size, &progress, &phase);
    if (rc != abi.OK) return rc;
    if (out_progress) |o| o.* = progress;
    const a = &ex.anim;
    if (phase == 0 and !(a.fill_mode == 2 or a.fill_mode == 3)) return abi.ERR_NOT_FOUND;
    if (phase == 2 and !(a.fill_mode == 1 or a.fill_mode == 3)) return abi.ERR_NOT_FOUND;
    const directed = scrollDirectedProgress(a, progress, phase);
    return if_anim_sample(kf, prop, directed, &a.timing, base, out);
}
export fn if_transition_reversing_factor(old_factor: f32, from: ?*const Value, to: ?*const Value, current: ?*const Value) callconv(.c) f32 {
    const fv = from orelse return 1;
    const tv = to orelse return 1;
    const cv = current orelse return 1;
    const ratio = valueDistanceRatio(fv, tv, cv);
    const old: f64 = clamp01(old_factor);
    if (old >= 0.999) return @floatCast(ratio);
    return @floatCast(clamp01(@abs(old * (1.0 - ratio) + (1.0 - old) * ratio)));
}
export fn if_anim_set_basis(font_size: f32, root_font_size: f32, viewport_w: f32, viewport_h: f32) callconv(.c) void {
    var changed = false;
    if (font_size > 0 and font_size < 100000 and font_size != g_anim_font_size) { g_anim_font_size = font_size; changed = true; }
    if (root_font_size > 0 and root_font_size < 100000 and root_font_size != g_anim_root_font_size) { g_anim_root_font_size = root_font_size; changed = true; }
    const nvw: f64 = if (viewport_w >= 0 and viewport_w < 1.0e9) viewport_w else 0;
    const nvh: f64 = if (viewport_h >= 0 and viewport_h < 1.0e9) viewport_h else 0;
    if (nvw != g_anim_viewport_w) { g_anim_viewport_w = nvw; changed = true; }
    if (nvh != g_anim_viewport_h) { g_anim_viewport_h = nvh; changed = true; }
    if (changed) animBasisBump();
}
export fn if_anim_get_basis(out_font: ?*f32, out_root_font: ?*f32, out_vw: ?*f32, out_vh: ?*f32) callconv(.c) void {
    if (out_font) |o| o.* = @floatCast(g_anim_font_size);
    if (out_root_font) |o| o.* = @floatCast(g_anim_root_font_size);
    if (out_vw) |o| o.* = @floatCast(g_anim_viewport_w);
    if (out_vh) |o| o.* = @floatCast(g_anim_viewport_h);
}
fn splitRangeShorthand(text: []const u8, start_buf: *[512]u8, end_buf: *[512]u8) bool {
    const whole = trimSlice(text);
    if (eqCiSlice(whole, "normal")) {
        @memcpy(start_buf[0..6], "normal");
        start_buf[6] = 0;
        @memcpy(end_buf[0..6], "normal");
        end_buf[6] = 0;
        return true;
    }
    var toks: [8][]const u8 = undefined;
    const n = splitWsParen(whole, &toks, 8) orelse return false;
    if (n == 0) return false;
    var groups: [2][2][]const u8 = .{ .{ "", "" }, .{ "", "" } };
    var group_len: [2]usize = .{ 0, 0 };
    var ngroups: usize = 0;
    var idx: usize = 0;
    while (idx < n) {
        if (ngroups >= 2) return false;
        if (rangeNameFromWord(toks[idx]) != null) {
            groups[ngroups][0] = toks[idx];
            group_len[ngroups] = 1;
            idx += 1;
            if (idx < n and rangeNameFromWord(toks[idx]) == null) {
                groups[ngroups][1] = toks[idx];
                group_len[ngroups] = 2;
                idx += 1;
            }
        } else {
            groups[ngroups][0] = toks[idx];
            group_len[ngroups] = 1;
            idx += 1;
        }
        ngroups += 1;
    }
    for (0..2) |g| {
        const buf = if (g == 0) start_buf else end_buf;
        if (g < ngroups) {
            var used: usize = 0;
            for (0..group_len[g]) |k| {
                if (k > 0) {
                    if (used + 1 >= buf.len) return false;
                    buf[used] = ' ';
                    used += 1;
                }
                if (used + groups[g][k].len >= buf.len) return false;
                @memcpy(buf[used .. used + groups[g][k].len], groups[g][k]);
                used += groups[g][k].len;
            }
            buf[used] = 0;
        } else if (group_len[0] > 0 and rangeNameFromWord(groups[0][0]) != null) {
            if (groups[0][0].len >= buf.len) return false;
            @memcpy(buf[0..groups[0][0].len], groups[0][0]);
            buf[groups[0][0].len] = 0;
        } else {
            @memcpy(buf[0..6], "normal");
            buf[6] = 0;
        }
    }
    return true;
}
export fn if_anim_parse_animation_range_shorthand_ex2(s: ?[*:0]const u8, out: ?*AnimRangeEx) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    var start_buf: [512]u8 = undefined;
    var end_buf: [512]u8 = undefined;
    if (!splitRangeShorthand(text[0..c.strlen(text)], &start_buf, &end_buf)) return abi.ERR_PARSE;
    return if_anim_parse_animation_range_ex2(@ptrCast(&start_buf), @ptrCast(&end_buf), out);
}
const AnimationEx2 = extern struct { anim: Animation, timeline: AnimTimeline, range: AnimRangeEx };
fn defaultAnimRangeEx() AnimRangeEx {
    return .{ .start_name = RangeName.normal, .start_kind = 0, .start_pct = .{ 0, 0, 0 }, .start_px = .{ 0, 0, 0 }, .end_name = RangeName.normal, .end_kind = 0, .end_pct = .{ 100, 0, 0 }, .end_px = .{ 0, 0, 0 } };
}
export fn if_anim_parse_animation_list_ex2(s: ?[*:0]const u8, out: ?[*]AnimationEx2, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var parts: [16][]const u8 = undefined;
    const n = splitTopLevel(text[0..c.strlen(text)], &parts);
    if (n > 16) return abi.ERR_INVALID;
    for (0..n) |i| {
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i].range = defaultAnimRangeEx();
            if (!parseAnimationSliceTl(parts[i], &arr[i].anim, &arr[i].timeline)) return abi.ERR_PARSE;
        }
    }
    len_ptr.* = n;
    return abi.OK;
}
export fn if_anim_longhands_ex2(name: ?[*:0]const u8, duration: ?[*:0]const u8, delay: ?[*:0]const u8, timing: ?[*:0]const u8, iteration: ?[*:0]const u8, direction: ?[*:0]const u8, fill: ?[*:0]const u8, play_state: ?[*:0]const u8, timeline: ?[*:0]const u8, range: ?[*:0]const u8, range_start: ?[*:0]const u8, range_end: ?[*:0]const u8, out: ?[*]AnimationEx2, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var anims: [16]Animation = undefined;
    var count: usize = 0;
    const rc = if_anim_longhands(name, duration, delay, timing, iteration, direction, fill, play_state, &anims, 16, &count);
    if (rc != abi.OK) return rc;
    for (0..count) |i| {
        if (out) |arr| {
            if (i >= cap) return abi.ERR_INVALID;
            arr[i].anim = anims[i];
            arr[i].timeline = .{ .kind = 0, .axis = 0, .scroller = 0, .inset_start_pct = 0, .inset_start_px = 0, .inset_end_pct = 0, .inset_end_px = 0, .name = @splat(0) };
            arr[i].range = defaultAnimRangeEx();
            var buf: [1024]u8 = undefined;
            if (timeline != null) {
                const part = longhandPart(timeline, i, "auto", &buf);
                var part_buf: [1024]u8 = undefined;
                @memcpy(part_buf[0..part.len], part);
                part_buf[part.len] = 0;
                if (if_anim_parse_animation_timeline(@ptrCast(&part_buf), &arr[i].timeline) != abi.OK) return abi.ERR_PARSE;
            }
            if (range != null) {
                const part = longhandPart(range, i, "normal", &buf);
                var part_buf: [1024]u8 = undefined;
                @memcpy(part_buf[0..part.len], part);
                part_buf[part.len] = 0;
                if (if_anim_parse_animation_range_shorthand_ex2(@ptrCast(&part_buf), &arr[i].range) != abi.OK) return abi.ERR_PARSE;
            }
            if (range_start != null or range_end != null) {
                var start_buf: [1024]u8 = undefined;
                var end_buf: [1024]u8 = undefined;
                var start_ptr: ?[*:0]const u8 = null;
                var end_ptr: ?[*:0]const u8 = null;
                if (range_start != null) {
                    const part = longhandPart(range_start, i, "normal", &buf);
                    @memcpy(start_buf[0..part.len], part);
                    start_buf[part.len] = 0;
                    start_ptr = @ptrCast(&start_buf);
                }
                if (range_end != null) {
                    const part = longhandPart(range_end, i, "normal", &buf);
                    @memcpy(end_buf[0..part.len], part);
                    end_buf[part.len] = 0;
                    end_ptr = @ptrCast(&end_buf);
                }
                var parsed: AnimRangeEx = undefined;
                if (if_anim_parse_animation_range_ex2(start_ptr, end_ptr, &parsed) != abi.OK) return abi.ERR_PARSE;
                if (range_start != null) {
                    arr[i].range.start_name = parsed.start_name;
                    arr[i].range.start_kind = parsed.start_kind;
                    arr[i].range.start_pct = parsed.start_pct;
                    arr[i].range.start_px = parsed.start_px;
                }
                if (range_end != null) {
                    arr[i].range.end_name = parsed.end_name;
                    arr[i].range.end_kind = parsed.end_kind;
                    arr[i].range.end_pct = parsed.end_pct;
                    arr[i].range.end_px = parsed.end_px;
                }
            }
        }
    }
    len_ptr.* = count;
    return abi.OK;
}
export fn if_anim_timeline_progress_ex2(timeline: ?*const AnimTimeline, range: ?*const AnimRangeEx, scroll_offset: f32, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const tl = timeline orelse return abi.ERR_INVALID;
    const r = range orelse return abi.ERR_INVALID;
    if (tl.kind == 1) return abi.ERR_UNSUPPORTED;
    if (tl.kind == 3) {
        const geom = ViewGeom{
            .scroll_offset = scroll_offset,
            .scrollport_size = scrollport_size,
            .subject_start = subject_start,
            .subject_size = subject_size,
            .inset_start = @floatCast(@as(f64, tl.inset_start_px) + (if (tl.inset_start_pct == tl.inset_start_pct) @as(f64, tl.inset_start_pct) * scrollport_size / 100 else 0)),
            .inset_end = @floatCast(@as(f64, tl.inset_end_px) + (if (tl.inset_end_pct == tl.inset_end_pct) @as(f64, tl.inset_end_pct) * scrollport_size / 100 else 0)),
        };
        return if_anim_view_progress_ex2(&geom, r, out_progress, out_phase);
    }
    if (tl.kind == 2 or tl.kind == 0) {
        return if_anim_scroll_progress_ex2(scroll_offset, scrollport_size, content_size, r, out_progress, out_phase);
    }
    return abi.ERR_UNSUPPORTED;
}
export fn if_anim_timeline_progress_named_ex2(entries: ?[*]const NamedTimelineEntry, count: usize, timeline: ?*const AnimTimeline, range: ?*const AnimRangeEx, scroll_offset: f32, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const tl = timeline orelse return abi.ERR_INVALID;
    if (tl.kind != 4) {
        return if_anim_timeline_progress_ex2(tl, range, scroll_offset, scrollport_size, content_size, subject_start, subject_size, out_progress, out_phase);
    }
    var resolved: AnimTimeline = undefined;
    var name_buf: [64]u8 = tl.name;
    const rc = if_anim_resolve_named_timeline(entries, count, @ptrCast(&name_buf), &resolved, null);
    if (rc != abi.OK) return rc;
    return if_anim_timeline_progress_ex2(&resolved, range, scroll_offset, scrollport_size, content_size, subject_start, subject_size, out_progress, out_phase);
}
export fn if_anim_range_offsets_ex2(timeline: ?*const AnimTimeline, range: ?*const AnimRangeEx, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, out_start_offset: ?*f32, out_end_offset: ?*f32) callconv(.c) c_int {
    const tl = timeline orelse return abi.ERR_INVALID;
    const r = range orelse return abi.ERR_INVALID;
    if (tl.kind == 1 or tl.kind == 4) return abi.ERR_UNSUPPORTED;
    var sb: [2]f64 = undefined;
    var eb: [2]f64 = undefined;
    if (tl.kind == 3) {
        const geom = ViewGeom{
            .scroll_offset = 0,
            .scrollport_size = scrollport_size,
            .subject_start = subject_start,
            .subject_size = subject_size,
            .inset_start = @floatCast(@as(f64, tl.inset_start_px) + (if (tl.inset_start_pct == tl.inset_start_pct) @as(f64, tl.inset_start_pct) * scrollport_size / 100 else 0)),
            .inset_end = @floatCast(@as(f64, tl.inset_end_px) + (if (tl.inset_end_pct == tl.inset_end_pct) @as(f64, tl.inset_end_pct) * scrollport_size / 100 else 0)),
        };
        viewRangeBounds(&geom, r.start_name, &sb[0], &sb[1]);
        viewRangeBounds(&geom, r.end_name, &eb[0], &eb[1]);
    } else if (tl.kind == 2 or tl.kind == 0) {
        scrollRangeBounds(scrollport_size, content_size, r.start_name, &sb[0], &sb[1]);
        scrollRangeBounds(scrollport_size, content_size, r.end_name, &eb[0], &eb[1]);
    } else return abi.ERR_UNSUPPORTED;
    if (out_start_offset) |o| o.* = @floatCast(branchPoint(sb[0], sb[1], r.start_kind, &r.start_pct, &r.start_px));
    if (out_end_offset) |o| o.* = @floatCast(branchPoint(eb[0], eb[1], r.end_kind, &r.end_pct, &r.end_px));
    return abi.OK;
}
fn scrollSampleEx2(kf: ?*const Keyframes, ex: *const AnimationEx2, progress: f32, phase: c_int, prop: ?[*:0]const u8, base: ?*const Value, out: ?*Value, out_progress: ?*f32, out_phase: ?*c_int) c_int {
    if (out_progress) |o| o.* = progress;
    if (out_phase) |o| o.* = phase;
    const a = &ex.anim;
    if (phase == 0 and !(a.fill_mode == 2 or a.fill_mode == 3)) return abi.ERR_NOT_FOUND;
    if (phase == 2 and !(a.fill_mode == 1 or a.fill_mode == 3)) return abi.ERR_NOT_FOUND;
    const directed = scrollDirectedProgress(a, progress, phase);
    return if_anim_sample(kf, prop, directed, &a.timing, base, out);
}
export fn if_anim_scroll_sample_ex2(kf: ?*const Keyframes, anim_ex: ?*const AnimationEx2, prop: ?[*:0]const u8, scroll_offset: f32, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, base: ?*const Value, out: ?*Value, out_progress: ?*f32, out_phase: ?*c_int) callconv(.c) c_int {
    const ex = anim_ex orelse return abi.ERR_INVALID;
    var progress: f32 = 0;
    var phase: c_int = 1;
    const rc = if_anim_timeline_progress_ex2(&ex.timeline, &ex.range, scroll_offset, scrollport_size, content_size, subject_start, subject_size, &progress, &phase);
    if (rc != abi.OK) return rc;
    return scrollSampleEx2(kf, ex, progress, phase, prop, base, out, out_progress, out_phase);
}


export fn if_anim_offset_for_progress_ex2(timeline: ?*const AnimTimeline, range: ?*const AnimRangeEx, scrollport_size: f32, content_size: f32, subject_start: f32, subject_size: f32, progress: f32, out_offset: ?*f32) callconv(.c) c_int {
    const o = out_offset orelse return abi.ERR_INVALID;
    if (!(progress == progress)) return abi.ERR_INVALID;
    var start: f32 = 0;
    var end: f32 = 0;
    const rc = if_anim_range_offsets_ex2(timeline, range, scrollport_size, content_size, subject_start, subject_size, &start, &end);
    if (rc != abi.OK) return rc;
    if (end == start) return abi.ERR_UNSUPPORTED;
    const clamped = @max(0, @min(1, progress));
    o.* = start + (end - start) * clamped;
    return abi.OK;
}
const AnimationEx3 = extern struct { ex2: AnimationEx2, delay_pct: f32, duration_pct: f32, delay_is_pct: bool, duration_is_pct: bool };
fn parseTimePercentageSlice(s_in: []const u8, out_time_s: *f64, out_pct: *f64, out_is_pct: *bool) bool {
    const s = trimSlice(s_in);
    if (eqCiSlice(s, "auto")) {
        out_time_s.* = 0;
        out_pct.* = 0;
        out_is_pct.* = false;
        return true;
    }
    var inner = s;
    if (s.len > 6 and eqCiSlice(s[0..5], "calc(") and s[s.len - 1] == ')') inner = trimSlice(s[5 .. s.len - 1]);
    var time_s: f64 = 0;
    var pct: f64 = 0;
    var is_pct = false;
    var rest = inner;
    var sign: f64 = 1;
    var terms: usize = 0;
    while (rest.len > 0) {
        rest = trimSlice(rest);
        if (rest.len == 0) break;
        if (terms > 0) {
            if (rest[0] == '+') {
                sign = 1;
                rest = trimSlice(rest[1..]);
            } else if (rest[0] == '-') {
                sign = -1;
                rest = trimSlice(rest[1..]);
            } else return false;
        }
        var end: usize = 0;
        var depth: i32 = 0;
        while (end < rest.len) : (end += 1) {
            if (rest[end] == '(') depth += 1;
            if (rest[end] == ')') depth -= 1;
            if (depth == 0 and end > 0 and (rest[end] == '+' or rest[end] == '-') and rest[end - 1] != 'e' and rest[end - 1] != 'E') break;
        }
        const term = trimSlice(rest[0..end]);
        rest = rest[end..];
        if (term.len == 0) return false;
        if (term[term.len - 1] == '%') {
            var num: f64 = 0;
            if (!argNumber(term[0 .. term.len - 1], &num)) return false;
            pct += sign * num;
            is_pct = true;
        } else {
            var secs: f64 = 0;
            if (!parseTimeSlice(term, &secs)) return false;
            time_s += sign * secs;
        }
        sign = 1;
        terms += 1;
    }
    if (terms == 0) return false;
    out_time_s.* = time_s;
    out_pct.* = pct;
    out_is_pct.* = is_pct;
    return true;
}
fn scrollDirectedProgressEx3(ex: *const AnimationEx3, progress: f32, phase: c_int, out_phase: *c_int) f32 {
    const a = &ex.ex2.anim;
    const p: f64 = clamp01(progress);
    const delay_raw: f64 = if (ex.delay_is_pct) @as(f64, ex.delay_pct) / 100.0 else 0;
    const delay: f64 = if (delay_raw > -1.0e7 and delay_raw < 1.0e7) delay_raw else 0;
    const unit_raw: f64 = if (ex.duration_is_pct) @max(0, @as(f64, ex.duration_pct) / 100.0) else 1.0;
    const unit: f64 = if (unit_raw > 0 and unit_raw < 1.0e7) unit_raw else if (unit_raw >= 1.0e7) 1.0e7 else 0;
    const iters: f64 = a.iteration_count;
    if (phase == 0 and delay >= 0) {
        out_phase.* = 0;
        return @floatCast(directedProgress(a.direction, 0, 0));
    }
    if (unit <= 0) {
        if (p < delay) {
            out_phase.* = 0;
            return @floatCast(directedProgress(a.direction, 0, 0));
        }
        out_phase.* = 2;
        if (iters <= 0) return @floatCast(directedProgress(a.direction, 0, 0));
        const last_iter = if (iters < 0) 0 else ceilIter(iters) - 1;
        const frac = if (iters < 0) 1.0 else if (iters == floor(iters)) 1.0 else iters - floor(iters);
        return @floatCast(directedProgress(a.direction, last_iter, frac));
    }
    const local = (p - delay) / unit;
    if (local < 0) {
        out_phase.* = 0;
        return @floatCast(directedProgress(a.direction, 0, 0));
    }
    if (iters >= 0 and (phase == 2 and delay + unit * iters <= 1 or local >= iters)) {
        out_phase.* = 2;
        if (iters == 0) return @floatCast(directedProgress(a.direction, 0, 0));
        const last_iter = ceilIter(iters) - 1;
        const frac = if (iters == floor(iters)) 1.0 else iters - floor(iters);
        return @floatCast(directedProgress(a.direction, last_iter, frac));
    }
    out_phase.* = 1;
    const iter = floor(local);
    return @floatCast(directedProgress(a.direction, iter, local - iter));
}
fn scrollSampleEx3(kf: ?*const Keyframes, ex: *const AnimationEx3, progress: f32, phase: c_int, prop: ?[*:0]const u8, base: ?*const Value, out: ?*Value, out_progress: ?*f32, out_phase: ?*c_int) c_int {
    if (out_progress) |o| o.* = progress;
    var eff_phase: c_int = phase;
    const directed = scrollDirectedProgressEx3(ex, progress, phase, &eff_phase);
    if (out_phase) |o| o.* = eff_phase;
    const a = &ex.ex2.anim;
    if (eff_phase == 0 and !(a.fill_mode == 2 or a.fill_mode == 3)) return abi.ERR_NOT_FOUND;
    if (eff_phase == 2 and !(a.fill_mode == 1 or a.fill_mode == 3)) return abi.ERR_NOT_FOUND;
    return if_anim_sample(kf, prop, directed, &a.timing, base, out);
}
