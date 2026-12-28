const abi = @import("abi.zig");
const c = abi.c;

const InputEvent = extern struct {
    type: c_int,
    timestamp_ms: i64,
    x: f32,
    y: f32,
    button: c_int,
    buttons: c_int,
    key_code: c_int,
    codepoint: u32,
    modifiers: c_int,
    delta_x: f32,
    delta_y: f32,
    delta_mode: c_int,
    pointer_id: c_int,
    pressure: f32,
    repeat: bool,
};
const Ime = extern struct {
    state: c_int,
    len: usize,
    cursor: usize,
    update_count: c_int,
    text: [256]u8,
    committed: [256]u8,
    committed_len: usize,
};
const HitBox = extern struct {
    x: f32,
    y: f32,
    w: f32,
    h: f32,
    id: c_int,
    z: c_int,
    visible: bool,
    pointer_events_none: bool,
};
const GestureEvent = extern struct {
    type: c_int,
    x: f32,
    y: f32,
    dx: f32,
    dy: f32,
    velocity: f32,
    scale: f32,
    duration_ms: i64,
};
const Gesture = extern struct {
    active_count: c_int,
    primary_id: c_int,
    second_id: c_int,
    start_x: f32,
    start_y: f32,
    last_x: f32,
    last_y: f32,
    second_x: f32,
    second_y: f32,
    start_time: i64,
    last_tap_time: i64,
    last_tap_x: f32,
    last_tap_y: f32,
    long_press_fired: bool,
    panning: bool,
    pinch_active: bool,
    pinch_start_dist: f32,
    pinch_last_scale: f32,
};

const GESTURE_NONE: c_int = 0;
const GESTURE_TAP: c_int = 1;
const GESTURE_DOUBLE_TAP: c_int = 2;
const GESTURE_LONG_PRESS: c_int = 3;
const GESTURE_PAN: c_int = 4;
const GESTURE_SWIPE_LEFT: c_int = 5;
const GESTURE_SWIPE_RIGHT: c_int = 6;
const GESTURE_SWIPE_UP: c_int = 7;
const GESTURE_SWIPE_DOWN: c_int = 8;
const GESTURE_PINCH_IN: c_int = 9;
const GESTURE_PINCH_OUT: c_int = 10;

fn boundedLen(text: [*:0]const u8, cap: usize) usize {
    var n: usize = 0;
    while (n < cap and text[n] != 0) n += 1;
    return n;
}
fn bufAppend(out: *abi.Buf, data: [*]const u8, n: usize) bool {
    if (out.cap > 8 * 1024 * 1024) return false;
    if (out.len > out.cap) return false;
    if (out.cap > 0 and out.data == null) return false;
    if (n == 0) return true;
    if (n > 4 * 1024 * 1024 or out.len > 4 * 1024 * 1024 - n) return false;
    if (out.len + n + 1 > out.cap) {
        var cap: usize = if (out.cap == 0) 64 else out.cap;
        while (cap < out.len + n + 1) cap *= 2;
        if (out.data) |old| {
            const old_begin = @intFromPtr(old);
            const data_begin = @intFromPtr(data);
            if (data_begin >= old_begin and data_begin < old_begin + out.cap) return false;
        }
        const raw = c.realloc(out.data, cap) orelse return false;
        out.data = @ptrCast(raw);
        out.cap = cap;
    }
    const dst = out.data orelse return false;
    _ = c.memmove(dst + out.len, data, n);
    out.len += n;
    dst[out.len] = 0;
    return true;
}
fn absF(v: f32) f32 {
    if (v < 0) return -v;
    return v;
}
fn dist(x1: f32, y1: f32, x2: f32, y2: f32) f32 {
    const dx = x2 - x1;
    const dy = y2 - y1;
    if (!(dx == dx) or !(dy == dy)) return 0;
    const ax = @min(absF(dx), 1.0e6);
    const ay = @min(absF(dy), 1.0e6);
    const m = @max(ax, ay);
    if (m == 0) return 0;
    const sx = ax / m;
    const sy = ay / m;
    var guess: f32 = 1;
    const target = sx * sx + sy * sy;
    var i: usize = 0;
    while (i < 12) : (i += 1) {
        guess = (guess + target / guess) / 2;
    }
    return guess * m;
}
fn saneCoord(v: f32) f32 {
    if (!(v == v)) return 0;
    if (v > 1.0e6) return 1.0e6;
    if (v < -1.0e6) return -1.0e6;
    return v;
}
export fn if_input_key_name(key_code: c_int, codepoint: u32) callconv(.c) [*:0]const u8 {
    const named: ?[*:0]const u8 = switch (key_code) {
        8 => "Backspace",
        9 => "Tab",
        13 => "Enter",
        16 => "Shift",
        17 => "Control",
        18 => "Alt",
        27 => "Escape",
        32 => "Space",
        33 => "PageUp",
        34 => "PageDown",
        35 => "End",
        36 => "Home",
        37 => "ArrowLeft",
        38 => "ArrowUp",
        39 => "ArrowRight",
        40 => "ArrowDown",
        45 => "Insert",
        46 => "Delete",
        91 => "Meta",
        112 => "F1",
        113 => "F2",
        114 => "F3",
        115 => "F4",
        116 => "F5",
        117 => "F6",
        118 => "F7",
        119 => "F8",
        120 => "F9",
        121 => "F10",
        122 => "F11",
        123 => "F12",
        else => null,
    };
    if (named) |n| return n;
    if (codepoint >= 'a' and codepoint <= 'z') {
        const letters = [_][*:0]const u8{ "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z" };
        return letters[codepoint - 'a'];
    }
    if (codepoint >= 'A' and codepoint <= 'Z') {
        const letters = [_][*:0]const u8{ "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z" };
        return letters[codepoint - 'A'];
    }
    if (codepoint >= '0' and codepoint <= '9') {
        const digits = [_][*:0]const u8{ "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" };
        return digits[codepoint - '0'];
    }
    if (key_code >= 'A' and key_code <= 'Z') {
        const letters = [_][*:0]const u8{ "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z" };
        return letters[@intCast(key_code - 'A')];
    }
    if (key_code >= '0' and key_code <= '9') {
        const digits = [_][*:0]const u8{ "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" };
        return digits[@intCast(key_code - '0')];
    }
    return "Unidentified";
}
export fn if_input_is_printable(codepoint: u32) callconv(.c) bool {
    if (codepoint < 0x20) return false;
    if (codepoint >= 0x7F and codepoint <= 0x9F) return false;
    if (codepoint > 0x10FFFF) return false;
    if (codepoint >= 0xD800 and codepoint <= 0xDFFF) return false;
    if (codepoint == 0xFFFD) return false;
    return true;
}
fn lowerAsciiCp(cp: u32) u32 {
    if (cp >= 'A' and cp <= 'Z') return cp + 32;
    return cp;
}
export fn if_input_is_shortcut(event: ?*const InputEvent, modifiers: c_int, codepoint: u32) callconv(.c) bool {
    const e = event orelse return false;
    if (e.type != 1 and e.type != 3) return false;
    if (e.modifiers != modifiers) return false;
    var cp = e.codepoint;
    if (cp == 0 and e.key_code >= 'A' and e.key_code <= 'Z') cp = @intCast(e.key_code);
    if (cp == 0 and e.key_code >= '0' and e.key_code <= '9') cp = @intCast(e.key_code);
    return cp != 0 and codepoint != 0 and lowerAsciiCp(cp) == lowerAsciiCp(codepoint);
}
export fn if_input_wheel_pixels(event: ?*const InputEvent, line_height: f32, page_height: f32, out_x: ?*f32, out_y: ?*f32) callconv(.c) void {
    var factor: f32 = 1;
    if (event) |e| {
        if (e.delta_mode == 1) factor = if (line_height > 0 and line_height < 1.0e6) line_height else 16;
        if (e.delta_mode == 2) factor = if (page_height > 0 and page_height < 1.0e6) page_height else 800;
    }
    const clampDelta = struct {
        fn f(v: f32) f32 {
            if (!(v == v)) return 0;
            if (v > 1.0e6) return 1.0e6;
            if (v < -1.0e6) return -1.0e6;
            return v;
        }
    }.f;
    if (out_x) |o| o.* = if (event) |e| clampDelta(e.delta_x * factor) else 0;
    if (out_y) |o| o.* = if (event) |e| clampDelta(e.delta_y * factor) else 0;
}
export fn if_input_button_name(button: c_int) callconv(.c) [*:0]const u8 {
    return switch (button) {
        0 => "left",
        1 => "middle",
        2 => "right",
        3 => "back",
        4 => "forward",
        else => "unknown",
    };
}
export fn if_ime_init(ime: ?*Ime) callconv(.c) void {
    const m = ime orelse return;
    m.state = 0;
    m.len = 0;
    m.cursor = 0;
    m.update_count = 0;
    m.text[0] = 0;
    m.committed[0] = 0;
    m.committed_len = 0;
}
export fn if_ime_is_composing(ime: ?*const Ime) callconv(.c) bool {
    const m = ime orelse return false;
    return m.state == 1 or m.state == 3;
}
export fn if_ime_composition_truncated(ime: ?*const Ime) callconv(.c) bool {
    const m = ime orelse return false;
    return m.state == 3;
}
export fn if_ime_start(ime: ?*Ime) callconv(.c) c_int {
    const m = ime orelse return abi.ERR_INVALID;
    if (m.state == 1 or m.state == 3) return abi.ERR_INVALID;
    m.state = 1;
    m.len = 0;
    m.cursor = 0;
    m.update_count = 0;
    m.text[0] = 0;
    return abi.OK;
}
fn utf8BoundaryLen(text: [*]const u8, n_in: usize, cap: usize) usize {
    var n = @min(n_in, cap);
    while (n > 0 and n < n_in and (text[n] & 0xC0) == 0x80) n -= 1;
    return n;
}
fn imeSetText(m: *Ime, text: [*:0]const u8) c_int {
    const full = boundedLen(text, 256);
    const n = utf8BoundaryLen(text, full, 255);
    _ = c.memcpy(&m.text, text, n);
    m.text[n] = 0;
    m.len = n;
    if (m.state == 1 or m.state == 3) m.state = if (full > n) 3 else 1;
    return abi.OK;
}
export fn if_ime_update(ime: ?*Ime, text: ?[*:0]const u8, cursor: usize) callconv(.c) c_int {
    const m = ime orelse return abi.ERR_INVALID;
    if (m.state != 1 and m.state != 3) return abi.ERR_INVALID;
    const t = text orelse return abi.ERR_INVALID;
    const rc = imeSetText(m, t);
    if (rc != abi.OK) return rc;
    m.cursor = utf8BoundaryLen(&m.text, m.len, if (cursor > m.len) m.len else cursor);
    if (m.update_count < 2147483647) m.update_count += 1;
    return abi.OK;
}
export fn if_ime_committed_truncated(ime: ?*const Ime) callconv(.c) bool {
    const m = ime orelse return false;
    return m.state == 2;
}
export fn if_ime_commit(ime: ?*Ime, final_text: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const m = ime orelse return abi.ERR_INVALID;
    if (m.state != 1 and m.state != 3) return abi.ERR_INVALID;
    if (m.len > 255) m.len = utf8BoundaryLen(&m.text, 256, 255);
    var truncated = m.state == 3 and final_text == null;
    if (final_text) |t| {
        if (boundedLen(t, 256) > 255) truncated = true;
    }
    if (out) |o| {
        if (final_text) |t| {
            const full = boundedLen(t, 4 * 1024 * 1024 + 1);
            if (!bufAppend(o, t, full)) return abi.ERR_OOM;
        } else if (!bufAppend(o, &m.text, m.len)) return abi.ERR_OOM;
    }
    if (final_text) |t| {
        const rc = imeSetText(m, t);
        if (rc != abi.OK) return rc;
    }
    _ = c.memcpy(&m.committed, &m.text, m.len);
    m.committed[m.len] = 0;
    m.committed_len = m.len;
    m.state = if (truncated) 2 else 0;
    m.len = 0;
    m.cursor = 0;
    m.text[0] = 0;
    return abi.OK;
}
export fn if_ime_cancel(ime: ?*Ime) callconv(.c) c_int {
    const m = ime orelse return abi.ERR_INVALID;
    if (m.state != 1 and m.state != 3) return abi.ERR_INVALID;
    m.state = 0;
    m.len = 0;
    m.cursor = 0;
    m.text[0] = 0;
    return abi.OK;
}
export fn if_ime_handle(ime: ?*Ime, action: c_int, text: ?[*:0]const u8, committed_out: ?*abi.Buf) callconv(.c) c_int {
    return switch (action) {
        0 => if_ime_start(ime),
        1 => if_ime_update(ime, text, if (text) |t| boundedLen(t, 256) else 0),
        2 => if_ime_commit(ime, text, committed_out),
        3 => if_ime_cancel(ime),
        else => abi.ERR_INVALID,
    };
}
export fn if_input_point_in_rect(x: f32, y: f32, rx: f32, ry: f32, rw: f32, rh: f32) callconv(.c) bool {
    if (!(rw > 0) or !(rh > 0) or rw > 1.0e7 or rh > 1.0e7) return false;
    if (!(x > -1.0e7 and x < 1.0e7) or !(y > -1.0e7 and y < 1.0e7)) return false;
    if (!(rx > -1.0e7 and rx < 1.0e7) or !(ry > -1.0e7 and ry < 1.0e7)) return false;
    return x >= rx and x < rx + rw and y >= ry and y < ry + rh;
}
export fn if_input_hit_test(boxes: ?[*]const HitBox, len: usize, x: f32, y: f32, out_id: ?*c_int) callconv(.c) c_int {
    const o = out_id orelse return abi.ERR_INVALID;
    if (len > 0 and boxes == null) return abi.ERR_INVALID;
    if (len > 1 << 20) return abi.ERR_INVALID;
    const arr = boxes orelse {
        o.* = -1;
        return abi.ERR_NOT_FOUND;
    };
    if (!(x > -1.0e7 and x < 1.0e7) or !(y > -1.0e7 and y < 1.0e7)) {
        o.* = -1;
        return abi.ERR_NOT_FOUND;
    }
    var best: ?usize = null;
    var best_z: c_int = 0;
    var i: usize = len;
    while (i > 0) {
        i -= 1;
        const b = arr[i];
        if (!b.visible or b.pointer_events_none) continue;
        if (!(b.w > 0) or !(b.h > 0) or b.w > 1.0e7 or b.h > 1.0e7 or !(b.x > -1.0e7 and b.x < 1.0e7) or !(b.y > -1.0e7 and b.y < 1.0e7)) continue;
        if (!(x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h)) continue;
        if (best == null or b.z > best_z) {
            best = i;
            best_z = b.z;
            if (best_z == 2147483647) break;
        }
    }
    if (best) |bi| {
        o.* = arr[bi].id;
        return abi.OK;
    }
    o.* = -1;
    return abi.ERR_NOT_FOUND;
}
export fn if_gesture_init(g: ?*Gesture) callconv(.c) void {
    const m = g orelse return;
    m.active_count = 0;
    m.primary_id = -1;
    m.second_id = -1;
    m.start_x = 0;
    m.start_y = 0;
    m.last_x = 0;
    m.last_y = 0;
    m.second_x = 0;
    m.second_y = 0;
    m.start_time = 0;
    m.last_tap_time = -10000;
    m.last_tap_x = 0;
    m.last_tap_y = 0;
    m.long_press_fired = false;
    m.panning = false;
    m.pinch_active = false;
    m.pinch_start_dist = 0;
    m.pinch_last_scale = 1;
}
fn gestureCoordSane(v: f32) bool {
    return v == v and v >= -1.0e6 and v <= 1.0e6;
}
fn gestureStateSane(m: *Gesture) bool {
    if (!gestureCoordSane(m.start_x) or !gestureCoordSane(m.start_y)) return false;
    if (!gestureCoordSane(m.last_x) or !gestureCoordSane(m.last_y)) return false;
    if (!gestureCoordSane(m.second_x) or !gestureCoordSane(m.second_y)) return false;
    if (!gestureCoordSane(m.last_tap_x) or !gestureCoordSane(m.last_tap_y)) return false;
    if (!(m.pinch_start_dist >= 0 and m.pinch_start_dist <= 3.0e6)) return false;
    if (!(m.pinch_last_scale >= 0 and m.pinch_last_scale <= 1.0e6)) return false;
    return true;
}
fn fillEvent(out: *GestureEvent, typ: c_int, x: f32, y: f32, dx: f32, dy: f32, duration: i64) void {
    out.type = typ;
    out.x = x;
    out.y = y;
    out.dx = dx;
    out.dy = dy;
    out.duration_ms = duration;
    if (duration > 0) {
        out.velocity = dist(0, 0, dx, dy) / @as(f32, @floatFromInt(duration)) * 1000;
    } else {
        out.velocity = 0;
    }
    out.scale = 1;
}
export fn if_gesture_poll(g: ?*Gesture, now_ms: i64, out: ?*GestureEvent) callconv(.c) bool {
    const m = g orelse return false;
    if (m.active_count < 0 or m.active_count > 2 or !gestureStateSane(m)) {
        if_gesture_init(m);
        return false;
    }
    const o = out orelse return false;
    if (m.active_count != 1 or m.long_press_fired or m.pinch_active) return false;
    if (now_ms -| m.start_time < 500) return false;
    if (dist(m.start_x, m.start_y, m.last_x, m.last_y) > 10) return false;
    m.long_press_fired = true;
    m.last_tap_time = -10000;
    fillEvent(o, GESTURE_LONG_PRESS, m.last_x, m.last_y, m.last_x - m.start_x, m.last_y - m.start_y, now_ms -| m.start_time);
    return true;
}
export fn if_gesture_feed(g: ?*Gesture, action: c_int, pointer_id: c_int, x_in: f32, y_in: f32, timestamp_ms: i64, out: ?*GestureEvent) callconv(.c) bool {
    const m = g orelse return false;
    if (m.active_count < 0 or m.active_count > 2 or !gestureStateSane(m)) if_gesture_init(m);
    const o = out orelse return false;
    const x = saneCoord(x_in);
    const y = saneCoord(y_in);
    o.type = GESTURE_NONE;
    o.x = x;
    o.y = y;
    o.dx = 0;
    o.dy = 0;
    o.velocity = 0;
    o.scale = 1;
    o.duration_ms = 0;
    if (action == 0) {
        if (m.active_count >= 1 and pointer_id == m.primary_id) {
            m.last_x = x;
            m.last_y = y;
            return false;
        }
        if (m.active_count == 2 and pointer_id == m.second_id) {
            m.second_x = x;
            m.second_y = y;
            return false;
        }
        if (m.active_count == 0) {
            m.active_count = 1;
            m.primary_id = pointer_id;
            m.start_x = x;
            m.start_y = y;
            m.last_x = x;
            m.last_y = y;
            m.start_time = timestamp_ms;
            m.long_press_fired = false;
            m.panning = false;
            m.pinch_active = false;
            return false;
        }
        if (m.active_count == 1 and pointer_id != m.primary_id) {
            m.active_count = 2;
            m.second_id = pointer_id;
            m.second_x = x;
            m.second_y = y;
            m.pinch_active = true;
            m.pinch_start_dist = dist(m.last_x, m.last_y, x, y);
            m.pinch_last_scale = 1;
            return false;
        }
        return false;
    }
    if (action == 1) {
        if (m.pinch_active and m.active_count == 2) {
            if (pointer_id == m.primary_id) {
                m.last_x = x;
                m.last_y = y;
            } else if (pointer_id == m.second_id) {
                m.second_x = x;
                m.second_y = y;
            } else {
                return false;
            }
            const cur = dist(m.last_x, m.last_y, m.second_x, m.second_y);
            if (m.pinch_start_dist < 1) {
                if (cur < 1) return false;
                m.pinch_start_dist = cur;
                m.pinch_last_scale = 1;
                return false;
            }
            const scale = @min(@max(cur / m.pinch_start_dist, 0.01), 100);
            if (absF(scale - m.pinch_last_scale) >= 0.1) {
                const typ: c_int = if (scale > m.pinch_last_scale) GESTURE_PINCH_OUT else GESTURE_PINCH_IN;
                fillEvent(o, typ, (m.last_x + m.second_x) / 2, (m.last_y + m.second_y) / 2, 0, 0, timestamp_ms -| m.start_time);
                o.scale = scale;
                m.pinch_last_scale = scale;
                return true;
            }
            return false;
        }
        if (m.active_count == 1 and pointer_id == m.primary_id) {
            m.last_x = x;
            m.last_y = y;
            const d = dist(m.start_x, m.start_y, x, y);
            if (d > 10 and !m.panning) {
                m.panning = true;
                m.last_tap_time = -10000;
                fillEvent(o, GESTURE_PAN, x, y, x - m.start_x, y - m.start_y, timestamp_ms -| m.start_time);
                return true;
            }
            if (m.panning) {
                fillEvent(o, GESTURE_PAN, x, y, x - m.start_x, y - m.start_y, timestamp_ms -| m.start_time);
                return true;
            }
        }
        return false;
    }
    if (action == 2 or action == 3) {
        if (m.pinch_active) {
            if (pointer_id == m.primary_id or pointer_id == m.second_id) {
                if (pointer_id == m.primary_id) {
                    m.primary_id = m.second_id;
                    m.start_x = m.second_x;
                    m.start_y = m.second_y;
                    m.last_x = m.second_x;
                    m.last_y = m.second_y;
                } else {
                    m.start_x = m.last_x;
                    m.start_y = m.last_y;
                }
                m.second_id = -1;
                m.active_count = 1;
                m.pinch_active = false;
                m.panning = false;
                m.long_press_fired = true;
                m.start_time = timestamp_ms;
            }
            return false;
        }
        if (m.active_count != 1 or pointer_id != m.primary_id) return false;
        const duration = timestamp_ms -| m.start_time;
        const dx = x - m.start_x;
        const dy = y - m.start_y;
        const d = dist(m.start_x, m.start_y, x, y);
        m.active_count = 0;
        m.primary_id = -1;
        const was_panning = m.panning;
        m.panning = false;
        if (action == 3) {
            m.last_tap_time = -10000;
            return false;
        }
        if (m.long_press_fired) return false;
        if (d >= 50 and duration >= 0 and duration <= 1000) {
            var typ: c_int = GESTURE_SWIPE_RIGHT;
            if (absF(dx) >= absF(dy)) {
                typ = if (dx > 0) GESTURE_SWIPE_RIGHT else GESTURE_SWIPE_LEFT;
            } else {
                typ = if (dy > 0) GESTURE_SWIPE_DOWN else GESTURE_SWIPE_UP;
            }
            m.last_tap_time = -10000;
            fillEvent(o, typ, x, y, dx, dy, duration);
            return true;
        }
        if (!was_panning and d <= 10 and duration >= 0 and duration <= 300) {
            const since_last = timestamp_ms -| m.last_tap_time;
            const tap_dist = dist(m.last_tap_x, m.last_tap_y, x, y);
            if (since_last >= 0 and since_last <= 350 and tap_dist <= 40) {
                fillEvent(o, GESTURE_DOUBLE_TAP, x, y, dx, dy, duration);
                m.last_tap_time = -10000;
                return true;
            }
            m.last_tap_time = timestamp_ms;
            m.last_tap_x = x;
            m.last_tap_y = y;
            fillEvent(o, GESTURE_TAP, x, y, dx, dy, duration);
            return true;
        }
        return false;
    }
    return false;
}
export fn if_gesture_name(typ: c_int) callconv(.c) [*:0]const u8 {
    return switch (typ) {
        GESTURE_TAP => "tap",
        GESTURE_DOUBLE_TAP => "doubletap",
        GESTURE_LONG_PRESS => "longpress",
        GESTURE_PAN => "pan",
        GESTURE_SWIPE_LEFT => "swipeleft",
        GESTURE_SWIPE_RIGHT => "swiperight",
        GESTURE_SWIPE_UP => "swipeup",
        GESTURE_SWIPE_DOWN => "swipedown",
        GESTURE_PINCH_IN => "pinchin",
        GESTURE_PINCH_OUT => "pinchout",
        else => "none",
    };
}
const CodeEntry = struct { code: [*:0]const u8, key_code: c_int, key: [*:0]const u8 };
const code_table = [_]CodeEntry{
    .{ .code = "Escape", .key_code = 27, .key = "Escape" },
    .{ .code = "Digit1", .key_code = 49, .key = "1" },
    .{ .code = "Digit2", .key_code = 50, .key = "2" },
    .{ .code = "Digit3", .key_code = 51, .key = "3" },
    .{ .code = "Digit4", .key_code = 52, .key = "4" },
    .{ .code = "Digit5", .key_code = 53, .key = "5" },
    .{ .code = "Digit6", .key_code = 54, .key = "6" },
    .{ .code = "Digit7", .key_code = 55, .key = "7" },
    .{ .code = "Digit8", .key_code = 56, .key = "8" },
    .{ .code = "Digit9", .key_code = 57, .key = "9" },
    .{ .code = "Digit0", .key_code = 48, .key = "0" },
    .{ .code = "Minus", .key_code = 189, .key = "-" },
    .{ .code = "Equal", .key_code = 187, .key = "=" },
    .{ .code = "Backspace", .key_code = 8, .key = "Backspace" },
    .{ .code = "Tab", .key_code = 9, .key = "Tab" },
    .{ .code = "KeyQ", .key_code = 81, .key = "q" },
    .{ .code = "KeyW", .key_code = 87, .key = "w" },
    .{ .code = "KeyE", .key_code = 69, .key = "e" },
    .{ .code = "KeyR", .key_code = 82, .key = "r" },
    .{ .code = "KeyT", .key_code = 84, .key = "t" },
    .{ .code = "KeyY", .key_code = 89, .key = "y" },
    .{ .code = "KeyU", .key_code = 85, .key = "u" },
    .{ .code = "KeyI", .key_code = 73, .key = "i" },
    .{ .code = "KeyO", .key_code = 79, .key = "o" },
    .{ .code = "KeyP", .key_code = 80, .key = "p" },
    .{ .code = "BracketLeft", .key_code = 219, .key = "[" },
    .{ .code = "BracketRight", .key_code = 221, .key = "]" },
    .{ .code = "Enter", .key_code = 13, .key = "Enter" },
    .{ .code = "ControlLeft", .key_code = 17, .key = "Control" },
    .{ .code = "KeyA", .key_code = 65, .key = "a" },
    .{ .code = "KeyS", .key_code = 83, .key = "s" },
    .{ .code = "KeyD", .key_code = 68, .key = "d" },
    .{ .code = "KeyF", .key_code = 70, .key = "f" },
    .{ .code = "KeyG", .key_code = 71, .key = "g" },
    .{ .code = "KeyH", .key_code = 72, .key = "h" },
    .{ .code = "KeyJ", .key_code = 74, .key = "j" },
    .{ .code = "KeyK", .key_code = 75, .key = "k" },
    .{ .code = "KeyL", .key_code = 76, .key = "l" },
    .{ .code = "Semicolon", .key_code = 186, .key = ";" },
    .{ .code = "Quote", .key_code = 222, .key = "'" },
    .{ .code = "Backquote", .key_code = 192, .key = "`" },
    .{ .code = "ShiftLeft", .key_code = 16, .key = "Shift" },
    .{ .code = "Backslash", .key_code = 220, .key = "\\" },
    .{ .code = "KeyZ", .key_code = 90, .key = "z" },
    .{ .code = "KeyX", .key_code = 88, .key = "x" },
    .{ .code = "KeyC", .key_code = 67, .key = "c" },
    .{ .code = "KeyV", .key_code = 86, .key = "v" },
    .{ .code = "KeyB", .key_code = 66, .key = "b" },
    .{ .code = "KeyN", .key_code = 78, .key = "n" },
    .{ .code = "KeyM", .key_code = 77, .key = "m" },
    .{ .code = "Comma", .key_code = 188, .key = "," },
    .{ .code = "Period", .key_code = 190, .key = "." },
    .{ .code = "Slash", .key_code = 191, .key = "/" },
    .{ .code = "ShiftRight", .key_code = 16, .key = "Shift" },
    .{ .code = "AltLeft", .key_code = 18, .key = "Alt" },
    .{ .code = "Space", .key_code = 32, .key = " " },
    .{ .code = "CapsLock", .key_code = 20, .key = "CapsLock" },
    .{ .code = "F1", .key_code = 112, .key = "F1" },
    .{ .code = "F2", .key_code = 113, .key = "F2" },
    .{ .code = "F3", .key_code = 114, .key = "F3" },
    .{ .code = "F4", .key_code = 115, .key = "F4" },
    .{ .code = "F5", .key_code = 116, .key = "F5" },
    .{ .code = "F6", .key_code = 117, .key = "F6" },
    .{ .code = "F7", .key_code = 118, .key = "F7" },
    .{ .code = "F8", .key_code = 119, .key = "F8" },
    .{ .code = "F9", .key_code = 120, .key = "F9" },
    .{ .code = "F10", .key_code = 121, .key = "F10" },
    .{ .code = "F11", .key_code = 122, .key = "F11" },
    .{ .code = "F12", .key_code = 123, .key = "F12" },
    .{ .code = "ArrowUp", .key_code = 38, .key = "ArrowUp" },
    .{ .code = "ArrowDown", .key_code = 40, .key = "ArrowDown" },
    .{ .code = "ArrowLeft", .key_code = 37, .key = "ArrowLeft" },
    .{ .code = "ArrowRight", .key_code = 39, .key = "ArrowRight" },
    .{ .code = "Home", .key_code = 36, .key = "Home" },
    .{ .code = "End", .key_code = 35, .key = "End" },
    .{ .code = "PageUp", .key_code = 33, .key = "PageUp" },
    .{ .code = "PageDown", .key_code = 34, .key = "PageDown" },
    .{ .code = "Insert", .key_code = 45, .key = "Insert" },
    .{ .code = "Delete", .key_code = 46, .key = "Delete" },
    .{ .code = "MetaLeft", .key_code = 91, .key = "Meta" },
    .{ .code = "MetaRight", .key_code = 92, .key = "Meta" },
    .{ .code = "AltRight", .key_code = 18, .key = "Alt" },
    .{ .code = "ControlRight", .key_code = 17, .key = "Control" },
    .{ .code = "Numpad0", .key_code = 96, .key = "0" },
    .{ .code = "Numpad1", .key_code = 97, .key = "1" },
    .{ .code = "Numpad2", .key_code = 98, .key = "2" },
    .{ .code = "Numpad3", .key_code = 99, .key = "3" },
    .{ .code = "Numpad4", .key_code = 100, .key = "4" },
    .{ .code = "Numpad5", .key_code = 101, .key = "5" },
    .{ .code = "Numpad6", .key_code = 102, .key = "6" },
    .{ .code = "Numpad7", .key_code = 103, .key = "7" },
    .{ .code = "Numpad8", .key_code = 104, .key = "8" },
    .{ .code = "Numpad9", .key_code = 105, .key = "9" },
    .{ .code = "NumpadEnter", .key_code = 13, .key = "Enter" },
    .{ .code = "NumpadAdd", .key_code = 107, .key = "+" },
    .{ .code = "NumpadSubtract", .key_code = 109, .key = "-" },
    .{ .code = "NumpadMultiply", .key_code = 106, .key = "*" },
    .{ .code = "NumpadDivide", .key_code = 111, .key = "/" },
    .{ .code = "NumpadDecimal", .key_code = 110, .key = "." },
    .{ .code = "IntlYen", .key_code = 220, .key = "¥" },
    .{ .code = "IntlRo", .key_code = 193, .key = "\\" },
    .{ .code = "Convert", .key_code = 28, .key = "Convert" },
    .{ .code = "NonConvert", .key_code = 29, .key = "NonConvert" },
    .{ .code = "KanaMode", .key_code = 21, .key = "KanaMode" },
    .{ .code = "Lang1", .key_code = 21, .key = "Lang1" },
    .{ .code = "Lang2", .key_code = 25, .key = "Lang2" },
};
export fn if_input_code_name(key_code: c_int) callconv(.c) [*:0]const u8 {
    for (code_table) |entry| {
        if (entry.key_code == key_code) return entry.code;
    }
    return "";
}
fn codeEntryFor(text: [*:0]const u8) ?CodeEntry {
    const len = boundedLen(text, 32);
    if (len == 0 or len >= 32) return null;
    for (code_table) |entry| {
        if (entry.code[0] != text[0]) continue;
        if (boundedLen(entry.code, 32) == len and c.memcmp(entry.code, text, len) == 0) return entry;
    }
    return null;
}
export fn if_input_key_code_from_code(code: ?[*:0]const u8) callconv(.c) c_int {
    const text = code orelse return 0;
    const entry = codeEntryFor(text) orelse return 0;
    return entry.key_code;
}
export fn if_input_key_from_code(code: ?[*:0]const u8, shift: bool) callconv(.c) [*:0]const u8 {
    const text = code orelse return "";
    if (codeEntryFor(text)) |entry| {
        {
            if (shift and entry.key[0] >= 'a' and entry.key[0] <= 'z' and entry.key[1] == 0) {
                return switch (entry.key[0]) {
                    'a' => "A", 'b' => "B", 'c' => "C", 'd' => "D", 'e' => "E", 'f' => "F", 'g' => "G", 'h' => "H", 'i' => "I", 'j' => "J", 'k' => "K", 'l' => "L", 'm' => "M", 'n' => "N", 'o' => "O", 'p' => "P", 'q' => "Q", 'r' => "R", 's' => "S", 't' => "T", 'u' => "U", 'v' => "V", 'w' => "W", 'x' => "X", 'y' => "Y", 'z' => "Z",
                    else => entry.key,
                };
            }
            return entry.key;
        }
    }
    return "";
}
export fn if_input_location_from_code(code: ?[*:0]const u8) callconv(.c) c_int {
    const text = code orelse return 0;
    const slice_len = boundedLen(text, 64);
    if (slice_len >= 64) return 0;
    const slice = text[0..slice_len];
    if (slice.len >= 4 and c.memcmp(slice.ptr + slice.len - 4, "Left", 4) == 0) return 1;
    if (slice.len >= 5 and c.memcmp(slice.ptr + slice.len - 5, "Right", 5) == 0) return 2;
    if (slice.len >= 6 and c.memcmp(slice.ptr, "Numpad", 6) == 0) return 3;
    return 0;
}
const ComposeEntry = struct { dead: u32, base: u32, result: u32 };
const compose_table = [_]ComposeEntry{
    .{ .dead = 0xB4, .base = 'a', .result = 0xE1 }, .{ .dead = 0xB4, .base = 'e', .result = 0xE9 },
    .{ .dead = 0xB4, .base = 'i', .result = 0xED }, .{ .dead = 0xB4, .base = 'o', .result = 0xF3 },
    .{ .dead = 0xB4, .base = 'u', .result = 0xFA }, .{ .dead = 0xB4, .base = 'y', .result = 0xFD },
    .{ .dead = 0x60, .base = 'a', .result = 0xE0 }, .{ .dead = 0x60, .base = 'e', .result = 0xE8 },
    .{ .dead = 0x60, .base = 'i', .result = 0xEC }, .{ .dead = 0x60, .base = 'o', .result = 0xF2 },
    .{ .dead = 0x60, .base = 'u', .result = 0xF9 }, .{ .dead = 0x5E, .base = 'a', .result = 0xE2 },
    .{ .dead = 0x5E, .base = 'e', .result = 0xEA }, .{ .dead = 0x5E, .base = 'i', .result = 0xEE },
    .{ .dead = 0x5E, .base = 'o', .result = 0xF4 }, .{ .dead = 0x5E, .base = 'u', .result = 0xFB },
    .{ .dead = 0x7E, .base = 'a', .result = 0xE3 }, .{ .dead = 0x7E, .base = 'n', .result = 0xF1 },
    .{ .dead = 0x7E, .base = 'o', .result = 0xF5 }, .{ .dead = 0xA8, .base = 'a', .result = 0xE4 },
    .{ .dead = 0xA8, .base = 'e', .result = 0xEB }, .{ .dead = 0xA8, .base = 'i', .result = 0xEF },
    .{ .dead = 0xA8, .base = 'o', .result = 0xF6 }, .{ .dead = 0xA8, .base = 'u', .result = 0xFC },
    .{ .dead = 0xA8, .base = 'y', .result = 0xFF }, .{ .dead = 0xB8, .base = 'c', .result = 0xE7 },
    .{ .dead = 0x2C7, .base = 'c', .result = 0x10D }, .{ .dead = 0x2C7, .base = 's', .result = 0x161 },
    .{ .dead = 0x2C7, .base = 'z', .result = 0x17E }, .{ .dead = 0x2D8, .base = 'a', .result = 0x103 },
    .{ .dead = 0x2D9, .base = 'z', .result = 0x17C }, .{ .dead = 0x2DA, .base = 'a', .result = 0xE5 },
    .{ .dead = 0x2DB, .base = 'o', .result = 0x151 }, .{ .dead = 0x2DB, .base = 'u', .result = 0x171 },
    .{ .dead = 0x2DC, .base = 'a', .result = 0x105 }, .{ .dead = 0x2DC, .base = 'e', .result = 0x119 },
    .{ .dead = 0x304, .base = 'a', .result = 0x101 }, .{ .dead = 0x304, .base = 'e', .result = 0x113 },
    .{ .dead = 0x304, .base = 'i', .result = 0x12B }, .{ .dead = 0x304, .base = 'o', .result = 0x14D },
    .{ .dead = 0x304, .base = 'u', .result = 0x16B },
};
export fn if_input_compose_dead_key(dead: u32, base: u32) callconv(.c) u32 {
    for (compose_table) |entry| {
        if (entry.dead == dead and entry.base == base) return entry.result;
        if (entry.dead == dead and base >= 'A' and base <= 'Z' and entry.base == base + 32) {
            if (entry.result >= 0xE0 and entry.result <= 0xFE) return entry.result - 32;
            return switch (entry.result) {
                0x101 => 0x100,
                0x103 => 0x102,
                0x105 => 0x104,
                0x10D => 0x10C,
                0x113 => 0x112,
                0x119 => 0x118,
                0x12B => 0x12A,
                0x14D => 0x14C,
                0x151 => 0x150,
                0x161 => 0x160,
                0x16B => 0x16A,
                0x171 => 0x170,
                0x17C => 0x17B,
                0x17E => 0x17D,
                0xFF => 0x178,
                else => entry.result,
            };
        }
    }
    return 0;
}
pub const ImeCandidates = extern struct {
    count: c_int,
    selected: c_int,
    page_size: c_int,
    page_start: c_int,
    items: [16][128]u8,
    lens: [16]usize,
    truncated: c_int = 0,
};
export fn if_ime_candidates_init(candidates: ?*ImeCandidates) callconv(.c) void {
    const v = candidates orelse return;
    _ = c.memset(v, 0, @sizeOf(ImeCandidates));
    v.page_size = 9;
    v.selected = -1;
}
export fn if_ime_candidates_set(candidates: ?*ImeCandidates, csv: ?[*:0]const u8) callconv(.c) c_int {
    const v = candidates orelse return abi.ERR_INVALID;
    const text_ptr = csv orelse return abi.ERR_INVALID;
    const bounded = boundedLen(text_ptr, 64 * 1024);
    const text = text_ptr[0..bounded];
    v.truncated = if (bounded >= 64 * 1024) 1 else 0;
    v.count = 0;
    v.selected = -1;
    v.page_start = 0;
    if (v.page_size <= 0 or v.page_size > 16) v.page_size = 9;
    var pos: usize = 0;
    while (pos <= text.len and v.count < 16) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        var item = text[pos..end];
        if (item.len > 0 and item[item.len - 1] == '\r') item = item[0 .. item.len - 1];
        if (item.len > 0) {
            const take = utf8BoundaryLen(item.ptr, item.len, 127);
            if (take < item.len) v.truncated = 1;
            if (take == 0) {
                if (end >= text.len) {
                    pos = text.len;
                    break;
                }
                pos = end + 1;
                continue;
            }
            _ = c.memcpy(&v.items[@intCast(v.count)], item.ptr, take);
            v.items[@intCast(v.count)][take] = 0;
            v.lens[@intCast(v.count)] = take;
            v.count += 1;
        }
        if (end >= text.len) {
            pos = text.len;
            break;
        }
        pos = end + 1;
    }
    if (v.count >= 16) {
        var rest = pos;
        while (rest < text.len) : (rest += 1) {
            if (text[rest] != '\n') {
                v.truncated = 1;
                break;
            }
        }
    }
    if (v.count > 0) v.selected = 0;
    return abi.OK;
}
export fn if_ime_candidates_truncated(candidates: ?*const ImeCandidates) callconv(.c) bool {
    const v = candidates orelse return false;
    return v.truncated != 0;
}
export fn if_ime_candidates_move(candidates: ?*ImeCandidates, delta: c_int) callconv(.c) c_int {
    const v = candidates orelse return abi.ERR_INVALID;
    if (v.count <= 0) return abi.ERR_NOT_FOUND;
    if (v.count > 16) v.count = 16;
    const cur: i64 = if (v.selected >= 0 and v.selected < v.count) v.selected else 0;
    var next64 = @mod(cur + delta, @as(i64, v.count));
    if (next64 < 0) next64 += v.count;
    const next: c_int = @intCast(next64);
    v.selected = next;
    if (v.page_size <= 0 or v.page_size > 16) v.page_size = 9;
    v.page_start = @divTrunc(next, v.page_size) * v.page_size;
    return abi.OK;
}
export fn if_ime_candidates_selected(candidates: ?*const ImeCandidates, out: ?*abi.Buf) callconv(.c) c_int {
    const v = candidates orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (v.count <= 0 or v.count > 16) return abi.ERR_NOT_FOUND;
    if (v.selected < 0 or v.selected >= v.count) return abi.ERR_NOT_FOUND;
    const idx: usize = @intCast(v.selected);
    if (v.lens[idx] > 127) return abi.ERR_INVALID;
    if (!bufAppend(o, &v.items[idx], v.lens[idx])) return abi.ERR_OOM;
    return abi.OK;
}
const PointerCapture = struct { pointer_id: c_int, target_id: c_int, tab_id: c_int, active: bool, seq: u64 = 0 };
var pointer_capture_seq: u64 = 0;
var pointer_captures: [128]PointerCapture = @splat(.{ .pointer_id = 0, .target_id = 0, .tab_id = 0, .active = false });
export fn if_input_pointer_capture_count() callconv(.c) usize {
    var n: usize = 0;
    for (pointer_captures) |slot| {
        if (slot.active) n += 1;
    }
    return n;
}
export fn if_input_set_pointer_capture_tab(tab_id: c_int, pointer_id: c_int, target_id: c_int) callconv(.c) c_int {
    pointer_capture_seq +%= 1;
    for (&pointer_captures) |*slot| {
        if (slot.active and slot.tab_id == tab_id and slot.pointer_id == pointer_id) {
            slot.target_id = target_id;
            slot.seq = pointer_capture_seq;
            return abi.OK;
        }
    }
    for (&pointer_captures) |*slot| {
        if (!slot.active) {
            slot.* = .{ .pointer_id = pointer_id, .target_id = target_id, .tab_id = tab_id, .active = true, .seq = pointer_capture_seq };
            return abi.OK;
        }
    }
    return abi.ERR_OOM;
}
export fn if_input_set_pointer_capture(pointer_id: c_int, target_id: c_int) callconv(.c) c_int {
    return if_input_set_pointer_capture_tab(0, pointer_id, target_id);
}
export fn if_input_release_pointer_capture_tab(tab_id: c_int, pointer_id: c_int) callconv(.c) c_int {
    for (&pointer_captures) |*slot| {
        if (slot.active and slot.tab_id == tab_id and slot.pointer_id == pointer_id) {
            slot.active = false;
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_input_release_pointer_capture(pointer_id: c_int) callconv(.c) c_int {
    return if_input_release_pointer_capture_tab(0, pointer_id);
}
export fn if_input_release_pointer_captures_for_tab(tab_id: c_int) callconv(.c) usize {
    var released: usize = 0;
    for (&pointer_captures) |*slot| {
        if (slot.active and slot.tab_id == tab_id) {
            slot.active = false;
            released += 1;
        }
    }
    return released;
}
export fn if_input_has_pointer_capture_tab(tab_id: c_int, pointer_id: c_int, target_id: c_int) callconv(.c) bool {
    for (&pointer_captures) |*slot| {
        if (slot.active and slot.tab_id == tab_id and slot.pointer_id == pointer_id and slot.target_id == target_id) {
            pointer_capture_seq +%= 1;
            slot.seq = pointer_capture_seq;
            return true;
        }
    }
    return false;
}
export fn if_input_has_pointer_capture(pointer_id: c_int, target_id: c_int) callconv(.c) bool {
    return if_input_has_pointer_capture_tab(0, pointer_id, target_id);
}
export fn if_input_pointer_capture_target_tab(tab_id: c_int, pointer_id: c_int) callconv(.c) c_int {
    for (&pointer_captures) |*slot| {
        if (slot.active and slot.tab_id == tab_id and slot.pointer_id == pointer_id) {
            pointer_capture_seq +%= 1;
            slot.seq = pointer_capture_seq;
            return slot.target_id;
        }
    }
    return -1;
}
export fn if_input_pointer_capture_target(pointer_id: c_int) callconv(.c) c_int {
    return if_input_pointer_capture_target_tab(0, pointer_id);
}
export fn if_input_modifier_name(modifiers: c_int, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    var first = true;
    const names = [_]struct { bit: c_int, name: [*:0]const u8 }{
        .{ .bit = 1, .name = "Shift" },
        .{ .bit = 2, .name = "Control" },
        .{ .bit = 4, .name = "Alt" },
        .{ .bit = 8, .name = "Meta" },
    };
    var joined: [32]u8 = undefined;
    var joined_len: usize = 0;
    for (names) |entry| {
        if (modifiers & entry.bit != 0) {
            if (!first) {
                joined[joined_len] = '+';
                joined_len += 1;
            }
            first = false;
            const text = abi.sliceZ(entry.name);
            _ = c.memcpy(joined[joined_len..].ptr, text.ptr, text.len);
            joined_len += text.len;
        }
    }
    if (!bufAppend(o, &joined, joined_len)) return abi.ERR_OOM;
    return abi.OK;
}

const ClipboardState = struct {
    text: ?[*]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    version: u64 = 0,
};
var clipboard_state: ClipboardState = .{};
fn clipboardStateSane() bool {
    if (clipboard_state.cap > 2 * 1024 * 1024) return false;
    if (clipboard_state.len > 1024 * 1024 or clipboard_state.len > clipboard_state.cap) return false;
    if (clipboard_state.cap > 0 and clipboard_state.text == null) return false;
    return true;
}
fn clipboardStateResetBroken() void {
    clipboard_state.text = null;
    clipboard_state.len = 0;
    clipboard_state.cap = 0;
    clipboard_state.version +%= 1;
}
export fn if_input_clipboard_set_text(text: ?[*]const u8, len: usize) callconv(.c) c_int {
    if (!clipboardStateSane()) clipboardStateResetBroken();
    if (len > 1024 * 1024) return abi.ERR_INVALID;
    const src = text orelse {
        if (len != 0) return abi.ERR_INVALID;
        if (clipboard_state.len != 0) {
            clipboard_state.len = 0;
            if (clipboard_state.text) |t| t[0] = 0;
            clipboard_state.version +%= 1;
        }
        if (clipboard_state.cap > 65536) {
            c.free(@ptrCast(clipboard_state.text));
            clipboard_state.text = null;
            clipboard_state.cap = 0;
        }
        return abi.OK;
    };
    if (len + 1 > clipboard_state.cap) {
        if (clipboard_state.text) |old| {
            const old_begin = @intFromPtr(old);
            const src_begin = @intFromPtr(src);
            if (src_begin >= old_begin and src_begin < old_begin + clipboard_state.cap) return abi.ERR_INVALID;
        }
        var cap: usize = if (clipboard_state.cap == 0) 256 else clipboard_state.cap;
        while (cap < len + 1) cap *= 2;
        const raw = c.realloc(@ptrCast(clipboard_state.text), cap) orelse return abi.ERR_OOM;
        clipboard_state.text = @ptrCast(raw);
        clipboard_state.cap = cap;
    }
    const dst = clipboard_state.text orelse return abi.ERR_OOM;
    if (len == clipboard_state.len and (len == 0 or c.memcmp(dst, src, len) == 0)) return abi.OK;
    if (clipboard_state.cap > 65536 and len <= 65536) {
        if (c.malloc(65537)) |raw| {
            const ndst: [*]u8 = @ptrCast(raw);
            if (len > 0) _ = c.memmove(ndst, src, len);
            ndst[len] = 0;
            c.free(@ptrCast(clipboard_state.text));
            clipboard_state.text = ndst;
            clipboard_state.cap = 65537;
            clipboard_state.len = len;
            clipboard_state.version +%= 1;
            return abi.OK;
        }
    }
    if (len > 0) _ = c.memmove(dst, src, len);
    dst[len] = 0;
    clipboard_state.len = len;
    clipboard_state.version +%= 1;
    return abi.OK;
}
export fn if_input_clipboard_get_text(out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (clipboard_state.len > 1024 * 1024 or clipboard_state.len > clipboard_state.cap) return abi.ERR_INVALID;
    const src = clipboard_state.text orelse return if (clipboard_state.len == 0) abi.OK else abi.ERR_INVALID;
    if (!bufAppend(o, src, clipboard_state.len)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_input_clipboard_len() callconv(.c) usize {
    if (!clipboardStateSane()) return 0;
    return clipboard_state.len;
}
export fn if_input_clipboard_version() callconv(.c) u64 {
    return clipboard_state.version;
}
export fn if_input_clipboard_clear() callconv(.c) void {
    if (!clipboardStateSane()) {
        clipboardStateResetBroken();
        return;
    }
    if (clipboard_state.len != 0) {
        clipboard_state.len = 0;
        if (clipboard_state.text) |t| t[0] = 0;
        clipboard_state.version +%= 1;
    }
    if (clipboard_state.cap > 65536) {
        c.free(@ptrCast(clipboard_state.text));
        clipboard_state.text = null;
        clipboard_state.cap = 0;
    }
}
const SelectionState = struct { tab_id: c_int = 0, anchor: i64 = -1, focus: i64 = -1, active: bool = false, seq: u64 = 0 };
var selection_seq: u64 = 0;
var selection_states: [128]SelectionState = @splat(.{});
fn selectionSlot(tab_id: c_int, create: bool) ?*SelectionState {
    for (&selection_states) |*slot| {
        if (slot.active and slot.tab_id == tab_id) {
            if (create) {
                selection_seq +%= 1;
                slot.seq = selection_seq;
            }
            return slot;
        }
    }
    if (!create) return null;
    selection_seq +%= 1;
    var oldest: ?*SelectionState = null;
    for (&selection_states) |*slot| {
        if (!slot.active) {
            slot.* = .{ .tab_id = tab_id, .active = true, .seq = selection_seq };
            return slot;
        }
        if (slot.anchor < 0 and slot.focus < 0 and (oldest == null or slot.seq < oldest.?.seq)) oldest = slot;
    }
    if (oldest) |slot| {
        slot.* = .{ .tab_id = tab_id, .active = true, .seq = selection_seq };
        return slot;
    }
    return null;
}
export fn if_input_selection_set(tab_id: c_int, anchor: i64, focus: i64) callconv(.c) c_int {
    if (anchor < -1 or focus < -1 or anchor > 1 << 40 or focus > 1 << 40) return abi.ERR_INVALID;
    const slot = selectionSlot(tab_id, true) orelse return abi.ERR_OOM;
    slot.anchor = anchor;
    slot.focus = focus;
    return abi.OK;
}
export fn if_input_selection_get(tab_id: c_int, out_anchor: ?*i64, out_focus: ?*i64) callconv(.c) c_int {
    const slot = selectionSlot(tab_id, false) orelse return abi.ERR_NOT_FOUND;
    selection_seq +%= 1;
    slot.seq = selection_seq;
    if (out_anchor) |o| o.* = slot.anchor;
    if (out_focus) |o| o.* = slot.focus;
    return abi.OK;
}
export fn if_input_selection_clear_tab(tab_id: c_int) callconv(.c) void {
    if (selectionSlot(tab_id, false)) |slot| slot.active = false;
}
const FullscreenState = struct { tab_id: c_int = 0, element_id: i64 = -1, pending: c_int = 0, active: bool = false, seq: u64 = 0 };
var fullscreen_seq: u64 = 0;
var fullscreen_states: [128]FullscreenState = @splat(.{});
fn fullscreenTouch(slot: *FullscreenState) void {
    fullscreen_seq +%= 1;
    slot.seq = fullscreen_seq;
}
fn fullscreenSlot(tab_id: c_int, create: bool) ?*FullscreenState {
    for (&fullscreen_states) |*slot| {
        if (slot.active and slot.tab_id == tab_id) {
            if (create) fullscreenTouch(slot);
            return slot;
        }
    }
    if (!create) return null;
    fullscreen_seq +%= 1;
    var oldest_idle: ?*FullscreenState = null;
    for (&fullscreen_states) |*slot| {
        if (!slot.active) {
            slot.* = .{ .tab_id = tab_id, .active = true, .seq = fullscreen_seq };
            return slot;
        }
        if (slot.pending == 0 and slot.element_id < 0 and (oldest_idle == null or slot.seq < oldest_idle.?.seq)) oldest_idle = slot;
    }
    const victim = oldest_idle orelse return null;
    victim.* = .{ .tab_id = tab_id, .active = true, .seq = fullscreen_seq };
    return victim;
}
export fn if_input_fullscreen_count() callconv(.c) usize {
    var n: usize = 0;
    for (fullscreen_states) |slot| {
        if (slot.active) n += 1;
    }
    return n;
}
export fn if_input_fullscreen_request(tab_id: c_int, element_id: i64) callconv(.c) c_int {
    if (element_id < 0) return abi.ERR_INVALID;
    const slot = fullscreenSlot(tab_id, true) orelse return abi.ERR_OOM;
    slot.element_id = element_id;
    slot.pending = 1;
    return abi.OK;
}
export fn if_input_fullscreen_exit_request(tab_id: c_int) callconv(.c) c_int {
    const slot = fullscreenSlot(tab_id, false) orelse return abi.OK;
    if (slot.element_id < 0 and slot.pending != 1) return abi.OK;
    fullscreenTouch(slot);
    slot.pending = -1;
    return abi.OK;
}
export fn if_input_selection_range(tab_id: c_int, out_start: ?*i64, out_end: ?*i64) callconv(.c) c_int {
    const slot = selectionSlot(tab_id, false) orelse return abi.ERR_NOT_FOUND;
    selection_seq +%= 1;
    slot.seq = selection_seq;
    if (slot.anchor < 0 or slot.focus < 0) return abi.ERR_NOT_FOUND;
    if (out_start) |o| o.* = @min(slot.anchor, slot.focus);
    if (out_end) |o| o.* = @max(slot.anchor, slot.focus);
    return abi.OK;
}
export fn if_input_fullscreen_peek(tab_id: c_int, out_element_id: ?*i64) callconv(.c) c_int {
    const slot = fullscreenSlot(tab_id, false) orelse return 0;
    if (slot.pending != 0) fullscreenTouch(slot);
    if (out_element_id) |o| o.* = slot.element_id;
    return slot.pending;
}
export fn if_input_fullscreen_take_pending(tab_id: c_int, out_element_id: ?*i64) callconv(.c) c_int {
    const slot = fullscreenSlot(tab_id, false) orelse return 0;
    fullscreenTouch(slot);
    const pending = slot.pending;
    slot.pending = 0;
    if (out_element_id) |o| o.* = slot.element_id;
    if (pending < 0) slot.element_id = -1;
    return pending;
}
export fn if_input_fullscreen_element(tab_id: c_int) callconv(.c) i64 {
    const slot = fullscreenSlot(tab_id, false) orelse return -1;
    if (slot.element_id >= 0) fullscreenTouch(slot);
    return slot.element_id;
}
export fn if_input_fullscreen_clear_tab(tab_id: c_int) callconv(.c) void {
    if (fullscreenSlot(tab_id, false)) |slot| slot.active = false;
}
