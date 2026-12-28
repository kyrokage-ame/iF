const abi = @import("abi.zig");
const c = abi.c;
extern "c" fn sinf(x: f32) f32;
extern "c" fn cosf(x: f32) f32;
extern "c" fn atan2f(y: f32, x: f32) f32;
extern "c" fn floorf(x: f32) f32;
extern "c" fn fmodf(x: f32, y: f32) f32;
const Pt = struct { x: f32 = 0, y: f32 = 0 };
const Stop = struct { offset: f32 = 0, color: u32 = 0, seq: u32 = 0 };
const Gradient = struct {
    radial: bool = false,
    conic: bool = false,
    start_angle: f32 = 0,
    x0: f32 = 0,
    y0: f32 = 0,
    r0: f32 = 0,
    x1: f32 = 0,
    y1: f32 = 0,
    r1: f32 = 0,
    stops: ?[*]Stop = null,
    len: usize = 0,
    cap: usize = 0,
    refs: usize = 0,
    alive: bool = false,
    freed: bool = false,
    sorted: bool = true,
};
const Pattern = struct {
    pixels: ?[*]u32 = null,
    w: c_int = 0,
    h: c_int = 0,
    repeat: c_int = 0,
    m: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    has_transform: bool = false,
    refs: usize = 0,
    alive: bool = false,
    freed: bool = false,
};
var gradient_quarantine: [256]?*Gradient = @splat(null);
var gradient_quarantine_next: usize = 0;
var pattern_quarantine: [256]?*Pattern = @splat(null);
var pattern_quarantine_next: usize = 0;
var canvas_global_bytes: usize = 0;
const canvas_global_cap: usize = 1073741824;
fn canvasBudgetAdd(bytes: usize) bool {
    if (bytes > canvas_global_cap) return false;
    if (canvas_global_bytes > canvas_global_cap - bytes) return false;
    canvas_global_bytes += bytes;
    return true;
}
fn canvasBudgetSub(bytes: usize) void {
    canvas_global_bytes -= @min(canvas_global_bytes, bytes);
}
const Clip = struct {
    data: ?[*]u8 = null,
    n: usize = 0,
    refs: usize = 0,
};
const Paint = struct {
    kind: c_int = 0,
    color: u32 = 0x000000FF,
    grad: ?*Gradient = null,
    pat: ?*Pattern = null,
};
const Sub = struct {
    pts: ?[*]Pt = null,
    len: usize = 0,
    cap: usize = 0,
    closed: bool = false,
};
const Path = struct {
    subs: ?[*]Sub = null,
    len: usize = 0,
    cap: usize = 0,
};
const State = struct {
    m: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    alpha: f32 = 1,
    comp: c_int = 0,
    fill: Paint = .{},
    stroke: Paint = .{},
    line_width: f32 = 1,
    join: c_int = 0,
    cap_style: c_int = 0,
    miter: f32 = 10,
    dash: [16]f32 = .{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 },
    dash_len: usize = 0,
    dash_offset: f32 = 0,
    font_size: f32 = 10,
    font_weight: c_int = 400,
    font_style: c_int = 0,
    font_family: [64]u8 = @splat(0),
    font_family_len: usize = 0,
    text_align: c_int = 0,
    text_baseline: c_int = 0,
    direction: c_int = 0,
    letter_spacing: f32 = 0,
    word_spacing: f32 = 0,
    shadow_color: u32 = 0,
    shadow_blur: f32 = 0,
    shadow_offset_x: f32 = 0,
    shadow_offset_y: f32 = 0,
    filter_blur: f32 = 0,
    filter_brightness: f32 = 1,
    filter_contrast: f32 = 1,
    filter_grayscale: f32 = 0,
    filter_sepia: f32 = 0,
    filter_invert: f32 = 0,
    filter_opacity: f32 = 1,
    filter_saturate: f32 = 1,
    filter_hue: f32 = 0,
    filter_shadow_color: u32 = 0,
    filter_shadow_blur: f32 = 0,
    filter_shadow_x: f32 = 0,
    filter_shadow_y: f32 = 0,
    image_smoothing: bool = true,
    image_smoothing_quality: c_int = 1,
    clip: ?*Clip = null,
};
var canvas_pixel_version: u64 = 1;
export fn if_canvas_version() callconv(.c) u64 { return canvas_pixel_version; }
const host_dirty_note_fn = @extern(*const fn (u32) callconv(.c) c_int, .{ .name = "if_host_dirty_note", .linkage = .weak });
fn bumpCanvasVersion() void {
    canvas_pixel_version +%= 1;
    if (host_dirty_note_fn) |f| if (@intFromPtr(f) != 0) { _ = f(128); };
}
const Canvas = struct {
    w: c_int = 0,
    h: c_int = 0,
    pixels: ?[*]u32 = null,
    path: Path = .{},
    state: State = .{},
    stack: ?[*]State = null,
    stack_len: usize = 0,
    stack_cap: usize = 0,
    save_overflow: usize = 0,
    has_cur: bool = false,
    cur: Pt = .{},
    start: Pt = .{},
    capturing: bool = false,
    capture_n: usize = 0,
    capture_w: c_int = 0,
    capture_h: c_int = 0,
    will_read_frequently: bool = false,
    alpha_enabled: bool = true,
    alive: bool = false,
    draw_error: c_int = 0,
};
var canvas_quarantine: [64]?*Canvas = @splat(null);
var canvas_quarantine_next: usize = 0;
fn clampf(v: f32, lo: f32, hi: f32) f32 {
    if (v != v) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn floorClampI64(v: f32, lo: i64, hi: i64) i64 {
    if (!(v == v)) return lo;
    const f = floorf(v);
    if (f <= @as(f32, @floatFromInt(lo))) return lo;
    if (f >= @as(f32, @floatFromInt(hi))) return hi;
    return @intFromFloat(f);
}
fn floorClampCInt(v: f32, lo: c_int, hi: c_int) c_int {
    return @intCast(floorClampI64(v, lo, hi));
}
fn roundClampCInt(v: f32, lo: c_int, hi: c_int) c_int {
    if (!(v == v)) return lo;
    return @intCast(@as(i64, @intFromFloat(@round(clampf(v, @floatFromInt(lo), @floatFromInt(hi))))));
}
fn absf(v: f32) f32 {
    return if (v < 0) -v else v;
}
fn finite(v: f32) bool {
    return v == v and v < 1.0e30 and v > -1.0e30;
}
fn ensure(comptime T: type, items: *?[*]T, len: usize, cap: *usize) bool {
    return ensureCap(T, items, len, cap, 4194304);
}
fn ensureCap(comptime T: type, items: *?[*]T, len: usize, cap: *usize, max_len: usize) bool {
    if (len < cap.*) return true;
    if (len >= max_len) return false;
    var nc: usize = if (cap.* == 0) 8 else cap.* * 2;
    while (nc <= len) nc *= 2;
    if (nc > max_len) nc = max_len;
    const raw = c.realloc(@ptrCast(items.*), nc * @sizeOf(T)) orelse return false;
    items.* = @ptrCast(@alignCast(raw));
    cap.* = nc;
    return true;
}
fn ensureCapBudgeted(comptime T: type, items: *?[*]T, len: usize, cap: *usize, max_len: usize) bool {
    if (len < cap.*) return true;
    if (len >= max_len) return false;
    var nc: usize = if (cap.* == 0) 8 else cap.* * 2;
    while (nc <= len) nc *= 2;
    if (nc > max_len) nc = max_len;
    const delta = (nc - cap.*) * @sizeOf(T);
    if (!canvasBudgetAdd(delta)) return false;
    const raw = c.realloc(@ptrCast(items.*), nc * @sizeOf(T)) orelse {
        canvasBudgetSub(delta);
        return false;
    };
    items.* = @ptrCast(@alignCast(raw));
    cap.* = nc;
    return true;
}
const CanvasBufEntry = struct { ptr: ?*anyopaque = null, bytes: usize = 0, state: u8 = 0 };
var canvas_buf_registry: [8192]CanvasBufEntry = @splat(.{});
var canvas_buf_scratch: [8192]CanvasBufEntry = @splat(.{});
var canvas_buf_used: usize = 0;
var canvas_buf_tombstones: usize = 0;
fn canvasBufRehash() void {
    for (0..canvas_buf_scratch.len) |i| canvas_buf_scratch[i] = .{};
    for (0..canvas_buf_registry.len) |i| {
        const entry = canvas_buf_registry[i];
        if (entry.state != 1) continue;
        const ptr = entry.ptr orelse continue;
        var j = canvasBufHash(ptr);
        while (canvas_buf_scratch[j].state == 1) {
            j = (j + 1) & (canvas_buf_scratch.len - 1);
        }
        canvas_buf_scratch[j] = entry;
    }
    for (0..canvas_buf_registry.len) |i| canvas_buf_registry[i] = canvas_buf_scratch[i];
    canvas_buf_tombstones = 0;
}
fn canvasBufHash(ptr: *anyopaque) usize {
    var x: usize = @intFromPtr(ptr) >> 4;
    x ^= x >> 16;
    x *%= 0x9E3779B1;
    x ^= x >> 13;
    return x & (canvas_buf_registry.len - 1);
}
fn canvasBufRegisterCounted(ptr: *anyopaque, bytes: usize) bool {
    if (canvas_buf_used >= canvas_buf_registry.len) return false;
    if (canvas_buf_used + canvas_buf_tombstones > 6144 and canvas_buf_tombstones > canvas_buf_used) canvasBufRehash();
    var tombstone: ?usize = null;
    var i = canvasBufHash(ptr);
    for (0..canvas_buf_registry.len) |_| {
        const entry = &canvas_buf_registry[i];
        if (entry.state == 1 and entry.ptr == ptr) return false;
        if (entry.state == 2 and tombstone == null) tombstone = i;
        if (entry.state == 0) {
            const at = tombstone orelse i;
            if (tombstone != null) canvas_buf_tombstones -= @min(canvas_buf_tombstones, 1);
            canvas_buf_registry[at] = .{ .ptr = ptr, .bytes = bytes, .state = 1 };
            canvas_buf_used += 1;
            return true;
        }
        i = (i + 1) & (canvas_buf_registry.len - 1);
    }
    if (tombstone) |at| {
        canvas_buf_tombstones -= @min(canvas_buf_tombstones, 1);
        canvas_buf_registry[at] = .{ .ptr = ptr, .bytes = bytes, .state = 1 };
        canvas_buf_used += 1;
        return true;
    }
    return false;
}
fn canvasBufRegister(ptr: *anyopaque, bytes: usize) bool {
    if (!canvasBudgetAdd(bytes)) return false;
    if (!canvasBufRegisterCounted(ptr, bytes)) {
        canvasBudgetSub(bytes);
        return false;
    }
    return true;
}
fn canvasBufUnregister(ptr: *anyopaque) bool {
    var i = canvasBufHash(ptr);
    for (0..canvas_buf_registry.len) |_| {
        const entry = &canvas_buf_registry[i];
        if (entry.state == 0) return false;
        if (entry.state == 1 and entry.ptr == ptr) {
            canvasBudgetSub(entry.bytes);
            entry.* = .{ .state = 2 };
            canvas_buf_tombstones += 1;
            if (canvas_buf_used > 0) canvas_buf_used -= 1;
            return true;
        }
        i = (i + 1) & (canvas_buf_registry.len - 1);
    }
    return false;
}
fn freeGradient(g: ?*Gradient) void {
    const gr = g orelse return;
    if (gr.freed) return;
    if (gr.refs > 0) gr.refs -= 1;
    if (gr.refs > 0) return;
    gr.freed = true;
    canvasBudgetSub(gr.cap * @sizeOf(Stop));
    c.free(@ptrCast(gr.stops));
    gr.stops = null;
    gr.len = 0;
    gr.cap = 0;
    gr.sorted = true;
    gr.alive = false;
    if (gradient_quarantine[gradient_quarantine_next]) |old| {
        canvasBudgetSub(@sizeOf(Gradient));
        abi.destroy(old);
    }
    gradient_quarantine[gradient_quarantine_next] = gr;
    gradient_quarantine_next = (gradient_quarantine_next + 1) % gradient_quarantine.len;
}
fn freePattern(p: ?*Pattern) void {
    const pt = p orelse return;
    if (pt.freed) return;
    if (pt.refs > 0) pt.refs -= 1;
    if (pt.refs > 0) return;
    pt.freed = true;
    if (pt.pixels != null and pt.w > 0 and pt.h > 0) {
        canvasBudgetSub(@as(usize, @intCast(pt.w)) * @as(usize, @intCast(pt.h)) * @sizeOf(u32));
    }
    c.free(@ptrCast(pt.pixels));
    pt.pixels = null;
    pt.w = 0;
    pt.h = 0;
    pt.alive = false;
    if (pattern_quarantine[pattern_quarantine_next]) |old| {
        canvasBudgetSub(@sizeOf(Pattern));
        abi.destroy(old);
    }
    pattern_quarantine[pattern_quarantine_next] = pt;
    pattern_quarantine_next = (pattern_quarantine_next + 1) % pattern_quarantine.len;
}
fn retainClip(cl: ?*Clip) ?*Clip {
    if (cl) |x| x.refs += 1;
    return cl;
}
fn releaseClip(cl: ?*Clip) void {
    const x = cl orelse return;
    if (x.refs > 0) {
        x.refs -= 1;
        return;
    }
    canvasBudgetSub(x.n + @sizeOf(Clip));
    c.free(@ptrCast(x.data));
    abi.destroy(x);
}
fn allocClip(n: usize) ?*Clip {
    if (!canvasBudgetAdd(n + @sizeOf(Clip))) return null;
    const cl = abi.create(Clip) orelse {
        canvasBudgetSub(n + @sizeOf(Clip));
        return null;
    };
    const raw = c.malloc(if (n == 0) 1 else n) orelse {
        canvasBudgetSub(n + @sizeOf(Clip));
        abi.destroy(cl);
        return null;
    };
    cl.data = @ptrCast(raw);
    cl.n = n;
    cl.refs = 0;
    return cl;
}
fn freePaint(p: *Paint) void {
    freeGradient(p.grad);
    freePattern(p.pat);
    p.grad = null;
    p.pat = null;
    p.kind = 0;
}
fn copyPaint(dst: *Paint, src: *const Paint) bool {
    if (dst == src) return true;
    freePaint(dst);
    dst.kind = src.kind;
    dst.color = src.color;
    if (src.grad) |g| {
        g.refs += 1;
        dst.grad = g;
    }
    if (src.pat) |p| {
        p.refs += 1;
        dst.pat = p;
    }
    return true;
}
fn freeState(cv: *Canvas, s: *State) void {
    freePaint(&s.fill);
    freePaint(&s.stroke);
    releaseClip(s.clip);
    s.clip = null;
    _ = cv;
}
fn copyState(cv: *Canvas, dst: *State, src: *const State) bool {
    if (dst == src) return true;
    freePaint(&dst.fill);
    freePaint(&dst.stroke);
    releaseClip(dst.clip);
    dst.* = src.*;
    dst.fill = .{ .kind = src.fill.kind, .color = src.fill.color };
    dst.stroke = .{ .kind = src.stroke.kind, .color = src.stroke.color };
    dst.clip = retainClip(src.clip);
    if (!copyPaint(&dst.fill, &src.fill)) return false;
    if (!copyPaint(&dst.stroke, &src.stroke)) return false;
    _ = cv;
    return true;
}
fn freePath(p: *Path) void {
    if (p.subs) |subs| {
        for (0..p.len) |i| {
            canvasBudgetSub(subs[i].cap * @sizeOf(Pt));
            c.free(@ptrCast(subs[i].pts));
        }
        canvasBudgetSub(p.cap * @sizeOf(Sub));
        c.free(@ptrCast(subs));
    }
    p.subs = null;
    p.len = 0;
    p.cap = 0;
}
fn pathNewSub(p: *Path) ?*Sub {
    if (!ensureCapBudgeted(Sub, &p.subs, p.len, &p.cap, 262144)) return null;
    const subs = p.subs orelse return null;
    subs[p.len] = .{};
    p.len += 1;
    return &subs[p.len - 1];
}
fn subAdd(s: *Sub, pt: Pt) bool {
    if (s.len > 0) {
        const last = (s.pts orelse return false)[s.len - 1];
        if (absf(last.x - pt.x) < 0.0001 and absf(last.y - pt.y) < 0.0001) return true;
    }
    if (!ensureCapBudgeted(Pt, &s.pts, s.len, &s.cap, 4194304)) return false;
    (s.pts orelse return false)[s.len] = pt;
    s.len += 1;
    return true;
}
fn xform(m: [6]f32, x: f32, y: f32) Pt {
    return .{ .x = m[0] * x + m[2] * y + m[4], .y = m[1] * x + m[3] * y + m[5] };
}
fn invert(m: [6]f32, out: *[6]f32) bool {
    const det = m[0] * m[3] - m[1] * m[2];
    if (absf(det) < 1.0e-12) return false;
    out[0] = m[3] / det;
    out[1] = -m[1] / det;
    out[2] = -m[2] / det;
    out[3] = m[0] / det;
    out[4] = (m[2] * m[5] - m[3] * m[4]) / det;
    out[5] = (m[1] * m[4] - m[0] * m[5]) / det;
    return true;
}
fn mul(a: [6]f32, b: [6]f32) [6]f32 {
    return .{
        a[0] * b[0] + a[2] * b[1],
        a[1] * b[0] + a[3] * b[1],
        a[0] * b[2] + a[2] * b[3],
        a[1] * b[2] + a[3] * b[3],
        a[0] * b[4] + a[2] * b[5] + a[4],
        a[1] * b[4] + a[3] * b[5] + a[5],
    };
}
fn unpack(col: u32) [4]f32 {
    return .{
        @as(f32, @floatFromInt((col >> 24) & 0xFF)) / 255.0,
        @as(f32, @floatFromInt((col >> 16) & 0xFF)) / 255.0,
        @as(f32, @floatFromInt((col >> 8) & 0xFF)) / 255.0,
        @as(f32, @floatFromInt(col & 0xFF)) / 255.0,
    };
}
fn pack(v: [4]f32) u32 {
    const r: u32 = @intFromFloat(@round(clampf(v[0], 0, 1) * 255.0));
    const g: u32 = @intFromFloat(@round(clampf(v[1], 0, 1) * 255.0));
    const b: u32 = @intFromFloat(@round(clampf(v[2], 0, 1) * 255.0));
    const a: u32 = @intFromFloat(@round(clampf(v[3], 0, 1) * 255.0));
    return (r << 24) | (g << 16) | (b << 8) | a;
}
fn stopLess(a: Stop, b: Stop) bool {
    if (a.offset != b.offset) return a.offset < b.offset;
    return a.seq < b.seq;
}
fn gradientSort(g: *Gradient) void {
    if (g.sorted) return;
    const stops = g.stops orelse {
        g.sorted = true;
        return;
    };
    const n = g.len;
    if (n < 2) {
        g.sorted = true;
        return;
    }
    var start_idx = n / 2;
    while (start_idx > 0) {
        start_idx -= 1;
        var root = start_idx;
        while (true) {
            var child = root * 2 + 1;
            if (child >= n) break;
            if (child + 1 < n and stopLess(stops[child], stops[child + 1])) child += 1;
            if (!stopLess(stops[root], stops[child])) break;
            const tmp = stops[root];
            stops[root] = stops[child];
            stops[child] = tmp;
            root = child;
        }
    }
    var end_idx = n;
    while (end_idx > 1) {
        end_idx -= 1;
        const top = stops[0];
        stops[0] = stops[end_idx];
        stops[end_idx] = top;
        var root: usize = 0;
        while (true) {
            var child = root * 2 + 1;
            if (child >= end_idx) break;
            if (child + 1 < end_idx and stopLess(stops[child], stops[child + 1])) child += 1;
            if (!stopLess(stops[root], stops[child])) break;
            const tmp = stops[root];
            stops[root] = stops[child];
            stops[child] = tmp;
            root = child;
        }
    }
    g.sorted = true;
}
fn gradientColor(g: *Gradient, t_in: f32) [4]f32 {
    gradientSort(g);
    if (g.len == 0) return .{ 0, 0, 0, 0 };
    const stops = g.stops orelse return .{ 0, 0, 0, 0 };
    const t = clampf(t_in, 0, 1);
    if (t < stops[0].offset) return unpack(stops[0].color);
    if (t >= stops[g.len - 1].offset) return unpack(stops[g.len - 1].color);
    var lo: usize = 1;
    var hi: usize = g.len - 1;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (t < stops[mid].offset) {
            hi = mid;
        } else {
            lo = mid + 1;
        }
    }
    {
        const i = lo;
        if (t <= stops[i].offset) {
            const span = stops[i].offset - stops[i - 1].offset;
            const f = if (span <= 0) 0 else (t - stops[i - 1].offset) / span;
            const a = unpack(stops[i - 1].color);
            const b = unpack(stops[i].color);
            var out: [4]f32 = undefined;
            out[3] = a[3] + (b[3] - a[3]) * f;
            for (0..3) |k| {
                const pa = a[k] * a[3];
                const pb = b[k] * b[3];
                const pv = pa + (pb - pa) * f;
                out[k] = if (out[3] > 0) pv / out[3] else 0;
            }
            return out;
        }
    }
    return unpack(stops[g.len - 1].color);
}
fn samplePaint(p: *const Paint, ux: f32, uy: f32) [4]f32 {
    if (p.kind == 1) {
        const g = p.grad orelse return .{ 0, 0, 0, 0 };
        if (g.conic) {
            var ang = atan2f(uy - g.y0, ux - g.x0) - g.start_angle;
            const two_pi: f32 = 6.283185307179586;
            ang = ang - floorf(ang / two_pi) * two_pi;
            return gradientColor(g, ang / two_pi);
        }
        if (!g.radial) {
            const dx = g.x1 - g.x0;
            const dy = g.y1 - g.y0;
            const den = dx * dx + dy * dy;
            if (den <= 0) return gradientColor(g, 1);
            return gradientColor(g, ((ux - g.x0) * dx + (uy - g.y0) * dy) / den);
        }
        const dx = g.x1 - g.x0;
        const dy = g.y1 - g.y0;
        const dr = g.r1 - g.r0;
        const fx = ux - g.x0;
        const fy = uy - g.y0;
        const qa = dx * dx + dy * dy - dr * dr;
        const qb = -2.0 * (fx * dx + fy * dy + g.r0 * dr);
        const qc = fx * fx + fy * fy - g.r0 * g.r0;
        var t: f32 = 1;
        if (absf(qa) < 1.0e-9) {
            if (absf(qb) > 1.0e-9) t = -qc / qb;
        } else {
            const disc = qb * qb - 4.0 * qa * qc;
            if (disc < 0) return gradientColor(g, 1);
            const sq = @sqrt(disc);
            const t1 = (-qb + sq) / (2.0 * qa);
            const t2 = (-qb - sq) / (2.0 * qa);
            t = if (t1 > t2) t1 else t2;
            if (g.r0 + dr * t < 0) t = if (t1 < t2) t1 else t2;
        }
        return gradientColor(g, t);
    }
    if (p.kind == 2) {
        const pat = p.pat orelse return .{ 0, 0, 0, 0 };
        const pixels = pat.pixels orelse return .{ 0, 0, 0, 0 };
        if (pat.w <= 0 or pat.h <= 0) return .{ 0, 0, 0, 0 };
        var px = ux;
        var py = uy;
        if (pat.has_transform) {
            var inv: [6]f32 = undefined;
            if (invert(pat.m, &inv)) {
                const q = xform(inv, ux, uy);
                px = q.x;
                py = q.y;
            }
        }
        var ix: i64 = floorClampI64(px, -1099511627776, 1099511627776);
        var iy: i64 = floorClampI64(py, -1099511627776, 1099511627776);
        const rep_x = pat.repeat == 0 or pat.repeat == 2;
        const rep_y = pat.repeat == 0 or pat.repeat == 3;
        if (rep_x) {
            ix = @mod(ix, @as(i64, pat.w));
        } else if (ix < 0 or ix >= pat.w) return .{ 0, 0, 0, 0 };
        if (rep_y) {
            iy = @mod(iy, @as(i64, pat.h));
        } else if (iy < 0 or iy >= pat.h) return .{ 0, 0, 0, 0 };
        return unpack(pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(pat.w)) + @as(usize, @intCast(ix))]);
    }
    return unpack(p.color);
}
fn blendChan(op: c_int, cb: f32, cs: f32) f32 {
    return switch (op) {
        11 => cb * cs,
        12 => cb + cs - cb * cs,
        13 => if (cb <= 0.5) 2.0 * cb * cs else 1.0 - 2.0 * (1.0 - cb) * (1.0 - cs),
        14 => if (cb < cs) cb else cs,
        15 => if (cb > cs) cb else cs,
        16 => if (cs >= 1) 1 else @min(cb / (1.0 - cs), 1),
        17 => if (cs <= 0) 0 else 1.0 - @min((1.0 - cb) / cs, 1),
        18 => if (cs <= 0.5) 2.0 * cb * cs else 1.0 - 2.0 * (1.0 - cb) * (1.0 - cs),
        19 => blk: {
            if (cs <= 0.5) break :blk cb - (1.0 - 2.0 * cs) * cb * (1.0 - cb);
            const d = if (cb <= 0.25) ((16.0 * cb - 12.0) * cb + 4.0) * cb else @sqrt(cb);
            break :blk cb + (2.0 * cs - 1.0) * (d - cb);
        },
        20 => absf(cb - cs),
        21 => cb + cs - 2.0 * cb * cs,
        else => cs,
    };
}
fn lumOf(col: [4]f32) f32 {
    return 0.3 * col[0] + 0.59 * col[1] + 0.11 * col[2];
}
fn satOf(col: [4]f32) f32 {
    const mx = @max(col[0], @max(col[1], col[2]));
    const mn = @min(col[0], @min(col[1], col[2]));
    return mx - mn;
}
fn clipColor(c_in: [4]f32) [4]f32 {
    var col = c_in;
    const l = lumOf(col);
    const mn = @min(col[0], @min(col[1], col[2]));
    const mx = @max(col[0], @max(col[1], col[2]));
    if (mn < 0) {
        for (0..3) |k| col[k] = l + (col[k] - l) * l / (l - mn);
    }
    if (mx > 1) {
        for (0..3) |k| col[k] = l + (col[k] - l) * (1.0 - l) / (mx - l);
    }
    return col;
}
fn setLum(c_in: [4]f32, l: f32) [4]f32 {
    const d = l - lumOf(c_in);
    var col = c_in;
    for (0..3) |k| col[k] += d;
    return clipColor(col);
}
fn setSat(c_in: [4]f32, s: f32) [4]f32 {
    var idx = [3]usize{ 0, 1, 2 };
    for (0..3) |i| {
        for (i + 1..3) |j| {
            if (c_in[idx[j]] < c_in[idx[i]]) {
                const tmp = idx[i];
                idx[i] = idx[j];
                idx[j] = tmp;
            }
        }
    }
    var col = c_in;
    if (c_in[idx[2]] > c_in[idx[0]]) {
        col[idx[1]] = (c_in[idx[1]] - c_in[idx[0]]) * s / (c_in[idx[2]] - c_in[idx[0]]);
        col[idx[2]] = s;
    } else {
        col[idx[1]] = 0;
        col[idx[2]] = 0;
    }
    col[idx[0]] = 0;
    return col;
}
fn blendColor(op: c_int, dst: [4]f32, src: [4]f32) [4]f32 {
    return switch (op) {
        22 => setLum(setSat(src, satOf(dst)), lumOf(dst)),
        23 => setLum(setSat(dst, satOf(src)), lumOf(dst)),
        24 => setLum(src, lumOf(dst)),
        25 => setLum(dst, lumOf(src)),
        else => src,
    };
}
fn compErasesOutside(op: c_int) bool {
    return op == 1 or op == 2 or op == 5 or op == 7 or op == 9;
}
fn storePixel(cv: *Canvas, pixels: [*]u32, idx: usize, col: [4]f32) void {
    var v = col;
    if (!cv.alpha_enabled) v[3] = 1;
    const packed_col = pack(v);
    if (pixels[idx] != packed_col) {
        pixels[idx] = packed_col;
        bumpCanvasVersion();
    }
}
fn compositePixel(cv: *Canvas, x: c_int, y: c_int, src_in: [4]f32, coverage: f32) void {
    if (x < 0 or y < 0 or x >= cv.w or y >= cv.h) return;
    const path_cov = clampf(coverage, 0, 1);
    var clip_cov: f32 = 1;
    if (cv.state.clip) |cl| {
        const clip_idx = @as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x));
        if (clip_idx >= cl.n) return;
        clip_cov = @as(f32, @floatFromInt((cl.data orelse return)[clip_idx])) / 255.0;
    }
    if (clip_cov <= 0) return;
    const pixels = cv.pixels orelse return;
    const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x));
    if (path_cov <= 0) {
        if (compErasesOutside(cv.state.comp) and !cv.capturing) {
            var col = unpack(pixels[idx]);
            if (cv.alpha_enabled) {
                col[3] *= 1.0 - clip_cov;
            } else {
                for (0..3) |k| col[k] *= 1.0 - clip_cov;
            }
            storePixel(cv, pixels, idx, col);
        }
        return;
    }
    const cov = path_cov * clip_cov;
    const dst = unpack(pixels[idx]);
    var src = src_in;
    src[3] = clampf(src[3] * cv.state.alpha * cov, 0, 1);
    const sa = src[3];
    const da = dst[3];
    const op = cv.state.comp;
    var out: [4]f32 = .{ 0, 0, 0, 0 };
    if (op >= 11 and op <= 25) {
        const oa = sa + da - sa * da;
        if (oa <= 0) {
            storePixel(cv, pixels, idx, .{ 0, 0, 0, 0 });
            return;
        }
        const blended = blendColor(op, dst, src);
        for (0..3) |k| {
            const bc = if (op >= 22) blended[k] else blendChan(op, dst[k], src[k]);
            const v = sa * (1.0 - da) * src[k] + sa * da * bc + (1.0 - sa) * da * dst[k];
            out[k] = v / oa;
        }
        out[3] = oa;
        storePixel(cv, pixels, idx, out);
        return;
    }
    var fs: f32 = 1;
    var fd: f32 = 1 - sa;
    switch (op) {
        0 => {},
        1 => {
            fs = da;
            fd = 0;
        },
        2 => {
            fs = 1 - da;
            fd = 0;
        },
        3 => {
            fs = da;
            fd = 1 - sa;
        },
        4 => {
            fs = 1 - da;
            fd = 1;
        },
        5 => {
            fs = 0;
            fd = sa;
        },
        6 => {
            fs = 0;
            fd = 1 - sa;
        },
        7 => {
            fs = 1 - da;
            fd = sa;
        },
        8 => {
            fs = 1;
            fd = 1;
        },
        9 => {
            fs = 1;
            fd = 0;
        },
        10 => {
            fs = 1 - da;
            fd = 1 - sa;
        },
        else => {},
    }
    const oa = clampf(sa * fs + da * fd, 0, 1);
    if (oa <= 0) {
        storePixel(cv, pixels, idx, .{ 0, 0, 0, 0 });
        return;
    }
    for (0..3) |k| out[k] = (src[k] * sa * fs + dst[k] * da * fd) / oa;
    out[3] = oa;
    storePixel(cv, pixels, idx, out);
}
fn windingAt(path: *const Path, px: f32, py: f32, rule: c_int) bool {
    const subs = path.subs orelse return false;
    var wind: i32 = 0;
    var crossings: i32 = 0;
    for (0..path.len) |si| {
        const s = &subs[si];
        if (s.len < 2) continue;
        const pts = s.pts orelse continue;
        for (0..s.len) |i| {
            const a = pts[i];
            const b = pts[(i + 1) % s.len];
            if (a.y <= py) {
                if (b.y > py) {
                    const cross = (b.x - a.x) * (py - a.y) - (px - a.x) * (b.y - a.y);
                    if (cross > 0) wind += 1;
                }
            } else {
                if (b.y <= py) {
                    const cross = (b.x - a.x) * (py - a.y) - (px - a.x) * (b.y - a.y);
                    if (cross < 0) wind -= 1;
                }
            }
            if ((a.y > py) != (b.y > py)) {
                const xi = a.x + (py - a.y) * (b.x - a.x) / (b.y - a.y);
                if (px < xi) crossings += 1;
            }
        }
    }
    if (rule == 1) return @mod(crossings, 2) != 0;
    return wind != 0;
}
fn pathBounds(path: *const Path, cv: *Canvas) [4]c_int {
    var minx: f32 = 1.0e30;
    var miny: f32 = 1.0e30;
    var maxx: f32 = -1.0e30;
    var maxy: f32 = -1.0e30;
    if (path.subs) |subs| {
        for (0..path.len) |si| {
            const s = &subs[si];
            if (s.pts) |pts| {
                for (0..s.len) |i| {
                    if (pts[i].x < minx) minx = pts[i].x;
                    if (pts[i].y < miny) miny = pts[i].y;
                    if (pts[i].x > maxx) maxx = pts[i].x;
                    if (pts[i].y > maxy) maxy = pts[i].y;
                }
            }
        }
    }
    if (minx > maxx) return .{ 0, 0, 0, 0 };
    var x0: c_int = floorClampCInt(minx, -32768, 32768);
    var y0: c_int = floorClampCInt(miny, -32768, 32768);
    var x1: c_int = floorClampCInt(maxx, -32768, 32767) + 1;
    var y1: c_int = floorClampCInt(maxy, -32768, 32767) + 1;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > cv.w) x1 = cv.w;
    if (y1 > cv.h) y1 = cv.h;
    if (x1 < x0) x1 = x0;
    if (y1 < y0) y1 = y0;
    return .{ x0, y0, x1, y1 };
}
fn coverageAt(path: *const Path, x: c_int, y: c_int, rule: c_int) f32 {
    var hit: f32 = 0;
    const ss: usize = 4;
    for (0..ss) |j| {
        for (0..ss) |i| {
            const px = @as(f32, @floatFromInt(x)) + (@as(f32, @floatFromInt(i)) + 0.5) / 4.0;
            const py = @as(f32, @floatFromInt(y)) + (@as(f32, @floatFromInt(j)) + 0.5) / 4.0;
            if (windingAt(path, px, py, rule)) hit += 1;
        }
    }
    return hit / 16.0;
}

const ScanEdge = struct {
    ax: f32 = 0,
    ay: f32 = 0,
    bx: f32 = 0,
    by: f32 = 0,
    miny: f32 = 0,
    maxy: f32 = 0,
    delta: i32 = 0,
};
const ScanCross = struct {
    xi: f32 = 0,
    delta: i32 = 0,
};
const CoverageScan = struct {
    edges: ?[*]ScanEdge = null,
    edge_len: usize = 0,
    active: ?[*]ScanEdge = null,
    active_len: usize = 0,
    cross: ?[*]ScanCross = null,
    hits: ?[*]u8 = null,
    x0: c_int = 0,
    x1: c_int = 0,
    rule: c_int = 0,
    next_edge: usize = 0,
    cur_y: c_int = 0,
    started: bool = false,
    ok: bool = false,
    budget_bytes: usize = 0,
    failed: bool = false,
    fail_code: c_int = 0,
    total_pts: usize = 0,
};
fn sortScanEdges(edges: [*]ScanEdge, lo_in: usize, hi_in: usize) void {
    var lo = lo_in;
    var hi = hi_in;
    while (hi - lo >= 2) {
        const mid = lo + (hi - lo) / 2;
        const a = edges[lo].miny;
        const b = edges[mid].miny;
        const cc = edges[hi - 1].miny;
        const pivot = if (a < b) (if (b < cc) b else if (a < cc) cc else a) else (if (a < cc) a else if (b < cc) cc else b);
        var lt = lo;
        var i = lo;
        var gt = hi;
        while (i < gt) {
            if (edges[i].miny < pivot) {
                const tmp = edges[lt];
                edges[lt] = edges[i];
                edges[i] = tmp;
                lt += 1;
                i += 1;
            } else if (edges[i].miny > pivot) {
                gt -= 1;
                const tmp = edges[i];
                edges[i] = edges[gt];
                edges[gt] = tmp;
            } else {
                i += 1;
            }
        }
        if (lt - lo < hi - gt) {
            sortScanEdges(edges, lo, lt);
            lo = gt;
        } else {
            sortScanEdges(edges, gt, hi);
            hi = lt;
        }
    }
}
fn sortScanCross(cross: [*]ScanCross, lo_in: usize, hi_in: usize) void {
    var lo = lo_in;
    var hi = hi_in;
    while (hi - lo >= 2) {
        const mid = lo + (hi - lo) / 2;
        const a = cross[lo].xi;
        const b = cross[mid].xi;
        const cc = cross[hi - 1].xi;
        const pivot = if (a < b) (if (b < cc) b else if (a < cc) cc else a) else (if (a < cc) a else if (b < cc) cc else b);
        var lt = lo;
        var i = lo;
        var gt = hi;
        while (i < gt) {
            if (cross[i].xi < pivot) {
                const tmp = cross[lt];
                cross[lt] = cross[i];
                cross[i] = tmp;
                lt += 1;
                i += 1;
            } else if (cross[i].xi > pivot) {
                gt -= 1;
                const tmp = cross[i];
                cross[i] = cross[gt];
                cross[gt] = tmp;
            } else {
                i += 1;
            }
        }
        if (lt - lo < hi - gt) {
            sortScanCross(cross, lo, lt);
            lo = gt;
        } else {
            sortScanCross(cross, gt, hi);
            hi = lt;
        }
    }
}
fn coverageScanInit(path: *const Path, bounds: [4]c_int, rule: c_int) CoverageScan {
    var scan = CoverageScan{ .x0 = bounds[0], .x1 = bounds[2], .rule = rule };
    if (bounds[2] <= bounds[0] or bounds[3] <= bounds[1]) return scan;
    const subs = path.subs orelse return scan;
    var total: usize = 0;
    for (0..path.len) |si| {
        const sub = &subs[si];
        if (sub.len < 2 or sub.pts == null) continue;
        const pts = sub.pts orelse continue;
        for (0..sub.len) |i| {
            if (!finite(pts[i].x) or !finite(pts[i].y)) {
                scan.failed = true;
                scan.fail_code = abi.ERR_INVALID;
                scan.total_pts = 8388608;
                return scan;
            }
        }
        total += sub.len;
        if (total > 8388608) {
            scan.failed = true;
            scan.fail_code = abi.ERR_OOM;
            scan.total_pts = total;
            return scan;
        }
    }
    if (total == 0) return scan;
    scan.total_pts = total;
    const scan_bytes = total * (@sizeOf(ScanEdge) * 2 + @sizeOf(ScanCross)) + @as(usize, @intCast(bounds[2] - bounds[0]));
    if (!canvasBudgetAdd(scan_bytes)) {
        scan.failed = true;
        scan.fail_code = abi.ERR_OOM;
        return scan;
    }
    scan.budget_bytes = scan_bytes;
    const eraw = c.malloc(total * @sizeOf(ScanEdge)) orelse {
        canvasBudgetSub(scan_bytes);
        scan.budget_bytes = 0;
        scan.failed = true;
        scan.fail_code = abi.ERR_OOM;
        return scan;
    };
    scan.edges = @ptrCast(@alignCast(eraw));
    const araw = c.malloc(total * @sizeOf(ScanEdge)) orelse {
        c.free(eraw);
        scan.edges = null;
        canvasBudgetSub(scan.budget_bytes);
        scan.budget_bytes = 0;
        scan.failed = true;
        scan.fail_code = abi.ERR_OOM;
        return scan;
    };
    scan.active = @ptrCast(@alignCast(araw));
    const craw = c.malloc(total * @sizeOf(ScanCross)) orelse {
        c.free(eraw);
        c.free(araw);
        scan.edges = null;
        scan.active = null;
        canvasBudgetSub(scan.budget_bytes);
        scan.budget_bytes = 0;
        scan.failed = true;
        scan.fail_code = abi.ERR_OOM;
        return scan;
    };
    scan.cross = @ptrCast(@alignCast(craw));
    const width: usize = @intCast(bounds[2] - bounds[0]);
    const hraw = c.malloc(width) orelse {
        c.free(eraw);
        c.free(araw);
        c.free(craw);
        scan.edges = null;
        scan.active = null;
        scan.cross = null;
        canvasBudgetSub(scan.budget_bytes);
        scan.budget_bytes = 0;
        scan.failed = true;
        scan.fail_code = abi.ERR_OOM;
        return scan;
    };
    scan.hits = @ptrCast(hraw);
    const edges = scan.edges orelse unreachable;
    var n: usize = 0;
    for (0..path.len) |si| {
        const sub = &subs[si];
        if (sub.len < 2) continue;
        const pts = sub.pts orelse continue;
        for (0..sub.len) |i| {
            const a = pts[i];
            const b = pts[(i + 1) % sub.len];
            if (a.y == b.y) continue;
            edges[n] = .{
                .ax = a.x,
                .ay = a.y,
                .bx = b.x,
                .by = b.y,
                .miny = if (a.y < b.y) a.y else b.y,
                .maxy = if (a.y < b.y) b.y else a.y,
                .delta = if (b.y > a.y) 1 else -1,
            };
            n += 1;
        }
    }
    scan.edge_len = n;
    if (n > 1) sortScanEdges(edges, 0, n);
    scan.ok = true;
    return scan;
}
fn coverageScanFree(scan: *CoverageScan) void {
    if (scan.budget_bytes > 0) {
        canvasBudgetSub(scan.budget_bytes);
        scan.budget_bytes = 0;
    }
    c.free(@ptrCast(scan.edges));
    c.free(@ptrCast(scan.active));
    c.free(@ptrCast(scan.cross));
    c.free(@ptrCast(scan.hits));
    scan.edges = null;
    scan.active = null;
    scan.cross = null;
    scan.hits = null;
    scan.ok = false;
}
fn coverageScanRow(scan: *CoverageScan, y: c_int) void {
    const hits = scan.hits orelse return;
    const width: usize = @intCast(scan.x1 - scan.x0);
    _ = c.memset(@ptrCast(hits), 0, width);
    if (!scan.ok) return;
    if (!scan.started or y < scan.cur_y) {
        scan.next_edge = 0;
        scan.active_len = 0;
        scan.started = true;
    }
    scan.cur_y = y;
    const edges = scan.edges orelse return;
    const active = scan.active orelse return;
    const cross = scan.cross orelse return;
    for (0..4) |j| {
        const py = @as(f32, @floatFromInt(y)) + (@as(f32, @floatFromInt(j)) + 0.5) / 4.0;
        while (scan.next_edge < scan.edge_len and edges[scan.next_edge].miny <= py) {
            active[scan.active_len] = edges[scan.next_edge];
            scan.active_len += 1;
            scan.next_edge += 1;
        }
        var kept: usize = 0;
        for (0..scan.active_len) |ai| {
            if (active[ai].maxy > py) {
                active[kept] = active[ai];
                kept += 1;
            }
        }
        scan.active_len = kept;
        if (kept == 0) continue;
        var total_delta: i32 = 0;
        for (0..kept) |ai| {
            const e = active[ai];
            cross[ai] = .{ .xi = e.ax + (py - e.ay) * (e.bx - e.ax) / (e.by - e.ay), .delta = e.delta };
            total_delta += e.delta;
        }
        if (kept > 1) sortScanCross(cross, 0, kept);
        var wind = total_delta;
        var crossings: i32 = @intCast(kept);
        var ci: usize = 0;
        var x = scan.x0;
        while (x < scan.x1) : (x += 1) {
            for (0..4) |i| {
                const px = @as(f32, @floatFromInt(x)) + (@as(f32, @floatFromInt(i)) + 0.5) / 4.0;
                while (ci < kept and cross[ci].xi <= px) {
                    wind -= cross[ci].delta;
                    crossings -= 1;
                    ci += 1;
                }
                const inside = if (scan.rule == 1) @mod(crossings, 2) != 0 else wind != 0;
                if (inside) hits[@intCast(x - scan.x0)] += 1;
            }
        }
    }
}
fn coverageScanAt(scan: *const CoverageScan, path: *const Path, x: c_int, y: c_int) f32 {
    if (!scan.ok) return coverageAt(path, x, y, scan.rule);
    if (x < scan.x0 or x >= scan.x1) return 0;
    const hits = scan.hits orelse return 0;
    return @as(f32, @floatFromInt(hits[@intCast(x - scan.x0)])) / 16.0;
}

fn hasEffects(cv: *Canvas) bool {
    const st = cv.state;
    if ((st.shadow_color & 0xFF) != 0 and (st.shadow_blur > 0 or st.shadow_offset_x != 0 or st.shadow_offset_y != 0)) return true;
    if ((st.filter_shadow_color & 0xFF) != 0) return true;
    if (st.filter_blur > 0 or st.filter_brightness != 1 or st.filter_contrast != 1 or st.filter_grayscale != 0 or st.filter_sepia != 0 or st.filter_invert != 0 or st.filter_opacity != 1 or st.filter_saturate != 1 or st.filter_hue != 0) return true;
    return false;
}
fn blurChanAdd(sum: *[4]i64, px: u32, sign: i64) void {
    const a: i64 = @intCast(px & 0xFF);
    sum[0] += sign * @as(i64, @intCast((px >> 24) & 0xFF)) * a;
    sum[1] += sign * @as(i64, @intCast((px >> 16) & 0xFF)) * a;
    sum[2] += sign * @as(i64, @intCast((px >> 8) & 0xFF)) * a;
    sum[3] += sign * a;
}
fn blurPack(sum: [4]i64, cnt: i64) u32 {
    if (sum[3] <= 0) return 0;
    var out = [4]f32{ 0, 0, 0, @floatCast(@as(f64, @floatFromInt(sum[3])) / @as(f64, @floatFromInt(255 * cnt))) };
    for (0..3) |k| out[k] = @floatCast(@as(f64, @floatFromInt(sum[k])) / @as(f64, @floatFromInt(255 * sum[3])));
    return pack(out);
}
fn blurPixels(pixels: [*]u32, w: c_int, h: c_int, radius_in: f32) bool {
    if (!(radius_in > 0) or w <= 0 or h <= 0) return true;
    var radius: c_int = roundClampCInt(radius_in * 0.5 + 0.5, 0, 128);
    if (radius < 1) radius = 1;
    if (radius > 128) radius = 128;
    const n = @as(usize, @intCast(w)) * @as(usize, @intCast(h));
    const blur_bytes = n * @sizeOf(u32) + @as(usize, @intCast(w)) * 4 * @sizeOf(i64);
    if (!canvasBudgetAdd(blur_bytes)) return false;
    defer canvasBudgetSub(blur_bytes);
    const raw = c.malloc(n * @sizeOf(u32)) orelse return false;
    defer c.free(raw);
    const sraw = c.calloc(@as(usize, @intCast(w)) * 4, @sizeOf(i64)) orelse return false;
    defer c.free(sraw);
    const col_sums: [*]i64 = @ptrCast(@alignCast(sraw));
    bumpCanvasVersion();
    const tmp: [*]u32 = @ptrCast(@alignCast(raw));
    const cnt: i64 = 2 * @as(i64, radius) + 1;
    var pass: usize = 0;
    while (pass < 3) : (pass += 1) {
        var y: c_int = 0;
        while (y < h) : (y += 1) {
            var sum = [4]i64{ 0, 0, 0, 0 };
            var dx = -radius;
            while (dx <= radius) : (dx += 1) {
                var sx = dx;
                if (sx < 0) sx = 0;
                if (sx >= w) sx = w - 1;
                blurChanAdd(&sum, pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(w)) + @as(usize, @intCast(sx))], 1);
            }
            var x: c_int = 0;
            while (x < w) : (x += 1) {
                tmp[@as(usize, @intCast(y)) * @as(usize, @intCast(w)) + @as(usize, @intCast(x))] = blurPack(sum, cnt);
                if (x + 1 < w) {
                    var out_x = x - radius;
                    if (out_x < 0) out_x = 0;
                    var in_x = x + radius + 1;
                    if (in_x >= w) in_x = w - 1;
                    blurChanAdd(&sum, pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(w)) + @as(usize, @intCast(out_x))], -1);
                    blurChanAdd(&sum, pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(w)) + @as(usize, @intCast(in_x))], 1);
                }
            }
        }
        for (0..@as(usize, @intCast(w)) * 4) |ci| col_sums[ci] = 0;
        var dy = -radius;
        while (dy <= radius) : (dy += 1) {
            var sy = dy;
            if (sy < 0) sy = 0;
            if (sy >= h) sy = h - 1;
            var x: c_int = 0;
            while (x < w) : (x += 1) {
                const base = @as(usize, @intCast(x)) * 4;
                var s = [4]i64{ col_sums[base], col_sums[base + 1], col_sums[base + 2], col_sums[base + 3] };
                blurChanAdd(&s, tmp[@as(usize, @intCast(sy)) * @as(usize, @intCast(w)) + @as(usize, @intCast(x))], 1);
                for (0..4) |k| col_sums[base + k] = s[k];
            }
        }
        var yy: c_int = 0;
        while (yy < h) : (yy += 1) {
            var x: c_int = 0;
            while (x < w) : (x += 1) {
                const base = @as(usize, @intCast(x)) * 4;
                pixels[@as(usize, @intCast(yy)) * @as(usize, @intCast(w)) + @as(usize, @intCast(x))] = blurPack(.{ col_sums[base], col_sums[base + 1], col_sums[base + 2], col_sums[base + 3] }, cnt);
            }
            if (yy + 1 < h) {
                var out_y = yy - radius;
                if (out_y < 0) out_y = 0;
                var in_y = yy + radius + 1;
                if (in_y >= h) in_y = h - 1;
                var x2: c_int = 0;
                while (x2 < w) : (x2 += 1) {
                    const base = @as(usize, @intCast(x2)) * 4;
                    var s = [4]i64{ col_sums[base], col_sums[base + 1], col_sums[base + 2], col_sums[base + 3] };
                    blurChanAdd(&s, tmp[@as(usize, @intCast(out_y)) * @as(usize, @intCast(w)) + @as(usize, @intCast(x2))], -1);
                    blurChanAdd(&s, tmp[@as(usize, @intCast(in_y)) * @as(usize, @intCast(w)) + @as(usize, @intCast(x2))], 1);
                    for (0..4) |k| col_sums[base + k] = s[k];
                }
            }
        }
    }
    return true;
}
fn applyFilter(cv: *Canvas, pixels: [*]u32, w: c_int, h: c_int) void {
    bumpCanvasVersion();
    const st = cv.state;
    const n = @as(usize, @intCast(w)) * @as(usize, @intCast(h));
    const hue_rad = st.filter_hue * 3.141592653589793 / 180.0;
    const cos_h = cosf(hue_rad);
    const sin_h = sinf(hue_rad);
    for (0..n) |i| {
        var col = unpack(pixels[i]);
        if (col[3] <= 0) continue;
        for (0..3) |k| col[k] *= st.filter_brightness;
        for (0..3) |k| col[k] = (col[k] - 0.5) * st.filter_contrast + 0.5;
        if (st.filter_grayscale != 0) {
            const g = 0.2126 * col[0] + 0.7152 * col[1] + 0.0722 * col[2];
            for (0..3) |k| col[k] = col[k] + (g - col[k]) * clampf(st.filter_grayscale, 0, 1);
        }
        if (st.filter_sepia != 0) {
            const t = clampf(st.filter_sepia, 0, 1);
            const sr = 0.393 * col[0] + 0.769 * col[1] + 0.189 * col[2];
            const sg = 0.349 * col[0] + 0.686 * col[1] + 0.168 * col[2];
            const sb = 0.272 * col[0] + 0.534 * col[1] + 0.131 * col[2];
            col[0] = col[0] + (sr - col[0]) * t;
            col[1] = col[1] + (sg - col[1]) * t;
            col[2] = col[2] + (sb - col[2]) * t;
        }
        if (st.filter_invert != 0) {
            const t = clampf(st.filter_invert, 0, 1);
            for (0..3) |k| col[k] = col[k] + (1.0 - col[k] - col[k]) * t;
        }
        if (st.filter_saturate != 1) {
            const sat = st.filter_saturate;
            const r = col[0];
            const g = col[1];
            const b = col[2];
            col[0] = (0.213 + 0.787 * sat) * r + (0.715 - 0.715 * sat) * g + (0.072 - 0.072 * sat) * b;
            col[1] = (0.213 - 0.213 * sat) * r + (0.715 + 0.285 * sat) * g + (0.072 - 0.072 * sat) * b;
            col[2] = (0.213 - 0.213 * sat) * r + (0.715 - 0.715 * sat) * g + (0.072 + 0.928 * sat) * b;
        }
        if (st.filter_hue != 0) {
            const r = col[0];
            const g = col[1];
            const b = col[2];
            col[0] = (0.213 + cos_h * 0.787 - sin_h * 0.213) * r + (0.715 - cos_h * 0.715 - sin_h * 0.715) * g + (0.072 - cos_h * 0.072 + sin_h * 0.928) * b;
            col[1] = (0.213 - cos_h * 0.213 + sin_h * 0.143) * r + (0.715 + cos_h * 0.285 + sin_h * 0.140) * g + (0.072 - cos_h * 0.072 - sin_h * 0.283) * b;
            col[2] = (0.213 - cos_h * 0.213 - sin_h * 0.787) * r + (0.715 - cos_h * 0.715 + sin_h * 0.715) * g + (0.072 + cos_h * 0.928 + sin_h * 0.072) * b;
        }
        col[3] *= clampf(st.filter_opacity, 0, 1);
        pixels[i] = pack(col);
    }
    if (st.filter_blur > 0 and !blurPixels(pixels, w, h, st.filter_blur)) cv.draw_error = abi.ERR_OOM;
}
fn beginCapture(cv: *Canvas) ?[*]u32 {
    if (cv.capturing) return null;
    const pixels = cv.pixels orelse return null;
    if (cv.w <= 0 or cv.h <= 0) return null;
    const n = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
    if (!canvasBudgetAdd(n * @sizeOf(u32))) return null;
    const raw = c.malloc(n * @sizeOf(u32)) orelse {
        canvasBudgetSub(n * @sizeOf(u32));
        return null;
    };
    const before: [*]u32 = @ptrCast(@alignCast(raw));
    _ = c.memcpy(@ptrCast(before), @ptrCast(pixels), n * @sizeOf(u32));
    _ = c.memset(@ptrCast(pixels), 0, n * @sizeOf(u32));
    cv.capturing = true;
    cv.capture_n = n;
    cv.capture_w = cv.w;
    cv.capture_h = cv.h;
    return before;
}
fn overBuffer(buf: [*]u32, idx: usize, src: [4]f32) void {
    if (src[3] <= 0) return;
    const dst = unpack(buf[idx]);
    const oa = src[3] + dst[3] * (1.0 - src[3]);
    var out = [4]f32{ 0, 0, 0, oa };
    if (oa > 0) {
        for (0..3) |k| out[k] = (src[k] * src[3] + dst[k] * dst[3] * (1.0 - src[3])) / oa;
    }
    buf[idx] = pack(out);
}
fn endCapture(cv: *Canvas, before: [*]u32) void {
    const cap_n: usize = cv.capture_n;
    const cap_w: c_int = cv.capture_w;
    const cap_h: c_int = cv.capture_h;
    cv.capture_n = 0;
    cv.capture_w = 0;
    cv.capture_h = 0;
    defer canvasBudgetSub(cap_n * @sizeOf(u32));
    if (cv.w != cap_w or cv.h != cap_h or cv.w <= 0 or cv.h <= 0 or @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h)) != cap_n) {
        cv.draw_error = abi.ERR_INVALID;
        c.free(@ptrCast(before));
        cv.capturing = false;
        return;
    }
    const pixels = cv.pixels orelse {
        cv.draw_error = abi.ERR_INVALID;
        c.free(@ptrCast(before));
        cv.capturing = false;
        return;
    };
    const n = cap_n;
    if (!canvasBudgetAdd(n * @sizeOf(u32) * 2)) {
        cv.draw_error = abi.ERR_OOM;
        _ = c.memcpy(@ptrCast(pixels), @ptrCast(before), n * @sizeOf(u32));
        c.free(@ptrCast(before));
        cv.capturing = false;
        return;
    }
    defer canvasBudgetSub(n * @sizeOf(u32) * 2);
    const raw = c.malloc(n * @sizeOf(u32)) orelse {
        cv.draw_error = abi.ERR_OOM;
        _ = c.memcpy(@ptrCast(pixels), @ptrCast(before), n * @sizeOf(u32));
        c.free(@ptrCast(before));
        cv.capturing = false;
        return;
    };
    const shape: [*]u32 = @ptrCast(@alignCast(raw));
    _ = c.memcpy(@ptrCast(shape), @ptrCast(pixels), n * @sizeOf(u32));
    _ = c.memcpy(@ptrCast(pixels), @ptrCast(before), n * @sizeOf(u32));
    c.free(@ptrCast(before));
    cv.capturing = false;
    applyFilter(cv, shape, cv.w, cv.h);
    const sraw = c.calloc(n, @sizeOf(u32)) orelse {
        cv.draw_error = abi.ERR_OOM;
        c.free(raw);
        return;
    };
    const source: [*]u32 = @ptrCast(@alignCast(sraw));
    defer c.free(sraw);
    if ((cv.state.shadow_color & 0xFF) != 0 and (cv.state.shadow_blur > 0 or cv.state.shadow_offset_x != 0 or cv.state.shadow_offset_y != 0)) {
        const shadow_counted = canvasBudgetAdd(n * @sizeOf(u32));
        const shraw = if (shadow_counted) c.calloc(n, @sizeOf(u32)) else null;
        if (shraw == null) cv.draw_error = abi.ERR_OOM;
        if (shraw == null and shadow_counted) canvasBudgetSub(n * @sizeOf(u32));
        if (shraw) |sr| {
            defer canvasBudgetSub(n * @sizeOf(u32));
            const shadow: [*]u32 = @ptrCast(@alignCast(sr));
            const sc = unpack(cv.state.shadow_color);
            for (0..n) |i| {
                const a = unpack(shape[i])[3] * sc[3];
                shadow[i] = pack(.{ sc[0], sc[1], sc[2], a });
            }
            if (cv.state.shadow_blur > 0 and !blurPixels(shadow, cv.w, cv.h, cv.state.shadow_blur)) cv.draw_error = abi.ERR_OOM;
            var y: c_int = 0;
            while (y < cv.h) : (y += 1) {
                var x: c_int = 0;
                while (x < cv.w) : (x += 1) {
                    const dx = x + roundClampCInt(cv.state.shadow_offset_x, -32768, 32768);
                    const dy = y + roundClampCInt(cv.state.shadow_offset_y, -32768, 32768);
                    if (dx < 0 or dy < 0 or dx >= cv.w or dy >= cv.h) continue;
                    const col = unpack(shadow[@as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x))]);
                    overBuffer(source, @as(usize, @intCast(dy)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(dx)), col);
                }
            }
            c.free(sr);
        }
    }
    if ((cv.state.filter_shadow_color & 0xFF) != 0) {
        const shadow_counted = canvasBudgetAdd(n * @sizeOf(u32));
        const shraw = if (shadow_counted) c.calloc(n, @sizeOf(u32)) else null;
        if (shraw == null) cv.draw_error = abi.ERR_OOM;
        if (shraw == null and shadow_counted) canvasBudgetSub(n * @sizeOf(u32));
        if (shraw) |sr| {
            defer canvasBudgetSub(n * @sizeOf(u32));
            const shadow: [*]u32 = @ptrCast(@alignCast(sr));
            const sc = unpack(cv.state.filter_shadow_color);
            for (0..n) |i| {
                const a = unpack(shape[i])[3] * sc[3];
                shadow[i] = pack(.{ sc[0], sc[1], sc[2], a });
            }
            if (cv.state.filter_shadow_blur > 0 and !blurPixels(shadow, cv.w, cv.h, cv.state.filter_shadow_blur)) cv.draw_error = abi.ERR_OOM;
            var y: c_int = 0;
            while (y < cv.h) : (y += 1) {
                var x: c_int = 0;
                while (x < cv.w) : (x += 1) {
                    const dx = x + roundClampCInt(cv.state.filter_shadow_x, -32768, 32768);
                    const dy = y + roundClampCInt(cv.state.filter_shadow_y, -32768, 32768);
                    if (dx < 0 or dy < 0 or dx >= cv.w or dy >= cv.h) continue;
                    const col = unpack(shadow[@as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x))]);
                    overBuffer(source, @as(usize, @intCast(dy)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(dx)), col);
                }
            }
            c.free(sr);
        }
    }
    for (0..n) |i| overBuffer(source, i, unpack(shape[i]));
    c.free(raw);
    if (cv.state.clip) |cl| {
        const clip_n = @min(n, cl.n);
        if (cl.data == null) cv.draw_error = abi.ERR_INVALID;
        for (0..clip_n) |i| {
            var col = unpack(source[i]);
            if (cl.data) |clip_data| col[3] *= @as(f32, @floatFromInt(clip_data[i])) / 255.0;
            source[i] = pack(col);
        }
        for (clip_n..n) |i| {
            var col = unpack(source[i]);
            col[3] = 0;
            source[i] = pack(col);
        }
    }
    const saved_alpha = cv.state.alpha;
    const saved_clip = cv.state.clip;
    cv.state.alpha = 1;
    cv.state.clip = null;
    var y: c_int = 0;
    while (y < cv.h) : (y += 1) {
        var x: c_int = 0;
        while (x < cv.w) : (x += 1) {
            const col = unpack(source[@as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x))]);
            if (col[3] > 0) {
                compositePixel(cv, x, y, col, 1);
            } else if (compErasesOutside(cv.state.comp)) {
                compositePixel(cv, x, y, col, 0);
            }
        }
    }
    cv.state.alpha = saved_alpha;
    cv.state.clip = saved_clip;
}
fn fillPathInternal(cv: *Canvas, path: *const Path, paint: *const Paint, rule: c_int) void {
    if (!cv.capturing and hasEffects(cv)) {
        if (beginCapture(cv)) |before| {
            fillPathInternal(cv, path, paint, rule);
            endCapture(cv, before);
            return;
        }
        cv.draw_error = abi.ERR_OOM;
    }
    var inv: [6]f32 = undefined;
    const has_inv = invert(cv.state.m, &inv);
    const b = pathBounds(path, cv);
    var scan = coverageScanInit(path, b, rule);
    defer coverageScanFree(&scan);
    if (scan.failed and b[2] > b[0] and b[3] > b[1]) {
        const area: u64 = @as(u64, @intCast(b[2] - b[0])) * @as(u64, @intCast(b[3] - b[1]));
        if (area > 268435456 / @max(@as(u64, @intCast(scan.total_pts)), 1)) {
            cv.draw_error = scan.fail_code;
            return;
        }
        cv.draw_error = scan.fail_code;
    }
    const erase = compErasesOutside(cv.state.comp) and !cv.capturing;
    var y: c_int = if (erase) 0 else b[1];
    const y_end: c_int = if (erase) cv.h else b[3];
    while (y < y_end) : (y += 1) {
        if (y >= b[1] and y < b[3]) coverageScanRow(&scan, y);
        var x: c_int = if (erase) 0 else b[0];
        const x_end: c_int = if (erase) cv.w else b[2];
        while (x < x_end) : (x += 1) {
            const in_bounds = x >= b[0] and x < b[2] and y >= b[1] and y < b[3];
            const cov = if (in_bounds) coverageScanAt(&scan, path, x, y) else 0;
            if (cov <= 0) {
                if (erase) compositePixel(cv, x, y, .{ 0, 0, 0, 0 }, 0);
                continue;
            }
            const cx = @as(f32, @floatFromInt(x)) + 0.5;
            const cy = @as(f32, @floatFromInt(y)) + 0.5;
            const u = if (has_inv) xform(inv, cx, cy) else Pt{ .x = cx, .y = cy };
            compositePixel(cv, x, y, samplePaint(paint, u.x, u.y), cov);
        }
    }
}
fn normPt(p: Pt) Pt {
    const l = @sqrt(p.x * p.x + p.y * p.y);
    if (l <= 0) return .{ .x = 1, .y = 0 };
    return .{ .x = p.x / l, .y = p.y / l };
}
fn segNormal(a: Pt, b: Pt) Pt {
    const d = normPt(.{ .x = b.x - a.x, .y = b.y - a.y });
    return .{ .x = -d.y, .y = d.x };
}
fn appendJoin(out: *Sub, center: Pt, n1: Pt, n2: Pt, half: f32, side: f32, join: c_int, miter: f32) bool {
    var ok = true;
    const p1 = Pt{ .x = center.x + side * n1.x * half, .y = center.y + side * n1.y * half };
    const p2 = Pt{ .x = center.x + side * n2.x * half, .y = center.y + side * n2.y * half };
    const cross = n1.x * n2.y - n1.y * n2.x;
    const inner = cross * side < 0;
    if (inner) {
        const m = normPt(.{ .x = side * (n1.x + n2.x), .y = side * (n1.y + n2.y) });
        const den = m.x * side * n1.x + m.y * side * n1.y;
        if (den > 0.01) {
            if (!subAdd(out, .{ .x = center.x + m.x * half / den, .y = center.y + m.y * half / den })) ok = false;
            return ok;
        }
        if (!subAdd(out, p1)) ok = false;
        return ok;
    }
    if (join == 2) {
        if (!subAdd(out, p1)) ok = false;
        if (!subAdd(out, p2)) ok = false;
        return ok;
    }
    if (join == 1) {
        const a0 = atan2f(side * n1.y, side * n1.x);
        var a1 = atan2f(side * n2.y, side * n2.x);
        const pi: f32 = 3.141592653589793;
        if (cross * side > 0) {
            while (a1 < a0) a1 += 2.0 * pi;
        } else {
            while (a1 > a0) a1 -= 2.0 * pi;
        }
        const steps: usize = 8;
        for (0..steps + 1) |i| {
            const a = a0 + (a1 - a0) * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
            if (!subAdd(out, .{ .x = center.x + cosf(a) * half, .y = center.y + sinf(a) * half })) ok = false;
        }
        return ok;
    }
    const m = normPt(.{ .x = side * (n1.x + n2.x), .y = side * (n1.y + n2.y) });
    const den = m.x * side * n1.x + m.y * side * n1.y;
    if (den <= 0.01 or 1.0 / den > miter) {
        if (!subAdd(out, p1)) ok = false;
        if (!subAdd(out, p2)) ok = false;
        return ok;
    }
    if (!subAdd(out, .{ .x = center.x + m.x * half / den, .y = center.y + m.y * half / den })) ok = false;
    return ok;
}
fn appendCap(out: *Sub, center: Pt, dir: Pt, n: Pt, half: f32, cap_style: c_int, at_start: bool) bool {
    var ok = true;
    const outward = if (at_start) Pt{ .x = -dir.x, .y = -dir.y } else dir;
    if (cap_style == 2) {
        const ex = center.x + outward.x * half;
        const ey = center.y + outward.y * half;
        if (at_start) {
            if (!subAdd(out, .{ .x = ex - n.x * half, .y = ey - n.y * half })) ok = false;
            if (!subAdd(out, .{ .x = ex + n.x * half, .y = ey + n.y * half })) ok = false;
        } else {
            if (!subAdd(out, .{ .x = ex + n.x * half, .y = ey + n.y * half })) ok = false;
            if (!subAdd(out, .{ .x = ex - n.x * half, .y = ey - n.y * half })) ok = false;
        }
        return ok;
    }
    if (cap_style == 1) {
        const pi: f32 = 3.141592653589793;
        const side: f32 = if (at_start) -1 else 1;
        const a0 = atan2f(side * n.y, side * n.x);
        var delta: f32 = pi;
        const mid = a0 + delta * 0.5;
        if (cosf(mid) * outward.x + sinf(mid) * outward.y < 0) delta = -pi;
        const steps: usize = 10;
        for (0..steps + 1) |i| {
            const a = a0 + delta * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
            if (!subAdd(out, .{ .x = center.x + cosf(a) * half, .y = center.y + sinf(a) * half })) ok = false;
        }
    }
    return ok;
}
fn outlineRun(cv: *Canvas, pts: [*]const Pt, n: usize, closed: bool, out_path: *Path) bool {
    var ok = true;
    if (n < 2) {
        if (n == 1 and cv.state.cap_style == 1) {
            const s = pathNewSub(out_path) orelse return false;
            const half = cv.state.line_width * 0.5 * transformScale(cv);
            const pi: f32 = 3.141592653589793;
            for (0..20) |i| {
                const a = 2.0 * pi * @as(f32, @floatFromInt(i)) / 20.0;
                if (!subAdd(s, .{ .x = pts[0].x + cosf(a) * half, .y = pts[0].y + sinf(a) * half })) ok = false;
            }
            s.closed = true;
        }
        return ok;
    }
    const half = cv.state.line_width * 0.5 * transformScale(cv);
    var out = pathNewSub(out_path) orelse return false;
    const count = if (closed) n else n;
    for (0..count) |i| {
        const prev = if (i == 0) (if (closed) pts[n - 1] else pts[0]) else pts[i - 1];
        const next = if (i + 1 >= n) (if (closed) pts[0] else pts[n - 1]) else pts[i + 1];
        if (!closed and i == 0) {
            const nn = segNormal(pts[0], pts[1]);
            if (!subAdd(out, .{ .x = pts[0].x + nn.x * half, .y = pts[0].y + nn.y * half })) ok = false;
        } else if (!closed and i == n - 1) {
            const nn = segNormal(pts[n - 2], pts[n - 1]);
            if (!subAdd(out, .{ .x = pts[i].x + nn.x * half, .y = pts[i].y + nn.y * half })) ok = false;
        } else {
            if (!appendJoin(out, pts[i], segNormal(prev, pts[i]), segNormal(pts[i], next), half, 1, cv.state.join, cv.state.miter)) ok = false;
        }
    }
    if (!closed) {
        const dir = normPt(.{ .x = pts[n - 1].x - pts[n - 2].x, .y = pts[n - 1].y - pts[n - 2].y });
        const nn = segNormal(pts[n - 2], pts[n - 1]);
        if (!appendCap(out, pts[n - 1], dir, nn, half, cv.state.cap_style, false)) ok = false;
    } else {
        out.closed = true;
        out = pathNewSub(out_path) orelse return false;
    }
    var ri: usize = count;
    while (ri > 0) {
        ri -= 1;
        const i = ri;
        const prev = if (i == 0) (if (closed) pts[n - 1] else pts[0]) else pts[i - 1];
        const next = if (i + 1 >= n) (if (closed) pts[0] else pts[n - 1]) else pts[i + 1];
        if (!closed and i == 0) {
            const nn = segNormal(pts[0], pts[1]);
            if (!subAdd(out, .{ .x = pts[0].x - nn.x * half, .y = pts[0].y - nn.y * half })) ok = false;
        } else if (!closed and i == n - 1) {
            const nn = segNormal(pts[n - 2], pts[n - 1]);
            if (!subAdd(out, .{ .x = pts[i].x - nn.x * half, .y = pts[i].y - nn.y * half })) ok = false;
        } else {
            if (!appendJoin(out, pts[i], segNormal(pts[i], next), segNormal(prev, pts[i]), half, -1, cv.state.join, cv.state.miter)) ok = false;
        }
    }
    if (!closed) {
        const dir = normPt(.{ .x = pts[1].x - pts[0].x, .y = pts[1].y - pts[0].y });
        const nn = segNormal(pts[0], pts[1]);
        if (!appendCap(out, pts[0], dir, nn, half, cv.state.cap_style, true)) ok = false;
    }
    out.closed = true;
    return ok;
}
fn transformScale(cv: *Canvas) f32 {
    const m = cv.state.m;
    const sx = @sqrt(m[0] * m[0] + m[1] * m[1]);
    const sy = @sqrt(m[2] * m[2] + m[3] * m[3]);
    const s = (sx + sy) * 0.5;
    return if (s > 0) s else 1;
}
fn strokePathInternal(cv: *Canvas, path: *const Path, paint: *const Paint) void {
    if (!cv.capturing and hasEffects(cv)) {
        if (beginCapture(cv)) |before| {
            strokePathInternal(cv, path, paint);
            endCapture(cv, before);
            return;
        }
        cv.draw_error = abi.ERR_OOM;
    }
    var outline = Path{};
    var outline_ok = true;
    defer freePath(&outline);
    const subs = path.subs orelse return;
    for (0..path.len) |si| {
        const s = &subs[si];
        if (s.len == 0) continue;
        const pts = s.pts orelse continue;
        if (cv.state.dash_len == 0) {
            if (!outlineRun(cv, pts, s.len, s.closed, &outline)) outline_ok = false;
            continue;
        }
        const scale = transformScale(cv);
        var pattern: [32]f32 = undefined;
        var plen = cv.state.dash_len;
        for (0..plen) |i| pattern[i] = cv.state.dash[i] * scale;
        if (@mod(plen, 2) == 1) {
            for (0..plen) |i| pattern[plen + i] = pattern[i];
            plen *= 2;
        }
        var total: f32 = 0;
        for (0..plen) |i| total += pattern[i];
        if (total <= 0) {
            if (!outlineRun(cv, pts, s.len, s.closed, &outline)) outline_ok = false;
            continue;
        }
        var idx: usize = 0;
        var remain: f32 = pattern[0];
        var off = fmodf(cv.state.dash_offset * scale, total);
        if (off < 0) off += total;
        while (off >= remain) {
            off -= remain;
            idx = (idx + 1) % plen;
            remain = pattern[idx];
        }
        remain -= off;
        var run = Sub{};
        defer {
            canvasBudgetSub(run.cap * @sizeOf(Pt));
            c.free(@ptrCast(run.pts));
        }
        const seg_count = if (s.closed) s.len else s.len - 1;
        for (0..seg_count) |i| {
            var a = pts[i];
            const b = pts[(i + 1) % s.len];
            var seg_left = @sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
            if (seg_left <= 0) continue;
            const dir = Pt{ .x = (b.x - a.x) / seg_left, .y = (b.y - a.y) / seg_left };
            while (seg_left > 0) {
                const step = if (remain < seg_left) remain else seg_left;
                const nb = Pt{ .x = a.x + dir.x * step, .y = a.y + dir.y * step };
                if (@mod(idx, 2) == 0) {
                    if (run.len == 0 and !subAdd(&run, a)) outline_ok = false;
                    if (!subAdd(&run, nb)) outline_ok = false;
                }
                a = nb;
                seg_left -= step;
                remain -= step;
                if (remain <= 0.0001) {
                    if (@mod(idx, 2) == 0 and run.len >= 2) {
                        if (run.pts) |rp| { if (!outlineRun(cv, rp, run.len, false, &outline)) outline_ok = false; }
                    }
                    run.len = 0;
                    idx = (idx + 1) % plen;
                    remain = pattern[idx];
                    if (remain <= 0) remain = 0.0001;
                }
            }
        }
        if (run.len >= 2) {
            if (run.pts) |rp| { if (!outlineRun(cv, rp, run.len, false, &outline)) outline_ok = false; }
        }
    }
    if (outline_ok) {
        fillPathInternal(cv, &outline, paint, 0);
    } else {
        cv.draw_error = abi.ERR_OOM;
    }
}
fn curSub(cv: *Canvas) ?*Sub {
    if (cv.path.len == 0) return pathNewSub(&cv.path);
    const subs = cv.path.subs orelse return null;
    return &subs[cv.path.len - 1];
}
fn ensureCur(cv: *Canvas, x: f32, y: f32) void {
    if (!cv.has_cur) {
        const p = xform(cv.state.m, x, y);
        const s = pathNewSub(&cv.path) orelse {
            cv.draw_error = abi.ERR_OOM;
            return;
        };
        if (!subAdd(s, p)) cv.draw_error = abi.ERR_OOM;
        cv.cur = p;
        cv.start = p;
        cv.has_cur = true;
    }
}
fn addLineUser(cv: *Canvas, x: f32, y: f32) void {
    if (!finite(x) or !finite(y)) return;
    ensureCur(cv, x, y);
    const p = xform(cv.state.m, x, y);
    const s = curSub(cv) orelse {
        cv.draw_error = abi.ERR_OOM;
        return;
    };
    if (!subAdd(s, p)) cv.draw_error = abi.ERR_OOM;
    cv.cur = p;
}
fn addCurve(cv: *Canvas, pts: [4]Pt, cubic: bool) void {
    const steps: usize = 32;
    const s = curSub(cv) orelse {
        cv.draw_error = abi.ERR_OOM;
        return;
    };
    for (1..steps + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const u = 1.0 - t;
        var p: Pt = undefined;
        if (cubic) {
            p.x = u * u * u * pts[0].x + 3.0 * u * u * t * pts[1].x + 3.0 * u * t * t * pts[2].x + t * t * t * pts[3].x;
            p.y = u * u * u * pts[0].y + 3.0 * u * u * t * pts[1].y + 3.0 * u * t * t * pts[2].y + t * t * t * pts[3].y;
        } else {
            p.x = u * u * pts[0].x + 2.0 * u * t * pts[1].x + t * t * pts[2].x;
            p.y = u * u * pts[0].y + 2.0 * u * t * pts[1].y + t * t * pts[2].y;
        }
        if (!subAdd(s, p)) cv.draw_error = abi.ERR_OOM;
        cv.cur = p;
    }
}
fn resetState(cv: *Canvas) void {
    cv.save_overflow = 0;
    for (0..cv.stack_len) |i| freeState(cv, &(cv.stack orelse return)[i]);
    cv.stack_len = 0;
    freeState(cv, &cv.state);
    cv.state = .{};
    freePath(&cv.path);
    cv.has_cur = false;
}
export fn if_canvas_new(width: c_int, height: c_int) callconv(.c) ?*Canvas {
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return null;
    if (@as(i64, width) * @as(i64, height) > 33554432) return null;
    if (!canvasBudgetAdd(@sizeOf(Canvas))) return null;
    const cv = abi.create(Canvas) orelse {
        canvasBudgetSub(@sizeOf(Canvas));
        return null;
    };
    cv.* = .{};
    cv.w = width;
    cv.h = height;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    if (!canvasBudgetAdd(n * @sizeOf(u32))) {
        canvasBudgetSub(@sizeOf(Canvas));
        abi.destroy(cv);
        return null;
    }
    const raw = c.calloc(n, @sizeOf(u32)) orelse {
        canvasBudgetSub(n * @sizeOf(u32) + @sizeOf(Canvas));
        abi.destroy(cv);
        return null;
    };
    cv.pixels = @ptrCast(@alignCast(raw));
    cv.alive = true;
    return cv;
}
export fn if_canvas_destroy(cv: ?*Canvas) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.alive = false;
    for (0..canvas_nodes.len) |i| {
        if (canvas_nodes[i].cv == v) canvas_nodes[i] = .{};
    }
    resetState(v);
    canvasBudgetSub(v.stack_cap * @sizeOf(State));
    c.free(@ptrCast(v.stack));
    if (v.pixels != null and v.w > 0 and v.h > 0) {
        canvasBudgetSub(@as(usize, @intCast(v.w)) * @as(usize, @intCast(v.h)) * @sizeOf(u32));
    }
    c.free(@ptrCast(v.pixels));
    v.pixels = null;
    v.w = 0;
    v.h = 0;
    v.stack = null;
    v.stack_len = 0;
    v.stack_cap = 0;
    if (canvas_quarantine[canvas_quarantine_next]) |old| {
        canvasBudgetSub(@sizeOf(Canvas));
        abi.destroy(old);
    }
    canvas_quarantine[canvas_quarantine_next] = v;
    canvas_quarantine_next = (canvas_quarantine_next + 1) % canvas_quarantine.len;
}
export fn if_canvas_take_error(cv: ?*Canvas) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const rc = v.draw_error;
    v.draw_error = 0;
    return rc;
}
export fn if_canvas_width(cv: ?*const Canvas) callconv(.c) c_int {
    const v = cv orelse return 0;
    if (!v.alive) return 0;
    return v.w;
}
export fn if_canvas_height(cv: ?*const Canvas) callconv(.c) c_int {
    const v = cv orelse return 0;
    if (!v.alive) return 0;
    return v.h;
}
export fn if_canvas_pixels(cv: ?*Canvas) callconv(.c) ?[*]u32 {
    const v = cv orelse return null;
    if (!v.alive) return null;
    return v.pixels;
}
export fn if_canvas_pixel(cv: ?*const Canvas, x: c_int, y: c_int) callconv(.c) u32 {
    const v = cv orelse return 0;
    if (!v.alive) return 0;
    if (x < 0 or y < 0 or x >= v.w or y >= v.h) return 0;
    const pixels = v.pixels orelse return 0;
    return pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(x))];
}
export fn if_canvas_resize(cv: ?*Canvas, width: c_int, height: c_int) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 16384 or height > 16384) return abi.ERR_INVALID;
    if (@as(i64, width) * @as(i64, height) > 33554432) return abi.ERR_INVALID;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    const old_bytes = if (v.pixels != null and v.w > 0 and v.h > 0) @as(usize, @intCast(v.w)) * @as(usize, @intCast(v.h)) * @sizeOf(u32) else 0;
    if (n * @sizeOf(u32) > old_bytes and !canvasBudgetAdd(n * @sizeOf(u32) - old_bytes)) return abi.ERR_OOM;
    const raw = c.calloc(n, @sizeOf(u32)) orelse {
        if (n * @sizeOf(u32) > old_bytes) canvasBudgetSub(n * @sizeOf(u32) - old_bytes);
        return abi.ERR_OOM;
    };
    if (old_bytes > n * @sizeOf(u32)) canvasBudgetSub(old_bytes - n * @sizeOf(u32));
    resetState(v);
    c.free(@ptrCast(v.pixels));
    v.pixels = @ptrCast(@alignCast(raw));
    v.w = width;
    v.h = height;
    if (!v.alpha_enabled) {
        for (0..n) |i| (v.pixels orelse unreachable)[i] = 0x000000FF;
    }
    bumpCanvasVersion();
    return abi.OK;
}
export fn if_canvas_save(cv: ?*Canvas) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (v.save_overflow > 0) {
        v.save_overflow += 1;
        return;
    }
    if (!ensureCapBudgeted(State, &v.stack, v.stack_len, &v.stack_cap, 16384)) {
        v.draw_error = abi.ERR_OOM;
        v.save_overflow += 1;
        return;
    }
    const stack = v.stack orelse {
        v.draw_error = abi.ERR_OOM;
        v.save_overflow += 1;
        return;
    };
    stack[v.stack_len] = .{};
    if (!copyState(v, &stack[v.stack_len], &v.state)) {
        freeState(v, &stack[v.stack_len]);
        v.draw_error = abi.ERR_OOM;
        v.save_overflow += 1;
        return;
    }
    v.stack_len += 1;
}
export fn if_canvas_restore(cv: ?*Canvas) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (v.save_overflow > 0) {
        v.save_overflow -= 1;
        return;
    }
    if (v.stack_len == 0) return;
    v.stack_len -= 1;
    const stack = v.stack orelse return;
    freeState(v, &v.state);
    v.state = stack[v.stack_len];
    stack[v.stack_len] = .{};
}
export fn if_canvas_set_global_alpha(cv: ?*Canvas, alpha: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (finite(alpha)) v.state.alpha = clampf(alpha, 0, 1);
}
export fn if_canvas_global_alpha(cv: ?*const Canvas) callconv(.c) f32 {
    const v = cv orelse return 1;
    if (!v.alive) return 1;
    return v.state.alpha;
}
export fn if_canvas_set_composite(cv: ?*Canvas, op: c_int) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (op >= 0 and op <= 25) v.state.comp = op;
}
fn canvasStrEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        var ca = a[i];
        var cb = b[i];
        if (ca >= 'A' and ca <= 'Z') ca += 32;
        if (cb >= 'A' and cb <= 'Z') cb += 32;
        if (ca != cb) return false;
    }
    return true;
}
fn canvasTrim(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and (s[a] == ' ' or s[a] == '\t' or s[a] == '\n' or s[a] == '\r')) a += 1;
    while (b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\n' or s[b - 1] == '\r')) b -= 1;
    return s[a..b];
}
export fn if_canvas_composite_op_code(name: ?[*:0]const u8) callconv(.c) c_int {
    const n = name orelse return -1;
    const s = canvasTrim(abi.sliceZ(n));
    const names = [_][]const u8{
        "source-over", "source-in", "source-out", "source-atop",
        "destination-over", "destination-in", "destination-out", "destination-atop",
        "lighter", "copy", "xor", "multiply", "screen", "overlay", "darken",
        "lighten", "color-dodge", "color-burn", "hard-light", "soft-light",
        "difference", "exclusion", "hue", "saturation", "color", "luminosity",
    };
    for (names, 0..) |candidate, i| {
        if (canvasStrEq(s, candidate)) return @intCast(i);
    }
    return -1;
}
fn canvasHexVal(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn canvasParseNumber(s: []const u8, pos: *usize) ?f32 {
    var i = pos.*;
    while (i < s.len and (s[i] == ' ' or s[i] == '\t' or s[i] == ',' or s[i] == '/')) i += 1;
    if (i >= s.len) return null;
    const start = i;
    if (s[i] == '+' or s[i] == '-') i += 1;
    var digits: usize = 0;
    while (i < s.len and s[i] >= '0' and s[i] <= '9') {
        i += 1;
        digits += 1;
    }
    if (i < s.len and s[i] == '.') {
        i += 1;
        while (i < s.len and s[i] >= '0' and s[i] <= '9') {
            i += 1;
            digits += 1;
        }
    }
    if (digits == 0) return null;
    if (i < s.len and (s[i] == 'e' or s[i] == 'E')) {
        var j = i + 1;
        if (j < s.len and (s[j] == '+' or s[j] == '-')) j += 1;
        var ed: usize = 0;
        while (j < s.len and s[j] >= '0' and s[j] <= '9') {
            j += 1;
            ed += 1;
        }
        if (ed > 0) i = j;
    }
    var tmp: [48]u8 = undefined;
    const tl = if (i - start > 47) 47 else i - start;
    for (0..tl) |k| tmp[k] = s[start + k];
    tmp[tl] = 0;
    pos.* = i;
    return @floatCast(c.strtod(@ptrCast(&tmp), null));
}
const CanvasNamedColor = struct { name: []const u8, rgb: [3]u8 };
const canvas_named_colors = [_]CanvasNamedColor{
    .{ .name = "black", .rgb = .{ 0, 0, 0 } },
    .{ .name = "white", .rgb = .{ 255, 255, 255 } },
    .{ .name = "red", .rgb = .{ 255, 0, 0 } },
    .{ .name = "green", .rgb = .{ 0, 128, 0 } },
    .{ .name = "lime", .rgb = .{ 0, 255, 0 } },
    .{ .name = "blue", .rgb = .{ 0, 0, 255 } },
    .{ .name = "yellow", .rgb = .{ 255, 255, 0 } },
    .{ .name = "cyan", .rgb = .{ 0, 255, 255 } },
    .{ .name = "aqua", .rgb = .{ 0, 255, 255 } },
    .{ .name = "magenta", .rgb = .{ 255, 0, 255 } },
    .{ .name = "fuchsia", .rgb = .{ 255, 0, 255 } },
    .{ .name = "gray", .rgb = .{ 128, 128, 128 } },
    .{ .name = "grey", .rgb = .{ 128, 128, 128 } },
    .{ .name = "silver", .rgb = .{ 192, 192, 192 } },
    .{ .name = "maroon", .rgb = .{ 128, 0, 0 } },
    .{ .name = "olive", .rgb = .{ 128, 128, 0 } },
    .{ .name = "purple", .rgb = .{ 128, 0, 128 } },
    .{ .name = "teal", .rgb = .{ 0, 128, 128 } },
    .{ .name = "navy", .rgb = .{ 0, 0, 128 } },
    .{ .name = "orange", .rgb = .{ 255, 165, 0 } },
    .{ .name = "pink", .rgb = .{ 255, 192, 203 } },
    .{ .name = "brown", .rgb = .{ 165, 42, 42 } },
    .{ .name = "gold", .rgb = .{ 255, 215, 0 } },
    .{ .name = "violet", .rgb = .{ 238, 130, 238 } },
    .{ .name = "indigo", .rgb = .{ 75, 0, 130 } },
    .{ .name = "coral", .rgb = .{ 255, 127, 80 } },
    .{ .name = "salmon", .rgb = .{ 250, 128, 114 } },
    .{ .name = "khaki", .rgb = .{ 240, 230, 140 } },
    .{ .name = "beige", .rgb = .{ 245, 245, 220 } },
    .{ .name = "ivory", .rgb = .{ 255, 255, 240 } },
    .{ .name = "turquoise", .rgb = .{ 64, 224, 208 } },
    .{ .name = "tan", .rgb = .{ 210, 180, 140 } },
    .{ .name = "skyblue", .rgb = .{ 135, 206, 235 } },
    .{ .name = "lightblue", .rgb = .{ 173, 216, 230 } },
    .{ .name = "lightgreen", .rgb = .{ 144, 238, 144 } },
    .{ .name = "lightgray", .rgb = .{ 211, 211, 211 } },
    .{ .name = "lightgrey", .rgb = .{ 211, 211, 211 } },
    .{ .name = "darkblue", .rgb = .{ 0, 0, 139 } },
    .{ .name = "darkgreen", .rgb = .{ 0, 100, 0 } },
    .{ .name = "darkred", .rgb = .{ 139, 0, 0 } },
    .{ .name = "darkgray", .rgb = .{ 169, 169, 169 } },
    .{ .name = "darkgrey", .rgb = .{ 169, 169, 169 } },
    .{ .name = "crimson", .rgb = .{ 220, 20, 60 } },
    .{ .name = "royalblue", .rgb = .{ 65, 105, 225 } },
    .{ .name = "forestgreen", .rgb = .{ 34, 139, 34 } },
    .{ .name = "slateblue", .rgb = .{ 106, 90, 205 } },
    .{ .name = "hotpink", .rgb = .{ 255, 105, 180 } },
    .{ .name = "tomato", .rgb = .{ 255, 99, 71 } },
    .{ .name = "steelblue", .rgb = .{ 70, 130, 180 } },
    .{ .name = "seagreen", .rgb = .{ 46, 139, 87 } },
    .{ .name = "sienna", .rgb = .{ 160, 82, 45 } },
    .{ .name = "plum", .rgb = .{ 221, 160, 221 } },
    .{ .name = "orchid", .rgb = .{ 218, 112, 214 } },
    .{ .name = "lavender", .rgb = .{ 230, 230, 250 } },
    .{ .name = "azure", .rgb = .{ 240, 255, 255 } },
    .{ .name = "snow", .rgb = .{ 255, 250, 250 } },
    .{ .name = "rebeccapurple", .rgb = .{ 102, 51, 153 } },
};
export fn if_canvas_parse_color(text: ?[*:0]const u8, out_rgba: ?*u32) callconv(.c) c_int {
    const t = text orelse return abi.ERR_INVALID;
    const out = out_rgba orelse return abi.ERR_INVALID;
    const s = canvasTrim(abi.sliceZ(t));
    if (s.len == 0) return abi.ERR_INVALID;
    if (canvasStrEq(s, "transparent")) {
        out.* = 0;
        return abi.OK;
    }
    if (s[0] == '#') {
        const hex = s[1..];
        var vals: [8]u8 = @splat(0);
        if (hex.len != 3 and hex.len != 4 and hex.len != 6 and hex.len != 8) return abi.ERR_INVALID;
        for (hex, 0..) |ch, i| {
            vals[i] = canvasHexVal(ch) orelse return abi.ERR_INVALID;
        }
        if (hex.len == 3 or hex.len == 4) {
            const r: u32 = vals[0] * 17;
            const g: u32 = vals[1] * 17;
            const b: u32 = vals[2] * 17;
            const a: u32 = if (hex.len == 4) vals[3] * 17 else 255;
            out.* = (r << 24) | (g << 16) | (b << 8) | a;
            return abi.OK;
        }
        var rgba: u32 = 0;
        for (0..hex.len / 2) |i| {
            rgba = (rgba << 8) | (@as(u32, vals[i * 2]) << 4) | vals[i * 2 + 1];
        }
        if (hex.len == 6) rgba = (rgba << 8) | 0xFF;
        out.* = rgba;
        return abi.OK;
    }
    const is_rgb = s.len > 4 and canvasStrEq(s[0..3], "rgb");
    const is_hsl = s.len > 4 and canvasStrEq(s[0..3], "hsl");
    if (is_rgb or is_hsl) {
        var pos: usize = 3;
        if (pos < s.len and (s[pos] == 'a' or s[pos] == 'A')) pos += 1;
        while (pos < s.len and (s[pos] == ' ' or s[pos] == '(')) pos += 1;
        var comps: [4]f32 = .{ 0, 0, 0, 1 };
        var got: usize = 0;
        while (got < 4) {
            const v = canvasParseNumber(s, &pos) orelse break;
            var is_pct = false;
            if (pos < s.len and s[pos] == '%') {
                is_pct = true;
                pos += 1;
            }
            if (pos + 2 < s.len and canvasStrEq(s[pos .. pos + 3], "deg")) pos += 3;
            if (is_rgb) {
                comps[got] = if (got < 3) (if (is_pct) v / 100.0 else v / 255.0) else (if (is_pct) v / 100.0 else v);
            } else {
                comps[got] = if (got == 0) v else if (got < 3) v / 100.0 else (if (is_pct) v / 100.0 else v);
            }
            got += 1;
            while (pos < s.len and (s[pos] == ' ' or s[pos] == ',' or s[pos] == '/')) pos += 1;
            if (pos < s.len and s[pos] == ')') break;
        }
        if (got < 3) return abi.ERR_INVALID;
        if (is_rgb) {
            out.* = pack(.{ comps[0], comps[1], comps[2], comps[3] });
            return abi.OK;
        }
        var hue = comps[0];
        hue = hue - 360.0 * floorf(hue / 360.0);
        const sat = clampf(comps[1], 0, 1);
        const light = clampf(comps[2], 0, 1);
        const chroma = (1 - absf(2 * light - 1)) * sat;
        const x = chroma * (1 - absf(fmodf(hue / 60.0, 2) - 1));
        const m = light - chroma / 2;
        var rgb: [3]f32 = .{ 0, 0, 0 };
        if (hue < 60) {
            rgb = .{ chroma, x, 0 };
        } else if (hue < 120) {
            rgb = .{ x, chroma, 0 };
        } else if (hue < 180) {
            rgb = .{ 0, chroma, x };
        } else if (hue < 240) {
            rgb = .{ 0, x, chroma };
        } else if (hue < 300) {
            rgb = .{ x, 0, chroma };
        } else {
            rgb = .{ chroma, 0, x };
        }
        out.* = pack(.{ rgb[0] + m, rgb[1] + m, rgb[2] + m, comps[3] });
        return abi.OK;
    }
    for (canvas_named_colors) |nc| {
        if (canvasStrEq(s, nc.name)) {
            out.* = (@as(u32, nc.rgb[0]) << 24) | (@as(u32, nc.rgb[1]) << 16) | (@as(u32, nc.rgb[2]) << 8) | 0xFF;
            return abi.OK;
        }
    }
    return abi.ERR_INVALID;
}
fn canvasContainsWord(s: []const u8, word: []const u8) bool {
    if (s.len < word.len) return false;
    for (0..s.len - word.len + 1) |i| {
        if (canvasStrEq(s[i .. i + word.len], word)) return true;
    }
    return false;
}
export fn if_canvas_set_fill_color(cv: ?*Canvas, rgba: u32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    freePaint(&v.state.fill);
    v.state.fill = .{ .kind = 0, .color = rgba };
}
export fn if_canvas_set_stroke_color(cv: ?*Canvas, rgba: u32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    freePaint(&v.state.stroke);
    v.state.stroke = .{ .kind = 0, .color = rgba };
}
export fn if_canvas_set_fill_gradient(cv: ?*Canvas, g: ?*const Gradient) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const gr = g orelse {
        freePaint(&v.state.fill);
        return abi.OK;
    };
    if (!gr.alive) return abi.ERR_INVALID;
    @constCast(gr).refs += 1;
    freePaint(&v.state.fill);
    v.state.fill = .{ .kind = 1, .grad = @constCast(gr) };
    return abi.OK;
}
export fn if_canvas_set_stroke_gradient(cv: ?*Canvas, g: ?*const Gradient) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const gr = g orelse {
        freePaint(&v.state.stroke);
        return abi.OK;
    };
    if (!gr.alive) return abi.ERR_INVALID;
    @constCast(gr).refs += 1;
    freePaint(&v.state.stroke);
    v.state.stroke = .{ .kind = 1, .grad = @constCast(gr) };
    return abi.OK;
}
export fn if_canvas_set_fill_pattern(cv: ?*Canvas, pat: ?*const Pattern) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const pt = pat orelse {
        freePaint(&v.state.fill);
        return abi.OK;
    };
    if (!pt.alive) return abi.ERR_INVALID;
    @constCast(pt).refs += 1;
    freePaint(&v.state.fill);
    v.state.fill = .{ .kind = 2, .pat = @constCast(pt) };
    return abi.OK;
}
export fn if_canvas_set_stroke_pattern(cv: ?*Canvas, pat: ?*const Pattern) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const pt = pat orelse {
        freePaint(&v.state.stroke);
        return abi.OK;
    };
    if (!pt.alive) return abi.ERR_INVALID;
    @constCast(pt).refs += 1;
    freePaint(&v.state.stroke);
    v.state.stroke = .{ .kind = 2, .pat = @constCast(pt) };
    return abi.OK;
}
export fn if_canvas_set_line_width(cv: ?*Canvas, width: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (finite(width) and width > 0) v.state.line_width = width;
}
export fn if_canvas_set_line_join(cv: ?*Canvas, join: c_int) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (join >= 0 and join <= 2) v.state.join = join;
}
export fn if_canvas_set_line_cap(cv: ?*Canvas, cap_style: c_int) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (cap_style >= 0 and cap_style <= 2) v.state.cap_style = cap_style;
}
export fn if_canvas_set_miter_limit(cv: ?*Canvas, limit: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (finite(limit) and limit > 0) v.state.miter = limit;
}
export fn if_canvas_set_line_dash(cv: ?*Canvas, segments: ?[*]const f32, count: usize, offset: f32) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    if (count > 16) return abi.ERR_INVALID;
    if (count > 0 and segments == null) return abi.ERR_INVALID;
    var any: bool = false;
    if (segments) |segs| {
        for (0..count) |i| {
            if (!finite(segs[i]) or segs[i] < 0) return abi.ERR_INVALID;
            if (segs[i] > 0) any = true;
        }
        for (0..count) |i| v.state.dash[i] = segs[i];
    }
    v.state.dash_len = if (any) count else 0;
    v.state.dash_offset = if (finite(offset)) offset else 0;
    return abi.OK;
}
export fn if_canvas_set_font_size(cv: ?*Canvas, size: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (finite(size) and size > 0) v.state.font_size = size;
}
export fn if_canvas_set_text_align(cv: ?*Canvas, align_: c_int) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (align_ >= 0 and align_ <= 2) v.state.text_align = align_;
}
export fn if_canvas_translate(cv: ?*Canvas, x: f32, y: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(x) or !finite(y)) return;
    v.state.m = mul(v.state.m, .{ 1, 0, 0, 1, x, y });
}
export fn if_canvas_rotate(cv: ?*Canvas, radians: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(radians)) return;
    const co = cosf(radians);
    const si = sinf(radians);
    v.state.m = mul(v.state.m, .{ co, si, -si, co, 0, 0 });
}
export fn if_canvas_scale(cv: ?*Canvas, x: f32, y: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(x) or !finite(y)) return;
    v.state.m = mul(v.state.m, .{ x, 0, 0, y, 0, 0 });
}
export fn if_canvas_transform(cv: ?*Canvas, a: f32, b: f32, cc: f32, d: f32, e: f32, f: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(a) or !finite(b) or !finite(cc) or !finite(d) or !finite(e) or !finite(f)) return;
    v.state.m = mul(v.state.m, .{ a, b, cc, d, e, f });
}
export fn if_canvas_set_transform(cv: ?*Canvas, a: f32, b: f32, cc: f32, d: f32, e: f32, f: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(a) or !finite(b) or !finite(cc) or !finite(d) or !finite(e) or !finite(f)) return;
    v.state.m = .{ a, b, cc, d, e, f };
}
export fn if_canvas_reset_transform(cv: ?*Canvas) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.state.m = .{ 1, 0, 0, 1, 0, 0 };
}
export fn if_canvas_get_transform(cv: ?*const Canvas, out: ?[*]f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    const o = out orelse return;
    for (0..6) |i| o[i] = v.state.m[i];
}
export fn if_canvas_begin_path(cv: ?*Canvas) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    freePath(&v.path);
    v.has_cur = false;
}
export fn if_canvas_move_to(cv: ?*Canvas, x: f32, y: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(x) or !finite(y)) return;
    const p = xform(v.state.m, x, y);
    const s = pathNewSub(&v.path) orelse {
        v.draw_error = abi.ERR_OOM;
        return;
    };
    if (!subAdd(s, p)) v.draw_error = abi.ERR_OOM;
    v.cur = p;
    v.start = p;
    v.has_cur = true;
}
export fn if_canvas_line_to(cv: ?*Canvas, x: f32, y: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    addLineUser(v, x, y);
}
export fn if_canvas_quadratic_curve_to(cv: ?*Canvas, cpx: f32, cpy: f32, x: f32, y: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    ensureCur(v, cpx, cpy);
    const pts = [4]Pt{ v.cur, xform(v.state.m, cpx, cpy), xform(v.state.m, x, y), .{} };
    addCurve(v, pts, false);
}
export fn if_canvas_bezier_curve_to(cv: ?*Canvas, cp1x: f32, cp1y: f32, cp2x: f32, cp2y: f32, x: f32, y: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    ensureCur(v, cp1x, cp1y);
    const pts = [4]Pt{ v.cur, xform(v.state.m, cp1x, cp1y), xform(v.state.m, cp2x, cp2y), xform(v.state.m, x, y) };
    addCurve(v, pts, true);
}
fn arcSweep(start: f32, end: f32, anticlockwise: bool) f32 {
    const pi: f32 = 3.141592653589793;
    if (absf(end - start) >= 2.0 * pi) return if (anticlockwise) -2.0 * pi else 2.0 * pi;
    var sweep = end - start;
    if (!anticlockwise) {
        while (sweep < 0) sweep += 2.0 * pi;
        if (sweep > 2.0 * pi) sweep = 2.0 * pi;
    } else {
        while (sweep > 0) sweep -= 2.0 * pi;
        if (sweep < -2.0 * pi) sweep = -2.0 * pi;
    }
    return sweep;
}
export fn if_canvas_ellipse(cv: ?*Canvas, x: f32, y: f32, rx: f32, ry: f32, rotation: f32, start: f32, end: f32, anticlockwise: bool) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (rx < 0 or ry < 0 or !finite(x) or !finite(y) or !finite(rx) or !finite(ry) or !finite(rotation) or !finite(start) or !finite(end)) return;
    const sweep = arcSweep(start, end, anticlockwise);
    const steps_f = absf(sweep) / 0.05;
    var steps: usize = @intFromFloat(if (steps_f < 8) 8 else if (steps_f > 256) 256 else steps_f);
    if (steps < 8) steps = 8;
    const co = cosf(rotation);
    const si = sinf(rotation);
    for (0..steps + 1) |i| {
        const a = start + sweep * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const ex = cosf(a) * rx;
        const ey = sinf(a) * ry;
        const ux = x + ex * co - ey * si;
        const uy = y + ex * si + ey * co;
        if (i == 0) {
            if (!v.has_cur) {
                if_canvas_move_to(v, ux, uy);
            } else {
                addLineUser(v, ux, uy);
            }
        } else {
            addLineUser(v, ux, uy);
        }
    }
}
export fn if_canvas_arc(cv: ?*Canvas, x: f32, y: f32, radius: f32, start: f32, end: f32, anticlockwise: bool) callconv(.c) void {
    if_canvas_ellipse(cv, x, y, radius, radius, 0, start, end, anticlockwise);
}
export fn if_canvas_arc_to(cv: ?*Canvas, x1: f32, y1: f32, x2: f32, y2: f32, radius: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (radius < 0 or !finite(x1) or !finite(y1) or !finite(x2) or !finite(y2) or !finite(radius)) return;
    var inv: [6]f32 = undefined;
    if (!invert(v.state.m, &inv)) return;
    const cur_u = xform(inv, v.cur.x, v.cur.y);
    if (!v.has_cur) {
        if_canvas_move_to(v, x1, y1);
        return;
    }
    const v1 = Pt{ .x = cur_u.x - x1, .y = cur_u.y - y1 };
    const v2 = Pt{ .x = x2 - x1, .y = y2 - y1 };
    const l1 = @sqrt(v1.x * v1.x + v1.y * v1.y);
    const l2 = @sqrt(v2.x * v2.x + v2.y * v2.y);
    if (l1 <= 0 or l2 <= 0 or radius == 0) {
        addLineUser(v, x1, y1);
        return;
    }
    const uu1 = Pt{ .x = v1.x / l1, .y = v1.y / l1 };
    const uu2 = Pt{ .x = v2.x / l2, .y = v2.y / l2 };
    const dot = clampf(uu1.x * uu2.x + uu1.y * uu2.y, -1, 1);
    const sin_half = @sqrt((1.0 - dot) * 0.5);
    const cos_half = @sqrt((1.0 + dot) * 0.5);
    if (sin_half <= 0.0001) {
        addLineUser(v, x1, y1);
        return;
    }
    const dist = radius * cos_half / sin_half;
    const t1 = Pt{ .x = x1 + uu1.x * dist, .y = y1 + uu1.y * dist };
    const t2 = Pt{ .x = x1 + uu2.x * dist, .y = y1 + uu2.y * dist };
    const bis = normPt(.{ .x = uu1.x + uu2.x, .y = uu1.y + uu2.y });
    const center_dist = radius / sin_half;
    const center = Pt{ .x = x1 + bis.x * center_dist, .y = y1 + bis.y * center_dist };
    addLineUser(v, t1.x, t1.y);
    const a0 = atan2f(t1.y - center.y, t1.x - center.x);
    const a1 = atan2f(t2.y - center.y, t2.x - center.x);
    const cross = uu1.x * uu2.y - uu1.y * uu2.x;
    if_canvas_arc(v, center.x, center.y, radius, a0, a1, cross > 0);
}
export fn if_canvas_rect(cv: ?*Canvas, x: f32, y: f32, w: f32, h: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if_canvas_move_to(v, x, y);
    addLineUser(v, x + w, y);
    addLineUser(v, x + w, y + h);
    addLineUser(v, x, y + h);
    if_canvas_close_path(v);
}
export fn if_canvas_round_rect(cv: ?*Canvas, x: f32, y: f32, w: f32, h: f32, radius: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(x) or !finite(y) or !finite(w) or !finite(h) or !finite(radius) or radius < 0) return;
    var r = radius;
    const maxr = (if (absf(w) < absf(h)) absf(w) else absf(h)) * 0.5;
    if (r > maxr) r = maxr;
    if (r < 0) r = 0;
    const pi: f32 = 3.141592653589793;
    if_canvas_move_to(v, x + r, y);
    addLineUser(v, x + w - r, y);
    if_canvas_arc(v, x + w - r, y + r, r, -pi / 2.0, 0, false);
    addLineUser(v, x + w, y + h - r);
    if_canvas_arc(v, x + w - r, y + h - r, r, 0, pi / 2.0, false);
    addLineUser(v, x + r, y + h);
    if_canvas_arc(v, x + r, y + h - r, r, pi / 2.0, pi, false);
    addLineUser(v, x, y + r);
    if_canvas_arc(v, x + r, y + r, r, pi, 3.0 * pi / 2.0, false);
    if_canvas_close_path(v);
}
export fn if_canvas_close_path(cv: ?*Canvas) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    const s = curSub(v) orelse {
        v.draw_error = abi.ERR_OOM;
        return;
    };
    if (s.len > 0) {
        if (!subAdd(s, v.start)) v.draw_error = abi.ERR_OOM;
        s.closed = true;
        v.cur = v.start;
    }
}
export fn if_canvas_fill(cv: ?*Canvas, rule: c_int) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    fillPathInternal(v, &v.path, &v.state.fill, rule);
    return abi.OK;
}
export fn if_canvas_stroke(cv: ?*Canvas) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    strokePathInternal(v, &v.path, &v.state.stroke);
    return abi.OK;
}
export fn if_canvas_clip(cv: ?*Canvas, rule: c_int) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    if (v.w <= 0 or v.h <= 0) return abi.ERR_INVALID;
    const n = @as(usize, @intCast(v.w)) * @as(usize, @intCast(v.h));
    if (v.state.clip == null) {
        v.state.clip = allocClip(n) orelse return abi.ERR_OOM;
        _ = c.memset(@ptrCast((v.state.clip orelse unreachable).data), 255, n);
    } else if ((v.state.clip orelse unreachable).refs > 0 or (v.state.clip orelse unreachable).n != n) {
        const old = v.state.clip orelse unreachable;
        const fresh = allocClip(n) orelse return abi.ERR_OOM;
        _ = c.memcpy(@ptrCast(fresh.data), @ptrCast(old.data), @min(n, old.n));
        if (n > old.n) _ = c.memset(@ptrCast((fresh.data orelse unreachable) + old.n), 255, n - old.n);
        releaseClip(old);
        v.state.clip = fresh;
    }
    const clip = (v.state.clip orelse return abi.ERR_OOM).data orelse return abi.ERR_OOM;
    const b = pathBounds(&v.path, v);
    var scan = coverageScanInit(&v.path, b, rule);
    defer coverageScanFree(&scan);
    var y: c_int = 0;
    while (y < v.h) : (y += 1) {
        if (y >= b[1] and y < b[3]) coverageScanRow(&scan, y);
        var x: c_int = 0;
        while (x < v.w) : (x += 1) {
            const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(x));
            if (x < b[0] or x >= b[2] or y < b[1] or y >= b[3]) {
                clip[idx] = 0;
            } else {
                const cov = coverageScanAt(&scan, &v.path, x, y);
                clip[idx] = @intFromFloat(@round(@as(f32, @floatFromInt(clip[idx])) * clampf(cov, 0, 1)));
            }
        }
    }
    return abi.OK;
}
export fn if_canvas_is_point_in_path(cv: ?*Canvas, x: f32, y: f32, rule: c_int) callconv(.c) bool {
    const v = cv orelse return false;
    if (!v.alive) return false;
    return windingAt(&v.path, x, y, rule);
}
export fn if_canvas_is_point_in_stroke(cv: ?*Canvas, x: f32, y: f32) callconv(.c) bool {
    const v = cv orelse return false;
    if (!v.alive) return false;
    const subs = v.path.subs orelse return false;
    const half = v.state.line_width * 0.5 * transformScale(v);
    for (0..v.path.len) |si| {
        const s = &subs[si];
        if (s.len < 2) continue;
        const pts = s.pts orelse continue;
        const seg_count = if (s.closed) s.len else s.len - 1;
        for (0..seg_count) |i| {
            const a = pts[i];
            const b = pts[(i + 1) % s.len];
            const dx = b.x - a.x;
            const dy = b.y - a.y;
            const len2 = dx * dx + dy * dy;
            var t: f32 = 0;
            if (len2 > 0) t = clampf(((x - a.x) * dx + (y - a.y) * dy) / len2, 0, 1);
            const px = a.x + dx * t;
            const py = a.y + dy * t;
            if (@sqrt((x - px) * (x - px) + (y - py) * (y - py)) <= half) return true;
        }
    }
    return false;
}
export fn if_canvas_fill_rect(cv: ?*Canvas, x: f32, y: f32, w: f32, h: f32) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    if (v.state.m[0] == 1 and v.state.m[1] == 0 and v.state.m[2] == 0 and v.state.m[3] == 1 and v.state.m[4] == 0 and v.state.m[5] == 0 and v.state.fill.kind == 0 and v.state.comp == 0 and v.state.alpha == 1 and v.state.clip == null and !hasEffects(v) and (v.state.fill.color & 0xFF) == 0xFF and x == @floor(x) and y == @floor(y) and w == @floor(w) and h == @floor(h) and absf(x) <= 16777216 and absf(y) <= 16777216 and absf(w) <= 16777216 and absf(h) <= 16777216) {
        if (v.pixels) |pixels| {
            var x0: i64 = @intFromFloat(x);
            var y0: i64 = @intFromFloat(y);
            var x1: i64 = x0 + @as(i64, @intFromFloat(w));
            var y1: i64 = y0 + @as(i64, @intFromFloat(h));
            if (x1 < x0) {
                const tmp = x0;
                x0 = x1;
                x1 = tmp;
            }
            if (y1 < y0) {
                const tmp = y0;
                y0 = y1;
                y1 = tmp;
            }
            x0 = @max(x0, 0);
            y0 = @max(y0, 0);
            x1 = @min(x1, @as(i64, v.w));
            y1 = @min(y1, @as(i64, v.h));
            if (x1 > x0 and y1 > y0) {
                bumpCanvasVersion();
                const color = v.state.fill.color;
                var yy = y0;
                while (yy < y1) : (yy += 1) {
                    const row = pixels + @as(usize, @intCast(yy)) * @as(usize, @intCast(v.w));
                    @memset(row[@intCast(x0)..@intCast(x1)], color);
                }
            }
            return abi.OK;
        }
    }
    var p = Path{};
    defer freePath(&p);
    const s = pathNewSub(&p) orelse return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x, y))) return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x + w, y))) return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x + w, y + h))) return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x, y + h))) return abi.ERR_OOM;
    s.closed = true;
    fillPathInternal(v, &p, &v.state.fill, 0);
    return abi.OK;
}
export fn if_canvas_stroke_rect(cv: ?*Canvas, x: f32, y: f32, w: f32, h: f32) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    var p = Path{};
    defer freePath(&p);
    const s = pathNewSub(&p) orelse return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x, y))) return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x + w, y))) return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x + w, y + h))) return abi.ERR_OOM;
    if (!subAdd(s, xform(v.state.m, x, y + h))) return abi.ERR_OOM;
    s.closed = true;
    strokePathInternal(v, &p, &v.state.stroke);
    return abi.OK;
}
export fn if_canvas_clear_rect(cv: ?*Canvas, x: f32, y: f32, w: f32, h: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    var p = Path{};
    defer freePath(&p);
    const s = pathNewSub(&p) orelse {
        v.draw_error = abi.ERR_OOM;
        return;
    };
    if (!subAdd(s, xform(v.state.m, x, y))) {
        v.draw_error = abi.ERR_OOM;
        return;
    }
    if (!subAdd(s, xform(v.state.m, x + w, y))) {
        v.draw_error = abi.ERR_OOM;
        return;
    }
    if (!subAdd(s, xform(v.state.m, x + w, y + h))) {
        v.draw_error = abi.ERR_OOM;
        return;
    }
    if (!subAdd(s, xform(v.state.m, x, y + h))) {
        v.draw_error = abi.ERR_OOM;
        return;
    }
    s.closed = true;
    const b = pathBounds(&p, v);
    const pixels = v.pixels orelse return;
    var scan = coverageScanInit(&p, b, 0);
    defer coverageScanFree(&scan);
    var yy = b[1];
    while (yy < b[3]) : (yy += 1) {
        coverageScanRow(&scan, yy);
        var xx = b[0];
        while (xx < b[2]) : (xx += 1) {
            var cov = coverageScanAt(&scan, &p, xx, yy);
            if (v.state.clip) |cl| {
                const clip_idx = @as(usize, @intCast(yy)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(xx));
                if (clip_idx >= cl.n) continue;
                cov *= @as(f32, @floatFromInt((cl.data orelse break)[clip_idx])) / 255.0;
            }
            if (cov <= 0) continue;
            const idx = @as(usize, @intCast(yy)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(xx));
            var col = unpack(pixels[idx]);
            if (v.alpha_enabled) {
                col[3] *= 1.0 - cov;
                if (col[3] <= 0.001) {
                    col = .{ 0, 0, 0, 0 };
                }
            } else {
                for (0..3) |k| col[k] *= 1.0 - cov;
                col[3] = 1;
            }
            storePixel(v, pixels, idx, col);
        }
    }
}

const glyphs = [95][7]u5{ .{ 0, 0, 0, 0, 0, 0, 0 }, .{ 4, 4, 4, 4, 4, 0, 4 }, .{ 10, 10, 10, 0, 0, 0, 0 }, .{ 10, 10, 31, 10, 31, 10, 10 }, .{ 4, 15, 20, 14, 5, 30, 4 }, .{ 25, 26, 1, 2, 4, 8, 19 }, .{ 12, 18, 20, 8, 21, 18, 13 }, .{ 4, 4, 8, 0, 0, 0, 0 }, .{ 2, 4, 8, 8, 8, 4, 2 }, .{ 8, 4, 2, 2, 2, 4, 8 }, .{ 0, 10, 4, 31, 4, 10, 0 }, .{ 0, 4, 4, 31, 4, 4, 0 }, .{ 0, 0, 0, 0, 12, 12, 8 }, .{ 0, 0, 0, 31, 0, 0, 0 }, .{ 0, 0, 0, 0, 0, 12, 12 }, .{ 1, 1, 2, 4, 8, 16, 16 }, .{ 14, 19, 21, 25, 17, 17, 14 }, .{ 4, 12, 20, 4, 4, 4, 31 }, .{ 14, 17, 1, 2, 4, 8, 31 }, .{ 14, 17, 1, 6, 1, 17, 14 }, .{ 2, 6, 10, 18, 31, 2, 2 }, .{ 31, 16, 30, 1, 1, 17, 14 }, .{ 6, 8, 16, 30, 17, 17, 14 }, .{ 31, 1, 2, 4, 4, 4, 4 }, .{ 14, 17, 17, 14, 17, 17, 14 }, .{ 14, 17, 17, 15, 1, 2, 12 }, .{ 0, 12, 12, 0, 12, 12, 0 }, .{ 0, 12, 12, 0, 12, 12, 8 }, .{ 2, 4, 8, 16, 8, 4, 2 }, .{ 0, 0, 31, 0, 31, 0, 0 }, .{ 8, 4, 2, 1, 2, 4, 8 }, .{ 14, 17, 1, 2, 4, 0, 4 }, .{ 14, 17, 23, 21, 20, 16, 14 }, .{ 14, 17, 17, 31, 17, 17, 17 }, .{ 30, 17, 17, 30, 17, 17, 30 }, .{ 14, 17, 16, 16, 16, 17, 14 }, .{ 28, 18, 17, 17, 17, 18, 28 }, .{ 31, 16, 16, 30, 16, 16, 31 }, .{ 31, 16, 16, 30, 16, 16, 16 }, .{ 14, 17, 16, 23, 17, 17, 14 }, .{ 17, 17, 17, 31, 17, 17, 17 }, .{ 14, 4, 4, 4, 4, 4, 14 }, .{ 7, 1, 1, 1, 1, 17, 14 }, .{ 17, 18, 20, 24, 20, 18, 17 }, .{ 16, 16, 16, 16, 16, 16, 31 }, .{ 17, 27, 21, 21, 17, 17, 17 }, .{ 17, 25, 25, 21, 19, 19, 17 }, .{ 14, 17, 17, 17, 17, 17, 14 }, .{ 30, 17, 17, 30, 16, 16, 16 }, .{ 14, 17, 17, 17, 21, 18, 13 }, .{ 30, 17, 17, 30, 20, 18, 17 }, .{ 15, 16, 16, 14, 1, 1, 30 }, .{ 31, 4, 4, 4, 4, 4, 4 }, .{ 17, 17, 17, 17, 17, 17, 14 }, .{ 17, 17, 17, 17, 17, 10, 4 }, .{ 17, 17, 17, 21, 21, 27, 17 }, .{ 17, 10, 4, 4, 4, 10, 17 }, .{ 17, 17, 10, 4, 4, 4, 4 }, .{ 31, 1, 2, 4, 8, 16, 31 }, .{ 6, 4, 4, 4, 4, 4, 6 }, .{ 16, 16, 8, 4, 2, 1, 1 }, .{ 12, 4, 4, 4, 4, 4, 12 }, .{ 4, 10, 17, 0, 0, 0, 0 }, .{ 0, 0, 0, 0, 0, 0, 31 }, .{ 4, 4, 2, 0, 0, 0, 0 }, .{ 0, 0, 14, 1, 15, 17, 15 }, .{ 16, 16, 30, 17, 17, 17, 30 }, .{ 0, 0, 14, 16, 16, 17, 14 }, .{ 1, 1, 15, 17, 17, 17, 15 }, .{ 0, 0, 14, 17, 31, 16, 14 }, .{ 6, 8, 8, 30, 8, 8, 8 }, .{ 0, 15, 17, 17, 15, 1, 14 }, .{ 16, 16, 30, 17, 17, 17, 17 }, .{ 4, 0, 12, 4, 4, 4, 14 }, .{ 2, 0, 6, 2, 2, 18, 12 }, .{ 16, 16, 18, 20, 24, 20, 18 }, .{ 12, 4, 4, 4, 4, 4, 14 }, .{ 0, 0, 26, 21, 21, 21, 21 }, .{ 0, 0, 30, 17, 17, 17, 17 }, .{ 0, 0, 14, 17, 17, 17, 14 }, .{ 0, 30, 17, 17, 30, 16, 16 }, .{ 0, 15, 17, 17, 15, 1, 1 }, .{ 0, 0, 22, 25, 16, 16, 16 }, .{ 0, 0, 15, 16, 14, 1, 30 }, .{ 8, 8, 30, 8, 8, 9, 6 }, .{ 0, 0, 17, 17, 17, 19, 13 }, .{ 0, 0, 17, 17, 17, 10, 4 }, .{ 0, 0, 17, 21, 21, 21, 10 }, .{ 0, 0, 17, 10, 4, 10, 17 }, .{ 0, 0, 17, 17, 17, 15, 1 }, .{ 0, 0, 31, 2, 4, 8, 31 }, .{ 3, 4, 4, 12, 4, 4, 3 }, .{ 4, 4, 4, 4, 4, 4, 4 }, .{ 24, 4, 4, 6, 4, 4, 24 }, .{ 0, 0, 13, 19, 0, 0, 0 } };
const Cluster = struct {
    cp: u32 = 0,
    marks: [6]u32 = @splat(0),
    mark_len: usize = 0,
    adv_em: f32 = 0.6,
    form: u8 = 0,
    lig: u8 = 0,
};
fn decodeUtf8(text: [*:0]const u8, out: [*]u32, cap: usize) usize {
    var i: usize = 0;
    var n: usize = 0;
    while (text[i] != 0 and n < cap) {
        const b0 = text[i];
        if (b0 < 0x80) {
            out[n] = b0;
            n += 1;
            i += 1;
            continue;
        }
        var len: usize = 0;
        var cp: u32 = 0xFFFD;
        if (b0 >= 0xC2 and b0 <= 0xDF) {
            len = 2;
            cp = b0 & 0x1F;
        } else if (b0 >= 0xE0 and b0 <= 0xEF) {
            len = 3;
            cp = b0 & 0x0F;
        } else if (b0 >= 0xF0 and b0 <= 0xF4) {
            len = 4;
            cp = b0 & 0x07;
        } else {
            out[n] = 0xFFFD;
            n += 1;
            i += 1;
            continue;
        }
        var ok = true;
        for (1..len) |k| {
            if ((text[i + k] & 0xC0) != 0x80) ok = false;
        }
        if (!ok) {
            out[n] = 0xFFFD;
            n += 1;
            i += 1;
            continue;
        }
        for (1..len) |k| cp = (cp << 6) | (text[i + k] & 0x3F);
        if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
        out[n] = cp;
        n += 1;
        i += len;
    }
    return n;
}
fn isCombining(cp: u32) bool {
    if (cp >= 0x0300 and cp <= 0x036F) return true;
    if (cp >= 0x0483 and cp <= 0x0489) return true;
    if (cp >= 0x0591 and cp <= 0x05BD) return true;
    if (cp == 0x05BF or cp == 0x05C1 or cp == 0x05C2 or (cp >= 0x05C4 and cp <= 0x05C7)) return true;
    if (cp >= 0x0610 and cp <= 0x061A) return true;
    if (cp >= 0x064B and cp <= 0x065F) return true;
    if (cp == 0x0670 or (cp >= 0x06D6 and cp <= 0x06DC) or (cp >= 0x06DF and cp <= 0x06E4) or cp == 0x06E7 or cp == 0x06E8 or (cp >= 0x06EA and cp <= 0x06ED)) return true;
    if (cp >= 0x0900 and cp <= 0x0902) return true;
    if (cp >= 0x093A and cp <= 0x094F) return true;
    if (cp >= 0x0951 and cp <= 0x0957) return true;
    if (cp >= 0x0962 and cp <= 0x0963) return true;
    if (cp == 0x0E31 or (cp >= 0x0E34 and cp <= 0x0E3A) or (cp >= 0x0E47 and cp <= 0x0E4E)) return true;
    if (cp >= 0x1AB0 and cp <= 0x1AFF) return true;
    if (cp >= 0x1DC0 and cp <= 0x1DFF) return true;
    if (cp >= 0x20D0 and cp <= 0x20FF) return true;
    if (cp >= 0xFE00 and cp <= 0xFE0F) return true;
    if (cp >= 0xFE20 and cp <= 0xFE2F) return true;
    if (cp >= 0xE0100 and cp <= 0xE01EF) return true;
    return false;
}
fn isWide(cp: u32) bool {
    if (cp >= 0x1100 and cp <= 0x115F) return true;
    if (cp >= 0x2E80 and cp <= 0x9FFF) return true;
    if (cp >= 0xA000 and cp <= 0xA4CF) return true;
    if (cp >= 0xAC00 and cp <= 0xD7A3) return true;
    if (cp >= 0xF900 and cp <= 0xFAFF) return true;
    if (cp >= 0xFE30 and cp <= 0xFE6F) return true;
    if (cp >= 0xFF00 and cp <= 0xFF60) return true;
    if (cp >= 0x1F000 and cp <= 0x1FAFF) return true;
    if (cp >= 0x20000 and cp <= 0x3FFFD) return true;
    return false;
}
fn isRtl(cp: u32) bool {
    if (cp >= 0x0590 and cp <= 0x05FF) return true;
    if (cp >= 0x0600 and cp <= 0x06FF and !(cp >= 0x0660 and cp <= 0x0669) and !(cp >= 0x06F0 and cp <= 0x06F9)) return true;
    if (cp >= 0x0750 and cp <= 0x077F) return true;
    if (cp >= 0x08A0 and cp <= 0x08FF) return true;
    if (cp >= 0xFB1D and cp <= 0xFDFF) return true;
    if (cp >= 0xFE70 and cp <= 0xFEFF) return true;
    return false;
}
fn isArabicLetter(cp: u32) bool {
    if (cp >= 0x0620 and cp <= 0x064A) return true;
    if (cp >= 0x066E and cp <= 0x06D3) return true;
    if (cp >= 0x06FA and cp <= 0x06FC) return true;
    if (cp == 0x06FF) return true;
    return false;
}
fn arabicDualJoining(cp: u32) bool {
    if (!isArabicLetter(cp)) return false;
    const right_only = [_]u32{ 0x0622, 0x0623, 0x0624, 0x0625, 0x0627, 0x0629, 0x062F, 0x0630, 0x0631, 0x0632, 0x0648, 0x0649, 0x0671, 0x0672, 0x0673, 0x0675, 0x0676, 0x0677, 0x0688, 0x0689, 0x068A, 0x068B, 0x068C, 0x068D, 0x068E, 0x068F, 0x0690, 0x0691, 0x0692, 0x0693, 0x0694, 0x0695, 0x0696, 0x0697, 0x0698, 0x0699, 0x06C0, 0x06C3, 0x06C4, 0x06C5, 0x06C6, 0x06C7, 0x06C8, 0x06C9, 0x06CA, 0x06CB, 0x06CD, 0x06CE, 0x06CF, 0x06D2, 0x06D3 };
    for (right_only) |r| {
        if (cp == r) return false;
    }
    if (cp == 0x0621) return false;
    return true;
}
fn clusterAdvance(cp: u32) f32 {
    if (cp == 0x09) return 2.4;
    if (cp < 0x20 or (cp >= 0x7F and cp < 0xA0)) return 0;
    if (cp == 0x00AD or cp == 0x061C or cp == 0x180E or cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0x200E or cp == 0x200F or (cp >= 0x202A and cp <= 0x202E) or cp == 0x2060 or (cp >= 0x2061 and cp <= 0x2069) or cp == 0xFEFF) return 0;
    if (cp >= 0x20 and cp <= 0x7E) {
        const widths = [95]u16{ 278, 278, 355, 556, 556, 889, 667, 278, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556, 222, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584 };
        return @as(f32, @floatFromInt(widths[@intCast(cp - 0x20)])) / 1000.0;
    }
    if (cp == 0x00A0) return 0.278;
    if (cp == 0x00C6 or cp == 0x00E6) return 0.889;
    if (cp == 0x00DF) return 0.611;
    if (cp >= 0x00C0 and cp <= 0x00FF) return 0.556;
    if (cp >= 0x0391 and cp <= 0x03C9) return 0.6;
    if (cp >= 0x0400 and cp <= 0x04FF) return 0.6;
    if (isWide(cp)) return 1.0;
    if (cp >= 0x0900 and cp <= 0x097F) return 0.7;
    if (cp >= 0x0E00 and cp <= 0x0E7F) return 0.5;
    return 0.6;
}
fn kernEm(a: u32, b: u32) f32 {
    const pairs = [_][2]u32{ .{ 'A', 'V' }, .{ 'V', 'A' }, .{ 'A', 'W' }, .{ 'W', 'A' }, .{ 'A', 'Y' }, .{ 'Y', 'A' }, .{ 'T', 'o' }, .{ 'T', 'a' }, .{ 'T', 'e' }, .{ 'Y', 'o' }, .{ 'Y', 'a' }, .{ 'L', 'y' }, .{ 'L', 'v' }, .{ 'P', 'a' }, .{ 'F', 'a' }, .{ 'r', '.' }, .{ 'v', '.' }, .{ 'A', 'v' }, .{ 'V', 'e' }, .{ 'W', 'e' } };
    for (pairs) |p| {
        if (a == p[0] and b == p[1]) return -0.12;
    }
    return 0;
}
fn shapeText(text: [*:0]const u8, clusters: [*]Cluster, cap: usize) usize {
    var cps_buf: [4096]u32 = @splat(0);
    const nc = decodeUtf8(text, &cps_buf, 4096);
    var n: usize = 0;
    var i: usize = 0;
    while (i < nc and n < cap) {
        const cp = cps_buf[i];
        if (isCombining(cp) or cp == 0x200C or cp == 0x200D or cp == 0xFE0F) {
            if (n > 0 and clusters[n - 1].mark_len < 6) {
                clusters[n - 1].marks[clusters[n - 1].mark_len] = cp;
                clusters[n - 1].mark_len += 1;
            }
            i += 1;
            continue;
        }
        var cl = Cluster{ .cp = cp, .adv_em = clusterAdvance(cp) };
        var consumed: usize = 1;
        if (i + 2 < nc and cp == 'f' and cps_buf[i + 1] == 'f' and (cps_buf[i + 2] == 'i' or cps_buf[i + 2] == 'l')) {
            cl.lig = if (cps_buf[i + 2] == 'i') 5 else 6;
            cl.adv_em = 0.722;
            consumed = 3;
        } else if (i + 1 < nc and cp == 'f' and (cps_buf[i + 1] == 'i' or cps_buf[i + 1] == 'l' or cps_buf[i + 1] == 'f')) {
            cl.lig = if (cps_buf[i + 1] == 'i') 1 else if (cps_buf[i + 1] == 'l') 2 else 3;
            cl.adv_em = if (cl.lig == 3) 0.556 else 0.5;
            consumed = 2;
        } else if (cp >= 0x1F1E6 and cp <= 0x1F1FF and i + 1 < nc and cps_buf[i + 1] >= 0x1F1E6 and cps_buf[i + 1] <= 0x1F1FF) {
            cl.marks[0] = cps_buf[i + 1];
            cl.mark_len = 1;
            consumed = 2;
        }
        i += consumed;
        while (i < nc) {
            const m = cps_buf[i];
            if (isCombining(m)) {
                if (cl.mark_len < 6) {
                    cl.marks[cl.mark_len] = m;
                    cl.mark_len += 1;
                }
                i += 1;
                continue;
            }
            if (m == 0x200D and i + 1 < nc) {
                if (cl.mark_len < 5) {
                    cl.marks[cl.mark_len] = 0x200D;
                    cl.mark_len += 1;
                    cl.marks[cl.mark_len] = cps_buf[i + 1];
                    cl.mark_len += 1;
                }
                i += 2;
                continue;
            }
            if (m == 0x094D and i + 1 < nc and cps_buf[i + 1] >= 0x0900 and cps_buf[i + 1] <= 0x097F) {
                if (cl.mark_len < 5) {
                    cl.marks[cl.mark_len] = m;
                    cl.mark_len += 1;
                    cl.marks[cl.mark_len] = cps_buf[i + 1];
                    cl.mark_len += 1;
                }
                i += 2;
                continue;
            }
            break;
        }
        clusters[n] = cl;
        n += 1;
    }
    var j: usize = 0;
    while (j < n) : (j += 1) {
        if (!isArabicLetter(clusters[j].cp)) continue;
        var prev_join = false;
        var next_join = false;
        if (j > 0 and isArabicLetter(clusters[j - 1].cp) and arabicDualJoining(clusters[j - 1].cp)) prev_join = true;
        if (j > 0 and clusters[j - 1].cp == 0x200D) prev_join = true;
        if (j + 1 < n and isArabicLetter(clusters[j + 1].cp) and arabicDualJoining(clusters[j].cp)) next_join = true;
        if (j + 1 < n and clusters[j + 1].cp == 0x200D) next_join = true;
        clusters[j].form = if (prev_join and next_join) 3 else if (next_join) 1 else if (prev_join) 2 else 0;
    }
    return n;
}
const BidiClass = enum { l, r, al, en, an, et, es, cs, nsm, on, lre, rle, lro, rlo, pdf, lri, rli, fsi, pdi, bn, ws, b, s };
const BidiRange = struct { lo: u32, hi: u32, cls: BidiClass };
const bidi_ranges = [_]BidiRange{
    .{ .lo = 0x0, .hi = 0x8, .cls = .bn }, .{ .lo = 0x9, .hi = 0x9, .cls = .s }, .{ .lo = 0xA, .hi = 0xA, .cls = .b }, .{ .lo = 0xB, .hi = 0xB, .cls = .s },
    .{ .lo = 0xC, .hi = 0xC, .cls = .ws }, .{ .lo = 0xD, .hi = 0xD, .cls = .b }, .{ .lo = 0xE, .hi = 0x1B, .cls = .bn }, .{ .lo = 0x1C, .hi = 0x1E, .cls = .b },
    .{ .lo = 0x1F, .hi = 0x1F, .cls = .s }, .{ .lo = 0x20, .hi = 0x20, .cls = .ws }, .{ .lo = 0x21, .hi = 0x22, .cls = .on }, .{ .lo = 0x23, .hi = 0x25, .cls = .et },
    .{ .lo = 0x26, .hi = 0x2A, .cls = .on }, .{ .lo = 0x2B, .hi = 0x2B, .cls = .es }, .{ .lo = 0x2C, .hi = 0x2C, .cls = .cs }, .{ .lo = 0x2D, .hi = 0x2D, .cls = .es },
    .{ .lo = 0x2E, .hi = 0x2F, .cls = .cs }, .{ .lo = 0x30, .hi = 0x39, .cls = .en }, .{ .lo = 0x3A, .hi = 0x3A, .cls = .cs }, .{ .lo = 0x3B, .hi = 0x40, .cls = .on },
    .{ .lo = 0x5B, .hi = 0x60, .cls = .on }, .{ .lo = 0x7B, .hi = 0x7E, .cls = .on }, .{ .lo = 0x7F, .hi = 0x84, .cls = .bn }, .{ .lo = 0x85, .hi = 0x85, .cls = .b },
    .{ .lo = 0x86, .hi = 0x9F, .cls = .bn }, .{ .lo = 0xA0, .hi = 0xA0, .cls = .cs }, .{ .lo = 0xA1, .hi = 0xA1, .cls = .on }, .{ .lo = 0xA2, .hi = 0xA5, .cls = .et },
    .{ .lo = 0xA6, .hi = 0xA9, .cls = .on }, .{ .lo = 0xAB, .hi = 0xAC, .cls = .on }, .{ .lo = 0xAD, .hi = 0xAD, .cls = .bn }, .{ .lo = 0xAE, .hi = 0xAF, .cls = .on },
    .{ .lo = 0xB0, .hi = 0xB1, .cls = .et }, .{ .lo = 0xB2, .hi = 0xB3, .cls = .en }, .{ .lo = 0xB4, .hi = 0xB4, .cls = .on }, .{ .lo = 0xB6, .hi = 0xB8, .cls = .on },
    .{ .lo = 0xB9, .hi = 0xB9, .cls = .en }, .{ .lo = 0xBB, .hi = 0xBF, .cls = .on }, .{ .lo = 0xD7, .hi = 0xD7, .cls = .on }, .{ .lo = 0xF7, .hi = 0xF7, .cls = .on },
    .{ .lo = 0x2B9, .hi = 0x2BA, .cls = .on }, .{ .lo = 0x2C2, .hi = 0x2CF, .cls = .on }, .{ .lo = 0x2D2, .hi = 0x2DF, .cls = .on }, .{ .lo = 0x2E5, .hi = 0x2ED, .cls = .on },
    .{ .lo = 0x2EF, .hi = 0x2FF, .cls = .on }, .{ .lo = 0x300, .hi = 0x36F, .cls = .nsm }, .{ .lo = 0x374, .hi = 0x375, .cls = .on }, .{ .lo = 0x37E, .hi = 0x37E, .cls = .on },
    .{ .lo = 0x384, .hi = 0x385, .cls = .on }, .{ .lo = 0x387, .hi = 0x387, .cls = .on }, .{ .lo = 0x3F6, .hi = 0x3F6, .cls = .on }, .{ .lo = 0x483, .hi = 0x489, .cls = .nsm },
    .{ .lo = 0x58A, .hi = 0x58A, .cls = .on }, .{ .lo = 0x58D, .hi = 0x58E, .cls = .on }, .{ .lo = 0x58F, .hi = 0x58F, .cls = .et }, .{ .lo = 0x591, .hi = 0x5BD, .cls = .nsm },
    .{ .lo = 0x5BE, .hi = 0x5BE, .cls = .r }, .{ .lo = 0x5BF, .hi = 0x5BF, .cls = .nsm }, .{ .lo = 0x5C0, .hi = 0x5C0, .cls = .r }, .{ .lo = 0x5C1, .hi = 0x5C2, .cls = .nsm },
    .{ .lo = 0x5C3, .hi = 0x5C3, .cls = .r }, .{ .lo = 0x5C4, .hi = 0x5C5, .cls = .nsm }, .{ .lo = 0x5C6, .hi = 0x5C6, .cls = .r }, .{ .lo = 0x5C7, .hi = 0x5C7, .cls = .nsm },
    .{ .lo = 0x5D0, .hi = 0x5EA, .cls = .r }, .{ .lo = 0x5EF, .hi = 0x5F4, .cls = .r }, .{ .lo = 0x600, .hi = 0x605, .cls = .an }, .{ .lo = 0x606, .hi = 0x607, .cls = .on },
    .{ .lo = 0x608, .hi = 0x608, .cls = .al }, .{ .lo = 0x609, .hi = 0x60A, .cls = .et }, .{ .lo = 0x60B, .hi = 0x60B, .cls = .al }, .{ .lo = 0x60C, .hi = 0x60C, .cls = .cs },
    .{ .lo = 0x60D, .hi = 0x60D, .cls = .al }, .{ .lo = 0x60E, .hi = 0x60F, .cls = .on }, .{ .lo = 0x610, .hi = 0x61A, .cls = .nsm }, .{ .lo = 0x61B, .hi = 0x64A, .cls = .al },
    .{ .lo = 0x64B, .hi = 0x65F, .cls = .nsm }, .{ .lo = 0x660, .hi = 0x669, .cls = .an }, .{ .lo = 0x66A, .hi = 0x66A, .cls = .et }, .{ .lo = 0x66B, .hi = 0x66C, .cls = .an },
    .{ .lo = 0x66D, .hi = 0x66F, .cls = .al }, .{ .lo = 0x670, .hi = 0x670, .cls = .nsm }, .{ .lo = 0x671, .hi = 0x6D5, .cls = .al }, .{ .lo = 0x6D6, .hi = 0x6DC, .cls = .nsm },
    .{ .lo = 0x6DD, .hi = 0x6DD, .cls = .an }, .{ .lo = 0x6DE, .hi = 0x6DE, .cls = .on }, .{ .lo = 0x6DF, .hi = 0x6E4, .cls = .nsm }, .{ .lo = 0x6E5, .hi = 0x6E6, .cls = .al },
    .{ .lo = 0x6E7, .hi = 0x6E8, .cls = .nsm }, .{ .lo = 0x6E9, .hi = 0x6E9, .cls = .on }, .{ .lo = 0x6EA, .hi = 0x6ED, .cls = .nsm }, .{ .lo = 0x6EE, .hi = 0x6EF, .cls = .al },
    .{ .lo = 0x6F0, .hi = 0x6F9, .cls = .en }, .{ .lo = 0x6FA, .hi = 0x70D, .cls = .al }, .{ .lo = 0x70F, .hi = 0x710, .cls = .al }, .{ .lo = 0x711, .hi = 0x711, .cls = .nsm },
    .{ .lo = 0x712, .hi = 0x72F, .cls = .al }, .{ .lo = 0x730, .hi = 0x74A, .cls = .nsm }, .{ .lo = 0x74D, .hi = 0x7A5, .cls = .al }, .{ .lo = 0x7A6, .hi = 0x7B0, .cls = .nsm },
    .{ .lo = 0x7B1, .hi = 0x7B1, .cls = .al }, .{ .lo = 0x7C0, .hi = 0x7EA, .cls = .r }, .{ .lo = 0x7EB, .hi = 0x7F3, .cls = .nsm }, .{ .lo = 0x7F4, .hi = 0x7F5, .cls = .r },
    .{ .lo = 0x7F6, .hi = 0x7F9, .cls = .on }, .{ .lo = 0x7FA, .hi = 0x7FA, .cls = .r }, .{ .lo = 0x7FD, .hi = 0x7FD, .cls = .nsm }, .{ .lo = 0x7FE, .hi = 0x815, .cls = .r },
    .{ .lo = 0x816, .hi = 0x819, .cls = .nsm }, .{ .lo = 0x81A, .hi = 0x81A, .cls = .r }, .{ .lo = 0x81B, .hi = 0x823, .cls = .nsm }, .{ .lo = 0x824, .hi = 0x824, .cls = .r },
    .{ .lo = 0x825, .hi = 0x827, .cls = .nsm }, .{ .lo = 0x828, .hi = 0x828, .cls = .r }, .{ .lo = 0x829, .hi = 0x82D, .cls = .nsm }, .{ .lo = 0x830, .hi = 0x83E, .cls = .r },
    .{ .lo = 0x840, .hi = 0x858, .cls = .r }, .{ .lo = 0x859, .hi = 0x85B, .cls = .nsm }, .{ .lo = 0x85E, .hi = 0x85E, .cls = .r }, .{ .lo = 0x860, .hi = 0x86A, .cls = .al },
    .{ .lo = 0x870, .hi = 0x88E, .cls = .al }, .{ .lo = 0x890, .hi = 0x891, .cls = .an }, .{ .lo = 0x898, .hi = 0x89F, .cls = .nsm }, .{ .lo = 0x8A0, .hi = 0x8C9, .cls = .al },
    .{ .lo = 0x8CA, .hi = 0x8E1, .cls = .nsm }, .{ .lo = 0x8E2, .hi = 0x8E2, .cls = .an }, .{ .lo = 0x8E3, .hi = 0x902, .cls = .nsm }, .{ .lo = 0x93A, .hi = 0x93A, .cls = .nsm },
    .{ .lo = 0x93C, .hi = 0x93C, .cls = .nsm }, .{ .lo = 0x941, .hi = 0x948, .cls = .nsm }, .{ .lo = 0x94D, .hi = 0x94D, .cls = .nsm }, .{ .lo = 0x951, .hi = 0x957, .cls = .nsm },
    .{ .lo = 0x962, .hi = 0x963, .cls = .nsm }, .{ .lo = 0x981, .hi = 0x981, .cls = .nsm }, .{ .lo = 0x9BC, .hi = 0x9BC, .cls = .nsm }, .{ .lo = 0x9C1, .hi = 0x9C4, .cls = .nsm },
    .{ .lo = 0x9CD, .hi = 0x9CD, .cls = .nsm }, .{ .lo = 0x9E2, .hi = 0x9E3, .cls = .nsm }, .{ .lo = 0x9F2, .hi = 0x9F3, .cls = .et }, .{ .lo = 0x9FB, .hi = 0x9FB, .cls = .et },
    .{ .lo = 0x9FE, .hi = 0x9FE, .cls = .nsm }, .{ .lo = 0xA01, .hi = 0xA02, .cls = .nsm }, .{ .lo = 0xA3C, .hi = 0xA3C, .cls = .nsm }, .{ .lo = 0xA41, .hi = 0xA42, .cls = .nsm },
    .{ .lo = 0xA47, .hi = 0xA48, .cls = .nsm }, .{ .lo = 0xA4B, .hi = 0xA4D, .cls = .nsm }, .{ .lo = 0xA51, .hi = 0xA51, .cls = .nsm }, .{ .lo = 0xA70, .hi = 0xA71, .cls = .nsm },
    .{ .lo = 0xA75, .hi = 0xA75, .cls = .nsm }, .{ .lo = 0xA81, .hi = 0xA82, .cls = .nsm }, .{ .lo = 0xABC, .hi = 0xABC, .cls = .nsm }, .{ .lo = 0xAC1, .hi = 0xAC5, .cls = .nsm },
    .{ .lo = 0xAC7, .hi = 0xAC8, .cls = .nsm }, .{ .lo = 0xACD, .hi = 0xACD, .cls = .nsm }, .{ .lo = 0xAE2, .hi = 0xAE3, .cls = .nsm }, .{ .lo = 0xAF1, .hi = 0xAF1, .cls = .et },
    .{ .lo = 0xAFA, .hi = 0xAFF, .cls = .nsm }, .{ .lo = 0xB01, .hi = 0xB01, .cls = .nsm }, .{ .lo = 0xB3C, .hi = 0xB3C, .cls = .nsm }, .{ .lo = 0xB3F, .hi = 0xB3F, .cls = .nsm },
    .{ .lo = 0xB41, .hi = 0xB44, .cls = .nsm }, .{ .lo = 0xB4D, .hi = 0xB4D, .cls = .nsm }, .{ .lo = 0xB55, .hi = 0xB56, .cls = .nsm }, .{ .lo = 0xB62, .hi = 0xB63, .cls = .nsm },
    .{ .lo = 0xB82, .hi = 0xB82, .cls = .nsm }, .{ .lo = 0xBC0, .hi = 0xBC0, .cls = .nsm }, .{ .lo = 0xBCD, .hi = 0xBCD, .cls = .nsm }, .{ .lo = 0xBF3, .hi = 0xBF8, .cls = .on },
    .{ .lo = 0xBF9, .hi = 0xBF9, .cls = .et }, .{ .lo = 0xBFA, .hi = 0xBFA, .cls = .on }, .{ .lo = 0xC00, .hi = 0xC00, .cls = .nsm }, .{ .lo = 0xC04, .hi = 0xC04, .cls = .nsm },
    .{ .lo = 0xC3C, .hi = 0xC3C, .cls = .nsm }, .{ .lo = 0xC3E, .hi = 0xC40, .cls = .nsm }, .{ .lo = 0xC46, .hi = 0xC48, .cls = .nsm }, .{ .lo = 0xC4A, .hi = 0xC4D, .cls = .nsm },
    .{ .lo = 0xC55, .hi = 0xC56, .cls = .nsm }, .{ .lo = 0xC62, .hi = 0xC63, .cls = .nsm }, .{ .lo = 0xC78, .hi = 0xC7E, .cls = .on }, .{ .lo = 0xC81, .hi = 0xC81, .cls = .nsm },
    .{ .lo = 0xCBC, .hi = 0xCBC, .cls = .nsm }, .{ .lo = 0xCCC, .hi = 0xCCD, .cls = .nsm }, .{ .lo = 0xCE2, .hi = 0xCE3, .cls = .nsm }, .{ .lo = 0xD00, .hi = 0xD01, .cls = .nsm },
    .{ .lo = 0xD3B, .hi = 0xD3C, .cls = .nsm }, .{ .lo = 0xD41, .hi = 0xD44, .cls = .nsm }, .{ .lo = 0xD4D, .hi = 0xD4D, .cls = .nsm }, .{ .lo = 0xD62, .hi = 0xD63, .cls = .nsm },
    .{ .lo = 0xD81, .hi = 0xD81, .cls = .nsm }, .{ .lo = 0xDCA, .hi = 0xDCA, .cls = .nsm }, .{ .lo = 0xDD2, .hi = 0xDD4, .cls = .nsm }, .{ .lo = 0xDD6, .hi = 0xDD6, .cls = .nsm },
    .{ .lo = 0xE31, .hi = 0xE31, .cls = .nsm }, .{ .lo = 0xE34, .hi = 0xE3A, .cls = .nsm }, .{ .lo = 0xE3F, .hi = 0xE3F, .cls = .et }, .{ .lo = 0xE47, .hi = 0xE4E, .cls = .nsm },
    .{ .lo = 0xEB1, .hi = 0xEB1, .cls = .nsm }, .{ .lo = 0xEB4, .hi = 0xEBC, .cls = .nsm }, .{ .lo = 0xEC8, .hi = 0xECE, .cls = .nsm }, .{ .lo = 0xF18, .hi = 0xF19, .cls = .nsm },
    .{ .lo = 0xF35, .hi = 0xF35, .cls = .nsm }, .{ .lo = 0xF37, .hi = 0xF37, .cls = .nsm }, .{ .lo = 0xF39, .hi = 0xF39, .cls = .nsm }, .{ .lo = 0xF3A, .hi = 0xF3D, .cls = .on },
    .{ .lo = 0xF71, .hi = 0xF7E, .cls = .nsm }, .{ .lo = 0xF80, .hi = 0xF84, .cls = .nsm }, .{ .lo = 0xF86, .hi = 0xF87, .cls = .nsm }, .{ .lo = 0xF8D, .hi = 0xF97, .cls = .nsm },
    .{ .lo = 0xF99, .hi = 0xFBC, .cls = .nsm }, .{ .lo = 0xFC6, .hi = 0xFC6, .cls = .nsm }, .{ .lo = 0x102D, .hi = 0x1030, .cls = .nsm }, .{ .lo = 0x1032, .hi = 0x1037, .cls = .nsm },
    .{ .lo = 0x1039, .hi = 0x103A, .cls = .nsm }, .{ .lo = 0x103D, .hi = 0x103E, .cls = .nsm }, .{ .lo = 0x1058, .hi = 0x1059, .cls = .nsm }, .{ .lo = 0x105E, .hi = 0x1060, .cls = .nsm },
    .{ .lo = 0x1071, .hi = 0x1074, .cls = .nsm }, .{ .lo = 0x1082, .hi = 0x1082, .cls = .nsm }, .{ .lo = 0x1085, .hi = 0x1086, .cls = .nsm }, .{ .lo = 0x108D, .hi = 0x108D, .cls = .nsm },
    .{ .lo = 0x109D, .hi = 0x109D, .cls = .nsm }, .{ .lo = 0x135D, .hi = 0x135F, .cls = .nsm }, .{ .lo = 0x1390, .hi = 0x1399, .cls = .on }, .{ .lo = 0x1400, .hi = 0x1400, .cls = .on },
    .{ .lo = 0x1680, .hi = 0x1680, .cls = .ws }, .{ .lo = 0x169B, .hi = 0x169C, .cls = .on }, .{ .lo = 0x1712, .hi = 0x1714, .cls = .nsm }, .{ .lo = 0x1732, .hi = 0x1733, .cls = .nsm },
    .{ .lo = 0x1752, .hi = 0x1753, .cls = .nsm }, .{ .lo = 0x1772, .hi = 0x1773, .cls = .nsm }, .{ .lo = 0x17B4, .hi = 0x17B5, .cls = .nsm }, .{ .lo = 0x17B7, .hi = 0x17BD, .cls = .nsm },
    .{ .lo = 0x17C6, .hi = 0x17C6, .cls = .nsm }, .{ .lo = 0x17C9, .hi = 0x17D3, .cls = .nsm }, .{ .lo = 0x17DB, .hi = 0x17DB, .cls = .et }, .{ .lo = 0x17DD, .hi = 0x17DD, .cls = .nsm },
    .{ .lo = 0x17F0, .hi = 0x17F9, .cls = .on }, .{ .lo = 0x1800, .hi = 0x180A, .cls = .on }, .{ .lo = 0x180B, .hi = 0x180D, .cls = .nsm }, .{ .lo = 0x180E, .hi = 0x180E, .cls = .bn },
    .{ .lo = 0x180F, .hi = 0x180F, .cls = .nsm }, .{ .lo = 0x1885, .hi = 0x1886, .cls = .nsm }, .{ .lo = 0x18A9, .hi = 0x18A9, .cls = .nsm }, .{ .lo = 0x1920, .hi = 0x1922, .cls = .nsm },
    .{ .lo = 0x1927, .hi = 0x1928, .cls = .nsm }, .{ .lo = 0x1932, .hi = 0x1932, .cls = .nsm }, .{ .lo = 0x1939, .hi = 0x193B, .cls = .nsm }, .{ .lo = 0x1940, .hi = 0x1940, .cls = .on },
    .{ .lo = 0x1944, .hi = 0x1945, .cls = .on }, .{ .lo = 0x19DE, .hi = 0x19FF, .cls = .on }, .{ .lo = 0x1A17, .hi = 0x1A18, .cls = .nsm }, .{ .lo = 0x1A1B, .hi = 0x1A1B, .cls = .nsm },
    .{ .lo = 0x1A56, .hi = 0x1A56, .cls = .nsm }, .{ .lo = 0x1A58, .hi = 0x1A5E, .cls = .nsm }, .{ .lo = 0x1A60, .hi = 0x1A60, .cls = .nsm }, .{ .lo = 0x1A62, .hi = 0x1A62, .cls = .nsm },
    .{ .lo = 0x1A65, .hi = 0x1A6C, .cls = .nsm }, .{ .lo = 0x1A73, .hi = 0x1A7C, .cls = .nsm }, .{ .lo = 0x1A7F, .hi = 0x1A7F, .cls = .nsm }, .{ .lo = 0x1AB0, .hi = 0x1ACE, .cls = .nsm },
    .{ .lo = 0x1B00, .hi = 0x1B03, .cls = .nsm }, .{ .lo = 0x1B34, .hi = 0x1B34, .cls = .nsm }, .{ .lo = 0x1B36, .hi = 0x1B3A, .cls = .nsm }, .{ .lo = 0x1B3C, .hi = 0x1B3C, .cls = .nsm },
    .{ .lo = 0x1B42, .hi = 0x1B42, .cls = .nsm }, .{ .lo = 0x1B6B, .hi = 0x1B73, .cls = .nsm }, .{ .lo = 0x1B80, .hi = 0x1B81, .cls = .nsm }, .{ .lo = 0x1BA2, .hi = 0x1BA5, .cls = .nsm },
    .{ .lo = 0x1BA8, .hi = 0x1BA9, .cls = .nsm }, .{ .lo = 0x1BAB, .hi = 0x1BAD, .cls = .nsm }, .{ .lo = 0x1BE6, .hi = 0x1BE6, .cls = .nsm }, .{ .lo = 0x1BE8, .hi = 0x1BE9, .cls = .nsm },
    .{ .lo = 0x1BED, .hi = 0x1BED, .cls = .nsm }, .{ .lo = 0x1BEF, .hi = 0x1BF1, .cls = .nsm }, .{ .lo = 0x1C2C, .hi = 0x1C33, .cls = .nsm }, .{ .lo = 0x1C36, .hi = 0x1C37, .cls = .nsm },
    .{ .lo = 0x1CD0, .hi = 0x1CD2, .cls = .nsm }, .{ .lo = 0x1CD4, .hi = 0x1CE0, .cls = .nsm }, .{ .lo = 0x1CE2, .hi = 0x1CE8, .cls = .nsm }, .{ .lo = 0x1CED, .hi = 0x1CED, .cls = .nsm },
    .{ .lo = 0x1CF4, .hi = 0x1CF4, .cls = .nsm }, .{ .lo = 0x1CF8, .hi = 0x1CF9, .cls = .nsm }, .{ .lo = 0x1DC0, .hi = 0x1DFF, .cls = .nsm }, .{ .lo = 0x1FBD, .hi = 0x1FBD, .cls = .on },
    .{ .lo = 0x1FBF, .hi = 0x1FC1, .cls = .on }, .{ .lo = 0x1FCD, .hi = 0x1FCF, .cls = .on }, .{ .lo = 0x1FDD, .hi = 0x1FDF, .cls = .on }, .{ .lo = 0x1FED, .hi = 0x1FEF, .cls = .on },
    .{ .lo = 0x1FFD, .hi = 0x1FFE, .cls = .on }, .{ .lo = 0x2000, .hi = 0x200A, .cls = .ws }, .{ .lo = 0x200B, .hi = 0x200D, .cls = .bn }, .{ .lo = 0x200F, .hi = 0x200F, .cls = .r },
    .{ .lo = 0x2010, .hi = 0x2027, .cls = .on }, .{ .lo = 0x2028, .hi = 0x2028, .cls = .ws }, .{ .lo = 0x2029, .hi = 0x2029, .cls = .b }, .{ .lo = 0x202A, .hi = 0x202A, .cls = .lre },
    .{ .lo = 0x202B, .hi = 0x202B, .cls = .rle }, .{ .lo = 0x202C, .hi = 0x202C, .cls = .pdf }, .{ .lo = 0x202D, .hi = 0x202D, .cls = .lro }, .{ .lo = 0x202E, .hi = 0x202E, .cls = .rlo },
    .{ .lo = 0x202F, .hi = 0x202F, .cls = .cs }, .{ .lo = 0x2030, .hi = 0x2034, .cls = .et }, .{ .lo = 0x2035, .hi = 0x2043, .cls = .on }, .{ .lo = 0x2044, .hi = 0x2044, .cls = .cs },
    .{ .lo = 0x2045, .hi = 0x205E, .cls = .on }, .{ .lo = 0x205F, .hi = 0x205F, .cls = .ws }, .{ .lo = 0x2060, .hi = 0x2064, .cls = .bn }, .{ .lo = 0x2066, .hi = 0x2066, .cls = .lri },
    .{ .lo = 0x2067, .hi = 0x2067, .cls = .rli }, .{ .lo = 0x2068, .hi = 0x2068, .cls = .fsi }, .{ .lo = 0x2069, .hi = 0x2069, .cls = .pdi }, .{ .lo = 0x206A, .hi = 0x206F, .cls = .bn },
    .{ .lo = 0x2070, .hi = 0x2070, .cls = .en }, .{ .lo = 0x2074, .hi = 0x2079, .cls = .en }, .{ .lo = 0x207A, .hi = 0x207B, .cls = .es }, .{ .lo = 0x207C, .hi = 0x207E, .cls = .on },
    .{ .lo = 0x2080, .hi = 0x2089, .cls = .en }, .{ .lo = 0x208A, .hi = 0x208B, .cls = .es }, .{ .lo = 0x208C, .hi = 0x208E, .cls = .on }, .{ .lo = 0x20A0, .hi = 0x20C0, .cls = .et },
    .{ .lo = 0x20D0, .hi = 0x20F0, .cls = .nsm }, .{ .lo = 0x2100, .hi = 0x2101, .cls = .on }, .{ .lo = 0x2103, .hi = 0x2106, .cls = .on }, .{ .lo = 0x2108, .hi = 0x2109, .cls = .on },
    .{ .lo = 0x2114, .hi = 0x2114, .cls = .on }, .{ .lo = 0x2116, .hi = 0x2118, .cls = .on }, .{ .lo = 0x211E, .hi = 0x2123, .cls = .on }, .{ .lo = 0x2125, .hi = 0x2125, .cls = .on },
    .{ .lo = 0x2127, .hi = 0x2127, .cls = .on }, .{ .lo = 0x2129, .hi = 0x2129, .cls = .on }, .{ .lo = 0x212E, .hi = 0x212E, .cls = .et }, .{ .lo = 0x213A, .hi = 0x213B, .cls = .on },
    .{ .lo = 0x2140, .hi = 0x2144, .cls = .on }, .{ .lo = 0x214A, .hi = 0x214D, .cls = .on }, .{ .lo = 0x2150, .hi = 0x215F, .cls = .on }, .{ .lo = 0x2189, .hi = 0x218B, .cls = .on },
    .{ .lo = 0x2190, .hi = 0x2211, .cls = .on }, .{ .lo = 0x2212, .hi = 0x2212, .cls = .es }, .{ .lo = 0x2213, .hi = 0x2213, .cls = .et }, .{ .lo = 0x2214, .hi = 0x2335, .cls = .on },
    .{ .lo = 0x237B, .hi = 0x2394, .cls = .on }, .{ .lo = 0x2396, .hi = 0x2426, .cls = .on }, .{ .lo = 0x2440, .hi = 0x244A, .cls = .on }, .{ .lo = 0x2460, .hi = 0x2487, .cls = .on },
    .{ .lo = 0x2488, .hi = 0x249B, .cls = .en }, .{ .lo = 0x24EA, .hi = 0x26AB, .cls = .on }, .{ .lo = 0x26AD, .hi = 0x27FF, .cls = .on }, .{ .lo = 0x2900, .hi = 0x2B73, .cls = .on },
    .{ .lo = 0x2B76, .hi = 0x2B95, .cls = .on }, .{ .lo = 0x2B97, .hi = 0x2BFF, .cls = .on }, .{ .lo = 0x2CE5, .hi = 0x2CEA, .cls = .on }, .{ .lo = 0x2CEF, .hi = 0x2CF1, .cls = .nsm },
    .{ .lo = 0x2CF9, .hi = 0x2CFF, .cls = .on }, .{ .lo = 0x2D7F, .hi = 0x2D7F, .cls = .nsm }, .{ .lo = 0x2DE0, .hi = 0x2DFF, .cls = .nsm }, .{ .lo = 0x2E00, .hi = 0x2E5D, .cls = .on },
    .{ .lo = 0x2E80, .hi = 0x2E99, .cls = .on }, .{ .lo = 0x2E9B, .hi = 0x2EF3, .cls = .on }, .{ .lo = 0x2F00, .hi = 0x2FD5, .cls = .on }, .{ .lo = 0x2FF0, .hi = 0x2FFB, .cls = .on },
    .{ .lo = 0x3000, .hi = 0x3000, .cls = .ws }, .{ .lo = 0x3001, .hi = 0x3004, .cls = .on }, .{ .lo = 0x3008, .hi = 0x3020, .cls = .on }, .{ .lo = 0x302A, .hi = 0x302D, .cls = .nsm },
    .{ .lo = 0x3030, .hi = 0x3030, .cls = .on }, .{ .lo = 0x3036, .hi = 0x3037, .cls = .on }, .{ .lo = 0x303D, .hi = 0x303F, .cls = .on }, .{ .lo = 0x3099, .hi = 0x309A, .cls = .nsm },
    .{ .lo = 0x309B, .hi = 0x309C, .cls = .on }, .{ .lo = 0x30A0, .hi = 0x30A0, .cls = .on }, .{ .lo = 0x30FB, .hi = 0x30FB, .cls = .on }, .{ .lo = 0x31C0, .hi = 0x31E3, .cls = .on },
    .{ .lo = 0x321D, .hi = 0x321E, .cls = .on }, .{ .lo = 0x3250, .hi = 0x325F, .cls = .on }, .{ .lo = 0x327C, .hi = 0x327E, .cls = .on }, .{ .lo = 0x32B1, .hi = 0x32BF, .cls = .on },
    .{ .lo = 0x32CC, .hi = 0x32CF, .cls = .on }, .{ .lo = 0x3377, .hi = 0x337A, .cls = .on }, .{ .lo = 0x33DE, .hi = 0x33DF, .cls = .on }, .{ .lo = 0x33FF, .hi = 0x33FF, .cls = .on },
    .{ .lo = 0x4DC0, .hi = 0x4DFF, .cls = .on }, .{ .lo = 0xA490, .hi = 0xA4C6, .cls = .on }, .{ .lo = 0xA60D, .hi = 0xA60F, .cls = .on }, .{ .lo = 0xA66F, .hi = 0xA672, .cls = .nsm },
    .{ .lo = 0xA673, .hi = 0xA673, .cls = .on }, .{ .lo = 0xA674, .hi = 0xA67D, .cls = .nsm }, .{ .lo = 0xA67E, .hi = 0xA67F, .cls = .on }, .{ .lo = 0xA69E, .hi = 0xA69F, .cls = .nsm },
    .{ .lo = 0xA6F0, .hi = 0xA6F1, .cls = .nsm }, .{ .lo = 0xA700, .hi = 0xA721, .cls = .on }, .{ .lo = 0xA788, .hi = 0xA788, .cls = .on }, .{ .lo = 0xA802, .hi = 0xA802, .cls = .nsm },
    .{ .lo = 0xA806, .hi = 0xA806, .cls = .nsm }, .{ .lo = 0xA80B, .hi = 0xA80B, .cls = .nsm }, .{ .lo = 0xA825, .hi = 0xA826, .cls = .nsm }, .{ .lo = 0xA828, .hi = 0xA82B, .cls = .on },
    .{ .lo = 0xA82C, .hi = 0xA82C, .cls = .nsm }, .{ .lo = 0xA838, .hi = 0xA839, .cls = .et }, .{ .lo = 0xA874, .hi = 0xA877, .cls = .on }, .{ .lo = 0xA8C4, .hi = 0xA8C5, .cls = .nsm },
    .{ .lo = 0xA8E0, .hi = 0xA8F1, .cls = .nsm }, .{ .lo = 0xA8FF, .hi = 0xA8FF, .cls = .nsm }, .{ .lo = 0xA926, .hi = 0xA92D, .cls = .nsm }, .{ .lo = 0xA947, .hi = 0xA951, .cls = .nsm },
    .{ .lo = 0xA980, .hi = 0xA982, .cls = .nsm }, .{ .lo = 0xA9B3, .hi = 0xA9B3, .cls = .nsm }, .{ .lo = 0xA9B6, .hi = 0xA9B9, .cls = .nsm }, .{ .lo = 0xA9BC, .hi = 0xA9BD, .cls = .nsm },
    .{ .lo = 0xA9E5, .hi = 0xA9E5, .cls = .nsm }, .{ .lo = 0xAA29, .hi = 0xAA2E, .cls = .nsm }, .{ .lo = 0xAA31, .hi = 0xAA32, .cls = .nsm }, .{ .lo = 0xAA35, .hi = 0xAA36, .cls = .nsm },
    .{ .lo = 0xAA43, .hi = 0xAA43, .cls = .nsm }, .{ .lo = 0xAA4C, .hi = 0xAA4C, .cls = .nsm }, .{ .lo = 0xAA7C, .hi = 0xAA7C, .cls = .nsm }, .{ .lo = 0xAAB0, .hi = 0xAAB0, .cls = .nsm },
    .{ .lo = 0xAAB2, .hi = 0xAAB4, .cls = .nsm }, .{ .lo = 0xAAB7, .hi = 0xAAB8, .cls = .nsm }, .{ .lo = 0xAABE, .hi = 0xAABF, .cls = .nsm }, .{ .lo = 0xAAC1, .hi = 0xAAC1, .cls = .nsm },
    .{ .lo = 0xAAEC, .hi = 0xAAED, .cls = .nsm }, .{ .lo = 0xAAF6, .hi = 0xAAF6, .cls = .nsm }, .{ .lo = 0xAB6A, .hi = 0xAB6B, .cls = .on }, .{ .lo = 0xABE5, .hi = 0xABE5, .cls = .nsm },
    .{ .lo = 0xABE8, .hi = 0xABE8, .cls = .nsm }, .{ .lo = 0xABED, .hi = 0xABED, .cls = .nsm }, .{ .lo = 0xFB1D, .hi = 0xFB1D, .cls = .r }, .{ .lo = 0xFB1E, .hi = 0xFB1E, .cls = .nsm },
    .{ .lo = 0xFB1F, .hi = 0xFB28, .cls = .r }, .{ .lo = 0xFB29, .hi = 0xFB29, .cls = .es }, .{ .lo = 0xFB2A, .hi = 0xFB36, .cls = .r }, .{ .lo = 0xFB38, .hi = 0xFB3C, .cls = .r },
    .{ .lo = 0xFB3E, .hi = 0xFB3E, .cls = .r }, .{ .lo = 0xFB40, .hi = 0xFB41, .cls = .r }, .{ .lo = 0xFB43, .hi = 0xFB44, .cls = .r }, .{ .lo = 0xFB46, .hi = 0xFB4F, .cls = .r },
    .{ .lo = 0xFB50, .hi = 0xFBC2, .cls = .al }, .{ .lo = 0xFBD3, .hi = 0xFD3D, .cls = .al }, .{ .lo = 0xFD3E, .hi = 0xFD4F, .cls = .on }, .{ .lo = 0xFD50, .hi = 0xFD8F, .cls = .al },
    .{ .lo = 0xFD92, .hi = 0xFDC7, .cls = .al }, .{ .lo = 0xFDCF, .hi = 0xFDCF, .cls = .on }, .{ .lo = 0xFDF0, .hi = 0xFDFC, .cls = .al }, .{ .lo = 0xFDFD, .hi = 0xFDFF, .cls = .on },
    .{ .lo = 0xFE00, .hi = 0xFE0F, .cls = .nsm }, .{ .lo = 0xFE10, .hi = 0xFE19, .cls = .on }, .{ .lo = 0xFE20, .hi = 0xFE2F, .cls = .nsm }, .{ .lo = 0xFE30, .hi = 0xFE4F, .cls = .on },
    .{ .lo = 0xFE50, .hi = 0xFE50, .cls = .cs }, .{ .lo = 0xFE51, .hi = 0xFE51, .cls = .on }, .{ .lo = 0xFE52, .hi = 0xFE52, .cls = .cs }, .{ .lo = 0xFE54, .hi = 0xFE54, .cls = .on },
    .{ .lo = 0xFE55, .hi = 0xFE55, .cls = .cs }, .{ .lo = 0xFE56, .hi = 0xFE5E, .cls = .on }, .{ .lo = 0xFE5F, .hi = 0xFE5F, .cls = .et }, .{ .lo = 0xFE60, .hi = 0xFE61, .cls = .on },
    .{ .lo = 0xFE62, .hi = 0xFE63, .cls = .es }, .{ .lo = 0xFE64, .hi = 0xFE66, .cls = .on }, .{ .lo = 0xFE68, .hi = 0xFE68, .cls = .on }, .{ .lo = 0xFE69, .hi = 0xFE6A, .cls = .et },
    .{ .lo = 0xFE6B, .hi = 0xFE6B, .cls = .on }, .{ .lo = 0xFE70, .hi = 0xFE74, .cls = .al }, .{ .lo = 0xFE76, .hi = 0xFEFC, .cls = .al }, .{ .lo = 0xFEFF, .hi = 0xFEFF, .cls = .bn },
    .{ .lo = 0xFF01, .hi = 0xFF02, .cls = .on }, .{ .lo = 0xFF03, .hi = 0xFF05, .cls = .et }, .{ .lo = 0xFF06, .hi = 0xFF0A, .cls = .on }, .{ .lo = 0xFF0B, .hi = 0xFF0B, .cls = .es },
    .{ .lo = 0xFF0C, .hi = 0xFF0C, .cls = .cs }, .{ .lo = 0xFF0D, .hi = 0xFF0D, .cls = .es }, .{ .lo = 0xFF0E, .hi = 0xFF0F, .cls = .cs }, .{ .lo = 0xFF10, .hi = 0xFF19, .cls = .en },
    .{ .lo = 0xFF1A, .hi = 0xFF1A, .cls = .cs }, .{ .lo = 0xFF1B, .hi = 0xFF20, .cls = .on }, .{ .lo = 0xFF3B, .hi = 0xFF40, .cls = .on }, .{ .lo = 0xFF5B, .hi = 0xFF65, .cls = .on },
    .{ .lo = 0xFFE0, .hi = 0xFFE1, .cls = .et }, .{ .lo = 0xFFE2, .hi = 0xFFE4, .cls = .on }, .{ .lo = 0xFFE5, .hi = 0xFFE6, .cls = .et }, .{ .lo = 0xFFE8, .hi = 0xFFEE, .cls = .on },
    .{ .lo = 0xFFF9, .hi = 0xFFFD, .cls = .on }, .{ .lo = 0x10101, .hi = 0x10101, .cls = .on }, .{ .lo = 0x10140, .hi = 0x1018C, .cls = .on }, .{ .lo = 0x10190, .hi = 0x1019C, .cls = .on },
    .{ .lo = 0x101A0, .hi = 0x101A0, .cls = .on }, .{ .lo = 0x101FD, .hi = 0x101FD, .cls = .nsm }, .{ .lo = 0x102E0, .hi = 0x102E0, .cls = .nsm }, .{ .lo = 0x102E1, .hi = 0x102FB, .cls = .en },
    .{ .lo = 0x10376, .hi = 0x1037A, .cls = .nsm }, .{ .lo = 0x10800, .hi = 0x10805, .cls = .r }, .{ .lo = 0x10808, .hi = 0x10808, .cls = .r }, .{ .lo = 0x1080A, .hi = 0x10835, .cls = .r },
    .{ .lo = 0x10837, .hi = 0x10838, .cls = .r }, .{ .lo = 0x1083C, .hi = 0x1083C, .cls = .r }, .{ .lo = 0x1083F, .hi = 0x10855, .cls = .r }, .{ .lo = 0x10857, .hi = 0x1089E, .cls = .r },
    .{ .lo = 0x108A7, .hi = 0x108AF, .cls = .r }, .{ .lo = 0x108E0, .hi = 0x108F2, .cls = .r }, .{ .lo = 0x108F4, .hi = 0x108F5, .cls = .r }, .{ .lo = 0x108FB, .hi = 0x1091B, .cls = .r },
    .{ .lo = 0x1091F, .hi = 0x1091F, .cls = .on }, .{ .lo = 0x10920, .hi = 0x10939, .cls = .r }, .{ .lo = 0x1093F, .hi = 0x1093F, .cls = .r }, .{ .lo = 0x10980, .hi = 0x109B7, .cls = .r },
    .{ .lo = 0x109BC, .hi = 0x109CF, .cls = .r }, .{ .lo = 0x109D2, .hi = 0x10A00, .cls = .r }, .{ .lo = 0x10A01, .hi = 0x10A03, .cls = .nsm }, .{ .lo = 0x10A05, .hi = 0x10A06, .cls = .nsm },
    .{ .lo = 0x10A0C, .hi = 0x10A0F, .cls = .nsm }, .{ .lo = 0x10A10, .hi = 0x10A13, .cls = .r }, .{ .lo = 0x10A15, .hi = 0x10A17, .cls = .r }, .{ .lo = 0x10A19, .hi = 0x10A35, .cls = .r },
    .{ .lo = 0x10A38, .hi = 0x10A3A, .cls = .nsm }, .{ .lo = 0x10A3F, .hi = 0x10A3F, .cls = .nsm }, .{ .lo = 0x10A40, .hi = 0x10A48, .cls = .r }, .{ .lo = 0x10A50, .hi = 0x10A58, .cls = .r },
    .{ .lo = 0x10A60, .hi = 0x10A9F, .cls = .r }, .{ .lo = 0x10AC0, .hi = 0x10AE4, .cls = .r }, .{ .lo = 0x10AE5, .hi = 0x10AE6, .cls = .nsm }, .{ .lo = 0x10AEB, .hi = 0x10AF6, .cls = .r },
    .{ .lo = 0x10B00, .hi = 0x10B35, .cls = .r }, .{ .lo = 0x10B39, .hi = 0x10B3F, .cls = .on }, .{ .lo = 0x10B40, .hi = 0x10B55, .cls = .r }, .{ .lo = 0x10B58, .hi = 0x10B72, .cls = .r },
    .{ .lo = 0x10B78, .hi = 0x10B91, .cls = .r }, .{ .lo = 0x10B99, .hi = 0x10B9C, .cls = .r }, .{ .lo = 0x10BA9, .hi = 0x10BAF, .cls = .r }, .{ .lo = 0x10C00, .hi = 0x10C48, .cls = .r },
    .{ .lo = 0x10C80, .hi = 0x10CB2, .cls = .r }, .{ .lo = 0x10CC0, .hi = 0x10CF2, .cls = .r }, .{ .lo = 0x10CFA, .hi = 0x10CFF, .cls = .r }, .{ .lo = 0x10D00, .hi = 0x10D23, .cls = .al },
    .{ .lo = 0x10D24, .hi = 0x10D27, .cls = .nsm }, .{ .lo = 0x10D30, .hi = 0x10D39, .cls = .an }, .{ .lo = 0x10E60, .hi = 0x10E7E, .cls = .an }, .{ .lo = 0x10E80, .hi = 0x10EA9, .cls = .r },
    .{ .lo = 0x10EAB, .hi = 0x10EAC, .cls = .nsm }, .{ .lo = 0x10EAD, .hi = 0x10EAD, .cls = .r }, .{ .lo = 0x10EB0, .hi = 0x10EB1, .cls = .r }, .{ .lo = 0x10EFD, .hi = 0x10EFF, .cls = .nsm },
    .{ .lo = 0x10F00, .hi = 0x10F27, .cls = .r }, .{ .lo = 0x10F30, .hi = 0x10F45, .cls = .al }, .{ .lo = 0x10F46, .hi = 0x10F50, .cls = .nsm }, .{ .lo = 0x10F51, .hi = 0x10F59, .cls = .al },
    .{ .lo = 0x10F70, .hi = 0x10F81, .cls = .r }, .{ .lo = 0x10F82, .hi = 0x10F85, .cls = .nsm }, .{ .lo = 0x10F86, .hi = 0x10F89, .cls = .r }, .{ .lo = 0x10FB0, .hi = 0x10FCB, .cls = .r },
    .{ .lo = 0x10FE0, .hi = 0x10FF6, .cls = .r }, .{ .lo = 0x11001, .hi = 0x11001, .cls = .nsm }, .{ .lo = 0x11038, .hi = 0x11046, .cls = .nsm }, .{ .lo = 0x11052, .hi = 0x11065, .cls = .on },
    .{ .lo = 0x11070, .hi = 0x11070, .cls = .nsm }, .{ .lo = 0x11073, .hi = 0x11074, .cls = .nsm }, .{ .lo = 0x1107F, .hi = 0x11081, .cls = .nsm }, .{ .lo = 0x110B3, .hi = 0x110B6, .cls = .nsm },
    .{ .lo = 0x110B9, .hi = 0x110BA, .cls = .nsm }, .{ .lo = 0x110C2, .hi = 0x110C2, .cls = .nsm }, .{ .lo = 0x11100, .hi = 0x11102, .cls = .nsm }, .{ .lo = 0x11127, .hi = 0x1112B, .cls = .nsm },
    .{ .lo = 0x1112D, .hi = 0x11134, .cls = .nsm }, .{ .lo = 0x11173, .hi = 0x11173, .cls = .nsm }, .{ .lo = 0x11180, .hi = 0x11181, .cls = .nsm }, .{ .lo = 0x111B6, .hi = 0x111BE, .cls = .nsm },
    .{ .lo = 0x111C9, .hi = 0x111CC, .cls = .nsm }, .{ .lo = 0x111CF, .hi = 0x111CF, .cls = .nsm }, .{ .lo = 0x1122F, .hi = 0x11231, .cls = .nsm }, .{ .lo = 0x11234, .hi = 0x11234, .cls = .nsm },
    .{ .lo = 0x11236, .hi = 0x11237, .cls = .nsm }, .{ .lo = 0x1123E, .hi = 0x1123E, .cls = .nsm }, .{ .lo = 0x11241, .hi = 0x11241, .cls = .nsm }, .{ .lo = 0x112DF, .hi = 0x112DF, .cls = .nsm },
    .{ .lo = 0x112E3, .hi = 0x112EA, .cls = .nsm }, .{ .lo = 0x11300, .hi = 0x11301, .cls = .nsm }, .{ .lo = 0x1133B, .hi = 0x1133C, .cls = .nsm }, .{ .lo = 0x11340, .hi = 0x11340, .cls = .nsm },
    .{ .lo = 0x11366, .hi = 0x1136C, .cls = .nsm }, .{ .lo = 0x11370, .hi = 0x11374, .cls = .nsm }, .{ .lo = 0x11438, .hi = 0x1143F, .cls = .nsm }, .{ .lo = 0x11442, .hi = 0x11444, .cls = .nsm },
    .{ .lo = 0x11446, .hi = 0x11446, .cls = .nsm }, .{ .lo = 0x1145E, .hi = 0x1145E, .cls = .nsm }, .{ .lo = 0x114B3, .hi = 0x114B8, .cls = .nsm }, .{ .lo = 0x114BA, .hi = 0x114BA, .cls = .nsm },
    .{ .lo = 0x114BF, .hi = 0x114C0, .cls = .nsm }, .{ .lo = 0x114C2, .hi = 0x114C3, .cls = .nsm }, .{ .lo = 0x115B2, .hi = 0x115B5, .cls = .nsm }, .{ .lo = 0x115BC, .hi = 0x115BD, .cls = .nsm },
    .{ .lo = 0x115BF, .hi = 0x115C0, .cls = .nsm }, .{ .lo = 0x115DC, .hi = 0x115DD, .cls = .nsm }, .{ .lo = 0x11633, .hi = 0x1163A, .cls = .nsm }, .{ .lo = 0x1163D, .hi = 0x1163D, .cls = .nsm },
    .{ .lo = 0x1163F, .hi = 0x11640, .cls = .nsm }, .{ .lo = 0x11660, .hi = 0x1166C, .cls = .on }, .{ .lo = 0x116AB, .hi = 0x116AB, .cls = .nsm }, .{ .lo = 0x116AD, .hi = 0x116AD, .cls = .nsm },
    .{ .lo = 0x116B0, .hi = 0x116B5, .cls = .nsm }, .{ .lo = 0x116B7, .hi = 0x116B7, .cls = .nsm }, .{ .lo = 0x1171D, .hi = 0x1171F, .cls = .nsm }, .{ .lo = 0x11722, .hi = 0x11725, .cls = .nsm },
    .{ .lo = 0x11727, .hi = 0x1172B, .cls = .nsm }, .{ .lo = 0x1182F, .hi = 0x11837, .cls = .nsm }, .{ .lo = 0x11839, .hi = 0x1183A, .cls = .nsm }, .{ .lo = 0x1193B, .hi = 0x1193C, .cls = .nsm },
    .{ .lo = 0x1193E, .hi = 0x1193E, .cls = .nsm }, .{ .lo = 0x11943, .hi = 0x11943, .cls = .nsm }, .{ .lo = 0x119D4, .hi = 0x119D7, .cls = .nsm }, .{ .lo = 0x119DA, .hi = 0x119DB, .cls = .nsm },
    .{ .lo = 0x119E0, .hi = 0x119E0, .cls = .nsm }, .{ .lo = 0x11A01, .hi = 0x11A06, .cls = .nsm }, .{ .lo = 0x11A09, .hi = 0x11A0A, .cls = .nsm }, .{ .lo = 0x11A33, .hi = 0x11A38, .cls = .nsm },
    .{ .lo = 0x11A3B, .hi = 0x11A3E, .cls = .nsm }, .{ .lo = 0x11A47, .hi = 0x11A47, .cls = .nsm }, .{ .lo = 0x11A51, .hi = 0x11A56, .cls = .nsm }, .{ .lo = 0x11A59, .hi = 0x11A5B, .cls = .nsm },
    .{ .lo = 0x11A8A, .hi = 0x11A96, .cls = .nsm }, .{ .lo = 0x11A98, .hi = 0x11A99, .cls = .nsm }, .{ .lo = 0x11C30, .hi = 0x11C36, .cls = .nsm }, .{ .lo = 0x11C38, .hi = 0x11C3D, .cls = .nsm },
    .{ .lo = 0x11C92, .hi = 0x11CA7, .cls = .nsm }, .{ .lo = 0x11CAA, .hi = 0x11CB0, .cls = .nsm }, .{ .lo = 0x11CB2, .hi = 0x11CB3, .cls = .nsm }, .{ .lo = 0x11CB5, .hi = 0x11CB6, .cls = .nsm },
    .{ .lo = 0x11D31, .hi = 0x11D36, .cls = .nsm }, .{ .lo = 0x11D3A, .hi = 0x11D3A, .cls = .nsm }, .{ .lo = 0x11D3C, .hi = 0x11D3D, .cls = .nsm }, .{ .lo = 0x11D3F, .hi = 0x11D45, .cls = .nsm },
    .{ .lo = 0x11D47, .hi = 0x11D47, .cls = .nsm }, .{ .lo = 0x11D90, .hi = 0x11D91, .cls = .nsm }, .{ .lo = 0x11D95, .hi = 0x11D95, .cls = .nsm }, .{ .lo = 0x11D97, .hi = 0x11D97, .cls = .nsm },
    .{ .lo = 0x11EF3, .hi = 0x11EF4, .cls = .nsm }, .{ .lo = 0x11F00, .hi = 0x11F01, .cls = .nsm }, .{ .lo = 0x11F36, .hi = 0x11F3A, .cls = .nsm }, .{ .lo = 0x11F40, .hi = 0x11F40, .cls = .nsm },
    .{ .lo = 0x11F42, .hi = 0x11F42, .cls = .nsm }, .{ .lo = 0x11FD5, .hi = 0x11FDC, .cls = .on }, .{ .lo = 0x11FDD, .hi = 0x11FE0, .cls = .et }, .{ .lo = 0x11FE1, .hi = 0x11FF1, .cls = .on },
    .{ .lo = 0x13440, .hi = 0x13440, .cls = .nsm }, .{ .lo = 0x13447, .hi = 0x13455, .cls = .nsm }, .{ .lo = 0x16AF0, .hi = 0x16AF4, .cls = .nsm }, .{ .lo = 0x16B30, .hi = 0x16B36, .cls = .nsm },
    .{ .lo = 0x16F4F, .hi = 0x16F4F, .cls = .nsm }, .{ .lo = 0x16F8F, .hi = 0x16F92, .cls = .nsm }, .{ .lo = 0x16FE2, .hi = 0x16FE2, .cls = .on }, .{ .lo = 0x16FE4, .hi = 0x16FE4, .cls = .nsm },
    .{ .lo = 0x1BC9D, .hi = 0x1BC9E, .cls = .nsm }, .{ .lo = 0x1BCA0, .hi = 0x1BCA3, .cls = .bn }, .{ .lo = 0x1CF00, .hi = 0x1CF2D, .cls = .nsm }, .{ .lo = 0x1CF30, .hi = 0x1CF46, .cls = .nsm },
    .{ .lo = 0x1D167, .hi = 0x1D169, .cls = .nsm }, .{ .lo = 0x1D173, .hi = 0x1D17A, .cls = .bn }, .{ .lo = 0x1D17B, .hi = 0x1D182, .cls = .nsm }, .{ .lo = 0x1D185, .hi = 0x1D18B, .cls = .nsm },
    .{ .lo = 0x1D1AA, .hi = 0x1D1AD, .cls = .nsm }, .{ .lo = 0x1D1E9, .hi = 0x1D1EA, .cls = .on }, .{ .lo = 0x1D200, .hi = 0x1D241, .cls = .on }, .{ .lo = 0x1D242, .hi = 0x1D244, .cls = .nsm },
    .{ .lo = 0x1D245, .hi = 0x1D245, .cls = .on }, .{ .lo = 0x1D300, .hi = 0x1D356, .cls = .on }, .{ .lo = 0x1D6DB, .hi = 0x1D6DB, .cls = .on }, .{ .lo = 0x1D715, .hi = 0x1D715, .cls = .on },
    .{ .lo = 0x1D74F, .hi = 0x1D74F, .cls = .on }, .{ .lo = 0x1D789, .hi = 0x1D789, .cls = .on }, .{ .lo = 0x1D7C3, .hi = 0x1D7C3, .cls = .on }, .{ .lo = 0x1D7CE, .hi = 0x1D7FF, .cls = .en },
    .{ .lo = 0x1DA00, .hi = 0x1DA36, .cls = .nsm }, .{ .lo = 0x1DA3B, .hi = 0x1DA6C, .cls = .nsm }, .{ .lo = 0x1DA75, .hi = 0x1DA75, .cls = .nsm }, .{ .lo = 0x1DA84, .hi = 0x1DA84, .cls = .nsm },
    .{ .lo = 0x1DA9B, .hi = 0x1DA9F, .cls = .nsm }, .{ .lo = 0x1DAA1, .hi = 0x1DAAF, .cls = .nsm }, .{ .lo = 0x1E000, .hi = 0x1E006, .cls = .nsm }, .{ .lo = 0x1E008, .hi = 0x1E018, .cls = .nsm },
    .{ .lo = 0x1E01B, .hi = 0x1E021, .cls = .nsm }, .{ .lo = 0x1E023, .hi = 0x1E024, .cls = .nsm }, .{ .lo = 0x1E026, .hi = 0x1E02A, .cls = .nsm }, .{ .lo = 0x1E08F, .hi = 0x1E08F, .cls = .nsm },
    .{ .lo = 0x1E130, .hi = 0x1E136, .cls = .nsm }, .{ .lo = 0x1E2AE, .hi = 0x1E2AE, .cls = .nsm }, .{ .lo = 0x1E2EC, .hi = 0x1E2EF, .cls = .nsm }, .{ .lo = 0x1E2FF, .hi = 0x1E2FF, .cls = .et },
    .{ .lo = 0x1E4EC, .hi = 0x1E4EF, .cls = .nsm }, .{ .lo = 0x1E800, .hi = 0x1E8C4, .cls = .r }, .{ .lo = 0x1E8C7, .hi = 0x1E8CF, .cls = .r }, .{ .lo = 0x1E8D0, .hi = 0x1E8D6, .cls = .nsm },
    .{ .lo = 0x1E900, .hi = 0x1E943, .cls = .r }, .{ .lo = 0x1E944, .hi = 0x1E94A, .cls = .nsm }, .{ .lo = 0x1E94B, .hi = 0x1E94B, .cls = .r }, .{ .lo = 0x1E950, .hi = 0x1E959, .cls = .r },
    .{ .lo = 0x1E95E, .hi = 0x1E95F, .cls = .r }, .{ .lo = 0x1EC71, .hi = 0x1ECB4, .cls = .al }, .{ .lo = 0x1ED01, .hi = 0x1ED3D, .cls = .al }, .{ .lo = 0x1EE00, .hi = 0x1EE03, .cls = .al },
    .{ .lo = 0x1EE05, .hi = 0x1EE1F, .cls = .al }, .{ .lo = 0x1EE21, .hi = 0x1EE22, .cls = .al }, .{ .lo = 0x1EE24, .hi = 0x1EE24, .cls = .al }, .{ .lo = 0x1EE27, .hi = 0x1EE27, .cls = .al },
    .{ .lo = 0x1EE29, .hi = 0x1EE32, .cls = .al }, .{ .lo = 0x1EE34, .hi = 0x1EE37, .cls = .al }, .{ .lo = 0x1EE39, .hi = 0x1EE39, .cls = .al }, .{ .lo = 0x1EE3B, .hi = 0x1EE3B, .cls = .al },
    .{ .lo = 0x1EE42, .hi = 0x1EE42, .cls = .al }, .{ .lo = 0x1EE47, .hi = 0x1EE47, .cls = .al }, .{ .lo = 0x1EE49, .hi = 0x1EE49, .cls = .al }, .{ .lo = 0x1EE4B, .hi = 0x1EE4B, .cls = .al },
    .{ .lo = 0x1EE4D, .hi = 0x1EE4F, .cls = .al }, .{ .lo = 0x1EE51, .hi = 0x1EE52, .cls = .al }, .{ .lo = 0x1EE54, .hi = 0x1EE54, .cls = .al }, .{ .lo = 0x1EE57, .hi = 0x1EE57, .cls = .al },
    .{ .lo = 0x1EE59, .hi = 0x1EE59, .cls = .al }, .{ .lo = 0x1EE5B, .hi = 0x1EE5B, .cls = .al }, .{ .lo = 0x1EE5D, .hi = 0x1EE5D, .cls = .al }, .{ .lo = 0x1EE5F, .hi = 0x1EE5F, .cls = .al },
    .{ .lo = 0x1EE61, .hi = 0x1EE62, .cls = .al }, .{ .lo = 0x1EE64, .hi = 0x1EE64, .cls = .al }, .{ .lo = 0x1EE67, .hi = 0x1EE6A, .cls = .al }, .{ .lo = 0x1EE6C, .hi = 0x1EE72, .cls = .al },
    .{ .lo = 0x1EE74, .hi = 0x1EE77, .cls = .al }, .{ .lo = 0x1EE79, .hi = 0x1EE7C, .cls = .al }, .{ .lo = 0x1EE7E, .hi = 0x1EE7E, .cls = .al }, .{ .lo = 0x1EE80, .hi = 0x1EE89, .cls = .al },
    .{ .lo = 0x1EE8B, .hi = 0x1EE9B, .cls = .al }, .{ .lo = 0x1EEA1, .hi = 0x1EEA3, .cls = .al }, .{ .lo = 0x1EEA5, .hi = 0x1EEA9, .cls = .al }, .{ .lo = 0x1EEAB, .hi = 0x1EEBB, .cls = .al },
    .{ .lo = 0x1EEF0, .hi = 0x1EEF1, .cls = .on }, .{ .lo = 0x1F000, .hi = 0x1F02B, .cls = .on }, .{ .lo = 0x1F030, .hi = 0x1F093, .cls = .on }, .{ .lo = 0x1F0A0, .hi = 0x1F0AE, .cls = .on },
    .{ .lo = 0x1F0B1, .hi = 0x1F0BF, .cls = .on }, .{ .lo = 0x1F0C1, .hi = 0x1F0CF, .cls = .on }, .{ .lo = 0x1F0D1, .hi = 0x1F0F5, .cls = .on }, .{ .lo = 0x1F100, .hi = 0x1F10A, .cls = .en },
    .{ .lo = 0x1F10B, .hi = 0x1F10F, .cls = .on }, .{ .lo = 0x1F12F, .hi = 0x1F12F, .cls = .on }, .{ .lo = 0x1F16A, .hi = 0x1F16F, .cls = .on }, .{ .lo = 0x1F1AD, .hi = 0x1F1AD, .cls = .on },
    .{ .lo = 0x1F260, .hi = 0x1F265, .cls = .on }, .{ .lo = 0x1F300, .hi = 0x1F6D7, .cls = .on }, .{ .lo = 0x1F6DC, .hi = 0x1F6EC, .cls = .on }, .{ .lo = 0x1F6F0, .hi = 0x1F6FC, .cls = .on },
    .{ .lo = 0x1F700, .hi = 0x1F776, .cls = .on }, .{ .lo = 0x1F77B, .hi = 0x1F7D9, .cls = .on }, .{ .lo = 0x1F7E0, .hi = 0x1F7EB, .cls = .on }, .{ .lo = 0x1F7F0, .hi = 0x1F7F0, .cls = .on },
    .{ .lo = 0x1F800, .hi = 0x1F80B, .cls = .on }, .{ .lo = 0x1F810, .hi = 0x1F847, .cls = .on }, .{ .lo = 0x1F850, .hi = 0x1F859, .cls = .on }, .{ .lo = 0x1F860, .hi = 0x1F887, .cls = .on },
    .{ .lo = 0x1F890, .hi = 0x1F8AD, .cls = .on }, .{ .lo = 0x1F8B0, .hi = 0x1F8B1, .cls = .on }, .{ .lo = 0x1F900, .hi = 0x1FA53, .cls = .on }, .{ .lo = 0x1FA60, .hi = 0x1FA6D, .cls = .on },
    .{ .lo = 0x1FA70, .hi = 0x1FA7C, .cls = .on }, .{ .lo = 0x1FA80, .hi = 0x1FA88, .cls = .on }, .{ .lo = 0x1FA90, .hi = 0x1FABD, .cls = .on }, .{ .lo = 0x1FABF, .hi = 0x1FAC5, .cls = .on },
    .{ .lo = 0x1FACE, .hi = 0x1FADB, .cls = .on }, .{ .lo = 0x1FAE0, .hi = 0x1FAE8, .cls = .on }, .{ .lo = 0x1FAF0, .hi = 0x1FAF8, .cls = .on }, .{ .lo = 0x1FB00, .hi = 0x1FB92, .cls = .on },
    .{ .lo = 0x1FB94, .hi = 0x1FBCA, .cls = .on }, .{ .lo = 0x1FBF0, .hi = 0x1FBF9, .cls = .en }, .{ .lo = 0xE0001, .hi = 0xE0001, .cls = .bn }, .{ .lo = 0xE0020, .hi = 0xE007F, .cls = .bn },
    .{ .lo = 0xE0100, .hi = 0xE01EF, .cls = .nsm },
};
fn bidiBracket(cp: u32) i32 {
    const pairs = [_][2]u32{
        .{ 0x0028, 0x0029 }, .{ 0x005B, 0x005D }, .{ 0x007B, 0x007D },
        .{ 0x0F3A, 0x0F3B }, .{ 0x0F3C, 0x0F3D }, .{ 0x169B, 0x169C },
        .{ 0x2045, 0x2046 }, .{ 0x207D, 0x207E }, .{ 0x208D, 0x208E },
        .{ 0x2308, 0x2309 }, .{ 0x230A, 0x230B }, .{ 0x2329, 0x232A },
        .{ 0x2768, 0x2769 }, .{ 0x276A, 0x276B }, .{ 0x276C, 0x276D },
        .{ 0x276E, 0x276F }, .{ 0x2770, 0x2771 }, .{ 0x2772, 0x2773 },
        .{ 0x2774, 0x2775 }, .{ 0x27C5, 0x27C6 }, .{ 0x27E6, 0x27E7 },
        .{ 0x27E8, 0x27E9 }, .{ 0x27EA, 0x27EB }, .{ 0x27EC, 0x27ED },
        .{ 0x27EE, 0x27EF }, .{ 0x2983, 0x2984 }, .{ 0x2985, 0x2986 },
        .{ 0x2987, 0x2988 }, .{ 0x2989, 0x298A }, .{ 0x298B, 0x298C },
        .{ 0x298D, 0x298E }, .{ 0x298F, 0x2990 }, .{ 0x2991, 0x2992 },
        .{ 0x2993, 0x2994 }, .{ 0x2995, 0x2996 }, .{ 0x2997, 0x2998 },
        .{ 0x29D8, 0x29D9 }, .{ 0x29DA, 0x29DB }, .{ 0x29FC, 0x29FD },
        .{ 0x2E22, 0x2E23 }, .{ 0x2E24, 0x2E25 }, .{ 0x2E26, 0x2E27 },
        .{ 0x2E28, 0x2E29 }, .{ 0x2E55, 0x2E56 }, .{ 0x2E57, 0x2E58 },
        .{ 0x2E59, 0x2E5A }, .{ 0x2E5B, 0x2E5C },
        .{ 0x3008, 0x3009 }, .{ 0x300A, 0x300B }, .{ 0x300C, 0x300D },
        .{ 0x300E, 0x300F }, .{ 0x3010, 0x3011 }, .{ 0x3014, 0x3015 },
        .{ 0x3016, 0x3017 }, .{ 0x3018, 0x3019 }, .{ 0x301A, 0x301B },
        .{ 0xFE59, 0xFE5A }, .{ 0xFE5B, 0xFE5C }, .{ 0xFE5D, 0xFE5E },
        .{ 0xFF08, 0xFF09 }, .{ 0xFF3B, 0xFF3D }, .{ 0xFF5B, 0xFF5D },
        .{ 0xFF5F, 0xFF60 }, .{ 0xFF62, 0xFF63 },
    };
    for (pairs, 0..) |pair, i| {
        if (cp == pair[0]) return @intCast(i + 1);
        if (cp == pair[1]) return -@as(i32, @intCast(i + 1));
    }
    return 0;
}
fn bidiClass(cp: u32) BidiClass {
    {
        var lo: usize = 0;
        var hi: usize = bidi_ranges.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (cp < bidi_ranges[mid].lo) {
                hi = mid;
            } else if (cp > bidi_ranges[mid].hi) {
                lo = mid + 1;
            } else {
                return bidi_ranges[mid].cls;
            }
        }
    }
    if (cp == 0x202A) return .lre;
    if (cp == 0x202B) return .rle;
    if (cp == 0x202C) return .pdf;
    if (cp == 0x202D) return .lro;
    if (cp == 0x202E) return .rlo;
    if (cp == 0x2066) return .lri;
    if (cp == 0x2067) return .rli;
    if (cp == 0x2068) return .fsi;
    if (cp == 0x2069) return .pdi;
    if (cp == 0x00AD or cp == 0x180E or cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0x2060 or (cp >= 0x2061 and cp <= 0x2064) or (cp >= 0x206A and cp <= 0x206F) or cp == 0xFEFF or (cp >= 0xFFF9 and cp <= 0xFFFB)) return .bn;
    if (cp == 0x200E) return .l;
    if (cp == 0x200F) return .r;
    if (cp == 0x061C) return .al;
    const missing = [_]struct { lo: u32, hi: u32, cls: BidiClass }{
        .{ .lo = 0x0590, .hi = 0x05FF, .cls = .r },
        .{ .lo = 0x0600, .hi = 0x07BF, .cls = .al },
        .{ .lo = 0x07C0, .hi = 0x085F, .cls = .r },
        .{ .lo = 0x0860, .hi = 0x08FF, .cls = .al },
        .{ .lo = 0x20A0, .hi = 0x20CF, .cls = .et },
        .{ .lo = 0xFB1D, .hi = 0xFB4F, .cls = .r },
        .{ .lo = 0xFB50, .hi = 0xFDCF, .cls = .al },
        .{ .lo = 0xFDF0, .hi = 0xFDFF, .cls = .al },
        .{ .lo = 0xFE70, .hi = 0xFEFF, .cls = .al },
        .{ .lo = 0x10800, .hi = 0x10CFF, .cls = .r },
        .{ .lo = 0x10D00, .hi = 0x10D3F, .cls = .al },
        .{ .lo = 0x10D40, .hi = 0x10EBF, .cls = .r },
        .{ .lo = 0x10EC0, .hi = 0x10EFF, .cls = .al },
        .{ .lo = 0x10F00, .hi = 0x10F2F, .cls = .r },
        .{ .lo = 0x10F30, .hi = 0x10F6F, .cls = .al },
        .{ .lo = 0x10F70, .hi = 0x10FFF, .cls = .r },
        .{ .lo = 0x1E800, .hi = 0x1EC6F, .cls = .r },
        .{ .lo = 0x1EC70, .hi = 0x1ECBF, .cls = .al },
        .{ .lo = 0x1ECC0, .hi = 0x1ECFF, .cls = .r },
        .{ .lo = 0x1ED00, .hi = 0x1ED4F, .cls = .al },
        .{ .lo = 0x1ED50, .hi = 0x1EDFF, .cls = .r },
        .{ .lo = 0x1EE00, .hi = 0x1EEFF, .cls = .al },
        .{ .lo = 0x1EF00, .hi = 0x1EFFF, .cls = .r },
    };
    for (missing) |range| {
        if (cp >= range.lo and cp <= range.hi) return range.cls;
    }
    return .l;
}
fn bidiIsolateDirection(clusters: [*]const Cluster, n: usize, start: usize, stop_at_pdi: bool) u8 {
    var depth: usize = 0;
    var i = start;
    while (i < n) : (i += 1) {
        const cls = bidiClass(clusters[i].cp);
        if (cls == .lri or cls == .rli or cls == .fsi) {
            depth += 1;
            continue;
        }
        if (cls == .pdi) {
            if (depth == 0 and stop_at_pdi) break;
            if (depth == 0) continue;
            depth -= 1;
            continue;
        }
        if (depth > 0) continue;
        if (cls == .l) return 0;
        if (cls == .r or cls == .al) return 1;
    }
    return 0;
}
fn bidiResolveSequence(clusters: [*]const Cluster, types: [*]BidiClass, positions: [*]const usize, count: usize, sos: BidiClass, eos: BidiClass, seq_level: u8) void {
    if (count == 0) return;
    for (0..count) |k| {
        const i = positions[k];
        if (types[i] == .nsm) types[i] = if (k > 0) types[positions[k - 1]] else sos;
    }
    var last_strong: BidiClass = sos;
    for (0..count) |k| {
        const i = positions[k];
        if (types[i] == .en and last_strong == .al) types[i] = .an;
        if (types[i] == .l or types[i] == .r or types[i] == .al) last_strong = types[i];
    }
    for (0..count) |k| {
        const i = positions[k];
        if (types[i] == .al) types[i] = .r;
    }
    if (count >= 3) {
        for (1..count - 1) |k| {
            const i = positions[k];
            const prev = types[positions[k - 1]];
            const next = types[positions[k + 1]];
            if ((types[i] == .es or types[i] == .cs) and prev == .en and next == .en) types[i] = .en;
            if (types[i] == .cs and prev == .an and next == .an) types[i] = .an;
        }
    }
    var k: usize = 0;
    while (k < count) {
        if (types[positions[k]] != .et) {
            k += 1;
            continue;
        }
        var j = k;
        while (j < count and types[positions[j]] == .et) j += 1;
        const before_en = k > 0 and types[positions[k - 1]] == .en;
        const after_en = j < count and types[positions[j]] == .en;
        if (before_en or after_en) {
            for (k..j) |m| types[positions[m]] = .en;
        }
        k = j;
    }
    for (0..count) |m| {
        const i = positions[m];
        if (types[i] == .es or types[i] == .et or types[i] == .cs) types[i] = .on;
    }
    last_strong = sos;
    for (0..count) |m| {
        const i = positions[m];
        if (types[i] == .en and last_strong == .l) types[i] = .l;
        if (types[i] == .l or types[i] == .r) last_strong = types[i];
    }
    {
        var stack_k: [63]usize = @splat(0);
        var stack_id: [63]i32 = @splat(0);
        var stack_len: usize = 0;
        var pair_open: [64]usize = @splat(0);
        var pair_close: [64]usize = @splat(0);
        var pair_count: usize = 0;
        var stopped = false;
        for (0..count) |kk| {
            if (stopped) break;
            if (types[positions[kk]] != .on) continue;
            var bid = bidiBracket(clusters[positions[kk]].cp);
            if (bid == 0) continue;
            if (clusters[positions[kk]].cp == 0x2329 or clusters[positions[kk]].cp == 0x3008) bid = 1000;
            if (clusters[positions[kk]].cp == 0x232A or clusters[positions[kk]].cp == 0x3009) bid = -1000;
            if (bid > 0) {
                if (stack_len >= 63) {
                    stopped = true;
                    break;
                }
                stack_k[stack_len] = kk;
                stack_id[stack_len] = bid;
                stack_len += 1;
            } else {
                var found: ?usize = null;
                var si = stack_len;
                while (si > 0) {
                    si -= 1;
                    if (stack_id[si] == -bid) {
                        found = si;
                        break;
                    }
                }
                if (found) |fi| {
                    if (pair_count < 64) {
                        pair_open[pair_count] = stack_k[fi];
                        pair_close[pair_count] = kk;
                        pair_count += 1;
                    }
                    stack_len = fi;
                }
            }
        }
        for (1..@max(pair_count, 1)) |a| {
            var b = a;
            while (b > 0 and pair_open[b] < pair_open[b - 1]) : (b -= 1) {
                const to = pair_open[b];
                pair_open[b] = pair_open[b - 1];
                pair_open[b - 1] = to;
                const tc = pair_close[b];
                pair_close[b] = pair_close[b - 1];
                pair_close[b - 1] = tc;
            }
        }
        const emb: BidiClass = if (seq_level % 2 == 1) .r else .l;
        const opp: BidiClass = if (emb == .l) .r else .l;
        for (0..pair_count) |pi| {
            const open_k = pair_open[pi];
            const close_k = pair_close[pi];
            var has_l = false;
            var has_r = false;
            for (open_k + 1..close_k) |kk| {
                const t = types[positions[kk]];
                if (t == .l) has_l = true;
                if (t == .r or t == .en or t == .an) has_r = true;
            }
            const has_emb = if (emb == .l) has_l else has_r;
            const has_opp = if (opp == .l) has_l else has_r;
            var new_type: ?BidiClass = null;
            if (has_emb) {
                new_type = emb;
            } else if (has_opp) {
                var preceding: BidiClass = sos;
                var kk = open_k;
                while (kk > 0) {
                    kk -= 1;
                    const t = types[positions[kk]];
                    if (t == .l or t == .r) {
                        preceding = t;
                        break;
                    }
                    if (t == .en or t == .an) {
                        preceding = .r;
                        break;
                    }
                }
                new_type = if (preceding == opp) opp else emb;
            }
            if (new_type) |nt| {
                for ([2]usize{ open_k, close_k }) |bk| {
                    if (types[positions[bk]] == .on) types[positions[bk]] = nt;
                    var kk = bk + 1;
                    while (kk < count and bidiClass(clusters[positions[kk]].cp) == .nsm) : (kk += 1) {
                        if (types[positions[kk]] == .on) types[positions[kk]] = nt;
                    }
                }
            }
        }
    }
    k = 0;
    while (k < count) {
        const tk = types[positions[k]];
        if (tk != .on and tk != .ws and tk != .b and tk != .s) {
            k += 1;
            continue;
        }
        var j = k;
        while (j < count) {
            const tj = types[positions[j]];
            if (tj != .on and tj != .ws and tj != .b and tj != .s) break;
            j += 1;
        }
        var prev: BidiClass = sos;
        if (k > 0) {
            const pt = types[positions[k - 1]];
            prev = if (pt == .en or pt == .an) .r else pt;
        }
        var next: BidiClass = eos;
        if (j < count) {
            const nt = types[positions[j]];
            next = if (nt == .en or nt == .an) .r else nt;
        }
        const resolved: BidiClass = if (prev == next) prev else if (seq_level % 2 == 1) .r else .l;
        for (k..j) |m| types[positions[m]] = resolved;
        k = j;
    }
}
fn bidiVisualOrder(clusters: [*]const Cluster, n: usize, base_level: u8, order: [*]usize) void {
    var types: [1024]BidiClass = @splat(.on);
    var orig_types: [1024]BidiClass = @splat(.on);
    var levels: [1024]u8 = @splat(0);
    var removed: [1024]bool = @splat(false);
    var valid_init: [1024]bool = @splat(false);
    var matched_pdi: [1024]bool = @splat(false);
    for (0..n) |i| {
        types[i] = bidiClass(clusters[i].cp);
        orig_types[i] = types[i];
        order[i] = i;
    }
    const Entry = struct { level: u8, override: BidiClass, isolate: bool };
    var stack: [128]Entry = @splat(.{ .level = 0, .override = .on, .isolate = false });
    stack[0] = .{ .level = base_level, .override = .on, .isolate = false };
    var depth: usize = 1;
    var overflow_isolate: usize = 0;
    var overflow_embedding: usize = 0;
    var valid_isolate: usize = 0;
    for (0..n) |i| {
        const cls = types[i];
        const cur = stack[depth - 1];
        if (cls == .rle or cls == .lre or cls == .rlo or cls == .lro) {
            removed[i] = true;
            levels[i] = cur.level;
            const want_odd = cls == .rle or cls == .rlo;
            var new_level: u8 = cur.level + 1;
            if ((new_level % 2 == 1) != want_odd) new_level += 1;
            if (new_level <= 125 and overflow_isolate == 0 and overflow_embedding == 0) {
                const ov: BidiClass = if (cls == .rlo) .r else if (cls == .lro) .l else .on;
                stack[depth] = .{ .level = new_level, .override = ov, .isolate = false };
                depth += 1;
            } else if (overflow_isolate == 0) {
                overflow_embedding += 1;
            }
        } else if (cls == .lri or cls == .rli or cls == .fsi) {
            levels[i] = cur.level;
            types[i] = if (cur.override != .on) cur.override else .on;
            const dir: u8 = if (cls == .rli) 1 else if (cls == .lri) 0 else bidiIsolateDirection(clusters, n, i + 1, true);
            var new_level: u8 = cur.level + 1;
            if ((new_level % 2 == 1) != (dir == 1)) new_level += 1;
            if (new_level <= 125 and overflow_isolate == 0 and overflow_embedding == 0) {
                stack[depth] = .{ .level = new_level, .override = .on, .isolate = true };
                depth += 1;
                valid_isolate += 1;
                valid_init[i] = true;
            } else {
                overflow_isolate += 1;
            }
        } else if (cls == .pdi) {
            types[i] = if (cur.override != .on) cur.override else .on;
            if (overflow_isolate > 0) {
                overflow_isolate -= 1;
                levels[i] = cur.level;
            } else if (valid_isolate == 0) {
                levels[i] = cur.level;
            } else {
                overflow_embedding = 0;
                while (depth > 1) {
                    depth -= 1;
                    if (stack[depth].isolate) break;
                }
                valid_isolate -= 1;
                matched_pdi[i] = true;
                levels[i] = stack[depth - 1].level;
                const outer_override = stack[depth - 1].override;
                types[i] = if (outer_override != .on) outer_override else .on;
            }
        } else if (cls == .pdf) {
            removed[i] = true;
            levels[i] = cur.level;
            if (overflow_isolate == 0 and overflow_embedding > 0) {
                overflow_embedding -= 1;
            } else if (overflow_isolate == 0 and depth > 1 and !cur.isolate) {
                depth -= 1;
            }
        } else if (cls == .bn) {
            removed[i] = true;
            levels[i] = cur.level;
        } else {
            levels[i] = cur.level;
            if (cur.override != .on) types[i] = cur.override;
        }
    }
    var active: [1024]usize = @splat(0);
    var active_count: usize = 0;
    for (0..n) |i| {
        if (!removed[i]) {
            active[active_count] = i;
            active_count += 1;
        }
    }
    var run_start: [1024]usize = @splat(0);
    var run_count: usize = 0;
    {
        var k: usize = 0;
        while (k < active_count) {
            run_start[run_count] = k;
            run_count += 1;
            const lv = levels[active[k]];
            k += 1;
            while (k < active_count and levels[active[k]] == lv) k += 1;
        }
    }
    var seq_positions: [1024]usize = @splat(0);
    var seq_of_run: [1024]i32 = @splat(-1);
    var seq_count: usize = 0;
    var suspended: [128]i32 = @splat(-1);
    var suspended_count: usize = 0;
    for (0..run_count) |r| {
        const first_pos = run_start[r];
        const first_idx = active[first_pos];
        var seq_id: i32 = -1;
        if (matched_pdi[first_idx] and suspended_count > 0) {
            suspended_count -= 1;
            seq_id = suspended[suspended_count];
        } else {
            seq_id = @intCast(seq_count);
            seq_count += 1;
        }
        seq_of_run[r] = seq_id;
        const end_pos = if (r + 1 < run_count) run_start[r + 1] else active_count;
        const last_idx = active[end_pos - 1];
        if (valid_init[last_idx] and suspended_count < suspended.len) {
            suspended[suspended_count] = seq_id;
            suspended_count += 1;
        }
    }
    for (0..seq_count) |seq_id| {
        var count: usize = 0;
        var first_active: usize = 0;
        var last_active: usize = 0;
        var seq_level: u8 = base_level;
        for (0..run_count) |r| {
            if (seq_of_run[r] != @as(i32, @intCast(seq_id))) continue;
            const end_pos = if (r + 1 < run_count) run_start[r + 1] else active_count;
            if (count == 0) {
                first_active = run_start[r];
                seq_level = levels[active[run_start[r]]];
            }
            for (run_start[r]..end_pos) |k| {
                seq_positions[count] = active[k];
                count += 1;
                last_active = k;
            }
        }
        if (count == 0) continue;
        const prev_level: u8 = if (first_active > 0) levels[active[first_active - 1]] else base_level;
        const next_level: u8 = if (last_active + 1 < active_count) levels[active[last_active + 1]] else base_level;
        const sos: BidiClass = if (@max(seq_level, prev_level) % 2 == 1) .r else .l;
        const eos: BidiClass = if (@max(seq_level, next_level) % 2 == 1) .r else .l;
        bidiResolveSequence(clusters, &types, &seq_positions, count, sos, eos, seq_level);
    }
    for (0..active_count) |k| {
        const i = active[k];
        var lv = levels[i];
        if (lv % 2 == 0) {
            if (types[i] == .r) lv += 1;
            if (types[i] == .en or types[i] == .an) lv += 2;
        } else {
            if (types[i] == .l or types[i] == .en or types[i] == .an) lv += 1;
        }
        levels[i] = lv;
    }
    {
        var k: usize = 0;
        while (k < active_count) : (k += 1) {
            const i = active[k];
            if (orig_types[i] == .b or orig_types[i] == .s) {
                levels[i] = base_level;
                var m = k;
                while (m > 0 and orig_types[active[m - 1]] == .ws) {
                    m -= 1;
                    levels[active[m]] = base_level;
                }
            }
        }
        var e = active_count;
        while (e > 0 and orig_types[active[e - 1]] == .ws) {
            e -= 1;
            levels[active[e]] = base_level;
        }
    }
    var visual: [1024]usize = @splat(0);
    var visual_levels: [1024]u8 = @splat(0);
    for (0..active_count) |k| {
        visual[k] = active[k];
        visual_levels[k] = levels[active[k]];
    }
    var max_level: u8 = 0;
    var min_odd: u8 = 255;
    for (0..active_count) |k| {
        const lv = visual_levels[k];
        if (lv > max_level) max_level = lv;
        if (lv % 2 == 1 and lv < min_odd) min_odd = lv;
    }
    if (min_odd != 255) {
        var lvl = max_level;
        while (lvl >= min_odd) : (lvl -= 1) {
            var a: usize = 0;
            while (a < active_count) {
                if (visual_levels[a] < lvl) {
                    a += 1;
                    continue;
                }
                var b = a;
                while (b < active_count and visual_levels[b] >= lvl) b += 1;
                var lo = a;
                var hi = b - 1;
                while (lo < hi) {
                    const tmp = visual[lo];
                    visual[lo] = visual[hi];
                    visual[hi] = tmp;
                    const tl = visual_levels[lo];
                    visual_levels[lo] = visual_levels[hi];
                    visual_levels[hi] = tl;
                    lo += 1;
                    hi -= 1;
                }
                a = b;
            }
            if (lvl == 0) break;
        }
    }
    var out_pos: usize = 0;
    var active_pos: usize = 0;
    for (0..n) |i| {
        if (removed[i]) {
            order[out_pos] = i;
            out_pos += 1;
        } else {
            order[out_pos] = visual[active_pos];
            active_pos += 1;
            out_pos += 1;
        }
    }
}
fn shapedWidth(cv: *const Canvas, text: [*:0]const u8) f32 {
    var clusters: [1024]Cluster = @splat(.{});
    const n = shapeText(text, &clusters, 1024);
    var order: [1024]usize = @splat(0);
    bidiVisualOrder(&clusters, n, if (cv.state.direction == 2) 1 else 0, &order);
    var w: f32 = 0;
    for (0..n) |vi| {
        const i = order[vi];
        w += clusters[i].adv_em * cv.state.font_size + cv.state.letter_spacing;
        if (clusters[i].cp == ' ') w += cv.state.word_spacing;
        if (vi + 1 < n and order[vi + 1] == i + 1) w += kernEm(clusters[i].cp, clusters[i + 1].cp) * cv.state.font_size;
    }
    return w;
}
fn addRectPath(cv: *Canvas, out: *Path, x: f32, y: f32, w: f32, h: f32) void {
    if (w <= 0 or h <= 0) return;
    const s = pathNewSub(out) orelse {
        cv.draw_error = abi.ERR_OOM;
        return;
    };
    if (!subAdd(s, xform(cv.state.m, x, y))) cv.draw_error = abi.ERR_OOM;
    if (!subAdd(s, xform(cv.state.m, x + w, y))) cv.draw_error = abi.ERR_OOM;
    if (!subAdd(s, xform(cv.state.m, x + w, y + h))) cv.draw_error = abi.ERR_OOM;
    if (!subAdd(s, xform(cv.state.m, x, y + h))) cv.draw_error = abi.ERR_OOM;
    s.closed = true;
}
fn drawGlyph(cv: *Canvas, out: *Path, ch: u8, gx: f32, top: f32, gw: f32, size: f32) void {
    if (ch < 32 or ch > 126) return;
    const g = glyphs[ch - 32];
    const pw = gw / 5.0;
    const ph = size / 7.0;
    for (0..7) |row| {
        for (0..5) |col| {
            if ((g[row] >> @intCast(4 - col)) & 1 != 0) {
                addRectPath(cv, out, gx + @as(f32, @floatFromInt(col)) * pw, top + @as(f32, @floatFromInt(row)) * ph, pw, ph);
            }
        }
    }
}
fn drawMark(cv: *Canvas, out: *Path, mark: u32, cx: f32, top: f32, adv: f32, size: f32) void {
    const u = size / 10.0;
    const mid = cx + adv * 0.4;
    switch (mark) {
        0x0300 => {
            addRectPath(cv, out, mid, top - u * 1.6, u, u);
            addRectPath(cv, out, mid - u, top - u * 0.8, u, u);
        },
        0x0301 => {
            addRectPath(cv, out, mid - u, top - u * 1.6, u, u);
            addRectPath(cv, out, mid, top - u * 0.8, u, u);
        },
        0x0302 => {
            addRectPath(cv, out, mid - u, top - u * 0.8, u, u);
            addRectPath(cv, out, mid, top - u * 1.6, u, u);
            addRectPath(cv, out, mid + u, top - u * 0.8, u, u);
        },
        0x0303 => addRectPath(cv, out, mid - u, top - u * 1.2, u * 3, u * 0.8),
        0x0304 => addRectPath(cv, out, mid - u, top - u * 1.2, u * 3, u * 0.7),
        0x0306 => {
            addRectPath(cv, out, mid - u, top - u * 1.4, u, u);
            addRectPath(cv, out, mid, top - u * 0.7, u, u);
            addRectPath(cv, out, mid + u, top - u * 1.4, u, u);
        },
        0x0307 => addRectPath(cv, out, mid, top - u * 1.4, u, u),
        0x0308 => {
            addRectPath(cv, out, mid - u * 1.2, top - u * 1.4, u, u);
            addRectPath(cv, out, mid + u * 0.8, top - u * 1.4, u, u);
        },
        0x030A => {
            addRectPath(cv, out, mid - u * 0.5, top - u * 1.8, u * 2, u * 0.6);
            addRectPath(cv, out, mid - u * 0.5, top - u * 0.6, u * 2, u * 0.6);
        },
        0x0327 => {
            addRectPath(cv, out, mid, top + size * 0.82, u, u);
            addRectPath(cv, out, mid - u * 0.5, top + size * 0.82 + u, u * 2, u * 0.7);
        },
        0x0323 => addRectPath(cv, out, mid, top + size * 0.88, u, u),
        0x093F => addRectPath(cv, out, cx - u, top, u * 0.8, size * 0.8),
        else => {
            if (mark >= 0x064B and mark <= 0x0652) {
                addRectPath(cv, out, mid, top - u * 1.2, u * 1.6, u * 0.7);
            } else if (isCombining(mark)) {
                addRectPath(cv, out, mid, top - u * 1.2, u, u);
            }
        },
    }
}
fn latin1Base(cp: u32, mark: *u32) u8 {
    mark.* = 0;
    if (cp >= 0xC0 and cp <= 0xC5) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0303, 0x0308, 0x030A })[cp - 0xC0];
        return 'A';
    }
    if (cp >= 0xE0 and cp <= 0xE5) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0303, 0x0308, 0x030A })[cp - 0xE0];
        return 'a';
    }
    if (cp >= 0xC8 and cp <= 0xCB) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0308 })[cp - 0xC8];
        return 'E';
    }
    if (cp >= 0xE8 and cp <= 0xEB) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0308 })[cp - 0xE8];
        return 'e';
    }
    if (cp >= 0xCC and cp <= 0xCF) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0308 })[cp - 0xCC];
        return 'I';
    }
    if (cp >= 0xEC and cp <= 0xEF) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0308 })[cp - 0xEC];
        return 'i';
    }
    if (cp >= 0xD2 and cp <= 0xD6) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0303, 0x0308 })[cp - 0xD2];
        return 'O';
    }
    if (cp >= 0xF2 and cp <= 0xF6) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0303, 0x0308 })[cp - 0xF2];
        return 'o';
    }
    if (cp >= 0xD9 and cp <= 0xDC) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0308 })[cp - 0xD9];
        return 'U';
    }
    if (cp >= 0xF9 and cp <= 0xFC) {
        mark.* = ([_]u32{ 0x0300, 0x0301, 0x0302, 0x0308 })[cp - 0xF9];
        return 'u';
    }
    if (cp == 0xC7) {
        mark.* = 0x0327;
        return 'C';
    }
    if (cp == 0xE7) {
        mark.* = 0x0327;
        return 'c';
    }
    if (cp == 0xD1) {
        mark.* = 0x0303;
        return 'N';
    }
    if (cp == 0xF1) {
        mark.* = 0x0303;
        return 'n';
    }
    if (cp == 0xDD) {
        mark.* = 0x0301;
        return 'Y';
    }
    if (cp == 0xFD) {
        mark.* = 0x0301;
        return 'y';
    }
    if (cp == 0xFF) {
        mark.* = 0x0308;
        return 'y';
    }
    if (cp == 0xD8) return 'O';
    if (cp == 0xF8) return 'o';
    return 0;
}
fn lookalike(cp: u32) u8 {
    return switch (cp) {
        0x0391, 0x0410 => 'A',
        0x0392, 0x0412 => 'B',
        0x0395, 0x0415 => 'E',
        0x0397, 0x041D => 'H',
        0x0399, 0x0406 => 'I',
        0x039A, 0x041A => 'K',
        0x039C, 0x041C => 'M',
        0x039D => 'N',
        0x039F, 0x041E => 'O',
        0x03A1, 0x0420 => 'P',
        0x03A4, 0x0422 => 'T',
        0x03A7, 0x0425 => 'X',
        0x0396 => 'Z',
        0x03B1 => 'a',
        0x03B2 => 'B',
        0x03B3 => 'y',
        0x03B4 => 'd',
        0x03B5 => 'e',
        0x03B8 => '0',
        0x03BA => 'k',
        0x03BB => 'A',
        0x03BC => 'u',
        0x03BD => 'v',
        0x03BF, 0x043E => 'o',
        0x03C0 => 'n',
        0x03C1, 0x0440 => 'p',
        0x03C3 => 'o',
        0x03C4 => 't',
        0x03C6 => 'Q',
        0x03C9 => 'w',
        0x0430 => 'a',
        0x0435 => 'e',
        0x043A => 'k',
        0x043C => 'm',
        0x043D => 'H',
        0x0441 => 'c',
        0x0442 => 't',
        0x0443 => 'y',
        0x0445 => 'x',
        else => 0,
    };
}
fn drawCluster(cv: *Canvas, out: *Path, cl: Cluster, cx: f32, top: f32, size: f32) void {
    if (cl.adv_em == 0 and cl.cp >= 0x200B) return;
    const adv = cl.adv_em * size;
    const gw = adv * 0.8333;
    const u = size / 10.0;
    if (cl.lig != 0) {
        const letters: []const u8 = switch (cl.lig) {
            1 => "fi",
            2 => "fl",
            3 => "ff",
            5 => "ffi",
            6 => "ffl",
            else => "f",
        };
        const each = gw / @as(f32, @floatFromInt(letters.len));
        for (0..letters.len) |i| drawGlyph(cv, out, letters[i], cx + @as(f32, @floatFromInt(i)) * each, top, each * 0.95, size);
    } else if (cl.cp >= 32 and cl.cp <= 126) {
        drawGlyph(cv, out, @intCast(cl.cp), cx, top, gw, size);
    } else if (cl.cp == 0xC6 or cl.cp == 0xE6) {
        drawGlyph(cv, out, if (cl.cp == 0xC6) 'A' else 'a', cx, top, gw * 0.55, size);
        drawGlyph(cv, out, 'e', cx + gw * 0.45, top, gw * 0.55, size);
    } else if (cl.cp == 0xDF) {
        drawGlyph(cv, out, 'B', cx, top, gw, size);
    } else if (cl.cp >= 0xC0 and cl.cp <= 0xFF) {
        var mark: u32 = 0;
        const base = latin1Base(cl.cp, &mark);
        if (base != 0) {
            drawGlyph(cv, out, base, cx, top, gw, size);
            if (mark != 0) drawMark(cv, out, mark, cx, top, adv, size);
            if (cl.cp == 0xD8 or cl.cp == 0xF8) {
                for (0..5) |i| addRectPath(cv, out, cx + @as(f32, @floatFromInt(i)) * gw / 5.0, top + size * 0.8 - @as(f32, @floatFromInt(i)) * size / 7.0, gw / 5.0, size / 7.0);
            }
        }
    } else if (lookalike(cl.cp) != 0) {
        drawGlyph(cv, out, lookalike(cl.cp), cx, top, gw, size);
    } else if (isArabicLetter(cl.cp)) {
        const base_y = top + size * 0.62;
        if (cl.form == 1 or cl.form == 3) addRectPath(cv, out, cx, base_y, adv * 0.35, u * 0.9);
        if (cl.form == 2 or cl.form == 3) addRectPath(cv, out, cx + adv * 0.65, base_y, adv * 0.35, u * 0.9);
        addRectPath(cv, out, cx + adv * 0.3, base_y, adv * 0.4, u * 0.9);
        addRectPath(cv, out, cx + adv * 0.3, top + size * 0.3, u, size * 0.35);
        addRectPath(cv, out, cx + adv * 0.62, top + size * 0.3, u, size * 0.35);
        addRectPath(cv, out, cx + adv * 0.3, top + size * 0.3, adv * 0.4, u * 0.9);
        const dots = cl.cp % 3;
        for (0..dots) |d| addRectPath(cv, out, cx + adv * 0.35 + @as(f32, @floatFromInt(d)) * u * 1.6, top + size * 0.08, u, u);
        if (cl.cp == 0x0628 or cl.cp == 0x062C or cl.cp == 0x0632 or cl.cp == 0x0646 or cl.cp == 0x064A) {
            addRectPath(cv, out, cx + adv * 0.42, base_y + u * 1.6, u, u);
        }
    } else if (cl.cp > 0x20) {
        const bw = adv * 0.8;
        const bh = size * 0.8;
        const t = u * 0.7;
        addRectPath(cv, out, cx, top, bw, t);
        addRectPath(cv, out, cx, top + bh - t, bw, t);
        addRectPath(cv, out, cx, top, t, bh);
        addRectPath(cv, out, cx + bw - t, top, t, bh);
        if (isWide(cl.cp)) {
            addRectPath(cv, out, cx, top + bh * 0.45, bw, t);
            addRectPath(cv, out, cx + bw * 0.45, top, t, bh);
        } else {
            var h = cl.cp *% 2654435761;
            for (0..3) |r| {
                for (0..3) |col| {
                    h = h *% 1664525 +% 1013904223;
                    if ((h >> 24) & 1 != 0) addRectPath(cv, out, cx + bw * (0.2 + 0.2 * @as(f32, @floatFromInt(col))), top + bh * (0.2 + 0.2 * @as(f32, @floatFromInt(r))), bw * 0.14, bh * 0.14);
                }
            }
        }
    }
    for (0..cl.mark_len) |i| drawMark(cv, out, cl.marks[i], cx, top, adv, size);
}
fn textPath(cv: *Canvas, text: [*:0]const u8, x: f32, y: f32, out: *Path) void {
    const size = cv.state.font_size;
    const width = shapedWidth(cv, text);
    var ox = x;
    const rtl = cv.state.direction == 2;
    if (cv.state.text_align == 1) ox -= width * 0.5;
    if (cv.state.text_align == 2) ox -= width;
    if (cv.state.text_align == 3 and rtl) ox -= width;
    if (cv.state.text_align == 4 and !rtl) ox -= width;
    if (cv.state.text_align == 0 and rtl) ox -= width;
    var top = y - size * 0.8;
    if (cv.state.text_baseline == 1) top = y;
    if (cv.state.text_baseline == 2) top = y - size * 0.4;
    if (cv.state.text_baseline == 3) top = y - size;
    if (cv.state.text_baseline == 4) top = y - size * 0.8;
    if (cv.state.text_baseline == 5) top = y - size * 0.2;
    var clusters: [1024]Cluster = @splat(.{});
    const n = shapeText(text, &clusters, 1024);
    var order: [1024]usize = @splat(0);
    bidiVisualOrder(&clusters, n, if (rtl) 1 else 0, &order);
    var cx = ox;
    for (0..n) |vi| {
        const i = order[vi];
        drawCluster(cv, out, clusters[i], cx, top, size);
        cx += clusters[i].adv_em * size + cv.state.letter_spacing;
        if (clusters[i].cp == ' ') cx += cv.state.word_spacing;
        if (vi + 1 < n and order[vi + 1] == i + 1) cx += kernEm(clusters[i].cp, clusters[i + 1].cp) * size;
    }
}
const CanvasGlyphBitmap = extern struct { width: c_int, height: c_int, left: c_int, top: c_int, stride: c_int, advance_x: f32, advance_y: f32, pixels: ?[*]u8 };
const CanvasFontRasterizeFn = *const fn (?*const anyopaque, u32, f32, c_int, *CanvasGlyphBitmap) callconv(.c) c_int;
const CanvasFontMeasureFn = *const fn (?*const anyopaque, ?[*]const u8, usize, f32, *f32) callconv(.c) c_int;
const CanvasFontFreeFn = *const fn (*CanvasGlyphBitmap) callconv(.c) void;
var canvas_font_rasterize: ?CanvasFontRasterizeFn = null;
var canvas_font_measure: ?CanvasFontMeasureFn = null;
var canvas_font_bitmap_free: ?CanvasFontFreeFn = null;
export fn if_canvas_set_font_fns(rasterize: ?CanvasFontRasterizeFn, measure: ?CanvasFontMeasureFn, free_fn: ?CanvasFontFreeFn) callconv(.c) void {
    canvas_font_rasterize = rasterize;
    canvas_font_measure = measure;
    canvas_font_bitmap_free = free_fn;
}
var canvas_font_chain: ?*const anyopaque = null;
const CanvasFontChainEntry = struct {
    family: [64]u8 = @splat(0),
    family_len: usize = 0,
    weight: u16 = 400,
    style: u8 = 0,
    chain: ?*const anyopaque = null,
    ranges: [8][2]u32 = @splat(.{ 0, 0x10FFFF }),
    range_count: u8 = 0,
};
var canvas_font_chains: [16]CanvasFontChainEntry = @splat(.{});
var canvas_font_chain_count: usize = 0;
export fn if_canvas_set_font_chain(chain: ?*const anyopaque) callconv(.c) void {
    canvas_font_chain = chain;
}
export fn if_canvas_set_font_chain_for(family: ?[*]const u8, family_len: usize, weight: c_int, style: c_int, chain: ?*const anyopaque) callconv(.c) c_int {
    return if_canvas_set_font_chain_for_ranges(family, family_len, weight, style, chain, null, 0);
}
export fn if_canvas_set_font_chain_for_ranges(family: ?[*]const u8, family_len: usize, weight: c_int, style: c_int, chain: ?*const anyopaque, ranges: ?[*]const [2]u32, range_count: usize) callconv(.c) c_int {
    const fam = family orelse return abi.ERR_INVALID;
    if (family_len == 0 or family_len > 64 or canvas_font_chain_count >= 16) return abi.ERR_INVALID;
    if (range_count > 8) return abi.ERR_INVALID;
    if (range_count > 0 and ranges == null) return abi.ERR_INVALID;
    var entry = CanvasFontChainEntry{ .family_len = family_len, .weight = @intCast(@max(100, @min(900, weight))), .style = @intCast(@max(0, @min(2, style))), .chain = chain, .range_count = @intCast(range_count) };
    for (0..family_len) |i| entry.family[i] = fam[i];
    if (ranges) |r| {
        for (0..range_count) |i| {
            if (r[i][0] > r[i][1] or r[i][1] > 0x10FFFF) return abi.ERR_INVALID;
            entry.ranges[i] = r[i];
        }
    }
    canvas_font_chains[canvas_font_chain_count] = entry;
    canvas_font_chain_count += 1;
    return abi.OK;
}
export fn if_canvas_clear_font_chains() callconv(.c) void {
    for (0..canvas_font_chain_count) |i| canvas_font_chains[i] = .{};
    canvas_font_chain_count = 0;
}
export fn if_canvas_font_chain_count() callconv(.c) c_int {
    return @intCast(canvas_font_chain_count);
}
fn canvasFontChainCovers(entry: *const CanvasFontChainEntry, cp: u32) bool {
    if (entry.range_count == 0) return true;
    for (0..entry.range_count) |i| {
        if (cp >= entry.ranges[i][0] and cp <= entry.ranges[i][1]) return true;
    }
    return false;
}
fn canvasFamilyHasRanges(cv: *const Canvas) bool {
    for (0..canvas_font_chain_count) |i| {
        const entry = &canvas_font_chains[i];
        if (entry.range_count == 0 or entry.family_len != cv.state.font_family_len) continue;
        var same = true;
        for (0..entry.family_len) |k| {
            var a = entry.family[k];
            var b = cv.state.font_family[k];
            if (a >= 'A' and a <= 'Z') a += 32;
            if (b >= 'A' and b <= 'Z') b += 32;
            if (a != b) same = false;
        }
        if (same) return true;
    }
    return false;
}
fn canvasSelectFontChain(cv: *const Canvas) ?*const anyopaque {
    return canvasSelectFontChainFor(cv, null);
}
fn canvasSelectFontChainFor(cv: *const Canvas, cp: ?u32) ?*const anyopaque {
    if (cv.state.font_family_len == 0 or canvas_font_chain_count == 0) return canvas_font_chain;
    var best: ?*const anyopaque = null;
    var best_score: i64 = -1;
    for (0..canvas_font_chain_count) |i| {
        const entry = &canvas_font_chains[i];
        if (entry.family_len != cv.state.font_family_len) continue;
        var same = true;
        for (0..entry.family_len) |k| {
            var a = entry.family[k];
            var b = cv.state.font_family[k];
            if (a >= 'A' and a <= 'Z') a += 32;
            if (b >= 'A' and b <= 'Z') b += 32;
            if (a != b) same = false;
        }
        if (!same) continue;
        if (cp) |code| {
            if (!canvasFontChainCovers(entry, code)) continue;
        }
        const w: i64 = cv.state.font_weight;
        const ew: i64 = entry.weight;
        const wdiff: i64 = if (ew > w) ew - w else w - ew;
        var score: i64 = 10000 - wdiff;
        if (entry.style == cv.state.font_style) score += 500;
        if (score > best_score) {
            best_score = score;
            best = entry.chain;
        }
    }
    return best orelse canvas_font_chain;
}
fn canvasFontAdvance(cv: *const Canvas, chain: *const anyopaque, cp: u32) ?f32 {
    const rasterize = canvas_font_rasterize orelse return null;
    var bm = CanvasGlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
    if (rasterize(chain, cp, cv.state.font_size, 0, &bm) != 0) return null;
    const adv = bm.advance_x;
    if (canvas_font_bitmap_free) |free_fn| free_fn(&bm);
    if (!(adv > 0)) return null;
    return adv;
}
fn canvasGlyphCoverage(bm: *const CanvasGlyphBitmap, fx: f32, fy: f32) f32 {
    const pixels = bm.pixels orelse return 0;
    const w: i32 = bm.width;
    const h: i32 = bm.height;
    if (w <= 0 or h <= 0) return 0;
    const stride: usize = if (bm.stride > 0) @intCast(bm.stride) else @intCast(w);
    const gx = fx - 0.5;
    const gy = fy - 0.5;
    const x0: i32 = floorClampCInt(gx, -1048576, 1048576);
    const y0: i32 = floorClampCInt(gy, -1048576, 1048576);
    const tx = gx - @as(f32, @floatFromInt(x0));
    const ty = gy - @as(f32, @floatFromInt(y0));
    var acc: f32 = 0;
    var dy: i32 = 0;
    while (dy <= 1) : (dy += 1) {
        const yy = y0 + dy;
        if (yy < 0 or yy >= h) continue;
        const wy = if (dy == 0) 1 - ty else ty;
        var dx: i32 = 0;
        while (dx <= 1) : (dx += 1) {
            const xx = x0 + dx;
            if (xx < 0 or xx >= w) continue;
            const wx = if (dx == 0) 1 - tx else tx;
            acc += @as(f32, @floatFromInt(pixels[@as(usize, @intCast(yy)) * stride + @as(usize, @intCast(xx))])) * wx * wy;
        }
    }
    return acc / 255.0;
}
fn canvasGlyphStrokeCoverage(bm: *const CanvasGlyphBitmap, fx: f32, fy: f32, radius: f32) f32 {
    var hi: f32 = 0;
    var lo: f32 = 1;
    const dirs = [8][2]f32{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 }, .{ 0.7071, 0.7071 }, .{ -0.7071, 0.7071 }, .{ 0.7071, -0.7071 }, .{ -0.7071, -0.7071 } };
    for (0..3) |ring| {
        const r = radius * @as(f32, @floatFromInt(ring)) * 0.5;
        if (ring == 0) {
            const cc = canvasGlyphCoverage(bm, fx, fy);
            hi = @max(hi, cc);
            lo = @min(lo, cc);
        } else {
            for (dirs) |d| {
                const cc = canvasGlyphCoverage(bm, fx + d[0] * r, fy + d[1] * r);
                hi = @max(hi, cc);
                lo = @min(lo, cc);
            }
        }
    }
    return clampf(hi - lo, 0, 1);
}
fn canvasEdt1d(f: [*]const f32, d: [*]f32, n: usize, v: [*]i32, z: [*]f32) void {
    const inf: f32 = 1e20;
    var k: usize = 0;
    v[0] = 0;
    z[0] = -inf;
    z[1] = inf;
    for (1..n) |q| {
        const qf: f32 = @floatFromInt(q);
        var s: f32 = 0;
        while (true) {
            const vk: f32 = @floatFromInt(v[k]);
            s = ((f[q] + qf * qf) - (f[@intCast(v[k])] + vk * vk)) / (2 * qf - 2 * vk);
            if (s > z[k]) break;
            k -= 1;
        }
        k += 1;
        v[k] = @intCast(q);
        z[k] = s;
        z[k + 1] = inf;
    }
    k = 0;
    for (0..n) |q| {
        const qf: f32 = @floatFromInt(q);
        while (z[k + 1] < qf) k += 1;
        const diff = qf - @as(f32, @floatFromInt(v[k]));
        d[q] = diff * diff + f[@intCast(v[k])];
    }
}
fn canvasGlyphSdf(bm: *const CanvasGlyphBitmap, pad: usize) ?[*]f32 {
    const pixels = bm.pixels orelse return null;
    const bw: usize = @intCast(bm.width);
    const bh: usize = @intCast(bm.height);
    if (bw == 0 or bh == 0 or bw > 4096 or bh > 4096) return null;
    const w = bw + pad * 2;
    const h = bh + pad * 2;
    if (w * h > 1048576) return null;
    const stride: usize = if (bm.stride > 0) @intCast(bm.stride) else bw;
    const inf: f32 = 1e18;
    const sdf_bytes = w * h * @sizeOf(f32) * 2 + (@max(w, h) * 3 + 1) * @sizeOf(f32) + @max(w, h) * @sizeOf(i32);
    if (!canvasBudgetAdd(sdf_bytes)) return null;
    const raw = c.malloc(w * h * @sizeOf(f32) * 2) orelse {
        canvasBudgetSub(sdf_bytes);
        return null;
    };
    const dist_in: [*]f32 = @ptrCast(@alignCast(raw));
    const dist_out: [*]f32 = dist_in + w * h;
    for (0..h) |y| {
        for (0..w) |x| {
            var inside = false;
            if (x >= pad and x < pad + bw and y >= pad and y < pad + bh) {
                inside = pixels[(y - pad) * stride + (x - pad)] >= 128;
            }
            dist_in[y * w + x] = if (inside) 0 else inf;
            dist_out[y * w + x] = if (inside) inf else 0;
        }
    }
    const max_dim = @max(w, h);
    const scratch = c.malloc((max_dim * 3 + 1) * @sizeOf(f32) + max_dim * @sizeOf(i32)) orelse {
        canvasBudgetSub(sdf_bytes);
        c.free(raw);
        return null;
    };
    defer {
        canvasBudgetSub((max_dim * 3 + 1) * @sizeOf(f32) + max_dim * @sizeOf(i32));
        c.free(scratch);
    }
    const fbuf: [*]f32 = @ptrCast(@alignCast(scratch));
    const dbuf: [*]f32 = fbuf + max_dim;
    const zbuf: [*]f32 = dbuf + max_dim;
    const vbuf: [*]i32 = @ptrCast(@alignCast(zbuf + max_dim + 1));
    for ([2][*]f32{ dist_in, dist_out }) |grid| {
        for (0..w) |x| {
            for (0..h) |y| fbuf[y] = grid[y * w + x];
            canvasEdt1d(fbuf, dbuf, h, vbuf, zbuf);
            for (0..h) |y| grid[y * w + x] = dbuf[y];
        }
        for (0..h) |y| {
            for (0..w) |x| fbuf[x] = grid[y * w + x];
            canvasEdt1d(fbuf, dbuf, w, vbuf, zbuf);
            for (0..w) |x| grid[y * w + x] = dbuf[x];
        }
    }
    for (0..h) |y| {
        for (0..w) |x| {
            const i = y * w + x;
            const raw_sd = @sqrt(@min(dist_in[i], inf)) - @sqrt(@min(dist_out[i], inf));
            var sd: f32 = if (raw_sd > 0) raw_sd - 0.5 else raw_sd + 0.5;
            if (x >= pad and x < pad + bw and y >= pad and y < pad + bh) {
                const cov: f32 = @as(f32, @floatFromInt(pixels[(y - pad) * stride + (x - pad)])) / 255.0;
                const mag = if (sd < 0) -sd else sd;
                if (cov > 0 and cov < 1 and mag < 1.0) {
                    const sub = if (cov >= 0.5) cov - 0.5 else 0.5 - cov;
                    sd = if (sd < 0) -sub else sub;
                }
            }
            dist_in[i] = sd;
        }
    }
    return dist_in;
}
fn canvasGlyphStrokeSdfCoverage(sdf: [*]const f32, bm: *const CanvasGlyphBitmap, pad: usize, fx: f32, fy: f32, radius: f32) f32 {
    const gw: usize = @as(usize, @intCast(bm.width)) + pad * 2;
    const gh: usize = @as(usize, @intCast(bm.height)) + pad * 2;
    const w: f32 = @floatFromInt(gw);
    const h: f32 = @floatFromInt(gh);
    const u = fx - 0.5 + @as(f32, @floatFromInt(pad));
    const v = fy - 0.5 + @as(f32, @floatFromInt(pad));
    const cu = clampf(u, 0, w - 1);
    const cvv = clampf(v, 0, h - 1);
    const x0: usize = @intFromFloat(floorf(cu));
    const y0: usize = @intFromFloat(floorf(cvv));
    const x1 = @min(x0 + 1, gw - 1);
    const y1 = @min(y0 + 1, gh - 1);
    const tx = cu - @as(f32, @floatFromInt(x0));
    const ty = cvv - @as(f32, @floatFromInt(y0));
    const top = sdf[y0 * gw + x0] * (1 - tx) + sdf[y0 * gw + x1] * tx;
    const bottom = sdf[y1 * gw + x0] * (1 - tx) + sdf[y1 * gw + x1] * tx;
    var sd = top * (1 - ty) + bottom * ty;
    const dx_out = @max(@max(-u, u - (w - 1)), 0);
    const dy_out = @max(@max(-v, v - (h - 1)), 0);
    if (dx_out > 0 or dy_out > 0) sd += @sqrt(dx_out * dx_out + dy_out * dy_out);
    const ad = if (sd < 0) -sd else sd;
    return clampf(radius - ad + 0.5, 0, 1);
}
fn isBidiControl(cp: u32) bool {
    return cp == 0x00AD or cp == 0x061C or cp == 0x180E or cp == 0x200B or cp == 0x200C or cp == 0x200D or cp == 0x200E or cp == 0x200F or (cp >= 0x202A and cp <= 0x202E) or cp == 0x2060 or (cp >= 0x2061 and cp <= 0x2069) or cp == 0xFEFF;
}
fn canvasTextFont(cv: *Canvas, text: [*:0]const u8, x: f32, y: f32, paint: *const Paint, stroke_mode: bool) bool {
    if (canvas_font_chain == null and canvas_font_chain_count == 0) return false;
    const rasterize = canvas_font_rasterize orelse return false;
    const st = &cv.state;
    if (stroke_mode and st.dash_len > 0) return false;
    if (st.shadow_blur != 0 or st.shadow_offset_x != 0 or st.shadow_offset_y != 0 or st.shadow_color != 0) return false;
    if (st.filter_blur != 0 or st.filter_brightness != 1 or st.filter_contrast != 1 or st.filter_grayscale != 0 or st.filter_sepia != 0 or st.filter_invert != 0 or st.filter_opacity != 1 or st.filter_saturate != 1 or st.filter_hue != 0) return false;
    if (st.filter_shadow_blur != 0 or st.filter_shadow_x != 0 or st.filter_shadow_y != 0 or st.filter_shadow_color != 0) return false;
    if (!(st.font_size > 0) or st.font_size > 1048576) return false;
    if (stroke_mode and !(st.line_width > 0)) return false;
    var inv: [6]f32 = undefined;
    if (!invert(st.m, &inv)) return false;
    const sx = @sqrt(st.m[0] * st.m[0] + st.m[1] * st.m[1]);
    const sy = @sqrt(st.m[2] * st.m[2] + st.m[3] * st.m[3]);
    const scale = @max(sx, sy);
    if (!(scale > 0) or scale > 1048576) return false;
    var clusters: [1024]Cluster = @splat(.{});
    const n = shapeText(text, &clusters, 1024);
    var advances: [1024]f32 = @splat(0);
    var width: f32 = 0;
    for (0..n) |i| {
        const adv = if (isBidiControl(clusters[i].cp)) 0 else if (canvasSelectFontChainFor(cv, clusters[i].cp)) |chain| canvasFontAdvance(cv, chain, clusters[i].cp) orelse clusters[i].adv_em * st.font_size else clusters[i].adv_em * st.font_size;
        advances[i] = adv;
        width += adv + st.letter_spacing;
        if (clusters[i].cp == ' ') width += st.word_spacing;
    }
    if (n > 0) width -= st.letter_spacing;
    const rtl = st.direction == 2;
    var ox = x;
    if (st.text_align == 1) ox -= width * 0.5;
    if (st.text_align == 2) ox -= width;
    if ((st.text_align == 0 or st.text_align == 3) and rtl) ox -= width;
    if (st.text_align == 4 and !rtl) ox -= width;
    const size = st.font_size;
    var baseline = y;
    if (st.text_baseline == 1) baseline = y + size * 0.8;
    if (st.text_baseline == 2) baseline = y + size * 0.4;
    if (st.text_baseline == 3) baseline = y - size * 0.2;
    if (st.text_baseline == 5) baseline = y - size * 0.6;
    const solid_col = unpack(paint.color);
    const raster_size = size * scale;
    const stroke_radius = st.line_width * 0.5 * scale;
    const pad: f32 = (if (stroke_mode) st.line_width * 0.5 else 0) + 1.5 / scale;
    var order: [1024]usize = @splat(0);
    bidiVisualOrder(&clusters, n, if (rtl) 1 else 0, &order);
    var cum: f32 = 0;
    for (0..n) |vi| {
        const i = order[vi];
        const adv = advances[i];
        const origin_x = ox + cum;
        for (0..clusters[i].mark_len + 1) |mi| {
            const cp = if (mi == 0) clusters[i].cp else clusters[i].marks[mi - 1];
            if (isBidiControl(cp)) continue;
            const chain = canvasSelectFontChainFor(cv, cp) orelse continue;
            var bm = CanvasGlyphBitmap{ .width = 0, .height = 0, .left = 0, .top = 0, .stride = 0, .advance_x = 0, .advance_y = 0, .pixels = null };
            if (rasterize(chain, cp, raster_size, 0, &bm) != 0) continue;
            const sdf_pad: usize = @intFromFloat(clampf(@ceil(stroke_radius) + 2, 2, 64));
            const glyph_sdf: ?[*]f32 = if (stroke_mode and bm.pixels != null and bm.width > 0 and bm.height > 0) canvasGlyphSdf(&bm, sdf_pad) else null;
            defer if (glyph_sdf) |sdf_ptr| {
                const sdf_w: usize = @as(usize, @intCast(bm.width)) + sdf_pad * 2;
                const sdf_h: usize = @as(usize, @intCast(bm.height)) + sdf_pad * 2;
                canvasBudgetSub(sdf_w * sdf_h * @sizeOf(f32) * 2);
                c.free(@ptrCast(sdf_ptr));
            };
            if (bm.pixels != null and bm.width > 0 and bm.height > 0) {
                const ux0 = origin_x + @as(f32, @floatFromInt(bm.left)) / scale - pad;
                const uy0 = baseline - @as(f32, @floatFromInt(bm.top)) / scale - pad;
                const ux1 = origin_x + @as(f32, @floatFromInt(@as(i64, bm.left) + bm.width)) / scale + pad;
                const uy1 = baseline + @as(f32, @floatFromInt(@as(i64, bm.height) - bm.top)) / scale + pad;
                const corners = [4]Pt{ xform(st.m, ux0, uy0), xform(st.m, ux1, uy0), xform(st.m, ux0, uy1), xform(st.m, ux1, uy1) };
                var min_x = corners[0].x;
                var max_x = corners[0].x;
                var min_y = corners[0].y;
                var max_y = corners[0].y;
                for (corners[1..]) |cpt| {
                    min_x = @min(min_x, cpt.x);
                    max_x = @max(max_x, cpt.x);
                    min_y = @min(min_y, cpt.y);
                    max_y = @max(max_y, cpt.y);
                }
                const dx0: c_int = @intCast(@max(@as(i64, 0), floorClampI64(min_x, -16777216, 16777216)));
                const dy0: c_int = @intCast(@max(@as(i64, 0), floorClampI64(min_y, -16777216, 16777216)));
                const dx1: c_int = @intCast(@min(@as(i64, cv.w - 1), floorClampI64(@ceil(max_x), -16777216, 16777216)));
                const dy1: c_int = @intCast(@min(@as(i64, cv.h - 1), floorClampI64(@ceil(max_y), -16777216, 16777216)));
                var dyy = dy0;
                while (dyy <= dy1) : (dyy += 1) {
                    var dxx = dx0;
                    while (dxx <= dx1) : (dxx += 1) {
                        const up = xform(inv, @as(f32, @floatFromInt(dxx)) + 0.5, @as(f32, @floatFromInt(dyy)) + 0.5);
                        const fx = (up.x - origin_x) * scale - @as(f32, @floatFromInt(bm.left));
                        const fy = (up.y - baseline) * scale + @as(f32, @floatFromInt(bm.top));
                        const cov = if (glyph_sdf) |sdf_ptr| canvasGlyphStrokeSdfCoverage(sdf_ptr, &bm, sdf_pad, fx, fy, stroke_radius) else if (stroke_mode) canvasGlyphStrokeCoverage(&bm, fx, fy, stroke_radius) else canvasGlyphCoverage(&bm, fx, fy);
                        if (cov <= 0) continue;
                        const col = if (paint.kind == 0) solid_col else samplePaint(paint, up.x, up.y);
                        compositePixel(cv, dxx, dyy, col, cov);
                    }
                }
            }
            if (canvas_font_bitmap_free) |free_fn| free_fn(&bm);
        }
        cum += adv + st.letter_spacing;
        if (clusters[i].cp == ' ') cum += st.word_spacing;
    }
    return true;
}
export fn if_canvas_fill_text(cv: ?*Canvas, text: ?[*:0]const u8, x: f32, y: f32) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const t = text orelse return abi.ERR_INVALID;
    if (canvasTextFont(v, t, x, y, &v.state.fill, false)) return abi.OK;
    var p = Path{};
    defer freePath(&p);
    textPath(v, t, x, y, &p);
    fillPathInternal(v, &p, &v.state.fill, 0);
    return abi.OK;
}
export fn if_canvas_stroke_text(cv: ?*Canvas, text: ?[*:0]const u8, x: f32, y: f32) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const t = text orelse return abi.ERR_INVALID;
    if (canvasTextFont(v, t, x, y, &v.state.stroke, true)) return abi.OK;
    var p = Path{};
    defer freePath(&p);
    textPath(v, t, x, y, &p);
    strokePathInternal(v, &p, &v.state.stroke);
    return abi.OK;
}
export fn if_canvas_measure_text(cv: ?*const Canvas, text: ?[*:0]const u8) callconv(.c) f32 {
    const v = cv orelse return 0;
    if (!v.alive) return 0;
    const t = text orelse return 0;
    if (canvas_font_chain != null or canvas_font_chain_count > 0) {
        var probe: [1024]Cluster = @splat(.{});
        const probe_n = shapeText(t, &probe, 1024);
        var has_control = canvasFamilyHasRanges(v);
        for (0..probe_n) |i| {
            if (isBidiControl(probe[i].cp)) has_control = true;
        }
        if (has_control) {
            var w: f32 = 0;
            for (0..probe_n) |i| {
                if (!isBidiControl(probe[i].cp)) {
                    w += if (canvasSelectFontChainFor(v, probe[i].cp)) |chain| canvasFontAdvance(v, chain, probe[i].cp) orelse probe[i].adv_em * v.state.font_size else probe[i].adv_em * v.state.font_size;
                }
                if (probe[i].cp == ' ') w += v.state.word_spacing;
            }
            if (probe_n > 0) w += v.state.letter_spacing * @as(f32, @floatFromInt(probe_n - 1));
            return w;
        }
        if (canvas_font_measure) |measure| {
            const chain = canvasSelectFontChain(v) orelse return shapedWidth(v, t);
            var len: usize = 0;
            while (t[len] != 0) len += 1;
            var w: f32 = 0;
            if (measure(chain, t, len, v.state.font_size, &w) == 0 and w >= 0) {
                var clusters: [1024]Cluster = @splat(.{});
                const n = shapeText(t, &clusters, 1024);
                if (n > 0) w += v.state.letter_spacing * @as(f32, @floatFromInt(n - 1));
                for (0..n) |i| {
                    if (clusters[i].cp == ' ') w += v.state.word_spacing;
                }
                return w;
            }
        }
    }
    return shapedWidth(v, t);
}
export fn if_canvas_shape_text(cv: ?*const Canvas, text: ?[*:0]const u8, advances: ?[*]f32, forms: ?[*]u8, cap: usize) callconv(.c) usize {
    const v = cv orelse return 0;
    if (!v.alive) return 0;
    const t = text orelse return 0;
    var clusters: [1024]Cluster = @splat(.{});
    const n = shapeText(t, &clusters, 1024);
    const m = if (n < cap) n else cap;
    if (advances) |a| {
        for (0..m) |i| a[i] = clusters[i].adv_em * v.state.font_size;
    }
    if (forms) |f| {
        for (0..m) |i| f[i] = clusters[i].form;
    }
    return n;
}
export fn if_canvas_bidi_visual_order(text: ?[*:0]const u8, base_direction: c_int, out_indices: ?[*]usize, cap: usize) callconv(.c) usize {
    const t = text orelse return 0;
    var clusters: [1024]Cluster = @splat(.{});
    const n = shapeText(t, &clusters, 1024);
    var base_level: u8 = 0;
    if (base_direction == 1) {
        base_level = 1;
    } else if (base_direction == 2) {
        base_level = bidiIsolateDirection(&clusters, n, 0, false);
    }
    var order: [1024]usize = @splat(0);
    bidiVisualOrder(&clusters, n, base_level, &order);
    if (out_indices) |out| {
        const m = @min(n, cap);
        for (0..m) |i| out[i] = order[i];
    }
    return n;
}
export fn if_gradient_linear(x0: f32, y0: f32, x1: f32, y1: f32) callconv(.c) ?*Gradient {
    if (!finite(x0) or !finite(y0) or !finite(x1) or !finite(y1)) return null;
    if (!canvasBudgetAdd(@sizeOf(Gradient))) return null;
    const g = abi.create(Gradient) orelse {
        canvasBudgetSub(@sizeOf(Gradient));
        return null;
    };
    g.* = .{ .alive = true, .refs = 1 };
    g.radial = false;
    g.x0 = x0;
    g.y0 = y0;
    g.x1 = x1;
    g.y1 = y1;
    return g;
}
export fn if_gradient_radial(x0: f32, y0: f32, r0: f32, x1: f32, y1: f32, r1: f32) callconv(.c) ?*Gradient {
    if (r0 < 0 or r1 < 0 or !finite(x0) or !finite(y0) or !finite(r0) or !finite(x1) or !finite(y1) or !finite(r1)) return null;
    if (!canvasBudgetAdd(@sizeOf(Gradient))) return null;
    const g = abi.create(Gradient) orelse {
        canvasBudgetSub(@sizeOf(Gradient));
        return null;
    };
    g.* = .{ .alive = true, .refs = 1 };
    g.radial = true;
    g.x0 = x0;
    g.y0 = y0;
    g.r0 = r0;
    g.x1 = x1;
    g.y1 = y1;
    g.r1 = r1;
    return g;
}
export fn if_gradient_add_stop(g: ?*Gradient, offset: f32, rgba: u32) callconv(.c) c_int {
    const gr = g orelse return abi.ERR_INVALID;
    if (!gr.alive) return abi.ERR_INVALID;
    if (!finite(offset) or offset < 0 or offset > 1) return abi.ERR_INVALID;
    if (!ensureCapBudgeted(Stop, &gr.stops, gr.len, &gr.cap, 65536)) return abi.ERR_OOM;
    const stops = gr.stops orelse return abi.ERR_OOM;
    const keep_sorted = gr.sorted and (gr.len == 0 or offset >= stops[gr.len - 1].offset);
    stops[gr.len] = .{ .offset = offset, .color = rgba, .seq = @intCast(gr.len) };
    gr.len += 1;
    gr.sorted = keep_sorted;
    return abi.OK;
}
export fn if_gradient_destroy(g: ?*Gradient) callconv(.c) void {
    const gr = g orelse return;
    if (!gr.alive) return;
    gr.alive = false;
    freeGradient(gr);
}
export fn if_pattern_new(pixels: ?[*]const u32, w: c_int, h: c_int, repeat: c_int) callconv(.c) ?*Pattern {
    const src = pixels orelse return null;
    if (w <= 0 or h <= 0 or w > 16384 or h > 16384) return null;
    if (@as(i64, w) * @as(i64, h) > 33554432) return null;
    const n = @as(usize, @intCast(w)) * @as(usize, @intCast(h));
    if (!canvasBudgetAdd(n * @sizeOf(u32) + @sizeOf(Pattern))) return null;
    const p = abi.create(Pattern) orelse {
        canvasBudgetSub(n * @sizeOf(u32) + @sizeOf(Pattern));
        return null;
    };
    p.* = .{ .alive = true, .refs = 1 };
    p.w = w;
    p.h = h;
    p.repeat = if (repeat >= 0 and repeat <= 3) repeat else 1;
    const raw = c.malloc(n * @sizeOf(u32)) orelse {
        canvasBudgetSub(n * @sizeOf(u32) + @sizeOf(Pattern));
        abi.destroy(p);
        return null;
    };
    p.pixels = @ptrCast(@alignCast(raw));
    _ = c.memcpy(@ptrCast(p.pixels), @ptrCast(src), n * @sizeOf(u32));
    return p;
}
export fn if_pattern_destroy(p: ?*Pattern) callconv(.c) void {
    const pt = p orelse return;
    if (!pt.alive) return;
    pt.alive = false;
    freePattern(pt);
}
fn sampleImage(pixels: [*]const u32, sw: c_int, sh: c_int, fx_in: f32, fy_in: f32) [4]f32 {
    if (sw <= 0 or sh <= 0) return .{ 0, 0, 0, 0 };
    const fx = clampf(fx_in, 0, @floatFromInt(sw));
    const fy = clampf(fy_in, 0, @floatFromInt(sh));
    const x0f = floorf(fx - 0.5);
    const y0f = floorf(fy - 0.5);
    const tx = fx - 0.5 - x0f;
    const ty = fy - 0.5 - y0f;
    var out = [4]f32{ 0, 0, 0, 0 };
    for (0..2) |j| {
        for (0..2) |i| {
            var ix: i64 = @as(i64, @intFromFloat(x0f)) + @as(i64, @intCast(i));
            var iy: i64 = @as(i64, @intFromFloat(y0f)) + @as(i64, @intCast(j));
            if (ix < 0) ix = 0;
            if (iy < 0) iy = 0;
            if (ix >= sw) ix = sw - 1;
            if (iy >= sh) iy = sh - 1;
            const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
            const col = unpack(pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(sw)) + @as(usize, @intCast(ix))]);
            for (0..3) |k| out[k] += col[k] * col[3] * wgt;
            out[3] += col[3] * wgt;
        }
    }
    if (out[3] > 0) {
        for (0..3) |k| out[k] /= out[3];
    }
    return out;
}
const div_recip40: [256]u64 = blk: {
    var t: [256]u64 = @splat(0);
    for (1..256) |i| t[i] = ((@as(u64, 1) << 40) + i - 1) / i;
    break :blk t;
};
fn divByU8(num: u64, den: u64) u64 {
    if (den <= 1) return num;
    return (num * div_recip40[@intCast(den)]) >> 40;
}
export fn if_canvas_draw_image(cv: ?*Canvas, pixels: ?[*]const u32, sw: c_int, sh: c_int, sx: f32, sy: f32, sww: f32, shh: f32, dx: f32, dy: f32, dw: f32, dh: f32) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    if (pixels != null and v.pixels != null and pixels.? == v.pixels.? and v.w > 0 and v.h > 0 and @as(i64, sw) * @as(i64, sh) <= @as(i64, v.w) * @as(i64, v.h) and sw > 0 and sh > 0 and sw <= 16384 and sh <= 16384 and @as(i64, sw) * @as(i64, sh) <= 33554432) {
        const snap_n = @as(usize, @intCast(sw)) * @as(usize, @intCast(sh));
        if (!canvasBudgetAdd(snap_n * @sizeOf(u32))) return abi.ERR_OOM;
        const snap_raw = c.malloc(snap_n * @sizeOf(u32)) orelse {
            canvasBudgetSub(snap_n * @sizeOf(u32));
            return abi.ERR_OOM;
        };
        defer {
            canvasBudgetSub(snap_n * @sizeOf(u32));
            c.free(snap_raw);
        }
        _ = c.memcpy(snap_raw, @ptrCast(pixels.?), snap_n * @sizeOf(u32));
        return if_canvas_draw_image(cv, @ptrCast(@alignCast(snap_raw)), sw, sh, sx, sy, sww, shh, dx, dy, dw, dh);
    }
    if (!v.capturing and hasEffects(v)) {
        if (beginCapture(v)) |before| {
            const rc = if_canvas_draw_image(cv, pixels, sw, sh, sx, sy, sww, shh, dx, dy, dw, dh);
            endCapture(v, before);
            return rc;
        }
        v.draw_error = abi.ERR_OOM;
    }
    const src = pixels orelse return abi.ERR_INVALID;
    if (sw <= 0 or sh <= 0 or sw > 16384 or sh > 16384 or dw == 0 or dh == 0 or sww == 0 or shh == 0) return abi.ERR_INVALID;
    if (!finite(sx) or !finite(sy) or !finite(sww) or !finite(shh) or !finite(dx) or !finite(dy) or !finite(dw) or !finite(dh)) return abi.ERR_INVALID;
    if (absf(sx) > 16777216 or absf(sy) > 16777216 or absf(dx) > 16777216 or absf(dy) > 16777216 or absf(dw) > 16777216 or absf(dh) > 16777216 or absf(sww) > 16777216 or absf(shh) > 16777216) return abi.ERR_INVALID;
    if (v.state.m[0] == 1 and v.state.m[1] == 0 and v.state.m[2] == 0 and v.state.m[3] == 1 and v.state.m[4] == 0 and v.state.m[5] == 0 and v.state.comp == 0 and v.state.alpha == 1 and v.state.clip == null and dw > 0 and dh > 0 and sww > 0 and shh > 0) {
        if (v.pixels) |dst_pixels| {
            if (dx == @floor(dx) and dy == @floor(dy) and sx == @floor(sx) and sy == @floor(sy) and dw == @floor(dw) and dh == @floor(dh) and sww == @floor(sww) and shh == @floor(shh)) {
                const idx0: i64 = @intFromFloat(dx);
                const idy0: i64 = @intFromFloat(dy);
                const idw: i64 = @intFromFloat(dw);
                const idh: i64 = @intFromFloat(dh);
                const isx: i64 = @intFromFloat(sx);
                const isy: i64 = @intFromFloat(sy);
                const isw: i64 = @intFromFloat(sww);
                const ish: i64 = @intFromFloat(shh);
                var yy2: i64 = @max(idy0, 0);
                const yy_end: i64 = @min(idy0 + idh, @as(i64, v.h));
                const xx_start: i64 = @max(idx0, 0);
                const xx_end: i64 = @min(idx0 + idw, @as(i64, v.w));
                if (xx_end <= xx_start or yy_end <= yy2) return abi.OK;
                const step_x: i64 = @divTrunc(isw << 16, idw);
                const step_y: i64 = @divTrunc(ish << 16, idh);
                const sw_i: i64 = sw;
                const sh_i: i64 = sh;
                const base_x_fp: i64 = (isx << 16) + @divTrunc(((xx_start - idx0) * 2 + 1) * step_x, 2) - 32768;
                var xx_lo = xx_start;
                var xx_hi = xx_end;
                if (step_x > 0) {
                    const px_start = base_x_fp + 32768;
                    if (px_start < 0) xx_lo = @min(xx_end, xx_start + @divTrunc(-px_start + step_x - 1, step_x));
                    const px_limit = sw_i << 16;
                    if (px_start >= px_limit) {
                        xx_hi = xx_start;
                    } else {
                        const room = @divTrunc(px_limit - 1 - px_start, step_x) + 1;
                        if (xx_start + room < xx_hi) xx_hi = xx_start + room;
                    }
                }
                if (step_x == 0 and (base_x_fp + 32768 < 0 or base_x_fp + 32768 >= (sw_i << 16))) xx_hi = xx_start;
                const nearest = !v.state.image_smoothing or (step_x == 65536 and step_y == 65536);
                while (yy2 < yy_end) : (yy2 += 1) {
                    const src_y_fp: i64 = (isy << 16) + @divTrunc(((yy2 - idy0) * 2 + 1) * step_y, 2) - 32768;
                    const py_fp = src_y_fp + 32768;
                    if (py_fp < 0 or py_fp >= (sh_i << 16)) continue;
                    var src_x_fp: i64 = base_x_fp + (xx_lo - xx_start) * step_x;
                    const dst_row = dst_pixels + @as(usize, @intCast(yy2)) * @as(usize, @intCast(v.w));
                    const sw_u: usize = @intCast(sw);
                    var iy0: i64 = src_y_fp >> 16;
                    const ty: u32 = @intCast((src_y_fp - (iy0 << 16)) >> 8);
                    iy0 = @max(0, @min(iy0, sh_i - 1));
                    const iy1: usize = @intCast(@min(iy0 + 1, sh_i - 1));
                    const row0 = src + @as(usize, @intCast(iy0)) * sw_u;
                    const row1 = src + iy1 * sw_u;
                    const wy0: u32 = 256 - ty;
                    const wy1: u32 = ty;
                    var last_ix0: i64 = -2;
                    var cc00: u32 = 0;
                    var cc10: u32 = 0;
                    var cc01: u32 = 0;
                    var cc11: u32 = 0;
                    var pa00: [3]u32 = @splat(0);
                    var pa10: [3]u32 = @splat(0);
                    var pa01: [3]u32 = @splat(0);
                    var pa11: [3]u32 = @splat(0);
                    var pa_valid = false;
                    var xx2 = xx_lo;
                    while (xx2 < xx_hi) : (xx2 += 1) {
                        defer src_x_fp += step_x;
                        var scol: u32 = 0;
                        if (nearest) {
                            const ix: usize = @intCast((src_x_fp + 32768) >> 16);
                            const iy: usize = @intCast(py_fp >> 16);
                            scol = src[iy * sw_u + ix];
                        } else {
                            const ix0_raw: i64 = src_x_fp >> 16;
                            const tx: u32 = @intCast((src_x_fp - (ix0_raw << 16)) >> 8);
                            const ix0: i64 = @max(0, @min(ix0_raw, sw_i - 1));
                            if (ix0 != last_ix0) {
                                last_ix0 = ix0;
                                const ix0_u: usize = @intCast(ix0);
                                const ix1: usize = @intCast(@min(ix0 + 1, sw_i - 1));
                                cc00 = row0[ix0_u];
                                cc10 = row0[ix1];
                                cc01 = row1[ix0_u];
                                cc11 = row1[ix1];
                                pa_valid = false;
                            }
                            const w00: u32 = (256 - tx) * wy0;
                            const w10: u32 = tx * wy0;
                            const w01: u32 = (256 - tx) * wy1;
                            const w11: u32 = tx * wy1;
                            if ((cc00 & cc10 & cc01 & cc11) & 0xFF == 0xFF) {
                                const r: u32 = ((((cc00 >> 24) & 0xFF) * w00 + ((cc10 >> 24) & 0xFF) * w10 + ((cc01 >> 24) & 0xFF) * w01 + ((cc11 >> 24) & 0xFF) * w11) + 32768) >> 16;
                                const g: u32 = ((((cc00 >> 16) & 0xFF) * w00 + ((cc10 >> 16) & 0xFF) * w10 + ((cc01 >> 16) & 0xFF) * w01 + ((cc11 >> 16) & 0xFF) * w11) + 32768) >> 16;
                                const b: u32 = ((((cc00 >> 8) & 0xFF) * w00 + ((cc10 >> 8) & 0xFF) * w10 + ((cc01 >> 8) & 0xFF) * w01 + ((cc11 >> 8) & 0xFF) * w11) + 32768) >> 16;
                                scol = (r << 24) | (g << 16) | (b << 8) | 0xFF;
                            } else {
                                if (!pa_valid) {
                                    pa_valid = true;
                                    for (0..3) |k| {
                                        const shamt: u5 = @intCast(24 - k * 8);
                                        pa00[k] = ((cc00 >> shamt) & 0xFF) * (cc00 & 0xFF);
                                        pa10[k] = ((cc10 >> shamt) & 0xFF) * (cc10 & 0xFF);
                                        pa01[k] = ((cc01 >> shamt) & 0xFF) * (cc01 & 0xFF);
                                        pa11[k] = ((cc11 >> shamt) & 0xFF) * (cc11 & 0xFF);
                                    }
                                }
                                const a00: u32 = cc00 & 0xFF;
                                const a10: u32 = cc10 & 0xFF;
                                const a01: u32 = cc01 & 0xFF;
                                const a11: u32 = cc11 & 0xFF;
                                const aa: u32 = ((a00 * w00 + a10 * w10 + a01 * w01 + a11 * w11) + 32768) >> 16;
                                if (aa == 0) continue;
                                var ch: [3]u32 = undefined;
                                const recip_aa = div_recip40[aa];
                                for (0..3) |k| {
                                    const pr: u32 = ((pa00[k] *% w00 +% pa10[k] *% w10 +% pa01[k] *% w01 +% pa11[k] *% w11) +% 32768) >> 16;
                                    const num: u64 = pr + aa / 2;
                                    const q: u64 = if (aa == 1) num else (num * recip_aa) >> 40;
                                    ch[k] = @intCast(@min(q, 255));
                                }
                                scol = (ch[0] << 24) | (ch[1] << 16) | (ch[2] << 8) | aa;
                            }
                        }
                        const sa: u32 = scol & 0xFF;
                        if (sa == 0) continue;
                        const didx: usize = @intCast(xx2);
                        if (sa >= 255) {
                            dst_row[didx] = if (v.alpha_enabled) scol else scol | 0xFF;
                            continue;
                        }
                        const dcol = dst_row[didx];
                        const da: u32 = dcol & 0xFF;
                        const inv_sa: u32 = 255 - sa;
                        const oa: u32 = sa + @as(u32, @intCast(divByU8(@as(u64, da) * inv_sa + 127, 255)));
                        if (oa == 0) {
                            dst_row[didx] = 0;
                            continue;
                        }
                        var out_ch: [3]u32 = undefined;
                        const recip_oa = div_recip40[oa];
                        const recip_255 = div_recip40[255];
                        for (0..3) |k| {
                            const shamt: u5 = @intCast(24 - k * 8);
                            const sp: u64 = @as(u64, (scol >> shamt) & 0xFF) * sa;
                            const dpv: u64 = (@as(u64, (dcol >> shamt) & 0xFF) * da * inv_sa * recip_255) >> 40;
                            const num: u64 = sp + dpv + oa / 2;
                            const q: u64 = if (oa == 1) num else (num * recip_oa) >> 40;
                            out_ch[k] = @intCast(@min(q, 255));
                        }
                        const out_a: u32 = if (v.alpha_enabled) oa else 255;
                        dst_row[didx] = (out_ch[0] << 24) | (out_ch[1] << 16) | (out_ch[2] << 8) | out_a;
                    }
                }
                bumpCanvasVersion();
                return abi.OK;
            }
            var fx0: i64 = @intFromFloat(@floor(dx));
            var fy0: i64 = @intFromFloat(@floor(dy));
            var fx1: i64 = @intFromFloat(@ceil(dx + dw));
            var fy1: i64 = @intFromFloat(@ceil(dy + dh));
            fx0 = @max(fx0, 0);
            fy0 = @max(fy0, 0);
            fx1 = @min(fx1, @as(i64, v.w));
            fy1 = @min(fy1, @as(i64, v.h));
            var yy = fy0;
            while (yy < fy1) : (yy += 1) {
                const fv = (@as(f32, @floatFromInt(yy)) + 0.5 - dy) / dh;
                if (fv < 0 or fv >= 1) continue;
                const py = sy + fv * shh;
                var xx = fx0;
                while (xx < fx1) : (xx += 1) {
                    const fu = (@as(f32, @floatFromInt(xx)) + 0.5 - dx) / dw;
                    if (fu < 0 or fu >= 1) continue;
                    const px = sx + fu * sww;
                    const idx = @as(usize, @intCast(yy)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(xx));
                    if (px < 0 or px >= @as(f32, @floatFromInt(sw)) or py < 0 or py >= @as(f32, @floatFromInt(sh))) continue;
                    var scol: [4]f32 = undefined;
                    if (v.state.image_smoothing) {
                        scol = sampleImage(src, sw, sh, px, py);
                    } else {
                        const ix: i64 = @intFromFloat(floorf(px));
                        const iy: i64 = @intFromFloat(floorf(py));
                        scol = unpack(src[@as(usize, @intCast(iy)) * @as(usize, @intCast(sw)) + @as(usize, @intCast(ix))]);
                    }
                    const sa = clampf(scol[3], 0, 1);
                    if (sa <= 0) continue;
                    if (sa >= 1) {
                        storePixel(v, dst_pixels, idx, scol);
                        continue;
                    }
                    const dcol = unpack(dst_pixels[idx]);
                    const da = dcol[3];
                    const oa = sa + da - sa * da;
                    if (oa <= 0) {
                        storePixel(v, dst_pixels, idx, .{ 0, 0, 0, 0 });
                        continue;
                    }
                    var out: [4]f32 = undefined;
                    for (0..3) |k| out[k] = (scol[k] * sa + dcol[k] * da * (1.0 - sa)) / oa;
                    out[3] = oa;
                    storePixel(v, dst_pixels, idx, out);
                }
            }
            return abi.OK;
        }
    }
    var inv: [6]f32 = undefined;
    if (!invert(v.state.m, &inv)) return abi.OK;
    const corners = [4]Pt{
        xform(v.state.m, dx, dy),
        xform(v.state.m, dx + dw, dy),
        xform(v.state.m, dx + dw, dy + dh),
        xform(v.state.m, dx, dy + dh),
    };
    var minx: f32 = corners[0].x;
    var miny: f32 = corners[0].y;
    var maxx: f32 = corners[0].x;
    var maxy: f32 = corners[0].y;
    for (corners) |pt| {
        if (pt.x < minx) minx = pt.x;
        if (pt.y < miny) miny = pt.y;
        if (pt.x > maxx) maxx = pt.x;
        if (pt.y > maxy) maxy = pt.y;
    }
    var x0: c_int = floorClampCInt(minx, -32768, 32768);
    var y0: c_int = floorClampCInt(miny, -32768, 32768);
    var x1: c_int = floorClampCInt(maxx, -32768, 32767) + 1;
    var y1: c_int = floorClampCInt(maxy, -32768, 32767) + 1;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > v.w) x1 = v.w;
    if (y1 > v.h) y1 = v.h;
    var y = y0;
    while (y < y1) : (y += 1) {
        var x = x0;
        while (x < x1) : (x += 1) {
            const u = xform(inv, @as(f32, @floatFromInt(x)) + 0.5, @as(f32, @floatFromInt(y)) + 0.5);
            const fu = (u.x - dx) / dw;
            const fv = (u.y - dy) / dh;
            if (fu < 0 or fu >= 1 or fv < 0 or fv >= 1) continue;
            const px = sx + fu * sww;
            const py = sy + fv * shh;
            if (px < 0 or px >= @as(f32, @floatFromInt(sw)) or py < 0 or py >= @as(f32, @floatFromInt(sh))) {
                compositePixel(v, x, y, .{ 0, 0, 0, 0 }, 1);
                continue;
            }
            if (v.state.image_smoothing) {
                compositePixel(v, x, y, sampleImage(src, sw, sh, px, py), 1);
            } else {
                const ix: i64 = @intFromFloat(floorf(px));
                const iy: i64 = @intFromFloat(floorf(py));
                compositePixel(v, x, y, unpack(src[@as(usize, @intCast(iy)) * @as(usize, @intCast(sw)) + @as(usize, @intCast(ix))]), 1);
            }
        }
    }
    if (compErasesOutside(v.state.comp) and !v.capturing) {
        var yy: c_int = 0;
        while (yy < v.h) : (yy += 1) {
            var xx: c_int = 0;
            while (xx < v.w) : (xx += 1) {
                if (xx >= x0 and xx < x1 and yy >= y0 and yy < y1) continue;
                compositePixel(v, xx, yy, .{ 0, 0, 0, 0 }, 0);
            }
        }
    }
    return abi.OK;
}
export fn if_canvas_get_image_data(cv: ?*Canvas, x: c_int, y: c_int, w: c_int, h: c_int, out: ?*?[*]u8) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (w == 0 or h == 0) return abi.ERR_INVALID;
    var gx: i64 = x;
    var gy: i64 = y;
    var gw: i64 = w;
    var gh: i64 = h;
    if (gw < 0) {
        gx += gw;
        gw = -gw;
    }
    if (gh < 0) {
        gy += gh;
        gh = -gh;
    }
    if (gw > 16384 or gh > 16384 or gw * gh > 33554432) return abi.ERR_INVALID;
    const pixels = v.pixels orelse return abi.ERR_INVALID;
    const n = @as(usize, @intCast(gw)) * @as(usize, @intCast(gh)) * 4;
    if (!canvasBudgetAdd(n)) return abi.ERR_OOM;
    const raw = c.calloc(n, 1) orelse {
        canvasBudgetSub(n);
        return abi.ERR_OOM;
    };
    if (!canvasBufRegisterCounted(raw, n)) {
        canvasBudgetSub(n);
        c.free(raw);
        return abi.ERR_OOM;
    }
    const data: [*]u8 = @ptrCast(raw);
    const x0: i64 = @max(gx, 0);
    const y0: i64 = @max(gy, 0);
    const x1: i64 = @min(gx + gw, @as(i64, v.w));
    const y1: i64 = @min(gy + gh, @as(i64, v.h));
    var sy2 = y0;
    while (sy2 < y1) : (sy2 += 1) {
        var sx2 = x0;
        while (sx2 < x1) : (sx2 += 1) {
            const col = pixels[@as(usize, @intCast(sy2)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(sx2))];
            const idx = (@as(usize, @intCast(sy2 - gy)) * @as(usize, @intCast(gw)) + @as(usize, @intCast(sx2 - gx))) * 4;
            data[idx] = @truncate((col >> 24) & 0xFF);
            data[idx + 1] = @truncate((col >> 16) & 0xFF);
            data[idx + 2] = @truncate((col >> 8) & 0xFF);
            data[idx + 3] = if (v.alpha_enabled) @truncate(col & 0xFF) else 0xFF;
        }
    }
    o.* = data;
    return abi.OK;
}
export fn if_canvas_put_image_data_dirty(cv: ?*Canvas, data: ?[*]const u8, w: c_int, h: c_int, dx: c_int, dy: c_int, dirty_x: c_int, dirty_y: c_int, dirty_w: c_int, dirty_h: c_int) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const src_in = data orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 16384 or h > 16384) return abi.ERR_INVALID;
    if (@as(i64, w) * @as(i64, h) > 33554432) return abi.ERR_INVALID;
    const pixels = v.pixels orelse return abi.ERR_INVALID;
    var snap_raw: ?*anyopaque = null;
    var snap_bytes: usize = 0;
    defer {
        if (snap_raw) |raw| {
            canvasBudgetSub(snap_bytes);
            c.free(raw);
        }
    }
    var src = src_in;
    if (@as([*]const u8, @ptrCast(pixels)) == src_in and v.w > 0 and v.h > 0 and @as(i64, w) * @as(i64, h) <= @as(i64, v.w) * @as(i64, v.h)) {
        snap_bytes = @as(usize, @intCast(w)) * @as(usize, @intCast(h)) * 4;
        if (!canvasBudgetAdd(snap_bytes)) return abi.ERR_OOM;
        snap_raw = c.malloc(snap_bytes) orelse {
            canvasBudgetSub(snap_bytes);
            snap_bytes = 0;
            return abi.ERR_OOM;
        };
        _ = c.memcpy(snap_raw.?, @ptrCast(src_in), snap_bytes);
        src = @ptrCast(snap_raw.?);
    }
    var ddx: i64 = dirty_x;
    var ddy: i64 = dirty_y;
    var ddw: i64 = dirty_w;
    var ddh: i64 = dirty_h;
    if (ddw < 0) {
        ddx += ddw;
        ddw = -ddw;
    }
    if (ddh < 0) {
        ddy += ddh;
        ddh = -ddh;
    }
    const sx0: i64 = @max(@max(ddx, 0), -@as(i64, dx));
    const sy0: i64 = @max(@max(ddy, 0), -@as(i64, dy));
    const sx1: i64 = @min(@min(ddx + ddw, @as(i64, w)), @as(i64, v.w) - @as(i64, dx));
    const sy1: i64 = @min(@min(ddy + ddh, @as(i64, h)), @as(i64, v.h) - @as(i64, dy));
    var yy = sy0;
    while (yy < sy1) : (yy += 1) {
        var xx = sx0;
        while (xx < sx1) : (xx += 1) {
            const idx = (@as(usize, @intCast(yy)) * @as(usize, @intCast(w)) + @as(usize, @intCast(xx))) * 4;
            const tx: usize = @intCast(@as(i64, dx) + xx);
            const ty: usize = @intCast(@as(i64, dy) + yy);
            pixels[ty * @as(usize, @intCast(v.w)) + tx] =
                (@as(u32, src[idx]) << 24) | (@as(u32, src[idx + 1]) << 16) | (@as(u32, src[idx + 2]) << 8) | (if (v.alpha_enabled) @as(u32, src[idx + 3]) else 0xFF);
        }
    }
    bumpCanvasVersion();
    return abi.OK;
}
export fn if_canvas_put_image_data(cv: ?*Canvas, data: ?[*]const u8, w: c_int, h: c_int, dx: c_int, dy: c_int) callconv(.c) c_int {
    return if_canvas_put_image_data_dirty(cv, data, w, h, dx, dy, 0, 0, w, h);
}
export fn if_canvas_free_buffer(p: ?*anyopaque) callconv(.c) void {
    const ptr = p orelse return;
    if (canvasBufUnregister(ptr)) c.free(ptr);
}
export fn if_canvas_set_shadow(cv: ?*Canvas, color: u32, blur: f32, offset_x: f32, offset_y: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.state.shadow_color = color;
    v.state.shadow_blur = if (finite(blur) and blur > 0) blur else 0;
    v.state.shadow_offset_x = if (finite(offset_x)) offset_x else 0;
    v.state.shadow_offset_y = if (finite(offset_y)) offset_y else 0;
}
export fn if_canvas_set_filter_values(cv: ?*Canvas, blur: f32, brightness: f32, contrast: f32, grayscale: f32, sepia: f32, invert_amt: f32, opacity: f32, saturate: f32, hue_deg: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.state.filter_blur = if (finite(blur) and blur > 0) blur else 0;
    v.state.filter_brightness = if (finite(brightness)) brightness else 1;
    v.state.filter_contrast = if (finite(contrast)) contrast else 1;
    v.state.filter_grayscale = if (finite(grayscale)) grayscale else 0;
    v.state.filter_sepia = if (finite(sepia)) sepia else 0;
    v.state.filter_invert = if (finite(invert_amt)) invert_amt else 0;
    v.state.filter_opacity = if (finite(opacity)) opacity else 1;
    v.state.filter_saturate = if (finite(saturate)) saturate else 1;
    v.state.filter_hue = if (finite(hue_deg)) hue_deg else 0;
}
fn parseFilterNumber(s: [*]const u8, len: usize, start: usize) f32 {
    var buf: [64]u8 = @splat(0);
    var w: usize = 0;
    var i = start;
    while (i < len and w < 63) : (i += 1) {
        const ch = s[i];
        if (ch == ')') break;
        if (ch == '%') {
            buf[w] = 0;
            return @as(f32, @floatCast(c.strtod(@ptrCast(&buf), null))) / 100.0;
        }
        if (isDigitLocal(ch) or ch == '.' or ch == '-' or ch == '+' or ch == 'e' or ch == 'E') {
            buf[w] = ch;
            w += 1;
        }
    }
    return @floatCast(c.strtod(@ptrCast(&buf), null));
}
fn isDigitLocal(ch: u8) bool {
    return ch >= '0' and ch <= '9';
}
fn findSub(s: [*]const u8, len: usize, needle: []const u8) ?usize {
    if (needle.len > len) return null;
    var i: usize = 0;
    while (i + needle.len <= len) : (i += 1) {
        var ok = true;
        for (0..needle.len) |j| {
            if (s[i + j] != needle[j]) ok = false;
        }
        if (ok) return i;
    }
    return null;
}
fn eqCiWord(word: []const u8, name: []const u8) bool {
    if (word.len != name.len) return false;
    for (0..word.len) |k| {
        var wc = word[k];
        if (wc >= 'A' and wc <= 'Z') wc += 32;
        if (wc != name[k]) return false;
    }
    return true;
}
const ColorFnResult = struct { color: u32 = 0x000000FF, next: usize = 0, ok: bool = false };
fn parseColorFunction(f: [*]const u8, len: usize, start: usize, hsl: bool) ColorFnResult {
    var i = start;
    while (i < len and (f[i] == ' ' or f[i] == '\t')) i += 1;
    if (i >= len or f[i] != '(') return .{ .next = start };
    i += 1;
    var vals: [4]f32 = .{ 0, 0, 0, 1 };
    var units: [4]u8 = .{ 0, 0, 0, 0 };
    var count: usize = 0;
    var depth: i32 = 1;
    while (i < len and depth > 0) {
        const ch = f[i];
        if (ch == '(') {
            depth += 1;
            i += 1;
            continue;
        }
        if (ch == ')') {
            depth -= 1;
            i += 1;
            continue;
        }
        if (depth == 1 and (isDigitLocal(ch) or ch == '-' or ch == '+' or ch == '.')) {
            var buf: [32]u8 = @splat(0);
            var w: usize = 0;
            var seen_digit = false;
            while (i < len and w < 31 and (isDigitLocal(f[i]) or f[i] == '.' or f[i] == '-' or f[i] == '+' or f[i] == 'e' or f[i] == 'E')) : (i += 1) {
                if (isDigitLocal(f[i])) seen_digit = true;
                buf[w] = f[i];
                w += 1;
            }
            if (!seen_digit) continue;
            var unit: u8 = 0;
            if (i < len and f[i] == '%') {
                unit = 1;
                i += 1;
            } else if (i < len and ((f[i] >= 'a' and f[i] <= 'z') or (f[i] >= 'A' and f[i] <= 'Z'))) {
                const ustart = i;
                while (i < len and ((f[i] >= 'a' and f[i] <= 'z') or (f[i] >= 'A' and f[i] <= 'Z'))) i += 1;
                const uw = f[ustart..i];
                if (eqCiWord(uw, "turn")) unit = 2 else if (eqCiWord(uw, "rad")) unit = 3 else if (eqCiWord(uw, "grad")) unit = 4 else if (eqCiWord(uw, "deg")) unit = 5;
            }
            if (count < 4) {
                vals[count] = @floatCast(c.strtod(@ptrCast(&buf), null));
                units[count] = unit;
                count += 1;
            }
            continue;
        }
        if (depth == 1 and ((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z'))) {
            const wstart = i;
            while (i < len and ((f[i] >= 'a' and f[i] <= 'z') or (f[i] >= 'A' and f[i] <= 'Z'))) i += 1;
            if (eqCiWord(f[wstart..i], "none") and count < 4) {
                vals[count] = 0;
                units[count] = 0;
                count += 1;
            }
            continue;
        }
        i += 1;
    }
    if (count < 3) return .{ .next = i };
    var alpha: f32 = 1;
    if (count >= 4) alpha = if (units[3] == 1) vals[3] / 100.0 else vals[3];
    alpha = clampf(alpha, 0, 1);
    const a_byte: u32 = @intFromFloat(@round(alpha * 255.0));
    if (!hsl) {
        var rgb: [3]u32 = .{ 0, 0, 0 };
        for (0..3) |k| {
            const v = if (units[k] == 1) vals[k] * 255.0 / 100.0 else vals[k];
            rgb[k] = @intFromFloat(@round(clampf(v, 0, 255)));
        }
        return .{ .color = (rgb[0] << 24) | (rgb[1] << 16) | (rgb[2] << 8) | a_byte, .next = i, .ok = true };
    }
    var hue = vals[0];
    if (units[0] == 2) hue *= 360.0 else if (units[0] == 3) hue *= 57.29577951308232 else if (units[0] == 4) hue *= 0.9;
    hue = fmodf(hue, 360.0);
    if (hue < 0) hue += 360.0;
    const sat = clampf(if (units[1] == 1) vals[1] / 100.0 else vals[1], 0, 1);
    const lig = clampf(if (units[2] == 1) vals[2] / 100.0 else vals[2], 0, 1);
    const chroma = (1.0 - absf(2.0 * lig - 1.0)) * sat;
    const hp = hue / 60.0;
    const x = chroma * (1.0 - absf(fmodf(hp, 2.0) - 1.0));
    var rgb_f: [3]f32 = .{ 0, 0, 0 };
    if (hp < 1) {
        rgb_f = .{ chroma, x, 0 };
    } else if (hp < 2) {
        rgb_f = .{ x, chroma, 0 };
    } else if (hp < 3) {
        rgb_f = .{ 0, chroma, x };
    } else if (hp < 4) {
        rgb_f = .{ 0, x, chroma };
    } else if (hp < 5) {
        rgb_f = .{ x, 0, chroma };
    } else {
        rgb_f = .{ chroma, 0, x };
    }
    const m = lig - chroma * 0.5;
    var rgb: [3]u32 = .{ 0, 0, 0 };
    for (0..3) |k| rgb[k] = @intFromFloat(@round(clampf(rgb_f[k] + m, 0, 1) * 255.0));
    return .{ .color = (rgb[0] << 24) | (rgb[1] << 16) | (rgb[2] << 8) | a_byte, .next = i, .ok = true };
}
export fn if_canvas_set_filter(cv: ?*Canvas, filter: ?[*:0]const u8) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const f = filter orelse return abi.ERR_INVALID;
    const len = c.strlen(f);
    v.state.filter_blur = 0;
    v.state.filter_brightness = 1;
    v.state.filter_contrast = 1;
    v.state.filter_grayscale = 0;
    v.state.filter_sepia = 0;
    v.state.filter_invert = 0;
    v.state.filter_opacity = 1;
    v.state.filter_saturate = 1;
    v.state.filter_hue = 0;
    v.state.filter_shadow_color = 0;
    v.state.filter_shadow_blur = 0;
    v.state.filter_shadow_x = 0;
    v.state.filter_shadow_y = 0;
    if (findSub(f, len, "drop-shadow(")) |di| {
        var nums: [3]f32 = .{ 0, 0, 0 };
        var num_len: usize = 0;
        var color: u32 = 0x000000FF;
        var i = di + 12;
        var depth: i32 = 1;
        while (i < len and depth > 0) {
            const ch = f[i];
            if (ch == '(') depth += 1;
            if (ch == ')') {
                depth -= 1;
                if (depth == 0) break;
            }
            if (ch == '#') {
                var val: u32 = 0;
                var digits: usize = 0;
                i += 1;
                while (i < len and digits < 8) : (i += 1) {
                    const hch = f[i];
                    const hv: ?u32 = if (hch >= '0' and hch <= '9') hch - '0' else if (hch >= 'a' and hch <= 'f') hch - 'a' + 10 else if (hch >= 'A' and hch <= 'F') hch - 'A' + 10 else null;
                    if (hv == null) break;
                    val = val * 16 + hv.?;
                    digits += 1;
                }
                if (digits == 3) {
                    const r = (val >> 8) & 15;
                    const gg = (val >> 4) & 15;
                    const b = val & 15;
                    color = (r * 17 << 24) | (gg * 17 << 16) | (b * 17 << 8) | 0xFF;
                } else if (digits == 4) {
                    const r = (val >> 12) & 15;
                    const gg = (val >> 8) & 15;
                    const b = (val >> 4) & 15;
                    const aa = val & 15;
                    color = (r * 17 << 24) | (gg * 17 << 16) | (b * 17 << 8) | (aa * 17);
                } else if (digits == 6) {
                    color = (val << 8) | 0xFF;
                } else if (digits == 8) {
                    color = val;
                }
                continue;
            }
            if ((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z')) {
                const start = i;
                while (i < len and ((f[i] >= 'a' and f[i] <= 'z') or (f[i] >= 'A' and f[i] <= 'Z'))) i += 1;
                const word = f[start..i];
                if (eqCiWord(word, "rgb") or eqCiWord(word, "rgba")) {
                    const res = parseColorFunction(f, len, i, false);
                    if (res.ok) color = res.color;
                    i = res.next;
                    continue;
                }
                if (eqCiWord(word, "hsl") or eqCiWord(word, "hsla")) {
                    const res = parseColorFunction(f, len, i, true);
                    if (res.ok) color = res.color;
                    i = res.next;
                    continue;
                }
                const names = [_]struct { n: []const u8, c: u32 }{
                    .{ .n = "black", .c = 0x000000FF },
                    .{ .n = "white", .c = 0xFFFFFFFF },
                    .{ .n = "red", .c = 0xFF0000FF },
                    .{ .n = "green", .c = 0x008000FF },
                    .{ .n = "blue", .c = 0x0000FFFF },
                    .{ .n = "gray", .c = 0x808080FF },
                    .{ .n = "grey", .c = 0x808080FF },
                    .{ .n = "transparent", .c = 0 },
                    .{ .n = "yellow", .c = 0xFFFF00FF },
                    .{ .n = "cyan", .c = 0x00FFFFFF },
                    .{ .n = "aqua", .c = 0x00FFFFFF },
                    .{ .n = "magenta", .c = 0xFF00FFFF },
                    .{ .n = "fuchsia", .c = 0xFF00FFFF },
                    .{ .n = "orange", .c = 0xFFA500FF },
                    .{ .n = "purple", .c = 0x800080FF },
                    .{ .n = "pink", .c = 0xFFC0CBFF },
                    .{ .n = "brown", .c = 0xA52A2AFF },
                    .{ .n = "lime", .c = 0x00FF00FF },
                    .{ .n = "navy", .c = 0x000080FF },
                    .{ .n = "teal", .c = 0x008080FF },
                    .{ .n = "olive", .c = 0x808000FF },
                    .{ .n = "maroon", .c = 0x800000FF },
                    .{ .n = "silver", .c = 0xC0C0C0FF },
                    .{ .n = "gold", .c = 0xFFD700FF },
                    .{ .n = "coral", .c = 0xFF7F50FF },
                    .{ .n = "salmon", .c = 0xFA8072FF },
                    .{ .n = "khaki", .c = 0xF0E68CFF },
                    .{ .n = "beige", .c = 0xF5F5DCFF },
                    .{ .n = "ivory", .c = 0xFFFFF0FF },
                    .{ .n = "turquoise", .c = 0x40E0D0FF },
                    .{ .n = "violet", .c = 0xEE82EEFF },
                    .{ .n = "indigo", .c = 0x4B0082FF },
                    .{ .n = "crimson", .c = 0xDC143CFF },
                    .{ .n = "lavender", .c = 0xE6E6FAFF },
                    .{ .n = "skyblue", .c = 0x87CEEBFF },
                    .{ .n = "rebeccapurple", .c = 0x663399FF },
                };
                for (names) |e| {
                    if (eqCiWord(word, e.n)) color = e.c;
                }
                continue;
            }
            if (isDigitLocal(ch) or ch == '-' or ch == '+' or ch == '.') {
                var buf: [32]u8 = @splat(0);
                var w: usize = 0;
                while (i < len and w < 31 and (isDigitLocal(f[i]) or f[i] == '.' or f[i] == '-' or f[i] == '+' or f[i] == 'e' or f[i] == 'E')) : (i += 1) {
                    buf[w] = f[i];
                    w += 1;
                }
                if (num_len < 3) {
                    nums[num_len] = @floatCast(c.strtod(@ptrCast(&buf), null));
                    num_len += 1;
                }
                continue;
            }
            i += 1;
        }
        v.state.filter_shadow_x = nums[0];
        v.state.filter_shadow_y = nums[1];
        v.state.filter_shadow_blur = if (nums[2] > 0) nums[2] else 0;
        v.state.filter_shadow_color = color;
    }
    if (findSub(f, len, "blur(")) |i| v.state.filter_blur = parseFilterNumber(f, len, i + 5);
    if (findSub(f, len, "brightness(")) |i| v.state.filter_brightness = parseFilterNumber(f, len, i + 11);
    if (findSub(f, len, "contrast(")) |i| v.state.filter_contrast = parseFilterNumber(f, len, i + 9);
    if (findSub(f, len, "grayscale(")) |i| v.state.filter_grayscale = parseFilterNumber(f, len, i + 10);
    if (findSub(f, len, "sepia(")) |i| v.state.filter_sepia = parseFilterNumber(f, len, i + 6);
    if (findSub(f, len, "invert(")) |i| v.state.filter_invert = parseFilterNumber(f, len, i + 7);
    if (findSub(f, len, "opacity(")) |i| v.state.filter_opacity = parseFilterNumber(f, len, i + 8);
    if (findSub(f, len, "saturate(")) |i| v.state.filter_saturate = parseFilterNumber(f, len, i + 9);
    if (findSub(f, len, "hue-rotate(")) |i| v.state.filter_hue = parseFilterNumber(f, len, i + 11);
    return abi.OK;
}
export fn if_canvas_set_image_smoothing(cv: ?*Canvas, enabled: bool, quality: c_int) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.state.image_smoothing = enabled;
    v.state.image_smoothing_quality = quality;
}
export fn if_canvas_set_text_baseline(cv: ?*Canvas, baseline: c_int) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.state.text_baseline = baseline;
}
export fn if_canvas_set_direction(cv: ?*Canvas, direction: c_int) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.state.direction = direction;
}
export fn if_canvas_set_letter_spacing(cv: ?*Canvas, spacing: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (finite(spacing)) v.state.letter_spacing = spacing;
}
export fn if_canvas_set_word_spacing(cv: ?*Canvas, spacing: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (finite(spacing)) v.state.word_spacing = spacing;
}
const TextMetrics = extern struct { width: f32, actual_left: f32, actual_right: f32, font_ascent: f32, font_descent: f32, actual_ascent: f32, actual_descent: f32, em_height_ascent: f32, em_height_descent: f32, hanging_baseline: f32, alphabetic_baseline: f32, ideographic_baseline: f32 };
export fn if_canvas_measure_text_metrics(cv: ?*const Canvas, text: ?[*:0]const u8, out: ?*TextMetrics) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const w = if_canvas_measure_text(cv, text);
    const size = v.state.font_size;
    o.width = w;
    o.actual_left = 0;
    o.actual_right = w;
    o.font_ascent = size * 0.8;
    o.font_descent = size * 0.2;
    o.actual_ascent = size * 0.8;
    o.actual_descent = size * 0.2;
    o.em_height_ascent = size * 0.8;
    o.em_height_descent = size * 0.2;
    o.hanging_baseline = size * 0.8;
    o.alphabetic_baseline = 0;
    o.ideographic_baseline = -size * 0.2;
    return abi.OK;
}
export fn if_canvas_fill_text_max(cv: ?*Canvas, text: ?[*:0]const u8, x: f32, y: f32, max_width: f32) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    if (max_width <= 0) return abi.OK;
    const w = if_canvas_measure_text(cv, text);
    if (!finite(max_width) or !finite(w) or w <= max_width or w <= 0) return if_canvas_fill_text(cv, text, x, y);
    const saved = v.state.m;
    const scale = max_width / w;
    var ox = x;
    if (v.state.text_align == 1) ox = x;
    if (v.state.text_align == 2) ox = x;
    v.state.m = mul(saved, .{ scale, 0, 0, 1, ox * (1.0 - scale), 0 });
    const rc = if_canvas_fill_text(cv, text, x, y);
    v.state.m = saved;
    return rc;
}
export fn if_gradient_conic(start_angle: f32, x: f32, y: f32) callconv(.c) ?*Gradient {
    if (!finite(start_angle) or !finite(x) or !finite(y)) return null;
    if (!canvasBudgetAdd(@sizeOf(Gradient))) return null;
    const g = abi.create(Gradient) orelse {
        canvasBudgetSub(@sizeOf(Gradient));
        return null;
    };
    g.* = .{ .alive = true, .refs = 1 };
    g.conic = true;
    g.start_angle = start_angle;
    g.x0 = x;
    g.y0 = y;
    return g;
}
export fn if_pattern_set_transform(p: ?*Pattern, a: f32, b: f32, cc: f32, d: f32, e: f32, f: f32) callconv(.c) void {
    const pat = p orelse return;
    if (!pat.alive) return;
    if (!finite(a) or !finite(b) or !finite(cc) or !finite(d) or !finite(e) or !finite(f)) return;
    pat.m = .{ a, b, cc, d, e, f };
    pat.has_transform = true;
}
export fn if_canvas_reset(cv: ?*Canvas) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (v.pixels) |px| {
        const n = @as(usize, @intCast(v.w)) * @as(usize, @intCast(v.h));
        _ = c.memset(@ptrCast(px), 0, n * @sizeOf(u32));
        if (!v.alpha_enabled) {
            for (0..n) |i| px[i] = 0x000000FF;
        }
        bumpCanvasVersion();
    }
    freePath(&v.path);
    v.path = .{};
    v.has_cur = false;
    for (0..v.stack_len) |i| {
        if (v.stack) |st| freeState(v, &st[i]);
    }
    v.stack_len = 0;
    v.save_overflow = 0;
    freeState(v, &v.state);
    v.state = .{};
}
export fn if_canvas_set_context_attributes(cv: ?*Canvas, alpha: bool, will_read_frequently: bool) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    v.alpha_enabled = alpha;
    v.will_read_frequently = will_read_frequently;
    if (!alpha) {
        if (v.pixels) |px| {
            const n = @as(usize, @intCast(v.w)) * @as(usize, @intCast(v.h));
            for (0..n) |i| {
                var col = unpack(px[i]);
                for (0..3) |k| col[k] *= col[3];
                col[3] = 1;
                px[i] = pack(col);
            }
            bumpCanvasVersion();
        }
    }
}
export fn if_canvas_create_image_data(w: c_int, h: c_int, out: ?*?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (w <= 0 or h <= 0 or w > 16384 or h > 16384) return abi.ERR_INVALID;
    if (@as(i64, w) * @as(i64, h) > 33554432) return abi.ERR_INVALID;
    const n = @as(usize, @intCast(w)) * @as(usize, @intCast(h)) * 4;
    if (!canvasBudgetAdd(n)) return abi.ERR_OOM;
    const raw = c.calloc(n, 1) orelse {
        canvasBudgetSub(n);
        return abi.ERR_OOM;
    };
    if (!canvasBufRegisterCounted(raw, n)) {
        canvasBudgetSub(n);
        c.free(raw);
        return abi.ERR_OOM;
    }
    o.* = @ptrCast(raw);
    return abi.OK;
}
export fn if_canvas_round_rect_radii(cv: ?*Canvas, x: f32, y: f32, w: f32, h: f32, tl: f32, tr: f32, br: f32, bl: f32) callconv(.c) void {
    const v = cv orelse return;
    if (!v.alive) return;
    if (!finite(x) or !finite(y) or !finite(w) or !finite(h) or !finite(tl) or !finite(tr) or !finite(br) or !finite(bl)) return;
    var rx = x;
    var ry = y;
    var rw = w;
    var rh = h;
    var r_tl = @max(tl, 0);
    var r_tr = @max(tr, 0);
    var r_br = @max(br, 0);
    var r_bl = @max(bl, 0);
    if (rw < 0) {
        rx += rw;
        rw = -rw;
        const t1 = r_tl;
        r_tl = r_tr;
        r_tr = t1;
        const t2 = r_bl;
        r_bl = r_br;
        r_br = t2;
    }
    if (rh < 0) {
        ry += rh;
        rh = -rh;
        const t1 = r_tl;
        r_tl = r_bl;
        r_bl = t1;
        const t2 = r_tr;
        r_tr = r_br;
        r_br = t2;
    }
    var scale: f32 = 1;
    if (r_tl + r_tr > rw and r_tl + r_tr > 0) scale = @min(scale, rw / (r_tl + r_tr));
    if (r_bl + r_br > rw and r_bl + r_br > 0) scale = @min(scale, rw / (r_bl + r_br));
    if (r_tl + r_bl > rh and r_tl + r_bl > 0) scale = @min(scale, rh / (r_tl + r_bl));
    if (r_tr + r_br > rh and r_tr + r_br > 0) scale = @min(scale, rh / (r_tr + r_br));
    r_tl *= scale;
    r_tr *= scale;
    r_br *= scale;
    r_bl *= scale;
    if_canvas_move_to(v, rx + r_tl, ry);
    addLineUser(v, rx + rw - r_tr, ry);
    if_canvas_arc(cv, rx + rw - r_tr, ry + r_tr, r_tr, -1.5707963, 0, false);
    addLineUser(v, rx + rw, ry + rh - r_br);
    if_canvas_arc(cv, rx + rw - r_br, ry + rh - r_br, r_br, 0, 1.5707963, false);
    addLineUser(v, rx + r_bl, ry + rh);
    if_canvas_arc(cv, rx + r_bl, ry + rh - r_bl, r_bl, 1.5707963, 3.1415927, false);
    addLineUser(v, rx, ry + r_tl);
    if_canvas_arc(cv, rx + r_tl, ry + r_tl, r_tl, 3.1415927, 4.712389, false);
    if_canvas_close_path(cv);
}
const Path2D = struct {
    path: Path = .{},
    has_cur: bool = false,
    cur: Pt = .{},
    start: Pt = .{},
    alive: bool = false,
    draw_error: c_int = 0,
};
var path2d_quarantine: [256]?*Path2D = @splat(null);
var path2d_quarantine_next: usize = 0;
fn path2dSub(p: *Path2D) ?*Sub {
    if (p.path.len == 0) return pathNewSub(&p.path);
    const subs = p.path.subs orelse return null;
    return &subs[p.path.len - 1];
}
fn path2dLine(p: *Path2D, x: f32, y: f32) void {
    if (!finite(x) or !finite(y)) return;
    if (!p.has_cur) {
        if_path2d_move_to(p, x, y);
        return;
    }
    const s = path2dSub(p) orelse {
        p.draw_error = abi.ERR_OOM;
        return;
    };
    if (!subAdd(s, .{ .x = x, .y = y })) p.draw_error = abi.ERR_OOM;
    p.cur = .{ .x = x, .y = y };
}
export fn if_path2d_new() callconv(.c) ?*Path2D {
    if (!canvasBudgetAdd(@sizeOf(Path2D))) return null;
    const p = abi.create(Path2D) orelse {
        canvasBudgetSub(@sizeOf(Path2D));
        return null;
    };
    p.* = .{ .alive = true };
    return p;
}
export fn if_path2d_destroy(p: ?*Path2D) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    pp.alive = false;
    freePath(&pp.path);
    pp.has_cur = false;
    if (path2d_quarantine[path2d_quarantine_next]) |old| {
        canvasBudgetSub(@sizeOf(Path2D));
        abi.destroy(old);
    }
    path2d_quarantine[path2d_quarantine_next] = pp;
    path2d_quarantine_next = (path2d_quarantine_next + 1) % path2d_quarantine.len;
}
export fn if_path2d_move_to(p: ?*Path2D, x: f32, y: f32) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    if (!finite(x) or !finite(y)) return;
    const s = pathNewSub(&pp.path) orelse {
        pp.draw_error = abi.ERR_OOM;
        return;
    };
    if (!subAdd(s, .{ .x = x, .y = y })) pp.draw_error = abi.ERR_OOM;
    pp.has_cur = true;
    pp.cur = .{ .x = x, .y = y };
    pp.start = pp.cur;
}
export fn if_path2d_line_to(p: ?*Path2D, x: f32, y: f32) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    path2dLine(pp, x, y);
}
export fn if_path2d_quadratic_curve_to(p: ?*Path2D, cpx: f32, cpy: f32, x: f32, y: f32) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    if (!pp.has_cur) if_path2d_move_to(pp, cpx, cpy);
    const start = pp.cur;
    var i: usize = 1;
    while (i <= 24) : (i += 1) {
        const t = @as(f32, @floatFromInt(i)) / 24.0;
        const mt = 1.0 - t;
        path2dLine(pp, mt * mt * start.x + 2.0 * mt * t * cpx + t * t * x, mt * mt * start.y + 2.0 * mt * t * cpy + t * t * y);
    }
}
export fn if_path2d_bezier_curve_to(p: ?*Path2D, cp1x: f32, cp1y: f32, cp2x: f32, cp2y: f32, x: f32, y: f32) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    if (!pp.has_cur) if_path2d_move_to(pp, cp1x, cp1y);
    const start = pp.cur;
    var i: usize = 1;
    while (i <= 32) : (i += 1) {
        const t = @as(f32, @floatFromInt(i)) / 32.0;
        const mt = 1.0 - t;
        path2dLine(pp, mt * mt * mt * start.x + 3.0 * mt * mt * t * cp1x + 3.0 * mt * t * t * cp2x + t * t * t * x, mt * mt * mt * start.y + 3.0 * mt * mt * t * cp1y + 3.0 * mt * t * t * cp2y + t * t * t * y);
    }
}
export fn if_path2d_arc(p: ?*Path2D, x: f32, y: f32, radius: f32, start: f32, end: f32, anticlockwise: bool) callconv(.c) void {
    if_path2d_ellipse(p, x, y, radius, radius, 0, start, end, anticlockwise);
}
export fn if_path2d_ellipse(p: ?*Path2D, x: f32, y: f32, rx: f32, ry: f32, rotation: f32, start: f32, end: f32, anticlockwise: bool) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    if (!finite(x) or !finite(y) or !finite(rx) or !finite(ry) or !finite(rotation) or !finite(start) or !finite(end)) return;
    if (rx < 0 or ry < 0) return;
    var sweep = end - start;
    const two_pi: f32 = 6.283185307179586;
    if (!anticlockwise) {
        while (sweep < 0) sweep += two_pi;
        if (sweep > two_pi) sweep = two_pi;
    } else {
        while (sweep > 0) sweep -= two_pi;
        if (sweep < -two_pi) sweep = -two_pi;
    }
    const steps: usize = 64;
    var i: usize = 0;
    while (i <= steps) : (i += 1) {
        const ang = start + sweep * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const ex = rx * cosf(ang);
        const ey = ry * sinf(ang);
        const px = x + ex * cosf(rotation) - ey * sinf(rotation);
        const py = y + ex * sinf(rotation) + ey * cosf(rotation);
        if (i == 0 and !pp.has_cur) {
            if_path2d_move_to(pp, px, py);
        } else {
            path2dLine(pp, px, py);
        }
    }
}
export fn if_path2d_rect(p: ?*Path2D, x: f32, y: f32, w: f32, h: f32) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    if_path2d_move_to(pp, x, y);
    path2dLine(pp, x + w, y);
    path2dLine(pp, x + w, y + h);
    path2dLine(pp, x, y + h);
    if_path2d_close_path(pp);
}
export fn if_path2d_round_rect(p: ?*Path2D, x: f32, y: f32, w: f32, h: f32, radius: f32) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    if (!finite(x) or !finite(y) or !finite(w) or !finite(h) or !finite(radius) or radius < 0) return;
    const r = @min(@max(radius, 0), @min(w, h) * 0.5);
    if_path2d_move_to(pp, x + r, y);
    path2dLine(pp, x + w - r, y);
    if_path2d_arc(pp, x + w - r, y + r, r, -1.5707963, 0, false);
    path2dLine(pp, x + w, y + h - r);
    if_path2d_arc(pp, x + w - r, y + h - r, r, 0, 1.5707963, false);
    path2dLine(pp, x + r, y + h);
    if_path2d_arc(pp, x + r, y + h - r, r, 1.5707963, 3.1415927, false);
    path2dLine(pp, x, y + r);
    if_path2d_arc(pp, x + r, y + r, r, 3.1415927, 4.712389, false);
    if_path2d_close_path(pp);
}
export fn if_path2d_close_path(p: ?*Path2D) callconv(.c) void {
    const pp = p orelse return;
    if (!pp.alive) return;
    if (path2dSub(pp)) |s| {
        s.closed = true;
        if (!subAdd(s, pp.start)) pp.draw_error = abi.ERR_OOM;
    } else {
        pp.draw_error = abi.ERR_OOM;
    }
    pp.cur = pp.start;
}
export fn if_path2d_add_path(dst: ?*Path2D, src: ?*const Path2D, a: f32, b: f32, cc: f32, d: f32, e: f32, f: f32) callconv(.c) c_int {
    const dp = dst orelse return abi.ERR_INVALID;
    if (!dp.alive) return abi.ERR_INVALID;
    const sp = src orelse return abi.ERR_INVALID;
    if (!sp.alive) return abi.ERR_INVALID;
    if (!finite(a) or !finite(b) or !finite(cc) or !finite(d) or !finite(e) or !finite(f)) return abi.ERR_INVALID;
    const m = [6]f32{ a, b, cc, d, e, f };
    const src_len = sp.path.len;
    for (0..src_len) |si| {
        const subs = sp.path.subs orelse break;
        if (si >= sp.path.len) break;
        const s = subs[si];
        const pts = s.pts orelse continue;
        if (s.len == 0) continue;
        const first = xform(m, pts[0].x, pts[0].y);
        if_path2d_move_to(dp, first.x, first.y);
        for (1..s.len) |i| {
            const q = xform(m, pts[i].x, pts[i].y);
            path2dLine(dp, q.x, q.y);
        }
        if (s.closed) if_path2d_close_path(dp);
    }
    if (dp.draw_error != 0) {
        const rc = dp.draw_error;
        dp.draw_error = 0;
        return rc;
    }
    return abi.OK;
}
const SvgParser = struct {
    s: [*]const u8,
    len: usize,
    pos: usize = 0,
    p: *Path2D,
    cmd: u8 = 0,
    prev_cmd: u8 = 0,
    prev_cx: f32 = 0,
    prev_cy: f32 = 0,
    prev_qx: f32 = 0,
    prev_qy: f32 = 0,
    started: bool = false,
};
fn svgSkip(sp: *SvgParser) void {
    while (sp.pos < sp.len) {
        const ch = sp.s[sp.pos];
        if (ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == ',') {
            sp.pos += 1;
        } else break;
    }
}
fn svgNumber(sp: *SvgParser, out: *f32) bool {
    svgSkip(sp);
    if (sp.pos >= sp.len) return false;
    const start = sp.pos;
    if (sp.s[sp.pos] == '+' or sp.s[sp.pos] == '-') sp.pos += 1;
    var digits = false;
    var dot = false;
    while (sp.pos < sp.len) {
        const ch = sp.s[sp.pos];
        if (ch >= '0' and ch <= '9') {
            digits = true;
            sp.pos += 1;
        } else if (ch == '.' and !dot) {
            dot = true;
            sp.pos += 1;
        } else break;
    }
    if (!digits) {
        sp.pos = start;
        return false;
    }
    if (sp.pos < sp.len and (sp.s[sp.pos] == 'e' or sp.s[sp.pos] == 'E')) {
        var q = sp.pos + 1;
        if (q < sp.len and (sp.s[q] == '+' or sp.s[q] == '-')) q += 1;
        if (q < sp.len and sp.s[q] >= '0' and sp.s[q] <= '9') {
            sp.pos = q;
            while (sp.pos < sp.len and sp.s[sp.pos] >= '0' and sp.s[sp.pos] <= '9') sp.pos += 1;
        }
    }
    var buf: [64]u8 = @splat(0);
    const n = if (sp.pos - start > 63) 63 else sp.pos - start;
    _ = c.memcpy(&buf, sp.s + start, n);
    out.* = @floatCast(c.strtod(@ptrCast(&buf), null));
    return true;
}
fn svgFlag(sp: *SvgParser, out: *bool) bool {
    svgSkip(sp);
    if (sp.pos >= sp.len) return false;
    const ch = sp.s[sp.pos];
    if (ch != '0' and ch != '1') return false;
    out.* = ch == '1';
    sp.pos += 1;
    return true;
}
fn svgArc(sp: *SvgParser, rx_in: f32, ry_in: f32, rot_deg: f32, large: bool, sweep: bool, x2: f32, y2: f32) void {
    const x1 = sp.p.cur.x;
    const y1 = sp.p.cur.y;
    if (x1 == x2 and y1 == y2) return;
    var rx = absf(rx_in);
    var ry = absf(ry_in);
    if (rx == 0 or ry == 0) {
        path2dLine(sp.p, x2, y2);
        return;
    }
    const phi = rot_deg * 3.141592653589793 / 180.0;
    const cos_phi = cosf(phi);
    const sin_phi = sinf(phi);
    const dx = (x1 - x2) * 0.5;
    const dy = (y1 - y2) * 0.5;
    const x1p = cos_phi * dx + sin_phi * dy;
    const y1p = -sin_phi * dx + cos_phi * dy;
    const lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
    if (lambda > 1) {
        const sc = @sqrt(lambda);
        rx *= sc;
        ry *= sc;
    }
    const num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
    const den = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
    var co: f32 = 0;
    if (den > 0) co = @sqrt(if (num / den > 0) num / den else 0);
    if (large == sweep) co = -co;
    const cxp = co * rx * y1p / ry;
    const cyp = -co * ry * x1p / rx;
    const cx = cos_phi * cxp - sin_phi * cyp + (x1 + x2) * 0.5;
    const cy = sin_phi * cxp + cos_phi * cyp + (y1 + y2) * 0.5;
    const ux = (x1p - cxp) / rx;
    const uy = (y1p - cyp) / ry;
    const vx = (-x1p - cxp) / rx;
    const vy = (-y1p - cyp) / ry;
    const start_ang = atan2f(uy, ux);
    var delta = atan2f(ux * vy - uy * vx, ux * vx + uy * vy);
    const two_pi: f32 = 6.283185307179586;
    if (!sweep and delta > 0) delta -= two_pi;
    if (sweep and delta < 0) delta += two_pi;
    if (!(delta == delta)) delta = 0;
    var steps: usize = @intFromFloat(clampf(absf(delta) / two_pi * 72.0 + 8.0, 8, 256));
    if (steps < 8) steps = 8;
    if (steps > 256) steps = 256;
    for (1..steps + 1) |i| {
        const ang = start_ang + delta * @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const ex = rx * cosf(ang);
        const ey = ry * sinf(ang);
        path2dLine(sp.p, cx + ex * cos_phi - ey * sin_phi, cy + ex * sin_phi + ey * cos_phi);
    }
    sp.p.cur = .{ .x = x2, .y = y2 };
}
fn svgIsCmd(ch: u8) bool {
    const cmds = "MmLlHhVvCcSsQqTtAaZz";
    for (cmds) |k| {
        if (ch == k) return true;
    }
    return false;
}
export fn if_path2d_add_svg(p: ?*Path2D, svg: ?[*:0]const u8) callconv(.c) c_int {
    const pp = p orelse return abi.ERR_INVALID;
    if (!pp.alive) return abi.ERR_INVALID;
    const str = svg orelse return abi.ERR_INVALID;
    var sp = SvgParser{ .s = str, .len = c.strlen(str), .p = pp };
    while (true) {
        svgSkip(&sp);
        if (sp.pos >= sp.len) break;
        const ch = sp.s[sp.pos];
        if (svgIsCmd(ch)) {
            sp.cmd = ch;
            sp.pos += 1;
            if (ch == 'Z' or ch == 'z') {
                if (sp.started) if_path2d_close_path(pp);
                sp.prev_cmd = ch;
                sp.cmd = 0;
                continue;
            }
        } else if (sp.cmd == 0) {
            return abi.ERR_PARSE;
        }
        const cmd = sp.cmd;
        const rel = cmd >= 'a' and cmd <= 'z';
        const up: u8 = if (rel) cmd - 32 else cmd;
        const cx0 = if (sp.started) pp.cur.x else 0;
        const cy0 = if (sp.started) pp.cur.y else 0;
        var a: f32 = 0;
        var b: f32 = 0;
        var cc: f32 = 0;
        var d: f32 = 0;
        var e: f32 = 0;
        var f: f32 = 0;
        var g: f32 = 0;
        switch (up) {
            'M', 'L', 'T' => {
                if (!svgNumber(&sp, &a) or !svgNumber(&sp, &b)) return abi.ERR_PARSE;
                const x = if (rel and sp.started) cx0 + a else a;
                const y = if (rel and sp.started) cy0 + b else b;
                if (up == 'M') {
                    if_path2d_move_to(pp, x, y);
                    sp.started = true;
                    sp.cmd = if (rel) 'l' else 'L';
                } else if (up == 'L') {
                    if (!sp.started) {
                        if_path2d_move_to(pp, x, y);
                        sp.started = true;
                    } else path2dLine(pp, x, y);
                } else {
                    var qx = cx0;
                    var qy = cy0;
                    if (sp.prev_cmd == 'Q' or sp.prev_cmd == 'q' or sp.prev_cmd == 'T' or sp.prev_cmd == 't') {
                        qx = 2 * cx0 - sp.prev_qx;
                        qy = 2 * cy0 - sp.prev_qy;
                    }
                    if_path2d_quadratic_curve_to(pp, qx, qy, x, y);
                    sp.prev_qx = qx;
                    sp.prev_qy = qy;
                }
                if (up != 'T') {
                    sp.prev_qx = x;
                    sp.prev_qy = y;
                }
            },
            'H' => {
                if (!svgNumber(&sp, &a)) return abi.ERR_PARSE;
                const x = if (rel) cx0 + a else a;
                if (!sp.started) {
                    if_path2d_move_to(pp, x, 0);
                    sp.started = true;
                } else path2dLine(pp, x, cy0);
            },
            'V' => {
                if (!svgNumber(&sp, &a)) return abi.ERR_PARSE;
                const y = if (rel) cy0 + a else a;
                if (!sp.started) {
                    if_path2d_move_to(pp, 0, y);
                    sp.started = true;
                } else path2dLine(pp, cx0, y);
            },
            'C' => {
                if (!svgNumber(&sp, &a) or !svgNumber(&sp, &b) or !svgNumber(&sp, &cc) or !svgNumber(&sp, &d) or !svgNumber(&sp, &e) or !svgNumber(&sp, &f)) return abi.ERR_PARSE;
                const x1 = if (rel) cx0 + a else a;
                const y1 = if (rel) cy0 + b else b;
                const x2 = if (rel) cx0 + cc else cc;
                const y2 = if (rel) cy0 + d else d;
                const x = if (rel) cx0 + e else e;
                const y = if (rel) cy0 + f else f;
                if (!sp.started) {
                    if_path2d_move_to(pp, x1, y1);
                    sp.started = true;
                }
                if_path2d_bezier_curve_to(pp, x1, y1, x2, y2, x, y);
                sp.prev_cx = x2;
                sp.prev_cy = y2;
            },
            'S' => {
                if (!svgNumber(&sp, &cc) or !svgNumber(&sp, &d) or !svgNumber(&sp, &e) or !svgNumber(&sp, &f)) return abi.ERR_PARSE;
                var x1 = cx0;
                var y1 = cy0;
                if (sp.prev_cmd == 'C' or sp.prev_cmd == 'c' or sp.prev_cmd == 'S' or sp.prev_cmd == 's') {
                    x1 = 2 * cx0 - sp.prev_cx;
                    y1 = 2 * cy0 - sp.prev_cy;
                }
                const x2 = if (rel) cx0 + cc else cc;
                const y2 = if (rel) cy0 + d else d;
                const x = if (rel) cx0 + e else e;
                const y = if (rel) cy0 + f else f;
                if_path2d_bezier_curve_to(pp, x1, y1, x2, y2, x, y);
                sp.prev_cx = x2;
                sp.prev_cy = y2;
            },
            'Q' => {
                if (!svgNumber(&sp, &a) or !svgNumber(&sp, &b) or !svgNumber(&sp, &e) or !svgNumber(&sp, &f)) return abi.ERR_PARSE;
                const qx = if (rel) cx0 + a else a;
                const qy = if (rel) cy0 + b else b;
                const x = if (rel) cx0 + e else e;
                const y = if (rel) cy0 + f else f;
                if (!sp.started) {
                    if_path2d_move_to(pp, qx, qy);
                    sp.started = true;
                }
                if_path2d_quadratic_curve_to(pp, qx, qy, x, y);
                sp.prev_qx = qx;
                sp.prev_qy = qy;
            },
            'A' => {
                if (!svgNumber(&sp, &a) or !svgNumber(&sp, &b) or !svgNumber(&sp, &g)) return abi.ERR_PARSE;
                var large = false;
                var sweep = false;
                if (!svgFlag(&sp, &large) or !svgFlag(&sp, &sweep)) return abi.ERR_PARSE;
                if (!svgNumber(&sp, &e) or !svgNumber(&sp, &f)) return abi.ERR_PARSE;
                const x = if (rel) cx0 + e else e;
                const y = if (rel) cy0 + f else f;
                if (!sp.started) {
                    if_path2d_move_to(pp, x, y);
                    sp.started = true;
                } else svgArc(&sp, a, b, g, large, sweep, x, y);
            },
            else => return abi.ERR_PARSE,
        }
        sp.prev_cmd = cmd;
    }
    return abi.OK;
}
export fn if_path2d_new_svg(svg: ?[*:0]const u8) callconv(.c) ?*Path2D {
    const p = if_path2d_new() orelse return null;
    if (if_path2d_add_svg(p, svg) != abi.OK) {
        if_path2d_destroy(p);
        return null;
    }
    return p;
}
fn transformedPath(cv: *Canvas, src: *const Path) ?Path {
    var out = Path{};
    if (src.subs) |subs| {
        for (0..src.len) |si| {
            const s = &subs[si];
            const ns = pathNewSub(&out) orelse {
                freePath(&out);
                return null;
            };
            ns.closed = s.closed;
            if (s.pts) |pts| {
                for (0..s.len) |i| {
                    if (!subAdd(ns, xform(cv.state.m, pts[i].x, pts[i].y))) {
                        freePath(&out);
                        return null;
                    }
                }
            }
        }
    }
    return out;
}
export fn if_canvas_fill_path2d(cv: ?*Canvas, p: ?*const Path2D, rule: c_int) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const pp = p orelse return abi.ERR_INVALID;
    if (!pp.alive) return abi.ERR_INVALID;
    var tp = transformedPath(v, &pp.path) orelse return abi.ERR_OOM;
    defer freePath(&tp);
    fillPathInternal(v, &tp, &v.state.fill, rule);
    return abi.OK;
}
export fn if_canvas_stroke_path2d(cv: ?*Canvas, p: ?*const Path2D) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const pp = p orelse return abi.ERR_INVALID;
    if (!pp.alive) return abi.ERR_INVALID;
    var tp = transformedPath(v, &pp.path) orelse return abi.ERR_OOM;
    defer freePath(&tp);
    strokePathInternal(v, &tp, &v.state.stroke);
    return abi.OK;
}
export fn if_canvas_clip_path2d(cv: ?*Canvas, p: ?*const Path2D, rule: c_int) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const pp = p orelse return abi.ERR_INVALID;
    if (!pp.alive) return abi.ERR_INVALID;
    var tp = transformedPath(v, &pp.path) orelse return abi.ERR_OOM;
    defer freePath(&tp);
    const saved = v.path;
    v.path = tp;
    const rc = if_canvas_clip(cv, rule);
    v.path = saved;
    return rc;
}
export fn if_canvas_is_point_in_path2d(cv: ?*Canvas, p: ?*const Path2D, x: f32, y: f32, rule: c_int) callconv(.c) bool {
    const v = cv orelse return false;
    if (!v.alive) return false;
    const pp = p orelse return false;
    if (!pp.alive) return false;
    var tp = transformedPath(v, &pp.path) orelse return false;
    defer freePath(&tp);
    return windingAt(&tp, x, y, rule);
}
export fn if_canvas_is_point_in_stroke_path2d(cv: ?*Canvas, p: ?*const Path2D, x: f32, y: f32) callconv(.c) bool {
    const v = cv orelse return false;
    if (!v.alive) return false;
    const pp = p orelse return false;
    if (!pp.alive) return false;
    var tp = transformedPath(v, &pp.path) orelse return false;
    defer freePath(&tp);
    const saved = v.path;
    v.path = tp;
    const result = if_canvas_is_point_in_stroke(cv, x, y);
    v.path = saved;
    return result;
}
const ImageBitmap = struct { pixels: ?[*]u32 = null, w: c_int = 0, h: c_int = 0, closed: bool = false, alive: bool = false };
var image_bitmap_quarantine: [256]?*ImageBitmap = @splat(null);
var image_bitmap_quarantine_next: usize = 0;
export fn if_image_bitmap_new(pixels: ?[*]const u32, w: c_int, h: c_int) callconv(.c) ?*ImageBitmap {
    const src = pixels orelse return null;
    if (w <= 0 or h <= 0 or w > 16384 or h > 16384) return null;
    if (@as(i64, w) * @as(i64, h) > 33554432) return null;
    const n = @as(usize, @intCast(w)) * @as(usize, @intCast(h));
    if (!canvasBudgetAdd(n * @sizeOf(u32) + @sizeOf(ImageBitmap))) return null;
    const bmp = abi.create(ImageBitmap) orelse {
        canvasBudgetSub(n * @sizeOf(u32) + @sizeOf(ImageBitmap));
        return null;
    };
    bmp.* = .{ .w = w, .h = h, .alive = true };
    const raw = c.malloc(n * @sizeOf(u32)) orelse {
        canvasBudgetSub(n * @sizeOf(u32) + @sizeOf(ImageBitmap));
        abi.destroy(bmp);
        return null;
    };
    bmp.pixels = @ptrCast(@alignCast(raw));
    _ = c.memcpy(@ptrCast(bmp.pixels), @ptrCast(src), n * @sizeOf(u32));
    return bmp;
}
export fn if_image_bitmap_from_canvas(cv: ?*const Canvas) callconv(.c) ?*ImageBitmap {
    const v = cv orelse return null;
    if (!v.alive) return null;
    return if_image_bitmap_new(v.pixels, v.w, v.h);
}
export fn if_image_bitmap_width(bmp: ?*const ImageBitmap) callconv(.c) c_int {
    const b = bmp orelse return 0;
    if (!b.alive) return 0;
    if (b.closed) return 0;
    return b.w;
}
export fn if_image_bitmap_height(bmp: ?*const ImageBitmap) callconv(.c) c_int {
    const b = bmp orelse return 0;
    if (!b.alive) return 0;
    if (b.closed) return 0;
    return b.h;
}
export fn if_image_bitmap_close(bmp: ?*ImageBitmap) callconv(.c) void {
    const b = bmp orelse return;
    if (!b.alive) return;
    if (b.closed) return;
    if (b.pixels != null and b.w > 0 and b.h > 0) {
        canvasBudgetSub(@as(usize, @intCast(b.w)) * @as(usize, @intCast(b.h)) * @sizeOf(u32));
    }
    c.free(@ptrCast(b.pixels));
    b.pixels = null;
    b.closed = true;
}
export fn if_image_bitmap_destroy(bmp: ?*ImageBitmap) callconv(.c) void {
    const b = bmp orelse return;
    if (!b.alive) return;
    if_image_bitmap_close(b);
    b.alive = false;
    b.w = 0;
    b.h = 0;
    if (image_bitmap_quarantine[image_bitmap_quarantine_next]) |old| {
        canvasBudgetSub(@sizeOf(ImageBitmap));
        abi.destroy(old);
    }
    image_bitmap_quarantine[image_bitmap_quarantine_next] = b;
    image_bitmap_quarantine_next = (image_bitmap_quarantine_next + 1) % image_bitmap_quarantine.len;
}
export fn if_canvas_draw_image_bitmap(cv: ?*Canvas, bmp: ?*const ImageBitmap, sx: f32, sy: f32, sww: f32, shh: f32, dx: f32, dy: f32, dw: f32, dh: f32) callconv(.c) c_int {
    const b = bmp orelse return abi.ERR_INVALID;
    if (!b.alive) return abi.ERR_INVALID;
    if (b.closed) return abi.ERR_INVALID;
    return if_canvas_draw_image(cv, b.pixels, b.w, b.h, sx, sy, sww, shh, dx, dy, dw, dh);
}
export fn if_offscreen_canvas_new(width: c_int, height: c_int) callconv(.c) ?*Canvas {
    return if_canvas_new(width, height);
}
export fn if_canvas_transfer_to_image_bitmap(cv: ?*Canvas) callconv(.c) ?*ImageBitmap {
    const v = cv orelse return null;
    if (!v.alive) return null;
    const bmp = if_image_bitmap_from_canvas(cv) orelse return null;
    if (v.pixels) |px| {
        const n = @as(usize, @intCast(v.w)) * @as(usize, @intCast(v.h));
        _ = c.memset(@ptrCast(px), 0, n * @sizeOf(u32));
        bumpCanvasVersion();
    }
    return bmp;
}
fn crc32Update(crc_in: u32, data: [*]const u8, len: usize) u32 {
    var crc = crc_in;
    for (0..len) |i| {
        crc ^= data[i];
        for (0..8) |_| {
            crc = if ((crc & 1) != 0) (crc >> 1) ^ 0xEDB88320 else crc >> 1;
        }
    }
    return crc;
}
fn adler32(data: [*]const u8, len: usize) u32 {
    var a: u32 = 1;
    var b: u32 = 0;
    for (0..len) |i| {
        a = (a + data[i]) % 65521;
        b = (b + a) % 65521;
    }
    return (b << 16) | a;
}
fn writeBe32(out: [*]u8, off: usize, v: u32) void {
    out[off] = @intCast((v >> 24) & 0xFF);
    out[off + 1] = @intCast((v >> 16) & 0xFF);
    out[off + 2] = @intCast((v >> 8) & 0xFF);
    out[off + 3] = @intCast(v & 0xFF);
}
export fn if_canvas_encode_png(cv: ?*const Canvas, out: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    const pixels = v.pixels orelse return abi.ERR_INVALID;
    if (v.w <= 0 or v.h <= 0 or v.w > 16384 or v.h > 16384) return abi.ERR_INVALID;
    const raw_len = @as(usize, @intCast(v.h)) * (1 + @as(usize, @intCast(v.w)) * 4);
    if (!canvasBudgetAdd(raw_len)) return abi.ERR_OOM;
    const raw = c.malloc(raw_len) orelse {
        canvasBudgetSub(raw_len);
        return abi.ERR_OOM;
    };
    defer {
        canvasBudgetSub(raw_len);
        c.free(raw);
    }
    const raw_bytes: [*]u8 = @ptrCast(raw);
    var pos: usize = 0;
    var y: c_int = 0;
    while (y < v.h) : (y += 1) {
        raw_bytes[pos] = 0;
        pos += 1;
        var x: c_int = 0;
        while (x < v.w) : (x += 1) {
            const col = pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(x))];
            raw_bytes[pos] = @intCast((col >> 24) & 0xFF);
            raw_bytes[pos + 1] = @intCast((col >> 16) & 0xFF);
            raw_bytes[pos + 2] = @intCast((col >> 8) & 0xFF);
            raw_bytes[pos + 3] = if (v.alpha_enabled) @intCast(col & 0xFF) else 0xFF;
            pos += 4;
        }
    }
    const blocks = (raw_len + 65534) / 65535;
    const idat_len = 2 + raw_len + blocks * 5 + 4;
    const total = 8 + 25 + 12 + idat_len + 12;
    if (!canvasBudgetAdd(total)) return abi.ERR_OOM;
    const buf_raw = c.malloc(total) orelse {
        canvasBudgetSub(total);
        return abi.ERR_OOM;
    };
    const buf: [*]u8 = @ptrCast(buf_raw);
    const sig = [8]u8{ 137, 80, 78, 71, 13, 10, 26, 10 };
    _ = c.memcpy(buf, &sig, 8);
    var p: usize = 8;
    writeBe32(buf, p, 13);
    _ = c.memcpy(buf + p + 4, "IHDR", 4);
    writeBe32(buf, p + 8, @intCast(v.w));
    writeBe32(buf, p + 12, @intCast(v.h));
    buf[p + 16] = 8;
    buf[p + 17] = 6;
    buf[p + 18] = 0;
    buf[p + 19] = 0;
    buf[p + 20] = 0;
    writeBe32(buf, p + 21, crc32Update(0xFFFFFFFF, buf + p + 4, 17) ^ 0xFFFFFFFF);
    p += 25;
    writeBe32(buf, p, @intCast(idat_len));
    _ = c.memcpy(buf + p + 4, "IDAT", 4);
    var q = p + 8;
    buf[q] = 0x78;
    buf[q + 1] = 0x01;
    q += 2;
    var off: usize = 0;
    while (off < raw_len) {
        var chunk = raw_len - off;
        if (chunk > 65535) chunk = 65535;
        buf[q] = if (off + chunk >= raw_len) 1 else 0;
        buf[q + 1] = @intCast(chunk & 0xFF);
        buf[q + 2] = @intCast((chunk >> 8) & 0xFF);
        const nchunk = ~@as(u16, @intCast(chunk));
        buf[q + 3] = @intCast(nchunk & 0xFF);
        buf[q + 4] = @intCast((nchunk >> 8) & 0xFF);
        _ = c.memcpy(buf + q + 5, raw_bytes + off, chunk);
        q += 5 + chunk;
        off += chunk;
    }
    writeBe32(buf, q, adler32(raw_bytes, raw_len));
    q += 4;
    writeBe32(buf, q, crc32Update(0xFFFFFFFF, buf + p + 4, 4 + idat_len) ^ 0xFFFFFFFF);
    p = q + 4;
    writeBe32(buf, p, 0);
    _ = c.memcpy(buf + p + 4, "IEND", 4);
    writeBe32(buf, p + 8, crc32Update(0xFFFFFFFF, buf + p + 4, 4) ^ 0xFFFFFFFF);
    if (!canvasBufRegisterCounted(buf_raw, total)) {
        canvasBudgetSub(total);
        c.free(buf_raw);
        return abi.ERR_OOM;
    }
    o.* = buf;
    ol.* = total;
    return abi.OK;
}
export fn if_canvas_encode_bmp(cv: ?*const Canvas, out: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    const pixels = v.pixels orelse return abi.ERR_INVALID;
    if (v.w <= 0 or v.h <= 0 or v.w > 16384 or v.h > 16384) return abi.ERR_INVALID;
    const row = @as(usize, @intCast(v.w)) * 4;
    const total = 54 + row * @as(usize, @intCast(v.h));
    if (!canvasBudgetAdd(total)) return abi.ERR_OOM;
    const raw = c.calloc(total, 1) orelse {
        canvasBudgetSub(total);
        return abi.ERR_OOM;
    };
    const buf: [*]u8 = @ptrCast(raw);
    buf[0] = 'B';
    buf[1] = 'M';
    buf[2] = @intCast(total & 0xFF);
    buf[3] = @intCast((total >> 8) & 0xFF);
    buf[4] = @intCast((total >> 16) & 0xFF);
    buf[5] = @intCast((total >> 24) & 0xFF);
    buf[10] = 54;
    buf[14] = 40;
    buf[18] = @intCast(v.w & 0xFF);
    buf[19] = @intCast((v.w >> 8) & 0xFF);
    buf[22] = @intCast(v.h & 0xFF);
    buf[23] = @intCast((v.h >> 8) & 0xFF);
    buf[26] = 1;
    buf[28] = 32;
    var y: c_int = 0;
    while (y < v.h) : (y += 1) {
        const src_y = v.h - 1 - y;
        var x: c_int = 0;
        while (x < v.w) : (x += 1) {
            const col = pixels[@as(usize, @intCast(src_y)) * @as(usize, @intCast(v.w)) + @as(usize, @intCast(x))];
            const idx = 54 + @as(usize, @intCast(y)) * row + @as(usize, @intCast(x)) * 4;
            buf[idx] = @intCast((col >> 8) & 0xFF);
            buf[idx + 1] = @intCast((col >> 16) & 0xFF);
            buf[idx + 2] = @intCast((col >> 24) & 0xFF);
            buf[idx + 3] = if (v.alpha_enabled) @intCast(col & 0xFF) else 0xFF;
        }
    }
    if (!canvasBufRegisterCounted(raw, total)) {
        canvasBudgetSub(total);
        c.free(raw);
        return abi.ERR_OOM;
    }
    o.* = buf;
    ol.* = total;
    return abi.OK;
}
export fn if_canvas_to_data_url_png(cv: ?*const Canvas, out: ?*?[*:0]u8) callconv(.c) c_int {
    if (out == null) return abi.ERR_INVALID;
    var png: ?[*]u8 = null;
    var png_len: usize = 0;
    const rc = if_canvas_encode_png(cv, &png, &png_len);
    if (rc != abi.OK) return rc;
    defer if_canvas_free_buffer(@ptrCast(png));
    const data = png orelse return abi.ERR_OOM;
    return dataUrlFromBytes("data:image/png;base64,", data, png_len, out);
}
const JpegBuf = struct {
    data: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    bit_buf: u32 = 0,
    bit_len: u32 = 0,
    failed: bool = false,
};
fn jpegPush(jb: *JpegBuf, byte: u8) void {
    if (jb.failed) return;
    if (jb.len >= 134217728) {
        jb.failed = true;
        return;
    }
    if (jb.len >= jb.cap) {
        var nc: usize = if (jb.cap == 0) 4096 else jb.cap * 2;
        while (nc <= jb.len) nc *= 2;
        if (nc > 134217728) nc = 134217728;
        if (!canvasBudgetAdd(nc - jb.cap)) {
            jb.failed = true;
            return;
        }
        const raw = c.realloc(@ptrCast(jb.data), nc) orelse {
            canvasBudgetSub(nc - jb.cap);
            jb.failed = true;
            return;
        };
        jb.data = @ptrCast(raw);
        jb.cap = nc;
    }
    (jb.data orelse unreachable)[jb.len] = byte;
    jb.len += 1;
}
fn jpegMarker(jb: *JpegBuf, marker: u8) void {
    jpegPush(jb, 0xFF);
    jpegPush(jb, marker);
}
fn jpegBe16(jb: *JpegBuf, v: u32) void {
    jpegPush(jb, @intCast((v >> 8) & 0xFF));
    jpegPush(jb, @intCast(v & 0xFF));
}
fn jpegBits(jb: *JpegBuf, code: u32, size: u32) void {
    if (size == 0) return;
    jb.bit_buf = (jb.bit_buf << @intCast(size)) | (code & ((@as(u32, 1) << @intCast(size)) - 1));
    jb.bit_len += size;
    while (jb.bit_len >= 8) {
        const shift: u5 = @intCast(jb.bit_len - 8);
        const byte: u8 = @intCast((jb.bit_buf >> shift) & 0xFF);
        jpegPush(jb, byte);
        if (byte == 0xFF) jpegPush(jb, 0);
        jb.bit_len -= 8;
        jb.bit_buf &= if (jb.bit_len == 0) 0 else ((@as(u32, 1) << @intCast(jb.bit_len)) - 1);
    }
}
fn jpegFlushBits(jb: *JpegBuf) void {
    if (jb.bit_len > 0) {
        const pad: u5 = @intCast(8 - jb.bit_len);
        const byte: u8 = @intCast(((jb.bit_buf << pad) | ((@as(u32, 1) << pad) - 1)) & 0xFF);
        jpegPush(jb, byte);
        if (byte == 0xFF) jpegPush(jb, 0);
        jb.bit_buf = 0;
        jb.bit_len = 0;
    }
}
const jpeg_zigzag = [64]u8{ 0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63 };
const jpeg_q_lum = [64]u8{ 16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55, 14, 13, 16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62, 18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104, 113, 92, 49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99 };
const jpeg_q_chr = [64]u8{ 17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99, 24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99 };
const jpeg_dc_lum_bits = [16]u8{ 0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0 };
const jpeg_dc_chr_bits = [16]u8{ 0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0 };
const jpeg_dc_syms = [12]u8{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 };
const jpeg_ac_lum_bits = [16]u8{ 0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 0x7D };
const jpeg_ac_lum_syms = [162]u8{ 0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12, 0x21, 0x31, 0x41, 0x06, 0x13, 0x51, 0x61, 0x07, 0x22, 0x71, 0x14, 0x32, 0x81, 0x91, 0xA1, 0x08, 0x23, 0x42, 0xB1, 0xC1, 0x15, 0x52, 0xD1, 0xF0, 0x24, 0x33, 0x62, 0x72, 0x82, 0x09, 0x0A, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x25, 0x26, 0x27, 0x28, 0x29, 0x2A, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3A, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4A, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5A, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6A, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7A, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8A, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA7, 0xA8, 0xA9, 0xAA, 0xB2, 0xB3, 0xB4, 0xB5, 0xB6, 0xB7, 0xB8, 0xB9, 0xBA, 0xC2, 0xC3, 0xC4, 0xC5, 0xC6, 0xC7, 0xC8, 0xC9, 0xCA, 0xD2, 0xD3, 0xD4, 0xD5, 0xD6, 0xD7, 0xD8, 0xD9, 0xDA, 0xE1, 0xE2, 0xE3, 0xE4, 0xE5, 0xE6, 0xE7, 0xE8, 0xE9, 0xEA, 0xF1, 0xF2, 0xF3, 0xF4, 0xF5, 0xF6, 0xF7, 0xF8, 0xF9, 0xFA };
const jpeg_ac_chr_bits = [16]u8{ 0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 0x77 };
const jpeg_ac_chr_syms = [162]u8{ 0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21, 0x31, 0x06, 0x12, 0x41, 0x51, 0x07, 0x61, 0x71, 0x13, 0x22, 0x32, 0x81, 0x08, 0x14, 0x42, 0x91, 0xA1, 0xB1, 0xC1, 0x09, 0x23, 0x33, 0x52, 0xF0, 0x15, 0x62, 0x72, 0xD1, 0x0A, 0x16, 0x24, 0x34, 0xE1, 0x25, 0xF1, 0x17, 0x18, 0x19, 0x1A, 0x26, 0x27, 0x28, 0x29, 0x2A, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3A, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4A, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5A, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6A, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7A, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8A, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9A, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA7, 0xA8, 0xA9, 0xAA, 0xB2, 0xB3, 0xB4, 0xB5, 0xB6, 0xB7, 0xB8, 0xB9, 0xBA, 0xC2, 0xC3, 0xC4, 0xC5, 0xC6, 0xC7, 0xC8, 0xC9, 0xCA, 0xD2, 0xD3, 0xD4, 0xD5, 0xD6, 0xD7, 0xD8, 0xD9, 0xDA, 0xE2, 0xE3, 0xE4, 0xE5, 0xE6, 0xE7, 0xE8, 0xE9, 0xEA, 0xF2, 0xF3, 0xF4, 0xF5, 0xF6, 0xF7, 0xF8, 0xF9, 0xFA };
const JpegHuff = struct { code: [256]u32 = @splat(0), size: [256]u8 = @splat(0) };
fn jpegBuildHuff(bits: *const [16]u8, syms: []const u8) JpegHuff {
    var h = JpegHuff{};
    var code: u32 = 0;
    var idx: usize = 0;
    for (0..16) |l| {
        for (0..bits[l]) |_| {
            if (idx < syms.len) {
                h.code[syms[idx]] = code;
                h.size[syms[idx]] = @intCast(l + 1);
                idx += 1;
            }
            code += 1;
        }
        code <<= 1;
    }
    return h;
}
fn jpegCategory(v: i32) u32 {
    var n: u32 = if (v < 0) @intCast(-v) else @intCast(v);
    var cat: u32 = 0;
    while (n > 0) : (n >>= 1) cat += 1;
    return cat;
}
fn jpegEncodeBlock(jb: *JpegBuf, samples: *const [64]f32, quant: *const [64]u8, dc: *const JpegHuff, ac: *const JpegHuff, pred_dc: *i32) void {
    var coef: [64]i32 = @splat(0);
    for (0..8) |vv| {
        for (0..8) |uu| {
            var sum: f32 = 0;
            for (0..8) |yy| {
                const cy = cosf(@as(f32, @floatFromInt(2 * yy + 1)) * @as(f32, @floatFromInt(vv)) * 3.141592653589793 / 16.0);
                for (0..8) |xx| {
                    const cx = cosf(@as(f32, @floatFromInt(2 * xx + 1)) * @as(f32, @floatFromInt(uu)) * 3.141592653589793 / 16.0);
                    sum += samples[yy * 8 + xx] * cx * cy;
                }
            }
            const cu: f32 = if (uu == 0) 0.7071067811865476 else 1;
            const cvv: f32 = if (vv == 0) 0.7071067811865476 else 1;
            const val = sum * cu * cvv * 0.25;
            const q: f32 = @floatFromInt(quant[vv * 8 + uu]);
            coef[vv * 8 + uu] = @intFromFloat(@round(val / q));
        }
    }
    const diff = coef[0] - pred_dc.*;
    pred_dc.* = coef[0];
    const cat = jpegCategory(diff);
    jpegBits(jb, dc.code[cat], dc.size[cat]);
    if (cat > 0) {
        var bits_val: u32 = undefined;
        if (diff >= 0) {
            bits_val = @intCast(diff);
        } else {
            bits_val = @intCast(diff + (@as(i32, 1) << @intCast(cat)) - 1);
        }
        jpegBits(jb, bits_val, cat);
    }
    var run: u32 = 0;
    for (1..64) |k| {
        const v = coef[jpeg_zigzag[k]];
        if (v == 0) {
            run += 1;
            continue;
        }
        while (run > 15) {
            jpegBits(jb, ac.code[0xF0], ac.size[0xF0]);
            run -= 16;
        }
        const c2 = jpegCategory(v);
        const sym: usize = @intCast(run * 16 + c2);
        jpegBits(jb, ac.code[sym], ac.size[sym]);
        var bits_val: u32 = undefined;
        if (v >= 0) {
            bits_val = @intCast(v);
        } else {
            bits_val = @intCast(v + (@as(i32, 1) << @intCast(c2)) - 1);
        }
        jpegBits(jb, bits_val, c2);
        run = 0;
    }
    if (run > 0) jpegBits(jb, ac.code[0x00], ac.size[0x00]);
}
fn jpegScaledQuant(base: *const [64]u8, quality_pct: i32) [64]u8 {
    var out: [64]u8 = @splat(1);
    const scale: i32 = if (quality_pct < 50) @divTrunc(5000, quality_pct) else 200 - quality_pct * 2;
    for (0..64) |i| {
        var v = @divTrunc(@as(i32, base[i]) * scale + 50, 100);
        if (v < 1) v = 1;
        if (v > 255) v = 255;
        out[i] = @intCast(v);
    }
    return out;
}
fn jpegPixelYcbcr(pixels: [*]const u32, w: c_int, h: c_int, x_in: c_int, y_in: c_int, alpha_enabled: bool) [3]f32 {
    var x = x_in;
    var y = y_in;
    if (x < 0) x = 0;
    if (y < 0) y = 0;
    if (x >= w) x = w - 1;
    if (y >= h) y = h - 1;
    const col = pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(w)) + @as(usize, @intCast(x))];
    const a = if (alpha_enabled) @as(f32, @floatFromInt(col & 0xFF)) / 255.0 else 1.0;
    const r = @as(f32, @floatFromInt((col >> 24) & 0xFF)) * a;
    const g = @as(f32, @floatFromInt((col >> 16) & 0xFF)) * a;
    const b = @as(f32, @floatFromInt((col >> 8) & 0xFF)) * a;
    return .{
        0.299 * r + 0.587 * g + 0.114 * b,
        -0.16873589 * r - 0.33126411 * g + 0.5 * b + 128.0,
        0.5 * r - 0.41868759 * g - 0.08131241 * b + 128.0,
    };
}
export fn if_canvas_encode_jpeg(cv: ?*const Canvas, quality: f32, out: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const ol = out_len orelse return abi.ERR_INVALID;
    const pixels = v.pixels orelse return abi.ERR_INVALID;
    if (v.w <= 0 or v.h <= 0 or v.w > 65535 or v.h > 65535) return abi.ERR_INVALID;
    var q = quality;
    if (q != q or q < 0) q = 0.92;
    if (q > 1) q = 1;
    var quality_pct: i32 = @intFromFloat(@round(q * 100.0));
    if (quality_pct < 1) quality_pct = 1;
    if (quality_pct > 100) quality_pct = 100;
    const q_lum = jpegScaledQuant(&jpeg_q_lum, quality_pct);
    const q_chr = jpegScaledQuant(&jpeg_q_chr, quality_pct);
    const dc_lum = jpegBuildHuff(&jpeg_dc_lum_bits, &jpeg_dc_syms);
    const dc_chr = jpegBuildHuff(&jpeg_dc_chr_bits, &jpeg_dc_syms);
    const ac_lum = jpegBuildHuff(&jpeg_ac_lum_bits, &jpeg_ac_lum_syms);
    const ac_chr = jpegBuildHuff(&jpeg_ac_chr_bits, &jpeg_ac_chr_syms);
    var jb = JpegBuf{};
    jpegMarker(&jb, 0xD8);
    jpegMarker(&jb, 0xE0);
    jpegBe16(&jb, 16);
    const jfif = "JFIF\x00";
    for (jfif) |ch| jpegPush(&jb, ch);
    jpegPush(&jb, 1);
    jpegPush(&jb, 1);
    jpegPush(&jb, 0);
    jpegBe16(&jb, 1);
    jpegBe16(&jb, 1);
    jpegPush(&jb, 0);
    jpegPush(&jb, 0);
    for (0..2) |t| {
        jpegMarker(&jb, 0xDB);
        jpegBe16(&jb, 67);
        jpegPush(&jb, @intCast(t));
        const table = if (t == 0) &q_lum else &q_chr;
        for (0..64) |k| jpegPush(&jb, table[jpeg_zigzag[k]]);
    }
    jpegMarker(&jb, 0xC0);
    jpegBe16(&jb, 17);
    jpegPush(&jb, 8);
    jpegBe16(&jb, @intCast(v.h));
    jpegBe16(&jb, @intCast(v.w));
    jpegPush(&jb, 3);
    jpegPush(&jb, 1);
    jpegPush(&jb, 0x22);
    jpegPush(&jb, 0);
    jpegPush(&jb, 2);
    jpegPush(&jb, 0x11);
    jpegPush(&jb, 1);
    jpegPush(&jb, 3);
    jpegPush(&jb, 0x11);
    jpegPush(&jb, 1);
    const dht_tables = [_]struct { id: u8, bits: *const [16]u8, syms: []const u8 }{
        .{ .id = 0x00, .bits = &jpeg_dc_lum_bits, .syms = &jpeg_dc_syms },
        .{ .id = 0x10, .bits = &jpeg_ac_lum_bits, .syms = &jpeg_ac_lum_syms },
        .{ .id = 0x01, .bits = &jpeg_dc_chr_bits, .syms = &jpeg_dc_syms },
        .{ .id = 0x11, .bits = &jpeg_ac_chr_bits, .syms = &jpeg_ac_chr_syms },
    };
    for (dht_tables) |t| {
        jpegMarker(&jb, 0xC4);
        jpegBe16(&jb, @intCast(2 + 1 + 16 + t.syms.len));
        jpegPush(&jb, t.id);
        for (t.bits) |b| jpegPush(&jb, b);
        for (t.syms) |s| jpegPush(&jb, s);
    }
    jpegMarker(&jb, 0xDA);
    jpegBe16(&jb, 12);
    jpegPush(&jb, 3);
    jpegPush(&jb, 1);
    jpegPush(&jb, 0x00);
    jpegPush(&jb, 2);
    jpegPush(&jb, 0x11);
    jpegPush(&jb, 3);
    jpegPush(&jb, 0x11);
    jpegPush(&jb, 0);
    jpegPush(&jb, 63);
    jpegPush(&jb, 0);
    var pred_y: i32 = 0;
    var pred_cb: i32 = 0;
    var pred_cr: i32 = 0;
    var my: c_int = 0;
    while (my < v.h) : (my += 16) {
        var mx: c_int = 0;
        while (mx < v.w) : (mx += 16) {
            for (0..2) |by| {
                for (0..2) |bx| {
                    var samples: [64]f32 = @splat(0);
                    for (0..8) |yy| {
                        for (0..8) |xx| {
                            const px = mx + @as(c_int, @intCast(bx * 8 + xx));
                            const py = my + @as(c_int, @intCast(by * 8 + yy));
                            samples[yy * 8 + xx] = jpegPixelYcbcr(pixels, v.w, v.h, px, py, v.alpha_enabled)[0] - 128.0;
                        }
                    }
                    jpegEncodeBlock(&jb, &samples, &q_lum, &dc_lum, &ac_lum, &pred_y);
                }
            }
            for (1..3) |comp_idx| {
                var samples: [64]f32 = @splat(0);
                for (0..8) |yy| {
                    for (0..8) |xx| {
                        var sum: f32 = 0;
                        for (0..2) |dy| {
                            for (0..2) |dx| {
                                const px = mx + @as(c_int, @intCast(xx * 2 + dx));
                                const py = my + @as(c_int, @intCast(yy * 2 + dy));
                                sum += jpegPixelYcbcr(pixels, v.w, v.h, px, py, v.alpha_enabled)[comp_idx];
                            }
                        }
                        samples[yy * 8 + xx] = sum * 0.25 - 128.0;
                    }
                }
                if (comp_idx == 1) {
                    jpegEncodeBlock(&jb, &samples, &q_chr, &dc_chr, &ac_chr, &pred_cb);
                } else {
                    jpegEncodeBlock(&jb, &samples, &q_chr, &dc_chr, &ac_chr, &pred_cr);
                }
            }
        }
    }
    jpegFlushBits(&jb);
    jpegMarker(&jb, 0xD9);
    if (jb.failed or jb.data == null) {
        canvasBudgetSub(jb.cap);
        c.free(@ptrCast(jb.data));
        return abi.ERR_OOM;
    }
    if (!canvasBufRegisterCounted(@ptrCast(jb.data.?), jb.cap)) {
        canvasBudgetSub(jb.cap);
        c.free(@ptrCast(jb.data));
        return abi.ERR_OOM;
    }
    o.* = jb.data;
    ol.* = jb.len;
    return abi.OK;
}
fn dataUrlFromBytes(prefix: []const u8, data: [*]const u8, data_len: usize, out: ?*?[*:0]u8) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const b64_len = ((data_len + 2) / 3) * 4;
    const total = prefix.len + b64_len + 1;
    if (!canvasBudgetAdd(total)) return abi.ERR_OOM;
    const raw = c.malloc(total) orelse {
        canvasBudgetSub(total);
        return abi.ERR_OOM;
    };
    if (!canvasBufRegisterCounted(raw, total)) {
        canvasBudgetSub(total);
        c.free(raw);
        return abi.ERR_OOM;
    }
    const buf: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(buf, prefix.ptr, prefix.len);
    const table = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var i: usize = 0;
    var w = prefix.len;
    while (i < data_len) : (i += 3) {
        const b0: u32 = data[i];
        const b1: u32 = if (i + 1 < data_len) data[i + 1] else 0;
        const b2: u32 = if (i + 2 < data_len) data[i + 2] else 0;
        buf[w] = table[(b0 >> 2) & 63];
        buf[w + 1] = table[((b0 & 3) << 4 | b1 >> 4) & 63];
        buf[w + 2] = if (i + 1 < data_len) table[((b1 & 15) << 2 | b2 >> 6) & 63] else '=';
        buf[w + 3] = if (i + 2 < data_len) table[b2 & 63] else '=';
        w += 4;
    }
    buf[w] = 0;
    o.* = @ptrCast(buf);
    return abi.OK;
}
export fn if_canvas_to_data_url_jpeg(cv: ?*const Canvas, quality: f32, out: ?*?[*:0]u8) callconv(.c) c_int {
    var jpg: ?[*]u8 = null;
    var jpg_len: usize = 0;
    const rc = if_canvas_encode_jpeg(cv, quality, &jpg, &jpg_len);
    if (rc != abi.OK) return rc;
    defer if_canvas_free_buffer(@ptrCast(jpg));
    const data = jpg orelse return abi.ERR_OOM;
    return dataUrlFromBytes("data:image/jpeg;base64,", data, jpg_len, out);
}

export fn if_canvas_draw_image_rgba(cv: ?*Canvas, rgba: ?[*]const u8, sw: c_int, sh: c_int, sx: f32, sy: f32, sww: f32, shh: f32, dx: f32, dy: f32, dw: f32, dh: f32) callconv(.c) c_int {
    const src = rgba orelse return abi.ERR_INVALID;
    if (sw <= 0 or sh <= 0 or sw > 16384 or sh > 16384 or @as(i64, sw) * @as(i64, sh) > 33554432) return abi.ERR_INVALID;
    const n = @as(usize, @intCast(sw)) * @as(usize, @intCast(sh));
    if (!canvasBudgetAdd(n * @sizeOf(u32))) return abi.ERR_OOM;
    const raw = c.malloc(n * @sizeOf(u32)) orelse {
        canvasBudgetSub(n * @sizeOf(u32));
        return abi.ERR_OOM;
    };
    defer {
        canvasBudgetSub(n * @sizeOf(u32));
        c.free(raw);
    }
    const pixels: [*]u32 = @ptrCast(@alignCast(raw));
    for (0..n) |i| {
        pixels[i] = (@as(u32, src[i * 4]) << 24) | (@as(u32, src[i * 4 + 1]) << 16) | (@as(u32, src[i * 4 + 2]) << 8) | @as(u32, src[i * 4 + 3]);
    }
    return if_canvas_draw_image(cv, pixels, sw, sh, sx, sy, sww, shh, dx, dy, dw, dh);
}
export fn if_pattern_new_rgba(rgba: ?[*]const u8, w: c_int, h: c_int, repeat: c_int) callconv(.c) ?*Pattern {
    const src = rgba orelse return null;
    if (w <= 0 or h <= 0 or w > 16384 or h > 16384 or @as(i64, w) * @as(i64, h) > 33554432) return null;
    const n = @as(usize, @intCast(w)) * @as(usize, @intCast(h));
    if (!canvasBudgetAdd(n * @sizeOf(u32))) return null;
    const raw = c.malloc(n * @sizeOf(u32)) orelse {
        canvasBudgetSub(n * @sizeOf(u32));
        return null;
    };
    defer {
        canvasBudgetSub(n * @sizeOf(u32));
        c.free(raw);
    }
    const pixels: [*]u32 = @ptrCast(@alignCast(raw));
    for (0..n) |i| {
        pixels[i] = (@as(u32, src[i * 4]) << 24) | (@as(u32, src[i * 4 + 1]) << 16) | (@as(u32, src[i * 4 + 2]) << 8) | @as(u32, src[i * 4 + 3]);
    }
    return if_pattern_new(pixels, w, h, repeat);
}
export fn if_gradient_add_stop_color(g: ?*Gradient, offset: f32, text: ?[*:0]const u8) callconv(.c) c_int {
    var rgba: u32 = 0;
    const rc = if_canvas_parse_color(text, &rgba);
    if (rc != abi.OK) return rc;
    return if_gradient_add_stop(g, offset, rgba);
}
export fn if_canvas_pixels_rgba(cv: ?*const Canvas, out: ?[*]u8, cap: usize) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const pixels = v.pixels orelse return abi.ERR_INVALID;
    const n = @as(usize, @intCast(if (v.w > 0) v.w else 0)) * @as(usize, @intCast(if (v.h > 0) v.h else 0));
    if (cap < n * 4) return abi.ERR_INVALID;
    for (0..n) |i| {
        const col = pixels[i];
        o[i * 4] = @intCast((col >> 24) & 0xFF);
        o[i * 4 + 1] = @intCast((col >> 16) & 0xFF);
        o[i * 4 + 2] = @intCast((col >> 8) & 0xFF);
        o[i * 4 + 3] = @intCast(col & 0xFF);
    }
    return abi.OK;
}

const CanvasNodeEntry = struct {
    node: ?*anyopaque = null,
    cv: ?*Canvas = null,
};
var canvas_nodes: [256]CanvasNodeEntry = @splat(.{});
export fn if_canvas_register_node(cv: ?*Canvas, node: ?*anyopaque) callconv(.c) c_int {
    const v = cv orelse return abi.ERR_INVALID;
    if (!v.alive) return abi.ERR_INVALID;
    const n = node orelse return abi.ERR_INVALID;
    var free_slot: ?usize = null;
    for (0..canvas_nodes.len) |i| {
        if (canvas_nodes[i].node == n) {
            canvas_nodes[i].cv = v;
            return abi.OK;
        }
        if (canvas_nodes[i].node == null and free_slot == null) free_slot = i;
    }
    const slot = free_slot orelse return abi.ERR_OOM;
    canvas_nodes[slot] = .{ .node = n, .cv = v };
    return abi.OK;
}
export fn if_canvas_for_node(node: ?*const anyopaque) callconv(.c) ?*Canvas {
    const n = node orelse return null;
    for (0..canvas_nodes.len) |i| {
        if (canvas_nodes[i].node == @constCast(n)) return canvas_nodes[i].cv;
    }
    return null;
}
fn mimeEqCi(text: [*:0]const u8, want: []const u8) bool {
    var i: usize = 0;
    while (i < want.len) : (i += 1) {
        var ch = text[i];
        if (ch >= 'A' and ch <= 'Z') ch += 32;
        if (ch != want[i]) return false;
    }
    return text[want.len] == 0 or text[want.len] == ';';
}
export fn if_canvas_encode(cv: ?*const Canvas, mime: ?[*:0]const u8, quality: f32, out: ?*?[*]u8, out_len: ?*usize, out_mime: ?*?[*:0]const u8) callconv(.c) c_int {
    if (mime) |m| {
        if (mimeEqCi(m, "image/jpeg") or mimeEqCi(m, "image/jpg")) {
            if (out_mime) |om| om.* = "image/jpeg";
            return if_canvas_encode_jpeg(cv, quality, out, out_len);
        }
    }
    if (out_mime) |om| om.* = "image/png";
    return if_canvas_encode_png(cv, out, out_len);
}
export fn if_canvas_to_data_url(cv: ?*const Canvas, mime: ?[*:0]const u8, quality: f32, out: ?*?[*:0]u8) callconv(.c) c_int {
    if (mime) |m| {
        if (mimeEqCi(m, "image/jpeg") or mimeEqCi(m, "image/jpg")) {
            return if_canvas_to_data_url_jpeg(cv, quality, out);
        }
    }
    return if_canvas_to_data_url_png(cv, out);
}
