const abi = @import("abi.zig");
const c = abi.c;
extern fn if_dom_get_attr(node: ?*const abi.Node, name: [*:0]const u8) ?[*:0]const u8;

pub const MODE_DESKTOP: c_int = 0;
pub const MODE_MOBILE: c_int = 1;

pub const TOUCH_DOWN: c_int = 0;
pub const TOUCH_MOVE: c_int = 1;
pub const TOUCH_UP: c_int = 2;
pub const TOUCH_CANCEL: c_int = 3;

pub const EVENT_NONE: c_int = 0;
pub const EVENT_TAP: c_int = 1;
pub const EVENT_LONG_PRESS: c_int = 2;
pub const EVENT_SCROLL: c_int = 3;
pub const EVENT_PINCH: c_int = 4;
pub const EVENT_DOUBLE_TAP: c_int = 5;
pub const EVENT_FLING: c_int = 6;
pub const EVENT_PINCH_END: c_int = 7;
pub const EVENT_SCROLL_END: c_int = 8;

pub const desktop_user_agent: [*:0]const u8 = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Safari/537.36 iFTester/v0.1a1";
pub const mobile_user_agent: [*:0]const u8 = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Mobile Safari/537.36 iFTester/v0.1a1";
pub const default_layout_width: f32 = 980.0;
pub const max_output_pixels: usize = 32 * 1024 * 1024;

pub const ViewportMeta = extern struct {
    present: bool = false,
    width_kind: c_int = 0,
    width: f32 = 0,
    height_kind: c_int = 0,
    height: f32 = 0,
    initial_scale: f32 = -1,
    minimum_scale: f32 = -1,
    maximum_scale: f32 = -1,
    user_scalable: c_int = -1,
    viewport_fit: c_int = 0,
};

pub const LayoutViewport = extern struct {
    layout_width: f32 = 0,
    layout_height: f32 = 0,
    scale: f32 = 1,
    minimum_scale: f32 = 0.25,
    maximum_scale: f32 = 5,
    user_scalable: bool = true,
    device_width: f32 = 0,
    device_height: f32 = 0,
    device_pixel_ratio: f32 = 1,
};

pub const TouchEvent = extern struct {
    type: c_int = EVENT_NONE,
    x: f32 = 0,
    y: f32 = 0,
    dx: f32 = 0,
    dy: f32 = 0,
    scale: f32 = 1,
    velocity_x: f32 = 0,
    velocity_y: f32 = 0,
    pointer_count: c_int = 0,
    timestamp_ms: i64 = 0,
};

const Pointer = struct {
    active: bool = false,
    id: c_int = -1,
    x: f32 = 0,
    y: f32 = 0,
    start_x: f32 = 0,
    start_y: f32 = 0,
    start_ms: i64 = 0,
    last_ms: i64 = 0,
    velocity_x: f32 = 0,
    velocity_y: f32 = 0,
};

const State = struct {
    mode: c_int = MODE_DESKTOP,
    device_width: f32 = 800,
    device_height: f32 = 600,
    device_pixel_ratio: f32 = 1,
    orientation_degrees: c_int = 0,
    meta: ViewportMeta = .{},
    layout: LayoutViewport = .{},
    content_width: f32 = 0,
    content_height: f32 = 0,
    scroll_x: f32 = 0,
    scroll_y: f32 = 0,
    user_agent_override: ?[*:0]u8 = null,
    locale_override: ?[*:0]u8 = null,
    pointers: [10]Pointer = @splat(.{}),
    scrolling: bool = false,
    pinching: bool = false,
    pinch_id_a: c_int = -1,
    pinch_id_b: c_int = -1,
    pinch_start_distance: f32 = 0,
    pinch_start_scale: f32 = 1,
    pinch_center_x: f32 = 0,
    pinch_center_y: f32 = 0,
    long_press_fired: bool = false,
    last_tap_ms: i64 = -10000,
    last_tap_x: f32 = 0,
    last_tap_y: f32 = 0,
    fling_velocity_x: f32 = 0,
    fling_velocity_y: f32 = 0,
    fling_last_ms: i64 = 0,
    flinging: bool = false,
};

var state: State = .{};

fn boundedLen(text: [*:0]const u8, cap: usize) usize {
    var n: usize = 0;
    while (n < cap and text[n] != 0) n += 1;
    return n;
}
fn clampF(v: f32, lo: f32, hi: f32) f32 {
    if (!(v >= lo)) return lo;
    if (v > hi) return hi;
    return v;
}

fn absF(v: f32) f32 {
    return if (v < 0) -v else v;
}

fn sqrtF(v: f32) f32 {
    if (v <= 0) return 0;
    var guess = if (v > 1) v else 1.0;
    var i: usize = 0;
    while (i < 24) : (i += 1) guess = 0.5 * (guess + v / guess);
    return guess;
}

fn lowerByte(ch: u8) u8 {
    if (ch >= 'A' and ch <= 'Z') return ch + 32;
    return ch;
}

fn sliceEqCi(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        if (lowerByte(a[i]) != lowerByte(b[i])) return false;
    }
    return true;
}

fn trimSlice(s: []const u8) []const u8 {
    var start: usize = 0;
    var end: usize = s.len;
    while (start < end and (s[start] == ' ' or s[start] == '\t' or s[start] == '\n' or s[start] == '\r')) start += 1;
    while (end > start and (s[end - 1] == ' ' or s[end - 1] == '\t' or s[end - 1] == '\n' or s[end - 1] == '\r')) end -= 1;
    return s[start..end];
}

fn parseNumber(s: []const u8) ?f32 {
    const t = trimSlice(s);
    if (t.len == 0 or t.len > 64) return null;
    var buf: [65]u8 = undefined;
    _ = c.memcpy(&buf, t.ptr, t.len);
    buf[t.len] = 0;
    var end: [*]u8 = @ptrCast(&buf);
    const v = c.strtod(@ptrCast(&buf), &end);
    if (@intFromPtr(end) == @intFromPtr(&buf)) return null;
    for (buf[0 .. @intFromPtr(end) - @intFromPtr(&buf)]) |ch| {
        if (ch == 'x' or ch == 'X' or ch == 'i' or ch == 'I' or ch == 'n' or ch == 'N') return null;
    }
    const rest = trimSlice(buf[@intFromPtr(end) - @intFromPtr(&buf) .. t.len]);
    if (rest.len != 0 and !sliceEqCi(rest, "px")) return null;
    if (!(v > -1.0e9 and v < 1.0e9)) return null;
    return @floatCast(v);
}

pub export fn if_mobile_parse_viewport(content: ?[*:0]const u8, out: ?*ViewportMeta) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = .{};
    const text = content orelse return abi.ERR_INVALID;
    const len = boundedLen(text, 8192);
    if (len >= 8192 and text[len] != 0) return abi.ERR_INVALID;
    var start: usize = 0;
    while (start <= len) {
        var end = start;
        while (end < len and text[end] != ',' and text[end] != ';') end += 1;
        const part = trimSlice(text[start..end]);
        if (part.len > 0) {
            var eq: ?usize = null;
            for (0..part.len) |i| {
                if (part[i] == '=') {
                    eq = i;
                    break;
                }
            }
            if (eq) |at| {
                const key = trimSlice(part[0..at]);
                const value = trimSlice(part[at + 1 ..]);
                if (sliceEqCi(key, "width")) { o.present = true;
                    if (sliceEqCi(value, "device-width")) {
                        o.width_kind = 1;
                        o.width = 0;
                    } else if (parseNumber(value)) |v| {
                        if (v > 0) {
                            o.width_kind = 2;
                            o.width = clampF(v, 1, 10000);
                        }
                    }
                } else if (sliceEqCi(key, "height")) { o.present = true;
                    if (sliceEqCi(value, "device-height")) {
                        o.height_kind = 1;
                        o.height = 0;
                    } else if (parseNumber(value)) |v| {
                        if (v > 0) {
                            o.height_kind = 2;
                            o.height = clampF(v, 1, 10000);
                        }
                    }
                } else if (sliceEqCi(key, "initial-scale")) { o.present = true;
                    if (parseNumber(value)) |v| o.initial_scale = clampF(v, 0.01, 10);
                } else if (sliceEqCi(key, "minimum-scale")) { o.present = true;
                    if (parseNumber(value)) |v| o.minimum_scale = clampF(v, 0.01, 10);
                } else if (sliceEqCi(key, "maximum-scale")) { o.present = true;
                    if (parseNumber(value)) |v| o.maximum_scale = clampF(v, 0.01, 10);
                } else if (sliceEqCi(key, "user-scalable")) { o.present = true;
                    if (sliceEqCi(value, "no") or sliceEqCi(value, "0") or sliceEqCi(value, "false")) {
                        o.user_scalable = 0;
                    } else if (sliceEqCi(value, "yes") or sliceEqCi(value, "1") or sliceEqCi(value, "true")) {
                        o.user_scalable = 1;
                    }
                } else if (sliceEqCi(key, "viewport-fit")) { o.present = true;
                    if (sliceEqCi(value, "cover")) o.viewport_fit = 1 else if (sliceEqCi(value, "contain")) o.viewport_fit = 2 else o.viewport_fit = 0;
                }
            }
        }
        if (end >= len) break;
        start = end + 1;
    }
    return abi.OK;
}

pub export fn if_mobile_compute_viewport(meta: ?*const ViewportMeta, mode: c_int, device_width: f32, device_height: f32, device_pixel_ratio: f32, out: ?*LayoutViewport) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const dw = clampF(device_width, 1, 16384);
    const dh = clampF(device_height, 1, 16384);
    const dpr = clampF(device_pixel_ratio, 0.5, 4);
    o.* = .{
        .layout_width = dw,
        .layout_height = dh,
        .scale = 1,
        .minimum_scale = 0.25,
        .maximum_scale = 5,
        .user_scalable = true,
        .device_width = dw,
        .device_height = dh,
        .device_pixel_ratio = dpr,
    };
    if (mode != MODE_MOBILE) return abi.OK;
    const empty_meta: ViewportMeta = .{};
    const m = meta orelse &empty_meta;
    if (!m.present) {
        o.layout_width = default_layout_width;
        o.scale = clampF(dw / default_layout_width, 0.1, 5);
        o.layout_height = dh / o.scale;
        o.minimum_scale = @min(0.25, o.scale);
        return abi.OK;
    }
    var min_scale: f32 = if (m.minimum_scale > 0) clampF(m.minimum_scale, 0.01, 10) else 0.25;
    var max_scale: f32 = if (m.maximum_scale > 0) clampF(m.maximum_scale, 0.01, 10) else 5;
    min_scale = clampF(min_scale, 0.1, 10);
    max_scale = clampF(max_scale, min_scale, 10);
    var layout_w: f32 = 0;
    var scale: f32 = -1;
    if (m.width_kind == 1) {
        layout_w = dw;
    } else if (m.width_kind == 2 and m.width > 0) {
        layout_w = clampF(m.width, 1, 10000);
    }
    if (m.initial_scale > 0) scale = clampF(m.initial_scale, 0.01, 10);
    if (layout_w > 0 and scale > 0) {
        const from_scale = dw / scale;
        if (from_scale > layout_w) layout_w = from_scale;
    } else if (layout_w > 0) {
        scale = dw / layout_w;
    } else if (scale > 0) {
        layout_w = dw / scale;
    } else {
        layout_w = default_layout_width;
        scale = dw / layout_w;
    }
    scale = clampF(scale, min_scale, max_scale);
    if (m.user_scalable == 0) {
        min_scale = scale;
        max_scale = scale;
    }
    layout_w = clampF(layout_w, 1, 10000);
    var layout_h: f32 = dh / scale;
    if (m.height_kind == 2 and m.height > 0) {
        layout_h = @max(layout_h, clampF(m.height, 1, 10000));
    }
    o.layout_width = layout_w;
    o.layout_height = clampF(layout_h, 1, 10000);
    o.scale = scale;
    o.minimum_scale = min_scale;
    o.maximum_scale = max_scale;
    o.user_scalable = m.user_scalable != 0;
    return abi.OK;
}

fn recomputeLayout() void {
    _ = if_mobile_compute_viewport(&state.meta, state.mode, state.device_width, state.device_height, state.device_pixel_ratio, &state.layout);
    clampScroll();
}

fn recomputeLayoutPreservingScale(old_device_width: f32, old_device_height: f32) void {
    const old_scale = state.layout.scale;
    const old_cx = state.scroll_x + old_device_width / (2 * @max(old_scale, 0.01));
    const old_cy = state.scroll_y + old_device_height / (2 * @max(old_scale, 0.01));
    recomputeLayout();
    if (state.mode == MODE_MOBILE and old_scale > 0 and state.layout.user_scalable) {
        state.layout.scale = clampF(old_scale, state.layout.minimum_scale, state.layout.maximum_scale);
        state.scroll_x = old_cx - state.device_width / (2 * state.layout.scale);
        state.scroll_y = old_cy - state.device_height / (2 * state.layout.scale);
        clampScroll();
    }
}
fn ensureLayout() void {
    const lw = state.layout.layout_width;
    const lh = state.layout.layout_height;
    if (!(lw > 0 and lw <= 10000) or !(lh > 0 and lh <= 10000)) recomputeLayout();
}

fn clampScroll() void {
    const max_x = @max(0, state.content_width - state.layout.layout_width);
    const max_y = @max(0, state.content_height - state.layout.layout_height);
    state.scroll_x = clampF(state.scroll_x, 0, max_x);
    state.scroll_y = clampF(state.scroll_y, 0, max_y);
}

pub export fn if_mobile_set_mode(mode: c_int) callconv(.c) void {
    const next = if (mode == MODE_MOBILE) MODE_MOBILE else MODE_DESKTOP;
    if (next == state.mode) {
        recomputeLayout();
        return;
    }
    ensureLayout();
    const old_scale = @max(state.layout.scale, 0.01);
    const cx = state.scroll_x + state.device_width / (2 * old_scale);
    const cy = state.scroll_y + state.device_height / (2 * old_scale);
    state.mode = next;
    recomputeLayout();
    const new_scale = @max(state.layout.scale, 0.01);
    state.scroll_x = cx - state.device_width / (2 * new_scale);
    state.scroll_y = cy - state.device_height / (2 * new_scale);
    clampScroll();
}

pub export fn if_mobile_get_mode() callconv(.c) c_int {
    return state.mode;
}

fn uaValid(text: [*:0]const u8, len: usize) bool {
    if (len > 1024) return false;
    for (0..len) |i| {
        if (text[i] < 0x20 or text[i] == 0x7f or text[i] == '\'' or text[i] == '\\') return false;
    }
    return true;
}
pub export fn if_mobile_set_user_agent(ua: ?[*:0]const u8) callconv(.c) c_int {
    const text = ua orelse {
        if (state.user_agent_override) |old| c.free(old);
        state.user_agent_override = null;
        return abi.OK;
    };
    if (text[0] == 0) {
        if (state.user_agent_override) |old| c.free(old);
        state.user_agent_override = null;
        return abi.OK;
    }
    const len = boundedLen(text, 1025);
    if (!uaValid(text, len)) return abi.ERR_INVALID;
    if (state.user_agent_override) |old| {
        if (c.strcmp(old, text) == 0) return abi.OK;
    }
    const raw = c.malloc(len + 1) orelse return abi.ERR_OOM;
    _ = c.memcpy(raw, text, len + 1);
    if (state.user_agent_override) |old| c.free(old);
    state.user_agent_override = @ptrCast(raw);
    return abi.OK;
}

pub export fn if_mobile_user_agent() callconv(.c) [*:0]const u8 {
    if (state.user_agent_override) |ua| return ua;
    if (c.getenv("IF_USER_AGENT")) |ua| {
        const ua_len = boundedLen(ua, 1025);
        if (ua_len > 0 and uaValid(ua, ua_len)) return ua;
    }
    return if (state.mode == MODE_MOBILE) mobile_user_agent else desktop_user_agent;
}

fn localeValid(text: [*:0]const u8) bool {
    const len = boundedLen(text, 36);
    if (len == 0 or len > 35) return false;
    for (0..len) |i| {
        const ch = text[i];
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or
            (ch >= '0' and ch <= '9') or ch == '-' or ch == '_';
        if (!ok) return false;
    }
    return true;
}

fn normalizeLocaleInto(text: [*:0]const u8, out: [*]u8, cap: usize) bool {
    var n: usize = 0;
    var i: usize = 0;
    while (text[i] != 0 and text[i] != '.' and text[i] != '@' and text[i] != ':' and text[i] != ';' and text[i] != ',' and text[i] != ' ') : (i += 1) {
        if (n + 1 >= cap) return false;
        out[n] = if (text[i] == '_') '-' else text[i];
        n += 1;
    }
    if (n == 0) return false;
    out[n] = 0;
    if (!localeValid(@ptrCast(out))) return false;
    if (sliceEqCi(out[0..n], "C") or sliceEqCi(out[0..n], "POSIX")) return false;
    return true;
}

var locale_env_buf: [36]u8 = @splat(0);
var locale_env_override_buf: [36]u8 = @splat(0);
var locale_env_done: bool = false;

pub export fn if_mobile_set_locale(locale: ?[*:0]const u8) callconv(.c) c_int {
    const text = locale orelse {
        if (state.locale_override) |old| c.free(old);
        state.locale_override = null;
        return abi.OK;
    };
    if (text[0] == 0) {
        if (state.locale_override) |old| c.free(old);
        state.locale_override = null;
        return abi.OK;
    }
    var buf: [36]u8 = undefined;
    if (!normalizeLocaleInto(text, &buf, buf.len)) return abi.ERR_INVALID;
    if (state.locale_override) |old| {
        if (c.strcmp(old, @ptrCast(&buf)) == 0) return abi.OK;
    }
    const len = c.strlen(@ptrCast(&buf));
    const raw = c.malloc(len + 1) orelse return abi.ERR_OOM;
    _ = c.memcpy(raw, &buf, len + 1);
    if (state.locale_override) |old| c.free(old);
    state.locale_override = @ptrCast(raw);
    return abi.OK;
}

pub export fn if_mobile_locale() callconv(.c) [*:0]const u8 {
    if (state.locale_override) |loc| return loc;
    if (c.getenv("IF_LOCALE")) |loc| {
        var buf: [36]u8 = undefined;
        if (normalizeLocaleInto(loc, &buf, buf.len)) {
            _ = c.memcpy(&locale_env_override_buf, &buf, c.strlen(@ptrCast(&buf)) + 1);
            return @ptrCast(&locale_env_override_buf);
        }
    }
    if (!locale_env_done) {
        locale_env_done = true;
        locale_env_buf[0] = 0;
        const names = [_][*:0]const u8{ "LC_ALL", "LC_MESSAGES", "LANG", "LANGUAGE" };
        for (names) |name| {
            if (c.getenv(name)) |loc| {
                if (normalizeLocaleInto(loc, &locale_env_buf, locale_env_buf.len)) break;
                locale_env_buf[0] = 0;
            }
        }
    }
    if (locale_env_buf[0] != 0) return @ptrCast(&locale_env_buf);
    return "ja-JP";
}

pub export fn if_mobile_accept_language(buf: ?[*]u8, cap: usize) callconv(.c) usize {
    var dummy: [1]u8 = .{0};
    const out: [*]u8 = buf orelse &dummy;
    const cap_eff: usize = if (buf == null) 0 else cap;
    const loc = if_mobile_locale();
    var lang: [16]u8 = undefined;
    var n: usize = 0;
    while (loc[n] != 0 and loc[n] != '-' and n + 1 < lang.len) : (n += 1) lang[n] = loc[n];
    lang[n] = 0;
    const lang_truncated = loc[n] != 0 and loc[n] != '-';
    const written = if (lang_truncated)
        c.snprintf(out, cap_eff, "%s,en-US;q=0.8,en;q=0.7", loc)
    else if (c.strcmp(loc, @ptrCast(&lang)) == 0)
        c.snprintf(out, cap_eff, "%s,en-US;q=0.8,en;q=0.7", loc)
    else if (sliceEqCi(lang[0..n], "en"))
        c.snprintf(out, cap_eff, "%s,en;q=0.9", loc)
    else
        c.snprintf(out, cap_eff, "%s,%s;q=0.9,en-US;q=0.8,en;q=0.7", loc, @as([*:0]const u8, @ptrCast(&lang)));
    if (written < 0) return 0;
    return @intCast(written);
}

pub export fn if_mobile_set_device(width: f32, height: f32, device_pixel_ratio: f32) callconv(.c) void {
    const new_w = clampF(width, 1, 16384);
    const new_h = clampF(height, 1, 16384);
    const new_dpr = clampF(device_pixel_ratio, 0.5, 4);
    if (new_w == state.device_width and new_h == state.device_height and new_dpr == state.device_pixel_ratio) return;
    const old_w = state.device_width;
    const old_h = state.device_height;
    state.device_width = new_w;
    state.device_height = new_h;
    state.device_pixel_ratio = new_dpr;
    state.orientation_degrees = if (state.device_width > state.device_height) 90 else 0;
    recomputeLayoutPreservingScale(old_w, old_h);
}

pub export fn if_mobile_rotate() callconv(.c) bool {
    const w = state.device_width;
    state.device_width = state.device_height;
    state.device_height = w;
    state.orientation_degrees = if (state.orientation_degrees == 0) 90 else 0;
    recomputeLayoutPreservingScale(state.device_height, state.device_width);
    return true;
}

pub export fn if_mobile_orientation() callconv(.c) c_int {
    return state.orientation_degrees;
}

var viewport_scan_budget: usize = 0;
fn findViewportIn(node_in: ?*abi.Node, depth: usize) bool {
    if (depth > 64) return false;
    if (viewport_scan_budget == 0) return false;
    viewport_scan_budget -= 1;
    const node = node_in orelse return false;
    if (node.type == 1 and node.tag != null) {
        const tag: [*:0]const u8 = node.tag.?;
        if (c.strcasecmp(tag, "meta") == 0) {
            if (if_dom_get_attr(node, "name")) |name| {
                if (c.strcasecmp(name, "viewport") == 0) {
                    const content = if_dom_get_attr(node, "content") orelse "";
                    _ = if_mobile_parse_viewport(content, &state.meta);
                    return true;
                }
            }
        }
        if (c.strcasecmp(tag, "body") == 0) return false;
    }
    var child = node.first_child;
    while (child) |ch| : (child = ch.next_sibling) {
        if (viewport_scan_budget == 0) return false;
        if (findViewportIn(ch, depth + 1)) return true;
    }
    return false;
}

pub export fn if_mobile_scan_document(root: ?*abi.Node) callconv(.c) bool {
    state.meta = .{};
    viewport_scan_budget = 8192;
    const found = findViewportIn(root, 0);
    recomputeLayout();
    return found;
}

pub export fn if_mobile_apply_meta(meta: ?*const ViewportMeta) callconv(.c) void {
    if (meta) |m| state.meta = m.* else state.meta = .{};
    recomputeLayout();
}

pub export fn if_mobile_layout(out: ?*LayoutViewport) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    ensureLayout();
    o.* = state.layout;
    return abi.OK;
}

pub export fn if_mobile_meta(out: ?*ViewportMeta) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = state.meta;
    return abi.OK;
}

pub export fn if_mobile_set_content_size(width: f32, height: f32) callconv(.c) void {
    state.content_width = clampF(width, 0, 1.0e7);
    state.content_height = clampF(height, 0, 1.0e7);
    clampScroll();
}

pub export fn if_mobile_set_scroll(x: f32, y: f32) callconv(.c) void {
    state.scroll_x = x;
    state.scroll_y = y;
    clampScroll();
}

pub export fn if_mobile_scroll_x() callconv(.c) f32 {
    return state.scroll_x;
}

pub export fn if_mobile_scroll_y() callconv(.c) f32 {
    return state.scroll_y;
}

pub export fn if_mobile_set_scale(scale: f32) callconv(.c) f32 {
    ensureLayout();
    const lo = clampF(state.layout.minimum_scale, 0.01, 10);
    const hi = @max(lo, clampF(state.layout.maximum_scale, 0.01, 10));
    state.layout.scale = clampF(scale, lo, hi);
    clampScroll();
    return state.layout.scale;
}

pub export fn if_mobile_text_size_adjust_css() callconv(.c) [*:0]const u8 {
    return "html{-webkit-text-size-adjust:100%;text-size-adjust:100%;}\n";
}

pub export fn if_mobile_parse_text_size_adjust(css: ?[*]const u8, len: usize) callconv(.c) f32 {
    const text = css orelse return -1;
    const needle = "text-size-adjust";
    const scan_len = @min(len, 256 * 1024);
    var result: f32 = -1;
    var hits: usize = 0;
    var i: usize = 0;
    while (i + needle.len <= scan_len) : (i += 1) {
        if (!sliceEqCi(text[i .. i + needle.len], needle)) continue;
        hits += 1;
        if (hits > 64) break;
        var j = i + needle.len;
        const colon_limit = @min(scan_len, j + 64);
        while (j < colon_limit and text[j] != ':' and text[j] != ';' and text[j] != '}') j += 1;
        if (j >= scan_len or text[j] != ':') continue;
        j += 1;
        const space_limit = @min(scan_len, j + 128);
        while (j < space_limit and (text[j] == ' ' or text[j] == '\t' or text[j] == '\n' or text[j] == '\r')) j += 1;
        var end = j;
        const value_limit = @min(scan_len, j + 128);
        while (end < value_limit and text[end] != ';' and text[end] != '}') end += 1;
        var value = trimSlice(text[j..end]);
        if (value.len > 10 and sliceEqCi(value[value.len - 10 ..], "!important")) value = trimSlice(value[0 .. value.len - 10]);
        if (sliceEqCi(value, "none")) {
            result = 100;
            continue;
        }
        if (sliceEqCi(value, "auto")) {
            result = -2;
            continue;
        }
        if (value.len > 0 and value[value.len - 1] == '%') {
            if (parseNumber(value[0 .. value.len - 1])) |v| result = clampF(v, 0, 1000);
        }
    }
    return result;
}

pub export fn if_mobile_screen_to_page(screen_x: f32, screen_y: f32, out_x: ?*f32, out_y: ?*f32) callconv(.c) void {
    const scale = clampF(state.layout.scale, 0.01, 10);
    if (out_x) |o| o.* = clampF(state.scroll_x, -1.0e7, 1.0e7) + clampF(screen_x, -1.0e6, 1.0e6) / scale;
    if (out_y) |o| o.* = clampF(state.scroll_y, -1.0e7, 1.0e7) + clampF(screen_y, -1.0e6, 1.0e6) / scale;
}

pub export fn if_mobile_page_to_screen(page_x: f32, page_y: f32, out_x: ?*f32, out_y: ?*f32) callconv(.c) void {
    const scale = clampF(state.layout.scale, 0.01, 10);
    if (out_x) |o| o.* = (clampF(page_x, -1.0e7, 1.0e7) - clampF(state.scroll_x, -1.0e7, 1.0e7)) * scale;
    if (out_y) |o| o.* = (clampF(page_y, -1.0e7, 1.0e7) - clampF(state.scroll_y, -1.0e7, 1.0e7)) * scale;
}

fn activePointers() usize {
    var n: usize = 0;
    for (&state.pointers) |*p| {
        if (p.active) n += 1;
    }
    return n;
}

fn findPointer(id: c_int) ?*Pointer {
    for (&state.pointers) |*p| {
        if (p.active and p.id == id) return p;
    }
    return null;
}

fn freePointer() ?*Pointer {
    for (&state.pointers) |*p| {
        if (!p.active) return p;
    }
    return null;
}

fn twoPointers(a: **Pointer, b: **Pointer) bool {
    var found: usize = 0;
    for (&state.pointers) |*p| {
        if (!p.active) continue;
        if (found == 0) a.* = p else if (found == 1) b.* = p;
        found += 1;
    }
    return found >= 2;
}

fn fillEvent(out: *TouchEvent, typ: c_int, screen_x: f32, screen_y: f32, now_ms: i64) void {
    out.* = .{};
    out.type = typ;
    if_mobile_screen_to_page(screen_x, screen_y, &out.x, &out.y);
    out.scale = clampF(state.layout.scale, 0.01, 10);
    out.pointer_count = @intCast(activePointers());
    out.timestamp_ms = now_ms;
}

pub export fn if_mobile_touch_feed(action: c_int, pointer_id: c_int, x: f32, y: f32, timestamp_ms: i64, out: ?*TouchEvent) callconv(.c) c_int {
    const o = out orelse return 0;
    o.* = .{};
    o.timestamp_ms = timestamp_ms;
    const sx = clampF(x, -10000, 10000);
    const sy = clampF(y, -10000, 10000);
    switch (action) {
        TOUCH_DOWN => {
            state.flinging = false;
            if (findPointer(pointer_id)) |existing| {
                existing.x = sx;
                existing.y = sy;
                existing.velocity_x = 0;
                existing.velocity_y = 0;
                existing.last_ms = timestamp_ms;
                return 0;
            }
            const p = freePointer() orelse return 0;
            p.* = .{
                .active = true,
                .id = pointer_id,
                .x = sx,
                .y = sy,
                .start_x = sx,
                .start_y = sy,
                .start_ms = timestamp_ms,
                .last_ms = timestamp_ms,
            };
            if (activePointers() == 1) {
                state.scrolling = false;
                state.long_press_fired = false;
            }
            if (activePointers() == 2) {
                var a: *Pointer = undefined;
                var b: *Pointer = undefined;
                if (twoPointers(&a, &b)) {
                    const dx = a.x - b.x;
                    const dy = a.y - b.y;
                    state.pinch_start_distance = sqrtF(dx * dx + dy * dy);
                    state.pinch_start_scale = state.layout.scale;
                    state.pinch_center_x = (a.x + b.x) / 2;
                    state.pinch_center_y = (a.y + b.y) / 2;
                    state.pinch_id_a = a.id;
                    state.pinch_id_b = b.id;
                    state.pinching = true;
                    state.scrolling = false;
                }
            }
            return 0;
        },
        TOUCH_MOVE => {
            const p = findPointer(pointer_id) orelse return 0;
            const dt_ms = timestamp_ms -| p.last_ms;
            const dt: f32 = @floatFromInt(@max(1, dt_ms));
            const dx = sx - p.x;
            const dy = sy - p.y;
            if (dt_ms > 0) {
                p.velocity_x = clampF(dx * 1000.0 / dt, -20000, 20000);
                p.velocity_y = clampF(dy * 1000.0 / dt, -20000, 20000);
            } else {
                p.velocity_x = 0;
                p.velocity_y = 0;
            }
            p.x = sx;
            p.y = sy;
            p.last_ms = timestamp_ms;
            if (state.pinching and activePointers() >= 2 and (pointer_id == state.pinch_id_a or pointer_id == state.pinch_id_b)) {
                const a = findPointer(state.pinch_id_a) orelse return 0;
                const b = findPointer(state.pinch_id_b) orelse return 0;
                const ddx = a.x - b.x;
                const ddy = a.y - b.y;
                const distance = sqrtF(ddx * ddx + ddy * ddy);
                const center_x = (a.x + b.x) / 2;
                const center_y = (a.y + b.y) / 2;
                if (!(state.pinch_start_distance >= 1)) {
                    if (!(distance >= 1)) return 0;
                    state.pinch_start_distance = distance;
                    state.pinch_start_scale = clampF(state.layout.scale, 0.01, 10);
                    state.pinch_center_x = center_x;
                    state.pinch_center_y = center_y;
                    fillEvent(o, EVENT_PINCH, center_x, center_y, timestamp_ms);
                    o.scale = clampF(state.layout.scale, 0.01, 10);
                    return 1;
                }
                const old_scale = state.layout.scale;
                var page_x: f32 = 0;
                var page_y: f32 = 0;
                if_mobile_screen_to_page(center_x, center_y, &page_x, &page_y);
                if (state.layout.user_scalable) {
                    _ = if_mobile_set_scale(state.pinch_start_scale * distance / state.pinch_start_distance);
                }
                state.scroll_x = page_x - center_x / clampF(state.layout.scale, 0.01, 10);
                state.scroll_y = page_y - center_y / clampF(state.layout.scale, 0.01, 10);
                clampScroll();
                fillEvent(o, EVENT_PINCH, center_x, center_y, timestamp_ms);
                o.dx = center_x - state.pinch_center_x;
                o.dy = center_y - state.pinch_center_y;
                o.scale = clampF(state.layout.scale, 0.01, 10);
                _ = old_scale;
                state.pinch_center_x = center_x;
                state.pinch_center_y = center_y;
                return 1;
            }
            if (activePointers() != 1) return 0;
            const total_dx = sx - p.start_x;
            const total_dy = sy - p.start_y;
            if (!state.scrolling and sqrtF(total_dx * total_dx + total_dy * total_dy) < 10) return 0;
            if (!state.scrolling) state.last_tap_ms = -10000;
            state.scrolling = true;
            const scale = clampF(state.layout.scale, 0.01, 10);
            const before_x = state.scroll_x;
            const before_y = state.scroll_y;
            state.scroll_x -= dx / scale;
            state.scroll_y -= dy / scale;
            clampScroll();
            fillEvent(o, EVENT_SCROLL, sx, sy, timestamp_ms);
            o.dx = state.scroll_x - before_x;
            o.dy = state.scroll_y - before_y;
            o.velocity_x = p.velocity_x / scale;
            o.velocity_y = p.velocity_y / scale;
            return 1;
        },
        TOUCH_UP, TOUCH_CANCEL => {
            const p = findPointer(pointer_id) orelse return 0;
            const was_pinching = state.pinching;
            const was_scrolling = state.scrolling;
            const duration = timestamp_ms -| p.start_ms;
            const total_dx = sx - p.start_x;
            const total_dy = sy - p.start_y;
            const distance = sqrtF(total_dx * total_dx + total_dy * total_dy);
            const velocity_x = p.velocity_x;
            const velocity_y = p.velocity_y;
            const velocity_age_ms = timestamp_ms -| p.last_ms;
            const was_pinch_pair = was_pinching and (pointer_id == state.pinch_id_a or pointer_id == state.pinch_id_b);
            p.active = false;
            if (activePointers() < 2) state.pinching = false;
            if (activePointers() == 0) state.scrolling = false;
            if (was_pinch_pair and activePointers() >= 2) {
                var a: *Pointer = undefined;
                var b: *Pointer = undefined;
                if (twoPointers(&a, &b)) {
                    const dx = a.x - b.x;
                    const dy = a.y - b.y;
                    state.pinch_start_distance = sqrtF(dx * dx + dy * dy);
                    state.pinch_start_scale = state.layout.scale;
                    state.pinch_center_x = (a.x + b.x) / 2;
                    state.pinch_center_y = (a.y + b.y) / 2;
                    state.pinch_id_a = a.id;
                    state.pinch_id_b = b.id;
                    state.pinching = true;
                }
                if (action == TOUCH_CANCEL) return 0;
                fillEvent(o, EVENT_PINCH_END, sx, sy, timestamp_ms);
                return 1;
            }
            if (was_pinch_pair and activePointers() == 1) {
                for (&state.pointers) |*rest| {
                    if (!rest.active) continue;
                    rest.start_x = rest.x;
                    rest.start_y = rest.y;
                    rest.start_ms = timestamp_ms;
                    rest.velocity_x = 0;
                    rest.velocity_y = 0;
                }
                state.scrolling = false;
                state.long_press_fired = true;
            }
            if (action == TOUCH_CANCEL) {
                state.last_tap_ms = -10000;
                return 0;
            }
            if (was_pinch_pair) {
                state.last_tap_ms = -10000;
                fillEvent(o, EVENT_PINCH_END, sx, sy, timestamp_ms);
                return 1;
            }
            if (activePointers() != 0) return 0;
            if (was_scrolling) {
                const scale = clampF(state.layout.scale, 0.01, 10);
                if (velocity_age_ms >= 0 and velocity_age_ms <= 100 and sqrtF(velocity_x * velocity_x + velocity_y * velocity_y) > 120) {
                    state.flinging = true;
                    state.fling_velocity_x = -velocity_x / scale;
                    state.fling_velocity_y = -velocity_y / scale;
                    state.fling_last_ms = timestamp_ms;
                    fillEvent(o, EVENT_FLING, sx, sy, timestamp_ms);
                    o.velocity_x = state.fling_velocity_x;
                    o.velocity_y = state.fling_velocity_y;
                    return 1;
                }
                fillEvent(o, EVENT_SCROLL_END, sx, sy, timestamp_ms);
                return 1;
            }
            if (duration >= 0 and duration <= 500 and distance < 10 and !state.long_press_fired) {
                const tap_dx = sx - state.last_tap_x;
                const tap_dy = sy - state.last_tap_y;
                if (timestamp_ms -| state.last_tap_ms >= 0 and timestamp_ms -| state.last_tap_ms <= 300 and sqrtF(tap_dx * tap_dx + tap_dy * tap_dy) < 40) {
                    state.last_tap_ms = -10000;
                    if (state.layout.user_scalable) {
                        var page_x: f32 = 0;
                        var page_y: f32 = 0;
                        if_mobile_screen_to_page(sx, sy, &page_x, &page_y);
                        const target = if (state.layout.scale > state.layout.minimum_scale + 0.01 and state.layout.scale > 1.01)
                            @max(state.layout.minimum_scale, @min(1.0, state.layout.maximum_scale))
                        else
                            clampF(@max(2.0, state.layout.scale * 2), state.layout.minimum_scale, state.layout.maximum_scale);
                        _ = if_mobile_set_scale(target);
                        state.scroll_x = page_x - sx / clampF(state.layout.scale, 0.01, 10);
                        state.scroll_y = page_y - sy / clampF(state.layout.scale, 0.01, 10);
                        clampScroll();
                    }
                    fillEvent(o, EVENT_DOUBLE_TAP, sx, sy, timestamp_ms);
                    return 1;
                }
                state.last_tap_ms = timestamp_ms;
                state.last_tap_x = sx;
                state.last_tap_y = sy;
                fillEvent(o, EVENT_TAP, sx, sy, timestamp_ms);
                return 1;
            }
            return 0;
        },
        else => return 0,
    }
}

pub export fn if_mobile_touch_poll(now_ms: i64, out: ?*TouchEvent) callconv(.c) c_int {
    const o = out orelse return 0;
    o.* = .{};
    o.timestamp_ms = now_ms;
    if (activePointers() == 1 and !state.scrolling and !state.long_press_fired) {
        for (&state.pointers) |*p| {
            if (!p.active) continue;
            const dx = p.x - p.start_x;
            const dy = p.y - p.start_y;
            if (now_ms -| p.start_ms >= 500 and sqrtF(dx * dx + dy * dy) < 10) {
                state.long_press_fired = true;
                state.last_tap_ms = -10000;
                fillEvent(o, EVENT_LONG_PRESS, p.x, p.y, now_ms);
                return 1;
            }
        }
    }
    if (state.flinging) {
        if (!(state.fling_velocity_x >= -1.0e6 and state.fling_velocity_x <= 1.0e6)) state.fling_velocity_x = 0;
        if (!(state.fling_velocity_y >= -1.0e6 and state.fling_velocity_y <= 1.0e6)) state.fling_velocity_y = 0;
        if (!(state.scroll_x >= -1.0e7 and state.scroll_x <= 1.0e7)) state.scroll_x = clampF(state.scroll_x, -1.0e7, 1.0e7);
        if (!(state.scroll_y >= -1.0e7 and state.scroll_y <= 1.0e7)) state.scroll_y = clampF(state.scroll_y, -1.0e7, 1.0e7);
        const dt_ms = now_ms -| state.fling_last_ms;
        if (dt_ms <= 0) return 0;
        const dt: f32 = @as(f32, @floatFromInt(@min(dt_ms, 100))) / 1000.0;
        state.fling_last_ms = now_ms;
        const before_x = state.scroll_x;
        const before_y = state.scroll_y;
        state.scroll_x += state.fling_velocity_x * dt;
        state.scroll_y += state.fling_velocity_y * dt;
        clampScroll();
        var decay: f32 = 1.0;
        var remaining = dt;
        while (remaining > 0) {
            const step = @min(remaining, 0.016);
            decay *= 0.92;
            remaining -= step;
        }
        state.fling_velocity_x *= decay;
        state.fling_velocity_y *= decay;
        const speed = sqrtF(state.fling_velocity_x * state.fling_velocity_x + state.fling_velocity_y * state.fling_velocity_y);
        const moved = absF(state.scroll_x - before_x) + absF(state.scroll_y - before_y);
        if (speed < 8 or moved < 0.01) state.flinging = false;
        fillEvent(o, if (state.flinging) EVENT_FLING else EVENT_SCROLL_END, state.device_width / 2, state.device_height / 2, now_ms);
        o.dx = state.scroll_x - before_x;
        o.dy = state.scroll_y - before_y;
        o.velocity_x = state.fling_velocity_x;
        o.velocity_y = state.fling_velocity_y;
        return 1;
    }
    return 0;
}

pub export fn if_mobile_visible_size(out_width: ?*f32, out_height: ?*f32) callconv(.c) void {
    ensureLayout();
    const scale = clampF(state.layout.scale, 0.01, 10);
    if (out_width) |o| o.* = clampF(@min(state.layout.layout_width, state.layout.device_width / scale), 0, 65536);
    if (out_height) |o| o.* = clampF(@min(state.layout.layout_height, state.layout.device_height / scale), 0, 65536);
}

pub export fn if_mobile_output_size(out_width: ?*c_int, out_height: ?*c_int, out_effective_ratio: ?*f32) callconv(.c) c_int {
    var visible_w: f32 = 0;
    var visible_h: f32 = 0;
    if_mobile_visible_size(&visible_w, &visible_h);
    visible_w = clampF(visible_w, 0, 65536);
    visible_h = clampF(visible_h, 0, 65536);
    var ratio = state.layout.scale * state.layout.device_pixel_ratio;
    if (state.mode != MODE_MOBILE) ratio = state.layout.device_pixel_ratio;
    ratio = clampF(ratio, 0.05, 16);
    var w: usize = @intFromFloat(@round(visible_w * ratio));
    var h: usize = @intFromFloat(@round(visible_h * ratio));
    if (w < 1) w = 1;
    if (h < 1) h = 1;
    while (@as(u64, w) * @as(u64, h) > max_output_pixels and ratio > 0.05) {
        ratio *= 0.8;
        w = @max(1, @as(usize, @intFromFloat(@round(visible_w * ratio))));
        h = @max(1, @as(usize, @intFromFloat(@round(visible_h * ratio))));
    }
    if (@as(u64, w) * @as(u64, h) > max_output_pixels) {
        const fit = sqrtF(@as(f32, @floatFromInt(max_output_pixels)) / @as(f32, @floatFromInt(@as(u64, w) * @as(u64, h))));
        ratio *= fit;
        w = @max(1, @as(usize, @intFromFloat(@floor(@as(f32, @floatFromInt(w)) * fit))));
        h = @max(1, @as(usize, @intFromFloat(@floor(@as(f32, @floatFromInt(h)) * fit))));
        if (w > max_output_pixels / h) w = max_output_pixels / h;
    }
    if (out_width) |o| o.* = @intCast(w);
    if (out_height) |o| o.* = @intCast(h);
    if (out_effective_ratio) |o| o.* = ratio;
    return abi.OK;
}

fn channel(px: u32, shift: u5) f32 {
    return @floatFromInt((px >> shift) & 0xFF);
}

pub export fn if_mobile_resample(src: ?[*]const u32, src_width: c_int, src_height: c_int, dst: ?[*]u32, dst_width: c_int, dst_height: c_int) callconv(.c) c_int {
    const s = src orelse return abi.ERR_INVALID;
    const d = dst orelse return abi.ERR_INVALID;
    if (src_width <= 0 or src_height <= 0 or dst_width <= 0 or dst_height <= 0) return abi.ERR_INVALID;
    const sw: usize = @intCast(src_width);
    const sh: usize = @intCast(src_height);
    const dw: usize = @intCast(dst_width);
    const dh: usize = @intCast(dst_height);
    if (sw > max_output_pixels / sh or dw > max_output_pixels / dh) return abi.ERR_INVALID;
    if (sw == dw and sh == dh) {
        if (@intFromPtr(d) != @intFromPtr(s)) _ = c.memmove(d, s, sw * sh * 4);
        return abi.OK;
    }
    const src_begin = @intFromPtr(s);
    const src_end = src_begin + sw * sh * @sizeOf(u32);
    const dst_begin = @intFromPtr(d);
    const dst_end = dst_begin + dw * dh * @sizeOf(u32);
    if (dst_begin < src_end and src_begin < dst_end) return abi.ERR_INVALID;
    const x_step: i64 = @intCast((@as(u64, sw) << 16) / @as(u64, dw));
    const x_start: i64 = @divTrunc(x_step, 2) - 32768;
    const y_ratio: f32 = @as(f32, @floatFromInt(sh)) / @as(f32, @floatFromInt(dh));
    for (0..dh) |dy| {
        const src_y = (@as(f32, @floatFromInt(dy)) + 0.5) * y_ratio - 0.5;
        const y0f = @floor(src_y);
        const y0: i64 = @intFromFloat(y0f);
        const fy = src_y - y0f;
        const ya: usize = if (y0 < 0) 0 else if (y0 >= @as(i64, @intCast(sh))) sh - 1 else @intCast(y0);
        const yb: usize = if (y0 + 1 < 0) 0 else if (y0 + 1 >= @as(i64, @intCast(sh))) sh - 1 else @intCast(y0 + 1);
        var x_acc: i64 = x_start;
        for (0..dw) |dx| {
            const x_fixed = x_acc;
            x_acc += x_step;
            const x0: i64 = x_fixed >> 16;
            const fx = @as(f32, @floatFromInt(x_fixed & 0xFFFF)) / 65536.0;
            const xa: usize = if (x0 < 0) 0 else if (x0 >= @as(i64, @intCast(sw))) sw - 1 else @intCast(x0);
            const xb: usize = if (x0 + 1 < 0) 0 else if (x0 + 1 >= @as(i64, @intCast(sw))) sw - 1 else @intCast(x0 + 1);
            const p00 = s[ya * sw + xa];
            const p10 = s[ya * sw + xb];
            const p01 = s[yb * sw + xa];
            const p11 = s[yb * sw + xb];
            const weights = [4]f32{ (1 - fx) * (1 - fy), fx * (1 - fy), (1 - fx) * fy, fx * fy };
            const corners = [4]u32{ p00, p10, p01, p11 };
            var alpha_out: f32 = 0;
            for (0..4) |ci| alpha_out += channel(corners[ci], 0) * weights[ci];
            var px: u32 = 0;
            const shifts = [_]u5{ 24, 16, 8 };
            for (shifts) |shift| {
                var premul: f32 = 0;
                for (0..4) |ci| premul += channel(corners[ci], shift) * channel(corners[ci], 0) / 255.0 * weights[ci];
                const value = if (alpha_out > 0) premul * 255.0 / alpha_out else 0;
                const byte: u32 = @intFromFloat(clampF(@round(value), 0, 255));
                px |= byte << shift;
            }
            px |= @as(u32, @intFromFloat(clampF(@round(alpha_out), 0, 255)));
            d[dy * dw + dx] = px;
        }
    }
    return abi.OK;
}

pub export fn if_mobile_js_prelude(buf: ?[*]u8, cap: usize) callconv(.c) usize {
    var dummy: [1]u8 = .{0};
    const out: [*]u8 = buf orelse &dummy;
    const cap_eff: usize = if (buf == null) 0 else cap;
    ensureLayout();
    const ua_raw = if_mobile_user_agent();
    var ua_buf: [2048]u8 = undefined;
    var ua_len: usize = 0;
    {
        var i: usize = 0;
        while (ua_raw[i] != 0 and ua_len + 6 < ua_buf.len) : (i += 1) {
            const ch = ua_raw[i];
            if (ch == '\\' or ch == '\'') {
                ua_buf[ua_len] = '\\';
                ua_len += 1;
                ua_buf[ua_len] = ch;
                ua_len += 1;
            } else if (ch < 0x20 or ch == 0x7f) {
                const hex = "0123456789abcdef";
                ua_buf[ua_len] = '\\';
                ua_buf[ua_len + 1] = 'x';
                ua_buf[ua_len + 2] = hex[ch >> 4];
                ua_buf[ua_len + 3] = hex[ch & 15];
                ua_len += 4;
            } else {
                ua_buf[ua_len] = ch;
                ua_len += 1;
            }
        }
        ua_buf[ua_len] = 0;
    }
    const ua: [*:0]const u8 = @ptrCast(&ua_buf);
    var layout = state.layout;
    if (!(layout.device_width > 0) or layout.device_width > 100000) layout.device_width = if (state.device_width > 0) state.device_width else 800;
    if (!(layout.device_height > 0) or layout.device_height > 100000) layout.device_height = if (state.device_height > 0) state.device_height else 600;
    if (!(layout.layout_width > 0) or layout.layout_width > 100000) layout.layout_width = layout.device_width;
    if (!(layout.layout_height > 0) or layout.layout_height > 100000) layout.layout_height = layout.device_height;
    layout.scale = clampF(layout.scale, 0.01, 10);
    layout.device_pixel_ratio = clampF(layout.device_pixel_ratio, 0.5, 4);
    const touch_points: c_int = if (state.mode == MODE_MOBILE) 5 else 0;
    const coarse: [*:0]const u8 = if (state.mode == MODE_MOBILE) "coarse" else "fine";
    const platform: [*:0]const u8 = if (state.mode == MODE_MOBILE) "Linux armv8l" else "Linux x86_64";
    const written = c.snprintf(out, cap_eff,
        "(function(){var ua='%s';try{Object.defineProperty(navigator,'userAgent',{get:function(){return ua;}});}catch(e){try{navigator.userAgent=ua;}catch(e2){}}try{Object.defineProperty(navigator,'platform',{get:function(){return '%s';}});}catch(e){}try{Object.defineProperty(navigator,'language',{get:function(){return '%s';}});Object.defineProperty(navigator,'languages',{get:function(){return ['%s','en-US','en'];}});}catch(e){}try{Object.defineProperty(navigator,'maxTouchPoints',{get:function(){return %d;}});}catch(e){}try{Object.defineProperty(navigator,'userAgentData',{get:function(){return{brands:[{brand:'Chromium',version:'138'},{brand:'Illca',version:'0.1'}],mobile:%s,platform:'%s',getHighEntropyValues:function(h){return Promise.resolve({brands:this.brands,mobile:this.mobile,platform:this.platform,model:'%s',platformVersion:'14',architecture:'arm',bitness:'64'});}};}});}catch(e){}window.devicePixelRatio=%.4f;window.innerWidth=%d;window.innerHeight=%d;window.outerWidth=%d;window.outerHeight=%d;window.screenX=0;window.screenY=0;window.orientation=%d;window.screen={width:%d,height:%d,availWidth:%d,availHeight:%d,colorDepth:24,pixelDepth:24,orientation:{angle:%d,type:'%s',addEventListener:function(){},removeEventListener:function(){}}};window.visualViewport={width:%.2f,height:%.2f,scale:%.4f,offsetLeft:0,offsetTop:0,pageLeft:%.2f,pageTop:%.2f,addEventListener:function(){},removeEventListener:function(){}};try{var G=globalThis;var def=function(k,v){try{Object.defineProperty(G,k,{value:v,configurable:true,writable:true});}catch(e){try{G[k]=v;}catch(e2){}}};def('innerWidth',window.innerWidth);def('innerHeight',window.innerHeight);def('outerWidth',window.outerWidth);def('outerHeight',window.outerHeight);def('devicePixelRatio',window.devicePixelRatio);def('screen',window.screen);def('visualViewport',window.visualViewport);def('orientation',window.orientation);window.__ifDef=def;}catch(e){}if(%s){window.ontouchstart=null;window.ontouchmove=null;window.ontouchend=null;}var __ifPtr='%s';var __ifHov='%s';try{var __ifMf=globalThis.__if_media_env_set;if(typeof __ifMf===\"function\")__ifMf({hover:__ifHov,anyHover:__ifHov,pointer:__ifPtr,anyPointer:__ifPtr});}catch(e){}if(typeof window.matchMedia!==\"function\"){window.matchMedia=function(q){var s=String(q).toLowerCase();function one(part){part=part.trim();if(!part)return false;var neg=false;if(part.indexOf('not ')===0){neg=true;part=part.slice(4).trim();}if(part.indexOf('only ')===0)part=part.slice(5).trim();var ok=true;var terms=part.split(' and ');for(var i=0;i<terms.length;i++){var t=terms[i].trim();if(t==='all'||t==='screen')continue;if(t==='print'||t==='speech'){ok=false;continue;}if(t.charAt(0)!=='('||t.charAt(t.length-1)!==')'){ok=false;continue;}var inner=t.slice(1,t.length-1);var ci=inner.indexOf(':');var f=(ci>=0?inner.slice(0,ci):inner).trim();var v=(ci>=0?inner.slice(ci+1):'').trim();var num=parseFloat(v);if(v.indexOf('em')>=0)num*=16;var W=window.innerWidth,H=window.innerHeight;if(f==='max-width'||f==='max-device-width')ok=ok&&W<=num;else if(f==='min-width'||f==='min-device-width')ok=ok&&W>=num;else if(f==='width')ok=ok&&W===num;else if(f==='max-height')ok=ok&&H<=num;else if(f==='min-height')ok=ok&&H>=num;else if(f==='height')ok=ok&&H===num;else if(f==='orientation')ok=ok&&((v==='portrait')===(H>=W));else if(f==='pointer')ok=ok&&v===__ifPtr;else if(f==='hover')ok=ok&&v===__ifHov;else if(f==='prefers-color-scheme')ok=ok&&v==='light';else if(f==='prefers-reduced-motion')ok=ok&&v!=='reduce';else ok=false;}return neg?!ok:ok;}var m=false;try{var parts=s.split(',');for(var j=0;j<parts.length;j++)if(one(parts[j]))m=true;}catch(e){}return{matches:m,media:String(q),onchange:null,addEventListener:function(){},removeEventListener:function(){},addListener:function(){},removeListener:function(){},dispatchEvent:function(){return false;}};};try{matchMedia=window.matchMedia;}catch(e){}}try{innerWidth=window.innerWidth;innerHeight=window.innerHeight;outerWidth=window.outerWidth;outerHeight=window.outerHeight;devicePixelRatio=window.devicePixelRatio;screen=window.screen;visualViewport=window.visualViewport;}catch(e){}})();",
        ua,
        platform,
        if_mobile_locale(),
        if_mobile_locale(),
        touch_points,
        @as([*:0]const u8, if (state.mode == MODE_MOBILE) "true" else "false"),
        @as([*:0]const u8, if (state.mode == MODE_MOBILE) "Android" else "Linux"),
        @as([*:0]const u8, if (state.mode == MODE_MOBILE) "Pixel 8" else ""),
        @as(f64, layout.device_pixel_ratio),
        @as(c_int, @intFromFloat(@round(layout.layout_width))),
        @as(c_int, @intFromFloat(@round(layout.layout_height))),
        @as(c_int, @intFromFloat(@round(layout.device_width))),
        @as(c_int, @intFromFloat(@round(layout.device_height))),
        state.orientation_degrees,
        @as(c_int, @intFromFloat(@round(layout.device_width))),
        @as(c_int, @intFromFloat(@round(layout.device_height))),
        @as(c_int, @intFromFloat(@round(layout.device_width))),
        @as(c_int, @intFromFloat(@round(layout.device_height))),
        state.orientation_degrees,
        @as([*:0]const u8, if (state.orientation_degrees == 0) "portrait-primary" else "landscape-primary"),
        @as(f64, layout.device_width / layout.scale),
        @as(f64, layout.device_height / layout.scale),
        @as(f64, layout.scale),
        @as(f64, if (state.scroll_x > -1000000 and state.scroll_x < 1000000) state.scroll_x else 0),
        @as(f64, if (state.scroll_y > -1000000 and state.scroll_y < 1000000) state.scroll_y else 0),
        @as([*:0]const u8, if (state.mode == MODE_MOBILE) "true" else "false"),
        coarse,
        @as([*:0]const u8, if (state.mode == MODE_MOBILE) "none" else "hover"),
    );
    if (written < 0) return 0;
    return @intCast(written);
}

pub export fn if_mobile_settings_save(buf: ?[*]u8, cap: usize) callconv(.c) usize {
    var dummy: [1]u8 = .{0};
    const out: [*]u8 = buf orelse &dummy;
    const cap_eff: usize = if (buf == null) 0 else cap;
    ensureLayout();
    const ua: [*:0]const u8 = if (state.user_agent_override) |v| v else "";
    const loc: [*:0]const u8 = if (state.locale_override) |v| v else "";
    const written = c.snprintf(out, cap_eff, "mode=%d\ndevice_width=%.4f\ndevice_height=%.4f\ndpr=%.4f\nscale=%.6f\nscroll_x=%.4f\nscroll_y=%.4f\nlocale=%s\nuser_agent=%s\n", state.mode, @as(f64, clampF(state.device_width, 1, 16384)), @as(f64, clampF(state.device_height, 1, 16384)), @as(f64, clampF(state.device_pixel_ratio, 0.5, 4)), @as(f64, clampF(state.layout.scale, 0.01, 10)), @as(f64, clampF(state.scroll_x, 0, 1.0e7)), @as(f64, clampF(state.scroll_y, 0, 1.0e7)), loc, ua);
    if (written < 0) return 0;
    return @intCast(written);
}
pub export fn if_mobile_settings_load(text: ?[*:0]const u8) callconv(.c) c_int {
    const src = text orelse return abi.ERR_INVALID;
    const len = boundedLen(src, 8192);
    if (len >= 8192) return abi.ERR_INVALID;
    var mode: ?c_int = null;
    var dw: ?f32 = null;
    var dh: ?f32 = null;
    var dpr: ?f32 = null;
    var scale: ?f32 = null;
    var sx: ?f32 = null;
    var sy: ?f32 = null;
    var locale_value: ?[]const u8 = null;
    var ua_value: ?[]const u8 = null;
    var pos: usize = 0;
    while (pos < len) {
        var end = pos;
        while (end < len and src[end] != '\n') end += 1;
        const line = trimSlice(src[pos..end]);
        pos = end + 1;
        if (line.len == 0) continue;
        var eq: ?usize = null;
        for (0..line.len) |i| {
            if (line[i] == '=') {
                eq = i;
                break;
            }
        }
        const at = eq orelse return abi.ERR_INVALID;
        const key = trimSlice(line[0..at]);
        const value = trimSlice(line[at + 1 ..]);
        if (sliceEqCi(key, "locale")) {
            if (value.len >= 64) return abi.ERR_INVALID;
            locale_value = value;
        } else if (sliceEqCi(key, "user_agent")) {
            if (value.len >= 1025) return abi.ERR_INVALID;
            ua_value = value;
        } else if (sliceEqCi(key, "mode")) {
            mode = if (sliceEqCi(value, "1")) MODE_MOBILE else if (sliceEqCi(value, "0")) MODE_DESKTOP else return abi.ERR_INVALID;
        } else if (sliceEqCi(key, "device_width")) {
            const v = parseNumber(value) orelse return abi.ERR_INVALID;
            if (!(v > 0)) return abi.ERR_INVALID;
            dw = v;
        } else if (sliceEqCi(key, "device_height")) {
            const v = parseNumber(value) orelse return abi.ERR_INVALID;
            if (!(v > 0)) return abi.ERR_INVALID;
            dh = v;
        } else if (sliceEqCi(key, "dpr")) {
            const v = parseNumber(value) orelse return abi.ERR_INVALID;
            if (!(v > 0)) return abi.ERR_INVALID;
            dpr = v;
        } else if (sliceEqCi(key, "scale")) {
            const v = parseNumber(value) orelse return abi.ERR_INVALID;
            if (!(v > 0)) return abi.ERR_INVALID;
            scale = v;
        } else if (sliceEqCi(key, "scroll_x")) {
            sx = parseNumber(value) orelse return abi.ERR_INVALID;
        } else if (sliceEqCi(key, "scroll_y")) {
            sy = parseNumber(value) orelse return abi.ERR_INVALID;
        } else {
            continue;
        }
    }
    if (locale_value) |value| {
        if (value.len > 0) {
            var vbuf: [64]u8 = undefined;
            _ = c.memcpy(&vbuf, value.ptr, value.len);
            vbuf[value.len] = 0;
            var norm: [36]u8 = undefined;
            if (!normalizeLocaleInto(@ptrCast(&vbuf), &norm, norm.len)) return abi.ERR_INVALID;
        }
    }
    if (ua_value) |value| {
        if (value.len > 0) {
            var vbuf: [1025]u8 = undefined;
            _ = c.memcpy(&vbuf, value.ptr, value.len);
            vbuf[value.len] = 0;
            if (!uaValid(@ptrCast(&vbuf), value.len)) return abi.ERR_INVALID;
        }
    }
    var new_locale: ?[*:0]u8 = null;
    var new_ua: ?[*:0]u8 = null;
    if (locale_value) |value| {
        if (value.len > 0) {
            var vbuf: [64]u8 = undefined;
            _ = c.memcpy(&vbuf, value.ptr, value.len);
            vbuf[value.len] = 0;
            var norm: [36]u8 = undefined;
            if (!normalizeLocaleInto(@ptrCast(&vbuf), &norm, norm.len)) return abi.ERR_INVALID;
            const nlen = c.strlen(@ptrCast(&norm));
            const raw = c.malloc(nlen + 1) orelse return abi.ERR_OOM;
            _ = c.memcpy(raw, &norm, nlen + 1);
            new_locale = @ptrCast(raw);
        }
    }
    if (ua_value) |value| {
        if (value.len > 0) {
            const raw = c.malloc(value.len + 1) orelse {
                if (new_locale) |v| c.free(v);
                return abi.ERR_OOM;
            };
            _ = c.memcpy(raw, value.ptr, value.len);
            @as([*]u8, @ptrCast(raw))[value.len] = 0;
            new_ua = @ptrCast(raw);
        }
    }
    if (locale_value != null) {
        if (state.locale_override) |old| c.free(old);
        state.locale_override = new_locale;
    }
    if (ua_value != null) {
        if (state.user_agent_override) |old| c.free(old);
        state.user_agent_override = new_ua;
    }
    if (dw != null or dh != null or dpr != null) {
        if_mobile_set_device(dw orelse state.device_width, dh orelse state.device_height, dpr orelse state.device_pixel_ratio);
    }
    if (mode) |m| if_mobile_set_mode(m);
    if (scale) |v| _ = if_mobile_set_scale(v);
    if (sx != null or sy != null) if_mobile_set_scroll(sx orelse state.scroll_x, sy orelse state.scroll_y);
    return abi.OK;
}
