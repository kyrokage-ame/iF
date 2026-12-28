const std = @import("std");
const abi = @import("abi.zig");
const c = abi.c;
extern fn if_arena_alloc_zero(a: ?*abi.Arena, size: usize, alignment: usize) ?*anyopaque;
extern fn if_arena_strdup(a: ?*abi.Arena, s: [*:0]const u8) ?[*:0]u8;
extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_cstr(b: *abi.Buf) ?[*:0]const u8;
extern fn if_hash_new(initial_capacity: usize) ?*abi.Hash;
extern fn if_hash_destroy(h: ?*abi.Hash) void;
extern fn if_hash_set(h: ?*abi.Hash, key: [*:0]const u8, value: ?*anyopaque) c_int;
extern fn if_hash_set_refkey(h: ?*abi.Hash, key: [*:0]const u8, value: ?*anyopaque) c_int;
extern fn if_hash_get(h: ?*const abi.Hash, key: [*:0]const u8) ?*anyopaque;
extern fn if_hash_remove(h: ?*abi.Hash, key: [*:0]const u8) c_int;
extern fn if_hash_size(h: ?*const abi.Hash) usize;
extern fn if_hash_foreach(h: ?*const abi.Hash, func: *const fn ([*:0]const u8, ?*anyopaque, ?*anyopaque) callconv(.c) void, ud: ?*anyopaque) void;
extern fn if_hash_clone_filtered(src: ?*const abi.Hash, skip_fn: ?*const fn ([*:0]const u8, ?*anyopaque, ?*anyopaque) callconv(.c) bool, ud: ?*anyopaque) ?*abi.Hash;
extern fn if_dom_get_attr(node: ?*const abi.Node, name: [*:0]const u8) ?[*:0]const u8;
extern fn if_host_csp_style_attr_allows(text: ?[*:0]const u8) c_int;
extern fn if_dom_has_class(node: ?*const abi.Node, cls: [*:0]const u8) bool;
extern fn if_dom_shadow_root_internal(host: ?*const abi.Node) ?*abi.Node;
extern fn if_dom_shadow_host(root: ?*const abi.Node) ?*abi.Node;
const layout_invalidation_counter_fn = @extern(*const fn () callconv(.c) u64, .{ .name = "if_layout_invalidation_counter", .linkage = .weak });
var g_css_env_gen: u64 = 1;
fn cssEnvBump() void { g_css_env_gen +%= 1; if (g_css_env_gen == 0) g_css_env_gen = 1; }
fn fpRot(m: u64) u64 { const r: u6 = @truncate(m & 63); return (m << r) | (m >> @as(u6, @truncate(64 - @as(u64, r)))); }
var g_env_hash_cache: u64 = 0;
var g_env_hash_gen: u64 = 0;
var g_env_hash_vw: u32 = 0;
var g_env_hash_vh: u32 = 0;
fn envHashFor(vw: f32, vh: f32) u64 {
    const vwb: u32 = @bitCast(vw);
    const vhb: u32 = @bitCast(vh);
    if (g_env_hash_cache != 0 and g_env_hash_gen == g_css_env_gen and g_env_hash_vw == vwb and g_env_hash_vh == vhb) return g_env_hash_cache;
    const result = envHashCompute(vw, vh);
    g_env_hash_cache = result;
    g_env_hash_gen = g_css_env_gen;
    g_env_hash_vw = vwb;
    g_env_hash_vh = vhb;
    return result;
}
fn envHashCompute(vw: f32, vh: f32) u64 {
    var h: u64 = 0x656e763100000001;
    h = fpMix(h, @as(u64, @bitCast(@as(f64, vw))));
    h = fpMix(h, @as(u64, @bitCast(@as(f64, vh))));
    h = fpMix(h, if (g_env_dark) 1 else 0);
    h = fpMix(h, if (g_env_reduced_motion) 1 else 0);
    h = fpMix(h, if (g_env_hover_none) 1 else 0);
    h = fpMix(h, if (g_env_pointer_coarse) 1 else 0);
    h = fpMix(h, @bitCast(@as(i64, g_env_any_hover_none)));
    h = fpMix(h, @bitCast(@as(i64, g_env_any_pointer_coarse)));
    h = fpMix(h, if (g_env_print) 1 else 0);
    h = fpStr(h, @ptrCast(&g_target_id));
    h = fpMix(h, g_target_id_hash);
    h = fpMix(h, g_target_id_hash2);
    h = fpStr(h, @ptrCast(&g_current_url));
    h = fpMix(h, g_current_url_hash);
    h = fpMix(h, g_current_url_hash2);
    h = fpMix(h, @intFromPtr(g_hover_node));
    h = fpMix(h, @intFromPtr(g_focus_node));
    h = fpMix(h, @intFromPtr(g_active_node));
    var acc: u64 = 0;
    var acc2: u64 = 0;
    var cnt: u64 = 0;
    for (g_state_entries[0..g_state_len]) |*e| {
        if (e.node == null) continue;
        const m = fpMix(@intFromPtr(e.node), e.bits);
        acc +%= m;
        acc2 ^= fpRot(m);
        cnt += 1;
    }
    h = fpMix(fpMix(fpMix(h, acc), acc2), cnt);
    acc = 0;
    acc2 = 0;
    cnt = 0;
    for (g_scroll_state_entries[0..g_scroll_state_len]) |*e| {
        if (e.node == null) continue;
        const m = fpMix(@intFromPtr(e.node) ^ 0x7363726f6c6c, e.bits);
        acc +%= m;
        acc2 ^= fpRot(m);
        cnt += 1;
    }
    h = fpMix(fpMix(fpMix(h, acc), acc2), cnt);
    acc = 0;
    acc2 = 0;
    cnt = 0;
    for (g_shadow_host_entries[0..g_shadow_host_len]) |e| {
        if (e == null) continue;
        const m = fpMix(@intFromPtr(e), 0x736861646f77);
        acc +%= m;
        acc2 ^= fpRot(m);
        cnt += 1;
    }
    h = fpMix(fpMix(fpMix(h, acc), acc2), cnt);
    acc = 0;
    acc2 = 0;
    cnt = 0;
    for (g_slotted_entries[0..g_slotted_len]) |e| {
        if (e == null) continue;
        const m = fpMix(@intFromPtr(e), 0x736c6f74746564);
        acc +%= m;
        acc2 ^= fpRot(m);
        cnt += 1;
    }
    h = fpMix(fpMix(fpMix(h, acc), acc2), cnt);
    acc = 0;
    acc2 = 0;
    cnt = 0;
    if (g_container_sizes) |cs| for (cs[0..g_container_sizes_len]) |*e| {
        if (e.node == null) continue;
        const m = fpMix(fpMix(@intFromPtr(e.node), @as(u64, @bitCast(@as(f64, e.w)))), @as(u64, @bitCast(@as(f64, e.h))));
        acc +%= m;
        acc2 ^= fpRot(m);
        cnt += 1;
    };
    h = fpMix(fpMix(fpMix(h, acc), acc2), cnt);
    h = fpMix(h, g_named_text_seq);
    h = fpMix(h, g_container_overflow_count);
    if (g_counter_styles.entries) |es| for (es[0..g_counter_styles.len]) |*e| {
        h = fpMix(h, e.owner);
        h = fpMix(h, e.seq);
        h = fpStr(h, e.name);
        h = fpStr(h, e.text);
    };
    if (g_position_tries.entries) |es| for (es[0..g_position_tries.len]) |*e| {
        h = fpMix(h, e.owner);
        h = fpMix(h, e.seq);
        h = fpStr(h, e.name);
        h = fpStr(h, e.text);
    };
    return if (h == 0) 1 else h;
}
export fn if_css_env_hash() callconv(.c) u64 { return envHashFor(g_viewport_w, g_viewport_h); }
const Node = abi.Node;
const Style = abi.ComputedStyle;
var g_dark_scheme: bool = false;
var g_stale_sentinel_pending: bool = false;
var g_deadline_ms: f64 = 0;
var g_compute_count: usize = 0;
var g_deadline_hit: bool = false;
export fn if_css_set_deadline_ms(ms: f64) callconv(.c) void {
    g_deadline_ms = ms;
    g_compute_count = 0;
    g_deadline_hit = false;
}
fn cssDeadlineExceeded() bool {
    if (g_deadline_hit) return true;
    if (g_deadline_ms <= 0) return false;
    g_compute_count += 1;
    if (@mod(g_compute_count, 256) != 0) return false;
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    const clock_id: c_int = if (@import("builtin").os.tag == .macos or @import("builtin").os.tag == .ios) 6 else 1;
    if (c.clock_gettime(clock_id, &ts) != 0) return false;
    const now_ms = @as(f64, @floatFromInt(ts.sec)) * 1000.0 + @as(f64, @floatFromInt(ts.nsec)) / 1000000.0;
    if (now_ms > g_deadline_ms) g_deadline_hit = true;
    return g_deadline_hit;
}
extern fn if_dom_control_value(node: ?*Node) ?[*:0]const u8;
extern fn if_dom_control_checked(node: ?*Node) bool;
extern fn if_dom_control_selected(node: ?*Node) bool;
const StateEntry = struct { node: ?*const Node = null, bits: u32 = 0 };
var g_state_entries: [256]StateEntry = @splat(.{});
var g_state_len: usize = 0;
var g_hover_node: ?*const Node = null;
var g_focus_node: ?*const Node = null;
var g_active_node: ?*const Node = null;
var g_target_id: [256]u8 = @splat(0);
var g_target_id_hash: u64 = 0;
var g_target_id_hash2: u64 = 0;
var g_current_url_hash: u64 = 0;
var g_current_url_hash2: u64 = 0;
fn fullTextHash(text: [*:0]const u8) u64 {
    var h: u64 = 0xcbf29ce484222325;
    var i: usize = 0;
    while (text[i] != 0) : (i += 1) { h ^= text[i]; h *%= 1099511628211; }
    return h ^ i;
}
fn fullTextHash2(text: [*:0]const u8) u64 {
    var h: u64 = 5381;
    var i: usize = 0;
    while (text[i] != 0) : (i += 1) { h = h *% 33 +% text[i]; h ^= h >> 29; }
    return h ^ (i *% 0x9e3779b97f4a7c15);
}
var g_env_dark: bool = false;
var g_env_reduced_motion: bool = false;
var g_env_hover_none: bool = false;
var g_env_pointer_coarse: bool = false;
var g_env_any_hover_none: i8 = -1;
var g_env_any_pointer_coarse: i8 = -1;
var g_env_print: bool = false;
var g_viewport_w: f32 = 0;
var g_viewport_h: f32 = 0;
const ContainerSizeEntry = struct { node: ?*const Node = null, w: f32 = 0, h: f32 = 0 };
var g_container_sizes: ?[*]ContainerSizeEntry = null;
var g_container_sizes_cap: usize = 0;
var g_container_overflow_count: u64 = 0;
var g_container_sizes_len: usize = 0;
var g_container_gen: u64 = 0;
var g_container_index: ?[*]i32 = null;
var g_container_index_cap: usize = 0;
var g_container_index_dirty: bool = true;
fn containerIndexRebuild() void {
    var need: usize = 1024;
    while (need < g_container_sizes_len * 2 and need < 65536) need *= 2;
    if (g_container_index == null or g_container_index_cap < need) {
        const raw = c.malloc(need * @sizeOf(i32)) orelse return;
        c.free(@ptrCast(g_container_index));
        g_container_index = @ptrCast(@alignCast(raw));
        g_container_index_cap = need;
    }
    const index = g_container_index orelse return;
    for (0..g_container_index_cap) |i| index[i] = -1;
    const sizes = g_container_sizes orelse {
        g_container_index_dirty = false;
        return;
    };
    const mask = g_container_index_cap - 1;
    for (sizes[0..g_container_sizes_len], 0..) |*e, ei| {
        const node = e.node orelse continue;
        var slot = (@intFromPtr(node) >> 4) & mask;
        var probes: usize = 0;
        while (index[slot] >= 0 and probes < g_container_index_cap) : (probes += 1) slot = (slot + 1) & mask;
        if (probes < g_container_index_cap) index[slot] = @intCast(ei);
    }
    g_container_index_dirty = false;
}
fn containerIndexFind(node: *const Node) ?usize {
    if (g_container_index_dirty) containerIndexRebuild();
    if (g_container_index_dirty) {
        const sizes0 = g_container_sizes orelse return null;
        for (sizes0[0..g_container_sizes_len], 0..) |*e, ei| {
            if (e.node == node) return ei;
        }
        return null;
    }
    const index = g_container_index orelse return null;
    const sizes = g_container_sizes orelse return null;
    const mask = g_container_index_cap - 1;
    var slot = (@intFromPtr(node) >> 4) & mask;
    var probes: usize = 0;
    while (index[slot] >= 0 and probes < g_container_index_cap) : (probes += 1) {
        const ei: usize = @intCast(index[slot]);
        if (ei < g_container_sizes_len and sizes[ei].node == node) return ei;
        slot = (slot + 1) & mask;
    }
    return null;
}
var g_scroll_state_entries: [256]StateEntry = @splat(.{});
var g_scroll_state_len: usize = 0;
var g_shadow_host_entries: [256]?*const Node = @splat(null);
var g_shadow_host_len: usize = 0;
var g_slotted_entries: [256]?*const Node = @splat(null);
var g_slotted_len: usize = 0;
var g_current_url: [1024]u8 = @splat(0);
var g_state_gen: u64 = 1;
var g_scroll_cache_node: ?*const Node = null;
var g_scroll_cache_gen: u64 = 0;
var g_scroll_cache_bits: u32 = 0;
fn scrollStateBits(node: *const Node) u32 {
    if (g_scroll_cache_node == node and g_scroll_cache_gen == g_state_gen) return g_scroll_cache_bits;
    var bits: u32 = 0;
    for (g_scroll_state_entries[0..g_scroll_state_len]) |*e| {
        if (e.node == node) {
            bits = e.bits;
            break;
        }
    }
    g_scroll_cache_node = node;
    g_scroll_cache_gen = g_state_gen;
    g_scroll_cache_bits = bits;
    return bits;
}
export fn if_css_set_scroll_state(node: ?*const Node, bits: u32) callconv(.c) void {
    g_state_gen +%= 1;
    const n = node orelse return;
    var slot: ?*StateEntry = null;
    var slot_idx: usize = 0;
    for (&g_scroll_state_entries, 0..) |*e, ei| {
        if (e.node == n) {
            slot = e;
            slot_idx = ei;
            break;
        }
        if (e.node == null and slot == null) {
            slot = e;
            slot_idx = ei;
        }
    }
    if (slot) |e| {
        const new_node: ?*const Node = if (bits == 0) null else n;
        if (e.node != new_node or e.bits != bits) cssEnvBump();
        e.node = new_node;
        e.bits = bits;
        if (slot_idx + 1 > g_scroll_state_len) g_scroll_state_len = slot_idx + 1;
    } else if (bits != 0) cssEnvBump();
}
export fn if_css_clear_scroll_state() callconv(.c) void {
    g_state_gen +%= 1;
    if (g_scroll_state_len > 0) cssEnvBump();
    for (&g_scroll_state_entries) |*e| e.* = .{};
    g_scroll_state_len = 0;
}
var g_registry_gen: u64 = 1;
var g_registry_cache_entries: usize = 0;
var g_registry_cache_node: ?*const Node = null;
var g_registry_cache_gen: u64 = 0;
var g_registry_cache_found: bool = false;
fn nodeRegistryHas(entries: *[256]?*const Node, len: usize, node: *const Node) bool {
    if (g_registry_cache_entries == @intFromPtr(entries) and g_registry_cache_node == node and g_registry_cache_gen == g_registry_gen) return g_registry_cache_found;
    var found = false;
    for (entries[0..len]) |e| {
        if (e == node) {
            found = true;
            break;
        }
    }
    g_registry_cache_entries = @intFromPtr(entries);
    g_registry_cache_node = node;
    g_registry_cache_gen = g_registry_gen;
    g_registry_cache_found = found;
    return found;
}
fn nodeRegistrySet(entries: *[256]?*const Node, len: *usize, node: ?*const Node, on: bool) void {
    g_registry_gen +%= 1;
    const n = node orelse return;
    for (entries) |*e| {
        if (e.* == n) {
            if (!on) { e.* = null; cssEnvBump(); }
            return;
        }
    }
    if (!on) return;
    for (entries, 0..) |*e, ei| {
        if (e.* == null) {
            e.* = n;
            cssEnvBump();
            if (ei + 1 > len.*) len.* = ei + 1;
            return;
        }
    }
    cssEnvBump();
}
export fn if_css_set_shadow_host(node: ?*const Node, on: bool) callconv(.c) void {
    nodeRegistrySet(&g_shadow_host_entries, &g_shadow_host_len, node, on);
}
export fn if_css_set_slotted(node: ?*const Node, on: bool) callconv(.c) void {
    nodeRegistrySet(&g_slotted_entries, &g_slotted_len, node, on);
}
export fn if_css_clear_shadow() callconv(.c) void {
    g_registry_gen +%= 1;
    if (g_shadow_host_len > 0 or g_slotted_len > 0) cssEnvBump();
    for (&g_shadow_host_entries) |*e| e.* = null;
    for (&g_slotted_entries) |*e| e.* = null;
    g_shadow_host_len = 0;
    g_slotted_len = 0;
}
export fn if_css_set_current_url(url: ?[*:0]const u8) callconv(.c) void {
    const text = url orelse {
        if (g_current_url[0] != 0 or g_current_url_hash != 0) cssEnvBump();
        g_current_url[0] = 0;
        g_current_url_hash = 0;
        g_current_url_hash2 = 0;
        return;
    };
    const th = fullTextHash(text);
    const th2 = fullTextHash2(text);
    if (th != g_current_url_hash or th2 != g_current_url_hash2) cssEnvBump();
    g_current_url_hash = th;
    g_current_url_hash2 = th2;
    g_current_url[0] = 0;
    var i: usize = 0;
    while (text[i] != 0 and i + 1 < g_current_url.len) : (i += 1) g_current_url[i] = text[i];
    g_current_url[i] = 0;
}
var g_state_cache_node: ?*const Node = null;
var g_state_cache_gen: u64 = 0;
var g_state_cache_bits: u32 = 0;
fn stateBits(node: *const Node) u32 {
    if (g_state_cache_node == node and g_state_cache_gen == g_state_gen) return g_state_cache_bits;
    var bits: u32 = 0;
    for (g_state_entries[0..g_state_len]) |*e| {
        if (e.node == node) {
            bits = e.bits;
            break;
        }
    }
    g_state_cache_node = node;
    g_state_cache_gen = g_state_gen;
    g_state_cache_bits = bits;
    return bits;
}
fn isAncestorOrSelf(anc: *const Node, node: *const Node) bool {
    var cur: ?*const Node = node;
    while (cur) |n| : (cur = n.parent) {
        if (n == anc) return true;
    }
    return false;
}
export fn if_css_set_state(node: ?*const Node, bits: u32) callconv(.c) void {
    g_state_gen +%= 1;
    const n = node orelse return;
    var slot: ?*StateEntry = null;
    var slot_idx: usize = 0;
    for (&g_state_entries, 0..) |*e, ei| {
        if (e.node == n) {
            slot = e;
            slot_idx = ei;
            break;
        }
        if (e.node == null and slot == null) {
            slot = e;
            slot_idx = ei;
        }
    }
    if (slot) |e| {
        const new_node: ?*const Node = if (bits == 0) null else n;
        if (e.node != new_node or e.bits != bits) cssEnvBump();
        e.node = new_node;
        e.bits = bits;
        if (slot_idx + 1 > g_state_len) g_state_len = slot_idx + 1;
    } else if (bits != 0) cssEnvBump();
    const new_hover: ?*const Node = if ((bits & 1) != 0) n else if (g_hover_node == n) null else g_hover_node;
    const new_focus: ?*const Node = if ((bits & 2) != 0) n else if (g_focus_node == n) null else g_focus_node;
    const new_active: ?*const Node = if ((bits & 4) != 0) n else if (g_active_node == n) null else g_active_node;
    if (new_hover != g_hover_node or new_focus != g_focus_node or new_active != g_active_node) cssEnvBump();
    g_hover_node = new_hover;
    g_focus_node = new_focus;
    g_active_node = new_active;
}
export fn if_css_clear_state() callconv(.c) void {
    g_state_gen +%= 1;
    if (g_state_len > 0 or g_hover_node != null or g_focus_node != null or g_active_node != null or g_target_id[0] != 0) cssEnvBump();
    for (&g_state_entries) |*e| e.* = .{};
    g_state_len = 0;
    g_hover_node = null;
    g_focus_node = null;
    g_active_node = null;
    g_target_id[0] = 0;
    g_target_id_hash = 0;
    g_target_id_hash2 = 0;
}
export fn if_css_set_target(id: ?[*:0]const u8) callconv(.c) void {
    const text = id orelse {
        if (g_target_id[0] != 0 or g_target_id_hash != 0) cssEnvBump();
        g_target_id[0] = 0;
        g_target_id_hash = 0;
        g_target_id_hash2 = 0;
        return;
    };
    const th = fullTextHash(text);
    const th2 = fullTextHash2(text);
    if (th != g_target_id_hash or th2 != g_target_id_hash2) cssEnvBump();
    g_target_id_hash = th;
    g_target_id_hash2 = th2;
    g_target_id[0] = 0;
    var i: usize = 0;
    while (text[i] != 0 and i + 1 < g_target_id.len) : (i += 1) g_target_id[i] = text[i];
    g_target_id[i] = 0;
}
export fn if_css_set_media_env(dark: bool, reduced_motion: bool, hover_none: bool, pointer_coarse: bool) callconv(.c) void {
    if (g_env_dark != dark or g_env_reduced_motion != reduced_motion or g_env_hover_none != hover_none or g_env_pointer_coarse != pointer_coarse or g_env_any_hover_none != -1 or g_env_any_pointer_coarse != -1) cssEnvBump();
    g_env_dark = dark;
    g_env_reduced_motion = reduced_motion;
    g_env_hover_none = hover_none;
    g_env_pointer_coarse = pointer_coarse;
    g_env_any_hover_none = -1;
    g_env_any_pointer_coarse = -1;
}
export fn if_css_set_media_env_ex(dark: bool, reduced_motion: bool, hover_none: bool, pointer_coarse: bool, any_hover_none: c_int, any_pointer_coarse: c_int) callconv(.c) void {
    const new_any_hover: i8 = if (any_hover_none < 0) -1 else if (any_hover_none != 0) 1 else 0;
    const new_any_pointer: i8 = if (any_pointer_coarse < 0) -1 else if (any_pointer_coarse != 0) 1 else 0;
    if (g_env_dark != dark or g_env_reduced_motion != reduced_motion or g_env_hover_none != hover_none or g_env_pointer_coarse != pointer_coarse or g_env_any_hover_none != new_any_hover or g_env_any_pointer_coarse != new_any_pointer) cssEnvBump();
    g_env_dark = dark;
    g_env_reduced_motion = reduced_motion;
    g_env_hover_none = hover_none;
    g_env_pointer_coarse = pointer_coarse;
    g_env_any_hover_none = new_any_hover;
    g_env_any_pointer_coarse = if (any_pointer_coarse < 0) -1 else if (any_pointer_coarse != 0) 1 else 0;
}
export fn if_css_set_print_media(print_media: bool) callconv(.c) void {
    if (g_env_print != print_media) cssEnvBump();
    g_env_print = print_media;
}
fn envAnyHoverNone() bool {
    if (g_env_any_hover_none >= 0) return g_env_any_hover_none != 0;
    return g_env_hover_none;
}
fn envAnyPointerCoarse() bool {
    if (g_env_any_pointer_coarse >= 0) return g_env_any_pointer_coarse != 0;
    return g_env_pointer_coarse;
}
export fn if_css_set_viewport(w: f32, h: f32) callconv(.c) void {
    g_viewport_w = if (w >= 0 and w < 1.0e9) w else 0;
    g_viewport_h = if (h >= 0 and h < 1.0e9) h else 0;
}
export fn if_css_anim_basis(node: ?*const Node, out_font: ?*f32, out_root_font: ?*f32, out_vw: ?*f32, out_vh: ?*f32) callconv(.c) bool {
    const nd = node orelse return false;
    var font: f32 = 16;
    if (nd.computed) |raw| {
        const st: *const Style = @ptrCast(@alignCast(raw));
        if (st.font_size > 0 and st.font_size < 100000) font = st.font_size;
    }
    var root_font: f32 = font;
    var cur: ?*const Node = nd;
    while (cur) |n| : (cur = n.parent) {
        if (n.type != 1) continue;
        if (n.computed) |raw| {
            const st: *const Style = @ptrCast(@alignCast(raw));
            if (st.font_size > 0 and st.font_size < 100000) root_font = st.font_size;
        }
    }
    if (out_font) |o| o.* = font;
    if (out_root_font) |o| o.* = root_font;
    if (out_vw) |o| o.* = g_viewport_w;
    if (out_vh) |o| o.* = g_viewport_h;
    return true;
}
export fn if_css_set_container_size(node: ?*const Node, w_in: f32, h_in: f32) callconv(.c) void {
    const n = node orelse return;
    const w: f32 = if (w_in > 0 and w_in < 1.0e9) w_in else 0;
    const h: f32 = if (h_in > 0 and h_in < 1.0e9) h_in else 0;
    if (containerIndexFind(n)) |ei| {
        const e = &g_container_sizes.?[ei];
        if (e.w != w or e.h != h) {
            cssEnvBump();
            g_container_gen +%= 1;
            e.w = w;
            e.h = h;
        }
        return;
    }
    if (g_container_sizes_len >= 32768) {
        g_container_overflow_count +%= 1;
        cssEnvBump();
        g_container_gen +%= 1;
        return;
    }
    if (g_container_sizes_len == g_container_sizes_cap) {
        const ncap = if (g_container_sizes_cap != 0) g_container_sizes_cap * 2 else 256;
        const raw = c.realloc(@ptrCast(g_container_sizes), ncap * @sizeOf(ContainerSizeEntry)) orelse {
            g_container_overflow_count +%= 1;
            cssEnvBump();
            g_container_gen +%= 1;
            return;
        };
        g_container_sizes = @ptrCast(@alignCast(raw));
        g_container_sizes_cap = ncap;
    }
    const sizes = g_container_sizes orelse return;
    const slot_idx = g_container_sizes_len;
    sizes[slot_idx] = .{ .node = n, .w = w, .h = h };
    g_container_sizes_len += 1;
    cssEnvBump();
    g_container_gen +%= 1;
    if (g_container_index != null and !g_container_index_dirty and g_container_sizes_len * 2 < g_container_index_cap) {
        const index = g_container_index.?;
        const mask = g_container_index_cap - 1;
        var islot = (@intFromPtr(n) >> 4) & mask;
        while (index[islot] >= 0) islot = (islot + 1) & mask;
        index[islot] = @intCast(slot_idx);
    } else {
        g_container_index_dirty = true;
    }
}
export fn if_css_clear_container_sizes() callconv(.c) void {
    if (g_container_sizes_len > 0) {
        cssEnvBump();
        g_container_gen +%= 1;
    }
    if (g_container_sizes) |sizes| {
        for (sizes[0..g_container_sizes_len]) |*e| e.* = .{};
    }
    g_container_sizes_len = 0;
    g_container_overflow_count = 0;
    g_container_index_dirty = true;
}
var g_container_cache_node: ?*const Node = null;
var g_container_cache_gen: u64 = 0;
var g_container_cache_w: f32 = 0;
var g_container_cache_h: f32 = 0;
var g_container_cache_found: bool = false;
fn containerSizeOf(node: *const Node, out_w: *f32, out_h: *f32) bool {
    if (g_container_cache_node == node and g_container_cache_gen == g_container_gen) {
        out_w.* = g_container_cache_w;
        out_h.* = g_container_cache_h;
        return g_container_cache_found;
    }
    var found = false;
    var w: f32 = 0;
    var h: f32 = 0;
    if (containerIndexFind(node)) |ei| {
        w = g_container_sizes.?[ei].w;
        h = g_container_sizes.?[ei].h;
        found = true;
    }
    g_container_cache_node = node;
    g_container_cache_gen = g_container_gen;
    g_container_cache_w = w;
    g_container_cache_h = h;
    g_container_cache_found = found;
    out_w.* = w;
    out_h.* = h;
    return found;
}
export fn if_css_container_size_of(node: ?*const Node, out_w: *f32, out_h: *f32) callconv(.c) bool {
    const n = node orelse return false;
    return containerSizeOf(n, out_w, out_h);
}
export fn if_css_container_sizes_count() callconv(.c) usize {
    var n: usize = 0;
    if (g_container_sizes) |cs| for (cs[0..g_container_sizes_len]) |*e| {
        if (e.node != null) n += 1;
    };
    return n;
}
var g_counter_anchor_present: bool = false;
var g_active_sheet: usize = 0;
const NamedTextEntry = struct { name: ?[*:0]u8 = null, text: ?[*:0]u8 = null, owner: usize = 0, seq: u64 = 0, next: i32 = -1 };
const NamedTextList = struct { entries: ?[*]NamedTextEntry = null, len: usize = 0, cap: usize = 0, max: usize, index: ?[*]i32 = null, index_cap: usize = 0, index_dirty: bool = true, index_blocked: bool = false };
fn namedTextHash(name: [*:0]const u8) usize {
    var h: usize = 5381;
    var i: usize = 0;
    while (name[i] != 0) : (i += 1) h = h *% 33 +% name[i];
    return h;
}
fn namedTextIndexRebuild(list: *NamedTextList) void {
    if (list.index_blocked or list.len < 32) return;
    var cap: usize = 64;
    while (cap < list.len * 2) cap *= 2;
    if (list.index == null or list.index_cap < cap) {
        const raw = c.malloc(cap * @sizeOf(i32)) orelse {
            list.index_blocked = true;
            return;
        };
        c.free(@ptrCast(list.index));
        list.index = @ptrCast(@alignCast(raw));
        list.index_cap = cap;
    }
    const index = list.index orelse return;
    for (0..list.index_cap) |i| index[i] = -1;
    const entries = list.entries orelse {
        list.index_dirty = false;
        return;
    };
    for (0..list.len) |i| {
        entries[i].next = -1;
        const nm = entries[i].name orelse continue;
        const slot = namedTextHash(nm) & (list.index_cap - 1);
        entries[i].next = index[slot];
        index[slot] = @intCast(i);
    }
    list.index_dirty = false;
}
fn namedTextIndexInsert(list: *NamedTextList, idx: usize) void {
    list.index_blocked = false;
    if (list.index_dirty) return;
    const index = list.index orelse return;
    if (list.len * 2 >= list.index_cap) {
        list.index_dirty = true;
        return;
    }
    const entries = list.entries orelse return;
    const nm = entries[idx].name orelse return;
    const slot = namedTextHash(nm) & (list.index_cap - 1);
    entries[idx].next = index[slot];
    index[slot] = @intCast(idx);
}
var g_counter_styles = NamedTextList{ .max = 1024 };
var g_position_tries = NamedTextList{ .max = 512 };
var g_named_text_seq: u64 = 0;
fn namedTextRegisterSeq(list: *NamedTextList, owner: usize, name: [*:0]const u8, text: [*:0]const u8, seq_in: u64) u64 {
    const seq = if (seq_in != 0) seq_in else blk: {
        g_named_text_seq += 1;
        break :blk g_named_text_seq;
    };
    if (list.index_dirty) namedTextIndexRebuild(list);
    if (list.entries) |entries| {
        var probe: i32 = -1;
        var use_index = false;
        if (!list.index_dirty) {
            if (list.index) |index| {
                probe = index[namedTextHash(name) & (list.index_cap - 1)];
                use_index = true;
            }
        }
        var i: usize = 0;
        while (true) {
            const cur: usize = if (use_index) blk: {
                if (probe < 0) break;
                const v: usize = @intCast(probe);
                probe = entries[v].next;
                break :blk v;
            } else blk: {
                if (i >= list.len) break;
                const v = i;
                i += 1;
                break :blk v;
            };
            if (entries[cur].owner == owner) {
                if (entries[cur].name) |n| {
                    if (c.strcmp(n, name) == 0) {
                        if (xstrdup(text)) |dup| {
                            c.free(@ptrCast(entries[cur].text));
                            entries[cur].text = dup;
                            entries[cur].seq = seq;
                            cssEnvBump();
                        }
                        return seq;
                    }
                }
            }
        }
    }
    if (list.len >= list.max) {
        const entries = list.entries orelse return seq;
        var oldest: usize = 0;
        for (1..list.len) |i| {
            if (entries[i].seq < entries[oldest].seq) oldest = i;
        }
        c.free(@ptrCast(entries[oldest].name));
        c.free(@ptrCast(entries[oldest].text));
        list.len -= 1;
        if (oldest != list.len) entries[oldest] = entries[list.len];
        list.index_dirty = true;
        list.index_blocked = false;
        cssEnvBump();
    }
    if (list.len == list.cap) {
        const ncap = @min(list.max, if (list.cap != 0) list.cap * 2 else 16);
        const raw = c.realloc(@ptrCast(list.entries), ncap * @sizeOf(NamedTextEntry)) orelse return seq;
        list.entries = @ptrCast(@alignCast(raw));
        list.cap = ncap;
    }
    const entries = list.entries orelse return seq;
    const name_dup = xstrdup(name) orelse return seq;
    const text_dup = xstrdup(text) orelse {
        c.free(@ptrCast(name_dup));
        return seq;
    };
    entries[list.len] = .{ .name = name_dup, .text = text_dup, .owner = owner, .seq = seq };
    list.len += 1;
    namedTextIndexInsert(list, list.len - 1);
    cssEnvBump();
    return seq;
}
fn namedTextRegister(list: *NamedTextList, owner: usize, name: [*:0]const u8, text: [*:0]const u8) void {
    _ = namedTextRegisterSeq(list, owner, name, text, 0);
}
fn namedTextBest(list: *NamedTextList, name: [*:0]const u8) ?usize {
    const entries = list.entries orelse return null;
    if (list.index_dirty) namedTextIndexRebuild(list);
    var best: ?usize = null;
    var best_active = false;
    var best_seq: u64 = 0;
    var probe: i32 = -1;
    var use_index = false;
    if (!list.index_dirty) {
        if (list.index) |index| {
            probe = index[namedTextHash(name) & (list.index_cap - 1)];
            use_index = true;
        }
    }
    var i: usize = 0;
    while (true) {
        const cur: usize = if (use_index) blk: {
            if (probe < 0) break;
            const v: usize = @intCast(probe);
            probe = entries[v].next;
            break :blk v;
        } else blk: {
            if (i >= list.len) break;
            const v = i;
            i += 1;
            break :blk v;
        };
        const en = entries[cur].name orelse continue;
        if (c.strcmp(en, name) != 0) continue;
        const active = g_active_sheet != 0 and entries[cur].owner == g_active_sheet;
        if (best == null or (active and !best_active) or (active == best_active and entries[cur].seq > best_seq)) {
            best = cur;
            best_active = active;
            best_seq = entries[cur].seq;
        }
    }
    return best;
}
fn namedTextLookup(list: *NamedTextList, name: [*:0]const u8, buf: ?[*]u8, cap: usize) bool {
    const out = buf orelse return false;
    if (cap == 0) return false;
    const entries = list.entries orelse return false;
    const bi = namedTextBest(list, name) orelse return false;
    const text = entries[bi].text orelse return false;
    const need = c.strlen(text) + 1;
    if (need > cap) return false;
    _ = c.memcpy(@ptrCast(out), text, need);
    return true;
}
fn namedTextLen(list: *NamedTextList, name: [*:0]const u8) usize {
    const entries = list.entries orelse return 0;
    const bi = namedTextBest(list, name) orelse return 0;
    const text = entries[bi].text orelse return 0;
    return c.strlen(text) + 1;
}
fn namedTextForgetOwner(list: *NamedTextList, owner: usize) void {
    const entries = list.entries orelse return;
    var removed = false;
    var i: usize = 0;
    while (i < list.len) {
        if (entries[i].owner == owner) {
            c.free(@ptrCast(entries[i].name));
            c.free(@ptrCast(entries[i].text));
            list.len -= 1;
            if (i != list.len) entries[i] = entries[list.len];
            removed = true;
        } else i += 1;
    }
    if (removed) {
        list.index_dirty = true;
        list.index_blocked = false;
        cssEnvBump();
    }
}
fn counterStyleRegister(owner: usize, name: [*:0]const u8, text: [*:0]const u8) void {
    namedTextRegister(&g_counter_styles, owner, name, text);
}
export fn if_css_counter_style(name: ?[*:0]const u8, buf: ?[*]u8, cap: usize) callconv(.c) bool {
    const n = name orelse return false;
    return namedTextLookup(&g_counter_styles, n, buf, cap);
}
export fn if_css_position_try(name: ?[*:0]const u8, buf: ?[*]u8, cap: usize) callconv(.c) bool {
    const n = name orelse return false;
    return namedTextLookup(&g_position_tries, n, buf, cap);
}
export fn if_css_counter_style_len(name: ?[*:0]const u8) callconv(.c) usize {
    const n = name orelse return 0;
    return namedTextLen(&g_counter_styles, n);
}
export fn if_css_position_try_len(name: ?[*:0]const u8) callconv(.c) usize {
    const n = name orelse return 0;
    return namedTextLen(&g_position_tries, n);
}
export fn if_css_counter_anchor_present() callconv(.c) bool {
    return g_counter_anchor_present;
}

fn isSpace(ch: u8) bool {
    return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 11 or ch == 12;
}
fn isAlpha(ch: u8) bool {
    return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z');
}
fn isDigit(ch: u8) bool {
    return ch >= '0' and ch <= '9';
}
fn isAlnum(ch: u8) bool {
    return isAlpha(ch) or isDigit(ch);
}
fn isXdigit(ch: u8) bool {
    return isDigit(ch) or (ch >= 'a' and ch <= 'f') or (ch >= 'A' and ch <= 'F');
}
fn lowerCh(ch: u8) u8 {
    return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch;
}
fn xstrndup(s: [*]const u8, n: usize) ?[*:0]u8 {
    const raw = c.malloc(n + 1) orelse return null;
    const r: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(r, s, n);
    r[n] = 0;
    return @ptrCast(r);
}
fn xstrdup(s: [*:0]const u8) ?[*:0]u8 {
    return xstrndup(s, c.strlen(s));
}
fn lowerInplace(s: ?[*:0]u8) void {
    const p = s orelse return;
    var i: usize = 0;
    while (p[i] != 0) : (i += 1) p[i] = lowerCh(p[i]);
}
fn trimDup(s: [*]const u8, n_in: usize) ?[*:0]u8 {
    var start: usize = 0;
    var n = n_in;
    while (n != 0 and isSpace(s[start])) {
        start += 1;
        n -= 1;
    }
    while (n != 0 and isSpace(s[start + n - 1])) n -= 1;
    return xstrndup(s + start, n);
}
fn findStr(s: [*:0]const u8, needle: [*:0]const u8) ?[*]const u8 {
    const nl = c.strlen(needle);
    if (nl == 0) return s;
    var i: usize = 0;
    while (s[i] != 0) : (i += 1) {
        if (c.strncmp(s + i, needle, nl) == 0) return s + i;
    }
    return null;
}
fn containsVarFn(hay: [*:0]const u8) bool {
    var i: usize = 0;
    while (hay[i] != 0) : (i += 1) {
        if ((hay[i] == 'v' or hay[i] == 'V') and (hay[i + 1] == 'a' or hay[i + 1] == 'A') and (hay[i + 2] == 'r' or hay[i + 2] == 'R') and hay[i + 3] == '(') return true;
    }
    return false;
}
fn containsStr(hay: [*:0]const u8, needle: [*:0]const u8) bool {
    const hn = c.strlen(hay);
    const nn = c.strlen(needle);
    if (nn == 0) return true;
    if (nn > hn) return false;
    for (0..hn - nn + 1) |i| if (c.memcmp(hay + i, needle, nn) == 0) return true;
    return false;
}
fn findChar(s: [*:0]const u8, ch: u8) ?[*]const u8 {
    var i: usize = 0;
    while (s[i] != 0) : (i += 1) if (s[i] == ch) return s + i;
    return null;
}
fn lastChar(s: [*:0]u8, ch: u8) ?[*]u8 {
    var found: ?[*]u8 = null;
    var i: usize = 0;
    while (s[i] != 0) : (i += 1) if (s[i] == ch) {
        found = s + i;
    };
    return found;
}
fn parseDouble(s: [*:0]const u8, end_out: *[*]const u8) f64 {
    var q: [*]const u8 = s;
    while (q[0] == ' ' or q[0] == '\t' or q[0] == '\n' or q[0] == '\r') q += 1;
    if (q[0] == '+' or q[0] == '-') q += 1;
    if (q[0] == '0' and (q[1] == 'x' or q[1] == 'X')) {
        end_out.* = s;
        return 0;
    }
    var end: [*]u8 = @constCast(s);
    const v = c.strtod(s, &end);
    if (v != v or v > 1.0e15 or v < -1.0e15) {
        end_out.* = s;
        return 0;
    }
    end_out.* = end;
    return v;
}
fn parseLong(s: [*:0]const u8, end_out: *[*]const u8) i64 {
    var end: [*]u8 = @constCast(s);
    const v = c.strtol(s, &end, 10);
    end_out.* = end;
    return @intCast(v);
}
fn atoiZ(s: [*:0]const u8) i32 {
    var end: [*]const u8 = s;
    const v = parseLong(s, &end);
    if (v > 2147483647) return 2147483647;
    if (v < -2147483648) return -2147483648;
    return @intCast(v);
}
const NamedColor = struct { name: []const u8, rgb: u32 };
const named_colors = [_]NamedColor{
    .{ .name = "black", .rgb = 0x000000 },       .{ .name = "silver", .rgb = 0xC0C0C0 },    .{ .name = "gray", .rgb = 0x808080 },       .{ .name = "grey", .rgb = 0x808080 },
    .{ .name = "white", .rgb = 0xFFFFFF },       .{ .name = "maroon", .rgb = 0x800000 },    .{ .name = "red", .rgb = 0xFF0000 },        .{ .name = "purple", .rgb = 0x800080 },
    .{ .name = "fuchsia", .rgb = 0xFF00FF },     .{ .name = "green", .rgb = 0x008000 },     .{ .name = "lime", .rgb = 0x00FF00 },       .{ .name = "olive", .rgb = 0x808000 },
    .{ .name = "yellow", .rgb = 0xFFFF00 },      .{ .name = "navy", .rgb = 0x000080 },      .{ .name = "blue", .rgb = 0x0000FF },       .{ .name = "teal", .rgb = 0x008080 },
    .{ .name = "aqua", .rgb = 0x00FFFF },        .{ .name = "cyan", .rgb = 0x00FFFF },      .{ .name = "magenta", .rgb = 0xFF00FF },    .{ .name = "orange", .rgb = 0xFFA500 },
    .{ .name = "pink", .rgb = 0xFFC0CB },        .{ .name = "brown", .rgb = 0xA52A2A },     .{ .name = "gold", .rgb = 0xFFD700 },       .{ .name = "beige", .rgb = 0xF5F5DC },
    .{ .name = "ivory", .rgb = 0xFFFFF0 },       .{ .name = "coral", .rgb = 0xFF7F50 },     .{ .name = "salmon", .rgb = 0xFA8072 },     .{ .name = "khaki", .rgb = 0xF0E68C },
    .{ .name = "lavender", .rgb = 0xE6E6FA },    .{ .name = "violet", .rgb = 0xEE82EE },    .{ .name = "indigo", .rgb = 0x4B0082 },     .{ .name = "turquoise", .rgb = 0x40E0D0 },
    .{ .name = "tan", .rgb = 0xD2B48C },         .{ .name = "skyblue", .rgb = 0x87CEEB },   .{ .name = "steelblue", .rgb = 0x4682B4 },  .{ .name = "seagreen", .rgb = 0x2E8B57 },
    .{ .name = "darkgray", .rgb = 0xA9A9A9 },    .{ .name = "darkgrey", .rgb = 0xA9A9A9 },  .{ .name = "lightgray", .rgb = 0xD3D3D3 },  .{ .name = "lightgrey", .rgb = 0xD3D3D3 },
    .{ .name = "darkblue", .rgb = 0x00008B },    .{ .name = "darkgreen", .rgb = 0x006400 }, .{ .name = "darkred", .rgb = 0x8B0000 },    .{ .name = "lightblue", .rgb = 0xADD8E6 },
    .{ .name = "lightgreen", .rgb = 0x90EE90 },  .{ .name = "hotpink", .rgb = 0xFF69B4 },   .{ .name = "deeppink", .rgb = 0xFF1493 },   .{ .name = "crimson", .rgb = 0xDC143C },
    .{ .name = "tomato", .rgb = 0xFF6347 },      .{ .name = "orangered", .rgb = 0xFF4500 }, .{ .name = "royalblue", .rgb = 0x4169E1 },  .{ .name = "midnightblue", .rgb = 0x191970 },
    .{ .name = "forestgreen", .rgb = 0x228B22 }, .{ .name = "slategray", .rgb = 0x708090 }, .{ .name = "dimgray", .rgb = 0x696969 },    .{ .name = "whitesmoke", .rgb = 0xF5F5F5 },
    .{ .name = "gainsboro", .rgb = 0xDCDCDC },   .{ .name = "snow", .rgb = 0xFFFAFA },      .{ .name = "azure", .rgb = 0xF0FFFF },      .{ .name = "mintcream", .rgb = 0xF5FFFA },
    .{ .name = "mediumblue", .rgb = 0x0000CD }, .{ .name = "darkslategray", .rgb = 0x2F4F4F }, .{ .name = "darkslategrey", .rgb = 0x2F4F4F }, .{ .name = "lightslategray", .rgb = 0x778899 }, .{ .name = "lightslategrey", .rgb = 0x778899 }, .{ .name = "mediumaquamarine", .rgb = 0x66CDAA }, .{ .name = "mediumorchid", .rgb = 0xBA55D3 }, .{ .name = "mediumpurple", .rgb = 0x9370DB }, .{ .name = "mediumseagreen", .rgb = 0x3CB371 }, .{ .name = "mediumslateblue", .rgb = 0x7B68EE }, .{ .name = "mediumspringgreen", .rgb = 0x00FA9A }, .{ .name = "mediumturquoise", .rgb = 0x48D1CC }, .{ .name = "mediumvioletred", .rgb = 0xC71585 }, .{ .name = "mistyrose", .rgb = 0xFFE4E1 }, .{ .name = "moccasin", .rgb = 0xFFE4B5 }, .{ .name = "navajowhite", .rgb = 0xFFDEAD }, .{ .name = "oldlace", .rgb = 0xFDF5E6 }, .{ .name = "olivedrab", .rgb = 0x6B8E23 }, .{ .name = "orchid", .rgb = 0xDA70D6 }, .{ .name = "palegoldenrod", .rgb = 0xEEE8AA }, .{ .name = "palegreen", .rgb = 0x98FB98 }, .{ .name = "paleturquoise", .rgb = 0xAFEEEE }, .{ .name = "palevioletred", .rgb = 0xDB7093 }, .{ .name = "papayawhip", .rgb = 0xFFEFD5 }, .{ .name = "peachpuff", .rgb = 0xFFDAB9 }, .{ .name = "peru", .rgb = 0xCD853F }, .{ .name = "plum", .rgb = 0xDDA0DD }, .{ .name = "powderblue", .rgb = 0xB0E0E6 }, .{ .name = "rosybrown", .rgb = 0xBC8F8F }, .{ .name = "saddlebrown", .rgb = 0x8B4513 }, .{ .name = "sandybrown", .rgb = 0xF4A460 }, .{ .name = "seashell", .rgb = 0xFFF5EE }, .{ .name = "sienna", .rgb = 0xA0522D }, .{ .name = "slateblue", .rgb = 0x6A5ACD }, .{ .name = "springgreen", .rgb = 0x00FF7F }, .{ .name = "thistle", .rgb = 0xD8BFD8 }, .{ .name = "wheat", .rgb = 0xF5DEB3 }, .{ .name = "yellowgreen", .rgb = 0x9ACD32 },
    .{ .name = "honeydew", .rgb = 0xF0FFF0 },    .{ .name = "aliceblue", .rgb = 0xF0F8FF }, .{ .name = "ghostwhite", .rgb = 0xF8F8FF }, .{ .name = "rebeccapurple", .rgb = 0x663399 },
};
fn clamp255(v: f32) u32 {
    if (!(v > 0)) return 0;
    if (v > 255) return 255;
    return @intFromFloat(v + 0.5);
}
fn saturateI32(v: f64) i32 {
    if (v != v) return 0;
    if (v >= 2147483647.0) return 2147483647;
    if (v <= -2147483648.0) return -2147483648;
    return @intFromFloat(@round(v));
}
fn parseComponent(pp: *[*]const u8, out: *f32) bool {
    while (pp.*[0] != 0 and (isSpace(pp.*[0]) or pp.*[0] == ',')) pp.* += 1;
    if (c.strncmp(@ptrCast(pp.*), "none", 4) == 0 and !isAlnum(pp.*[4])) {
        pp.* += 4;
        out.* = 0;
        return true;
    }
    var end: [*]const u8 = pp.*;
    var v = parseDouble(@ptrCast(pp.*), &end);
    if (@intFromPtr(end) == @intFromPtr(pp.*)) return false;
    pp.* = end;
    if (pp.*[0] == '%') {
        pp.* += 1;
        v = v * 255.0 / 100.0;
    }
    out.* = @floatCast(v);
    return true;
}
fn fmodF(a: f64, b: f64) f64 {
    const q = @trunc(a / b);
    return a - q * b;
}

fn splitTopCommas(s: [*:0]const u8, parts: [*][256]u8, max_parts: usize) usize {
    var count: usize = 0;
    var p: [*]const u8 = s;
    while (p[0] != 0 and count < max_parts) {
        while (p[0] != 0 and isSpace(p[0])) p += 1;
        if (p[0] == 0 or p[0] == ')') break;
        const start = p;
        var depth: i32 = 0;
        while (p[0] != 0) {
            if (p[0] == '(') depth += 1 else if (p[0] == ')') {
                if (depth == 0) break;
                depth -= 1;
            } else if (p[0] == ',' and depth == 0) break;
            p += 1;
        }
        var n = @intFromPtr(p) - @intFromPtr(start);
        while (n != 0 and isSpace(start[n - 1])) n -= 1;
        if (n >= 256) n = 255;
        _ = c.memcpy(&parts[count], start, n);
        parts[count][n] = 0;
        count += 1;
        if (p[0] == ',') p += 1;
    }
    return count;
}
fn partZ2(parts: [*][256]u8, i: usize) [*:0]const u8 {
    return @ptrCast(&parts[i]);
}
extern "c" fn pow(x: f64, y: f64) f64;
extern "c" fn cbrt(x: f64) f64;
extern "c" fn sin(x: f64) f64;
extern "c" fn cos(x: f64) f64;
extern "c" fn floor(x: f64) f64;
extern "c" fn fabs(x: f64) f64;
extern "c" fn sqrt(x: f64) f64;
extern "c" fn exp(x: f64) f64;
extern "c" fn log(x: f64) f64;
extern "c" fn tan(x: f64) f64;
extern "c" fn asin(x: f64) f64;
extern "c" fn acos(x: f64) f64;
extern "c" fn atan(x: f64) f64;
extern "c" fn atan2(y: f64, x: f64) f64;
fn clamp01d(v: f64) f64 {
    return if (v < 0) 0 else if (v > 1) 1 else v;
}
fn srgbToLinear(v: f64) f64 {
    const x = v / 255.0;
    return if (x <= 0.04045) x / 12.92 else pow((x + 0.055) / 1.055, 2.4);
}
fn linearToSrgb255(v: f64) u32 {
    const x = if (v <= 0.0031308) 12.92 * v else 1.055 * pow(@max(v, 0), 1.0 / 2.4) - 0.055;
    return clamp255(@floatCast(x * 255.0));
}
fn linearRgbToRgba(r: f64, g: f64, b: f64, alpha: f64) u32 {
    return (linearToSrgb255(r) << 24) | (linearToSrgb255(g) << 16) | (linearToSrgb255(b) << 8) | clamp255(@floatCast(alpha));
}
fn oklabToRgba(lab: [3]f64, alpha: f64) u32 {
    const l_ = lab[0] + 0.3963377774 * lab[1] + 0.2158037573 * lab[2];
    const m_ = lab[0] - 0.1055613458 * lab[1] - 0.0638541728 * lab[2];
    const s_ = lab[0] - 0.0894841775 * lab[1] - 1.2914855480 * lab[2];
    const l = l_ * l_ * l_;
    const m = m_ * m_ * m_;
    const ss = s_ * s_ * s_;
    return linearRgbToRgba(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * ss, -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * ss, -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * ss, alpha);
}
fn rgbaToOklab(color: u32) [3]f64 {
    const r = srgbToLinear(@floatFromInt((color >> 24) & 0xFF));
    const g = srgbToLinear(@floatFromInt((color >> 16) & 0xFF));
    const b = srgbToLinear(@floatFromInt((color >> 8) & 0xFF));
    const l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const ss = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    return .{ 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * ss, 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * ss, 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * ss };
}
fn labF(t: f64) f64 {
    const d: f64 = 6.0 / 29.0;
    return if (t > d) t * t * t else 3 * d * d * (t - 4.0 / 29.0);
}
fn labToRgba(lab: [3]f64, alpha: f64) u32 {
    const fy = (lab[0] + 16.0) / 116.0;
    const fx = fy + lab[1] / 500.0;
    const fz = fy - lab[2] / 200.0;
    const x50 = 0.96422 * labF(fx);
    const y50 = if (lab[0] > 903.3 * 0.008856) fy * fy * fy else lab[0] / 903.3;
    const z50 = 0.82521 * labF(fz);
    const x = 0.9555766 * x50 - 0.0230393 * y50 + 0.0631636 * z50;
    const y = -0.0282895 * x50 + 1.0099416 * y50 + 0.0210077 * z50;
    const z = 0.0122982 * x50 - 0.0204830 * y50 + 1.3299098 * z50;
    return linearRgbToRgba(3.2404542 * x - 1.5371385 * y - 0.4985314 * z, -0.9692660 * x + 1.8760108 * y + 0.0415560 * z, 0.0556434 * x - 0.2040259 * y + 1.0572252 * z, alpha);
}
fn labInvF(t: f64) f64 {
    const d: f64 = 6.0 / 29.0;
    return if (t > d * d * d) cbrt(t) else t / (3 * d * d) + 4.0 / 29.0;
}
fn rgbaToLab(color: u32) [3]f64 {
    const r = srgbToLinear(@floatFromInt((color >> 24) & 0xFF));
    const g = srgbToLinear(@floatFromInt((color >> 16) & 0xFF));
    const b = srgbToLinear(@floatFromInt((color >> 8) & 0xFF));
    const x65 = 0.4124564 * r + 0.3575761 * g + 0.1804375 * b;
    const y65 = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b;
    const z65 = 0.0193339 * r + 0.1191920 * g + 0.9503041 * b;
    const x = 1.0478112 * x65 + 0.0228866 * y65 - 0.0501270 * z65;
    const y = 0.0295424 * x65 + 0.9904844 * y65 - 0.0170491 * z65;
    const z = -0.0092345 * x65 + 0.0150436 * y65 + 0.7521316 * z65;
    const fx = labInvF(x / 0.96422);
    const fy = labInvF(y);
    const fz = labInvF(z / 0.82521);
    return .{ 116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz) };
}
fn hslToRgba(h_in: f64, s_in: f64, l_in: f64, alpha: f64) u32 {
    var h = fmodF(fmodF(h_in, 360.0) + 360.0, 360.0);
    if (h < 0) h += 360;
    const s = clamp01d(s_in);
    const l = clamp01d(l_in);
    const chroma = (1.0 - fabs(2.0 * l - 1.0)) * s;
    const x = chroma * (1.0 - fabs(fmodF(h / 60.0, 2.0) - 1.0));
    var r: f64 = 0;
    var g: f64 = 0;
    var b: f64 = 0;
    if (h < 60) {
        r = chroma;
        g = x;
    } else if (h < 120) {
        r = x;
        g = chroma;
    } else if (h < 180) {
        g = chroma;
        b = x;
    } else if (h < 240) {
        g = x;
        b = chroma;
    } else if (h < 300) {
        r = x;
        b = chroma;
    } else {
        r = chroma;
        b = x;
    }
    const m = l - chroma / 2.0;
    return (clamp255(@floatCast((r + m) * 255)) << 24) | (clamp255(@floatCast((g + m) * 255)) << 16) | (clamp255(@floatCast((b + m) * 255)) << 8) | clamp255(@floatCast(alpha));
}
fn rgbaToHsl(color: u32) [3]f64 {
    const r = @as(f64, @floatFromInt((color >> 24) & 0xFF)) / 255.0;
    const g = @as(f64, @floatFromInt((color >> 16) & 0xFF)) / 255.0;
    const b = @as(f64, @floatFromInt((color >> 8) & 0xFF)) / 255.0;
    const mx = @max(r, @max(g, b));
    const mn = @min(r, @min(g, b));
    const l = (mx + mn) / 2.0;
    if (mx == mn) return .{ 0, 0, l };
    const d = mx - mn;
    const s = if (l > 0.5) d / (2.0 - mx - mn) else d / (mx + mn);
    var h: f64 = 0;
    if (mx == r) h = 60.0 * fmodF((g - b) / d, 6.0) else if (mx == g) h = 60.0 * ((b - r) / d + 2.0) else h = 60.0 * ((r - g) / d + 4.0);
    if (h < 0) h += 360;
    return .{ h, s, l };
}
fn splitColorTokens(inner: [*:0]const u8, tokens: [*][96]u8, max_tokens: usize) usize {
    var count: usize = 0;
    var p: [*]const u8 = inner;
    while (p[0] != 0 and count < max_tokens) {
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ',')) p += 1;
        if (p[0] == 0 or p[0] == ')') break;
        if (p[0] == '/') {
            tokens[count][0] = '/';
            tokens[count][1] = 0;
            count += 1;
            p += 1;
            continue;
        }
        const start = p;
        var depth: i32 = 0;
        while (p[0] != 0) {
            if (p[0] == '(') depth += 1 else if (p[0] == ')') {
                if (depth == 0) break;
                depth -= 1;
            } else if (depth == 0 and (isSpace(p[0]) or p[0] == ',' or p[0] == '/')) break;
            p += 1;
        }
        var n = @intFromPtr(p) - @intFromPtr(start);
        if (n >= 96) n = 95;
        _ = c.memcpy(&tokens[count], start, n);
        tokens[count][n] = 0;
        count += 1;
    }
    return count;
}
fn tokenZ(tokens: [*][96]u8, i: usize) [*:0]const u8 {
    return @ptrCast(&tokens[i]);
}
fn parseScaledToken(tok: [*:0]const u8, percent_scale: f64, out: *f64) bool {
    if (c.strcmp(tok, "none") == 0) {
        out.* = 0;
        return true;
    }
    var end: [*]const u8 = tok;
    const v = parseDouble(tok, &end);
    if (@intFromPtr(end) == @intFromPtr(tok)) return false;
    if (end[0] == '%') {
        out.* = v / 100.0 * percent_scale;
        end += 1;
    } else out.* = v;
    return end[0] == 0;
}
fn parseAngleToken(tok: [*:0]const u8, out: *f64) bool {
    if (c.strcmp(tok, "none") == 0) {
        out.* = 0;
        return true;
    }
    var end: [*]const u8 = tok;
    const v = parseDouble(tok, &end);
    if (@intFromPtr(end) == @intFromPtr(tok)) return false;
    const unit: [*:0]const u8 = @ptrCast(end);
    if (end[0] == 0 or c.strcmp(unit, "deg") == 0) out.* = v else if (c.strcmp(unit, "rad") == 0) out.* = v * 180.0 / 3.141592653589793 else if (c.strcmp(unit, "grad") == 0) out.* = v * 0.9 else if (c.strcmp(unit, "turn") == 0) out.* = v * 360.0 else return false;
    return true;
}
fn parseAlphaToken(tok: [*:0]const u8, out: *f64) bool {
    var v: f64 = 0;
    if (!parseScaledToken(tok, 1.0, &v)) return false;
    out.* = clamp01d(v) * 255.0;
    return true;
}
fn colorSpaceComponents(color: u32, space: c_int) [3]f64 {
    if (space == 1) return rgbaToOklab(color);
    if (space == 2) {
        const lab = rgbaToOklab(color);
        const chroma = sqrt(lab[1] * lab[1] + lab[2] * lab[2]);
        var hue = atan2(lab[2], lab[1]) * 180.0 / 3.141592653589793;
        if (hue < 0) hue += 360;
        return .{ lab[0], chroma, hue };
    }
    if (space == 3) return rgbaToLab(color);
    if (space == 4) {
        const lab = rgbaToLab(color);
        const chroma = sqrt(lab[1] * lab[1] + lab[2] * lab[2]);
        var hue = atan2(lab[2], lab[1]) * 180.0 / 3.141592653589793;
        if (hue < 0) hue += 360;
        return .{ lab[0], chroma, hue };
    }
    if (space == 5) return rgbaToHsl(color);
    if (space == 6) return .{ srgbToLinear(@floatFromInt((color >> 24) & 0xFF)), srgbToLinear(@floatFromInt((color >> 16) & 0xFF)), srgbToLinear(@floatFromInt((color >> 8) & 0xFF)) };
    if (space == 7 or space == 8) {
        const r = srgbToLinear(@floatFromInt((color >> 24) & 0xFF));
        const g = srgbToLinear(@floatFromInt((color >> 16) & 0xFF));
        const b = srgbToLinear(@floatFromInt((color >> 8) & 0xFF));
        if (space == 7) return .{ 0.4124564 * r + 0.3575761 * g + 0.1804375 * b, 0.2126729 * r + 0.7151522 * g + 0.0721750 * b, 0.0193339 * r + 0.1191920 * g + 0.9503041 * b };
        return .{ 1.2249 * r - 0.2247 * g, -0.0421 * r + 1.0419 * g, -0.0197 * r - 0.0786 * g + 1.0983 * b };
    }
    return .{ @floatFromInt((color >> 24) & 0xFF), @floatFromInt((color >> 16) & 0xFF), @floatFromInt((color >> 8) & 0xFF) };
}
fn componentsToRgba(comps: [3]f64, space: c_int, alpha: f64) u32 {
    if (space == 1) return oklabToRgba(comps, alpha);
    if (space == 2) {
        const rad = comps[2] * 3.141592653589793 / 180.0;
        return oklabToRgba(.{ comps[0], comps[1] * cos(rad), comps[1] * sin(rad) }, alpha);
    }
    if (space == 3) return labToRgba(comps, alpha);
    if (space == 4) {
        const rad = comps[2] * 3.141592653589793 / 180.0;
        return labToRgba(.{ comps[0], comps[1] * cos(rad), comps[1] * sin(rad) }, alpha);
    }
    if (space == 5) return hslToRgba(comps[0], comps[1], comps[2], alpha);
    if (space == 6) return linearRgbToRgba(comps[0], comps[1], comps[2], alpha);
    if (space == 7) return linearRgbToRgba(3.2404542 * comps[0] - 1.5371385 * comps[1] - 0.4985314 * comps[2], -0.9692660 * comps[0] + 1.8760108 * comps[1] + 0.0415560 * comps[2], 0.0556434 * comps[0] - 0.2040259 * comps[1] + 1.0572252 * comps[2], alpha);
    if (space == 8) return linearRgbToRgba(0.8225 * comps[0] + 0.1775 * comps[1], 0.0332 * comps[0] + 0.9668 * comps[1], 0.0171 * comps[0] + 0.0724 * comps[1] + 0.9105 * comps[2], alpha);
    return (clamp255(@floatCast(comps[0])) << 24) | (clamp255(@floatCast(comps[1])) << 16) | (clamp255(@floatCast(comps[2])) << 8) | clamp255(@floatCast(alpha));
}
export fn if_css_lerp_color_space(a: u32, b: u32, t_in: f32, space: c_int, hue_method: c_int) callconv(.c) u32 {
    const t = clamp01d(t_in);
    if (t <= 0) return a;
    if (t >= 1) return b;
    const aa: f64 = @floatFromInt(a & 0xFF);
    const ba: f64 = @floatFromInt(b & 0xFF);
    const out_a = aa + (ba - aa) * t;
    if (out_a <= 0.001) return 0;
    var ca = colorSpaceComponents(a, space);
    var cb = colorSpaceComponents(b, space);
    const hue_idx: i32 = if (space == 2 or space == 4) 2 else if (space == 5) 0 else -1;
    if (hue_idx >= 0) {
        const hi: usize = @intCast(hue_idx);
        const chroma_a = if (space == 5) ca[1] else ca[1];
        const chroma_b = if (space == 5) cb[1] else cb[1];
        if (chroma_a < 0.0001 and chroma_b >= 0.0001) ca[hi] = cb[hi];
        if (chroma_b < 0.0001 and chroma_a >= 0.0001) cb[hi] = ca[hi];
        var d = cb[hi] - ca[hi];
        d = fmodF(fmodF(d, 360.0) + 360.0, 360.0);
        if (hue_method == 1) {
            if (d > 0 and d < 180) d -= 360 else if (d == 0) d = 360;
        } else if (hue_method == 2) {
            if (d < 0) d += 360;
        } else if (hue_method == 3) {
            d -= 360;
        } else {
            if (d > 180) d -= 360;
        }
        cb[hi] = ca[hi] + d;
    }
    var out: [3]f64 = undefined;
    for (0..3) |i| {
        const premul = ca[i] * aa / 255.0 + (cb[i] * ba / 255.0 - ca[i] * aa / 255.0) * t;
        out[i] = premul * 255.0 / out_a;
    }
    return componentsToRgba(out, space, out_a);
}
fn parseModernColor(text: [*:0]const u8, out: *u32) bool {
    const names = [_][*:0]const u8{ "oklch(", "oklab(", "lab(", "lch(", "hwb(", "color(", "hsl(", "hsla(" };
    var which: i32 = -1;
    var name_len: usize = 0;
    for (names, 0..) |name, i| {
        if (c.strncmp(text, name, c.strlen(name)) == 0) {
            which = @intCast(i);
            name_len = c.strlen(name);
            break;
        }
    }
    if (which < 0) return false;
    var inner: [*]const u8 = text + name_len;
    while (isSpace(inner[0])) inner += 1;
    var base_comps: ?[3]f64 = null;
    var base_alpha: f64 = 255;
    var color_space_name: [32]u8 = undefined;
    color_space_name[0] = 0;
    if (which == 5) {
        var sp_end: usize = 0;
        while (inner[sp_end] != 0 and !isSpace(inner[sp_end]) and inner[sp_end] != ')') sp_end += 1;
        if (sp_end == 0 or sp_end >= color_space_name.len) return false;
        _ = c.memcpy(&color_space_name, inner, sp_end);
        color_space_name[sp_end] = 0;
        inner += sp_end;
    }
    if (c.strncmp(@ptrCast(inner), "from ", 5) == 0) {
        inner += 5;
        while (isSpace(inner[0])) inner += 1;
        var consumed: usize = 0;
        if (inner[0] == '#') {
            while (inner[consumed] != 0 and !isSpace(inner[consumed])) consumed += 1;
        } else {
            var depth: i32 = 0;
            var saw_paren = false;
            while (inner[consumed] != 0) {
                const ch = inner[consumed];
                if (ch == '(') {
                    depth += 1;
                    saw_paren = true;
                } else if (ch == ')') {
                    depth -= 1;
                    if (depth == 0 and saw_paren) {
                        consumed += 1;
                        break;
                    }
                    if (!saw_paren) break;
                } else if (isSpace(ch) and depth == 0) break;
                consumed += 1;
            }
        }
        if (consumed == 0 or consumed >= 256) return false;
        var base_buf: [256]u8 = undefined;
        _ = c.memcpy(&base_buf, inner, consumed);
        base_buf[consumed] = 0;
        var base: u32 = 0;
        if (!if_css_parse_color(@ptrCast(&base_buf), &base)) return false;
        const space: c_int = if (which == 0) 2 else if (which == 1) 1 else if (which == 2) 3 else if (which == 3) 4 else if (which == 6 or which == 7) 5 else 0;
        base_comps = colorSpaceComponents(base, space);
        if (which == 4) {
            const hsl = rgbaToHsl(base);
            const mx = @max(@as(f64, @floatFromInt((base >> 24) & 0xFF)), @max(@as(f64, @floatFromInt((base >> 16) & 0xFF)), @as(f64, @floatFromInt((base >> 8) & 0xFF)))) / 255.0;
            const mn = @min(@as(f64, @floatFromInt((base >> 24) & 0xFF)), @min(@as(f64, @floatFromInt((base >> 16) & 0xFF)), @as(f64, @floatFromInt((base >> 8) & 0xFF)))) / 255.0;
            base_comps = .{ hsl[0], mn, 1.0 - mx };
        }
        base_alpha = @floatFromInt(base & 0xFF);
        inner += consumed;
    }
    var tokens: [8][96]u8 = undefined;
    const ntok = splitColorTokens(@ptrCast(inner), &tokens, 8);
    if (ntok < 3) return false;
    var alpha: f64 = base_alpha;
    var comp_tokens: [3][*:0]const u8 = .{ tokenZ(&tokens, 0), tokenZ(&tokens, 1), tokenZ(&tokens, 2) };
    if (ntok >= 5 and c.strcmp(tokenZ(&tokens, 3), "/") == 0) {
        const atok = tokenZ(&tokens, 4);
        if (c.strcmp(atok, "alpha") == 0) {
            alpha = base_alpha;
        } else if (!parseAlphaToken(atok, &alpha)) return false;
    } else if (ntok >= 4 and c.strcmp(tokenZ(&tokens, 3), "/") != 0) {
        if (!parseAlphaToken(tokenZ(&tokens, 3), &alpha)) return false;
    }
    const keywords = [_][3][*:0]const u8{
        .{ "l", "c", "h" },
        .{ "l", "a", "b" },
        .{ "l", "a", "b" },
        .{ "l", "c", "h" },
        .{ "h", "w", "b" },
        .{ "r", "g", "b" },
        .{ "h", "s", "l" },
        .{ "h", "s", "l" },
    };
    var vals: [3]f64 = .{ 0, 0, 0 };
    for (0..3) |i| {
        const tok = comp_tokens[i];
        var is_keyword = false;
        if (base_comps) |bc| {
            for (0..3) |k| {
                if (c.strcmp(tok, keywords[@intCast(which)][k]) == 0) {
                    vals[i] = bc[k];
                    is_keyword = true;
                }
            }
        }
        if (is_keyword) continue;
        const ok = switch (which) {
            0 => if (i == 0) parseScaledToken(tok, 1.0, &vals[i]) else if (i == 1) parseScaledToken(tok, 0.4, &vals[i]) else parseAngleToken(tok, &vals[i]),
            1 => if (i == 0) parseScaledToken(tok, 1.0, &vals[i]) else parseScaledToken(tok, 0.4, &vals[i]),
            2 => if (i == 0) parseScaledToken(tok, 100.0, &vals[i]) else parseScaledToken(tok, 125.0, &vals[i]),
            3 => if (i == 0) parseScaledToken(tok, 100.0, &vals[i]) else if (i == 1) parseScaledToken(tok, 150.0, &vals[i]) else parseAngleToken(tok, &vals[i]),
            4 => if (i == 0) parseAngleToken(tok, &vals[i]) else parseScaledToken(tok, 1.0, &vals[i]),
            5 => parseScaledToken(tok, 1.0, &vals[i]),
            6, 7 => if (i == 0) parseAngleToken(tok, &vals[i]) else parseScaledToken(tok, 1.0, &vals[i]),
            else => false,
        };
        if (!ok) return false;
        _ = &comp_tokens;
    }
    switch (which) {
        0 => out.* = componentsToRgba(vals, 2, alpha),
        1 => out.* = componentsToRgba(vals, 1, alpha),
        2 => out.* = componentsToRgba(vals, 3, alpha),
        3 => out.* = componentsToRgba(vals, 4, alpha),
        4 => {
            var w = clamp01d(vals[1]);
            var bl = clamp01d(vals[2]);
            if (w + bl >= 1.0) {
                const gray = w / (w + bl);
                const gv = clamp255(@floatCast(gray * 255));
                out.* = (gv << 24) | (gv << 16) | (gv << 8) | clamp255(@floatCast(alpha));
            } else {
                const pure = hslToRgba(vals[0], 1.0, 0.5, 255);
                const factor = 1.0 - w - bl;
                const r = @as(f64, @floatFromInt((pure >> 24) & 0xFF)) * factor + w * 255.0;
                const g = @as(f64, @floatFromInt((pure >> 16) & 0xFF)) * factor + w * 255.0;
                const b = @as(f64, @floatFromInt((pure >> 8) & 0xFF)) * factor + w * 255.0;
                _ = &bl;
                _ = &w;
                out.* = (clamp255(@floatCast(r)) << 24) | (clamp255(@floatCast(g)) << 16) | (clamp255(@floatCast(b)) << 8) | clamp255(@floatCast(alpha));
            }
        },
        5 => {
            const space_name: [*:0]const u8 = @ptrCast(&color_space_name);
            if (c.strcmp(space_name, "srgb") == 0) {
                out.* = (clamp255(@floatCast(vals[0] * 255)) << 24) | (clamp255(@floatCast(vals[1] * 255)) << 16) | (clamp255(@floatCast(vals[2] * 255)) << 8) | clamp255(@floatCast(alpha));
            } else if (c.strcmp(space_name, "srgb-linear") == 0) {
                out.* = linearRgbToRgba(vals[0], vals[1], vals[2], alpha);
            } else if (c.strcmp(space_name, "display-p3") == 0) {
                const r = vals[0];
                const g = vals[1];
                const b = vals[2];
                const rl = if (r <= 0.04045) r / 12.92 else pow((r + 0.055) / 1.055, 2.4);
                const gl = if (g <= 0.04045) g / 12.92 else pow((g + 0.055) / 1.055, 2.4);
                const bl2 = if (b <= 0.04045) b / 12.92 else pow((b + 0.055) / 1.055, 2.4);
                const x = 0.48657095 * rl + 0.26566769 * gl + 0.19821729 * bl2;
                const y = 0.22897456 * rl + 0.69173852 * gl + 0.07928691 * bl2;
                const z = 0.04511338 * gl + 1.04394437 * bl2;
                out.* = linearRgbToRgba(3.2404542 * x - 1.5371385 * y - 0.4985314 * z, -0.9692660 * x + 1.8760108 * y + 0.0415560 * z, 0.0556434 * x - 0.2040259 * y + 1.0572252 * z, alpha);
            } else if (c.strcmp(space_name, "rec2020") == 0) {
                const conv = struct {
                    fn f(v: f64) f64 {
                        const a: f64 = 1.09929682680944;
                        const b: f64 = 0.018053968510807;
                        const av = fabs(v);
                        const r = if (av < b * 4.5) av / 4.5 else pow((av + a - 1) / a, 1.0 / 0.45);
                        return if (v < 0) -r else r;
                    }
                }.f;
                const rl = conv(vals[0]);
                const gl = conv(vals[1]);
                const bl2 = conv(vals[2]);
                const x = 0.63695805 * rl + 0.14461690 * gl + 0.16888098 * bl2;
                const y = 0.26270021 * rl + 0.67799807 * gl + 0.05930172 * bl2;
                const z = 0.02807269 * gl + 1.06098506 * bl2;
                out.* = linearRgbToRgba(3.2404542 * x - 1.5371385 * y - 0.4985314 * z, -0.9692660 * x + 1.8760108 * y + 0.0415560 * z, 0.0556434 * x - 0.2040259 * y + 1.0572252 * z, alpha);
            } else if (c.strcmp(space_name, "xyz") == 0 or c.strcmp(space_name, "xyz-d65") == 0) {
                out.* = linearRgbToRgba(3.2404542 * vals[0] - 1.5371385 * vals[1] - 0.4985314 * vals[2], -0.9692660 * vals[0] + 1.8760108 * vals[1] + 0.0415560 * vals[2], 0.0556434 * vals[0] - 0.2040259 * vals[1] + 1.0572252 * vals[2], alpha);
            } else if (c.strcmp(space_name, "xyz-d50") == 0) {
                const x = 0.9555766 * vals[0] - 0.0230393 * vals[1] + 0.0631636 * vals[2];
                const y = -0.0282895 * vals[0] + 1.0099416 * vals[1] + 0.0210077 * vals[2];
                const z = 0.0122982 * vals[0] - 0.0204830 * vals[1] + 1.3299098 * vals[2];
                out.* = linearRgbToRgba(3.2404542 * x - 1.5371385 * y - 0.4985314 * z, -0.9692660 * x + 1.8760108 * y + 0.0415560 * z, 0.0556434 * x - 0.2040259 * y + 1.0572252 * z, alpha);
            } else if (c.strcmp(space_name, "a98-rgb") == 0) {
                const rl = pow(@max(vals[0], 0), 2.2);
                const gl = pow(@max(vals[1], 0), 2.2);
                const bl2 = pow(@max(vals[2], 0), 2.2);
                const x = 0.57666904 * rl + 0.18555824 * gl + 0.18822865 * bl2;
                const y = 0.29734498 * rl + 0.62736357 * gl + 0.07529146 * bl2;
                const z = 0.02703136 * rl + 0.07068885 * gl + 0.99133754 * bl2;
                out.* = linearRgbToRgba(3.2404542 * x - 1.5371385 * y - 0.4985314 * z, -0.9692660 * x + 1.8760108 * y + 0.0415560 * z, 0.0556434 * x - 0.2040259 * y + 1.0572252 * z, alpha);
            } else if (c.strcmp(space_name, "prophoto-rgb") == 0) {
                const conv = struct {
                    fn f(v: f64) f64 {
                        return if (v < 0.031248) v / 16.0 else pow(v, 1.8);
                    }
                }.f;
                const rl = conv(vals[0]);
                const gl = conv(vals[1]);
                const bl2 = conv(vals[2]);
                const x50 = 0.7976749 * rl + 0.1351917 * gl + 0.0313534 * bl2;
                const y50 = 0.2880402 * rl + 0.7118741 * gl + 0.0000857 * bl2;
                const z50 = 0.8251651 * bl2;
                const x = 0.9555766 * x50 - 0.0230393 * y50 + 0.0631636 * z50;
                const y = -0.0282895 * x50 + 1.0099416 * y50 + 0.0210077 * z50;
                const z = 0.0122982 * x50 - 0.0204830 * y50 + 1.3299098 * z50;
                out.* = linearRgbToRgba(3.2404542 * x - 1.5371385 * y - 0.4985314 * z, -0.9692660 * x + 1.8760108 * y + 0.0415560 * z, 0.0556434 * x - 0.2040259 * y + 1.0572252 * z, alpha);
            } else return false;
        },
        6, 7 => out.* = hslToRgba(vals[0], vals[1], vals[2], alpha),
        else => return false,
    }
    return true;
}
export fn if_css_parse_color(s_in: ?[*:0]const u8, out_rgba: ?*u32) callconv(.c) bool {
    var s = s_in orelse return false;
    const out = out_rgba orelse return false;
    while (isSpace(s[0])) s += 1;
    var n = c.strlen(s);
    while (n != 0 and isSpace(s[n - 1])) n -= 1;
    if (n == 0) return false;
    var buf: [512]u8 = undefined;
    if (n >= buf.len) return false;
    _ = c.memcpy(&buf, s, n);
    buf[n] = 0;
    for (0..n) |i| buf[i] = lowerCh(buf[i]);
    const text: [*:0]const u8 = @ptrCast(&buf);
    if (c.strcmp(text, "transparent") == 0) {
        out.* = 0;
        return true;
    }
    for (named_colors) |nc| {
        if (nc.name.len == n and c.memcmp(&buf, nc.name.ptr, n) == 0) {
            out.* = (nc.rgb << 8) | 0xFF;
            return true;
        }
    }
    if (buf[0] == '#') {
        const hn = n - 1;
        for (1..n) |i| if (!isXdigit(buf[i])) return false;
        var v: u64 = 0;
        for (1..n) |i| {
            const ch = buf[i];
            const d: u64 = if (isDigit(ch)) ch - '0' else if (ch >= 'a' and ch <= 'f') ch - 'a' + 10 else ch - 'A' + 10;
            v = v * 16 + d;
        }
        if (hn == 3) {
            const r: u32 = @intCast((v >> 8) & 0xF);
            const g: u32 = @intCast((v >> 4) & 0xF);
            const b: u32 = @intCast(v & 0xF);
            out.* = ((r * 17) << 24) | ((g * 17) << 16) | ((b * 17) << 8) | 0xFF;
            return true;
        }
        if (hn == 4) {
            const r: u32 = @intCast((v >> 12) & 0xF);
            const g: u32 = @intCast((v >> 8) & 0xF);
            const b: u32 = @intCast((v >> 4) & 0xF);
            const a: u32 = @intCast(v & 0xF);
            out.* = ((r * 17) << 24) | ((g * 17) << 16) | ((b * 17) << 8) | (a * 17);
            return true;
        }
        if (hn == 6) {
            out.* = (@as(u32, @intCast(v)) << 8) | 0xFF;
            return true;
        }
        if (hn == 8) {
            out.* = @intCast(v);
            return true;
        }
        return false;
    }
    if (c.strcmp(text, "canvas") == 0 or c.strcmp(text, "buttonface") == 0 or c.strcmp(text, "field") == 0) {
        out.* = 0xFFFFFFFF;
        return true;
    }
    if (c.strcmp(text, "canvastext") == 0 or c.strcmp(text, "buttontext") == 0 or c.strcmp(text, "fieldtext") == 0) {
        out.* = 0x000000FF;
        return true;
    }
    if (c.strcmp(text, "linktext") == 0) {
        out.* = 0x0000EEFF;
        return true;
    }
    if (c.strcmp(text, "graytext") == 0 or c.strcmp(text, "greytext") == 0) {
        out.* = 0x808080FF;
        return true;
    }
    if (c.strcmp(text, "highlight") == 0 or c.strcmp(text, "selecteditem") == 0 or c.strcmp(text, "accentcolor") == 0) {
        out.* = 0x0066CCFF;
        return true;
    }
    if (c.strcmp(text, "highlighttext") == 0 or c.strcmp(text, "selecteditemtext") == 0) {
        out.* = 0xFFFFFFFF;
        return true;
    }
    if (c.strncmp(text, "light-dark(", 11) == 0) {
        if (g_dark_scheme) {
            var parts2: [2][256]u8 = undefined;
            const np2 = splitTopCommas(text + 11, &parts2, 2);
            if (np2 >= 2) {
                const second = partZ2(&parts2, 1);
                const slen = c.strlen(second);
                if (slen > 0 and second[slen - 1] == ')') @constCast(second)[slen - 1] = 0;
                return if_css_parse_color(second, out);
            }
        }
        var parts: [2][256]u8 = undefined;
        const np = splitTopCommas(text + 11, &parts, 2);
        if (np >= 1) return if_css_parse_color(partZ2(&parts, 0), out);
        return false;
    }
    if (c.strncmp(text, "color-mix(", 10) == 0) {
        var parts: [4][256]u8 = undefined;
        const np = splitTopCommas(text + 10, &parts, 4);
        if (np < 3) return false;
        var colors: [2]u32 = .{ 0, 0 };
        var weights: [2]f32 = .{ -1, -1 };
        for (0..2) |ci| {
            var part = partZ2(&parts, ci + 1);
            while (isSpace(part[0])) part += 1;
            var plen = c.strlen(part);
            while (plen != 0 and isSpace(part[plen - 1])) plen -= 1;
            if (plen != 0 and part[plen - 1] == '%') {
                var start = plen - 1;
                while (start != 0 and !isSpace(part[start - 1])) start -= 1;
                var endp: [*]const u8 = part + start;
                const w = parseDouble(part + start, &endp);
                if (@intFromPtr(endp) != @intFromPtr(part + start)) {
                    weights[ci] = @floatCast(w);
                    var trimmed: [256]u8 = undefined;
                    var tn = start;
                    while (tn != 0 and isSpace(part[tn - 1])) tn -= 1;
                    if (tn >= trimmed.len) return false;
                    _ = c.memcpy(&trimmed, part, tn);
                    trimmed[tn] = 0;
                    if (!if_css_parse_color(@ptrCast(&trimmed), &colors[ci])) return false;
                    continue;
                }
            }
            if (!if_css_parse_color(part, &colors[ci])) return false;
        }
        if (weights[0] < 0 and weights[1] < 0) {
            weights[0] = 50;
            weights[1] = 50;
        } else if (weights[0] < 0) weights[0] = 100 - weights[1] else if (weights[1] < 0) weights[1] = 100 - weights[0];
        if (!(weights[0] >= 0) or !(weights[1] >= 0) or weights[0] > 1000000 or weights[1] > 1000000) return false;
        const total = weights[0] + weights[1];
        if (total <= 0) return false;
        var alpha_scale: f32 = 1;
        if (total < 100) alpha_scale = total / 100.0;
        const w0: f64 = weights[0] / total;
        const w1: f64 = weights[1] / total;
        const method = partZ2(&parts, 0);
        var space: c_int = 0;
        if (containsStr(method, "oklch")) space = 2 else if (containsStr(method, "oklab")) space = 1 else if (containsStr(method, "display-p3")) space = 8 else if (containsStr(method, "xyz")) space = 7 else if (containsStr(method, "lch")) space = 4 else if (containsStr(method, "lab")) space = 3 else if (containsStr(method, "hsl")) space = 5 else if (containsStr(method, "srgb-linear")) space = 6;
        var comps0 = colorSpaceComponents(colors[0], space);
        var comps1 = colorSpaceComponents(colors[1], space);
        const hue_index: i32 = if (space == 2 or space == 4) 2 else if (space == 5) 0 else -1;
        if (hue_index >= 0) {
            const hi: usize = @intCast(hue_index);
            var diff = comps1[hi] - comps0[hi];
            if (containsStr(method, "longer")) {
                if (diff > 0 and diff < 180) diff -= 360 else if (diff < 0 and diff > -180) diff += 360;
            } else if (containsStr(method, "increasing")) {
                diff = fmodF(fmodF(diff, 360.0) + 360.0, 360.0);
            } else if (containsStr(method, "decreasing")) {
                diff = -fmodF(fmodF(-diff, 360.0) + 360.0, 360.0);
            } else {
                diff = fmodF(fmodF(diff + 180.0, 360.0) + 360.0, 360.0) - 180.0;
            }
            if (diff != diff) diff = 0;
            comps1[hi] = comps0[hi] + diff;
        }
        const a0 = @as(f64, @floatFromInt(colors[0] & 0xFF)) / 255.0;
        const a1 = @as(f64, @floatFromInt(colors[1] & 0xFF)) / 255.0;
        const out_a = (a0 * w0 + a1 * w1) * alpha_scale;
        var mixed: [3]f64 = .{ 0, 0, 0 };
        for (0..3) |ch| {
            const premul = comps0[ch] * a0 * w0 + comps1[ch] * a1 * w1;
            mixed[ch] = if (out_a > 0.001) premul / (out_a / alpha_scale) else 0;
        }
        _ = &comps0;
        out.* = componentsToRgba(mixed, space, out_a * 255.0);
        return true;
    }
    if (parseModernColor(text, out)) return true;
    if ((c.strncmp(text, "rgb(from ", 9) == 0 or c.strncmp(text, "rgba(from ", 10) == 0)) {
        var rest: [*]const u8 = text + (if (text[3] == '(') @as(usize, 9) else @as(usize, 10));
        while (isSpace(rest[0])) rest += 1;
        var base: u32 = 0;
        var consumed: usize = 0;
        if (rest[0] == '#') {
            while (rest[consumed] != 0 and !isSpace(rest[consumed])) consumed += 1;
        } else if (c.strncmp(@ptrCast(rest), "rgb(", 4) == 0 or c.strncmp(@ptrCast(rest), "rgba(", 5) == 0 or c.strncmp(@ptrCast(rest), "hsl(", 4) == 0 or c.strncmp(@ptrCast(rest), "hsla(", 5) == 0) {
            var depth: i32 = 0;
            while (rest[consumed] != 0) {
                if (rest[consumed] == '(') depth += 1 else if (rest[consumed] == ')') {
                    depth -= 1;
                    if (depth == 0) {
                        consumed += 1;
                        break;
                    }
                }
                consumed += 1;
            }
        } else {
            while (rest[consumed] != 0 and !isSpace(rest[consumed])) consumed += 1;
        }
        if (consumed == 0 or consumed >= 256) return false;
        var base_buf: [256]u8 = undefined;
        _ = c.memcpy(&base_buf, rest, consumed);
        base_buf[consumed] = 0;
        if (!if_css_parse_color(@ptrCast(&base_buf), &base)) return false;
        rest += consumed;
        var channels: [3]f32 = .{ @floatFromInt((base >> 24) & 0xFF), @floatFromInt((base >> 16) & 0xFF), @floatFromInt((base >> 8) & 0xFF) };
        var alpha: f32 = @floatFromInt(base & 0xFF);
        for (0..3) |ch| {
            while (isSpace(rest[0]) or rest[0] == ',') rest += 1;
            if (rest[0] == 'r' or rest[0] == 'g' or rest[0] == 'b') {
                const idx: usize = if (rest[0] == 'r') 0 else if (rest[0] == 'g') 1 else 2;
                channels[ch] = channels[idx];
                rest += 1;
            } else {
                var comp: f32 = 0;
                if (!parseComponent(&rest, &comp)) return false;
                channels[ch] = comp;
            }
        }
        while (isSpace(rest[0]) or rest[0] == ',') rest += 1;
        if (rest[0] == '/') {
            rest += 1;
            while (isSpace(rest[0])) rest += 1;
            if (rest[0] == 'a' and rest[1] == 'l') {
                rest += 5;
            } else {
                var endp: [*]const u8 = rest;
                const av = parseDouble(@ptrCast(rest), &endp);
                if (@intFromPtr(endp) != @intFromPtr(rest)) {
                    rest = endp;
                    alpha = @floatCast(if (rest[0] == '%') av * 255.0 / 100.0 else if (av <= 1.0) av * 255.0 else av);
                }
            }
        }
        out.* = (clamp255(channels[0]) << 24) | (clamp255(channels[1]) << 16) | (clamp255(channels[2]) << 8) | clamp255(alpha);
        return true;
    }
    if (c.strncmp(text, "rgb(", 4) == 0 or c.strncmp(text, "rgba(", 5) == 0) {
        const paren = findChar(text, '(') orelse return false;
        var p: [*]const u8 = paren + 1;
        var r: f32 = 0;
        var g: f32 = 0;
        var b: f32 = 0;
        var a: f32 = 255;
        if (!parseComponent(&p, &r) or !parseComponent(&p, &g) or !parseComponent(&p, &b)) return false;
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ',')) p += 1;
        if (p[0] == '/') p += 1;
        if (p[0] != 0 and p[0] != ')') {
            var end: [*]const u8 = p;
            const av = parseDouble(@ptrCast(p), &end);
            if (@intFromPtr(end) == @intFromPtr(p)) return false;
            p = end;
            if (p[0] == '%') a = @floatCast(av * 255.0 / 100.0) else a = @floatCast(if (av <= 1.0) av * 255.0 else av);
        }
        out.* = (clamp255(r) << 24) | (clamp255(g) << 16) | (clamp255(b) << 8) | clamp255(a);
        return true;
    }
    if (c.strncmp(text, "hsl(", 4) == 0 or c.strncmp(text, "hsla(", 5) == 0) {
        const paren = findChar(text, '(') orelse return false;
        var p: [*]const u8 = paren + 1;
        var end: [*]const u8 = p;
        const h = parseDouble(@ptrCast(p), &end);
        if (@intFromPtr(end) == @intFromPtr(p)) return false;
        p = end;
        var sat: f32 = 0;
        var lig: f32 = 0;
        if (!parseComponent(&p, &sat) or !parseComponent(&p, &lig)) return false;
        var a: f32 = 255;
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ',')) p += 1;
        if (p[0] == '/') p += 1;
        while (p[0] != 0 and isSpace(p[0])) p += 1;
        if (p[0] != 0 and p[0] != ')') {
            const av = parseDouble(@ptrCast(p), &end);
            if (@intFromPtr(end) != @intFromPtr(p)) {
                p = end;
                a = @floatCast(if (p[0] == '%') av * 255.0 / 100.0 else if (av <= 1.0) av * 255.0 else av);
            }
        }
        const sfrac = @as(f64, sat) / 255.0;
        const lfrac = @as(f64, lig) / 255.0;
        const chroma = (1.0 - @abs(2.0 * lfrac - 1.0)) * sfrac;
        const hh = fmodF(fmodF(h, 360.0) + 360.0, 360.0) / 60.0;
        const x = chroma * (1.0 - @abs(fmodF(hh, 2.0) - 1.0));
        var r1: f64 = 0;
        var g1: f64 = 0;
        var b1: f64 = 0;
        if (hh < 1) {
            r1 = chroma;
            g1 = x;
        } else if (hh < 2) {
            r1 = x;
            g1 = chroma;
        } else if (hh < 3) {
            g1 = chroma;
            b1 = x;
        } else if (hh < 4) {
            g1 = x;
            b1 = chroma;
        } else if (hh < 5) {
            r1 = x;
            b1 = chroma;
        } else {
            r1 = chroma;
            b1 = x;
        }
        const m = lfrac - chroma / 2.0;
        out.* = (clamp255(@floatCast((r1 + m) * 255)) << 24) | (clamp255(@floatCast((g1 + m) * 255)) << 16) | (clamp255(@floatCast((b1 + m) * 255)) << 8) | clamp255(a);
        return true;
    }
    return false;
}
const Compound = struct { items: ?[*]Simple = null, len: usize = 0, cap: usize = 0 };
const Simple = struct {
    kind: c_int = 0,
    name: ?[*:0]u8 = null,
    value: ?[*:0]u8 = null,
    op: u8 = 0,
    nth_a: i32 = 0,
    nth_b: i32 = 0,
    sub: ?*Compound = null,
    subs: ?[*]Compound = null,
    sub_len: usize = 0,
    sub_sels: ?[*]Selector = null,
    sub_sel_len: usize = 0,
    ci: bool = false,
};
const Selector = struct {
    compounds: ?[*]Compound = null,
    combinators: ?[*]u8 = null,
    lead_comb: u8 = ' ',
    len: usize = 0,
    cap: usize = 0,
    spec_a: i32 = 0,
    spec_b: i32 = 0,
    spec_c: i32 = 0,
};
const Decl = struct { prop: ?[*:0]const u8 = null, value: ?[*:0]const u8 = null, important: bool = false };
const MediaAlt = struct {
    min_w: f32 = 0,
    max_w: f32 = -1,
    min_h: f32 = 0,
    max_h: f32 = -1,
    min_aspect: f32 = 0,
    max_aspect: f32 = -1,
    orientation: i8 = -1,
    media_type: i8 = 0,
    never: bool = false,
    negate: bool = false,
};
const RegisteredProp = struct { name: ?[*:0]u8 = null, initial: ?[*:0]u8 = null, inherits: bool = true };
const LayerKey = struct { key: [48]i32 = @splat(0), extra: [208]i32 = @splat(0), depth: u16 = 0, seq: i32 = -1, parent: i32 = -1, rank: i32 = 0, sheet: usize = 0 };
const Rule = struct {
    sels: ?[*]Selector = null,
    nsel: usize = 0,
    decls: ?[*]Decl = null,
    ndecl: usize = 0,
    order: i32 = 0,
    min_w: f32 = 0,
    max_w: f32 = -1,
    min_h: f32 = 0,
    max_h: f32 = -1,
    media_never: bool = false,
    layer: LayerKey = .{},
    layer_path: ?[*:0]u8 = null,
    alts: ?[*]MediaAlt = null,
    nalt: usize = 0,
    cont_queries: ?[*:0]u8 = null,
    scope_limit: ?[*:0]u8 = null,
    scope_root: ?[*:0]u8 = null,
    shadow_id: i32 = 0,
};
const Stylesheet = struct {
    rules: ?[*]Rule = null,
    len: usize = 0,
    cap: usize = 0,
    layer_names: ?[*]?[*:0]u8 = null,
    layer_keys: ?[*]LayerKey = null,
    layer_child_counts: ?[*]i32 = null,
    layer_top_count: i32 = 0,
    layer_hash: ?[*]i32 = null,
    layer_hash_cap: usize = 0,
    layer_hash_dirty: bool = false,
    nlayer: usize = 0,
    layer_cap: usize = 0,
    props: ?[*]RegisteredProp = null,
    nprop: usize = 0,
    prop_cap: usize = 0,
    cached_index: ?*RuleIndex = null,
    cached_fp: u64 = 0,
    fp_valid: bool = false,
    sibling_sensitive: bool = true,
    sibling_prev: bool = true,
    sibling_next: bool = true,
    sibling_pos: bool = true,
    sibling_pos_deep: bool = true,
    flags_valid: bool = false,
    cont_dependent: i8 = -1,
    reg_counter: ?[*]NamedTextEntry = null,
    reg_counter_len: usize = 0,
    reg_counter_cap: usize = 0,
    reg_try: ?[*]NamedTextEntry = null,
    reg_try_len: usize = 0,
    reg_try_cap: usize = 0,
};
fn sheetRegList(sheet: *Stylesheet, kind: c_int) struct { entries: *?[*]NamedTextEntry, len: *usize, cap: *usize } {
    if (kind == 0) return .{ .entries = &sheet.reg_counter, .len = &sheet.reg_counter_len, .cap = &sheet.reg_counter_cap };
    return .{ .entries = &sheet.reg_try, .len = &sheet.reg_try_len, .cap = &sheet.reg_try_cap };
}
fn sheetRegStore(sheet: *Stylesheet, kind: c_int, name: [*:0]const u8, text: ?[*:0]const u8) void {
    const list = sheetRegList(sheet, kind);
    var i: usize = 0;
    while (i < list.len.*) {
        const entries = list.entries.* orelse break;
        if (entries[i].name != null and c.strcmp(entries[i].name.?, name) == 0) {
            if (text) |t| {
                const dup = xstrdup(t) orelse return;
                c.free(@ptrCast(entries[i].text));
                entries[i].text = dup;
                g_named_text_seq += 1;
                entries[i].seq = g_named_text_seq;
            } else {
                c.free(@ptrCast(entries[i].name));
                c.free(@ptrCast(entries[i].text));
                var j = i + 1;
                while (j < list.len.*) : (j += 1) entries[j - 1] = entries[j];
                list.len.* -= 1;
            }
            return;
        }
        i += 1;
    }
    const t = text orelse return;
    const snap_cap: usize = if (kind == 0) 1024 else 512;
    if (list.len.* >= snap_cap) {
        const entries0 = list.entries.* orelse return;
        var oldest: usize = 0;
        for (1..list.len.*) |oi| {
            if (entries0[oi].seq < entries0[oldest].seq) oldest = oi;
        }
        c.free(@ptrCast(entries0[oldest].name));
        c.free(@ptrCast(entries0[oldest].text));
        var j = oldest + 1;
        while (j < list.len.*) : (j += 1) entries0[j - 1] = entries0[j];
        list.len.* -= 1;
    }
    if (list.len.* == list.cap.*) {
        const ncap = if (list.cap.* != 0) list.cap.* * 2 else 8;
        const raw = c.realloc(@ptrCast(list.entries.*), ncap * @sizeOf(NamedTextEntry)) orelse return;
        list.entries.* = @ptrCast(@alignCast(raw));
        list.cap.* = ncap;
    }
    const entries = list.entries.* orelse return;
    const name_dup = xstrdup(name) orelse return;
    const text_dup = xstrdup(t) orelse {
        c.free(@ptrCast(name_dup));
        return;
    };
    g_named_text_seq += 1;
    entries[list.len.*] = .{ .name = name_dup, .text = text_dup, .owner = @intFromPtr(sheet), .seq = g_named_text_seq };
    list.len.* += 1;
}
fn sheetRegReregister(sheet: *Stylesheet) void {
    namedTextForgetOwner(&g_counter_styles, @intFromPtr(sheet));
    namedTextForgetOwner(&g_position_tries, @intFromPtr(sheet));
    if (sheet.reg_counter) |entries| for (0..sheet.reg_counter_len) |i| {
        if (entries[i].name != null and entries[i].text != null) entries[i].seq = namedTextRegisterSeq(&g_counter_styles, @intFromPtr(sheet), entries[i].name.?, entries[i].text.?, entries[i].seq);
    };
    if (sheet.reg_try) |entries| for (0..sheet.reg_try_len) |i| {
        if (entries[i].name != null and entries[i].text != null) entries[i].seq = namedTextRegisterSeq(&g_position_tries, @intFromPtr(sheet), entries[i].name.?, entries[i].text.?, entries[i].seq);
    };
}
const SiblingFlags = struct { prev: bool = false, next: bool = false, pos: bool = false, pos_deep: bool = false };
fn compoundSiblingFlags(comp: *const Compound, depth: usize, flags: *SiblingFlags) void {
    if (depth > 32) {
        flags.prev = true;
        flags.next = true;
        flags.pos = true;
        flags.pos_deep = true;
        return;
    }
    const items = comp.items orelse return;
    for (0..comp.len) |i| {
        const it = &items[i];
        if (it.name) |name| {
            if (c.strcmp(name, "has") == 0) {
                flags.prev = true;
                flags.next = true;
            }
            const pos_names = [_][*:0]const u8{ "first-child", "last-child", "only-child", "first-of-type", "last-of-type", "only-of-type", "nth-child", "nth-last-child", "nth-of-type", "nth-last-of-type", "nth-col", "nth-last-col" };
            for (pos_names) |pn| {
                if (c.strcmp(name, pn) == 0) {
                    flags.pos = true;
                    if (it.sub_sels != null and it.sub_sel_len > 0) flags.pos_deep = true;
                }
            }
        }
        if (it.sub) |sub| compoundSiblingFlags(sub, depth + 1, flags);
        if (it.subs) |subs| for (0..it.sub_len) |j| compoundSiblingFlags(&subs[j], depth + 1, flags);
        if (it.sub_sels) |ss| for (0..it.sub_sel_len) |j| selectorSiblingFlags(&ss[j], depth + 1, flags);
    }
}
fn selectorSiblingFlags(sel: *const Selector, depth: usize, flags: *SiblingFlags) void {
    if (sel.combinators) |cb| for (0..sel.len) |i| {
        if (cb[i] == '+' or cb[i] == '~') flags.prev = true;
    };
    if (sel.compounds) |comps| for (0..sel.len) |i| compoundSiblingFlags(&comps[i], depth, flags);
}
fn sheetSiblingFlags(sheet: ?*Stylesheet) SiblingFlags {
    const sh = sheet orelse return .{};
    if (sh.flags_valid) return .{ .prev = sh.sibling_prev, .next = sh.sibling_next, .pos = sh.sibling_pos, .pos_deep = sh.sibling_pos_deep };
    var flags = SiblingFlags{};
    if (sh.rules) |rules| {
        for (0..sh.len) |ri| {
            if (rules[ri].sels) |sels| for (0..rules[ri].nsel) |si| {
                selectorSiblingFlags(&sels[si], 0, &flags);
            };
            if (flags.prev and flags.next and flags.pos) break;
        }
    }
    sh.sibling_prev = flags.prev;
    sh.sibling_next = flags.next;
    sh.sibling_pos = flags.pos;
    sh.sibling_pos_deep = flags.pos_deep;
    sh.sibling_sensitive = flags.prev or flags.next or flags.pos;
    sh.flags_valid = true;
    return flags;
}
fn cloneAlts(alts: ?[*]MediaAlt, n: usize) ?[*]MediaAlt {
    const src = alts orelse return null;
    if (n == 0) return null;
    const raw = c.malloc(n * @sizeOf(MediaAlt)) orelse return null;
    const dst: [*]MediaAlt = @ptrCast(@alignCast(raw));
    _ = c.memcpy(dst, src, n * @sizeOf(MediaAlt));
    return dst;
}
fn cloneRuleTemplate(tmpl: Rule) Rule {
    var out = tmpl;
    out.sels = null;
    out.nsel = 0;
    out.decls = null;
    out.ndecl = 0;
    out.alts = cloneAlts(tmpl.alts, tmpl.nalt);
    if (out.alts == null) out.nalt = 0;
    out.cont_queries = if (tmpl.cont_queries) |q| xstrdup(q) else null;
    out.scope_limit = if (tmpl.scope_limit) |q| xstrdup(q) else null;
    out.scope_root = if (tmpl.scope_root) |q| xstrdup(q) else null;
    out.layer_path = if (tmpl.layer_path) |q| xstrdup(q) else null;
    return out;
}
fn freeRuleTemplate(rule: *Rule) void {
    c.free(@ptrCast(rule.alts));
    c.free(@ptrCast(rule.cont_queries));
    c.free(@ptrCast(rule.scope_limit));
    c.free(@ptrCast(rule.scope_root));
    c.free(@ptrCast(rule.layer_path));
    rule.alts = null;
    rule.nalt = 0;
    rule.cont_queries = null;
    rule.scope_limit = null;
    rule.scope_root = null;
    rule.layer_path = null;
}
fn simpleFree(it: *Simple) void {
    c.free(@ptrCast(it.name));
    c.free(@ptrCast(it.value));
    if (it.sub) |sub| {
        compoundFree(sub);
        c.free(sub);
    }
    if (it.subs) |subs| {
        for (0..it.sub_len) |j| compoundFree(&subs[j]);
        c.free(@ptrCast(subs));
    }
    if (it.sub_sels) |sub_sels| {
        for (0..it.sub_sel_len) |j| selectorFree(&sub_sels[j]);
        c.free(@ptrCast(sub_sels));
    }
    it.* = .{};
}
fn compoundFree(comp: *Compound) void {
    if (comp.items) |items| {
        for (0..comp.len) |i| simpleFree(&items[i]);
        c.free(@ptrCast(items));
    }
    comp.items = null;
    comp.len = 0;
    comp.cap = 0;
}
fn selectorFree(sel: *Selector) void {
    if (sel.compounds) |comps| {
        for (0..sel.len) |i| compoundFree(&comps[i]);
        c.free(@ptrCast(comps));
    }
    c.free(@ptrCast(sel.combinators));
    sel.* = .{};
}
fn compoundPush(comp: *Compound, it_in: Simple) bool {
    var it = it_in;
    if (comp.len >= 4096) {
        simpleFree(&it);
        return false;
    }
    if (comp.len == comp.cap) {
        const ncap = if (comp.cap != 0) comp.cap * 2 else 4;
        const raw = c.realloc(@ptrCast(comp.items), ncap * @sizeOf(Simple)) orelse {
            simpleFree(&it);
            return false;
        };
        comp.items = @ptrCast(@alignCast(raw));
        comp.cap = ncap;
    }
    const items = comp.items orelse {
        simpleFree(&it);
        return false;
    };
    items[comp.len] = it;
    comp.len += 1;
    return true;
}
fn isIdentChar(ch: u8) bool {
    return isAlnum(ch) or ch == '-' or ch == '_' or ch >= 128;
}
fn appendUtf8(b: *abi.Buf, cp_in: u32) void {
    var cp = cp_in;
    if (cp == 0 or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
    if (cp < 0x80) {
        _ = if_buf_append_char(b, @intCast(cp));
    } else if (cp < 0x800) {
        _ = if_buf_append_char(b, @intCast(0xC0 | (cp >> 6)));
        _ = if_buf_append_char(b, @intCast(0x80 | (cp & 0x3F)));
    } else if (cp < 0x10000) {
        _ = if_buf_append_char(b, @intCast(0xE0 | (cp >> 12)));
        _ = if_buf_append_char(b, @intCast(0x80 | ((cp >> 6) & 0x3F)));
        _ = if_buf_append_char(b, @intCast(0x80 | (cp & 0x3F)));
    } else {
        _ = if_buf_append_char(b, @intCast(0xF0 | (cp >> 18)));
        _ = if_buf_append_char(b, @intCast(0x80 | ((cp >> 12) & 0x3F)));
        _ = if_buf_append_char(b, @intCast(0x80 | ((cp >> 6) & 0x3F)));
        _ = if_buf_append_char(b, @intCast(0x80 | (cp & 0x3F)));
    }
}
fn parseIdent(pp: *[*]const u8) ?[*:0]u8 {
    var p = pp.*;
    var b: abi.Buf = undefined;
    if_buf_init(&b);
    while (p[0] != 0) {
        if (p[0] == '\\' and p[1] != 0 and p[1] != '\n' and p[1] != '\r' and p[1] != 12) {
            if (isXdigit(p[1])) {
                var cp: u32 = 0;
                var digits: usize = 0;
                p += 1;
                while (digits < 6 and isXdigit(p[0])) : (digits += 1) {
                    cp = cp * 16 + (if (isDigit(p[0])) @as(u32, p[0] - '0') else @as(u32, lowerCh(p[0]) - 'a' + 10));
                    p += 1;
                }
                if (p[0] == ' ' or p[0] == '\t' or p[0] == '\n' or p[0] == '\r' or p[0] == 12) {
                    if (p[0] == '\r' and p[1] == '\n') p += 1;
                    p += 1;
                }
                appendUtf8(&b, cp);
            } else {
                _ = if_buf_append_char(&b, p[1]);
                p += 2;
            }
            continue;
        }
        if (!isIdentChar(p[0])) break;
        _ = if_buf_append_char(&b, p[0]);
        p += 1;
    }
    pp.* = p;
    const r = xstrdup(if_buf_cstr(&b) orelse "");
    if_buf_free(&b);
    return r;
}
fn skipSelWs(pp: *[*]const u8) void {
    while (pp.*[0] != 0 and isSpace(pp.*[0])) pp.* += 1;
}
fn parseNth(s: [*:0]const u8, a: *i32, b: *i32) bool {
    var buf: [64]u8 = undefined;
    var j: usize = 0;
    var i: usize = 0;
    while (s[i] != 0 and j + 1 < buf.len) : (i += 1) {
        if (!isSpace(s[i])) {
            buf[j] = lowerCh(s[i]);
            j += 1;
        }
    }
    buf[j] = 0;
    const text: [*:0]const u8 = @ptrCast(&buf);
    if (c.strcmp(text, "odd") == 0) {
        a.* = 2;
        b.* = 1;
        return true;
    }
    if (c.strcmp(text, "even") == 0) {
        a.* = 2;
        b.* = 0;
        return true;
    }
    const npos = findChar(text, 'n');
    if (npos == null) {
        var end: [*]const u8 = text;
        const v = parseLong(text, &end);
        if (@intFromPtr(end) == @intFromPtr(text)) return false;
        a.* = 0;
        b.* = @intCast(v);
        return true;
    }
    const np = npos.?;
    const offset = @intFromPtr(np) - @intFromPtr(text);
    if (offset == 0) a.* = 1 else if (offset == 1 and buf[0] == '-') a.* = -1 else if (offset == 1 and buf[0] == '+') a.* = 1 else a.* = atoiZ(text);
    b.* = if (np[1] != 0) atoiZ(@ptrCast(np + 1)) else 0;
    return true;
}
fn parseAttrSelector(pp: *[*]const u8, out: *Compound) bool {
    var p: [*]const u8 = pp.* + 1;
    skipSelWs(&p);
    const name = parseIdent(&p);
    if (name == null or name.?[0] == 0) {
        c.free(@ptrCast(name));
        return false;
    }
    lowerInplace(name);
    skipSelWs(&p);
    var it = Simple{ .kind = 3, .name = name };
    if (p[0] == ']') {
        p += 1;
        pp.* = p;
        return compoundPush(out, it);
    }
    if (p[0] == '=') {
        it.op = '=';
        p += 1;
    } else if ((p[0] == '~' or p[0] == '|' or p[0] == '^' or p[0] == '$' or p[0] == '*') and p[1] == '=') {
        it.op = p[0];
        p += 2;
    } else {
        c.free(@ptrCast(name));
        return false;
    }
    skipSelWs(&p);
    if (p[0] == '"' or p[0] == '\'') {
        const q = p[0];
        p += 1;
        const start = p;
        while (p[0] != 0 and p[0] != q) p += 1;
        it.value = xstrndup(start, @intFromPtr(p) - @intFromPtr(start));
        if (p[0] == q) p += 1;
    } else {
        it.value = parseIdent(&p);
    }
    skipSelWs(&p);
    if (p[0] == 'i' or p[0] == 'I') {
        it.ci = true;
        p += 1;
    } else if (p[0] == 's' or p[0] == 'S') p += 1;
    skipSelWs(&p);
    if (p[0] != ']') {
        c.free(@ptrCast(it.name));
        c.free(@ptrCast(it.value));
        return false;
    }
    p += 1;
    pp.* = p;
    return compoundPush(out, it);
}
fn isPseudoElementName(name: [*:0]const u8) bool {
    const names = [_][*:0]const u8{ "before", "after", "first-line", "first-letter", "marker", "placeholder", "selection", "backdrop", "file-selector-button", "grammar-error", "spelling-error", "target-text", "highlight", "view-transition", "picker-icon" };
    for (names) |n| if (c.strcmp(name, n) == 0) return true;
    return false;
}
fn parseCompound(pp: *[*]const u8, out: *Compound) bool {
    var p = pp.*;
    var any = false;
    if (p[0] == '*') {
        const it = Simple{ .kind = 0, .name = xstrdup("*") };
        if (!compoundPush(out, it)) return false;
        p += 1;
        any = true;
    } else if (isIdentChar(p[0]) and !isDigit(p[0])) {
        const name = parseIdent(&p);
        lowerInplace(name);
        const it = Simple{ .kind = 0, .name = name };
        if (!compoundPush(out, it)) return false;
        any = true;
    }
    while (p[0] != 0) {
        if (p[0] == '.' or p[0] == '#') {
            const kind_ch = p[0];
            p += 1;
            const name = parseIdent(&p);
            if (name == null or name.?[0] == 0) {
                c.free(@ptrCast(name));
                return false;
            }
            const it = Simple{ .kind = if (kind_ch == '.') 2 else 1, .name = name };
            if (!compoundPush(out, it)) return false;
            any = true;
        } else if (p[0] == '[') {
            if (!parseAttrSelector(&p, out)) return false;
            any = true;
        } else if (p[0] == ':') {
            p += 1;
            var double_colon = false;
            if (p[0] == ':') {
                double_colon = true;
                p += 1;
            }
            const name = parseIdent(&p);
            if (name == null or name.?[0] == 0) {
                c.free(@ptrCast(name));
                return false;
            }
            lowerInplace(name);
            const is_shadow_fn = c.strcmp(name.?, "slotted") == 0 or c.strcmp(name.?, "part") == 0;
            const is_pseudo = !is_shadow_fn and (double_colon or isPseudoElementName(name.?));
            var it = Simple{ .kind = if (is_pseudo) 5 else 4, .name = name };
            if (p[0] == '(') {
                p += 1;
                const start = p;
                var depth: i32 = 1;
                while (p[0] != 0 and depth != 0) {
                    if (p[0] == '(') depth += 1 else if (p[0] == ')') {
                        depth -= 1;
                        if (depth == 0) break;
                    }
                    p += 1;
                }
                const arg = xstrndup(start, @intFromPtr(p) - @intFromPtr(start));
                if (p[0] == ')') p += 1;
                if (arg) |argz| {
                    const is_nth = c.strcmp(name.?, "nth-child") == 0 or c.strcmp(name.?, "nth-last-child") == 0 or c.strcmp(name.?, "nth-of-type") == 0 or c.strcmp(name.?, "nth-last-of-type") == 0 or c.strcmp(name.?, "nth-col") == 0 or c.strcmp(name.?, "nth-last-col") == 0;
                    if (is_nth) {
                        var nth_text: [*:0]const u8 = argz;
                        var of_text: ?[*:0]const u8 = null;
                        var scan: [*]const u8 = argz;
                        var sdepth: i32 = 0;
                        while (scan[0] != 0) : (scan += 1) {
                            if (scan[0] == '(' or scan[0] == '[') sdepth += 1 else if (scan[0] == ')' or scan[0] == ']') sdepth -= 1 else if (sdepth == 0 and isSpace(scan[0]) and (scan[1] == 'o' or scan[1] == 'O') and (scan[2] == 'f' or scan[2] == 'F') and isSpace(scan[3])) {
                                const left = xstrndup(argz, @intFromPtr(scan) - @intFromPtr(argz));
                                if (left) |lz| {
                                    _ = parseNth(lz, &it.nth_a, &it.nth_b);
                                    c.free(@ptrCast(lz));
                                }
                                of_text = @ptrCast(scan + 4);
                                nth_text = argz;
                                break;
                            }
                        }
                        if (of_text == null) _ = parseNth(nth_text, &it.nth_a, &it.nth_b);
                        if (of_text) |ot| {
                            var ap: [*]const u8 = ot;
                            var cap2: usize = 0;
                            while (ap[0] != 0) {
                                skipSelWs(&ap);
                                if (ap[0] == 0) break;
                                var sub_sel = Selector{};
                                if (!parseSelector(&ap, &sub_sel)) {
                                    selectorFree(&sub_sel);
                                    break;
                                }
                                if (it.sub_sel_len == cap2) {
                                    const ncap = if (cap2 != 0) cap2 * 2 else 4;
                                    const raw = c.realloc(@ptrCast(it.sub_sels), ncap * @sizeOf(Selector)) orelse {
                                        selectorFree(&sub_sel);
                                        break;
                                    };
                                    it.sub_sels = @ptrCast(@alignCast(raw));
                                    cap2 = ncap;
                                }
                                if (it.sub_sels) |arr| {
                                    arr[it.sub_sel_len] = sub_sel;
                                    it.sub_sel_len += 1;
                                }
                                skipSelWs(&ap);
                                if (ap[0] == ',') ap += 1 else break;
                            }
                        }
                    } else if (c.strcmp(name.?, "not") == 0 or c.strcmp(name.?, "is") == 0 or c.strcmp(name.?, "where") == 0 or c.strcmp(name.?, "matches") == 0 or c.strcmp(name.?, "host") == 0 or c.strcmp(name.?, "host-context") == 0 or c.strcmp(name.?, "slotted") == 0 or c.strcmp(name.?, "has") == 0) {
                        var ap: [*]const u8 = argz;
                        var cap2: usize = 0;
                        while (ap[0] != 0) {
                            skipSelWs(&ap);
                            if (ap[0] == 0) break;
                            var lead_comb: u8 = ' ';
                            if (c.strcmp(name.?, "has") == 0 and (ap[0] == '>' or ap[0] == '+' or ap[0] == '~')) {
                                lead_comb = ap[0];
                                ap += 1;
                                skipSelWs(&ap);
                            }
                            var sub_sel = Selector{};
                            sub_sel.lead_comb = lead_comb;
                            if (!parseSelector(&ap, &sub_sel)) {
                                selectorFree(&sub_sel);
                                break;
                            }
                            if (it.sub_sel_len == cap2) {
                                const ncap = if (cap2 != 0) cap2 * 2 else 4;
                                const raw = c.realloc(@ptrCast(it.sub_sels), ncap * @sizeOf(Selector)) orelse {
                                    selectorFree(&sub_sel);
                                    break;
                                };
                                it.sub_sels = @ptrCast(@alignCast(raw));
                                cap2 = ncap;
                            }
                            if (it.sub_sels) |arr| {
                                arr[it.sub_sel_len] = sub_sel;
                                it.sub_sel_len += 1;
                            }
                            skipSelWs(&ap);
                            if (ap[0] == ',') ap += 1 else break;
                        }
                    }
                    if (c.strcmp(name.?, "has") == 0 or c.strcmp(name.?, "dir") == 0 or c.strcmp(name.?, "lang") == 0 or c.strcmp(name.?, "part") == 0 or c.strcmp(name.?, "heading") == 0) it.value = xstrdup(argz);
                    c.free(@ptrCast(argz));
                }
            }
            if (!compoundPush(out, it)) return false;
            any = true;
        } else break;
    }
    pp.* = p;
    return any;
}
fn compoundSpecificity(comp: *const Compound, a: *i32, b: *i32, cc: *i32) void {
    const items = comp.items orelse return;
    for (0..comp.len) |j| {
        const it = &items[j];
        const name = it.name orelse continue;
        if (it.kind == 4 and (c.strcmp(name, "where") == 0)) {
            continue;
        } else if (it.kind == 4 and c.strcmp(name, "part") == 0) {
            cc.* += 1;
        } else if (it.kind == 4 and c.strcmp(name, "slotted") == 0) {
            cc.* += 1;
            if (it.sub_sels) |sub_sels| {
                var best_a: i32 = 0;
                var best_b: i32 = 0;
                var best_c: i32 = 0;
                for (0..it.sub_sel_len) |k| {
                    var sa: i32 = 0;
                    var sb: i32 = 0;
                    var sc: i32 = 0;
                    selectorSpecificityInto(&sub_sels[k], &sa, &sb, &sc);
                    if (sa > best_a or (sa == best_a and (sb > best_b or (sb == best_b and sc > best_c)))) {
                        best_a = sa;
                        best_b = sb;
                        best_c = sc;
                    }
                }
                a.* += best_a;
                b.* += best_b;
                cc.* += best_c;
            }
        } else if (it.kind == 4 and (c.strcmp(name, "is") == 0 or c.strcmp(name, "not") == 0 or c.strcmp(name, "has") == 0 or c.strcmp(name, "matches") == 0 or c.strcmp(name, "host") == 0 or c.strcmp(name, "host-context") == 0 or c.strcmp(name, "slotted") == 0)) {
            var best_a: i32 = 0;
            var best_b: i32 = 0;
            var best_c: i32 = 0;
            if (it.sub_sels) |sub_sels| {
                for (0..it.sub_sel_len) |k| {
                    var sa: i32 = 0;
                    var sb: i32 = 0;
                    var sc: i32 = 0;
                    selectorSpecificityInto(&sub_sels[k], &sa, &sb, &sc);
                    if (sa > best_a or (sa == best_a and (sb > best_b or (sb == best_b and sc > best_c)))) {
                        best_a = sa;
                        best_b = sb;
                        best_c = sc;
                    }
                }
            }
            if (c.strcmp(name, "has") == 0 and it.value != null and it.sub_sel_len == 0) {
                var ap: [*]const u8 = it.value.?;
                while (ap[0] != 0) {
                    skipSelWs(&ap);
                    if (ap[0] == '>' or ap[0] == '+' or ap[0] == '~') ap += 1;
                    skipSelWs(&ap);
                    if (ap[0] == 0) break;
                    var sub_sel = Selector{};
                    if (!parseSelector(&ap, &sub_sel)) {
                        selectorFree(&sub_sel);
                        break;
                    }
                    var sa: i32 = 0;
                    var sb: i32 = 0;
                    var sc: i32 = 0;
                    selectorSpecificityInto(&sub_sel, &sa, &sb, &sc);
                    selectorFree(&sub_sel);
                    if (sa > best_a or (sa == best_a and (sb > best_b or (sb == best_b and sc > best_c)))) {
                        best_a = sa;
                        best_b = sb;
                        best_c = sc;
                    }
                    skipSelWs(&ap);
                    if (ap[0] == ',') ap += 1 else break;
                }
            }
            if (c.strcmp(name, "host") == 0 or c.strcmp(name, "host-context") == 0) best_b += 1;
            a.* += best_a;
            b.* += best_b;
            cc.* += best_c;
        } else if (it.kind == 4 and it.sub_sel_len > 0) {
            b.* += 1;
            var best_a: i32 = 0;
            var best_b: i32 = 0;
            var best_c: i32 = 0;
            if (it.sub_sels) |sub_sels| {
                for (0..it.sub_sel_len) |k| {
                    var sa: i32 = 0;
                    var sb: i32 = 0;
                    var sc: i32 = 0;
                    selectorSpecificityInto(&sub_sels[k], &sa, &sb, &sc);
                    if (sa > best_a or (sa == best_a and (sb > best_b or (sb == best_b and sc > best_c)))) {
                        best_a = sa;
                        best_b = sb;
                        best_c = sc;
                    }
                }
            }
            a.* += best_a;
            b.* += best_b;
            cc.* += best_c;
        } else if (it.kind == 1) a.* += 1 else if (it.kind == 2 or it.kind == 3 or it.kind == 4) b.* += 1 else if (it.kind == 5) cc.* += 1 else if (it.kind == 0 and c.strcmp(name, "*") != 0) cc.* += 1;
    }
}
fn selectorSpecificityInto(sel: *const Selector, a: *i32, b: *i32, cc: *i32) void {
    const comps = sel.compounds orelse return;
    for (0..sel.len) |i| compoundSpecificity(&comps[i], a, b, cc);
}
fn selectorSpecificity(sel: *Selector) void {
    sel.spec_a = 0;
    sel.spec_b = 0;
    sel.spec_c = 0;
    selectorSpecificityInto(sel, &sel.spec_a, &sel.spec_b, &sel.spec_c);
}
fn selectorPushCompound(sel: *Selector, comp: Compound, combinator: u8) bool {
    if (sel.len >= 1024) return false;
    if (sel.len == sel.cap) {
        const ncap = if (sel.cap != 0) sel.cap * 2 else 4;
        const raw = c.realloc(@ptrCast(sel.compounds), ncap * @sizeOf(Compound)) orelse return false;
        sel.compounds = @ptrCast(@alignCast(raw));
        const raw2 = c.realloc(@ptrCast(sel.combinators), ncap) orelse return false;
        sel.combinators = @ptrCast(raw2);
        sel.cap = ncap;
    }
    if (sel.len > 0) {
        if (sel.combinators) |combs| combs[sel.len - 1] = combinator;
    }
    const comps = sel.compounds orelse return false;
    comps[sel.len] = comp;
    sel.len += 1;
    return true;
}
var g_sel_parse_depth: usize = 0;
fn parseSelector(pp: *[*]const u8, out: *Selector) bool {
    if (g_sel_parse_depth >= 64) {
        out.* = .{};
        return false;
    }
    g_sel_parse_depth += 1;
    defer g_sel_parse_depth -= 1;
    var p = pp.*;
    out.* = .{};
    skipSelWs(&p);
    var comp = Compound{};
    if (!parseCompound(&p, &comp)) {
        compoundFree(&comp);
        return false;
    }
    if (!selectorPushCompound(out, comp, 0)) {
        compoundFree(&comp);
        selectorFree(out);
        return false;
    }
    while (true) {
        const before = p;
        skipSelWs(&p);
        const had_ws = @intFromPtr(p) != @intFromPtr(before);
        if (p[0] == 0 or p[0] == ',' or p[0] == '{') break;
        var comb: u8 = 0;
        if (p[0] == '>' or p[0] == '+' or p[0] == '~') {
            comb = p[0];
            p += 1;
            skipSelWs(&p);
        } else if (had_ws) {
            comb = ' ';
        } else break;
        var nc = Compound{};
        if (!parseCompound(&p, &nc)) {
            compoundFree(&nc);
            selectorFree(out);
            return false;
        }
        if (!selectorPushCompound(out, nc, comb)) {
            compoundFree(&nc);
            selectorFree(out);
            return false;
        }
    }
    selectorSpecificity(out);
    pp.* = p;
    return out.len > 0;
}
fn elementIndex(node: *const Node, from_end: bool, same_type: bool) i32 {
    var idx: i32 = 1;
    if (from_end) {
        var s = node.next_sibling;
        while (s) |sib| : (s = sib.next_sibling) {
            if (sib.type != 1) continue;
            if (same_type) {
                const a = sib.tag orelse continue;
                const b = node.tag orelse continue;
                if (c.strcmp(a, b) != 0) continue;
            }
            idx += 1;
        }
    } else {
        var s = node.prev_sibling;
        while (s) |sib| : (s = sib.prev_sibling) {
            if (sib.type != 1) continue;
            if (same_type) {
                const a = sib.tag orelse continue;
                const b = node.tag orelse continue;
                if (c.strcmp(a, b) != 0) continue;
            }
            idx += 1;
        }
    }
    return idx;
}
fn nthMatches(a: i32, b: i32, idx: i32) bool {
    if (a == 0) return idx == b;
    const d = idx - b;
    if (a > 0) return d >= 0 and @rem(d, a) == 0;
    return d <= 0 and @rem(d, a) == 0;
}
fn descendantMatchesDepth(node: *const Node, comp: *const Compound, depth: usize) bool {
    if (depth > 512) return false;
    var child = node.first_child;
    while (child) |ch| : (child = ch.next_sibling) {
        if (ch.type == 1 and compoundMatches(ch, comp)) return true;
        if (descendantMatchesDepth(ch, comp, depth + 1)) return true;
    }
    return false;
}
fn descendantMatches(node: *const Node, comp: *const Compound) bool {
    return descendantMatchesDepth(node, comp, 0);
}
fn descendantSelectorMatchesDepth(node: *const Node, sel: *const Selector, child_only: bool, depth: usize) bool {
    if (depth > 512 or sel.len == 0) return false;
    var child = node.first_child;
    while (child) |ch| : (child = ch.next_sibling) {
        if (ch.type == 1 and selectorMatchesAt(ch, sel, sel.len - 1)) return true;
        if (!child_only and descendantSelectorMatchesDepth(ch, sel, false, depth + 1)) return true;
    }
    return false;
}
fn descendantSelectorMatches(node: *const Node, sel: *const Selector, child_only: bool) bool {
    return descendantSelectorMatchesDepth(node, sel, child_only, 0);
}
fn compoundMatches(node: ?*const Node, comp: *const Compound) bool {
    const n = node orelse return false;
    if (n.type != 1) return false;
    const items = comp.items orelse return true;
    for (0..comp.len) |i| if (!simpleMatches(n, &items[i])) return false;
    return true;
}
var g_scope_anchor: ?*const Node = null;
const SelMemo = struct { node: usize = 0, comps: usize = 0, anchor: usize = 0, idx: u32 = 0, kind: u8 = 0, gen: u32 = 0 };
var sel_memo: [8192]SelMemo = @splat(.{});
var sel_memo_gen: u32 = 1;
var sel_memo_depth: usize = 0;
var g_has_cap_hits: usize = 0;
fn selMemoEnter() void {
    if (sel_memo_depth == 0) {
        sel_memo_gen +%= 1;
        if (sel_memo_gen == 0) {
            sel_memo = @splat(.{});
            sel_memo_gen = 1;
        }
    }
    sel_memo_depth += 1;
}
fn selMemoLeave() void {
    if (sel_memo_depth > 0) sel_memo_depth -= 1;
}
fn selMemoSlot(kind: u8, node: *const Node, comps: usize, idx: usize) usize {
    const anchor: usize = if (g_scope_anchor) |a| @intFromPtr(a) else 0;
    var h = @intFromPtr(node) ^ (comps *% 2654435761) ^ (anchor *% 40503) ^ (idx *% 65599) ^ (@as(usize, kind) *% 16777619);
    h ^= h >> 16;
    return h & (sel_memo.len - 1);
}
fn selMemoHit(kind: u8, node: *const Node, sel: *const Selector, idx: usize) bool {
    const comps = sel.compounds orelse return false;
    const anchor: usize = if (g_scope_anchor) |a| @intFromPtr(a) else 0;
    var slot = selMemoSlot(kind, node, @intFromPtr(comps), idx);
    for (0..64) |_| {
        const e = sel_memo[slot];
        if (e.gen != sel_memo_gen) return false;
        if (e.kind == kind and e.node == @intFromPtr(node) and e.comps == @intFromPtr(comps) and e.anchor == anchor and e.idx == @as(u32, @intCast(idx))) return true;
        slot = (slot + 1) & (sel_memo.len - 1);
    }
    return false;
}
fn selMemoStore(kind: u8, node: *const Node, sel: *const Selector, idx: usize) void {
    const comps = sel.compounds orelse return;
    const anchor: usize = if (g_scope_anchor) |a| @intFromPtr(a) else 0;
    var slot = selMemoSlot(kind, node, @intFromPtr(comps), idx);
    const first = slot;
    for (0..64) |_| {
        const e = sel_memo[slot];
        if (e.gen != sel_memo_gen or (e.kind == kind and e.node == @intFromPtr(node) and e.comps == @intFromPtr(comps) and e.anchor == anchor and e.idx == @as(u32, @intCast(idx)))) {
            sel_memo[slot] = .{ .node = @intFromPtr(node), .comps = @intFromPtr(comps), .anchor = anchor, .idx = @intCast(idx), .kind = kind, .gen = sel_memo_gen };
            return;
        }
        slot = (slot + 1) & (sel_memo.len - 1);
    }
    sel_memo[first] = .{ .node = @intFromPtr(node), .comps = @intFromPtr(comps), .anchor = anchor, .idx = @intCast(idx), .kind = kind, .gen = sel_memo_gen };
}
fn hasForward(node: *const Node, sel: *const Selector, idx: usize) bool {
    selMemoEnter();
    defer selMemoLeave();
    if (selMemoHit(1, node, sel, idx)) return false;
    const cap_before = g_has_cap_hits;
    const result = hasForwardInner(node, sel, idx);
    if (!result and g_has_cap_hits == cap_before) selMemoStore(1, node, sel, idx);
    return result;
}
fn hasForwardInner(node: *const Node, sel: *const Selector, idx: usize) bool {
    if (idx + 1 >= sel.len) return true;
    const combs = sel.combinators orelse return false;
    const comps = sel.compounds orelse return false;
    const comb = combs[idx];
    if (comb == '>') {
        var child = node.first_child;
        while (child) |ch| : (child = ch.next_sibling) {
            if (ch.type == 1 and compoundMatches(ch, &comps[idx + 1]) and hasForward(ch, sel, idx + 1)) return true;
        }
        return false;
    }
    if (comb == '+') {
        var sib = node.next_sibling;
        while (sib) |sb| : (sib = sb.next_sibling) {
            if (sb.type == 1) return compoundMatches(sb, &comps[idx + 1]) and hasForward(sb, sel, idx + 1);
        }
        return false;
    }
    if (comb == '~') {
        var sib = node.next_sibling;
        while (sib) |sb| : (sib = sb.next_sibling) {
            if (sb.type == 1 and compoundMatches(sb, &comps[idx + 1]) and hasForward(sb, sel, idx + 1)) return true;
        }
        return false;
    }
    return hasDescendant(node, sel, idx + 1, false);
}
var g_has_depth: usize = 0;
fn hasDescendant(node: *const Node, sel: *const Selector, idx: usize, child_only: bool) bool {
    selMemoEnter();
    defer selMemoLeave();
    const kind: u8 = if (child_only) 3 else 2;
    if (selMemoHit(kind, node, sel, idx)) return false;
    const cap_before = g_has_cap_hits;
    const result = hasDescendantInner(node, sel, idx, child_only);
    if (!result and g_has_cap_hits == cap_before) selMemoStore(kind, node, sel, idx);
    return result;
}
fn hasDescendantInner(node: *const Node, sel: *const Selector, idx: usize, child_only: bool) bool {
    if (g_has_depth > 512) {
        g_has_cap_hits += 1;
        return false;
    }
    g_has_depth += 1;
    defer g_has_depth -= 1;
    const comps = sel.compounds orelse return false;
    var child = node.first_child;
    while (child) |ch| : (child = ch.next_sibling) {
        if (ch.type == 1 and compoundMatches(ch, &comps[idx]) and hasForward(ch, sel, idx)) return true;
        if (!child_only and hasDescendant(ch, sel, idx, false)) return true;
    }
    return false;
}
fn hasRelativeMatches(node: *const Node, sel: *const Selector) bool {
    if (sel.len == 0) return false;
    const saved_anchor = g_scope_anchor;
    g_scope_anchor = node;
    defer g_scope_anchor = saved_anchor;
    const comps = sel.compounds orelse return false;
    if (sel.lead_comb == '>') return hasDescendant(node, sel, 0, true);
    if (sel.lead_comb == '+') {
        var sib = node.next_sibling;
        while (sib) |sb| : (sib = sb.next_sibling) {
            if (sb.type == 1) return compoundMatches(sb, &comps[0]) and hasForward(sb, sel, 0);
        }
        return false;
    }
    if (sel.lead_comb == '~') {
        var sib = node.next_sibling;
        while (sib) |sb| : (sib = sb.next_sibling) {
            if (sb.type == 1 and compoundMatches(sb, &comps[0]) and hasForward(sb, sel, 0)) return true;
        }
        return false;
    }
    return hasDescendant(node, sel, 0, false);
}
fn tagEq(node: *const Node, tag: [*:0]const u8) bool {
    return node.tag != null and c.strcmp(node.tag.?, tag) == 0;
}
fn isFormControl(node: *const Node) bool {
    const tags = [_][*:0]const u8{ "button", "input", "select", "textarea", "optgroup", "option", "fieldset" };
    for (tags) |t| if (tagEq(node, t)) return true;
    return false;
}
fn inputType(node: *const Node) [*:0]const u8 {
    if (!tagEq(node, "input")) return "";
    return if_dom_get_attr(node, "type") orelse "text";
}
fn typeEqCi(v: [*:0]const u8, word: [*:0]const u8) bool {
    if (c.strlen(v) != c.strlen(word)) return false;
    for (0..c.strlen(v)) |i| if (lowerCh(v[i]) != word[i]) return false;
    return true;
}
fn isDisabled(node: *const Node) bool {
    if (isFormControl(node) and if_dom_get_attr(node, "disabled") != null) return true;
    if (tagEq(node, "option")) {
        var par = node.parent;
        while (par) |anc| : (par = anc.parent) {
            if (tagEq(anc, "optgroup") and if_dom_get_attr(anc, "disabled") != null) return true;
        }
    }
    if (!isFormControl(node)) return false;
    var par = node.parent;
    while (par) |anc| : (par = anc.parent) {
        if (tagEq(anc, "fieldset") and if_dom_get_attr(anc, "disabled") != null) {
            var child = anc.first_child;
            var in_first_legend = false;
            while (child) |ch| : (child = ch.next_sibling) {
                if (ch.type == 1 and tagEq(ch, "legend")) {
                    var walk: ?*const Node = node;
                    while (walk) |w| : (walk = w.parent) {
                        if (w == ch) in_first_legend = true;
                    }
                    break;
                }
            }
            if (!in_first_legend) return true;
        }
    }
    return false;
}
fn nthIndexFiltered(node: *const Node, from_end: bool, same_type: bool, it: *const Simple) i32 {
    if (it.sub_sel_len == 0) return elementIndex(node, from_end, same_type);
    var idx: i32 = 0;
    var sib: ?*const Node = node;
    while (sib) |cur| {
        if (cur.type == 1) {
            var matched = false;
            if (it.sub_sels) |sub_sels| {
                for (0..it.sub_sel_len) |k| {
                    if (sub_sels[k].len != 0 and selectorMatchesAt(cur, &sub_sels[k], sub_sels[k].len - 1)) matched = true;
                }
            }
            if (matched) idx += 1;
            if (cur == node and !from_end) return if (matched) idx else -1;
        }
        sib = if (from_end) cur.next_sibling else cur.prev_sibling;
    }
    if (from_end) {
        var self_matched = false;
        if (it.sub_sels) |sub_sels| {
            for (0..it.sub_sel_len) |k| {
                if (sub_sels[k].len != 0 and selectorMatchesAt(node, &sub_sels[k], sub_sels[k].len - 1)) self_matched = true;
            }
        }
        return if (self_matched) idx else -1;
    }
    return -1;
}
fn inheritedAttr(node: *const Node, name: [*:0]const u8) ?[*:0]const u8 {
    var cur: ?*const Node = node;
    while (cur) |n| : (cur = n.parent) {
        if (n.type == 1) {
            if (if_dom_get_attr(n, name)) |v| return v;
        }
    }
    return null;
}
fn subSelsMatch(node: *const Node, it: *const Simple) bool {
    if (it.sub_sels) |sub_sels| {
        for (0..it.sub_sel_len) |j| {
            if (sub_sels[j].len != 0 and selectorMatchesAt(node, &sub_sels[j], sub_sels[j].len - 1)) return true;
        }
    }
    return false;
}
fn columnIndex(node: *const Node, from_end: bool) i32 {
    if (!tagEq(node, "td") and !tagEq(node, "th")) return -1;
    var idx: i32 = 0;
    var sib = node.prev_sibling;
    var before: i32 = 0;
    while (sib) |sb| : (sib = sb.prev_sibling) {
        if (sb.type != 1) continue;
        if (!tagEq(sb, "td") and !tagEq(sb, "th")) continue;
        var span: i32 = 1;
        if (if_dom_get_attr(sb, "colspan")) |cs| {
            var endp: [*]const u8 = cs;
            const v = parseDouble(cs, &endp);
            if (v >= 1 and v < 1000) span = @intFromFloat(v);
        }
        before += span;
    }
    idx = before + 1;
    if (!from_end) return idx;
    var total = before;
    var cur: ?*const Node = node;
    while (cur) |cb| : (cur = cb.next_sibling) {
        if (cb.type != 1) continue;
        if (!tagEq(cb, "td") and !tagEq(cb, "th")) continue;
        var span: i32 = 1;
        if (if_dom_get_attr(cb, "colspan")) |cs| {
            var endp: [*]const u8 = cs;
            const v = parseDouble(cs, &endp);
            if (v >= 1 and v < 1000) span = @intFromFloat(v);
        }
        total += span;
    }
    return total - before;
}
fn descendantInvalid(node: *const Node) bool {
    var cur: ?*const Node = node.first_child;
    while (cur) |ch| {
        if (ch.type == 1 and (tagEq(ch, "input") or tagEq(ch, "select") or tagEq(ch, "textarea"))) {
            const v = if_dom_get_attr(ch, "value") orelse "";
            if (if_dom_get_attr(ch, "required") != null and v[0] == 0 and !tagEq(ch, "select")) return true;
            if (tagEq(ch, "input") and typeEqCi(inputType(ch), "email") and v[0] != 0 and findChar(v, '@') == null) return true;
            if (tagEq(ch, "input") and typeEqCi(inputType(ch), "url") and v[0] != 0 and findStr(v, "://") == null) return true;
        }
        if (ch.first_child) |fc| {
            cur = fc;
            continue;
        }
        var up: ?*const Node = ch;
        cur = null;
        while (up) |u| {
            if (u == node) break;
            if (u.next_sibling) |ns| {
                cur = ns;
                break;
            }
            up = u.parent;
        }
    }
    return false;
}
fn radioGroupHasChecked(node: *const Node) bool {
    const name = if_dom_get_attr(node, "name") orelse return if_dom_control_checked(@constCast(node));
    var root: *const Node = node;
    while (root.parent) |par| root = par;
    return radioSearchChecked(root, name);
}
fn radioSearchChecked(root: *const Node, name: [*:0]const u8) bool {
    var cur: ?*const Node = root;
    while (cur) |node| {
        if (node.type == 1 and tagEq(node, "input") and typeEqCi(inputType(node), "radio")) {
            const n = if_dom_get_attr(node, "name") orelse "";
            if (c.strcmp(n, name) == 0 and if_dom_control_checked(@constCast(node))) return true;
        }
        if (node.first_child) |fc| {
            cur = fc;
            continue;
        }
        var up: ?*const Node = node;
        cur = null;
        while (up) |u| {
            if (u == root) break;
            if (u.next_sibling) |ns| {
                cur = ns;
                break;
            }
            up = u.parent;
        }
    }
    return false;
}
fn simpleMatches(node: *const Node, it: *const Simple) bool {
    const name = it.name orelse return false;
    if (it.kind == 5) return true;
    if (it.kind == 0) {
        if (c.strcmp(name, "*") == 0) return true;
        const tag = node.tag orelse return false;
        return c.strcmp(tag, name) == 0;
    }
    if (it.kind == 1) {
        const v = if_dom_get_attr(node, "id") orelse return false;
        return c.strcmp(v, name) == 0;
    }
    if (it.kind == 2) return if_dom_has_class(node, name);
    if (it.kind == 3) {
        const v = if_dom_get_attr(node, name) orelse return false;
        const wanted = it.value orelse return true;
        const vl = c.strlen(v);
        const tl = c.strlen(wanted);
        if (it.op == '=') return if (it.ci) typeEqCi(v, wanted) else c.strcmp(v, wanted) == 0;
        if (it.op == '~') {
            var i: usize = 0;
            while (v[i] != 0) {
                while (v[i] != 0 and isSpace(v[i])) i += 1;
                const start = i;
                while (v[i] != 0 and !isSpace(v[i])) i += 1;
                if (i - start == tl) {
                    var same = true;
                    for (0..tl) |k| {
                        const ca = if (it.ci) lowerCh(v[start + k]) else v[start + k];
                        const cb = if (it.ci) lowerCh(wanted[k]) else wanted[k];
                        if (ca != cb) same = false;
                    }
                    if (same) return true;
                }
            }
            return false;
        }
        if (it.ci and tl > 0 and vl < 1024) {
            var lv: [1024]u8 = undefined;
            var lw: [1024]u8 = undefined;
            if (tl < 1024) {
                for (0..vl) |k| lv[k] = lowerCh(v[k]);
                lv[vl] = 0;
                for (0..tl) |k| lw[k] = lowerCh(wanted[k]);
                lw[tl] = 0;
                const lvs: [*:0]const u8 = @ptrCast(&lv);
                const lws: [*:0]const u8 = @ptrCast(&lw);
                if (it.op == '|') return c.strcmp(lvs, lws) == 0 or (vl > tl and c.memcmp(lvs, lws, tl) == 0 and lv[tl] == '-');
                if (it.op == '^') return vl >= tl and c.memcmp(lvs, lws, tl) == 0;
                if (it.op == '$') return vl >= tl and c.memcmp(lvs + vl - tl, lws, tl) == 0;
                if (it.op == '*') return containsStr(lvs, lws);
            }
        }
        if (it.op == '|') return c.strcmp(v, wanted) == 0 or (vl > tl and c.memcmp(v, wanted, tl) == 0 and v[tl] == '-');
        if (it.op == '^') return tl > 0 and vl >= tl and c.memcmp(v, wanted, tl) == 0;
        if (it.op == '$') return tl > 0 and vl >= tl and c.memcmp(v + vl - tl, wanted, tl) == 0;
        if (it.op == '*') return tl > 0 and containsStr(v, wanted);
        return true;
    }
    if (it.kind == 4) {
        if (c.strcmp(name, "root") == 0) return tagEq(node, "html") or (node.parent != null and node.parent.?.type == 9);
        if (c.strcmp(name, "first-child") == 0) return elementIndex(node, false, false) == 1;
        if (c.strcmp(name, "last-child") == 0) return elementIndex(node, true, false) == 1;
        if (c.strcmp(name, "only-child") == 0) return elementIndex(node, false, false) == 1 and elementIndex(node, true, false) == 1;
        if (c.strcmp(name, "first-of-type") == 0) return elementIndex(node, false, true) == 1;
        if (c.strcmp(name, "last-of-type") == 0) return elementIndex(node, true, true) == 1;
        if (c.strcmp(name, "nth-child") == 0) return nthMatches(it.nth_a, it.nth_b, nthIndexFiltered(node, false, false, it));
        if (c.strcmp(name, "nth-last-child") == 0) return nthMatches(it.nth_a, it.nth_b, nthIndexFiltered(node, true, false, it));
        if (c.strcmp(name, "nth-of-type") == 0) return nthMatches(it.nth_a, it.nth_b, nthIndexFiltered(node, false, true, it));
        if (c.strcmp(name, "empty") == 0) {
            var child = node.first_child;
            while (child) |ch| : (child = ch.next_sibling) {
                if (ch.type == 1) return false;
                if (ch.type == 3 or ch.type == 4) {
                    if (ch.text != null and ch.text.?[0] != 0) return false;
                    if (ch.text == null) return false;
                }
            }
            return true;
        }
        if (c.strcmp(name, "only-of-type") == 0) return elementIndex(node, false, true) == 1 and elementIndex(node, true, true) == 1;
        if (c.strcmp(name, "nth-last-of-type") == 0) return nthMatches(it.nth_a, it.nth_b, nthIndexFiltered(node, true, true, it));
        if (c.strcmp(name, "nth-col") == 0) return nthMatches(it.nth_a, it.nth_b, columnIndex(node, false));
        if (c.strcmp(name, "nth-last-col") == 0) return nthMatches(it.nth_a, it.nth_b, columnIndex(node, true));
        if (c.strcmp(name, "heading") == 0) {
            const tag = node.tag orelse return false;
            if (tag[0] != 'h' or tag[1] < '1' or tag[1] > '6' or tag[2] != 0) return false;
            const arg = it.value orelse return true;
            var q: [*]const u8 = arg;
            while (q[0] != 0) : (q += 1) {
                if (q[0] == tag[1]) return true;
            }
            return false;
        }
        if (c.strcmp(name, "not") == 0) {
            if (it.sub_sels) |sub_sels| {
                for (0..it.sub_sel_len) |j| {
                    if (sub_sels[j].len != 0 and selectorMatchesAt(node, &sub_sels[j], sub_sels[j].len - 1)) return false;
                }
                return it.sub_sel_len > 0;
            }
            return false;
        }
        if (c.strcmp(name, "is") == 0 or c.strcmp(name, "where") == 0 or c.strcmp(name, "matches") == 0) {
            if (it.sub_sels) |sub_sels| {
                for (0..it.sub_sel_len) |j| {
                    if (sub_sels[j].len != 0 and selectorMatchesAt(node, &sub_sels[j], sub_sels[j].len - 1)) return true;
                }
            }
            return false;
        }
        if (c.strcmp(name, "has") == 0) {
            if (it.sub_sels) |sub_sels| {
                for (0..it.sub_sel_len) |j| {
                    if (hasRelativeMatches(node, &sub_sels[j])) return true;
                }
            }
            return false;
        }
        if (c.strcmp(name, "any-link") == 0 or c.strcmp(name, "link") == 0) return (tagEq(node, "a") or tagEq(node, "area")) and if_dom_get_attr(node, "href") != null;
        if (c.strcmp(name, "visited") == 0) return false;
        if (c.strcmp(name, "required") == 0) return (tagEq(node, "input") or tagEq(node, "select") or tagEq(node, "textarea")) and if_dom_get_attr(node, "required") != null;
        if (c.strcmp(name, "optional") == 0) return (tagEq(node, "input") or tagEq(node, "select") or tagEq(node, "textarea")) and if_dom_get_attr(node, "required") == null;
        if (c.strcmp(name, "read-only") == 0) {
            if (tagEq(node, "input") or tagEq(node, "textarea")) return if_dom_get_attr(node, "readonly") != null or isDisabled(node);
            const ce = if_dom_get_attr(node, "contenteditable");
            return !(ce != null and !typeEqCi(ce.?, "false"));
        }
        if (c.strcmp(name, "read-write") == 0) {
            if (tagEq(node, "input") or tagEq(node, "textarea")) return if_dom_get_attr(node, "readonly") == null and !isDisabled(node);
            const ce = if_dom_get_attr(node, "contenteditable");
            return ce != null and !typeEqCi(ce.?, "false");
        }
        if (c.strcmp(name, "placeholder-shown") == 0) {
            if (!tagEq(node, "input") and !tagEq(node, "textarea")) return false;
            if (if_dom_get_attr(node, "placeholder") == null) return false;
            const v = if_dom_control_value(@constCast(node)) orelse if_dom_get_attr(node, "value");
            return v == null or v.?[0] == 0;
        }
        if (c.strcmp(name, "dir") == 0) {
            const want = it.value orelse return false;
            var want_buf: [16]u8 = undefined;
            var wi: usize = 0;
            var wp: [*]const u8 = want;
            while (wp[0] != 0 and wi + 1 < want_buf.len) : (wp += 1) {
                if (isSpace(wp[0]) or wp[0] == '"' or wp[0] == '\'') continue;
                want_buf[wi] = lowerCh(wp[0]);
                wi += 1;
            }
            want_buf[wi] = 0;
            const dir_attr = inheritedAttr(node, "dir") orelse "ltr";
            if (typeEqCi(dir_attr, "rtl")) return c.strcmp(@as([*:0]const u8, @ptrCast(&want_buf)), "rtl") == 0;
            return c.strcmp(@as([*:0]const u8, @ptrCast(&want_buf)), "ltr") == 0;
        }
        if (c.strcmp(name, "lang") == 0) {
            const want_raw = it.value orelse return false;
            var want_buf: [64]u8 = undefined;
            var wi: usize = 0;
            var wp: [*]const u8 = want_raw;
            while (wp[0] != 0 and wi + 1 < want_buf.len) : (wp += 1) {
                if (isSpace(wp[0]) or wp[0] == '"' or wp[0] == '\'') continue;
                want_buf[wi] = lowerCh(wp[0]);
                wi += 1;
            }
            want_buf[wi] = 0;
            const lang_attr = inheritedAttr(node, "lang") orelse return false;
            var lang_buf: [64]u8 = undefined;
            const ln = @min(c.strlen(lang_attr), lang_buf.len - 1);
            for (0..ln) |k| lang_buf[k] = lowerCh(lang_attr[k]);
            lang_buf[ln] = 0;
            if (wi == 0) return false;
            if (c.strcmp(@as([*:0]const u8, @ptrCast(&lang_buf)), @as([*:0]const u8, @ptrCast(&want_buf))) == 0) return true;
            return ln > wi and c.memcmp(&lang_buf, &want_buf, wi) == 0 and lang_buf[wi] == '-';
        }
        if (c.strcmp(name, "defined") == 0) return true;
        if (c.strcmp(name, "scope") == 0) {
            if (g_scope_anchor) |anchor| return node == anchor;
            return tagEq(node, "html") or (node.parent != null and node.parent.?.type == 9);
        }
        if (c.strcmp(name, "checked") == 0) {
            if ((stateBits(node) & 2048) != 0) return tagEq(node, "input") or tagEq(node, "option");
            if (tagEq(node, "option")) return if_dom_control_selected(@constCast(node));
            if (!tagEq(node, "input")) return false;
            const t = inputType(node);
            return (typeEqCi(t, "checkbox") or typeEqCi(t, "radio")) and if_dom_control_checked(@constCast(node));
        }
        if (c.strcmp(name, "disabled") == 0) return isDisabled(node);
        if (c.strcmp(name, "enabled") == 0) return isFormControl(node) and !isDisabled(node);
        if (c.strcmp(name, "default") == 0) {
            if (tagEq(node, "input")) {
                const t = inputType(node);
                if (typeEqCi(t, "submit") or typeEqCi(t, "image")) return true;
                if (typeEqCi(t, "checkbox") or typeEqCi(t, "radio")) return if_dom_get_attr(node, "checked") != null;
            }
            if (tagEq(node, "option")) return if_dom_get_attr(node, "selected") != null;
            return false;
        }
        if (c.strcmp(name, "valid") == 0 or c.strcmp(name, "invalid") == 0) {
            const is_candidate = tagEq(node, "input") or tagEq(node, "select") or tagEq(node, "textarea") or tagEq(node, "form") or tagEq(node, "fieldset");
            if (!is_candidate) return false;
            var invalid = false;
            if (tagEq(node, "form") or tagEq(node, "fieldset")) invalid = descendantInvalid(node);
            if (tagEq(node, "input") or tagEq(node, "select") or tagEq(node, "textarea")) {
                const v = if_dom_control_value(@constCast(node)) orelse if_dom_get_attr(node, "value") orelse "";
                if (if_dom_get_attr(node, "required") != null and v[0] == 0 and !tagEq(node, "select")) invalid = true;
                if (tagEq(node, "input") and typeEqCi(inputType(node), "email") and v[0] != 0 and findChar(v, '@') == null) invalid = true;
                if (tagEq(node, "input") and typeEqCi(inputType(node), "url") and v[0] != 0 and findStr(v, "://") == null) invalid = true;
            }
            return if (name[0] == 'v') !invalid else invalid;
        }
        if (c.strcmp(name, "in-range") == 0 or c.strcmp(name, "out-of-range") == 0) {
            if (!tagEq(node, "input")) return false;
            const min_attr = if_dom_get_attr(node, "min");
            const max_attr = if_dom_get_attr(node, "max");
            if (min_attr == null and max_attr == null) return false;
            const v_attr = if_dom_get_attr(node, "value") orelse return false;
            var endp: [*]const u8 = v_attr;
            const v = parseDouble(v_attr, &endp);
            if (@intFromPtr(endp) == @intFromPtr(v_attr)) return false;
            var in_range = true;
            if (min_attr) |mn| {
                var e2: [*]const u8 = mn;
                const mv = parseDouble(mn, &e2);
                if (@intFromPtr(e2) != @intFromPtr(mn) and v < mv) in_range = false;
            }
            if (max_attr) |mx| {
                var e2: [*]const u8 = mx;
                const mv = parseDouble(mx, &e2);
                if (@intFromPtr(e2) != @intFromPtr(mx) and v > mv) in_range = false;
            }
            return if (name[0] == 'i') in_range else !in_range;
        }
        if (c.strcmp(name, "hover") == 0) {
            if (g_hover_node) |hn| return isAncestorOrSelf(node, hn);
            return (stateBits(node) & 1) != 0;
        }
        if (c.strcmp(name, "active") == 0) {
            if (g_active_node) |an| return isAncestorOrSelf(node, an);
            return (stateBits(node) & 4) != 0;
        }
        if (c.strcmp(name, "focus") == 0) return g_focus_node == node or (stateBits(node) & 2) != 0;
        if (c.strcmp(name, "focus-visible") == 0) return (g_focus_node == node and (stateBits(node) & 8) != 0) or (stateBits(node) & 8) != 0;
        if (c.strcmp(name, "focus-within") == 0) {
            if (g_focus_node) |fn_| return isAncestorOrSelf(node, fn_);
            return (stateBits(node) & 2) != 0;
        }
        if (c.strcmp(name, "target") == 0) {
            if (g_target_id[0] == 0) return false;
            const id = if_dom_get_attr(node, "id") orelse return false;
            return c.strcmp(id, @as([*:0]const u8, @ptrCast(&g_target_id))) == 0;
        }
        if (c.strcmp(name, "autofill") == 0 or c.strcmp(name, "-webkit-autofill") == 0) return (stateBits(node) & 128) != 0;
        if (c.strcmp(name, "user-valid") == 0) return (stateBits(node) & 256) != 0;
        if (c.strcmp(name, "user-invalid") == 0) return (stateBits(node) & 512) != 0;
        if (c.strcmp(name, "indeterminate") == 0) {
            if ((stateBits(node) & 1024) != 0) return true;
            if (tagEq(node, "input") and typeEqCi(inputType(node), "checkbox")) return if_dom_get_attr(node, "indeterminate") != null;
            if (tagEq(node, "progress")) return if_dom_get_attr(node, "value") == null;
            if (tagEq(node, "input") and typeEqCi(inputType(node), "radio")) return !radioGroupHasChecked(node);
            return false;
        }
        if (c.strcmp(name, "modal") == 0) return (stateBits(node) & 16) != 0 or (tagEq(node, "dialog") and if_dom_get_attr(node, "open") != null and if_dom_get_attr(node, "data-modal") != null);
        if (c.strcmp(name, "fullscreen") == 0) return (stateBits(node) & 32) != 0;
        if (c.strcmp(name, "popover-open") == 0) return (stateBits(node) & 64) != 0;
        if (c.strcmp(name, "host") == 0) {
            if (!nodeRegistryHas(&g_shadow_host_entries, g_shadow_host_len, node)) return false;
            if (it.sub_sel_len == 0) return true;
            return subSelsMatch(node, it);
        }
        if (c.strcmp(name, "host-context") == 0) {
            if (!nodeRegistryHas(&g_shadow_host_entries, g_shadow_host_len, node)) return false;
            var anc: ?*const Node = node;
            while (anc) |a| : (anc = a.parent) {
                if (a.type == 1 and subSelsMatch(a, it)) return true;
            }
            return false;
        }
        if (c.strcmp(name, "slotted") == 0) {
            if (!nodeRegistryHas(&g_slotted_entries, g_slotted_len, node)) return false;
            if (it.sub_sel_len == 0) return false;
            return subSelsMatch(node, it);
        }
        if (c.strcmp(name, "part") == 0) {
            const arg = it.value orelse return false;
            const part_attr = if_dom_get_attr(node, "part") orelse return false;
            var q: [*]const u8 = arg;
            while (q[0] != 0) {
                while (q[0] != 0 and (isSpace(q[0]) or q[0] == ',')) q += 1;
                const start = q;
                while (q[0] != 0 and !isSpace(q[0]) and q[0] != ',') q += 1;
                if (@intFromPtr(q) > @intFromPtr(start)) {
                    const want = xstrndup(start, @intFromPtr(q) - @intFromPtr(start)) orelse return false;
                    const matched = hasToken(part_attr, want);
                    c.free(@ptrCast(want));
                    if (matched) return true;
                }
            }
            return false;
        }
        if (c.strcmp(name, "local-link") == 0) {
            if (!tagEq(node, "a") and !tagEq(node, "area")) return false;
            const href = if_dom_get_attr(node, "href") orelse return false;
            if (href[0] == '#') return true;
            if (g_current_url[0] == 0) return false;
            var href_buf: [1024]u8 = undefined;
            var cur_buf: [1024]u8 = undefined;
            const hn = @min(c.strlen(href), href_buf.len - 1);
            _ = c.memcpy(&href_buf, href, hn);
            href_buf[hn] = 0;
            const cn = @min(c.strlen(@as([*:0]const u8, @ptrCast(&g_current_url))), cur_buf.len - 1);
            _ = c.memcpy(&cur_buf, &g_current_url, cn);
            cur_buf[cn] = 0;
            if (findChar(@ptrCast(&href_buf), '#')) |hash| @constCast(hash)[0] = 0;
            if (findChar(@ptrCast(&cur_buf), '#')) |hash| @constCast(hash)[0] = 0;
            if (c.strcmp(@ptrCast(&href_buf), @ptrCast(&cur_buf)) == 0) return true;
            if (findStr(href, "://") == null) {
                const cur_len = c.strlen(@ptrCast(&cur_buf));
                const href_len = c.strlen(@ptrCast(&href_buf));
                if (href_len > 0 and cur_len > href_len) {
                    const tail: [*:0]const u8 = @ptrCast(@as([*]u8, @ptrCast(&cur_buf)) + (cur_len - href_len));
                    if (c.strcmp(tail, @ptrCast(&href_buf)) == 0 and cur_buf[cur_len - href_len - 1] == '/') return true;
                }
            }
            return false;
        }
        if (c.strcmp(name, "playing") == 0) return (tagEq(node, "video") or tagEq(node, "audio")) and (stateBits(node) & 4096) != 0;
        if (c.strcmp(name, "paused") == 0) return (tagEq(node, "video") or tagEq(node, "audio")) and ((stateBits(node) & 8192) != 0 or (stateBits(node) & 4096) == 0);
        if (c.strcmp(name, "muted") == 0) return (tagEq(node, "video") or tagEq(node, "audio")) and ((stateBits(node) & 16384) != 0 or if_dom_get_attr(node, "muted") != null);
        if (c.strcmp(name, "picture-in-picture") == 0) return (stateBits(node) & 32768) != 0;
        if (c.strcmp(name, "seeking") == 0) return (stateBits(node) & 65536) != 0;
        if (c.strcmp(name, "buffering") == 0) return (stateBits(node) & 131072) != 0;
        if (c.strcmp(name, "stalled") == 0) return (stateBits(node) & 262144) != 0;
        if (c.strcmp(name, "-webkit-full-screen") == 0) return (stateBits(node) & 32) != 0;
        if (c.strcmp(name, "target-within") == 0) {
            if (g_target_id[0] == 0) return false;
            var stack: [64]?*const Node = @splat(null);
            var sp: usize = 0;
            stack[sp] = node;
            sp += 1;
            while (sp > 0) {
                sp -= 1;
                const cur = stack[sp] orelse continue;
                if (cur.type == 1) {
                    if (if_dom_get_attr(cur, "id")) |id| {
                        if (c.strcmp(id, @as([*:0]const u8, @ptrCast(&g_target_id))) == 0) return true;
                    }
                }
                var child = cur.first_child;
                while (child) |ch| : (child = ch.next_sibling) {
                    if (sp < stack.len) {
                        stack[sp] = ch;
                        sp += 1;
                    }
                }
            }
            return false;
        }
        if (c.strcmp(name, "open") == 0) return (tagEq(node, "details") or tagEq(node, "dialog")) and if_dom_get_attr(node, "open") != null;
        return false;
    }
    return false;
}
fn prevElement(n: *const Node) ?*const Node {
    var s = n.prev_sibling;
    while (s) |sib| : (s = sib.prev_sibling) if (sib.type == 1) return sib;
    return null;
}
fn selectorMatchesAt(node: *const Node, sel: *const Selector, idx: usize) bool {
    selMemoEnter();
    defer selMemoLeave();
    if (idx < sel.len and selMemoHit(0, node, sel, idx)) return false;
    const cap_before = g_has_cap_hits;
    const result = selectorMatchesAtInner(node, sel, idx);
    if (!result and idx < sel.len and g_has_cap_hits == cap_before) selMemoStore(0, node, sel, idx);
    return result;
}
fn selectorMatchesAtInner(node: *const Node, sel: *const Selector, idx: usize) bool {
    if (idx >= sel.len) return false;
    const comps = sel.compounds orelse return false;
    if (!compoundMatches(node, &comps[idx])) return false;
    if (idx == 0) return true;
    const combs = sel.combinators orelse return false;
    const comb = combs[idx - 1];
    if (comb == '>') {
        const p = node.parent orelse return false;
        return p.type == 1 and selectorMatchesAt(p, sel, idx - 1);
    }
    if (comb == '+') {
        const s = prevElement(node) orelse return false;
        return selectorMatchesAt(s, sel, idx - 1);
    }
    if (comb == '~') {
        var s = prevElement(node);
        while (s) |sib| : (s = prevElement(sib)) {
            if (selectorMatchesAt(sib, sel, idx - 1)) return true;
        }
        return false;
    }
    var p = node.parent;
    while (p) |parent| : (p = parent.parent) {
        if (parent.type == 1 and selectorMatchesAt(parent, sel, idx - 1)) return true;
    }
    return false;
}
export fn if_css_selector_matches(node: ?*const Node, selector: ?[*:0]const u8) callconv(.c) bool {
    const n = node orelse return false;
    const sel_text = selector orelse return false;
    if (n.type != 1) return false;
    var p: [*]const u8 = sel_text;
    var result = false;
    while (true) {
        var sel = Selector{};
        if (!parseSelector(&p, &sel)) break;
        if (sel.len != 0 and selectorMatchesAt(n, &sel, sel.len - 1)) result = true;
        selectorFree(&sel);
        skipSelWs(&p);
        if (p[0] == ',') {
            p += 1;
            continue;
        }
        break;
    }
    return result;
}
fn stripComments(css: [*]const u8, len: usize) ?[*:0]u8 {
    const raw = c.malloc(len + 1) orelse return null;
    const out: [*]u8 = @ptrCast(raw);
    var j: usize = 0;
    var quote: u8 = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        const ch = css[i];
        if (quote != 0) {
            out[j] = ch;
            j += 1;
            if (ch == '\\' and i + 1 < len) {
                i += 1;
                out[j] = css[i];
                j += 1;
            } else if (ch == quote) quote = 0;
            continue;
        }
        if (ch == '"' or ch == '\'') {
            quote = ch;
            out[j] = ch;
            j += 1;
            continue;
        }
        if (ch == '/' and i + 1 < len and css[i + 1] == '*') {
            i += 2;
            while (i + 1 < len and !(css[i] == '*' and css[i + 1] == '/')) i += 1;
            i = if (i + 1 < len) i + 1 else len;
            out[j] = ' ';
            j += 1;
            continue;
        }
        out[j] = ch;
        j += 1;
    }
    out[j] = 0;
    return @ptrCast(out);
}
fn declsFree(decls: ?[*]Decl, n: usize) void {
    if (decls) |items| {
        for (0..n) |i| {
            c.free(@ptrCast(@constCast(items[i].prop)));
            c.free(@ptrCast(@constCast(items[i].value)));
        }
        c.free(@ptrCast(items));
    }
}
fn parseDeclarations(text: [*:0]const u8, out: *?[*]Decl, out_len: *usize) bool {
    var decls: ?[*]Decl = null;
    var len: usize = 0;
    var cap: usize = 0;
    var p: [*]const u8 = text;
    while (p[0] != 0) {
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ';')) p += 1;
        if (p[0] == 0) break;
        const start = p;
        var depth: i32 = 0;
        var quote: u8 = 0;
        while (p[0] != 0) {
            if (quote != 0) {
                if (p[0] == quote) quote = 0;
            } else if (p[0] == '"' or p[0] == '\'') quote = p[0] else if (p[0] == '(') depth += 1 else if (p[0] == ')') {
                if (depth != 0) depth -= 1;
            } else if (p[0] == ';' and depth == 0) break;
            p += 1;
        }
        var colon: ?[*]const u8 = null;
        var d2: i32 = 0;
        var q2: u8 = 0;
        var q: [*]const u8 = start;
        while (@intFromPtr(q) < @intFromPtr(p)) : (q += 1) {
            if (q2 != 0) {
                if (q[0] == q2) q2 = 0;
            } else if (q[0] == '"' or q[0] == '\'') q2 = q[0] else if (q[0] == '(') d2 += 1 else if (q[0] == ')') {
                if (d2 != 0) d2 -= 1;
            } else if (q[0] == ':' and d2 == 0) {
                colon = q;
                break;
            }
        }
        if (colon) |col| {
            const prop = trimDup(start, @intFromPtr(col) - @intFromPtr(start));
            const value = trimDup(col + 1, @intFromPtr(p) - @intFromPtr(col) - 1);
            if (prop != null and value != null and prop.?[0] != 0) {
                var important = false;
                const vn = c.strlen(value.?);
                if (vn >= 10) {
                    var tail: [32]u8 = undefined;
                    var tn: usize = 0;
                    for (0..vn) |vi| {
                        if (isSpace(value.?[vi])) continue;
                        if (tn + 1 >= tail.len) {
                            _ = c.memmove(&tail, @as([*]u8, @ptrCast(&tail)) + 1, tn - 1);
                            tn -= 1;
                        }
                        tail[tn] = lowerCh(value.?[vi]);
                        tn += 1;
                    }
                    tail[tn] = 0;
                    if (tn >= 10 and c.strcmp(@as([*:0]const u8, @ptrCast(&tail)) + tn - 10, "!important") == 0) {
                        important = true;
                        if (lastChar(value.?, '!')) |bang| {
                            bang[0] = 0;
                            var m = c.strlen(value.?);
                            while (m != 0 and isSpace(value.?[m - 1])) {
                                m -= 1;
                                value.?[m] = 0;
                            }
                        }
                    }
                }
                if (c.strncmp(prop.?, "--", 2) != 0) lowerInplace(prop);
                if (len == cap) {
                    const ncap = if (cap != 0) cap * 2 else 8;
                    const raw = c.realloc(@ptrCast(decls), ncap * @sizeOf(Decl)) orelse {
                        c.free(@ptrCast(prop));
                        c.free(@ptrCast(value));
                        declsFree(decls, len);
                        return false;
                    };
                    decls = @ptrCast(@alignCast(raw));
                    cap = ncap;
                }
                const items = decls orelse return false;
                items[len] = .{ .prop = prop, .value = value, .important = important };
                len += 1;
            } else {
                c.free(@ptrCast(prop));
                c.free(@ptrCast(value));
            }
        }
        if (p[0] == ';') p += 1;
    }
    out.* = decls;
    out_len.* = len;
    return true;
}
const CssParser = struct { p: [*]const u8, sheet: *Stylesheet, order: i32 = 0, anon_layer: i32 = 0, nest_depth: usize = 0 };
fn sheetPush(cp: *CssParser, rule: Rule) bool {
    const sheet = cp.sheet;
    if (sheet.len == sheet.cap) {
        const ncap = if (sheet.cap != 0) sheet.cap * 2 else 16;
        const raw = c.realloc(@ptrCast(sheet.rules), ncap * @sizeOf(Rule)) orelse return false;
        sheet.rules = @ptrCast(@alignCast(raw));
        sheet.cap = ncap;
    }
    const rules = sheet.rules orelse return false;
    rules[sheet.len] = rule;
    sheet.len += 1;
    sheet.fp_valid = false;
    sheet.flags_valid = false;
    if (sheet.cached_index != null) {
        ruleIndexFree(sheet.cached_index);
        sheet.cached_index = null;
    }
    return true;
}
fn findBlockEnd(start: [*]const u8) [*]const u8 {
    var p = start;
    var depth: i32 = 1;
    var quote: u8 = 0;
    while (p[0] != 0 and depth != 0) {
        if (quote != 0) {
            if (p[0] == '\\' and p[1] != 0) p += 1 else if (p[0] == quote) quote = 0;
        } else if (p[0] == '"' or p[0] == '\'') quote = p[0] else if (p[0] == '{') depth += 1 else if (p[0] == '}') {
            depth -= 1;
            if (depth == 0) return p;
        }
        p += 1;
    }
    return p;
}
fn mediaLengthTerm(pp: *[*]const u8, depth: usize) f64 {
    if (depth > 128) return -1;
    var p = pp.*;
    while (isSpace(p[0])) p += 1;
    if (c.strncmp(@ptrCast(p), "calc(", 5) == 0) {
        p += 5;
        var v = mediaLengthTerm(&p, depth + 1);
        while (true) {
            while (isSpace(p[0])) p += 1;
            if (p[0] == '+' or p[0] == '-') {
                const sign: f64 = if (p[0] == '-') -1 else 1;
                p += 1;
                v += sign * mediaLengthTerm(&p, depth + 1);
            } else break;
        }
        while (isSpace(p[0])) p += 1;
        if (p[0] == ')') p += 1;
        pp.* = p;
        return v;
    }
    var end: [*]const u8 = p;
    var v = parseDouble(@ptrCast(p), &end);
    if (@intFromPtr(end) == @intFromPtr(p)) {
        pp.* = p;
        return -1;
    }
    while (end[0] != 0 and isSpace(end[0])) end += 1;
    if (c.strncmp(@ptrCast(end), "rem", 3) == 0) {
        v *= 16;
        end += 3;
    } else if (c.strncmp(@ptrCast(end), "em", 2) == 0) {
        v *= 16;
        end += 2;
    } else if (c.strncmp(@ptrCast(end), "px", 2) == 0) end += 2 else if (c.strncmp(@ptrCast(end), "pt", 2) == 0) {
        v *= 96.0 / 72.0;
        end += 2;
    }
    pp.* = end;
    return v;
}
fn mediaLength(p_in: [*]const u8) f32 {
    var p = p_in;
    const v = mediaLengthTerm(&p, 0);
    if (v != v) return -1;
    if (v > 10000000) return 10000000;
    if (v < -10000000) return -10000000;
    return @floatCast(v);
}
fn mediaFeatureNever(name: [*:0]const u8, val: [*:0]const u8) bool {
    if (c.strcmp(name, "prefers-color-scheme") == 0) return c.strcmp(val, "dark") == 0;
    if (c.strcmp(name, "prefers-contrast") == 0) return c.strcmp(val, "more") == 0 or c.strcmp(val, "less") == 0 or c.strcmp(val, "custom") == 0;
    if (c.strcmp(name, "forced-colors") == 0) return c.strcmp(val, "active") == 0;
    if (c.strcmp(name, "prefers-reduced-motion") == 0) return c.strcmp(val, "reduce") == 0;
    if (c.strcmp(name, "prefers-reduced-transparency") == 0) return c.strcmp(val, "reduce") == 0;
    if (c.strcmp(name, "prefers-reduced-data") == 0) return c.strcmp(val, "reduce") == 0;
    if (c.strcmp(name, "hover") == 0 or c.strcmp(name, "any-hover") == 0) return c.strcmp(val, "none") == 0;
    if (c.strcmp(name, "pointer") == 0 or c.strcmp(name, "any-pointer") == 0) return c.strcmp(val, "coarse") == 0 or c.strcmp(val, "none") == 0;
    if (c.strcmp(name, "orientation") == 0) return c.strcmp(val, "portrait") == 0;
    if (c.strcmp(name, "update") == 0) return c.strcmp(val, "none") == 0 or c.strcmp(val, "slow") == 0;
    if (c.strcmp(name, "scripting") == 0) return c.strcmp(val, "none") == 0 or c.strcmp(val, "initial-only") == 0;
    if (c.strcmp(name, "display-mode") == 0) return c.strcmp(val, "browser") != 0;
    if (c.strcmp(name, "inverted-colors") == 0) return c.strcmp(val, "inverted") == 0;
    if (c.strcmp(name, "monochrome") == 0) return c.strcmp(val, "0") != 0;
    if (c.strcmp(name, "color-gamut") == 0) return c.strcmp(val, "p3") == 0 or c.strcmp(val, "rec2020") == 0;
    if (c.strcmp(name, "dynamic-range") == 0) return c.strcmp(val, "high") == 0;
    if (c.strcmp(name, "grid") == 0) return c.strcmp(val, "1") == 0;
    return false;
}
fn mediaFeatureValue(name_in: [*:0]const u8, val: [*:0]const u8, alt: *MediaAlt) void {
    var name = name_in;
    if (c.strcmp(name, "min-inline-size") == 0) name = "min-width" else if (c.strcmp(name, "max-inline-size") == 0) name = "max-width" else if (c.strcmp(name, "inline-size") == 0) name = "width" else if (c.strcmp(name, "min-block-size") == 0) name = "min-height" else if (c.strcmp(name, "max-block-size") == 0) name = "max-height" else if (c.strcmp(name, "block-size") == 0) name = "height";
    const v = mediaLength(val);
    if (c.strcmp(name, "min-width") == 0) {
        if (v < 0) alt.never = true else if (v > alt.min_w) alt.min_w = v;
    } else if (c.strcmp(name, "max-width") == 0) {
        if (v < 0) alt.never = true else if (alt.max_w < 0 or v < alt.max_w) alt.max_w = v;
    } else if (c.strcmp(name, "min-height") == 0) {
        if (v < 0) alt.never = true else if (v > alt.min_h) alt.min_h = v;
    } else if (c.strcmp(name, "max-height") == 0) {
        if (v < 0) alt.never = true else if (alt.max_h < 0 or v < alt.max_h) alt.max_h = v;
    } else if (c.strcmp(name, "width") == 0) {
        if (v < 0) alt.never = true else {
            if (v > alt.min_w) alt.min_w = v;
            if (alt.max_w < 0 or v < alt.max_w) alt.max_w = v;
        }
    } else if (c.strcmp(name, "height") == 0) {
        if (v < 0) alt.never = true else {
            if (v > alt.min_h) alt.min_h = v;
            if (alt.max_h < 0 or v < alt.max_h) alt.max_h = v;
        }
    } else if (c.strcmp(name, "min-device-width") == 0 or c.strcmp(name, "min-device-height") == 0 or c.strcmp(name, "max-device-width") == 0 or c.strcmp(name, "max-device-height") == 0 or c.strcmp(name, "device-width") == 0 or c.strcmp(name, "device-height") == 0) {
        if (v < 0) alt.never = true;
    } else if (c.strcmp(name, "orientation") == 0) {
        if (c.strcmp(val, "portrait") == 0) alt.orientation = 0 else if (c.strcmp(val, "landscape") == 0) alt.orientation = 1 else alt.never = true;
    } else if (c.strcmp(name, "aspect-ratio") == 0 or c.strcmp(name, "min-aspect-ratio") == 0 or c.strcmp(name, "max-aspect-ratio") == 0 or c.strcmp(name, "device-aspect-ratio") == 0 or c.strcmp(name, "min-device-aspect-ratio") == 0 or c.strcmp(name, "max-device-aspect-ratio") == 0) {
        var endp: [*]const u8 = val;
        const a = parseDouble(val, &endp);
        var ratio = a;
        if (@intFromPtr(endp) == @intFromPtr(val)) alt.never = true;
        while (endp[0] != 0 and isSpace(endp[0])) endp += 1;
        if (endp[0] == '/') {
            endp += 1;
            var end2: [*]const u8 = endp;
            const b = parseDouble(@ptrCast(endp), &end2);
            if (@intFromPtr(end2) == @intFromPtr(endp)) alt.never = true else if (b > 0) ratio = a / b else alt.never = true;
        }
        if (!(ratio > 0) or ratio > 1.0e15) alt.never = true else if (name[0] == 'm' and name[1] == 'i') {
            if (ratio > alt.min_aspect) alt.min_aspect = @floatCast(ratio);
        } else if (name[0] == 'm' and name[1] == 'a') {
            if (alt.max_aspect < 0 or ratio < alt.max_aspect) alt.max_aspect = @floatCast(ratio);
        } else {
            if (ratio > alt.min_aspect) alt.min_aspect = @floatCast(ratio);
            if (alt.max_aspect < 0 or ratio < alt.max_aspect) alt.max_aspect = @floatCast(ratio);
        }
    } else if (c.strcmp(name, "prefers-color-scheme") == 0) {
        if (c.strcmp(val, "dark") == 0) {
            if (!g_env_dark) alt.never = true;
        } else if (c.strcmp(val, "light") == 0) {
            if (g_env_dark) alt.never = true;
        } else if (c.strcmp(val, "no-preference") != 0) alt.never = true;
    } else if (c.strcmp(name, "prefers-contrast") == 0) {
        if (c.strcmp(val, "no-preference") != 0) alt.never = true;
    } else if (c.strcmp(name, "forced-colors") == 0) {
        if (c.strcmp(val, "none") != 0) alt.never = true;
    } else if (c.strcmp(name, "prefers-reduced-motion") == 0) {
        if (c.strcmp(val, "reduce") == 0) {
            if (!g_env_reduced_motion) alt.never = true;
        } else if (c.strcmp(val, "no-preference") == 0) {
            if (g_env_reduced_motion) alt.never = true;
        } else alt.never = true;
    } else if (c.strcmp(name, "prefers-reduced-transparency") == 0 or c.strcmp(name, "prefers-reduced-data") == 0) {
        if (c.strcmp(val, "no-preference") != 0) alt.never = true;
    } else if (c.strcmp(name, "hover") == 0 or c.strcmp(name, "any-hover") == 0) {
        const none = if (c.strcmp(name, "any-hover") == 0) envAnyHoverNone() else g_env_hover_none;
        if (c.strcmp(val, "hover") == 0) {
            if (none) alt.never = true;
        } else if (c.strcmp(val, "none") == 0) {
            if (!none) alt.never = true;
        } else alt.never = true;
    } else if (c.strcmp(name, "pointer") == 0 or c.strcmp(name, "any-pointer") == 0) {
        const coarse = if (c.strcmp(name, "any-pointer") == 0) envAnyPointerCoarse() else g_env_pointer_coarse;
        if (c.strcmp(val, "fine") == 0) {
            if (coarse) alt.never = true;
        } else if (c.strcmp(val, "coarse") == 0) {
            if (!coarse) alt.never = true;
        } else if (c.strcmp(val, "none") == 0) alt.never = true else alt.never = true;
    } else if (c.strcmp(name, "update") == 0) {
        if (c.strcmp(val, "fast") != 0) alt.never = true;
    } else if (c.strcmp(name, "scripting") == 0) {
        if (c.strcmp(val, "enabled") != 0) alt.never = true;
    } else if (c.strcmp(name, "display-mode") == 0) {
        if (c.strcmp(val, "browser") != 0) alt.never = true;
    } else if (c.strcmp(name, "inverted-colors") == 0) {
        if (c.strcmp(val, "none") != 0) alt.never = true;
    } else if (c.strcmp(name, "monochrome") == 0) {
        if (c.strcmp(val, "0") != 0) alt.never = true;
    } else if (c.strcmp(name, "color") == 0) {
        var endp: [*]const u8 = val;
        const bits = parseDouble(val, &endp);
        if (@intFromPtr(endp) == @intFromPtr(val) or !(bits >= 0) or bits > 8) alt.never = true;
    } else if (c.strcmp(name, "color-index") == 0) {
        if (c.strcmp(val, "0") != 0) alt.never = true;
    } else if (c.strcmp(name, "color-gamut") == 0) {
        if (c.strcmp(val, "srgb") != 0) alt.never = true;
    } else if (c.strcmp(name, "dynamic-range") == 0 or c.strcmp(name, "video-dynamic-range") == 0) {
        if (c.strcmp(val, "standard") != 0) alt.never = true;
    } else if (c.strcmp(name, "grid") == 0) {
        if (c.strcmp(val, "0") != 0) alt.never = true;
    } else if (c.strcmp(name, "resolution") == 0 or c.strcmp(name, "min-resolution") == 0 or c.strcmp(name, "max-resolution") == 0) {
        var endp: [*]const u8 = val;
        var res = parseDouble(val, &endp);
        if (@intFromPtr(endp) == @intFromPtr(val) or !(res >= 0)) alt.never = true;
        if (findStr(val, "dpi") != null) res /= 96.0;
        if (findStr(val, "dpcm") != null) res = res * 2.54 / 96.0;
        const assumed: f64 = 2.0;
        if (c.strncmp(name, "min-", 4) == 0) {
            if (assumed < res) alt.never = true;
        } else if (c.strncmp(name, "max-", 4) == 0) {
            if (assumed > res) alt.never = true;
        } else if (@abs(assumed - res) > 0.01) alt.never = true;
    } else if (c.strcmp(name, "scan") == 0) {
        alt.never = true;
    } else if (c.strcmp(name, "overflow-block") == 0) {
        if (c.strcmp(val, "scroll") != 0) alt.never = true;
    } else if (c.strcmp(name, "overflow-inline") == 0) {
        if (c.strcmp(val, "scroll") != 0) alt.never = true;
    } else if (c.strcmp(name, "environment-blending") == 0) {
        if (c.strcmp(val, "opaque") != 0) alt.never = true;
    } else if (c.strcmp(name, "nav-controls") == 0) {
        if (c.strcmp(val, "none") != 0) alt.never = true;
    } else if (c.strcmp(name, "video-color-gamut") == 0) {
        if (c.strcmp(val, "srgb") != 0) alt.never = true;
    } else {
        alt.never = true;
    }
}
fn mediaRangeFeature(inner: [*:0]const u8, alt: *MediaAlt) bool {
    var parts: [5][96]u8 = undefined;
    var nparts: usize = 0;
    var p: [*]const u8 = inner;
    while (p[0] != 0 and nparts < 5) {
        while (isSpace(p[0])) p += 1;
        if (p[0] == 0) break;
        const start = p;
        if ((p[0] == '<' or p[0] == '>' or p[0] == '=') and p[1] == '=') {
            p += 2;
        } else if (p[0] == '<' or p[0] == '>' or p[0] == '=') {
            p += 1;
        } else {
            while (p[0] != 0 and !isSpace(p[0]) and p[0] != '<' and p[0] != '>' and p[0] != '=') p += 1;
        }
        var n = @intFromPtr(p) - @intFromPtr(start);
        if (n >= 96) n = 95;
        _ = c.memcpy(&parts[nparts], start, n);
        parts[nparts][n] = 0;
        nparts += 1;
    }
    const is_op = struct {
        fn f(tok: [*:0]const u8) bool {
            return c.strcmp(tok, "<") == 0 or c.strcmp(tok, ">") == 0 or c.strcmp(tok, "<=") == 0 or c.strcmp(tok, ">=") == 0 or c.strcmp(tok, "=") == 0;
        }
    }.f;
    const apply = struct {
        fn f(feature: [*:0]const u8, op: [*:0]const u8, value_text: [*:0]const u8, flipped: bool, a: *MediaAlt) void {
            var effective = op;
            if (flipped) {
                if (c.strcmp(op, "<") == 0) effective = ">" else if (c.strcmp(op, ">") == 0) effective = "<" else if (c.strcmp(op, "<=") == 0) effective = ">=" else if (c.strcmp(op, ">=") == 0) effective = "<=";
            }
            const is_w = c.strcmp(feature, "width") == 0 or c.strcmp(feature, "inline-size") == 0;
            const is_h = c.strcmp(feature, "height") == 0 or c.strcmp(feature, "block-size") == 0;
            const is_aspect = c.strcmp(feature, "aspect-ratio") == 0;
            if (!is_w and !is_h and !is_aspect) {
                a.never = true;
                return;
            }
            var v: f32 = 0;
            if (is_aspect) {
                var endp: [*]const u8 = value_text;
                const num = parseDouble(value_text, &endp);
                if (@intFromPtr(endp) == @intFromPtr(value_text) or !(num >= 0) or num > 1.0e15) a.never = true;
                v = @floatCast(num);
                while (endp[0] != 0 and isSpace(endp[0])) endp += 1;
                if (endp[0] == '/') {
                    endp += 1;
                    var end2: [*]const u8 = endp;
                    const den = parseDouble(@ptrCast(endp), &end2);
                    const quot = if (den > 0) num / den else -1;
                    if (@intFromPtr(end2) != @intFromPtr(endp) and quot >= 0 and quot <= 1.0e15) v = @floatCast(quot) else a.never = true;
                }
            } else {
                v = mediaLength(value_text);
                if (v < 0) {
                    a.never = true;
                    return;
                }
            }
            const eps: f32 = 0.001;
            if (c.strcmp(effective, ">") == 0) {
                if (is_w and v + eps > a.min_w) a.min_w = v + eps;
                if (is_h and v + eps > a.min_h) a.min_h = v + eps;
                if (is_aspect and v + eps > a.min_aspect) a.min_aspect = v + eps;
            } else if (c.strcmp(effective, ">=") == 0) {
                if (is_w and v > a.min_w) a.min_w = v;
                if (is_h and v > a.min_h) a.min_h = v;
                if (is_aspect and v > a.min_aspect) a.min_aspect = v;
            } else if (c.strcmp(effective, "<") == 0) {
                if (is_w and (a.max_w < 0 or v - eps < a.max_w)) a.max_w = v - eps;
                if (is_h and (a.max_h < 0 or v - eps < a.max_h)) a.max_h = v - eps;
                if (is_aspect and (a.max_aspect < 0 or v - eps < a.max_aspect)) a.max_aspect = v - eps;
            } else if (c.strcmp(effective, "<=") == 0) {
                if (is_w and (a.max_w < 0 or v < a.max_w)) a.max_w = v;
                if (is_h and (a.max_h < 0 or v < a.max_h)) a.max_h = v;
                if (is_aspect and (a.max_aspect < 0 or v < a.max_aspect)) a.max_aspect = v;
            } else {
                if (is_w) {
                    if (v > a.min_w) a.min_w = v;
                    if (a.max_w < 0 or v < a.max_w) a.max_w = v;
                }
                if (is_h) {
                    if (v > a.min_h) a.min_h = v;
                    if (a.max_h < 0 or v < a.max_h) a.max_h = v;
                }
                if (is_aspect) {
                    if (v > a.min_aspect) a.min_aspect = v;
                    if (a.max_aspect < 0 or v < a.max_aspect) a.max_aspect = v;
                }
            }
        }
    }.f;
    if (nparts == 3 and is_op(tokenZ96(&parts, 1))) {
        if (c.strcmp(tokenZ96(&parts, 0), "width") == 0 or c.strcmp(tokenZ96(&parts, 0), "height") == 0 or c.strcmp(tokenZ96(&parts, 0), "inline-size") == 0 or c.strcmp(tokenZ96(&parts, 0), "block-size") == 0 or c.strcmp(tokenZ96(&parts, 0), "aspect-ratio") == 0) {
            apply(tokenZ96(&parts, 0), tokenZ96(&parts, 1), tokenZ96(&parts, 2), false, alt);
        } else if (c.strcmp(tokenZ96(&parts, 2), "width") == 0 or c.strcmp(tokenZ96(&parts, 2), "height") == 0 or c.strcmp(tokenZ96(&parts, 2), "inline-size") == 0 or c.strcmp(tokenZ96(&parts, 2), "block-size") == 0 or c.strcmp(tokenZ96(&parts, 2), "aspect-ratio") == 0) {
            apply(tokenZ96(&parts, 2), tokenZ96(&parts, 1), tokenZ96(&parts, 0), true, alt);
        } else {
            alt.never = true;
        }
        return true;
    }
    if (nparts == 5 and is_op(tokenZ96(&parts, 1)) and is_op(tokenZ96(&parts, 3))) {
        apply(tokenZ96(&parts, 2), tokenZ96(&parts, 1), tokenZ96(&parts, 0), true, alt);
        apply(tokenZ96(&parts, 2), tokenZ96(&parts, 3), tokenZ96(&parts, 4), false, alt);
        return true;
    }
    return false;
}
fn tokenZ96(parts: [*][96]u8, i: usize) [*:0]const u8 {
    return @ptrCast(&parts[i]);
}
fn parseMediaFeatureInner(inner: [*:0]const u8, alt: *MediaAlt, rec_depth: usize) void {
    if (rec_depth > 256) {
        alt.never = true;
        return;
    }
    var text: [*]const u8 = inner;
    while (isSpace(text[0])) text += 1;
    if (c.strncmp(@ptrCast(text), "not ", 4) == 0 or c.strncmp(@ptrCast(text), "not(", 4) == 0) {
        if (rec_depth >= 256) {
            alt.never = true;
            return;
        }
        var sub = MediaAlt{};
        parseMediaFeatureInner(@ptrCast(text + 3), &sub, rec_depth + 1);
        if (!sub.never and sub.min_w == 0 and sub.max_w < 0 and sub.min_h == 0 and sub.max_h < 0 and sub.orientation < 0) {
            alt.never = true;
        }
        return;
    }
    if (findChar(inner, '(') != null) {
        var p: [*]const u8 = inner;
        var found = false;
        while (findChar(@ptrCast(p), '(')) |paren| {
            var depth: i32 = 1;
            var q = paren + 1;
            const start = q;
            while (q[0] != 0 and depth != 0) {
                if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                    depth -= 1;
                    if (depth == 0) break;
                }
                q += 1;
            }
            const sub_text = xstrndup(start, @intFromPtr(q) - @intFromPtr(start));
            if (sub_text) |st| {
                parseMediaFeatureInner(st, alt, rec_depth + 1);
                c.free(@ptrCast(st));
                found = true;
            }
            p = if (q[0] == ')') q + 1 else q;
        }
        if (found) return;
    }
    if (findChar(inner, ':')) |colon| {
        var name_buf: [64]u8 = undefined;
        var nstart: usize = 0;
        var nlen = @intFromPtr(colon) - @intFromPtr(inner);
        while (nstart < nlen and isSpace(inner[nstart])) nstart += 1;
        while (nlen > nstart and isSpace(inner[nlen - 1])) nlen -= 1;
        if (nlen - nstart >= name_buf.len) {
            alt.never = true;
            return;
        }
        _ = c.memcpy(&name_buf, inner + nstart, nlen - nstart);
        name_buf[nlen - nstart] = 0;
        var val_buf: [128]u8 = undefined;
        var vp: [*]const u8 = colon + 1;
        while (isSpace(vp[0])) vp += 1;
        var vlen = c.strlen(@ptrCast(vp));
        while (vlen != 0 and isSpace(vp[vlen - 1])) vlen -= 1;
        if (vlen >= val_buf.len) vlen = val_buf.len - 1;
        _ = c.memcpy(&val_buf, vp, vlen);
        val_buf[vlen] = 0;
        mediaFeatureValue(@ptrCast(&name_buf), @ptrCast(&val_buf), alt);
        return;
    }
    if (mediaRangeFeature(inner, alt)) return;
    var name_buf: [64]u8 = undefined;
    var nstart: usize = 0;
    var nlen = c.strlen(inner);
    while (nstart < nlen and isSpace(inner[nstart])) nstart += 1;
    while (nlen > nstart and isSpace(inner[nlen - 1])) nlen -= 1;
    if (nlen - nstart >= name_buf.len or nlen == nstart) {
        alt.never = true;
        return;
    }
    _ = c.memcpy(&name_buf, inner + nstart, nlen - nstart);
    name_buf[nlen - nstart] = 0;
    const namez: [*:0]const u8 = @ptrCast(&name_buf);
    if ((c.strcmp(namez, "hover") == 0 and g_env_hover_none) or (c.strcmp(namez, "any-hover") == 0 and envAnyHoverNone())) {
        alt.never = true;
        return;
    }
    const truthy = [_][*:0]const u8{ "hover", "any-hover", "pointer", "any-pointer", "color", "width", "height", "inline-size", "block-size", "aspect-ratio", "resolution", "update", "scripting" };
    for (truthy) |t| if (c.strcmp(namez, t) == 0) return;
    alt.never = true;
}
fn parseMediaAlt2(alt_text: [*:0]const u8) MediaAlt {
    var alt = MediaAlt{};
    var text: [*]const u8 = alt_text;
    while (isSpace(text[0])) text += 1;
    if (c.strncmp(@ptrCast(text), "not ", 4) == 0 or c.strncmp(@ptrCast(text), "not(", 4) == 0) {
        alt.negate = true;
        text += 3;
        while (isSpace(text[0])) text += 1;
    }
    if (c.strncmp(@ptrCast(text), "only ", 5) == 0) text += 5;
    while (isSpace(text[0])) text += 1;
    if (text[0] != 0 and text[0] != '(') {
        var word: [32]u8 = undefined;
        var wi: usize = 0;
        while (text[0] != 0 and (isAlnum(text[0]) or text[0] == '-') and wi + 1 < word.len) : (text += 1) {
            word[wi] = text[0];
            wi += 1;
        }
        word[wi] = 0;
        const wordz: [*:0]const u8 = @ptrCast(&word);
        if (c.strcmp(wordz, "screen") == 0) alt.media_type = 1 else if (c.strcmp(wordz, "print") == 0) alt.media_type = 2 else if (c.strcmp(wordz, "all") != 0) alt.never = true;
    }
    var p: [*]const u8 = text;
    while (findChar(@ptrCast(p), '(')) |paren| {
        var depth: i32 = 1;
        var q = paren + 1;
        const start = q;
        while (q[0] != 0 and depth != 0) {
            if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                depth -= 1;
                if (depth == 0) break;
            }
            q += 1;
        }
        if (depth != 0) {
            alt.never = true;
            break;
        }
        const inner = xstrndup(start, @intFromPtr(q) - @intFromPtr(start));
        if (inner) |innerz| {
            parseMediaFeatureInner(innerz, &alt, 0);
            c.free(@ptrCast(innerz));
        }
        p = q + 1;
    }
    return alt;
}
fn intersectAlt(a: MediaAlt, b: MediaAlt) MediaAlt {
    var out = a;
    if (b.never) out.never = true;
    if (b.min_w > out.min_w) out.min_w = b.min_w;
    if (b.max_w >= 0 and (out.max_w < 0 or b.max_w < out.max_w)) out.max_w = b.max_w;
    if (b.min_h > out.min_h) out.min_h = b.min_h;
    if (b.max_h >= 0 and (out.max_h < 0 or b.max_h < out.max_h)) out.max_h = b.max_h;
    if (b.min_aspect > out.min_aspect) out.min_aspect = b.min_aspect;
    if (b.max_aspect >= 0 and (out.max_aspect < 0 or b.max_aspect < out.max_aspect)) out.max_aspect = b.max_aspect;
    if (b.orientation >= 0) {
        if (out.orientation >= 0 and out.orientation != b.orientation) out.never = true;
        out.orientation = b.orientation;
    }
    if (b.media_type != 0) {
        if (out.media_type != 0 and out.media_type != b.media_type) out.never = true;
        out.media_type = b.media_type;
    }
    if (b.negate) out.never = true;
    return out;
}
fn parseMediaPreludeInto(prelude: [*:0]const u8, tmpl: *Rule, comptime is_container: bool) void {
    const low = xstrdup(prelude) orelse return;
    defer c.free(@ptrCast(low));
    lowerInplace(low);
    var new_alts: ?[*]MediaAlt = null;
    var n_new: usize = 0;
    var cap_new: usize = 0;
    var p: [*]const u8 = low;
    while (true) {
        const start = p;
        var depth: i32 = 0;
        while (p[0] != 0) {
            if (p[0] == '(') depth += 1 else if (p[0] == ')') {
                if (depth != 0) depth -= 1;
            } else if (p[0] == ',' and depth == 0) break;
            p += 1;
        }
        const alt_text = trimDup(start, @intFromPtr(p) - @intFromPtr(start));
        if (alt_text) |atz| {
            const alt = parseMediaAlt2(atz);
            c.free(@ptrCast(atz));
            if (n_new == cap_new) {
                const ncap = if (cap_new != 0) cap_new * 2 else 4;
                const raw = c.realloc(@ptrCast(new_alts), ncap * @sizeOf(MediaAlt)) orelse return;
                new_alts = @ptrCast(@alignCast(raw));
                cap_new = ncap;
            }
            if (new_alts) |arr| {
                arr[n_new] = alt;
                n_new += 1;
            }
        }
        if (p[0] == ',') {
            p += 1;
            continue;
        }
        break;
    }
    _ = is_container;
    const cur_nalt = tmpl.nalt;
    if (cur_nalt == 0) {
        tmpl.alts = new_alts;
        tmpl.nalt = n_new;
        if (n_new == 1 and new_alts != null and !new_alts.?[0].negate) {
            tmpl.min_w = new_alts.?[0].min_w;
            tmpl.max_w = new_alts.?[0].max_w;
            tmpl.min_h = new_alts.?[0].min_h;
            tmpl.max_h = new_alts.?[0].max_h;
            tmpl.media_never = new_alts.?[0].never;
        }
        return;
    }
    const old_alts = tmpl.alts;
    const old_n = cur_nalt;
    var merged: ?[*]MediaAlt = null;
    var n_merged: usize = 0;
    var cap_merged: usize = 0;
    if (old_alts) |oa| {
        if (new_alts) |na| {
            for (0..old_n) |i| {
                for (0..n_new) |j| {
                    if (oa[i].negate or na[j].negate) continue;
                    if (n_merged == cap_merged) {
                        const ncap = if (cap_merged != 0) cap_merged * 2 else 4;
                        const raw = c.realloc(@ptrCast(merged), ncap * @sizeOf(MediaAlt)) orelse return;
                        merged = @ptrCast(@alignCast(raw));
                        cap_merged = ncap;
                    }
                    if (merged) |arr| {
                        arr[n_merged] = intersectAlt(oa[i], na[j]);
                        n_merged += 1;
                    }
                }
            }
        }
    }
    c.free(@ptrCast(old_alts));
    c.free(@ptrCast(new_alts));
    tmpl.alts = merged;
    tmpl.nalt = n_merged;
    if (n_merged == 0) tmpl.media_never = true;
}
fn parseMediaPrelude(prelude: [*:0]const u8, tmpl: *Rule) void {
    parseMediaPreludeInto(prelude, tmpl, false);
}
fn layerParentLen(name: [*:0]const u8) usize {
    var last: usize = 0;
    var i: usize = 0;
    while (name[i] != 0) : (i += 1) {
        if (name[i] == '.') last = i;
    }
    return last;
}
fn layerDepthOf(name: [*:0]const u8) u16 {
    var depth: u16 = 1;
    var i: usize = 0;
    while (name[i] != 0) : (i += 1) {
        if (name[i] == '.' and depth < 1000) depth += 1;
    }
    return depth;
}
fn layerNameHash(name: [*:0]const u8) usize {
    var h: usize = 5381;
    var i: usize = 0;
    while (name[i] != 0) : (i += 1) h = h *% 33 +% name[i];
    return h;
}
fn layerHashRebuild(sheet: *Stylesheet) void {
    var cap: usize = 64;
    while (cap < (sheet.nlayer + 1) * 2) cap *= 2;
    if (sheet.layer_hash != null and sheet.layer_hash_cap >= cap) {
        const table = sheet.layer_hash.?;
        for (0..sheet.layer_hash_cap) |i| table[i] = -1;
    } else {
        const raw = c.calloc(cap, @sizeOf(i32)) orelse {
            sheet.layer_hash_dirty = true;
            return;
        };
        c.free(@ptrCast(sheet.layer_hash));
        sheet.layer_hash = @ptrCast(@alignCast(raw));
        sheet.layer_hash_cap = cap;
        for (0..cap) |i| sheet.layer_hash.?[i] = -1;
    }
    const table = sheet.layer_hash orelse return;
    const names = sheet.layer_names orelse return;
    for (0..sheet.nlayer) |i| {
        const nm = names[i] orelse continue;
        var slot = layerNameHash(nm) & (sheet.layer_hash_cap - 1);
        while (table[slot] >= 0) slot = (slot + 1) & (sheet.layer_hash_cap - 1);
        table[slot] = @intCast(i);
    }
    sheet.layer_hash_dirty = false;
}
fn layerHashFind(sheet: *Stylesheet, name: [*:0]const u8) i32 {
    if (sheet.layer_hash_dirty or sheet.layer_hash == null or sheet.layer_hash_cap == 0) {
        if (sheet.nlayer > 0) layerHashRebuild(sheet);
        if (sheet.layer_hash_dirty or sheet.layer_hash == null or sheet.layer_hash_cap == 0) {
            const names0 = sheet.layer_names orelse return -1;
            for (0..sheet.nlayer) |i| {
                if (names0[i] != null and c.strcmp(names0[i].?, name) == 0) return @intCast(i);
            }
            return -1;
        }
    }
    const table = sheet.layer_hash.?;
    const names = sheet.layer_names orelse return -1;
    var slot = layerNameHash(name) & (sheet.layer_hash_cap - 1);
    var probes: usize = 0;
    while (table[slot] >= 0 and probes < sheet.layer_hash_cap) : (probes += 1) {
        const idx: usize = @intCast(table[slot]);
        if (idx >= sheet.nlayer) break;
        if (names[idx] != null and c.strcmp(names[idx].?, name) == 0) return @intCast(idx);
        slot = (slot + 1) & (sheet.layer_hash_cap - 1);
    }
    return -1;
}
fn layerIndex(cp: *CssParser, name: [*:0]const u8) i32 {
    return layerIndexDepth(cp, name, 0);
}
fn layerIndexDepth(cp: *CssParser, name: [*:0]const u8, rec_depth: usize) i32 {
    if (rec_depth > 1024 or c.strlen(name) > 8192) return -1;
    const sheet = cp.sheet;
    const found = layerHashFind(sheet, name);
    if (found >= 0) return found;
    const parent_len = layerParentLen(name);
    var parent_idx: i32 = -1;
    if (parent_len > 0) {
        const parent = xstrndup(name, parent_len) orelse return -1;
        parent_idx = layerIndexDepth(cp, parent, rec_depth + 1);
        c.free(@ptrCast(parent));
        if (parent_idx < 0) return -1;
        const again = layerHashFind(sheet, name);
        if (again >= 0) return again;
    }
    const depth = layerDepthOf(name);
    if (sheet.nlayer >= 262144) return -1;
    if (sheet.nlayer == sheet.layer_cap) {
        const ncap = if (sheet.layer_cap != 0) sheet.layer_cap * 2 else 8;
        const raw = c.realloc(@ptrCast(sheet.layer_names), ncap * @sizeOf(?[*:0]u8)) orelse return -1;
        sheet.layer_names = @ptrCast(@alignCast(raw));
        const rawk = c.realloc(@ptrCast(sheet.layer_keys), ncap * @sizeOf(LayerKey)) orelse return -1;
        sheet.layer_keys = @ptrCast(@alignCast(rawk));
        const rawc = c.realloc(@ptrCast(sheet.layer_child_counts), ncap * @sizeOf(i32)) orelse return -1;
        sheet.layer_child_counts = @ptrCast(@alignCast(rawc));
        for (sheet.layer_cap..ncap) |i| sheet.layer_child_counts.?[i] = 0;
        sheet.layer_cap = ncap;
    }
    const names = sheet.layer_names orelse return -1;
    const keys = sheet.layer_keys orelse return -1;
    const counts = sheet.layer_child_counts orelse return -1;
    const name_dup = xstrdup(name) orelse return -1;
    var rank: i32 = 0;
    if (parent_idx >= 0) {
        rank = counts[@intCast(parent_idx)];
        counts[@intCast(parent_idx)] += 1;
    } else {
        rank = sheet.layer_top_count;
        sheet.layer_top_count += 1;
    }
    var lk = LayerKey{ .depth = depth, .seq = @intCast(sheet.nlayer), .parent = parent_idx, .rank = rank, .sheet = @intFromPtr(sheet) };
    if (parent_idx >= 0) {
        const pk = keys[@intCast(parent_idx)];
        lk.key = pk.key;
        lk.extra = pk.extra;
        lk.depth = pk.depth + 1;
    } else {
        lk.depth = 1;
    }
    if (depth >= 1 and depth <= 48) lk.key[depth - 1] = rank;
    if (depth > 48 and depth <= 256) lk.extra[depth - 49] = rank;
    names[sheet.nlayer] = name_dup;
    keys[sheet.nlayer] = lk;
    counts[sheet.nlayer] = 0;
    sheet.nlayer += 1;
    sheet.fp_valid = false;
    if (sheet.layer_hash_dirty or sheet.layer_hash_cap < sheet.nlayer * 2) {
        layerHashRebuild(sheet);
    } else if (sheet.layer_hash) |table| {
        var slot = layerNameHash(name) & (sheet.layer_hash_cap - 1);
        var probes: usize = 0;
        while (table[slot] >= 0 and probes < sheet.layer_hash_cap) : (probes += 1) slot = (slot + 1) & (sheet.layer_hash_cap - 1);
        if (probes < sheet.layer_hash_cap) {
            table[slot] = @intCast(sheet.nlayer - 1);
        } else sheet.layer_hash_dirty = true;
    }
    return @intCast(sheet.nlayer - 1);
}
fn layerApply(cp: *CssParser, inner: *Rule, full: [*:0]const u8) void {
    const idx = layerIndex(cp, full);
    c.free(@ptrCast(inner.layer_path));
    inner.layer_path = xstrdup(full);
    if (idx >= 0) {
        if (cp.sheet.layer_keys) |keys| inner.layer = keys[@intCast(idx)];
    }
}
fn layerJoinPathAlloc(prefix: ?[*:0]const u8, name: [*:0]const u8) ?[*:0]u8 {
    const pre = prefix orelse return xstrdup(name);
    const plen = c.strlen(pre);
    const nlen = c.strlen(name);
    const raw = c.malloc(plen + 1 + nlen + 1) orelse return null;
    const buf: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(buf, pre, plen);
    buf[plen] = '.';
    _ = c.memcpy(buf + plen + 1, name, nlen + 1);
    return @ptrCast(buf);
}
fn registerLayerNames(cp: *CssParser, prelude: [*:0]const u8, prefix: ?[*:0]const u8) void {
    var p: [*]const u8 = prelude;
    while (p[0] != 0) {
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ',')) p += 1;
        if (p[0] == 0) break;
        const start = p;
        while (p[0] != 0 and p[0] != ',' and !isSpace(p[0])) p += 1;
        const name = trimDup(start, @intFromPtr(p) - @intFromPtr(start));
        if (name) |nz| {
            if (prefix) |pre| {
                if (layerJoinPathAlloc(pre, nz)) |full| {
                    _ = layerIndex(cp, full);
                    c.free(@ptrCast(full));
                }
            } else {
                _ = layerIndex(cp, nz);
            }
            c.free(@ptrCast(nz));
        }
    }
}
fn combineSelectorText(parent: ?[*:0]const u8, child: [*:0]const u8) ?[*:0]u8 {
    const par = parent orelse return xstrdup(child);
    var child_trim: [*:0]const u8 = child;
    while (isSpace(child_trim[0])) child_trim += 1;
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    const has_amp = findChar(child_trim, '&') != null;
    const has_scope = containsStr(child_trim, ":scope");
    if (!has_amp and !has_scope) {
        var i: usize = 0;
        while (par[i] != 0) : (i += 1) _ = if_buf_append_char(&buf, par[i]);
        _ = if_buf_append_char(&buf, ' ');
        i = 0;
        while (child_trim[i] != 0) : (i += 1) _ = if_buf_append_char(&buf, child_trim[i]);
        return xstrdup(if_buf_cstr(&buf) orelse "");
    }
    var i: usize = 0;
    while (child_trim[i] != 0) {
        if (child_trim[i] == '&') {
            const prefix = ":is(";
            for (prefix) |ch| _ = if_buf_append_char(&buf, ch);
            var j: usize = 0;
            while (par[j] != 0) : (j += 1) _ = if_buf_append_char(&buf, par[j]);
            _ = if_buf_append_char(&buf, ')');
            i += 1;
        } else if (c.strncmp(@ptrCast(child_trim + i), ":scope", 6) == 0 and !isIdentChar(child_trim[i + 6])) {
            const prefix = ":is(";
            for (prefix) |ch| _ = if_buf_append_char(&buf, ch);
            var j: usize = 0;
            while (par[j] != 0) : (j += 1) _ = if_buf_append_char(&buf, par[j]);
            _ = if_buf_append_char(&buf, ')');
            if (c.strncmp(par, ":where(", 7) == 0) {
                const suffix = ":nth-child(n)";
                for (suffix) |ch| _ = if_buf_append_char(&buf, ch);
            }
            i += 6;
        } else {
            _ = if_buf_append_char(&buf, child_trim[i]);
            i += 1;
        }
    }
    return xstrdup(if_buf_cstr(&buf) orelse "");
}
fn pushStyleRule(cp: *CssParser, tmpl: Rule, sel_text: [*:0]const u8, decl_text: [*:0]const u8) void {
    var p: [*]const u8 = sel_text;
    var sels: ?[*]Selector = null;
    var nsel: usize = 0;
    var scap: usize = 0;
    var ok = true;
    while (true) {
        skipSelWs(&p);
        if (p[0] == 0) break;
        var sel = Selector{};
        if (!parseSelector(&p, &sel)) {
            ok = false;
            break;
        }
        if (nsel == scap) {
            const ncap = if (scap != 0) scap * 2 else 4;
            const raw = c.realloc(@ptrCast(sels), ncap * @sizeOf(Selector)) orelse {
                selectorFree(&sel);
                ok = false;
                break;
            };
            sels = @ptrCast(@alignCast(raw));
            scap = ncap;
        }
        const items = sels orelse {
            selectorFree(&sel);
            ok = false;
            break;
        };
        items[nsel] = sel;
        nsel += 1;
        skipSelWs(&p);
        if (p[0] == ',') {
            p += 1;
            continue;
        }
        break;
    }
    if (!ok or nsel == 0) {
        if (sels) |items| {
            for (0..nsel) |i| selectorFree(&items[i]);
            c.free(@ptrCast(items));
        }
        return;
    }
    var decls: ?[*]Decl = null;
    var ndecl: usize = 0;
    _ = parseDeclarations(decl_text, &decls, &ndecl);
    var rule = cloneRuleTemplate(tmpl);
    rule.sels = sels;
    rule.nsel = nsel;
    rule.decls = decls;
    rule.ndecl = ndecl;
    rule.order = cp.order;
    cp.order += 1;
    if (!sheetPush(cp, rule)) {
        if (sels) |items| {
            for (0..nsel) |i| selectorFree(&items[i]);
            c.free(@ptrCast(items));
        }
        declsFree(decls, ndecl);
        freeRuleTemplate(&rule);
    }
}
fn processStyleBody(cp: *CssParser, tmpl: Rule, sel_text: [*:0]const u8, body: [*:0]const u8) void {
    if (cp.nest_depth >= 64) return;
    cp.nest_depth += 1;
    defer cp.nest_depth -= 1;
    var decl_buf: abi.Buf = undefined;
    if_buf_init(&decl_buf);
    defer if_buf_free(&decl_buf);
    var p: [*]const u8 = body;
    while (true) {
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ';')) p += 1;
        if (p[0] == 0) break;
        const start = p;
        var depth_paren: i32 = 0;
        var quote: u8 = 0;
        var terminator: u8 = 0;
        while (p[0] != 0) {
            if (quote != 0) {
                if (p[0] == '\\' and p[1] != 0) p += 1 else if (p[0] == quote) quote = 0;
            } else if (p[0] == '"' or p[0] == '\'') quote = p[0] else if (p[0] == '(' or p[0] == '[') depth_paren += 1 else if (p[0] == ')' or p[0] == ']') {
                if (depth_paren != 0) depth_paren -= 1;
            } else if (depth_paren == 0 and (p[0] == '{' or p[0] == ';')) {
                terminator = p[0];
                break;
            }
            p += 1;
        }
        const segment = trimDup(start, @intFromPtr(p) - @intFromPtr(start));
        if (terminator == '{') {
            if (decl_buf.len > 0) {
                pushStyleRule(cp, tmpl, sel_text, if_buf_cstr(&decl_buf) orelse "");
                if_buf_free(&decl_buf);
                if_buf_init(&decl_buf);
            }
            const end = findBlockEnd(p + 1);
            const inner_body = xstrndup(p + 1, @intFromPtr(end) - @intFromPtr(p) - 1);
            if (segment) |seg| {
                if (seg[0] == '@') {
                    var at_text: abi.Buf = undefined;
                    if_buf_init(&at_text);
                    var i: usize = 0;
                    while (seg[i] != 0) : (i += 1) _ = if_buf_append_char(&at_text, seg[i]);
                    _ = if_buf_append_char(&at_text, '{');
                    if (inner_body) |ib| {
                        i = 0;
                        while (ib[i] != 0) : (i += 1) _ = if_buf_append_char(&at_text, ib[i]);
                    }
                    _ = if_buf_append_char(&at_text, '}');
                    const saved = cp.p;
                    cp.p = if_buf_cstr(&at_text) orelse "";
                    parseAtRule(cp, tmpl, sel_text);
                    cp.p = saved;
                    if_buf_free(&at_text);
                } else if (inner_body) |ib| {
                    const combined = combineSelectorText(sel_text, seg);
                    if (combined) |comb| {
                        processStyleBody(cp, tmpl, comb, ib);
                        c.free(@ptrCast(comb));
                    }
                }
            }
            c.free(@ptrCast(inner_body));
            p = if (end[0] == '}') end + 1 else end;
        } else {
            if (segment) |seg| {
                if (seg[0] == '@') {
                    const saved = cp.p;
                    var at_text: abi.Buf = undefined;
                    if_buf_init(&at_text);
                    var i: usize = 0;
                    while (seg[i] != 0) : (i += 1) _ = if_buf_append_char(&at_text, seg[i]);
                    _ = if_buf_append_char(&at_text, ';');
                    cp.p = if_buf_cstr(&at_text) orelse "";
                    parseAtRule(cp, tmpl, sel_text);
                    cp.p = saved;
                    if_buf_free(&at_text);
                } else if (seg[0] != 0) {
                    var i: usize = 0;
                    while (seg[i] != 0) : (i += 1) _ = if_buf_append_char(&decl_buf, seg[i]);
                    _ = if_buf_append_char(&decl_buf, ';');
                }
            }
            if (p[0] == ';') p += 1;
            if (p[0] == 0) {
                c.free(@ptrCast(segment));
                break;
            }
        }
        c.free(@ptrCast(segment));
    }
    if (decl_buf.len > 0) {
        pushStyleRule(cp, tmpl, sel_text, if_buf_cstr(&decl_buf) orelse "");
    }
}
fn parseRuleList(cp: *CssParser, tmpl: Rule, parent_sel: ?[*:0]const u8) void {
    while (true) {
        var p = cp.p;
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ';')) p += 1;
        cp.p = p;
        if (p[0] == 0 or p[0] == '}') return;
        if (p[0] == '@') {
            parseAtRule(cp, tmpl, parent_sel);
            continue;
        }
        const sel_start = p;
        var depth_paren: i32 = 0;
        var quote: u8 = 0;
        while (p[0] != 0) {
            if (quote != 0) {
                if (p[0] == '\\' and p[1] != 0) p += 1 else if (p[0] == quote) quote = 0;
            } else if (p[0] == '"' or p[0] == '\'') quote = p[0] else if (p[0] == '(' or p[0] == '[') depth_paren += 1 else if (p[0] == ')' or p[0] == ']') {
                if (depth_paren != 0) depth_paren -= 1;
            } else if (depth_paren == 0 and (p[0] == '{' or p[0] == '}' or p[0] == ';')) break;
            p += 1;
        }
        if (p[0] != '{') {
            cp.p = if (p[0] == ';') p + 1 else p;
            if (p[0] == 0 or p[0] == '}') return;
            continue;
        }
        const sel_text_raw = trimDup(sel_start, @intFromPtr(p) - @intFromPtr(sel_start));
        const end = findBlockEnd(p + 1);
        const body = xstrndup(p + 1, @intFromPtr(end) - @intFromPtr(p) - 1);
        cp.p = if (end[0] == '}') end + 1 else end;
        if (sel_text_raw) |sel_raw| {
            const combined = combineSelectorText(parent_sel, sel_raw);
            if (combined) |comb| {
                if (body) |bodyz| processStyleBody(cp, tmpl, comb, bodyz);
                c.free(@ptrCast(comb));
            }
            c.free(@ptrCast(sel_raw));
        }
        c.free(@ptrCast(body));
    }
}
fn pseudoNameKnown(name: [*:0]const u8) bool {
    const known = [_][*:0]const u8{ "active", "any-hover", "any-link", "any-pointer", "autofill", "buffering", "checked", "default", "defined", "dir", "disabled", "empty", "enabled", "first-child", "first-of-type", "focus", "focus-visible", "focus-within", "fullscreen", "has", "heading", "host", "host-context", "hover", "in-range", "indeterminate", "invalid", "is", "lang", "last-child", "last-of-type", "link", "local-link", "matches", "modal", "muted", "not", "nth-child", "nth-col", "nth-last-child", "nth-last-col", "nth-last-of-type", "nth-of-type", "only-child", "only-of-type", "open", "optional", "out-of-range", "paused", "picture-in-picture", "placeholder-shown", "playing", "popover-open", "read-only", "read-write", "required", "root", "scope", "seeking", "stalled", "target", "target-within", "user-invalid", "user-valid", "valid", "visited", "where", "before", "after", "first-line", "first-letter", "marker", "placeholder", "selection", "backdrop", "file-selector-button", "grammar-error", "spelling-error", "target-text", "highlight", "view-transition", "picker-icon", "part", "slotted", "first", "last", "left", "right", "blank", "nth", "-webkit-autofill", "-webkit-full-screen" };
    for (known) |k| if (c.strcmp(name, k) == 0) return true;
    return false;
}
fn selectorPseudosKnown(sel: *const Selector, depth: usize) bool {
    if (depth > 16) return false;
    const comps = sel.compounds orelse return false;
    for (0..sel.len) |ci| {
        const items = comps[ci].items orelse continue;
        for (0..comps[ci].len) |ii| {
            const it = &items[ii];
            if (it.kind == 4 or it.kind == 5) {
                const name = it.name orelse return false;
                if (!pseudoNameKnown(name)) return false;
            }
            if (it.sub_sels) |ss| {
                for (0..it.sub_sel_len) |j| if (!selectorPseudosKnown(&ss[j], depth + 1)) return false;
            }
        }
    }
    return true;
}
fn supportsKnownProperty(prop: [*:0]const u8) bool {
    const known = [_][*:0]const u8{
        "display", "position", "width", "height", "min-width", "max-width", "min-height", "max-height", "margin", "padding", "color", "background", "background-color", "background-image", "background-size", "background-position", "background-repeat", "background-clip", "font", "font-size", "font-weight", "font-family", "font-style", "line-height", "text-align", "flex", "flex-direction", "flex-wrap", "flex-grow", "flex-shrink", "flex-basis", "justify-content", "align-items", "align-self", "align-content", "justify-items", "justify-self", "place-items", "place-content", "place-self", "gap", "row-gap", "column-gap", "grid", "grid-template-columns", "grid-template-rows", "grid-template-areas", "grid-template", "grid-column", "grid-row", "grid-area", "grid-auto-flow", "grid-auto-columns", "grid-auto-rows", "order", "border", "border-radius", "border-width", "border-color", "border-style", "box-sizing", "box-shadow", "text-shadow", "opacity", "visibility", "overflow", "overflow-x", "overflow-y", "float", "clear", "transform", "transform-origin", "translate", "rotate", "scale", "transition", "animation", "filter", "backdrop-filter", "clip-path", "mask", "mask-image", "object-fit", "object-position", "aspect-ratio", "inset", "top", "left", "right", "bottom", "z-index", "white-space", "word-break", "overflow-wrap", "text-overflow", "vertical-align", "content", "cursor", "pointer-events", "user-select", "direction", "writing-mode", "letter-spacing", "word-spacing", "text-decoration", "text-transform", "list-style", "outline", "resize", "scroll-behavior", "touch-action", "will-change", "contain", "container-type", "container-name", "accent-color", "color-scheme", "forced-color-adjust", "print-color-adjust", "text-wrap", "text-wrap-mode", "text-wrap-style", "field-sizing", "interpolate-size", "anchor-name", "position-anchor", "position-area", "position-try", "anchor-scope", "view-timeline", "view-timeline-name", "view-timeline-axis", "view-timeline-inset", "scroll-timeline", "scroll-timeline-name", "scroll-timeline-axis", "animation-timeline", "animation-range", "animation-range-start", "animation-range-end", "animation-composition", "timeline-scope", "transition-behavior", "interpolate-size", "text-box", "margin-trim", "hanging-punctuation", "initial-letter", "ruby-align", "scrollbar-gutter", "overlay", "view-transition-class", "font-variation-settings", "font-feature-settings", "font-kerning", "font-palette", "hyphens", "tab-size", "text-indent", "text-justify", "line-clamp", "column-count", "column-width", "columns", "break-inside", "page-break-inside", "isolation", "mix-blend-mode", "background-blend-mode", "shape-outside", "clip", "src", "unicode-range", "font-display", "size", "quotes", "counter-reset", "counter-increment", "border-collapse", "border-spacing", "table-layout", "caption-side", "empty-cells", "box-decoration-break", "text-size-adjust", "appearance", "caret-color", "scrollbar-width", "scrollbar-color", "overscroll-behavior", "scroll-snap-type", "scroll-snap-align", "inset-inline", "inset-block", "margin-inline", "margin-block", "padding-inline", "padding-block", "inline-size", "block-size", "min-inline-size", "max-inline-size", "min-block-size", "max-block-size", "border-inline", "border-block", "overflow-inline", "overflow-block", "text-align-last", "text-underline-offset", "text-decoration-thickness", "font-optical-sizing", "font-stretch", "font-variant", "font-variant-ligatures", "font-synthesis", "text-rendering", "image-rendering", "object-view-box", "perspective", "perspective-origin", "transform-style", "backface-visibility", "transform-box", "offset-path", "offset-distance", "offset-rotate", "d", "cx", "cy", "r", "x", "y", "fill", "stroke", "stroke-width",
    };
    for (known) |k| if (c.strcmp(prop, k) == 0) return true;
    if (c.strncmp(prop, "margin-", 7) == 0 or c.strncmp(prop, "padding-", 8) == 0 or c.strncmp(prop, "border-", 7) == 0 or c.strncmp(prop, "background-", 11) == 0 or c.strncmp(prop, "font-", 5) == 0 or c.strncmp(prop, "text-", 5) == 0 or c.strncmp(prop, "grid-", 5) == 0 or c.strncmp(prop, "flex-", 5) == 0 or c.strncmp(prop, "animation-", 10) == 0 or c.strncmp(prop, "transition-", 11) == 0 or c.strncmp(prop, "mask-", 5) == 0 or c.strncmp(prop, "scroll-", 7) == 0 or c.strncmp(prop, "column-", 7) == 0 or c.strncmp(prop, "inset-", 6) == 0 or c.strncmp(prop, "overflow-", 9) == 0 or c.strncmp(prop, "list-style-", 11) == 0 or c.strncmp(prop, "outline-", 8) == 0 or c.strncmp(prop, "counter-", 8) == 0 or c.strncmp(prop, "view-transition-", 16) == 0) return true;
    const webkit_known = [_][*:0]const u8{ "-webkit-line-clamp", "-webkit-box-orient", "-webkit-box-direction", "-webkit-box-pack", "-webkit-box-align", "-webkit-box-flex", "-webkit-transform", "-webkit-transition", "-webkit-animation", "-webkit-appearance", "-webkit-text-size-adjust", "-webkit-tap-highlight-color", "-webkit-font-smoothing", "-webkit-backdrop-filter", "-webkit-mask-image", "-webkit-background-clip", "-webkit-text-fill-color", "-webkit-text-stroke", "-webkit-overflow-scrolling", "-webkit-user-select", "-webkit-flex", "-webkit-align-items", "-webkit-justify-content", "-webkit-box-sizing", "-webkit-border-radius" };
    for (webkit_known) |k| if (c.strcmp(prop, k) == 0) return true;
    return initialComputedValue(prop) != null;
}
fn supportsEval(text_in: [*:0]const u8) bool {
    return supportsEvalDepth(text_in, 0);
}
fn supportsEvalDepth(text_in: [*:0]const u8, rec_depth: usize) bool {
    if (rec_depth > 256) return false;
    if (c.strlen(text_in) > 16384) return false;
    var text: [*]const u8 = text_in;
    while (isSpace(text[0])) text += 1;
    var end_trim = c.strlen(@ptrCast(text));
    while (end_trim != 0 and isSpace(text[end_trim - 1])) end_trim -= 1;
    if (end_trim == 0) return false;
    const trimmed = xstrndup(text, end_trim) orelse return false;
    defer c.free(@ptrCast(trimmed));
    text = trimmed;
    if (c.strncmp(@ptrCast(text), "not ", 4) == 0 or c.strncmp(@ptrCast(text), "not(", 4) == 0) {
        return !supportsEvalDepth(@ptrCast(text + 3), rec_depth + 1);
    }
    var depth: i32 = 0;
    var i: usize = 0;
    while (text[i] != 0) : (i += 1) {
        if (text[i] == '(') depth += 1 else if (text[i] == ')') depth -= 1 else if (depth == 0 and isSpace(text[i])) {
            if (c.strncmp(@ptrCast(text + i + 1), "and ", 4) == 0 or c.strncmp(@ptrCast(text + i + 1), "and(", 4) == 0) {
                const left = xstrndup(text, i) orelse return false;
                defer c.free(@ptrCast(left));
                return supportsEvalDepth(left, rec_depth + 1) and supportsEvalDepth(@ptrCast(text + i + 4), rec_depth + 1);
            }
            if (c.strncmp(@ptrCast(text + i + 1), "or ", 3) == 0 or c.strncmp(@ptrCast(text + i + 1), "or(", 3) == 0) {
                const left = xstrndup(text, i) orelse return false;
                defer c.free(@ptrCast(left));
                return supportsEvalDepth(left, rec_depth + 1) or supportsEvalDepth(@ptrCast(text + i + 3), rec_depth + 1);
            }
        }
    }
    if (text[0] == '(') {
        var d: i32 = 0;
        var j: usize = 0;
        var wraps = false;
        while (text[j] != 0) : (j += 1) {
            if (text[j] == '(') d += 1 else if (text[j] == ')') {
                d -= 1;
                if (d == 0 and text[j + 1] == 0) wraps = true;
            }
        }
        if (wraps) {
            const inner = xstrndup(text + 1, c.strlen(@ptrCast(text)) - 2) orelse return false;
            defer c.free(@ptrCast(inner));
            if (findChar(inner, ':') == null) return supportsEvalDepth(inner, rec_depth + 1);
            if (findChar(inner, '(') != null and findChar(inner, ':') != null) {
                const colon = findChar(inner, ':').?;
                const paren = findChar(inner, '(').?;
                if (@intFromPtr(paren) < @intFromPtr(colon)) return supportsEvalDepth(inner, rec_depth + 1);
            }
            const colon = findChar(inner, ':').?;
            const prop_raw = trimDup(inner, @intFromPtr(colon) - @intFromPtr(inner)) orelse return false;
            defer c.free(@ptrCast(prop_raw));
            lowerInplace(prop_raw);
            if (c.strncmp(prop_raw, "--", 2) == 0) return true;
            if (!supportsKnownProperty(prop_raw)) return false;
            const value_raw = trimDup(colon + 1, c.strlen(@ptrCast(colon + 1))) orelse return false;
            defer c.free(@ptrCast(value_raw));
            lowerInplace(value_raw);
            if (value_raw[0] == 0) return false;
            if (c.strcmp(prop_raw, "display") == 0) {
                const vals = [_][*:0]const u8{ "block", "inline", "inline-block", "flex", "inline-flex", "grid", "inline-grid", "none", "contents", "table", "inline-table", "table-row", "table-cell", "table-row-group", "table-header-group", "table-footer-group", "table-caption", "table-column", "table-column-group", "list-item", "flow-root", "ruby", "ruby-base", "ruby-text", "run-in", "-webkit-box", "-webkit-flex", "-ms-flexbox", "-ms-grid" };
                for (vals) |v| if (c.strcmp(value_raw, v) == 0) return true;
                return containsStr(value_raw, "flow") or containsStr(value_raw, "flex") or containsStr(value_raw, "grid");
            }
            if (c.strcmp(prop_raw, "position") == 0) {
                const vals = [_][*:0]const u8{ "static", "relative", "absolute", "fixed", "sticky", "-webkit-sticky" };
                for (vals) |v| if (c.strcmp(value_raw, v) == 0) return true;
                return false;
            }
            if (containsStr(value_raw, "var(")) return true;
            return true;
        }
    }
    if (c.strncmp(@ptrCast(text), "selector(", 9) == 0) {
        if (c.strlen(@ptrCast(text)) < 10) return false;
        const inner = xstrndup(text + 9, c.strlen(@ptrCast(text)) - 10) orelse return false;
        defer c.free(@ptrCast(inner));
        var p: [*]const u8 = inner;
        var ok = true;
        var any_sel = false;
        while (true) {
            skipSelWs(&p);
            if (p[0] == 0) break;
            var sel = Selector{};
            if (!parseSelector(&p, &sel)) {
                selectorFree(&sel);
                ok = false;
                break;
            }
            any_sel = true;
            if (!selectorPseudosKnown(&sel, 0)) ok = false;
            selectorFree(&sel);
            skipSelWs(&p);
            if (p[0] == ',') {
                p += 1;
                continue;
            }
            if (p[0] != 0) ok = false;
            break;
        }
        return ok and any_sel;
    }
    if (c.strncmp(@ptrCast(text), "at-rule(", 8) == 0) {
        if (c.strlen(@ptrCast(text)) < 9) return false;
        const inner = trimDup(text + 8, c.strlen(@ptrCast(text)) - 9) orelse return false;
        defer c.free(@ptrCast(inner));
        const known = [_][*:0]const u8{ "@media", "@supports", "@layer", "@container", "@scope", "@property", "@counter-style", "@keyframes", "@-webkit-keyframes", "@font-face", "@import", "@charset", "@namespace", "@position-try" };
        for (known) |k| if (c.strcmp(inner, k) == 0) return true;
        return false;
    }
    if (c.strncmp(@ptrCast(text), "font-tech(", 10) == 0 or c.strncmp(@ptrCast(text), "font-format(", 12) == 0) return false;
    return false;
}
fn supportsOk(prelude: ?[*:0]u8) bool {
    const pre = prelude orelse return true;
    const low = xstrdup(pre) orelse return true;
    defer c.free(@ptrCast(low));
    lowerInplace(low);
    return supportsEval(low);
}

fn parenInner(open: [*]const u8, out_end: *[*]const u8) ?[*:0]u8 {
    var d: i32 = 1;
    var q = open + 1;
    const sel_start = q;
    while (q[0] != 0 and d != 0) {
        if (q[0] == '(') d += 1 else if (q[0] == ')') {
            d -= 1;
            if (d == 0) break;
        }
        q += 1;
    }
    out_end.* = if (q[0] == ')') q + 1 else q;
    return trimDup(sel_start, @intFromPtr(q) - @intFromPtr(sel_start));
}
fn joinScopeLimit(old: ?[*:0]u8, limit: [*:0]const u8) ?[*:0]u8 {
    const prev = old orelse return xstrdup(limit);
    const need = c.strlen(prev) + c.strlen(limit) + 2;
    const raw = c.malloc(need) orelse return old;
    const buf: [*]u8 = @ptrCast(raw);
    _ = c.snprintf(@ptrCast(buf), need, "%s\x02%s", prev, limit);
    c.free(@ptrCast(old));
    return @ptrCast(buf);
}
fn parseContainerPrelude(inner: *Rule, pre: [*:0]const u8) void {
    const trimmed = trimDup(pre, c.strlen(pre)) orelse return;
    defer c.free(@ptrCast(trimmed));
    if (trimmed[0] == 0) return;
    inner.cont_queries = joinScopeLimit(inner.cont_queries, trimmed);
}
fn parseAtRule(cp: *CssParser, tmpl: Rule, parent_sel: ?[*:0]const u8) void {
    if (cp.nest_depth >= 64) {
        var sp: [*]const u8 = cp.p;
        var sdepth: i32 = 0;
        var squote: u8 = 0;
        while (sp[0] != 0) {
            if (squote != 0) {
                if (sp[0] == '\\' and sp[1] != 0) sp += 1 else if (sp[0] == squote) squote = 0;
            } else if (sp[0] == '"' or sp[0] == '\'') squote = sp[0] else if (sp[0] == '(') sdepth += 1 else if (sp[0] == ')') {
                if (sdepth != 0) sdepth -= 1;
            } else if (sdepth == 0 and (sp[0] == '{' or sp[0] == ';' or sp[0] == '}')) break;
            sp += 1;
        }
        if (sp[0] == '{') {
            const send = findBlockEnd(sp + 1);
            cp.p = if (send[0] == '}') send + 1 else send;
        } else cp.p = if (sp[0] == ';') sp + 1 else sp;
        return;
    }
    cp.nest_depth += 1;
    defer cp.nest_depth -= 1;
    var p: [*]const u8 = cp.p + 1;
    const name = parseIdent(&p);
    lowerInplace(name);
    const start = p;
    var depth: i32 = 0;
    var quote: u8 = 0;
    while (p[0] != 0) {
        if (quote != 0) {
            if (p[0] == '\\' and p[1] != 0) p += 1 else if (p[0] == quote) quote = 0;
        } else if (p[0] == '"' or p[0] == '\'') quote = p[0] else if (p[0] == '(') depth += 1 else if (p[0] == ')') {
            if (depth != 0) depth -= 1;
        } else if (depth == 0 and (p[0] == '{' or p[0] == ';' or p[0] == '}')) break;
        p += 1;
    }
    const prelude = trimDup(start, @intFromPtr(p) - @intFromPtr(start));
    const rule_name: [*:0]const u8 = if (name) |n| n else "";
    if (p[0] == '{') {
        const end = findBlockEnd(p + 1);
        const body = xstrndup(p + 1, @intFromPtr(end) - @intFromPtr(p) - 1);
        cp.p = if (end[0] == '}') end + 1 else end;
        if (body) |bodyz| {
            defer c.free(@ptrCast(bodyz));
            if (c.strcmp(rule_name, "media") == 0) {
                var inner = cloneRuleTemplate(tmpl);
                if (prelude) |pre| parseMediaPrelude(pre, &inner);
                if (parent_sel) |ps| {
                    processStyleBody(cp, inner, ps, bodyz);
                } else {
                    const saved = cp.p;
                    cp.p = bodyz;
                    parseRuleList(cp, inner, null);
                    cp.p = saved;
                }
                freeRuleTemplate(&inner);
            } else if (c.strcmp(rule_name, "container") == 0) {
                var inner = cloneRuleTemplate(tmpl);
                if (prelude) |pre| {
                    parseContainerPrelude(&inner, pre);
                    if (parent_sel) |ps| {
                        processStyleBody(cp, inner, ps, bodyz);
                    } else {
                        const saved = cp.p;
                        cp.p = bodyz;
                        parseRuleList(cp, inner, null);
                        cp.p = saved;
                    }
                }
                freeRuleTemplate(&inner);
            } else if (c.strcmp(rule_name, "supports") == 0) {
                if (supportsOk(prelude)) {
                    if (parent_sel) |ps| {
                        processStyleBody(cp, tmpl, ps, bodyz);
                    } else {
                        const saved = cp.p;
                        cp.p = bodyz;
                        parseRuleList(cp, tmpl, null);
                        cp.p = saved;
                    }
                }
            } else if (c.strcmp(rule_name, "layer") == 0) {
                var inner = cloneRuleTemplate(tmpl);
                if (prelude != null and prelude.?[0] != 0) {
                    var name_end: usize = 0;
                    while (prelude.?[name_end] != 0 and prelude.?[name_end] != ',' and !isSpace(prelude.?[name_end])) name_end += 1;
                    const lname = trimDup(prelude.?, name_end) orelse xstrdup("");
                    if (lname) |ln| {
                        if (layerJoinPathAlloc(tmpl.layer_path, ln)) |full| {
                            layerApply(cp, &inner, full);
                            c.free(@ptrCast(full));
                        }
                        c.free(@ptrCast(ln));
                    }
                } else {
                    cp.anon_layer += 1;
                    var anon: [32]u8 = undefined;
                    _ = c.snprintf(&anon, anon.len, "\x01anon-%d", cp.anon_layer);
                    if (layerJoinPathAlloc(tmpl.layer_path, @ptrCast(&anon))) |full| {
                        layerApply(cp, &inner, full);
                        c.free(@ptrCast(full));
                    }
                }
                if (parent_sel) |ps| {
                    processStyleBody(cp, inner, ps, bodyz);
                } else {
                    const saved = cp.p;
                    cp.p = bodyz;
                    parseRuleList(cp, inner, null);
                    cp.p = saved;
                }
                freeRuleTemplate(&inner);
            } else if (c.strcmp(rule_name, "scope") == 0) {
                var scope_root: ?[*:0]u8 = null;
                var inner = cloneRuleTemplate(tmpl);
                if (prelude) |pre| {
                    var rest: [*]const u8 = pre;
                    while (isSpace(rest[0])) rest += 1;
                    if (rest[0] == '(') {
                        var endp: [*]const u8 = rest;
                        scope_root = parenInner(rest, &endp);
                        rest = endp;
                        while (isSpace(rest[0])) rest += 1;
                    }
                    if (c.strncmp(@ptrCast(rest), "to", 2) == 0 and !isIdentChar(rest[2])) {
                        rest += 2;
                        while (isSpace(rest[0])) rest += 1;
                        if (rest[0] == '(') {
                            var endp: [*]const u8 = rest;
                            const limit = parenInner(rest, &endp);
                            if (limit) |lim| {
                                inner.scope_limit = joinScopeLimit(inner.scope_limit, lim);
                                c.free(@ptrCast(lim));
                            }
                        }
                    }
                }
                var wrapped_root: ?[*:0]u8 = null;
                if (scope_root) |sr| {
                    inner.scope_root = joinScopeLimit(inner.scope_root, sr);
                    const need = c.strlen(sr) + 9;
                    if (c.malloc(need)) |raw| {
                        const buf: [*]u8 = @ptrCast(raw);
                        _ = c.snprintf(@ptrCast(buf), need, ":where(%s)", sr);
                        wrapped_root = @ptrCast(buf);
                    }
                } else if (parent_sel) |ps| {
                    inner.scope_root = joinScopeLimit(inner.scope_root, ps);
                }
                const effective_parent: ?[*:0]const u8 = if (wrapped_root) |wr| wr else parent_sel;
                if (effective_parent) |ep| {
                    processStyleBody(cp, inner, ep, bodyz);
                } else {
                    const saved = cp.p;
                    cp.p = bodyz;
                    parseRuleList(cp, inner, null);
                    cp.p = saved;
                }
                c.free(@ptrCast(wrapped_root));
                c.free(@ptrCast(scope_root));
                freeRuleTemplate(&inner);
            } else if (c.strcmp(rule_name, "illca-shadow") == 0) {
                var inner = cloneRuleTemplate(tmpl);
                if (prelude) |pre| inner.shadow_id = atoiZ(pre);
                if (parent_sel) |ps| {
                    processStyleBody(cp, inner, ps, bodyz);
                } else {
                    const saved = cp.p;
                    cp.p = bodyz;
                    parseRuleList(cp, inner, null);
                    cp.p = saved;
                }
                freeRuleTemplate(&inner);
            } else if (c.strcmp(rule_name, "counter-style") == 0) {
                if (prelude) |pre| {
                    var name_end: usize = 0;
                    while (pre[name_end] != 0 and !isSpace(pre[name_end])) name_end += 1;
                    if (name_end > 0) {
                        const cs_name = trimDup(pre, name_end);
                        if (cs_name) |cn| {
                            counterStyleRegister(@intFromPtr(cp.sheet), cn, bodyz);
                            sheetRegStore(cp.sheet, 0, cn, bodyz);
                            c.free(@ptrCast(cn));
                        }
                    }
                }
            } else if (c.strcmp(rule_name, "position-try") == 0) {
                if (prelude) |pre| {
                    var name_end: usize = 0;
                    while (pre[name_end] != 0 and !isSpace(pre[name_end])) name_end += 1;
                    if (name_end > 0) {
                        const pt_name = trimDup(pre, name_end);
                        if (pt_name) |pn| {
                            namedTextRegister(&g_position_tries, @intFromPtr(cp.sheet), pn, bodyz);
                            sheetRegStore(cp.sheet, 1, pn, bodyz);
                            c.free(@ptrCast(pn));
                            g_counter_anchor_present = true;
                        }
                    }
                }
            } else if (c.strcmp(rule_name, "property") == 0) {
                if (prelude) |pre| {
                    var decls: ?[*]Decl = null;
                    var ndecl: usize = 0;
                    _ = parseDeclarations(bodyz, &decls, &ndecl);
                    var initial: ?[*:0]u8 = null;
                    var inherits = true;
                    if (decls) |items| {
                        for (0..ndecl) |i| {
                            if (items[i].prop != null and c.strcmp(items[i].prop.?, "initial-value") == 0 and items[i].value != null) initial = xstrdup(items[i].value.?);
                            if (items[i].prop != null and c.strcmp(items[i].prop.?, "inherits") == 0 and items[i].value != null and valueEq(items[i].value.?, "false")) inherits = false;
                        }
                    }
                    declsFree(decls, ndecl);
                    const sheet = cp.sheet;
                    if (sheet.nprop == sheet.prop_cap) {
                        const ncap = if (sheet.prop_cap != 0) sheet.prop_cap * 2 else 8;
                        const raw = c.realloc(@ptrCast(sheet.props), ncap * @sizeOf(RegisteredProp)) orelse null;
                        if (raw) |r| {
                            sheet.props = @ptrCast(@alignCast(r));
                            sheet.prop_cap = ncap;
                        }
                    }
                    if (sheet.props) |props| {
                        if (sheet.nprop < sheet.prop_cap) {
                            props[sheet.nprop] = .{ .name = xstrdup(pre), .initial = initial, .inherits = inherits };
                            sheet.nprop += 1;
                            sheet.fp_valid = false;
                        }
                    }
                }
            }
        }
    } else if (p[0] == ';') {
        cp.p = p + 1;
        if (c.strcmp(rule_name, "layer") == 0 and prelude != null) {
            registerLayerNames(cp, prelude.?, tmpl.layer_path);
        }
    } else {
        cp.p = p;
    }
    c.free(@ptrCast(name));
    c.free(@ptrCast(prelude));
}

const CssImport = extern struct {
    url: [1024]u8,
    layer: [128]u8,
    supports: [512]u8,
    media: [512]u8,
    has_layer: bool,
    layer_anonymous: bool,
};
fn copyImportField(dst: [*]u8, cap: usize, src: [*]const u8, n_in: usize) void {
    var a: usize = 0;
    var n = n_in;
    while (a < n and isSpace(src[a])) a += 1;
    while (n > a and isSpace(src[n - 1])) n -= 1;
    const m = @min(n - a, cap - 1);
    _ = c.memcpy(dst, src + a, m);
    dst[m] = 0;
}
export fn if_css_parse_imports(css: ?[*]const u8, len: usize, out: ?[*]CssImport, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const input = css orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    len_ptr.* = 0;
    const clean = stripComments(input, len) orelse return abi.ERR_OOM;
    defer c.free(@ptrCast(clean));
    var p: [*]const u8 = clean;
    var count: usize = 0;
    while (true) {
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ';')) p += 1;
        if (p[0] == 0) break;
        if (p[0] != '@') break;
        var name_p: [*]const u8 = p + 1;
        const name = parseIdent(&name_p);
        lowerInplace(name);
        const rule_name: [*:0]const u8 = if (name) |n| n else "";
        const is_import = c.strcmp(rule_name, "import") == 0;
        const is_charset = c.strcmp(rule_name, "charset") == 0;
        const is_layer_stmt = c.strcmp(rule_name, "layer") == 0;
        var q = name_p;
        var depth: i32 = 0;
        var quote: u8 = 0;
        while (q[0] != 0) {
            if (quote != 0) {
                if (q[0] == '\\' and q[1] != 0) q += 1 else if (q[0] == quote) quote = 0;
            } else if (q[0] == '"' or q[0] == '\'') quote = q[0] else if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                if (depth != 0) depth -= 1;
            } else if (depth == 0 and (q[0] == ';' or q[0] == '{')) break;
            q += 1;
        }
        if (is_import and q[0] == ';') {
            var imp = CssImport{ .url = @splat(0), .layer = @splat(0), .supports = @splat(0), .media = @splat(0), .has_layer = false, .layer_anonymous = false };
            var r = name_p;
            while (isSpace(r[0])) r += 1;
            var url_ok = false;
            if (c.strncmp(@ptrCast(r), "url(", 4) == 0 or c.strncmp(@ptrCast(r), "URL(", 4) == 0) {
                r += 4;
                while (isSpace(r[0])) r += 1;
                if (r[0] == '"' or r[0] == '\'') {
                    const qt = r[0];
                    r += 1;
                    const start = r;
                    while (r[0] != 0 and r[0] != qt) r += 1;
                    copyImportField(&imp.url, imp.url.len, start, @intFromPtr(r) - @intFromPtr(start));
                    if (r[0] == qt) r += 1;
                    while (isSpace(r[0])) r += 1;
                    if (r[0] == ')') r += 1;
                    url_ok = true;
                } else {
                    const start = r;
                    while (r[0] != 0 and r[0] != ')') r += 1;
                    copyImportField(&imp.url, imp.url.len, start, @intFromPtr(r) - @intFromPtr(start));
                    if (r[0] == ')') r += 1;
                    url_ok = true;
                }
            } else if (r[0] == '"' or r[0] == '\'') {
                const qt = r[0];
                r += 1;
                const start = r;
                while (r[0] != 0 and r[0] != qt) r += 1;
                copyImportField(&imp.url, imp.url.len, start, @intFromPtr(r) - @intFromPtr(start));
                if (r[0] == qt) r += 1;
                url_ok = true;
            }
            if (url_ok and imp.url[0] != 0) {
                while (@intFromPtr(r) < @intFromPtr(q)) {
                    while (@intFromPtr(r) < @intFromPtr(q) and isSpace(r[0])) r += 1;
                    if (@intFromPtr(r) >= @intFromPtr(q)) break;
                    if (c.strncmp(@ptrCast(r), "layer(", 6) == 0) {
                        var endp: [*]const u8 = r;
                        const inner = parenInner(r + 5, &endp);
                        imp.has_layer = true;
                        if (inner) |inn| {
                            copyImportField(&imp.layer, imp.layer.len, inn, c.strlen(inn));
                            c.free(@ptrCast(inn));
                        }
                        r = endp;
                    } else if (c.strncmp(@ptrCast(r), "layer", 5) == 0 and !isIdentChar(r[5])) {
                        imp.has_layer = true;
                        imp.layer_anonymous = true;
                        r += 5;
                    } else if (c.strncmp(@ptrCast(r), "supports(", 9) == 0) {
                        var endp: [*]const u8 = r;
                        const inner = parenInner(r + 8, &endp);
                        if (inner) |inn| {
                            copyImportField(&imp.supports, imp.supports.len, inn, c.strlen(inn));
                            c.free(@ptrCast(inn));
                        }
                        r = endp;
                    } else {
                        copyImportField(&imp.media, imp.media.len, r, @intFromPtr(q) - @intFromPtr(r));
                        break;
                    }
                }
                if (out) |o| {
                    if (count >= cap) {
                        c.free(@ptrCast(name));
                        len_ptr.* = count;
                        return abi.ERR_INVALID;
                    }
                    o[count] = imp;
                }
                count += 1;
            }
            p = q + 1;
            c.free(@ptrCast(name));
            continue;
        }
        c.free(@ptrCast(name));
        if ((is_charset or is_layer_stmt) and q[0] == ';') {
            p = q + 1;
            continue;
        }
        break;
    }
    len_ptr.* = count;
    return abi.OK;
}
export fn if_css_wrap_imported(css_text: ?[*:0]const u8, layer: ?[*:0]const u8, supports: ?[*:0]const u8, media: ?[*:0]const u8, out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = css_text orelse return abi.ERR_INVALID;
    const buf = out orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    var needed: usize = c.strlen(text) + 64;
    if (media) |m| needed += c.strlen(m) + 16;
    if (supports) |sp| needed += c.strlen(sp) + 16;
    if (layer) |l| needed += c.strlen(l) + 16;
    len_ptr.* = needed;
    if (cap < needed) return abi.ERR_INVALID;
    var pos: usize = 0;
    const append = struct {
        fn f(buf2: [*]u8, pos2: *usize, text2: [*:0]const u8) void {
            var i: usize = 0;
            while (text2[i] != 0) : (i += 1) {
                buf2[pos2.*] = text2[i];
                pos2.* += 1;
            }
        }
    }.f;
    var closers: usize = 0;
    if (media) |m| {
        if (m[0] != 0) {
            append(buf, &pos, "@media ");
            append(buf, &pos, m);
            append(buf, &pos, "{\n");
            closers += 1;
        }
    }
    if (supports) |sp| {
        if (sp[0] != 0) {
            append(buf, &pos, "@supports (");
            append(buf, &pos, sp);
            append(buf, &pos, "){\n");
            closers += 1;
        }
    }
    if (layer) |l| {
        append(buf, &pos, "@layer");
        if (l[0] != 0) {
            append(buf, &pos, " ");
            append(buf, &pos, l);
        }
        append(buf, &pos, "{\n");
        closers += 1;
    }
    append(buf, &pos, text);
    append(buf, &pos, "\n");
    for (0..closers) |_| append(buf, &pos, "}\n");
    buf[pos] = 0;
    len_ptr.* = pos;
    return abi.OK;
}
export fn if_css_parse(arena: ?*abi.Arena, css: ?[*]const u8, len: usize, out: ?*?*abi.Stylesheet) callconv(.c) c_int {
    _ = arena;
    const input = css orelse return abi.ERR_INVALID;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const raw = c.calloc(1, @sizeOf(Stylesheet)) orelse return abi.ERR_OOM;
    const sheet: *Stylesheet = @ptrCast(@alignCast(raw));
    const clean = stripComments(input, len) orelse {
        c.free(sheet);
        return abi.ERR_OOM;
    };
    var cp = CssParser{ .p = clean, .sheet = sheet };
    parseRuleList(&cp, .{}, null);
    c.free(@ptrCast(clean));
    out_ptr.* = @ptrCast(sheet);
    return abi.OK;
}
export fn if_css_stylesheet_destroy(s: ?*abi.Stylesheet) callconv(.c) void {
    const raw = s orelse return;
    const sheet: *Stylesheet = @ptrCast(@alignCast(raw));
    ruleIndexFree(sheet.cached_index);
    sheet.cached_index = null;
    if (sheet.rules) |rules| {
        for (0..sheet.len) |i| {
            if (rules[i].sels) |sels| {
                for (0..rules[i].nsel) |j| selectorFree(&sels[j]);
                c.free(@ptrCast(sels));
            }
            declsFree(rules[i].decls, rules[i].ndecl);
            freeRuleTemplate(&rules[i]);
        }
        c.free(@ptrCast(rules));
    }
    if (sheet.layer_names) |names| {
        for (0..sheet.nlayer) |i| c.free(@ptrCast(names[i]));
        c.free(@ptrCast(names));
    }
    namedTextForgetOwner(&g_counter_styles, @intFromPtr(sheet));
    namedTextForgetOwner(&g_position_tries, @intFromPtr(sheet));
    if (g_active_sheet == @intFromPtr(sheet)) g_active_sheet = 0;
    c.free(@ptrCast(sheet.layer_keys));
    c.free(@ptrCast(sheet.layer_child_counts));
    c.free(@ptrCast(sheet.layer_hash));
    if (sheet.reg_counter) |entries| {
        for (0..sheet.reg_counter_len) |i| {
            c.free(@ptrCast(entries[i].name));
            c.free(@ptrCast(entries[i].text));
        }
        c.free(@ptrCast(entries));
    }
    if (sheet.reg_try) |entries| {
        for (0..sheet.reg_try_len) |i| {
            c.free(@ptrCast(entries[i].name));
            c.free(@ptrCast(entries[i].text));
        }
        c.free(@ptrCast(entries));
    }
    if (sheet.props) |props| {
        for (0..sheet.nprop) |i| {
            c.free(@ptrCast(props[i].name));
            c.free(@ptrCast(props[i].initial));
        }
        c.free(@ptrCast(props));
    }
    c.free(sheet);
}
export fn if_css_rule_count(s: ?*const abi.Stylesheet) callconv(.c) usize {
    const raw = s orelse return 0;
    const sheet: *const Stylesheet = @ptrCast(@alignCast(raw));
    return sheet.len;
}
const ua_css = "html,body,div,p,h1,h2,h3,h4,h5,h6,ul,ol,li,section,article,header,footer,nav,main,aside,form,fieldset,figure,figcaption,blockquote,pre,address,details,summary,dl,dt,dd{display:block}" ++
    "head,title,meta,link,script,style,base{display:none}" ++
    "body{margin:8px}" ++
    "h1{font-size:2em;font-weight:bold;margin:0.67em 0}" ++
    "h2{font-size:1.5em;font-weight:bold;margin:0.83em 0}" ++
    "h3{font-size:1.17em;font-weight:bold;margin:1em 0}" ++
    "h4{font-size:1em;font-weight:bold;margin:1.33em 0}" ++
    "h5{font-size:0.83em;font-weight:bold;margin:1.67em 0}" ++
    "h6{font-size:0.67em;font-weight:bold;margin:2.33em 0}" ++
    "p{margin:1em 0}" ++
    "ul,ol{margin:1em 0;padding-left:40px}" ++
    "blockquote{margin:1em 40px}" ++
    "pre{margin:1em 0}" ++
    "a{color:#0000ee}" ++
    "b,strong{font-weight:bold}" ++
    "img,input,button,select,textarea{display:inline-block;box-sizing:border-box}" ++
    "button{padding:2px 8px;background-color:#e8e8e8;border:1px solid #888888;text-align:center}" ++
    "input{padding:2px 4px;background-color:#ffffff;border:1px solid #888888}" ++
    "hr{height:2px;margin:8px 0;background-color:#888888}" ++
    "table{display:table;border-collapse:separate;border-spacing:2px}" ++
    "thead{display:table-header-group}tbody{display:table-row-group}tfoot{display:table-footer-group}" ++
    "tr{display:table-row}" ++
    "td,th{display:table-cell;padding:1px;vertical-align:middle}" ++
    "caption{display:table-caption;text-align:center}" ++
    "th{font-weight:bold;text-align:center}" ++
    "[hidden]{display:none !important}" ++
    "template,dialog:not([open]),input[type=hidden]{display:none}" ++
    "svg{display:inline-block}" ++
    "details:not([open])>*:not(summary){display:none}" ++
    "center{display:block;text-align:center}" ++
    "small{font-size:smaller}sub,sup{font-size:smaller}sub{vertical-align:sub}sup{vertical-align:super}big{font-size:larger}nobr{white-space:nowrap}abbr[title]{text-decoration:underline dotted}" ++
    "code,kbd,samp{font-size:0.92em}" ++
    "select,textarea{display:inline-block;background-color:#ffffff;border:1px solid #888888;padding:2px 4px}" ++
    "dialog{display:block;position:absolute;left:0;right:0;margin:auto;padding:1em;background-color:#ffffff;color:#000000}" ++
    "search,hgroup{display:block}" ++
    "i,em,cite,dfn,var,address{font-style:italic}" ++
    "u,ins{text-decoration:underline}" ++
    "s,strike,del{text-decoration:line-through}" ++
    "mark{background-color:#ffff00;color:#000000}" ++
    "fieldset{margin:0 2px;padding:0.35em 0.625em 0.75em;border:2px groove #c0c0c0}" ++
    "legend{padding:0 2px}" ++
    "figure{margin:1em 40px}" ++
    "dd{margin-left:40px}" ++
    "menu,dir{margin:1em 0;padding-left:40px}" ++
    "ul{list-style-type:disc}ol{list-style-type:decimal}" ++
    "a{text-decoration:underline}" ++
    "pre,code,kbd,samp,tt{font-family:monospace}" ++
    "pre{white-space:pre}" ++
    "textarea{font-family:monospace;white-space:pre-wrap}" ++
    "input[type=checkbox],input[type=radio]{width:13px;height:13px}" ++
    "button,input,select,textarea{font-size:13px}" ++
    "summary{cursor:pointer}" ++
    "dl{margin:1em 0}dt{display:block}dd{display:block}" ++
    "xmp,listing{display:block;font-family:monospace;white-space:pre;margin:1em 0}plaintext{display:block;font-family:monospace;white-space:pre}" ++
    "slot{display:contents}datalist,param,source,track,area{display:none}" ++
    "rt{font-size:0.5em}progress,meter{display:inline-block;vertical-align:-0.2em}textarea{resize:both}" ++
    "iframe{display:inline-block;border:2px inset #c0c0c0}" ++
    "frameset{display:block;margin:0;padding:0;border:0}frame{display:block;margin:0;padding:0;border:0}" ++
    "video,canvas,audio{display:inline-block}" ++
    "audio:not([controls]){display:none}" ++
    "slot{display:contents}" ++
    "picture{display:inline}" ++
    "ruby{display:ruby}rt{display:ruby-text}rp{display:none}" ++
    "embed,object{display:inline-block}marquee{display:block;overflow:hidden}" ++
    "output{display:inline}wbr{display:inline}" ++
    "li{display:list-item}col{display:table-column}colgroup{display:table-column-group}" ++
    "legend{display:block}details>summary{display:list-item}noframes{display:none}" ++
    "bdi,output{unicode-bidi:isolate}bdo{unicode-bidi:isolate-override}";
const CascadeItem = struct { decl: Decl, tier: i32, a: i32, b: i32, cc: i32, order: i32, seq: i32, layer: LayerKey = .{}, scope_dist: i32 = 1000000, skip: [4]?[*:0]const u8 = @splat(null), nskip: usize = 0 };
const RuleBucket = struct { items: ?[*]u32 = null, len: usize = 0, cap: usize = 0 };
const RuleIndex = struct {
    map: ?*abi.Hash = null,
    stamps: ?[*]i32 = null,
    stamp: i32 = 0,
    sheet: ?*Stylesheet = null,
};
const ComputeCtx = struct { doc: *abi.Document, vw: f32, vh: f32, root_font: f32, index: ?*RuleIndex = null, author_sheet: ?*Stylesheet = null, cq_w: f32 = 0, cq_h: f32 = 0, cq_i: f32 = 0, cq_b: f32 = 0, cq_vertical: bool = false, intern: [2048]?[*:0]const u8 = @splat(null), stale_keys: [256][*:0]const u8 = undefined, stale_vals: [256]?*anyopaque = undefined, stale_slots: [512]i32 = @splat(-1), stale_len: usize = 0, stale_hash: ?*abi.Hash = null, spec_style: ?*Style = null, spec_vals: [4]f32 = .{ -1, -1, -1, -1 }, spec_dirty: bool = false, diff_key: u64 = 0, context_fp: u64 = 0, sibling_prev: bool = true, sibling_next: bool = true, sibling_pos: bool = true, sibling_pos_deep: bool = true };
fn parseLength(s_in: [*:0]const u8, out: *abi.Length) bool {
    var s: [*]const u8 = s_in;
    while (isSpace(s[0])) s += 1;
    var low: [256]u8 = undefined;
    var n = c.strlen(@ptrCast(s));
    while (n != 0 and isSpace(s[n - 1])) n -= 1;
    if (n == 0 or n >= low.len) return false;
    _ = c.memcpy(&low, s, n);
    low[n] = 0;
    for (0..n) |i| low[i] = lowerCh(low[i]);
    const text: [*:0]const u8 = @ptrCast(&low);
    out.percent = 0;
    if (c.strcmp(text, "auto") == 0 or c.strcmp(text, "none") == 0 or c.strcmp(text, "normal") == 0) {
        out.value = 0;
        out.unit = 0;
        return true;
    }
    if (c.strcmp(text, "stretch") == 0 or c.strcmp(text, "-webkit-fill-available") == 0 or c.strcmp(text, "-moz-available") == 0) {
        out.value = 100;
        out.unit = 2;
        return true;
    }
    if (c.strcmp(text, "min-content") == 0) {
        out.value = 1;
        out.unit = 7;
        return true;
    }
    if (c.strcmp(text, "max-content") == 0) {
        out.value = 2;
        out.unit = 7;
        return true;
    }
    if (c.strcmp(text, "fit-content") == 0 or c.strcmp(text, "content") == 0) {
        out.value = 0;
        out.unit = 7;
        return true;
    }
    if (c.strncmp(text, "fit-content(", 12) == 0) {
        var inner_len = n - 12;
        if (inner_len > 0 and text[12 + inner_len - 1] == ')') inner_len -= 1;
        var inner_buf: [192]u8 = undefined;
        if (inner_len >= inner_buf.len) return false;
        _ = c.memcpy(&inner_buf, text + 12, inner_len);
        inner_buf[inner_len] = 0;
        var inner: abi.Length = .{ .value = 0, .unit = 0 };
        if (!parseLength(@ptrCast(&inner_buf), &inner)) return false;
        out.unit = 7;
        if (inner.unit == 2) {
            out.value = 4;
            out.percent = inner.value;
        } else if (inner.unit == 1) {
            out.value = 3;
            out.percent = inner.value;
        } else if (inner.unit == 3 or inner.unit == 4) {
            out.value = 3;
            out.percent = inner.value * 16.0;
        } else {
            out.value = 0;
            out.percent = 0;
        }
        return true;
    }
    var end: [*]const u8 = text;
    const v = parseDouble(text, &end);
    if (@intFromPtr(end) == @intFromPtr(text)) return false;
    if (v != v or v > 1.0e15 or v < -1.0e15) return false;
    while (end[0] != 0 and isSpace(end[0])) end += 1;
    out.value = @floatCast(v);
    const unit: [*:0]const u8 = @ptrCast(end);
    if (end[0] == 0) {
        out.unit = 1;
        return true;
    }
    if (c.strcmp(unit, "px") == 0) out.unit = 1 else if (c.strcmp(unit, "%") == 0) out.unit = 2 else if (c.strcmp(unit, "em") == 0) out.unit = 3 else if (c.strcmp(unit, "rem") == 0) out.unit = 4 else if (c.strcmp(unit, "vw") == 0) out.unit = 5 else if (c.strcmp(unit, "vh") == 0) out.unit = 6 else if (c.strcmp(unit, "pt") == 0) {
        out.value = @floatCast(v * 96.0 / 72.0);
        out.unit = 1;
    } else if (c.strcmp(unit, "pc") == 0) {
        out.value = @floatCast(v * 16.0);
        out.unit = 1;
    } else if (c.strcmp(unit, "in") == 0) {
        out.value = @floatCast(v * 96.0);
        out.unit = 1;
    } else if (c.strcmp(unit, "cm") == 0) {
        out.value = @floatCast(v * 96.0 / 2.54);
        out.unit = 1;
    } else if (c.strcmp(unit, "mm") == 0) {
        out.value = @floatCast(v * 96.0 / 25.4);
        out.unit = 1;
    } else if (c.strcmp(unit, "ch") == 0 or c.strcmp(unit, "ex") == 0 or c.strcmp(unit, "ic") == 0) {
        out.value = @floatCast(v * 0.5);
        out.unit = 3;
    } else if (c.strcmp(unit, "cap") == 0) {
        out.value = @floatCast(v * 0.7);
        out.unit = 3;
    } else if (c.strcmp(unit, "lh") == 0) {
        out.value = @floatCast(v * 1.2);
        out.unit = 3;
    } else if (c.strcmp(unit, "rlh") == 0) {
        out.value = @floatCast(v * 1.2);
        out.unit = 4;
    } else if (c.strcmp(unit, "q") == 0) {
        out.value = @floatCast(v * 96.0 / 101.6);
        out.unit = 1;
    } else if (c.strcmp(unit, "vmin") == 0 or c.strcmp(unit, "svmin") == 0 or c.strcmp(unit, "dvmin") == 0 or c.strcmp(unit, "lvmin") == 0) out.unit = 9 else if (c.strcmp(unit, "vmax") == 0 or c.strcmp(unit, "svmax") == 0 or c.strcmp(unit, "dvmax") == 0 or c.strcmp(unit, "lvmax") == 0) out.unit = 10 else if (c.strcmp(unit, "vw") == 0 or c.strcmp(unit, "svw") == 0 or c.strcmp(unit, "dvw") == 0 or c.strcmp(unit, "lvw") == 0) out.unit = 5 else if (c.strcmp(unit, "vh") == 0 or c.strcmp(unit, "svh") == 0 or c.strcmp(unit, "dvh") == 0 or c.strcmp(unit, "lvh") == 0) out.unit = 6 else if (c.strcmp(unit, "cqw") == 0) out.unit = 11 else if (c.strcmp(unit, "cqh") == 0) out.unit = 12 else if (c.strcmp(unit, "cqi") == 0) out.unit = 15 else if (c.strcmp(unit, "cqb") == 0) out.unit = 16 else if (c.strcmp(unit, "cqmin") == 0) out.unit = 13 else if (c.strcmp(unit, "cqmax") == 0) out.unit = 14 else return false;
    return true;
}
fn cqInlineBase(ctx: *const ComputeCtx) f32 {
    if (ctx.cq_i > 0) return ctx.cq_i;
    if (ctx.cq_b > 0) return if (ctx.cq_vertical) ctx.vh else ctx.vw;
    if (ctx.cq_vertical) return if (ctx.cq_h > 0) ctx.cq_h else ctx.vh;
    return if (ctx.cq_w > 0) ctx.cq_w else ctx.vw;
}
fn cqBlockBase(ctx: *const ComputeCtx) f32 {
    if (ctx.cq_b > 0) return ctx.cq_b;
    if (ctx.cq_i > 0) return if (ctx.cq_vertical) ctx.vw else ctx.vh;
    if (ctx.cq_vertical) return if (ctx.cq_w > 0) ctx.cq_w else ctx.vw;
    return if (ctx.cq_h > 0) ctx.cq_h else ctx.vh;
}
fn clampLineHeight(v: f32) f32 {
    if (!(v >= 0)) return 0;
    if (v > 10000) return 10000;
    return v;
}
fn finitePx(v: f32) f32 {
    if (v != v) return 0;
    if (v > 10000000) return 10000000;
    if (v < -10000000) return -10000000;
    return v;
}
fn lengthToPx(ctx: *ComputeCtx, l: abi.Length, font_size: f32, percent_base: f32) f32 {
    if (l.unit == 1) return finitePx(l.value);
    if (l.unit == 2) return finitePx(l.value * percent_base / 100.0);
    if (l.unit == 3) return finitePx(l.value * font_size);
    if (l.unit == 4) return finitePx(l.value * ctx.root_font);
    if (l.unit == 5) return finitePx(l.value * ctx.vw / 100.0);
    if (l.unit == 6) return finitePx(l.value * ctx.vh / 100.0);
    if (l.unit == 8) return finitePx(l.value + l.percent * percent_base / 100.0);
    if (l.unit == 9) return finitePx(l.value * @min(ctx.vw, ctx.vh) / 100.0);
    if (l.unit == 10) return finitePx(l.value * @max(ctx.vw, ctx.vh) / 100.0);
    const cq_w = if (ctx.cq_w > 0) ctx.cq_w else ctx.vw;
    const cq_h = if (ctx.cq_h > 0) ctx.cq_h else ctx.vh;
    const cq_i = cqInlineBase(ctx);
    const cq_b = cqBlockBase(ctx);
    if (l.unit == 11) return finitePx(l.value * cq_w / 100.0);
    if (l.unit == 12) return finitePx(l.value * cq_h / 100.0);
    if (l.unit == 13) return finitePx(l.value * @min(cq_i, cq_b) / 100.0);
    if (l.unit == 14) return finitePx(l.value * @max(cq_i, cq_b) / 100.0);
    if (l.unit == 15) return finitePx(l.value * cq_i / 100.0);
    if (l.unit == 16) return finitePx(l.value * cq_b / 100.0);
    return 0;
}

const CalcVal = struct { px: f32 = 0, pct: f32 = 0, num: bool = false };
const CalcParser = struct { p: [*]const u8, ctx: *ComputeCtx, font: f32, hint: f32, ok: bool = true, depth: usize = 0 };
fn calcSkip(cp: *CalcParser) void {
    while (cp.p[0] != 0 and isSpace(cp.p[0])) cp.p += 1;
}
fn calcResolved(cp: *CalcParser, v: CalcVal) f32 {
    return v.px + v.pct * cp.hint / 100.0;
}
fn calcExpr(cp: *CalcParser) CalcVal {
    var left = calcTerm(cp);
    while (true) {
        calcSkip(cp);
        if (cp.p[0] == '+' or cp.p[0] == '-') {
            const op = cp.p[0];
            cp.p += 1;
            const right = calcTerm(cp);
            if (left.num != right.num) cp.ok = false;
            if (op == '+') {
                left.px += right.px;
                left.pct += right.pct;
            } else {
                left.px -= right.px;
                left.pct -= right.pct;
            }
            left.num = left.num and right.num;
        } else break;
    }
    return left;
}
fn calcTerm(cp: *CalcParser) CalcVal {
    var left = calcFactor(cp);
    while (true) {
        calcSkip(cp);
        if (cp.p[0] == '*' or cp.p[0] == '/') {
            const op = cp.p[0];
            cp.p += 1;
            const right = calcFactor(cp);
            if (op == '*') {
                if (!left.num and !right.num) {
                    cp.ok = false;
                } else if (left.num and !right.num) {
                    const scalar = left.px;
                    left = right;
                    left.px *= scalar;
                    left.pct *= scalar;
                } else {
                    const scalar = right.px;
                    left.px *= scalar;
                    left.pct *= scalar;
                    left.num = left.num and right.num;
                }
            } else {
                const divisor = calcResolved(cp, right);
                if (divisor == 0) {
                    cp.ok = false;
                } else if (left.num and !right.num) {
                    cp.ok = false;
                } else if (!left.num and !right.num) {
                    left = .{ .px = calcResolved(cp, left) / divisor, .num = true };
                } else {
                    left.px /= divisor;
                    left.pct /= divisor;
                }
            }
        } else break;
    }
    return left;
}
fn calcFactor(cp: *CalcParser) CalcVal {
    if (cp.depth >= 128) {
        cp.ok = false;
        return .{};
    }
    cp.depth += 1;
    defer cp.depth -= 1;
    calcSkip(cp);
    if (cp.p[0] == '-') {
        cp.p += 1;
        var v = calcFactor(cp);
        v.px = -v.px;
        v.pct = -v.pct;
        return v;
    }
    if (cp.p[0] == '+') {
        cp.p += 1;
        return calcFactor(cp);
    }
    if (cp.p[0] == '(') {
        cp.p += 1;
        const v = calcExpr(cp);
        calcSkip(cp);
        if (cp.p[0] == ')') cp.p += 1 else cp.ok = false;
        return v;
    }
    if (isAlpha(cp.p[0])) {
        const start = cp.p;
        while (isIdentChar(cp.p[0])) cp.p += 1;
        const nlen = @intFromPtr(cp.p) - @intFromPtr(start);
        var name: [16]u8 = undefined;
        if (nlen >= name.len) {
            cp.ok = false;
            return .{};
        }
        for (0..nlen) |i| name[i] = lowerCh(start[i]);
        name[nlen] = 0;
        const namez: [*:0]const u8 = @ptrCast(&name);
        if (c.strcmp(namez, "pi") == 0) return .{ .px = 3.141592653589793, .num = true };
        if (c.strcmp(namez, "e") == 0) return .{ .px = 2.718281828459045, .num = true };
        if (c.strcmp(namez, "infinity") == 0) return .{ .px = 1e30, .num = true };
        if (c.strcmp(namez, "nan") == 0) return .{ .px = 0, .num = true };
        calcSkip(cp);
        if (cp.p[0] != '(') {
            cp.ok = false;
            return .{};
        }
        cp.p += 1;
        if (c.strcmp(namez, "calc") == 0) {
            const v = calcExpr(cp);
            calcSkip(cp);
            if (cp.p[0] == ')') cp.p += 1 else cp.ok = false;
            return v;
        }
        if (c.strcmp(namez, "min") == 0 or c.strcmp(namez, "max") == 0) {
            var best = calcExpr(cp);
            while (true) {
                calcSkip(cp);
                if (cp.p[0] == ',') {
                    cp.p += 1;
                    const v = calcExpr(cp);
                    const take = if (namez[1] == 'i') calcResolved(cp, v) < calcResolved(cp, best) else calcResolved(cp, v) > calcResolved(cp, best);
                    if (take) best = v;
                } else break;
            }
            calcSkip(cp);
            if (cp.p[0] == ')') cp.p += 1 else cp.ok = false;
            return best;
        }
        if (c.strcmp(namez, "clamp") == 0) {
            const lo = calcExpr(cp);
            calcSkip(cp);
            if (cp.p[0] == ',') cp.p += 1;
            const mid = calcExpr(cp);
            calcSkip(cp);
            if (cp.p[0] == ',') cp.p += 1;
            const hi = calcExpr(cp);
            calcSkip(cp);
            if (cp.p[0] == ')') cp.p += 1 else cp.ok = false;
            var best = mid;
            if (calcResolved(cp, best) < calcResolved(cp, lo)) best = lo;
            if (calcResolved(cp, best) > calcResolved(cp, hi)) best = hi;
            return best;
        }
        if (c.strcmp(namez, "env") == 0) {
            var depth: i32 = 1;
            var comma: ?[*]const u8 = null;
            var q = cp.p;
            while (q[0] != 0 and depth != 0) {
                if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                    depth -= 1;
                    if (depth == 0) break;
                } else if (q[0] == ',' and depth == 1 and comma == null) comma = q;
                q += 1;
            }
            if (comma) |cm| {
                cp.p = cm + 1;
                const v = calcExpr(cp);
                calcSkip(cp);
                if (cp.p[0] == ')') cp.p += 1;
                return v;
            }
            cp.p = if (q[0] == ')') q + 1 else q;
            return .{ .px = 0 };
        }
        if (c.strcmp(namez, "round") == 0 or c.strcmp(namez, "mod") == 0 or c.strcmp(namez, "rem") == 0 or c.strcmp(namez, "abs") == 0 or c.strcmp(namez, "sign") == 0 or c.strcmp(namez, "pow") == 0 or c.strcmp(namez, "sqrt") == 0 or c.strcmp(namez, "hypot") == 0 or c.strcmp(namez, "log") == 0 or c.strcmp(namez, "exp") == 0 or c.strcmp(namez, "sin") == 0 or c.strcmp(namez, "cos") == 0 or c.strcmp(namez, "tan") == 0 or c.strcmp(namez, "asin") == 0 or c.strcmp(namez, "acos") == 0 or c.strcmp(namez, "atan") == 0 or c.strcmp(namez, "atan2") == 0) {
            var strategy: c_int = 0;
            calcSkip(cp);
            if (c.strcmp(namez, "round") == 0 and isAlpha(cp.p[0])) {
                const kw_start = cp.p;
                while (isIdentChar(cp.p[0])) cp.p += 1;
                const kw_len = @intFromPtr(cp.p) - @intFromPtr(kw_start);
                var kw: [16]u8 = undefined;
                if (kw_len < kw.len) {
                    for (0..kw_len) |i| kw[i] = lowerCh(kw_start[i]);
                    kw[kw_len] = 0;
                    const kwz: [*:0]const u8 = @ptrCast(&kw);
                    if (c.strcmp(kwz, "up") == 0) strategy = 1 else if (c.strcmp(kwz, "down") == 0) strategy = 2 else if (c.strcmp(kwz, "to-zero") == 0) strategy = 3 else if (c.strcmp(kwz, "nearest") == 0) strategy = 0 else cp.ok = false;
                }
                calcSkip(cp);
                if (cp.p[0] == ',') cp.p += 1;
            }
            var args: [4]CalcVal = .{ .{}, .{}, .{}, .{} };
            var nargs: usize = 0;
            while (nargs < 4) {
                args[nargs] = calcExpr(cp);
                nargs += 1;
                calcSkip(cp);
                if (cp.p[0] == ',') {
                    cp.p += 1;
                    continue;
                }
                break;
            }
            calcSkip(cp);
            if (cp.p[0] == ')') cp.p += 1 else cp.ok = false;
            const resolved0 = calcResolved(cp, args[0]);
            if (c.strcmp(namez, "abs") == 0) {
                var v = args[0];
                if (resolved0 < 0) {
                    v.px = -v.px;
                    v.pct = -v.pct;
                }
                return v;
            }
            if (c.strcmp(namez, "sign") == 0) {
                const sgn: f32 = if (resolved0 > 0) 1 else if (resolved0 < 0) -1 else 0;
                return .{ .px = sgn, .num = true };
            }
            if (c.strcmp(namez, "round") == 0) {
                const step = if (nargs >= 2) calcResolved(cp, args[1]) else 1;
                if (step == 0) {
                    cp.ok = false;
                    return .{};
                }
                const q = resolved0 / step;
                const rounded_q: f64 = switch (strategy) {
                    1 => -floor(-q),
                    2 => floor(q),
                    3 => @trunc(q),
                    else => floor(q + 0.5),
                };
                const result = rounded_q * step;
                if (args[0].num) return .{ .px = @floatCast(result), .num = true };
                return .{ .px = @floatCast(result) };
            }
            if (c.strcmp(namez, "mod") == 0 or c.strcmp(namez, "rem") == 0) {
                if (nargs < 2) {
                    cp.ok = false;
                    return .{};
                }
                const divisor = calcResolved(cp, args[1]);
                if (divisor == 0) {
                    cp.ok = false;
                    return .{};
                }
                var result = fmodF(resolved0, divisor);
                if (c.strcmp(namez, "mod") == 0 and result != 0 and ((result < 0) != (divisor < 0))) result += divisor;
                if (args[0].num) return .{ .px = @floatCast(result), .num = true };
                return .{ .px = @floatCast(result) };
            }
            if (c.strcmp(namez, "pow") == 0) {
                if (nargs < 2) cp.ok = false;
                return .{ .px = @floatCast(pow(resolved0, calcResolved(cp, args[1]))), .num = true };
            }
            if (c.strcmp(namez, "sqrt") == 0) return .{ .px = @floatCast(sqrt(@max(resolved0, 0))), .num = true };
            if (c.strcmp(namez, "hypot") == 0) {
                var sum: f64 = 0;
                for (0..nargs) |i| {
                    const r = calcResolved(cp, args[i]);
                    sum += r * r;
                }
                if (args[0].num) return .{ .px = @floatCast(sqrt(sum)), .num = true };
                return .{ .px = @floatCast(sqrt(sum)) };
            }
            if (c.strcmp(namez, "log") == 0) {
                const base: f64 = if (nargs >= 2) calcResolved(cp, args[1]) else 2.718281828459045;
                if (resolved0 <= 0 or base <= 0 or base == 1) cp.ok = false;
                return .{ .px = @floatCast(log(@max(resolved0, 1e-30)) / log(base)), .num = true };
            }
            if (c.strcmp(namez, "exp") == 0) return .{ .px = @floatCast(exp(resolved0)), .num = true };
            if (c.strcmp(namez, "sin") == 0 or c.strcmp(namez, "cos") == 0 or c.strcmp(namez, "tan") == 0) {
                const rad = resolved0;
                const v = if (namez[0] == 's') sin(rad) else if (namez[0] == 'c') cos(rad) else tan(rad);
                return .{ .px = @floatCast(v), .num = true };
            }
            if (c.strcmp(namez, "asin") == 0 or c.strcmp(namez, "acos") == 0 or c.strcmp(namez, "atan") == 0) {
                const clamped = @max(-1.0, @min(1.0, resolved0));
                const v = if (c.strcmp(namez, "asin") == 0) asin(clamped) else if (c.strcmp(namez, "acos") == 0) acos(clamped) else atan(resolved0);
                return .{ .px = @floatCast(v), .num = true };
            }
            if (c.strcmp(namez, "atan2") == 0) {
                if (nargs < 2) cp.ok = false;
                return .{ .px = @floatCast(atan2(resolved0, calcResolved(cp, args[1]))), .num = true };
            }
            cp.ok = false;
            return .{};
        }
        cp.ok = false;
        return .{};
    }
    var end: [*]const u8 = cp.p;
    const v = parseDouble(@ptrCast(cp.p), &end);
    if (@intFromPtr(end) == @intFromPtr(cp.p)) {
        cp.ok = false;
        return .{};
    }
    cp.p = end;
    var unit: [8]u8 = undefined;
    var un: usize = 0;
    while (cp.p[0] != 0 and (isAlpha(cp.p[0]) or cp.p[0] == '%') and un + 1 < unit.len) {
        unit[un] = lowerCh(cp.p[0]);
        un += 1;
        cp.p += 1;
    }
    unit[un] = 0;
    const unitz: [*:0]const u8 = @ptrCast(&unit);
    const fv: f32 = @floatCast(v);
    if (un == 0) return .{ .px = fv, .num = true };
    if (c.strcmp(unitz, "%") == 0) return .{ .pct = fv };
    if (c.strcmp(unitz, "px") == 0) return .{ .px = fv };
    if (c.strcmp(unitz, "em") == 0) return .{ .px = fv * cp.font };
    if (c.strcmp(unitz, "rem") == 0) return .{ .px = fv * cp.ctx.root_font };
    if (c.strcmp(unitz, "vw") == 0 or c.strcmp(unitz, "svw") == 0 or c.strcmp(unitz, "dvw") == 0 or c.strcmp(unitz, "lvw") == 0) return .{ .px = fv * cp.ctx.vw / 100.0 };
    if (c.strcmp(unitz, "vh") == 0 or c.strcmp(unitz, "svh") == 0 or c.strcmp(unitz, "dvh") == 0 or c.strcmp(unitz, "lvh") == 0) return .{ .px = fv * cp.ctx.vh / 100.0 };
    if (c.strcmp(unitz, "cqw") == 0) return .{ .px = fv * (if (cp.ctx.cq_w > 0) cp.ctx.cq_w else cp.ctx.vw) / 100.0 };
    if (c.strcmp(unitz, "cqh") == 0) return .{ .px = fv * (if (cp.ctx.cq_h > 0) cp.ctx.cq_h else cp.ctx.vh) / 100.0 };
    if (c.strcmp(unitz, "cqi") == 0) return .{ .px = fv * cqInlineBase(cp.ctx) / 100.0 };
    if (c.strcmp(unitz, "cqb") == 0) return .{ .px = fv * cqBlockBase(cp.ctx) / 100.0 };
    if (c.strcmp(unitz, "vmin") == 0 or c.strcmp(unitz, "svmin") == 0 or c.strcmp(unitz, "dvmin") == 0 or c.strcmp(unitz, "lvmin") == 0) return .{ .px = fv * @min(cp.ctx.vw, cp.ctx.vh) / 100.0 };
    if (c.strcmp(unitz, "vmax") == 0 or c.strcmp(unitz, "svmax") == 0 or c.strcmp(unitz, "dvmax") == 0 or c.strcmp(unitz, "lvmax") == 0) return .{ .px = fv * @max(cp.ctx.vw, cp.ctx.vh) / 100.0 };
    if (c.strcmp(unitz, "cqmin") == 0) return .{ .px = fv * @min(cqInlineBase(cp.ctx), cqBlockBase(cp.ctx)) / 100.0 };
    if (c.strcmp(unitz, "cqmax") == 0) return .{ .px = fv * @max(cqInlineBase(cp.ctx), cqBlockBase(cp.ctx)) / 100.0 };
    if (c.strcmp(unitz, "pt") == 0) return .{ .px = fv * 96.0 / 72.0 };
    if (c.strcmp(unitz, "pc") == 0) return .{ .px = fv * 16.0 };
    if (c.strcmp(unitz, "in") == 0) return .{ .px = fv * 96.0 };
    if (c.strcmp(unitz, "cm") == 0) return .{ .px = fv * 96.0 / 2.54 };
    if (c.strcmp(unitz, "mm") == 0) return .{ .px = fv * 96.0 / 25.4 };
    if (c.strcmp(unitz, "ch") == 0 or c.strcmp(unitz, "ex") == 0 or c.strcmp(unitz, "ic") == 0) return .{ .px = fv * 0.5 * cp.font };
    if (c.strcmp(unitz, "cap") == 0) return .{ .px = fv * 0.7 * cp.font };
    if (c.strcmp(unitz, "lh") == 0) return .{ .px = fv * 1.2 * cp.font };
    if (c.strcmp(unitz, "rlh") == 0) return .{ .px = fv * 1.2 * cp.ctx.root_font };
    if (c.strcmp(unitz, "q") == 0) return .{ .px = fv * 96.0 / 101.6 };
    if (c.strcmp(unitz, "deg") == 0) return .{ .px = @floatCast(@as(f64, fv) * 3.141592653589793 / 180.0), .num = true };
    if (c.strcmp(unitz, "rad") == 0) return .{ .px = fv, .num = true };
    if (c.strcmp(unitz, "grad") == 0) return .{ .px = @floatCast(@as(f64, fv) * 3.141592653589793 / 200.0), .num = true };
    if (c.strcmp(unitz, "turn") == 0) return .{ .px = @floatCast(@as(f64, fv) * 2.0 * 3.141592653589793), .num = true };
    cp.ok = false;
    return .{};
}
fn parseLengthCtx(ctx: *ComputeCtx, font: f32, hint: f32, value: [*:0]const u8, out: *abi.Length) bool {
    var v: [*]const u8 = value;
    while (isSpace(v[0])) v += 1;
    var low4: [8]u8 = undefined;
    var ln: usize = 0;
    while (v[ln] != 0 and ln + 1 < low4.len and (isAlpha(v[ln]) or v[ln] == '(' or v[ln] == '-')) {
        low4[ln] = lowerCh(v[ln]);
        ln += 1;
    }
    low4[ln] = 0;
    const lowz: [*:0]const u8 = @ptrCast(&low4);
    if (c.strncmp(lowz, "calc(", 5) == 0 or c.strncmp(lowz, "min(", 4) == 0 or c.strncmp(lowz, "max(", 4) == 0 or c.strncmp(lowz, "clamp(", 6) == 0 or c.strncmp(lowz, "env(", 4) == 0 or c.strncmp(lowz, "round(", 6) == 0 or c.strncmp(lowz, "mod(", 4) == 0 or c.strncmp(lowz, "rem(", 4) == 0 or c.strncmp(lowz, "abs(", 4) == 0 or c.strncmp(lowz, "sign(", 5) == 0 or c.strncmp(lowz, "hypot(", 6) == 0) {
        var cp = CalcParser{ .p = v, .ctx = ctx, .font = font, .hint = hint };
        const r = calcExpr(&cp);
        if (!cp.ok) return false;
        if (r.px != r.px or r.pct != r.pct or r.px > 1.0e15 or r.px < -1.0e15 or r.pct > 1.0e15 or r.pct < -1.0e15) return false;
        out.value = r.px;
        out.percent = r.pct;
        out.unit = 8;
        return true;
    }
    {
        var fv: [*]const u8 = value;
        while (isSpace(fv[0])) fv += 1;
        if (c.strncmp(@ptrCast(fv), "fit-content(", 12) == 0) {
            var inner_len = c.strlen(@ptrCast(fv)) - 12;
            while (inner_len > 0 and isSpace(fv[12 + inner_len - 1])) inner_len -= 1;
            if (inner_len > 0 and fv[12 + inner_len - 1] == ')') inner_len -= 1;
            var inner_buf: [224]u8 = undefined;
            if (inner_len >= inner_buf.len) return false;
            _ = c.memcpy(&inner_buf, fv + 12, inner_len);
            inner_buf[inner_len] = 0;
            var inner: abi.Length = .{ .value = 0, .unit = 0 };
            if (!parseLengthCtx(ctx, font, hint, @ptrCast(&inner_buf), &inner)) return false;
            out.unit = 7;
            if (inner.unit == 2) {
                out.value = 4;
                out.percent = inner.value;
            } else if (inner.unit == 8) {
                out.value = 3;
                out.percent = inner.value + inner.percent * hint / 100.0;
            } else {
                out.value = 3;
                out.percent = lengthToPx(ctx, inner, font, hint);
            }
            if (out.percent != out.percent or out.percent > 1.0e15 or out.percent < -1.0e15) return false;
            return true;
        }
    }
    if (!parseLength(value, out)) return false;
    if (out.unit >= 9 and out.unit <= 16) {
        out.value = lengthToPx(ctx, out.*, font, hint);
        out.unit = 1;
        out.percent = 0;
    }
    return true;
}
fn splitValues(value: [*:0]const u8, parts: [*][192]u8, max_parts: usize) usize {
    var count: usize = 0;
    var p: [*]const u8 = value;
    while (p[0] != 0 and count < max_parts) {
        while (p[0] != 0 and isSpace(p[0])) p += 1;
        if (p[0] == 0) break;
        const start = p;
        var depth: i32 = 0;
        while (p[0] != 0 and (depth > 0 or !isSpace(p[0]))) {
            if (p[0] == '(') depth += 1 else if (p[0] == ')') {
                if (depth != 0) depth -= 1;
            }
            p += 1;
        }
        var n = @intFromPtr(p) - @intFromPtr(start);
        if (n >= 192) n = 191;
        _ = c.memcpy(&parts[count], start, n);
        parts[count][n] = 0;
        count += 1;
    }
    return count;
}
fn partZ(parts: [*][192]u8, i: usize) [*:0]const u8 {
    return @ptrCast(&parts[i]);
}
fn valueEq(value: [*:0]const u8, word: [*:0]const u8) bool {
    var v: [*]const u8 = value;
    while (isSpace(v[0])) v += 1;
    var n = c.strlen(@ptrCast(v));
    while (n != 0 and isSpace(v[n - 1])) n -= 1;
    if (n != c.strlen(word)) return false;
    for (0..n) |i| if (lowerCh(v[i]) != word[i]) return false;
    return true;
}
fn applyBoxShorthand(ctx: *ComputeCtx, st: *Style, box: *[4]abi.Length, value: [*:0]const u8) void {
    var parts: [4][192]u8 = undefined;
    const n = splitValues(value, &parts, 4);
    var v: [4]abi.Length = undefined;
    for (0..n) |i| if (!parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, i), &v[i])) return;
    if (n == 1) {
        box[0] = v[0];
        box[1] = v[0];
        box[2] = v[0];
        box[3] = v[0];
    } else if (n == 2) {
        box[0] = v[0];
        box[2] = v[0];
        box[1] = v[1];
        box[3] = v[1];
    } else if (n == 3) {
        box[0] = v[0];
        box[1] = v[1];
        box[3] = v[1];
        box[2] = v[2];
    } else if (n == 4) {
        box[0] = v[0];
        box[1] = v[1];
        box[2] = v[2];
        box[3] = v[3];
    }
}
fn sideIndex(suffix: [*:0]const u8) i32 {
    if (c.strcmp(suffix, "top") == 0) return 0;
    if (c.strcmp(suffix, "right") == 0) return 1;
    if (c.strcmp(suffix, "bottom") == 0) return 2;
    if (c.strcmp(suffix, "left") == 0) return 3;
    return -1;
}
fn applyBorderShorthand(ctx: *ComputeCtx, st: *Style, value: [*:0]const u8, side: i32) void {
    var parts: [8][192]u8 = undefined;
    const n = splitValues(value, &parts, 8);
    var width: f32 = -1;
    var none = false;
    var color: u32 = 0;
    var has_color = false;
    var style_text: [*:0]const u8 = "none";
    var color_text: ?[*:0]const u8 = null;
    for (0..n) |i| {
        var low: [192]u8 = undefined;
        const ln = c.strlen(partZ(&parts, i));
        _ = c.memcpy(&low, &parts[i], ln + 1);
        for (0..ln) |j| low[j] = lowerCh(low[j]);
        const lowz: [*:0]const u8 = @ptrCast(&low);
        if (c.strcmp(lowz, "none") == 0 or c.strcmp(lowz, "hidden") == 0) {
            none = true;
            style_text = if (c.strcmp(lowz, "hidden") == 0) "hidden" else "none";
            continue;
        }
        if (c.strcmp(lowz, "thin") == 0) {
            width = 1;
            continue;
        }
        if (c.strcmp(lowz, "medium") == 0) {
            width = 3;
            continue;
        }
        if (c.strcmp(lowz, "thick") == 0) {
            width = 5;
            continue;
        }
        if (c.strcmp(lowz, "solid") == 0 or c.strcmp(lowz, "dashed") == 0 or c.strcmp(lowz, "dotted") == 0 or c.strcmp(lowz, "double") == 0 or c.strcmp(lowz, "groove") == 0 or c.strcmp(lowz, "ridge") == 0 or c.strcmp(lowz, "inset") == 0 or c.strcmp(lowz, "outset") == 0) {
            const styles = [_][*:0]const u8{ "solid", "dashed", "dotted", "double", "groove", "ridge", "inset", "outset" };
            for (styles) |candidate| if (c.strcmp(lowz, candidate) == 0) {
                style_text = candidate;
            };
            continue;
        }
        var l: abi.Length = undefined;
        if (parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, i), &l) and l.unit != 0 and l.unit != 2) {
            width = lengthToPx(ctx, l, st.font_size, ctx.vw);
            continue;
        }
        if (if_css_parse_color(partZ(&parts, i), &color)) {
            has_color = true;
            color_text = partZ(&parts, i);
        }
    }
    if (width < 0) width = 3;
    if (side < 0) {
        for (0..4) |i| storeBorderSide(ctx, st, i, "style", style_text);
        setBorderWidthSpecAll(ctx, st, .{ width, width, width, width });
        for (0..4) |i| storeBorderSide(ctx, st, i, "color", if (color_text) |ct| ct else "currentcolor");
    } else {
        const i: usize = @intCast(side);
        storeBorderSide(ctx, st, i, "style", style_text);
        setBorderWidthSpec(ctx, st, i, width);
        storeBorderSide(ctx, st, i, "color", if (color_text) |ct| ct else "currentcolor");
    }
    if (has_color) st.border_color = color;
}

fn parseAlignValue(value: [*:0]const u8) c_int {
    if (containsStr(value, "space-between")) return 4;
    if (containsStr(value, "space-around")) return 5;
    if (containsStr(value, "space-evenly")) return 6;
    if (containsStr(value, "baseline")) return 7;
    if (containsStr(value, "center")) return 1;
    if (containsStr(value, "flex-end") or valueEq(value, "end") or valueEq(value, "right") or containsStr(value, "self-end")) return 2;
    if (containsStr(value, "stretch") or containsStr(value, "normal")) return 3;
    return 0;
}
fn extractCssUrl(value: [*:0]const u8) ?[*:0]u8 {
    var p: [*]const u8 = value;
    while (p[0] != 0) {
        if ((p[0] == 'u' or p[0] == 'U') and (p[1] == 'r' or p[1] == 'R') and (p[2] == 'l' or p[2] == 'L') and p[3] == '(') {
            p += 4;
            while (p[0] != 0 and isSpace(p[0])) p += 1;
            if (p[0] == '"' or p[0] == '\'') {
                const q = p[0];
                p += 1;
                const start = p;
                while (p[0] != 0 and p[0] != q) p += 1;
                return xstrndup(start, @intFromPtr(p) - @intFromPtr(start));
            }
            const start = p;
            while (p[0] != 0 and p[0] != ')') p += 1;
            var n = @intFromPtr(p) - @intFromPtr(start);
            while (n != 0 and isSpace(start[n - 1])) n -= 1;
            return xstrndup(start, n);
        }
        p += 1;
    }
    return null;
}

var g_props_stale: u8 = 0;
fn propsStale() *anyopaque {
    return @ptrCast(&g_props_stale);
}
var g_stale_ctx: ?*ComputeCtx = null;
fn staleKeyHash(key: [*:0]const u8) usize {
    var hash: usize = 1469598103934665603;
    var i: usize = 0;
    while (key[i] != 0) : (i += 1) {
        hash ^= key[i];
        hash *%= 1099511628211;
    }
    return hash;
}
fn staleEntry(h: ?*const abi.Hash, key: [*:0]const u8) ?usize {
    const ctx = g_stale_ctx orelse return null;
    const hh = h orelse return null;
    const sh = ctx.stale_hash orelse return null;
    if (@intFromPtr(hh) != @intFromPtr(sh)) return null;
    if (ctx.stale_len > 16) {
        var slot = staleKeyHash(key) % ctx.stale_slots.len;
        for (0..ctx.stale_slots.len) |_| {
            const idx = ctx.stale_slots[slot];
            if (idx < 0) return null;
            if (c.strcmp(ctx.stale_keys[@intCast(idx)], key) == 0) return @intCast(idx);
            slot = (slot + 1) % ctx.stale_slots.len;
        }
        return null;
    }
    for (0..ctx.stale_len) |i| {
        if (c.strcmp(ctx.stale_keys[i], key) == 0) return i;
    }
    return null;
}
fn staleReset(ctx: *ComputeCtx) void {
    ctx.stale_len = 0;
    for (&ctx.stale_slots) |*slot| slot.* = -1;
}
fn staleClear(h: ?*const abi.Hash, key: [*:0]const u8) void {
    if (staleEntry(h, key)) |i| g_stale_ctx.?.stale_vals[i] = null;
}
fn propsGet(h: ?*const abi.Hash, key: [*:0]const u8) ?*anyopaque {
    const raw = if_hash_get(h, key) orelse return null;
    if (raw == propsStale()) return null;
    if (staleEntry(h, key)) |i| {
        if (g_stale_ctx.?.stale_vals[i] != null) return null;
    }
    return raw;
}
fn propsRemove(h: ?*abi.Hash, key: [*:0]const u8) void {
    const hh = h orelse return;
    if (staleEntry(hh, key)) |i| {
        g_stale_ctx.?.stale_vals[i] = propsStale();
        return;
    }
    const raw = if_hash_get(hh, key) orelse return;
    if (raw == propsStale()) return;
    _ = if_hash_set(hh, key, propsStale());
    g_stale_sentinel_pending = true;
}
const PropsMarkCtx = struct { dst: *abi.Hash, parent_props: ?*const abi.Hash = null, compute_ctx: *ComputeCtx };
fn propsMarkStaleCb(key: [*:0]const u8, value: ?*anyopaque, ud: ?*anyopaque) callconv(.c) void {
    const raw_ctx = ud orelse return;
    const ctx: *PropsMarkCtx = @ptrCast(@alignCast(raw_ctx));
    if (!isNonInheritedExtra(key)) {
        if (ctx.parent_props) |pp| {
            if (propsGet(pp, key) != null) return;
        }
    }
    const cc = ctx.compute_ctx;
    if (value != null and value.? != propsStale() and cc.stale_len < cc.stale_keys.len) {
        cc.stale_keys[cc.stale_len] = key;
        cc.stale_vals[cc.stale_len] = value;
        var slot = staleKeyHash(key) % cc.stale_slots.len;
        while (cc.stale_slots[slot] >= 0) slot = (slot + 1) % cc.stale_slots.len;
        cc.stale_slots[slot] = @intCast(cc.stale_len);
        cc.stale_len += 1;
        return;
    }
    _ = if_hash_set(ctx.dst, key, propsStale());
    g_stale_sentinel_pending = true;
}
const PropsSweepCtx = struct { keys: [512][*:0]const u8 = undefined, len: usize = 0 };
fn propsSweepCb(key: [*:0]const u8, value: ?*anyopaque, ud: ?*anyopaque) callconv(.c) void {
    const raw = value orelse return;
    if (raw != propsStale()) return;
    const raw_ctx = ud orelse return;
    const ctx: *PropsSweepCtx = @ptrCast(@alignCast(raw_ctx));
    if (ctx.len < ctx.keys.len) {
        ctx.keys[ctx.len] = key;
        ctx.len += 1;
    }
}
fn propsSweep(ctx: *ComputeCtx, h: ?*abi.Hash) void {
    const hh = h orelse return;
    if (g_stale_ctx == ctx and ctx.stale_hash == hh) {
        if (!g_deadline_hit) {
            for (0..ctx.stale_len) |i| {
                if (ctx.stale_vals[i] != null) _ = if_hash_remove(hh, ctx.stale_keys[i]);
            }
        }
        staleReset(ctx);
        ctx.stale_hash = null;
        g_stale_ctx = null;
    }
    while (true) {
        var sweep_ctx = PropsSweepCtx{};
        if_hash_foreach(hh, propsSweepCb, &sweep_ctx);
        if (sweep_ctx.len == 0) return;
        for (sweep_ctx.keys[0..sweep_ctx.len]) |key| _ = if_hash_remove(hh, key);
        if (sweep_ctx.len < sweep_ctx.keys.len) return;
    }
}
fn getExtra(st: *const Style, key: [*:0]const u8) ?[*:0]const u8 {
    if (st.custom_props == null) return null;
    if (propsGet(st.custom_props, key)) |raw| return @ptrCast(raw);
    return null;
}
fn internDup(ctx: *ComputeCtx, value: [*:0]const u8) ?[*:0]u8 {
    const n = c.strlen(value);
    if (n > 1024) return if_arena_strdup(ctx.doc.arena, value);
    var hash: u64 = 1469598103934665603;
    for (0..n) |i| {
        hash ^= value[i];
        hash *%= 1099511628211;
    }
    const start: usize = @intCast(hash % ctx.intern.len);
    for (0..8) |probe| {
        const slot = &ctx.intern[(start + probe) % ctx.intern.len];
        if (slot.*) |existing| {
            if (c.strcmp(existing, value) == 0) return @constCast(existing);
        } else {
            const dup = if_arena_strdup(ctx.doc.arena, value);
            if (dup) |d| slot.* = d;
            return dup;
        }
    }
    const dup = if_arena_strdup(ctx.doc.arena, value);
    if (dup) |d| ctx.intern[start] = d;
    return dup;
}
fn storeExtra(ctx: *ComputeCtx, st: *Style, key: [*:0]const u8, value: [*:0]const u8) void {
    if (st.custom_props == null) return;
    if (getExtra(st, key)) |existing| {
        if (c.strcmp(existing, value) == 0) return;
    }
    if (staleEntry(st.custom_props, key)) |i| {
        const cc = g_stale_ctx.?;
        if (cc.stale_vals[i]) |old| {
            if (old != propsStale() and c.strcmp(@ptrCast(old), value) == 0) {
                cc.stale_vals[i] = null;
                return;
            }
        }
        cc.stale_vals[i] = null;
    }
    const dup = internDup(ctx, value);
    _ = if_hash_set(st.custom_props, key, @ptrCast(dup));
}
fn propsSetIfChanged(h: ?*abi.Hash, key: [*:0]const u8, value: ?*anyopaque) void {
    const hh = h orelse return;
    if (staleEntry(hh, key)) |i| {
        const cc = g_stale_ctx.?;
        if (cc.stale_vals[i]) |old| {
            if (old != propsStale() and value != null and c.strcmp(@ptrCast(old), @ptrCast(value.?)) == 0) {
                cc.stale_vals[i] = null;
                return;
            }
            cc.stale_vals[i] = null;
            _ = if_hash_set(hh, key, value);
            return;
        }
    }
    if (if_hash_get(hh, key)) |existing| {
        if (existing != propsStale() and value != null and c.strcmp(@ptrCast(existing), @ptrCast(value.?)) == 0) return;
    }
    _ = if_hash_set(hh, key, value);
}
fn propsSetInterned(ctx: *ComputeCtx, h: ?*abi.Hash, key: [*:0]const u8, value: [*:0]const u8) void {
    const hh = h orelse return;
    if (staleEntry(hh, key)) |i| {
        const cc = g_stale_ctx.?;
        if (cc.stale_vals[i]) |old| {
            if (old != propsStale() and c.strcmp(@ptrCast(old), value) == 0) {
                cc.stale_vals[i] = null;
                return;
            }
        }
    } else if (propsGet(hh, key)) |existing| {
        if (c.strcmp(@ptrCast(existing), value) == 0) return;
    }
    const dup = internDup(ctx, value);
    propsSetIfChanged(hh, key, @ptrCast(dup));
}
fn storeExtraForce(ctx: *ComputeCtx, st: *Style, key: [*:0]const u8, value: [*:0]const u8) void {
    propsSetInterned(ctx, st.custom_props, key, value);
}
fn extractGradient(value: [*:0]const u8) ?[*:0]u8 {
    const names = [_][*:0]const u8{ "linear-gradient(", "radial-gradient(", "conic-gradient(", "repeating-linear-gradient(", "repeating-radial-gradient(", "repeating-conic-gradient(" };
    for (names) |name| {
        var p: [*]const u8 = value;
        const nl = c.strlen(name);
        while (p[0] != 0) {
            var match = true;
            for (0..nl) |i| if (lowerCh(p[i]) != name[i]) {
                match = false;
                break;
            };
            if (match) {
                var depth: i32 = 0;
                var q = p;
                while (q[0] != 0) {
                    if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                        depth -= 1;
                        if (depth == 0) {
                            q += 1;
                            break;
                        }
                    }
                    q += 1;
                }
                return xstrndup(p, @intFromPtr(q) - @intFromPtr(p));
            }
            p += 1;
        }
    }
    return null;
}
fn isInheritedProp(prop: [*:0]const u8) bool {
    const inherited = [_][*:0]const u8{ "color", "font-size", "font-weight", "font-family", "font-style", "font-stretch", "font-variation-settings", "font-feature-settings", "font-kerning", "font-variant", "font-variant-ligatures", "font-variant-caps", "font-variant-numeric", "font-variant-alternates", "font-variant-east-asian", "font-variant-position", "font-variant-emoji", "font-synthesis", "font-synthesis-weight", "font-synthesis-style", "font-synthesis-small-caps", "line-height", "text-align", "text-indent", "text-transform", "letter-spacing", "word-spacing", "white-space", "visibility", "direction", "writing-mode", "text-orientation", "text-combine-upright", "hyphens", "text-justify", "border-collapse", "border-spacing", "caption-side", "empty-cells", "list-style", "list-style-type", "list-style-position", "list-style-image", "quotes", "tab-size", "orphans", "widows", "text-shadow", "cursor", "pointer-events", "color-scheme", "forced-color-adjust", "print-color-adjust", "accent-color", "caret-color", "text-size-adjust", "overflow-wrap", "word-wrap", "word-break", "line-break", "ruby-position", "text-emphasis", "text-emphasis-color", "text-emphasis-style" };
    for (inherited) |k| if (c.strcmp(prop, k) == 0) return true;
    return false;
}
fn removeExtra(st: *Style, key: [*:0]const u8) void {
    propsRemove(st.custom_props, key);
}
fn isAnimFamilyProp(prop: [*:0]const u8) bool {
    return c.strcmp(prop, "animation") == 0 or c.strncmp(prop, "animation-", 10) == 0;
}
fn animOrderNote(ctx: *ComputeCtx, st: *Style, order_key: [*:0]const u8, prop: [*:0]const u8) void {
    var seq: i32 = 1;
    var out: [1024]u8 = undefined;
    var out_len: usize = 0;
    if (getExtra(st, order_key)) |old| {
        var i: usize = 0;
        while (old[i] != 0) {
            const start = i;
            while (old[i] != 0 and old[i] != ';') i += 1;
            const entry_len = i - start;
            if (old[i] == ';') i += 1;
            if (entry_len == 0) continue;
            var eq: usize = 0;
            while (eq < entry_len and old[start + eq] != '=') eq += 1;
            if (eq < entry_len) {
                var v: i32 = 0;
                var j = eq + 1;
                while (j < entry_len and old[start + j] >= '0' and old[start + j] <= '9') : (j += 1) {
                    if (v < 100000000) v = v * 10 + @as(i32, old[start + j] - '0');
                }
                if (v >= seq) seq = v + 1;
                if (eq == c.strlen(prop) and c.strncmp(old + start, prop, eq) == 0) continue;
            }
            if (out_len + entry_len + 1 >= out.len) continue;
            _ = c.memcpy(out[out_len..].ptr, old + start, entry_len);
            out_len += entry_len;
            out[out_len] = ';';
            out_len += 1;
        }
    }
    var tail: [128]u8 = undefined;
    _ = c.snprintf(&tail, tail.len, "%s=%d;", prop, seq);
    const tail_len = c.strlen(@ptrCast(&tail));
    if (out_len + tail_len >= out.len) return;
    _ = c.memcpy(out[out_len..].ptr, &tail, tail_len);
    out_len += tail_len;
    out[out_len] = 0;
    storeExtra(ctx, st, order_key, @ptrCast(&out));
}
fn animResetKeys(ctx: *ComputeCtx, st: *Style, parent: ?*const Style, inherit_it: bool, keys: []const [*:0]const u8) void {
    for (keys) |key| {
        if (inherit_it and parent != null) {
            if (getExtra(parent.?, key)) |v| {
                storeExtra(ctx, st, key, v);
                continue;
            }
        }
        removeExtra(st, key);
    }
}
const trans_covered_keys = [_][*:0]const u8{ "\x01transition-property", "\x01transition-duration", "\x01transition-delay", "\x01transition-timing-function", "\x01transition-behavior" };
const anim_covered_keys = [_][*:0]const u8{ "\x01animation-name", "\x01animation-duration", "\x01animation-delay", "\x01animation-timing-function", "\x01animation-iteration-count", "\x01animation-direction", "\x01animation-fill-mode", "\x01animation-play-state", "\x01animation-timeline", "\x01animation-range", "\x01animation-range-start", "\x01animation-range-end", "\x01animation-composition" };
fn resetProp(ctx: *ComputeCtx, st: *Style, prop: [*:0]const u8, parent: ?*const Style, inherit_it: bool) void {
    const par = parent;
    if (c.strcmp(prop, "display") == 0) {
        st.display = if (inherit_it and par != null) par.?.display else 1;
        if (inherit_it and par != null) {
            if (getExtra(par.?, "\x01display-kw")) |kw| storeExtra(ctx, st, "\x01display-kw", kw) else removeExtra(st, "\x01display-kw");
        } else removeExtra(st, "\x01display-kw");
    } else if (c.strcmp(prop, "position") == 0) {
        st.position = if (inherit_it and par != null) par.?.position else 0;
    } else if (c.strcmp(prop, "width") == 0 or c.strcmp(prop, "inline-size") == 0) {
        st.width = if (inherit_it and par != null) par.?.width else .{ .value = 0, .unit = 0 };
    } else if (c.strcmp(prop, "height") == 0 or c.strcmp(prop, "block-size") == 0) {
        st.height = if (inherit_it and par != null) par.?.height else .{ .value = 0, .unit = 0 };
    } else if (c.strcmp(prop, "min-width") == 0 or c.strcmp(prop, "min-inline-size") == 0) {
        st.min_width = if (inherit_it and par != null) par.?.min_width else .{ .value = 0, .unit = 0 };
    } else if (c.strcmp(prop, "max-width") == 0 or c.strcmp(prop, "max-inline-size") == 0) {
        st.max_width = if (inherit_it and par != null) par.?.max_width else .{ .value = 0, .unit = 0 };
    } else if (c.strcmp(prop, "min-height") == 0 or c.strcmp(prop, "min-block-size") == 0) {
        st.min_height = if (inherit_it and par != null) par.?.min_height else .{ .value = 0, .unit = 0 };
    } else if (c.strcmp(prop, "max-height") == 0 or c.strcmp(prop, "max-block-size") == 0) {
        st.max_height = if (inherit_it and par != null) par.?.max_height else .{ .value = 0, .unit = 0 };
    } else if (c.strcmp(prop, "margin") == 0) {
        st.margin = if (inherit_it and par != null) par.?.margin else .{ .{ .value = 0, .unit = 1 }, .{ .value = 0, .unit = 1 }, .{ .value = 0, .unit = 1 }, .{ .value = 0, .unit = 1 } };
    } else if (c.strcmp(prop, "padding") == 0) {
        st.padding = if (inherit_it and par != null) par.?.padding else .{ .{ .value = 0, .unit = 1 }, .{ .value = 0, .unit = 1 }, .{ .value = 0, .unit = 1 }, .{ .value = 0, .unit = 1 } };
    } else if (c.strncmp(prop, "margin-", 7) == 0 or c.strncmp(prop, "padding-", 8) == 0) {
        const is_margin = prop[0] == 'm';
        const rest = if (is_margin) prop + 7 else prop + 8;
        const side = sideIndex(rest);
        if (side >= 0) {
            const si: usize = @intCast(side);
            if (is_margin) st.margin[si] = if (inherit_it and par != null) par.?.margin[si] else .{ .value = 0, .unit = 1 } else st.padding[si] = if (inherit_it and par != null) par.?.padding[si] else .{ .value = 0, .unit = 1 };
        }
    } else if (c.strcmp(prop, "color") == 0) {
        st.color = if (par != null) par.?.color else 0x000000FF;
    } else if (c.strcmp(prop, "background-color") == 0 or c.strcmp(prop, "background") == 0) {
        if (inherit_it and par != null) {
            st.background_color = par.?.background_color;
            st.has_background = par.?.has_background;
            st.bg_image = par.?.bg_image;
        } else {
            st.background_color = 0;
            st.has_background = false;
            st.bg_image = null;
            storeExtra(ctx, st, "\x01bg-gradient", "none");
            storeExtra(ctx, st, "\x01bg-layers", "none");
        }
    } else if (c.strcmp(prop, "background-image") == 0) {
        st.bg_image = if (inherit_it and par != null) par.?.bg_image else null;
        if (!inherit_it) storeExtra(ctx, st, "\x01bg-gradient", "none");
    } else if (c.strcmp(prop, "font-size") == 0) {
        st.font_size = if (par != null) par.?.font_size else 16;
        if (!inherit_it) st.font_size = 16;
    } else if (c.strcmp(prop, "font-weight") == 0) {
        st.font_weight = if (inherit_it and par != null) par.?.font_weight else 400;
    } else if (c.strcmp(prop, "font") == 0) {
        st.font_size = if (inherit_it and par != null) par.?.font_size else 16;
        st.font_weight = if (inherit_it and par != null) par.?.font_weight else 400;
        if (!inherit_it) removeExtra(st, "\x01font-family");
    } else if (c.strcmp(prop, "text-align") == 0) {
        st.text_align = if (inherit_it and par != null) par.?.text_align else 0;
        if (inherit_it and par != null) {
            if (getExtra(par.?, "\x01text-align-kw")) |kw| storeExtra(ctx, st, "\x01text-align-kw", kw) else removeExtra(st, "\x01text-align-kw");
        } else removeExtra(st, "\x01text-align-kw");
        {
            const kw = getExtra(st, "\x01text-align-kw");
            if (kw == null or valueEq(kw.?, "start")) {
                st.text_align = if (isRtl(st)) 2 else 0;
            } else if (valueEq(kw.?, "end")) {
                st.text_align = if (isRtl(st)) 0 else 2;
            }
        }
    } else if (c.strcmp(prop, "line-height") == 0) {
        st.line_height = if (inherit_it and par != null) par.?.line_height else 0;
    } else if (c.strcmp(prop, "white-space") == 0) {
        st.white_space = if (inherit_it and par != null) par.?.white_space else 0;
    } else if (c.strcmp(prop, "visibility") == 0) {
        st.visibility_hidden = if (inherit_it and par != null) par.?.visibility_hidden else false;
    } else if (c.strcmp(prop, "opacity") == 0) {
        st.opacity = if (inherit_it and par != null) par.?.opacity else 1;
    } else if (c.strcmp(prop, "z-index") == 0) {
        st.z_index = if (inherit_it and par != null) par.?.z_index else 0;
    } else if (c.strcmp(prop, "transform") == 0) {
        if (inherit_it and par != null) {
            st.transform_dx = par.?.transform_dx;
            st.transform_dy = par.?.transform_dy;
            st.transform_scale = par.?.transform_scale;
        } else {
            st.transform_dx = 0;
            st.transform_dy = 0;
            st.transform_scale = 1;
            removeExtra(st, "\x01transform");
        }
    } else if (c.strcmp(prop, "border") == 0 or c.strncmp(prop, "border-", 7) == 0) {
        if (inherit_it and par != null) {
            st.border_width = par.?.border_width;
            st.border_color = par.?.border_color;
            st.border_radius = par.?.border_radius;
        } else {
            st.border_width = .{ 0, 0, 0, 0 };
            if (ctx.spec_style == st) {
                ctx.spec_style = null;
                ctx.spec_dirty = false;
            }
            removeExtra(st, "\x01border-width-spec");
            st.border_color = st.color;
            if (c.strcmp(prop, "border-radius") == 0) st.border_radius = 0;
        }
    } else if (c.strcmp(prop, "flex") == 0 or c.strcmp(prop, "flex-grow") == 0 or c.strcmp(prop, "flex-shrink") == 0 or c.strcmp(prop, "flex-basis") == 0) {
        if (inherit_it and par != null) {
            st.flex_grow = par.?.flex_grow;
            st.flex_shrink = par.?.flex_shrink;
            st.flex_basis = par.?.flex_basis;
        } else {
            st.flex_grow = 0;
            st.flex_shrink = 1;
            st.flex_basis = .{ .value = 0, .unit = 0 };
        }
    } else if (c.strcmp(prop, "order") == 0) {
        st.order = if (inherit_it and par != null) par.?.order else 0;
    } else if (c.strcmp(prop, "gap") == 0 or c.strcmp(prop, "row-gap") == 0 or c.strcmp(prop, "column-gap") == 0) {
        if (inherit_it and par != null) {
            st.gap = par.?.gap;
            st.gap_row = par.?.gap_row;
        } else {
            st.gap = 0;
            st.gap_row = 0;
        }
    } else if (c.strcmp(prop, "top") == 0 or c.strcmp(prop, "left") == 0 or c.strcmp(prop, "right") == 0 or c.strcmp(prop, "bottom") == 0 or c.strcmp(prop, "inset") == 0) {
        const auto_len = abi.Length{ .value = 0, .unit = 0 };
        if (c.strcmp(prop, "top") == 0 or c.strcmp(prop, "inset") == 0) st.top = if (inherit_it and par != null) par.?.top else auto_len;
        if (c.strcmp(prop, "left") == 0 or c.strcmp(prop, "inset") == 0) st.left = if (inherit_it and par != null) par.?.left else auto_len;
        if (c.strcmp(prop, "right") == 0 or c.strcmp(prop, "inset") == 0) st.right = if (inherit_it and par != null) par.?.right else auto_len;
        if (c.strcmp(prop, "bottom") == 0 or c.strcmp(prop, "inset") == 0) st.bottom = if (inherit_it and par != null) par.?.bottom else auto_len;
    } else if (c.strcmp(prop, "float") == 0) {
        st.float_side = if (inherit_it and par != null) par.?.float_side else 0;
        if (!inherit_it) {
            removeExtra(st, "\x01float");
            removeExtra(st, "\x01float-physical");
        }
    } else if (c.strcmp(prop, "clear") == 0) {
        st.clear_side = if (inherit_it and par != null) par.?.clear_side else 0;
        if (!inherit_it) {
            removeExtra(st, "\x01clear");
            removeExtra(st, "\x01clear-physical");
        }
    } else if (c.strcmp(prop, "overflow") == 0 or c.strcmp(prop, "overflow-x") == 0 or c.strcmp(prop, "overflow-y") == 0) {
        st.overflow_hidden = if (inherit_it and par != null) par.?.overflow_hidden else false;
        if (!inherit_it) {
            removeExtra(st, "\x01overflow-x");
            removeExtra(st, "\x01overflow-y");
        }
    } else if (c.strcmp(prop, "box-sizing") == 0) {
        st.box_sizing = if (inherit_it and par != null) par.?.box_sizing else 0;
    } else if (c.strcmp(prop, "aspect-ratio") == 0) {
        st.aspect_ratio = if (inherit_it and par != null) par.?.aspect_ratio else 0;
    } else {
        var keybuf: [64]u8 = undefined;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
        if (!inherit_it) {
            removeExtra(st, @ptrCast(&keybuf));
        } else if (par != null and par.?.custom_props != null) {
            if (propsGet(par.?.custom_props, @ptrCast(&keybuf))) |raw| {
                storeExtra(ctx, st, @ptrCast(&keybuf), @ptrCast(raw));
            }
        }
    }
}
fn applyCssWideKeyword(ctx: *ComputeCtx, st: *Style, prop: [*:0]const u8, value: [*:0]const u8, parent: ?*const Style) bool {
    const is_inherit = valueEq(value, "inherit");
    const is_initial = valueEq(value, "initial");
    const is_unset = valueEq(value, "unset") or valueEq(value, "revert") or valueEq(value, "revert-layer");
    if (!is_inherit and !is_initial and !is_unset) return false;
    if (c.strcmp(prop, "all") == 0) {
        const inherit_all = is_inherit;
        const props = [_][*:0]const u8{ "display", "position", "width", "height", "min-width", "max-width", "min-height", "max-height", "margin", "padding", "color", "background", "font", "text-align", "line-height", "white-space", "visibility", "opacity", "z-index", "transform", "border", "flex", "order", "gap", "inset", "float", "clear", "overflow", "box-sizing", "aspect-ratio" };
        for (props) |pr| {
            const do_inherit = inherit_all or (is_unset and isInheritedProp(pr));
            resetProp(ctx, st, pr, parent, do_inherit);
        }
        animOrderNote(ctx, st, "\x02animation-order", "all");
        animOrderNote(ctx, st, "\x02animation-order", "animation");
        animOrderNote(ctx, st, "\x02transition-order", "all");
        animOrderNote(ctx, st, "\x02transition-order", "transition");
        animResetKeys(ctx, st, parent, inherit_all, &anim_covered_keys);
        animResetKeys(ctx, st, parent, inherit_all, &.{"\x01animation"});
        animResetKeys(ctx, st, parent, inherit_all, &trans_covered_keys);
        animResetKeys(ctx, st, parent, inherit_all, &.{"\x01transition"});
        return true;
    }
    const do_inherit = is_inherit or (is_unset and isInheritedProp(prop));
    resetProp(ctx, st, prop, parent, do_inherit);
    return true;
}
fn evalNumericValue(ctx: *ComputeCtx, st: *Style, value: [*:0]const u8, out: *f32) bool {
    var v: [*]const u8 = value;
    while (isSpace(v[0])) v += 1;
    var cp = CalcParser{ .p = v, .ctx = ctx, .font = st.font_size, .hint = 1 };
    const r = calcExpr(&cp);
    if (!cp.ok) return false;
    calcSkip(&cp);
    if (cp.p[0] != 0 and cp.p[0] != '%') return false;
    if (cp.p[0] == '%') {
        const nv = r.px / 100.0;
        if (nv != nv or nv > 1.0e15 or nv < -1.0e15) return false;
        out.* = nv;
        return true;
    }
    const nv = r.px + r.pct / 100.0;
    if (nv != nv or nv > 1.0e15 or nv < -1.0e15) return false;
    out.* = nv;
    return true;
}
fn evalNumericOpt(ctx: *ComputeCtx, st: *Style, value: [*:0]const u8) ?f32 {
    var out: f32 = 0;
    if (evalNumericValue(ctx, st, value, &out)) return out;
    return null;
}
fn isRtl(st: *Style) bool {
    if (st.custom_props) |props| {
        if (propsGet(props, "\x01direction")) |raw| {
            const v: [*:0]const u8 = @ptrCast(raw);
            return valueEq(v, "rtl");
        }
    }
    return false;
}
const LogicalSides = struct { inline_start: usize, inline_end: usize, block_start: usize, block_end: usize, vertical: bool };
fn logicalSides(st: *const Style) LogicalSides {
    const rtl = blk: {
        if (st.custom_props) |props| {
            if (propsGet(props, "\x01direction")) |raw| break :blk valueEq(@ptrCast(raw), "rtl");
        }
        break :blk false;
    };
    var wm: [*:0]const u8 = "horizontal-tb";
    if (st.custom_props) |props| {
        if (propsGet(props, "\x01writing-mode")) |raw| wm = @ptrCast(raw);
    }
    if (valueEq(wm, "vertical-rl")) {
        return .{ .inline_start = if (rtl) 2 else 0, .inline_end = if (rtl) 0 else 2, .block_start = 1, .block_end = 3, .vertical = true };
    }
    if (valueEq(wm, "vertical-lr")) {
        return .{ .inline_start = if (rtl) 2 else 0, .inline_end = if (rtl) 0 else 2, .block_start = 3, .block_end = 1, .vertical = true };
    }
    if (valueEq(wm, "sideways-rl")) {
        return .{ .inline_start = if (rtl) 0 else 2, .inline_end = if (rtl) 2 else 0, .block_start = 1, .block_end = 3, .vertical = true };
    }
    if (valueEq(wm, "sideways-lr")) {
        return .{ .inline_start = if (rtl) 2 else 0, .inline_end = if (rtl) 0 else 2, .block_start = 3, .block_end = 1, .vertical = true };
    }
    return .{ .inline_start = if (rtl) 1 else 3, .inline_end = if (rtl) 3 else 1, .block_start = 0, .block_end = 2, .vertical = false };
}
fn logicalSideIndex(st: *const Style, rest: [*:0]const u8) i32 {
    const ls = logicalSides(st);
    if (c.strcmp(rest, "inline-start") == 0) return @intCast(ls.inline_start);
    if (c.strcmp(rest, "inline-end") == 0) return @intCast(ls.inline_end);
    if (c.strcmp(rest, "block-start") == 0) return @intCast(ls.block_start);
    if (c.strcmp(rest, "block-end") == 0) return @intCast(ls.block_end);
    return -1;
}
fn storeBorderSide(ctx: *ComputeCtx, st: *Style, side: usize, kind: [*:0]const u8, value: [*:0]const u8) void {
    const sides = [_][*:0]const u8{ "top", "right", "bottom", "left" };
    var keybuf: [64]u8 = undefined;
    _ = c.snprintf(&keybuf, keybuf.len, "\x01border-%s-%s", sides[side], kind);
    storeExtra(ctx, st, @ptrCast(&keybuf), value);
}
fn borderStyleIsNone(st: *const Style, side: usize) bool {
    const sides = [_][*:0]const u8{ "top", "right", "bottom", "left" };
    var keybuf: [64]u8 = undefined;
    _ = c.snprintf(&keybuf, keybuf.len, "\x01border-%s-style", sides[side]);
    const raw = getExtra(st, @ptrCast(&keybuf)) orelse return true;
    return valueEq(raw, "none") or valueEq(raw, "hidden");
}
fn flushBorderSpec(ctx: *ComputeCtx) void {
    if (!ctx.spec_dirty) {
        ctx.spec_style = null;
        return;
    }
    const st = ctx.spec_style orelse return;
    var valbuf: [96]u8 = undefined;
    _ = c.snprintf(&valbuf, valbuf.len, "%g,%g,%g,%g", @as(f64, ctx.spec_vals[0]), @as(f64, ctx.spec_vals[1]), @as(f64, ctx.spec_vals[2]), @as(f64, ctx.spec_vals[3]));
    ctx.spec_dirty = false;
    ctx.spec_style = null;
    storeExtraForce(ctx, st, "\x01border-width-spec", @ptrCast(&valbuf));
}
fn borderWidthSpec(ctx: *ComputeCtx, st: *const Style, side: usize) ?f32 {
    if (ctx.spec_style != null and ctx.spec_style.? == st) return ctx.spec_vals[side];
    const raw = getExtra(st, "\x01border-width-spec") orelse return null;
    var p: [*:0]const u8 = raw;
    for (0..4) |i| {
        if (p[0] == 0) return null;
        var end: [*]const u8 = p;
        const v = parseDouble(p, &end);
        if (@intFromPtr(end) == @intFromPtr(p)) return null;
        if (i == side) return @floatCast(v);
        p = @ptrCast(end);
        if (p[0] == ',') p += 1;
    }
    return null;
}
fn setBorderWidthSpec(ctx: *ComputeCtx, st: *Style, side: usize, width: f32) void {
    if (ctx.spec_style == null or ctx.spec_style.? != st) {
        flushBorderSpec(ctx);
        ctx.spec_vals = .{ -1, -1, -1, -1 };
        if (getExtra(st, "\x01border-width-spec")) |raw| {
            var p: [*:0]const u8 = raw;
            for (0..4) |i| {
                if (p[0] == 0) break;
                var end: [*]const u8 = p;
                const v = parseDouble(p, &end);
                if (@intFromPtr(end) == @intFromPtr(p)) break;
                ctx.spec_vals[i] = @floatCast(v);
                p = @ptrCast(end);
                if (p[0] == ',') p += 1;
            }
        }
        ctx.spec_style = st;
    }
    ctx.spec_vals[side] = @max(0, width);
    ctx.spec_dirty = true;
    st.border_width[side] = if (borderStyleIsNone(st, side)) 0 else @max(0, width);
}
fn setBorderWidthSpecAll(ctx: *ComputeCtx, st: *Style, widths: [4]f32) void {
    if (ctx.spec_style != null and ctx.spec_style.? != st) flushBorderSpec(ctx);
    ctx.spec_vals = widths;
    ctx.spec_style = st;
    ctx.spec_dirty = true;
    for (0..4) |i| st.border_width[i] = if (borderStyleIsNone(st, i)) 0 else widths[i];
}
fn applyBorderStyleSide(ctx: *ComputeCtx, st: *Style, side: usize, style_text: [*:0]const u8) void {
    storeBorderSide(ctx, st, side, "style", style_text);
    if (valueEq(style_text, "none") or valueEq(style_text, "hidden")) {
        st.border_width[side] = 0;
        return;
    }
    if (borderWidthSpec(ctx, st, side)) |v| {
        if (v >= 0) {
            st.border_width[side] = v;
            return;
        }
    }
    if (st.border_width[side] <= 0) st.border_width[side] = 3;
}
fn logicalFloatPhysical(st: *const Style, start: bool) [*:0]const u8 {
    const ls = logicalSides(st);
    const side = if (start) ls.inline_start else ls.inline_end;
    return if (side == 0) "top" else if (side == 1) "right" else if (side == 2) "bottom" else "left";
}
fn logicalFloatSide(st: *const Style, start: bool) c_int {
    const ls = logicalSides(st);
    const side = if (ls.vertical) (if (start) ls.block_start else ls.block_end) else (if (start) ls.inline_start else ls.inline_end);
    return if (side == 1) 2 else 1;
}
fn appendLayerText(all: [*]u8, all_len: usize, used: *usize, layer: [*:0]const u8) void {
    if (used.* >= all_len) return;
    const written = c.snprintf(all + used.*, all_len - used.*, if (used.* == 0) "%s" else ", %s", layer);
    if (written > 0) used.* = @min(all_len - 1, used.* + @as(usize, @intCast(written)));
}

fn splitBgLayers(value: [*:0]const u8, parts: [*][1024]u8, max_parts: usize) usize {
    var count: usize = 0;
    var start: [*]const u8 = value;
    var p: [*]const u8 = value;
    while (true) {
        var depth: i32 = 0;
        var quote: u8 = 0;
        while (p[0] != 0) {
            const ch = p[0];
            if (quote != 0) {
                if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '(') depth += 1 else if (ch == ')') {
                if (depth > 0) depth -= 1;
            } else if (ch == ',' and depth == 0) break;
            p += 1;
        }
        if (count < max_parts) {
            var a = start;
            var n = @intFromPtr(p) - @intFromPtr(start);
            while (n != 0 and isSpace(a[0])) {
                a += 1;
                n -= 1;
            }
            while (n != 0 and isSpace(a[n - 1])) n -= 1;
            if (n >= 1024) n = 1023;
            _ = c.memcpy(&parts[count], a, n);
            parts[count][n] = 0;
            count += 1;
        }
        if (p[0] == 0) break;
        p += 1;
        start = p;
    }
    return count;
}
fn bgLayerImageText(layer: [*:0]const u8, buf: [*]u8, buf_len: usize) void {
    if (extractGradient(layer)) |grad| {
        _ = c.snprintf(buf, buf_len, "%s", grad);
        c.free(@ptrCast(grad));
        return;
    }
    if (extractCssUrl(layer)) |url| {
        _ = c.snprintf(buf, buf_len, "url(\"%s\")", url);
        c.free(@ptrCast(url));
        return;
    }
    const fns = [_][*:0]const u8{ "image-set(", "-webkit-image-set(", "cross-fade(", "element(", "paint(", "image(" };
    for (fns) |name| {
        var p: [*]const u8 = layer;
        const nl = c.strlen(name);
        while (p[0] != 0) {
            var match = true;
            for (0..nl) |i| if (lowerCh(p[i]) != name[i]) {
                match = false;
                break;
            };
            if (match) {
                var depth: i32 = 0;
                var q = p;
                while (q[0] != 0) {
                    if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                        depth -= 1;
                        if (depth == 0) {
                            q += 1;
                            break;
                        }
                    }
                    q += 1;
                }
                const n = @min(@intFromPtr(q) - @intFromPtr(p), buf_len - 1);
                _ = c.memcpy(buf, p, n);
                buf[n] = 0;
                return;
            }
            p += 1;
        }
    }
    _ = c.snprintf(buf, buf_len, "none");
}
fn storeBgImages(ctx: *ComputeCtx, st: *Style, value: [*:0]const u8) void {
    var layers: [16][1024]u8 = undefined;
    const n = splitBgLayers(value, &layers, 16);
    var all: [4096]u8 = undefined;
    all[0] = 0;
    var used: usize = 0;
    for (0..n) |i| {
        var img: [1024]u8 = undefined;
        bgLayerImageText(@ptrCast(&layers[i]), &img, img.len);
        appendLayerText(&all, all.len, &used, @ptrCast(&img));
    }
    if (used == 0) _ = c.snprintf(&all, all.len, "none");
    storeExtra(ctx, st, "\x01bg-images", @ptrCast(&all));
}
fn decomposeBgPosition(pos: [*:0]const u8, xbuf: [*]u8, xlen: usize, ybuf: [*]u8, ylen: usize) void {
    _ = c.snprintf(xbuf, xlen, "0%%");
    _ = c.snprintf(ybuf, ylen, "0%%");
    var layers: [16][1024]u8 = undefined;
    const nl = splitBgLayers(pos, &layers, 16);
    var xall: [1024]u8 = undefined;
    var yall: [1024]u8 = undefined;
    xall[0] = 0;
    yall[0] = 0;
    var xused: usize = 0;
    var yused: usize = 0;
    for (0..nl) |li| {
        var parts: [8][192]u8 = undefined;
        const n = splitValues(@ptrCast(&layers[li]), &parts, 8);
        var x: [256]u8 = undefined;
        var y: [256]u8 = undefined;
        x[0] = 0;
        y[0] = 0;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const tok = partZ(&parts, i);
            const horiz = valueEq(tok, "left") or valueEq(tok, "right");
            const vert = valueEq(tok, "top") or valueEq(tok, "bottom");
            if (horiz or vert) {
                var comp: [256]u8 = undefined;
                _ = c.snprintf(&comp, comp.len, "%s", tok);
                if (i + 1 < n) {
                    const next = partZ(&parts, i + 1);
                    const next_kw = valueEq(next, "left") or valueEq(next, "right") or valueEq(next, "top") or valueEq(next, "bottom") or valueEq(next, "center");
                    if (!next_kw) {
                        var tmp: [256]u8 = undefined;
                        _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(&comp)), next);
                        _ = c.snprintf(&comp, comp.len, "%s", @as([*:0]const u8, @ptrCast(&tmp)));
                        i += 1;
                    }
                }
                if (horiz) {
                    _ = c.snprintf(&x, x.len, "%s", @as([*:0]const u8, @ptrCast(&comp)));
                } else {
                    _ = c.snprintf(&y, y.len, "%s", @as([*:0]const u8, @ptrCast(&comp)));
                }
            } else if (valueEq(tok, "center")) {
                if (x[0] == 0) {
                    _ = c.snprintf(&x, x.len, "center");
                } else if (y[0] == 0) {
                    _ = c.snprintf(&y, y.len, "center");
                }
            } else {
                if (x[0] == 0) {
                    _ = c.snprintf(&x, x.len, "%s", tok);
                } else if (y[0] == 0) {
                    _ = c.snprintf(&y, y.len, "%s", tok);
                }
            }
        }
        if (x[0] == 0) _ = c.snprintf(&x, x.len, "center");
        if (y[0] == 0) _ = c.snprintf(&y, y.len, "center");
        appendLayerText(&xall, xall.len, &xused, @ptrCast(&x));
        appendLayerText(&yall, yall.len, &yused, @ptrCast(&y));
    }
    if (xused != 0) _ = c.snprintf(xbuf, xlen, "%s", @as([*:0]const u8, @ptrCast(&xall)));
    if (yused != 0) _ = c.snprintf(ybuf, ylen, "%s", @as([*:0]const u8, @ptrCast(&yall)));
}
fn storeBgPositionXY(ctx: *ComputeCtx, st: *Style, pos: [*:0]const u8) void {
    var xbuf: [1024]u8 = undefined;
    var ybuf: [1024]u8 = undefined;
    decomposeBgPosition(pos, &xbuf, xbuf.len, &ybuf, ybuf.len);
    storeExtra(ctx, st, "\x01background-position-x", @ptrCast(&xbuf));
    storeExtra(ctx, st, "\x01background-position-y", @ptrCast(&ybuf));
}
fn applyBackgroundShorthand(ctx: *ComputeCtx, st: *Style, value: [*:0]const u8) void {
    st.has_background = false;
    st.background_color = 0;
    st.bg_image = null;
    st.bg_size = 0;
    storeExtra(ctx, st, "\x01bg-gradient", "none");
    storeExtra(ctx, st, "\x01bg-layers", value);
    if (extractGradient(value)) |grad| {
        storeExtra(ctx, st, "\x01bg-gradient", grad);
        c.free(@ptrCast(grad));
    }
    if (extractCssUrl(value)) |url| {
        st.bg_image = if_arena_strdup(ctx.doc.arena, url);
        c.free(@ptrCast(url));
    }
    var pos_all: [1024]u8 = undefined;
    var repeat_all: [512]u8 = undefined;
    var size_all: [512]u8 = undefined;
    var attach_all: [256]u8 = undefined;
    var clip_all: [256]u8 = undefined;
    var origin_all: [256]u8 = undefined;
    pos_all[0] = 0;
    repeat_all[0] = 0;
    size_all[0] = 0;
    attach_all[0] = 0;
    clip_all[0] = 0;
    origin_all[0] = 0;
    var pos_used: usize = 0;
    var repeat_used: usize = 0;
    var size_used: usize = 0;
    var attach_used: usize = 0;
    var clip_used: usize = 0;
    var origin_used: usize = 0;
    var layer_start: [*]const u8 = value;
    var p: [*]const u8 = value;
    var layer_index: usize = 0;
    while (true) {
        var depth: i32 = 0;
        var quote: u8 = 0;
        while (p[0] != 0) {
            const ch = p[0];
            if (quote != 0) {
                if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '(') depth += 1 else if (ch == ')') {
                if (depth > 0) depth -= 1;
            } else if (ch == ',' and depth == 0) break;
            p += 1;
        }
        const layer_len = @intFromPtr(p) - @intFromPtr(layer_start);
        var layer_buf: [1024]u8 = undefined;
        const copy_len = @min(layer_len, layer_buf.len - 1);
        _ = c.memcpy(&layer_buf, layer_start, copy_len);
        layer_buf[copy_len] = 0;
        var pos_buf: [256]u8 = undefined;
        var repeat_buf: [96]u8 = undefined;
        var size_buf: [192]u8 = undefined;
        var attach_buf: [32]u8 = undefined;
        var clip_buf: [32]u8 = undefined;
        var origin_buf: [32]u8 = undefined;
        pos_buf[0] = 0;
        repeat_buf[0] = 0;
        size_buf[0] = 0;
        _ = c.snprintf(&attach_buf, attach_buf.len, "scroll");
        _ = c.snprintf(&clip_buf, clip_buf.len, "border-box");
        _ = c.snprintf(&origin_buf, origin_buf.len, "padding-box");
        var box_count: usize = 0;
        var in_size = false;
        var parts: [24][192]u8 = undefined;
        const n = splitValues(@ptrCast(&layer_buf), &parts, 24);
        for (0..n) |i| {
            var tok: [*:0]const u8 = partZ(&parts, i);
            var after_slash: ?[*:0]const u8 = null;
            if (findChar(tok, '(') == null) {
                if (findChar(tok, '/')) |slash| {
                    if (slash[1] != 0) after_slash = @ptrCast(slash + 1);
                    @constCast(slash)[0] = 0;
                    if (tok[0] == 0) {
                        in_size = true;
                        if (after_slash) |sz| tok = sz else continue;
                    }
                }
            }
            const is_repeat = valueEq(tok, "repeat") or valueEq(tok, "repeat-x") or valueEq(tok, "repeat-y") or valueEq(tok, "no-repeat") or valueEq(tok, "space") or valueEq(tok, "round");
            const is_box = valueEq(tok, "border-box") or valueEq(tok, "padding-box") or valueEq(tok, "content-box") or valueEq(tok, "text");
            const is_attach = valueEq(tok, "scroll") or valueEq(tok, "fixed") or valueEq(tok, "local");
            const is_pos_kw = valueEq(tok, "left") or valueEq(tok, "right") or valueEq(tok, "top") or valueEq(tok, "bottom") or valueEq(tok, "center");
            var len: abi.Length = .{ .value = 0, .unit = 0 };
            const is_len = parseLength(tok, &len) and len.unit != 0;
            const is_math = c.strncasecmp(tok, "calc(", 5) == 0 or c.strncasecmp(tok, "min(", 4) == 0 or c.strncasecmp(tok, "max(", 4) == 0 or c.strncasecmp(tok, "clamp(", 6) == 0;
            if (in_size and (valueEq(tok, "cover") or valueEq(tok, "contain") or valueEq(tok, "auto") or is_len or is_math)) {
                if (size_buf[0] == 0) {
                    _ = c.snprintf(&size_buf, size_buf.len, "%s", tok);
                } else {
                    var tmp: [192]u8 = undefined;
                    _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(&size_buf)), tok);
                    _ = c.snprintf(&size_buf, size_buf.len, "%s", @as([*:0]const u8, @ptrCast(&tmp)));
                    in_size = false;
                }
                if (valueEq(tok, "cover") or valueEq(tok, "contain")) in_size = false;
            } else if (is_repeat) {
                if (repeat_buf[0] == 0 or valueEq(tok, "repeat-x") or valueEq(tok, "repeat-y") or valueEq(tok, "no-repeat")) {
                    _ = c.snprintf(&repeat_buf, repeat_buf.len, "%s", tok);
                } else {
                    var tmp: [96]u8 = undefined;
                    _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(&repeat_buf)), tok);
                    _ = c.snprintf(&repeat_buf, repeat_buf.len, "%s", @as([*:0]const u8, @ptrCast(&tmp)));
                }
                in_size = false;
            } else if (is_attach) {
                _ = c.snprintf(&attach_buf, attach_buf.len, "%s", tok);
                in_size = false;
            } else if (is_box) {
                if (box_count == 0) {
                    _ = c.snprintf(&origin_buf, origin_buf.len, "%s", tok);
                    _ = c.snprintf(&clip_buf, clip_buf.len, "%s", tok);
                } else {
                    _ = c.snprintf(&clip_buf, clip_buf.len, "%s", tok);
                }
                box_count += 1;
                in_size = false;
            } else if (is_pos_kw or is_len or is_math) {
                if (pos_buf[0] == 0) {
                    _ = c.snprintf(&pos_buf, pos_buf.len, "%s", tok);
                } else {
                    var tmp: [256]u8 = undefined;
                    _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(&pos_buf)), tok);
                    _ = c.snprintf(&pos_buf, pos_buf.len, "%s", @as([*:0]const u8, @ptrCast(&tmp)));
                }
            } else {
                var rgba: u32 = 0;
                if (if_css_parse_color(tok, &rgba)) {
                    st.background_color = rgba;
                    st.has_background = (rgba & 0xFF) != 0;
                }
                in_size = false;
            }
            if (after_slash) |sz| {
                in_size = true;
                if (size_buf[0] == 0) _ = c.snprintf(&size_buf, size_buf.len, "%s", sz);
                if (valueEq(sz, "cover") or valueEq(sz, "contain")) in_size = false;
            }
        }
        if (pos_buf[0] == 0) _ = c.snprintf(&pos_buf, pos_buf.len, "0%% 0%%");
        if (repeat_buf[0] == 0) _ = c.snprintf(&repeat_buf, repeat_buf.len, "repeat");
        if (size_buf[0] == 0) _ = c.snprintf(&size_buf, size_buf.len, "auto");
        if (layer_index == 0) {
            if (valueEq(@ptrCast(&size_buf), "cover")) st.bg_size = 1 else if (valueEq(@ptrCast(&size_buf), "contain")) st.bg_size = 2;
        }
        appendLayerText(&pos_all, pos_all.len, &pos_used, @ptrCast(&pos_buf));
        appendLayerText(&repeat_all, repeat_all.len, &repeat_used, @ptrCast(&repeat_buf));
        appendLayerText(&size_all, size_all.len, &size_used, @ptrCast(&size_buf));
        appendLayerText(&attach_all, attach_all.len, &attach_used, @ptrCast(&attach_buf));
        appendLayerText(&clip_all, clip_all.len, &clip_used, @ptrCast(&clip_buf));
        appendLayerText(&origin_all, origin_all.len, &origin_used, @ptrCast(&origin_buf));
        layer_index += 1;
        if (p[0] == 0) break;
        p += 1;
        layer_start = p;
    }
    storeExtra(ctx, st, "\x01background-position", @ptrCast(&pos_all));
    storeExtra(ctx, st, "\x01background-repeat", @ptrCast(&repeat_all));
    storeExtra(ctx, st, "\x01background-size", @ptrCast(&size_all));
    storeExtra(ctx, st, "\x01background-attachment", @ptrCast(&attach_all));
    storeExtra(ctx, st, "\x01background-clip", @ptrCast(&clip_all));
    storeExtra(ctx, st, "\x01background-origin", @ptrCast(&origin_all));
    storeBgImages(ctx, st, value);
    storeBgPositionXY(ctx, st, @ptrCast(&pos_all));
}
fn applyDeclaration(ctx: *ComputeCtx, st: *Style, prop_in: [*:0]const u8, value: [*:0]const u8, parent: ?*const Style) void {
    var prop = prop_in;
    if (c.strncmp(prop, "counter-", 8) == 0 or c.strcmp(prop, "anchor-name") == 0 or c.strcmp(prop, "position-anchor") == 0 or c.strcmp(prop, "position-area") == 0 or c.strcmp(prop, "inset-area") == 0 or c.strncmp(prop, "position-try", 12) == 0 or c.strcmp(prop, "anchor-scope") == 0) {
        if (!valueEq(value, "none") and !valueEq(value, "auto")) g_counter_anchor_present = true;
    }
    if (containsStr(value, "anchor(") or containsStr(value, "anchor-size(")) g_counter_anchor_present = true;
    if (c.strcmp(prop, "display") == 0 and containsStr(value, "list-item")) g_counter_anchor_present = true;
    const prefixes = [_][*:0]const u8{ "-webkit-", "-moz-", "-ms-", "-o-" };
    for (prefixes) |prefix| {
        const plen = c.strlen(prefix);
        if (c.strncmp(prop, prefix, plen) == 0) {
            const stripped = prop + plen;
            const aliasable = [_][*:0]const u8{ "transform", "transform-origin", "transition", "animation", "flex", "flex-direction", "flex-wrap", "flex-grow", "flex-shrink", "flex-basis", "align-items", "align-self", "align-content", "justify-content", "order", "box-sizing", "border-radius", "user-select", "appearance", "text-size-adjust", "tap-highlight-color", "font-smoothing", "box-shadow", "background-size", "column-count", "column-width", "columns", "hyphens", "tab-size" };
            for (aliasable) |a| {
                if (c.strcmp(stripped, a) == 0) prop = stripped;
            }
            if (c.strcmp(stripped, "box-pack") == 0) prop = "justify-content";
            if (c.strcmp(stripped, "box-align") == 0) prop = "align-items";
            if (c.strcmp(stripped, "box-flex") == 0) prop = "flex-grow";
            if (c.strcmp(stripped, "box-orient") == 0) {
                if (valueEq(value, "vertical")) {
                    st.flex_direction = 1;
                    return;
                }
                if (valueEq(value, "horizontal")) {
                    st.flex_direction = 0;
                    return;
                }
            }
            if (c.strcmp(stripped, "box-direction") == 0 and valueEq(value, "reverse")) {
                st.flex_direction = if (st.flex_direction == 1) 3 else 2;
                return;
            }
        }
    }
    if (isAnimFamilyProp(prop)) {
        animOrderNote(ctx, st, "\x02animation-order", prop);
        const wide_inherit = valueEq(value, "inherit");
        const wide_reset = valueEq(value, "initial") or valueEq(value, "unset") or valueEq(value, "revert") or valueEq(value, "revert-layer");
        if (c.strcmp(prop, "animation") == 0) {
            if (wide_inherit or wide_reset) {
                animResetKeys(ctx, st, parent, wide_inherit, &anim_covered_keys);
                animResetKeys(ctx, st, parent, wide_inherit, &.{"\x01animation"});
            } else {
                animResetKeys(ctx, st, null, false, &anim_covered_keys);
                storeExtra(ctx, st, "\x01animation", value);
            }
            return;
        }
        if (c.strcmp(prop, "animation-range") == 0) {
            if (wide_inherit or wide_reset) {
                animResetKeys(ctx, st, parent, wide_inherit, &.{"\x01animation-range", "\x01animation-range-start", "\x01animation-range-end"});
            } else {
                animResetKeys(ctx, st, null, false, &.{"\x01animation-range-start", "\x01animation-range-end"});
                storeExtra(ctx, st, "\x01animation-range", value);
            }
            return;
        }
    }
    if (c.strcmp(prop, "transition") == 0 or c.strncmp(prop, "transition-", 11) == 0) {
        animOrderNote(ctx, st, "\x02transition-order", prop);
        if (c.strcmp(prop, "transition") == 0) {
            const wide_inherit = valueEq(value, "inherit");
            const wide_reset = valueEq(value, "initial") or valueEq(value, "unset") or valueEq(value, "revert") or valueEq(value, "revert-layer");
            if (wide_inherit or wide_reset) {
                animResetKeys(ctx, st, parent, wide_inherit, &trans_covered_keys);
                animResetKeys(ctx, st, parent, wide_inherit, &.{"\x01transition"});
            } else {
                animResetKeys(ctx, st, null, false, &trans_covered_keys);
                storeExtra(ctx, st, "\x01transition", value);
            }
            return;
        }
    }
    if (applyCssWideKeyword(ctx, st, prop, value, parent)) return;
    if (c.strcmp(prop, "direction") == 0) {
        storeExtra(ctx, st, "\x01direction", value);
        const rtl = valueEq(value, "rtl");
        const kw = getExtra(st, "\x01text-align-kw");
        if (kw == null or valueEq(kw.?, "start")) {
            st.text_align = if (rtl) 2 else 0;
        } else if (valueEq(kw.?, "end")) {
            st.text_align = if (rtl) 0 else 2;
        }
        return;
    }
    if (c.strcmp(prop, "container") == 0) {
        if (findChar(value, '/')) |slash| {
            const name_part = trimDup(value, @intFromPtr(slash) - @intFromPtr(value));
            const type_part = trimDup(slash + 1, c.strlen(@ptrCast(slash + 1)));
            if (name_part) |np| {
                if (!valueEq(np, "none")) storeExtra(ctx, st, "\x01container-name", np);
                c.free(@ptrCast(np));
            }
            if (type_part) |tp| {
                storeExtra(ctx, st, "\x01container-type", tp);
                c.free(@ptrCast(tp));
            }
        } else if (valueEq(value, "inline-size") or valueEq(value, "size") or valueEq(value, "normal") or valueEq(value, "scroll-state")) {
            storeExtra(ctx, st, "\x01container-type", value);
        } else {
            storeExtra(ctx, st, "\x01container-name", value);
        }
        return;
    }
    if (c.strcmp(prop, "unicode-bidi") == 0) {
        storeExtra(ctx, st, "\x01unicode-bidi", value);
        return;
    }
    var l: abi.Length = undefined;
    var color: u32 = 0;
    if (c.strcmp(prop, "display") == 0) {
        var kw: ?[*:0]const u8 = null;
        if (valueEq(value, "flow-root") or valueEq(value, "block flow-root")) st.display = 12 else if (valueEq(value, "inline flow-root")) {
            st.display = 2;
            kw = "inline flow-root";
        } else if (valueEq(value, "block") or valueEq(value, "block flow")) st.display = 0 else if (valueEq(value, "list-item") or valueEq(value, "block flow list-item")) {
            st.display = 0;
            kw = "list-item";
        } else if (valueEq(value, "inline flow list-item") or valueEq(value, "inline list-item")) {
            st.display = 2;
            kw = "inline flow list-item";
        } else if (valueEq(value, "table-row-group")) {
            st.display = 0;
            kw = "table-row-group";
        } else if (valueEq(value, "table-header-group")) {
            st.display = 0;
            kw = "table-header-group";
        } else if (valueEq(value, "table-footer-group")) {
            st.display = 0;
            kw = "table-footer-group";
        } else if (valueEq(value, "table-caption")) {
            st.display = 0;
            kw = "table-caption";
        } else if (valueEq(value, "inline") or valueEq(value, "inline flow")) st.display = 1 else if (valueEq(value, "run-in")) {
            st.display = 1;
            kw = "run-in";
        } else if (valueEq(value, "inline-block")) st.display = 2 else if (valueEq(value, "flex") or valueEq(value, "block flex")) st.display = 3 else if (valueEq(value, "-webkit-box")) {
            st.display = 3;
            kw = "-webkit-box";
        } else if (valueEq(value, "-webkit-flex") or valueEq(value, "-ms-flexbox")) {
            st.display = 3;
            kw = if (valueEq(value, "-webkit-flex")) "-webkit-flex" else "-ms-flexbox";
        } else if (valueEq(value, "-webkit-inline-box")) {
            st.display = 10;
            kw = "-webkit-inline-box";
        } else if (valueEq(value, "none")) st.display = 4 else if (valueEq(value, "contents")) st.display = 5 else if (valueEq(value, "grid") or valueEq(value, "block grid")) st.display = 6 else if (valueEq(value, "-ms-grid")) {
            st.display = 6;
            kw = "-ms-grid";
        } else if (valueEq(value, "inline-flex") or valueEq(value, "inline flex")) st.display = 10 else if (valueEq(value, "inline-grid") or valueEq(value, "inline grid")) st.display = 11 else if (valueEq(value, "table") or valueEq(value, "block table")) st.display = 7 else if (valueEq(value, "inline-table") or valueEq(value, "inline table")) {
            st.display = 2;
            kw = "inline-table";
        } else if (valueEq(value, "table-row")) st.display = 8 else if (valueEq(value, "table-cell")) st.display = 9 else if (valueEq(value, "ruby") or valueEq(value, "block ruby")) st.display = 13 else if (valueEq(value, "inline ruby")) {
            st.display = 13;
            kw = "inline ruby";
        } else if (valueEq(value, "ruby-base")) st.display = 14 else if (valueEq(value, "ruby-text")) st.display = 15 else if (valueEq(value, "table-column")) st.display = 16 else if (valueEq(value, "table-column-group")) st.display = 17 else return;
        if (kw) |k| storeExtra(ctx, st, "\x01display-kw", k) else removeExtra(st, "\x01display-kw");
    } else if (c.strcmp(prop, "position") == 0) {
        if (valueEq(value, "static")) st.position = 0 else if (valueEq(value, "relative")) st.position = 1 else if (valueEq(value, "absolute")) st.position = 2 else if (valueEq(value, "fixed")) st.position = 3 else if (valueEq(value, "sticky") or valueEq(value, "-webkit-sticky")) st.position = 4;
    } else if (c.strcmp(prop, "width") == 0 or c.strcmp(prop, "height") == 0 or c.strcmp(prop, "inline-size") == 0 or c.strcmp(prop, "block-size") == 0 or c.strcmp(prop, "min-width") == 0 or c.strcmp(prop, "min-height") == 0 or c.strcmp(prop, "max-width") == 0 or c.strcmp(prop, "max-height") == 0 or c.strcmp(prop, "min-inline-size") == 0 or c.strcmp(prop, "min-block-size") == 0 or c.strcmp(prop, "max-inline-size") == 0 or c.strcmp(prop, "max-block-size") == 0) {
        const vertical = logicalSides(st).vertical;
        const is_inline = c.strcmp(prop, "inline-size") == 0 or c.strcmp(prop, "min-inline-size") == 0 or c.strcmp(prop, "max-inline-size") == 0;
        const is_block = c.strcmp(prop, "block-size") == 0 or c.strcmp(prop, "min-block-size") == 0 or c.strcmp(prop, "max-block-size") == 0;
        const is_height = c.strcmp(prop, "height") == 0 or c.strcmp(prop, "min-height") == 0 or c.strcmp(prop, "max-height") == 0 or (is_inline and vertical) or (is_block and !vertical);
        const is_min = c.strncmp(prop, "min-", 4) == 0;
        const is_max = c.strncmp(prop, "max-", 4) == 0;
        if (containsStr(value, "anchor-size(") and !is_min and !is_max) {
            storeExtra(ctx, st, if (is_height) "\x01anchor-height" else "\x01anchor-width", value);
            if (is_height) st.height = .{ .value = 0, .unit = 0 } else st.width = .{ .value = 0, .unit = 0 };
        } else if (parseLengthCtx(ctx, st.font_size, if (is_height) ctx.vh else ctx.vw, value, &l)) {
            removeExtra(st, if (is_height) "\x01anchor-height" else "\x01anchor-width");
            const sizing_key: [*:0]const u8 = if (is_height) (if (is_min) "\x01min-height-sizing" else if (is_max) "\x01max-height-sizing" else "\x01height-sizing") else (if (is_min) "\x01min-width-sizing" else if (is_max) "\x01max-width-sizing" else "\x01width-sizing");
            if (is_height) {
                if (is_min) st.min_height = l else if (is_max) st.max_height = l else st.height = l;
            } else {
                if (is_min) st.min_width = l else if (is_max) st.max_width = l else st.width = l;
            }
            if (l.unit == 7) storeExtra(ctx, st, sizing_key, value) else removeExtra(st, sizing_key);
        }
    } else if (c.strcmp(prop, "box-sizing") == 0) {
        st.box_sizing = if (valueEq(value, "border-box")) 1 else 0;
    } else if (c.strcmp(prop, "margin") == 0) {
        applyBoxShorthand(ctx, st, &st.margin, value);
    } else if (c.strcmp(prop, "padding") == 0) {
        applyBoxShorthand(ctx, st, &st.padding, value);
    } else if (c.strncmp(prop, "margin-", 7) == 0) {
        const rest = prop + 7;
        const s = sideIndex(rest);
        if (s >= 0) {
            if (parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) st.margin[@intCast(s)] = l;
        } else if (c.strcmp(rest, "inline") == 0 or c.strcmp(rest, "block") == 0) {
            var parts: [2][192]u8 = undefined;
            const n = splitValues(value, &parts, 2);
            var v0: abi.Length = undefined;
            var v1: abi.Length = undefined;
            if (n >= 1 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 0), &v0)) {
                v1 = v0;
                if (n >= 2) _ = parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 1), &v1);
                const ls = logicalSides(st);
                if (rest[0] == 'i') {
                    st.margin[ls.inline_start] = v0;
                    st.margin[ls.inline_end] = v1;
                } else {
                    st.margin[ls.block_start] = v0;
                    st.margin[ls.block_end] = v1;
                }
            }
        } else if (c.strcmp(rest, "inline-start") == 0 or c.strcmp(rest, "inline-end") == 0 or c.strcmp(rest, "block-start") == 0 or c.strcmp(rest, "block-end") == 0) {
            if (parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) {
                const idx: usize = @intCast(logicalSideIndex(st, rest));
                st.margin[idx] = l;
            }
        }
    } else if (c.strncmp(prop, "padding-", 8) == 0) {
        const rest = prop + 8;
        const s = sideIndex(rest);
        if (s >= 0) {
            if (parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) st.padding[@intCast(s)] = l;
        } else if (c.strcmp(rest, "inline") == 0 or c.strcmp(rest, "block") == 0) {
            var parts: [2][192]u8 = undefined;
            const n = splitValues(value, &parts, 2);
            var v0: abi.Length = undefined;
            var v1: abi.Length = undefined;
            if (n >= 1 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 0), &v0)) {
                v1 = v0;
                if (n >= 2) _ = parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 1), &v1);
                const ls = logicalSides(st);
                if (rest[0] == 'i') {
                    st.padding[ls.inline_start] = v0;
                    st.padding[ls.inline_end] = v1;
                } else {
                    st.padding[ls.block_start] = v0;
                    st.padding[ls.block_end] = v1;
                }
            }
        } else if (c.strcmp(rest, "inline-start") == 0 or c.strcmp(rest, "inline-end") == 0 or c.strcmp(rest, "block-start") == 0 or c.strcmp(rest, "block-end") == 0) {
            if (parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) {
                const idx: usize = @intCast(logicalSideIndex(st, rest));
                st.padding[idx] = l;
            }
        }
    } else if (c.strcmp(prop, "border") == 0) {
        applyBorderShorthand(ctx, st, value, -1);
    } else if (c.strncmp(prop, "border-", 7) == 0 and c.strcmp(prop, "border-radius") != 0 and c.strcmp(prop, "border-spacing") != 0 and c.strcmp(prop, "border-collapse") != 0 and c.strncmp(prop, "border-image", 12) != 0) {
        const rest = prop + 7;
        if (c.strcmp(rest, "width") == 0) {
            var parts: [4][192]u8 = undefined;
            const n = splitValues(value, &parts, 4);
            var w: [4]f32 = .{ 0, 0, 0, 0 };
            for (0..n) |i| {
                var low: [192]u8 = undefined;
                const ln = c.strlen(partZ(&parts, i));
                _ = c.memcpy(&low, &parts[i], ln + 1);
                for (0..ln) |j| low[j] = lowerCh(low[j]);
                const lowz: [*:0]const u8 = @ptrCast(&low);
                if (c.strcmp(lowz, "thin") == 0) w[i] = 1 else if (c.strcmp(lowz, "medium") == 0) w[i] = 3 else if (c.strcmp(lowz, "thick") == 0) w[i] = 5 else if (parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, i), &l)) w[i] = lengthToPx(ctx, l, st.font_size, ctx.vw);
            }
            if (n >= 1) {
                var expanded: [4]f32 = undefined;
                for (0..4) |i| expanded[i] = w[if (n == 1) 0 else if (n == 2) i % 2 else if (n == 3) (if (i == 3) 1 else i) else i];
                setBorderWidthSpecAll(ctx, st, expanded);
            }
        } else if (c.strcmp(rest, "color") == 0 or c.strcmp(rest, "style") == 0) {
            var parts: [4][192]u8 = undefined;
            const n = splitValues(value, &parts, 4);
            if (n >= 1) {
                var vals: [4][*:0]const u8 = undefined;
                for (0..4) |i| vals[i] = partZ(&parts, if (n == 1) 0 else if (n == 2) i % 2 else if (n == 3) (if (i == 3) 1 else i) else i);
                if (c.strcmp(rest, "color") == 0) {
                    for (0..4) |i| storeBorderSide(ctx, st, i, rest, vals[i]);
                    if (if_css_parse_color(vals[0], &color)) st.border_color = color;
                } else {
                    for (0..4) |i| applyBorderStyleSide(ctx, st, i, vals[i]);
                }
            }
        } else if (c.strncmp(rest, "inline", 6) == 0 or c.strncmp(rest, "block", 5) == 0) {
            const ls = logicalSides(st);
            var axis_sides: [2]usize = undefined;
            var axis_n: usize = 0;
            var kind: [*:0]const u8 = "";
            if (c.strcmp(rest, "inline") == 0 or c.strcmp(rest, "block") == 0) {
                axis_sides = if (rest[0] == 'i') .{ ls.inline_start, ls.inline_end } else .{ ls.block_start, ls.block_end };
                axis_n = 2;
                kind = "shorthand";
            } else if (c.strcmp(rest, "inline-start") == 0 or c.strcmp(rest, "inline-end") == 0 or c.strcmp(rest, "block-start") == 0 or c.strcmp(rest, "block-end") == 0) {
                axis_sides[0] = @intCast(logicalSideIndex(st, rest));
                axis_n = 1;
                kind = "shorthand";
            } else {
                const suffixes = [_][*:0]const u8{ "inline-start-width", "inline-end-width", "block-start-width", "block-end-width", "inline-start-color", "inline-end-color", "block-start-color", "block-end-color", "inline-start-style", "inline-end-style", "block-start-style", "block-end-style", "inline-width", "block-width", "inline-color", "block-color", "inline-style", "block-style" };
                for (suffixes) |suffix| {
                    if (c.strcmp(rest, suffix) != 0) continue;
                    if (containsStr(suffix, "-width")) kind = "width" else if (containsStr(suffix, "-color")) kind = "color" else kind = "style";
                    if (containsStr(suffix, "-start-")) {
                        axis_sides[0] = if (suffix[0] == 'i') ls.inline_start else ls.block_start;
                        axis_n = 1;
                    } else if (containsStr(suffix, "-end-")) {
                        axis_sides[0] = if (suffix[0] == 'i') ls.inline_end else ls.block_end;
                        axis_n = 1;
                    } else {
                        axis_sides = if (suffix[0] == 'i') .{ ls.inline_start, ls.inline_end } else .{ ls.block_start, ls.block_end };
                        axis_n = 2;
                    }
                }
            }
            if (axis_n > 0) {
                if (c.strcmp(kind, "shorthand") == 0) {
                    for (axis_sides[0..axis_n]) |si| applyBorderShorthand(ctx, st, value, @intCast(si));
                } else {
                    var parts: [2][192]u8 = undefined;
                    const n = splitValues(value, &parts, 2);
                    for (axis_sides[0..axis_n], 0..) |si, ai| {
                        const part = partZ(&parts, if (n >= 2) ai else 0);
                        if (c.strcmp(kind, "width") == 0) {
                            if (valueEq(part, "thin")) setBorderWidthSpec(ctx, st, si, 1) else if (valueEq(part, "medium")) setBorderWidthSpec(ctx, st, si, 3) else if (valueEq(part, "thick")) setBorderWidthSpec(ctx, st, si, 5) else if (parseLengthCtx(ctx, st.font_size, ctx.vw, part, &l)) setBorderWidthSpec(ctx, st, si, lengthToPx(ctx, l, st.font_size, ctx.vw));
                        } else if (c.strcmp(kind, "style") == 0) {
                            applyBorderStyleSide(ctx, st, si, part);
                        } else {
                            storeBorderSide(ctx, st, si, kind, part);
                            if (if_css_parse_color(part, &color)) st.border_color = color;
                        }
                    }
                }
            }
        } else if (containsStr(rest, "-radius")) {
            var keybuf: [64]u8 = undefined;
            _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
            storeExtra(ctx, st, @ptrCast(&keybuf), value);
            if (parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) st.border_radius = lengthToPx(ctx, l, st.font_size, ctx.vw);
        } else {
            var side_name: [16]u8 = undefined;
            var i: usize = 0;
            while (rest[i] != 0 and rest[i] != '-' and i + 1 < side_name.len) : (i += 1) side_name[i] = rest[i];
            side_name[i] = 0;
            const s = sideIndex(@ptrCast(&side_name));
            if (s >= 0) {
                const si: usize = @intCast(s);
                if (rest[i] == 0) applyBorderShorthand(ctx, st, value, s) else if (c.strcmp(rest + i, "-width") == 0 and valueEq(value, "thin")) {
                    setBorderWidthSpec(ctx, st, si, 1);
                } else if (c.strcmp(rest + i, "-width") == 0 and valueEq(value, "medium")) {
                    setBorderWidthSpec(ctx, st, si, 3);
                } else if (c.strcmp(rest + i, "-width") == 0 and valueEq(value, "thick")) {
                    setBorderWidthSpec(ctx, st, si, 5);
                } else if (c.strcmp(rest + i, "-width") == 0 and parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) {
                    setBorderWidthSpec(ctx, st, si, lengthToPx(ctx, l, st.font_size, ctx.vw));
                } else if (c.strcmp(rest + i, "-color") == 0) {
                    storeBorderSide(ctx, st, si, "color", value);
                    if (if_css_parse_color(value, &color)) st.border_color = color;
                } else if (containsStr(prop, "-radius")) {
                    var keybuf: [64]u8 = undefined;
                    _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
                    storeExtra(ctx, st, @ptrCast(&keybuf), value);
                    if (parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) st.border_radius = lengthToPx(ctx, l, st.font_size, ctx.vw);
                } else if (c.strcmp(rest + i, "-style") == 0) {
                    applyBorderStyleSide(ctx, st, si, value);
                }
            }
        }
    } else if (c.strcmp(prop, "color") == 0) {
        if (valueEq(value, "inherit") and parent != null) st.color = parent.?.color else if (if_css_parse_color(value, &color)) st.color = color;
    } else if (c.strcmp(prop, "background-color") == 0) {
        if (valueEq(value, "transparent")) {
            st.has_background = false;
            st.background_color = 0;
        } else if (valueEq(value, "currentcolor") or valueEq(value, "currentColor")) {
            st.background_color = st.color;
            st.has_background = true;
        } else if (if_css_parse_color(value, &color)) {
            st.background_color = color;
            st.has_background = true;
        }
    } else if (c.strcmp(prop, "background-image") == 0) {
        storeExtra(ctx, st, "\x01bg-layers", value);
        storeBgImages(ctx, st, value);
        if (valueEq(value, "none")) {
            st.bg_image = null;
            storeExtra(ctx, st, "\x01bg-gradient", "none");
        } else if (extractGradient(value)) |grad| {
            st.bg_image = null;
            storeExtra(ctx, st, "\x01bg-gradient", grad);
            c.free(@ptrCast(grad));
        } else if (extractCssUrl(value)) |url| {
            st.bg_image = if_arena_strdup(ctx.doc.arena, url);
            storeExtra(ctx, st, "\x01bg-gradient", "none");
            c.free(@ptrCast(url));
        }
    } else if (c.strcmp(prop, "background-size") == 0) {
        if (valueEq(value, "cover")) st.bg_size = 1 else if (valueEq(value, "contain")) st.bg_size = 2 else st.bg_size = 0;
        storeExtra(ctx, st, "\x01background-size", value);
    } else if (c.strcmp(prop, "background") == 0) {
        applyBackgroundShorthand(ctx, st, value);
    } else if (c.strcmp(prop, "font-size") == 0) {
        const parent_size: f32 = if (parent) |par| (if (par.font_size > 0 and par.font_size < 100000) par.font_size else 16.0) else 16.0;
        if (valueEq(value, "xx-small")) st.font_size = 9 else if (valueEq(value, "x-small")) st.font_size = 10 else if (valueEq(value, "small")) st.font_size = 13 else if (valueEq(value, "medium")) st.font_size = 16 else if (valueEq(value, "large")) st.font_size = 18 else if (valueEq(value, "x-large")) st.font_size = 24 else if (valueEq(value, "xx-large")) st.font_size = 32 else if (valueEq(value, "smaller")) st.font_size = parent_size / 1.2 else if (valueEq(value, "larger")) st.font_size = parent_size * 1.2 else if (parseLengthCtx(ctx, parent_size, parent_size, value, &l) and l.unit != 0) {
            const fs = lengthToPx(ctx, l, parent_size, parent_size);
            if (fs > 0) st.font_size = @min(fs, 100000);
        }
    } else if (c.strcmp(prop, "font-weight") == 0) {
        if (valueEq(value, "normal")) st.font_weight = 400 else if (valueEq(value, "bold")) st.font_weight = 700 else if (valueEq(value, "bolder")) st.font_weight = if (parent != null and parent.?.font_weight >= 600) 900 else 700 else if (valueEq(value, "lighter")) st.font_weight = if (parent != null and parent.?.font_weight <= 500) 100 else 400 else {
            const w = atoiZ(value);
            if (w >= 1 and w <= 1000) st.font_weight = w;
        }
    } else if (c.strcmp(prop, "font") == 0) {
        var parts: [8][192]u8 = undefined;
        const n = splitValues(value, &parts, 8);
        for (0..n) |i| {
            var lh_part: ?[*]const u8 = null;
            if (findChar(partZ(&parts, i), '/')) |slash| {
                lh_part = slash + 1;
                @constCast(slash)[0] = 0;
            }
            const tok = partZ(&parts, i);
            if (valueEq(tok, "bold")) st.font_weight = 700 else if (valueEq(tok, "italic") or valueEq(tok, "oblique")) {
                storeExtra(ctx, st, "\x01font-style", tok);
            } else if (valueEq(tok, "small-caps")) {
                storeExtra(ctx, st, "\x01font-variant", tok);
            } else if (valueEq(tok, "xx-small") or valueEq(tok, "x-small") or valueEq(tok, "small") or valueEq(tok, "medium") or valueEq(tok, "large") or valueEq(tok, "x-large") or valueEq(tok, "xx-large")) {
                st.font_size = if (valueEq(tok, "xx-small")) 9 else if (valueEq(tok, "x-small")) 10 else if (valueEq(tok, "small")) 13 else if (valueEq(tok, "medium")) 16 else if (valueEq(tok, "large")) 18 else if (valueEq(tok, "x-large")) 24 else 32;
                if (lh_part) |lh| {
                    var lh_end: [*]const u8 = @ptrCast(lh);
                    const lh_num = parseDouble(@ptrCast(lh), &lh_end);
                    if (@intFromPtr(lh_end) != @intFromPtr(lh) and lh_end[0] == 0) {
                        if (lh_num >= 0 and lh_num < 10000) st.line_height = @floatCast(lh_num);
                    } else if (parseLengthCtx(ctx, st.font_size, st.font_size, @ptrCast(lh), &l) and l.unit != 0 and st.font_size > 0) {
                        st.line_height = clampLineHeight(lengthToPx(ctx, l, st.font_size, st.font_size) / st.font_size);
                    } else if (evalNumericOpt(ctx, st, @ptrCast(lh))) |v| {
                        if (v >= 0 and v < 10000) st.line_height = v;
                    }
                }
            } else {
                const parent_size: f32 = if (parent) |par| (if (par.font_size > 0 and par.font_size < 100000) par.font_size else 16.0) else 16.0;
                const is_size = containsStr(tok, "px") or containsStr(tok, "em") or containsStr(tok, "%") or containsStr(tok, "pt") or containsStr(tok, "calc(") or containsStr(tok, "clamp(") or containsStr(tok, "min(") or containsStr(tok, "max(") or containsStr(tok, "vw") or containsStr(tok, "vh");
                if (is_size and parseLengthCtx(ctx, parent_size, parent_size, tok, &l) and l.unit != 0) {
                    const fs = lengthToPx(ctx, l, parent_size, parent_size);
                    if (fs > 0) st.font_size = @min(fs, 100000);
                    if (lh_part) |lh| {
                        var lh_end: [*]const u8 = @ptrCast(lh);
                        const lh_num = parseDouble(@ptrCast(lh), &lh_end);
                        if (@intFromPtr(lh_end) != @intFromPtr(lh) and lh_end[0] == 0) {
                            if (lh_num >= 0 and lh_num < 10000) st.line_height = @floatCast(lh_num);
                        } else if (parseLengthCtx(ctx, st.font_size, st.font_size, @ptrCast(lh), &l) and l.unit != 0 and st.font_size > 0) {
                            st.line_height = clampLineHeight(lengthToPx(ctx, l, st.font_size, st.font_size) / st.font_size);
                        } else if (evalNumericOpt(ctx, st, @ptrCast(lh))) |v| {
                        if (v >= 0 and v < 10000) st.line_height = v;
                    }
                    }
                } else {
                    const w = atoiZ(tok);
                    if (w >= 100 and w <= 900 and c.strlen(tok) == 3) st.font_weight = w;
                }
            }
        }
        var fam_start: usize = 0;
        var seen_size = false;
        while (fam_start < c.strlen(value)) {
            while (value[fam_start] == ' ' or value[fam_start] == '\t') fam_start += 1;
            const tok_start = fam_start;
            while (value[fam_start] != 0 and value[fam_start] != ' ' and value[fam_start] != '\t') fam_start += 1;
            if (fam_start == tok_start) break;
            var tok_buf: [192]u8 = undefined;
            const tn = @min(fam_start - tok_start, tok_buf.len - 1);
            _ = c.memcpy(&tok_buf, value + tok_start, tn);
            tok_buf[tn] = 0;
            if (!seen_size) {
                var slash: usize = 0;
                while (tok_buf[slash] != 0 and tok_buf[slash] != '/') slash += 1;
                tok_buf[slash] = 0;
                var ll: abi.Length = .{ .value = 0, .unit = 0 };
                if (parseLength(@ptrCast(&tok_buf), &ll) and ll.unit != 0 and (containsStr(@ptrCast(&tok_buf), "px") or containsStr(@ptrCast(&tok_buf), "em") or containsStr(@ptrCast(&tok_buf), "%") or containsStr(@ptrCast(&tok_buf), "pt") or containsStr(@ptrCast(&tok_buf), "calc(") or containsStr(@ptrCast(&tok_buf), "clamp(") or valueEq(@ptrCast(&tok_buf), "small") or valueEq(@ptrCast(&tok_buf), "medium") or valueEq(@ptrCast(&tok_buf), "large"))) {
                    seen_size = true;
                    continue;
                }
                continue;
            }
            storeExtra(ctx, st, "\x01font-family", value + tok_start);
            break;
        }
    } else if (c.strcmp(prop, "text-align") == 0) {
        if (valueEq(value, "left")) {
            st.text_align = 0;
            storeExtra(ctx, st, "\x01text-align-kw", "left");
        } else if (valueEq(value, "start")) {
            st.text_align = if (isRtl(st)) 2 else 0;
            storeExtra(ctx, st, "\x01text-align-kw", "start");
        } else if (valueEq(value, "center")) {
            st.text_align = 1;
            storeExtra(ctx, st, "\x01text-align-kw", "center");
        } else if (valueEq(value, "right")) {
            st.text_align = 2;
            storeExtra(ctx, st, "\x01text-align-kw", "right");
        } else if (valueEq(value, "end")) {
            st.text_align = if (isRtl(st)) 0 else 2;
            storeExtra(ctx, st, "\x01text-align-kw", "end");
        } else if (valueEq(value, "justify")) {
            st.text_align = 3;
            storeExtra(ctx, st, "\x01text-align-kw", "justify");
        } else if (valueEq(value, "justify-all")) {
            st.text_align = 3;
            storeExtra(ctx, st, "\x01text-align-kw", "justify-all");
        } else if (valueEq(value, "match-parent")) {
            st.text_align = if (parent) |par| par.text_align else 0;
            const par_kw: [*:0]const u8 = if (parent) |par| (getExtra(par, "\x01text-align-kw") orelse "start") else "start";
            const par_rtl = if (parent) |par| blk: {
                if (getExtra(par, "\x01direction")) |d| break :blk valueEq(d, "rtl");
                break :blk false;
            } else false;
            const resolved: [*:0]const u8 = if (valueEq(par_kw, "start")) (if (par_rtl) "right" else "left") else if (valueEq(par_kw, "end")) (if (par_rtl) "left" else "right") else par_kw;
            storeExtra(ctx, st, "\x01text-align-kw", resolved);
        }
    } else if (c.strcmp(prop, "flex-direction") == 0) {
        st.flex_direction = if (valueEq(value, "column")) 1 else if (valueEq(value, "row-reverse")) 2 else if (valueEq(value, "column-reverse")) 3 else 0;
    } else if (c.strcmp(prop, "justify-content") == 0) {
        st.justify_content = parseAlignValue(value);
        if (st.justify_content == 7) st.justify_content = 0;
    } else if (c.strcmp(prop, "align-items") == 0) {
        st.align_items = parseAlignValue(value);
    } else if (c.strcmp(prop, "align-self") == 0) {
        st.align_self = if (valueEq(value, "auto")) -1 else parseAlignValue(value);
    } else if (c.strcmp(prop, "align-content") == 0) {
        st.align_content = parseAlignValue(value);
    } else if (c.strcmp(prop, "place-items") == 0 or c.strcmp(prop, "place-content") == 0 or c.strcmp(prop, "place-self") == 0) {
        var parts: [2][192]u8 = undefined;
        const n = splitValues(value, &parts, 2);
        if (n >= 1) {
            const first = parseAlignValue(partZ(&parts, 0));
            const second = if (n >= 2) parseAlignValue(partZ(&parts, 1)) else first;
            if (c.strcmp(prop, "place-items") == 0) {
                st.align_items = first;
                st.justify_items = second;
            } else if (c.strcmp(prop, "place-content") == 0) {
                st.align_content = first;
                st.justify_content = if (second == 7) 0 else second;
            } else {
                st.align_self = if (valueEq(partZ(&parts, 0), "auto")) -1 else first;
                st.justify_self = second;
            }
        }
    } else if (c.strcmp(prop, "flex-wrap") == 0) {
        st.flex_wrap = if (valueEq(value, "wrap-reverse")) 2 else if (valueEq(value, "wrap")) 1 else 0;
    } else if (c.strcmp(prop, "flex-flow") == 0) {
        if (containsStr(value, "column-reverse")) st.flex_direction = 3 else if (containsStr(value, "row-reverse")) st.flex_direction = 2 else if (containsStr(value, "column")) st.flex_direction = 1 else if (containsStr(value, "row")) st.flex_direction = 0;
        if (containsStr(value, "wrap-reverse")) st.flex_wrap = 2 else if (containsStr(value, "nowrap")) st.flex_wrap = 0 else if (containsStr(value, "wrap")) st.flex_wrap = 1;
    } else if (c.strcmp(prop, "flex-grow") == 0) {
        if (evalNumericOpt(ctx, st, value)) |v| {
            if (v >= 0 and v < 1000000) st.flex_grow = v;
        }
    } else if (c.strcmp(prop, "flex-shrink") == 0) {
        if (evalNumericOpt(ctx, st, value)) |v| {
            if (v >= 0 and v < 1000000) st.flex_shrink = v;
        }
    } else if (c.strcmp(prop, "flex-basis") == 0) {
        if (parseLengthCtx(ctx, st.font_size, ctx.vw, value, &l)) st.flex_basis = l;
    } else if (c.strcmp(prop, "flex") == 0) {
        if (valueEq(value, "none")) {
            st.flex_grow = 0;
            st.flex_shrink = 0;
            st.flex_basis = .{ .value = 0, .unit = 0 };
        } else if (valueEq(value, "auto")) {
            st.flex_grow = 1;
            st.flex_shrink = 1;
            st.flex_basis = .{ .value = 0, .unit = 0 };
        } else if (valueEq(value, "initial")) {
            st.flex_grow = 0;
            st.flex_shrink = 1;
            st.flex_basis = .{ .value = 0, .unit = 0 };
        } else {
            var parts: [3][192]u8 = undefined;
            const n = splitValues(value, &parts, 3);
            var nums: [2]f32 = .{ -1, -1 };
            var nnum: usize = 0;
            var basis_set = false;
            for (0..n) |i| {
                if (valueEq(partZ(&parts, i), "auto") or valueEq(partZ(&parts, i), "content")) {
                    st.flex_basis = .{ .value = 0, .unit = 0 };
                    basis_set = true;
                    continue;
                }
                var end: [*]const u8 = partZ(&parts, i);
                const v = parseDouble(partZ(&parts, i), &end);
                if (@intFromPtr(end) != @intFromPtr(partZ(&parts, i)) and end[0] == 0) {
                    if (nnum < 2 and v >= 0 and v < 1000000) {
                        nums[nnum] = @floatCast(v);
                        nnum += 1;
                    }
                } else if (parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, i), &l)) {
                    st.flex_basis = l;
                    basis_set = true;
                }
            }
            if (nnum >= 1) {
                st.flex_grow = nums[0];
                st.flex_shrink = 1;
                if (!basis_set) st.flex_basis = .{ .value = 0, .unit = 2 };
            } else if (basis_set) {
                st.flex_grow = 0;
                st.flex_shrink = 1;
            }
            if (nnum >= 2) st.flex_shrink = nums[1];
        }
    } else if (c.strcmp(prop, "order") == 0) {
        if (evalNumericOpt(ctx, st, value)) |v| st.order = saturateI32(v);
    } else if (c.strcmp(prop, "line-height") == 0) {
        if (valueEq(value, "normal")) st.line_height = 0 else if (containsStr(value, "calc(") or containsStr(value, "min(") or containsStr(value, "max(") or containsStr(value, "clamp(")) {
            if (parseLengthCtx(ctx, st.font_size, st.font_size, value, &l) and l.unit != 0 and st.font_size > 0) {
                st.line_height = clampLineHeight(lengthToPx(ctx, l, st.font_size, st.font_size) / st.font_size);
            } else if (evalNumericOpt(ctx, st, value)) |v| {
                if (v >= 0 and v < 10000) st.line_height = v;
            }
        } else {
            var end: [*]const u8 = value;
            const v = parseDouble(value, &end);
            if (@intFromPtr(end) != @intFromPtr(value)) {
                while (end[0] != 0 and isSpace(end[0])) end += 1;
                if (end[0] == 0) {
                    if (v >= 0 and v < 10000) st.line_height = @floatCast(v);
                } else if (parseLengthCtx(ctx, st.font_size, st.font_size, value, &l) and l.unit != 0 and st.font_size > 0) st.line_height = clampLineHeight(lengthToPx(ctx, l, st.font_size, st.font_size) / st.font_size);
            }
        }
    } else if (c.strcmp(prop, "white-space") == 0) {
        if (valueEq(value, "nowrap")) st.white_space = 1 else if (valueEq(value, "pre")) st.white_space = 2 else if (valueEq(value, "pre-wrap")) st.white_space = 3 else if (valueEq(value, "pre-line")) st.white_space = 4 else if (valueEq(value, "break-spaces")) st.white_space = 5 else st.white_space = 0;
    } else if (c.strcmp(prop, "overflow") == 0 or c.strcmp(prop, "overflow-x") == 0 or c.strcmp(prop, "overflow-y") == 0) {
        if (c.strcmp(prop, "overflow") == 0) {
            var parts: [2][192]u8 = undefined;
            const n = splitValues(value, &parts, 2);
            if (n >= 1) storeExtra(ctx, st, "\x01overflow-x", partZ(&parts, 0));
            storeExtra(ctx, st, "\x01overflow-y", if (n >= 2) partZ(&parts, 1) else partZ(&parts, 0));
        } else if (c.strcmp(prop, "overflow-x") == 0) {
            storeExtra(ctx, st, "\x01overflow-x", value);
        } else {
            storeExtra(ctx, st, "\x01overflow-y", value);
        }
        st.overflow_hidden = false;
        for ([_][*:0]const u8{ "\x01overflow-x", "\x01overflow-y" }) |key| {
            if (st.custom_props) |props| {
                if (propsGet(props, key)) |raw| {
                    const v: [*:0]const u8 = @ptrCast(raw);
                    if (valueEq(v, "hidden") or valueEq(v, "clip") or valueEq(v, "scroll") or valueEq(v, "auto")) st.overflow_hidden = true;
                }
            }
        }
    } else if (c.strcmp(prop, "overflow-clip-margin") == 0) {
        storeExtra(ctx, st, "\x01overflow-clip-margin", value);
    } else if (c.strcmp(prop, "float") == 0) {
        if (valueEq(value, "left")) st.float_side = 1 else if (valueEq(value, "right")) st.float_side = 2 else if (valueEq(value, "inline-start")) st.float_side = logicalFloatSide(st, true) else if (valueEq(value, "inline-end")) st.float_side = logicalFloatSide(st, false) else st.float_side = 0;
        storeExtra(ctx, st, "\x01float", if (valueEq(value, "inline-start")) "inline-start" else if (valueEq(value, "inline-end")) "inline-end" else if (st.float_side == 1) "left" else if (st.float_side == 2) "right" else "none");
        storeExtra(ctx, st, "\x01float-physical", if (valueEq(value, "inline-start")) logicalFloatPhysical(st, true) else if (valueEq(value, "inline-end")) logicalFloatPhysical(st, false) else if (st.float_side == 1) "left" else if (st.float_side == 2) "right" else "none");
    } else if (c.strcmp(prop, "clear") == 0) {
        if (valueEq(value, "left")) st.clear_side = 1 else if (valueEq(value, "right")) st.clear_side = 2 else if (valueEq(value, "both")) st.clear_side = 3 else if (valueEq(value, "inline-start")) st.clear_side = logicalFloatSide(st, true) else if (valueEq(value, "inline-end")) st.clear_side = logicalFloatSide(st, false) else st.clear_side = 0;
        storeExtra(ctx, st, "\x01clear", if (valueEq(value, "inline-start")) "inline-start" else if (valueEq(value, "inline-end")) "inline-end" else if (st.clear_side == 1) "left" else if (st.clear_side == 2) "right" else if (st.clear_side == 3) "both" else "none");
        storeExtra(ctx, st, "\x01clear-physical", if (valueEq(value, "inline-start")) logicalFloatPhysical(st, true) else if (valueEq(value, "inline-end")) logicalFloatPhysical(st, false) else if (st.clear_side == 1) "left" else if (st.clear_side == 2) "right" else if (st.clear_side == 3) "both" else "none");
    } else if (c.strcmp(prop, "aspect-ratio") == 0) {
        var end: [*]const u8 = value;
        const a = parseDouble(value, &end);
        if (@intFromPtr(end) != @intFromPtr(value) and a > 0 and a < 1.0e15) {
            while (end[0] != 0 and isSpace(end[0])) end += 1;
            if (end[0] == '/') {
                end += 1;
                var end2: [*]const u8 = end;
                const b = parseDouble(@ptrCast(end), &end2);
                if (@intFromPtr(end2) != @intFromPtr(end) and b > 0 and b < 1.0e15) {
                    const ratio = a / b;
                    if (ratio > 0 and ratio < 1.0e7) st.aspect_ratio = @floatCast(ratio);
                }
            } else if (a < 1.0e7) st.aspect_ratio = @floatCast(a);
        }
    } else if (c.strcmp(prop, "clip") == 0 or c.strcmp(prop, "clip-path") == 0) {
        storeExtra(ctx, st, "\x01clip-path", value);
        if (containsStr(value, "rect(0px, 0px, 0px, 0px)") or containsStr(value, "rect(0, 0, 0, 0)") or containsStr(value, "inset(50%)") or containsStr(value, "inset(100%)")) st.display = 4;
    } else if (c.strncmp(prop, "animation", 9) == 0 or c.strncmp(prop, "transition", 10) == 0 or c.strcmp(prop, "font-family") == 0 or c.strcmp(prop, "font-style") == 0 or c.strcmp(prop, "font-stretch") == 0 or c.strcmp(prop, "font-variation-settings") == 0 or c.strcmp(prop, "letter-spacing") == 0 or c.strcmp(prop, "word-spacing") == 0 or c.strcmp(prop, "font-kerning") == 0 or c.strcmp(prop, "font-variant-ligatures") == 0 or c.strcmp(prop, "font-feature-settings") == 0 or c.strcmp(prop, "content") == 0 or c.strcmp(prop, "writing-mode") == 0 or c.strcmp(prop, "hyphens") == 0 or c.strcmp(prop, "text-justify") == 0 or c.strcmp(prop, "font-synthesis") == 0 or c.strcmp(prop, "font-synthesis-weight") == 0 or c.strcmp(prop, "font-synthesis-style") == 0 or c.strcmp(prop, "font-synthesis-small-caps") == 0 or c.strcmp(prop, "text-combine-upright") == 0 or c.strcmp(prop, "text-orientation") == 0) {
        var keybuf: [48]u8 = undefined;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
        storeExtra(ctx, st, @ptrCast(&keybuf), value);
    } else if (c.strcmp(prop, "text-overflow") == 0) {
        storeExtra(ctx, st, "\x01text-overflow", value);
    } else if (c.strcmp(prop, "box-shadow") == 0) {
        storeExtra(ctx, st, "\x01box-shadow", value);
    } else if (c.strcmp(prop, "text-shadow") == 0) {
        storeExtra(ctx, st, "\x01text-shadow", value);
    } else if (c.strcmp(prop, "outline") == 0) {
        storeExtra(ctx, st, "\x01outline", value);
    } else if (c.strcmp(prop, "outline-width") == 0 or c.strcmp(prop, "outline-style") == 0 or c.strcmp(prop, "outline-color") == 0 or c.strcmp(prop, "outline-offset") == 0) {
        var keybuf: [32]u8 = undefined;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
        storeExtra(ctx, st, @ptrCast(&keybuf), value);
    } else if (c.strcmp(prop, "overflow-wrap") == 0 or c.strcmp(prop, "word-wrap") == 0) {
        storeExtra(ctx, st, "\x01overflow-wrap", value);
    } else if (c.strcmp(prop, "word-break") == 0) {
        storeExtra(ctx, st, "\x01word-break", value);
    } else if (c.strcmp(prop, "filter") == 0 or c.strcmp(prop, "backdrop-filter") == 0 or c.strcmp(prop, "-webkit-backdrop-filter") == 0) {
        var keybuf: [32]u8 = undefined;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", if (c.strcmp(prop, "filter") == 0) @as([*:0]const u8, "filter") else @as([*:0]const u8, "backdrop-filter"));
        storeExtra(ctx, st, @ptrCast(&keybuf), value);
    } else if (c.strcmp(prop, "translate") == 0 or c.strcmp(prop, "rotate") == 0 or c.strcmp(prop, "scale") == 0 or c.strcmp(prop, "will-change") == 0 or c.strcmp(prop, "contain") == 0 or c.strcmp(prop, "perspective") == 0 or c.strcmp(prop, "perspective-origin") == 0 or c.strcmp(prop, "transform-style") == 0 or c.strcmp(prop, "mask") == 0 or c.strcmp(prop, "mask-image") == 0 or c.strcmp(prop, "mask-size") == 0 or c.strcmp(prop, "mask-position") == 0 or c.strcmp(prop, "mask-repeat") == 0 or c.strcmp(prop, "mask-mode") == 0 or c.strcmp(prop, "mask-composite") == 0 or c.strcmp(prop, "-webkit-mask-composite") == 0 or c.strcmp(prop, "mask-origin") == 0 or c.strcmp(prop, "mask-clip") == 0 or c.strcmp(prop, "-webkit-mask") == 0 or c.strcmp(prop, "-webkit-mask-image") == 0 or c.strcmp(prop, "-webkit-mask-size") == 0 or c.strcmp(prop, "-webkit-mask-position") == 0 or c.strcmp(prop, "-webkit-mask-repeat") == 0) {
        var keybuf: [40]u8 = undefined;
        const base = if (c.strncmp(prop, "-webkit-", 8) == 0) prop + 8 else prop;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", base);
        storeExtra(ctx, st, @ptrCast(&keybuf), value);
    } else if (c.strcmp(prop, "vertical-align") == 0) {
        storeExtra(ctx, st, "\x01vertical-align", value);
    } else if (c.strcmp(prop, "object-fit") == 0) {
        storeExtra(ctx, st, "\x01object-fit", value);
    } else if (c.strcmp(prop, "object-position") == 0) {
        storeExtra(ctx, st, "\x01object-position", value);
    } else if (c.strcmp(prop, "background-clip") == 0 or c.strcmp(prop, "-webkit-background-clip") == 0) {
        storeExtra(ctx, st, "\x01background-clip", value);
    } else if (c.strcmp(prop, "background-position") == 0 or c.strcmp(prop, "background-repeat") == 0 or c.strcmp(prop, "background-attachment") == 0 or c.strcmp(prop, "background-origin") == 0 or c.strcmp(prop, "background-position-x") == 0 or c.strcmp(prop, "background-position-y") == 0) {
        var keybuf: [40]u8 = undefined;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
        storeExtra(ctx, st, @ptrCast(&keybuf), value);
        if (c.strcmp(prop, "background-position") == 0) storeBgPositionXY(ctx, st, value);
    } else if (c.strcmp(prop, "inset") == 0) {
        var parts: [4][192]u8 = undefined;
        const n = splitValues(value, &parts, 4);
        var v: [4]abi.Length = undefined;
        var ok_all = n > 0;
        for (0..n) |i| if (!parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, i), &v[i])) {
            ok_all = false;
        };
        if (ok_all) {
            if (n == 1) {
                st.top = v[0];
                st.right = v[0];
                st.bottom = v[0];
                st.left = v[0];
            } else if (n == 2) {
                st.top = v[0];
                st.bottom = v[0];
                st.right = v[1];
                st.left = v[1];
            } else if (n == 3) {
                st.top = v[0];
                st.right = v[1];
                st.left = v[1];
                st.bottom = v[2];
            } else if (n == 4) {
                st.top = v[0];
                st.right = v[1];
                st.bottom = v[2];
                st.left = v[3];
            }
        }
    } else if (c.strcmp(prop, "inset-inline") == 0 or c.strcmp(prop, "inset-block") == 0 or c.strcmp(prop, "inset-inline-start") == 0 or c.strcmp(prop, "inset-inline-end") == 0 or c.strcmp(prop, "inset-block-start") == 0 or c.strcmp(prop, "inset-block-end") == 0) {
        var parts: [2][192]u8 = undefined;
        const n = splitValues(value, &parts, 2);
        var v0: abi.Length = undefined;
        var v1: abi.Length = undefined;
        if (n >= 1 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 0), &v0)) {
            v1 = v0;
            if (n >= 2) _ = parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 1), &v1);
            const ls = logicalSides(st);
            const inset_sides: [4]*abi.Length = .{ &st.top, &st.right, &st.bottom, &st.left };
            if (c.strcmp(prop, "inset-inline") == 0) {
                inset_sides[ls.inline_start].* = v0;
                inset_sides[ls.inline_end].* = v1;
            } else if (c.strcmp(prop, "inset-block") == 0) {
                inset_sides[ls.block_start].* = v0;
                inset_sides[ls.block_end].* = v1;
            } else {
                const idx: usize = @intCast(logicalSideIndex(st, prop + 6));
                inset_sides[idx].* = v0;
            }
        }
    } else if (c.strcmp(prop, "gap") == 0 or c.strcmp(prop, "grid-gap") == 0 or c.strcmp(prop, "row-gap") == 0 or c.strcmp(prop, "grid-row-gap") == 0 or c.strcmp(prop, "column-gap") == 0 or c.strcmp(prop, "grid-column-gap") == 0 or c.strcmp(prop, "border-spacing") == 0) {
        var parts: [2][192]u8 = undefined;
        const n = splitValues(value, &parts, 2);
        if (n >= 1 and c.strcasecmp(partZ(&parts, 0), "normal") == 0 and c.strcmp(prop, "border-spacing") != 0) {
            const gap_spec0 = getExtra(st, "\x01gap-spec");
            var gap_col_spec = gap_spec0 != null and gap_spec0.?[0] == '1';
            var gap_row_spec = gap_spec0 != null and c.strlen(gap_spec0.?) > 2 and gap_spec0.?[2] == '1';
            if (c.strcmp(prop, "column-gap") != 0 and c.strcmp(prop, "grid-column-gap") != 0) {
                st.gap_row = 0;
                gap_row_spec = false;
                removeExtra(st, "\x01gap-row-pct");
            }
            if (c.strcmp(prop, "row-gap") != 0 and c.strcmp(prop, "grid-row-gap") != 0) {
                st.gap = 0;
                gap_col_spec = false;
                removeExtra(st, "\x01gap-col-pct");
            }
            var gap_spec_buf: [8]u8 = undefined;
            _ = c.snprintf(&gap_spec_buf, gap_spec_buf.len, "%d,%d", @as(c_int, if (gap_col_spec) 1 else 0), @as(c_int, if (gap_row_spec) 1 else 0));
            storeExtra(ctx, st, "\x01gap-spec", @ptrCast(&gap_spec_buf));
        } else if (n >= 1 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 0), &l)) {
            const px = lengthToPx(ctx, l, st.font_size, 0);
            const is_spacing = c.strcmp(prop, "border-spacing") == 0;
            if (is_spacing) {
                st.gap = px;
                st.gap_row = px;
                if (n >= 2 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 1), &l)) {
                    st.gap_row = lengthToPx(ctx, l, st.font_size, 0);
                }
                var bsbuf: [96]u8 = undefined;
                if (n >= 2) {
                    _ = c.snprintf(&bsbuf, bsbuf.len, "%gpx %gpx", @as(f64, st.gap), @as(f64, st.gap_row));
                } else {
                    _ = c.snprintf(&bsbuf, bsbuf.len, "%gpx", @as(f64, st.gap));
                }
                storeExtra(ctx, st, "\x01border-spacing", @ptrCast(&bsbuf));
            } else {
                const gap_spec0 = getExtra(st, "\x01gap-spec");
                var gap_col_spec = gap_spec0 != null and gap_spec0.?[0] == '1';
                var gap_row_spec = gap_spec0 != null and c.strlen(gap_spec0.?) > 2 and gap_spec0.?[2] == '1';
                if (c.strcmp(prop, "column-gap") != 0 and c.strcmp(prop, "grid-column-gap") != 0) {
                    st.gap_row = px;
                    gap_row_spec = true;
                    if (containsStr(partZ(&parts, 0), "%")) storeExtra(ctx, st, "\x01gap-row-pct", partZ(&parts, 0));
                }
                if (c.strcmp(prop, "row-gap") != 0 and c.strcmp(prop, "grid-row-gap") != 0) {
                    st.gap = px;
                    gap_col_spec = true;
                    if (containsStr(partZ(&parts, 0), "%")) storeExtra(ctx, st, "\x01gap-col-pct", partZ(&parts, 0));
                }
                var gap_spec_buf: [8]u8 = undefined;
                _ = c.snprintf(&gap_spec_buf, gap_spec_buf.len, "%d,%d", @as(c_int, if (gap_col_spec) 1 else 0), @as(c_int, if (gap_row_spec) 1 else 0));
                storeExtra(ctx, st, "\x01gap-spec", @ptrCast(&gap_spec_buf));
                if ((c.strcmp(prop, "gap") == 0 or c.strcmp(prop, "grid-gap") == 0) and n >= 2 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 1), &l)) {
                    st.gap = lengthToPx(ctx, l, st.font_size, 0);
                    if (containsStr(partZ(&parts, 1), "%")) storeExtra(ctx, st, "\x01gap-col-pct", partZ(&parts, 1));
                }
            }
        }
    } else if (c.strcmp(prop, "grid-template-columns") == 0) {
        st.grid_cols = xstrdup(value);
    } else if (c.strcmp(prop, "grid-template-rows") == 0) {
        st.grid_rows = xstrdup(value);
    } else if (c.strcmp(prop, "grid-template-areas") == 0) {
        st.grid_areas = xstrdup(value);
    } else if (c.strcmp(prop, "grid-column") == 0) {
        st.grid_column = xstrdup(value);
    } else if (c.strcmp(prop, "grid-column-start") == 0 or c.strcmp(prop, "grid-column-end") == 0) {
        storeExtra(ctx, st, if (c.strcmp(prop, "grid-column-start") == 0) @as([*:0]const u8, "\x01grid-column-start") else "\x01grid-column-end", value);
        var buf: [256]u8 = undefined;
        const start_v = getExtra(st, "\x01grid-column-start") orelse "auto";
        const end_v = getExtra(st, "\x01grid-column-end") orelse "auto";
        _ = c.snprintf(&buf, buf.len, "%s / %s", start_v, end_v);
        st.grid_column = xstrdup(@ptrCast(&buf));
    } else if (c.strcmp(prop, "grid-row") == 0) {
        st.grid_row = xstrdup(value);
    } else if (c.strcmp(prop, "grid-row-start") == 0 or c.strcmp(prop, "grid-row-end") == 0) {
        storeExtra(ctx, st, if (c.strcmp(prop, "grid-row-start") == 0) @as([*:0]const u8, "\x01grid-row-start") else "\x01grid-row-end", value);
        var buf: [256]u8 = undefined;
        const start_v = getExtra(st, "\x01grid-row-start") orelse "auto";
        const end_v = getExtra(st, "\x01grid-row-end") orelse "auto";
        _ = c.snprintf(&buf, buf.len, "%s / %s", start_v, end_v);
        st.grid_row = xstrdup(@ptrCast(&buf));
    } else if (c.strcmp(prop, "grid-area") == 0) {
        st.grid_area = xstrdup(value);
    } else if (c.strcmp(prop, "grid") == 0 or c.strcmp(prop, "grid-template") == 0) {
        if (valueEq(value, "none")) {
            st.grid_cols = xstrdup("none");
            st.grid_rows = xstrdup("none");
            st.grid_areas = xstrdup("none");
        } else {
            var slash: ?usize = null;
            var depth: i32 = 0;
            const vlen = c.strlen(value);
            for (0..vlen) |vi| {
                if (value[vi] == '(') depth += 1;
                if (value[vi] == ')') depth -= 1;
                if (value[vi] == '/' and depth == 0) slash = vi;
            }
            if (slash) |si| {
                const rows_part = trimDup(value, si);
                const cols_part = trimDup(value + si + 1, vlen - si - 1);
                if (rows_part) |rp| {
                    if (rp[0] == '"') st.grid_areas = xstrdup(value) else st.grid_rows = xstrdup(rp);
                    c.free(@ptrCast(rp));
                }
                if (cols_part) |cp| {
                    st.grid_cols = xstrdup(cp);
                    c.free(@ptrCast(cp));
                }
            } else if (value[0] == '"') {
                st.grid_areas = xstrdup(value);
            }
        }
    } else if (c.strcmp(prop, "line-clamp") == 0 or c.strcmp(prop, "-webkit-line-clamp") == 0) {
        storeExtra(ctx, st, "\x01line-clamp", value);
    } else if (c.strcmp(prop, "column-count") == 0) {
        storeExtra(ctx, st, "\x01column-count", value);
    } else if (c.strcmp(prop, "column-width") == 0) {
        storeExtra(ctx, st, "\x01column-width", value);
    } else if (c.strcmp(prop, "columns") == 0) {
        storeExtra(ctx, st, "\x01columns", value);
    } else if (c.strcmp(prop, "column-fill") == 0) {
        storeExtra(ctx, st, "\x01column-fill", value);
    } else if (c.strcmp(prop, "grid-auto-flow") == 0) {
        storeExtra(ctx, st, "\x01grid-auto-flow", value);
    } else if (c.strcmp(prop, "grid-auto-columns") == 0) {
        storeExtra(ctx, st, "\x01grid-auto-columns", value);
    } else if (c.strcmp(prop, "grid-auto-rows") == 0) {
        storeExtra(ctx, st, "\x01grid-auto-rows", value);
    } else if (c.strcmp(prop, "grid-template") == 0) {
        if (containsStr(value, "\"") or containsStr(value, "'")) st.grid_areas = xstrdup(value);
        var p: [*]const u8 = value;
        var depth: i32 = 0;
        var quote: u8 = 0;
        while (p[0] != 0) {
            if (quote != 0) {
                if (p[0] == quote) quote = 0;
            } else if (p[0] == '"' or p[0] == '\'') quote = p[0] else if (p[0] == '(') depth += 1 else if (p[0] == ')') depth -= 1 else if (p[0] == '/' and depth == 0) {
                st.grid_cols = xstrdup(@ptrCast(p + 1));
                break;
            }
            p += 1;
        }
    } else if (c.strcmp(prop, "top") == 0 or c.strcmp(prop, "left") == 0 or c.strcmp(prop, "right") == 0 or c.strcmp(prop, "bottom") == 0) {
        const vertical_side = c.strcmp(prop, "top") == 0 or c.strcmp(prop, "bottom") == 0;
        var keybuf: [64]u8 = undefined;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01anchor-%s", prop);
        if (containsStr(value, "anchor(")) {
            storeExtra(ctx, st, @ptrCast(&keybuf), value);
            if (c.strcmp(prop, "top") == 0) st.top = .{ .value = 0, .unit = 0 } else if (c.strcmp(prop, "left") == 0) st.left = .{ .value = 0, .unit = 0 } else if (c.strcmp(prop, "right") == 0) st.right = .{ .value = 0, .unit = 0 } else st.bottom = .{ .value = 0, .unit = 0 };
        } else if (parseLengthCtx(ctx, st.font_size, if (vertical_side) ctx.vh else ctx.vw, value, &l)) {
            removeExtra(st, @ptrCast(&keybuf));
            if (c.strcmp(prop, "top") == 0) st.top = l else if (c.strcmp(prop, "left") == 0) st.left = l else if (c.strcmp(prop, "right") == 0) st.right = l else st.bottom = l;
        }
    } else if (c.strcmp(prop, "opacity") == 0) {
        if (evalNumericOpt(ctx, st, value)) |raw_v| {
            var v = raw_v;
            if (!(v >= 0)) v = 0;
            if (v > 1) v = 1;
            st.opacity = @floatCast(v);
        }
    } else if (c.strcmp(prop, "justify-items") == 0) {
        st.justify_items = parseAlignValue(value);
    } else if (c.strcmp(prop, "justify-self") == 0) {
        st.justify_self = if (valueEq(value, "auto")) -1 else parseAlignValue(value);
    } else if (c.strcmp(prop, "border-radius") == 0 or c.strcmp(prop, "border-top-left-radius") == 0) {
        if (valueEq(value, "inherit") or valueEq(value, "unset") or valueEq(value, "revert")) {
            if (parent) |par| st.border_radius = par.border_radius;
        } else {
            var parts: [4][192]u8 = undefined;
            const n = splitValues(value, &parts, 4);
            if (n >= 1 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 0), &l)) st.border_radius = lengthToPx(ctx, l, st.font_size, ctx.vw);
        }
    } else if (c.strcmp(prop, "transform-origin") == 0) {
        storeExtra(ctx, st, "\x01transform-origin", value);
    } else if (c.strcmp(prop, "transform") == 0) {
        storeExtra(ctx, st, "\x01transform", value);
        st.transform_dx = 0;
        st.transform_dy = 0;
        st.transform_scale = 1;
        var p: [*]const u8 = value;
        while (p[0] != 0) {
            if (c.strncmp(@ptrCast(p), "translate(", 10) == 0 or c.strncmp(@ptrCast(p), "translate3d(", 12) == 0) {
                var q = p;
                while (q[0] != 0 and q[0] != '(') q += 1;
                q += 1;
                var buf: [128]u8 = undefined;
                var m: usize = 0;
                var depth: i32 = 1;
                while (q[0] != 0 and depth != 0 and m < 127) {
                    if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                        depth -= 1;
                        if (depth == 0) break;
                    }
                    buf[m] = q[0];
                    m += 1;
                    q += 1;
                }
                buf[m] = 0;
                var parts: [3][192]u8 = undefined;
                const n = splitValues(@ptrCast(&buf), &parts, 3);
                if (n >= 1 and parseLengthCtx(ctx, st.font_size, ctx.vw, partZ(&parts, 0), &l)) st.transform_dx = lengthToPx(ctx, l, st.font_size, ctx.vw);
                if (n >= 2 and parseLengthCtx(ctx, st.font_size, ctx.vh, partZ(&parts, 1), &l)) st.transform_dy = lengthToPx(ctx, l, st.font_size, ctx.vh);
                p = q;
                continue;
            }
            if (c.strncmp(@ptrCast(p), "translateX(", 11) == 0 or c.strncmp(@ptrCast(p), "translateY(", 11) == 0) {
                const is_x = p[9] == 'X';
                var q = p + 11;
                var buf: [128]u8 = undefined;
                var m: usize = 0;
                var depth: i32 = 1;
                while (q[0] != 0 and depth != 0 and m < 127) {
                    if (q[0] == '(') depth += 1 else if (q[0] == ')') {
                        depth -= 1;
                        if (depth == 0) break;
                    }
                    buf[m] = q[0];
                    m += 1;
                    q += 1;
                }
                buf[m] = 0;
                if (parseLengthCtx(ctx, st.font_size, if (is_x) ctx.vw else ctx.vh, @ptrCast(&buf), &l)) {
                    if (is_x) st.transform_dx = lengthToPx(ctx, l, st.font_size, ctx.vw) else st.transform_dy = lengthToPx(ctx, l, st.font_size, ctx.vh);
                }
                p = q;
                continue;
            }
            if (c.strncmp(@ptrCast(p), "scale(", 6) == 0) {
                var end: [*]u8 = @constCast(p + 6);
                const v = c.strtod(@ptrCast(p + 6), &end);
                if (v > 0 and v < 100) st.transform_scale = @floatCast(v);
                p = end;
                continue;
            }
            p += 1;
        }
    } else if (c.strcmp(prop, "z-index") == 0) {
        if (valueEq(value, "auto")) st.z_index = -2147483648 else if (evalNumericOpt(ctx, st, value)) |v| st.z_index = saturateI32(v);
    } else if (c.strcmp(prop, "visibility") == 0) {
        st.visibility_hidden = valueEq(value, "hidden") or valueEq(value, "collapse");
        storeExtra(ctx, st, "\x01visibility", value);
    } else {
        const extra_props = [_][*:0]const u8{ "color-scheme", "text-transform", "list-style", "list-style-type", "list-style-position", "list-style-image", "cursor", "pointer-events", "user-select", "accent-color", "caret-color", "tab-size", "text-indent", "text-justify", "quotes", "orphans", "widows", "border-collapse", "caption-side", "empty-cells", "table-layout", "container-type", "container-name", "content-visibility", "overflow-anchor", "scroll-behavior", "appearance", "resize", "touch-action", "field-sizing", "anchor-name", "position-anchor", "view-transition-name", "scrollbar-width", "scrollbar-color", "overscroll-behavior", "text-wrap", "text-wrap-mode", "text-wrap-style", "line-break", "ruby-position", "font-kerning", "font-optical-sizing", "font-stretch", "font-variant", "font-variant-ligatures", "font-variant-numeric", "font-variant-caps", "font-variant-alternates", "font-variant-east-asian", "font-variant-position", "font-variant-emoji", "text-orientation", "text-rendering", "image-rendering", "shape-outside", "offset-path", "offset-distance", "offset-rotate", "text-decoration", "text-decoration-line", "text-decoration-style", "text-decoration-color", "text-decoration-thickness", "text-underline-offset", "vertical-align", "forced-color-adjust", "print-color-adjust", "text-size-adjust", "overflow-inline", "overflow-block", "contain-intrinsic-size", "contain-intrinsic-width", "contain-intrinsic-height", "scroll-snap-type", "break-inside", "break-before", "break-after", "page-break-inside", "column-span", "column-fill", "column-rule", "zoom", "animation-timeline", "animation-range", "animation-range-start", "animation-range-end", "animation-composition", "scroll-timeline", "scroll-timeline-name", "scroll-timeline-axis", "view-timeline", "view-timeline-name", "view-timeline-axis", "view-timeline-inset", "timeline-scope", "position-area", "position-try", "position-try-fallbacks", "position-try-order", "anchor-scope", "interpolate-size", "text-box", "text-box-trim", "text-box-edge", "margin-trim", "hanging-punctuation", "counter-reset", "counter-increment", "counter-set", "scroll-margin", "scroll-padding", "scrollbar-gutter", "overscroll-behavior-x", "overscroll-behavior-y", "view-transition-class", "overlay", "transition-behavior", "font-palette", "initial-letter", "ruby-align", "line-clamp" };
        var stored = false;
        for (extra_props) |ep| {
            if (c.strcmp(prop, ep) == 0) {
                var keybuf: [96]u8 = undefined;
                _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
                storeExtra(ctx, st, @ptrCast(&keybuf), value);
                stored = true;
                break;
            }
        }
        if (!stored and supportsKnownProperty(prop)) {
            var keybuf: [96]u8 = undefined;
            _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
            storeExtra(ctx, st, @ptrCast(&keybuf), value);
        }
    }
}
fn resolveVars(value: [*:0]const u8, props: ?*abi.Hash, out: *abi.Buf, depth: i32) bool {
    if (depth > 64) return false;
    if (out.len > 262144) return false;
    var p: [*]const u8 = value;
    while (p[0] != 0) {
        if (p[0] == '"' or p[0] == '\'') {
            const quote = p[0];
            _ = if_buf_append_char(out, p[0]);
            p += 1;
            while (p[0] != 0 and p[0] != quote) {
                if (p[0] == '\\' and p[1] != 0) {
                    _ = if_buf_append_char(out, p[0]);
                    p += 1;
                }
                _ = if_buf_append_char(out, p[0]);
                p += 1;
            }
            if (p[0] == quote) {
                _ = if_buf_append_char(out, p[0]);
                p += 1;
            }
            continue;
        }
        const prev_ok = @intFromPtr(p) == @intFromPtr(value) or !isIdentChar((p - 1)[0]);
        if (prev_ok and (p[0] == 'v' or p[0] == 'V') and (p[1] == 'a' or p[1] == 'A') and (p[2] == 'r' or p[2] == 'R') and p[3] == '(') {
            var q: [*]const u8 = p + 4;
            while (q[0] != 0 and isSpace(q[0])) q += 1;
            const name_start = q;
            while (q[0] != 0 and q[0] != ',' and q[0] != ')' and !isSpace(q[0])) q += 1;
            const name = xstrndup(name_start, @intFromPtr(q) - @intFromPtr(name_start));
            while (q[0] != 0 and isSpace(q[0])) q += 1;
            var fallback: ?[*]const u8 = null;
            var fallback_len: usize = 0;
            if (q[0] == ',') {
                q += 1;
                const fs = q;
                var d: i32 = 1;
                while (q[0] != 0 and d != 0) {
                    if (q[0] == '(') d += 1 else if (q[0] == ')') {
                        d -= 1;
                        if (d == 0) break;
                    }
                    q += 1;
                }
                fallback = fs;
                fallback_len = @intFromPtr(q) - @intFromPtr(fs);
            } else {
                while (q[0] != 0 and q[0] != ')') q += 1;
            }
            if (q[0] == ')') q += 1;
            var replacement: ?[*:0]const u8 = null;
            if (props != null and name != null) {
                if (propsGet(props, name.?)) |raw| replacement = @ptrCast(raw);
            }
            var ok = true;
            if (replacement) |rep| {
                ok = resolveVars(rep, props, out, depth + 1);
            } else if (fallback) |fb_start| {
                const fb = trimDup(fb_start, fallback_len);
                ok = fb != null and resolveVars(fb.?, props, out, depth + 1);
                c.free(@ptrCast(fb));
            } else ok = false;
            c.free(@ptrCast(name));
            if (!ok) return false;
            p = q;
            continue;
        }
        _ = if_buf_append_char(out, p[0]);
        p += 1;
    }
    return true;
}
fn cascadeLess(a: *const CascadeItem, b: *const CascadeItem) bool {
    if (a.tier != b.tier) return a.tier < b.tier;
    const layer_span = @min(@as(usize, 256), @max(@as(usize, a.layer.depth), @as(usize, b.layer.depth)));
    for (0..layer_span) |li| {
        const av: i32 = if (li < a.layer.depth) (if (li < 48) a.layer.key[li] else a.layer.extra[li - 48]) else 1000000;
        const bv: i32 = if (li < b.layer.depth) (if (li < 48) b.layer.key[li] else b.layer.extra[li - 48]) else 1000000;
        if (av != bv) return if (a.tier == 3) av > bv else av < bv;
    }
    if (a.layer.depth > 256 or b.layer.depth > 256) {
        if (a.layer.sheet != 0 and a.layer.sheet == b.layer.sheet) {
            const sheet: *Stylesheet = @ptrFromInt(a.layer.sheet);
            if (sheet.layer_keys) |keys| {
                var ar: [1024]i32 = @splat(1000000);
                var br: [1024]i32 = @splat(1000000);
                var cur = a.layer;
                var guard: usize = 0;
                while (cur.depth > 256 and guard < 1024) : (guard += 1) {
                    ar[cur.depth - 257] = cur.rank;
                    if (cur.parent < 0 or @as(usize, @intCast(cur.parent)) >= sheet.nlayer) break;
                    cur = keys[@intCast(cur.parent)];
                }
                cur = b.layer;
                guard = 0;
                while (cur.depth > 256 and guard < 1024) : (guard += 1) {
                    br[cur.depth - 257] = cur.rank;
                    if (cur.parent < 0 or @as(usize, @intCast(cur.parent)) >= sheet.nlayer) break;
                    cur = keys[@intCast(cur.parent)];
                }
                const tail = @min(@as(usize, 1024), @max(@as(usize, a.layer.depth), @as(usize, b.layer.depth)) - 256);
                for (0..tail) |ti| {
                    if (ar[ti] != br[ti]) return if (a.tier == 3) ar[ti] > br[ti] else ar[ti] < br[ti];
                }
            }
        }
        if (a.layer.seq != b.layer.seq) return if (a.tier == 3) a.layer.seq > b.layer.seq else a.layer.seq < b.layer.seq;
    }
    if (a.a != b.a) return a.a < b.a;
    if (a.b != b.b) return a.b < b.b;
    if (a.cc != b.cc) return a.cc < b.cc;
    if (a.scope_dist != b.scope_dist) return a.scope_dist > b.scope_dist;
    if (a.order != b.order) return a.order < b.order;
    return a.seq < b.seq;
}
fn cascadeSort(items: [*]CascadeItem, len: usize) void {
    if (len <= 24) {
        if (len > 1) {
            for (1..len) |i| {
                const key = items[i];
                var j = i;
                while (j > 0 and cascadeLess(&key, &items[j - 1])) : (j -= 1) items[j] = items[j - 1];
                items[j] = key;
            }
        }
        return;
    }
    const Less = struct {
        fn f(_: void, a: CascadeItem, b: CascadeItem) bool {
            return cascadeLess(&a, &b);
        }
    };
    std.sort.pdq(CascadeItem, items[0..len], {}, Less.f);
}
fn mediaAltMatchesDims(alt: *const MediaAlt, w: f32, h: f32) bool {
    var matched = true;
    if (alt.never) matched = false;
    if (alt.media_type == 1 and g_env_print) matched = false;
    if (alt.media_type == 2 and !g_env_print) matched = false;
    if (w < alt.min_w) matched = false;
    if (alt.max_w >= 0 and w > alt.max_w) matched = false;
    if (h < alt.min_h) matched = false;
    if (alt.max_h >= 0 and h > alt.max_h) matched = false;
    if (alt.orientation == 0 and !(h >= w)) matched = false;
    if (alt.orientation == 1 and !(w > h)) matched = false;
    if (h > 0) {
        const aspect = w / h;
        if (aspect < alt.min_aspect) matched = false;
        if (alt.max_aspect >= 0 and aspect > alt.max_aspect) matched = false;
    }
    return if (alt.negate) !matched else matched;
}
fn mediaAltMatches(ctx: *ComputeCtx, alt: *const MediaAlt) bool {
    return mediaAltMatchesDims(alt, ctx.vw, ctx.vh);
}
fn mediaMatches(ctx: *ComputeCtx, rule: *const Rule) bool {
    if (rule.nalt > 0) {
        if (rule.alts) |alts| {
            for (0..rule.nalt) |i| if (mediaAltMatches(ctx, &alts[i])) return true;
            return false;
        }
    }
    if (rule.media_never) return false;
    if (ctx.vw < rule.min_w) return false;
    if (rule.max_w >= 0 and ctx.vw > rule.max_w) return false;
    if (ctx.vh < rule.min_h) return false;
    if (rule.max_h >= 0 and ctx.vh > rule.max_h) return false;
    return true;
}

fn nodeComputed(node: *const Node) ?*const Style {
    const raw = node.computed orelse return null;
    return @ptrCast(@alignCast(raw));
}
fn extraOf(node: *const Node, key: [*:0]const u8) ?[*:0]const u8 {
    const st = nodeComputed(node) orelse return null;
    return getExtra(st, key);
}
fn hasToken(text: [*:0]const u8, want: [*:0]const u8) bool {
    var p: [*]const u8 = text;
    const wl = c.strlen(want);
    while (p[0] != 0) {
        while (p[0] != 0 and (isSpace(p[0]) or p[0] == ',')) p += 1;
        const start = p;
        while (p[0] != 0 and !isSpace(p[0]) and p[0] != ',') p += 1;
        if (@intFromPtr(p) - @intFromPtr(start) == wl and c.memcmp(start, want, wl) == 0) return true;
    }
    return false;
}

fn queryHash(text: [*]const u8, len: usize) usize {
    var h: usize = 1469598103934665603;
    for (0..len) |i| {
        h ^= text[i];
        h *%= 1099511628211;
    }
    return h;
}
const ContLevelCache = struct {
    key: ?[*:0]u8 = null,
    key_len: usize = 0,
    name_off: usize = 0,
    name_len: usize = 0,
    rest_off: usize = 0,
    need_scroll: bool = false,
    need_size: bool = false,
    need_block: bool = false,
    valid: bool = false,
};
var g_cont_level_cache: [128]ContLevelCache = @splat(.{});
fn contLevelCached(text: [*]const u8, len: usize) ?*ContLevelCache {
    const slot = &g_cont_level_cache[queryHash(text, len) % g_cont_level_cache.len];
    if (slot.key) |key| {
        if (slot.key_len == len and c.memcmp(key, text, len) == 0) return slot;
        c.free(@ptrCast(key));
        slot.* = .{};
    }
    const key = xstrndup(text, len) orelse return null;
    slot.key = key;
    slot.key_len = len;
    var rest: [*]const u8 = key;
    while (isSpace(rest[0])) rest += 1;
    if (rest[0] != '(' and c.strncasecmp(@ptrCast(rest), "style(", 6) != 0 and c.strncasecmp(@ptrCast(rest), "scroll-state(", 13) != 0 and c.strncasecmp(@ptrCast(rest), "not ", 4) != 0 and c.strncasecmp(@ptrCast(rest), "not(", 4) != 0) {
        const start = rest;
        while (rest[0] != 0 and !isSpace(rest[0]) and rest[0] != '(') rest += 1;
        if (@intFromPtr(rest) > @intFromPtr(start)) {
            slot.name_off = @intFromPtr(start) - @intFromPtr(key);
            slot.name_len = @intFromPtr(rest) - @intFromPtr(start);
        }
        while (isSpace(rest[0])) rest += 1;
    }
    slot.rest_off = @intFromPtr(rest) - @intFromPtr(key);
    if (rest[0] == 0) return slot;
    const low = xstrdup(@ptrCast(rest)) orelse return slot;
    defer c.free(@ptrCast(low));
    lowerInplace(low);
    slot.need_scroll = containsStr(low, "scroll-state(");
    {
        var mi: usize = 0;
        while (low[mi] != 0) {
            const fn_len: usize = if (c.strncmp(@ptrCast(low + mi), "style(", 6) == 0) 6 else if (c.strncmp(@ptrCast(low + mi), "scroll-state(", 13) == 0) 13 else 0;
            if (fn_len > 0) {
                var mdepth: i32 = 0;
                var mj = mi + fn_len - 1;
                while (low[mj] != 0) : (mj += 1) {
                    if (low[mj] == '(') mdepth += 1 else if (low[mj] == ')') {
                        mdepth -= 1;
                        if (mdepth == 0) {
                            mj += 1;
                            break;
                        }
                    }
                }
                for (mi..mj) |mk| low[mk] = ' ';
                mi = mj;
            } else mi += 1;
        }
    }
    const size_names = [_][*:0]const u8{ "width", "height", "inline-size", "block-size", "aspect-ratio", "orientation" };
    for (size_names) |nm| if (containsStr(low, nm)) {
        slot.need_size = true;
    };
    const block_names = [_][*:0]const u8{ "height", "block-size", "aspect-ratio", "orientation" };
    for (block_names) |nm| if (containsStr(low, nm)) {
        slot.need_block = true;
    };
    slot.valid = true;
    return slot;
}
const ContSizeCache = struct { key: ?[*:0]u8 = null, alt: MediaAlt = .{}, known: bool = false };
var g_cont_size_cache: [128]ContSizeCache = @splat(.{});
fn contSizeCached(inner: [*:0]const u8) ?*ContSizeCache {
    const len = c.strlen(inner);
    const slot = &g_cont_size_cache[queryHash(inner, len) % g_cont_size_cache.len];
    if (slot.key) |key| {
        if (c.strcmp(key, inner) == 0) return slot;
        c.free(@ptrCast(key));
        slot.* = .{};
    }
    slot.key = xstrdup(inner) orelse return null;
    const low = xstrdup(inner) orelse return slot;
    defer c.free(@ptrCast(low));
    lowerInplace(low);
    {
        var ti: usize = 0;
        while (low[ti] != 0) {
            while (low[ti] != 0 and !isIdentChar(low[ti])) ti += 1;
            if (low[ti] == 0) break;
            const tstart = ti;
            while (low[ti] != 0 and isIdentChar(low[ti])) ti += 1;
            const tok = low[tstart..ti];
            const names = [_][]const u8{ "width", "height", "inline-size", "block-size", "aspect-ratio", "orientation", "min-width", "max-width", "min-height", "max-height", "min-inline-size", "max-inline-size", "min-block-size", "max-block-size", "min-aspect-ratio", "max-aspect-ratio" };
            for (names) |nm| {
                if (tok.len == nm.len and c.memcmp(tok.ptr, nm.ptr, nm.len) == 0) slot.known = true;
            }
        }
    }
    if (slot.known) parseMediaFeatureInner(low, &slot.alt, 0);
    return slot;
}
const ContPairCache = struct { key: ?[*:0]u8 = null, a: ?[*:0]u8 = null, b: ?[*:0]u8 = null, has_b: bool = false };
var g_cont_style_cache: [64]ContPairCache = @splat(.{});
var g_cont_scroll_cache: [64]ContPairCache = @splat(.{});
fn contPairCached(cache: *[64]ContPairCache, inner: [*:0]const u8, lower: bool) ?*ContPairCache {
    const len = c.strlen(inner);
    const slot = &cache[queryHash(inner, len) % cache.len];
    if (slot.key) |key| {
        if (c.strcmp(key, inner) == 0) return slot;
        c.free(@ptrCast(key));
        c.free(@ptrCast(slot.a));
        c.free(@ptrCast(slot.b));
        slot.* = .{};
    }
    slot.key = xstrdup(inner) orelse return null;
    if (findChar(inner, ':')) |colon| {
        slot.a = trimDup(inner, @intFromPtr(colon) - @intFromPtr(inner));
        slot.b = trimDup(colon + 1, c.strlen(@ptrCast(colon + 1)));
        slot.has_b = true;
    } else {
        slot.a = trimDup(inner, len);
    }
    if (lower) {
        lowerInplace(slot.a);
        lowerInplace(slot.b);
    }
    return slot;
}
const SelListCache = struct { key: ?[*:0]u8 = null, key_len: usize = 0, sels: ?[*]Selector = null, nsel: usize = 0 };
var g_sel_list_cache: [64]SelListCache = @splat(.{});
fn selListCached(text: [*]const u8, len: usize) ?*SelListCache {
    const slot = &g_sel_list_cache[queryHash(text, len) % g_sel_list_cache.len];
    if (slot.key) |key| {
        if (slot.key_len == len and c.memcmp(key, text, len) == 0) return slot;
        c.free(@ptrCast(key));
        if (slot.sels) |sels| {
            for (0..slot.nsel) |i| selectorFree(&sels[i]);
            c.free(@ptrCast(sels));
        }
        slot.* = .{};
    }
    slot.key = xstrndup(text, len) orelse return null;
    slot.key_len = len;
    var p: [*]const u8 = slot.key.?;
    var cap: usize = 0;
    while (true) {
        skipSelWs(&p);
        if (p[0] == 0) break;
        var sel = Selector{};
        if (!parseSelector(&p, &sel)) {
            selectorFree(&sel);
            break;
        }
        if (slot.nsel == cap) {
            const ncap = if (cap != 0) cap * 2 else 4;
            const raw = c.realloc(@ptrCast(slot.sels), ncap * @sizeOf(Selector)) orelse {
                selectorFree(&sel);
                break;
            };
            slot.sels = @ptrCast(@alignCast(raw));
            cap = ncap;
        }
        const sels = slot.sels orelse break;
        sels[slot.nsel] = sel;
        slot.nsel += 1;
        skipSelWs(&p);
        if (p[0] == ',') {
            p += 1;
            continue;
        }
        break;
    }
    return slot;
}
const NodeContCache = struct { node: ?*const Node = null, computed: ?*const Style = null, gen: u64 = 0, bits: c_int = 0, name: ?[*:0]const u8 = null };
var g_node_cont_cache: [256]NodeContCache = @splat(.{});
fn nodeContInfo(node: *const Node) *NodeContCache {
    const idx = (@intFromPtr(node) >> 4) % g_node_cont_cache.len;
    const slot = &g_node_cont_cache[idx];
    const computed = nodeComputed(node);
    if (slot.node == node and slot.computed == computed and slot.gen == g_container_gen) return slot;
    var bits: c_int = 0;
    var w: f32 = 0;
    var h: f32 = 0;
    if (containerSizeOf(node, &w, &h)) bits |= 3;
    if (extraOf(node, "\x01container-type")) |t| {
        if (hasToken(t, "size")) bits |= 3;
        if (hasToken(t, "inline-size")) bits |= 1;
        if (hasToken(t, "scroll-state")) bits |= 4;
    }
    slot.* = .{ .node = node, .computed = computed, .gen = g_container_gen, .bits = bits, .name = extraOf(node, "\x01container-name") };
    return slot;
}
fn containerTypeBits(node: *const Node) c_int {
    return nodeContInfo(node).bits;
}
fn containerTypeOf(node: *const Node) c_int {
    const bits = containerTypeBits(node);
    if ((bits & 2) != 0) return 2;
    if ((bits & 1) != 0) return 1;
    if ((bits & 4) != 0) return 3;
    return 0;
}
fn dimLengthPx(len: abi.Length, basis: f32) ?f32 {
    if (len.unit == 1) return finitePx(len.value);
    if (len.unit == 2) return finitePx(len.value * basis / 100.0);
    if (len.unit == 8) return finitePx(len.value + len.percent * basis / 100.0);
    return null;
}
fn definiteDim(ctx: *ComputeCtx, node: *const Node, horizontal: bool) f32 {
    var chain: [128]*const Node = undefined;
    var n: usize = 0;
    var cur: ?*const Node = node;
    while (cur) |nd| : (cur = nd.parent) {
        if (nd.type != 1) continue;
        if (n >= chain.len) break;
        chain[n] = nd;
        n += 1;
    }
    var bound: f32 = if (horizontal) ctx.vw else ctx.vh;
    var idx = n;
    while (idx > 0) {
        idx -= 1;
        const nd = chain[idx];
        var rw: f32 = 0;
        var rh: f32 = 0;
        if (containerSizeOf(nd, &rw, &rh)) {
            const rv = if (horizontal) rw else rh;
            if (rv > 0) {
                bound = rv;
                continue;
            }
        }
        const st = nodeComputed(nd) orelse continue;
        const pad_a = if (horizontal) st.padding[3] else st.padding[0];
        const pad_b = if (horizontal) st.padding[1] else st.padding[2];
        const mar_a = if (horizontal) st.margin[3] else st.margin[0];
        const mar_b = if (horizontal) st.margin[1] else st.margin[2];
        const pad = (dimLengthPx(pad_a, bound) orelse 0) + (dimLengthPx(pad_b, bound) orelse 0);
        const border = if (horizontal) st.border_width[3] + st.border_width[1] else st.border_width[0] + st.border_width[2];
        const len = if (horizontal) st.width else st.height;
        var w: f32 = undefined;
        var definite = false;
        if (dimLengthPx(len, bound)) |v| {
            w = v;
            definite = true;
        } else {
            const mar = (dimLengthPx(mar_a, bound) orelse 0) + (dimLengthPx(mar_b, bound) orelse 0);
            w = bound - mar;
        }
        const max_len = if (horizontal) st.max_width else st.max_height;
        if (dimLengthPx(max_len, bound)) |mv| {
            if (mv > 0 and mv < w) w = mv;
        }
        const min_len = if (horizontal) st.min_width else st.min_height;
        if (dimLengthPx(min_len, bound)) |mv| {
            if (mv > w) w = mv;
        }
        if (definite and st.box_sizing != 1) {
            bound = @max(0, w);
        } else {
            bound = @max(0, w - pad - border);
        }
    }
    return bound;
}
fn containerDims(ctx: *ComputeCtx, anc: *const Node, out_w: *f32, out_h: *f32) void {
    var rw: f32 = 0;
    var rh: f32 = 0;
    if (containerSizeOf(anc, &rw, &rh)) {
        out_w.* = if (rw > 0) rw else definiteDim(ctx, anc, true);
        out_h.* = if (rh > 0) rh else definiteDim(ctx, anc, false);
        return;
    }
    out_w.* = definiteDim(ctx, anc, true);
    out_h.* = definiteDim(ctx, anc, false);
}
fn containerVertical(node: *const Node) bool {
    const wm = extraOf(node, "\x01writing-mode") orelse return false;
    return valueEq(wm, "vertical-rl") or valueEq(wm, "vertical-lr") or valueEq(wm, "sideways-rl") or valueEq(wm, "sideways-lr");
}
fn findContainer(ctx: *ComputeCtx, node: *const Node, name: ?[*:0]const u8, need_block: bool) ?*const Node {
    _ = ctx;
    var cur = node.parent;
    while (cur) |n| : (cur = n.parent) {
        if (n.type != 1) continue;
        const info = nodeContInfo(n);
        const bits = info.bits;
        if (name) |want| {
            const names = info.name orelse continue;
            if (!hasToken(names, want)) continue;
            if ((bits & 3) == 0) continue;
            if (need_block and (bits & 2) == 0) continue;
            return n;
        }
        if ((bits & 3) == 0) continue;
        if (need_block and (bits & 2) == 0) continue;
        return n;
    }
    return null;
}

fn setCqFromNode(ctx: *ComputeCtx, node: *const Node) void {
    ctx.cq_w = 0;
    ctx.cq_h = 0;
    ctx.cq_i = 0;
    ctx.cq_b = 0;
    ctx.cq_vertical = false;
    if (findContainer(ctx, node, null, false)) |anc| {
        var w: f32 = 0;
        var h: f32 = 0;
        containerDims(ctx, anc, &w, &h);
        const vertical = containerVertical(anc);
        ctx.cq_w = w;
        ctx.cq_i = if (vertical) h else w;
        ctx.cq_vertical = vertical;
    }
    if (findContainer(ctx, node, null, true)) |anc| {
        var w: f32 = 0;
        var h: f32 = 0;
        containerDims(ctx, anc, &w, &h);
        const vertical = containerVertical(anc);
        ctx.cq_h = h;
        ctx.cq_b = if (vertical) w else h;
        if (ctx.cq_i <= 0) ctx.cq_vertical = vertical;
    }
}
fn styleLengthLinear(anc: *const Node, st: *const Style, text: [*:0]const u8, out_pct: *f32, out_px: *f32) bool {
    var root_font: f32 = 16;
    var node: ?*const Node = anc;
    while (node) |n| {
        if (n.parent == null) {
            if (if_css_computed(n)) |root_st| {
                if (root_st.font_size > 0) root_font = root_st.font_size;
            }
            break;
        }
        node = n.parent;
    }
    var dummy_doc: abi.Document = undefined;
    var ctx = ComputeCtx{ .doc = &dummy_doc, .vw = g_viewport_w, .vh = g_viewport_h, .root_font = root_font, .cq_w = g_viewport_w, .cq_h = g_viewport_h };
    var len: abi.Length = .{ .value = 0, .unit = 0 };
    if (!parseLengthCtx(&ctx, st.font_size, 0, text, &len)) return false;
    if (len.unit == 0 or len.unit == 7) return false;
    if (len.unit == 2) {
        out_pct.* = len.value;
        out_px.* = 0;
        return true;
    }
    if (len.unit == 8) {
        out_pct.* = len.percent;
        out_px.* = len.value;
        return true;
    }
    out_pct.* = 0;
    out_px.* = lengthToPx(&ctx, len, st.font_size, 0);
    return true;
}
fn styleTrim(slice: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = slice.len;
    while (a < b and isSpace(slice[a])) a += 1;
    while (b > a and isSpace(slice[b - 1])) b -= 1;
    return slice[a..b];
}
fn styleEqCi(slice: []const u8, word: []const u8) bool {
    if (slice.len != word.len) return false;
    for (slice, word) |a, b| if (lowerCh(a) != b) return false;
    return true;
}
fn styleSplitTop(slice: []const u8, parts: *[16][]const u8) usize {
    var n: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    for (slice, 0..) |ch, idx| {
        if (ch == '(') depth += 1 else if (ch == ')') depth -= 1 else if (ch == ',' and depth == 0) {
            if (n >= parts.len) return n;
            parts[n] = slice[start..idx];
            n += 1;
            start = idx + 1;
        }
    }
    if (n < parts.len) {
        parts[n] = slice[start..];
        n += 1;
    }
    return n;
}
fn styleBranchKindOf(tok: []const u8) c_int {
    if (tok.len > 4 and styleEqCi(tok[0..3], "min") and tok[3] == '(' and tok[tok.len - 1] == ')') return 1;
    if (tok.len > 4 and styleEqCi(tok[0..3], "max") and tok[3] == '(' and tok[tok.len - 1] == ')') return 2;
    if (tok.len > 7 and styleEqCi(tok[0..5], "clamp") and tok[5] == '(' and tok[tok.len - 1] == ')') return 3;
    return 0;
}
fn styleFlipKind(k: c_int) c_int {
    return switch (k) {
        1 => 2,
        2 => 1,
        4 => 5,
        5 => 4,
        else => k,
    };
}
fn parseStyleBranch(anc: *const Node, st: *const Style, tok_in: []const u8, kind: *c_int, pcts: *[3]f32, pxs: *[3]f32) bool {
    const tok = styleTrim(tok_in);
    kind.* = 0;
    pcts.* = .{ 0, 0, 0 };
    pxs.* = .{ 0, 0, 0 };
    if (styleBranchKindOf(tok) == 0 and !(tok.len > 5 and styleEqCi(tok[0..4], "calc") and tok[4] == '(')) {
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
            return parseStyleBranch(anc, st, buf[0 .. 6 + tok.len], kind, pcts, pxs);
        }
    }
    const bk = styleBranchKindOf(tok);
    if (bk != 0) {
        const open: usize = if (bk == 3) 5 else 3;
        var parts: [16][]const u8 = undefined;
        const n = styleSplitTop(tok[open + 1 .. tok.len - 1], &parts);
        if (bk == 3) {
            if (n != 3) return false;
            for (0..n) |k| {
                var lk: c_int = 0;
                var lp: [3]f32 = undefined;
                var lx: [3]f32 = undefined;
                if (!parseStyleTerm(anc, st, parts[k], &lk, &lp, &lx)) return false;
                if (lk != 0) return false;
                pcts[k] = lp[0];
                pxs[k] = lx[0];
            }
            kind.* = bk;
            return true;
        }
        if (n == 0) return false;
        var lines_pct: [8]f32 = undefined;
        var lines_px: [8]f32 = undefined;
        var nlines: usize = 0;
        for (0..n) |k| {
            var lk: c_int = 0;
            var lp: [3]f32 = undefined;
            var lx: [3]f32 = undefined;
            if (!parseStyleTerm(anc, st, parts[k], &lk, &lp, &lx)) return false;
            const cnt: usize = if (lk == 0) 1 else if (lk == bk) 2 else if (lk == bk + 3) 3 else return false;
            if (nlines + cnt > lines_pct.len) return false;
            for (0..cnt) |j| {
                lines_pct[nlines] = lp[j];
                lines_px[nlines] = lx[j];
                nlines += 1;
            }
        }
        var nkept: usize = 0;
        for (0..nlines) |i| {
            var dominated = false;
            for (0..nlines) |j| {
                if (i == j) continue;
                const ge = lines_pct[j] >= lines_pct[i] - 0.001 and lines_px[j] >= lines_px[i] - 0.001;
                const le = lines_pct[j] <= lines_pct[i] + 0.001 and lines_px[j] <= lines_px[i] + 0.001;
                if (bk == 1 and le and (lines_pct[j] < lines_pct[i] - 0.001 or lines_px[j] < lines_px[i] - 0.001 or j < i)) dominated = true;
                if (bk == 2 and ge and (lines_pct[j] > lines_pct[i] + 0.001 or lines_px[j] > lines_px[i] + 0.001 or j < i)) dominated = true;
            }
            if (!dominated) {
                pcts[nkept] = lines_pct[i];
                pxs[nkept] = lines_px[i];
                nkept += 1;
            }
        }
        if (nkept == 0 or nkept > 3) return false;
        kind.* = if (nkept == 1) 0 else if (nkept == 2) bk else bk + 3;
        return true;
    }
    if (tok.len > 5 and styleEqCi(tok[0..4], "calc") and tok[4] == '(' and tok[tok.len - 1] == ')') {
        const inner = styleTrim(tok[5 .. tok.len - 1]);
        var off_pct: f32 = 0;
        var off_px: f32 = 0;
        var found_kind: c_int = 0;
        var found_pct: [3]f32 = .{ 0, 0, 0 };
        var found_px: [3]f32 = .{ 0, 0, 0 };
        var i: usize = 0;
        var sign: f32 = 1;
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
            var lp: [3]f32 = undefined;
            var lx: [3]f32 = undefined;
            if (!parseStyleTerm(anc, st, inner[start..term_end], &lk, &lp, &lx)) return false;
            if (lk != 0) {
                if (found_kind != 0) return false;
                found_kind = if (sign < 0) styleFlipKind(lk) else lk;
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
    if (tok.len >= 256) return false;
    var buf: [256]u8 = undefined;
    @memcpy(buf[0..tok.len], tok);
    buf[tok.len] = 0;
    return styleLengthLinear(anc, st, @ptrCast(&buf), &pcts[0], &pxs[0]);
}
fn parseStyleTerm(anc: *const Node, st: *const Style, tok_in: []const u8, kind: *c_int, pcts: *[3]f32, pxs: *[3]f32) bool {
    const tok = styleTrim(tok_in);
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
        const left = styleTrim(tok[0..at]);
        const right = styleTrim(tok[at + 1 ..]);
        var lb: [64]u8 = undefined;
        var rb: [64]u8 = undefined;
        if (left.len >= lb.len or right.len >= rb.len) return false;
        @memcpy(lb[0..left.len], left);
        lb[left.len] = 0;
        @memcpy(rb[0..right.len], right);
        rb[right.len] = 0;
        var lend: [*]const u8 = @ptrCast(&lb);
        const lv = parseDouble(@ptrCast(&lb), &lend);
        const left_num = lend[0] == 0 and @intFromPtr(lend) != @intFromPtr(&lb);
        var rend: [*]const u8 = @ptrCast(&rb);
        const rv = parseDouble(@ptrCast(&rb), &rend);
        const right_num = rend[0] == 0 and @intFromPtr(rend) != @intFromPtr(&rb);
        var factor: f32 = 0;
        var base: []const u8 = undefined;
        if (op == '*') {
            if (left_num and !right_num) {
                factor = @floatCast(lv);
                base = right;
            } else if (right_num and !left_num) {
                factor = @floatCast(rv);
                base = left;
            } else return false;
        } else {
            if (!right_num or rv == 0 or left_num) return false;
            factor = @floatCast(1.0 / rv);
            base = left;
        }
        if (!parseStyleBranch(anc, st, base, kind, pcts, pxs)) return false;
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
                kind.* = styleFlipKind(kind.*);
            }
        }
        for (0..cnt) |k| {
            pcts[k] *= factor;
            pxs[k] *= factor;
        }
        return true;
    }
    return parseStyleBranch(anc, st, tok, kind, pcts, pxs);
}
fn styleBranchEqual(anc: *const Node, st: *const Style, got: [*:0]const u8, want: [*:0]const u8) ?bool {
    var gk: c_int = 0;
    var gp: [3]f32 = undefined;
    var gx: [3]f32 = undefined;
    var wk: c_int = 0;
    var wp: [3]f32 = undefined;
    var wx: [3]f32 = undefined;
    if (!parseStyleBranch(anc, st, got[0..c.strlen(got)], &gk, &gp, &gx)) return null;
    if (!parseStyleBranch(anc, st, want[0..c.strlen(want)], &wk, &wp, &wx)) return null;
    if (gk == 0 and wk == 0) return @abs(gp[0] - wp[0]) <= 0.01 and @abs(gx[0] - wx[0]) <= 0.01;
    if (gk != wk) return false;
    const cnt: usize = if (gk == 1 or gk == 2) 2 else 3;
    if (gk == 3) {
        for (0..cnt) |k| {
            if (@abs(gp[k] - wp[k]) > 0.01 or @abs(gx[k] - wx[k]) > 0.01) return false;
        }
        return true;
    }
    var used: [3]bool = .{ false, false, false };
    for (0..cnt) |i| {
        var matched = false;
        for (0..cnt) |j| {
            if (used[j]) continue;
            if (@abs(gp[i] - wp[j]) <= 0.01 and @abs(gx[i] - wx[j]) <= 0.01) {
                used[j] = true;
                matched = true;
                break;
            }
        }
        if (!matched) return false;
    }
    return true;
}
const StylePl = struct {
    n: usize = 0,
    bp: [96]f64 = @splat(0.0),
    slope: [96]f64 = @splat(0.0),
    icept: [96]f64 = @splat(0.0),
};
fn stylePlLeaf(pct: f64, px: f64) StylePl {
    var r = StylePl{ .n = 1 };
    r.slope[0] = pct / 100.0;
    r.icept[0] = px;
    return r;
}
fn stylePlScale(pl: *StylePl, f: f64) void {
    for (0..pl.n) |i| {
        pl.slope[i] *= f;
        pl.icept[i] *= f;
    }
}
fn stylePlLineAt(pl: *const StylePl, x: f64, slope: *f64, icept: *f64) void {
    var i: usize = 0;
    while (i + 1 < pl.n and pl.bp[i + 1] <= x) i += 1;
    slope.* = pl.slope[i];
    icept.* = pl.icept[i];
}
fn stylePlMergeBps(lists: []const *const StylePl, out: *[192]f64) ?usize {
    var n: usize = 0;
    for (lists) |pl| {
        for (0..pl.n) |i| {
            const b = pl.bp[i];
            var dup = false;
            for (0..n) |j| if (@abs(out[j] - b) <= 1e-9 + @abs(b) * 1e-12) {
                dup = true;
            };
            if (!dup) {
                if (n >= out.len) return null;
                out[n] = b;
                n += 1;
            }
        }
    }
    var i: usize = 1;
    while (i < n) : (i += 1) {
        const v = out[i];
        var j: usize = i;
        while (j > 0 and out[j - 1] > v) : (j -= 1) out[j] = out[j - 1];
        out[j] = v;
    }
    return n;
}
fn stylePlAdd(a: *const StylePl, b: *const StylePl) ?StylePl {
    var bps: [192]f64 = undefined;
    const nb = stylePlMergeBps(&.{ a, b }, &bps) orelse return null;
    if (nb > 96) return null;
    var r = StylePl{ .n = nb };
    for (0..nb) |i| {
        var sa: f64 = 0;
        var ia: f64 = 0;
        var sb: f64 = 0;
        var ib: f64 = 0;
        stylePlLineAt(a, bps[i], &sa, &ia);
        stylePlLineAt(b, bps[i], &sb, &ib);
        r.bp[i] = bps[i];
        r.slope[i] = sa + sb;
        r.icept[i] = ia + ib;
    }
    return r;
}
fn stylePlMinMax(children: []const StylePl, is_min: bool) ?StylePl {
    var ptrs: [16]*const StylePl = undefined;
    if (children.len == 0 or children.len > ptrs.len) return null;
    for (children, 0..) |*ch, i| ptrs[i] = ch;
    var bps: [192]f64 = undefined;
    var nb = stylePlMergeBps(ptrs[0..children.len], &bps) orelse return null;
    var extra: [192]f64 = undefined;
    var ne: usize = 0;
    for (0..nb) |seg| {
        const lo = bps[seg];
        const hi: f64 = if (seg + 1 < nb) bps[seg + 1] else 1e18;
        for (0..children.len) |ci| {
            var si: f64 = 0;
            var ii: f64 = 0;
            stylePlLineAt(&children[ci], lo, &si, &ii);
            for (ci + 1..children.len) |cj| {
                var sj: f64 = 0;
                var ij: f64 = 0;
                stylePlLineAt(&children[cj], lo, &sj, &ij);
                if (@abs(si - sj) < 1e-15) continue;
                const x = (ij - ii) / (si - sj);
                if (x > lo + 1e-9 and x < hi - 1e-9) {
                    if (ne >= extra.len) return null;
                    extra[ne] = x;
                    ne += 1;
                }
            }
        }
    }
    for (0..ne) |i| {
        var dup = false;
        for (0..nb) |j| if (@abs(bps[j] - extra[i]) <= 1e-9 + @abs(extra[i]) * 1e-12) {
            dup = true;
        };
        if (!dup) {
            if (nb >= bps.len) return null;
            bps[nb] = extra[i];
            nb += 1;
        }
    }
    var i: usize = 1;
    while (i < nb) : (i += 1) {
        const v = bps[i];
        var j: usize = i;
        while (j > 0 and bps[j - 1] > v) : (j -= 1) bps[j] = bps[j - 1];
        bps[j] = v;
    }
    if (nb > 96) return null;
    var r = StylePl{ .n = nb };
    for (0..nb) |seg| {
        const lo = bps[seg];
        const sample = if (seg + 1 < nb) (lo + bps[seg + 1]) / 2 else lo + 1;
        var best_s: f64 = 0;
        var best_i: f64 = 0;
        var best_v: f64 = 0;
        for (children, 0..) |*ch, ci| {
            var sc: f64 = 0;
            var ic: f64 = 0;
            stylePlLineAt(ch, lo, &sc, &ic);
            const v = sc * sample + ic;
            if (ci == 0 or (is_min and v < best_v) or (!is_min and v > best_v)) {
                best_s = sc;
                best_i = ic;
                best_v = v;
            }
        }
        r.bp[seg] = lo;
        r.slope[seg] = best_s;
        r.icept[seg] = best_i;
    }
    return r;
}
fn stylePlTerm(anc: *const Node, st: *const Style, tok_in: []const u8, depth: usize) ?StylePl {
    const tok = styleTrim(tok_in);
    var d: i32 = 0;
    var op_at: ?usize = null;
    var op: u8 = 0;
    for (tok, 0..) |ch, idx| {
        if (ch == '(') d += 1 else if (ch == ')') d -= 1 else if (d == 0 and (ch == '*' or ch == '/') and idx > 0) {
            if (op_at != null) return null;
            op_at = idx;
            op = ch;
        }
    }
    if (op_at) |at| {
        const left = styleTrim(tok[0..at]);
        const right = styleTrim(tok[at + 1 ..]);
        var lb: [64]u8 = undefined;
        var rb: [64]u8 = undefined;
        if (left.len >= lb.len or right.len >= rb.len) return null;
        @memcpy(lb[0..left.len], left);
        lb[left.len] = 0;
        @memcpy(rb[0..right.len], right);
        rb[right.len] = 0;
        var lend: [*]const u8 = @ptrCast(&lb);
        const lv = parseDouble(@ptrCast(&lb), &lend);
        const left_num = lend[0] == 0 and @intFromPtr(lend) != @intFromPtr(&lb);
        var rend: [*]const u8 = @ptrCast(&rb);
        const rv = parseDouble(@ptrCast(&rb), &rend);
        const right_num = rend[0] == 0 and @intFromPtr(rend) != @intFromPtr(&rb);
        var factor: f64 = 0;
        var base: []const u8 = undefined;
        if (op == '*') {
            if (left_num and !right_num) {
                factor = lv;
                base = right;
            } else if (right_num and !left_num) {
                factor = rv;
                base = left;
            } else return null;
        } else {
            if (!right_num or rv == 0 or left_num) return null;
            factor = 1.0 / rv;
            base = left;
        }
        var pl = stylePlExpr(anc, st, base, depth + 1) orelse return null;
        stylePlScale(&pl, factor);
        return pl;
    }
    return stylePlExpr(anc, st, tok, depth + 1);
}
fn stylePlExpr(anc: *const Node, st: *const Style, tok_in: []const u8, depth: usize) ?StylePl {
    if (depth > 16) return null;
    const tok = styleTrim(tok_in);
    if (tok.len == 0) return null;
    if (tok[0] == '-' or tok[0] == '+') {
        var pl = stylePlExpr(anc, st, tok[1..], depth + 1) orelse return null;
        if (tok[0] == '-') stylePlScale(&pl, -1);
        return pl;
    }
    const bk = styleBranchKindOf(tok);
    if (bk != 0) {
        const open: usize = if (bk == 3) 5 else 3;
        var parts: [16][]const u8 = undefined;
        const n = styleSplitTop(tok[open + 1 .. tok.len - 1], &parts);
        if (n == 0) return null;
        if (bk == 3) {
            if (n != 3) return null;
            const lo = stylePlExpr(anc, st, parts[0], depth + 1) orelse return null;
            const val = stylePlExpr(anc, st, parts[1], depth + 1) orelse return null;
            const hi = stylePlExpr(anc, st, parts[2], depth + 1) orelse return null;
            const capped = stylePlMinMax(&.{ val, hi }, true) orelse return null;
            return stylePlMinMax(&.{ lo, capped }, false);
        }
        var children: [16]StylePl = undefined;
        for (0..n) |k| children[k] = stylePlExpr(anc, st, parts[k], depth + 1) orelse return null;
        return stylePlMinMax(children[0..n], bk == 1);
    }
    const is_calc = tok.len > 5 and styleEqCi(tok[0..4], "calc") and tok[4] == '(' and tok[tok.len - 1] == ')';
    if (!is_calc) {
        var d0: i32 = 0;
        var has_op = false;
        for (tok, 0..) |ch, idx| {
            if (ch == '(') d0 += 1 else if (ch == ')') d0 -= 1 else if (d0 == 0 and idx > 0 and (ch == '+' or ch == '-' or ch == '*' or ch == '/')) {
                if ((ch == '+' or ch == '-') and (tok[idx - 1] == 'e' or tok[idx - 1] == 'E')) continue;
                has_op = true;
            }
        }
        if (has_op and tok.len + 6 < 512) {
            var buf: [512]u8 = undefined;
            @memcpy(buf[0..5], "calc(");
            @memcpy(buf[5 .. 5 + tok.len], tok);
            buf[5 + tok.len] = ')';
            return stylePlExpr(anc, st, buf[0 .. 6 + tok.len], depth + 1);
        }
        if (tok.len >= 256) return null;
        var buf: [256]u8 = undefined;
        @memcpy(buf[0..tok.len], tok);
        buf[tok.len] = 0;
        var pct: f32 = 0;
        var px: f32 = 0;
        if (!styleLengthLinear(anc, st, @ptrCast(&buf), &pct, &px)) return null;
        return stylePlLeaf(pct, px);
    }
    const inner = styleTrim(tok[5 .. tok.len - 1]);
    var acc: ?StylePl = null;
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
        var d: i32 = 0;
        while (i < inner.len and (d > 0 or (!isSpace(inner[i]) and inner[i] != '+' and inner[i] != '-'))) {
            if (inner[i] == '(') d += 1 else if (inner[i] == ')') d -= 1;
            i += 1;
        }
        if (i == start) return null;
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
        var term = stylePlTerm(anc, st, inner[start..term_end], depth + 1) orelse return null;
        stylePlScale(&term, sign);
        if (acc) |a| {
            acc = stylePlAdd(&a, &term) orelse return null;
        } else acc = term;
        sign = 1;
        terms += 1;
    }
    if (terms == 0) return null;
    return acc;
}
fn stylePlEqual(anc: *const Node, st: *const Style, got: [*:0]const u8, want: [*:0]const u8) ?bool {
    const g = stylePlExpr(anc, st, got[0..c.strlen(got)], 0) orelse return null;
    const w = stylePlExpr(anc, st, want[0..c.strlen(want)], 0) orelse return null;
    var bps: [192]f64 = undefined;
    const nb = stylePlMergeBps(&.{ &g, &w }, &bps) orelse return null;
    for (0..nb) |i| {
        var sg: f64 = 0;
        var ig: f64 = 0;
        var sw: f64 = 0;
        var iw: f64 = 0;
        stylePlLineAt(&g, bps[i], &sg, &ig);
        stylePlLineAt(&w, bps[i], &sw, &iw);
        if (@abs(sg - sw) > 0.0001 or @abs(ig - iw) > 0.01) return false;
    }
    return true;
}
fn styleHasBranchFn(text: [*:0]const u8) bool {
    const s = text[0..c.strlen(text)];
    if (s.len < 4) return false;
    for (0..s.len - 3) |i| {
        if (styleEqCi(s[i .. i + 3], "min") and s[i + 3] == '(') return true;
        if (styleEqCi(s[i .. i + 3], "max") and s[i + 3] == '(') return true;
        if (i + 6 <= s.len and styleEqCi(s[i .. i + 5], "clamp") and s[i + 5] == '(') return true;
    }
    return false;
}
fn styleValuesEqual(anc: *const Node, st: *const Style, got: [*:0]const u8, want: [*:0]const u8) bool {
    if (valueEq(got, want)) return true;
    var got_rgba: u32 = 0;
    var want_rgba: u32 = 0;
    if (if_css_parse_color(got, &got_rgba) and if_css_parse_color(want, &want_rgba)) return got_rgba == want_rgba;
    var got_pct: f32 = 0;
    var got_px: f32 = 0;
    var want_pct: f32 = 0;
    var want_px: f32 = 0;
    if (styleHasBranchFn(got) or styleHasBranchFn(want)) {
        if (stylePlEqual(anc, st, got, want)) |pl_eq| return pl_eq;
    }
    if (styleBranchEqual(anc, st, got, want)) |branch_eq| return branch_eq;
    if (styleLengthLinear(anc, st, got, &got_pct, &got_px) and styleLengthLinear(anc, st, want, &want_pct, &want_px)) {
        return @abs(got_pct - want_pct) <= 0.01 and @abs(got_px - want_px) <= 0.01;
    }
    var got_end: [*]const u8 = got;
    var want_end: [*]const u8 = want;
    const got_num = parseDouble(got, &got_end);
    const want_num = parseDouble(want, &want_end);
    if (@intFromPtr(got_end) != @intFromPtr(got) and @intFromPtr(want_end) != @intFromPtr(want)) {
        while (got_end[0] != 0 and isSpace(got_end[0])) got_end += 1;
        while (want_end[0] != 0 and isSpace(want_end[0])) want_end += 1;
        if (got_end[0] == 0 and want_end[0] == 0) return @abs(got_num - want_num) <= 0.000001;
        if (got_end[0] == '%' and got_end[1] == 0 and want_end[0] == '%' and want_end[1] == 0) return @abs(got_num - want_num) <= 0.01;
    }
    return false;
}
fn styleQueryOn(anc: *const Node, query: [*:0]const u8) bool {
    const st = nodeComputed(anc) orelse return false;
    const parsed = contPairCached(&g_cont_style_cache, query, false) orelse return false;
    const prop = parsed.a orelse return false;
    if (parsed.has_b) {
        const want = parsed.b orelse return false;
        var got: ?[*:0]const u8 = null;
        if (st.custom_props) |props| {
            if (propsGet(props, prop)) |raw| got = @ptrCast(raw);
        }
        if (got == null and c.strncmp(prop, "--", 2) != 0) {
            var vbuf: [256]u8 = undefined;
            if (if_css_computed_value(anc, prop, &vbuf, vbuf.len)) {
                const got_trim = trimDup(@ptrCast(&vbuf), c.strlen(@ptrCast(&vbuf))) orelse return false;
                defer c.free(@ptrCast(got_trim));
                return styleValuesEqual(anc, st, got_trim, want);
            }
        }
        if (got == null) {
            var key: [160]u8 = undefined;
            _ = c.snprintf(&key, key.len, "\x01%s", prop);
            got = getExtra(st, @ptrCast(&key));
        }
        const g = got orelse return false;
        const got_trim = trimDup(g, c.strlen(g)) orelse return false;
        defer c.free(@ptrCast(got_trim));
        return styleValuesEqual(anc, st, got_trim, want);
    }
    if (st.custom_props) |props| {
        if (propsGet(props, prop)) |raw| {
            const v: [*:0]const u8 = @ptrCast(raw);
            return v[0] != 0 and !valueEq(v, "initial") and !valueEq(v, "false");
        }
    }
    return false;
}
fn scrollStateQueryOn(anc: *const Node, query: [*:0]const u8) bool {
    const bits = scrollStateBits(anc);
    const parsed = contPairCached(&g_cont_scroll_cache, query, true) orelse return false;
    if (!parsed.has_b) return false;
    const feature = parsed.a orelse return false;
    const value = parsed.b orelse return false;
    if (c.strcmp(feature, "stuck") == 0) {
        if (c.strcmp(value, "top") == 0) return (bits & 1) != 0;
        if (c.strcmp(value, "bottom") == 0) return (bits & 2) != 0;
        if (c.strcmp(value, "left") == 0) return (bits & 4) != 0;
        if (c.strcmp(value, "right") == 0) return (bits & 8) != 0;
        if (c.strcmp(value, "none") == 0) return (bits & 15) == 0;
        return false;
    }
    if (c.strcmp(feature, "snapped") == 0) {
        if (c.strcmp(value, "x") == 0) return (bits & 16) != 0;
        if (c.strcmp(value, "y") == 0) return (bits & 32) != 0;
        if (c.strcmp(value, "none") == 0) return (bits & 48) == 0;
        return false;
    }
    if (c.strcmp(feature, "scrollable") == 0) {
        if (c.strcmp(value, "top") == 0) return (bits & 64) != 0;
        if (c.strcmp(value, "bottom") == 0) return (bits & 128) != 0;
        if (c.strcmp(value, "left") == 0) return (bits & 256) != 0;
        if (c.strcmp(value, "right") == 0) return (bits & 512) != 0;
        if (c.strcmp(value, "none") == 0) return (bits & 960) == 0;
        return false;
    }
    return false;
}
const ContEval = struct {
    p: [*]const u8,
    container: *const Node,
    w: f32,
    h: f32,
    ok: bool = true,
};
fn contSkipWs(ev: *ContEval) void {
    while (isSpace(ev.p[0])) ev.p += 1;
}
fn contKeyword(ev: *ContEval, word: [*:0]const u8) bool {
    contSkipWs(ev);
    const n = c.strlen(word);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        if (lowerCh(ev.p[i]) != word[i]) return false;
    }
    if (isIdentChar(ev.p[n])) return false;
    ev.p += n;
    return true;
}
fn contParenInner(ev: *ContEval) ?[*:0]u8 {
    contSkipWs(ev);
    if (ev.p[0] != '(') {
        ev.ok = false;
        return null;
    }
    var endp: [*]const u8 = ev.p;
    const inner = parenInner(ev.p, &endp);
    ev.p = endp;
    if (inner == null) ev.ok = false;
    return inner;
}
fn contSizeFeature(ev: *ContEval, inner: [*:0]const u8) bool {
    const parsed = contSizeCached(inner) orelse return false;
    if (!parsed.known) return false;
    if (parsed.alt.never) return false;
    return mediaAltMatchesDims(&parsed.alt, ev.w, ev.h);
}
fn contPrimary(ev: *ContEval) bool {
    contSkipWs(ev);
    if (contKeyword(ev, "not")) return !contPrimary(ev);
    contSkipWs(ev);
    if ((lowerCh(ev.p[0]) == 's') and c.strncasecmp(@ptrCast(ev.p), "style(", 6) == 0) {
        ev.p += 5;
        const inner = contParenInner(ev) orelse return false;
        defer c.free(@ptrCast(inner));
        return styleQueryOn(ev.container, inner);
    }
    if (c.strncasecmp(@ptrCast(ev.p), "scroll-state(", 13) == 0) {
        ev.p += 12;
        const inner = contParenInner(ev) orelse return false;
        defer c.free(@ptrCast(inner));
        return scrollStateQueryOn(ev.container, inner);
    }
    if (ev.p[0] == '(') {
        const save = ev.p;
        const inner = contParenInner(ev) orelse return false;
        defer c.free(@ptrCast(inner));
        var q: [*]const u8 = inner;
        while (isSpace(q[0])) q += 1;
        const nested = q[0] == '(' or c.strncasecmp(@ptrCast(q), "not ", 4) == 0 or c.strncasecmp(@ptrCast(q), "not(", 4) == 0 or c.strncasecmp(@ptrCast(q), "style(", 6) == 0 or c.strncasecmp(@ptrCast(q), "scroll-state(", 13) == 0;
        if (nested) {
            var sub = ContEval{ .p = inner, .container = ev.container, .w = ev.w, .h = ev.h };
            const r = contOr(&sub);
            if (!sub.ok) ev.ok = false;
            return r;
        }
        _ = save;
        return contSizeFeature(ev, inner);
    }
    ev.ok = false;
    return false;
}
fn contAnd(ev: *ContEval) bool {
    var result = contPrimary(ev);
    while (true) {
        const save = ev.p;
        if (contKeyword(ev, "and")) {
            const rhs = contPrimary(ev);
            result = result and rhs;
        } else {
            ev.p = save;
            break;
        }
    }
    return result;
}
fn contOr(ev: *ContEval) bool {
    var result = contAnd(ev);
    while (true) {
        const save = ev.p;
        if (contKeyword(ev, "or")) {
            const rhs = contAnd(ev);
            result = result or rhs;
        } else {
            ev.p = save;
            break;
        }
    }
    return result;
}
fn containerLevelMatches(ctx: *ComputeCtx, node: *Node, query: [*]const u8, query_len: usize) bool {
    const level = contLevelCached(query, query_len) orelse return false;
    if (!level.valid) return false;
    const key = level.key orelse return false;
    var name_buf: [128]u8 = undefined;
    var name: ?[*:0]const u8 = null;
    if (level.name_len > 0) {
        if (level.name_len >= name_buf.len) return false;
        _ = c.memcpy(&name_buf, key + level.name_off, level.name_len);
        name_buf[level.name_len] = 0;
        name = @ptrCast(&name_buf);
    }
    var container: ?*const Node = null;
    var cur = node.parent;
    while (cur) |n| : (cur = n.parent) {
        if (n.type != 1) continue;
        const info = nodeContInfo(n);
        if (name) |want| {
            const names = info.name orelse continue;
            if (!hasToken(names, want)) continue;
        }
        const bits = info.bits;
        if (level.need_scroll and (bits & 4) == 0) continue;
        if (level.need_size and (bits & 3) == 0) continue;
        if (level.need_block and (bits & 2) == 0) continue;
        container = n;
        break;
    }
    const anc = container orelse return false;
    var w: f32 = 0;
    var h: f32 = 0;
    containerDims(ctx, anc, &w, &h);
    var ev = ContEval{ .p = key + level.rest_off, .container = anc, .w = w, .h = h };
    const result = contOr(&ev);
    contSkipWs(&ev);
    if (!ev.ok or ev.p[0] != 0) return false;
    return result;
}
fn containerMatches(ctx: *ComputeCtx, rule: *const Rule, node: *Node) bool {
    const queries = rule.cont_queries orelse return true;
    var start: [*]const u8 = queries;
    while (true) {
        var end = start;
        while (end[0] != 0 and end[0] != 2) end += 1;
        if (!containerLevelMatches(ctx, node, start, @intFromPtr(end) - @intFromPtr(start))) return false;
        if (end[0] == 0) break;
        start = end + 1;
    }
    return true;
}
fn selectorListMatches(node: *const Node, text: [*]const u8, text_len: usize) bool {
    const cached = selListCached(text, text_len) orelse return false;
    const sels = cached.sels orelse return false;
    for (0..cached.nsel) |i| {
        const sel = &sels[i];
        if (sel.len != 0 and selectorMatchesAt(node, sel, sel.len - 1)) return true;
    }
    return false;
}
fn scopeMatches(rule: *const Rule, node: *Node, out_dist: *i32) bool {
    out_dist.* = 1000000;
    var root_dists: [8]i32 = @splat(1000000);
    var nroots: usize = 0;
    var inner_root_text: [*]const u8 = "";
    var inner_root_len: usize = 0;
    if (rule.scope_root) |roots| {
        var start: [*]const u8 = roots;
        var total: i32 = 0;
        while (true) {
            var endp = start;
            while (endp[0] != 0 and endp[0] != 2) endp += 1;
            var dist: i32 = -1;
            var steps: i32 = 0;
            var anc: ?*const Node = node;
            while (anc) |a| : (anc = a.parent) {
                if (a.type == 1 and selectorListMatches(a, start, @intFromPtr(endp) - @intFromPtr(start))) {
                    dist = steps;
                    break;
                }
                steps += 1;
            }
            if (dist < 0) return false;
            inner_root_text = start;
            inner_root_len = @intFromPtr(endp) - @intFromPtr(start);
            if (nroots < root_dists.len) {
                root_dists[nroots] = dist;
                nroots += 1;
            }
            total += dist;
            if (endp[0] == 0) break;
            start = endp + 1;
        }
        out_dist.* = if (nroots > 0) root_dists[nroots - 1] else total;
    }
    const limit = rule.scope_limit orelse return true;
    var start: [*]const u8 = limit;
    while (true) {
        var endp = start;
        while (endp[0] != 0 and endp[0] != 2) endp += 1;
        var excluded = false;
        var steps: i32 = 0;
        var anc: ?*const Node = node;
        var limit_text: [*]const u8 = start;
        var limit_len: usize = @intFromPtr(endp) - @intFromPtr(start);
        var subst: ?[*:0]u8 = null;
        defer c.free(@ptrCast(subst));
        if (inner_root_len > 0) {
            var si: usize = 0;
            var has_scope_ref = false;
            while (si + 6 <= limit_len) : (si += 1) {
                if (c.memcmp(start + si, ":scope", 6) == 0 and (si + 6 == limit_len or !isIdentChar(start[si + 6]))) has_scope_ref = true;
            }
            if (has_scope_ref) {
                var b: abi.Buf = undefined;
                if_buf_init(&b);
                defer if_buf_free(&b);
                var j: usize = 0;
                while (j < limit_len) {
                    if (j + 6 <= limit_len and c.memcmp(start + j, ":scope", 6) == 0 and (j + 6 == limit_len or !isIdentChar(start[j + 6]))) {
                        const pre = ":where(";
                        for (pre) |ch| _ = if_buf_append_char(&b, ch);
                        for (0..inner_root_len) |k| _ = if_buf_append_char(&b, inner_root_text[k]);
                        _ = if_buf_append_char(&b, ')');
                        j += 6;
                    } else {
                        _ = if_buf_append_char(&b, start[j]);
                        j += 1;
                    }
                }
                subst = xstrdup(if_buf_cstr(&b) orelse "");
                if (subst) |st| {
                    limit_text = st;
                    limit_len = c.strlen(st);
                }
            }
        }
        while (anc) |a| : (anc = a.parent) {
            if (a.type == 1 and selectorListMatches(a, limit_text, limit_len)) {
                if (nroots == 0) {
                    excluded = true;
                } else {
                    for (0..nroots) |ri| {
                        if (steps <= root_dists[ri]) excluded = true;
                    }
                }
                break;
            }
            steps += 1;
        }
        if (excluded) return false;
        if (endp[0] == 0) break;
        start = endp + 1;
    }
    return true;
}
const CascadeList = struct { items: ?[*]CascadeItem = null, len: usize = 0, cap: usize = 0, seq: i32 = 0, synth: ?[*]?[*:0]u8 = null, nsynth: usize = 0, synth_cap: usize = 0 };
fn cascadeListFree(cl: *CascadeList) void {
    c.free(@ptrCast(cl.items));
    if (cl.synth) |synth| {
        for (0..cl.nsynth) |i| c.free(@ptrCast(synth[i]));
        c.free(@ptrCast(synth));
    }
    cl.* = .{};
}
fn cascadePush(cl: *CascadeList, decl: Decl, tier: i32, a: i32, b: i32, cc: i32, order: i32, layer: LayerKey, scope_dist: i32) void {
    if (cl.len == cl.cap) {
        const ncap = if (cl.cap != 0) cl.cap * 2 else 32;
        const raw = c.realloc(@ptrCast(cl.items), ncap * @sizeOf(CascadeItem)) orelse return;
        cl.items = @ptrCast(@alignCast(raw));
        cl.cap = ncap;
    }
    const items = cl.items orelse return;
    items[cl.len] = .{ .decl = decl, .tier = tier, .a = a, .b = b, .cc = cc, .order = order, .seq = cl.seq, .layer = layer, .scope_dist = scope_dist };
    cl.seq += 1;
    cl.len += 1;
}
fn cascadeSynthValue(cl: *CascadeList, text: [*:0]const u8) ?[*:0]const u8 {
    const dup = xstrdup(text) orelse return null;
    if (cl.nsynth == cl.synth_cap) {
        const ncap = if (cl.synth_cap != 0) cl.synth_cap * 2 else 16;
        const raw = c.realloc(@ptrCast(cl.synth), ncap * @sizeOf(?[*:0]u8)) orelse {
            c.free(@ptrCast(dup));
            return null;
        };
        cl.synth = @ptrCast(@alignCast(raw));
        cl.synth_cap = ncap;
    }
    const synth = cl.synth orelse return null;
    synth[cl.nsynth] = dup;
    cl.nsynth += 1;
    return dup;
}
fn cascadeAddDist(cl: *CascadeList, decl: *const Decl, tier: i32, a: i32, b: i32, cc: i32, order: i32, layer: LayerKey, scope_dist: i32) void {
    const prop = decl.prop orelse return;
    const value = decl.value orelse return;
    const box_map = [_]struct { short: [*:0]const u8, longs: [4][*:0]const u8 }{
        .{ .short = "margin", .longs = .{ "margin-top", "margin-right", "margin-bottom", "margin-left" } },
        .{ .short = "padding", .longs = .{ "padding-top", "padding-right", "padding-bottom", "padding-left" } },
        .{ .short = "inset", .longs = .{ "top", "right", "bottom", "left" } },
        .{ .short = "border-width", .longs = .{ "border-top-width", "border-right-width", "border-bottom-width", "border-left-width" } },
        .{ .short = "border-style", .longs = .{ "border-top-style", "border-right-style", "border-bottom-style", "border-left-style" } },
        .{ .short = "border-color", .longs = .{ "border-top-color", "border-right-color", "border-bottom-color", "border-left-color" } },
        .{ .short = "scroll-margin", .longs = .{ "scroll-margin-top", "scroll-margin-right", "scroll-margin-bottom", "scroll-margin-left" } },
        .{ .short = "scroll-padding", .longs = .{ "scroll-padding-top", "scroll-padding-right", "scroll-padding-bottom", "scroll-padding-left" } },
    };
    const pair_map = [_]struct { short: [*:0]const u8, longs: [2][*:0]const u8 }{
        .{ .short = "margin-inline", .longs = .{ "margin-inline-start", "margin-inline-end" } },
        .{ .short = "margin-block", .longs = .{ "margin-block-start", "margin-block-end" } },
        .{ .short = "padding-inline", .longs = .{ "padding-inline-start", "padding-inline-end" } },
        .{ .short = "padding-block", .longs = .{ "padding-block-start", "padding-block-end" } },
        .{ .short = "inset-inline", .longs = .{ "inset-inline-start", "inset-inline-end" } },
        .{ .short = "inset-block", .longs = .{ "inset-block-start", "inset-block-end" } },
        .{ .short = "overflow", .longs = .{ "overflow-x", "overflow-y" } },
        .{ .short = "gap", .longs = .{ "row-gap", "column-gap" } },
        .{ .short = "grid-gap", .longs = .{ "row-gap", "column-gap" } },
        .{ .short = "place-items", .longs = .{ "align-items", "justify-items" } },
        .{ .short = "place-content", .longs = .{ "align-content", "justify-content" } },
        .{ .short = "place-self", .longs = .{ "align-self", "justify-self" } },
        .{ .short = "overscroll-behavior", .longs = .{ "overscroll-behavior-x", "overscroll-behavior-y" } },
    };
    const css_wide = (value[0] == 'i' or value[0] == 'I' or value[0] == 'u' or value[0] == 'U' or value[0] == 'r' or value[0] == 'R') and (valueEq(value, "inherit") or valueEq(value, "initial") or valueEq(value, "unset") or valueEq(value, "revert") or valueEq(value, "revert-layer"));
    if (!containsVarFn(value)) {
        for (box_map) |entry| {
            if (c.strcmp(prop, entry.short) != 0) continue;
            if (css_wide) {
                for (entry.longs) |lp| cascadePush(cl, .{ .prop = lp, .value = value, .important = decl.important }, tier, a, b, cc, order, layer, scope_dist);
                return;
            }
            var parts: [4][192]u8 = undefined;
            const n = splitValues(value, &parts, 4);
            if (n == 0 or n > 4) break;
            const idx = [4]usize{ 0, if (n > 1) 1 else 0, if (n > 2) 2 else 0, if (n > 3) 3 else if (n > 1) 1 else 0 };
            for (0..4) |side| {
                const v = cascadeSynthValue(cl, partZ(&parts, idx[side])) orelse return;
                cascadePush(cl, .{ .prop = entry.longs[side], .value = v, .important = decl.important }, tier, a, b, cc, order, layer, scope_dist);
            }
            return;
        }
        for (pair_map) |entry| {
            if (c.strcmp(prop, entry.short) != 0) continue;
            if (css_wide) {
                for (entry.longs) |lp| cascadePush(cl, .{ .prop = lp, .value = value, .important = decl.important }, tier, a, b, cc, order, layer, scope_dist);
                return;
            }
            var parts: [2][192]u8 = undefined;
            const n = splitValues(value, &parts, 2);
            if (n == 0) break;
            for (0..2) |side| {
                const v = cascadeSynthValue(cl, partZ(&parts, if (side == 0 or n == 1) 0 else 1)) orelse return;
                cascadePush(cl, .{ .prop = entry.longs[side], .value = v, .important = decl.important }, tier, a, b, cc, order, layer, scope_dist);
            }
            return;
        }
        if (c.strcmp(prop, "flex-flow") == 0 and !css_wide) {
            var parts: [2][192]u8 = undefined;
            const n = splitValues(value, &parts, 2);
            for (0..n) |i| {
                const tok = partZ(&parts, i);
                const is_wrap = valueEq(tok, "wrap") or valueEq(tok, "nowrap") or valueEq(tok, "wrap-reverse");
                const v = cascadeSynthValue(cl, tok) orelse return;
                cascadePush(cl, .{ .prop = if (is_wrap) "flex-wrap" else "flex-direction", .value = v, .important = decl.important }, tier, a, b, cc, order, layer, scope_dist);
            }
            if (n > 0) return;
        }
    }
    cascadePush(cl, decl.*, tier, a, b, cc, order, layer, scope_dist);
}
fn cascadeAdd(cl: *CascadeList, decl: *const Decl, tier: i32, a: i32, b: i32, cc: i32, order: i32, layer: LayerKey) void {
    cascadeAddDist(cl, decl, tier, a, b, cc, order, layer, 1000000);
}

fn bucketAdd(idx: *RuleIndex, key: [*:0]const u8, rule_no: u32) void {
    const map = idx.map orelse return;
    var bucket: *RuleBucket = undefined;
    if (if_hash_get(map, key)) |raw| {
        bucket = @ptrCast(@alignCast(raw));
    } else {
        const raw = c.malloc(@sizeOf(RuleBucket)) orelse return;
        bucket = @ptrCast(@alignCast(raw));
        bucket.* = .{};
        if (if_hash_set(map, key, raw) != 0) {
            c.free(raw);
            return;
        }
    }
    if (bucket.len > 0) {
        const items0 = bucket.items orelse return;
        if (items0[bucket.len - 1] == rule_no) return;
    }
    if (bucket.len == bucket.cap) {
        const ncap = if (bucket.cap != 0) bucket.cap * 2 else 8;
        const raw = c.realloc(@ptrCast(bucket.items), ncap * @sizeOf(u32)) orelse return;
        bucket.items = @ptrCast(@alignCast(raw));
        bucket.cap = ncap;
    }
    const items = bucket.items orelse return;
    items[bucket.len] = rule_no;
    bucket.len += 1;
}
fn compoundKeyDepth(comp: *const Compound, buf: [*]u8, cap: usize, depth: usize) ?[*:0]const u8 {
    if (depth > 64) return null;
    const items = comp.items orelse return null;
    var class_name: ?[*:0]const u8 = null;
    var tag_name: ?[*:0]const u8 = null;
    var attr_name: ?[*:0]const u8 = null;
    var root_pseudo = false;
    for (0..comp.len) |i| {
        const it = &items[i];
        const name = it.name orelse continue;
        if (it.kind == 1) {
            _ = c.snprintf(@ptrCast(buf), cap, "#%s", name);
            return @ptrCast(buf);
        }
        if (it.kind == 2 and class_name == null) class_name = name;
        if (it.kind == 0 and c.strcmp(name, "*") != 0) tag_name = name;
        if (it.kind == 3 and attr_name == null) attr_name = name;
        if (it.kind == 4 and c.strcmp(name, "root") == 0) root_pseudo = true;
        if (it.kind == 4 and (c.strcmp(name, "where") == 0 or c.strcmp(name, "is") == 0 or c.strcmp(name, "matches") == 0)) {
            if (it.sub_sel_len == 1) {
                if (it.sub_sels) |sub_sels| {
                    const sub = &sub_sels[0];
                    if (sub.len > 0) {
                        if (sub.compounds) |sub_comps| {
                            if (compoundKeyDepth(&sub_comps[sub.len - 1], buf, cap, depth + 1)) |k| return k;
                        }
                    }
                }
            }
        }
    }
    if (class_name) |cn| {
        _ = c.snprintf(@ptrCast(buf), cap, ".%s", cn);
        return @ptrCast(buf);
    }
    if (tag_name) |tn| return tn;
    if (root_pseudo) return "html";
    if (attr_name) |an| {
        _ = c.snprintf(@ptrCast(buf), cap, "@%s", an);
        return @ptrCast(buf);
    }
    return null;
}
fn selectorKey(sel: *const Selector, buf: [*]u8, cap: usize) [*:0]const u8 {
    const comps = sel.compounds orelse return "*";
    if (sel.len == 0) return "*";
    return compoundKeyDepth(&comps[sel.len - 1], buf, cap, 0) orelse "*";
}
fn ruleIndexBuild(sheet: *Stylesheet) ?*RuleIndex {
    const raw = c.malloc(@sizeOf(RuleIndex)) orelse return null;
    const idx: *RuleIndex = @ptrCast(@alignCast(raw));
    idx.* = .{};
    idx.sheet = sheet;
    idx.map = if_hash_new(1024);
    if (idx.map == null) {
        c.free(raw);
        return null;
    }
    if (sheet.len > 0) {
        const sraw = c.malloc(sheet.len * @sizeOf(i32)) orelse {
            if_hash_destroy(idx.map);
            c.free(raw);
            return null;
        };
        idx.stamps = @ptrCast(@alignCast(sraw));
        _ = c.memset(sraw, 0, sheet.len * @sizeOf(i32));
    }
    const rules = sheet.rules orelse return idx;
    var buf: [512]u8 = undefined;
    for (0..sheet.len) |i| {
        const rule = &rules[i];
        const sels = rule.sels orelse {
            bucketAdd(idx, "*", @intCast(i));
            continue;
        };
        if (rule.nsel == 0) {
            bucketAdd(idx, "*", @intCast(i));
            continue;
        }
        for (0..rule.nsel) |j| {
            const key = selectorKey(&sels[j], &buf, buf.len);
            bucketAdd(idx, key, @intCast(i));
        }
    }
    return idx;
}
fn bucketFreeCb(key: [*:0]const u8, value: ?*anyopaque, ud: ?*anyopaque) callconv(.c) void {
    _ = key;
    _ = ud;
    const raw = value orelse return;
    const bucket: *RuleBucket = @ptrCast(@alignCast(raw));
    c.free(@ptrCast(bucket.items));
    c.free(raw);
}
fn ruleIndexFree(idx: ?*RuleIndex) void {
    const ix = idx orelse return;
    if (ix.map) |map| {
        if_hash_foreach(map, bucketFreeCb, null);
        if_hash_destroy(map);
    }
    c.free(@ptrCast(ix.stamps));
    c.free(@ptrCast(ix));
}
fn selectorPseudo(sel: *const Selector) c_int {
    if (sel.len == 0) return 0;
    const comps = sel.compounds orelse return 0;
    const last = &comps[sel.len - 1];
    const items = last.items orelse return 0;
    for (0..last.len) |i| {
        if (items[i].kind != 5) continue;
        const name = items[i].name orelse return -1;
        const names = [_][*:0]const u8{ "before", "after", "marker", "placeholder", "selection", "backdrop", "first-line", "first-letter", "file-selector-button", "target-text" };
        for (names, 0..) |nm, idx| {
            if (c.strcmp(name, nm) == 0) return @intCast(idx + 1);
        }
        return -1;
    }
    return 0;
}
fn shadowScopeIdOf(host: *const Node) i32 {
    const v = @intFromPtr(host);
    const mixed = (v >> 4) ^ (v >> 20) ^ (v >> 36);
    return @intCast((mixed & 0x3fffffff) | 1);
}
fn nodeShadowScope(node: *const Node) i32 {
    var cur: ?*const Node = node;
    var depth: usize = 0;
    while (cur) |n| : (cur = n.parent) {
        depth += 1;
        if (depth > 512) return 0;
        if (n.type == 11) {
            if (if_dom_shadow_host(n)) |host| return shadowScopeIdOf(host);
        }
        if (n != node and (tagEq(n, "iframe") or tagEq(n, "frame"))) {
            return shadowScopeIdOf(n);
        }
    }
    return 0;
}
fn selectorShadowKind(sel: *const Selector) c_int {
    const comps = sel.compounds orelse return 0;
    for (0..sel.len) |ci| {
        const items = comps[ci].items orelse continue;
        for (0..comps[ci].len) |i| {
            if (items[i].kind != 4) continue;
            const name = items[i].name orelse continue;
            if (c.strcmp(name, "host") == 0 or c.strcmp(name, "host-context") == 0) return 1;
            if (c.strcmp(name, "slotted") == 0) return 2;
            if (c.strcmp(name, "part") == 0) return 3;
        }
    }
    return 0;
}
fn collectRule(ctx: *ComputeCtx, rule: *const Rule, node: *Node, origin: i32, targets: *[11]*CascadeList) void {
    if (!mediaMatches(ctx, rule)) return;
    const node_scope: i32 = if (origin == 1) nodeShadowScope(node) else 0;
    var scope_dist: i32 = 1000000;
    var best_a = [11]i32{ -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1 };
    var best_b = [11]i32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    var best_c = [11]i32{ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    if (rule.sels) |sels| {
        for (0..rule.nsel) |j| {
            const sel = &sels[j];
            const pseudo = selectorPseudo(sel);
            if (pseudo < 0) continue;
            if (origin == 1) {
                const sel_kind = selectorShadowKind(sel);
                if (rule.shadow_id == 0) {
                    if (sel_kind == 1 or sel_kind == 2) continue;
                    if (node_scope != 0 and sel_kind != 3) continue;
                } else if (sel_kind == 1) {
                    if (shadowScopeIdOf(node) != rule.shadow_id) continue;
                } else if (sel_kind == 2) {
                    const parent = node.parent orelse continue;
                    if (shadowScopeIdOf(parent) != rule.shadow_id) continue;
                } else if (node_scope != rule.shadow_id) continue;
            }
            const t: usize = @intCast(pseudo);
            if (sel.len != 0 and selectorMatchesAt(node, sel, sel.len - 1)) {
                if (sel.spec_a > best_a[t] or (sel.spec_a == best_a[t] and (sel.spec_b > best_b[t] or (sel.spec_b == best_b[t] and sel.spec_c > best_c[t])))) {
                    best_a[t] = sel.spec_a;
                    best_b[t] = sel.spec_b;
                    best_c[t] = sel.spec_c;
                }
            }
        }
    }
    var any_match = false;
    for (0..11) |t| if (best_a[t] >= 0) {
        any_match = true;
    };
    if (!any_match) return;
    if (!containerMatches(ctx, rule, node)) return;
    if (!scopeMatches(rule, node, &scope_dist)) return;
    for (0..11) |t| {
        if (best_a[t] < 0) continue;
        if (rule.decls) |decls| {
            for (0..rule.ndecl) |d| {
                const tier: i32 = if (decls[d].important) (if (origin == 0) @as(i32, 5) else @as(i32, 3)) else origin;
                var layer = LayerKey{};
                if (origin == 1) {
                    layer = rule.layer;
                }
                cascadeAddDist(targets[t], &decls[d], tier, best_a[t], best_b[t], best_c[t], rule.order, layer, scope_dist);
            }
        }
    }
}
fn collectBucket(ctx: *ComputeCtx, idx: *RuleIndex, key: [*:0]const u8, node: *Node, origin: i32, targets: *[11]*CascadeList) void {
    const map = idx.map orelse return;
    const raw = if_hash_get(map, key) orelse return;
    const bucket: *RuleBucket = @ptrCast(@alignCast(raw));
    const items = bucket.items orelse return;
    const sheet = idx.sheet orelse return;
    const rules = sheet.rules orelse return;
    const stamps = idx.stamps orelse return;
    for (0..bucket.len) |i| {
        const rule_no = items[i];
        if (stamps[rule_no] == idx.stamp) continue;
        stamps[rule_no] = idx.stamp;
        collectRule(ctx, &rules[rule_no], node, origin, targets);
    }
}
fn collectFromSheet(ctx: *ComputeCtx, sheet: ?*Stylesheet, node: *Node, origin: i32, targets: *[11]*CascadeList) void {
    const sh = sheet orelse return;
    const rules = sh.rules orelse return;
    if (sh.cached_index) |idx| {
        if (idx.sheet == sh) {
            idx.stamp += 1;
            if (idx.stamp == 2000000000) {
                if (idx.stamps) |stamps| _ = c.memset(@ptrCast(stamps), 0, sh.len * @sizeOf(i32));
                idx.stamp = 1;
            }
            var buf: [512]u8 = undefined;
            collectBucket(ctx, idx, "*", node, origin, targets);
            if (node.tag) |tag| collectBucket(ctx, idx, tag, node, origin, targets);
            if (if_dom_get_attr(node, "id")) |id| {
                _ = c.snprintf(@ptrCast(&buf), buf.len, "#%s", id);
                collectBucket(ctx, idx, @ptrCast(&buf), node, origin, targets);
            }
            if (if_dom_get_attr(node, "class")) |cls| {
                var p: [*]const u8 = cls;
                while (p[0] != 0) {
                    while (p[0] != 0 and isSpace(p[0])) p += 1;
                    if (p[0] == 0) break;
                    const start = p;
                    while (p[0] != 0 and !isSpace(p[0])) p += 1;
                    const n = @intFromPtr(p) - @intFromPtr(start);
                    if (n > 0 and n + 2 < buf.len) {
                        buf[0] = '.';
                        _ = c.memcpy(@ptrCast(&buf[1]), start, n);
                        buf[n + 1] = 0;
                        collectBucket(ctx, idx, @ptrCast(&buf), node, origin, targets);
                    }
                }
            }
            if (node.attrs) |attrs| {
                for (0..node.attr_len) |ai| {
                    const aname = attrs[ai].name orelse continue;
                    if (c.strlen(aname) + 2 < buf.len) {
                        _ = c.snprintf(@ptrCast(&buf), buf.len, "@%s", aname);
                        collectBucket(ctx, idx, @ptrCast(&buf), node, origin, targets);
                    }
                }
            }
            return;
        }
    }
    for (0..sh.len) |i| collectRule(ctx, &rules[i], node, origin, targets);
}
const non_inherited_extras = [_][*:0]const u8{ "\x01anchor-name", "\x01animation", "\x01animation-composition", "\x01animation-delay", "\x01animation-direction", "\x01animation-duration", "\x01animation-fill-mode", "\x01animation-iteration-count", "\x01animation-name", "\x01animation-play-state", "\x01animation-range", "\x01animation-range-end", "\x01animation-range-start", "\x01animation-timeline", "\x01animation-timing-function", "\x01appearance", "\x01aspect-ratio", "\x01backdrop-filter", "\x01background-attachment", "\x01background-blend-mode", "\x01background-clip", "\x01background-origin", "\x01background-position", "\x01background-position-x", "\x01background-position-y", "\x01background-repeat", "\x01background-size", "\x01bg-gradient", "\x01bg-images", "\x01bg-layers", "\x01border-bottom-color", "\x01border-bottom-left-radius", "\x01border-bottom-right-radius", "\x01border-bottom-style", "\x01border-end-end-radius", "\x01border-end-start-radius", "\x01border-left-color", "\x01border-left-style", "\x01border-right-color", "\x01border-right-style", "\x01border-start-end-radius", "\x01border-start-start-radius", "\x01border-top-color", "\x01border-top-left-radius", "\x01border-top-right-radius", "\x01border-top-style", "\x01border-width-spec", "\x01box-shadow", "\x01break-after", "\x01break-before", "\x01break-inside", "\x01clear", "\x01clear-physical", "\x01clip-path", "\x01column-count", "\x01column-fill", "\x01column-rule", "\x01column-span", "\x01column-width", "\x01columns", "\x01contain", "\x01contain-intrinsic-height", "\x01contain-intrinsic-size", "\x01contain-intrinsic-width", "\x01container-name", "\x01container-type", "\x01content", "\x01content-visibility", "\x01counter-increment", "\x01counter-reset", "\x01counter-set", "\x01display-kw", "\x01field-sizing", "\x01filter", "\x01float", "\x01float-physical", "\x01gap-col-pct", "\x01gap-row-pct", "\x01gap-spec", "\x01grid-auto-columns", "\x01grid-auto-flow", "\x01grid-auto-rows", "\x01grid-column-end", "\x01grid-column-start", "\x01grid-row-end", "\x01grid-row-start", "\x01height-sizing", "\x01inset-block", "\x01inset-inline", "\x01isolation", "\x01line-clamp", "\x01margin-inline", "\x01mask", "\x01mask-clip", "\x01mask-composite", "\x01mask-image", "\x01mask-mode", "\x01mask-origin", "\x01mask-position", "\x01mask-repeat", "\x01mask-size", "\x01max-height-sizing", "\x01max-width-sizing", "\x01min-height-sizing", "\x01min-width-sizing", "\x01mix-blend-mode", "\x01object-fit", "\x01object-position", "\x01offset-distance", "\x01offset-path", "\x01offset-rotate", "\x01order", "\x01outline", "\x01outline-color", "\x01outline-offset", "\x01outline-style", "\x01outline-width", "\x01overflow-anchor", "\x01overflow-clip-margin", "\x01overflow-x", "\x01overflow-y", "\x01overscroll-behavior", "\x01padding-inline", "\x01page-break-inside", "\x01perspective", "\x01perspective-origin", "\x01position-anchor", "\x01pseudo-after", "\x01pseudo-after-alt", "\x01pseudo-after-style", "\x01pseudo-backdrop-style", "\x01pseudo-before", "\x01pseudo-before-alt", "\x01pseudo-before-style", "\x01pseudo-file-selector-button-style", "\x01pseudo-first-letter-style", "\x01pseudo-first-line-style", "\x01pseudo-marker", "\x01pseudo-marker-alt", "\x01pseudo-marker-style", "\x01pseudo-placeholder-style", "\x01pseudo-selection-style", "\x01pseudo-target-text-style", "\x01resize", "\x01rotate", "\x01scale", "\x01scroll-margin", "\x01scroll-padding", "\x01scroll-snap-align", "\x01scroll-snap-type", "\x01shape-outside", "\x01table-layout", "\x01text-decoration", "\x01text-decoration-color", "\x01text-decoration-line", "\x01text-decoration-style", "\x01text-decoration-thickness", "\x01text-overflow", "\x01text-underline-offset", "\x01touch-action", "\x01transform", "\x01transform-origin", "\x01transform-style", "\x01transition", "\x01transition-behavior", "\x01transition-delay", "\x01transition-duration", "\x01transition-property", "\x01transition-timing-function", "\x01translate", "\x01vertical-align", "\x01view-transition-name", "\x01width-sizing", "\x01will-change", "\x01z-index", "\x01zoom", "\x02animation-order", "\x02transition-order" };
fn isNonInheritedExtra(key: [*:0]const u8) bool {
    if (key[0] != 1 and key[0] != 2) return false;
    var lo: usize = 0;
    var hi: usize = non_inherited_extras.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const cmp = c.strcmp(key, non_inherited_extras[mid]);
        if (cmp == 0) return true;
        if (cmp < 0) hi = mid else lo = mid + 1;
    }
    return false;
}
const CopyCustomCtx = struct { doc: *abi.Document, dst: *abi.Hash, skip_non_inherited: bool = false, skip_if_same: bool = false, src: ?*const abi.Hash = null };
fn copyCustomCb(key: [*:0]const u8, value: ?*anyopaque, ud: ?*anyopaque) callconv(.c) void {
    const raw_ctx = ud orelse return;
    const raw_val = value orelse return;
    const ctx: *CopyCustomCtx = @ptrCast(@alignCast(raw_ctx));
    if (raw_val == propsStale()) return;
    if (staleEntry(ctx.src, key)) |i| {
        if (g_stale_ctx.?.stale_vals[i] != null) return;
    }
    if (ctx.skip_non_inherited and isNonInheritedExtra(key)) return;
    if (ctx.skip_if_same) {
        if (propsGet(ctx.dst, key)) |existing| {
            if (existing == raw_val) return;
            if (c.strcmp(@ptrCast(existing), @ptrCast(raw_val)) == 0) return;
        }
    }
    staleClear(ctx.dst, key);
    _ = if_hash_set_refkey(ctx.dst, key, raw_val);
}
fn cloneSkipInheritedCb(key: [*:0]const u8, value: ?*anyopaque, ud: ?*anyopaque) callconv(.c) bool {
    _ = ud;
    const raw_val = value orelse return true;
    if (raw_val == propsStale()) return true;
    return isNonInheritedExtra(key);
}
fn cloneSkipStaleCb(key: [*:0]const u8, value: ?*anyopaque, ud: ?*anyopaque) callconv(.c) bool {
    _ = key;
    _ = ud;
    const raw_val = value orelse return true;
    return raw_val == propsStale();
}
fn contentAltText(value: [*:0]const u8, out: *abi.Buf) bool {
    var p: [*]const u8 = value;
    var depth: i32 = 0;
    while (p[0] != 0) {
        if (p[0] == '"' or p[0] == '\'') {
            const q = p[0];
            p += 1;
            while (p[0] != 0 and p[0] != q) {
                if (p[0] == '\\' and p[1] != 0) p += 1;
                p += 1;
            }
            if (p[0] == q) p += 1;
            continue;
        }
        if (p[0] == '(') depth += 1 else if (p[0] == ')') {
            if (depth > 0) depth -= 1;
        } else if (p[0] == '/' and depth == 0) {
            p += 1;
            while (p[0] != 0 and isSpace(p[0])) p += 1;
            if (p[0] != '"' and p[0] != '\'') return false;
            const q = p[0];
            p += 1;
            var any = false;
            while (p[0] != 0 and p[0] != q) {
                any = true;
                if (p[0] == '\\' and p[1] != 0) {
                    p += 1;
                    if (isXdigit(p[0])) {
                        var cp: u32 = 0;
                        var digits: usize = 0;
                        while (digits < 6 and isXdigit(p[0])) : (digits += 1) {
                            cp = cp * 16 + (if (isDigit(p[0])) @as(u32, p[0] - '0') else @as(u32, lowerCh(p[0]) - 'a' + 10));
                            p += 1;
                        }
                        if (p[0] == ' ' or p[0] == '\t') p += 1;
                        if (cp == 0 or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
                        var enc: [4]u8 = undefined;
                        const n = std.unicode.utf8Encode(@intCast(cp), &enc) catch 0;
                        for (enc[0..n]) |ch| _ = if_buf_append_char(out, ch);
                    } else {
                        if (p[0] != '\n') _ = if_buf_append_char(out, p[0]);
                        p += 1;
                    }
                } else {
                    _ = if_buf_append_char(out, p[0]);
                    p += 1;
                }
            }
            return any;
        }
        p += 1;
    }
    return false;
}
fn pseudoContentText(ctx: *ComputeCtx, node: *Node, value: [*:0]const u8, out: *abi.Buf) bool {
    var p: [*]const u8 = value;
    var any = false;
    while (p[0] != 0) {
        while (p[0] != 0 and isSpace(p[0])) p += 1;
        if (p[0] == 0) break;
        if (p[0] == '"' or p[0] == '\'') {
            const q = p[0];
            p += 1;
            any = true;
            while (p[0] != 0 and p[0] != q) {
                if (p[0] == '\\' and p[1] != 0) {
                    p += 1;
                    if (isXdigit(p[0])) {
                        var cp: u32 = 0;
                        var digits: usize = 0;
                        while (digits < 6 and isXdigit(p[0])) : (digits += 1) {
                            cp = cp * 16 + (if (isDigit(p[0])) @as(u32, p[0] - '0') else @as(u32, lowerCh(p[0]) - 'a' + 10));
                            p += 1;
                        }
                        if (p[0] == ' ' or p[0] == '\t') p += 1;
                        if (cp == 0 or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) cp = 0xFFFD;
                        var enc: [4]u8 = undefined;
                        var n: usize = 0;
                        if (cp < 0x80) {
                            enc[0] = @intCast(cp);
                            n = 1;
                        } else if (cp < 0x800) {
                            enc[0] = @intCast(0xC0 | (cp >> 6));
                            enc[1] = @intCast(0x80 | (cp & 0x3F));
                            n = 2;
                        } else if (cp < 0x10000) {
                            enc[0] = @intCast(0xE0 | (cp >> 12));
                            enc[1] = @intCast(0x80 | ((cp >> 6) & 0x3F));
                            enc[2] = @intCast(0x80 | (cp & 0x3F));
                            n = 3;
                        } else {
                            enc[0] = @intCast(0xF0 | (cp >> 18));
                            enc[1] = @intCast(0x80 | ((cp >> 12) & 0x3F));
                            enc[2] = @intCast(0x80 | ((cp >> 6) & 0x3F));
                            enc[3] = @intCast(0x80 | (cp & 0x3F));
                            n = 4;
                        }
                        for (0..n) |i| _ = if_buf_append_char(out, enc[i]);
                    } else {
                        if (p[0] != '\n') _ = if_buf_append_char(out, p[0]);
                        p += 1;
                    }
                } else {
                    _ = if_buf_append_char(out, p[0]);
                    p += 1;
                }
            }
            if (p[0] == q) p += 1;
            continue;
        }
        const start = p;
        while (p[0] != 0 and !isSpace(p[0]) and p[0] != '(') p += 1;
        const word_len = @intFromPtr(p) - @intFromPtr(start);
        var word: [64]u8 = undefined;
        const wn = @min(word_len, word.len - 1);
        _ = c.memcpy(&word, start, wn);
        word[wn] = 0;
        lowerInplace(@ptrCast(&word));
        if (word_len > 0 and start[0] == '/') break;
        if (p[0] == '(') {
            p += 1;
            const arg_start = p;
            var depth: i32 = 1;
            while (p[0] != 0 and depth != 0) {
                if (p[0] == '(') depth += 1 else if (p[0] == ')') {
                    depth -= 1;
                    if (depth == 0) break;
                }
                p += 1;
            }
            const arg_len = @intFromPtr(p) - @intFromPtr(arg_start);
            if (p[0] == ')') p += 1;
            if (c.strcmp(@ptrCast(&word), "attr") == 0) {
                any = true;
                var name_buf: [128]u8 = undefined;
                var a: usize = 0;
                var b = arg_len;
                while (a < b and isSpace(arg_start[a])) a += 1;
                while (b > a and isSpace(arg_start[b - 1])) b -= 1;
                var e = a;
                while (e < b and arg_start[e] != ',' and !isSpace(arg_start[e])) e += 1;
                const nn = @min(e - a, name_buf.len - 1);
                _ = c.memcpy(&name_buf, arg_start + a, nn);
                name_buf[nn] = 0;
                lowerInplace(@ptrCast(&name_buf));
                if (if_dom_get_attr(node, @ptrCast(&name_buf))) |attr_value| {
                    var i: usize = 0;
                    while (attr_value[i] != 0) : (i += 1) _ = if_buf_append_char(out, attr_value[i]);
                }
            } else if (c.strcmp(@ptrCast(&word), "url") == 0) {
                any = true;
            } else if (c.strcmp(@ptrCast(&word), "counter") == 0 or c.strcmp(@ptrCast(&word), "counters") == 0) {
                any = true;
                g_counter_anchor_present = true;
            }
            continue;
        }
        if (c.strcmp(@ptrCast(&word), "none") == 0 or c.strcmp(@ptrCast(&word), "normal") == 0) return false;
        if (c.strcmp(@ptrCast(&word), "open-quote") == 0) {
            any = true;
            _ = if_buf_append_char(out, '"');
        } else if (c.strcmp(@ptrCast(&word), "close-quote") == 0) {
            any = true;
            _ = if_buf_append_char(out, '"');
        } else if (c.strcmp(@ptrCast(&word), "no-open-quote") == 0 or c.strcmp(@ptrCast(&word), "no-close-quote") == 0) {
            any = true;
        }
    }
    _ = ctx;
    return any;
}

fn originGroup(tier: i32) i32 {
    if (tier == 0 or tier == 5) return 0;
    return 1;
}
fn propCovers(a: [*:0]const u8, b: [*:0]const u8) bool {
    if (c.strcmp(a, b) == 0) return true;
    if (c.strcmp(a, "all") == 0) {
        return c.strncmp(b, "--", 2) != 0 and c.strcmp(b, "direction") != 0 and c.strcmp(b, "unicode-bidi") != 0;
    }
    const Map = struct { short: [*:0]const u8, longs: []const [*:0]const u8 };
    const maps = [_]Map{
        .{ .short = "font", .longs = &.{ "font-size", "font-weight", "font-family", "font-style", "font-stretch", "font-variant", "font-variant-ligatures", "font-variant-caps", "font-variant-numeric", "font-kerning", "line-height", "font-feature-settings", "font-variation-settings" } },
        .{ .short = "background", .longs = &.{ "background-color", "background-image", "background-position", "background-size", "background-repeat", "background-clip", "background-origin", "background-attachment" } },
        .{ .short = "border", .longs = &.{ "border-width", "border-style", "border-color", "border-top", "border-right", "border-bottom", "border-left", "border-top-width", "border-right-width", "border-bottom-width", "border-left-width", "border-top-style", "border-right-style", "border-bottom-style", "border-left-style", "border-top-color", "border-right-color", "border-bottom-color", "border-left-color" } },
        .{ .short = "border-top", .longs = &.{ "border-top-width", "border-top-style", "border-top-color" } },
        .{ .short = "border-right", .longs = &.{ "border-right-width", "border-right-style", "border-right-color" } },
        .{ .short = "border-bottom", .longs = &.{ "border-bottom-width", "border-bottom-style", "border-bottom-color" } },
        .{ .short = "border-left", .longs = &.{ "border-left-width", "border-left-style", "border-left-color" } },
        .{ .short = "border-inline", .longs = &.{ "border-left", "border-right", "border-inline-start", "border-inline-end", "border-left-width", "border-right-width", "border-left-style", "border-right-style", "border-left-color", "border-right-color" } },
        .{ .short = "border-block", .longs = &.{ "border-top", "border-bottom", "border-block-start", "border-block-end", "border-top-width", "border-bottom-width", "border-top-style", "border-bottom-style", "border-top-color", "border-bottom-color" } },
        .{ .short = "border-radius", .longs = &.{ "border-top-left-radius", "border-top-right-radius", "border-bottom-right-radius", "border-bottom-left-radius" } },
        .{ .short = "flex", .longs = &.{ "flex-grow", "flex-shrink", "flex-basis" } },
        .{ .short = "flex-flow", .longs = &.{ "flex-direction", "flex-wrap" } },
        .{ .short = "grid", .longs = &.{ "grid-template", "grid-template-columns", "grid-template-rows", "grid-template-areas", "grid-auto-flow", "grid-auto-columns", "grid-auto-rows" } },
        .{ .short = "grid-template", .longs = &.{ "grid-template-columns", "grid-template-rows", "grid-template-areas" } },
        .{ .short = "grid-column", .longs = &.{ "grid-column-start", "grid-column-end" } },
        .{ .short = "grid-row", .longs = &.{ "grid-row-start", "grid-row-end" } },
        .{ .short = "grid-area", .longs = &.{ "grid-column", "grid-row", "grid-column-start", "grid-column-end", "grid-row-start", "grid-row-end" } },
        .{ .short = "transition", .longs = &.{ "transition-property", "transition-duration", "transition-delay", "transition-timing-function", "transition-behavior" } },
        .{ .short = "animation", .longs = &.{ "animation-name", "animation-duration", "animation-delay", "animation-timing-function", "animation-iteration-count", "animation-direction", "animation-fill-mode", "animation-play-state", "animation-timeline", "animation-range", "animation-range-start", "animation-range-end", "animation-composition" } },
        .{ .short = "mask", .longs = &.{ "mask-image", "mask-size", "mask-position", "mask-repeat", "mask-mode", "mask-composite", "mask-origin", "mask-clip" } },
        .{ .short = "outline", .longs = &.{ "outline-width", "outline-style", "outline-color" } },
        .{ .short = "text-decoration", .longs = &.{ "text-decoration-line", "text-decoration-style", "text-decoration-color", "text-decoration-thickness" } },
        .{ .short = "columns", .longs = &.{ "column-width", "column-count" } },
        .{ .short = "column-rule", .longs = &.{ "column-rule-width", "column-rule-style", "column-rule-color" } },
        .{ .short = "list-style", .longs = &.{ "list-style-type", "list-style-position", "list-style-image" } },
        .{ .short = "margin-inline", .longs = &.{ "margin-left", "margin-right", "margin-inline-start", "margin-inline-end" } },
        .{ .short = "margin-block", .longs = &.{ "margin-top", "margin-bottom", "margin-block-start", "margin-block-end" } },
        .{ .short = "padding-inline", .longs = &.{ "padding-left", "padding-right", "padding-inline-start", "padding-inline-end" } },
        .{ .short = "padding-block", .longs = &.{ "padding-top", "padding-bottom", "padding-block-start", "padding-block-end" } },
        .{ .short = "inset-inline", .longs = &.{ "left", "right", "inset-inline-start", "inset-inline-end" } },
        .{ .short = "inset-block", .longs = &.{ "top", "bottom", "inset-block-start", "inset-block-end" } },
        .{ .short = "margin-inline-start", .longs = &.{ "margin-left", "margin-right" } },
        .{ .short = "margin-inline-end", .longs = &.{ "margin-left", "margin-right" } },
        .{ .short = "padding-inline-start", .longs = &.{ "padding-left", "padding-right" } },
        .{ .short = "padding-inline-end", .longs = &.{ "padding-left", "padding-right" } },
        .{ .short = "inset-inline-start", .longs = &.{ "left", "right" } },
        .{ .short = "inset-inline-end", .longs = &.{ "left", "right" } },
        .{ .short = "scroll-timeline", .longs = &.{ "scroll-timeline-name", "scroll-timeline-axis" } },
        .{ .short = "view-timeline", .longs = &.{ "view-timeline-name", "view-timeline-axis", "view-timeline-inset" } },
        .{ .short = "animation-range", .longs = &.{ "animation-range-start", "animation-range-end" } },
        .{ .short = "container", .longs = &.{ "container-name", "container-type" } },
        .{ .short = "overflow", .longs = &.{ "overflow-x", "overflow-y", "overflow-inline", "overflow-block" } },
        .{ .short = "gap", .longs = &.{ "row-gap", "column-gap" } },
        .{ .short = "place-items", .longs = &.{ "align-items", "justify-items" } },
        .{ .short = "place-content", .longs = &.{ "align-content", "justify-content" } },
        .{ .short = "place-self", .longs = &.{ "align-self", "justify-self" } },
        .{ .short = "margin", .longs = &.{ "margin-top", "margin-right", "margin-bottom", "margin-left", "margin-inline", "margin-block", "margin-inline-start", "margin-inline-end", "margin-block-start", "margin-block-end" } },
        .{ .short = "padding", .longs = &.{ "padding-top", "padding-right", "padding-bottom", "padding-left", "padding-inline", "padding-block", "padding-inline-start", "padding-inline-end", "padding-block-start", "padding-block-end" } },
        .{ .short = "inset", .longs = &.{ "top", "right", "bottom", "left", "inset-inline", "inset-block", "inset-inline-start", "inset-inline-end", "inset-block-start", "inset-block-end" } },
        .{ .short = "border-width", .longs = &.{ "border-top-width", "border-right-width", "border-bottom-width", "border-left-width", "border-inline-width", "border-block-width" } },
        .{ .short = "border-style", .longs = &.{ "border-top-style", "border-right-style", "border-bottom-style", "border-left-style", "border-inline-style", "border-block-style" } },
        .{ .short = "border-color", .longs = &.{ "border-top-color", "border-right-color", "border-bottom-color", "border-left-color", "border-inline-color", "border-block-color" } },
        .{ .short = "scroll-margin", .longs = &.{ "scroll-margin-top", "scroll-margin-right", "scroll-margin-bottom", "scroll-margin-left", "scroll-margin-inline", "scroll-margin-block", "scroll-margin-inline-start", "scroll-margin-inline-end", "scroll-margin-block-start", "scroll-margin-block-end" } },
        .{ .short = "scroll-padding", .longs = &.{ "scroll-padding-top", "scroll-padding-right", "scroll-padding-bottom", "scroll-padding-left", "scroll-padding-inline", "scroll-padding-block", "scroll-padding-inline-start", "scroll-padding-inline-end", "scroll-padding-block-start", "scroll-padding-block-end" } },
        .{ .short = "grid-gap", .longs = &.{ "row-gap", "column-gap", "grid-row-gap", "grid-column-gap" } },
        .{ .short = "overscroll-behavior", .longs = &.{ "overscroll-behavior-x", "overscroll-behavior-y", "overscroll-behavior-inline", "overscroll-behavior-block" } },
        .{ .short = "border-inline-width", .longs = &.{ "border-left-width", "border-right-width", "border-inline-start-width", "border-inline-end-width" } },
        .{ .short = "border-block-width", .longs = &.{ "border-top-width", "border-bottom-width", "border-block-start-width", "border-block-end-width" } },
        .{ .short = "border-inline-style", .longs = &.{ "border-left-style", "border-right-style", "border-inline-start-style", "border-inline-end-style" } },
        .{ .short = "border-block-style", .longs = &.{ "border-top-style", "border-bottom-style", "border-block-start-style", "border-block-end-style" } },
        .{ .short = "border-inline-color", .longs = &.{ "border-left-color", "border-right-color", "border-inline-start-color", "border-inline-end-color" } },
        .{ .short = "border-block-color", .longs = &.{ "border-top-color", "border-bottom-color", "border-block-start-color", "border-block-end-color" } },
        .{ .short = "margin-block-start", .longs = &.{ "margin-top", "margin-bottom" } },
        .{ .short = "margin-block-end", .longs = &.{ "margin-top", "margin-bottom" } },
        .{ .short = "padding-block-start", .longs = &.{ "padding-top", "padding-bottom" } },
        .{ .short = "padding-block-end", .longs = &.{ "padding-top", "padding-bottom" } },
        .{ .short = "inset-block-start", .longs = &.{ "top", "bottom" } },
        .{ .short = "inset-block-end", .longs = &.{ "top", "bottom" } },
    };
    for (maps) |m| {
        if (c.strcmp(a, m.short) == 0) {
            for (m.longs) |lp| if (c.strcmp(b, lp) == 0) return true;
            return false;
        }
    }
    return false;
}
fn propOverlaps(a: [*:0]const u8, b: [*:0]const u8) bool {
    return propCovers(a, b) or propCovers(b, a);
}
fn cascadeSuppressed(items: [*]CascadeItem, len: usize, scratch: [*]bool) ?[*]bool {
    if (len == 0) return null;
    const suppressed: [*]bool = if (len <= 256) scratch else @ptrCast(c.calloc(len, @sizeOf(bool)) orelse return null);
    for (0..len) |i| suppressed[i] = false;
    var changed = true;
    var guard: usize = 0;
    while (changed and guard < 16) : (guard += 1) {
        changed = false;
        for (0..len) |i| {
            if (suppressed[i]) continue;
            const d = items[i].decl;
            const prop = d.prop orelse continue;
            const value = d.value orelse continue;
            const is_revert = valueEq(value, "revert");
            const is_revert_layer = valueEq(value, "revert-layer");
            if (!is_revert and !is_revert_layer) continue;
            var later_wins = false;
            for (i + 1..len) |j| {
                if (suppressed[j]) continue;
                const jp = items[j].decl.prop orelse continue;
                if (propCovers(jp, prop)) later_wins = true;
            }
            if (later_wins) continue;
            suppressed[i] = true;
            changed = true;
            for (0..i) |j| {
                if (suppressed[j]) continue;
                const jp = items[j].decl.prop orelse continue;
                if (!propOverlaps(jp, prop)) continue;
                const same_group = if (is_revert)
                    originGroup(items[j].tier) == originGroup(items[i].tier)
                else
                    (items[j].tier == items[i].tier and items[j].layer.depth == items[i].layer.depth and items[j].layer.seq == items[i].layer.seq) or
                        (items[i].tier == 2 and items[j].tier == 1 and items[j].layer.depth == 0) or
                        (items[i].tier == 4 and items[j].tier == 3 and items[j].layer.depth == 0);
                if (!same_group) continue;
                if (propCovers(prop, jp)) {
                    suppressed[j] = true;
                } else {
                    var already = false;
                    for (0..items[j].nskip) |k| {
                        if (items[j].skip[k] != null and c.strcmp(items[j].skip[k].?, prop) == 0) already = true;
                    }
                    if (!already and items[j].nskip < items[j].skip.len) {
                        items[j].skip[items[j].nskip] = prop;
                        items[j].nskip += 1;
                    }
                }
            }
        }
    }
    return suppressed;
}
fn restoreSkippedField(ctx: *ComputeCtx, st: *Style, snap: *const Style, prop: [*:0]const u8, snap_extra: ?[*:0]const u8) void {
    if (c.strcmp(prop, "font-size") == 0) st.font_size = snap.font_size else if (c.strcmp(prop, "line-height") == 0) st.line_height = snap.line_height else if (c.strcmp(prop, "font-weight") == 0) st.font_weight = snap.font_weight else if (c.strcmp(prop, "color") == 0) st.color = snap.color else if (c.strcmp(prop, "background-color") == 0) {
        st.background_color = snap.background_color;
        st.has_background = snap.has_background;
    } else if (c.strcmp(prop, "background-image") == 0) st.bg_image = snap.bg_image else if (c.strcmp(prop, "width") == 0 or c.strcmp(prop, "inline-size") == 0) st.width = snap.width else if (c.strcmp(prop, "height") == 0 or c.strcmp(prop, "block-size") == 0) st.height = snap.height else if (c.strcmp(prop, "opacity") == 0) st.opacity = snap.opacity else if (c.strcmp(prop, "display") == 0) st.display = snap.display else if (c.strcmp(prop, "position") == 0) st.position = snap.position else if (c.strcmp(prop, "top") == 0) st.top = snap.top else if (c.strcmp(prop, "right") == 0) st.right = snap.right else if (c.strcmp(prop, "bottom") == 0) st.bottom = snap.bottom else if (c.strcmp(prop, "left") == 0) st.left = snap.left else if (c.strcmp(prop, "flex-grow") == 0) st.flex_grow = snap.flex_grow else if (c.strcmp(prop, "flex-shrink") == 0) st.flex_shrink = snap.flex_shrink else if (c.strcmp(prop, "flex-basis") == 0) st.flex_basis = snap.flex_basis else if (c.strcmp(prop, "flex-direction") == 0) st.flex_direction = snap.flex_direction else if (c.strcmp(prop, "flex-wrap") == 0) st.flex_wrap = snap.flex_wrap else if (c.strcmp(prop, "order") == 0) st.order = snap.order else if (c.strcmp(prop, "z-index") == 0) st.z_index = snap.z_index else if (c.strcmp(prop, "visibility") == 0) st.visibility_hidden = snap.visibility_hidden else if (c.strcmp(prop, "text-align") == 0) st.text_align = snap.text_align else if (c.strcmp(prop, "gap") == 0 or c.strcmp(prop, "column-gap") == 0) st.gap = snap.gap else if (c.strcmp(prop, "row-gap") == 0) st.gap_row = snap.gap_row else if (c.strncmp(prop, "margin-", 7) == 0) {
        const side = sideIndex(prop + 7);
        if (side >= 0) st.margin[@intCast(side)] = snap.margin[@intCast(side)];
    } else if (c.strncmp(prop, "padding-", 8) == 0) {
        const side = sideIndex(prop + 8);
        if (side >= 0) st.padding[@intCast(side)] = snap.padding[@intCast(side)];
    } else if (c.strncmp(prop, "border-", 7) == 0 and containsStr(prop, "-width")) {
        st.border_width = snap.border_width;
    } else if (c.strncmp(prop, "border-", 7) == 0 and containsStr(prop, "-color")) {
        st.border_color = snap.border_color;
    }
    var keybuf: [96]u8 = undefined;
    _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", prop);
    if (snap_extra) |v| {
        storeExtra(ctx, st, @ptrCast(&keybuf), v);
    } else {
        removeExtra(st, @ptrCast(&keybuf));
    }
    if (c.strcmp(prop, "background-color") == 0 or c.strcmp(prop, "background-image") == 0) {
        if (getExtra(snap, "\x01bg-gradient")) |v| storeExtra(ctx, st, "\x01bg-gradient", v);
    }
}
fn applyWithSkip(ctx: *ComputeCtx, st: *Style, item: *const CascadeItem, prop: [*:0]const u8, value: [*:0]const u8, parent: ?*const Style) void {
    if (item.nskip == 0) {
        applyDeclaration(ctx, st, prop, value, parent);
        return;
    }
    const snap = st.*;
    var snap_extras: [4]?[*:0]const u8 = @splat(null);
    var snap_range_start: [4]?[*:0]const u8 = @splat(null);
    var snap_range_end: [4]?[*:0]const u8 = @splat(null);
    for (0..item.nskip) |k| {
        const sp = item.skip[k] orelse continue;
        var keybuf: [96]u8 = undefined;
        _ = c.snprintf(&keybuf, keybuf.len, "\x01%s", sp);
        snap_extras[k] = getExtra(st, @ptrCast(&keybuf));
        if (c.strcmp(sp, "animation-range") == 0) {
            snap_range_start[k] = getExtra(st, "\x01animation-range-start");
            snap_range_end[k] = getExtra(st, "\x01animation-range-end");
        }
    }
    applyDeclaration(ctx, st, prop, value, parent);
    for (0..item.nskip) |k| {
        const sp = item.skip[k] orelse continue;
        restoreSkippedField(ctx, st, &snap, sp, snap_extras[k]);
        if (c.strcmp(sp, "animation-range") == 0) {
            if (snap_range_start[k]) |v| storeExtra(ctx, st, "\x01animation-range-start", v) else removeExtra(st, "\x01animation-range-start");
            if (snap_range_end[k]) |v| storeExtra(ctx, st, "\x01animation-range-end", v) else removeExtra(st, "\x01animation-range-end");
        }
        if (isAnimFamilyProp(sp)) {
            animOrderNote(ctx, st, "\x02animation-order", sp);
        } else if (c.strcmp(sp, "transition") == 0 or c.strncmp(sp, "transition-", 11) == 0) {
            animOrderNote(ctx, st, "\x02transition-order", sp);
        }
    }
}
fn applyPseudo(ctx: *ComputeCtx, node: *Node, st: *Style, cl: *CascadeList, which: [*:0]const u8) void {
    if (cl.len == 0) return;
    const items = cl.items orelse return;
    cascadeSort(items, cl.len);
    var pst = st.*;
    pst.custom_props = if (st.custom_props) |h| if_hash_clone_filtered(h, cloneSkipStaleCb, null) else if_hash_new(16);
    defer if (pst.custom_props) |h| if_hash_destroy(h);
    pst.has_background = false;
    pst.background_color = 0;
    pst.display = 1;
    removeExtra(&pst, "\x01display-kw");
    var content_value: ?[*:0]const u8 = null;
    var suppressed_scratch: [256]bool = undefined;
    const suppressed = cascadeSuppressed(items, cl.len, &suppressed_scratch);
    defer if (suppressed != null and suppressed.? != @as([*]bool, &suppressed_scratch)) c.free(@ptrCast(suppressed));
    for (0..cl.len) |i| {
        if (suppressed != null and suppressed.?[i]) continue;
        const d = items[i].decl;
        const prop = d.prop orelse continue;
        const value = d.value orelse continue;
        if (c.strncmp(prop, "--", 2) == 0) {
            if (pst.custom_props != null) {
                propsSetInterned(ctx, pst.custom_props, prop, value);
            }
            continue;
        }
        if (c.strcmp(prop, "content") == 0) {
            content_value = value;
            continue;
        }
        if (containsStr(value, "var(") or containsStr(value, "VAR(")) {
            var b: abi.Buf = undefined;
            if_buf_init(&b);
            if (resolveVars(value, pst.custom_props, &b, 0)) {
                applyWithSkip(ctx, &pst, &items[i], prop, if_buf_cstr(&b) orelse "", st);
            }
            if_buf_free(&b);
        } else {
            applyWithSkip(ctx, &pst, &items[i], prop, value, st);
        }
    }
    flushBorderSpec(ctx);
    if (pst.display == 4 and (c.strcmp(which, "before") == 0 or c.strcmp(which, "after") == 0)) {
        var clear_buf: [96]u8 = undefined;
        for ([_][*:0]const u8{ "", "-style", "-raw", "-alt", "-counter-reset", "-counter-increment", "-counter-set" }) |suffix| {
            _ = c.snprintf(&clear_buf, clear_buf.len, "\x01pseudo-%s%s", which, suffix);
            removeExtra(st, @ptrCast(&clear_buf));
        }
        return;
    }
    var content_key_buf: [96]u8 = undefined;
    var style_key_buf: [96]u8 = undefined;
    _ = c.snprintf(&content_key_buf, content_key_buf.len, "\x01pseudo-%s", which);
    _ = c.snprintf(&style_key_buf, style_key_buf.len, "\x01pseudo-%s-style", which);
    const content_key: [*:0]const u8 = @ptrCast(&content_key_buf);
    const style_key: [*:0]const u8 = @ptrCast(&style_key_buf);
    if (content_value) |raw_content_in| {
        var resolved_buf: abi.Buf = undefined;
        var have_resolved = false;
        var raw_content = raw_content_in;
        if (containsStr(raw_content_in, "var(") or containsStr(raw_content_in, "VAR(")) {
            if_buf_init(&resolved_buf);
            have_resolved = true;
            if (resolveVars(raw_content_in, pst.custom_props, &resolved_buf, 0)) {
                raw_content = if_buf_cstr(&resolved_buf) orelse raw_content_in;
            }
        }
        defer if (have_resolved) if_buf_free(&resolved_buf);
        var text: abi.Buf = undefined;
        if_buf_init(&text);
        defer if_buf_free(&text);
        if (pseudoContentText(ctx, node, raw_content, &text)) {
            storeExtra(ctx, st, content_key, if_buf_cstr(&text) orelse "");
        } else {
            removeExtra(st, content_key);
        }
        var raw_key_buf: [96]u8 = undefined;
        _ = c.snprintf(&raw_key_buf, raw_key_buf.len, "\x01pseudo-%s-raw", which);
        if (containsStr(raw_content, "counter(") or containsStr(raw_content, "counters(") or containsStr(raw_content, "url(") or containsStr(raw_content, "gradient(")) {
            storeExtra(ctx, st, @ptrCast(&raw_key_buf), raw_content);
        } else {
            removeExtra(st, @ptrCast(&raw_key_buf));
        }
        var alt_key_buf: [96]u8 = undefined;
        _ = c.snprintf(&alt_key_buf, alt_key_buf.len, "\x01pseudo-%s-alt", which);
        var alt_buf: abi.Buf = undefined;
        if_buf_init(&alt_buf);
        if (contentAltText(raw_content, &alt_buf)) {
            storeExtra(ctx, st, @ptrCast(&alt_key_buf), if_buf_cstr(&alt_buf) orelse "");
        } else {
            removeExtra(st, @ptrCast(&alt_key_buf));
        }
        if_buf_free(&alt_buf);
    } else {
        removeExtra(st, content_key);
        var raw_key_buf: [96]u8 = undefined;
        _ = c.snprintf(&raw_key_buf, raw_key_buf.len, "\x01pseudo-%s-raw", which);
        removeExtra(st, @ptrCast(&raw_key_buf));
        var alt_key_buf: [96]u8 = undefined;
        _ = c.snprintf(&alt_key_buf, alt_key_buf.len, "\x01pseudo-%s-alt", which);
        removeExtra(st, @ptrCast(&alt_key_buf));
    }
    for ([_][*:0]const u8{ "counter-reset", "counter-increment", "counter-set" }) |op| {
        var src_key_buf: [96]u8 = undefined;
        _ = c.snprintf(&src_key_buf, src_key_buf.len, "\x01%s", op);
        var dst_key_buf: [96]u8 = undefined;
        _ = c.snprintf(&dst_key_buf, dst_key_buf.len, "\x01pseudo-%s-%s", which, op);
        if (getExtra(&pst, @ptrCast(&src_key_buf))) |op_value| {
            storeExtra(ctx, st, @ptrCast(&dst_key_buf), op_value);
        } else {
            removeExtra(st, @ptrCast(&dst_key_buf));
        }
    }
    var style_buf: [512]u8 = undefined;
    const width_px: f32 = if (pst.width.unit == 1 and pst.width.value > 0 and pst.width.value < 10000000) pst.width.value else 0;
    const height_px: f32 = if (pst.height.unit == 1 and pst.height.value > 0 and pst.height.value < 10000000) pst.height.value else 0;
    const font_px: f32 = if (pst.font_size > 0 and pst.font_size < 100000) pst.font_size else 16;
    const opacity_v: f32 = if (pst.opacity > 0) @min(pst.opacity, 1) else 0;
    const radius_v: f32 = if (pst.border_radius > 0 and pst.border_radius < 10000000) pst.border_radius else 0;
    var border_px: [4]f32 = .{ 0, 0, 0, 0 };
    for (0..4) |bi| {
        if (pst.border_width[bi] > 0 and pst.border_width[bi] < 100000) border_px[bi] = pst.border_width[bi];
    }
    var pad_px: [4]f32 = .{ 0, 0, 0, 0 };
    var pad_pct: [4]f32 = .{ 0, 0, 0, 0 };
    for (0..4) |pi| {
        const pv = lengthToPx(ctx, pst.padding[pi], pst.font_size, 0);
        if (pv > 0 and pv < 100000) pad_px[pi] = pv;
        const pp: f32 = if (pst.padding[pi].unit == 2) pst.padding[pi].value else if (pst.padding[pi].unit == 8) pst.padding[pi].percent else 0;
        if (pp > 0 and pp < 10000) pad_pct[pi] = pp;
    }
    const width_pct: f32 = if (pst.width.unit == 2 and pst.width.value > 0 and pst.width.value < 10000) pst.width.value else if (pst.width.unit == 8 and pst.width.percent > 0 and pst.width.percent < 10000) pst.width.percent else 0;
    const height_pct: f32 = if (pst.height.unit == 2 and pst.height.value > 0 and pst.height.value < 10000) pst.height.value else if (pst.height.unit == 8 and pst.height.percent > 0 and pst.height.percent < 10000) pst.height.percent else 0;
    _ = c.snprintf(&style_buf, style_buf.len, "%u,%.2f,%d,%d,%u,%d,%.2f,%.2f,%d,%.2f,%d,%.2f,%d,%.2f,%d,%.2f,%d,%.3f,%.2f,%d,%d,%.2f,%.2f,%.2f,%.2f,%u,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f", pst.color, @as(f64, font_px), pst.font_weight, pst.display, pst.background_color, @as(c_int, if (pst.has_background) 1 else 0), @as(f64, width_px), @as(f64, height_px), pst.position, @as(f64, pst.top.value), pst.top.unit, @as(f64, pst.right.value), pst.right.unit, @as(f64, pst.bottom.value), pst.bottom.unit, @as(f64, pst.left.value), pst.left.unit, @as(f64, opacity_v), @as(f64, radius_v), @as(c_int, if (pst.visibility_hidden) 1 else 0), @as(c_int, if (pst.height.unit == 1) 1 else 0), @as(f64, border_px[0]), @as(f64, border_px[1]), @as(f64, border_px[2]), @as(f64, border_px[3]), pst.border_color, @as(f64, pad_px[0]), @as(f64, pad_px[1]), @as(f64, pad_px[2]), @as(f64, pad_px[3]), @as(f64, pad_pct[0]), @as(f64, pad_pct[1]), @as(f64, pad_pct[2]), @as(f64, pad_pct[3]), @as(f64, width_pct), @as(f64, height_pct));
    storeExtra(ctx, st, style_key, @ptrCast(&style_buf));
    flushBorderSpec(ctx);
}

// ---- node-level style diff (section 87) ----
extern fn if_hash_stamp(h: ?*const abi.Hash) u64;
const DiffEntry = struct { node: ?*Node = null, node_id: u32 = 0, fp: u64 = 0, style: ?*anyopaque = null, sub_fp: u64 = 0, sub_pass: u64 = 0, dark: bool = false, dark_valid: bool = false };
var g_diff_table: ?[*]DiffEntry = null;
var g_diff_cap: usize = 0;
var g_diff_len: usize = 0;
var g_diff_pass: u64 = 0;
var g_diff_clock: usize = 0;
var g_css_node_reuses: u64 = 0;
var g_css_node_computes: u64 = 0;
var g_css_compute_gen: u64 = 1;
export fn if_css_env_generation() callconv(.c) u64 { return g_css_env_gen; }
export fn if_css_compute_generation() callconv(.c) u64 { return g_css_compute_gen; }
fn fpMix(h: u64, v: u64) u64 {
    var x = h ^ (v +% 0x9e3779b97f4a7c15);
    x *%= 0x100000001b3;
    x ^= x >> 29;
    return x;
}
fn fpStr(h0: u64, s: ?[*:0]const u8) u64 {
    var h = h0;
    const p = s orelse return fpMix(h, 0x6e756c6c);
    const len = c.strlen(p);
    var i: usize = 0;
    while (i + 8 <= len) : (i += 8) {
        var word: u64 = 0;
        _ = c.memcpy(&word, p + i, 8);
        h = fpMix(h, word);
    }
    while (i < len) : (i += 1) {
        h ^= p[i];
        h *%= 1099511628211;
    }
    return fpMix(h, len);
}
// A creating call that grows the table frees the old table; never hold an entry across nodeFp/subFp/computeChildren.
fn diffEntry(node: *Node, create: bool) ?*DiffEntry {
    if (g_diff_table == null) {
        if (!create) return null;
        const raw = c.calloc(4096, @sizeOf(DiffEntry)) orelse return null;
        g_diff_table = @ptrCast(@alignCast(raw));
        g_diff_cap = 4096;
        g_diff_len = 0;
    }
    if (create and g_diff_len * 10 >= g_diff_cap * 7 and g_diff_cap < 262144) {
        const ncap = g_diff_cap * 2;
        const raw = c.calloc(ncap, @sizeOf(DiffEntry)) orelse return null;
        const nt: [*]DiffEntry = @ptrCast(@alignCast(raw));
        const old = g_diff_table.?;
        for (0..g_diff_cap) |i| {
            if (old[i].node == null) continue;
            var slot = (@intFromPtr(old[i].node) >> 4) & (ncap - 1);
            while (nt[slot].node != null) slot = (slot + 1) & (ncap - 1);
            nt[slot] = old[i];
        }
        c.free(@ptrCast(old));
        g_diff_table = nt;
        g_diff_cap = ncap;
    }
    const tab = g_diff_table.?;
    var slot = (@intFromPtr(node) >> 4) & (g_diff_cap - 1);
    var probes: usize = 0;
    const probe_limit: usize = @min(g_diff_cap, 1024);
    while (probes < probe_limit) : (probes += 1) {
        const e = &tab[slot];
        if (e.node == node) return e;
        if (e.node == null) {
            if (!create) return null;
            e.node = node;
            e.node_id = node.node_id;
            g_diff_len += 1;
            return e;
        }
        if (create and probes > 128 and e.sub_pass != g_diff_pass) {
            e.* = .{ .node = node, .node_id = node.node_id };
            return e;
        }
        slot = (slot + 1) & (g_diff_cap - 1);
    }
    if (create) {
        var tries: usize = 0;
        while (tries < 64) : (tries += 1) {
            g_diff_clock = (g_diff_clock + 1) & (g_diff_cap - 1);
            const e = &tab[g_diff_clock];
            if (e.node == null or e.sub_pass != g_diff_pass) {
                if (e.node == null) g_diff_len += 1;
                e.* = .{ .node = node, .node_id = node.node_id };
                return e;
            }
        }
    }
    return null;
}
fn ownFp(node: *Node) u64 {
    var h: u64 = 0xcbf29ce484222325;
    h = fpMix(h, @bitCast(@as(i64, node.type)));
    h = fpStr(h, node.tag);
    h = fpStr(h, node.text);
    h = fpMix(h, node.attr_len);
    if (node.attrs) |attrs| {
        var ai: usize = 0;
        while (ai < node.attr_len) : (ai += 1) {
            h = fpStr(h, attrs[ai].name);
            h = fpStr(h, attrs[ai].value);
        }
    }
    if (node.type == 1) {
        if (if_dom_control_value(node)) |cv| h = fpStr(h, cv);
    }
    return h;
}
fn subFp(node: *Node, depth: usize) u64 {
    _ = depth;
    if (diffEntry(node, false)) |e| {
        if (e.sub_pass == g_diff_pass and e.node_id == node.node_id and e.sub_fp != 0) return e.sub_fp;
    }
    const Frame = struct { node: *Node, child: ?*Node, h: u64, n: usize, stage: u8 };
    var cap: usize = 256;
    var len: usize = 0;
    const raw0 = c.malloc(cap * @sizeOf(Frame)) orelse return fpMix(ownFp(node), 0x00dd);
    var stack: [*]Frame = @ptrCast(@alignCast(raw0));
    defer c.free(@ptrCast(stack));
    stack[0] = .{ .node = node, .child = node.first_child, .h = ownFp(node), .n = 0, .stage = 0 };
    len = 1;
    var result: u64 = 1;
    while (len > 0) {
        const fr = &stack[len - 1];
        if (fr.stage == 0) {
            if (fr.child) |ch| {
                fr.child = ch.next_sibling;
                fr.n += 1;
                if (diffEntry(ch, false)) |e| {
                    if (e.sub_pass == g_diff_pass and e.node_id == ch.node_id and e.sub_fp != 0) {
                        fr.h = fpMix(fr.h, e.sub_fp);
                        continue;
                    }
                }
                if (len == cap) {
                    const ncap = cap * 2;
                    const raw = c.realloc(@ptrCast(stack), ncap * @sizeOf(Frame)) orelse return fpMix(ownFp(node), 0x00dd);
                    stack = @ptrCast(@alignCast(raw));
                    cap = ncap;
                }
                stack[len] = .{ .node = ch, .child = ch.first_child, .h = ownFp(ch), .n = 0, .stage = 0 };
                len += 1;
                continue;
            }
            fr.stage = 1;
            fr.h = fpMix(fr.h, fr.n);
            if (fr.node.type == 1) {
                if (if_dom_shadow_root_internal(fr.node)) |root| {
                    if (diffEntry(root, false)) |e| {
                        if (e.sub_pass == g_diff_pass and e.node_id == root.node_id and e.sub_fp != 0) {
                            fr.h = fpMix(fr.h, fpMix(e.sub_fp, 0x51ad));
                            fr.stage = 2;
                        }
                    }
                    if (fr.stage == 1) {
                        if (len == cap) {
                            const ncap = cap * 2;
                            const raw = c.realloc(@ptrCast(stack), ncap * @sizeOf(Frame)) orelse return fpMix(ownFp(node), 0x00dd);
                            stack = @ptrCast(@alignCast(raw));
                            cap = ncap;
                        }
                        stack[len] = .{ .node = root, .child = root.first_child, .h = ownFp(root), .n = 0, .stage = 0 };
                        len += 1;
                        stack[len - 2].stage = 3;
                        continue;
                    }
                } else fr.stage = 2;
            } else fr.stage = 2;
            continue;
        }
        var h = fr.h;
        if (h == 0) h = 1;
        const done_node = fr.node;
        const was_shadow_child = fr.stage == 3;
        _ = was_shadow_child;
        len -= 1;
        if (diffEntry(done_node, true)) |e| {
            e.sub_fp = h;
            e.sub_pass = g_diff_pass;
            e.node_id = done_node.node_id;
        }
        if (len == 0) {
            result = h;
            break;
        }
        const parent = &stack[len - 1];
        if (parent.stage == 3) {
            parent.h = fpMix(parent.h, fpMix(h, 0x51ad));
            parent.stage = 2;
        } else {
            parent.h = fpMix(parent.h, h);
        }
    }
    return result;
}
fn styleFp(st: *const Style) u64 {
    var copy: Style = undefined;
    _ = c.memset(@ptrCast(&copy), 0, @sizeOf(Style));
    copy = st.*;
    const custom = copy.custom_props;
    const bg = copy.bg_image;
    const gc = copy.grid_cols;
    const gr = copy.grid_rows;
    const ga = copy.grid_areas;
    const gcol = copy.grid_column;
    const grow = copy.grid_row;
    const garea = copy.grid_area;
    copy.custom_props = null;
    copy.bg_image = null;
    copy.grid_cols = null;
    copy.grid_rows = null;
    copy.grid_areas = null;
    copy.grid_column = null;
    copy.grid_row = null;
    copy.grid_area = null;
    const bytes: [*]const u8 = @ptrCast(&copy);
    var h: u64 = 0xcbf29ce484222325;
    var i: usize = 0;
    while (i < @sizeOf(Style)) : (i += 8) {
        var word: u64 = 0;
        _ = c.memcpy(&word, bytes + i, @min(8, @sizeOf(Style) - i));
        h = fpMix(h, word);
    }
    h = fpMix(h, if_hash_stamp(custom));
    h = fpStr(h, bg);
    h = fpStr(h, gc);
    h = fpStr(h, gr);
    h = fpStr(h, ga);
    h = fpStr(h, gcol);
    h = fpStr(h, grow);
    h = fpStr(h, garea);
    return h;
}
fn nodeFp(ctx: *ComputeCtx, node: *Node) u64 {
    return fpMix(fpMix(ctx.diff_key, ctx.context_fp), subFp(node, 0));
}
fn computeChildren(ctx: *ComputeCtx, ua: ?*Stylesheet, author: ?*Stylesheet, node: *Node, parent: ?*const Style) void {
    const saved = ctx.context_fp;
    const parent_style_fp: u64 = if (parent) |p| styleFp(p) else 0;
    const parent_own_fp: u64 = ownFp(node);
    const need_sib_ctx = ctx.sibling_prev or ctx.sibling_next or ctx.sibling_pos;
    var count: usize = 0;
    if (need_sib_ctx) {
        var scan = node.first_child;
        while (scan) |ch| : (scan = ch.next_sibling) count += 1;
    }
    var suffix: ?[*]u64 = null;
    defer c.free(@ptrCast(suffix));
    if (ctx.sibling_next and count > 0) {
        if (c.malloc((count + 1) * @sizeOf(u64))) |raw| {
            suffix = @ptrCast(@alignCast(raw));
            suffix.?[count] = 0x6e657874;
            var rev: ?*Node = null;
            var walk = node.first_child;
            var nodes_buf: ?[*]*Node = null;
            if (c.malloc(count * @sizeOf(*Node))) |nraw| {
                nodes_buf = @ptrCast(@alignCast(nraw));
                var ni: usize = 0;
                while (walk) |ch| : (walk = ch.next_sibling) {
                    nodes_buf.?[ni] = ch;
                    ni += 1;
                }
                var ri = count;
                while (ri > 0) {
                    ri -= 1;
                    suffix.?[ri] = fpMix(suffix.?[ri + 1], subFp(nodes_buf.?[ri], 0));
                }
                c.free(@ptrCast(nodes_buf));
            } else {
                suffix.?[0] = 0x6e657874;
                rev = node.first_child;
                while (rev) |ch| : (rev = ch.next_sibling) suffix.?[0] = fpMix(suffix.?[0], subFp(ch, 0));
                for (1..count + 1) |si| suffix.?[si] = suffix.?[0];
            }
        }
    }
    var sibling_seq: u64 = 0x736962736571;
    if (ctx.sibling_pos) {
        var scan2 = node.first_child;
        while (scan2) |ch| : (scan2 = ch.next_sibling) sibling_seq = fpMix(sibling_seq, if (ctx.sibling_pos_deep) subFp(ch, 0) else ownFp(ch));
    }
    var prev_chain: u64 = 0x70726576;
    var index: usize = 0;
    var child = node.first_child;
    while (child) |ch| : (child = ch.next_sibling) {
        const next_chain: u64 = if (suffix) |sfx| sfx[@min(index + 1, count)] else if (ctx.sibling_next) 0x6e657874 else 0;
        if (need_sib_ctx) {
            const pos_part: u64 = fpMix(if (ctx.sibling_pos) fpMix(fpMix(index, count), sibling_seq) else 0, if (ctx.sibling_next) next_chain else 0);
            const prev_part: u64 = if (ctx.sibling_prev) prev_chain else 0x70726576;
            ctx.context_fp = fpMix(fpMix(fpMix(fpMix(saved, parent_style_fp), parent_own_fp), prev_part), pos_part);
        } else {
            ctx.context_fp = fpMix(fpMix(saved, parent_style_fp), parent_own_fp);
        }
        computeNode(ctx, ua, author, ch, parent);
        if (ctx.sibling_prev) prev_chain = fpMix(prev_chain, subFp(ch, 0));
        index += 1;
    }
    if (node.type == 1) {
        if (if_dom_shadow_root_internal(node)) |root| {
            ctx.context_fp = fpMix(fpMix(fpMix(saved, parent_style_fp), parent_own_fp), 0x51ad0001);
            computeNode(ctx, ua, author, root, parent);
        }
    }
    ctx.context_fp = saved;
}
fn computeNode(ctx: *ComputeCtx, ua: ?*Stylesheet, author: ?*Stylesheet, node: *Node, parent: ?*const Style) void {
    if (node.type != 1) {
        computeChildren(ctx, ua, author, node, parent);
        return;
    }
    if (ctx.diff_key != 0 and node.computed != null and !g_deadline_hit) {
        const fp = nodeFp(ctx, node);
        if (diffEntry(node, false)) |e| {
            if (e.fp == fp and e.style == node.computed and e.node_id == node.node_id) {
                const st: *Style = @ptrCast(@alignCast(node.computed.?));
                g_css_node_reuses += 1;
                setCqFromNode(ctx, node);
                if (e.dark_valid) {
                    g_dark_scheme = e.dark;
                } else {
                    g_dark_scheme = false;
                    if (getExtra(st, "\x01color-scheme")) |scheme| g_dark_scheme = containsStr(scheme, "dark") and !containsStr(scheme, "light");
                }
                if (node.tag != null and c.strcmp(node.tag.?, "html") == 0) ctx.root_font = st.font_size;
                computeChildren(ctx, ua, author, node, st);
                return;
            }
        }
    }
    if (cssDeadlineExceeded() and node.computed != null) {
        const kept: *Style = @ptrCast(@alignCast(node.computed.?));
        computeChildren(ctx, ua, author, node, kept);
        return;
    }
    setCqFromNode(ctx, node);
    var st: *Style = undefined;
    var reused_props: ?*abi.Hash = null;
    if (node.computed) |raw_old| {
        st = @ptrCast(@alignCast(raw_old));
        reused_props = st.custom_props;
        _ = c.memset(@ptrCast(st), 0, @sizeOf(Style));
    } else {
        const raw = if_arena_alloc_zero(ctx.doc.arena, @sizeOf(Style), 8) orelse return;
        st = @ptrCast(@alignCast(raw));
    }
    st.display = 1;
    st.position = 0;
    st.width = .{ .value = 0, .unit = 0 };
    st.height = .{ .value = 0, .unit = 0 };
    st.top = .{ .value = 0, .unit = 0 };
    st.left = .{ .value = 0, .unit = 0 };
    st.right = .{ .value = 0, .unit = 0 };
    st.bottom = .{ .value = 0, .unit = 0 };
    for (0..4) |i| {
        st.margin[i] = .{ .value = 0, .unit = 1 };
        st.padding[i] = .{ .value = 0, .unit = 1 };
        st.border_width[i] = 0;
    }
    st.color = if (parent) |par| par.color else 0x000000FF;
    st.background_color = 0;
    st.has_background = false;
    st.border_color = st.color;
    st.font_size = if (parent) |par| par.font_size else 16.0;
    st.font_weight = if (parent) |par| par.font_weight else 400;
    st.text_align = if (parent) |par| par.text_align else 0;
    st.flex_direction = 0;
    st.justify_content = 3;
    st.align_items = 3;
    st.gap = 0;
    st.min_width = .{ .value = 0, .unit = 0 };
    st.max_width = .{ .value = 0, .unit = 0 };
    st.min_height = .{ .value = 0, .unit = 0 };
    st.max_height = .{ .value = 0, .unit = 0 };
    st.box_sizing = 0;
    st.flex_grow = 0;
    st.flex_shrink = 1;
    st.flex_basis = .{ .value = 0, .unit = 0 };
    st.flex_wrap = 0;
    st.order = 0;
    st.align_self = -1;
    st.align_content = 3;
    st.line_height = if (parent) |par| par.line_height else 0;
    st.white_space = if (parent) |par| par.white_space else 0;
    st.overflow_hidden = false;
    st.float_side = 0;
    st.clear_side = 0;
    st.aspect_ratio = 0;
    st.bg_image = null;
    st.bg_size = 0;
    st.grid_cols = null;
    st.grid_rows = null;
    st.grid_areas = null;
    st.grid_column = null;
    st.grid_row = null;
    st.grid_area = null;
    st.gap_row = 0;
    st.justify_items = 3;
    st.justify_self = -1;
    st.border_radius = 0;
    st.transform_dx = 0;
    st.transform_dy = 0;
    st.transform_scale = 1;
    st.opacity = 1.0;
    st.z_index = -2147483648;
    st.visibility_hidden = if (parent) |par| par.visibility_hidden else false;
    const deadline_now = cssDeadlineExceeded();
    if (deadline_now) {
        st.custom_props = reused_props;
    } else {
        if (reused_props) |old_props| if_hash_destroy(old_props);
        if (parent != null and parent.?.custom_props != null) {
            st.custom_props = if_hash_clone_filtered(parent.?.custom_props, cloneSkipInheritedCb, null);
        } else {
            st.custom_props = if_hash_new(16);
        }
    }
    node.computed = st;
    if (deadline_now) {
        propsSweep(ctx, st.custom_props);
        computeChildren(ctx, ua, author, node, st);
        return;
    }
    var cl = CascadeList{};
    var pseudo_lists: [10]CascadeList = @splat(.{});
    var targets: [11]*CascadeList = undefined;
    targets[0] = &cl;
    for (0..10) |pi| targets[pi + 1] = &pseudo_lists[pi];
    collectFromSheet(ctx, ua, node, 0, &targets);
    collectFromSheet(ctx, author, node, 1, &targets);
    var inline_decls: ?[*]Decl = null;
    var inline_len: usize = 0;
    if (if_dom_get_attr(node, "style")) |style_attr| {
        const clean = if (if_host_csp_style_attr_allows(style_attr) == 1) stripComments(style_attr, c.strlen(style_attr)) else null;
        if (clean) |cleanz| {
            _ = parseDeclarations(cleanz, &inline_decls, &inline_len);
            c.free(@ptrCast(cleanz));
        }
        if (inline_decls) |decls| {
            for (0..inline_len) |i| cascadeAdd(&cl, &decls[i], if (decls[i].important) 4 else 2, 0, 0, 0, @intCast(i), .{});
        }
    }
    var pres: [20]Decl = undefined;
    for (&pres) |*pd| pd.* = .{};
    var pres_len: usize = 0;
    const tag = node.tag orelse "";
    const is_replaced = c.strcmp(tag, "img") == 0 or c.strcmp(tag, "canvas") == 0 or c.strcmp(tag, "video") == 0 or c.strcmp(tag, "svg") == 0;
    const sized = is_replaced or c.strcmp(tag, "table") == 0 or c.strcmp(tag, "td") == 0 or c.strcmp(tag, "th") == 0 or c.strcmp(tag, "col") == 0 or c.strcmp(tag, "hr") == 0 or c.strcmp(tag, "iframe") == 0 or c.strcmp(tag, "input") == 0;
    if (if_dom_get_attr(node, "width")) |width_attr| {
        if (sized and pres_len < pres.len) {
            pres[pres_len] = .{ .prop = "width", .value = width_attr, .important = false };
            pres_len += 1;
        }
    }
    if (if_dom_get_attr(node, "height")) |height_attr| {
        if (sized and pres_len < pres.len) {
            pres[pres_len] = .{ .prop = "height", .value = height_attr, .important = false };
            pres_len += 1;
        }
    }
    if (if_dom_get_attr(node, "bgcolor")) |bg| {
        if (pres_len < pres.len) {
            var buf: [80]u8 = undefined;
            const needs_hash = bg[0] != '#' and bg[0] != 0 and ((bg[0] >= '0' and bg[0] <= '9') or (bg[0] >= 'a' and bg[0] <= 'f') or (bg[0] >= 'A' and bg[0] <= 'F'));
            const val: [*:0]const u8 = if (needs_hash) blk: {
                _ = c.snprintf(&buf, buf.len, "#%s", bg);
                break :blk if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse bg;
            } else bg;
            pres[pres_len] = .{ .prop = "background-color", .value = val, .important = false };
            pres_len += 1;
        }
    }
    if (if_dom_get_attr(node, "align")) |al| {
        if (pres_len < pres.len) {
            if (c.strcmp(tag, "caption") == 0 and (valueEq(al, "top") or valueEq(al, "bottom"))) {
                pres[pres_len] = .{ .prop = "caption-side", .value = al, .important = false };
            } else if ((c.strcmp(tag, "img") == 0 or c.strcmp(tag, "table") == 0) and (valueEq(al, "left") or valueEq(al, "right"))) {
                pres[pres_len] = .{ .prop = "float", .value = al, .important = false };
            } else if (valueEq(al, "center") and c.strcmp(tag, "table") == 0) {
                pres[pres_len] = .{ .prop = "margin-left", .value = "auto", .important = false };
                pres_len += 1;
                if (pres_len < pres.len) pres[pres_len] = .{ .prop = "margin-right", .value = "auto", .important = false };
            } else {
                pres[pres_len] = .{ .prop = "text-align", .value = al, .important = false };
            }
            pres_len += 1;
        }
    }
    if (if_dom_get_attr(node, "valign")) |va| {
        if (pres_len < pres.len) {
            pres[pres_len] = .{ .prop = "vertical-align", .value = va, .important = false };
            pres_len += 1;
        }
    }
    if (c.strcmp(tag, "body") == 0) {
        if (if_dom_get_attr(node, "text")) |tx| {
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "color", .value = tx, .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "td") == 0 or c.strcmp(tag, "th") == 0) {
        if (if_dom_get_attr(node, "nowrap") != null and pres_len < pres.len) {
            pres[pres_len] = .{ .prop = "white-space", .value = "nowrap", .important = false };
            pres_len += 1;
        }
        var anc = node.parent;
        while (anc) |an| : (anc = an.parent) {
            const atag = an.tag orelse continue;
            if (c.strcmp(atag, "table") != 0) continue;
            if (if_dom_get_attr(an, "cellpadding")) |cp| {
                if (pres_len < pres.len) {
                    var buf: [80]u8 = undefined;
                    const last = cp[c.strlen(cp) -| 1];
                    const val: [*:0]const u8 = if (last >= '0' and last <= '9') blk: {
                        _ = c.snprintf(&buf, buf.len, "%spx", cp);
                        break :blk if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse cp;
                    } else cp;
                    pres[pres_len] = .{ .prop = "padding", .value = val, .important = false };
                    pres_len += 1;
                }
            }
            break;
        }
    }
    if (c.strcmp(tag, "table") == 0) {
        if (if_dom_get_attr(node, "cellspacing")) |cs| {
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "border-spacing", .value = cs, .important = false };
                pres_len += 1;
            }
        }
        if (if_dom_get_attr(node, "border")) |bd| {
            if (pres_len < pres.len and bd[0] != '0') {
                var buf: [80]u8 = undefined;
                _ = c.snprintf(&buf, buf.len, "%spx solid", bd);
                pres[pres_len] = .{ .prop = "border", .value = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "1px solid", .important = false };
                pres_len += 1;
            }
        }
    }
    if (if_dom_get_attr(node, "dir")) |dir_attr| {
        if ((valueEq(dir_attr, "rtl") or valueEq(dir_attr, "ltr")) and pres_len < pres.len) {
            pres[pres_len] = .{ .prop = "direction", .value = dir_attr, .important = false };
            pres_len += 1;
        }
    }
    if (c.strcmp(tag, "font") == 0) {
        if (if_dom_get_attr(node, "color")) |fc| {
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "color", .value = fc, .important = false };
                pres_len += 1;
            }
        }
        if (if_dom_get_attr(node, "face")) |ff| {
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "font-family", .value = ff, .important = false };
                pres_len += 1;
            }
        }
        if (if_dom_get_attr(node, "size")) |fsz| {
            if (pres_len < pres.len) {
                var end: [*]u8 = @constCast(fsz);
                const num = c.strtol(fsz, &end, 10);
                if (end != fsz) {
                    var level: i64 = if (fsz[0] == '+' or fsz[0] == '-') 3 + num else num;
                    if (level < 1) level = 1;
                    if (level > 7) level = 7;
                    const sizes = [_][*:0]const u8{ "10px", "13px", "16px", "18px", "24px", "32px", "48px" };
                    pres[pres_len] = .{ .prop = "font-size", .value = sizes[@intCast(level - 1)], .important = false };
                    pres_len += 1;
                }
            }
        }
    }
    if (c.strcmp(tag, "center") == 0 and pres_len < pres.len) {
        pres[pres_len] = .{ .prop = "text-align", .value = "center", .important = false };
        pres_len += 1;
    }
    if (c.strcmp(tag, "br") == 0) {
        if (if_dom_get_attr(node, "clear")) |clr| {
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "clear", .value = if (valueEq(clr, "all")) "both" else clr, .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "img") == 0) {
        if (if_dom_get_attr(node, "hspace")) |hs| {
            var buf: [80]u8 = undefined;
            _ = c.snprintf(&buf, buf.len, "0 %spx", hs);
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "margin", .value = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "0", .important = false };
                pres_len += 1;
            }
        }
        if (if_dom_get_attr(node, "vspace")) |vs| {
            var buf: [80]u8 = undefined;
            _ = c.snprintf(&buf, buf.len, "%spx 0", vs);
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "margin", .value = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "0", .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "ul") == 0 or c.strcmp(tag, "ol") == 0 or c.strcmp(tag, "li") == 0) {
        if (if_dom_get_attr(node, "type")) |tp| {
            if (pres_len < pres.len) {
                const mapped: [*:0]const u8 = if (c.strcmp(tp, "1") == 0) "decimal" else if (c.strcmp(tp, "a") == 0) "lower-alpha" else if (c.strcmp(tp, "A") == 0) "upper-alpha" else if (c.strcmp(tp, "i") == 0) "lower-roman" else if (c.strcmp(tp, "I") == 0) "upper-roman" else tp;
                pres[pres_len] = .{ .prop = "list-style-type", .value = mapped, .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "hr") == 0) {
        if (if_dom_get_attr(node, "size")) |hs| {
            var buf: [80]u8 = undefined;
            _ = c.snprintf(&buf, buf.len, "%spx", hs);
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "height", .value = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "2px", .important = false };
                pres_len += 1;
            }
        }
        if (if_dom_get_attr(node, "color")) |hc| {
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "background-color", .value = hc, .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "body") == 0) {
        if (if_dom_get_attr(node, "marginwidth")) |mw| {
            var buf: [80]u8 = undefined;
            _ = c.snprintf(&buf, buf.len, "%spx", mw);
            const val = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "0";
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "margin-left", .value = val, .important = false };
                pres_len += 1;
            }
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "margin-right", .value = val, .important = false };
                pres_len += 1;
            }
        }
        if (if_dom_get_attr(node, "marginheight")) |mh| {
            var buf: [80]u8 = undefined;
            _ = c.snprintf(&buf, buf.len, "%spx", mh);
            const val = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "0";
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "margin-top", .value = val, .important = false };
                pres_len += 1;
            }
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "margin-bottom", .value = val, .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "img") == 0) {
        if (if_dom_get_attr(node, "border")) |bd| {
            var buf: [80]u8 = undefined;
            _ = c.snprintf(&buf, buf.len, "%spx solid", bd);
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "border", .value = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "0", .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "iframe") == 0) {
        if (if_dom_get_attr(node, "frameborder")) |fb| {
            if (c.strcmp(fb, "0") == 0 and pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "border", .value = "none", .important = false };
                pres_len += 1;
            }
        }
    }
    if (c.strcmp(tag, "hr") == 0) {
        if (if_dom_get_attr(node, "align")) |al| {
            if (valueEq(al, "center") or valueEq(al, "right") or valueEq(al, "left")) {
                if (pres_len < pres.len) {
                    pres[pres_len] = .{ .prop = "margin-left", .value = if (valueEq(al, "left")) "0" else "auto", .important = false };
                    pres_len += 1;
                }
                if (pres_len < pres.len) {
                    pres[pres_len] = .{ .prop = "margin-right", .value = if (valueEq(al, "right")) "0" else "auto", .important = false };
                    pres_len += 1;
                }
            }
        }
    }
    if (c.strcmp(tag, "body") == 0) {
        if (if_dom_get_attr(node, "background")) |bg| {
            var buf: [512]u8 = undefined;
            _ = c.snprintf(&buf, buf.len, "url(%s)", bg);
            if (pres_len < pres.len) {
                pres[pres_len] = .{ .prop = "background-image", .value = if_arena_strdup(ctx.doc.arena, @ptrCast(&buf)) orelse "none", .important = false };
                pres_len += 1;
            }
        }
    }
    var pres_layer = LayerKey{ .depth = 1, .seq = -2 };
    pres_layer.key[0] = -1;
    for (0..pres_len) |i| cascadeAdd(&cl, &pres[i], 1, 0, 0, 0, -1000 + @as(i32, @intCast(i)), pres_layer);
    if (cl.items) |items| {
        cascadeSort(items, cl.len);
        if (ctx.author_sheet) |sheet| {
            if (st.custom_props) |h| {
                for (0..sheet.nprop) |ri| {
                    const reg = &sheet.props.?[ri];
                    if (!reg.inherits) propsRemove(h, reg.name orelse continue);
                }
            }
        }
        var suppressed_scratch: [256]bool = undefined;
        const suppressed = cascadeSuppressed(items, cl.len, &suppressed_scratch);
        defer if (suppressed != null and suppressed.? != @as([*]bool, &suppressed_scratch)) c.free(@ptrCast(suppressed));
        var own_names: [256][*:0]const u8 = undefined;
        var own_values: [256][*:0]const u8 = undefined;
        var own_count: usize = 0;
        for (0..cl.len) |i| {
            if (suppressed != null and suppressed.?[i]) continue;
            const d = items[i].decl;
            const prop = d.prop orelse continue;
            if (c.strncmp(prop, "--", 2) == 0 and st.custom_props != null) {
                const val = d.value orelse "";
                var found: ?usize = null;
                for (0..own_count) |k| {
                    if (c.strcmp(own_names[k], prop) == 0) found = k;
                }
                if (found) |k| {
                    own_values[k] = val;
                } else if (own_count < 256) {
                    own_names[own_count] = prop;
                    own_values[own_count] = val;
                    own_count += 1;
                }
                propsSetInterned(ctx, st.custom_props, prop, val);
            }
        }
        if (st.custom_props) |h| {
            for (0..own_count) |k| {
                const val = own_values[k];
                if (valueEq(val, "inherit") or valueEq(val, "unset")) {
                    if (parent != null and parent.?.custom_props != null) {
                        if (propsGet(parent.?.custom_props, own_names[k])) |inherited_raw| {
                            propsSetIfChanged(h, own_names[k], inherited_raw);
                        } else {
                            propsRemove(h, own_names[k]);
                        }
                    } else {
                        propsRemove(h, own_names[k]);
                    }
                    continue;
                }
                if (valueEq(val, "initial")) {
                    propsRemove(h, own_names[k]);
                    continue;
                }
                var b: abi.Buf = undefined;
                if_buf_init(&b);
                if (resolveVars(val, h, &b, 0)) {
                    propsSetInterned(ctx, h, own_names[k], if_buf_cstr(&b) orelse "");
                } else {
                    propsRemove(h, own_names[k]);
                }
                if_buf_free(&b);
            }
            if (ctx.author_sheet) |sheet| {
                for (0..sheet.nprop) |ri| {
                    const reg = &sheet.props.?[ri];
                    if (reg.initial) |init_val| {
                        if (propsGet(h, reg.name orelse continue) == null) {
                            propsSetInterned(ctx, h, reg.name.?, init_val);
                        }
                    }
                }
            }
        }
        g_dark_scheme = false;
        for (0..cl.len) |i| {
            if (suppressed != null and suppressed.?[i]) continue;
            const d = items[i].decl;
            const prop = d.prop orelse continue;
            if (c.strcmp(prop, "color-scheme") == 0) {
                const v = d.value orelse "";
                g_dark_scheme = containsStr(v, "dark") and !containsStr(v, "light");
            }
        }
        if (!g_dark_scheme) {
            if (getExtra(st, "\x01color-scheme")) |scheme| {
                g_dark_scheme = containsStr(scheme, "dark") and !containsStr(scheme, "light");
            }
        }
        for (0..2) |pass| {
            for (0..cl.len) |i| {
                if (suppressed != null and suppressed.?[i]) continue;
                const d = items[i].decl;
                const prop = d.prop orelse continue;
                const value = d.value orelse continue;
                if (c.strncmp(prop, "--", 2) == 0) continue;
                const early = c.strcmp(prop, "font-size") == 0 or c.strcmp(prop, "font") == 0 or c.strcmp(prop, "color") == 0 or c.strcmp(prop, "direction") == 0 or c.strcmp(prop, "writing-mode") == 0;
                if (pass == 0 and !early) continue;
                if (containsStr(value, "var(") or containsStr(value, "VAR(")) {
                    var b: abi.Buf = undefined;
                    if_buf_init(&b);
                    if (resolveVars(value, st.custom_props, &b, 0)) {
                        applyWithSkip(ctx, st, &items[i], prop, if_buf_cstr(&b) orelse "", parent);
                    } else if (pass == 1) {
                        resetProp(ctx, st, prop, parent, isInheritedProp(prop));
                    }
                    if_buf_free(&b);
                } else {
                    applyWithSkip(ctx, st, &items[i], prop, value, parent);
                }
            }
        }
    }
    flushBorderSpec(ctx);
    const pseudo_names = [_][*:0]const u8{ "before", "after", "marker", "placeholder", "selection", "backdrop", "first-line", "first-letter", "file-selector-button", "target-text" };
    for (0..10) |pi| applyPseudo(ctx, node, st, &pseudo_lists[pi], pseudo_names[pi]);
    flushBorderSpec(ctx);
    if (node.tag != null and c.strcmp(node.tag.?, "html") == 0) ctx.root_font = st.font_size;
    cascadeListFree(&cl);
    for (0..10) |pi| cascadeListFree(&pseudo_lists[pi]);
    declsFree(inline_decls, inline_len);
    propsSweep(ctx, st.custom_props);
    if (ctx.diff_key != 0) {
        g_css_node_computes += 1;
        if (!g_deadline_hit) {
            const fp = nodeFp(ctx, node);
            if (diffEntry(node, true)) |e| {
                e.fp = fp;
                e.style = node.computed;
                e.node_id = node.node_id;
                e.dark = g_dark_scheme;
                e.dark_valid = true;
            }
        }
    }
    computeChildren(ctx, ua, author, node, st);
}
var g_compute_lock: u32 = 0;
var g_ua_sheet: ?*Stylesheet = null;
fn computeLock() void {
    while (@cmpxchgWeak(u32, &g_compute_lock, 0, 1, .acquire, .monotonic) != null) {}
}
fn computeUnlock() void {
    @atomicStore(u32, &g_compute_lock, 0, .release);
}

fn compoundFp(h0: u64, comp: *const Compound, depth: usize) u64 {
    var h = fpMix(h0, comp.len);
    if (depth > 32) return fpMix(h, 0xc0de);
    if (comp.items) |items| {
        for (0..comp.len) |i| {
            const it = &items[i];
            h = fpMix(h, @bitCast(@as(i64, it.kind)));
            h = fpStr(h, it.name);
            h = fpStr(h, it.value);
            h = fpMix(h, it.op);
            h = fpMix(h, @bitCast(@as(i64, it.nth_a)));
            h = fpMix(h, @bitCast(@as(i64, it.nth_b)));
            h = fpMix(h, if (it.ci) 1 else 0);
            h = fpMix(h, it.sub_len);
            h = fpMix(h, it.sub_sel_len);
            if (it.sub) |sub| h = compoundFp(h, sub, depth + 1);
            if (it.subs) |subs| for (0..it.sub_len) |j| { h = compoundFp(h, &subs[j], depth + 1); };
            if (it.sub_sels) |ss| for (0..it.sub_sel_len) |j| { h = selectorFp(h, &ss[j], depth + 1); };
        }
    }
    return h;
}
fn selectorFp(h0: u64, sel: *const Selector, depth: usize) u64 {
    var h = fpMix(h0, sel.len);
    h = fpMix(h, sel.lead_comb);
    h = fpMix(h, @bitCast(@as(i64, sel.spec_a)));
    h = fpMix(h, @bitCast(@as(i64, sel.spec_b)));
    h = fpMix(h, @bitCast(@as(i64, sel.spec_c)));
    if (sel.compounds) |comps| for (0..sel.len) |i| { h = compoundFp(h, &comps[i], depth); };
    if (sel.combinators) |cb| for (0..sel.len) |i| { h = fpMix(h, cb[i]); };
    return h;
}
fn sheetFp(sheet: ?*const Stylesheet) u64 {
    const sh_const = sheet orelse return 0x5eed0001;
    if (sh_const.fp_valid) return sh_const.cached_fp;
    const sh: *Stylesheet = @constCast(sh_const);
    var h: u64 = 0xcbf29ce484222325;
    h = fpMix(h, sh.len);
    h = fpMix(h, sh.nlayer);
    h = fpMix(h, sh.nprop);
    if (sh.layer_names) |names| for (0..sh.nlayer) |i| { h = fpStr(h, names[i]); };
    if (sh.props) |props| for (0..sh.nprop) |i| {
        h = fpStr(h, props[i].name);
        h = fpStr(h, props[i].initial);
        h = fpMix(h, if (props[i].inherits) 1 else 0);
    };
    if (sh.rules) |rules| for (0..sh.len) |ri| {
        const r = &rules[ri];
        h = fpMix(h, r.nsel);
        h = fpMix(h, r.ndecl);
        h = fpMix(h, r.nalt);
        h = fpMix(h, @bitCast(@as(i64, r.order)));
        h = fpMix(h, r.layer.depth);
        h = fpMix(h, @bitCast(@as(i64, r.layer.seq)));
        for (r.layer.key) |lk| h = fpMix(h, @bitCast(@as(i64, lk)));
        for (r.layer.extra) |lk| h = fpMix(h, @bitCast(@as(i64, lk)));
        h = fpStr(h, r.layer_path);
        h = fpMix(h, @bitCast(@as(i64, r.shadow_id)));
        h = fpMix(h, if (r.media_never) 1 else 0);
        h = fpMix(h, @as(u64, @bitCast(@as(f64, r.min_w))));
        h = fpMix(h, @as(u64, @bitCast(@as(f64, r.max_w))));
        h = fpMix(h, @as(u64, @bitCast(@as(f64, r.min_h))));
        h = fpMix(h, @as(u64, @bitCast(@as(f64, r.max_h))));
        h = fpStr(h, r.cont_queries);
        h = fpStr(h, r.scope_limit);
        h = fpStr(h, r.scope_root);
        if (r.alts) |alts| for (0..r.nalt) |ai| {
            const a = &alts[ai];
            h = fpMix(h, @as(u64, @bitCast(@as(f64, a.min_w))));
            h = fpMix(h, @as(u64, @bitCast(@as(f64, a.max_w))));
            h = fpMix(h, @as(u64, @bitCast(@as(f64, a.min_h))));
            h = fpMix(h, @as(u64, @bitCast(@as(f64, a.max_h))));
            h = fpMix(h, @as(u64, @bitCast(@as(f64, a.min_aspect))));
            h = fpMix(h, @as(u64, @bitCast(@as(f64, a.max_aspect))));
            h = fpMix(h, @bitCast(@as(i64, a.orientation)));
            h = fpMix(h, if (a.never) 1 else 0);
            h = fpMix(h, if (a.negate) 1 else 0);
        };
        if (r.sels) |sels| for (0..r.nsel) |si| { h = selectorFp(h, &sels[si], 0); };
        if (r.decls) |decls| for (0..r.ndecl) |di| {
            h = fpStr(h, decls[di].prop);
            h = fpStr(h, decls[di].value);
            h = fpMix(h, if (decls[di].important) 1 else 0);
        };
    };
    if (sh.reg_counter) |entries| for (0..sh.reg_counter_len) |i| {
        h = fpMix(h, entries[i].seq);
        h = fpStr(h, entries[i].name);
        h = fpStr(h, entries[i].text);
    };
    if (sh.reg_try) |entries| for (0..sh.reg_try_len) |i| {
        h = fpMix(h, entries[i].seq);
        h = fpStr(h, entries[i].name);
        h = fpStr(h, entries[i].text);
    };
    const fp = if (h == 0) 1 else h;
    sh.cached_fp = fp;
    sh.fp_valid = true;
    return fp;
}

fn containsCqUnit(v: [*:0]const u8) bool {
    const units = [_][]const u8{ "cqw", "cqh", "cqi", "cqb", "cqmin", "cqmax" };
    var i: usize = 0;
    while (v[i] != 0) : (i += 1) {
        if (i == 0) continue;
        const prev = v[i - 1];
        if (!((prev >= '0' and prev <= '9') or prev == '.')) continue;
        for (units) |u| {
            var ok = true;
            for (u, 0..) |ch, k| {
                var got = v[i + k];
                if (got >= 'A' and got <= 'Z') got += 32;
                if (got != ch) {
                    ok = false;
                    break;
                }
            }
            if (ok) return true;
        }
    }
    return false;
}
export fn if_css_sheet_container_dependent(sheet: ?*abi.Stylesheet) callconv(.c) bool {
    const raw = sheet orelse return true;
    const sh: *Stylesheet = @ptrCast(@alignCast(raw));
    if (sh.cont_dependent >= 0) return sh.cont_dependent == 1;
    var dep = false;
    var has_container_type = false;
    var has_var = false;
    if (sh.rules) |rules| {
        outer: for (0..sh.len) |ri| {
            if (rules[ri].cont_queries != null) {
                dep = true;
                break;
            }
            if (rules[ri].decls) |decls| {
                for (0..rules[ri].ndecl) |di| {
                    if (decls[di].prop) |pr| {
                        if (c.strcmp(pr, "container-type") == 0 or c.strcmp(pr, "\x01container-type") == 0 or c.strcmp(pr, "container") == 0 or c.strcmp(pr, "\x01container") == 0) has_container_type = true;
                    }
                    const v = decls[di].value orelse continue;
                    if (containsVarFn(v)) has_var = true;
                    if (containsCqUnit(v)) {
                        dep = true;
                        break :outer;
                    }
                }
            }
        }
    }
    if (has_container_type and has_var) dep = true;
    sh.cont_dependent = if (dep) 1 else 0;
    return dep;
}
const CssComputeKey = struct { doc: ?*abi.Document = null, root: ?*Node = null, sheet: ?*abi.Stylesheet = null, sheet_len: usize = 0, sheet_fp: u64 = 0, vw: f32 = 0, vh: f32 = 0, env_hash: u64 = 0, invalidation: u64 = 0, valid: bool = false, counter_anchor: bool = false };
const CounterAnchorMemo = struct { doc: ?*abi.Document = null, root: ?*Node = null, sheet: ?*abi.Stylesheet = null, sheet_fp: u64 = 0, invalidation: u64 = 0, present: bool = false, valid: bool = false };
var g_counter_anchor_memos: [8]CounterAnchorMemo = @splat(.{});
var g_counter_anchor_memo_pos: usize = 0;
fn counterAnchorMemoFind(d: *abi.Document, root: *Node, sheet: ?*abi.Stylesheet, sheet_fp: u64, inval: u64) ?bool {
    for (&g_counter_anchor_memos) |*m| {
        if (m.valid and m.doc == d and m.root == root and m.sheet == sheet and m.sheet_fp == sheet_fp and m.invalidation == inval) return m.present;
    }
    return null;
}
fn counterAnchorMemoStore(d: *abi.Document, root: *Node, sheet: ?*abi.Stylesheet, sheet_fp: u64, inval: u64, present: bool) void {
    for (&g_counter_anchor_memos) |*m| {
        if (m.valid and m.doc == d and m.root == root and m.sheet == sheet and m.sheet_fp == sheet_fp and m.invalidation == inval) {
            m.present = present;
            return;
        }
    }
    g_counter_anchor_memos[g_counter_anchor_memo_pos] = .{ .doc = d, .root = root, .sheet = sheet, .sheet_fp = sheet_fp, .invalidation = inval, .present = present, .valid = true };
    g_counter_anchor_memo_pos = (g_counter_anchor_memo_pos + 1) % g_counter_anchor_memos.len;
}
var g_css_compute_key: CssComputeKey = .{};
var g_css_compute_skips: u64 = 0;
export fn if_css_compute(doc: ?*abi.Document, sheet: ?*abi.Stylesheet, viewport_w_in: f32, viewport_h_in: f32) callconv(.c) c_int {
    const viewport_w: f32 = if (viewport_w_in >= 0 and viewport_w_in < 1.0e9) viewport_w_in else 0;
    const viewport_h: f32 = if (viewport_h_in >= 0 and viewport_h_in < 1.0e9) viewport_h_in else 0;
    const d = doc orelse return abi.ERR_INVALID;
    const root = d.root orelse return abi.ERR_INVALID;
    computeLock();
    defer computeUnlock();
    g_active_sheet = if (sheet) |sh| @intFromPtr(sh) else 0;
    const inval: u64 = if (layout_invalidation_counter_fn) |f| (if (@intFromPtr(f) != 0) f() else 0) else 0;
    const sheet_len: usize = if (sheet) |sh| @as(*Stylesheet, @ptrCast(@alignCast(sh))).len else 0;
    const sheet_fp: u64 = sheetFp(if (sheet) |sh| @as(*Stylesheet, @ptrCast(@alignCast(sh))) else null);
    const env_hash = envHashFor(viewport_w, viewport_h);
    if (g_css_compute_key.valid and root.computed != null and
        g_css_compute_key.doc == d and g_css_compute_key.root == root and g_css_compute_key.sheet == sheet and
        g_css_compute_key.sheet_len == sheet_len and g_css_compute_key.sheet_fp == sheet_fp and
        g_css_compute_key.vw == viewport_w and g_css_compute_key.vh == viewport_h and
        g_css_compute_key.env_hash == env_hash and
        g_css_compute_key.invalidation == inval)
    {
        g_css_compute_skips += 1;
        g_counter_anchor_present = g_css_compute_key.counter_anchor;
        g_viewport_w = viewport_w;
        g_viewport_h = viewport_h;
        return abi.OK;
    }
    g_counter_anchor_present = counterAnchorMemoFind(d, root, sheet, sheet_fp, inval) orelse false;
    if (sheet) |sh| {
        if (g_position_tries.entries) |es| for (es[0..g_position_tries.len]) |*e| {
            if (e.owner == @intFromPtr(sh)) g_counter_anchor_present = true;
        };
    }
    g_container_gen +%= 1;
    if (g_ua_sheet == null) {
        var ua: ?*abi.Stylesheet = null;
        if (if_css_parse(d.arena, ua_css, c.strlen(ua_css), &ua) != abi.OK) return abi.ERR_OOM;
        g_ua_sheet = if (ua) |raw| @ptrCast(@alignCast(raw)) else null;
        if (g_ua_sheet) |ua_sheet| {
            if (ua_sheet.cached_index == null) ua_sheet.cached_index = ruleIndexBuild(ua_sheet);
        }
    }
    const author: ?*Stylesheet = if (sheet) |raw| @ptrCast(@alignCast(raw)) else null;
    g_viewport_w = viewport_w;
    g_viewport_h = viewport_h;
    const computes_before = g_css_node_computes;
    g_diff_pass +%= 1;
    if (g_diff_pass == 0) g_diff_pass = 1;
    var ctx = ComputeCtx{ .doc = d, .vw = viewport_w, .vh = viewport_h, .root_font = 16.0, .author_sheet = author };
    ctx.diff_key = fpMix(fpMix(fpMix(fpMix(fpMix(fpMix(@intFromPtr(d), @intFromPtr(root)), @intFromPtr(sheet)), sheet_len), sheet_fp), env_hash), fpMix(@as(u64, @bitCast(@as(f64, viewport_w))), @as(u64, @bitCast(@as(f64, viewport_h)))));
    if (ctx.diff_key == 0) ctx.diff_key = 1;
    ctx.context_fp = ctx.diff_key;
    const ua_flags = sheetSiblingFlags(g_ua_sheet);
    const author_flags = sheetSiblingFlags(author);
    ctx.sibling_prev = ua_flags.prev or author_flags.prev;
    ctx.sibling_next = ua_flags.next or author_flags.next;
    ctx.sibling_pos = ua_flags.pos or author_flags.pos;
    ctx.sibling_pos_deep = ua_flags.pos_deep or author_flags.pos_deep;
    if (author) |auth| {
        if (auth.len > 32 and auth.cached_index == null) auth.cached_index = ruleIndexBuild(auth);
        ctx.index = auth.cached_index;
    }
    if (c.getenv("IF_CSS_STATS") != null) {
        var ts0: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
        _ = c.clock_gettime(1, &ts0);
        computeNode(&ctx, g_ua_sheet, author, root, null);
        var ts1: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
        _ = c.clock_gettime(1, &ts1);
        const ms = (@as(f64, @floatFromInt(ts1.sec - ts0.sec)) * 1000.0) + (@as(f64, @floatFromInt(ts1.nsec - ts0.nsec)) / 1000000.0);
        if (c.fopen("/tmp/css-stats.log", "a")) |f| {
            _ = c.fprintf(f, "css_compute rules=%zu ms=%.1f\n", if (author) |a| a.len else 0, ms);
            _ = c.fclose(f);
        }
    } else {
        computeNode(&ctx, g_ua_sheet, author, root, null);
    }
    if (g_deadline_hit or g_css_node_computes != computes_before) {
        g_css_compute_gen +%= 1;
        if (g_css_compute_gen == 0) g_css_compute_gen = 1;
    }
    if (g_deadline_hit) {
        g_css_compute_key.valid = false;
    } else {
        g_css_compute_key = .{ .doc = d, .root = root, .sheet = sheet, .sheet_len = sheet_len, .sheet_fp = sheet_fp, .vw = viewport_w, .vh = viewport_h, .env_hash = env_hash, .invalidation = inval, .valid = true, .counter_anchor = g_counter_anchor_present };
        counterAnchorMemoStore(d, root, sheet, sheet_fp, inval, g_counter_anchor_present);
    }
    return abi.OK;
}
export fn if_css_computed(node: ?*const Node) callconv(.c) ?*const Style {
    const n = node orelse return null;
    const raw = n.computed orelse return null;
    return @ptrCast(@alignCast(raw));
}
export fn if_css_animation_order(node: ?*const Node, buf: ?[*]u8, buf_len: usize) callconv(.c) bool {
    const out = buf orelse return false;
    if (buf_len == 0) return false;
    out[0] = 0;
    const st = if_css_computed(node) orelse return false;
    const text = getExtra(st, "\x02animation-order") orelse return false;
    const n = c.strlen(text);
    if (n + 1 > buf_len) return false;
    _ = c.memcpy(out, text, n + 1);
    return true;
}
export fn if_css_transition_order(node: ?*const Node, buf: ?[*]u8, buf_len: usize) callconv(.c) bool {
    const out = buf orelse return false;
    if (buf_len == 0) return false;
    out[0] = 0;
    const st = if_css_computed(node) orelse return false;
    const text = getExtra(st, "\x02transition-order") orelse return false;
    const n = c.strlen(text);
    if (n + 1 > buf_len) return false;
    _ = c.memcpy(out, text, n + 1);
    return true;
}

fn writeComputed(buf: [*]u8, buf_len: usize, text: [*:0]const u8) bool {
    const n = c.strlen(text);
    if (n + 1 > buf_len) return false;
    _ = c.memcpy(buf, text, n + 1);
    return true;
}
fn formatPx(buf: [*]u8, buf_len: usize, v: f32) bool {
    var tmp: [64]u8 = undefined;
    _ = c.snprintf(&tmp, tmp.len, "%gpx", @as(f64, v));
    return writeComputed(buf, buf_len, @ptrCast(&tmp));
}
var g_computed_font: f32 = 16;
var g_computed_root_font: f32 = 16;
fn formatLength(buf: [*]u8, buf_len: usize, len: abi.Length) bool {
    var tmp: [96]u8 = undefined;
    if (len.unit == 0) {
        _ = c.snprintf(&tmp, tmp.len, "auto");
    } else if (len.unit == 2) {
        _ = c.snprintf(&tmp, tmp.len, "%g%%", @as(f64, len.value));
    } else if (len.unit == 3) {
        _ = c.snprintf(&tmp, tmp.len, "%gpx", @as(f64, len.value * g_computed_font));
    } else if (len.unit == 4) {
        _ = c.snprintf(&tmp, tmp.len, "%gpx", @as(f64, len.value * g_computed_root_font));
    } else if (len.unit == 5) {
        _ = c.snprintf(&tmp, tmp.len, "%gpx", @as(f64, len.value * g_viewport_w / 100.0));
    } else if (len.unit == 6) {
        _ = c.snprintf(&tmp, tmp.len, "%gpx", @as(f64, len.value * g_viewport_h / 100.0));
    } else if (len.unit == 7) {
        if (len.value == 1) {
            _ = c.snprintf(&tmp, tmp.len, "min-content");
        } else if (len.value == 2) {
            _ = c.snprintf(&tmp, tmp.len, "max-content");
        } else if (len.value == 3) {
            _ = c.snprintf(&tmp, tmp.len, "fit-content(%gpx)", @as(f64, len.percent));
        } else if (len.value == 4) {
            _ = c.snprintf(&tmp, tmp.len, "fit-content(%g%%)", @as(f64, len.percent));
        } else {
            _ = c.snprintf(&tmp, tmp.len, "fit-content");
        }
    } else if (len.unit == 8 and len.percent != 0) {
        if (len.value < 0) {
            _ = c.snprintf(&tmp, tmp.len, "calc(%g%% - %gpx)", @as(f64, len.percent), @as(f64, -len.value));
        } else {
            _ = c.snprintf(&tmp, tmp.len, "calc(%g%% + %gpx)", @as(f64, len.percent), @as(f64, len.value));
        }
    } else {
        _ = c.snprintf(&tmp, tmp.len, "%gpx", @as(f64, len.value));
    }
    return writeComputed(buf, buf_len, @ptrCast(&tmp));
}
fn formatColor(buf: [*]u8, buf_len: usize, rgba: u32) bool {
    var tmp: [64]u8 = undefined;
    const r = (rgba >> 24) & 0xff;
    const g = (rgba >> 16) & 0xff;
    const b = (rgba >> 8) & 0xff;
    const a = rgba & 0xff;
    if (a == 255) {
        _ = c.snprintf(&tmp, tmp.len, "rgb(%u, %u, %u)", r, g, b);
    } else {
        _ = c.snprintf(&tmp, tmp.len, "rgba(%u, %u, %u, %g)", r, g, b, @as(f64, @floatFromInt(a)) / 255.0);
    }
    return writeComputed(buf, buf_len, @ptrCast(&tmp));
}

fn lengthText(len: abi.Length, buf: [*]u8, buf_len: usize) void {
    _ = formatLength(buf, buf_len, len);
}
fn collapse4Text(parts: *const [4][96]u8, buf: [*]u8, buf_len: usize) bool {
    const a: [*:0]const u8 = @ptrCast(&parts[0]);
    const b: [*:0]const u8 = @ptrCast(&parts[1]);
    const cc: [*:0]const u8 = @ptrCast(&parts[2]);
    const d: [*:0]const u8 = @ptrCast(&parts[3]);
    var tmp: [400]u8 = undefined;
    if (c.strcmp(a, b) == 0 and c.strcmp(a, cc) == 0 and c.strcmp(a, d) == 0) {
        _ = c.snprintf(&tmp, tmp.len, "%s", a);
    } else if (c.strcmp(a, cc) == 0 and c.strcmp(b, d) == 0) {
        _ = c.snprintf(&tmp, tmp.len, "%s %s", a, b);
    } else if (c.strcmp(b, d) == 0) {
        _ = c.snprintf(&tmp, tmp.len, "%s %s %s", a, b, cc);
    } else {
        _ = c.snprintf(&tmp, tmp.len, "%s %s %s %s", a, b, cc, d);
    }
    return writeComputed(buf, buf_len, @ptrCast(&tmp));
}
fn collapseLengths(buf: [*]u8, buf_len: usize, vals: [4]abi.Length) bool {
    var parts: [4][96]u8 = undefined;
    for (0..4) |i| lengthText(vals[i], &parts[i], parts[i].len);
    return collapse4Text(&parts, buf, buf_len);
}
fn collapsePx(buf: [*]u8, buf_len: usize, vals: [4]f32) bool {
    var parts: [4][96]u8 = undefined;
    for (0..4) |i| _ = c.snprintf(&parts[i], parts[i].len, "%gpx", @as(f64, vals[i]));
    return collapse4Text(&parts, buf, buf_len);
}
fn pairLengths(buf: [*]u8, buf_len: usize, x: abi.Length, y: abi.Length) bool {
    var a: [96]u8 = undefined;
    var b: [96]u8 = undefined;
    lengthText(x, &a, a.len);
    lengthText(y, &b, b.len);
    var tmp: [200]u8 = undefined;
    if (c.strcmp(@ptrCast(&a), @ptrCast(&b)) == 0) {
        _ = c.snprintf(&tmp, tmp.len, "%s", @as([*:0]const u8, @ptrCast(&a)));
    } else {
        _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(&a)), @as([*:0]const u8, @ptrCast(&b)));
    }
    return writeComputed(buf, buf_len, @ptrCast(&tmp));
}
fn alignName(v: c_int) [*:0]const u8 {
    const names = [_][*:0]const u8{ "flex-start", "center", "flex-end", "stretch", "space-between", "space-around", "space-evenly", "baseline" };
    const idx: usize = if (v >= 0 and v < names.len) @intCast(v) else 3;
    return names[idx];
}
fn borderSideExtra(st: *const Style, side: usize, kind: [*:0]const u8) ?[*:0]const u8 {
    const sides = [_][*:0]const u8{ "top", "right", "bottom", "left" };
    var keybuf: [64]u8 = undefined;
    _ = c.snprintf(&keybuf, keybuf.len, "\x01border-%s-%s", sides[side], kind);
    return getExtra(st, @ptrCast(&keybuf));
}
fn borderSideColorText(st: *const Style, side: usize, buf: [*]u8, buf_len: usize) void {
    if (borderSideExtra(st, side, "color")) |raw| {
        if (valueEq(raw, "currentcolor") or valueEq(raw, "currentColor")) {
            _ = formatColor(buf, buf_len, st.color);
            return;
        }
        var rgba: u32 = 0;
        if (if_css_parse_color(raw, &rgba)) {
            _ = formatColor(buf, buf_len, rgba);
            return;
        }
    }
    _ = formatColor(buf, buf_len, st.border_color);
}
fn borderSideStyleText(st: *const Style, side: usize, buf: [*]u8, buf_len: usize) void {
    const raw = borderSideExtra(st, side, "style") orelse "none";
    var tmp: [64]u8 = undefined;
    const n = @min(c.strlen(raw), tmp.len - 1);
    _ = c.memcpy(&tmp, raw, n);
    tmp[n] = 0;
    for (0..n) |i| tmp[i] = lowerCh(tmp[i]);
    _ = c.snprintf(buf, buf_len, "%s", @as([*:0]const u8, @ptrCast(&tmp)));
}
fn normalizeExtraValue(st: *const Style, prop: [*:0]const u8, raw: [*:0]const u8, buf: [*]u8, buf_len: usize, root_font: f32, cq_w: f32, cq_h: f32, cq_i: f32, cq_b: f32, cq_vertical: bool) bool {
    g_computed_font = if (st.font_size > 0) st.font_size else 16;
    g_computed_root_font = root_font;
    const color_props = [_][*:0]const u8{ "accent-color", "caret-color", "text-decoration-color", "outline-color", "column-rule-color", "flood-color", "lighting-color", "stop-color", "-webkit-text-fill-color", "-webkit-text-stroke-color", "text-emphasis-color", "scrollbar-color" };
    for (color_props) |candidate| {
        if (c.strcmp(prop, candidate) != 0) continue;
        if (valueEq(raw, "auto") or valueEq(raw, "invert")) return writeComputed(buf, buf_len, raw);
        if (valueEq(raw, "currentcolor") or valueEq(raw, "currentColor")) return formatColor(buf, buf_len, st.color);
        var rgba: u32 = 0;
        if (if_css_parse_color(raw, &rgba)) return formatColor(buf, buf_len, rgba);
        return writeComputed(buf, buf_len, raw);
    }
    const length_props = [_][*:0]const u8{ "letter-spacing", "word-spacing", "text-indent", "outline-offset", "outline-width", "column-width", "column-rule-width", "text-underline-offset", "text-decoration-thickness", "border-top-left-radius", "border-top-right-radius", "border-bottom-right-radius", "border-bottom-left-radius", "scroll-margin-top", "scroll-margin-right", "scroll-margin-bottom", "scroll-margin-left", "scroll-padding-top", "scroll-padding-right", "scroll-padding-bottom", "scroll-padding-left", "contain-intrinsic-width", "contain-intrinsic-height", "flex-basis", "scroll-margin-inline-start", "scroll-margin-inline-end", "scroll-margin-block-start", "scroll-margin-block-end", "scroll-padding-inline-start", "scroll-padding-inline-end", "scroll-padding-block-start", "scroll-padding-block-end", "border-start-start-radius", "border-start-end-radius", "border-end-start-radius", "border-end-end-radius", "shape-margin", "column-gap", "row-gap" };
    for (length_props) |candidate| {
        if (c.strcmp(prop, candidate) != 0) continue;
        if (valueEq(raw, "normal") or valueEq(raw, "auto") or valueEq(raw, "none")) return writeComputed(buf, buf_len, raw);
        if (valueEq(raw, "thin")) return writeComputed(buf, buf_len, "1px");
        if (valueEq(raw, "medium")) return writeComputed(buf, buf_len, "3px");
        if (valueEq(raw, "thick")) return writeComputed(buf, buf_len, "5px");
        var len: abi.Length = .{ .value = 0, .unit = 0 };
        if (parseLength(raw, &len)) {
            if (len.unit == 3) return formatPx(buf, buf_len, len.value * st.font_size);
            if (len.unit == 4) return formatPx(buf, buf_len, len.value * root_font);
            if (len.unit == 5 or len.unit == 6 or len.unit >= 9) {
                if (g_viewport_w <= 0 and g_viewport_h <= 0) return writeComputed(buf, buf_len, raw);
                var dummy_doc2: abi.Document = undefined;
                var vctx = ComputeCtx{ .doc = &dummy_doc2, .vw = g_viewport_w, .vh = g_viewport_h, .root_font = root_font, .cq_w = cq_w, .cq_h = cq_h, .cq_i = cq_i, .cq_b = cq_b, .cq_vertical = cq_vertical };
                return formatPx(buf, buf_len, lengthToPx(&vctx, len, st.font_size, 0));
            }
            return formatLength(buf, buf_len, len);
        }
        {
            var dummy_doc: abi.Document = undefined;
            var ctx = ComputeCtx{ .doc = &dummy_doc, .vw = g_viewport_w, .vh = g_viewport_h, .root_font = root_font, .cq_w = cq_w, .cq_h = cq_h, .cq_i = cq_i, .cq_b = cq_b, .cq_vertical = cq_vertical };
            var calc_len: abi.Length = .{ .value = 0, .unit = 0 };
            if (parseLengthCtx(&ctx, st.font_size, 0, raw, &calc_len) and calc_len.unit == 8) {
                if (calc_len.percent == 0) return formatPx(buf, buf_len, calc_len.value);
                return formatLength(buf, buf_len, calc_len);
            }
        }
        return writeComputed(buf, buf_len, raw);
    }
    if (c.strcmp(prop, "tab-size") == 0) {
        var len: abi.Length = .{ .value = 0, .unit = 0 };
        if (parseLength(raw, &len) and len.unit != 0) {
            if (len.unit == 3) return formatPx(buf, buf_len, len.value * st.font_size);
            if (len.unit == 4) return formatPx(buf, buf_len, len.value * root_font);
            if ((len.unit == 5 or len.unit == 6 or len.unit >= 9) and (g_viewport_w > 0 or g_viewport_h > 0)) {
                var dummy_doc3: abi.Document = undefined;
                var vctx = ComputeCtx{ .doc = &dummy_doc3, .vw = g_viewport_w, .vh = g_viewport_h, .root_font = root_font, .cq_w = cq_w, .cq_h = cq_h, .cq_i = cq_i, .cq_b = cq_b, .cq_vertical = cq_vertical };
                return formatPx(buf, buf_len, lengthToPx(&vctx, len, st.font_size, 0));
            }
            return formatLength(buf, buf_len, len);
        }
        return writeComputed(buf, buf_len, raw);
    }
    return writeComputed(buf, buf_len, raw);
}
fn initialComputedValue(prop: [*:0]const u8) ?[*:0]const u8 {
    const table = [_]struct { name: [*:0]const u8, value: [*:0]const u8 }{
        .{ .name = "-webkit-appearance", .value = "none" },
        .{ .name = "-webkit-box-align", .value = "stretch" },
        .{ .name = "-webkit-box-direction", .value = "normal" },
        .{ .name = "-webkit-box-flex", .value = "0" },
        .{ .name = "-webkit-box-lines", .value = "single" },
        .{ .name = "-webkit-box-ordinal-group", .value = "1" },
        .{ .name = "-webkit-box-orient", .value = "inline-axis" },
        .{ .name = "-webkit-box-pack", .value = "start" },
        .{ .name = "-webkit-line-clamp", .value = "none" },
        .{ .name = "-webkit-tap-highlight-color", .value = "transparent" },
        .{ .name = "-webkit-text-fill-color", .value = "currentcolor" },
        .{ .name = "-webkit-text-stroke", .value = "0px currentcolor" },
        .{ .name = "-webkit-text-stroke-color", .value = "currentcolor" },
        .{ .name = "-webkit-text-stroke-width", .value = "0px" },
        .{ .name = "accent-color", .value = "auto" },
        .{ .name = "align-content", .value = "normal" },
        .{ .name = "align-items", .value = "normal" },
        .{ .name = "align-self", .value = "auto" },
        .{ .name = "align-tracks", .value = "normal" },
        .{ .name = "alignment-baseline", .value = "baseline" },
        .{ .name = "anchor-name", .value = "none" },
        .{ .name = "anchor-scope", .value = "none" },
        .{ .name = "animation", .value = "none 0s ease 0s 1 normal none running" },
        .{ .name = "animation-composition", .value = "replace" },
        .{ .name = "animation-delay", .value = "0s" },
        .{ .name = "animation-direction", .value = "normal" },
        .{ .name = "animation-duration", .value = "0s" },
        .{ .name = "animation-fill-mode", .value = "none" },
        .{ .name = "animation-iteration-count", .value = "1" },
        .{ .name = "animation-name", .value = "none" },
        .{ .name = "animation-play-state", .value = "running" },
        .{ .name = "animation-range", .value = "normal" },
        .{ .name = "animation-range-end", .value = "normal" },
        .{ .name = "animation-range-start", .value = "normal" },
        .{ .name = "animation-timeline", .value = "auto" },
        .{ .name = "animation-timing-function", .value = "ease" },
        .{ .name = "animation-trigger", .value = "none" },
        .{ .name = "appearance", .value = "none" },
        .{ .name = "aspect-ratio", .value = "auto" },
        .{ .name = "backdrop-filter", .value = "none" },
        .{ .name = "backface-visibility", .value = "visible" },
        .{ .name = "background", .value = "rgba(0, 0, 0, 0) none repeat scroll 0% 0% / auto padding-box border-box" },
        .{ .name = "background-attachment", .value = "scroll" },
        .{ .name = "background-blend-mode", .value = "normal" },
        .{ .name = "background-clip", .value = "border-box" },
        .{ .name = "background-color", .value = "transparent" },
        .{ .name = "background-image", .value = "none" },
        .{ .name = "background-origin", .value = "padding-box" },
        .{ .name = "background-position", .value = "0% 0%" },
        .{ .name = "background-position-block", .value = "normal" },
        .{ .name = "background-position-inline", .value = "normal" },
        .{ .name = "background-position-x", .value = "0%" },
        .{ .name = "background-position-y", .value = "0%" },
        .{ .name = "background-repeat", .value = "repeat" },
        .{ .name = "background-size", .value = "auto" },
        .{ .name = "baseline-shift", .value = "baseline" },
        .{ .name = "baseline-source", .value = "auto" },
        .{ .name = "block-ellipsis", .value = "none" },
        .{ .name = "block-size", .value = "auto" },
        .{ .name = "border", .value = "0px none currentcolor" },
        .{ .name = "border-block-color", .value = "currentcolor" },
        .{ .name = "border-block-end-color", .value = "currentcolor" },
        .{ .name = "border-block-end-style", .value = "none" },
        .{ .name = "border-block-end-width", .value = "0px" },
        .{ .name = "border-block-start-color", .value = "currentcolor" },
        .{ .name = "border-block-start-style", .value = "none" },
        .{ .name = "border-block-start-width", .value = "0px" },
        .{ .name = "border-block-style", .value = "none" },
        .{ .name = "border-block-width", .value = "0px" },
        .{ .name = "border-bottom", .value = "0px none currentcolor" },
        .{ .name = "border-bottom-color", .value = "currentcolor" },
        .{ .name = "border-bottom-left-radius", .value = "0px" },
        .{ .name = "border-bottom-right-radius", .value = "0px" },
        .{ .name = "border-bottom-style", .value = "none" },
        .{ .name = "border-bottom-width", .value = "0px" },
        .{ .name = "border-collapse", .value = "separate" },
        .{ .name = "border-color", .value = "currentcolor" },
        .{ .name = "border-end-end-radius", .value = "0px" },
        .{ .name = "border-end-start-radius", .value = "0px" },
        .{ .name = "border-image", .value = "none" },
        .{ .name = "border-image-outset", .value = "0px" },
        .{ .name = "border-image-repeat", .value = "stretch" },
        .{ .name = "border-image-slice", .value = "100%" },
        .{ .name = "border-image-source", .value = "none" },
        .{ .name = "border-image-width", .value = "1" },
        .{ .name = "border-inline-color", .value = "currentcolor" },
        .{ .name = "border-inline-end-color", .value = "currentcolor" },
        .{ .name = "border-inline-end-style", .value = "none" },
        .{ .name = "border-inline-end-width", .value = "0px" },
        .{ .name = "border-inline-start-color", .value = "currentcolor" },
        .{ .name = "border-inline-start-style", .value = "none" },
        .{ .name = "border-inline-start-width", .value = "0px" },
        .{ .name = "border-inline-style", .value = "none" },
        .{ .name = "border-inline-width", .value = "0px" },
        .{ .name = "border-left", .value = "0px none currentcolor" },
        .{ .name = "border-left-color", .value = "currentcolor" },
        .{ .name = "border-left-style", .value = "none" },
        .{ .name = "border-left-width", .value = "0px" },
        .{ .name = "border-radius", .value = "0px" },
        .{ .name = "border-right", .value = "0px none currentcolor" },
        .{ .name = "border-right-color", .value = "currentcolor" },
        .{ .name = "border-right-style", .value = "none" },
        .{ .name = "border-right-width", .value = "0px" },
        .{ .name = "border-shape", .value = "none" },
        .{ .name = "border-spacing", .value = "0px" },
        .{ .name = "border-start-end-radius", .value = "0px" },
        .{ .name = "border-start-start-radius", .value = "0px" },
        .{ .name = "border-style", .value = "none" },
        .{ .name = "border-top", .value = "0px none currentcolor" },
        .{ .name = "border-top-color", .value = "currentcolor" },
        .{ .name = "border-top-left-radius", .value = "0px" },
        .{ .name = "border-top-right-radius", .value = "0px" },
        .{ .name = "border-top-style", .value = "none" },
        .{ .name = "border-top-width", .value = "0px" },
        .{ .name = "border-width", .value = "0px" },
        .{ .name = "bottom", .value = "auto" },
        .{ .name = "box-align", .value = "stretch" },
        .{ .name = "box-decoration-break", .value = "slice" },
        .{ .name = "box-direction", .value = "normal" },
        .{ .name = "box-flex", .value = "0" },
        .{ .name = "box-flex-group", .value = "1" },
        .{ .name = "box-lines", .value = "single" },
        .{ .name = "box-ordinal-group", .value = "1" },
        .{ .name = "box-orient", .value = "inline-axis" },
        .{ .name = "box-pack", .value = "start" },
        .{ .name = "box-shadow", .value = "none" },
        .{ .name = "box-sizing", .value = "content-box" },
        .{ .name = "break-after", .value = "auto" },
        .{ .name = "break-before", .value = "auto" },
        .{ .name = "break-inside", .value = "auto" },
        .{ .name = "buffered-rendering", .value = "auto" },
        .{ .name = "caption-side", .value = "top" },
        .{ .name = "caret", .value = "auto" },
        .{ .name = "caret-animation", .value = "auto" },
        .{ .name = "caret-color", .value = "auto" },
        .{ .name = "caret-shape", .value = "auto" },
        .{ .name = "clear", .value = "none" },
        .{ .name = "clip", .value = "auto" },
        .{ .name = "clip-path", .value = "none" },
        .{ .name = "clip-rule", .value = "nonzero" },
        .{ .name = "color", .value = "canvastext" },
        .{ .name = "color-adjust", .value = "economy" },
        .{ .name = "color-interpolation", .value = "srgb" },
        .{ .name = "color-interpolation-filters", .value = "linearRGB" },
        .{ .name = "color-rendering", .value = "auto" },
        .{ .name = "color-scheme", .value = "normal" },
        .{ .name = "column-count", .value = "auto" },
        .{ .name = "column-fill", .value = "balance" },
        .{ .name = "column-gap", .value = "normal" },
        .{ .name = "column-height", .value = "auto" },
        .{ .name = "column-rule", .value = "3px none currentcolor" },
        .{ .name = "column-rule-color", .value = "currentcolor" },
        .{ .name = "column-rule-style", .value = "none" },
        .{ .name = "column-rule-width", .value = "3px" },
        .{ .name = "column-span", .value = "none" },
        .{ .name = "column-width", .value = "auto" },
        .{ .name = "columns", .value = "auto auto" },
        .{ .name = "contain", .value = "none" },
        .{ .name = "contain-intrinsic-block-size", .value = "none" },
        .{ .name = "contain-intrinsic-height", .value = "none" },
        .{ .name = "contain-intrinsic-inline-size", .value = "none" },
        .{ .name = "contain-intrinsic-size", .value = "none" },
        .{ .name = "contain-intrinsic-width", .value = "none" },
        .{ .name = "container", .value = "none / normal" },
        .{ .name = "container-name", .value = "none" },
        .{ .name = "container-type", .value = "normal" },
        .{ .name = "content", .value = "normal" },
        .{ .name = "content-visibility", .value = "visible" },
        .{ .name = "continue", .value = "auto" },
        .{ .name = "corner-bottom-left-shape", .value = "round" },
        .{ .name = "corner-bottom-right-shape", .value = "round" },
        .{ .name = "corner-shape", .value = "round" },
        .{ .name = "corner-top-left-shape", .value = "round" },
        .{ .name = "corner-top-right-shape", .value = "round" },
        .{ .name = "counter-increment", .value = "none" },
        .{ .name = "counter-reset", .value = "none" },
        .{ .name = "counter-set", .value = "none" },
        .{ .name = "cursor", .value = "auto" },
        .{ .name = "cx", .value = "0px" },
        .{ .name = "cy", .value = "0px" },
        .{ .name = "d", .value = "none" },
        .{ .name = "direction", .value = "ltr" },
        .{ .name = "display", .value = "inline" },
        .{ .name = "dominant-baseline", .value = "auto" },
        .{ .name = "dynamic-range-limit", .value = "standard" },
        .{ .name = "empty-cells", .value = "show" },
        .{ .name = "field-sizing", .value = "fixed" },
        .{ .name = "fill", .value = "rgb(0, 0, 0)" },
        .{ .name = "fill-opacity", .value = "1" },
        .{ .name = "fill-rule", .value = "nonzero" },
        .{ .name = "filter", .value = "none" },
        .{ .name = "flex", .value = "0 1 auto" },
        .{ .name = "flex-basis", .value = "auto" },
        .{ .name = "flex-direction", .value = "row" },
        .{ .name = "flex-flow", .value = "row nowrap" },
        .{ .name = "flex-grow", .value = "0" },
        .{ .name = "flex-shrink", .value = "1" },
        .{ .name = "flex-wrap", .value = "nowrap" },
        .{ .name = "flood-color", .value = "rgb(0, 0, 0)" },
        .{ .name = "flood-opacity", .value = "1" },
        .{ .name = "font", .value = "normal normal 400 normal 16px / normal serif" },
        .{ .name = "font-family", .value = "serif" },
        .{ .name = "font-feature-settings", .value = "normal" },
        .{ .name = "font-kerning", .value = "auto" },
        .{ .name = "font-language-override", .value = "normal" },
        .{ .name = "font-optical-sizing", .value = "auto" },
        .{ .name = "font-palette", .value = "normal" },
        .{ .name = "font-size", .value = "medium" },
        .{ .name = "font-size-adjust", .value = "none" },
        .{ .name = "font-stretch", .value = "normal" },
        .{ .name = "font-style", .value = "normal" },
        .{ .name = "font-synthesis", .value = "weight style small-caps position" },
        .{ .name = "font-synthesis-position", .value = "auto" },
        .{ .name = "font-synthesis-small-caps", .value = "auto" },
        .{ .name = "font-synthesis-style", .value = "auto" },
        .{ .name = "font-synthesis-weight", .value = "auto" },
        .{ .name = "font-variant", .value = "normal" },
        .{ .name = "font-variant-alternates", .value = "normal" },
        .{ .name = "font-variant-caps", .value = "normal" },
        .{ .name = "font-variant-east-asian", .value = "normal" },
        .{ .name = "font-variant-emoji", .value = "normal" },
        .{ .name = "font-variant-ligatures", .value = "normal" },
        .{ .name = "font-variant-numeric", .value = "normal" },
        .{ .name = "font-variant-position", .value = "normal" },
        .{ .name = "font-variation-settings", .value = "normal" },
        .{ .name = "font-weight", .value = "normal" },
        .{ .name = "font-width", .value = "normal" },
        .{ .name = "forced-color-adjust", .value = "auto" },
        .{ .name = "gap", .value = "normal" },
        .{ .name = "glyph-orientation-horizontal", .value = "0deg" },
        .{ .name = "glyph-orientation-vertical", .value = "auto" },
        .{ .name = "grid", .value = "none" },
        .{ .name = "grid-auto-columns", .value = "auto" },
        .{ .name = "grid-auto-flow", .value = "row" },
        .{ .name = "grid-auto-rows", .value = "auto" },
        .{ .name = "grid-column-end", .value = "auto" },
        .{ .name = "grid-column-gap", .value = "normal" },
        .{ .name = "grid-column-start", .value = "auto" },
        .{ .name = "grid-gap", .value = "normal" },
        .{ .name = "grid-row-end", .value = "auto" },
        .{ .name = "grid-row-gap", .value = "normal" },
        .{ .name = "grid-row-start", .value = "auto" },
        .{ .name = "grid-template", .value = "none" },
        .{ .name = "grid-template-areas", .value = "none" },
        .{ .name = "grid-template-columns", .value = "none" },
        .{ .name = "grid-template-rows", .value = "none" },
        .{ .name = "hanging-punctuation", .value = "none" },
        .{ .name = "height", .value = "auto" },
        .{ .name = "hyphenate-character", .value = "auto" },
        .{ .name = "hyphenate-limit-chars", .value = "auto" },
        .{ .name = "hyphens", .value = "manual" },
        .{ .name = "image-orientation", .value = "from-image" },
        .{ .name = "image-rendering", .value = "auto" },
        .{ .name = "image-resolution", .value = "1dppx" },
        .{ .name = "initial-letter", .value = "normal" },
        .{ .name = "initial-letter-align", .value = "auto" },
        .{ .name = "inline-size", .value = "auto" },
        .{ .name = "inset", .value = "auto" },
        .{ .name = "inset-area", .value = "none" },
        .{ .name = "inset-block", .value = "auto" },
        .{ .name = "inset-block-end", .value = "auto" },
        .{ .name = "inset-block-start", .value = "auto" },
        .{ .name = "inset-inline", .value = "auto" },
        .{ .name = "inset-inline-end", .value = "auto" },
        .{ .name = "inset-inline-start", .value = "auto" },
        .{ .name = "interactivity", .value = "auto" },
        .{ .name = "interpolate-size", .value = "numeric-only" },
        .{ .name = "isolation", .value = "auto" },
        .{ .name = "justify-content", .value = "normal" },
        .{ .name = "justify-items", .value = "normal" },
        .{ .name = "justify-self", .value = "auto" },
        .{ .name = "justify-tracks", .value = "normal" },
        .{ .name = "kerning", .value = "auto" },
        .{ .name = "leading-trim", .value = "none" },
        .{ .name = "left", .value = "auto" },
        .{ .name = "letter-spacing", .value = "normal" },
        .{ .name = "lighting-color", .value = "rgb(255, 255, 255)" },
        .{ .name = "line-break", .value = "auto" },
        .{ .name = "line-clamp", .value = "none" },
        .{ .name = "line-fit-edge", .value = "leading" },
        .{ .name = "line-height", .value = "normal" },
        .{ .name = "line-height-step", .value = "0px" },
        .{ .name = "list-style", .value = "outside none disc" },
        .{ .name = "list-style-image", .value = "none" },
        .{ .name = "list-style-position", .value = "outside" },
        .{ .name = "list-style-type", .value = "disc" },
        .{ .name = "margin-block", .value = "0px" },
        .{ .name = "margin-block-end", .value = "0px" },
        .{ .name = "margin-block-start", .value = "0px" },
        .{ .name = "margin-bottom", .value = "0px" },
        .{ .name = "margin-inline", .value = "0px" },
        .{ .name = "margin-inline-end", .value = "0px" },
        .{ .name = "margin-inline-start", .value = "0px" },
        .{ .name = "margin-left", .value = "0px" },
        .{ .name = "margin-right", .value = "0px" },
        .{ .name = "margin-top", .value = "0px" },
        .{ .name = "margin-trim", .value = "none" },
        .{ .name = "marker", .value = "none" },
        .{ .name = "marker-end", .value = "none" },
        .{ .name = "marker-mid", .value = "none" },
        .{ .name = "marker-start", .value = "none" },
        .{ .name = "mask", .value = "none" },
        .{ .name = "mask-border", .value = "none" },
        .{ .name = "mask-border-mode", .value = "alpha" },
        .{ .name = "mask-border-outset", .value = "0" },
        .{ .name = "mask-border-repeat", .value = "stretch" },
        .{ .name = "mask-border-slice", .value = "0" },
        .{ .name = "mask-border-source", .value = "none" },
        .{ .name = "mask-border-width", .value = "auto" },
        .{ .name = "mask-clip", .value = "border-box" },
        .{ .name = "mask-composite", .value = "add" },
        .{ .name = "mask-image", .value = "none" },
        .{ .name = "mask-mode", .value = "match-source" },
        .{ .name = "mask-origin", .value = "border-box" },
        .{ .name = "mask-position", .value = "0% 0%" },
        .{ .name = "mask-repeat", .value = "repeat" },
        .{ .name = "mask-size", .value = "auto" },
        .{ .name = "mask-type", .value = "luminance" },
        .{ .name = "masonry-auto-flow", .value = "pack" },
        .{ .name = "math-depth", .value = "0" },
        .{ .name = "math-shift", .value = "normal" },
        .{ .name = "math-style", .value = "normal" },
        .{ .name = "max-block-size", .value = "none" },
        .{ .name = "max-height", .value = "none" },
        .{ .name = "max-inline-size", .value = "none" },
        .{ .name = "max-lines", .value = "none" },
        .{ .name = "max-width", .value = "none" },
        .{ .name = "min-block-size", .value = "auto" },
        .{ .name = "min-height", .value = "auto" },
        .{ .name = "min-inline-size", .value = "auto" },
        .{ .name = "min-width", .value = "auto" },
        .{ .name = "mix-blend-mode", .value = "normal" },
        .{ .name = "object-fit", .value = "fill" },
        .{ .name = "object-position", .value = "50% 50%" },
        .{ .name = "object-view-box", .value = "none" },
        .{ .name = "offset", .value = "none" },
        .{ .name = "offset-anchor", .value = "auto" },
        .{ .name = "offset-distance", .value = "0%" },
        .{ .name = "offset-path", .value = "none" },
        .{ .name = "offset-position", .value = "normal" },
        .{ .name = "offset-rotate", .value = "auto" },
        .{ .name = "opacity", .value = "1" },
        .{ .name = "order", .value = "0" },
        .{ .name = "orphans", .value = "2" },
        .{ .name = "outline", .value = "none" },
        .{ .name = "outline-color", .value = "auto" },
        .{ .name = "outline-offset", .value = "0px" },
        .{ .name = "outline-style", .value = "none" },
        .{ .name = "outline-width", .value = "0px" },
        .{ .name = "overflow", .value = "visible" },
        .{ .name = "overflow-anchor", .value = "auto" },
        .{ .name = "overflow-block", .value = "visible" },
        .{ .name = "overflow-clip-margin", .value = "0px" },
        .{ .name = "overflow-clip-margin-block", .value = "0px" },
        .{ .name = "overflow-clip-margin-block-end", .value = "0px" },
        .{ .name = "overflow-clip-margin-block-start", .value = "0px" },
        .{ .name = "overflow-clip-margin-inline", .value = "0px" },
        .{ .name = "overflow-clip-margin-inline-end", .value = "0px" },
        .{ .name = "overflow-clip-margin-inline-start", .value = "0px" },
        .{ .name = "overflow-inline", .value = "visible" },
        .{ .name = "overflow-wrap", .value = "normal" },
        .{ .name = "overflow-x", .value = "visible" },
        .{ .name = "overflow-y", .value = "visible" },
        .{ .name = "overlay", .value = "none" },
        .{ .name = "overscroll-behavior", .value = "auto" },
        .{ .name = "overscroll-behavior-block", .value = "auto" },
        .{ .name = "overscroll-behavior-inline", .value = "auto" },
        .{ .name = "overscroll-behavior-x", .value = "auto" },
        .{ .name = "overscroll-behavior-y", .value = "auto" },
        .{ .name = "padding-block", .value = "0px" },
        .{ .name = "padding-block-end", .value = "0px" },
        .{ .name = "padding-block-start", .value = "0px" },
        .{ .name = "padding-bottom", .value = "0px" },
        .{ .name = "padding-inline", .value = "0px" },
        .{ .name = "padding-inline-end", .value = "0px" },
        .{ .name = "padding-inline-start", .value = "0px" },
        .{ .name = "padding-left", .value = "0px" },
        .{ .name = "padding-right", .value = "0px" },
        .{ .name = "padding-top", .value = "0px" },
        .{ .name = "page", .value = "auto" },
        .{ .name = "page-break-after", .value = "auto" },
        .{ .name = "page-break-before", .value = "auto" },
        .{ .name = "page-break-inside", .value = "auto" },
        .{ .name = "paint-order", .value = "normal" },
        .{ .name = "perspective", .value = "none" },
        .{ .name = "perspective-origin", .value = "50% 50%" },
        .{ .name = "place-content", .value = "normal" },
        .{ .name = "place-items", .value = "normal" },
        .{ .name = "place-self", .value = "auto" },
        .{ .name = "pointer-events", .value = "auto" },
        .{ .name = "position", .value = "static" },
        .{ .name = "position-anchor", .value = "auto" },
        .{ .name = "position-area", .value = "none" },
        .{ .name = "position-try", .value = "none" },
        .{ .name = "position-try-fallbacks", .value = "none" },
        .{ .name = "position-try-order", .value = "normal" },
        .{ .name = "position-visibility", .value = "always" },
        .{ .name = "print-color-adjust", .value = "economy" },
        .{ .name = "quotes", .value = "auto" },
        .{ .name = "r", .value = "0px" },
        .{ .name = "reading-flow", .value = "normal" },
        .{ .name = "reading-order", .value = "0" },
        .{ .name = "resize", .value = "none" },
        .{ .name = "right", .value = "auto" },
        .{ .name = "rotate", .value = "none" },
        .{ .name = "row-gap", .value = "normal" },
        .{ .name = "row-height", .value = "auto" },
        .{ .name = "ruby-align", .value = "space-around" },
        .{ .name = "ruby-merge", .value = "separate" },
        .{ .name = "ruby-overhang", .value = "auto" },
        .{ .name = "ruby-position", .value = "alternate" },
        .{ .name = "rx", .value = "auto" },
        .{ .name = "ry", .value = "auto" },
        .{ .name = "scale", .value = "none" },
        .{ .name = "scroll-behavior", .value = "auto" },
        .{ .name = "scroll-initial-target", .value = "none" },
        .{ .name = "scroll-margin", .value = "0px" },
        .{ .name = "scroll-margin-block", .value = "0px" },
        .{ .name = "scroll-margin-block-end", .value = "0px" },
        .{ .name = "scroll-margin-block-start", .value = "0px" },
        .{ .name = "scroll-margin-bottom", .value = "0px" },
        .{ .name = "scroll-margin-inline", .value = "0px" },
        .{ .name = "scroll-margin-inline-end", .value = "0px" },
        .{ .name = "scroll-margin-inline-start", .value = "0px" },
        .{ .name = "scroll-margin-left", .value = "0px" },
        .{ .name = "scroll-margin-right", .value = "0px" },
        .{ .name = "scroll-margin-top", .value = "0px" },
        .{ .name = "scroll-marker-group", .value = "none" },
        .{ .name = "scroll-padding", .value = "auto" },
        .{ .name = "scroll-padding-block", .value = "auto" },
        .{ .name = "scroll-padding-block-end", .value = "auto" },
        .{ .name = "scroll-padding-block-start", .value = "auto" },
        .{ .name = "scroll-padding-bottom", .value = "auto" },
        .{ .name = "scroll-padding-inline", .value = "auto" },
        .{ .name = "scroll-padding-inline-end", .value = "auto" },
        .{ .name = "scroll-padding-inline-start", .value = "auto" },
        .{ .name = "scroll-padding-left", .value = "auto" },
        .{ .name = "scroll-padding-right", .value = "auto" },
        .{ .name = "scroll-padding-top", .value = "auto" },
        .{ .name = "scroll-snap-align", .value = "none" },
        .{ .name = "scroll-snap-stop", .value = "normal" },
        .{ .name = "scroll-snap-type", .value = "none" },
        .{ .name = "scroll-target-group", .value = "none" },
        .{ .name = "scroll-timeline", .value = "none" },
        .{ .name = "scroll-timeline-axis", .value = "block" },
        .{ .name = "scroll-timeline-name", .value = "none" },
        .{ .name = "scrollbar-color", .value = "auto" },
        .{ .name = "scrollbar-gutter", .value = "auto" },
        .{ .name = "scrollbar-width", .value = "auto" },
        .{ .name = "shape-image-threshold", .value = "0" },
        .{ .name = "shape-margin", .value = "0px" },
        .{ .name = "shape-outside", .value = "none" },
        .{ .name = "shape-rendering", .value = "auto" },
        .{ .name = "size", .value = "auto" },
        .{ .name = "speak", .value = "auto" },
        .{ .name = "speak-as", .value = "normal" },
        .{ .name = "stop-color", .value = "rgb(0, 0, 0)" },
        .{ .name = "stop-opacity", .value = "1" },
        .{ .name = "string-set", .value = "none" },
        .{ .name = "stroke", .value = "none" },
        .{ .name = "stroke-dasharray", .value = "none" },
        .{ .name = "stroke-dashoffset", .value = "0px" },
        .{ .name = "stroke-linecap", .value = "butt" },
        .{ .name = "stroke-linejoin", .value = "miter" },
        .{ .name = "stroke-miterlimit", .value = "4" },
        .{ .name = "stroke-opacity", .value = "1" },
        .{ .name = "stroke-width", .value = "1px" },
        .{ .name = "tab-size", .value = "8" },
        .{ .name = "table-layout", .value = "auto" },
        .{ .name = "text-align", .value = "start" },
        .{ .name = "text-align-all", .value = "start" },
        .{ .name = "text-align-last", .value = "auto" },
        .{ .name = "text-anchor", .value = "start" },
        .{ .name = "text-autospace", .value = "normal" },
        .{ .name = "text-box", .value = "normal" },
        .{ .name = "text-box-edge", .value = "auto" },
        .{ .name = "text-box-trim", .value = "none" },
        .{ .name = "text-combine-upright", .value = "none" },
        .{ .name = "text-decoration", .value = "none" },
        .{ .name = "text-decoration-color", .value = "currentcolor" },
        .{ .name = "text-decoration-line", .value = "none" },
        .{ .name = "text-decoration-skip", .value = "none" },
        .{ .name = "text-decoration-skip-box", .value = "none" },
        .{ .name = "text-decoration-skip-ink", .value = "auto" },
        .{ .name = "text-decoration-skip-inset", .value = "auto" },
        .{ .name = "text-decoration-style", .value = "solid" },
        .{ .name = "text-decoration-thickness", .value = "auto" },
        .{ .name = "text-emphasis", .value = "none" },
        .{ .name = "text-emphasis-color", .value = "currentcolor" },
        .{ .name = "text-emphasis-position", .value = "over" },
        .{ .name = "text-emphasis-style", .value = "none" },
        .{ .name = "text-group-align", .value = "start" },
        .{ .name = "text-indent", .value = "0px" },
        .{ .name = "text-justify", .value = "auto" },
        .{ .name = "text-orientation", .value = "mixed" },
        .{ .name = "text-overflow", .value = "clip" },
        .{ .name = "text-rendering", .value = "auto" },
        .{ .name = "text-shadow", .value = "none" },
        .{ .name = "text-size-adjust", .value = "auto" },
        .{ .name = "text-space-collapse", .value = "collapse" },
        .{ .name = "text-space-trim", .value = "none" },
        .{ .name = "text-spacing", .value = "normal" },
        .{ .name = "text-spacing-trim", .value = "normal" },
        .{ .name = "text-transform", .value = "none" },
        .{ .name = "text-underline-offset", .value = "auto" },
        .{ .name = "text-underline-position", .value = "auto" },
        .{ .name = "text-wrap", .value = "wrap" },
        .{ .name = "text-wrap-mode", .value = "wrap" },
        .{ .name = "text-wrap-style", .value = "auto" },
        .{ .name = "timeline-scope", .value = "none" },
        .{ .name = "top", .value = "auto" },
        .{ .name = "touch-action", .value = "auto" },
        .{ .name = "transform", .value = "none" },
        .{ .name = "transform-box", .value = "view-box" },
        .{ .name = "transform-origin", .value = "50% 50%" },
        .{ .name = "transform-style", .value = "flat" },
        .{ .name = "transition", .value = "all 0s ease 0s" },
        .{ .name = "transition-behavior", .value = "normal" },
        .{ .name = "transition-delay", .value = "0s" },
        .{ .name = "transition-duration", .value = "0s" },
        .{ .name = "transition-property", .value = "all" },
        .{ .name = "transition-timing-function", .value = "ease" },
        .{ .name = "translate", .value = "none" },
        .{ .name = "unicode-bidi", .value = "normal" },
        .{ .name = "user-select", .value = "auto" },
        .{ .name = "vector-effect", .value = "none" },
        .{ .name = "vertical-align", .value = "baseline" },
        .{ .name = "view-timeline", .value = "none" },
        .{ .name = "view-timeline-axis", .value = "block" },
        .{ .name = "view-timeline-inset", .value = "auto" },
        .{ .name = "view-timeline-name", .value = "none" },
        .{ .name = "view-transition-class", .value = "none" },
        .{ .name = "view-transition-group", .value = "normal" },
        .{ .name = "view-transition-name", .value = "none" },
        .{ .name = "visibility", .value = "visible" },
        .{ .name = "voice-balance", .value = "center" },
        .{ .name = "voice-duration", .value = "auto" },
        .{ .name = "voice-pitch", .value = "medium" },
        .{ .name = "voice-range", .value = "medium" },
        .{ .name = "voice-rate", .value = "normal" },
        .{ .name = "voice-stress", .value = "normal" },
        .{ .name = "voice-volume", .value = "medium" },
        .{ .name = "white-space", .value = "normal" },
        .{ .name = "white-space-collapse", .value = "collapse" },
        .{ .name = "white-space-trim", .value = "none" },
        .{ .name = "widows", .value = "2" },
        .{ .name = "width", .value = "auto" },
        .{ .name = "will-change", .value = "auto" },
        .{ .name = "word-break", .value = "normal" },
        .{ .name = "word-spacing", .value = "normal" },
        .{ .name = "word-wrap", .value = "normal" },
        .{ .name = "wrap-after", .value = "auto" },
        .{ .name = "wrap-before", .value = "auto" },
        .{ .name = "wrap-flow", .value = "auto" },
        .{ .name = "wrap-inside", .value = "auto" },
        .{ .name = "wrap-through", .value = "wrap" },
        .{ .name = "writing-mode", .value = "horizontal-tb" },
        .{ .name = "x", .value = "0px" },
        .{ .name = "y", .value = "0px" },
        .{ .name = "z-index", .value = "auto" },
        .{ .name = "zoom", .value = "1" },
    };
    var lo: usize = 0;
    var hi: usize = table.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const cmp = c.strcmp(prop, table[mid].name);
        if (cmp == 0) return table[mid].value;
        if (cmp < 0) hi = mid else lo = mid + 1;
    }
    return null;
}
export fn if_css_computed_value(node: ?*const Node, property: ?[*:0]const u8, buf: ?[*]u8, buf_len: usize) callconv(.c) bool {
    const prop = property orelse return false;
    const out = buf orelse return false;
    if (buf_len == 0) return false;
    out[0] = 0;
    const st = if_css_computed(node) orelse return false;
    g_computed_font = if (st.font_size > 0) st.font_size else 16;
    g_computed_root_font = 16;
    var anc_root: ?*const Node = node;
    while (anc_root) |n| {
        if (n.parent == null) {
            if (if_css_computed(n)) |root_st| {
                if (root_st.font_size > 0) g_computed_root_font = root_st.font_size;
            }
            break;
        }
        anc_root = n.parent;
    }
    const eq = struct {
        fn f(a: [*:0]const u8, b: [*:0]const u8) bool {
            return c.strcmp(a, b) == 0;
        }
    }.f;
    if (eq(prop, "display")) {
        if (getExtra(st, "\x01display-kw")) |kw| return writeComputed(out, buf_len, kw);
        const names = [_][*:0]const u8{ "block", "inline", "inline-block", "flex", "none", "contents", "grid", "table", "table-row", "table-cell", "inline-flex", "inline-grid", "flow-root", "ruby", "ruby-base", "ruby-text", "table-column", "table-column-group" };
        const idx: usize = if (st.display >= 0 and st.display < names.len) @intCast(st.display) else 0;
        return writeComputed(out, buf_len, names[idx]);
    }
    if (eq(prop, "position")) {
        const names = [_][*:0]const u8{ "static", "relative", "absolute", "fixed", "sticky" };
        const idx: usize = if (st.position >= 0 and st.position < names.len) @intCast(st.position) else 0;
        return writeComputed(out, buf_len, names[idx]);
    }
    if (eq(prop, "visibility")) return writeComputed(out, buf_len, if (st.visibility_hidden) "hidden" else "visible");
    if (eq(prop, "color")) return formatColor(out, buf_len, st.color);
    if (eq(prop, "background-color")) return formatColor(out, buf_len, if (st.has_background) st.background_color else 0);
    if (eq(prop, "border-top-color") or eq(prop, "border-right-color") or eq(prop, "border-bottom-color") or eq(prop, "border-left-color")) {
        const side: usize = if (eq(prop, "border-top-color")) 0 else if (eq(prop, "border-right-color")) 1 else if (eq(prop, "border-bottom-color")) 2 else 3;
        var tmp: [96]u8 = undefined;
        borderSideColorText(st, side, &tmp, tmp.len);
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "border-top-style") or eq(prop, "border-right-style") or eq(prop, "border-bottom-style") or eq(prop, "border-left-style")) {
        const side: usize = if (eq(prop, "border-top-style")) 0 else if (eq(prop, "border-right-style")) 1 else if (eq(prop, "border-bottom-style")) 2 else 3;
        var tmp: [96]u8 = undefined;
        borderSideStyleText(st, side, &tmp, tmp.len);
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "border-style")) {
        var parts: [4][96]u8 = undefined;
        for (0..4) |i| borderSideStyleText(st, i, &parts[i], parts[i].len);
        return collapse4Text(&parts, out, buf_len);
    }
    if (eq(prop, "border") or eq(prop, "border-top") or eq(prop, "border-right") or eq(prop, "border-bottom") or eq(prop, "border-left") or eq(prop, "border-inline") or eq(prop, "border-block") or eq(prop, "border-inline-start") or eq(prop, "border-inline-end") or eq(prop, "border-block-start") or eq(prop, "border-block-end")) {
        const ls = logicalSides(st);
        var side: i32 = -1;
        if (eq(prop, "border-top")) side = 0 else if (eq(prop, "border-right")) side = 1 else if (eq(prop, "border-bottom")) side = 2 else if (eq(prop, "border-left")) side = 3 else if (eq(prop, "border-inline-start")) side = @intCast(ls.inline_start) else if (eq(prop, "border-inline-end")) side = @intCast(ls.inline_end) else if (eq(prop, "border-block-start")) side = @intCast(ls.block_start) else if (eq(prop, "border-block-end")) side = @intCast(ls.block_end);
        if (side < 0 and !eq(prop, "border")) {
            const pair: [2]usize = if (eq(prop, "border-inline")) .{ ls.inline_start, ls.inline_end } else .{ ls.block_start, ls.block_end };
            var style_a: [96]u8 = undefined;
            var style_b: [96]u8 = undefined;
            var color_a: [96]u8 = undefined;
            var color_b: [96]u8 = undefined;
            borderSideStyleText(st, pair[0], &style_a, style_a.len);
            borderSideStyleText(st, pair[1], &style_b, style_b.len);
            borderSideColorText(st, pair[0], &color_a, color_a.len);
            borderSideColorText(st, pair[1], &color_b, color_b.len);
            if (st.border_width[pair[0]] != st.border_width[pair[1]] or c.strcmp(@ptrCast(&style_a), @ptrCast(&style_b)) != 0 or c.strcmp(@ptrCast(&color_a), @ptrCast(&color_b)) != 0) return writeComputed(out, buf_len, "");
            side = @intCast(pair[0]);
        }
        if (side < 0) {
            var style0: [96]u8 = undefined;
            var color0: [96]u8 = undefined;
            borderSideStyleText(st, 0, &style0, style0.len);
            borderSideColorText(st, 0, &color0, color0.len);
            for (1..4) |i| {
                var style_i: [96]u8 = undefined;
                var color_i: [96]u8 = undefined;
                borderSideStyleText(st, i, &style_i, style_i.len);
                borderSideColorText(st, i, &color_i, color_i.len);
                if (st.border_width[i] != st.border_width[0] or c.strcmp(@ptrCast(&style_i), @ptrCast(&style0)) != 0 or c.strcmp(@ptrCast(&color_i), @ptrCast(&color0)) != 0) return writeComputed(out, buf_len, "");
            }
            side = 0;
        }
        const si: usize = @intCast(side);
        var style_buf: [96]u8 = undefined;
        var color_buf: [96]u8 = undefined;
        borderSideStyleText(st, si, &style_buf, style_buf.len);
        borderSideColorText(st, si, &color_buf, color_buf.len);
        var tmp: [256]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%gpx %s %s", @as(f64, st.border_width[si]), @as([*:0]const u8, @ptrCast(&style_buf)), @as([*:0]const u8, @ptrCast(&color_buf)));
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "font-size")) return formatPx(out, buf_len, st.font_size);
    if (eq(prop, "font-weight")) {
        var tmp: [32]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%d", st.font_weight);
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "line-height")) {
        var tmp: [64]u8 = undefined;
        if (st.line_height > 0) {
            _ = c.snprintf(&tmp, tmp.len, "%gpx", @as(f64, st.line_height * st.font_size));
        } else {
            _ = c.snprintf(&tmp, tmp.len, "normal");
        }
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "opacity")) {
        var tmp: [64]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%g", @as(f64, st.opacity));
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "z-index")) {
        var tmp: [32]u8 = undefined;
        if (st.z_index == -2147483648) {
            _ = c.snprintf(&tmp, tmp.len, "auto");
        } else {
            _ = c.snprintf(&tmp, tmp.len, "%d", st.z_index);
        }
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "width")) return formatLength(out, buf_len, st.width);
    if (eq(prop, "height")) return formatLength(out, buf_len, st.height);
    if (eq(prop, "min-width")) return formatLength(out, buf_len, st.min_width);
    if (eq(prop, "max-width")) return if (st.max_width.unit == 0) writeComputed(out, buf_len, "none") else formatLength(out, buf_len, st.max_width);
    if (eq(prop, "min-height")) return formatLength(out, buf_len, st.min_height);
    if (eq(prop, "max-height")) return if (st.max_height.unit == 0) writeComputed(out, buf_len, "none") else formatLength(out, buf_len, st.max_height);
    if (eq(prop, "top")) return formatLength(out, buf_len, st.top);
    if (eq(prop, "left")) return formatLength(out, buf_len, st.left);
    if (eq(prop, "right")) return formatLength(out, buf_len, st.right);
    if (eq(prop, "bottom")) return formatLength(out, buf_len, st.bottom);
    if (eq(prop, "flex-basis")) return formatLength(out, buf_len, st.flex_basis);
    const sides = [_][*:0]const u8{ "top", "right", "bottom", "left" };
    for (0..4) |i| {
        var name: [64]u8 = undefined;
        _ = c.snprintf(&name, name.len, "margin-%s", sides[i]);
        if (eq(prop, @ptrCast(&name))) return formatLength(out, buf_len, st.margin[i]);
        _ = c.snprintf(&name, name.len, "padding-%s", sides[i]);
        if (eq(prop, @ptrCast(&name))) return formatLength(out, buf_len, st.padding[i]);
        _ = c.snprintf(&name, name.len, "border-%s-width", sides[i]);
        if (eq(prop, @ptrCast(&name))) return formatPx(out, buf_len, st.border_width[i]);
    }
    if (eq(prop, "margin")) return collapseLengths(out, buf_len, st.margin);
    if (eq(prop, "padding")) return collapseLengths(out, buf_len, st.padding);
    if (eq(prop, "inset")) return collapseLengths(out, buf_len, .{ st.top, st.right, st.bottom, st.left });
    if (eq(prop, "border-width")) return collapsePx(out, buf_len, st.border_width);
    if (eq(prop, "border-color")) {
        var parts: [4][96]u8 = undefined;
        for (0..4) |i| borderSideColorText(st, i, &parts[i], parts[i].len);
        return collapse4Text(&parts, out, buf_len);
    }
    if (eq(prop, "flex")) {
        var basis: [96]u8 = undefined;
        lengthText(st.flex_basis, &basis, basis.len);
        var tmp: [160]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%g %g %s", @as(f64, st.flex_grow), @as(f64, st.flex_shrink), @as([*:0]const u8, @ptrCast(&basis)));
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "flex-flow")) {
        const dirs = [_][*:0]const u8{ "row", "column", "row-reverse", "column-reverse" };
        const di: usize = if (st.flex_direction >= 0 and st.flex_direction < dirs.len) @intCast(st.flex_direction) else 0;
        var tmp: [96]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%s %s", dirs[di], if (st.flex_wrap == 1) @as([*:0]const u8, "wrap") else if (st.flex_wrap == 2) @as([*:0]const u8, "wrap-reverse") else @as([*:0]const u8, "nowrap"));
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "aspect-ratio") and st.aspect_ratio > 0) {
        var tmp: [64]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%g / 1", @as(f64, st.aspect_ratio));
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "place-items") or eq(prop, "place-content") or eq(prop, "place-self")) {
        const a = if (eq(prop, "place-items")) st.align_items else if (eq(prop, "place-content")) st.align_content else st.align_self;
        const b = if (eq(prop, "place-items")) st.justify_items else if (eq(prop, "place-content")) st.justify_content else st.justify_self;
        var tmp: [96]u8 = undefined;
        if (a == b) {
            _ = c.snprintf(&tmp, tmp.len, "%s", alignName(a));
        } else {
            _ = c.snprintf(&tmp, tmp.len, "%s %s", alignName(a), alignName(b));
        }
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    {
        const ls = logicalSides(st);
        const inline_size_len = if (ls.vertical) st.height else st.width;
        const block_size_len = if (ls.vertical) st.width else st.height;
        const min_inline_len = if (ls.vertical) st.min_height else st.min_width;
        const min_block_len = if (ls.vertical) st.min_width else st.min_height;
        const max_inline_len = if (ls.vertical) st.max_height else st.max_width;
        const max_block_len = if (ls.vertical) st.max_width else st.max_height;
        if (eq(prop, "inline-size")) return formatLength(out, buf_len, inline_size_len);
        if (eq(prop, "block-size")) return formatLength(out, buf_len, block_size_len);
        if (eq(prop, "min-inline-size")) return formatLength(out, buf_len, min_inline_len);
        if (eq(prop, "min-block-size")) return formatLength(out, buf_len, min_block_len);
        if (eq(prop, "max-inline-size")) return if (max_inline_len.unit == 0) writeComputed(out, buf_len, "none") else formatLength(out, buf_len, max_inline_len);
        if (eq(prop, "max-block-size")) return if (max_block_len.unit == 0) writeComputed(out, buf_len, "none") else formatLength(out, buf_len, max_block_len);
        if (eq(prop, "margin-inline-start")) return formatLength(out, buf_len, st.margin[ls.inline_start]);
        if (eq(prop, "margin-inline-end")) return formatLength(out, buf_len, st.margin[ls.inline_end]);
        if (eq(prop, "margin-block-start")) return formatLength(out, buf_len, st.margin[ls.block_start]);
        if (eq(prop, "margin-block-end")) return formatLength(out, buf_len, st.margin[ls.block_end]);
        if (eq(prop, "padding-inline-start")) return formatLength(out, buf_len, st.padding[ls.inline_start]);
        if (eq(prop, "padding-inline-end")) return formatLength(out, buf_len, st.padding[ls.inline_end]);
        if (eq(prop, "padding-block-start")) return formatLength(out, buf_len, st.padding[ls.block_start]);
        if (eq(prop, "padding-block-end")) return formatLength(out, buf_len, st.padding[ls.block_end]);
        if (eq(prop, "margin-inline")) return pairLengths(out, buf_len, st.margin[ls.inline_start], st.margin[ls.inline_end]);
        if (eq(prop, "margin-block")) return pairLengths(out, buf_len, st.margin[ls.block_start], st.margin[ls.block_end]);
        if (eq(prop, "padding-inline")) return pairLengths(out, buf_len, st.padding[ls.inline_start], st.padding[ls.inline_end]);
        if (eq(prop, "padding-block")) return pairLengths(out, buf_len, st.padding[ls.block_start], st.padding[ls.block_end]);
        const inset_sides = [4]abi.Length{ st.top, st.right, st.bottom, st.left };
        if (eq(prop, "inset-inline-start")) return formatLength(out, buf_len, inset_sides[ls.inline_start]);
        if (eq(prop, "inset-inline-end")) return formatLength(out, buf_len, inset_sides[ls.inline_end]);
        if (eq(prop, "inset-block-start")) return formatLength(out, buf_len, inset_sides[ls.block_start]);
        if (eq(prop, "inset-block-end")) return formatLength(out, buf_len, inset_sides[ls.block_end]);
        if (eq(prop, "inset-inline")) return pairLengths(out, buf_len, inset_sides[ls.inline_start], inset_sides[ls.inline_end]);
        if (eq(prop, "inset-block")) return pairLengths(out, buf_len, inset_sides[ls.block_start], inset_sides[ls.block_end]);
        if (eq(prop, "border-inline-start-width")) return formatPx(out, buf_len, st.border_width[ls.inline_start]);
        if (eq(prop, "border-inline-end-width")) return formatPx(out, buf_len, st.border_width[ls.inline_end]);
        if (eq(prop, "border-block-start-width")) return formatPx(out, buf_len, st.border_width[ls.block_start]);
        if (eq(prop, "border-block-end-width")) return formatPx(out, buf_len, st.border_width[ls.block_end]);
        if (eq(prop, "border-inline-width")) return pairLengths(out, buf_len, .{ .value = st.border_width[ls.inline_start], .unit = 1 }, .{ .value = st.border_width[ls.inline_end], .unit = 1 });
        if (eq(prop, "border-block-width")) return pairLengths(out, buf_len, .{ .value = st.border_width[ls.block_start], .unit = 1 }, .{ .value = st.border_width[ls.block_end], .unit = 1 });
        if (eq(prop, "border-inline-start-color") or eq(prop, "border-inline-end-color") or eq(prop, "border-block-start-color") or eq(prop, "border-block-end-color")) {
            const side = if (eq(prop, "border-inline-start-color")) ls.inline_start else if (eq(prop, "border-inline-end-color")) ls.inline_end else if (eq(prop, "border-block-start-color")) ls.block_start else ls.block_end;
            var tmp: [96]u8 = undefined;
            borderSideColorText(st, side, &tmp, tmp.len);
            return writeComputed(out, buf_len, @ptrCast(&tmp));
        }
        if (eq(prop, "border-inline-start-style") or eq(prop, "border-inline-end-style") or eq(prop, "border-block-start-style") or eq(prop, "border-block-end-style")) {
            const side = if (eq(prop, "border-inline-start-style")) ls.inline_start else if (eq(prop, "border-inline-end-style")) ls.inline_end else if (eq(prop, "border-block-start-style")) ls.block_start else ls.block_end;
            var tmp: [96]u8 = undefined;
            borderSideStyleText(st, side, &tmp, tmp.len);
            return writeComputed(out, buf_len, @ptrCast(&tmp));
        }
        if (eq(prop, "border-inline-color") or eq(prop, "border-block-color") or eq(prop, "border-inline-style") or eq(prop, "border-block-style")) {
            const pair: [2]usize = if (containsStr(prop, "inline")) .{ ls.inline_start, ls.inline_end } else .{ ls.block_start, ls.block_end };
            var a_buf: [96]u8 = undefined;
            var b_buf: [96]u8 = undefined;
            if (containsStr(prop, "color")) {
                borderSideColorText(st, pair[0], &a_buf, a_buf.len);
                borderSideColorText(st, pair[1], &b_buf, b_buf.len);
            } else {
                borderSideStyleText(st, pair[0], &a_buf, a_buf.len);
                borderSideStyleText(st, pair[1], &b_buf, b_buf.len);
            }
            var tmp: [200]u8 = undefined;
            if (c.strcmp(@ptrCast(&a_buf), @ptrCast(&b_buf)) == 0) {
                _ = c.snprintf(&tmp, tmp.len, "%s", @as([*:0]const u8, @ptrCast(&a_buf)));
            } else {
                _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(&a_buf)), @as([*:0]const u8, @ptrCast(&b_buf)));
            }
            return writeComputed(out, buf_len, @ptrCast(&tmp));
        }
    }
    if (eq(prop, "border-radius")) return formatPx(out, buf_len, st.border_radius);
    if (eq(prop, "column-gap")) {
        if (st.custom_props) |props| if (propsGet(props, "\x01gap-col-pct")) |raw| return writeComputed(out, buf_len, @ptrCast(raw));
        return formatPx(out, buf_len, st.gap);
    }
    if (eq(prop, "gap")) {
        var row_buf: [96]u8 = undefined;
        var col_buf: [96]u8 = undefined;
        var have_row = false;
        var have_col = false;
        if (st.custom_props) |props| {
            if (propsGet(props, "\x01gap-row-pct")) |raw| {
                _ = c.snprintf(&row_buf, row_buf.len, "%s", @as([*:0]const u8, @ptrCast(raw)));
                have_row = true;
            }
            if (propsGet(props, "\x01gap-col-pct")) |raw| {
                _ = c.snprintf(&col_buf, col_buf.len, "%s", @as([*:0]const u8, @ptrCast(raw)));
                have_col = true;
            }
        }
        if (!have_row) _ = c.snprintf(&row_buf, row_buf.len, "%gpx", @as(f64, st.gap_row));
        if (!have_col) _ = c.snprintf(&col_buf, col_buf.len, "%gpx", @as(f64, st.gap));
        var tmp: [200]u8 = undefined;
        if (c.strcmp(@ptrCast(&row_buf), @ptrCast(&col_buf)) == 0) {
            _ = c.snprintf(&tmp, tmp.len, "%s", @as([*:0]const u8, @ptrCast(&row_buf)));
        } else {
            _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(&row_buf)), @as([*:0]const u8, @ptrCast(&col_buf)));
        }
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "row-gap")) {
        if (st.custom_props) |props| if (propsGet(props, "\x01gap-row-pct")) |raw| return writeComputed(out, buf_len, @ptrCast(raw));
        return formatPx(out, buf_len, st.gap_row);
    }
    if (eq(prop, "box-sizing")) return writeComputed(out, buf_len, if (st.box_sizing == 1) "border-box" else "content-box");
    if (eq(prop, "overflow") or eq(prop, "overflow-x") or eq(prop, "overflow-y") or eq(prop, "overflow-inline") or eq(prop, "overflow-block")) {
        if (st.custom_props) |props| {
            const kx: [*:0]const u8 = "\x01overflow-x";
            const ky: [*:0]const u8 = "\x01overflow-y";
            const vx = propsGet(props, kx);
            const vy = propsGet(props, ky);
            const vertical = logicalSides(st).vertical;
            if ((eq(prop, "overflow-x") or (eq(prop, "overflow-inline") and !vertical) or (eq(prop, "overflow-block") and vertical)) and vx != null) return writeComputed(out, buf_len, @ptrCast(vx.?));
            if ((eq(prop, "overflow-y") or (eq(prop, "overflow-block") and !vertical) or (eq(prop, "overflow-inline") and vertical)) and vy != null) return writeComputed(out, buf_len, @ptrCast(vy.?));
            if (eq(prop, "overflow") and vx != null) {
                if (vy != null and c.strcmp(@ptrCast(vx.?), @ptrCast(vy.?)) != 0) {
                    var tmp: [96]u8 = undefined;
                    _ = c.snprintf(&tmp, tmp.len, "%s %s", @as([*:0]const u8, @ptrCast(vx.?)), @as([*:0]const u8, @ptrCast(vy.?)));
                    return writeComputed(out, buf_len, @ptrCast(&tmp));
                }
                return writeComputed(out, buf_len, @ptrCast(vx.?));
            }
        }
        return writeComputed(out, buf_len, if (st.overflow_hidden) "hidden" else "visible");
    }
    if (eq(prop, "float")) {
        if (getExtra(st, "\x01float")) |v| if (valueEq(v, "inline-start") or valueEq(v, "inline-end")) return writeComputed(out, buf_len, v);
        return writeComputed(out, buf_len, if (st.float_side == 1) "left" else if (st.float_side == 2) "right" else "none");
    }
    if (eq(prop, "clear")) {
        if (getExtra(st, "\x01clear")) |v| if (valueEq(v, "inline-start") or valueEq(v, "inline-end")) return writeComputed(out, buf_len, v);
        return writeComputed(out, buf_len, if (st.clear_side == 1) "left" else if (st.clear_side == 2) "right" else if (st.clear_side == 3) "both" else "none");
    }
    if (eq(prop, "flex-direction")) {
        const names = [_][*:0]const u8{ "row", "column", "row-reverse", "column-reverse" };
        const idx: usize = if (st.flex_direction >= 0 and st.flex_direction < names.len) @intCast(st.flex_direction) else 0;
        return writeComputed(out, buf_len, names[idx]);
    }
    if (eq(prop, "flex-wrap")) return writeComputed(out, buf_len, if (st.flex_wrap == 1) "wrap" else if (st.flex_wrap == 2) "wrap-reverse" else "nowrap");
    if (eq(prop, "flex-grow") or eq(prop, "flex-shrink")) {
        var tmp: [64]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%g", @as(f64, if (eq(prop, "flex-grow")) st.flex_grow else st.flex_shrink));
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "order")) {
        var tmp: [32]u8 = undefined;
        _ = c.snprintf(&tmp, tmp.len, "%d", st.order);
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "justify-content") or eq(prop, "align-items") or eq(prop, "align-self") or eq(prop, "align-content") or eq(prop, "justify-items") or eq(prop, "justify-self")) {
        const v = if (eq(prop, "justify-content")) st.justify_content else if (eq(prop, "align-items")) st.align_items else if (eq(prop, "align-self")) st.align_self else if (eq(prop, "align-content")) st.align_content else if (eq(prop, "justify-items")) st.justify_items else st.justify_self;
        if (v < 0) return writeComputed(out, buf_len, "auto");
        const names = [_][*:0]const u8{ "flex-start", "center", "flex-end", "stretch", "space-between", "space-around", "space-evenly", "baseline" };
        const idx: usize = if (v >= 0 and v < names.len) @intCast(v) else 3;
        return writeComputed(out, buf_len, names[idx]);
    }
    if (eq(prop, "text-align")) {
        if (getExtra(st, "\x01text-align-kw")) |kw| return writeComputed(out, buf_len, kw);
        return writeComputed(out, buf_len, "start");
    }
    if (eq(prop, "white-space")) {
        const names = [_][*:0]const u8{ "normal", "nowrap", "pre", "pre-wrap", "pre-line", "break-spaces" };
        const idx: usize = if (st.white_space >= 0 and st.white_space < names.len) @intCast(st.white_space) else 0;
        return writeComputed(out, buf_len, names[idx]);
    }
    if (eq(prop, "font")) {
        var tmp: [512]u8 = undefined;
        var used: usize = 0;
        const style_extra = getExtra(st, "\x01font-style");
        if (style_extra) |style_v| {
            if (!valueEq(style_v, "normal")) used = @min(tmp.len - 1, used + @as(usize, @intCast(c.snprintf(tmp[used..].ptr, tmp.len - used, "%s ", style_v))));
        }
        const variant_extra = getExtra(st, "\x01font-variant");
        if (variant_extra) |variant_v| {
            if (!valueEq(variant_v, "normal")) used = @min(tmp.len - 1, used + @as(usize, @intCast(c.snprintf(tmp[used..].ptr, tmp.len - used, "%s ", variant_v))));
        }
        if (st.font_weight != 400) used = @min(tmp.len - 1, used + @as(usize, @intCast(c.snprintf(tmp[used..].ptr, tmp.len - used, "%d ", st.font_weight))));
        if (st.line_height > 0) {
            used = @min(tmp.len - 1, used + @as(usize, @intCast(c.snprintf(tmp[used..].ptr, tmp.len - used, "%gpx / %gpx ", @as(f64, st.font_size), @as(f64, st.line_height * st.font_size)))));
        } else {
            used = @min(tmp.len - 1, used + @as(usize, @intCast(c.snprintf(tmp[used..].ptr, tmp.len - used, "%gpx ", @as(f64, st.font_size)))));
        }
        const family = getExtra(st, "\x01font-family") orelse "serif";
        _ = c.snprintf(tmp[used..].ptr, tmp.len - used, "%s", family);
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "background-image")) {
        if (getExtra(st, "\x01bg-images")) |imgs| {
            return writeComputed(out, buf_len, imgs);
        }
        if (getExtra(st, "\x01bg-gradient")) |grad| {
            if (!valueEq(grad, "none")) return writeComputed(out, buf_len, grad);
        }
        if (st.bg_image) |v| {
            var tmp: [512]u8 = undefined;
            _ = c.snprintf(&tmp, tmp.len, "url(\"%s\")", v);
            return writeComputed(out, buf_len, @ptrCast(&tmp));
        }
        return writeComputed(out, buf_len, "none");
    }
    if (eq(prop, "background")) {
        var tmp: [1024]u8 = undefined;
        var color_buf: [96]u8 = undefined;
        _ = formatColor(&color_buf, color_buf.len, if (st.has_background) st.background_color else 0);
        var image_buf: [512]u8 = undefined;
        if (getExtra(st, "\x01bg-gradient")) |grad| {
            if (!valueEq(grad, "none")) {
                _ = c.snprintf(&image_buf, image_buf.len, "%s", grad);
            } else if (st.bg_image) |v| {
                _ = c.snprintf(&image_buf, image_buf.len, "url(\"%s\")", v);
            } else {
                _ = c.snprintf(&image_buf, image_buf.len, "none");
            }
        } else if (st.bg_image) |v| {
            _ = c.snprintf(&image_buf, image_buf.len, "url(\"%s\")", v);
        } else {
            _ = c.snprintf(&image_buf, image_buf.len, "none");
        }
        const repeat_v = getExtra(st, "\x01background-repeat") orelse "repeat";
        const position_v = getExtra(st, "\x01background-position") orelse "0% 0%";
        const size_v = getExtra(st, "\x01background-size");
        if (size_v != null and !valueEq(size_v.?, "auto")) {
            const sv = size_v.?;
            _ = c.snprintf(&tmp, tmp.len, "%s %s %s %s / %s", @as([*:0]const u8, @ptrCast(&color_buf)), @as([*:0]const u8, @ptrCast(&image_buf)), repeat_v, position_v, sv);
        } else {
            _ = c.snprintf(&tmp, tmp.len, "%s %s %s %s", @as([*:0]const u8, @ptrCast(&color_buf)), @as([*:0]const u8, @ptrCast(&image_buf)), repeat_v, position_v);
        }
        return writeComputed(out, buf_len, @ptrCast(&tmp));
    }
    if (eq(prop, "grid-template-columns")) return writeComputed(out, buf_len, if (st.grid_cols) |v| v else "none");
    if (eq(prop, "grid-template-rows")) return writeComputed(out, buf_len, if (st.grid_rows) |v| v else "none");
    if (eq(prop, "grid-template-areas")) return writeComputed(out, buf_len, if (st.grid_areas) |v| v else "none");
    if (eq(prop, "grid-column")) return writeComputed(out, buf_len, if (st.grid_column) |v| v else "auto");
    if (eq(prop, "grid-row")) return writeComputed(out, buf_len, if (st.grid_row) |v| v else "auto");
    if (eq(prop, "grid-area")) return writeComputed(out, buf_len, if (st.grid_area) |v| v else "auto");
    if (st.custom_props) |props| {
        if (propsGet(props, prop)) |raw| {
            return writeComputed(out, buf_len, @ptrCast(raw));
        }
        var key: [128]u8 = undefined;
        _ = c.snprintf(&key, key.len, "\x01%s", prop);
        if (propsGet(props, @ptrCast(&key))) |raw| {
            var root_font: f32 = 16;
            var anc: ?*const Node = node;
            while (anc) |n| {
                if (n.parent == null) {
                    if (if_css_computed(n)) |root_st| {
                        if (root_st.font_size > 0) root_font = root_st.font_size;
                    }
                    break;
                }
                anc = n.parent;
            }
            var dummy_doc_cq: abi.Document = undefined;
            var cq_ctx = ComputeCtx{ .doc = &dummy_doc_cq, .vw = g_viewport_w, .vh = g_viewport_h, .root_font = root_font };
            if (node) |nn| setCqFromNode(&cq_ctx, nn);
            return normalizeExtraValue(st, prop, @ptrCast(raw), out, buf_len, root_font, cq_ctx.cq_w, cq_ctx.cq_h, cq_ctx.cq_i, cq_ctx.cq_b, cq_ctx.cq_vertical);
        }
    }
    if (initialComputedValue(prop)) |value| {
        if (valueEq(value, "currentcolor")) return formatColor(out, buf_len, st.color);
        return writeComputed(out, buf_len, value);
    }
    return false;
}

