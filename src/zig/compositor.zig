const abi = @import("abi.zig");
const c = abi.c;
extern "c" fn floorf(x: f32) f32;
extern "c" fn sinf(x: f32) f32;
extern "c" fn cosf(x: f32) f32;
const Rect = extern struct { x: f32 = 0, y: f32 = 0, w: f32 = 0, h: f32 = 0 };
const DrawCmd = extern struct {
    layer_id: c_uint = 0,
    pixels: ?[*]const u32 = null,
    width: c_int = 0,
    height: c_int = 0,
    transform: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    opacity: f32 = 1,
    clip: Rect = .{},
};
const GpuFn = *const fn (?*anyopaque, ?[*]const DrawCmd, usize, ?[*]u32, c_int, c_int, Rect) callconv(.c) c_int;
const GpuRegionFn = *const fn (?*anyopaque, ?[*]const DrawCmd, usize, ?[*]u32, c_int, c_int, ?[*]const Rect, usize) callconv(.c) c_int;
const RasterFn = *const fn (?*anyopaque, ?*Layer, Rect, ?[*]u32, c_int) callconv(.c) c_int;
const HitSnap = struct {
    child: ?*Layer = null,
    vals: [18]u32 = @splat(0),
    key: u64 = 0,
    flags: u32 = 0,
};
const Layer = struct {
    comp: ?*Compositor = null,
    id: c_uint = 0,
    parent: ?*Layer = null,
    children: ?[*]?*Layer = null,
    child_len: usize = 0,
    child_cap: usize = 0,
    w: c_int = 0,
    h: c_int = 0,
    pixels: ?[*]u32 = null,
    x: f32 = 0,
    y: f32 = 0,
    opacity: f32 = 1,
    visible: bool = true,
    m: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    has_clip: bool = false,
    clip: Rect = .{},
    tile_dirty: ?[*]bool = null,
    raster_fn: ?RasterFn = null,
    raster_ud: ?*anyopaque = null,
    blend_mode: c_int = 0,
    filter_blur: f32 = 0,
    filter_brightness: f32 = 1,
    filter_contrast: f32 = 1,
    filter_grayscale: f32 = 0,
    filter_opacity: f32 = 1,
    filter_saturate: f32 = 1,
    filter_sepia: f32 = 0,
    filter_invert: f32 = 0,
    filter_hue: f32 = 0,
    shadow_dx: f32 = 0,
    shadow_dy: f32 = 0,
    shadow_blur: f32 = 0,
    shadow_color: u32 = 0,
    backdrop_blur: f32 = 0,
    backdrop_brightness: f32 = 1,
    backdrop_contrast: f32 = 1,
    backdrop_grayscale: f32 = 0,
    backdrop_sepia: f32 = 0,
    backdrop_invert: f32 = 0,
    backdrop_opacity: f32 = 1,
    backdrop_saturate: f32 = 1,
    backdrop_hue: f32 = 0,
    corner_radius: f32 = 0,
    corner_radii: [4]f32 = .{ 0, 0, 0, 0 },
    mask: ?*Layer = null,
    mask_mode: c_int = 0,
    z_index: c_int = 0,
    promoted: bool = false,
    isolation: bool = false,
    scroll_x: f32 = 0,
    scroll_y: f32 = 0,
    origin_x: f32 = 0,
    origin_y: f32 = 0,
    has_origin: bool = false,
    anim_active: bool = false,
    anim_t: f32 = 0,
    anim_duration: f32 = 0,
    anim_easing: c_int = 0,
    anim_from_opacity: f32 = 1,
    anim_to_opacity: f32 = 1,
    anim_from_x: f32 = 0,
    anim_to_x: f32 = 0,
    anim_from_y: f32 = 0,
    anim_to_y: f32 = 0,
    texture_id: c_uint = 0,
    texture_dirty: bool = true,
    overflow_hidden: bool = false,
    backface_hidden: bool = false,
    pointer_events: bool = true,
    has_3d: bool = false,
    m4: [16]f32 = .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 },
    preserve_3d: bool = false,
    perspective: f32 = 0,
    perspective_origin_x: f32 = 0,
    perspective_origin_y: f32 = 0,
    has_perspective_origin: bool = false,
    mask_offset_x: f32 = 0,
    mask_offset_y: f32 = 0,
    mask_scale_x: f32 = 1,
    mask_scale_y: f32 = 1,
    anim_use_bezier: bool = false,
    anim_bezier: [4]f32 = .{ 0.25, 0.1, 0.25, 1 },
    anim_has_transform: bool = false,
    anim_from_m: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    anim_to_scale: f32 = 1,
    anim_to_rotation: f32 = 0,
    destroy_pending: bool = false,
    rasterizing: bool = false,
    mask_refs: usize = 0,
    region_stamp: u64 = 0,
    region_hit: bool = false,
    region_grow: f32 = 0,
    layer_index: usize = 0,
    layer_listed: bool = false,
    anim_listed: bool = false,
    anim_index: usize = 0,
    pending_index: usize = 0,
    pending_listed: bool = false,
    order_id_gen: u64 = 0,
    order_id_valid: bool = false,
    order_cache: ?[*]usize = null,
    order_cache_keys: ?[*]f64 = null,
    order_cache_children: ?[*]?*Layer = null,
    order_cache_len: usize = 0,
    order_cache_3d: bool = false,
    order_retired: ?[*]usize = null,
    order_retired_keys: ?[*]f64 = null,
    order_retired_children: ?[*]?*Layer = null,
    hit_snap: ?[*]HitSnap = null,
    hit_snap_len: usize = 0,
    hit_disabled: bool = false,
    hit_chain3d: bool = false,
    hit_preserve: bool = false,
    hit_boxes: ?[*][4]f32 = null,
    hit_rank: ?[*]u32 = null,
    hit_grid_off: ?[*]u32 = null,
    hit_grid_ent: ?[*]u32 = null,
    hit_big: ?[*]u32 = null,
    hit_big_len: usize = 0,
    hit_rest: ?[*]u32 = null,
    hit_rest_len: usize = 0,
    hit_bounds: [4]f32 = .{ 0, 0, 0, 0 },
    hit_cell_w: f32 = 0,
    hit_cell_h: f32 = 0,
    child_gen: u64 = 0,
    hit_gen: u64 = 0,
    hit_anc: u64 = 0,
    order_gen: u64 = 0,
    order_anc: u64 = 0,
    damage_stamp: u64 = 0,
};
const Compositor = struct {
    w: c_int = 0,
    h: c_int = 0,
    tile_size: c_int = 128,
    root: ?*Layer = null,
    background: u32 = 0,
    gpu_fn: ?GpuFn = null,
    gpu_region_fn: ?GpuRegionFn = null,
    gpu_ud: ?*anyopaque = null,
    gpu_region_ud: ?*anyopaque = null,
    gpu_enabled: bool = false,
    gpu_region_enabled: bool = false,
    damage: ?[*]Rect = null,
    damage_len: usize = 0,
    damage_cap: usize = 0,
    next_id: c_uint = 1,
    layers: ?[*]?*Layer = null,
    layer_len: usize = 0,
    layer_cap: usize = 0,
    gpu_backend: c_int = 0,
    frame_count: usize = 0,
    gpu_frame_count: usize = 0,
    software_frame_count: usize = 0,
    vsync_enabled: bool = true,
    device_pixel_ratio: f32 = 1,
    layer_hole: usize = 0,
    anim_count: usize = 0,
    compositing: bool = false,
    damage_gen: u64 = 0,
    layer_holes: usize = 0,
    group_live_bytes: usize = 0,
    group_budget_bytes: usize = 128 * 1024 * 1024,
    anim_layers: ?[*]?*Layer = null,
    anim_len: usize = 0,
    anim_cap: usize = 0,
    anim_unlisted: bool = false,
    collect_gen: u64 = 0,
    destroy_pending_count: usize = 0,
    damage_phase: u64 = 0,
    pending_layers: ?[*]?*Layer = null,
    pending_len: usize = 0,
    pending_cap: usize = 0,
    pending_unlisted: bool = false,
    damage_lost: bool = false,
};
fn touchLayer(layer: *Layer) void {
    layer.child_gen +%= 1;
    if (layer.parent) |par| par.child_gen +%= 1;
}
fn ancFingerprint(layer: *Layer) u64 {
    var h: u64 = 1469598103934665603;
    var cur: ?*Layer = layer;
    var depth: usize = 0;
    while (cur) |node| : (cur = node.parent) {
        depth += 1;
        if (depth > 512) break;
        h = (h ^ @as(u64, @intFromBool(node.preserve_3d))) *% 1099511628211;
        h = (h ^ @as(u64, @intFromBool(node.has_3d))) *% 1099511628211;
        h = (h ^ @as(u64, @as(u32, @bitCast(node.perspective)))) *% 1099511628211;
        h = (h ^ @as(u64, @as(u32, @bitCast(node.perspective_origin_x)))) *% 1099511628211;
        h = (h ^ @as(u64, @as(u32, @bitCast(node.perspective_origin_y)))) *% 1099511628211;
        h = (h ^ @as(u64, @intFromBool(node.has_perspective_origin))) *% 1099511628211;
        h = (h ^ @as(u64, @bitCast(@as(i64, node.w)))) *% 1099511628211;
        h = (h ^ @as(u64, @bitCast(@as(i64, node.h)))) *% 1099511628211;
        if (node.has_3d) {
            for (0..16) |i| h = (h ^ @as(u64, @as(u32, @bitCast(node.m4[i])))) *% 1099511628211;
        }
    }
    return h;
}
fn clampf(v: f32, lo: f32, hi: f32) f32 {
    if (v != v) return lo;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn absf(v: f32) f32 {
    return if (v < 0) -v else v;
}
fn finiteF(v: f32) bool {
    return v == v and absf(v) < 3.4028235e38;
}
fn saneF(v: f32, lo: f32, hi: f32, fallback: f32) f32 {
    if (!(v >= lo)) return if (v == v and v < lo) lo else fallback;
    if (v > hi) return hi;
    return v;
}
fn ensure(comptime T: type, items: *?[*]T, len: usize, cap: *usize) bool {
    if (cap.* > 1 << 20) return false;
    if (len < cap.*) return items.* != null;
    if (len >= 1 << 20) return false;
    var nc: usize = if (cap.* == 0) 8 else cap.* * 2;
    while (nc <= len) nc *= 2;
    if (nc > (1 << 20)) nc = 1 << 20;
    const raw = c.realloc(@ptrCast(items.*), nc * @sizeOf(T)) orelse return false;
    items.* = @ptrCast(@alignCast(raw));
    cap.* = nc;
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
fn invert(m: [6]f32, out: *[6]f32) bool {
    const det = m[0] * m[3] - m[1] * m[2];
    if (!finiteF(det) or absf(det) < 1.0e-12) return false;
    out[0] = m[3] / det;
    out[1] = -m[1] / det;
    out[2] = -m[2] / det;
    out[3] = m[0] / det;
    out[4] = (m[2] * m[5] - m[3] * m[4]) / det;
    out[5] = (m[1] * m[4] - m[0] * m[5]) / det;
    return true;
}
fn layerLocalMatrix(layer: *Layer) [6]f32 {
    if (layer.has_origin) {
        const ox = layer.origin_x;
        const oy = layer.origin_y;
        const with_origin = mul(mul(.{ 1, 0, 0, 1, ox, oy }, layer.m), .{ 1, 0, 0, 1, -ox, -oy });
        return mul(.{ 1, 0, 0, 1, layer.x, layer.y }, with_origin);
    }
    return mul(.{ 1, 0, 0, 1, layer.x, layer.y }, layer.m);
}
fn layerWorldMatrix(layer: *Layer) [6]f32 {
    var m = layerLocalMatrix(layer);
    var p = layer.parent;
    var depth: usize = 0;
    while (p) |par| {
        depth += 1;
        if (depth > 512) break;
        m = mul(mul(layerLocalMatrix(par), .{ 1, 0, 0, 1, -par.scroll_x, -par.scroll_y }), m);
        p = par.parent;
    }
    return m;
}
fn layerWorldOpacity(layer: *Layer) f32 {
    var o = layer.opacity;
    var p = layer.parent;
    var depth: usize = 0;
    while (p) |par| {
        depth += 1;
        if (depth > 512) break;
        o *= par.opacity;
        p = par.parent;
    }
    return clampf(o, 0, 1);
}
fn layerWorldVisible(layer: *Layer) bool {
    if (!layer.visible) return false;
    var p = layer.parent;
    var depth: usize = 0;
    while (p) |par| {
        depth += 1;
        if (depth > 512) return false;
        if (!par.visible) return false;
        p = par.parent;
    }
    return true;
}
fn mul4(a: [16]f32, b: [16]f32) [16]f32 {
    var r: [16]f32 = @splat(0);
    for (0..4) |col| {
        for (0..4) |row| {
            var sum: f32 = 0;
            for (0..4) |k| sum += a[k * 4 + row] * b[col * 4 + k];
            r[col * 4 + row] = sum;
        }
    }
    return r;
}
fn effectiveM4(layer: *Layer) [16]f32 {
    var eff: [16]f32 = if (layer.has_3d) layer.m4 else .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 };
    var p = layer.parent;
    var depth: usize = 0;
    while (p) |par| {
        depth += 1;
        if (depth > 512) break;
        if (!par.preserve_3d) break;
        if (par.has_3d) eff = mul4(par.m4, eff);
        p = par.parent;
    }
    return eff;
}
fn layerEffective3d(layer: *Layer) bool {
    if (layer.has_3d) return true;
    var p = layer.parent;
    var depth: usize = 0;
    while (p) |par| {
        depth += 1;
        if (depth > 512) return false;
        if (!par.preserve_3d) return false;
        if (par.has_3d) return true;
        p = par.parent;
    }
    return false;
}
const PerspectiveInfo = struct { d: f32 = 0, ox: f32 = 0, oy: f32 = 0 };
fn perspectiveOf(layer: *Layer) PerspectiveInfo {
    const par = layer.parent orelse return .{};
    if (!(par.perspective > 0) or !finiteF(par.perspective)) return .{};
    const pox = if (par.has_perspective_origin) par.perspective_origin_x else @as(f32, @floatFromInt(par.w)) * 0.5;
    const poy = if (par.has_perspective_origin) par.perspective_origin_y else @as(f32, @floatFromInt(par.h)) * 0.5;
    const ox = if (layer.has_origin) layer.origin_x else @as(f32, @floatFromInt(layer.w)) * 0.5;
    const oy = if (layer.has_origin) layer.origin_y else @as(f32, @floatFromInt(layer.h)) * 0.5;
    return .{ .d = par.perspective, .ox = pox - layer.x - ox, .oy = poy - layer.y - oy };
}
fn layerDepth(layer: *Layer) f32 {
    if (!layerEffective3d(layer)) return 0;
    const m = effectiveM4(layer);
    const persp = perspectiveOf(layer);
    const ox = if (layer.has_origin) layer.origin_x else @as(f32, @floatFromInt(layer.w)) * 0.5;
    const oy = if (layer.has_origin) layer.origin_y else @as(f32, @floatFromInt(layer.h)) * 0.5;
    const w = @as(f32, @floatFromInt(layer.w));
    const h = @as(f32, @floatFromInt(layer.h));
    const corners = [4][2]f32{ .{ -ox, -oy }, .{ w - ox, -oy }, .{ w - ox, h - oy }, .{ -ox, h - oy } };
    var sum: f32 = 0;
    var cnt: f32 = 0;
    for (corners) |cn| {
        const pz = m[2] * cn[0] + m[6] * cn[1] + m[14];
        var pw = m[3] * cn[0] + m[7] * cn[1] + m[15];
        if (persp.d > 0) pw -= pz / persp.d;
        if (!(pw > 1.0e-9) or !finiteF(pw) or !finiteF(pz)) continue;
        sum += pz / pw;
        cnt += 1;
    }
    if (cnt == 0 or !finiteF(sum)) return if (finiteF(m[14])) m[14] else 0;
    return sum / cnt;
}
fn projectLocal(layer: *Layer, lx: f32, ly: f32, out: *[2]f32) bool {
    const ox = if (layer.has_origin) layer.origin_x else @as(f32, @floatFromInt(layer.w)) * 0.5;
    const oy = if (layer.has_origin) layer.origin_y else @as(f32, @floatFromInt(layer.h)) * 0.5;
    const x = lx - ox;
    const y = ly - oy;
    const m = effectiveM4(layer);
    const persp = perspectiveOf(layer);
    var px = m[0] * x + m[4] * y + m[12];
    var py = m[1] * x + m[5] * y + m[13];
    const pz = m[2] * x + m[6] * y + m[14];
    var pw = m[3] * x + m[7] * y + m[15];
    if (persp.d > 0) {
        px -= persp.ox * pz / persp.d;
        py -= persp.oy * pz / persp.d;
        pw -= pz / persp.d;
    }
    if (!(pw > 1.0e-9) or !finiteF(pw) or !finiteF(px) or !finiteF(py)) return false;
    out[0] = px / pw + ox;
    out[1] = py / pw + oy;
    return finiteF(out[0]) and finiteF(out[1]);
}
fn unprojectLocal(layer: *Layer, qx: f32, qy: f32, out: *[2]f32) bool {
    const ox = if (layer.has_origin) layer.origin_x else @as(f32, @floatFromInt(layer.w)) * 0.5;
    const oy = if (layer.has_origin) layer.origin_y else @as(f32, @floatFromInt(layer.h)) * 0.5;
    const m = effectiveM4(layer);
    const persp = perspectiveOf(layer);
    const inv_d: f32 = if (persp.d > 0) 1.0 / persp.d else 0;
    const qx2 = qx - ox;
    const qy2 = qy - oy;
    const a00 = (m[0] - persp.ox * m[2] * inv_d) - qx2 * (m[3] - m[2] * inv_d);
    const a01 = (m[4] - persp.ox * m[6] * inv_d) - qx2 * (m[7] - m[6] * inv_d);
    const b0 = qx2 * (m[15] - m[14] * inv_d) - (m[12] - persp.ox * m[14] * inv_d);
    const a10 = (m[1] - persp.oy * m[2] * inv_d) - qy2 * (m[3] - m[2] * inv_d);
    const a11 = (m[5] - persp.oy * m[6] * inv_d) - qy2 * (m[7] - m[6] * inv_d);
    const b1 = qy2 * (m[15] - m[14] * inv_d) - (m[13] - persp.oy * m[14] * inv_d);
    const det = a00 * a11 - a01 * a10;
    if (!finiteF(det) or absf(det) < 1.0e-12) return false;
    out[0] = (b0 * a11 - a01 * b1) / det + ox;
    out[1] = (a00 * b1 - b0 * a10) / det + oy;
    return finiteF(out[0]) and finiteF(out[1]);
}
fn layerProjectedBounds(layer: *Layer, parent_m: [6]f32) Rect {
    const w = @as(f32, @floatFromInt(layer.w));
    const h = @as(f32, @floatFromInt(layer.h));
    const corners = [4][2]f32{ .{ 0, 0 }, .{ w, 0 }, .{ w, h }, .{ 0, h } };
    var minx: f32 = 1.0e30;
    var miny: f32 = 1.0e30;
    var maxx: f32 = -1.0e30;
    var maxy: f32 = -1.0e30;
    var any = false;
    var behind = false;
    for (corners) |cn| {
        var q: [2]f32 = undefined;
        if (!projectLocal(layer, cn[0], cn[1], &q)) {
            behind = true;
            continue;
        }
        const sx = parent_m[0] * (q[0] + layer.x) + parent_m[2] * (q[1] + layer.y) + parent_m[4];
        const sy = parent_m[1] * (q[0] + layer.x) + parent_m[3] * (q[1] + layer.y) + parent_m[5];
        if (!(sx > -1.0e7 and sx < 1.0e7 and sy > -1.0e7 and sy < 1.0e7)) return .{ .x = -1.0e6, .y = -1.0e6, .w = 2.0e6, .h = 2.0e6 };
        if (sx < minx) minx = sx;
        if (sy < miny) miny = sy;
        if (sx > maxx) maxx = sx;
        if (sy > maxy) maxy = sy;
        any = true;
    }
    if (!any) return .{ .x = 0, .y = 0, .w = 0, .h = 0 };
    if (behind) return .{ .x = -1.0e6, .y = -1.0e6, .w = 2.0e6, .h = 2.0e6 };
    return .{ .x = minx, .y = miny, .w = maxx - minx, .h = maxy - miny };
}
fn tileCols(comp: *Compositor, layer: *Layer) c_int {
    if (layer.w <= 0) return 0;
    return @divTrunc(layer.w + comp.tile_size - 1, comp.tile_size);
}
fn tileRows(comp: *Compositor, layer: *Layer) c_int {
    if (layer.h <= 0) return 0;
    return @divTrunc(layer.h + comp.tile_size - 1, comp.tile_size);
}
fn allocTiles(layer: *Layer) bool {
    const comp = layer.comp orelse return false;
    c.free(@ptrCast(layer.tile_dirty));
    layer.tile_dirty = null;
    const n = @as(usize, @intCast(tileCols(comp, layer))) * @as(usize, @intCast(tileRows(comp, layer)));
    if (n == 0 or n > 262144) return true;
    const raw = c.malloc(n * @sizeOf(bool)) orelse return false;
    layer.tile_dirty = @ptrCast(@alignCast(raw));
    for (0..n) |i| (layer.tile_dirty orelse unreachable)[i] = true;
    return true;
}
fn finiteRect(rect: Rect) bool {
    return rect.x == rect.x and rect.y == rect.y and rect.w == rect.w and rect.h == rect.h and
        absf(rect.x) < 1.0e7 and absf(rect.y) < 1.0e7 and absf(rect.w) < 1.0e7 and absf(rect.h) < 1.0e7;
}
const Region = struct {
    rects: ?[*]const Rect = null,
    len: usize = 0,
    bounds: Rect = .{},
};
fn regionFromRect(rect: *const Rect) Region {
    return .{ .rects = @ptrCast(rect), .len = 1, .bounds = rect.* };
}
fn regionContains(region: Region, cx: f32, cy: f32) bool {
    const b = region.bounds;
    if (cx < b.x or cx >= b.x + b.w or cy < b.y or cy >= b.y + b.h) return false;
    if (region.len <= 1) return true;
    const rects = region.rects orelse return true;
    for (0..region.len) |i| {
        const r = rects[i];
        if (cx >= r.x and cx < r.x + r.w and cy >= r.y and cy < r.y + r.h) return true;
    }
    return false;
}
fn regionRowSpans(region: Region, cy: f32, out: *[64][2]f32) usize {
    const b = region.bounds;
    if (cy < b.y or cy >= b.y + b.h) return 0;
    if (region.len <= 1) {
        out[0] = .{ b.x, b.x + b.w };
        return 1;
    }
    const rects = region.rects orelse {
        out[0] = .{ b.x, b.x + b.w };
        return 1;
    };
    var n: usize = 0;
    for (0..@min(region.len, 64)) |i| {
        const r = rects[i];
        if (cy >= r.y and cy < r.y + r.h) {
            out[n] = .{ r.x, r.x + r.w };
            n += 1;
        }
    }
    return n;
}
fn regionIntersects(region: Region, r: Rect) bool {
    if (!finiteRect(r) or r.w <= 0 or r.h <= 0) return false;
    const b = region.bounds;
    if (r.x + r.w < b.x or r.x > b.x + b.w or r.y + r.h < b.y or r.y > b.y + b.h) return false;
    if (region.len <= 1) return true;
    const rects = region.rects orelse return true;
    for (0..region.len) |i| {
        const d = rects[i];
        if (r.x + r.w >= d.x and r.x <= d.x + d.w and r.y + r.h >= d.y and r.y <= d.y + d.h) return true;
    }
    return false;
}
fn damageCollapse(comp: *Compositor, rect: Rect) void {
    if (comp.damage == null and !ensure(Rect, &comp.damage, 0, &comp.damage_cap)) {
        comp.damage_lost = true;
        return;
    }
    const items = comp.damage orelse {
        comp.damage_lost = true;
        return;
    };
    if (comp.damage_len == 0) {
        if (comp.damage_cap == 0) {
            comp.damage_lost = true;
            return;
        }
        items[0] = rect;
        comp.damage_len = 1;
        return;
    }
    var merged = rect;
    for (0..comp.damage_len) |i| {
        const d = items[i];
        const x0 = @min(merged.x, d.x);
        const y0 = @min(merged.y, d.y);
        const x1 = @max(merged.x + merged.w, d.x + d.w);
        const y1 = @max(merged.y + merged.h, d.y + d.h);
        merged = .{ .x = x0, .y = y0, .w = x1 - x0, .h = y1 - y0 };
    }
    items[0] = merged;
    comp.damage_len = 1;
}
fn addDamage(comp: *Compositor, rect: Rect) void {
    comp.damage_gen +%= 1;
    addDamageInner(comp, rect);
}
fn addDamageInner(comp: *Compositor, rect: Rect) void {
    if (!finiteRect(rect)) {
        if (comp.w > 0 and comp.h > 0) {
            damageCollapse(comp, .{ .x = 0, .y = 0, .w = @floatFromInt(comp.w), .h = @floatFromInt(comp.h) });
        } else {
            comp.damage_lost = true;
        }
        return;
    }
    if (rect.w <= 0 or rect.h <= 0) return;
    var r = Rect{ .x = floorf(rect.x) - 1, .y = floorf(rect.y) - 1, .w = floorf(rect.x + rect.w) + 2 - floorf(rect.x), .h = floorf(rect.y + rect.h) + 2 - floorf(rect.y) };
    if (r.x < 0) {
        r.w += r.x;
        r.x = 0;
    }
    if (r.y < 0) {
        r.h += r.y;
        r.y = 0;
    }
    if (r.x + r.w > @as(f32, @floatFromInt(comp.w))) r.w = @as(f32, @floatFromInt(comp.w)) - r.x;
    if (r.y + r.h > @as(f32, @floatFromInt(comp.h))) r.h = @as(f32, @floatFromInt(comp.h)) - r.y;
    if (r.w <= 0 or r.h <= 0) return;
    if (r.x <= 0 and r.y <= 0 and r.w >= @as(f32, @floatFromInt(comp.w)) and r.h >= @as(f32, @floatFromInt(comp.h))) {
        if (!ensure(Rect, &comp.damage, 0, &comp.damage_cap)) {
            damageCollapse(comp, .{ .x = 0, .y = 0, .w = @floatFromInt(comp.w), .h = @floatFromInt(comp.h) });
            return;
        }
        (comp.damage orelse return)[0] = .{ .x = 0, .y = 0, .w = @floatFromInt(comp.w), .h = @floatFromInt(comp.h) };
        comp.damage_len = 1;
        return;
    }
    if (comp.damage_len == 1) {
        if (comp.damage) |items| {
            const d = items[0];
            if (d.x <= 0 and d.y <= 0 and d.w >= @as(f32, @floatFromInt(comp.w)) and d.h >= @as(f32, @floatFromInt(comp.h))) return;
        }
    }
    if (comp.damage) |items| {
        var frags: [32]Rect = undefined;
        var frag_len: usize = 1;
        frags[0] = r;
        var split_ok = true;
        for (0..comp.damage_len) |di| {
            const d = items[di];
            var fi: usize = 0;
            while (fi < frag_len) {
                const f = frags[fi];
                const overlap_x = @min(f.x + f.w, d.x + d.w) - @max(f.x, d.x);
                const overlap_y = @min(f.y + f.h, d.y + d.h) - @max(f.y, d.y);
                if (!(overlap_x > 0 and overlap_y > 0)) {
                    fi += 1;
                    continue;
                }
                frag_len -= 1;
                frags[fi] = frags[frag_len];
                const pieces = [4]Rect{
                    .{ .x = f.x, .y = f.y, .w = d.x - f.x, .h = f.h },
                    .{ .x = d.x + d.w, .y = f.y, .w = f.x + f.w - (d.x + d.w), .h = f.h },
                    .{ .x = @max(f.x, d.x), .y = f.y, .w = @min(f.x + f.w, d.x + d.w) - @max(f.x, d.x), .h = d.y - f.y },
                    .{ .x = @max(f.x, d.x), .y = d.y + d.h, .w = @min(f.x + f.w, d.x + d.w) - @max(f.x, d.x), .h = f.y + f.h - (d.y + d.h) },
                };
                for (pieces) |piece| {
                    if (piece.w > 0 and piece.h > 0) {
                        if (frag_len >= frags.len) {
                            split_ok = false;
                            break;
                        }
                        frags[frag_len] = piece;
                        frag_len += 1;
                    }
                }
                if (!split_ok) break;
            }
            if (!split_ok or frag_len == 0) break;
        }
        if (split_ok) {
            if (frag_len == 0) return;
            if (comp.damage_len + frag_len > 64) {
                damageCollapse(comp, r);
                return;
            }
            if (comp.damage_len + frag_len <= 64) {
                if (!ensure(Rect, &comp.damage, comp.damage_len + frag_len - 1, &comp.damage_cap)) {
                    damageCollapse(comp, r);
                    return;
                }
                const dst = comp.damage orelse return;
                for (0..frag_len) |fi| {
                    dst[comp.damage_len] = frags[fi];
                    comp.damage_len += 1;
                }
                return;
            }
        } else {
            var merged_any = true;
            while (merged_any) {
                merged_any = false;
                var i: usize = 0;
                while (i < comp.damage_len) {
                    const d = items[i];
                    if (r.x >= d.x and r.y >= d.y and r.x + r.w <= d.x + d.w and r.y + r.h <= d.y + d.h) return;
                    const overlap_x = @min(r.x + r.w, d.x + d.w) - @max(r.x, d.x);
                    const overlap_y = @min(r.y + r.h, d.y + d.h) - @max(r.y, d.y);
                    if (overlap_x > 0 and overlap_y > 0) {
                        const x0 = @min(r.x, d.x);
                        const y0 = @min(r.y, d.y);
                        const x1 = @max(r.x + r.w, d.x + d.w);
                        const y1 = @max(r.y + r.h, d.y + d.h);
                        r = .{ .x = x0, .y = y0, .w = x1 - x0, .h = y1 - y0 };
                        comp.damage_len -= 1;
                        items[i] = items[comp.damage_len];
                        merged_any = true;
                        continue;
                    }
                    i += 1;
                }
            }
        }
    }
    if (comp.damage_len >= 64) {
        damageCollapse(comp, r);
        return;
    }
    if (!ensure(Rect, &comp.damage, comp.damage_len, &comp.damage_cap)) {
        damageCollapse(comp, r);
        return;
    }
    (comp.damage orelse return)[comp.damage_len] = r;
    comp.damage_len += 1;
}
fn transformRect(m: [6]f32, r: Rect) Rect {
    const corners = [4][2]f32{
        .{ r.x, r.y },
        .{ r.x + r.w, r.y },
        .{ r.x + r.w, r.y + r.h },
        .{ r.x, r.y + r.h },
    };
    var minx: f32 = 1.0e30;
    var miny: f32 = 1.0e30;
    var maxx: f32 = -1.0e30;
    var maxy: f32 = -1.0e30;
    for (corners) |pt| {
        const x = m[0] * pt[0] + m[2] * pt[1] + m[4];
        const y = m[1] * pt[0] + m[3] * pt[1] + m[5];
        if (x < minx) minx = x;
        if (y < miny) miny = y;
        if (x > maxx) maxx = x;
        if (y > maxy) maxy = y;
    }
    return .{ .x = minx, .y = miny, .w = maxx - minx, .h = maxy - miny };
}
fn invalidateLayerRect(layer: *Layer, rect_in: Rect) void {
    const comp = layer.comp orelse return;
    if (!finiteRect(rect_in)) {
        layer.texture_dirty = true;
        addDamage(comp, .{ .x = 0, .y = 0, .w = @floatFromInt(comp.w), .h = @floatFromInt(comp.h) });
        return;
    }
    if (rect_in.w <= 0 or rect_in.h <= 0) return;
    const rect = Rect{
        .x = clampf(rect_in.x, -1.0e6, 1.0e6),
        .y = clampf(rect_in.y, -1.0e6, 1.0e6),
        .w = clampf(rect_in.w, 0, 2.0e6),
        .h = clampf(rect_in.h, 0, 2.0e6),
    };
    layer.texture_dirty = true;
    const cols = tileCols(comp, layer);
    if (layer.tile_dirty) |dirty| {
        const rows = tileRows(comp, layer);
        if (cols > 0 and rows > 0) {
            const ts = @as(f32, @floatFromInt(comp.tile_size));
            var col0: c_int = @intFromFloat(@floor(rect.x / ts));
            var col1: c_int = @intFromFloat(@floor((rect.x + rect.w - 0.001) / ts));
            var row0: c_int = @intFromFloat(@floor(rect.y / ts));
            var row1: c_int = @intFromFloat(@floor((rect.y + rect.h - 0.001) / ts));
            if (col1 >= 0 and row1 >= 0 and col0 < cols and row0 < rows) {
                if (col0 < 0) col0 = 0;
                if (row0 < 0) row0 = 0;
                if (col1 >= cols) col1 = cols - 1;
                if (row1 >= rows) row1 = rows - 1;
                var row = row0;
                while (row <= row1) : (row += 1) {
                    var col = col0;
                    while (col <= col1) : (col += 1) {
                        dirty[@as(usize, @intCast(row * cols + col))] = true;
                    }
                }
            }
        }
    }
    if (layerEffective3d(layer)) {
        var parent_m: [6]f32 = .{ 1, 0, 0, 1, 0, 0 };
        if (layer.parent) |par| parent_m = mul(layerWorldMatrix(par), .{ 1, 0, 0, 1, -par.scroll_x, -par.scroll_y });
        var b = layerProjectedBounds(layer, parent_m);
        const grow = layerEffectGrow(layer) + ancestorEffectGrow(layer);
        b.x -= 2 + grow;
        b.y -= 2 + grow;
        b.w += 4 + grow * 2;
        b.h += 4 + grow * 2;
        addDamage(comp, b);
    } else {
        addDamage(comp, expandRect(effectWorldRect(layer, layerWorldMatrix(layer), rect), ancestorEffectGrow(layer)));
    }
}
var group_coord_scale: f32 = 1;
fn scaledShadowDx(layer: *Layer) f32 {
    return saneF(layer.shadow_dx, -8192, 8192, 0) * group_coord_scale;
}
fn scaledShadowDy(layer: *Layer) f32 {
    return saneF(layer.shadow_dy, -8192, 8192, 0) * group_coord_scale;
}
fn filterPad(layer: *Layer) f32 {
    if (layer.filter_blur > 0) return @as(f32, @floatFromInt(blurRadius(layer.filter_blur) * 2)) + 2 * group_coord_scale;
    return 0;
}
fn shadowPad(layer: *Layer) f32 {
    if (layer.shadow_blur > 0) return @as(f32, @floatFromInt(blurRadius(layer.shadow_blur) * 2)) + 2 * group_coord_scale;
    return 2 * group_coord_scale;
}
fn layerHasShadow(layer: *Layer) bool {
    return (layer.shadow_color & 0xFF) != 0 and (layer.shadow_blur > 0 or layer.shadow_dx != 0 or layer.shadow_dy != 0);
}
fn groupClampRect(layer: *Layer, content: Rect, pad: f32) Rect {
    var r = expandRect(content, pad);
    if (layerHasShadow(layer)) {
        const spad = shadowPad(layer) + filterPad(layer) + 2;
        const sx = content.x + scaledShadowDx(layer) - spad;
        const sy = content.y + scaledShadowDy(layer) - spad;
        const sx1 = content.x + content.w + scaledShadowDx(layer) + spad;
        const sy1 = content.y + content.h + scaledShadowDy(layer) + spad;
        const x0 = @min(r.x, sx);
        const y0 = @min(r.y, sy);
        const x1 = @max(r.x + r.w, sx1);
        const y1 = @max(r.y + r.h, sy1);
        r = .{ .x = x0, .y = y0, .w = x1 - x0, .h = y1 - y0 };
    }
    return r;
}
fn layerEffectGrow(layer: *Layer) f32 {
    var grow = filterPad(layer);
    if (layerHasShadow(layer)) {
        const sdx = absf(scaledShadowDx(layer));
        const sdy = absf(scaledShadowDy(layer));
        grow = @max(grow, shadowPad(layer) + filterPad(layer) + @max(sdx, sdy));
    }
    return grow;
}
fn effectWorldRect(layer: *Layer, world: [6]f32, rect: Rect) Rect {
    var out = transformRect(world, rect);
    const fpad = filterPad(layer);
    if (fpad > 0) {
        out.x -= fpad;
        out.y -= fpad;
        out.w += fpad * 2;
        out.h += fpad * 2;
    }
    if (layerHasShadow(layer)) {
        const base = transformRect(world, rect);
        const spad = shadowPad(layer) + fpad;
        const sx = base.x + scaledShadowDx(layer) - spad;
        const sy = base.y + scaledShadowDy(layer) - spad;
        const sx1 = base.x + base.w + scaledShadowDx(layer) + spad;
        const sy1 = base.y + base.h + scaledShadowDy(layer) + spad;
        const x0 = @min(out.x, sx);
        const y0 = @min(out.y, sy);
        const x1 = @max(out.x + out.w, sx1);
        const y1 = @max(out.y + out.h, sy1);
        out = .{ .x = x0, .y = y0, .w = x1 - x0, .h = y1 - y0 };
    }
    return out;
}
fn ancestorEffectGrow(layer: *Layer) f32 {
    var grow: f32 = 0;
    var p = layer.parent;
    var depth: usize = 0;
    while (p) |par| {
        depth += 1;
        if (depth > 512) break;
        grow += filterPad(par);
        if (layerHasShadow(par)) {
            grow += shadowPad(par) + @max(absf(scaledShadowDx(par)), absf(scaledShadowDy(par)));
        }
        p = par.parent;
    }
    return grow;
}
fn expandRect(r: Rect, grow: f32) Rect {
    if (grow <= 0) return r;
    return .{ .x = r.x - grow, .y = r.y - grow, .w = r.w + grow * 2, .h = r.h + grow * 2 };
}
fn damageLayerBounds(layer: *Layer) void {
    const comp = layer.comp orelse return;
    const saved_coord_scale = group_coord_scale;
    group_coord_scale = 1;
    defer group_coord_scale = saved_coord_scale;
    if (layerEffective3d(layer)) {
        var parent_m: [6]f32 = .{ 1, 0, 0, 1, 0, 0 };
        if (layer.parent) |par| parent_m = mul(layerWorldMatrix(par), .{ 1, 0, 0, 1, -par.scroll_x, -par.scroll_y });
        var b = layerProjectedBounds(layer, parent_m);
        const grow = layerEffectGrow(layer) + ancestorEffectGrow(layer) + 2;
        b.x -= grow;
        b.y -= grow;
        b.w += grow * 2;
        b.h += grow * 2;
        addDamage(comp, b);
    } else {
        addDamage(comp, expandRect(effectWorldRect(layer, layerWorldMatrix(layer), .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) }), ancestorEffectGrow(layer)));
    }
}
fn damageIsFull(comp: *Compositor) bool {
    if (comp.damage_len != 1) return false;
    const items = comp.damage orelse return false;
    const d = items[0];
    return d.x <= 0 and d.y <= 0 and d.w >= @as(f32, @floatFromInt(comp.w)) and d.h >= @as(f32, @floatFromInt(comp.h));
}
fn damageSubtree(layer: *Layer, depth: usize) void {
    damageSubtreeGen(layer, depth, 0);
}
fn damageSubtreeGen(layer: *Layer, depth: usize, gen: u64) void {
    _ = depth;
    if (layer.comp) |comp| {
        if (damageIsFull(comp)) return;
    }
    var stack: ?[*]*Layer = null;
    var len: usize = 0;
    var cap: usize = 0;
    defer c.free(@ptrCast(stack));
    if (!ensure(*Layer, &stack, len, &cap)) {
        if (layer.comp) |comp| addDamage(comp, .{ .x = 0, .y = 0, .w = @floatFromInt(comp.w), .h = @floatFromInt(comp.h) });
        return;
    }
    (stack orelse return)[len] = layer;
    len += 1;
    var guard: usize = 0;
    var incomplete = false;
    while (len > 0) {
        guard += 1;
        if (guard > 65536) {
            incomplete = true;
            break;
        }
        len -= 1;
        const cur = (stack orelse return)[len];
        if (gen != 0) {
            if (cur.damage_stamp == gen) continue;
            cur.damage_stamp = gen;
        }
        damageLayerBounds(cur);
        if (cur.children) |children| {
            for (0..cur.child_len) |i| {
                if (children[i]) |child| {
                    if (!ensure(*Layer, &stack, len, &cap)) {
                        incomplete = true;
                        continue;
                    }
                    (stack orelse continue)[len] = child;
                    len += 1;
                }
            }
        }
    }
    if (incomplete) {
        if (layer.comp) |comp| addDamage(comp, .{ .x = 0, .y = 0, .w = @floatFromInt(comp.w), .h = @floatFromInt(comp.h) });
    }
}
fn layerSizeOk(w: c_int, h: c_int) bool {
    if (w < 0 or h < 0 or w > 16384 or h > 16384) return false;
    return @as(usize, @intCast(w)) * @as(usize, @intCast(h)) <= 32 * 1024 * 1024;
}
fn makeLayer(comp: *Compositor, w: c_int, h: c_int) ?*Layer {
    if (!layerSizeOk(w, h)) return null;
    var hole: ?usize = null;
    if (comp.layer_holes > 0) {
        if (comp.layers) |existing| {
        var probe: usize = 0;
        while (probe < comp.layer_len) : (probe += 1) {
            const idx = (comp.layer_hole + probe) % @max(comp.layer_len, 1);
            if (existing[idx] == null) {
                hole = idx;
                break;
            }
        }
        }
    }
    if (hole == null and comp.layer_len >= 8192) return null;
    const layer = abi.create(Layer) orelse return null;
    layer.* = .{};
    layer.comp = comp;
    if (comp.next_id == 0) comp.next_id = 1;
    layer.id = comp.next_id;
    comp.next_id += 1;
    if (comp.next_id == 0) comp.next_id = 1;
    layer.w = w;
    layer.h = h;
    const n = @as(usize, @intCast(if (w > 0) w else 0)) * @as(usize, @intCast(if (h > 0) h else 0));
    if (n > 0) {
        const raw = c.calloc(n, @sizeOf(u32)) orelse {
            abi.destroy(layer);
            return null;
        };
        layer.pixels = @ptrCast(@alignCast(raw));
    }
    if (!allocTiles(layer)) {
        c.free(@ptrCast(layer.pixels));
        abi.destroy(layer);
        return null;
    }
    if (hole) |idx| {
        const layers = comp.layers orelse {
            c.free(@ptrCast(layer.tile_dirty));
            c.free(@ptrCast(layer.pixels));
            abi.destroy(layer);
            return null;
        };
        layers[idx] = layer;
        layer.layer_index = idx;
        layer.layer_listed = true;
        comp.layer_hole = idx + 1;
        if (comp.layer_holes > 0) comp.layer_holes -= 1;
        return layer;
    }
    if (!ensure(?*Layer, &comp.layers, comp.layer_len, &comp.layer_cap)) {
        c.free(@ptrCast(layer.tile_dirty));
        c.free(@ptrCast(layer.pixels));
        abi.destroy(layer);
        return null;
    }
    const layers = comp.layers orelse {
        c.free(@ptrCast(layer.tile_dirty));
        c.free(@ptrCast(layer.pixels));
        abi.destroy(layer);
        return null;
    };
    layers[comp.layer_len] = layer;
    layer.layer_index = comp.layer_len;
    layer.layer_listed = true;
    comp.layer_len += 1;
    return layer;
}
fn freeLayer(layer: *Layer) void {
    c.free(@ptrCast(layer.order_cache));
    c.free(@ptrCast(layer.order_cache_keys));
    c.free(@ptrCast(layer.order_cache_children));
    c.free(@ptrCast(layer.order_retired));
    c.free(@ptrCast(layer.order_retired_keys));
    c.free(@ptrCast(layer.order_retired_children));
    c.free(@ptrCast(layer.hit_snap));
    c.free(@ptrCast(layer.hit_boxes));
    c.free(@ptrCast(layer.hit_rank));
    c.free(@ptrCast(layer.hit_grid_off));
    c.free(@ptrCast(layer.hit_grid_ent));
    c.free(@ptrCast(layer.hit_big));
    c.free(@ptrCast(layer.hit_rest));
    c.free(@ptrCast(layer.children));
    c.free(@ptrCast(layer.pixels));
    c.free(@ptrCast(layer.tile_dirty));
    abi.destroy(layer);
}
fn animListRemoveAt(comp: *Compositor, idx: usize) void {
    const items = comp.anim_layers orelse return;
    if (idx >= comp.anim_len) return;
    if (items[idx]) |layer| layer.anim_listed = false;
    comp.anim_len -= 1;
    items[idx] = items[comp.anim_len];
    items[comp.anim_len] = null;
    if (items[idx]) |moved| moved.anim_index = idx;
}
fn animListRemove(comp: *Compositor, layer: *Layer) void {
    if (!layer.anim_listed) return;
    const items = comp.anim_layers orelse {
        layer.anim_listed = false;
        return;
    };
    if (layer.anim_index < comp.anim_len and items[layer.anim_index] == layer) {
        animListRemoveAt(comp, layer.anim_index);
        return;
    }
    for (0..comp.anim_len) |i| {
        if (items[i] == layer) {
            animListRemoveAt(comp, i);
            return;
        }
    }
    layer.anim_listed = false;
}
fn animListAdd(comp: *Compositor, layer: *Layer) void {
    if (layer.anim_listed) return;
    if (!ensure(?*Layer, &comp.anim_layers, comp.anim_len, &comp.anim_cap)) {
        comp.anim_unlisted = true;
        return;
    }
    const items = comp.anim_layers orelse return;
    layer.anim_index = comp.anim_len;
    items[comp.anim_len] = layer;
    comp.anim_len += 1;
    layer.anim_listed = true;
}
fn pendingRemoveAt(comp: *Compositor, idx: usize) void {
    const items = comp.pending_layers orelse return;
    if (idx >= comp.pending_len) return;
    if (items[idx]) |layer| layer.pending_listed = false;
    comp.pending_len -= 1;
    items[idx] = items[comp.pending_len];
    items[comp.pending_len] = null;
    if (items[idx]) |moved| moved.pending_index = idx;
}
fn pendingUnqueue(comp: *Compositor, layer: *Layer) void {
    if (!layer.pending_listed) return;
    const items = comp.pending_layers orelse {
        layer.pending_listed = false;
        return;
    };
    if (layer.pending_index < comp.pending_len and items[layer.pending_index] == layer) {
        pendingRemoveAt(comp, layer.pending_index);
        return;
    }
    for (0..comp.pending_len) |i| {
        if (items[i] == layer) {
            pendingRemoveAt(comp, i);
            return;
        }
    }
    layer.pending_listed = false;
}
fn queuePendingDestroy(comp: *Compositor, layer: *Layer) void {
    if (layer.destroy_pending) return;
    layer.destroy_pending = true;
    comp.destroy_pending_count += 1;
    if (!ensure(?*Layer, &comp.pending_layers, comp.pending_len, &comp.pending_cap)) {
        comp.pending_unlisted = true;
        return;
    }
    const items = comp.pending_layers orelse {
        comp.pending_unlisted = true;
        return;
    };
    layer.pending_index = comp.pending_len;
    items[comp.pending_len] = layer;
    comp.pending_len += 1;
    layer.pending_listed = true;
}
fn processPendingDestroys(comp: *Compositor) void {
    if (comp.compositing or comp.destroy_pending_count == 0) return;
    if (comp.pending_unlisted) {
        if (comp.layers) |layers| {
            for (0..comp.layer_len) |i| {
                if (layers[i]) |layer| {
                    if (layer.destroy_pending and !layer.rasterizing) if_layer_destroy(layer);
                }
            }
        }
        if (comp.destroy_pending_count == 0) comp.pending_unlisted = false;
        return;
    }
    var i: usize = 0;
    while (i < comp.pending_len) {
        const items = comp.pending_layers orelse break;
        const layer = items[i] orelse {
            pendingRemoveAt(comp, i);
            continue;
        };
        if (layer.rasterizing) {
            i += 1;
            continue;
        }
        pendingRemoveAt(comp, i);
        if_layer_destroy(layer);
    }
}
export fn if_compositor_new(width: c_int, height: c_int, tile_size: c_int) callconv(.c) ?*Compositor {
    if (width <= 0 or height <= 0 or !layerSizeOk(width, height)) return null;
    const comp = abi.create(Compositor) orelse return null;
    comp.* = .{};
    comp.w = width;
    comp.h = height;
    comp.tile_size = if (tile_size >= 16 and tile_size <= 1024) tile_size else 128;
    comp.root = makeLayer(comp, width, height) orelse {
        abi.destroy(comp);
        return null;
    };
    return comp;
}
export fn if_compositor_destroy(comp: ?*Compositor) callconv(.c) void {
    const cp = comp orelse return;
    if (cp.compositing) return;
    if (cp.layers) |layers| {
        for (0..cp.layer_len) |i| {
            if (layers[i]) |layer| {
                if (layer.rasterizing) return;
            }
        }
    }
    if (cp.layers) |layers| {
        for (0..cp.layer_len) |i| {
            if (layers[i]) |layer| freeLayer(layer);
        }
        c.free(@ptrCast(layers));
    }
    c.free(@ptrCast(cp.damage));
    c.free(@ptrCast(cp.anim_layers));
    c.free(@ptrCast(cp.pending_layers));
    abi.destroy(cp);
}
export fn if_compositor_root(comp: ?*Compositor) callconv(.c) ?*Layer {
    const cp = comp orelse return null;
    return cp.root;
}
export fn if_compositor_set_background(comp: ?*Compositor, rgba: u32) callconv(.c) void {
    const cp = comp orelse return;
    if (cp.background == rgba) return;
    cp.background = rgba;
    addDamage(cp, .{ .x = 0, .y = 0, .w = @floatFromInt(cp.w), .h = @floatFromInt(cp.h) });
}
export fn if_compositor_set_gpu_callback(comp: ?*Compositor, fn_ptr: ?GpuFn, ud: ?*anyopaque, enabled: bool) callconv(.c) void {
    const cp = comp orelse return;
    if (cp.gpu_fn == fn_ptr and cp.gpu_ud == ud and cp.gpu_enabled == (enabled and fn_ptr != null)) return;
    cp.gpu_fn = fn_ptr;
    cp.gpu_ud = ud;
    cp.gpu_enabled = enabled and fn_ptr != null;
    addDamage(cp, .{ .x = 0, .y = 0, .w = @floatFromInt(cp.w), .h = @floatFromInt(cp.h) });
}
export fn if_compositor_gpu_enabled(comp: ?*const Compositor) callconv(.c) bool {
    const cp = comp orelse return false;
    return cp.gpu_enabled or cp.gpu_region_enabled;
}
export fn if_layer_gpu_complex(layer: ?*const Layer) callconv(.c) bool {
    const l = @constCast(layer orelse return false);
    return gpuComplexLayer(l) or hasBackdropFilter(l) or l.isolation;
}
export fn if_compositor_damage_count(comp: ?*const Compositor) callconv(.c) usize {
    const cp = comp orelse return 0;
    return cp.damage_len;
}
export fn if_compositor_damage_rect(comp: ?*const Compositor, index: usize, out: ?*Rect) callconv(.c) bool {
    const cp = comp orelse return false;
    const o = out orelse return false;
    if (index >= cp.damage_len) return false;
    o.* = (cp.damage orelse return false)[index];
    return true;
}
export fn if_compositor_clear_damage(comp: ?*Compositor) callconv(.c) void {
    const cp = comp orelse return;
    cp.damage_len = 0;
    cp.damage_lost = false;
    cp.damage_gen +%= 1;
}
export fn if_compositor_invalidate_rect(comp: ?*Compositor, rect: Rect) callconv(.c) void {
    const cp = comp orelse return;
    addDamage(cp, rect);
}
export fn if_layer_new(comp: ?*Compositor, width: c_int, height: c_int) callconv(.c) ?*Layer {
    const cp = comp orelse return null;
    if (width < 0 or height < 0) return null;
    return makeLayer(cp, width, height);
}
export fn if_layer_destroy(layer: ?*Layer) callconv(.c) void {
    const l = layer orelse return;
    const comp = l.comp orelse return;
    if (comp.root == l) return;
    if (comp.compositing or l.rasterizing) {
        queuePendingDestroy(comp, l);
        return;
    }
    if (l.destroy_pending) {
        pendingUnqueue(comp, l);
        l.destroy_pending = false;
        if (comp.destroy_pending_count > 0) comp.destroy_pending_count -= 1;
    }
    if (l.anim_active) {
        l.anim_active = false;
        if (comp.anim_count > 0) comp.anim_count -= 1;
    }
    animListRemove(comp, l);
    if (l.mask) |mk| {
        if (mk.mask_refs > 0) mk.mask_refs -= 1;
        l.mask = null;
    }
    _ = if_layer_remove_from_parent(l);
    if (l.children) |children| {
        for (0..l.child_len) |i| {
            if (children[i]) |child| {
                child.parent = null;
                touchLayer(child);
            }
        }
    }
    if (comp.layers) |layers| {
        if (l.mask_refs > 0) {
            for (0..comp.layer_len) |i| {
                if (layers[i]) |other| {
                    if (other.mask == l) {
                        damageSubtree(other, 0);
                        other.mask = null;
                        if (l.mask_refs > 0) l.mask_refs -= 1;
                    }
                }
            }
        }
        var slot_cleared = false;
        if (l.layer_listed and l.layer_index < comp.layer_len and layers[l.layer_index] == l) {
            layers[l.layer_index] = null;
            comp.layer_holes += 1;
            if (l.layer_index < comp.layer_hole) comp.layer_hole = l.layer_index;
            slot_cleared = true;
        }
        if (!slot_cleared) {
            for (0..comp.layer_len) |i| {
                if (layers[i] == l) {
                    layers[i] = null;
                    comp.layer_holes += 1;
                    if (i < comp.layer_hole) comp.layer_hole = i;
                    break;
                }
            }
        }
        l.layer_listed = false;
    }
    if (canvas_surfaces) |surfaces| {
        for (0..canvas_surface_len) |i| {
            if (surfaces[i]) |surface| {
                if (surface.presented_layer == l) {
                    surface.presented_layer = null;
                    surface.presented_layer_id = 0;
                    surface.presented_version = 0;
                }
            }
        }
    }
    freeLayer(l);
}
export fn if_layer_id(layer: ?*const Layer) callconv(.c) c_uint {
    const l = layer orelse return 0;
    return l.id;
}
export fn if_layer_add_child(parent: ?*Layer, child: ?*Layer) callconv(.c) c_int {
    const p = parent orelse return abi.ERR_INVALID;
    const ch = child orelse return abi.ERR_INVALID;
    if (p.comp) |comp| if (comp.compositing) return abi.ERR_INVALID;
    if (p == ch) return abi.ERR_INVALID;
    if (p.comp != ch.comp) return abi.ERR_INVALID;
    if (p.comp) |comp| {
        if (comp.root == ch) return abi.ERR_INVALID;
    }
    var anc: ?*Layer = p;
    var anc_depth: usize = 0;
    while (anc) |a| {
        anc_depth += 1;
        if (anc_depth > 512) return abi.ERR_INVALID;
        if (a == ch) return abi.ERR_INVALID;
        anc = a.parent;
    }
    if (p.child_len >= 8192 and ch.parent != p) return abi.ERR_OOM;
    if (!attachDepthOk(p, ch)) return abi.ERR_INVALID;
    if (!ensure(?*Layer, &p.children, p.child_len, &p.child_cap)) return abi.ERR_OOM;
    _ = if_layer_remove_from_parent(ch);
    (p.children orelse return abi.ERR_OOM)[p.child_len] = ch;
    p.child_len += 1;
    ch.parent = p;
    touchLayer(p);
    touchLayer(ch);
    damageSubtree(ch, 0);
    return abi.OK;
}
export fn if_layer_remove_from_parent(layer: ?*Layer) callconv(.c) c_int {
    const l = layer orelse return abi.ERR_INVALID;
    if (l.comp) |comp| if (comp.compositing) return abi.ERR_INVALID;
    const p = l.parent orelse return abi.OK;
    damageSubtree(l, 0);
    if (p.children) |children| {
        var write: usize = 0;
        for (0..p.child_len) |i| {
            if (children[i] != l) {
                children[write] = children[i];
                write += 1;
            }
        }
        p.child_len = write;
    }
    l.parent = null;
    touchLayer(p);
    touchLayer(l);
    return abi.OK;
}
export fn if_layer_child_count(layer: ?*const Layer) callconv(.c) usize {
    const l = layer orelse return 0;
    return l.child_len;
}
export fn if_layer_child(layer: ?*Layer, index: usize) callconv(.c) ?*Layer {
    const l = layer orelse return null;
    if (index >= l.child_len) return null;
    return (l.children orelse return null)[index];
}
fn subtreeHeight(layer: *Layer) usize {
    var stack: [300]struct { node: *Layer, next: usize } = undefined;
    var len: usize = 1;
    var best: usize = 1;
    stack[0] = .{ .node = layer, .next = 0 };
    var guard: usize = 0;
    while (len > 0) {
        guard += 1;
        if (guard > 262144) return 65536;
        const top = &stack[len - 1];
        if (top.next >= top.node.child_len) {
            len -= 1;
            continue;
        }
        const idx = top.next;
        top.next += 1;
        const children = top.node.children orelse continue;
        const child = children[idx] orelse continue;
        if (len >= stack.len) return 65536;
        stack[len] = .{ .node = child, .next = 0 };
        len += 1;
        if (len > best) best = len;
        if (best > 256) return best;
    }
    return best;
}
fn attachDepthOk(parent: *Layer, child: *Layer) bool {
    var depth: usize = 0;
    var up: ?*Layer = parent;
    while (up) |u| : (up = u.parent) {
        depth += 1;
        if (depth > 256) return false;
    }
    return depth + subtreeHeight(child) <= 257;
}
fn invalidateSelf(layer: *Layer) void {
    invalidateLayerRect(layer, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
}
export fn if_layer_set_position(layer: ?*Layer, x: f32, y: f32) callconv(.c) void {
    const l = layer orelse return;
    const nx = saneF(x, -1.0e6, 1.0e6, l.x);
    const ny = saneF(y, -1.0e6, 1.0e6, l.y);
    if (nx == l.x and ny == l.y) return;
    damageSubtree(l, 0);
    l.x = nx;
    l.y = ny;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_set_opacity(layer: ?*Layer, opacity: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = clampf(opacity, 0, 1);
    if (v == l.opacity) return;
    damageSubtree(l, 0);
    l.opacity = v;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_opacity(layer: ?*const Layer) callconv(.c) f32 {
    const l = layer orelse return 1;
    return l.opacity;
}
export fn if_layer_set_visible(layer: ?*Layer, visible: bool) callconv(.c) void {
    const l = layer orelse return;
    if (visible == l.visible) return;
    damageSubtree(l, 0);
    l.visible = visible;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_visible(layer: ?*const Layer) callconv(.c) bool {
    const l = layer orelse return false;
    return l.visible;
}
export fn if_layer_set_transform(layer: ?*Layer, a: f32, b: f32, cc: f32, d: f32, e: f32, f: f32) callconv(.c) void {
    const l = layer orelse return;
    const nm = [6]f32{ saneF(a, -1.0e4, 1.0e4, 1), saneF(b, -1.0e4, 1.0e4, 0), saneF(cc, -1.0e4, 1.0e4, 0), saneF(d, -1.0e4, 1.0e4, 1), saneF(e, -1.0e6, 1.0e6, 0), saneF(f, -1.0e6, 1.0e6, 0) };
    var same = true;
    for (0..6) |i| {
        if (nm[i] != l.m[i]) same = false;
    }
    if (same) return;
    damageSubtree(l, 0);
    l.m = nm;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_get_transform(layer: ?*const Layer, out: ?[*]f32) callconv(.c) void {
    const l = layer orelse return;
    const o = out orelse return;
    for (0..6) |i| o[i] = l.m[i];
}
export fn if_layer_set_clip_rect(layer: ?*Layer, enabled: bool, rect: Rect) callconv(.c) void {
    const l = layer orelse return;
    const has_clip = enabled and finiteRect(rect);
    const clip = if (finiteRect(rect)) rect else Rect{};
    if (has_clip == l.has_clip and clip.x == l.clip.x and clip.y == l.clip.y and clip.w == l.clip.w and clip.h == l.clip.h) return;
    damageSubtree(l, 0);
    l.has_clip = has_clip;
    l.clip = clip;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_resize(layer: ?*Layer, width: c_int, height: c_int) callconv(.c) c_int {
    const l = layer orelse return abi.ERR_INVALID;
    if (l.rasterizing) return abi.ERR_INVALID;
    if (l.comp) |comp| {
        if (comp.compositing) return abi.ERR_INVALID;
    }
    if (!layerSizeOk(width, height)) return abi.ERR_INVALID;
    if (width == l.w and height == l.h) return abi.OK;
    const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
    var new_pixels: ?[*]u32 = null;
    if (n > 0) {
        const raw = c.calloc(n, @sizeOf(u32)) orelse return abi.ERR_OOM;
        new_pixels = @ptrCast(@alignCast(raw));
        if (l.pixels) |old| {
            const copy_w = if (width < l.w) width else l.w;
            const copy_h = if (height < l.h) height else l.h;
            var y: c_int = 0;
            while (y < copy_h) : (y += 1) {
                _ = c.memcpy((new_pixels orelse unreachable) + @as(usize, @intCast(y * width)), old + @as(usize, @intCast(y * l.w)), @as(usize, @intCast(copy_w)) * @sizeOf(u32));
            }
        }
    }
    damageSubtree(l, 0);
    const old_pixels = l.pixels;
    const old_w = l.w;
    const old_h = l.h;
    const old_tiles = l.tile_dirty;
    l.pixels = new_pixels;
    l.w = width;
    l.h = height;
    l.tile_dirty = null;
    if (!allocTiles(l)) {
        c.free(@ptrCast(l.tile_dirty));
        c.free(@ptrCast(new_pixels));
        l.pixels = old_pixels;
        l.w = old_w;
        l.h = old_h;
        l.tile_dirty = old_tiles;
        touchLayer(l);
        damageSubtree(l, 0);
        return abi.ERR_OOM;
    }
    c.free(@ptrCast(old_pixels));
    c.free(@ptrCast(old_tiles));
    l.texture_dirty = true;
    touchLayer(l);
    damageSubtree(l, 0);
    return abi.OK;
}
export fn if_layer_width(layer: ?*const Layer) callconv(.c) c_int {
    const l = layer orelse return 0;
    return l.w;
}
export fn if_layer_height(layer: ?*const Layer) callconv(.c) c_int {
    const l = layer orelse return 0;
    return l.h;
}
export fn if_layer_pixels(layer: ?*Layer) callconv(.c) ?[*]u32 {
    const l = layer orelse return null;
    l.texture_dirty = true;
    if (l.tile_dirty) |dirty| {
        if (l.comp) |comp| {
            const n = @as(usize, @intCast(@max(tileCols(comp, l), 0))) * @as(usize, @intCast(@max(tileRows(comp, l), 0)));
            for (0..n) |i| dirty[i] = true;
        }
    }
    damageLayerBounds(l);
    return l.pixels;
}
export fn if_layer_pixel(layer: ?*const Layer, x: c_int, y: c_int) callconv(.c) u32 {
    const l = layer orelse return 0;
    if (x < 0 or y < 0 or x >= l.w or y >= l.h) return 0;
    const pixels = l.pixels orelse return 0;
    return pixels[@as(usize, @intCast(y)) * @as(usize, @intCast(l.w)) + @as(usize, @intCast(x))];
}
export fn if_layer_fill(layer: ?*Layer, rgba: u32) callconv(.c) void {
    const l = layer orelse return;
    const pixels = l.pixels orelse return;
    const n = @as(usize, @intCast(l.w)) * @as(usize, @intCast(l.h));
    if (n > 0) @memset(pixels[0..n], rgba);
    invalidateSelf(l);
}
export fn if_layer_fill_rect(layer: ?*Layer, x: c_int, y: c_int, w: c_int, h: c_int, rgba: u32) callconv(.c) void {
    const l = layer orelse return;
    const pixels = l.pixels orelse return;
    if (w <= 0 or h <= 0) return;
    const y0 = @max(y, 0);
    const x0 = @max(x, 0);
    const y1 = @min(@as(i64, y) + h, l.h);
    const x1 = @min(@as(i64, x) + w, l.w);
    if (x1 <= x0 or y1 <= y0) return;
    var yy = y0;
    while (yy < y1) : (yy += 1) {
        const row = @as(usize, @intCast(yy)) * @as(usize, @intCast(l.w));
        @memset(pixels[row + @as(usize, @intCast(x0)) .. row + @as(usize, @intCast(x1))], rgba);
    }
    invalidateLayerRect(l, .{ .x = @floatFromInt(x0), .y = @floatFromInt(y0), .w = @floatFromInt(x1 - x0), .h = @floatFromInt(y1 - y0) });
}
export fn if_layer_set_pixels(layer: ?*Layer, pixels: ?[*]const u32, width: c_int, height: c_int) callconv(.c) c_int {
    const l = layer orelse return abi.ERR_INVALID;
    if (l.rasterizing) return abi.ERR_INVALID;
    if (l.comp) |comp| if (comp.compositing) return abi.ERR_INVALID;
    const src = pixels orelse return abi.ERR_INVALID;
    if (!layerSizeOk(width, height) or width <= 0 or height <= 0) return abi.ERR_INVALID;
    if (width != l.w or height != l.h) {
        if (l.pixels) |old| {
            const old_begin = @intFromPtr(old);
            const old_end = old_begin + @as(usize, @intCast(@max(l.w, 0))) * @as(usize, @intCast(@max(l.h, 0))) * @sizeOf(u32);
            const src_begin = @intFromPtr(src);
            if (src_begin >= old_begin and src_begin < old_end) return abi.ERR_INVALID;
        }
        const rc = if_layer_resize(l, width, height);
        if (rc != abi.OK) return rc;
    }
    const dst = l.pixels orelse return abi.ERR_INVALID;
    _ = c.memmove(@ptrCast(dst), @ptrCast(src), @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * @sizeOf(u32));
    invalidateSelf(l);
    return abi.OK;
}
export fn if_layer_set_raster_callback(layer: ?*Layer, fn_ptr: ?RasterFn, ud: ?*anyopaque) callconv(.c) void {
    const l = layer orelse return;
    if (l.raster_fn == fn_ptr and l.raster_ud == ud) return;
    l.raster_fn = fn_ptr;
    l.raster_ud = ud;
    if (l.tile_dirty) |dirty| {
        const comp = l.comp orelse return;
        const n = @as(usize, @intCast(@max(tileCols(comp, l), 0))) * @as(usize, @intCast(@max(tileRows(comp, l), 0)));
        for (0..n) |i| dirty[i] = true;
    }
    l.texture_dirty = true;
    damageSubtree(l, 0);
}
export fn if_layer_tile_cols(layer: ?*const Layer) callconv(.c) c_int {
    const l = @constCast(layer orelse return 0);
    const comp = l.comp orelse return 0;
    return tileCols(comp, l);
}
export fn if_layer_tile_rows(layer: ?*const Layer) callconv(.c) c_int {
    const l = @constCast(layer orelse return 0);
    const comp = l.comp orelse return 0;
    return tileRows(comp, l);
}
export fn if_layer_tile_dirty(layer: ?*const Layer, col: c_int, row: c_int) callconv(.c) bool {
    const l = @constCast(layer orelse return false);
    const comp = l.comp orelse return false;
    const cols = tileCols(comp, l);
    if (col < 0 or row < 0 or col >= cols or row >= tileRows(comp, l)) return false;
    const dirty = l.tile_dirty orelse return true;
    return dirty[@as(usize, @intCast(row * cols + col))];
}
export fn if_layer_tile_rect(layer: ?*const Layer, col: c_int, row: c_int, out: ?*Rect) callconv(.c) bool {
    const l = @constCast(layer orelse return false);
    const comp = l.comp orelse return false;
    const o = out orelse return false;
    if (col < 0 or row < 0 or col >= tileCols(comp, l) or row >= tileRows(comp, l)) return false;
    const x = col * comp.tile_size;
    const y = row * comp.tile_size;
    o.x = @floatFromInt(x);
    o.y = @floatFromInt(y);
    o.w = @floatFromInt(if (x + comp.tile_size > l.w) l.w - x else comp.tile_size);
    o.h = @floatFromInt(if (y + comp.tile_size > l.h) l.h - y else comp.tile_size);
    return true;
}
export fn if_layer_invalidate_rect(layer: ?*Layer, rect: Rect) callconv(.c) void {
    const l = layer orelse return;
    invalidateLayerRect(l, rect);
}
export fn if_layer_invalidate_all(layer: ?*Layer) callconv(.c) void {
    const l = layer orelse return;
    invalidateSelf(l);
}
export fn if_layer_rasterize_tiles(layer: ?*Layer) callconv(.c) c_int {
    const l = layer orelse return abi.ERR_INVALID;
    const comp = l.comp orelse return abi.ERR_INVALID;
    const fn_ptr = l.raster_fn orelse return abi.ERR_UNSUPPORTED;
    if (l.rasterizing) return abi.ERR_INVALID;
    l.rasterizing = true;
    defer {
        l.rasterizing = false;
        processPendingDestroys(comp);
    }
    const cols = tileCols(comp, l);
    const rows = tileRows(comp, l);
    var any_rasterized = false;
    var pass: usize = 0;
    while (pass < 4) : (pass += 1) {
        var any_dirty = false;
        var row: c_int = 0;
        while (row < rows) : (row += 1) {
            var col: c_int = 0;
            while (col < cols) : (col += 1) {
                const idx = @as(usize, @intCast(row * cols + col));
                const dirty = l.tile_dirty orelse return if (@as(usize, @intCast(@max(cols, 0))) * @as(usize, @intCast(@max(rows, 0))) > 262144) abi.ERR_UNSUPPORTED else abi.ERR_OOM;
                if (!dirty[idx]) continue;
                any_dirty = true;
                var rect = Rect{};
                _ = if_layer_tile_rect(l, col, row, &rect);
                const pixels = l.pixels orelse return abi.ERR_INVALID;
                if (!(rect.x >= 0) or !(rect.y >= 0) or rect.x >= @as(f32, @floatFromInt(l.w)) or rect.y >= @as(f32, @floatFromInt(l.h))) return abi.ERR_INVALID;
                const offset = @as(usize, @intCast(@as(c_int, @intFromFloat(rect.y)) * l.w + @as(c_int, @intFromFloat(rect.x))));
                dirty[idx] = false;
                const rc = fn_ptr(l.raster_ud, l, rect, pixels + offset, l.w);
                if (rc != 0) {
                    if (l.tile_dirty) |d2| d2[idx] = true;
                    damageSubtree(l, 0);
                    return rc;
                }
                l.texture_dirty = true;
                any_rasterized = true;
            }
        }
        if (!any_dirty) break;
    }
    if (any_rasterized) damageSubtree(l, 0);
    return abi.OK;
}
const CmdList = struct {
    items: ?[*]DrawCmd = null,
    layers: ?[*]?*Layer = null,
    layers_cap: usize = 0,
    len: usize = 0,
    cap: usize = 0,
    complex: bool = false,
};

const SelState = struct { rank: usize = 0, idx: usize = 0, key: f64 = 0, valid: bool = false };
const ChildOrder = struct { ptr: ?[*]usize = null, heap: ?[*]usize = null, select: bool = false, sel: ?*SelState = null };
fn childOrderKey(layer: *Layer, child: ?*Layer) f64 {
    const x = child orelse return 0;
    const k = if (layer.preserve_3d) @as(f64, layerDepth(x)) else @as(f64, @floatFromInt(x.z_index));
    return if (k == k) k else 0;
}
fn childOrderIndex(layer: *Layer, order: ChildOrder, oi: usize) usize {
    if (order.ptr) |o| return o[oi];
    if (!order.select) return oi;
    const children = layer.children orelse return oi;
    if (order.sel) |sel| {
        if (sel.valid and oi == sel.rank) return sel.idx;
        if (sel.valid and oi == sel.rank + 1) {
            var best: ?usize = null;
            var best_key: f64 = 0;
            for (0..layer.child_len) |j| {
                const kj = childOrderKey(layer, children[j]);
                if (kj < sel.key or (kj == sel.key and j <= sel.idx)) continue;
                if (best == null or kj < best_key or (kj == best_key and j < best.?)) {
                    best = j;
                    best_key = kj;
                }
            }
            if (best) |b| {
                sel.* = .{ .rank = oi, .idx = b, .key = best_key, .valid = true };
                return b;
            }
        }
        if (sel.valid and sel.rank > 0 and oi == sel.rank - 1) {
            var best: ?usize = null;
            var best_key: f64 = 0;
            for (0..layer.child_len) |j| {
                const kj = childOrderKey(layer, children[j]);
                if (kj > sel.key or (kj == sel.key and j >= sel.idx)) continue;
                if (best == null or kj > best_key or (kj == best_key and j > best.?)) {
                    best = j;
                    best_key = kj;
                }
            }
            if (best) |b| {
                sel.* = .{ .rank = oi, .idx = b, .key = best_key, .valid = true };
                return b;
            }
        }
    }
    for (0..layer.child_len) |j| {
        const kj = childOrderKey(layer, children[j]);
        var rank: usize = 0;
        for (0..layer.child_len) |k| {
            if (k == j) continue;
            const kk = childOrderKey(layer, children[k]);
            if (kk < kj or (kk == kj and k < j)) rank += 1;
        }
        if (rank == oi) {
            if (order.sel) |sel| sel.* = .{ .rank = oi, .idx = j, .key = kj, .valid = true };
            return j;
        }
    }
    return oi;
}
fn orderLess(layer: *Layer, children: [*]?*Layer, a: usize, b: usize) bool {
    const ka = childOrderKey(layer, children[a]);
    const kb = childOrderKey(layer, children[b]);
    return ka < kb or (ka == kb and a < b);
}
fn heapLess(layer: *Layer, children: [*]?*Layer, keys: ?[*]f64, a: usize, b: usize) bool {
    if (keys) |k| return k[a] < k[b] or (k[a] == k[b] and a < b);
    return orderLess(layer, children, a, b);
}
fn sortedChildOrder(layer: *Layer, stack_buf: *[64]usize) ChildOrder {
    const n = layer.child_len;
    if (n <= 1) return .{};
    if (n > 67108864) return .{};
    if (n <= 64 and layer.order_cache_len > 8192) {
        c.free(@ptrCast(layer.order_retired));
        c.free(@ptrCast(layer.order_retired_keys));
        c.free(@ptrCast(layer.order_retired_children));
        layer.order_retired = layer.order_cache;
        layer.order_retired_keys = layer.order_cache_keys;
        layer.order_retired_children = layer.order_cache_children;
        layer.order_cache = null;
        layer.order_cache_keys = null;
        layer.order_cache_children = null;
        layer.order_cache_len = 0;
    }
    const children = layer.children orelse return .{};
    if (!layer.preserve_3d and layer.order_id_valid and layer.order_id_gen == layer.child_gen) return .{};
    if (n > 64 and layer.order_cache_len == n and layer.order_cache_3d == layer.preserve_3d) {
        if (layer.order_cache) |cached| {
            const anc = ancFingerprint(layer);
            if (layer.order_gen == layer.child_gen and layer.order_anc == anc) return .{ .ptr = cached };
            if (layer.order_cache_keys) |ckeys| {
                if (layer.order_cache_children) |cchildren| {
                    var valid = true;
                    for (0..n) |i| {
                        if (cchildren[i] != children[i] or ckeys[i] != childOrderKey(layer, children[i])) {
                            valid = false;
                            break;
                        }
                    }
                    if (valid) {
                        layer.order_gen = layer.child_gen;
                        layer.order_anc = anc;
                        return .{ .ptr = cached };
                    }
                }
            }
        }
    }
    if (!layer.preserve_3d) {
        var ordered = true;
        for (1..n) |i| {
            const za: c_int = if (children[i - 1]) |x| x.z_index else 0;
            const zb: c_int = if (children[i]) |x| x.z_index else 0;
            if (zb < za) {
                ordered = false;
                break;
            }
        }
        if (ordered) {
            layer.order_id_valid = true;
            layer.order_id_gen = layer.child_gen;
            return .{};
        }
    }
    var stack_tmp: [64]usize = undefined;
    var stack_keys: [64]f64 = undefined;
    var heap: ?[*]usize = null;
    var order: [*]usize = undefined;
    var tmp: [*]usize = undefined;
    var keys: [*]f64 = undefined;
    if (n <= 64) {
        order = stack_buf;
        tmp = &stack_tmp;
        keys = &stack_keys;
    } else {
        const raw = c.malloc(n * (@sizeOf(usize) * 2 + @sizeOf(f64))) orelse {
            const raw2 = c.malloc(n * @sizeOf(usize)) orelse {
                const sel: *SelState = @ptrCast(@alignCast(stack_buf));
                sel.* = .{};
                return .{ .select = true, .sel = sel };
            };
            const ord: [*]usize = @ptrCast(@alignCast(raw2));
            const keys_raw = c.malloc(n * @sizeOf(f64));
            defer c.free(keys_raw);
            const hkeys: ?[*]f64 = if (keys_raw) |kr| @ptrCast(@alignCast(kr)) else null;
            if (hkeys) |hk| {
                for (0..n) |i| hk[i] = childOrderKey(layer, children[i]);
            }
            for (0..n) |i| ord[i] = i;
            var start = n / 2;
            while (start > 0) {
                start -= 1;
                var root = start;
                while (true) {
                    var child = root * 2 + 1;
                    if (child >= n) break;
                    if (child + 1 < n and heapLess(layer, children, hkeys, ord[child], ord[child + 1])) child += 1;
                    if (!heapLess(layer, children, hkeys, ord[root], ord[child])) break;
                    const t = ord[root];
                    ord[root] = ord[child];
                    ord[child] = t;
                    root = child;
                }
            }
            var end = n;
            while (end > 1) {
                end -= 1;
                const t = ord[0];
                ord[0] = ord[end];
                ord[end] = t;
                var root: usize = 0;
                while (true) {
                    var child = root * 2 + 1;
                    if (child >= end) break;
                    if (child + 1 < end and heapLess(layer, children, hkeys, ord[child], ord[child + 1])) child += 1;
                    if (!heapLess(layer, children, hkeys, ord[root], ord[child])) break;
                    const t2 = ord[root];
                    ord[root] = ord[child];
                    ord[child] = t2;
                    root = child;
                }
            }
            return .{ .ptr = ord, .heap = ord };
        };
        order = @ptrCast(@alignCast(raw));
        tmp = order + n;
        keys = @ptrCast(@alignCast(order + n * 2));
        heap = order;
    }
    for (0..n) |i| {
        order[i] = i;
        keys[i] = childOrderKey(layer, children[i]);
    }
    var width: usize = 1;
    while (width < n) : (width *= 2) {
        var lo: usize = 0;
        while (lo < n) : (lo += width * 2) {
            const mid = @min(lo + width, n);
            const hi = @min(lo + width * 2, n);
            var a = lo;
            var b = mid;
            var k = lo;
            while (a < mid and b < hi) {
                if (keys[order[b]] < keys[order[a]]) {
                    tmp[k] = order[b];
                    b += 1;
                } else {
                    tmp[k] = order[a];
                    a += 1;
                }
                k += 1;
            }
            while (a < mid) : (a += 1) {
                tmp[k] = order[a];
                k += 1;
            }
            while (b < hi) : (b += 1) {
                tmp[k] = order[b];
                k += 1;
            }
            for (lo..hi) |i| order[i] = tmp[i];
        }
    }
    if (n > 64) {
        const co = c.malloc(n * @sizeOf(usize));
        const ck = c.malloc(n * @sizeOf(f64));
        const cc = c.malloc(n * @sizeOf(?*Layer));
        if (co != null and ck != null and cc != null) {
            c.free(@ptrCast(layer.order_retired));
            c.free(@ptrCast(layer.order_retired_keys));
            c.free(@ptrCast(layer.order_retired_children));
            layer.order_retired = layer.order_cache;
            layer.order_retired_keys = layer.order_cache_keys;
            layer.order_retired_children = layer.order_cache_children;
            layer.order_cache = @ptrCast(@alignCast(co.?));
            layer.order_cache_keys = @ptrCast(@alignCast(ck.?));
            layer.order_cache_children = @ptrCast(@alignCast(cc.?));
            _ = c.memcpy(@ptrCast(layer.order_cache.?), @ptrCast(order), n * @sizeOf(usize));
            _ = c.memcpy(@ptrCast(layer.order_cache_keys.?), @ptrCast(keys), n * @sizeOf(f64));
            _ = c.memcpy(@ptrCast(layer.order_cache_children.?), @ptrCast(children), n * @sizeOf(?*Layer));
            layer.order_cache_len = n;
            layer.order_cache_3d = layer.preserve_3d;
            layer.order_gen = layer.child_gen;
            layer.order_anc = ancFingerprint(layer);
        } else {
            c.free(co);
            c.free(ck);
            c.free(cc);
            layer.order_cache_len = 0;
        }
    }
    return .{ .ptr = order, .heap = heap };
}
fn blurRadius(radius_in: f32) c_int {
    if (!(radius_in > 0)) return 1;
    var radius: c_int = @intFromFloat(@min(radius_in * group_coord_scale, 128) * 0.5 + 0.5);
    if (radius < 1) radius = 1;
    if (radius > 64) radius = 64;
    return radius;
}
fn blurTmpExtra(w: c_int, radius_in: f32) usize {
    if (!(radius_in > 0) or w <= 0) return 0;
    const r: usize = @intCast(blurRadius(radius_in));
    return @as(usize, @intCast(w)) * ((2 * r + 1) * @sizeOf(u32) + 4 * @sizeOf(f32));
}
var blur_dropped_count: usize = 0;
fn blurBufferRegion(pixels: [*]u32, w: c_int, h: c_int, radius_in: f32, rx0_in: c_int, ry0_in: c_int, rx1_in: c_int, ry1_in: c_int) bool {
    if (!(radius_in > 0) or w <= 0 or h <= 0) return true;
    const radius = blurRadius(radius_in);
    const rx0 = @max(rx0_in, 0);
    const ry0 = @max(ry0_in, 0);
    const rx1 = @min(rx1_in, w);
    const ry1 = @min(ry1_in, h);
    if (rx1 <= rx0 or ry1 <= ry0) return true;
    const cnt: f32 = @floatFromInt(radius * 2 + 1);
    const rows: usize = @intCast(radius * 2 + 1);
    const tw_max: usize = @intCast(w);
    const raw = c.malloc(rows * tw_max * @sizeOf(u32) + tw_max * 4 * @sizeOf(f32)) orelse {
        blur_dropped_count +%= 1;
        return false;
    };
    defer c.free(raw);
    const ring: [*]u32 = @ptrCast(@alignCast(raw));
    const sums: [*]f32 = @ptrCast(@alignCast(ring + rows * tw_max));
    var pass: usize = 0;
    while (pass < 2) : (pass += 1) {
        const grow: c_int = if (pass == 0) radius else 0;
        const wx0 = @max(rx0 - grow, 0);
        const wy0 = @max(ry0 - grow, 0);
        const wx1 = @min(rx1 + grow, w);
        const wy1 = @min(ry1 + grow, h);
        const tw: usize = @intCast(wx1 - wx0);
        if (tw == 0 or wy1 <= wy0) continue;
        @memset(sums[0 .. tw * 4], 0);
        const total_rows: usize = @intCast(wy1 - wy0 + radius * 2);
        var seq: usize = 0;
        while (seq < total_rows) : (seq += 1) {
            const y = wy0 - radius + @as(c_int, @intCast(seq));
            const sy = @min(@max(y, 0), h - 1);
            const slot = ring + (seq % rows) * tw_max;
            var sum = [4]f32{ 0, 0, 0, 0 };
            var dx = wx0 - radius;
            while (dx <= wx0 + radius) : (dx += 1) {
                const sx = @min(@max(dx, 0), w - 1);
                const col = unpack(pixels[@as(usize, @intCast(sy)) * tw_max + @as(usize, @intCast(sx))]);
                for (0..3) |k| sum[k] += col[k] * col[3];
                sum[3] += col[3];
            }
            var x = wx0;
            while (x < wx1) : (x += 1) {
                var out = [4]f32{ 0, 0, 0, sum[3] / cnt };
                if (out[3] > 0) {
                    for (0..3) |k| out[k] = (sum[k] / cnt) / out[3];
                }
                slot[@as(usize, @intCast(x - wx0))] = pack(out);
                const out_sx = @min(@max(x - radius, 0), w - 1);
                const in_sx = @min(@max(x + radius + 1, 0), w - 1);
                const col_out = unpack(pixels[@as(usize, @intCast(sy)) * tw_max + @as(usize, @intCast(out_sx))]);
                const col_in = unpack(pixels[@as(usize, @intCast(sy)) * tw_max + @as(usize, @intCast(in_sx))]);
                for (0..3) |k| sum[k] += col_in[k] * col_in[3] - col_out[k] * col_out[3];
                sum[3] += col_in[3] - col_out[3];
            }
            for (0..tw) |xi| {
                const col = unpack(slot[xi]);
                for (0..3) |k| sums[xi * 4 + k] += col[k] * col[3];
                sums[xi * 4 + 3] += col[3];
            }
            if (seq >= @as(usize, @intCast(radius * 2))) {
                const yy = wy0 + @as(c_int, @intCast(seq)) - radius * 2;
                for (0..tw) |xi| {
                    var out = [4]f32{ 0, 0, 0, sums[xi * 4 + 3] / cnt };
                    if (out[3] > 0) {
                        for (0..3) |k| out[k] = (sums[xi * 4 + k] / cnt) / out[3];
                    }
                    pixels[@as(usize, @intCast(yy)) * tw_max + @as(usize, @intCast(wx0)) + xi] = pack(out);
                }
                const leave = ring + ((seq - @as(usize, @intCast(radius * 2))) % rows) * tw_max;
                for (0..tw) |xi| {
                    const col = unpack(leave[xi]);
                    for (0..3) |k| sums[xi * 4 + k] -= col[k] * col[3];
                    sums[xi * 4 + 3] -= col[3];
                }
            }
        }
    }
    return true;
}
fn blendModeChan(mode: c_int, cb: f32, cs: f32) f32 {
    return switch (mode) {
        1 => cb * cs,
        2 => cb + cs - cb * cs,
        3 => if (cb <= 0.5) 2.0 * cb * cs else 1.0 - 2.0 * (1.0 - cb) * (1.0 - cs),
        4 => if (cb < cs) cb else cs,
        5 => if (cb > cs) cb else cs,
        6 => blk: {
            if (cs <= 0.5) break :blk cb - (1.0 - 2.0 * cs) * cb * (1.0 - cb);
            const dd = if (cb <= 0.25) ((16.0 * cb - 12.0) * cb + 4.0) * cb else @sqrt(cb);
            break :blk cb + (2.0 * cs - 1.0) * (dd - cb);
        },
        7 => if (cb > cs) cb - cs else cs - cb,
        8 => cb + cs - 2.0 * cb * cs,
        9 => if (cs >= 1) 1 else @min(cb / (1.0 - cs), 1),
        10 => if (cs <= 0) 0 else 1.0 - @min((1.0 - cb) / cs, 1),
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
fn clipColor(col: [4]f32) [4]f32 {
    var r = col;
    const l = lumOf(r);
    const mn = @min(r[0], @min(r[1], r[2]));
    const mx = @max(r[0], @max(r[1], r[2]));
    if (mn < 0 and l > mn) {
        for (0..3) |k| r[k] = l + (r[k] - l) * l / (l - mn);
    }
    if (mx > 1 and mx > l) {
        for (0..3) |k| r[k] = l + (r[k] - l) * (1.0 - l) / (mx - l);
    }
    return r;
}
fn setLum(col: [4]f32, l: f32) [4]f32 {
    const d = l - lumOf(col);
    var r = col;
    for (0..3) |k| r[k] += d;
    return clipColor(r);
}
fn setSat(col: [4]f32, s: f32) [4]f32 {
    var idx = [3]usize{ 0, 1, 2 };
    var i: usize = 0;
    while (i < 3) : (i += 1) {
        var j: usize = i + 1;
        while (j < 3) : (j += 1) {
            if (col[idx[j]] < col[idx[i]]) {
                const tmp = idx[i];
                idx[i] = idx[j];
                idx[j] = tmp;
            }
        }
    }
    var r = col;
    if (col[idx[2]] > col[idx[0]]) {
        r[idx[1]] = (col[idx[1]] - col[idx[0]]) * s / (col[idx[2]] - col[idx[0]]);
        r[idx[2]] = s;
    } else {
        r[idx[1]] = 0;
        r[idx[2]] = 0;
    }
    r[idx[0]] = 0;
    return r;
}
fn blendModeColor(mode: c_int, dst: [4]f32, src: [4]f32) [4]f32 {
    var r = src;
    switch (mode) {
        11 => r = setLum(setSat(src, satOf(dst)), lumOf(dst)),
        12 => r = setLum(setSat(dst, satOf(src)), lumOf(dst)),
        13 => r = setLum(src, lumOf(dst)),
        14 => r = setLum(dst, lumOf(src)),
        else => {
            for (0..3) |k| r[k] = blendModeChan(mode, dst[k], src[k]);
        },
    }
    r[3] = src[3];
    return r;
}
const FilterParams = struct {
    brightness: f32 = 1,
    contrast: f32 = 1,
    grayscale: f32 = 0,
    sepia: f32 = 0,
    invert_amt: f32 = 0,
    opacity: f32 = 1,
    saturate: f32 = 1,
    hue_deg: f32 = 0,
};
fn applyFilterParams(col_in: [4]f32, fp: FilterParams) [4]f32 {
    var col = col_in;
    for (0..3) |k| col[k] *= fp.brightness;
    for (0..3) |k| col[k] = (col[k] - 0.5) * fp.contrast + 0.5;
    if (fp.grayscale != 0) {
        const g = 0.2126 * col[0] + 0.7152 * col[1] + 0.0722 * col[2];
        const amt = clampf(fp.grayscale, 0, 1);
        for (0..3) |k| col[k] = col[k] + (g - col[k]) * amt;
    }
    if (fp.sepia != 0) {
        const amt = clampf(fp.sepia, 0, 1);
        const rr = col[0];
        const gg = col[1];
        const bb = col[2];
        const sr = 0.393 * rr + 0.769 * gg + 0.189 * bb;
        const sg = 0.349 * rr + 0.686 * gg + 0.168 * bb;
        const sb = 0.272 * rr + 0.534 * gg + 0.131 * bb;
        col[0] = rr + (sr - rr) * amt;
        col[1] = gg + (sg - gg) * amt;
        col[2] = bb + (sb - bb) * amt;
    }
    if (fp.invert_amt != 0) {
        const amt = clampf(fp.invert_amt, 0, 1);
        for (0..3) |k| col[k] = col[k] + (1.0 - col[k] - col[k]) * amt;
    }
    if (fp.saturate != 1) {
        const sat = fp.saturate;
        const rr = col[0];
        const gg = col[1];
        const bb = col[2];
        col[0] = (0.213 + 0.787 * sat) * rr + (0.715 - 0.715 * sat) * gg + (0.072 - 0.072 * sat) * bb;
        col[1] = (0.213 - 0.213 * sat) * rr + (0.715 + 0.285 * sat) * gg + (0.072 - 0.072 * sat) * bb;
        col[2] = (0.213 - 0.213 * sat) * rr + (0.715 - 0.715 * sat) * gg + (0.072 + 0.928 * sat) * bb;
    }
    if (fp.hue_deg != 0) {
        const rad = fp.hue_deg * 3.141592653589793 / 180.0;
        const ch = cosf(rad);
        const sh = sinf(rad);
        const rr = col[0];
        const gg = col[1];
        const bb = col[2];
        col[0] = (0.213 + ch * 0.787 - sh * 0.213) * rr + (0.715 - ch * 0.715 - sh * 0.715) * gg + (0.072 - ch * 0.072 + sh * 0.928) * bb;
        col[1] = (0.213 - ch * 0.213 + sh * 0.143) * rr + (0.715 + ch * 0.285 + sh * 0.140) * gg + (0.072 - ch * 0.072 - sh * 0.283) * bb;
        col[2] = (0.213 - ch * 0.213 - sh * 0.787) * rr + (0.715 - ch * 0.715 + sh * 0.715) * gg + (0.072 + ch * 0.928 + sh * 0.072) * bb;
    }
    col[3] *= clampf(fp.opacity, 0, 1);
    return col;
}
fn layerFilterParams(layer: *Layer) FilterParams {
    return .{ .brightness = layer.filter_brightness, .contrast = layer.filter_contrast, .grayscale = layer.filter_grayscale, .sepia = layer.filter_sepia, .invert_amt = layer.filter_invert, .opacity = layer.filter_opacity, .saturate = layer.filter_saturate, .hue_deg = layer.filter_hue };
}
fn backdropFilterParams(layer: *Layer) FilterParams {
    return .{ .brightness = layer.backdrop_brightness, .contrast = layer.backdrop_contrast, .grayscale = layer.backdrop_grayscale, .sepia = layer.backdrop_sepia, .invert_amt = layer.backdrop_invert, .opacity = layer.backdrop_opacity, .saturate = layer.backdrop_saturate, .hue_deg = layer.backdrop_hue };
}
fn cornerCoverageLocal(layer: *Layer, lx: f32, ly: f32, aa: f32) f32 {
    const radii = layer.corner_radii;
    if (radii[0] <= 0 and radii[1] <= 0 and radii[2] <= 0 and radii[3] <= 0) return 1;
    if (layer.w <= 0 or layer.h <= 0) return 1;
    const w = @as(f32, @floatFromInt(layer.w));
    const h = @as(f32, @floatFromInt(layer.h));
    const max_r = @min(w, h) * 0.5;
    var r: f32 = 0;
    var qx: f32 = 0;
    var qy: f32 = 0;
    if (lx < w * 0.5 and ly < h * 0.5) {
        r = @min(radii[0], max_r);
        qx = r;
        qy = r;
    } else if (lx >= w * 0.5 and ly < h * 0.5) {
        r = @min(radii[1], max_r);
        qx = w - r;
        qy = r;
    } else if (lx >= w * 0.5 and ly >= h * 0.5) {
        r = @min(radii[2], max_r);
        qx = w - r;
        qy = h - r;
    } else {
        r = @min(radii[3], max_r);
        qx = r;
        qy = h - r;
    }
    if (r <= 0) {
        return if (lx >= 0 and ly >= 0 and lx < w and ly < h) 1 else 0;
    }
    const in_corner_x = lx < r or lx > w - r;
    const in_corner_y = ly < r or ly > h - r;
    if (!in_corner_x or !in_corner_y) {
        const edge = @min(@min(lx, w - lx), @min(ly, h - ly));
        return clampf(edge + 0.5, 0, 1);
    }
    const dx = lx - qx;
    const dy = ly - qy;
    const dist = @sqrt(dx * dx + dy * dy);
    return clampf((r - dist) / aa + 0.5, 0, 1);
}
fn cornerCoverage(layer: *Layer, world: [6]f32, cx: f32, cy: f32) f32 {
    if (layer.corner_radii[0] <= 0 and layer.corner_radii[1] <= 0 and layer.corner_radii[2] <= 0 and layer.corner_radii[3] <= 0) return 1;
    var inv: [6]f32 = undefined;
    if (!invert(world, &inv)) return 0;
    const lx = inv[0] * cx + inv[2] * cy + inv[4];
    const ly = inv[1] * cx + inv[3] * cy + inv[5];
    const scale = @sqrt(absf(world[0] * world[3] - world[1] * world[2]));
    const aa = if (scale > 0) 1.0 / scale else 1;
    return cornerCoverageLocal(layer, lx, ly, aa);
}
fn maskAlpha(layer: *Layer, world: [6]f32, cx: f32, cy: f32) f32 {
    const mask_layer = layer.mask orelse return 1;
    const mp = mask_layer.pixels orelse return 1;
    if (mask_layer.w <= 0 or mask_layer.h <= 0) return 0;
    var inv: [6]f32 = undefined;
    if (!invert(world, &inv)) return 0;
    var lx = (inv[0] * cx + inv[2] * cy + inv[4] - layer.mask_offset_x) / (if (layer.mask_scale_x != 0) layer.mask_scale_x else 1) - mask_layer.x;
    var ly = (inv[1] * cx + inv[3] * cy + inv[5] - layer.mask_offset_y) / (if (layer.mask_scale_y != 0) layer.mask_scale_y else 1) - mask_layer.y;
    var minv: [6]f32 = undefined;
    if (invert(mask_layer.m, &minv)) {
        const tx = minv[0] * lx + minv[2] * ly + minv[4];
        const ty = minv[1] * lx + minv[3] * ly + minv[5];
        lx = tx;
        ly = ty;
    }
    var ma: f32 = 0;
    if (lx >= 0 and ly >= 0 and lx < @as(f32, @floatFromInt(mask_layer.w)) and ly < @as(f32, @floatFromInt(mask_layer.h))) {
        const mc = sampleBilinear(mp, mask_layer.w, mask_layer.h, lx, ly);
        const mode = layer.mask_mode & 3;
        ma = if (mode == 1 or mode == 3) (0.2126 * mc[0] + 0.7152 * mc[1] + 0.0722 * mc[2]) * mc[3] else mc[3];
        if (mode >= 2) ma = 1.0 - ma;
    } else if ((layer.mask_mode & 3) >= 2) {
        ma = 1;
    }
    return clampf(ma * mask_layer.opacity, 0, 1);
}
const CornerMaskCtx = struct {
    inv: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    minv: [6]f32 = .{ 1, 0, 0, 1, 0, 0 },
    has_minv: bool = false,
    valid: bool = false,
    scale: f32 = 1,
};
fn cornerMaskCtx(layer: *Layer, world: [6]f32) CornerMaskCtx {
    var ctx = CornerMaskCtx{};
    if (!invert(world, &ctx.inv)) return ctx;
    ctx.valid = true;
    const det = world[0] * world[3] - world[1] * world[2];
    ctx.scale = @sqrt(absf(det));
    if (layer.mask) |mask_layer| {
        ctx.has_minv = invert(mask_layer.m, &ctx.minv);
    }
    return ctx;
}
fn cornerCoverageCtx(layer: *Layer, ctx: CornerMaskCtx, cx: f32, cy: f32) f32 {
    if (layer.corner_radii[0] <= 0 and layer.corner_radii[1] <= 0 and layer.corner_radii[2] <= 0 and layer.corner_radii[3] <= 0) return 1;
    if (!ctx.valid) return 0;
    const lx = ctx.inv[0] * cx + ctx.inv[2] * cy + ctx.inv[4];
    const ly = ctx.inv[1] * cx + ctx.inv[3] * cy + ctx.inv[5];
    const aa = if (ctx.scale > 0) 1.0 / ctx.scale else 1;
    return cornerCoverageLocal(layer, lx, ly, aa);
}
fn maskAlphaCtx(layer: *Layer, ctx: CornerMaskCtx, cx: f32, cy: f32) f32 {
    const mask_layer = layer.mask orelse return 1;
    const mp = mask_layer.pixels orelse return 1;
    if (mask_layer.w <= 0 or mask_layer.h <= 0) return 0;
    if (!ctx.valid) return 0;
    var lx = (ctx.inv[0] * cx + ctx.inv[2] * cy + ctx.inv[4] - layer.mask_offset_x) / (if (layer.mask_scale_x != 0) layer.mask_scale_x else 1) - mask_layer.x;
    var ly = (ctx.inv[1] * cx + ctx.inv[3] * cy + ctx.inv[5] - layer.mask_offset_y) / (if (layer.mask_scale_y != 0) layer.mask_scale_y else 1) - mask_layer.y;
    if (ctx.has_minv) {
        const tx = ctx.minv[0] * lx + ctx.minv[2] * ly + ctx.minv[4];
        const ty = ctx.minv[1] * lx + ctx.minv[3] * ly + ctx.minv[5];
        lx = tx;
        ly = ty;
    }
    var ma: f32 = 0;
    if (lx >= 0 and ly >= 0 and lx < @as(f32, @floatFromInt(mask_layer.w)) and ly < @as(f32, @floatFromInt(mask_layer.h))) {
        const mc = sampleBilinear(mp, mask_layer.w, mask_layer.h, lx, ly);
        const mode = layer.mask_mode & 3;
        ma = if (mode == 1 or mode == 3) (0.2126 * mc[0] + 0.7152 * mc[1] + 0.0722 * mc[2]) * mc[3] else mc[3];
        if (mode >= 2) ma = 1.0 - ma;
    } else if ((layer.mask_mode & 3) >= 2) {
        ma = 1;
    }
    return clampf(ma * mask_layer.opacity, 0, 1);
}
fn hasBackdropFilter(layer: *Layer) bool {
    return layer.backdrop_blur > 0 or layer.backdrop_brightness != 1 or layer.backdrop_contrast != 1 or layer.backdrop_grayscale != 0 or layer.backdrop_sepia != 0 or layer.backdrop_invert != 0 or layer.backdrop_opacity != 1 or layer.backdrop_saturate != 1 or layer.backdrop_hue != 0;
}
fn gpuComplexLayer(layer: *Layer) bool {
    if (layerEffective3d(layer)) return true;
    if (layer.opacity < 1 and layer.child_len > 0) return true;
    if (layer.filter_opacity < 1 and layer.child_len > 0) return true;
    if (layer.blend_mode != 0) return true;
    if (layer.filter_blur > 0 or layer.filter_brightness != 1 or layer.filter_contrast != 1 or layer.filter_grayscale != 0 or layer.filter_saturate != 1 or layer.filter_sepia != 0 or layer.filter_invert != 0 or layer.filter_hue != 0) return true;
    if ((layer.shadow_color & 0xFF) != 0 and (layer.shadow_blur > 0 or layer.shadow_dx != 0 or layer.shadow_dy != 0)) return true;
    if (layer.mask != null) return true;
    if (layer.corner_radii[0] > 0 or layer.corner_radii[1] > 0 or layer.corner_radii[2] > 0 or layer.corner_radii[3] > 0) return true;
    return false;
}
fn subtreeIntersectsRegion(layer: *Layer, world: [6]f32, parent_m: [6]f32, region: Region, depth: usize, ancestor_grow: f32) bool {
    if (depth > 256) return true;
    const gen: u64 = if (layer.comp) |comp| comp.collect_gen else 0;
    if (gen != 0 and layer.region_stamp == gen and layer.region_grow >= ancestor_grow) return layer.region_hit;
    var hit = false;
    const raw_bounds = if (layerEffective3d(layer)) blk: {
        var pb = layerProjectedBounds(layer, parent_m);
        const grow = layerEffectGrow(layer) + 2;
        pb.x -= grow;
        pb.y -= grow;
        pb.w += grow * 2;
        pb.h += grow * 2;
        break :blk pb;
    } else effectWorldRect(layer, world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
    const bounds = expandRect(raw_bounds, ancestor_grow);
    if (regionIntersects(region, bounds)) {
        hit = true;
    } else if (layer.children) |children| {
        const child_world = mul(mul(world, .{ 1, 0, 0, 1, -layer.scroll_x, -layer.scroll_y }), .{ 1, 0, 0, 1, 0, 0 });
        const child_grow = ancestor_grow + layerEffectGrow(layer);
        for (0..layer.child_len) |i| {
            if (children[i]) |child| {
                if (!child.visible or !(child.opacity > 0)) continue;
                if (subtreeIntersectsRegion(child, mul(child_world, layerLocalMatrix(child)), child_world, region, depth + 1, child_grow)) {
                    hit = true;
                    break;
                }
            }
        }
    }
    if (gen != 0) {
        layer.region_stamp = gen;
        layer.region_hit = hit;
        layer.region_grow = ancestor_grow;
    }
    return hit;
}
fn flattenLeafBoxes(layer: *Layer, child_world: [6]f32, boxes: *[32]Rect, nboxes: *usize, nodes: *usize, depth: usize, grouped: *bool) bool {
    if (depth > 8) return false;
    const children = layer.children orelse return true;
    for (0..layer.child_len) |ci| {
        nodes.* += 1;
        if (nodes.* > 256) return false;
        const only = children[ci] orelse continue;
        if (!only.visible or !(only.opacity > 0)) continue;
        const cw = mul(child_world, layerLocalMatrix(only));
        if (only.child_len == 0) {
            if (only.w <= 0 or only.h <= 0) continue;
            if (gpuComplexLayer(only) or hasBackdropFilter(only)) return false;
            const box = transformRect(cw, .{ .x = 0, .y = 0, .w = @floatFromInt(only.w), .h = @floatFromInt(only.h) });
            if (!finiteRect(box)) return false;
            if (nboxes.* >= 32) return false;
            boxes[nboxes.*] = box;
            nboxes.* += 1;
            continue;
        }
        if (hasBackdropFilter(only) or only.blend_mode != 0 or only.mask != null or layerEffective3d(only) or only.filter_blur > 0 or only.filter_brightness != 1 or only.filter_contrast != 1 or only.filter_grayscale != 0 or only.filter_saturate != 1 or only.filter_sepia != 0 or only.filter_invert != 0 or only.filter_hue != 0 or layerHasShadow(only) or only.corner_radii[0] > 0 or only.corner_radii[1] > 0 or only.corner_radii[2] > 0 or only.corner_radii[3] > 0) return false;
        if (only.opacity < 1 or only.filter_opacity < 1) grouped.* = true;
        if (only.pixels != null and only.w > 0 and only.h > 0) {
            const box = transformRect(cw, .{ .x = 0, .y = 0, .w = @floatFromInt(only.w), .h = @floatFromInt(only.h) });
            if (!finiteRect(box)) return false;
            if (nboxes.* >= 32) return false;
            boxes[nboxes.*] = box;
            nboxes.* += 1;
        }
        const grand_world = mul(cw, .{ 1, 0, 0, 1, -only.scroll_x, -only.scroll_y });
        if (!flattenLeafBoxes(only, grand_world, boxes, nboxes, nodes, depth + 1, grouped)) return false;
    }
    return true;
}
fn collectCmds(layer: *Layer, parent_m: [6]f32, parent_opacity: f32, parent_clip: Rect, has_parent_clip: bool, list: *CmdList, region: Region) bool {
    if (!layer.visible or !(layer.opacity > 0) or !(parent_opacity > 0)) return true;
    if (has_parent_clip and (parent_clip.w <= 0 or parent_clip.h <= 0)) return true;
    const world = mul(parent_m, layerLocalMatrix(layer));
    const opacity = clampf(parent_opacity * layer.opacity * clampf(layer.filter_opacity, 0, 1), 0, 1);
    var clip = parent_clip;
    var has_clip = has_parent_clip;
    if (layer.has_clip) {
        const wc = transformRect(world, layer.clip);
        if (has_clip) {
            const x0 = if (wc.x > clip.x) wc.x else clip.x;
            const y0 = if (wc.y > clip.y) wc.y else clip.y;
            const x1 = if (wc.x + wc.w < clip.x + clip.w) wc.x + wc.w else clip.x + clip.w;
            const y1 = if (wc.y + wc.h < clip.y + clip.h) wc.y + wc.h else clip.y + clip.h;
            clip = .{ .x = x0, .y = y0, .w = if (x1 > x0) x1 - x0 else 0, .h = if (y1 > y0) y1 - y0 else 0 };
        } else {
            clip = wc;
            has_clip = true;
        }
    }
    if (list.complex) return true;
    if (has_clip and !regionIntersects(region, clip)) return true;
    const bounds = if (layerEffective3d(layer)) blk: {
        var pb = layerProjectedBounds(layer, parent_m);
        const grow = layerEffectGrow(layer) + 2;
        pb.x -= grow;
        pb.y -= grow;
        pb.w += grow * 2;
        pb.h += grow * 2;
        break :blk pb;
    } else effectWorldRect(layer, world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
    const in_region = regionIntersects(region, bounds);
    if (!in_region and layer.child_len > 0 and !subtreeIntersectsRegion(layer, world, parent_m, region, 0, 0)) return true;
    if (!in_region and layer.child_len == 0) return true;
    const flattenable = layer.child_len >= 1 and layer.pixels == null and !hasBackdropFilter(layer) and layer.blend_mode == 0 and layer.mask == null and !layerEffective3d(layer) and layer.filter_blur <= 0 and layer.filter_brightness == 1 and layer.filter_contrast == 1 and layer.filter_grayscale == 0 and layer.filter_saturate == 1 and layer.filter_sepia == 0 and layer.filter_invert == 0 and layer.filter_hue == 0 and !layerHasShadow(layer) and layer.corner_radii[0] <= 0 and layer.corner_radii[1] <= 0 and layer.corner_radii[2] <= 0 and layer.corner_radii[3] <= 0 and blk: {
        const child_world0 = mul(world, .{ 1, 0, 0, 1, -layer.scroll_x, -layer.scroll_y });
        var boxes: [32]Rect = undefined;
        var nboxes: usize = 0;
        var nodes: usize = 0;
        var grouped = false;
        if (!flattenLeafBoxes(layer, child_world0, &boxes, &nboxes, &nodes, 0, &grouped)) break :blk false;
        const overlap_ok = parent_opacity >= 1 and layer.opacity >= 1 and layer.filter_opacity >= 1 and !grouped;
        if (!overlap_ok) {
            for (0..nboxes) |ai| {
                for (ai + 1..nboxes) |bi| {
                    const a = boxes[ai];
                    const b = boxes[bi];
                    if (a.x < b.x + b.w + 2 and b.x < a.x + a.w + 2 and a.y < b.y + b.h + 2 and b.y < a.y + a.h + 2) break :blk false;
                }
            }
        }
        break :blk true;
    };
    const needs_complex = (gpuComplexLayer(layer) or hasBackdropFilter(layer) or layer.isolation) and !flattenable;
    const self_visible = needs_complex and (in_region or (layer.child_len > 0 and subtreeIntersectsRegion(layer, world, parent_m, region, 0, 0))) and (layer.pixels != null or layer.child_len > 0);
    if (self_visible) {
        list.complex = true;
        return true;
    }
    if (in_region and layer.pixels != null and layer.w > 0 and layer.h > 0 and opacity > 0) {
        if (!ensure(DrawCmd, &list.items, list.len, &list.cap)) return false;
        if (!ensure(?*Layer, &list.layers, list.len, &list.layers_cap)) return false;
        const items = list.items orelse return false;
        (list.layers orelse return false)[list.len] = layer;
        items[list.len] = .{
            .layer_id = layer.id,
            .pixels = layer.pixels,
            .width = layer.w,
            .height = layer.h,
            .transform = world,
            .opacity = opacity,
            .clip = if (has_clip) clip else .{ .x = -1.0e9, .y = -1.0e9, .w = 2.0e9, .h = 2.0e9 },
        };
        list.len += 1;
    }
    if (layer.children) |children| {
        var order_buf: [64]usize = undefined;
        const child_order = sortedChildOrder(layer, &order_buf);
        defer c.free(@ptrCast(child_order.heap));
        const child_world = mul(world, .{ 1, 0, 0, 1, -layer.scroll_x, -layer.scroll_y });
        var child_clip = clip;
        var child_has_clip = has_clip;
        if (layer.overflow_hidden) {
            const wc = transformRect(world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
            child_clip = if (child_has_clip) intersectClip(child_clip, wc) else wc;
            child_has_clip = true;
        }
        for (0..layer.child_len) |oi| {
            const idx = childOrderIndex(layer, child_order, oi);
            if (children[idx]) |child| {
                if (!collectCmds(child, child_world, opacity, child_clip, child_has_clip, list, region)) return false;
            }
        }
    }
    return true;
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
fn sampleBilinear(pixels: [*]const u32, w: c_int, h: c_int, fx: f32, fy: f32) [4]f32 {
    if (w <= 0 or h <= 0 or !(fx > -1.0e6 and fx < 1.0e6) or !(fy > -1.0e6 and fy < 1.0e6)) return .{ 0, 0, 0, 0 };
    const x0f = floorf(fx - 0.5);
    const y0f = floorf(fy - 0.5);
    const tx = fx - 0.5 - x0f;
    const ty = fy - 0.5 - y0f;
    var out = [4]f32{ 0, 0, 0, 0 };
    for (0..2) |j| {
        for (0..2) |i| {
            const ix: i64 = @as(i64, @intFromFloat(x0f)) + @as(i64, @intCast(i));
            const iy: i64 = @as(i64, @intFromFloat(y0f)) + @as(i64, @intCast(j));
            if (ix < 0 or iy < 0 or ix >= w or iy >= h) continue;
            const wgt = (if (i == 0) 1.0 - tx else tx) * (if (j == 0) 1.0 - ty else ty);
            const col = unpack(pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(w)) + @as(usize, @intCast(ix))]);
            for (0..3) |k| out[k] += col[k] * col[3] * wgt;
            out[3] += col[3] * wgt;
        }
    }
    if (out[3] > 0) {
        for (0..3) |k| out[k] /= out[3];
    }
    return out;
}
fn drawCmdSoftware(cmd_in: DrawCmd, out: [*]u32, out_w: c_int, out_h: c_int, region: Region) void {
    var cmd = cmd_in;
    cmd.opacity = clampf(cmd.opacity, 0, 1);
    if (!(cmd.opacity > 0)) return;
    if (!finiteRect(region.bounds) or region.bounds.w <= 0 or region.bounds.h <= 0) return;
    const pixels = cmd.pixels orelse return;
    const tm = cmd.transform;
    if (tm[0] == 1 and tm[1] == 0 and tm[2] == 0 and tm[3] == 1 and tm[4] == floorf(tm[4]) and tm[5] == floorf(tm[5]) and absf(tm[4]) <= 1.0e6 and absf(tm[5]) <= 1.0e6 and cmd.width > 0 and cmd.height > 0) {
        const tx: c_int = @intFromFloat(tm[4]);
        const ty: c_int = @intFromFloat(tm[5]);
        const nrects_i = @max(region.len, 1);
        var ri_i: usize = 0;
        while (ri_i < nrects_i) : (ri_i += 1) {
            const rr = if (region.rects) |rects| rects[ri_i] else region.bounds;
            if (!finiteRect(rr) or !finiteRect(cmd.clip)) continue;
            var x0: c_int = @max(tx, @as(c_int, @intFromFloat(@ceil(rr.x - 0.5))));
            var y0: c_int = @max(ty, @as(c_int, @intFromFloat(@ceil(rr.y - 0.5))));
            var x1: c_int = @min(tx + cmd.width, @as(c_int, @intFromFloat(@ceil(rr.x + rr.w - 0.5))));
            var y1: c_int = @min(ty + cmd.height, @as(c_int, @intFromFloat(@ceil(rr.y + rr.h - 0.5))));
            x0 = @max(x0, @as(c_int, @intFromFloat(@ceil(cmd.clip.x - 0.5))));
            y0 = @max(y0, @as(c_int, @intFromFloat(@ceil(cmd.clip.y - 0.5))));
            x1 = @min(x1, @as(c_int, @intFromFloat(@ceil(cmd.clip.x + cmd.clip.w - 0.5))));
            y1 = @min(y1, @as(c_int, @intFromFloat(@ceil(cmd.clip.y + cmd.clip.h - 0.5))));
            if (x0 < 0) x0 = 0;
            if (y0 < 0) y0 = 0;
            if (x1 > out_w) x1 = out_w;
            if (y1 > out_h) y1 = out_h;
            var y = y0;
            while (y < y1) : (y += 1) {
                const src_row = @as(usize, @intCast(y - ty)) * @as(usize, @intCast(cmd.width)) + @as(usize, @intCast(x0 - tx));
                const dst_row = @as(usize, @intCast(y)) * @as(usize, @intCast(out_w)) + @as(usize, @intCast(x0));
                const row_len: usize = @intCast(x1 - x0);
                if (cmd.opacity >= 1) {
                    var all_opaque = true;
                    for (0..row_len) |k| {
                        if ((pixels[src_row + k] & 0xFF) != 0xFF) {
                            all_opaque = false;
                            break;
                        }
                    }
                    if (all_opaque) {
                        _ = c.memcpy(out + dst_row, pixels + src_row, row_len * @sizeOf(u32));
                        continue;
                    }
                }
                for (0..row_len) |k| {
                    var src = unpack(pixels[src_row + k]);
                    src[3] *= cmd.opacity;
                    if (src[3] <= 0) continue;
                    const idx = dst_row + k;
                    const dst = unpack(out[idx]);
                    const oa = src[3] + dst[3] * (1.0 - src[3]);
                    var result = [4]f32{ 0, 0, 0, oa };
                    if (oa > 0) {
                        for (0..3) |ch| result[ch] = (src[ch] * src[3] + dst[ch] * dst[3] * (1.0 - src[3])) / oa;
                    }
                    out[idx] = pack(result);
                }
            }
        }
        return;
    }
    var inv: [6]f32 = undefined;
    if (!invert(cmd.transform, &inv)) return;
    const bounds = transformRect(cmd.transform, .{ .x = 0, .y = 0, .w = @floatFromInt(cmd.width), .h = @floatFromInt(cmd.height) });
    if (!finiteRect(bounds)) return;
    const nrects = @max(region.len, 1);
    var ri: usize = 0;
    while (ri < nrects) : (ri += 1) {
    const rr = if (region.rects) |rects| rects[ri] else region.bounds;
    if (!finiteRect(rr)) continue;
    var x0: c_int = @intFromFloat(floorf(if (bounds.x > rr.x) bounds.x else rr.x));
    var y0: c_int = @intFromFloat(floorf(if (bounds.y > rr.y) bounds.y else rr.y));
    var x1: c_int = @as(c_int, @intFromFloat(floorf(if (bounds.x + bounds.w < rr.x + rr.w) bounds.x + bounds.w else rr.x + rr.w))) + 1;
    var y1: c_int = @as(c_int, @intFromFloat(floorf(if (bounds.y + bounds.h < rr.y + rr.h) bounds.y + bounds.h else rr.y + rr.h))) + 1;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > out_w) x1 = out_w;
    if (y1 > out_h) y1 = out_h;
    var y = y0;
    while (y < y1) : (y += 1) {
        var x = x0;
        while (x < x1) : (x += 1) {
            const cx = @as(f32, @floatFromInt(x)) + 0.5;
            const cy = @as(f32, @floatFromInt(y)) + 0.5;
            if (cx < rr.x or cx >= rr.x + rr.w or cy < rr.y or cy >= rr.y + rr.h) continue;
            if (cx < cmd.clip.x or cx >= cmd.clip.x + cmd.clip.w or cy < cmd.clip.y or cy >= cmd.clip.y + cmd.clip.h) continue;
            const lx = inv[0] * cx + inv[2] * cy + inv[4];
            const ly = inv[1] * cx + inv[3] * cy + inv[5];
            if (lx < 0 or ly < 0 or lx >= @as(f32, @floatFromInt(cmd.width)) or ly >= @as(f32, @floatFromInt(cmd.height))) continue;
            var src = sampleBilinear(pixels, cmd.width, cmd.height, lx, ly);
            src[3] *= cmd.opacity;
            if (src[3] <= 0) continue;
            const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(out_w)) + @as(usize, @intCast(x));
            const dst = unpack(out[idx]);
            const oa = src[3] + dst[3] * (1.0 - src[3]);
            var result = [4]f32{ 0, 0, 0, oa };
            if (oa > 0) {
                for (0..3) |k| result[k] = (src[k] * src[3] + dst[k] * dst[3] * (1.0 - src[3])) / oa;
            }
            out[idx] = pack(result);
        }
    }
    }
}
fn layerCmd(layer: *Layer, world: [6]f32, opacity: f32, clip: Rect, has_clip: bool) DrawCmd {
    return .{
        .layer_id = layer.id,
        .pixels = layer.pixels,
        .width = layer.w,
        .height = layer.h,
        .transform = world,
        .opacity = opacity,
        .clip = if (has_clip) clip else .{ .x = -1.0e9, .y = -1.0e9, .w = 2.0e9, .h = 2.0e9 },
    };
}
fn intersectClip(a: Rect, b: Rect) Rect {
    const x0 = if (a.x > b.x) a.x else b.x;
    const y0 = if (a.y > b.y) a.y else b.y;
    const x1 = if (a.x + a.w < b.x + b.w) a.x + a.w else b.x + b.w;
    const y1 = if (a.y + a.h < b.y + b.h) a.y + a.h else b.y + b.h;
    return .{ .x = x0, .y = y0, .w = if (x1 > x0) x1 - x0 else 0, .h = if (y1 > y0) y1 - y0 else 0 };
}
fn layerNeedsGroup(layer: *Layer) bool {
    if (layerEffective3d(layer)) return true;
    if (layer.opacity < 1 and layer.child_len > 0) return true;
    if (layer.blend_mode != 0) return true;
    if (layer.filter_blur > 0 or layer.filter_brightness != 1 or layer.filter_contrast != 1 or layer.filter_grayscale != 0 or layer.filter_opacity != 1 or layer.filter_saturate != 1 or layer.filter_sepia != 0 or layer.filter_invert != 0 or layer.filter_hue != 0) return true;
    if ((layer.shadow_color & 0xFF) != 0 and (layer.shadow_blur > 0 or layer.shadow_dx != 0 or layer.shadow_dy != 0)) return true;
    if (layer.mask != null) return true;
    if (layer.corner_radii[0] > 0 or layer.corner_radii[1] > 0 or layer.corner_radii[2] > 0 or layer.corner_radii[3] > 0) return true;
    if (layer.isolation) return true;
    return false;
}
fn subtreeEffectBounds(layer: *Layer, world: [6]f32, parent_m: [6]f32, depth: usize, budget: *usize, ancestor_grow: f32) ?Rect {
    if (depth > 256 or budget.* == 0) return null;
    budget.* -= 1;
    var result: ?Rect = null;
    if (layer.visible and layer.opacity > 0) {
        const b = if (layerEffective3d(layer)) blk: {
            var pb = layerProjectedBounds(layer, parent_m);
            const grow = layerEffectGrow(layer) + 2;
            pb.x -= grow;
            pb.y -= grow;
            pb.w += grow * 2;
            pb.h += grow * 2;
            break :blk pb;
        } else effectWorldRect(layer, world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
        const eb = expandRect(b, ancestor_grow);
        if (finiteRect(eb) and eb.w > 0 and eb.h > 0) result = eb;
    }
    if (layer.children) |children| {
        const child_world = mul(world, .{ 1, 0, 0, 1, -layer.scroll_x, -layer.scroll_y });
        for (0..layer.child_len) |i| {
            if (children[i]) |child| {
                if (!child.visible or !(child.opacity > 0)) continue;
                const cb = subtreeEffectBounds(child, mul(child_world, layerLocalMatrix(child)), child_world, depth + 1, budget, ancestor_grow + layerEffectGrow(layer)) orelse return null;
                if (result) |cur| {
                    const x0 = @min(cur.x, cb.x);
                    const y0 = @min(cur.y, cb.y);
                    const x1 = @max(cur.x + cur.w, cb.x + cb.w);
                    const y1 = @max(cur.y + cur.h, cb.y + cb.h);
                    result = .{ .x = x0, .y = y0, .w = x1 - x0, .h = y1 - y0 };
                } else {
                    result = cb;
                }
            }
        }
    }
    return result orelse Rect{ .x = 0, .y = 0, .w = 0, .h = 0 };
}
fn renderChildren(layer: *Layer, world: [6]f32, clip: Rect, has_clip: bool, out: [*]u32, out_w: c_int, out_h: c_int, region: Region) void {
    if (layer.children) |children| {
        var order_buf: [64]usize = undefined;
        const child_order = sortedChildOrder(layer, &order_buf);
        defer c.free(@ptrCast(child_order.heap));
        const child_world = mul(world, .{ 1, 0, 0, 1, -layer.scroll_x, -layer.scroll_y });
        var child_clip = clip;
        var child_has_clip = has_clip;
        if (layer.overflow_hidden) {
            const wc = transformRect(world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
            child_clip = if (child_has_clip) intersectClip(child_clip, wc) else wc;
            child_has_clip = true;
        }
        for (0..layer.child_len) |oi| {
            const idx = childOrderIndex(layer, child_order, oi);
            if (children[idx]) |child| renderLayer(child, child_world, child_clip, child_has_clip, out, out_w, out_h, region);
        }
    }
}
fn drawProjective(layer: *Layer, parent_m: [6]f32, clip: Rect, has_clip: bool, out: [*]u32, out_w: c_int, out_h: c_int, region: Region) void {
    const pixels = layer.pixels orelse return;
    var inv_parent: [6]f32 = undefined;
    if (!invert(parent_m, &inv_parent)) return;
    const bounds = layerProjectedBounds(layer, parent_m);
    if (!finiteRect(bounds) or !finiteRect(region.bounds)) return;
    const nrects = @max(region.len, 1);
    var ri: usize = 0;
    while (ri < nrects) : (ri += 1) {
    const rr = if (region.rects) |rects| rects[ri] else region.bounds;
    if (!finiteRect(rr)) continue;
    var x0: c_int = @intFromFloat(floorf(if (bounds.x > rr.x) bounds.x else rr.x));
    var y0: c_int = @intFromFloat(floorf(if (bounds.y > rr.y) bounds.y else rr.y));
    var x1: c_int = @as(c_int, @intFromFloat(floorf(if (bounds.x + bounds.w < rr.x + rr.w) bounds.x + bounds.w else rr.x + rr.w))) + 1;
    var y1: c_int = @as(c_int, @intFromFloat(floorf(if (bounds.y + bounds.h < rr.y + rr.h) bounds.y + bounds.h else rr.y + rr.h))) + 1;
    if (x0 < 0) x0 = 0;
    if (y0 < 0) y0 = 0;
    if (x1 > out_w) x1 = out_w;
    if (y1 > out_h) y1 = out_h;
    var y = y0;
    while (y < y1) : (y += 1) {
        var x = x0;
        while (x < x1) : (x += 1) {
            const cx = @as(f32, @floatFromInt(x)) + 0.5;
            const cy = @as(f32, @floatFromInt(y)) + 0.5;
            if (cx < rr.x or cx >= rr.x + rr.w or cy < rr.y or cy >= rr.y + rr.h) continue;
            if (has_clip and (cx < clip.x or cx >= clip.x + clip.w or cy < clip.y or cy >= clip.y + clip.h)) continue;
            const qx = inv_parent[0] * cx + inv_parent[2] * cy + inv_parent[4] - layer.x;
            const qy = inv_parent[1] * cx + inv_parent[3] * cy + inv_parent[5] - layer.y;
            var local: [2]f32 = undefined;
            if (!unprojectLocal(layer, qx, qy, &local)) continue;
            if (local[0] < 0 or local[1] < 0 or local[0] >= @as(f32, @floatFromInt(layer.w)) or local[1] >= @as(f32, @floatFromInt(layer.h))) continue;
            var src = sampleBilinear(pixels, layer.w, layer.h, local[0], local[1]);
            src[3] *= cornerCoverageLocal(layer, local[0], local[1], 1);
            if (src[3] <= 0) continue;
            const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(out_w)) + @as(usize, @intCast(x));
            const dst = unpack(out[idx]);
            const oa = src[3] + dst[3] * (1.0 - src[3]);
            var result = [4]f32{ 0, 0, 0, oa };
            if (oa > 0) {
                for (0..3) |k| result[k] = (src[k] * src[3] + dst[k] * dst[3] * (1.0 - src[3])) / oa;
            }
            out[idx] = pack(result);
        }
    }
    }
}
fn renderLayer(layer: *Layer, parent_m: [6]f32, parent_clip: Rect, has_parent_clip: bool, out: [*]u32, out_w: c_int, out_h: c_int, region: Region) void {
    if (!layer.visible or !(layer.opacity > 0)) return;
    if (!finiteRect(region.bounds) or region.bounds.w <= 0 or region.bounds.h <= 0) return;
    if (layerEffective3d(layer) and layer.backface_hidden and effectiveM4(layer)[10] <= 0) return;
    const world = if (layerEffective3d(layer)) mul(parent_m, .{ 1, 0, 0, 1, layer.x, layer.y }) else mul(parent_m, layerLocalMatrix(layer));
    var clip = parent_clip;
    var has_clip = has_parent_clip;
    if (layer.has_clip) {
        const wc = transformRect(world, layer.clip);
        clip = if (has_clip) intersectClip(clip, wc) else wc;
        has_clip = true;
    }
    if (has_clip and !regionIntersects(region, clip)) return;
    if (hasBackdropFilter(layer) and layer.w > 0 and layer.h > 0) {
        const bounds = if (layerEffective3d(layer)) layerProjectedBounds(layer, parent_m) else transformRect(world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
        if (!regionIntersects(region, bounds)) {
            // backdrop outside damage region: skip buffer work, children still render below
        } else {
        const pad: c_int = if (layer.backdrop_blur > 0) blurRadius(layer.backdrop_blur) * 2 + 2 else 2;
        var bx0: c_int = @max(@as(c_int, @intFromFloat(floorf(bounds.x))) - pad, @as(c_int, @intFromFloat(floorf(region.bounds.x))) - pad);
        var by0: c_int = @max(@as(c_int, @intFromFloat(floorf(bounds.y))) - pad, @as(c_int, @intFromFloat(floorf(region.bounds.y))) - pad);
        var bx1: c_int = @min(@as(c_int, @intFromFloat(floorf(bounds.x + bounds.w))) + 1 + pad, @as(c_int, @intFromFloat(floorf(region.bounds.x + region.bounds.w))) + 1 + pad);
        var by1: c_int = @min(@as(c_int, @intFromFloat(floorf(bounds.y + bounds.h))) + 1 + pad, @as(c_int, @intFromFloat(floorf(region.bounds.y + region.bounds.h))) + 1 + pad);
        if (bx0 < 0) bx0 = 0;
        if (by0 < 0) by0 = 0;
        if (bx1 > out_w) bx1 = out_w;
        if (by1 > out_h) by1 = out_h;
        if (bx1 > bx0 and by1 > by0) {
            var bw = bx1 - bx0;
            var bh = by1 - by0;
            var bn = @as(usize, @intCast(bw)) * @as(usize, @intCast(bh));
            var backdrop_bytes = bn * @sizeOf(u32) * (1 + @as(usize, if (layer.backdrop_blur > 0) 1 else 0)) + blurTmpExtra(bw, layer.backdrop_blur);
            var backdrop_ok = true;
            var backdrop_blur_dropped = false;
            if (layer.comp) |comp| {
                if (backdrop_bytes > comp.group_budget_bytes or comp.group_live_bytes > comp.group_budget_bytes - backdrop_bytes) {
                    if (layer.backdrop_blur > 0) {
                        backdrop_blur_dropped = true;
                        blur_dropped_count +%= 1;
                        backdrop_bytes = bn * @sizeOf(u32);
                    }
                    if ((backdrop_bytes > comp.group_budget_bytes or comp.group_live_bytes > comp.group_budget_bytes - backdrop_bytes) and pad > 0) {
                        bx0 = @max(bx0, @as(c_int, @intFromFloat(floorf(@max(bounds.x, region.bounds.x)))));
                        by0 = @max(by0, @as(c_int, @intFromFloat(floorf(@max(bounds.y, region.bounds.y)))));
                        bx1 = @min(bx1, @as(c_int, @intFromFloat(floorf(@min(bounds.x + bounds.w, region.bounds.x + region.bounds.w)))) + 1);
                        by1 = @min(by1, @as(c_int, @intFromFloat(floorf(@min(bounds.y + bounds.h, region.bounds.y + region.bounds.h)))) + 1);
                        if (bx1 > bx0 and by1 > by0) {
                            bw = bx1 - bx0;
                            bh = by1 - by0;
                            bn = @as(usize, @intCast(bw)) * @as(usize, @intCast(bh));
                            backdrop_bytes = bn * @sizeOf(u32);
                        }
                    }
                    if (backdrop_bytes > comp.group_budget_bytes or comp.group_live_bytes > comp.group_budget_bytes - backdrop_bytes) {
                        backdrop_ok = false;
                    } else {
                        comp.group_live_bytes += backdrop_bytes;
                    }
                } else {
                    comp.group_live_bytes += backdrop_bytes;
                }
            }
            const braw = if (backdrop_ok) c.malloc(bn * @sizeOf(u32)) else null;
            if (braw) |br| {
                defer {
                    if (layer.comp) |comp| comp.group_live_bytes -= @min(comp.group_live_bytes, backdrop_bytes);
                }
                const bbuf: [*]u32 = @ptrCast(@alignCast(br));
                var yy: c_int = 0;
                while (yy < bh) : (yy += 1) {
                    _ = c.memcpy(bbuf + @as(usize, @intCast(yy)) * @as(usize, @intCast(bw)), out + @as(usize, @intCast(by0 + yy)) * @as(usize, @intCast(out_w)) + @as(usize, @intCast(bx0)), @as(usize, @intCast(bw)) * @sizeOf(u32));
                }
                const sx0: c_int = @max(@as(c_int, @intFromFloat(floorf(@max(bounds.x, region.bounds.x)))) - bx0, 0);
                const sy0: c_int = @max(@as(c_int, @intFromFloat(floorf(@max(bounds.y, region.bounds.y)))) - by0, 0);
                const sx1: c_int = @min(@as(c_int, @intFromFloat(floorf(@min(bounds.x + bounds.w, region.bounds.x + region.bounds.w)))) + 1 - bx0, bw);
                const sy1: c_int = @min(@as(c_int, @intFromFloat(floorf(@min(bounds.y + bounds.h, region.bounds.y + region.bounds.h)))) + 1 - by0, bh);
                if (layer.backdrop_blur > 0 and !backdrop_blur_dropped) _ = blurBufferRegion(bbuf, bw, bh, layer.backdrop_blur, sx0, sy0, sx1, sy1);
                const fp = backdropFilterParams(layer);
                var fy2 = sy0;
                while (fy2 < sy1) : (fy2 += 1) {
                    var fx2 = sx0;
                    while (fx2 < sx1) : (fx2 += 1) {
                        const i = @as(usize, @intCast(fy2)) * @as(usize, @intCast(bw)) + @as(usize, @intCast(fx2));
                        const col = unpack(bbuf[i]);
                        if (col[3] > 0) bbuf[i] = pack(applyFilterParams(col, fp));
                    }
                }
                const cm_ctx = cornerMaskCtx(layer, world);
                yy = 0;
                while (yy < bh) : (yy += 1) {
                    const cy = @as(f32, @floatFromInt(by0 + yy)) + 0.5;
                    var spans: [64][2]f32 = undefined;
                    const nspans = regionRowSpans(region, cy, &spans);
                    for (0..nspans) |spi| {
                    var xx: c_int = @max(@as(c_int, @intFromFloat(@ceil(spans[spi][0] - 0.5))) - bx0, 0);
                    const xx_end: c_int = @min(@as(c_int, @intFromFloat(@ceil(spans[spi][1] - 0.5))) - bx0, bw);
                    while (xx < xx_end) : (xx += 1) {
                        const cx = @as(f32, @floatFromInt(bx0 + xx)) + 0.5;
                        if (cx < bounds.x or cx >= bounds.x + bounds.w or cy < bounds.y or cy >= bounds.y + bounds.h) continue;
                        if (has_clip and (cx < clip.x or cx >= clip.x + clip.w or cy < clip.y or cy >= clip.y + clip.h)) continue;
                        var cov = cornerCoverageCtx(layer, cm_ctx, cx, cy);
                        if (layer.mask != null) cov *= maskAlphaCtx(layer, cm_ctx, cx, cy);
                        cov *= layer.opacity;
                        if (cov <= 0) continue;
                        const idx = @as(usize, @intCast(by0 + yy)) * @as(usize, @intCast(out_w)) + @as(usize, @intCast(bx0 + xx));
                        const src = unpack(bbuf[@as(usize, @intCast(yy)) * @as(usize, @intCast(bw)) + @as(usize, @intCast(xx))]);
                        const dst = unpack(out[idx]);
                        var result = dst;
                        for (0..3) |k| result[k] = src[k] * cov + dst[k] * (1.0 - cov);
                        result[3] = src[3] * cov + dst[3] * (1.0 - cov);
                        out[idx] = pack(result);
                    }
                    }
                }
                c.free(br);
            } else if (backdrop_ok) {
                if (layer.comp) |comp| comp.group_live_bytes -= @min(comp.group_live_bytes, backdrop_bytes);
            }
        }
        }
    }
    if (layerNeedsGroup(layer)) {
        var clamp_rect: ?Rect = null;
        if (layer.child_len == 0 or layer.overflow_hidden) {
            const gb = if (layerEffective3d(layer)) blk: {
                var pb = layerProjectedBounds(layer, parent_m);
                const grow = layerEffectGrow(layer) + 2;
                pb.x -= grow;
                pb.y -= grow;
                pb.w += grow * 2;
                pb.h += grow * 2;
                break :blk pb;
            } else effectWorldRect(layer, world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
            if (!regionIntersects(region, gb)) return;
            if (finiteRect(gb)) {
                const pad = filterPad(layer) + shadowPad(layer) + 2;
                const base = if (layerEffective3d(layer)) layerProjectedBounds(layer, parent_m) else transformRect(world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
                clamp_rect = if (finiteRect(base)) groupClampRect(layer, base, pad) else gb;
            }
        } else {
            var bounds_budget: usize = 4096;
            if (subtreeEffectBounds(layer, world, parent_m, 0, &bounds_budget, 0)) |gb| {
                if (finiteRect(gb) and gb.w > 0 and gb.h > 0) {
                    const grow = layerEffectGrow(layer) + 2;
                    const expanded = Rect{ .x = gb.x - grow, .y = gb.y - grow, .w = gb.w + grow * 2, .h = gb.h + grow * 2 };
                    if (!regionIntersects(region, expanded)) return;
                    const pad = filterPad(layer) + shadowPad(layer) + 2;
                    clamp_rect = groupClampRect(layer, gb, pad);
                }
            }
        }
        const fpad: c_int = if (layer.filter_blur > 0) blurRadius(layer.filter_blur) * 2 + 2 else 2;
        const spad: c_int = if (layer.shadow_blur > 0) blurRadius(layer.shadow_blur) * 2 + 2 else 2;
        const sdx = scaledShadowDx(layer);
        const sdy = scaledShadowDy(layer);
        const sh_dx: c_int = @intFromFloat(floorf(sdx));
        const sh_dy: c_int = @intFromFloat(floorf(sdy));
        const rb_x0: c_int = @as(c_int, @intFromFloat(floorf(region.bounds.x)));
        const rb_y0: c_int = @as(c_int, @intFromFloat(floorf(region.bounds.y)));
        const rb_x1: c_int = @as(c_int, @intFromFloat(floorf(region.bounds.x + region.bounds.w))) + 1;
        const rb_y1: c_int = @as(c_int, @intFromFloat(floorf(region.bounds.y + region.bounds.h))) + 1;
        var gx0: c_int = @max(@min(rb_x0 - fpad, rb_x0 - sh_dx - spad - fpad), 0);
        var gy0: c_int = @max(@min(rb_y0 - fpad, rb_y0 - sh_dy - spad - fpad), 0);
        var gx1: c_int = @min(@max(rb_x1 + fpad, rb_x1 - sh_dx + spad + fpad), out_w);
        var gy1: c_int = @min(@max(rb_y1 + fpad, rb_y1 - sh_dy + spad + fpad), out_h);
        if (clamp_rect) |gb| {
            gx0 = @max(gx0, @as(c_int, @intFromFloat(floorf(gb.x))) - 2);
            gy0 = @max(gy0, @as(c_int, @intFromFloat(floorf(gb.y))) - 2);
            gx1 = @min(gx1, @as(c_int, @intFromFloat(floorf(gb.x + gb.w))) + 3);
            gy1 = @min(gy1, @as(c_int, @intFromFloat(floorf(gb.y + gb.h))) + 3);
            if (gx0 < 0) gx0 = 0;
            if (gy0 < 0) gy0 = 0;
            if (gx1 > out_w) gx1 = out_w;
            if (gy1 > out_h) gy1 = out_h;
        }
        if (gx1 <= gx0 or gy1 <= gy0) return;
        const gw: c_int = gx1 - gx0;
        const gh: c_int = gy1 - gy0;
        var inner_rect = Rect{ .x = 0, .y = 0, .w = @floatFromInt(gw), .h = @floatFromInt(gh) };
        const inner_region = regionFromRect(&inner_rect);
        var gworld = world;
        gworld[4] -= @floatFromInt(gx0);
        gworld[5] -= @floatFromInt(gy0);
        var gparent = parent_m;
        gparent[4] -= @floatFromInt(gx0);
        gparent[5] -= @floatFromInt(gy0);
        var gclip = clip;
        gclip.x -= @floatFromInt(gx0);
        gclip.y -= @floatFromInt(gy0);
        const n = @as(usize, @intCast(gw)) * @as(usize, @intCast(gh));
        const has_shadow_buf = layer.shadow_color != 0 and (layer.shadow_blur > 0 or layer.shadow_dx != 0 or layer.shadow_dy != 0);
        var group_buffers: usize = 1 + @as(usize, if (has_shadow_buf) 1 else 0) + @as(usize, if (layer.filter_blur > 0 or layer.shadow_blur > 0) 1 else 0);
        var group_bytes = n * @sizeOf(u32) * group_buffers + @max(blurTmpExtra(gw, layer.filter_blur), blurTmpExtra(gw, layer.shadow_blur));
        var group_ok = true;
        var shadow_dropped = false;
        var filter_blur_dropped = false;
        if (layer.comp) |comp| {
            if (group_bytes > comp.group_budget_bytes or comp.group_live_bytes > comp.group_budget_bytes - group_bytes) {
                if (has_shadow_buf) {
                    shadow_dropped = true;
                    if (layer.shadow_blur > 0) blur_dropped_count +%= 1;
                    group_buffers -= 1;
                    group_bytes = n * @sizeOf(u32) * group_buffers + blurTmpExtra(gw, layer.filter_blur);
                }
                if ((group_bytes > comp.group_budget_bytes or comp.group_live_bytes > comp.group_budget_bytes - group_bytes) and layer.filter_blur > 0) {
                    filter_blur_dropped = true;
                    blur_dropped_count +%= 1;
                    group_buffers = 1 + @as(usize, if (has_shadow_buf and !shadow_dropped) 1 else 0) + @as(usize, if (layer.shadow_blur > 0 and !shadow_dropped) 1 else 0);
                    group_bytes = n * @sizeOf(u32) * group_buffers + if (!shadow_dropped) blurTmpExtra(gw, layer.shadow_blur) else 0;
                }
                if (group_bytes > comp.group_budget_bytes or comp.group_live_bytes > comp.group_budget_bytes - group_bytes) {
                    group_ok = false;
                } else {
                    comp.group_live_bytes += group_bytes;
                }
            } else {
                comp.group_live_bytes += group_bytes;
            }
        }
        const raw = if (group_ok) c.calloc(n, @sizeOf(u32)) else null;
        if (raw) |r| {
            defer {
                if (layer.comp) |comp| comp.group_live_bytes -= @min(comp.group_live_bytes, group_bytes);
            }
            const tmp: [*]u32 = @ptrCast(@alignCast(r));
            if (layer.pixels != null and layer.w > 0 and layer.h > 0) {
                if (layerEffective3d(layer)) {
                    drawProjective(layer, gparent, gclip, has_clip, tmp, gw, gh, inner_region);
                } else {
                    drawCmdSoftware(layerCmd(layer, gworld, 1, gclip, has_clip), tmp, gw, gh, inner_region);
                    if (!layer.overflow_hidden and (layer.corner_radii[0] > 0 or layer.corner_radii[1] > 0 or layer.corner_radii[2] > 0 or layer.corner_radii[3] > 0)) {
                        const cb = transformRect(gworld, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
                        const cy0: c_int = if (finiteRect(cb)) @max(@as(c_int, @intFromFloat(floorf(cb.y))) - 1, 0) else 0;
                        const cy1: c_int = if (finiteRect(cb)) @min(@as(c_int, @intFromFloat(floorf(cb.y + cb.h))) + 2, gh) else gh;
                        const cx0: c_int = if (finiteRect(cb)) @max(@as(c_int, @intFromFloat(floorf(cb.x))) - 1, 0) else 0;
                        const cx1: c_int = if (finiteRect(cb)) @min(@as(c_int, @intFromFloat(floorf(cb.x + cb.w))) + 2, gw) else gw;
                        var yy: c_int = cy0;
                        while (yy < cy1) : (yy += 1) {
                            var xx: c_int = cx0;
                            while (xx < cx1) : (xx += 1) {
                                const idx2 = @as(usize, @intCast(yy)) * @as(usize, @intCast(gw)) + @as(usize, @intCast(xx));
                                if ((tmp[idx2] & 0xFF) == 0) continue;
                                var col2 = unpack(tmp[idx2]);
                                col2[3] *= cornerCoverage(layer, gworld, @as(f32, @floatFromInt(xx)) + 0.5, @as(f32, @floatFromInt(yy)) + 0.5);
                                tmp[idx2] = pack(col2);
                            }
                        }
                    }
                }
            }
            renderChildren(layer, gworld, gclip, has_clip, tmp, gw, gh, inner_region);
            const fp = layerFilterParams(layer);
            const fp_identity = fp.brightness == 1 and fp.contrast == 1 and fp.grayscale == 0 and fp.sepia == 0 and fp.invert_amt == 0 and fp.opacity >= 1 and fp.saturate == 1 and fp.hue_deg == 0;
            var gyy: c_int = if (fp_identity) gh else 0;
            while (gyy < gh) : (gyy += 1) {
                var gxx: c_int = 0;
                while (gxx < gw) : (gxx += 1) {
                    const i = @as(usize, @intCast(gyy)) * @as(usize, @intCast(gw)) + @as(usize, @intCast(gxx));
                    var col = unpack(tmp[i]);
                    if (col[3] <= 0) continue;
                    col = applyFilterParams(col, fp);
                    tmp[i] = pack(col);
                }
            }
            if (layer.filter_blur > 0 and !filter_blur_dropped) _ = blurBufferRegion(tmp, gw, gh, layer.filter_blur, 0, 0, gw, gh);
            var shadow: ?[*]u32 = null;
            if (!shadow_dropped and layer.shadow_color != 0 and (layer.shadow_blur > 0 or layer.shadow_dx != 0 or layer.shadow_dy != 0)) {
                const sraw = c.calloc(n, @sizeOf(u32));
                if (sraw) |sr| {
                    const sbuf: [*]u32 = @ptrCast(@alignCast(sr));
                    const sc = unpack(layer.shadow_color);
                    const sinit_x0: c_int = @max(rb_x0 - sh_dx - gx0 - spad, 0);
                    const sinit_y0: c_int = @max(rb_y0 - sh_dy - gy0 - spad, 0);
                    const sinit_x1: c_int = @min(rb_x1 - sh_dx - gx0 + spad, gw);
                    const sinit_y1: c_int = @min(rb_y1 - sh_dy - gy0 + spad, gh);
                    var siy: c_int = sinit_y0;
                    while (siy < sinit_y1) : (siy += 1) {
                        var six: c_int = sinit_x0;
                        while (six < sinit_x1) : (six += 1) {
                            const i = @as(usize, @intCast(siy)) * @as(usize, @intCast(gw)) + @as(usize, @intCast(six));
                            const a = unpack(tmp[i])[3] * sc[3];
                            sbuf[i] = pack(.{ sc[0], sc[1], sc[2], a });
                        }
                    }
                    if (layer.shadow_blur > 0) _ = blurBufferRegion(sbuf, gw, gh, layer.shadow_blur, @max(rb_x0 - sh_dx - gx0 - 2, 0), @max(rb_y0 - sh_dy - gy0 - 2, 0), @min(rb_x1 - sh_dx - gx0 + 2, gw), @min(rb_y1 - sh_dy - gy0 + 2, gh));
                    shadow = sbuf;
                }
            }
            defer c.free(@ptrCast(shadow));
            const cm_ctx = cornerMaskCtx(layer, world);
            var y: c_int = @max(@max(rb_y0, 0), gy0);
            const y_lim: c_int = @min(@min(rb_y1, out_h), gy1);
            const x_lim: c_int = @min(@min(rb_x1, out_w), gx1);
            while (y < y_lim) : (y += 1) {
                const cy = @as(f32, @floatFromInt(y)) + 0.5;
                var spans: [64][2]f32 = undefined;
                const nspans = regionRowSpans(region, cy, &spans);
                for (0..nspans) |spi| {
                var x: c_int = @max(@max(@max(rb_x0, 0), gx0), @as(c_int, @intFromFloat(@ceil(spans[spi][0] - 0.5))));
                const x_span_end: c_int = @min(x_lim, @as(c_int, @intFromFloat(@ceil(spans[spi][1] - 0.5))));
                while (x < x_span_end) : (x += 1) {
                    const cx = @as(f32, @floatFromInt(x)) + 0.5;
                    if (has_clip and (cx < clip.x or cx >= clip.x + clip.w or cy < clip.y or cy >= clip.y + clip.h)) continue;
                    const idx = @as(usize, @intCast(y)) * @as(usize, @intCast(out_w)) + @as(usize, @intCast(x));
                    const tidx = @as(usize, @intCast(y - gy0)) * @as(usize, @intCast(gw)) + @as(usize, @intCast(x - gx0));
                    if (shadow) |sbuf| {
                        const sx: c_int = @as(c_int, @intFromFloat(floorf(cx - sdx))) - gx0;
                        const sy: c_int = @as(c_int, @intFromFloat(floorf(cy - sdy))) - gy0;
                        if (sx >= 0 and sy >= 0 and sx < gw and sy < gh) {
                            var sh = unpack(sbuf[@as(usize, @intCast(sy)) * @as(usize, @intCast(gw)) + @as(usize, @intCast(sx))]);
                            sh[3] *= layer.opacity;
                            if (sh[3] > 0) {
                                const dst0 = unpack(out[idx]);
                                const oa0 = sh[3] + dst0[3] * (1.0 - sh[3]);
                                var res0 = [4]f32{ 0, 0, 0, oa0 };
                                if (oa0 > 0) {
                                    for (0..3) |k| res0[k] = (sh[k] * sh[3] + dst0[k] * dst0[3] * (1.0 - sh[3])) / oa0;
                                }
                                out[idx] = pack(res0);
                            }
                        }
                    }
                    var cov: f32 = if (layer.overflow_hidden) cornerCoverageCtx(layer, cm_ctx, cx, cy) else 1;
                    if (cov <= 0) continue;
                    var src = unpack(tmp[tidx]);
                    if (layer.mask != null) cov *= maskAlphaCtx(layer, cm_ctx, cx, cy);
                    src[3] *= layer.opacity * cov;
                    if (src[3] <= 0) continue;
                    const dst = unpack(out[idx]);
                    const oa = src[3] + dst[3] * (1.0 - src[3]);
                    var result = [4]f32{ 0, 0, 0, oa };
                    if (oa > 0) {
                        const blended = blendModeColor(layer.blend_mode, dst, src);
                        for (0..3) |k| {
                            const v = src[3] * (1.0 - dst[3]) * src[k] + src[3] * dst[3] * blended[k] + (1.0 - src[3]) * dst[3] * dst[k];
                            result[k] = v / oa;
                        }
                    }
                    out[idx] = pack(result);
                }
                }
            }
            c.free(r);
            return;
        } else if (group_ok) {
            if (layer.comp) |comp| comp.group_live_bytes -= @min(comp.group_live_bytes, group_bytes);
        }
        half_blk: {
            const has_corner = layer.corner_radii[0] > 0 or layer.corner_radii[1] > 0 or layer.corner_radii[2] > 0 or layer.corner_radii[3] > 0;
            const half_eligible = !layerEffective3d(layer) and gw >= 2 and gh >= 2;
            if (!half_eligible) break :half_blk;
            const hw: c_int = @divTrunc(gw + 1, 2) + 2;
            const hh: c_int = @divTrunc(gh + 1, 2) + 2;
            const half_shadow = layer.shadow_color != 0 and (layer.shadow_blur > 0 or layer.shadow_dx != 0 or layer.shadow_dy != 0);
            const half_buf_bytes = @as(usize, @intCast(hw)) * @as(usize, @intCast(hh)) * @sizeOf(u32);
            const half_bytes = half_buf_bytes * (1 + @as(usize, if (half_shadow) 1 else 0)) + @max(blurTmpExtra(hw, layer.filter_blur * 0.5), blurTmpExtra(hw, layer.shadow_blur * 0.5));
            if (layer.comp) |comp| {
                if (half_bytes > comp.group_budget_bytes or comp.group_live_bytes > comp.group_budget_bytes - half_bytes) break :half_blk;
                comp.group_live_bytes += half_bytes;
            }
            const half_raw = c.calloc(@as(usize, @intCast(hw)) * @as(usize, @intCast(hh)), @sizeOf(u32)) orelse {
                if (layer.comp) |comp| comp.group_live_bytes -= @min(comp.group_live_bytes, half_bytes);
                break :half_blk;
            };
            defer {
                c.free(half_raw);
                if (layer.comp) |comp| comp.group_live_bytes -= @min(comp.group_live_bytes, half_bytes);
            }
            const half_buf: [*]u32 = @ptrCast(@alignCast(half_raw));
            const hworld = [6]f32{ gworld[0] * 0.5, gworld[1] * 0.5, gworld[2] * 0.5, gworld[3] * 0.5, gworld[4] * 0.5 + 1, gworld[5] * 0.5 + 1 };
            const hclip = Rect{ .x = gclip.x * 0.5 + 1, .y = gclip.y * 0.5 + 1, .w = gclip.w * 0.5, .h = gclip.h * 0.5 };
            var half_rect = Rect{ .x = 0, .y = 0, .w = @floatFromInt(hw), .h = @floatFromInt(hh) };
            const half_region = regionFromRect(&half_rect);
            const saved_coord_scale = group_coord_scale;
            group_coord_scale = saved_coord_scale * 0.5;
            if (layer.pixels != null and layer.w > 0 and layer.h > 0) {
                drawCmdSoftware(layerCmd(layer, hworld, 1, hclip, has_clip), half_buf, hw, hh, half_region);
                if (has_corner and !layer.overflow_hidden and layer.child_len > 0) {
                    const cb = transformRect(hworld, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
                    const cy0: c_int = if (finiteRect(cb)) @max(@as(c_int, @intFromFloat(floorf(cb.y))) - 1, 0) else 0;
                    const cy1: c_int = if (finiteRect(cb)) @min(@as(c_int, @intFromFloat(floorf(cb.y + cb.h))) + 2, hh) else hh;
                    const cx0: c_int = if (finiteRect(cb)) @max(@as(c_int, @intFromFloat(floorf(cb.x))) - 1, 0) else 0;
                    const cx1: c_int = if (finiteRect(cb)) @min(@as(c_int, @intFromFloat(floorf(cb.x + cb.w))) + 2, hw) else hw;
                    var yy: c_int = cy0;
                    while (yy < cy1) : (yy += 1) {
                        var xx: c_int = cx0;
                        while (xx < cx1) : (xx += 1) {
                            const idx2 = @as(usize, @intCast(yy)) * @as(usize, @intCast(hw)) + @as(usize, @intCast(xx));
                            if ((half_buf[idx2] & 0xFF) == 0) continue;
                            var col2 = unpack(half_buf[idx2]);
                            col2[3] *= cornerCoverage(layer, hworld, @as(f32, @floatFromInt(xx)) + 0.5, @as(f32, @floatFromInt(yy)) + 0.5);
                            half_buf[idx2] = pack(col2);
                        }
                    }
                }
            }
            renderChildren(layer, hworld, hclip, has_clip, half_buf, hw, hh, half_region);
            group_coord_scale = saved_coord_scale;
            const half_fp = layerFilterParams(layer);
            const half_fp_identity = half_fp.brightness == 1 and half_fp.contrast == 1 and half_fp.grayscale == 0 and half_fp.sepia == 0 and half_fp.invert_amt == 0 and half_fp.opacity >= 1 and half_fp.saturate == 1 and half_fp.hue_deg == 0;
            const half_filter_in_buf = layer.filter_blur > 0 or half_shadow;
            if (half_filter_in_buf and !half_fp_identity) {
                const hn = @as(usize, @intCast(hw)) * @as(usize, @intCast(hh));
                for (0..hn) |hi| {
                    const col = unpack(half_buf[hi]);
                    if (col[3] <= 0) continue;
                    half_buf[hi] = pack(applyFilterParams(col, half_fp));
                }
            }
            if (layer.filter_blur > 0) _ = blurBufferRegion(half_buf, hw, hh, layer.filter_blur * 0.5, 0, 0, hw, hh);
            var half_shadow_buf: ?[*]u32 = null;
            if (half_shadow) {
                if (c.calloc(@as(usize, @intCast(hw)) * @as(usize, @intCast(hh)), @sizeOf(u32))) |sr| {
                    const sbuf: [*]u32 = @ptrCast(@alignCast(sr));
                    const sc = unpack(layer.shadow_color);
                    const hn = @as(usize, @intCast(hw)) * @as(usize, @intCast(hh));
                    for (0..hn) |hi| {
                        const a = unpack(half_buf[hi])[3] * sc[3];
                        if (a > 0) sbuf[hi] = pack(.{ sc[0], sc[1], sc[2], a });
                    }
                    if (layer.shadow_blur > 0) _ = blurBufferRegion(sbuf, hw, hh, layer.shadow_blur * 0.5, 0, 0, hw, hh);
                    half_shadow_buf = sbuf;
                }
            }
            defer c.free(@ptrCast(half_shadow_buf));
            const half_cm_ctx = cornerMaskCtx(layer, world);
            var hy: c_int = @max(@max(rb_y0, 0), gy0);
            const hy_lim: c_int = @min(@min(rb_y1, out_h), gy1);
            const hx_lim: c_int = @min(@min(rb_x1, out_w), gx1);
            while (hy < hy_lim) : (hy += 1) {
                const cy = @as(f32, @floatFromInt(hy)) + 0.5;
                var spans: [64][2]f32 = undefined;
                const nspans = regionRowSpans(region, cy, &spans);
                for (0..nspans) |spi| {
                    var hx: c_int = @max(@max(@max(rb_x0, 0), gx0), @as(c_int, @intFromFloat(@ceil(spans[spi][0] - 0.5))));
                    const hx_end: c_int = @min(hx_lim, @as(c_int, @intFromFloat(@ceil(spans[spi][1] - 0.5))));
                    while (hx < hx_end) : (hx += 1) {
                        const cx = @as(f32, @floatFromInt(hx)) + 0.5;
                        if (has_clip and (cx < clip.x or cx >= clip.x + clip.w or cy < clip.y or cy >= clip.y + clip.h)) continue;
                        const sample_x = (@as(f32, @floatFromInt(hx - gx0)) + 0.5) * 0.5 + 1;
                        const sample_y = (@as(f32, @floatFromInt(hy - gy0)) + 0.5) * 0.5 + 1;
                        const idx = @as(usize, @intCast(hy)) * @as(usize, @intCast(out_w)) + @as(usize, @intCast(hx));
                        if (half_shadow_buf) |sbuf| {
                            var sh = sampleBilinear(sbuf, hw, hh, sample_x - sdx * 0.5, sample_y - sdy * 0.5);
                            sh[3] *= layer.opacity;
                            if (sh[3] > 0) {
                                const dst0 = unpack(out[idx]);
                                const oa0 = sh[3] + dst0[3] * (1.0 - sh[3]);
                                var res0 = [4]f32{ 0, 0, 0, oa0 };
                                if (oa0 > 0) {
                                    for (0..3) |k| res0[k] = (sh[k] * sh[3] + dst0[k] * dst0[3] * (1.0 - sh[3])) / oa0;
                                }
                                out[idx] = pack(res0);
                            }
                        }
                        var cov: f32 = if (layer.overflow_hidden or layer.child_len == 0) cornerCoverageCtx(layer, half_cm_ctx, cx, cy) else 1;
                        if (cov <= 0) continue;
                        var src = sampleBilinear(half_buf, hw, hh, sample_x, sample_y);
                        if (src[3] <= 0) continue;
                        if (!half_filter_in_buf) src = applyFilterParams(src, half_fp);
                        if (layer.mask != null) cov *= maskAlphaCtx(layer, half_cm_ctx, cx, cy);
                        src[3] *= layer.opacity * cov;
                        if (src[3] <= 0) continue;
                        const dst = unpack(out[idx]);
                        const oa = src[3] + dst[3] * (1.0 - src[3]);
                        var result = [4]f32{ 0, 0, 0, oa };
                        if (oa > 0) {
                            const blended = blendModeColor(layer.blend_mode, dst, src);
                            for (0..3) |k| {
                                const v = src[3] * (1.0 - dst[3]) * src[k] + src[3] * dst[3] * blended[k] + (1.0 - src[3]) * dst[3] * dst[k];
                                result[k] = v / oa;
                            }
                        }
                        out[idx] = pack(result);
                    }
                }
            }
            return;
        }
    }
    if (layer.pixels != null and layer.w > 0 and layer.h > 0 and layer.opacity > 0) {
        drawCmdSoftware(layerCmd(layer, world, layer.opacity, clip, has_clip), out, out_w, out_h, region);
    }
    renderChildren(layer, world, clip, has_clip, out, out_w, out_h, region);
}
fn compositeInternal(comp: *Compositor, out: [*]u32, width: c_int, height: c_int, damage_only: bool) c_int {
    if (comp.compositing) return abi.ERR_INVALID;
    const saved_coord_scale = group_coord_scale;
    group_coord_scale = 1;
    defer group_coord_scale = saved_coord_scale;
    comp.compositing = true;
    defer {
        comp.compositing = false;
        processPendingDestroys(comp);
    }
    const root = comp.root orelse return abi.ERR_INVALID;
    const damage_gen_at_start = comp.damage_gen;
    var eff_damage_only = damage_only and !comp.damage_lost;
    if (eff_damage_only) {
        if (comp.damage) |items| {
            for (0..comp.damage_len) |i| {
                if (!finiteRect(items[i]) or items[i].w <= 0 or items[i].h <= 0) {
                    eff_damage_only = false;
                    break;
                }
            }
        } else if (comp.damage_len > 0) {
            eff_damage_only = false;
        }
    }
    if (!layerSizeOk(width, height)) return abi.ERR_INVALID;
    if (eff_damage_only and comp.damage_len == 0) return abi.OK;
    var list = CmdList{};
    defer c.free(@ptrCast(list.items));
    defer c.free(@ptrCast(list.layers));
    var damage_union = Rect{ .x = 0, .y = 0, .w = @floatFromInt(width), .h = @floatFromInt(height) };
    if (eff_damage_only) {
        if (comp.damage) |items| {
            var x0: f32 = 1.0e30;
            var y0: f32 = 1.0e30;
            var x1: f32 = -1.0e30;
            var y1: f32 = -1.0e30;
            for (0..comp.damage_len) |i| {
                if (items[i].x < x0) x0 = items[i].x;
                if (items[i].y < y0) y0 = items[i].y;
                if (items[i].x + items[i].w > x1) x1 = items[i].x + items[i].w;
                if (items[i].y + items[i].h > y1) y1 = items[i].y + items[i].h;
            }
            damage_union = .{ .x = x0, .y = y0, .w = x1 - x0, .h = y1 - y0 };
        }
        const ux0 = @max(damage_union.x, 0);
        const uy0 = @max(damage_union.y, 0);
        const ux1 = @min(damage_union.x + damage_union.w, @as(f32, @floatFromInt(width)));
        const uy1 = @min(damage_union.y + damage_union.h, @as(f32, @floatFromInt(height)));
        if (ux1 <= ux0 or uy1 <= uy0) {
            if (comp.damage_gen == damage_gen_at_start) {
                comp.damage_len = 0;
                comp.damage_lost = false;
            }
            return abi.OK;
        }
        damage_union = .{ .x = ux0, .y = uy0, .w = ux1 - ux0, .h = uy1 - uy0 };
    }
    var full_rect = damage_union;
    var damage_snapshot: [64]Rect = undefined;
    var damage_snapshot_len: usize = 0;
    if (eff_damage_only) {
        if (comp.damage) |items| {
            damage_snapshot_len = @min(comp.damage_len, 64);
            for (0..damage_snapshot_len) |i| damage_snapshot[i] = items[i];
        }
    }
    const region: Region = if (eff_damage_only)
        .{ .rects = &damage_snapshot, .len = damage_snapshot_len, .bounds = damage_union }
    else
        regionFromRect(&full_rect);
    comp.collect_gen +%= 1;
    if (comp.collect_gen == 0) comp.collect_gen = 1;
    comp.frame_count += 1;
    const gpu_region_active = comp.gpu_region_enabled and comp.gpu_region_fn != null;
    const gpu_active = comp.gpu_enabled and comp.gpu_fn != null;
    if (gpu_region_active or gpu_active) {
        if (collectCmds(root, .{ 1, 0, 0, 1, 0, 0 }, 1, .{}, false, &list, region) and !list.complex) {
            const gpu_rc: ?c_int = if (gpu_region_active)
                comp.gpu_region_fn.?(comp.gpu_region_ud, list.items, list.len, out, width, height, region.rects, region.len)
            else
                comp.gpu_fn.?(comp.gpu_ud, list.items, list.len, out, width, height, damage_union);
            if (gpu_rc) |rc| {
                if (rc == 0) {
                    comp.gpu_frame_count += 1;
                    if (comp.damage_gen == damage_gen_at_start) {
                        if (list.layers) |layers| {
                            for (0..list.len) |i| {
                                if (layers[i]) |l| l.texture_dirty = false;
                            }
                        }
                    }
                    if (comp.damage_gen == damage_gen_at_start) {
                        comp.damage_len = 0;
                        comp.damage_lost = false;
                    }
                    return abi.OK;
                }
            }
        }
    }
    comp.software_frame_count += 1;
    if (!eff_damage_only) {
        const n = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
        @memset(out[0..n], comp.background);
        renderLayer(root, .{ 1, 0, 0, 1, 0, 0 }, .{}, false, out, width, height, region);
    } else {
        if (damage_snapshot_len > 0) {
            const rects = &damage_snapshot;
            for (0..damage_snapshot_len) |ri| {
                const r = rects[ri];
                var y: c_int = @max(@as(c_int, @intFromFloat(floorf(r.y))), 0);
                const y_end: c_int = @min(@as(c_int, @intFromFloat(floorf(r.y + r.h - 0.001))) + 1, height);
                const x_start: c_int = @max(@as(c_int, @intFromFloat(floorf(r.x))), 0);
                const x_end: c_int = @min(@as(c_int, @intFromFloat(floorf(r.x + r.w - 0.001))) + 1, width);
                while (y < y_end) : (y += 1) {
                    if (x_end > x_start) @memset(out[@as(usize, @intCast(y)) * @as(usize, @intCast(width)) + @as(usize, @intCast(x_start)) ..][0..@intCast(x_end - x_start)], comp.background);
                }
            }
            renderLayer(root, .{ 1, 0, 0, 1, 0, 0 }, .{}, false, out, width, height, region);
        }
    }
    if (comp.damage_gen == damage_gen_at_start) {
        comp.damage_len = 0;
        comp.damage_lost = false;
    }
    return abi.OK;
}
export fn if_compositor_composite(comp: ?*Compositor, out: ?[*]u32, width: c_int, height: c_int) callconv(.c) c_int {
    const cp = comp orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0) return abi.ERR_INVALID;
    return compositeInternal(cp, o, width, height, false);
}
export fn if_compositor_composite_damage(comp: ?*Compositor, out: ?[*]u32, width: c_int, height: c_int) callconv(.c) c_int {
    const cp = comp orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0) return abi.ERR_INVALID;
    return compositeInternal(cp, o, width, height, true);
}

fn hitChain3d(layer: *Layer) bool {
    var p: ?*Layer = layer;
    var depth: usize = 0;
    while (p) |par| {
        depth += 1;
        if (depth > 512) return false;
        if (!par.preserve_3d) return false;
        if (par.has_3d) return true;
        p = par.parent;
    }
    return false;
}
fn hitSnapOf(layer: *Layer, child: ?*Layer) HitSnap {
    const ch = child orelse return .{};
    var flags: u32 = 0;
    if (ch.visible) flags |= 1;
    if (ch.opacity > 0) flags |= 2;
    if (ch.child_len == 0) flags |= 4;
    if (ch.overflow_hidden) flags |= 8;
    if (ch.has_3d) flags |= 16;
    if (ch.has_origin) flags |= 32;
    if (ch.has_clip) flags |= 64;
    const w64: u64 = @bitCast(@as(i64, ch.w));
    const h64: u64 = @bitCast(@as(i64, ch.h));
    return .{
        .child = ch,
        .vals = .{
            @bitCast(ch.x), @bitCast(ch.y),
            @truncate(w64), @truncate(w64 >> 32),
            @truncate(h64), @truncate(h64 >> 32),
            @bitCast(ch.m[0]), @bitCast(ch.m[1]), @bitCast(ch.m[2]),
            @bitCast(ch.m[3]), @bitCast(ch.m[4]), @bitCast(ch.m[5]),
            @bitCast(ch.origin_x), @bitCast(ch.origin_y),
            @bitCast(ch.clip.x), @bitCast(ch.clip.y),
            @bitCast(ch.clip.w), @bitCast(ch.clip.h),
        },
        .key = @bitCast(childOrderKey(layer, ch)),
        .flags = flags,
    };
}
fn hitSnapEq(a: HitSnap, b: HitSnap) bool {
    if (a.child != b.child or a.key != b.key or a.flags != b.flags) return false;
    for (0..18) |i| {
        if (a.vals[i] != b.vals[i]) return false;
    }
    return true;
}
fn hitIndexClear(layer: *Layer) void {
    c.free(@ptrCast(layer.hit_snap));
    c.free(@ptrCast(layer.hit_boxes));
    c.free(@ptrCast(layer.hit_rank));
    c.free(@ptrCast(layer.hit_grid_off));
    c.free(@ptrCast(layer.hit_grid_ent));
    c.free(@ptrCast(layer.hit_big));
    c.free(@ptrCast(layer.hit_rest));
    layer.hit_snap = null;
    layer.hit_snap_len = 0;
    layer.hit_boxes = null;
    layer.hit_rank = null;
    layer.hit_grid_off = null;
    layer.hit_grid_ent = null;
    layer.hit_big = null;
    layer.hit_big_len = 0;
    layer.hit_rest = null;
    layer.hit_rest_len = 0;
    layer.hit_disabled = false;
    layer.hit_cell_w = 0;
    layer.hit_cell_h = 0;
}
fn hitIndexValid(layer: *Layer) bool {
    const n = layer.child_len;
    if (n <= 64 or layer.hit_snap_len != n) return false;
    if (layer.hit_preserve != layer.preserve_3d) return false;
    if (layer.hit_chain3d != hitChain3d(layer)) return false;
    if (layer.hit_gen == layer.child_gen and layer.hit_anc == ancFingerprint(layer)) return true;
    const snap = layer.hit_snap orelse return false;
    const children = layer.children orelse return false;
    for (0..n) |i| {
        if (!hitSnapEq(snap[i], hitSnapOf(layer, children[i]))) return false;
    }
    layer.hit_gen = layer.child_gen;
    layer.hit_anc = ancFingerprint(layer);
    return true;
}
fn hitCellCoord(v: f32) i64 {
    if (!(v == v)) return 0;
    if (v <= 0) return 0;
    if (v >= 16) return 15;
    return @intFromFloat(@floor(v));
}
fn hitCellRange(bounds: [4]f32, cell_w: f32, cell_h: f32, box: [4]f32) [4]usize {
    const cx0: i64 = hitCellCoord((box[0] - bounds[0]) / cell_w);
    const cy0: i64 = hitCellCoord((box[1] - bounds[1]) / cell_h);
    const cx1: i64 = hitCellCoord((box[0] + box[2] - bounds[0]) / cell_w);
    const cy1: i64 = hitCellCoord((box[1] + box[3] - bounds[1]) / cell_h);
    return .{
        @intCast(@min(@max(cx0, 0), 15)),
        @intCast(@min(@max(cy0, 0), 15)),
        @intCast(@min(@max(cx1, 0), 15)),
        @intCast(@min(@max(cy1, 0), 15)),
    };
}
fn hitIndexBuild(layer: *Layer) void {
    const n = layer.child_len;
    const children = layer.children orelse return;
    hitIndexClear(layer);
    layer.hit_disabled = true;
    layer.hit_preserve = layer.preserve_3d;
    layer.hit_chain3d = hitChain3d(layer);
    const snap_raw = c.malloc(n * @sizeOf(HitSnap)) orelse return;
    const snap: [*]HitSnap = @ptrCast(@alignCast(snap_raw));
    for (0..n) |i| snap[i] = hitSnapOf(layer, children[i]);
    layer.hit_snap = snap;
    layer.hit_snap_len = n;
    layer.hit_gen = layer.child_gen;
    layer.hit_anc = ancFingerprint(layer);
    layer.hit_disabled = true;
    var order_buf: [64]usize = undefined;
    const order = sortedChildOrder(layer, &order_buf);
    defer c.free(@ptrCast(order.heap));
    if (order.select) return;
    const boxes_raw = c.malloc(n * @sizeOf([4]f32)) orelse return;
    const boxes: [*][4]f32 = @ptrCast(@alignCast(boxes_raw));
    const rank_raw = c.malloc(n * @sizeOf(u32)) orelse {
        c.free(boxes_raw);
        return;
    };
    const rank: [*]u32 = @ptrCast(@alignCast(rank_raw));
    for (0..n) |oi| rank[childOrderIndex(layer, order, oi)] = @intCast(oi);
    var bounds: [4]f32 = .{ 0, 0, 0, 0 };
    var indexed_count: usize = 0;
    var rest_count: usize = 0;
    for (0..n) |i| {
        boxes[i] = .{ 0, 0, -1, -1 };
        const ch = children[i] orelse continue;
        if (!ch.visible or !(ch.opacity > 0)) continue;
        const clip_internal = ch.has_clip and !ch.overflow_hidden and ch.child_len > 0;
        const can_index = (ch.child_len == 0 or ch.overflow_hidden or ch.has_clip) and !ch.has_3d and !layer.hit_chain3d and ((ch.w > 0 and ch.h > 0) or clip_internal);
        if (!can_index) {
            rest_count += 1;
            continue;
        }
        var b = transformRect(layerLocalMatrix(ch), .{ .x = 0, .y = 0, .w = @floatFromInt(ch.w), .h = @floatFromInt(ch.h) });
        if (clip_internal) {
            const cb = transformRect(layerLocalMatrix(ch), ch.clip);
            if (!finiteRect(cb)) {
                rest_count += 1;
                continue;
            }
            b = cb;
        }
        if (!finiteRect(b) or !(b.w > 0) or !(b.h > 0)) {
            rest_count += 1;
            continue;
        }
        const eps = (if (ch.child_len > 0) @as(f32, 1.01) else @as(f32, 0.01)) + 0.0001 * @max(b.w, b.h);
        boxes[i] = .{ b.x - eps, b.y - eps, b.w + eps * 2, b.h + eps * 2 };
        if (indexed_count == 0) {
            bounds = boxes[i];
        } else {
            const x0 = @min(bounds[0], boxes[i][0]);
            const y0 = @min(bounds[1], boxes[i][1]);
            const x1 = @max(bounds[0] + bounds[2], boxes[i][0] + boxes[i][2]);
            const y1 = @max(bounds[1] + bounds[3], boxes[i][1] + boxes[i][3]);
            bounds = .{ x0, y0, x1 - x0, y1 - y0 };
        }
        indexed_count += 1;
    }
    var rest_only = indexed_count < 32 or !(bounds[2] > 0) or !(bounds[3] > 0);
    if (rest_only) bounds = .{ 0, 0, 1, 1 };
    const cell_w = bounds[2] / 16;
    const cell_h = bounds[3] / 16;
    var counts: [256]u32 = @splat(0);
    var big_count: usize = 0;
    var ent_count: usize = 0;
    if (!rest_only) {
        for (0..n) |i| {
            if (boxes[i][2] < 0) continue;
            const r = hitCellRange(bounds, cell_w, cell_h, boxes[i]);
            const cells = (r[2] - r[0] + 1) * (r[3] - r[1] + 1);
            if (cells > 64) {
                big_count += 1;
                continue;
            }
            ent_count += cells;
            for (r[1]..r[3] + 1) |cy| {
                for (r[0]..r[2] + 1) |cx| counts[cy * 16 + cx] += 1;
            }
        }
        if (ent_count > n * 4 + 1024 or ent_count > 1048576) {
            rest_only = true;
            big_count = 0;
            ent_count = 0;
            counts = @splat(0);
            bounds = .{ 0, 0, 1, 1 };
        }
    }
    const off_raw = c.malloc(257 * @sizeOf(u32)) orelse {
        c.free(boxes_raw);
        c.free(rank_raw);
        return;
    };
    const off: [*]u32 = @ptrCast(@alignCast(off_raw));
    var acc: u32 = 0;
    for (0..256) |i| {
        off[i] = acc;
        acc += counts[i];
    }
    off[256] = acc;
    const ent_raw = c.malloc(@max(ent_count, 1) * @sizeOf(u32)) orelse {
        c.free(boxes_raw);
        c.free(rank_raw);
        c.free(off_raw);
        return;
    };
    const ent: [*]u32 = @ptrCast(@alignCast(ent_raw));
    const big_raw = c.malloc(@max(big_count, 1) * @sizeOf(u32)) orelse {
        c.free(boxes_raw);
        c.free(rank_raw);
        c.free(off_raw);
        c.free(ent_raw);
        return;
    };
    const big: [*]u32 = @ptrCast(@alignCast(big_raw));
    const rest_cap = rest_count + if (rest_only) indexed_count else 0;
    const rest_raw = c.malloc(@max(rest_cap, 1) * @sizeOf(u32)) orelse {
        c.free(boxes_raw);
        c.free(rank_raw);
        c.free(off_raw);
        c.free(ent_raw);
        c.free(big_raw);
        return;
    };
    const rest: [*]u32 = @ptrCast(@alignCast(rest_raw));
    var cursor: [256]u32 = undefined;
    for (0..256) |i| cursor[i] = off[i];
    var big_len: usize = 0;
    var rest_len: usize = 0;
    var oi = n;
    while (oi > 0) {
        oi -= 1;
        const idx = childOrderIndex(layer, order, oi);
        const ch = children[idx] orelse continue;
        if (!ch.visible or !(ch.opacity > 0)) continue;
        if (rest_only or boxes[idx][2] < 0) {
            rest[rest_len] = @intCast(idx);
            rest_len += 1;
            continue;
        }
        const r = hitCellRange(bounds, cell_w, cell_h, boxes[idx]);
        const cells = (r[2] - r[0] + 1) * (r[3] - r[1] + 1);
        if (cells > 64) {
            big[big_len] = @intCast(idx);
            big_len += 1;
            continue;
        }
        for (r[1]..r[3] + 1) |cy| {
            for (r[0]..r[2] + 1) |cx| {
                const cell = cy * 16 + cx;
                ent[cursor[cell]] = @intCast(idx);
                cursor[cell] += 1;
            }
        }
    }
    layer.hit_boxes = boxes;
    layer.hit_rank = rank;
    layer.hit_grid_off = off;
    layer.hit_grid_ent = ent;
    layer.hit_big = big;
    layer.hit_big_len = big_len;
    layer.hit_rest = rest;
    layer.hit_rest_len = rest_len;
    layer.hit_bounds = bounds;
    layer.hit_cell_w = if (rest_only) bounds[2] / 16 else cell_w;
    layer.hit_cell_h = if (rest_only) bounds[3] / 16 else cell_h;
    layer.hit_disabled = false;
}
fn hitTestChild(child: *Layer, child_world: [6]f32, child_clip: Rect, child_has_clip: bool, x: f32, y: f32, depth: usize) ?*Layer {
    if (!child.visible or !(child.opacity > 0)) return null;
    if (child.has_clip and child.child_len > 0 and !child.overflow_hidden) {
        const cw = mul(child_world, layerLocalMatrix(child));
        const cb = transformRect(cw, child.clip);
        if (finiteRect(cb) and (x < cb.x or x >= cb.x + cb.w or y < cb.y or y >= cb.y + cb.h)) return null;
    }
    if (child.child_len == 0 or child.overflow_hidden) {
        const cw = if (layerEffective3d(child)) mul(child_world, .{ 1, 0, 0, 1, child.x, child.y }) else mul(child_world, layerLocalMatrix(child));
        const cb = if (layerEffective3d(child)) layerProjectedBounds(child, child_world) else transformRect(cw, .{ .x = 0, .y = 0, .w = @floatFromInt(child.w), .h = @floatFromInt(child.h) });
        if (finiteRect(cb) and (x < cb.x - 1 or x >= cb.x + cb.w + 1 or y < cb.y - 1 or y >= cb.y + cb.h + 1)) return null;
    }
    return hitTestLayer(child, child_world, child_clip, child_has_clip, x, y, depth + 1);
}
fn hitTestLayer(layer: *Layer, parent_m: [6]f32, parent_clip: Rect, has_parent_clip: bool, x: f32, y: f32, depth: usize) ?*Layer {
    if (depth > 300) return null;
    if (!layer.visible or !(layer.opacity > 0)) return null;
    if (layerEffective3d(layer) and layer.backface_hidden and effectiveM4(layer)[10] <= 0) return null;
    const world = if (layerEffective3d(layer)) mul(parent_m, .{ 1, 0, 0, 1, layer.x, layer.y }) else mul(parent_m, layerLocalMatrix(layer));
    var clip = parent_clip;
    var has_clip = has_parent_clip;
    if (layer.has_clip) {
        const wc = transformRect(world, layer.clip);
        clip = if (has_clip) intersectClip(clip, wc) else wc;
        has_clip = true;
    }
    if (has_clip and (x < clip.x or x >= clip.x + clip.w or y < clip.y or y >= clip.y + clip.h)) return null;
    if (layer.children) |children| {
        const child_world = mul(world, .{ 1, 0, 0, 1, -layer.scroll_x, -layer.scroll_y });
        var child_clip = clip;
        var child_has_clip = has_clip;
        if (layer.overflow_hidden) {
            const wc = transformRect(world, .{ .x = 0, .y = 0, .w = @floatFromInt(layer.w), .h = @floatFromInt(layer.h) });
            child_clip = if (child_has_clip) intersectClip(child_clip, wc) else wc;
            child_has_clip = true;
        }
        if (layer.child_len <= 64 and layer.hit_snap_len > 8192) hitIndexClear(layer);
        var handled = false;
        if (layer.child_len > 64) {
            if (!hitIndexValid(layer)) hitIndexBuild(layer);
            if (!layer.hit_disabled) {
                var inv: [6]f32 = undefined;
                if (invert(child_world, &inv)) {
                    const px = inv[0] * x + inv[2] * y + inv[4];
                    const py = inv[1] * x + inv[3] * y + inv[5];
                    const off = layer.hit_grid_off.?;
                    const ent = layer.hit_grid_ent.?;
                    const big = layer.hit_big.?;
                    const rest = layer.hit_rest.?;
                    const boxes = layer.hit_boxes.?;
                    const rank = layer.hit_rank.?;
                    var cell_start: usize = 0;
                    var cell_end: usize = 0;
                    const bd = layer.hit_bounds;
                    if (px >= bd[0] and px < bd[0] + bd[2] and py >= bd[1] and py < bd[1] + bd[3]) {
                        const cx: usize = @intCast(@min(@max(@as(i64, @intFromFloat(@floor((px - bd[0]) / layer.hit_cell_w))), 0), 15));
                        const cy: usize = @intCast(@min(@max(@as(i64, @intFromFloat(@floor((py - bd[1]) / layer.hit_cell_h))), 0), 15));
                        cell_start = off[cy * 16 + cx];
                        cell_end = off[cy * 16 + cx + 1];
                    }
                    handled = true;
                    var a = cell_start;
                    var b: usize = 0;
                    var d: usize = 0;
                    while (a < cell_end or b < layer.hit_big_len or d < layer.hit_rest_len) {
                        var pick: u32 = 0;
                        var pick_rank: i64 = -1;
                        var pick_src: usize = 3;
                        if (a < cell_end and @as(i64, rank[ent[a]]) > pick_rank) {
                            pick = ent[a];
                            pick_rank = rank[ent[a]];
                            pick_src = 0;
                        }
                        if (b < layer.hit_big_len and @as(i64, rank[big[b]]) > pick_rank) {
                            pick = big[b];
                            pick_rank = rank[big[b]];
                            pick_src = 1;
                        }
                        if (d < layer.hit_rest_len and @as(i64, rank[rest[d]]) > pick_rank) {
                            pick = rest[d];
                            pick_rank = rank[rest[d]];
                            pick_src = 2;
                        }
                        if (pick_src == 0) {
                            a += 1;
                        } else if (pick_src == 1) {
                            b += 1;
                        } else {
                            d += 1;
                        }
                        if (pick_src != 2) {
                            const bx = boxes[pick];
                            if (px < bx[0] or px >= bx[0] + bx[2] or py < bx[1] or py >= bx[1] + bx[3]) continue;
                        }
                        if (children[pick]) |child| {
                            if (hitTestChild(child, child_world, child_clip, child_has_clip, x, y, depth)) |hit| return hit;
                        }
                    }
                }
            }
        }
        if (!handled) {
            var order_buf: [64]usize = undefined;
            const child_order = sortedChildOrder(layer, &order_buf);
            defer c.free(@ptrCast(child_order.heap));
            var i = layer.child_len;
            while (i > 0) {
                i -= 1;
                const idx = childOrderIndex(layer, child_order, i);
                if (children[idx]) |child| {
                    if (hitTestChild(child, child_world, child_clip, child_has_clip, x, y, depth)) |hit| return hit;
                }
            }
        }
    }
    if (!layer.pointer_events) return null;
    if (has_clip and (x < clip.x or x >= clip.x + clip.w or y < clip.y or y >= clip.y + clip.h)) return null;
    var lx: f32 = 0;
    var ly: f32 = 0;
    if (layerEffective3d(layer)) {
        var inv_parent: [6]f32 = undefined;
        if (!invert(parent_m, &inv_parent)) return null;
        const qx = inv_parent[0] * x + inv_parent[2] * y + inv_parent[4] - layer.x;
        const qy = inv_parent[1] * x + inv_parent[3] * y + inv_parent[5] - layer.y;
        var local: [2]f32 = undefined;
        if (!unprojectLocal(layer, qx, qy, &local)) return null;
        lx = local[0];
        ly = local[1];
        if (cornerCoverageLocal(layer, lx, ly, 1) <= 0.5) return null;
    } else {
        var inv: [6]f32 = undefined;
        if (!invert(world, &inv)) return null;
        lx = inv[0] * x + inv[2] * y + inv[4];
        ly = inv[1] * x + inv[3] * y + inv[5];
        if (cornerCoverage(layer, world, x, y) <= 0.5) return null;
    }
    if (!(lx >= 0) or !(ly >= 0) or lx >= @as(f32, @floatFromInt(layer.w)) or ly >= @as(f32, @floatFromInt(layer.h))) return null;
    if (layer.mask != null and maskAlpha(layer, world, x, y) <= 0.5) return null;
    const pixels = layer.pixels orelse return null;
    const ix: c_int = @intFromFloat(floorf(lx));
    const iy: c_int = @intFromFloat(floorf(ly));
    const col = pixels[@as(usize, @intCast(iy)) * @as(usize, @intCast(layer.w)) + @as(usize, @intCast(ix))];
    if ((col & 0xFF) == 0) return null;
    return layer;
}
export fn if_compositor_hit_test(comp: ?*Compositor, x: f32, y: f32) callconv(.c) ?*Layer {
    if (!(x > -1.0e7 and x < 1.0e7) or !(y > -1.0e7 and y < 1.0e7)) return null;
    const cp = comp orelse return null;
    const root = cp.root orelse return null;
    const saved_coord_scale = group_coord_scale;
    group_coord_scale = 1;
    defer group_coord_scale = saved_coord_scale;
    return hitTestLayer(root, .{ 1, 0, 0, 1, 0, 0 }, .{}, false, x, y, 0);
}
export fn if_layer_set_blend_mode(layer: ?*Layer, mode: c_int) callconv(.c) void {
    const l = layer orelse return;
    const sanitized: c_int = if (mode >= 0 and mode <= 14) mode else 0;
    if (sanitized == l.blend_mode) return;
    damageSubtree(l, 0);
    l.blend_mode = sanitized;
    damageSubtree(l, 0);
}
export fn if_layer_set_filter(layer: ?*Layer, blur: f32, brightness: f32, contrast: f32, grayscale: f32, opacity: f32, saturate: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = [6]f32{ saneF(blur, 0, 512, 0), saneF(brightness, 0, 16, 1), saneF(contrast, 0, 16, 1), saneF(grayscale, 0, 1, 0), saneF(opacity, 0, 1, 1), saneF(saturate, 0, 16, 1) };
    if (v[0] == l.filter_blur and v[1] == l.filter_brightness and v[2] == l.filter_contrast and v[3] == l.filter_grayscale and v[4] == l.filter_opacity and v[5] == l.filter_saturate) return;
    damageSubtree(l, 0);
    l.filter_blur = v[0];
    l.filter_brightness = v[1];
    l.filter_contrast = v[2];
    l.filter_grayscale = v[3];
    l.filter_opacity = v[4];
    l.filter_saturate = v[5];
    damageSubtree(l, 0);
}
export fn if_layer_set_backdrop_blur(layer: ?*Layer, blur: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = saneF(blur, 0, 512, 0);
    if (v == l.backdrop_blur) return;
    damageSubtree(l, 0);
    l.backdrop_blur = v;
    damageSubtree(l, 0);
}
export fn if_layer_set_corner_radius(layer: ?*Layer, radius: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = saneF(radius, 0, 16384, 0);
    if (v == l.corner_radius and v == l.corner_radii[0] and v == l.corner_radii[1] and v == l.corner_radii[2] and v == l.corner_radii[3]) return;
    damageSubtree(l, 0);
    l.corner_radius = v;
    l.corner_radii = @splat(v);
    damageSubtree(l, 0);
}
export fn if_layer_set_corner_radii(layer: ?*Layer, tl: f32, tr: f32, br: f32, bl: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = [4]f32{ saneF(tl, 0, 16384, 0), saneF(tr, 0, 16384, 0), saneF(br, 0, 16384, 0), saneF(bl, 0, 16384, 0) };
    if (v[0] == l.corner_radii[0] and v[1] == l.corner_radii[1] and v[2] == l.corner_radii[2] and v[3] == l.corner_radii[3]) return;
    damageSubtree(l, 0);
    l.corner_radii = v;
    l.corner_radius = @max(@max(v[0], v[1]), @max(v[2], v[3]));
    damageSubtree(l, 0);
}
export fn if_layer_set_filter_values(layer: ?*Layer, blur: f32, brightness: f32, contrast: f32, grayscale: f32, sepia: f32, invert_amt: f32, opacity: f32, saturate: f32, hue_deg: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = [9]f32{ saneF(blur, 0, 512, 0), saneF(brightness, 0, 16, 1), saneF(contrast, 0, 16, 1), saneF(grayscale, 0, 1, 0), saneF(sepia, 0, 1, 0), saneF(invert_amt, 0, 1, 0), saneF(opacity, 0, 1, 1), saneF(saturate, 0, 16, 1), saneF(hue_deg, -3600, 3600, 0) };
    if (v[0] == l.filter_blur and v[1] == l.filter_brightness and v[2] == l.filter_contrast and v[3] == l.filter_grayscale and v[4] == l.filter_sepia and v[5] == l.filter_invert and v[6] == l.filter_opacity and v[7] == l.filter_saturate and v[8] == l.filter_hue) return;
    damageSubtree(l, 0);
    l.filter_blur = v[0];
    l.filter_brightness = v[1];
    l.filter_contrast = v[2];
    l.filter_grayscale = v[3];
    l.filter_sepia = v[4];
    l.filter_invert = v[5];
    l.filter_opacity = v[6];
    l.filter_saturate = v[7];
    l.filter_hue = v[8];
    damageSubtree(l, 0);
}
export fn if_layer_set_drop_shadow(layer: ?*Layer, dx: f32, dy: f32, blur: f32, color: u32) callconv(.c) void {
    const l = layer orelse return;
    const v = [3]f32{ saneF(dx, -16384, 16384, 0), saneF(dy, -16384, 16384, 0), saneF(blur, 0, 512, 0) };
    if (v[0] == l.shadow_dx and v[1] == l.shadow_dy and v[2] == l.shadow_blur and color == l.shadow_color) return;
    damageSubtree(l, 0);
    l.shadow_dx = v[0];
    l.shadow_dy = v[1];
    l.shadow_blur = v[2];
    l.shadow_color = color;
    damageSubtree(l, 0);
}
export fn if_layer_set_backdrop_filter(layer: ?*Layer, blur: f32, brightness: f32, contrast: f32, grayscale: f32, sepia: f32, invert_amt: f32, opacity: f32, saturate: f32, hue_deg: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = [9]f32{ saneF(blur, 0, 512, 0), saneF(brightness, 0, 16, 1), saneF(contrast, 0, 16, 1), saneF(grayscale, 0, 1, 0), saneF(sepia, 0, 1, 0), saneF(invert_amt, 0, 1, 0), saneF(opacity, 0, 1, 1), saneF(saturate, 0, 16, 1), saneF(hue_deg, -3600, 3600, 0) };
    if (v[0] == l.backdrop_blur and v[1] == l.backdrop_brightness and v[2] == l.backdrop_contrast and v[3] == l.backdrop_grayscale and v[4] == l.backdrop_sepia and v[5] == l.backdrop_invert and v[6] == l.backdrop_opacity and v[7] == l.backdrop_saturate and v[8] == l.backdrop_hue) return;
    damageSubtree(l, 0);
    l.backdrop_blur = v[0];
    l.backdrop_brightness = v[1];
    l.backdrop_contrast = v[2];
    l.backdrop_grayscale = v[3];
    l.backdrop_sepia = v[4];
    l.backdrop_invert = v[5];
    l.backdrop_opacity = v[6];
    l.backdrop_saturate = v[7];
    l.backdrop_hue = v[8];
    damageSubtree(l, 0);
}
export fn if_layer_set_mask(layer: ?*Layer, mask: ?*Layer, mode: c_int) callconv(.c) void {
    const l = layer orelse return;
    if (mask == l) return;
    if (mask) |mk| {
        if (mk.comp != l.comp) return;
        var chain: ?*Layer = mk;
        var hops: usize = 0;
        while (chain) |cl| : (chain = cl.mask) {
            if (cl == l) return;
            hops += 1;
            if (hops > 256) return;
        }
    }
    if (mask == l.mask and mode == l.mask_mode) return;
    damageSubtree(l, 0);
    if (l.mask) |old| {
        if (old.mask_refs > 0) old.mask_refs -= 1;
    }
    l.mask = mask;
    l.mask_mode = mode;
    if (mask) |mk| mk.mask_refs += 1;
    damageSubtree(l, 0);
}
export fn if_layer_set_z_index(layer: ?*Layer, z: c_int) callconv(.c) void {
    const l = layer orelse return;
    if (z == l.z_index) return;
    damageSubtree(l, 0);
    l.z_index = z;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_set_promoted(layer: ?*Layer, promoted: bool) callconv(.c) void {
    const l = layer orelse return;
    if (l.promoted == promoted) return;
    l.promoted = promoted;
    if (promoted) l.texture_dirty = true;
}
export fn if_layer_set_isolation(layer: ?*Layer, isolation: bool) callconv(.c) void {
    const l = layer orelse return;
    if (isolation == l.isolation) return;
    damageSubtree(l, 0);
    l.isolation = isolation;
    damageSubtree(l, 0);
}
export fn if_layer_set_scroll(layer: ?*Layer, x: f32, y: f32) callconv(.c) void {
    const l = layer orelse return;
    const nx = saneF(x, -1.0e7, 1.0e7, l.scroll_x);
    const ny = saneF(y, -1.0e7, 1.0e7, l.scroll_y);
    if (nx == l.scroll_x and ny == l.scroll_y) return;
    damageSubtree(l, 0);
    l.scroll_x = nx;
    l.scroll_y = ny;
    damageSubtree(l, 0);
}
export fn if_layer_set_transform_origin(layer: ?*Layer, x: f32, y: f32) callconv(.c) void {
    const l = layer orelse return;
    const nx = saneF(x, -1.0e6, 1.0e6, 0);
    const ny = saneF(y, -1.0e6, 1.0e6, 0);
    if (l.has_origin and nx == l.origin_x and ny == l.origin_y) return;
    damageSubtree(l, 0);
    l.origin_x = nx;
    l.origin_y = ny;
    l.has_origin = true;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_insert_child(parent: ?*Layer, child: ?*Layer, index: usize) callconv(.c) c_int {
    const par = parent orelse return abi.ERR_INVALID;
    const ch = child orelse return abi.ERR_INVALID;
    if (par.comp) |comp| if (comp.compositing) return abi.ERR_INVALID;
    if (par == ch) return abi.ERR_INVALID;
    if (par.comp != ch.comp) return abi.ERR_INVALID;
    if (par.comp) |comp| {
        if (comp.root == ch) return abi.ERR_INVALID;
    }
    var anc: ?*Layer = par;
    var anc_depth: usize = 0;
    while (anc) |a| {
        anc_depth += 1;
        if (anc_depth > 512) return abi.ERR_INVALID;
        if (a == ch) return abi.ERR_INVALID;
        anc = a.parent;
    }
    if (par.child_len >= 8192 and ch.parent != par) return abi.ERR_OOM;
    if (!attachDepthOk(par, ch)) return abi.ERR_INVALID;
    if (!ensure(?*Layer, &par.children, par.child_len, &par.child_cap)) return abi.ERR_OOM;
    if (ch.parent != null) _ = if_layer_remove_from_parent(ch);
    const children = par.children orelse return abi.ERR_OOM;
    var pos = index;
    if (pos > par.child_len) pos = par.child_len;
    var i = par.child_len;
    while (i > pos) : (i -= 1) children[i] = children[i - 1];
    children[pos] = ch;
    par.child_len += 1;
    ch.parent = par;
    touchLayer(par);
    touchLayer(ch);
    damageSubtree(ch, 0);
    return abi.OK;
}
export fn if_layer_animate(layer: ?*Layer, duration: f32, easing: c_int, to_opacity: f32, to_x: f32, to_y: f32) callconv(.c) void {
    const l = layer orelse return;
    const was_active = l.anim_active;
    l.anim_active = duration > 0 and duration < 3600;
    if (l.comp) |comp| {
        if (l.anim_active and !was_active) comp.anim_count += 1;
        if (!l.anim_active and was_active and comp.anim_count > 0) comp.anim_count -= 1;
        if (l.anim_active) animListAdd(comp, l) else animListRemove(comp, l);
    }
    l.anim_t = 0;
    l.anim_duration = saneF(duration, 0, 3600, 0);
    l.anim_easing = easing;
    l.anim_from_opacity = l.opacity;
    l.anim_to_opacity = clampf(to_opacity, 0, 1);
    l.anim_from_x = l.x;
    l.anim_to_x = saneF(to_x, -1.0e6, 1.0e6, l.x);
    l.anim_from_y = l.y;
    l.anim_to_y = saneF(to_y, -1.0e6, 1.0e6, l.y);
    l.anim_use_bezier = false;
    l.anim_has_transform = false;
}
fn cubicBezierEase(ctrl: [4]f32, t_in: f32) f32 {
    const t = clampf(t_in, 0, 1);
    var lo: f32 = 0;
    var hi: f32 = 1;
    var u: f32 = t;
    for (0..24) |_| {
        const v = 1.0 - u;
        const x = 3.0 * v * v * u * ctrl[0] + 3.0 * v * u * u * ctrl[2] + u * u * u;
        if (x < t) {
            lo = u;
        } else {
            hi = u;
        }
        u = (lo + hi) * 0.5;
    }
    const v = 1.0 - u;
    return 3.0 * v * v * u * ctrl[1] + 3.0 * v * u * u * ctrl[3] + u * u * u;
}
fn easeValue(easing: c_int, t: f32) f32 {
    const x = clampf(t, 0, 1);
    return switch (easing) {
        1 => x * x,
        2 => 1.0 - (1.0 - x) * (1.0 - x),
        3 => if (x < 0.5) 2.0 * x * x else 1.0 - 2.0 * (1.0 - x) * (1.0 - x),
        4 => x * x * (3.0 - 2.0 * x),
        else => x,
    };
}
export fn if_compositor_tick(comp: ?*Compositor, dt: f32) callconv(.c) c_int {
    const cp = comp orelse return 0;
    if (cp.anim_count == 0) return 0;
    if (!(dt > 0)) return @intCast(@min(cp.anim_count, 2147483647));
    var active: c_int = 0;
    const step = saneF(dt, 0, 10, 0);
    cp.damage_phase +%= 2;
    if (cp.damage_phase < 2) cp.damage_phase = 2;
    const phase_before = cp.damage_phase - 1;
    const phase_after = cp.damage_phase;
    if ((cp.anim_len == 0 or cp.anim_unlisted) and cp.anim_count > 0) {
        cp.anim_unlisted = false;
        if (cp.layers) |layers| {
            for (0..cp.layer_len) |i| {
                if (layers[i]) |l| {
                    if (l.anim_active) animListAdd(cp, l);
                }
            }
        }
    }
    {
        var ai: usize = 0;
        while (ai < cp.anim_len) {
            const items = cp.anim_layers orelse break;
            const l = items[ai] orelse {
                animListRemoveAt(cp, ai);
                continue;
            };
            if (!l.anim_active) {
                animListRemoveAt(cp, ai);
                continue;
            }
            damageSubtreeGen(l, 0, phase_before);
            ai += 1;
        }
        ai = 0;
        while (ai < cp.anim_len) {
            const items = cp.anim_layers orelse break;
            const l = items[ai] orelse {
                ai += 1;
                continue;
            };
            if (!l.anim_active) {
                ai += 1;
                continue;
            }
            l.anim_t += step;
            const t = if (l.anim_duration > 0) l.anim_t / l.anim_duration else 1;
            const e = if (l.anim_use_bezier) cubicBezierEase(l.anim_bezier, t) else easeValue(l.anim_easing, t);
            if (l.anim_has_transform) {
                const sc = 1.0 + (l.anim_to_scale - 1.0) * e;
                const rot = l.anim_to_rotation * e;
                const co = cosf(rot);
                const si = sinf(rot);
                const ox = if (l.has_origin) l.origin_x else @as(f32, @floatFromInt(l.w)) * 0.5;
                const oy = if (l.has_origin) l.origin_y else @as(f32, @floatFromInt(l.h)) * 0.5;
                const local = mul(mul(.{ 1, 0, 0, 1, ox, oy }, .{ co * sc, si * sc, -si * sc, co * sc, 0, 0 }), .{ 1, 0, 0, 1, -ox, -oy });
                l.m = mul(l.anim_from_m, local);
            }
            l.opacity = clampf(l.anim_from_opacity + (l.anim_to_opacity - l.anim_from_opacity) * e, 0, 1);
            l.x = l.anim_from_x + (l.anim_to_x - l.anim_from_x) * e;
            l.y = l.anim_from_y + (l.anim_to_y - l.anim_from_y) * e;
            touchLayer(l);
            if (t >= 1) {
                l.anim_active = false;
                if (cp.anim_count > 0) cp.anim_count -= 1;
            } else {
                active += 1;
            }
            ai += 1;
        }
        ai = 0;
        while (ai < cp.anim_len) {
            const items = cp.anim_layers orelse break;
            const l = items[ai] orelse {
                animListRemoveAt(cp, ai);
                continue;
            };
            damageSubtreeGen(l, 0, phase_after);
            if (!l.anim_active) {
                animListRemoveAt(cp, ai);
                continue;
            }
            ai += 1;
        }
    }
    return active;
}
export fn if_compositor_set_gpu_backend(comp: ?*Compositor, backend: c_int) callconv(.c) void {
    const cp = comp orelse return;
    if (backend == cp.gpu_backend and (backend != 0 or !(cp.gpu_enabled or cp.gpu_region_enabled))) return;
    cp.gpu_backend = backend;
    if (backend == 0) {
        cp.gpu_enabled = false;
        cp.gpu_region_enabled = false;
    }
    addDamage(cp, .{ .x = 0, .y = 0, .w = @floatFromInt(cp.w), .h = @floatFromInt(cp.h) });
}
export fn if_compositor_gpu_backend(comp: ?*const Compositor) callconv(.c) c_int {
    const cp = comp orelse return 0;
    return cp.gpu_backend;
}
export fn if_compositor_set_group_budget(comp: ?*Compositor, bytes: usize) callconv(.c) usize {
    const cp = comp orelse return 0;
    cp.group_budget_bytes = if (bytes < 256 * 1024) 256 * 1024 else if (bytes > 1024 * 1024 * 1024) 1024 * 1024 * 1024 else bytes;
    return cp.group_budget_bytes;
}
export fn if_compositor_group_budget(comp: ?*const Compositor) callconv(.c) usize {
    const cp = comp orelse return 0;
    return cp.group_budget_bytes;
}
export fn if_compositor_stats(comp: ?*const Compositor, frames: ?*usize, gpu_frames: ?*usize, software_frames: ?*usize) callconv(.c) void {
    const cp = comp orelse return;
    if (frames) |p| p.* = cp.frame_count;
    if (gpu_frames) |p| p.* = cp.gpu_frame_count;
    if (software_frames) |p| p.* = cp.software_frame_count;
}
export fn if_compositor_set_device_pixel_ratio(comp: ?*Compositor, ratio: f32) callconv(.c) void {
    const cp = comp orelse return;
    const v = saneF(ratio, 0.25, 8, 1);
    if (v == cp.device_pixel_ratio) return;
    cp.device_pixel_ratio = v;
    addDamage(cp, .{ .x = 0, .y = 0, .w = @floatFromInt(cp.w), .h = @floatFromInt(cp.h) });
}
export fn if_layer_texture_id(layer: ?*const Layer) callconv(.c) c_uint {
    const l = layer orelse return 0;
    return l.texture_id;
}
export fn if_layer_set_texture_id(layer: ?*Layer, texture_id: c_uint) callconv(.c) void {
    const l = layer orelse return;
    if (l.texture_id == texture_id) {
        if (texture_id != 0) l.texture_dirty = false;
        return;
    }
    l.texture_id = texture_id;
    l.texture_dirty = texture_id == 0;
    damageSubtree(l, 0);
}
export fn if_layer_texture_dirty(layer: ?*const Layer) callconv(.c) bool {
    const l = layer orelse return false;
    return l.texture_dirty;
}

export fn if_layer_set_overflow_hidden(layer: ?*Layer, hidden: bool) callconv(.c) void {
    const l = layer orelse return;
    if (hidden == l.overflow_hidden) return;
    damageSubtree(l, 0);
    l.overflow_hidden = hidden;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_set_backface_hidden(layer: ?*Layer, hidden: bool) callconv(.c) void {
    const l = layer orelse return;
    if (hidden == l.backface_hidden) return;
    damageSubtree(l, 0);
    l.backface_hidden = hidden;
    damageSubtree(l, 0);
}
export fn if_layer_set_pointer_events(layer: ?*Layer, enabled: bool) callconv(.c) void {
    const l = layer orelse return;
    l.pointer_events = enabled;
}
export fn if_layer_set_transform_3d(layer: ?*Layer, m: ?[*]const f32) callconv(.c) c_int {
    const l = layer orelse return abi.ERR_INVALID;
    const src = m orelse return abi.ERR_INVALID;
    for (0..16) |i| {
        if (!(src[i] > -1.0e7 and src[i] < 1.0e7)) return abi.ERR_INVALID;
    }
    if (l.has_3d) {
        var same = true;
        for (0..16) |i| {
            if (src[i] != l.m4[i]) same = false;
        }
        if (same) return abi.OK;
    }
    damageSubtree(l, 0);
    for (0..16) |i| l.m4[i] = src[i];
    l.has_3d = true;
    touchLayer(l);
    damageSubtree(l, 0);
    return abi.OK;
}
export fn if_layer_clear_transform_3d(layer: ?*Layer) callconv(.c) void {
    const l = layer orelse return;
    if (!l.has_3d) return;
    damageSubtree(l, 0);
    l.has_3d = false;
    l.m4 = .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 };
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_set_mask_transform(layer: ?*Layer, offset_x: f32, offset_y: f32, scale_x: f32, scale_y: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = [4]f32{ saneF(offset_x, -1.0e6, 1.0e6, 0), saneF(offset_y, -1.0e6, 1.0e6, 0), if (scale_x != 0) saneF(scale_x, -1.0e4, 1.0e4, 1) else 1, if (scale_y != 0) saneF(scale_y, -1.0e4, 1.0e4, 1) else 1 };
    if (v[0] == l.mask_offset_x and v[1] == l.mask_offset_y and v[2] == l.mask_scale_x and v[3] == l.mask_scale_y) return;
    damageSubtree(l, 0);
    l.mask_offset_x = v[0];
    l.mask_offset_y = v[1];
    l.mask_scale_x = v[2];
    l.mask_scale_y = v[3];
    damageSubtree(l, 0);
}
export fn if_layer_animate_cubic_bezier(layer: ?*Layer, duration: f32, x1: f32, y1: f32, x2: f32, y2: f32, to_opacity: f32, to_x: f32, to_y: f32) callconv(.c) void {
    const l = layer orelse return;
    if_layer_animate(layer, duration, 0, to_opacity, to_x, to_y);
    l.anim_use_bezier = true;
    l.anim_bezier = .{ clampf(x1, 0, 1), saneF(y1, -10, 10, 0), clampf(x2, 0, 1), saneF(y2, -10, 10, 1) };
}
export fn if_layer_animate_transform(layer: ?*Layer, duration: f32, easing: c_int, to_opacity: f32, to_x: f32, to_y: f32, to_scale: f32, to_rotation: f32) callconv(.c) void {
    const l = layer orelse return;
    if_layer_animate(layer, duration, easing, to_opacity, to_x, to_y);
    l.anim_has_transform = true;
    l.anim_from_m = l.m;
    l.anim_to_scale = saneF(to_scale, 0.001, 100, 1);
    l.anim_to_rotation = saneF(to_rotation, -100, 100, 0);
}
export fn if_layer_set_preserve_3d(layer: ?*Layer, preserve: bool) callconv(.c) void {
    const l = layer orelse return;
    if (preserve == l.preserve_3d) return;
    damageSubtree(l, 0);
    l.preserve_3d = preserve;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_preserve_3d(layer: ?*const Layer) callconv(.c) bool {
    const l = layer orelse return false;
    return l.preserve_3d;
}
export fn if_layer_set_perspective(layer: ?*Layer, distance: f32) callconv(.c) void {
    const l = layer orelse return;
    const v = saneF(distance, 0, 1.0e6, 0);
    if (v == l.perspective) return;
    damageSubtree(l, 0);
    l.perspective = v;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_perspective(layer: ?*const Layer) callconv(.c) f32 {
    const l = layer orelse return 0;
    return l.perspective;
}
export fn if_layer_set_perspective_origin(layer: ?*Layer, x: f32, y: f32) callconv(.c) void {
    const l = layer orelse return;
    const nx = saneF(x, -1.0e6, 1.0e6, 0);
    const ny = saneF(y, -1.0e6, 1.0e6, 0);
    if (l.has_perspective_origin and nx == l.perspective_origin_x and ny == l.perspective_origin_y) return;
    damageSubtree(l, 0);
    l.perspective_origin_x = nx;
    l.perspective_origin_y = ny;
    l.has_perspective_origin = true;
    touchLayer(l);
    damageSubtree(l, 0);
}
export fn if_layer_depth(layer: ?*Layer) callconv(.c) f32 {
    const l = layer orelse return 0;
    return layerDepth(l);
}
const SurfaceCanvas = opaque {};
const SurfaceGl = opaque {};
const SurfaceGpu = opaque {};
extern fn if_canvas_new(width: c_int, height: c_int) ?*SurfaceCanvas;
extern fn if_canvas_destroy(cv: ?*SurfaceCanvas) void;
extern fn if_canvas_resize(cv: ?*SurfaceCanvas, width: c_int, height: c_int) c_int;
extern fn if_canvas_pixels(cv: ?*SurfaceCanvas) ?[*]u32;
extern fn if_canvas_set_context_attributes(cv: ?*SurfaceCanvas, alpha: bool, will_read_frequently: bool) void;
extern fn if_canvas_encode_png(cv: ?*const SurfaceCanvas, out: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_canvas_encode_jpeg(cv: ?*const SurfaceCanvas, quality: f32, out: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_canvas_to_data_url_png(cv: ?*const SurfaceCanvas, out: ?*?[*:0]u8) c_int;
extern fn if_canvas_to_data_url_jpeg(cv: ?*const SurfaceCanvas, quality: f32, out: ?*?[*:0]u8) c_int;
extern fn if_gl_new(width: c_int, height: c_int) ?*SurfaceGl;
extern fn if_gl_destroy(gl: ?*SurfaceGl) void;
extern fn if_gl_resize(gl: ?*SurfaceGl, width: c_int, height: c_int) c_int;
extern fn if_gl_pixels(gl: ?*const SurfaceGl) ?[*]const u32;
extern fn if_gpu_new(width: c_int, height: c_int) ?*SurfaceGpu;
extern fn if_gpu_destroy(dev: ?*SurfaceGpu) void;
extern fn if_gpu_resize(dev: ?*SurfaceGpu, width: c_int, height: c_int) c_int;
extern fn if_gpu_pixels(dev: ?*const SurfaceGpu) ?[*]const u32;
const CanvasSurface = struct {
    element_id: u64 = 0,
    mode: c_int = 0,
    width: c_int = 0,
    height: c_int = 0,
    attrs: c_uint = 0,
    context: ?*anyopaque = null,
    generation: u64 = 1,
    version: u64 = 1,
    presented_version: u64 = 0,
    presented_layer: ?*Layer = null,
    presented_layer_id: c_uint = 0,
    cleared_version: u64 = 0,
    slice_hash: [16]u64 = @splat(0),
    slice_hash2: [16]u64 = @splat(0),
    slice_stale: u16 = 0xFFFF,
    slice_cursor: usize = 0,
    damage: Rect = .{},
    lost: bool = false,
};
var canvas_surfaces: ?[*]?*CanvasSurface = null;
var canvas_surface_len: usize = 0;
var canvas_surface_cap: usize = 0;
var canvas_surface_total_pixels: u64 = 0;
const canvas_surface_max_total_pixels: u64 = 32 * 1024 * 1024;
fn surfacePixelCount(width: c_int, height: c_int) u64 {
    if (width <= 0 or height <= 0) return 0;
    return @as(u64, @intCast(width)) * @as(u64, @intCast(height));
}
fn surfaceModeValid(mode: c_int) bool {
    return mode >= 1 and mode <= 4;
}
fn surfaceCreateContext(mode: c_int, width: c_int, height: c_int, attrs: c_uint) ?*anyopaque {
    if (mode == 1) {
        const cv = if_canvas_new(width, height) orelse return null;
        if_canvas_set_context_attributes(cv, (attrs & 1) != 0, (attrs & 64) != 0);
        return @ptrCast(cv);
    }
    if (mode == 2 or mode == 3) {
        const gl = if_gl_new(width, height) orelse return null;
        return @ptrCast(gl);
    }
    if (mode == 4) {
        const dev = if_gpu_new(width, height) orelse return null;
        return @ptrCast(dev);
    }
    return null;
}
fn surfaceDestroyContext(surface: *CanvasSurface) void {
    const ctx = surface.context orelse return;
    if (surface.mode == 1) {
        if_canvas_destroy(@ptrCast(@alignCast(ctx)));
    } else if (surface.mode == 2 or surface.mode == 3) {
        if_gl_destroy(@ptrCast(@alignCast(ctx)));
    } else if (surface.mode == 4) {
        if_gpu_destroy(@ptrCast(@alignCast(ctx)));
    }
    surface.context = null;
}
fn surfacePixels(surface: *CanvasSurface) ?[*]const u32 {
    const ctx = surface.context orelse return null;
    if (surface.mode == 1) {
        const pixels = if_canvas_pixels(@ptrCast(@alignCast(ctx))) orelse return null;
        return pixels;
    }
    if (surface.mode == 2 or surface.mode == 3) return if_gl_pixels(@ptrCast(@alignCast(ctx)));
    if (surface.mode == 4) return if_gpu_pixels(@ptrCast(@alignCast(ctx)));
    return null;
}
fn surfaceSliceRows(surface: *CanvasSurface, slice: usize, y0: *usize, y1: *usize) void {
    const h: usize = @intCast(@max(surface.height, 0));
    y0.* = h * slice / 16;
    y1.* = h * (slice + 1) / 16;
}
fn surfaceSliceHash2(surface: *CanvasSurface, slice: usize) u64 {
    const pixels = surfacePixels(surface) orelse return 0;
    var y0: usize = 0;
    var y1: usize = 0;
    surfaceSliceRows(surface, slice, &y0, &y1);
    const w: usize = @intCast(@max(surface.width, 0));
    var hash: u64 = 0x9E3779B97F4A7C15 ^ @as(u64, @intCast(slice + 1)) *% 0xC2B2AE3D27D4EB4F;
    var i = y1 * w;
    const begin = y0 * w;
    while (i > begin) {
        i -= 1;
        hash ^= @as(u64, pixels[i]) +% (@as(u64, @intCast(i - begin)) *% 0x165667919E3779F9);
        hash = (hash << 27) | (hash >> 37);
        hash *%= 0x9FB21C651E98DF25;
        hash ^= hash >> 29;
    }
    hash ^= @as(u64, @intCast(surface.height)) << 32;
    hash ^= @as(u64, @intCast(surface.width));
    return hash;
}
fn surfaceSliceHash(surface: *CanvasSurface, slice: usize) u64 {
    const pixels = surfacePixels(surface) orelse return 0;
    var y0: usize = 0;
    var y1: usize = 0;
    surfaceSliceRows(surface, slice, &y0, &y1);
    const w: usize = @intCast(@max(surface.width, 0));
    var hash: u64 = 1469598103934665603 ^ @as(u64, @intCast(slice + 1)) *% 1099511628211;
    var i = y0 * w;
    const end = y1 * w;
    while (i + 4 <= end) : (i += 4) {
        hash ^= @as(u64, pixels[i]) | (@as(u64, pixels[i + 1]) << 32);
        hash *%= 1099511628211;
        hash ^= @as(u64, pixels[i + 2]) | (@as(u64, pixels[i + 3]) << 32);
        hash *%= 1099511628211;
    }
    while (i < end) : (i += 1) {
        hash ^= @as(u64, pixels[i]);
        hash *%= 1099511628211;
    }
    hash ^= @as(u64, @intCast(surface.width)) << 32;
    hash ^= @as(u64, @intCast(surface.height));
    return hash;
}
fn surfaceRehashStale(surface: *CanvasSurface) void {
    for (0..16) |slice| {
        if (surface.slice_stale & (@as(u16, 1) << @intCast(slice)) != 0) {
            surface.slice_hash[slice] = surfaceSliceHash(surface, slice);
            surface.slice_hash2[slice] = surfaceSliceHash2(surface, slice);
        }
    }
    surface.slice_stale = 0;
}
fn surfaceRehashAll(surface: *CanvasSurface) void {
    surface.slice_stale = 0xFFFF;
    surfaceRehashStale(surface);
}
fn surfaceSyncSlice(surface: *CanvasSurface, slice: usize, changed: *bool) void {
    if (surface.slice_stale & (@as(u16, 1) << @intCast(slice)) != 0) {
        surface.slice_hash[slice] = surfaceSliceHash(surface, slice);
        surface.slice_hash2[slice] = surfaceSliceHash2(surface, slice);
        surface.slice_stale &= ~(@as(u16, 1) << @intCast(slice));
        return;
    }
    const hash = surfaceSliceHash(surface, slice);
    const hash2 = surfaceSliceHash2(surface, slice);
    if (hash != surface.slice_hash[slice] or hash2 != surface.slice_hash2[slice]) {
        surface.slice_hash[slice] = hash;
        surface.slice_hash2[slice] = hash2;
        changed.* = true;
        var y0: usize = 0;
        var y1: usize = 0;
        surfaceSliceRows(surface, slice, &y0, &y1);
        const rect = Rect{ .x = 0, .y = @floatFromInt(y0), .w = @floatFromInt(surface.width), .h = @floatFromInt(y1 - y0) };
        if (surface.damage.w <= 0 or surface.damage.h <= 0) {
            surface.damage = rect;
        } else {
            const dx0 = @min(surface.damage.x, rect.x);
            const dy0 = @min(surface.damage.y, rect.y);
            const dx1 = @max(surface.damage.x + surface.damage.w, rect.x + rect.w);
            const dy1 = @max(surface.damage.y + surface.damage.h, rect.y + rect.h);
            surface.damage = .{ .x = dx0, .y = dy0, .w = dx1 - dx0, .h = dy1 - dy0 };
        }
    }
}
fn surfaceSync(surface: *CanvasSurface) u64 {
    var changed = false;
    for (0..4) |_| {
        surfaceSyncSlice(surface, surface.slice_cursor & 15, &changed);
        surface.slice_cursor +%= 1;
    }
    if (changed) surface.version += 1;
    return surface.version;
}
fn surfaceSyncExact(surface: *CanvasSurface) u64 {
    var changed = false;
    for (0..16) |slice| {
        if (surface.slice_stale & (@as(u16, 1) << @intCast(slice)) != 0) continue;
        surfaceSyncSlice(surface, slice, &changed);
    }
    if (changed) surface.version += 1;
    return surface.version;
}
fn surfaceFind(element_id: u64) ?*CanvasSurface {
    const items = canvas_surfaces orelse return null;
    for (0..canvas_surface_len) |i| {
        if (items[i]) |surface| {
            if (surface.element_id == element_id) return surface;
        }
    }
    return null;
}
fn surfaceNameEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        if (a[i] != b[i]) return false;
    }
    return true;
}
export fn if_canvas_surface_mode_from_string(name: ?[*:0]const u8) callconv(.c) c_int {
    const p = name orelse return 0;
    var name_len: usize = 0;
    while (name_len < 32 and p[name_len] != 0) : (name_len += 1) {}
    if (name_len == 32) return 0;
    const text = p[0..name_len];
    if (surfaceNameEq(text, "2d")) return 1;
    if (surfaceNameEq(text, "webgl") or surfaceNameEq(text, "experimental-webgl")) return 2;
    if (surfaceNameEq(text, "webgl2")) return 3;
    if (surfaceNameEq(text, "webgpu")) return 4;
    return 0;
}
export fn if_canvas_surface_supported(mode: c_int) callconv(.c) bool {
    return surfaceModeValid(mode);
}
export fn if_canvas_surface_acquire(element_id: u64, mode: c_int, width: c_int, height: c_int, attrs: c_uint, out_surface: ?*?*CanvasSurface, out_context: ?*?*anyopaque, out_created: ?*bool) callconv(.c) c_int {
    if (out_surface) |out| out.* = null;
    if (out_context) |out| out.* = null;
    if (out_created) |out| out.* = false;
    if (element_id == 0 or !surfaceModeValid(mode) or width <= 0 or height <= 0 or !layerSizeOk(width, height)) return abi.ERR_INVALID;
    const existing_surface = surfaceFind(element_id);
    if (existing_surface == null and canvas_surface_len >= 256) return abi.ERR_OOM;
    if (existing_surface == null and canvas_surface_total_pixels + surfacePixelCount(width, height) > canvas_surface_max_total_pixels) return abi.ERR_OOM;
    if (existing_surface) |surface| {
        if (surface.mode != mode) return -10;
        if (surface.width != width or surface.height != height) {
            const rc = if_canvas_surface_resize(surface, width, height);
            if (rc != abi.OK) return rc;
        }
        if (out_surface) |out| out.* = surface;
        if (out_context) |out| out.* = surface.context;
        return abi.OK;
    }
    if (!ensure(?*CanvasSurface, &canvas_surfaces, canvas_surface_len, &canvas_surface_cap)) return abi.ERR_OOM;
    const surface = abi.create(CanvasSurface) orelse return abi.ERR_OOM;
    surface.* = .{
        .element_id = element_id,
        .mode = mode,
        .width = width,
        .height = height,
        .attrs = attrs,
    };
    surface.context = surfaceCreateContext(mode, width, height, attrs);
    if (surface.context == null) {
        abi.destroy(surface);
        return abi.ERR_OOM;
    }
    surfaceRehashAll(surface);
    surface.damage = .{ .x = 0, .y = 0, .w = @floatFromInt(width), .h = @floatFromInt(height) };
    const items = canvas_surfaces orelse {
        surfaceDestroyContext(surface);
        abi.destroy(surface);
        return abi.ERR_OOM;
    };
    items[canvas_surface_len] = surface;
    canvas_surface_len += 1;
    canvas_surface_total_pixels += surfacePixelCount(width, height);
    if (out_surface) |out| out.* = surface;
    if (out_context) |out| out.* = surface.context;
    if (out_created) |out| out.* = true;
    return abi.OK;
}
export fn if_canvas_surface_find(element_id: u64) callconv(.c) ?*CanvasSurface {
    if (element_id == 0) return null;
    return surfaceFind(element_id);
}
export fn if_canvas_surface_context(surface: ?*CanvasSurface) callconv(.c) ?*anyopaque {
    const s = surface orelse return null;
    return s.context;
}
export fn if_canvas_surface_mode(surface: ?*const CanvasSurface) callconv(.c) c_int {
    const s = surface orelse return 0;
    return s.mode;
}
export fn if_canvas_surface_width(surface: ?*const CanvasSurface) callconv(.c) c_int {
    const s = surface orelse return 0;
    return s.width;
}
export fn if_canvas_surface_height(surface: ?*const CanvasSurface) callconv(.c) c_int {
    const s = surface orelse return 0;
    return s.height;
}
export fn if_canvas_surface_attrs(surface: ?*const CanvasSurface) callconv(.c) c_uint {
    const s = surface orelse return 0;
    return s.attrs;
}
export fn if_canvas_surface_generation(surface: ?*const CanvasSurface) callconv(.c) u64 {
    const s = surface orelse return 0;
    return s.generation;
}
export fn if_canvas_surface_version(surface: ?*CanvasSurface) callconv(.c) u64 {
    const s = surface orelse return 0;
    return surfaceSync(s);
}
export fn if_canvas_surface_is_lost(surface: ?*const CanvasSurface) callconv(.c) bool {
    const s = surface orelse return true;
    return s.lost;
}
export fn if_canvas_surface_resize(surface: ?*CanvasSurface, width: c_int, height: c_int) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or !layerSizeOk(width, height)) return abi.ERR_INVALID;
    const ctx = s.context orelse return abi.ERR_INVALID;
    const registered = surfaceFind(s.element_id) == s;
    const old_pixels = surfacePixelCount(s.width, s.height);
    const new_pixels = surfacePixelCount(width, height);
    if (registered and new_pixels > old_pixels and canvas_surface_total_pixels + (new_pixels - old_pixels) > canvas_surface_max_total_pixels) return abi.ERR_OOM;
    const rc = if (s.mode == 1)
        if_canvas_resize(@ptrCast(@alignCast(ctx)), width, height)
    else if (s.mode == 2 or s.mode == 3)
        if_gl_resize(@ptrCast(@alignCast(ctx)), width, height)
    else if (s.mode == 4)
        if_gpu_resize(@ptrCast(@alignCast(ctx)), width, height)
    else
        abi.ERR_INVALID;
    if (rc != abi.OK) return rc;
    if (registered) canvas_surface_total_pixels = canvas_surface_total_pixels - @min(canvas_surface_total_pixels, old_pixels) + new_pixels;
    s.width = width;
    s.height = height;
    s.generation += 1;
    s.version += 1;
    s.presented_layer = null;
    s.presented_layer_id = 0;
    s.cleared_version = 0;
    surfaceRehashAll(s);
    s.damage = .{ .x = 0, .y = 0, .w = @floatFromInt(width), .h = @floatFromInt(height) };
    return abi.OK;
}
export fn if_canvas_surface_mark_dirty(surface: ?*CanvasSurface, x: c_int, y: c_int, width: c_int, height: c_int) callconv(.c) void {
    const s = surface orelse return;
    if (width <= 0 or height <= 0) {
        s.version += 1;
        s.slice_stale = 0xFFFF;
        s.damage = .{ .x = 0, .y = 0, .w = @floatFromInt(s.width), .h = @floatFromInt(s.height) };
        return;
    }
    const x0 = if (x < 0) 0 else x;
    const y0 = if (y < 0) 0 else y;
    const x1: c_int = @intCast(@min(@as(i64, x) + width, s.width));
    const y1: c_int = @intCast(@min(@as(i64, y) + height, s.height));
    if (x1 <= x0 or y1 <= y0) return;
    s.version += 1;
    for (0..16) |slice| {
        var sy0: usize = 0;
        var sy1: usize = 0;
        surfaceSliceRows(s, slice, &sy0, &sy1);
        if (@as(c_int, @intCast(sy1)) > y0 and @as(c_int, @intCast(sy0)) < y1) {
            s.slice_stale |= @as(u16, 1) << @intCast(slice);
        }
    }
    if (s.damage.w <= 0 or s.damage.h <= 0) {
        s.damage = .{ .x = @floatFromInt(x0), .y = @floatFromInt(y0), .w = @floatFromInt(x1 - x0), .h = @floatFromInt(y1 - y0) };
        return;
    }
    const dx0 = if (@as(f32, @floatFromInt(x0)) < s.damage.x) @as(f32, @floatFromInt(x0)) else s.damage.x;
    const dy0 = if (@as(f32, @floatFromInt(y0)) < s.damage.y) @as(f32, @floatFromInt(y0)) else s.damage.y;
    const dx1 = if (@as(f32, @floatFromInt(x1)) > s.damage.x + s.damage.w) @as(f32, @floatFromInt(x1)) else s.damage.x + s.damage.w;
    const dy1 = if (@as(f32, @floatFromInt(y1)) > s.damage.y + s.damage.h) @as(f32, @floatFromInt(y1)) else s.damage.y + s.damage.h;
    s.damage = .{ .x = dx0, .y = dy0, .w = dx1 - dx0, .h = dy1 - dy0 };
}
export fn if_canvas_surface_damage(surface: ?*CanvasSurface, out: ?*Rect) callconv(.c) bool {
    const s = surface orelse return false;
    _ = surfaceSync(s);
    if (out) |o| o.* = s.damage;
    return s.damage.w > 0 and s.damage.h > 0;
}
export fn if_canvas_surface_pixels(surface: ?*CanvasSurface, out_pixels: ?*?[*]const u32, out_width: ?*c_int, out_height: ?*c_int, out_stride: ?*c_int) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    _ = surfaceSync(s);
    if (out_pixels) |out| out.* = surfacePixels(s);
    if (out_width) |out| out.* = s.width;
    if (out_height) |out| out.* = s.height;
    if (out_stride) |out| out.* = s.width;
    return if (surfacePixels(s) == null) abi.ERR_INVALID else abi.OK;
}
export fn if_canvas_surface_copy_pixels(surface: ?*CanvasSurface, out: ?[*]u32, width: c_int, height: c_int, stride: c_int) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    const dst = out orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or stride < width or !layerSizeOk(width, height)) return abi.ERR_INVALID;
    if (@as(u64, @intCast(stride)) * @as(u64, @intCast(height - 1)) + @as(u64, @intCast(width)) > 128 * 1024 * 1024) return abi.ERR_INVALID;
    _ = surfaceSync(s);
    if (s.lost) {
        for (0..@as(usize, @intCast(height))) |dy| {
            _ = c.memset(dst + dy * @as(usize, @intCast(stride)), 0, @as(usize, @intCast(width)) * @sizeOf(u32));
        }
        return abi.OK;
    }
    const src = surfacePixels(s) orelse return abi.ERR_INVALID;
    const opaque_alpha = (s.attrs & 1) == 0 and s.mode != 1;
    if (!(width == s.width and height == s.height and stride == width and !opaque_alpha)) {
        const src_begin = @intFromPtr(src);
        const src_end = src_begin + @as(usize, @intCast(@max(s.width, 0))) * @as(usize, @intCast(@max(s.height, 0))) * @sizeOf(u32);
        const dst_begin = @intFromPtr(dst);
        const dst_end = dst_begin + (@as(usize, @intCast(stride)) * @as(usize, @intCast(height - 1)) + @as(usize, @intCast(width))) * @sizeOf(u32);
        if (dst_begin < src_end and src_begin < dst_end) return abi.ERR_INVALID;
    }
    if (width == s.width and height == s.height and stride == width and !opaque_alpha) {
        _ = c.memmove(@ptrCast(dst), @ptrCast(src), @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * @sizeOf(u32));
        return abi.OK;
    }
    if (width == s.width and height == s.height) {
        for (0..@as(usize, @intCast(height))) |dy| {
            const src_row = src + dy * @as(usize, @intCast(s.width));
            const dst_row = dst + dy * @as(usize, @intCast(stride));
            _ = c.memcpy(@ptrCast(dst_row), @ptrCast(src_row), @as(usize, @intCast(width)) * @sizeOf(u32));
            if (opaque_alpha) {
                for (0..@as(usize, @intCast(width))) |dx| dst_row[dx] |= 0xFF;
            }
        }
        return abi.OK;
    }
    const x_step: usize = (@as(usize, @intCast(s.width)) << 16) / @as(usize, @intCast(width));
    const y_step: usize = (@as(usize, @intCast(s.height)) << 16) / @as(usize, @intCast(height));
    var y_acc: usize = y_step / 2;
    for (0..@as(usize, @intCast(height))) |dy| {
        const sy = @min(y_acc >> 16, @as(usize, @intCast(s.height)) - 1);
        y_acc += y_step;
        var x_acc: usize = x_step / 2;
        for (0..@as(usize, @intCast(width))) |dx| {
            const sx = @min(x_acc >> 16, @as(usize, @intCast(s.width)) - 1);
            x_acc += x_step;
            var pixel = src[sy * @as(usize, @intCast(s.width)) + sx];
            if (opaque_alpha) pixel |= 0xFF;
            dst[dy * @as(usize, @intCast(stride)) + dx] = pixel;
        }
    }
    return abi.OK;
}
export fn if_canvas_surface_present_to_layer(surface: ?*CanvasSurface, layer: ?*Layer) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    const l = layer orelse return abi.ERR_INVALID;
    if (l.comp) |comp| if (comp.compositing) return abi.ERR_INVALID;
    if (l.rasterizing) return abi.ERR_INVALID;
    _ = surfaceSyncExact(s);
    const same_layer = !s.lost and s.presented_layer == l and s.presented_layer_id == l.id and l.w == s.width and l.h == s.height and l.pixels != null;
    if (same_layer and s.damage.w <= 0 and (s.presented_version == s.version or s.cleared_version == s.version)) return abi.OK;
    if (l.w != s.width or l.h != s.height) {
        const rc = if_layer_resize(l, s.width, s.height);
        if (rc != abi.OK) return rc;
    }
    const dst = l.pixels orelse return abi.ERR_INVALID;
    const dmg = s.damage;
    const partial = same_layer and s.cleared_version == 0 and finiteRect(dmg) and dmg.w > 0 and dmg.h > 0 and (dmg.w < @as(f32, @floatFromInt(s.width)) or dmg.h < @as(f32, @floatFromInt(s.height))) and s.presented_version != 0;
    if (partial) {
        const src = surfacePixels(s) orelse return abi.ERR_INVALID;
        const opaque_alpha = (s.attrs & 1) == 0 and s.mode != 1;
        const x0: usize = @intCast(@max(@as(c_int, @intFromFloat(floorf(dmg.x))), 0));
        const y0: usize = @intCast(@max(@as(c_int, @intFromFloat(floorf(dmg.y))), 0));
        const x1: usize = @intCast(@min(@as(c_int, @intFromFloat(floorf(dmg.x + dmg.w - 0.001))) + 1, s.width));
        const y1: usize = @intCast(@min(@as(c_int, @intFromFloat(floorf(dmg.y + dmg.h - 0.001))) + 1, s.height));
        if (x1 > x0 and y1 > y0) {
            for (y0..y1) |yy| {
                const src_row = src + yy * @as(usize, @intCast(s.width)) + x0;
                const dst_row = dst + yy * @as(usize, @intCast(l.w)) + x0;
                _ = c.memcpy(@ptrCast(dst_row), @ptrCast(src_row), (x1 - x0) * @sizeOf(u32));
                if (opaque_alpha) {
                    for (0..x1 - x0) |dx| dst_row[dx] |= 0xFF;
                }
            }
            invalidateLayerRect(l, dmg);
        }
    } else {
        const rc = if_canvas_surface_copy_pixels(s, dst, s.width, s.height, s.width);
        if (rc != abi.OK) return rc;
        invalidateSelf(l);
    }
    s.presented_version = s.version;
    s.presented_layer = l;
    s.presented_layer_id = l.id;
    s.cleared_version = 0;
    if (!((s.mode == 2 or s.mode == 3 or s.mode == 4) and (s.attrs & 32) == 0)) surfaceRehashStale(s);
    s.damage = .{};
    if ((s.mode == 2 or s.mode == 3 or s.mode == 4) and (s.attrs & 32) == 0) {
        if (surfacePixels(s)) |pixels| {
            const mutable: [*]u32 = @ptrCast(@constCast(pixels));
            const n = @as(usize, @intCast(s.width)) * @as(usize, @intCast(s.height));
            _ = c.memset(@ptrCast(mutable), 0, n * @sizeOf(u32));
            s.version += 1;
            s.cleared_version = s.version;
            surfaceRehashAll(s);
            s.damage = .{};
        }
    }
    return abi.OK;
}
export fn if_canvas_surface_presented_version(surface: ?*const CanvasSurface) callconv(.c) u64 {
    const s = surface orelse return 0;
    return s.presented_version;
}
fn surfaceSnapshotCanvas(surface: *CanvasSurface) ?*SurfaceCanvas {
    _ = surfaceSync(surface);
    const src = surfacePixels(surface) orelse return null;
    const cv = if_canvas_new(surface.width, surface.height) orelse return null;
    const dst = if_canvas_pixels(cv) orelse {
        if_canvas_destroy(cv);
        return null;
    };
    const n = @as(usize, @intCast(surface.width)) * @as(usize, @intCast(surface.height));
    if (surface.lost) {
        _ = c.memset(@ptrCast(dst), 0, n * @sizeOf(u32));
    } else {
        _ = c.memcpy(@ptrCast(dst), @ptrCast(src), n * @sizeOf(u32));
    }
    if ((surface.attrs & 1) == 0 and surface.mode != 1) {
        for (0..n) |i| dst[i] = (dst[i] & 0xFFFFFF00) | 0xFF;
    }
    return cv;
}
export fn if_canvas_surface_encode(surface: ?*CanvasSurface, format: c_int, quality: f32, out: ?*?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    if (format != 0 and format != 1) return abi.ERR_UNSUPPORTED;
    const cv = surfaceSnapshotCanvas(s) orelse return abi.ERR_OOM;
    defer if_canvas_destroy(cv);
    if (format == 1) return if_canvas_encode_jpeg(cv, saneF(quality, 0, 1, 0.92), out, out_len);
    return if_canvas_encode_png(cv, out, out_len);
}
export fn if_canvas_surface_to_data_url(surface: ?*CanvasSurface, format: c_int, quality: f32, out: ?*?[*:0]u8) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    if (format != 0 and format != 1) return abi.ERR_UNSUPPORTED;
    const cv = surfaceSnapshotCanvas(s) orelse return abi.ERR_OOM;
    defer if_canvas_destroy(cv);
    if (format == 1) return if_canvas_to_data_url_jpeg(cv, saneF(quality, 0, 1, 0.92), out);
    return if_canvas_to_data_url_png(cv, out);
}
export fn if_canvas_surface_lose_context(surface: ?*CanvasSurface) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    if (s.lost) return abi.OK;
    s.lost = true;
    s.version += 1;
    s.cleared_version = 0;
    s.damage = .{ .x = 0, .y = 0, .w = @floatFromInt(s.width), .h = @floatFromInt(s.height) };
    return abi.OK;
}
export fn if_canvas_surface_restore_context(surface: ?*CanvasSurface) callconv(.c) c_int {
    const s = surface orelse return abi.ERR_INVALID;
    if (!s.lost) return abi.OK;
    const next = surfaceCreateContext(s.mode, s.width, s.height, s.attrs) orelse return abi.ERR_OOM;
    surfaceDestroyContext(s);
    s.context = next;
    s.lost = false;
    s.generation += 1;
    s.version += 1;
    s.presented_layer = null;
    s.presented_layer_id = 0;
    s.cleared_version = 0;
    surfaceRehashAll(s);
    s.damage = .{ .x = 0, .y = 0, .w = @floatFromInt(s.width), .h = @floatFromInt(s.height) };
    return abi.OK;
}
export fn if_canvas_surface_release(element_id: u64) callconv(.c) c_int {
    const items = canvas_surfaces orelse return abi.ERR_NOT_FOUND;
    for (0..canvas_surface_len) |i| {
        if (items[i]) |surface| {
            if (surface.element_id == element_id) {
                canvas_surface_total_pixels -= @min(canvas_surface_total_pixels, surfacePixelCount(surface.width, surface.height));
                surfaceDestroyContext(surface);
                abi.destroy(surface);
                canvas_surface_len -= 1;
                items[i] = items[canvas_surface_len];
                items[canvas_surface_len] = null;
                if (canvas_surface_len == 0) {
                    c.free(@ptrCast(canvas_surfaces));
                    canvas_surfaces = null;
                    canvas_surface_cap = 0;
                }
                return abi.OK;
            }
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_canvas_surface_destroy(surface: ?*CanvasSurface) callconv(.c) void {
    const s = surface orelse return;
    _ = if_canvas_surface_release(s.element_id);
}
export fn if_canvas_surface_count() callconv(.c) usize {
    return canvas_surface_len;
}
