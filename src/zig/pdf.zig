const abi = @import("abi.zig");
const crypto = @import("crypto.zig");
const c = abi.c;
extern "c" fn sqrt(x: f64) f64;
extern "c" fn pow(x: f64, y: f64) f64;

extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;
extern fn if_zlib_decompress(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_deflate_decompress(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_png_encode(rgba: ?[*]const u8, width: c_int, height: c_int, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_image_decode(data: ?[*]const u8, len: usize, out: ?*Image) c_int;
extern fn if_image_free(img: ?*Image) void;
extern fn if_aes_cbc_decrypt(key: ?[*]const u8, key_len: usize, iv: ?[*]const u8, input: ?[*]const u8, out: ?[*]u8, len: usize) c_int;
extern fn if_aes_cbc_encrypt(key: ?[*]const u8, key_len: usize, iv: ?[*]const u8, input: ?[*]const u8, out: ?[*]u8, len: usize) c_int;
const Font = opaque {};
const GlyphBitmap = extern struct { width: c_int, height: c_int, left: c_int, top: c_int, stride: c_int, advance_x: f32, advance_y: f32, pixels: ?[*]u8 };
extern fn if_font_load_memory(data: ?[*]const u8, len: usize, face_index: c_int, out: ?*?*Font) c_int;
extern fn if_font_destroy(font: ?*Font) void;
extern fn if_font_rasterize_glyph(font: ?*const Font, glyph_id: u32, size: f32, flags: c_int, out: ?*GlyphBitmap) c_int;
extern fn if_font_bitmap_free(bitmap: ?*GlyphBitmap) void;
extern fn if_font_glyph_id(font: ?*const Font, codepoint: u32) u32;
const FontFaceInfo = extern struct { units_per_em: c_int, num_glyphs: c_int, ascender: c_int, descender: c_int, line_gap: c_int, weight_class: c_int, width_class: c_int, cap_height: c_int, x_height: c_int, x_min: c_int, y_min: c_int, x_max: c_int, y_max: c_int, cff_charstrings: c_int, is_cff: bool, is_bold: bool, is_italic: bool };
extern fn if_font_info(font: ?*const Font, out: ?*FontFaceInfo) c_int;
extern fn if_font_glyph_outline(font: ?*const Font, glyph_id: u32, points_xy: ?[*]f32, on_curve: ?[*]u8, contour_ends: ?[*]u32, point_cap: usize, contour_cap: usize, out_points: ?*usize, out_contours: ?*usize) c_int;
extern fn if_x509_verify_pem(chain_pem: ?[*]const u8, chain_len: usize, anchors_pem: ?[*]const u8, anchors_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) c_int;
var annot_font: ?*Font = null;
var annot_font_lock: u32 = 0;
extern "c" fn sched_yield() c_int;
fn annotFontLock() void {
    var spins: usize = 0;
    while (@cmpxchgWeak(u32, &annot_font_lock, 0, 1, .acquire, .monotonic) != null) {
        spins += 1;
        if (spins % 1024 == 0) _ = sched_yield();
    }
}
fn annotFontUnlock() void {
    @atomicStore(u32, &annot_font_lock, 0, .release);
}
export fn if_pdf_set_annotation_font(data: ?[*]const u8, len: usize, face_index: c_int) callconv(.c) c_int {
    if (len > 64 * 1024 * 1024) return abi.ERR_INVALID;
    var font: ?*Font = null;
    if (data != null and len > 0) {
        const rc = if_font_load_memory(data, len, face_index, &font);
        if (rc != abi.OK) return rc;
    }
    annotFontLock();
    const old = annot_font;
    annot_font = font;
    annotFontUnlock();
    if (old) |f| if_font_destroy(f);
    return abi.OK;
}
const Image = extern struct { width: c_int, height: c_int, pixels: ?[*]u8, frame_count: c_int, delay_ms: c_int };

fn lower(ch: u8) u8 {
    return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch;
}
fn indexOfCi(s: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0 or needle.len > s.len) return null;
    var i: usize = 0;
    while (i + needle.len <= s.len) : (i += 1) {
        if (ciEq(s[i .. i + needle.len], needle)) return i;
    }
    return null;
}
fn ciEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, 0..) |ch, i| if (lower(ch) != lower(b[i])) return false;
    return true;
}
fn eq(a: []const u8, b: []const u8) bool {
    return a.len == b.len and (a.len == 0 or c.memcmp(a.ptr, b.ptr, a.len) == 0);
}
fn indexOf(s: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return 0;
    if (s.len < needle.len) return null;
    var i: usize = 0;
    while (i + needle.len <= s.len) : (i += 1) {
        if (c.memcmp(s.ptr + i, needle.ptr, needle.len) == 0) return i;
    }
    return null;
}
fn indexOfFrom(s: []const u8, from: usize, needle: []const u8) ?usize {
    if (from >= s.len) return null;
    const r = indexOf(s[from..], needle) orelse return null;
    return from + r;
}
fn trim(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and isWs(s[a])) a += 1;
    while (b > a and isWs(s[b - 1])) b -= 1;
    return s[a..b];
}
fn isWs(ch: u8) bool {
    return ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n' or ch == 0 or ch == 12;
}
fn isDelim(ch: u8) bool {
    return isWs(ch) or ch == '(' or ch == ')' or ch == '<' or ch == '>' or ch == '[' or ch == ']' or ch == '{' or ch == '}' or ch == '/' or ch == '%';
}
fn bufStr(out: *abi.Buf, s: []const u8) c_int {
    if (s.len == 0) return abi.OK;
    return if_buf_append(out, s.ptr, s.len);
}
fn escJson(out: *abi.Buf, s: []const u8) c_int {
    var rc = if_buf_append_char(out, '"');
    if (rc != abi.OK) return rc;
    for (s) |ch| {
        rc = switch (ch) {
            '"' => if_buf_append_str(out, "\\\""),
            '\\' => if_buf_append_str(out, "\\\\"),
            '\n' => if_buf_append_str(out, "\\n"),
            '\r' => if_buf_append_str(out, "\\r"),
            '\t' => if_buf_append_str(out, "\\t"),
            else => if (ch < 0x20) if_buf_appendf(out, "\\u%04x", @as(c_uint, ch)) else if_buf_append_char(out, ch),
        };
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, '"');
}
fn appendUtf8(out: *abi.Buf, cp_in: u32) c_int {
    const cp: u32 = if (cp_in > 0x10FFFF or (cp_in >= 0xD800 and cp_in <= 0xDFFF)) 0xFFFD else cp_in;
    var enc: [4]u8 = undefined;
    var n: usize = 0;
    if (cp < 0x80) {
        enc[0] = @truncate(cp);
        n = 1;
    } else if (cp < 0x800) {
        enc[0] = @truncate(0xC0 | (cp >> 6));
        enc[1] = @truncate(0x80 | (cp & 0x3F));
        n = 2;
    } else if (cp < 0x10000) {
        enc[0] = @truncate(0xE0 | (cp >> 12));
        enc[1] = @truncate(0x80 | ((cp >> 6) & 0x3F));
        enc[2] = @truncate(0x80 | (cp & 0x3F));
        n = 3;
    } else {
        enc[0] = @truncate(0xF0 | (cp >> 18));
        enc[1] = @truncate(0x80 | ((cp >> 12) & 0x3F));
        enc[2] = @truncate(0x80 | ((cp >> 6) & 0x3F));
        enc[3] = @truncate(0x80 | (cp & 0x3F));
        n = 4;
    }
    return bufStr(out, enc[0..n]);
}
fn hexVal(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn parseNumber(s: []const u8) f64 {
    var buf: [64]u8 = undefined;
    const t = trim(s);
    const n = @min(t.len, 63);
    _ = c.memcpy(&buf, t.ptr, n);
    buf[n] = 0;
    return c.strtod(@ptrCast(&buf), null);
}
fn parseInt(s: []const u8) i64 {
    const v = parseNumber(s);
    if (!(v == v)) return 0;
    if (v >= 9223372036854775807.0) return 9223372036854775807;
    if (v <= -9223372036854775808.0) return -9223372036854775808;
    return @intFromFloat(v);
}

const Obj = struct {
    num: c_int,
    gen: c_int,
    body: []const u8,
    owned: ?[*]u8,
};
const Pdf = struct {
    data: [*]u8,
    len: usize,
    objs: ?[*]Obj,
    obj_len: usize,
    obj_cap: usize,
    pages: ?[*]c_int,
    page_len: usize,
    page_cap: usize,
    visited_nodes: ?[*]c_int,
    visited_len: usize,
    visited_cap: usize,
    version: [8]u8,
    encrypted: bool,
    unlocked: bool,
    file_key: [32]u8,
    file_key_len: usize,
    enc_r: c_int,
    enc_v: c_int,
    enc_obj: c_int,
    enc_cfm_stm: u8,
    enc_cfm_str: u8,
    perms_status: u8,
    trailer: []const u8,
    obj_index: ?[*]c_int = null,
    obj_index_len: usize = 0,
    obj_index_for: usize = 0,
    visited_hash: ?[*]c_int = null,
    visited_hash_len: usize = 0,
};
fn pdfFind(doc: *Pdf, num: c_int) ?*Obj {
    if (doc.obj_len >= 64) {
        if (doc.obj_index == null or doc.obj_index_for != doc.obj_len) {
            var cap: usize = 128;
            while (cap < doc.obj_len * 2 and cap < 2097152) cap *= 2;
            const table: ?[*]c_int = @ptrCast(@alignCast(c.calloc(cap, @sizeOf(c_int))));
            if (table) |t| {
                var i: usize = 0;
                while (i < doc.obj_len) : (i += 1) {
                    const n = doc.objs.?[i].num;
                    var slot: usize = @intCast(@mod(@as(i64, n) * 2654435761, @as(i64, @intCast(cap))));
                    while (t[slot] != 0 and doc.objs.?[@intCast(t[slot] - 1)].num != n) slot = (slot + 1) % cap;
                    t[slot] = @intCast(i + 1);
                }
                c.free(doc.obj_index);
                doc.obj_index = t;
                doc.obj_index_len = cap;
                doc.obj_index_for = doc.obj_len;
            }
        }
        if (doc.obj_index) |t| {
            var slot: usize = @intCast(@mod(@as(i64, num) * 2654435761, @as(i64, @intCast(doc.obj_index_len))));
            var probes: usize = 0;
            while (probes < doc.obj_index_len) : (probes += 1) {
                const entry = t[slot];
                if (entry == 0) return null;
                const obj = &doc.objs.?[@intCast(entry - 1)];
                if (obj.num == num) return obj;
                slot = (slot + 1) % doc.obj_index_len;
            }
            return null;
        }
    }
    var i = doc.obj_len;
    while (i > 0) {
        i -= 1;
        if (doc.objs.?[i].num == num) return &doc.objs.?[i];
    }
    return null;
}
fn pdfAddObj(doc: *Pdf, num: c_int, gen: c_int, body: []const u8, owned: ?[*]u8) bool {
    if (num <= 0 or gen < 0) return false;
    if (doc.obj_len >= 1000000) return false;
    if (doc.obj_len == doc.obj_cap) {
        const ncap: usize = if (doc.obj_cap == 0) 64 else doc.obj_cap * 2;
        const mem = c.realloc(doc.objs, ncap * @sizeOf(Obj)) orelse return false;
        doc.objs = @ptrCast(@alignCast(mem));
        doc.obj_cap = ncap;
    }
    doc.objs.?[doc.obj_len] = .{ .num = num, .gen = gen, .body = body, .owned = owned };
    doc.obj_len += 1;
    return true;
}
fn skipWs(s: []const u8, pos: *usize) void {
    while (pos.* < s.len) {
        if (s[pos.*] == '%') {
            while (pos.* < s.len and s[pos.*] != '\n') pos.* += 1;
        } else if (isWs(s[pos.*])) {
            pos.* += 1;
        } else break;
    }
}
fn readToken(s: []const u8, pos: *usize) []const u8 {
    skipWs(s, pos);
    if (pos.* >= s.len) return "";
    const start = pos.*;
    if (s[pos.*] == '<' and pos.* + 1 < s.len and s[pos.* + 1] == '<') {
        pos.* += 2;
        return s[start..pos.*];
    }
    if (s[pos.*] == '>' and pos.* + 1 < s.len and s[pos.* + 1] == '>') {
        pos.* += 2;
        return s[start..pos.*];
    }
    if (isDelim(s[pos.*]) and s[pos.*] != '/') {
        pos.* += 1;
        return s[start..pos.*];
    }
    if (s[pos.*] == '/') pos.* += 1;
    while (pos.* < s.len and !isDelim(s[pos.*])) pos.* += 1;
    return s[start..pos.*];
}
fn dictValueSpan(dict: []const u8, key: []const u8) ?[]const u8 {
    var pos: usize = 0;
    var depth: c_int = 0;
    var saw_open = false;
    while (pos < dict.len) {
        skipWs(dict, &pos);
        if (pos >= dict.len) break;
        if (dict[pos] == '(') {
            _ = readPdfString(dict, &pos, null);
            continue;
        }
        if (dict[pos] == '<' and !(pos + 1 < dict.len and dict[pos + 1] == '<')) {
            while (pos < dict.len and dict[pos] != '>') pos += 1;
            if (pos < dict.len) pos += 1;
            continue;
        }
        const tok = readToken(dict, &pos);
        if (tok.len == 0) break;
        if (eq(tok, "<<")) {
            depth += 1;
            saw_open = true;
            continue;
        }
        if (eq(tok, ">>")) {
            depth -= 1;
            if (saw_open and depth <= 0) break;
            continue;
        }
        const key_depth: c_int = if (saw_open) 1 else 0;
        if (depth == key_depth and tok.len > 1 and tok[0] == '/') {
            skipWs(dict, &pos);
            const vstart = pos;
            const vend = valueEnd(dict, pos);
            if (eq(tok[1..], key)) return dict[vstart..vend];
            pos = vend;
            continue;
        }
    }
    return null;
}
fn valueEnd(s: []const u8, start: usize) usize {
    var pos = start;
    skipWs(s, &pos);
    if (pos >= s.len) return pos;
    if (s[pos] == '(') {
        _ = readPdfString(s, &pos, null);
        return pos;
    }
    if (s[pos] == '<' and pos + 1 < s.len and s[pos + 1] == '<') {
        var depth: c_int = 0;
        while (pos < s.len) {
            const tok = readToken(s, &pos);
            if (eq(tok, "<<")) depth += 1;
            if (eq(tok, ">>")) {
                depth -= 1;
                if (depth == 0) break;
            }
            if (tok.len == 0) break;
        }
        return pos;
    }
    if (s[pos] == '<') {
        while (pos < s.len and s[pos] != '>') pos += 1;
        if (pos < s.len) pos += 1;
        return pos;
    }
    if (s[pos] == '[') {
        var depth: c_int = 0;
        while (pos < s.len) {
            if (s[pos] == '(') {
                _ = readPdfString(s, &pos, null);
                continue;
            }
            if (s[pos] == '[') depth += 1;
            if (s[pos] == ']') {
                depth -= 1;
                pos += 1;
                if (depth == 0) break;
                continue;
            }
            pos += 1;
        }
        return pos;
    }
    const first = readToken(s, &pos);
    const save = pos;
    const second = readToken(s, &pos);
    const third = readToken(s, &pos);
    if (isIntegerToken(first) and isIntegerToken(second) and eq(third, "R")) return pos;
    return save;
}
fn isIntegerToken(s: []const u8) bool {
    if (s.len == 0) return false;
    var i: usize = 0;
    if (s[0] == '-' or s[0] == '+') i = 1;
    if (i >= s.len) return false;
    while (i < s.len) : (i += 1) if (s[i] < '0' or s[i] > '9') return false;
    return true;
}
fn refOf(value: []const u8) ?c_int {
    var pos: usize = 0;
    const a = readToken(value, &pos);
    const b = readToken(value, &pos);
    const r = readToken(value, &pos);
    if (isIntegerToken(a) and isIntegerToken(b) and eq(r, "R")) return @intCast(parseInt(a));
    return null;
}
fn resolve(doc: *Pdf, value: []const u8) []const u8 {
    if (refOf(value)) |num| {
        if (pdfFind(doc, num)) |obj| return obj.body;
        return "";
    }
    return value;
}
fn dictOf(doc: *Pdf, value: []const u8) []const u8 {
    const body = resolve(doc, value);
    if (indexOf(body, "<<")) |at| {
        const end = valueEnd(body, at);
        return body[at..end];
    }
    return body;
}
fn nameOf(value: []const u8) []const u8 {
    const t = trim(value);
    if (t.len > 0 and t[0] == '/') {
        var i: usize = 1;
        while (i < t.len and !isDelim(t[i])) i += 1;
        return t[1..i];
    }
    return "";
}
fn readPdfString(s: []const u8, pos: *usize, out: ?*abi.Buf) bool {
    skipWs(s, pos);
    if (pos.* >= s.len) return false;
    if (s[pos.*] == '<' and !(pos.* + 1 < s.len and s[pos.* + 1] == '<')) {
        pos.* += 1;
        var hi: ?u8 = null;
        while (pos.* < s.len and s[pos.*] != '>') {
            const v = hexVal(s[pos.*]);
            if (v) |hv| {
                if (hi) |h| {
                    if (out) |o| _ = if_buf_append_char(o, (h << 4) | hv);
                    hi = null;
                } else hi = hv;
            }
            pos.* += 1;
        }
        if (hi) |h| {
            if (out) |o| _ = if_buf_append_char(o, h << 4);
        }
        if (pos.* < s.len) pos.* += 1;
        return true;
    }
    if (s[pos.*] != '(') return false;
    pos.* += 1;
    var depth: c_int = 1;
    while (pos.* < s.len and depth > 0) {
        const ch = s[pos.*];
        pos.* += 1;
        if (ch == '\\') {
            if (pos.* >= s.len) break;
            const e = s[pos.*];
            pos.* += 1;
            switch (e) {
                'n' => if (out) |o| {
                    _ = if_buf_append_char(o, '\n');
                },
                'r' => if (out) |o| {
                    _ = if_buf_append_char(o, '\r');
                },
                't' => if (out) |o| {
                    _ = if_buf_append_char(o, '\t');
                },
                'b' => if (out) |o| {
                    _ = if_buf_append_char(o, 8);
                },
                'f' => if (out) |o| {
                    _ = if_buf_append_char(o, 12);
                },
                '(', ')', '\\' => if (out) |o| {
                    _ = if_buf_append_char(o, e);
                },
                '\r' => {
                    if (pos.* < s.len and s[pos.*] == '\n') pos.* += 1;
                },
                '\n' => {},
                '0'...'7' => {
                    var v: u32 = e - '0';
                    var count: usize = 1;
                    while (count < 3 and pos.* < s.len and s[pos.*] >= '0' and s[pos.*] <= '7') : (count += 1) {
                        v = v * 8 + (s[pos.*] - '0');
                        pos.* += 1;
                    }
                    if (out) |o| _ = if_buf_append_char(o, @truncate(v));
                },
                else => if (out) |o| {
                    _ = if_buf_append_char(o, e);
                },
            }
        } else if (ch == '(') {
            depth += 1;
            if (out) |o| _ = if_buf_append_char(o, ch);
        } else if (ch == ')') {
            depth -= 1;
            if (depth > 0) {
                if (out) |o| _ = if_buf_append_char(o, ch);
            }
        } else {
            if (out) |o| _ = if_buf_append_char(o, ch);
        }
    }
    return true;
}
fn stringValue(doc: *Pdf, value: []const u8, out: *abi.Buf) bool {
    const body = resolve(doc, value);
    var pos: usize = 0;
    skipWs(body, &pos);
    if (pos < body.len and (body[pos] == '(' or body[pos] == '<')) {
        const start_len = out.len;
        if (!readPdfString(body, &pos, out)) return false;
        if (doc.encrypted and doc.unlocked and out.len > start_len) {
            var oi: usize = 0;
            while (oi < doc.obj_len) : (oi += 1) {
                const obj = &doc.objs.?[oi];
                if (obj.num == doc.enc_obj) continue;
                const base = @intFromPtr(obj.body.ptr);
                const vp = @intFromPtr(body.ptr);
                if (vp >= base and vp < base + obj.body.len) {
                    var work: abi.Buf = undefined;
                    if_buf_init(&work);
                    _ = if_buf_append(&work, out.data.? + start_len, out.len - start_len);
                    if (decryptObjectData(doc, obj.num, obj.gen, &work, false) == abi.OK) {
                        out.len = start_len;
                        _ = if_buf_append(out, work.data, work.len);
                    }
                    if_buf_free(&work);
                    break;
                }
            }
        }
        return true;
    }
    if (pos < body.len and body[pos] == '/') {
        _ = bufStr(out, nameOf(body[pos..]));
        return true;
    }
    return false;
}
fn pdfDocStringToUtf8(raw: []const u8, out: *abi.Buf) c_int {
    if (raw.len >= 2 and raw[0] == 0xFE and raw[1] == 0xFF) {
        var i: usize = 2;
        while (i + 1 < raw.len) : (i += 2) {
            var cp: u32 = (@as(u32, raw[i]) << 8) | raw[i + 1];
            if (cp >= 0xD800 and cp <= 0xDBFF and i + 3 < raw.len) {
                const lo: u32 = (@as(u32, raw[i + 2]) << 8) | raw[i + 3];
                if (lo >= 0xDC00 and lo <= 0xDFFF) {
                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                    i += 2;
                }
            }
            const rc = appendUtf8(out, cp);
            if (rc != abi.OK) return rc;
        }
        return abi.OK;
    }
    if (raw.len >= 3 and raw[0] == 0xEF and raw[1] == 0xBB and raw[2] == 0xBF) return bufStr(out, raw[3..]);
    for (raw) |ch| {
        const rc = appendUtf8(out, winAnsiCp(ch));
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn winAnsiCp(ch: u8) u32 {
    if (ch < 0x80 or ch >= 0xA0) return ch;
    const table = [_]u32{ 0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0x017D, 0xFFFD, 0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178 };
    return table[ch - 0x80];
}
fn arrayNumbers(doc: *Pdf, value: []const u8, out: [*]f64, cap: usize) usize {
    const body = resolve(doc, value);
    var pos: usize = 0;
    var count: usize = 0;
    while (pos < body.len and count < cap) {
        skipWs(body, &pos);
        if (pos >= body.len) break;
        if (body[pos] == '[' or body[pos] == ']') {
            pos += 1;
            continue;
        }
        const tok = readToken(body, &pos);
        if (tok.len == 0) break;
        if ((tok[0] >= '0' and tok[0] <= '9') or tok[0] == '-' or tok[0] == '+' or tok[0] == '.') {
            out[count] = parseNumber(tok);
            count += 1;
        }
    }
    return count;
}
fn arrayRefs(doc: *Pdf, value: []const u8, out: [*]c_int, cap: usize) usize {
    if (cap > 0) {
        if (refOf(value)) |num| {
            const resolved = trim(resolve(doc, value));
            if (resolved.len == 0 or resolved[0] != '[') {
                out[0] = num;
                return 1;
            }
        }
    }
    const body = resolve(doc, value);
    var pos: usize = 0;
    var count: usize = 0;
    var pending: [2]c_int = .{ 0, 0 };
    var pending_n: usize = 0;
    while (pos < body.len and count < cap) {
        const tok = readToken(body, &pos);
        if (tok.len == 0) break;
        if (isIntegerToken(tok)) {
            if (pending_n < 2) {
                pending[pending_n] = @intCast(parseInt(tok));
                pending_n += 1;
            }
        } else if (eq(tok, "R")) {
            if (pending_n == 2) {
                out[count] = pending[0];
                count += 1;
            }
            pending_n = 0;
        } else if (eq(tok, "[") or eq(tok, "]")) {
            pending_n = 0;
        } else {
            pending_n = 0;
        }
    }
    return count;
}
fn streamData(doc: *Pdf, obj: *Obj, out: *abi.Buf) c_int {
    const body = obj.body;
    const spos = indexOf(body, "stream") orelse return abi.ERR_NOT_FOUND;
    var start = spos + 6;
    if (start < body.len and body[start] == '\r') start += 1;
    if (start < body.len and body[start] == '\n') start += 1;
    var end = body.len;
    if (indexOfFrom(body, start, "endstream")) |e| {
        end = e;
        while (end > start and (body[end - 1] == '\n' or body[end - 1] == '\r')) end -= 1;
    }
    const dict = dictOf(doc, body);
    var raw_len = end - start;
    if (dictValueSpan(dict, "Length")) |lv| {
        const resolved = resolve(doc, lv);
        const declared = parseInt(trim(resolved));
        if (declared > 0 and declared <= @as(i64, @intCast(raw_len)) + 2) {
            raw_len = @min(raw_len, @as(usize, @intCast(declared)));
        }
    }
    var work: abi.Buf = undefined;
    if_buf_init(&work);
    defer if_buf_free(&work);
    var rc = if_buf_append(&work, body.ptr + start, raw_len);
    if (rc != abi.OK) return rc;
    if (doc.encrypted and doc.unlocked) {
        rc = decryptObjectData(doc, obj.num, obj.gen, &work, true);
        if (rc != abi.OK) return rc;
    }
    var filters: [8][]const u8 = undefined;
    var filter_count: usize = 0;
    if (dictValueSpan(dict, "Filter")) |fv| {
        const resolved = resolve(doc, fv);
        var pos: usize = 0;
        while (pos < resolved.len) {
            const tok = readToken(resolved, &pos);
            if (tok.len == 0) break;
            if (tok[0] == '/') {
                if (filter_count >= 8) return abi.ERR_UNSUPPORTED;
                filters[filter_count] = tok[1..];
                filter_count += 1;
            }
        }
    }
    var parms_list: [8][]const u8 = .{ "", "", "", "", "", "", "", "" };
    var parms_count: usize = 0;
    const parms_value = dictValueSpan(dict, "DecodeParms") orelse dictValueSpan(dict, "DP");
    if (parms_value) |pv| {
        const resolved = resolve(doc, pv);
        const trimmed = trim(resolved);
        if (trimmed.len > 0 and trimmed[0] == '[') {
            var pos: usize = 0;
            while (pos < resolved.len and parms_count < 8) {
                skipWs(resolved, &pos);
                if (pos >= resolved.len or resolved[pos] == ']') break;
                if (resolved[pos] == '[') {
                    pos += 1;
                    continue;
                }
                const vend = valueEnd(resolved, pos);
                const elem = resolve(doc, resolved[pos..vend]);
                if (indexOf(elem, "<<")) |at| {
                    parms_list[parms_count] = elem[at..valueEnd(elem, at)];
                }
                parms_count += 1;
                pos = vend;
            }
        } else if (indexOf(resolved, "<<")) |at| {
            parms_list[0] = resolved[at..valueEnd(resolved, at)];
            parms_count = 1;
        }
    }
    var fi: usize = 0;
    while (fi < filter_count) : (fi += 1) {
        const fname = filters[fi];
        const input: []const u8 = if (work.data) |d| d[0..work.len] else "";
        var next: abi.Buf = undefined;
        if_buf_init(&next);
        rc = abi.OK;
        if (eq(fname, "FlateDecode") or eq(fname, "Fl")) {
            var out_data: ?[*]u8 = null;
            var out_len: usize = 0;
            rc = if_zlib_decompress(input.ptr, input.len, &out_data, &out_len);
            if (rc != abi.OK) {
                rc = if_deflate_decompress(input.ptr, input.len, &out_data, &out_len);
            }
            if (rc == abi.OK) {
                if (out_len > 0) rc = if_buf_append(&next, out_data, out_len);
                c.free(out_data);
            }
        } else if (eq(fname, "ASCIIHexDecode") or eq(fname, "AHx")) {
            var hi: ?u8 = null;
            for (input) |ch| {
                if (ch == '>') break;
                if (hexVal(ch)) |hv| {
                    if (hi) |h| {
                        rc = if_buf_append_char(&next, (h << 4) | hv);
                        hi = null;
                    } else hi = hv;
                    if (rc != abi.OK) break;
                }
            }
            if (rc == abi.OK) {
                if (hi) |h| rc = if_buf_append_char(&next, h << 4);
            }
        } else if (eq(fname, "ASCII85Decode") or eq(fname, "A85")) {
            rc = ascii85Decode(input, &next);
        } else if (eq(fname, "RunLengthDecode") or eq(fname, "RL")) {
            var i: usize = 0;
            while (i < input.len) {
                const len_byte = input[i];
                i += 1;
                if (len_byte == 128) break;
                if (len_byte < 128) {
                    const n = @min(@as(usize, len_byte) + 1, input.len - i);
                    rc = if_buf_append(&next, input.ptr + i, n);
                    i += n;
                } else {
                    if (i >= input.len) break;
                    const ch = input[i];
                    i += 1;
                    var k: usize = 0;
                    while (k < 257 - @as(usize, len_byte)) : (k += 1) {
                        rc = if_buf_append_char(&next, ch);
                        if (rc != abi.OK) break;
                    }
                }
                if (rc != abi.OK) break;
            }
        } else if (eq(fname, "LZWDecode") or eq(fname, "LZW")) {
            var early: c_int = 1;
            if (fi < parms_count) {
                if (dictValueSpan(parms_list[fi], "EarlyChange")) |ev| early = @intCast(parseInt(trim(resolve(doc, ev))));
            }
            rc = lzwDecode(input, &next, early);
        } else if (eq(fname, "CCITTFaxDecode") or eq(fname, "CCF")) {
            rc = ccittDecode(doc, dict, if (fi < parms_count) parms_list[fi] else "", input, &next);
        } else if (eq(fname, "JBIG2Decode")) {
            rc = jbig2Decode(doc, dict, if (fi < parms_count) parms_list[fi] else "", input, &next);
        } else if (eq(fname, "DCTDecode") or eq(fname, "DCT") or eq(fname, "JPXDecode") or eq(fname, "Crypt")) {
            rc = bufStr(&next, input);
        } else {
            if_buf_free(&next);
            return abi.ERR_UNSUPPORTED;
        }
        if (rc != abi.OK) {
            if_buf_free(&next);
            return rc;
        }
        if (fi < parms_count and !eq(fname, "CCITTFaxDecode") and !eq(fname, "CCF") and !eq(fname, "JBIG2Decode")) {
            rc = applyPredictor(doc, parms_list[fi], &next);
            if (rc != abi.OK) {
                if_buf_free(&next);
                return rc;
            }
        }
        if (next.len > 256 * 1024 * 1024) {
            if_buf_free(&next);
            return abi.ERR_UNSUPPORTED;
        }
        if_buf_free(&work);
        work = next;
    }
    if (out.len + work.len > 512 * 1024 * 1024) return abi.ERR_UNSUPPORTED;
    if (work.len > 0) {
        rc = if_buf_append(out, work.data, work.len);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn ascii85Decode(input: []const u8, out: *abi.Buf) c_int {
    var group: [5]u8 = undefined;
    var n: usize = 0;
    var i: usize = 0;
    if (input.len >= 2 and input[0] == '<' and input[1] == '~') i = 2;
    while (i < input.len) : (i += 1) {
        const ch = input[i];
        if (isWs(ch)) continue;
        if (ch == '~') break;
        if (ch == 'z' and n == 0) {
            const rc = if_buf_append(out, "\x00\x00\x00\x00", 4);
            if (rc != abi.OK) return rc;
            continue;
        }
        if (ch < '!' or ch > 'u') continue;
        group[n] = ch - '!';
        n += 1;
        if (n == 5) {
            var v: u32 = 0;
            for (group) |g| v = v * 85 + g;
            var bytes: [4]u8 = .{ @truncate(v >> 24), @truncate(v >> 16), @truncate(v >> 8), @truncate(v) };
            const rc = if_buf_append(out, &bytes, 4);
            if (rc != abi.OK) return rc;
            n = 0;
        }
    }
    if (n > 1) {
        var j = n;
        while (j < 5) : (j += 1) group[j] = 84;
        var v: u32 = 0;
        for (group) |g| v = v * 85 + g;
        var bytes: [4]u8 = .{ @truncate(v >> 24), @truncate(v >> 16), @truncate(v >> 8), @truncate(v) };
        return if_buf_append(out, &bytes, n - 1);
    }
    return abi.OK;
}
fn lzwDecode(input: []const u8, out: *abi.Buf, early_change: c_int) c_int {
    const LzwEntry = struct { prefix: i32, ch: u8, len: u32 };
    var table: [4096]LzwEntry = undefined;
    var table_len: usize = 258;
    var code_bits: u32 = 9;
    var bitpos: usize = 0;
    var prev: i32 = -1;
    {
        var i: usize = 0;
        while (i < 256) : (i += 1) table[i] = .{ .prefix = -1, .ch = @truncate(i), .len = 1 };
    }
    while (true) {
        if (bitpos + code_bits > input.len * 8) break;
        var code: u32 = 0;
        var b: u32 = 0;
        while (b < code_bits) : (b += 1) {
            const byte = input[(bitpos + b) / 8];
            const bit: u32 = (byte >> @intCast(7 - ((bitpos + b) % 8))) & 1;
            code = (code << 1) | bit;
        }
        bitpos += code_bits;
        if (code == 256) {
            table_len = 258;
            code_bits = 9;
            prev = -1;
            {
                var ri: usize = 0;
                while (ri < 256) : (ri += 1) table[ri] = .{ .prefix = -1, .ch = @truncate(ri), .len = 1 };
            }
            continue;
        }
        if (code == 257) break;
        var stack: [4096]u8 = undefined;
        var stack_len: usize = 0;
        var first_char: u8 = 0;
        if (code < table_len) {
            var cur: i32 = @intCast(code);
            while (cur >= 0) {
                if (stack_len >= stack.len) return abi.ERR_PARSE;
                stack[stack_len] = table[@intCast(cur)].ch;
                stack_len += 1;
                cur = table[@intCast(cur)].prefix;
            }
            first_char = stack[stack_len - 1];
        } else if (code == table_len and prev >= 0) {
            var cur: i32 = prev;
            while (cur >= 0) {
                if (stack_len >= stack.len) return abi.ERR_PARSE;
                stack[stack_len] = table[@intCast(cur)].ch;
                stack_len += 1;
                cur = table[@intCast(cur)].prefix;
            }
            first_char = stack[stack_len - 1];
            if (stack_len >= stack.len) return abi.ERR_PARSE;
            var rev: [4096]u8 = undefined;
            var ri: usize = 0;
            while (ri < stack_len) : (ri += 1) rev[ri] = stack[stack_len - 1 - ri];
            rev[stack_len] = first_char;
            const rc = if_buf_append(out, &rev, stack_len + 1);
            if (rc != abi.OK) return rc;
            if (table_len < 4096) {
                table[table_len] = .{ .prefix = prev, .ch = first_char, .len = table[@intCast(prev)].len + 1 };
                table_len += 1;
                const limit: usize = if (early_change != 0) (@as(usize, 1) << @intCast(code_bits)) - 1 else (@as(usize, 1) << @intCast(code_bits));
                if (table_len >= limit and code_bits < 12) code_bits += 1;
            }
            prev = @intCast(code);
            continue;
        } else {
            return abi.ERR_PARSE;
        }
        var rev: [4096]u8 = undefined;
        var ri: usize = 0;
        while (ri < stack_len) : (ri += 1) rev[ri] = stack[stack_len - 1 - ri];
        const rc = if_buf_append(out, &rev, stack_len);
        if (rc != abi.OK) return rc;
        if (prev >= 0 and table_len < 4096) {
            table[table_len] = .{ .prefix = prev, .ch = first_char, .len = table[@intCast(prev)].len + 1 };
            table_len += 1;
            const limit: usize = if (early_change != 0) (@as(usize, 1) << @intCast(code_bits)) - 1 else (@as(usize, 1) << @intCast(code_bits));
            if (table_len >= limit and code_bits < 12) code_bits += 1;
        }
        prev = @intCast(code);
    }
    return abi.OK;
}
fn applyPredictor(doc: *Pdf, parms: []const u8, data: *abi.Buf) c_int {
    var predictor: c_int = 1;
    var columns: usize = 1;
    var colors: usize = 1;
    var bpc: usize = 8;
    if (dictValueSpan(parms, "Predictor")) |v| predictor = @intCast(parseInt(trim(resolve(doc, v))));
    if (dictValueSpan(parms, "Columns")) |v| columns = @intCast(@max(parseInt(trim(resolve(doc, v))), 1));
    if (dictValueSpan(parms, "Colors")) |v| colors = @intCast(@max(parseInt(trim(resolve(doc, v))), 1));
    if (dictValueSpan(parms, "BitsPerComponent")) |v| bpc = @intCast(@max(parseInt(trim(resolve(doc, v))), 1));
    if (predictor <= 1) return abi.OK;
    const row_size = (columns * colors * bpc + 7) / 8;
    const bpp = @max((colors * bpc + 7) / 8, 1);
    const input: []const u8 = if (data.data) |d| d[0..data.len] else "";
    var out: abi.Buf = undefined;
    if_buf_init(&out);
    defer if_buf_free(&out);
    if (predictor == 2) {
        var i: usize = 0;
        var prev_row: ?[*]u8 = null;
        defer c.free(prev_row);
        while (i + row_size <= input.len) {
            const row = abi.allocBytes(row_size) orelse return abi.ERR_OOM;
            _ = c.memcpy(row, input.ptr + i, row_size);
            var j: usize = bpp;
            while (j < row_size) : (j += 1) row[j] +%= row[j - bpp];
            const rc = if_buf_append(&out, row, row_size);
            c.free(prev_row);
            prev_row = row;
            if (rc != abi.OK) return rc;
            i += row_size;
        }
    } else if (predictor >= 10) {
        var i: usize = 0;
        var prev: ?[*]u8 = null;
        defer c.free(prev);
        while (i < input.len) {
            const filter = input[i];
            i += 1;
            if (i + row_size > input.len) break;
            const row = abi.allocBytes(row_size) orelse return abi.ERR_OOM;
            _ = c.memcpy(row, input.ptr + i, row_size);
            i += row_size;
            var j: usize = 0;
            while (j < row_size) : (j += 1) {
                const left: u8 = if (j >= bpp) row[j - bpp] else 0;
                const up: u8 = if (prev) |p| p[j] else 0;
                const up_left: u8 = if (prev != null and j >= bpp) prev.?[j - bpp] else 0;
                row[j] = switch (filter) {
                    0 => row[j],
                    1 => row[j] +% left,
                    2 => row[j] +% up,
                    3 => row[j] +% @as(u8, @truncate((@as(u32, left) + up) / 2)),
                    4 => row[j] +% paeth(left, up, up_left),
                    else => row[j],
                };
            }
            const rc = if_buf_append(&out, row, row_size);
            c.free(prev);
            prev = row;
            if (rc != abi.OK) return rc;
        }
    } else {
        return abi.OK;
    }
    if_buf_free(data);
    data.* = out;
    if_buf_init(&out);
    return abi.OK;
}
fn paeth(a: u8, b: u8, cc: u8) u8 {
    const p: i32 = @as(i32, a) + @as(i32, b) - @as(i32, cc);
    const pa = @abs(p - @as(i32, a));
    const pb = @abs(p - @as(i32, b));
    const pc = @abs(p - @as(i32, cc));
    if (pa <= pb and pa <= pc) return a;
    if (pb <= pc) return b;
    return cc;
}
fn rc4(key: []const u8, data: [*]u8, len: usize) void {
    var s: [256]u8 = undefined;
    var i: usize = 0;
    while (i < 256) : (i += 1) s[i] = @truncate(i);
    var j: usize = 0;
    i = 0;
    while (i < 256) : (i += 1) {
        j = (j + s[i] + key[i % key.len]) & 0xFF;
        const tmp = s[i];
        s[i] = s[j];
        s[j] = tmp;
    }
    i = 0;
    j = 0;
    var n: usize = 0;
    while (n < len) : (n += 1) {
        i = (i + 1) & 0xFF;
        j = (j + s[i]) & 0xFF;
        const tmp = s[i];
        s[i] = s[j];
        s[j] = tmp;
        data[n] ^= s[(@as(usize, s[i]) + s[j]) & 0xFF];
    }
}
fn decryptObjectData(doc: *Pdf, num: c_int, gen: c_int, work: *abi.Buf, is_stream: bool) c_int {
    if (work.len == 0) return abi.OK;
    const cfm = if (is_stream) doc.enc_cfm_stm else doc.enc_cfm_str;
    if (cfm == 1) return abi.OK;
    if (doc.enc_v >= 5) {
        if (work.len < 32) return abi.ERR_PARSE;
        const iv = work.data.?[0..16];
        const ct_len = (work.len - 16) / 16 * 16;
        if (ct_len == 0) return abi.ERR_PARSE;
        var plain: abi.Buf = undefined;
        if_buf_init(&plain);
        defer if_buf_free(&plain);
        const buf = abi.allocBytes(ct_len) orelse return abi.ERR_OOM;
        defer c.free(buf);
        const rc = if_aes_cbc_decrypt(&doc.file_key, 32, iv, work.data.? + 16, buf, ct_len);
        if (rc != abi.OK) return rc;
        var plain_len = ct_len;
        const pad = buf[ct_len - 1];
        if (pad >= 1 and pad <= 16 and pad <= ct_len) plain_len = ct_len - pad;
        const rc2 = if_buf_append(&plain, buf, plain_len);
        if (rc2 != abi.OK) return rc2;
        if_buf_free(work);
        work.* = plain;
        if_buf_init(&plain);
        return abi.OK;
    }
    var key_input: [64]u8 = undefined;
    _ = c.memcpy(&key_input, &doc.file_key, doc.file_key_len);
    var pos = doc.file_key_len;
    key_input[pos] = @truncate(@as(u32, @bitCast(num)));
    key_input[pos + 1] = @truncate(@as(u32, @bitCast(num)) >> 8);
    key_input[pos + 2] = @truncate(@as(u32, @bitCast(num)) >> 16);
    key_input[pos + 3] = @truncate(@as(u32, @bitCast(gen)));
    key_input[pos + 4] = @truncate(@as(u32, @bitCast(gen)) >> 8);
    pos += 5;
    const use_aes = if (cfm != 0) cfm == 3 else doc.enc_v >= 4;
    if (use_aes) {
        _ = c.memcpy(&key_input[pos], "sAlT", 4);
        pos += 4;
    }
    var digest: [16]u8 = undefined;
    crypto.md5(&key_input, pos, &digest);
    const key_len = @min(doc.file_key_len + 5, 16);
    if (use_aes) {
        if (work.len < 32) return abi.ERR_PARSE;
        const ct_len = (work.len - 16) / 16 * 16;
        const buf = abi.allocBytes(ct_len) orelse return abi.ERR_OOM;
        defer c.free(buf);
        const rc = if_aes_cbc_decrypt(&digest, key_len, work.data.?, work.data.? + 16, buf, ct_len);
        if (rc != abi.OK) return rc;
        var plain_len = ct_len;
        const pad = buf[ct_len - 1];
        if (pad >= 1 and pad <= 16 and pad <= ct_len) plain_len = ct_len - pad;
        var plain: abi.Buf = undefined;
        if_buf_init(&plain);
        const rc2 = if_buf_append(&plain, buf, plain_len);
        if (rc2 != abi.OK) {
            if_buf_free(&plain);
            return rc2;
        }
        if_buf_free(work);
        work.* = plain;
        return abi.OK;
    }
    rc4(digest[0..key_len], work.data.?, work.len);
    return abi.OK;
}
const padding_bytes = [_]u8{ 0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, 0x56, 0xFF, 0xFA, 0x01, 0x08, 0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E, 0x80, 0x2F, 0x0C, 0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A };
fn padPassword(password: []const u8, out: *[32]u8) void {
    const n = @min(password.len, 32);
    if (n > 0) _ = c.memcpy(out, password.ptr, n);
    if (n < 32) _ = c.memcpy(out[n..].ptr, &padding_bytes, 32 - n);
}
fn tryUnlock(doc: *Pdf, password: []const u8) bool {
    const trailer = doc.trailer;
    const enc_value = dictValueSpan(trailer, "Encrypt") orelse return true;
    const enc_dict = dictOf(doc, enc_value);
    var o_entry: abi.Buf = undefined;
    if_buf_init(&o_entry);
    defer if_buf_free(&o_entry);
    var u_entry: abi.Buf = undefined;
    if_buf_init(&u_entry);
    defer if_buf_free(&u_entry);
    var id_entry: abi.Buf = undefined;
    if_buf_init(&id_entry);
    defer if_buf_free(&id_entry);
    if (dictValueSpan(enc_dict, "O")) |v| _ = stringValue(doc, v, &o_entry);
    if (dictValueSpan(enc_dict, "U")) |v| _ = stringValue(doc, v, &u_entry);
    if (dictValueSpan(trailer, "ID")) |v| {
        const resolved = resolve(doc, v);
        var pos: usize = 0;
        while (pos < resolved.len) {
            skipWs(resolved, &pos);
            if (pos < resolved.len and (resolved[pos] == '(' or resolved[pos] == '<')) {
                _ = readPdfString(resolved, &pos, &id_entry);
                break;
            }
            pos += 1;
        }
    }
    var r: c_int = 2;
    var vnum: c_int = 1;
    var key_bits: c_int = 40;
    var perms: i64 = -4;
    if (dictValueSpan(enc_dict, "R")) |v| r = @intCast(parseInt(trim(resolve(doc, v))));
    if (dictValueSpan(enc_dict, "V")) |v| vnum = @intCast(parseInt(trim(resolve(doc, v))));
    if (dictValueSpan(enc_dict, "Length")) |v| key_bits = @intCast(parseInt(trim(resolve(doc, v))));
    if (dictValueSpan(enc_dict, "P")) |v| perms = parseInt(trim(resolve(doc, v)));
    doc.enc_r = r;
    doc.enc_v = vnum;
    doc.enc_obj = refOf(enc_value) orelse -1;
    doc.enc_cfm_stm = 0;
    doc.enc_cfm_str = 0;
    if (dictValueSpan(enc_dict, "CF")) |cf_value| {
        const cf_dict = dictOf(doc, cf_value);
        const which = [_]struct { key: []const u8, slot: *u8 }{ .{ .key = "StmF", .slot = &doc.enc_cfm_stm }, .{ .key = "StrF", .slot = &doc.enc_cfm_str } };
        for (which) |w| {
            if (dictValueSpan(enc_dict, w.key)) |name_value| {
                const filter_name = nameOf(resolve(doc, name_value));
                if (eq(filter_name, "Identity")) {
                    w.slot.* = 1;
                } else if (dictValueSpan(cf_dict, filter_name)) |filter_value| {
                    const filter_dict = dictOf(doc, filter_value);
                    if (dictValueSpan(filter_dict, "CFM")) |cfm_value| {
                        const cfm_name = nameOf(resolve(doc, cfm_value));
                        if (eq(cfm_name, "None")) {
                            w.slot.* = 1;
                        } else if (eq(cfm_name, "V2")) {
                            w.slot.* = 2;
                        } else if (eq(cfm_name, "AESV2")) {
                            w.slot.* = 3;
                        } else if (eq(cfm_name, "AESV3")) {
                            w.slot.* = 4;
                        }
                    }
                }
            }
        }
    }
    if (r >= 5) return tryUnlockR5(doc, enc_dict, password);
    if (o_entry.len < 32 or u_entry.len < 32) return false;
    const key_len: usize = @intCast(@divTrunc(@max(key_bits, 40), 8));
    var encrypt_metadata = true;
    if (dictValueSpan(enc_dict, "EncryptMetadata")) |v| {
        if (eq(trim(resolve(doc, v)), "false")) encrypt_metadata = false;
    }
    var attempt: usize = 0;
    while (attempt < 2) : (attempt += 1) {
        var padded: [32]u8 = undefined;
        if (attempt == 0) {
            padPassword(password, &padded);
        } else {
            var owner_padded: [32]u8 = undefined;
            padPassword(password, &owner_padded);
            var owner_digest: [16]u8 = undefined;
            crypto.md5(&owner_padded, 32, &owner_digest);
            if (r >= 3) {
                var i: usize = 0;
                while (i < 50) : (i += 1) crypto.md5(&owner_digest, key_len, &owner_digest);
            }
            _ = c.memcpy(&padded, o_entry.data.?, 32);
            if (r == 2) {
                rc4(owner_digest[0..key_len], &padded, 32);
            } else {
                var i: usize = 20;
                while (i > 0) {
                    i -= 1;
                    var k: [16]u8 = undefined;
                    var j: usize = 0;
                    while (j < key_len) : (j += 1) k[j] = owner_digest[j] ^ @as(u8, @truncate(i));
                    rc4(k[0..key_len], &padded, 32);
                }
            }
        }
        var hash_input: abi.Buf = undefined;
        if_buf_init(&hash_input);
        defer if_buf_free(&hash_input);
        _ = if_buf_append(&hash_input, &padded, 32);
        _ = if_buf_append(&hash_input, o_entry.data, 32);
        var p_bytes: [4]u8 = .{ @truncate(@as(u64, @bitCast(perms))), @truncate(@as(u64, @bitCast(perms)) >> 8), @truncate(@as(u64, @bitCast(perms)) >> 16), @truncate(@as(u64, @bitCast(perms)) >> 24) };
        _ = if_buf_append(&hash_input, &p_bytes, 4);
        if (id_entry.len > 0) _ = if_buf_append(&hash_input, id_entry.data, id_entry.len);
        if (r >= 4 and !encrypt_metadata) _ = if_buf_append(&hash_input, "\xff\xff\xff\xff", 4);
        var digest: [16]u8 = undefined;
        crypto.md5(hash_input.data.?, hash_input.len, &digest);
        if (r >= 3) {
            var i: usize = 0;
            while (i < 50) : (i += 1) crypto.md5(&digest, key_len, &digest);
        }
        var ok = false;
        if (r == 2) {
            var computed_u: [32]u8 = undefined;
            _ = c.memcpy(&computed_u, &padding_bytes, 32);
            rc4(digest[0..key_len], &computed_u, 32);
            ok = c.memcmp(&computed_u, u_entry.data.?, 32) == 0;
        } else {
            var u_input: abi.Buf = undefined;
            if_buf_init(&u_input);
            defer if_buf_free(&u_input);
            _ = if_buf_append(&u_input, &padding_bytes, 32);
            if (id_entry.len > 0) _ = if_buf_append(&u_input, id_entry.data, id_entry.len);
            var u_digest: [16]u8 = undefined;
            crypto.md5(u_input.data.?, u_input.len, &u_digest);
            var val: [16]u8 = undefined;
            _ = c.memcpy(&val, &u_digest, 16);
            var i: usize = 0;
            while (i <= 19) : (i += 1) {
                var k: [16]u8 = undefined;
                var j: usize = 0;
                while (j < key_len) : (j += 1) k[j] = digest[j] ^ @as(u8, @truncate(i));
                rc4(k[0..key_len], &val, 16);
            }
            ok = c.memcmp(&val, u_entry.data.?, 16) == 0;
        }
        if (ok) {
            _ = c.memcpy(&doc.file_key, &digest, key_len);
            doc.file_key_len = key_len;
            doc.unlocked = true;
            return true;
        }
    }
    return false;
}
fn hashR6(password: []const u8, salt: []const u8, udata: []const u8, out: *[32]u8) void {
    var input: abi.Buf = undefined;
    if_buf_init(&input);
    defer if_buf_free(&input);
    _ = bufStr(&input, password);
    _ = bufStr(&input, salt);
    _ = bufStr(&input, udata);
    var k: [64]u8 = undefined;
    crypto.hashOnce(crypto.HASH_SHA256, input.data.?, input.len, &k);
    var k_len: usize = 32;
    var round: usize = 0;
    while (true) {
        var k1: abi.Buf = undefined;
        if_buf_init(&k1);
        var rep: usize = 0;
        while (rep < 64) : (rep += 1) {
            _ = bufStr(&k1, password);
            _ = if_buf_append(&k1, &k, k_len);
            _ = bufStr(&k1, udata);
        }
        const e: ?[*]u8 = abi.allocBytes(k1.len);
        if (e == null) {
            if_buf_free(&k1);
            break;
        }
        const k1_len = k1.len;
        _ = if_aes_cbc_encrypt(&k, 16, k[16..].ptr, k1.data.?, e.?, k1_len);
        if_buf_free(&k1);
        var sum: u32 = 0;
        var i: usize = 0;
        while (i < 16) : (i += 1) sum += e.?[i];
        const alg = sum % 3;
        if (alg == 0) {
            crypto.hashOnce(crypto.HASH_SHA256, e.?, k1_len, &k);
            k_len = 32;
        } else if (alg == 1) {
            crypto.hashOnce(crypto.HASH_SHA384, e.?, k1_len, &k);
            k_len = 48;
        } else {
            crypto.hashOnce(crypto.HASH_SHA512, e.?, k1_len, &k);
            k_len = 64;
        }
        const last_byte = e.?[k1_len - 1];
        c.free(e);
        if (round >= 64 and last_byte <= @as(u8, @truncate(round - 32))) break;
        round += 1;
        if (round > 10000) break;
    }
    _ = c.memcpy(out, &k, 32);
}
fn verifyPerms(doc: *Pdf, enc_dict: []const u8) void {
    doc.perms_status = 0;
    const v = dictValueSpan(enc_dict, "Perms") orelse return;
    var entry: abi.Buf = undefined;
    if_buf_init(&entry);
    defer if_buf_free(&entry);
    if (!stringValue(doc, v, &entry) or entry.len < 16) {
        doc.perms_status = 2;
        return;
    }
    var plain: [16]u8 = undefined;
    var zero_iv: [16]u8 = @splat(0);
    if (if_aes_cbc_decrypt(&doc.file_key, 32, &zero_iv, entry.data.?, &plain, 16) != abi.OK) {
        doc.perms_status = 2;
        return;
    }
    var perms: i64 = -4;
    if (dictValueSpan(enc_dict, "P")) |pv| perms = parseInt(trim(resolve(doc, pv)));
    var encrypt_metadata = true;
    if (dictValueSpan(enc_dict, "EncryptMetadata")) |mv| {
        if (eq(trim(resolve(doc, mv)), "false")) encrypt_metadata = false;
    }
    const plain_p: u32 = @as(u32, plain[0]) | (@as(u32, plain[1]) << 8) | (@as(u32, plain[2]) << 16) | (@as(u32, plain[3]) << 24);
    const ok = plain_p == @as(u32, @truncate(@as(u64, @bitCast(perms)))) and
        plain[4] == 0xff and plain[5] == 0xff and plain[6] == 0xff and plain[7] == 0xff and
        plain[8] == (if (encrypt_metadata) @as(u8, 'T') else @as(u8, 'F')) and
        plain[9] == 'a' and plain[10] == 'd' and plain[11] == 'b';
    doc.perms_status = if (ok) 1 else 2;
}
fn tryUnlockR5(doc: *Pdf, enc_dict: []const u8, password: []const u8) bool {
    var u_entry: abi.Buf = undefined;
    if_buf_init(&u_entry);
    defer if_buf_free(&u_entry);
    var ue_entry: abi.Buf = undefined;
    if_buf_init(&ue_entry);
    defer if_buf_free(&ue_entry);
    var o_entry: abi.Buf = undefined;
    if_buf_init(&o_entry);
    defer if_buf_free(&o_entry);
    var oe_entry: abi.Buf = undefined;
    if_buf_init(&oe_entry);
    defer if_buf_free(&oe_entry);
    if (dictValueSpan(enc_dict, "U")) |v| _ = stringValue(doc, v, &u_entry);
    if (dictValueSpan(enc_dict, "UE")) |v| _ = stringValue(doc, v, &ue_entry);
    if (dictValueSpan(enc_dict, "O")) |v| _ = stringValue(doc, v, &o_entry);
    if (dictValueSpan(enc_dict, "OE")) |v| _ = stringValue(doc, v, &oe_entry);
    const pw = password[0..@min(password.len, 127)];
    if (u_entry.len >= 48 and ue_entry.len >= 32) {
        var hash: [32]u8 = undefined;
        if (doc.enc_r >= 6) {
            hashR6(pw, u_entry.data.?[32..40], "", &hash);
        } else {
            var input: abi.Buf = undefined;
            if_buf_init(&input);
            defer if_buf_free(&input);
            _ = bufStr(&input, pw);
            _ = if_buf_append(&input, u_entry.data.? + 32, 8);
            crypto.hashOnce(crypto.HASH_SHA256, input.data.?, input.len, &hash);
        }
        if (c.memcmp(&hash, u_entry.data.?, 32) == 0) {
            var key_hash: [32]u8 = undefined;
            if (doc.enc_r >= 6) {
                hashR6(pw, u_entry.data.?[40..48], "", &key_hash);
            } else {
                var input: abi.Buf = undefined;
                if_buf_init(&input);
                defer if_buf_free(&input);
                _ = bufStr(&input, pw);
                _ = if_buf_append(&input, u_entry.data.? + 40, 8);
                crypto.hashOnce(crypto.HASH_SHA256, input.data.?, input.len, &key_hash);
            }
            var zero_iv: [16]u8 = @splat(0);
            const rc = if_aes_cbc_decrypt(&key_hash, 32, &zero_iv, ue_entry.data.?, &doc.file_key, 32);
            if (rc == abi.OK) {
                doc.file_key_len = 32;
                verifyPerms(doc, enc_dict);
                doc.unlocked = true;
                return true;
            }
        }
    }
    if (o_entry.len >= 48 and oe_entry.len >= 32 and u_entry.len >= 48) {
        var hash: [32]u8 = undefined;
        const udata = u_entry.data.?[0..48];
        if (doc.enc_r >= 6) {
            hashR6(pw, o_entry.data.?[32..40], udata, &hash);
        } else {
            var input: abi.Buf = undefined;
            if_buf_init(&input);
            defer if_buf_free(&input);
            _ = bufStr(&input, pw);
            _ = if_buf_append(&input, o_entry.data.? + 32, 8);
            _ = if_buf_append(&input, udata.ptr, 48);
            crypto.hashOnce(crypto.HASH_SHA256, input.data.?, input.len, &hash);
        }
        if (c.memcmp(&hash, o_entry.data.?, 32) == 0) {
            var key_hash: [32]u8 = undefined;
            if (doc.enc_r >= 6) {
                hashR6(pw, o_entry.data.?[40..48], udata, &key_hash);
            } else {
                var input: abi.Buf = undefined;
                if_buf_init(&input);
                defer if_buf_free(&input);
                _ = bufStr(&input, pw);
                _ = if_buf_append(&input, o_entry.data.? + 40, 8);
                _ = if_buf_append(&input, udata.ptr, 48);
                crypto.hashOnce(crypto.HASH_SHA256, input.data.?, input.len, &key_hash);
            }
            var zero_iv: [16]u8 = @splat(0);
            const rc = if_aes_cbc_decrypt(&key_hash, 32, &zero_iv, oe_entry.data.?, &doc.file_key, 32);
            if (rc == abi.OK) {
                doc.file_key_len = 32;
                verifyPerms(doc, enc_dict);
                doc.unlocked = true;
                return true;
            }
        }
    }
    return false;
}
fn expandObjectStreams(doc: *Pdf) void {
    const initial_len = doc.obj_len;
    var idx: usize = 0;
    while (idx < initial_len) : (idx += 1) {
        const obj = &doc.objs.?[idx];
        const dict = dictOf(doc, obj.body);
        const type_val = dictValueSpan(dict, "Type") orelse continue;
        if (!eq(nameOf(resolve(doc, type_val)), "ObjStm")) continue;
        var first: usize = 0;
        var count: usize = 0;
        if (dictValueSpan(dict, "First")) |v| first = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
        if (dictValueSpan(dict, "N")) |v| count = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
        var decoded: abi.Buf = undefined;
        if_buf_init(&decoded);
        if (streamData(doc, obj, &decoded) != abi.OK) {
            if_buf_free(&decoded);
            continue;
        }
        const data: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
        if (first > data.len) {
            if_buf_free(&decoded);
            continue;
        }
        if (count > 100000) {
            if_buf_free(&decoded);
            continue;
        }
        const header = data[0..first];
        const nums: ?[*]c_int = @ptrCast(@alignCast(c.malloc(@max(count, 1) * @sizeOf(c_int))));
        const offs: ?[*]usize = @ptrCast(@alignCast(c.malloc(@max(count, 1) * @sizeOf(usize))));
        if (nums == null or offs == null) {
            c.free(nums);
            c.free(offs);
            if_buf_free(&decoded);
            continue;
        }
        var found: usize = 0;
        var pos: usize = 0;
        var header_ok = true;
        while (found < count) {
            const a = readToken(header, &pos);
            const b = readToken(header, &pos);
            if (a.len == 0 or b.len == 0) {
                header_ok = false;
                break;
            }
            const num = parseInt(a);
            const off = parseInt(b);
            if (num <= 0 or num > 2147483647 or off < 0 or off > @as(i64, @intCast(data.len))) {
                header_ok = false;
                break;
            }
            if (found > 0 and @as(usize, @intCast(off)) < offs.?[found - 1]) {
                header_ok = false;
                break;
            }
            nums.?[found] = @intCast(num);
            offs.?[found] = @intCast(off);
            found += 1;
        }
        if (!header_ok or found != count) {
            c.free(nums);
            c.free(offs);
            if_buf_free(&decoded);
            continue;
        }
        const owned_base = decoded.data;
        var i: usize = 0;
        while (i < found) : (i += 1) {
            const start = first + offs.?[i];
            const end = if (i + 1 < found) first + offs.?[i + 1] else data.len;
            if (start > data.len or end > data.len or start > end) continue;
            if (pdfFind(doc, nums.?[i]) != null) continue;
            const copy = abi.allocBytes(end - start + 1) orelse continue;
            _ = c.memcpy(copy, data.ptr + start, end - start);
            copy[end - start] = 0;
            if (!pdfAddObj(doc, nums.?[i], 0, copy[0 .. end - start], copy)) c.free(copy);
        }
        c.free(nums);
        c.free(offs);
        c.free(owned_base);
    }
}
fn collectPages(doc: *Pdf, node_num: c_int, depth: usize) void {
    if (depth > 32 or doc.page_len >= 100000 or node_num <= 0) return;
    if (doc.visited_hash == null or doc.visited_len * 2 >= doc.visited_hash_len) {
        var cap: usize = if (doc.visited_hash_len == 0) 256 else doc.visited_hash_len * 2;
        if (cap > 524288) cap = 524288;
        if (cap > doc.visited_hash_len) {
            const table: ?[*]c_int = @ptrCast(@alignCast(c.calloc(cap, @sizeOf(c_int))));
            if (table) |t| {
                var vi: usize = 0;
                while (vi < doc.visited_len) : (vi += 1) {
                    const n = doc.visited_nodes.?[vi];
                    var slot: usize = @intCast(@mod(@as(i64, n) * 2654435761, @as(i64, @intCast(cap))));
                    while (t[slot] != 0 and t[slot] != n) slot = (slot + 1) % cap;
                    t[slot] = n;
                }
                c.free(doc.visited_hash);
                doc.visited_hash = t;
                doc.visited_hash_len = cap;
            }
        }
    }
    if (doc.visited_hash) |t| {
        var slot: usize = @intCast(@mod(@as(i64, node_num) * 2654435761, @as(i64, @intCast(doc.visited_hash_len))));
        var probes: usize = 0;
        while (probes < doc.visited_hash_len) : (probes += 1) {
            if (t[slot] == node_num) return;
            if (t[slot] == 0) break;
            slot = (slot + 1) % doc.visited_hash_len;
        }
    } else {
        var vi: usize = 0;
        while (vi < doc.visited_len) : (vi += 1) {
            if (doc.visited_nodes.?[vi] == node_num) return;
        }
    }
    if (doc.visited_len >= 200000) return;
    if (doc.visited_len == doc.visited_cap) {
        const ncap: usize = if (doc.visited_cap == 0) 64 else doc.visited_cap * 2;
        const mem = c.realloc(doc.visited_nodes, ncap * @sizeOf(c_int)) orelse return;
        doc.visited_nodes = @ptrCast(@alignCast(mem));
        doc.visited_cap = ncap;
    }
    doc.visited_nodes.?[doc.visited_len] = node_num;
    doc.visited_len += 1;
    if (doc.visited_hash) |t| {
        var slot: usize = @intCast(@mod(@as(i64, node_num) * 2654435761, @as(i64, @intCast(doc.visited_hash_len))));
        var probes: usize = 0;
        while (probes < doc.visited_hash_len and t[slot] != 0 and t[slot] != node_num) : (probes += 1) slot = (slot + 1) % doc.visited_hash_len;
        if (probes < doc.visited_hash_len) t[slot] = node_num;
    }
    const obj = pdfFind(doc, node_num) orelse return;
    const dict = dictOf(doc, obj.body);
    var typ: []const u8 = "";
    if (dictValueSpan(dict, "Type")) |v| typ = nameOf(resolve(doc, v));
    if (eq(typ, "Page")) {
        if (doc.page_len == doc.page_cap) {
            const ncap: usize = if (doc.page_cap == 0) 16 else doc.page_cap * 2;
            const mem = c.realloc(doc.pages, ncap * @sizeOf(c_int)) orelse return;
            doc.pages = @ptrCast(@alignCast(mem));
            doc.page_cap = ncap;
        }
        doc.pages.?[doc.page_len] = node_num;
        doc.page_len += 1;
        return;
    }
    if (dictValueSpan(dict, "Kids")) |kids| {
        const refs: ?[*]c_int = @ptrCast(@alignCast(c.malloc(16384 * @sizeOf(c_int))));
        if (refs == null) return;
        defer c.free(refs);
        const n = arrayRefs(doc, kids, refs.?, 16384);
        var i: usize = 0;
        while (i < n) : (i += 1) collectPages(doc, refs.?[i], depth + 1);
    }
}
fn findCatalog(doc: *Pdf) ?c_int {
    if (dictValueSpan(doc.trailer, "Root")) |v| {
        if (refOf(v)) |num| return num;
    }
    var i: usize = 0;
    while (i < doc.obj_len) : (i += 1) {
        const dict = dictOf(doc, doc.objs.?[i].body);
        if (dictValueSpan(dict, "Type")) |v| {
            if (eq(nameOf(resolve(doc, v)), "Catalog")) return doc.objs.?[i].num;
        }
    }
    return null;
}
export fn if_pdf_open(data: ?[*]const u8, len: usize, password: ?[*:0]const u8, out: ?*?*Pdf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    o.* = null;
    if (len < 8) return abi.ERR_PARSE;
    if (len > 512 * 1024 * 1024) return abi.ERR_INVALID;
    const src = data orelse return abi.ERR_INVALID;
    const header_at = indexOf(src[0..@min(len, 1024)], "%PDF-") orelse {
        abi.setErr(err, errcap, "not a PDF file");
        return abi.ERR_PARSE;
    };
    const doc = abi.create(Pdf) orelse return abi.ERR_OOM;
    _ = c.memset(doc, 0, @sizeOf(Pdf));
    doc.data = abi.allocBytes(len + 1) orelse {
        c.free(doc);
        return abi.ERR_OOM;
    };
    _ = c.memcpy(doc.data, src, len);
    doc.data[len] = 0;
    doc.len = len;
    var ver_end = header_at + 5;
    while (ver_end < len and !isWs(src[ver_end]) and ver_end < header_at + 12) ver_end += 1;
    const ver = src[header_at + 5 .. ver_end];
    _ = c.memset(&doc.version, 0, 8);
    _ = c.memcpy(&doc.version, ver.ptr, @min(ver.len, 7));
    const text = doc.data[0..len];
    var pos: usize = 0;
    while (pos < len) {
        const obj_at = indexOfFrom(text, pos, " obj") orelse break;
        var line_start = obj_at;
        while (line_start > 0 and text[line_start - 1] != '\n' and text[line_start - 1] != '\r') line_start -= 1;
        const header = trim(text[line_start..obj_at]);
        var hpos: usize = 0;
        const num_tok = readToken(header, &hpos);
        const gen_tok = readToken(header, &hpos);
        if (!isIntegerToken(num_tok) or !isIntegerToken(gen_tok)) {
            pos = obj_at + 4;
            continue;
        }
        const body_start = obj_at + 4;
        const end_at = indexOfFrom(text, body_start, "endobj") orelse len;
        const obj_num = parseInt(num_tok);
        const obj_gen = parseInt(gen_tok);
        if (obj_num > 0 and obj_num <= 2147483647 and obj_gen >= 0 and obj_gen <= 65535) {
            if (!pdfAddObj(doc, @intCast(obj_num), @intCast(obj_gen), text[body_start..end_at], null)) {
                abi.setErr(err, errcap, "PDF has too many objects");
                if_pdf_close(doc);
                return abi.ERR_UNSUPPORTED;
            }
        }
        pos = end_at + 6;
    }
    var trailer_at: ?usize = null;
    var search: usize = 0;
    while (indexOfFrom(text, search, "trailer")) |at| {
        trailer_at = at;
        search = at + 7;
    }
    if (trailer_at) |at| {
        if (indexOfFrom(text, at, "<<")) |dict_at| {
            doc.trailer = text[dict_at..valueEnd(text, dict_at)];
        }
    }
    if (doc.trailer.len == 0) {
        var i = doc.obj_len;
        while (i > 0) {
            i -= 1;
            const dict = dictOf(doc, doc.objs.?[i].body);
            if (dictValueSpan(dict, "Type")) |v| {
                if (eq(nameOf(resolve(doc, v)), "XRef")) {
                    doc.trailer = dict;
                    break;
                }
            }
        }
    }
    if (dictValueSpan(doc.trailer, "Encrypt") != null) {
        doc.encrypted = true;
        const pw: []const u8 = if (password) |p| abi.sliceZ(p) else "";
        if (!tryUnlock(doc, pw)) {
            if (pw.len == 0 or !tryUnlock(doc, "")) {
                abi.setErr(err, errcap, "PDF is encrypted and password did not unlock it");
                o.* = doc;
                expandObjectStreams(doc);
                finishPages(doc);
                return abi.ERR_UNSUPPORTED;
            }
        }
    } else {
        doc.unlocked = true;
    }
    expandObjectStreams(doc);
    finishPages(doc);
    o.* = doc;
    return abi.OK;
}
fn finishPages(doc: *Pdf) void {
    if (findCatalog(doc)) |cat_num| {
        if (pdfFind(doc, cat_num)) |cat| {
            const dict = dictOf(doc, cat.body);
            if (dictValueSpan(dict, "Pages")) |pages_val| {
                if (refOf(pages_val)) |pages_num| collectPages(doc, pages_num, 0);
            }
        }
    }
    if (doc.page_len == 0) {
        var i: usize = 0;
        while (i < doc.obj_len and doc.page_len < 100000) : (i += 1) {
            const dict = dictOf(doc, doc.objs.?[i].body);
            if (dictValueSpan(dict, "Type")) |v| {
                if (eq(nameOf(resolve(doc, v)), "Page")) {
                    if (doc.page_len == doc.page_cap) {
                        const ncap: usize = if (doc.page_cap == 0) 16 else doc.page_cap * 2;
                        const mem = c.realloc(doc.pages, ncap * @sizeOf(c_int)) orelse return;
                        doc.pages = @ptrCast(@alignCast(mem));
                        doc.page_cap = ncap;
                    }
                    doc.pages.?[doc.page_len] = doc.objs.?[i].num;
                    doc.page_len += 1;
                }
            }
        }
    }
}
export fn if_pdf_open_file(path: ?[*:0]const u8, password: ?[*:0]const u8, out: ?*?*Pdf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const p = path orelse return abi.ERR_INVALID;
    const fp = c.fopen(p, "rb") orelse {
        abi.setErr(err, errcap, "cannot open PDF file");
        return abi.ERR_NOT_FOUND;
    };
    defer _ = c.fclose(fp);
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    while (true) {
        var chunk: [32768]u8 = undefined;
        const n = c.fread(&chunk, 1, chunk.len, fp);
        if (n > 0) {
            if (buf.len + n > 512 * 1024 * 1024) return abi.ERR_INVALID;
            const rc = if_buf_append(&buf, &chunk, n);
            if (rc != abi.OK) return rc;
        }
        if (n < chunk.len) break;
    }
    return if_pdf_open(buf.data, buf.len, password, out, err, errcap);
}
export fn if_pdf_close(doc_in: ?*Pdf) callconv(.c) void {
    const doc = doc_in orelse return;
    var i: usize = 0;
    while (i < doc.obj_len) : (i += 1) c.free(doc.objs.?[i].owned);
    c.free(doc.objs);
    c.free(doc.obj_index);
    c.free(doc.pages);
    c.free(doc.visited_nodes);
    c.free(doc.visited_hash);
    c.free(doc.data);
    c.free(doc);
}
export fn if_pdf_page_count(doc_in: ?*const Pdf) callconv(.c) c_int {
    const doc = doc_in orelse return 0;
    return @intCast(doc.page_len);
}
export fn if_pdf_is_encrypted(doc_in: ?*const Pdf) callconv(.c) bool {
    const doc = doc_in orelse return false;
    return doc.encrypted;
}
export fn if_pdf_is_unlocked(doc_in: ?*const Pdf) callconv(.c) bool {
    const doc = doc_in orelse return false;
    return doc.unlocked;
}
fn pageObj(doc: *Pdf, page_index: c_int) ?*Obj {
    if (page_index < 0 or @as(usize, @intCast(page_index)) >= doc.page_len) return null;
    return pdfFind(doc, doc.pages.?[@intCast(page_index)]);
}
fn inheritedValue(doc: *Pdf, obj: *Obj, key: []const u8) ?[]const u8 {
    var cur: ?*Obj = obj;
    var depth: usize = 0;
    while (cur != null and depth < 32) : (depth += 1) {
        const dict = dictOf(doc, cur.?.body);
        if (dictValueSpan(dict, key)) |v| return v;
        if (dictValueSpan(dict, "Parent")) |pv| {
            if (refOf(pv)) |num| {
                cur = pdfFind(doc, num);
                continue;
            }
        }
        break;
    }
    return null;
}
fn normalizeBox(box: *[4]f64) bool {
    for (box) |v| {
        if (!(v == v) or @abs(v) > 10000000) return false;
    }
    if (box[2] < box[0]) {
        const t = box[0];
        box[0] = box[2];
        box[2] = t;
    }
    if (box[3] < box[1]) {
        const t = box[1];
        box[1] = box[3];
        box[3] = t;
    }
    return box[2] > box[0] and box[3] > box[1];
}
fn pageBox(doc: *Pdf, obj: *Obj, out: *[4]f64) void {
    out.* = .{ 0, 0, 612, 792 };
    if (inheritedValue(doc, obj, "MediaBox")) |v| {
        var nums: [4]f64 = undefined;
        if (arrayNumbers(doc, v, &nums, 4) == 4 and normalizeBox(&nums)) out.* = nums;
    }
    if (inheritedValue(doc, obj, "CropBox")) |v| {
        var crop: [4]f64 = undefined;
        if (arrayNumbers(doc, v, &crop, 4) == 4 and normalizeBox(&crop)) {
            const ix1 = @max(out[0], crop[0]);
            const iy1 = @max(out[1], crop[1]);
            const ix2 = @min(out[2], crop[2]);
            const iy2 = @min(out[3], crop[3]);
            if (ix2 > ix1 and iy2 > iy1) out.* = .{ ix1, iy1, ix2, iy2 };
        }
    }
}
fn pageUserUnit(doc: *Pdf, obj: *Obj) f64 {
    if (inheritedValue(doc, obj, "UserUnit")) |v| {
        const u = parseNumber(trim(resolve(doc, v)));
        if (u > 0 and u <= 75000) return u;
    }
    return 1;
}
fn pageRotate(doc: *Pdf, obj: *Obj) c_int {
    if (inheritedValue(doc, obj, "Rotate")) |v| {
        var r: c_int = @intCast(parseInt(trim(resolve(doc, v))));
        r = @mod(r, 360);
        if (r < 0) r += 360;
        return @mod(@divTrunc(r + 45, 90) * 90, 360);
    }
    return 0;
}
fn rotateRectTop(x: f64, y: f64, w: f64, h: f64, page_w: f64, page_h: f64, rotate: c_int, out: *[4]f64) void {
    const xs = [2]f64{ x, x + w };
    const ys = [2]f64{ y, y + h };
    var min_x: f64 = 1e18;
    var min_y: f64 = 1e18;
    var max_x: f64 = -1e18;
    var max_y: f64 = -1e18;
    for (xs) |px| {
        for (ys) |py| {
            var dx: f64 = px;
            var dy: f64 = py;
            if (rotate == 90) {
                dx = page_h - py;
                dy = px;
            } else if (rotate == 180) {
                dx = page_w - px;
                dy = page_h - py;
            } else if (rotate == 270) {
                dx = py;
                dy = page_w - px;
            }
            if (dx < min_x) min_x = dx;
            if (dy < min_y) min_y = dy;
            if (dx > max_x) max_x = dx;
            if (dy > max_y) max_y = dy;
        }
    }
    out.* = .{ min_x, min_y, max_x - min_x, max_y - min_y };
}
export fn if_pdf_page_size(doc_in: ?*Pdf, page_index: c_int, out_w: ?*f64, out_h: ?*f64, out_rotate: ?*c_int) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const obj = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var box: [4]f64 = undefined;
    pageBox(doc, obj, &box);
    if (out_w) |p| p.* = box[2] - box[0];
    if (out_h) |p| p.* = box[3] - box[1];
    if (out_rotate) |p| p.* = pageRotate(doc, obj);
    return abi.OK;
}
export fn if_pdf_info_json(doc_in: ?*Pdf, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var rc = if_buf_append_str(out, "{\"version\":");
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(@ptrCast(&doc.version)));
    if (rc == abi.OK) rc = if_buf_appendf(out, ",\"pages\":%zu,\"encrypted\":%s,\"unlocked\":%s,\"perms_verified\":%s", doc.page_len, @as([*:0]const u8, if (doc.encrypted) "true" else "false"), @as([*:0]const u8, if (doc.unlocked) "true" else "false"), @as([*:0]const u8, switch (doc.perms_status) {
        1 => "true",
        2 => "false",
        else => "null",
    }));
    if (rc != abi.OK) return rc;
    if (dictValueSpan(doc.trailer, "Info")) |info_val| {
        const info_dict = dictOf(doc, info_val);
        const keys = [_][]const u8{ "Title", "Author", "Subject", "Keywords", "Creator", "Producer", "CreationDate", "ModDate" };
        for (keys) |key| {
            if (dictValueSpan(info_dict, key)) |v| {
                var raw: abi.Buf = undefined;
                if_buf_init(&raw);
                defer if_buf_free(&raw);
                if (stringValue(doc, v, &raw)) {
                    var utf8: abi.Buf = undefined;
                    if_buf_init(&utf8);
                    defer if_buf_free(&utf8);
                    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
                    _ = pdfDocStringToUtf8(raw_s, &utf8);
                    const utf8_s: []const u8 = if (utf8.data) |d| d[0..utf8.len] else "";
                    rc = if_buf_append_char(out, ',');
                    if (rc == abi.OK) rc = escJson(out, key);
                    if (rc == abi.OK) rc = if_buf_append_char(out, ':');
                    if (rc == abi.OK) rc = escJson(out, utf8_s);
                    if (rc != abi.OK) return rc;
                }
            }
        }
    }
    return if_buf_append_char(out, '}');
}
export fn if_pdf_outline_json(doc_in: ?*Pdf, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    const cat_num = findCatalog(doc) orelse return if_buf_append_char(out, ']');
    const cat = pdfFind(doc, cat_num) orelse return if_buf_append_char(out, ']');
    const cat_dict = dictOf(doc, cat.body);
    const outlines_val = dictValueSpan(cat_dict, "Outlines") orelse return if_buf_append_char(out, ']');
    const outlines_dict = dictOf(doc, outlines_val);
    const first_val = dictValueSpan(outlines_dict, "First") orelse return if_buf_append_char(out, ']');
    var first = true;
    rc = outlineWalk(doc, first_val, 0, out, &first);
    if (rc != abi.OK) return rc;
    return if_buf_append_char(out, ']');
}
fn outlineWalk(doc: *Pdf, first_val: []const u8, level: c_int, out: *abi.Buf, first: *bool) c_int {
    var cur_val = first_val;
    var guard: usize = 0;
    while (guard < 10000) : (guard += 1) {
        const num = refOf(cur_val) orelse break;
        const obj = pdfFind(doc, num) orelse break;
        const dict = dictOf(doc, obj.body);
        var title_utf8: abi.Buf = undefined;
        if_buf_init(&title_utf8);
        defer if_buf_free(&title_utf8);
        if (dictValueSpan(dict, "Title")) |tv| {
            var raw: abi.Buf = undefined;
            if_buf_init(&raw);
            defer if_buf_free(&raw);
            if (stringValue(doc, tv, &raw)) {
                const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
                _ = pdfDocStringToUtf8(raw_s, &title_utf8);
            }
        }
        var page_index: c_int = -1;
        if (dictValueSpan(dict, "Dest")) |dv| {
            page_index = destPageIndex(doc, dv);
        } else if (dictValueSpan(dict, "A")) |av| {
            const action = dictOf(doc, av);
            if (dictValueSpan(action, "D")) |dv| page_index = destPageIndex(doc, dv);
        }
        var rc: c_int = abi.OK;
        if (!first.*) rc = if_buf_append_char(out, ',');
        first.* = false;
        if (rc == abi.OK) rc = if_buf_append_str(out, "{\"title\":");
        const title_s: []const u8 = if (title_utf8.data) |d| d[0..title_utf8.len] else "";
        if (rc == abi.OK) rc = escJson(out, title_s);
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"level\":%d,\"page\":%d}", level, page_index);
        if (rc != abi.OK) return rc;
        if (dictValueSpan(dict, "First")) |child| {
            rc = outlineWalk(doc, child, level + 1, out, first);
            if (rc != abi.OK) return rc;
        }
        const next_val = dictValueSpan(dict, "Next") orelse break;
        cur_val = next_val;
    }
    return abi.OK;
}
fn destPageIndex(doc: *Pdf, dest: []const u8) c_int {
    const resolved = resolve(doc, dest);
    var refs: [4]c_int = undefined;
    if (arrayRefs(doc, resolved, &refs, 4) > 0) {
        var i: usize = 0;
        while (i < doc.page_len) : (i += 1) {
            if (doc.pages.?[i] == refs[0]) return @intCast(i);
        }
    }
    return -1;
}
export fn if_pdf_links_json(doc_in: ?*Pdf, page_index: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    const obj = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    var first = true;
    const annots_val = inheritedValue(doc, obj, "Annots") orelse return if_buf_append_char(out, ']');
    var refs: [512]c_int = undefined;
    const n = arrayRefs(doc, annots_val, &refs, 512);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const annot = pdfFind(doc, refs[i]) orelse continue;
        const dict = dictOf(doc, annot.body);
        var subtype: []const u8 = "";
        if (dictValueSpan(dict, "Subtype")) |v| subtype = nameOf(resolve(doc, v));
        if (!eq(subtype, "Link") and !eq(subtype, "Widget")) continue;
        var rect: [4]f64 = .{ 0, 0, 0, 0 };
        if (dictValueSpan(dict, "Rect")) |v| _ = arrayNumbers(doc, v, &rect, 4);
        var uri: abi.Buf = undefined;
        if_buf_init(&uri);
        defer if_buf_free(&uri);
        var dest_page: c_int = -1;
        if (dictValueSpan(dict, "A")) |av| {
            const action = dictOf(doc, av);
            if (dictValueSpan(action, "URI")) |uv| {
                var raw: abi.Buf = undefined;
                if_buf_init(&raw);
                defer if_buf_free(&raw);
                if (stringValue(doc, uv, &raw)) {
                    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
                    _ = pdfDocStringToUtf8(raw_s, &uri);
                }
            }
            if (dictValueSpan(action, "D")) |dv| dest_page = destPageIndex(doc, dv);
        }
        if (dictValueSpan(dict, "Dest")) |dv| dest_page = destPageIndex(doc, dv);
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc == abi.OK) rc = if_buf_append_str(out, "{\"type\":");
        if (rc == abi.OK) rc = escJson(out, subtype);
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"rect\":[%g,%g,%g,%g],\"uri\":", rect[0], rect[1], rect[2], rect[3]);
        const uri_s: []const u8 = if (uri.data) |d| d[0..uri.len] else "";
        if (rc == abi.OK) rc = escJson(out, uri_s);
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"destPage\":%d}", dest_page);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ']');
}

fn pdfTextHex(out: *abi.Buf, s: []const u8) c_int {
    var rc = if_buf_append_str(out, "<FEFF");
    if (rc != abi.OK) return rc;
    var i: usize = 0;
    while (i < s.len) {
        var cp: u32 = s[i];
        var adv: usize = 1;
        if (s[i] >= 0xC2 and i + 1 < s.len and (s[i + 1] & 0xC0) == 0x80) {
            cp = (@as(u32, s[i] & 0x1F) << 6) | (s[i + 1] & 0x3F);
            adv = 2;
            if (s[i] >= 0xE0 and i + 2 < s.len and (s[i + 2] & 0xC0) == 0x80) {
                cp = (@as(u32, s[i] & 0x0F) << 12) | (@as(u32, s[i + 1] & 0x3F) << 6) | (s[i + 2] & 0x3F);
                adv = 3;
                if (s[i] >= 0xF0 and i + 3 < s.len and (s[i + 3] & 0xC0) == 0x80) {
                    cp = (@as(u32, s[i] & 0x07) << 18) | (@as(u32, s[i + 1] & 0x3F) << 12) | (@as(u32, s[i + 2] & 0x3F) << 6) | (s[i + 3] & 0x3F);
                    adv = 4;
                }
            }
        }
        i += adv;
        if (cp > 0xFFFF) {
            const v = cp - 0x10000;
            rc = if_buf_appendf(out, "%04X%04X", @as(c_uint, 0xD800 + (v >> 10)), @as(c_uint, 0xDC00 + (v & 0x3FF)));
        } else {
            rc = if_buf_appendf(out, "%04X", @as(c_uint, cp));
        }
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, '>');
}
fn annotStringUtf8(doc: *Pdf, dict: []const u8, key: []const u8, out: *abi.Buf) void {
    if (dictValueSpan(dict, key)) |v| {
        var raw: abi.Buf = undefined;
        if_buf_init(&raw);
        defer if_buf_free(&raw);
        if (stringValue(doc, v, &raw)) {
            const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
            _ = pdfDocStringToUtf8(raw_s, out);
        }
    }
}
fn annotFlags(doc: *Pdf, dict: []const u8) i64 {
    if (dictValueSpan(dict, "F")) |v| return parseInt(trim(resolve(doc, v)));
    return 0;
}
fn annotEditableSubtype(subtype: []const u8) bool {
    const kinds = [_][]const u8{ "Text", "Highlight", "Underline", "StrikeOut", "Squiggly", "Square", "Circle", "Line", "Ink", "FreeText", "Stamp", "Caret", "Polygon", "PolyLine" };
    for (kinds) |k| if (eq(subtype, k)) return true;
    return false;
}
fn annotEditGuard(doc: *Pdf, dict: []const u8) c_int {
    var subtype: []const u8 = "";
    if (dictValueSpan(dict, "Subtype")) |v| subtype = nameOf(resolve(doc, v));
    if (!annotEditableSubtype(subtype)) return abi.ERR_UNSUPPORTED;
    const flags = annotFlags(doc, dict);
    if ((flags & 64) != 0 or (flags & 128) != 0) return abi.ERR_UNSUPPORTED;
    return abi.OK;
}
export fn if_pdf_print_info_json(doc_in: ?*Pdf, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var perms: i64 = -1;
    if (doc.encrypted) {
        perms = 0;
        if (pdfFind(doc, doc.enc_obj)) |enc| {
            const enc_dict = dictOf(doc, enc.body);
            if (dictValueSpan(enc_dict, "P")) |pv| perms = parseInt(trim(resolve(doc, pv)));
        }
    }
    const perm_bit = struct {
        fn has(p: i64, bit: i64) [*:0]const u8 {
            return if (p & bit != 0) "true" else "false";
        }
    }.has;
    var rc = if_buf_appendf(out, "{{\"pages\":%zu,\"encrypted\":%s,\"unlocked\":%s,\"canSaveCopy\":%s,\"permissions\":%lld,\"canPrint\":%s,\"canPrintHighRes\":%s,\"canModify\":%s,\"canCopy\":%s,\"canAnnotate\":%s,\"canFillForms\":%s,\"canAssemble\":%s,\"pageInfo\":[", doc.page_len, @as([*:0]const u8, if (doc.encrypted) "true" else "false"), @as([*:0]const u8, if (doc.unlocked) "true" else "false"), @as([*:0]const u8, if (doc.encrypted) "false" else "true"), @as(c_longlong, perms), perm_bit(perms, 4), perm_bit(perms, 2048), perm_bit(perms, 8), perm_bit(perms, 16), perm_bit(perms, 32), perm_bit(perms, 256), perm_bit(perms, 1024));
    if (rc != abi.OK) return rc;
    var page: usize = 0;
    while (page < doc.page_len) : (page += 1) {
        const obj = pageObj(doc, @intCast(page)) orelse return abi.ERR_NOT_FOUND;
        var box: [4]f64 = undefined;
        pageBox(doc, obj, &box);
        const unit = pageUserUnit(doc, obj);
        var annot_total: usize = 0;
        var annot_print: usize = 0;
        var annot_hidden: usize = 0;
        var annot_screen: usize = 0;
        if (inheritedValue(doc, obj, "Annots")) |av| {
            var refs: [8192]c_int = undefined;
            const n = arrayRefs(doc, av, &refs, 8192);
            var i: usize = 0;
            while (i < n) : (i += 1) {
                const annot = pdfFind(doc, refs[i]) orelse continue;
                const dict = dictOf(doc, annot.body);
                annot_total += 1;
                const flags = annotFlags(doc, dict);
                if ((flags & 1) == 0 and (flags & 2) == 0 and (flags & 32) == 0) annot_screen += 1;
                if ((flags & 1) != 0 or (flags & 2) != 0 or (flags & 32) != 0) {
                    annot_hidden += 1;
                }
                if ((flags & 1) == 0 and (flags & 2) == 0 and (flags & 4) != 0) {
                    annot_print += 1;
                }
            }
        }
        if (page > 0) rc = if_buf_append_char(out, ',');
        if (rc == abi.OK) {
            const rotate = pageRotate(doc, obj);
            const disp_w = if (rotate == 90 or rotate == 270) (box[3] - box[1]) * unit else (box[2] - box[0]) * unit;
            const disp_h = if (rotate == 90 or rotate == 270) (box[2] - box[0]) * unit else (box[3] - box[1]) * unit;
            rc = if_buf_appendf(out, "{{\"page\":%zu,\"widthPt\":%g,\"heightPt\":%g,\"displayWidthPt\":%g,\"displayHeightPt\":%g,\"userUnit\":%g,\"rotate\":%d,\"box\":[%g,%g,%g,%g],\"annotations\":%zu,\"annotationsPrint\":%zu,\"annotationsScreen\":%zu,\"annotationsHidden\":%zu}}", page, (box[2] - box[0]) * unit, (box[3] - box[1]) * unit, disp_w, disp_h, unit, rotate, box[0], box[1], box[2], box[3], annot_total, annot_print, annot_screen, annot_hidden);
        }
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_str(out, "]}");
}
export fn if_pdf_annotations_json(doc_in: ?*Pdf, page_index: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    const obj = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    const annots_val = inheritedValue(doc, obj, "Annots") orelse return if_buf_append_char(out, ']');
    var refs: [8192]c_int = undefined;
    const n = arrayRefs(doc, annots_val, &refs, 8192);
    var first = true;
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const annot = pdfFind(doc, refs[i]) orelse continue;
        const dict = dictOf(doc, annot.body);
        var subtype: []const u8 = "";
        if (dictValueSpan(dict, "Subtype")) |v| subtype = nameOf(resolve(doc, v));
        var rect: [4]f64 = .{ 0, 0, 0, 0 };
        if (dictValueSpan(dict, "Rect")) |v| _ = arrayNumbers(doc, v, &rect, 4);
        _ = normalizeBox(&rect);
        for (&rect) |*v| {
            if (!(v.* == v.*) or @abs(v.*) > 10000000) v.* = 0;
        }
        var contents: abi.Buf = undefined;
        if_buf_init(&contents);
        defer if_buf_free(&contents);
        annotStringUtf8(doc, dict, "Contents", &contents);
        var title: abi.Buf = undefined;
        if_buf_init(&title);
        defer if_buf_free(&title);
        annotStringUtf8(doc, dict, "T", &title);
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc == abi.OK) rc = if_buf_append_str(out, "{\"type\":");
        if (rc == abi.OK) rc = escJson(out, subtype);
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"rect\":[%g,%g,%g,%g],\"contents\":", rect[0], rect[1], rect[2], rect[3]);
        const contents_s: []const u8 = if (contents.data) |d| d[0..contents.len] else "";
        if (rc == abi.OK) rc = escJson(out, contents_s);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"title\":");
        const title_s: []const u8 = if (title.data) |d| d[0..title.len] else "";
        if (rc == abi.OK) rc = escJson(out, title_s);
        if (rc == abi.OK) {
            if (dictValueSpan(dict, "C")) |cv| {
                var color: [3]f64 = .{ 0, 0, 0 };
                if (arrayNumbers(doc, cv, &color, 3) >= 3) rc = if_buf_appendf(out, ",\"color\":[%g,%g,%g]", color[0], color[1], color[2]);
            }
        }
        if (rc == abi.OK) {
            if (dictValueSpan(dict, "CA")) |cav| {
                rc = if_buf_appendf(out, ",\"opacity\":%g", parseNumber(trim(resolve(doc, cav))));
            }
        }
        if (rc == abi.OK) {
            const flags = annotFlags(doc, dict);
            var page_box: [4]f64 = undefined;
            pageBox(doc, obj, &page_box);
            var disp: [4]f64 = undefined;
            rotateRectTop(rect[0] - page_box[0], page_box[3] - rect[3], rect[2] - rect[0], rect[3] - rect[1], page_box[2] - page_box[0], page_box[3] - page_box[1], pageRotate(doc, obj), &disp);
            rc = if_buf_appendf(out, ",\"flags\":%lld,\"print\":%s,\"hidden\":%s,\"invisible\":%s,\"noView\":%s,\"screenVisible\":%s,\"printVisible\":%s,\"displayRect\":[%g,%g,%g,%g],\"readOnly\":%s,\"locked\":%s,\"editable\":%s,\"lineWidth\":%g", @as(c_longlong, flags), @as([*:0]const u8, if ((flags & 4) != 0) "true" else "false"), @as([*:0]const u8, if ((flags & 2) != 0) "true" else "false"), @as([*:0]const u8, if ((flags & 1) != 0) "true" else "false"), @as([*:0]const u8, if ((flags & 32) != 0) "true" else "false"), @as([*:0]const u8, if ((flags & 1) == 0 and (flags & 2) == 0 and (flags & 32) == 0) "true" else "false"), @as([*:0]const u8, if ((flags & 1) == 0 and (flags & 2) == 0 and (flags & 4) != 0) "true" else "false"), disp[0], disp[1], disp[2], disp[3], @as([*:0]const u8, if ((flags & 64) != 0) "true" else "false"), @as([*:0]const u8, if ((flags & 128) != 0) "true" else "false"), @as([*:0]const u8, if (annotEditGuard(doc, dict) == abi.OK) "true" else "false"), annotLineWidthOf(doc, dict));
        }
        if (rc == abi.OK) {
            const geom_keys = [_][]const u8{ "QuadPoints", "L", "InkList", "Vertices" };
            const geom_names = [_][]const u8{ "quadPoints", "line", "inkList", "vertices" };
            for (geom_keys, 0..) |gk, gi| {
                if (dictValueSpan(dict, gk)) |gv| {
                    var nums: [4096]f64 = undefined;
                    const nn = arrayNumbers(doc, gv, &nums, 4096);
                    if (nn > 0) {
                        rc = if_buf_append_str(out, ",\"");
                        if (rc == abi.OK) rc = bufStr(out, geom_names[gi]);
                        if (rc == abi.OK) rc = if_buf_append_str(out, "\":[");
                        var ni: usize = 0;
                        while (rc == abi.OK and ni < nn) : (ni += 1) {
                            if (ni > 0) rc = if_buf_append_char(out, ',');
                            if (rc == abi.OK) rc = if_buf_appendf(out, "%g", nums[ni]);
                        }
                        if (rc == abi.OK) rc = if_buf_append_char(out, ']');
                    }
                }
                if (rc != abi.OK) break;
            }
        }
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"object\":%d}", annot.num);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ']');
}
export fn if_pdf_add_text_annotation(doc_in: ?*Pdf, page_index: c_int, x1: f64, y1: f64, x2: f64, y2: f64, contents: ?[*:0]const u8, title: ?[*:0]const u8, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    const out = out_pdf orelse return abi.ERR_INVALID;
    if (abi.sliceZ(contents).len > 1048576 or abi.sliceZ(title).len > 65536) return abi.ERR_INVALID;
    const page = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    if (!(x2 > x1) or !(y2 > y1) or x2 - x1 > 100000 or y2 - y1 > 100000) return abi.ERR_INVALID;
    const text = abi.sliceZ(contents);
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    defer if_buf_free(&content);
    var rc = if_buf_appendf(&content, "q 1 0.95 0.6 rg 0 0 %g %g re f 0.8 0.6 0 RG 1 w 0 0 %g %g re S Q\n", x2 - x1, y2 - y1, x2 - x1, y2 - y1);
    if (rc != abi.OK) return rc;
    const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
    const ap_num = appearanceStream(&update, x2 - x1, y2 - y1, content_s) orelse return abi.ERR_OOM;
    const annot = update.addNew() orelse return abi.ERR_OOM;
    const annot_num = annot.num;
    rc = if_buf_appendf(&annot.body, "<< /Type /Annot /Subtype /Text /Rect [%g %g %g %g] /P %d 0 R /F 4 /AP << /N %d 0 R >> /Contents ", x1, y1, x2, y2, page.num, ap_num);
    if (rc == abi.OK) rc = pdfTextHex(&annot.body, text);
    const title_s = abi.sliceZ(title);
    if (rc == abi.OK and title_s.len > 0) {
        rc = if_buf_append_str(&annot.body, " /T ");
        if (rc == abi.OK) rc = pdfTextHex(&annot.body, title_s);
    }
    if (rc == abi.OK) rc = if_buf_append_str(&annot.body, " >>");
    if (rc != abi.OK) return rc;
    rc = appendAnnotRef(&update, doc, page, annot_num);
    if (rc != abi.OK) return rc;
    return update.write(doc, out);
}
fn annotKindName(kind: c_int) ?[]const u8 {
    return switch (kind) {
        0 => "Text",
        1 => "Highlight",
        2 => "Underline",
        3 => "StrikeOut",
        4 => "Squiggly",
        5 => "Square",
        6 => "Circle",
        7 => "Line",
        8 => "Ink",
        9 => "FreeText",
        else => null,
    };
}
fn clampUnit(v: f64) f64 {
    if (!(v >= 0)) return 0;
    if (v > 1) return 1;
    return v;
}
fn annotDefaultColor(subtype: []const u8, color: *[3]f64) void {
    if (eq(subtype, "Highlight")) {
        color.* = .{ 1, 0.85, 0 };
    } else if (eq(subtype, "Underline") or eq(subtype, "StrikeOut") or eq(subtype, "Squiggly")) {
        color.* = .{ 1, 0, 0 };
    } else if (eq(subtype, "Text") or eq(subtype, "FreeText")) {
        color.* = .{ 0.8, 0.6, 0 };
    } else {
        color.* = .{ 0, 0, 0 };
    }
}
fn annotColorOf(doc: *Pdf, dict: []const u8, subtype: []const u8, color: *[3]f64) void {
    annotDefaultColor(subtype, color);
    if (dictValueSpan(dict, "C")) |cv| {
        var parsed: [3]f64 = .{ 0, 0, 0 };
        if (arrayNumbers(doc, cv, &parsed, 3) >= 3) color.* = parsed;
    }
    color[0] = clampUnit(color[0]);
    color[1] = clampUnit(color[1]);
    color[2] = clampUnit(color[2]);
}
fn annotLineWidthOf(doc: *Pdf, dict: []const u8) f64 {
    if (dictValueSpan(dict, "BS")) |bv| {
        const bs = dictOf(doc, bv);
        if (dictValueSpan(bs, "W")) |wv| {
            const w = parseNumber(trim(resolve(doc, wv)));
            if (w > 0) return @min(w, 72);
        }
    }
    if (dictValueSpan(dict, "Border")) |bv| {
        var border: [3]f64 = .{ 0, 0, 0 };
        if (arrayNumbers(doc, bv, &border, 3) >= 3 and border[2] > 0) return @min(border[2], 72);
    }
    return 1;
}
fn annotAppearanceContent(subtype: []const u8, w: f64, h: f64, color: [3]f64, lw: f64, flip_x: bool, flip_y: bool, out: *abi.Buf) c_int {
    const r = clampUnit(color[0]);
    const g = clampUnit(color[1]);
    const b = clampUnit(color[2]);
    const width = if (lw > 0) @min(lw, 72) else 1;
    if (eq(subtype, "Highlight")) {
        return if_buf_appendf(out, "q /GS0 gs %g %g %g rg 0 0 %g %g re f Q\n", r, g, b, w, h);
    }
    if (eq(subtype, "Underline")) {
        return if_buf_appendf(out, "q %g %g %g RG %g w 0 %g m %g %g l S Q\n", r, g, b, width, width / 2, w, width / 2);
    }
    if (eq(subtype, "StrikeOut")) {
        return if_buf_appendf(out, "q %g %g %g RG %g w 0 %g m %g %g l S Q\n", r, g, b, width, h / 2, w, h / 2);
    }
    if (eq(subtype, "Squiggly")) {
        var rc = if_buf_appendf(out, "q %g %g %g RG %g w 0 %g m", r, g, b, width, width);
        if (rc != abi.OK) return rc;
        var x: f64 = 0;
        var up = true;
        while (x < w) {
            x = @min(x + 4, w);
            const y: f64 = if (up) width + 2 else width;
            up = !up;
            rc = if_buf_appendf(out, " %g %g l", x, y);
            if (rc != abi.OK) return rc;
        }
        return if_buf_append_str(out, " S Q\n");
    }
    if (eq(subtype, "Square") or eq(subtype, "FreeText")) {
        const inset = width / 2;
        return if_buf_appendf(out, "q %g %g %g RG %g w %g %g %g %g re S Q\n", r, g, b, width, inset, inset, @max(w - width, 0), @max(h - width, 0));
    }
    if (eq(subtype, "Circle")) {
        const inset = width / 2;
        _ = inset;
        const rx = @max((w - width) / 2, 0);
        const ry = @max((h - width) / 2, 0);
        const cx = w / 2;
        const cy = h / 2;
        const k = 0.5522847498;
        return if_buf_appendf(out, "q %g %g %g RG %g w %g %g m %g %g %g %g %g %g c %g %g %g %g %g %g c %g %g %g %g %g %g c %g %g %g %g %g %g c S Q\n", r, g, b, width, cx + rx, cy, cx + rx, cy + k * ry, cx + k * rx, cy + ry, cx, cy + ry, cx - k * rx, cy + ry, cx - rx, cy + k * ry, cx - rx, cy, cx - rx, cy - k * ry, cx - k * rx, cy - ry, cx, cy - ry, cx + k * rx, cy - ry, cx + rx, cy - k * ry, cx + rx, cy);
    }
    if (eq(subtype, "Line")) {
        const x_start: f64 = if (flip_x) w else 0;
        const x_end: f64 = if (flip_x) 0 else w;
        const y_start: f64 = if (flip_y) h else 0;
        const y_end: f64 = if (flip_y) 0 else h;
        return if_buf_appendf(out, "q %g %g %g RG %g w %g %g m %g %g l S Q\n", r, g, b, width, x_start, y_start, x_end, y_end);
    }
    if (eq(subtype, "Text")) {
        return if_buf_appendf(out, "q 1 0.95 0.6 rg 0 0 %g %g re f %g %g %g RG %g w 0 0 %g %g re S Q\n", w, h, r, g, b, width, w, h);
    }
    return if_buf_appendf(out, "q %g %g %g RG %g w 0 0 %g %g re S Q\n", r, g, b, width, w, h);
}
fn writePageAnnotRefs(update: *PdfUpdate, doc: *Pdf, page: *Obj, refs: []const c_int) c_int {
    var annots: abi.Buf = undefined;
    if_buf_init(&annots);
    defer if_buf_free(&annots);
    var rc = if_buf_append_char(&annots, '[');
    if (rc != abi.OK) return rc;
    for (refs, 0..) |num, i| {
        if (i > 0) rc = if_buf_append_char(&annots, ' ');
        if (rc == abi.OK) rc = if_buf_appendf(&annots, "%d 0 R", num);
        if (rc != abi.OK) return rc;
    }
    rc = if_buf_append_char(&annots, ']');
    if (rc != abi.OK) return rc;
    const annots_s: []const u8 = if (annots.data) |d| d[0..annots.len] else "[]";
    const page_dict = dictOf(doc, page.body);
    var new_dict: abi.Buf = undefined;
    if_buf_init(&new_dict);
    defer if_buf_free(&new_dict);
    rc = dictSetEntry(&new_dict, page_dict, "Annots", annots_s);
    if (rc != abi.OK) return rc;
    const upd = update.add(page.num, page.gen) orelse return abi.ERR_OOM;
    const nd: []const u8 = if (new_dict.data) |d| d[0..new_dict.len] else "";
    return objectBodyWithDict(doc, page, nd, &upd.body);
}
fn appendAnnotRef(update: *PdfUpdate, doc: *Pdf, page: *Obj, annot_num: c_int) c_int {
    var refs: [8192]c_int = undefined;
    var n: usize = 0;
    if (inheritedValue(doc, page, "Annots")) |av| {
        n = arrayRefs(doc, av, &refs, 8191);
        if (n >= 8191) return abi.ERR_UNSUPPORTED;
    }
    refs[n] = annot_num;
    return writePageAnnotRefs(update, doc, page, refs[0 .. n + 1]);
}
fn pageAnnotRefs(doc: *Pdf, page: *Obj, refs: [*]c_int, cap: usize) usize {
    const av = inheritedValue(doc, page, "Annots") orelse return 0;
    return arrayRefs(doc, av, refs, cap);
}
export fn if_pdf_add_annotation(doc_in: ?*Pdf, page_index: c_int, kind: c_int, x1: f64, y1: f64, x2: f64, y2: f64, contents: ?[*:0]const u8, title: ?[*:0]const u8, red: f64, green: f64, blue: f64, line_width: f64, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    const out = out_pdf orelse return abi.ERR_INVALID;
    if (abi.sliceZ(contents).len > 1048576 or abi.sliceZ(title).len > 65536) return abi.ERR_INVALID;
    const subtype = annotKindName(kind) orelse return abi.ERR_INVALID;
    if (eq(subtype, "Ink")) return abi.ERR_INVALID;
    const page = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    const is_line = eq(subtype, "Line");
    if (!is_line and (!(x2 > x1) or !(y2 > y1))) return abi.ERR_INVALID;
    if (is_line and x1 == x2 and y1 == y2) return abi.ERR_INVALID;
    if (@abs(x2 - x1) > 100000 or @abs(y2 - y1) > 100000) return abi.ERR_INVALID;
    const rx1 = @min(x1, x2);
    const rx2 = @max(x1, x2);
    const ry1 = @min(y1, y2);
    const ry2 = @max(y1, y2);
    const w = @max(rx2 - rx1, 1);
    const h = @max(ry2 - ry1, 1);
    const color = [3]f64{ clampUnit(red), clampUnit(green), clampUnit(blue) };
    const lw: f64 = if (line_width > 0) @min(line_width, 72) else 1;
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    defer if_buf_free(&content);
    var rc = annotAppearanceContent(subtype, w, h, color, lw, x1 > x2, y1 > y2, &content);
    if (rc != abi.OK) return rc;
    const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
    const is_freetext = eq(subtype, "FreeText");
    const ap_num: c_int = if (is_freetext) 0 else (appearanceStream(&update, w, h, content_s) orelse return abi.ERR_OOM);
    const annot = update.addNew() orelse return abi.ERR_OOM;
    const annot_num = annot.num;
    rc = if_buf_append_str(&annot.body, "<< /Type /Annot /Subtype /");
    if (rc == abi.OK) rc = bufStr(&annot.body, subtype);
    if (rc == abi.OK) rc = if_buf_appendf(&annot.body, " /Rect [%g %g %g %g] /P %d 0 R /F 4 /C [%g %g %g] /BS << /W %g >>", rx1, ry1, rx2, ry2, page.num, color[0], color[1], color[2], lw);
    if (rc == abi.OK and is_freetext) {
        rc = if_buf_appendf(&annot.body, " /DA (/Helv 12 Tf %g %g %g rg) /Q 0", color[0], color[1], color[2]);
    } else if (rc == abi.OK) {
        rc = if_buf_appendf(&annot.body, " /AP << /N %d 0 R >>", ap_num);
    }
    if (rc == abi.OK and (eq(subtype, "Highlight") or eq(subtype, "Underline") or eq(subtype, "StrikeOut") or eq(subtype, "Squiggly"))) {
        rc = if_buf_appendf(&annot.body, " /QuadPoints [%g %g %g %g %g %g %g %g]", rx1, ry2, rx2, ry2, rx1, ry1, rx2, ry1);
        if (rc == abi.OK and eq(subtype, "Highlight")) rc = if_buf_append_str(&annot.body, " /CA 0.4");
    }
    if (rc == abi.OK and is_line) {
        rc = if_buf_appendf(&annot.body, " /L [%g %g %g %g]", x1, y1, x2, y2);
    }
    const text = abi.sliceZ(contents);
    if (is_freetext and text.len == 0) return abi.ERR_INVALID;
    if (rc == abi.OK and text.len > 0) {
        rc = if_buf_append_str(&annot.body, " /Contents ");
        if (rc == abi.OK) rc = pdfTextHex(&annot.body, text);
    }
    const title_s = abi.sliceZ(title);
    if (rc == abi.OK and title_s.len > 0) {
        rc = if_buf_append_str(&annot.body, " /T ");
        if (rc == abi.OK) rc = pdfTextHex(&annot.body, title_s);
    }
    if (rc == abi.OK) rc = if_buf_append_str(&annot.body, " >>");
    if (rc != abi.OK) return rc;
    rc = appendAnnotRef(&update, doc, page, annot_num);
    if (rc != abi.OK) return rc;
    return update.write(doc, out);
}
export fn if_pdf_add_ink_annotation(doc_in: ?*Pdf, page_index: c_int, points: ?[*]const f64, point_count: usize, contents: ?[*:0]const u8, title: ?[*:0]const u8, red: f64, green: f64, blue: f64, line_width: f64, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    const out = out_pdf orelse return abi.ERR_INVALID;
    const pts = points orelse return abi.ERR_INVALID;
    if (point_count < 2 or point_count > 100000) return abi.ERR_INVALID;
    const page = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var min_x: f64 = pts[0];
    var max_x: f64 = pts[0];
    var min_y: f64 = pts[1];
    var max_y: f64 = pts[1];
    var i: usize = 0;
    while (i < point_count) : (i += 1) {
        const x = pts[i * 2];
        const y = pts[i * 2 + 1];
        if (!(x == x) or !(y == y) or @abs(x) > 1000000 or @abs(y) > 1000000) return abi.ERR_INVALID;
        min_x = @min(min_x, x);
        max_x = @max(max_x, x);
        min_y = @min(min_y, y);
        max_y = @max(max_y, y);
    }
    const lw: f64 = if (line_width > 0) @min(line_width, 72) else 1;
    const pad = lw;
    const rx1 = min_x - pad;
    const ry1 = min_y - pad;
    const rx2 = max_x + pad;
    const ry2 = max_y + pad;
    const w = @max(rx2 - rx1, 1);
    const h = @max(ry2 - ry1, 1);
    const color = [3]f64{ clampUnit(red), clampUnit(green), clampUnit(blue) };
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    defer if_buf_free(&content);
    var rc = if_buf_appendf(&content, "q %g %g %g RG %g w 1 J 1 j %g %g m", color[0], color[1], color[2], lw, pts[0] - rx1, pts[1] - ry1);
    i = 1;
    while (rc == abi.OK and i < point_count) : (i += 1) {
        rc = if_buf_appendf(&content, " %g %g l", pts[i * 2] - rx1, pts[i * 2 + 1] - ry1);
    }
    if (rc == abi.OK) rc = if_buf_append_str(&content, " S Q\n");
    if (rc != abi.OK) return rc;
    const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
    const ap_num = appearanceStream(&update, w, h, content_s) orelse return abi.ERR_OOM;
    const annot = update.addNew() orelse return abi.ERR_OOM;
    const annot_num = annot.num;
    rc = if_buf_appendf(&annot.body, "<< /Type /Annot /Subtype /Ink /Rect [%g %g %g %g] /P %d 0 R /F 4 /C [%g %g %g] /BS << /W %g >> /AP << /N %d 0 R >> /InkList [[", rx1, ry1, rx2, ry2, page.num, color[0], color[1], color[2], lw, ap_num);
    i = 0;
    while (rc == abi.OK and i < point_count) : (i += 1) {
        if (i > 0) rc = if_buf_append_char(&annot.body, ' ');
        if (rc == abi.OK) rc = if_buf_appendf(&annot.body, "%g %g", pts[i * 2], pts[i * 2 + 1]);
    }
    if (rc == abi.OK) rc = if_buf_append_str(&annot.body, "]]");
    const text = abi.sliceZ(contents);
    if (rc == abi.OK and text.len > 0) {
        rc = if_buf_append_str(&annot.body, " /Contents ");
        if (rc == abi.OK) rc = pdfTextHex(&annot.body, text);
    }
    const title_s = abi.sliceZ(title);
    if (rc == abi.OK and title_s.len > 0) {
        rc = if_buf_append_str(&annot.body, " /T ");
        if (rc == abi.OK) rc = pdfTextHex(&annot.body, title_s);
    }
    if (rc == abi.OK) rc = if_buf_append_str(&annot.body, " >>");
    if (rc != abi.OK) return rc;
    rc = appendAnnotRef(&update, doc, page, annot_num);
    if (rc != abi.OK) return rc;
    return update.write(doc, out);
}
export fn if_pdf_update_annotation(doc_in: ?*Pdf, page_index: c_int, object_num: c_int, x1: f64, y1: f64, x2: f64, y2: f64, contents: ?[*:0]const u8, title: ?[*:0]const u8, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    const out = out_pdf orelse return abi.ERR_INVALID;
    const page = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    if (!(x2 > x1) or !(y2 > y1) or x2 - x1 > 100000 or y2 - y1 > 100000) return abi.ERR_INVALID;
    var refs: [8192]c_int = undefined;
    const n = pageAnnotRefs(doc, page, &refs, 8192);
    if (n >= 8192) return abi.ERR_UNSUPPORTED;
    var found = false;
    for (refs[0..n]) |num| {
        if (num == object_num) found = true;
    }
    if (!found) return abi.ERR_NOT_FOUND;
    const annot = pdfFind(doc, object_num) orelse return abi.ERR_NOT_FOUND;
    const dict = dictOf(doc, annot.body);
    const guard_rc = annotEditGuard(doc, dict);
    if (guard_rc != abi.OK) return guard_rc;
    var subtype: []const u8 = "";
    if (dictValueSpan(dict, "Subtype")) |v| subtype = nameOf(resolve(doc, v));
    var old_rect: [4]f64 = .{ x1, y1, x2, y2 };
    if (dictValueSpan(dict, "Rect")) |v| _ = arrayNumbers(doc, v, &old_rect, 4);
    var color: [3]f64 = .{ 0, 0, 0 };
    annotColorOf(doc, dict, subtype, &color);
    const lw = annotLineWidthOf(doc, dict);
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    var keys: [8][]const u8 = undefined;
    var values: [8]abi.Buf = undefined;
    var nkv: usize = 0;
    defer {
        var j: usize = 0;
        while (j < nkv) : (j += 1) if_buf_free(&values[j]);
    }
    const addKv = struct {
        fn f(keys_: *[8][]const u8, values_: *[8]abi.Buf, nkv_: *usize, key: []const u8) ?*abi.Buf {
            if (nkv_.* >= 8) return null;
            keys_[nkv_.*] = key;
            if_buf_init(&values_[nkv_.*]);
            const buf = &values_[nkv_.*];
            nkv_.* += 1;
            return buf;
        }
    }.f;
    var rc = abi.OK;
    if (addKv(&keys, &values, &nkv, "Rect")) |buf| {
        rc = if_buf_appendf(buf, "[%g %g %g %g]", x1, y1, x2, y2);
    } else return abi.ERR_OOM;
    if (rc == abi.OK and contents != null) {
        if (addKv(&keys, &values, &nkv, "Contents")) |buf| {
            rc = pdfTextHex(buf, abi.sliceZ(contents));
        } else return abi.ERR_OOM;
    }
    if (rc == abi.OK and title != null) {
        if (addKv(&keys, &values, &nkv, "T")) |buf| {
            rc = pdfTextHex(buf, abi.sliceZ(title));
        } else return abi.ERR_OOM;
    }
    const markup = eq(subtype, "Highlight") or eq(subtype, "Underline") or eq(subtype, "StrikeOut") or eq(subtype, "Squiggly");
    if (rc == abi.OK and markup) {
        if (addKv(&keys, &values, &nkv, "QuadPoints")) |buf| {
            rc = if_buf_appendf(buf, "[%g %g %g %g %g %g %g %g]", x1, y2, x2, y2, x1, y1, x2, y1);
        } else return abi.ERR_OOM;
    }
    var flip_x = false;
    var flip_y = false;
    if (eq(subtype, "Line")) {
        var line_pts: [4]f64 = .{ old_rect[0], old_rect[1], old_rect[2], old_rect[3] };
        if (dictValueSpan(dict, "L")) |v| _ = arrayNumbers(doc, v, &line_pts, 4);
        flip_x = line_pts[0] > line_pts[2];
        flip_y = line_pts[1] > line_pts[3];
        if (rc == abi.OK) {
            if (addKv(&keys, &values, &nkv, "L")) |buf| {
                rc = if_buf_appendf(buf, "[%g %g %g %g]", if (flip_x) x2 else x1, if (flip_y) y2 else y1, if (flip_x) x1 else x2, if (flip_y) y1 else y2);
            } else return abi.ERR_OOM;
        }
    }
    const w = x2 - x1;
    const h = y2 - y1;
    if (rc == abi.OK and eq(subtype, "Ink")) {
        var numbers: [8192]f64 = undefined;
        var count: usize = 0;
        if (dictValueSpan(dict, "InkList")) |v| count = arrayNumbers(doc, v, &numbers, 8192);
        if (count >= 8192) return abi.ERR_UNSUPPORTED;
        const old_w = @max(old_rect[2] - old_rect[0], 1);
        const old_h = @max(old_rect[3] - old_rect[1], 1);
        var content: abi.Buf = undefined;
        if_buf_init(&content);
        defer if_buf_free(&content);
        rc = if_buf_appendf(&content, "q %g %g %g RG %g w 1 J 1 j", color[0], color[1], color[2], lw);
        if (addKv(&keys, &values, &nkv, "InkList")) |buf| {
            rc = if_buf_append_str(buf, "[[");
            var i: usize = 0;
            while (rc == abi.OK and i + 1 < count) : (i += 2) {
                const nx = x1 + (numbers[i] - old_rect[0]) * w / old_w;
                const ny = y1 + (numbers[i + 1] - old_rect[1]) * h / old_h;
                if (i > 0) rc = if_buf_append_char(buf, ' ');
                if (rc == abi.OK) rc = if_buf_appendf(buf, "%g %g", nx, ny);
                if (rc == abi.OK) rc = if_buf_appendf(&content, " %g %g %s", nx - x1, ny - y1, @as([*:0]const u8, if (i == 0) "m" else "l"));
            }
            if (rc == abi.OK) rc = if_buf_append_str(buf, "]]");
        } else return abi.ERR_OOM;
        if (rc == abi.OK) rc = if_buf_append_str(&content, " S Q\n");
        if (rc == abi.OK) {
            const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
            const ap_num = appearanceStream(&update, w, h, content_s) orelse return abi.ERR_OOM;
            if (addKv(&keys, &values, &nkv, "AP")) |buf| {
                rc = if_buf_appendf(buf, "<< /N %d 0 R >>", ap_num);
            } else return abi.ERR_OOM;
        }
    } else if (rc == abi.OK and eq(subtype, "FreeText")) {
        if (addKv(&keys, &values, &nkv, "AP")) |buf| {
            rc = if_buf_append_str(buf, "null");
        } else return abi.ERR_OOM;
        if (rc == abi.OK and dictValueSpan(dict, "DA") == null) {
            if (addKv(&keys, &values, &nkv, "DA")) |buf| {
                rc = if_buf_appendf(buf, "(/Helv 12 Tf %g %g %g rg)", color[0], color[1], color[2]);
            } else return abi.ERR_OOM;
        }
    } else if (rc == abi.OK and (markup or eq(subtype, "Square") or eq(subtype, "Circle") or eq(subtype, "Line") or eq(subtype, "Text"))) {
        var content: abi.Buf = undefined;
        if_buf_init(&content);
        defer if_buf_free(&content);
        rc = annotAppearanceContent(subtype, w, h, color, lw, flip_x, flip_y, &content);
        if (rc == abi.OK) {
            const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
            const ap_num = appearanceStream(&update, w, h, content_s) orelse return abi.ERR_OOM;
            if (addKv(&keys, &values, &nkv, "AP")) |buf| {
                rc = if_buf_appendf(buf, "<< /N %d 0 R >>", ap_num);
            } else return abi.ERR_OOM;
        }
    }
    if (rc != abi.OK) return rc;
    var value_slices: [8][]const u8 = undefined;
    var j: usize = 0;
    while (j < nkv) : (j += 1) {
        value_slices[j] = if (values[j].data) |d| d[0..values[j].len] else "";
    }
    var new_dict: abi.Buf = undefined;
    if_buf_init(&new_dict);
    defer if_buf_free(&new_dict);
    rc = dictSetEntries(&new_dict, dict, keys[0..nkv], value_slices[0..nkv]);
    if (rc != abi.OK) return rc;
    const upd = update.add(annot.num, annot.gen) orelse return abi.ERR_OOM;
    const nd: []const u8 = if (new_dict.data) |d| d[0..new_dict.len] else "";
    rc = objectBodyWithDict(doc, annot, nd, &upd.body);
    if (rc != abi.OK) return rc;
    return update.write(doc, out);
}
export fn if_pdf_delete_annotation(doc_in: ?*Pdf, page_index: c_int, object_num: c_int, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    const out = out_pdf orelse return abi.ERR_INVALID;
    const page = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var refs: [8192]c_int = undefined;
    const n = pageAnnotRefs(doc, page, &refs, 8192);
    if (n >= 8192) return abi.ERR_UNSUPPORTED;
    var kept: [8192]c_int = undefined;
    var nkept: usize = 0;
    var found = false;
    for (refs[0..n]) |num| {
        if (num == object_num) {
            found = true;
        } else {
            kept[nkept] = num;
            nkept += 1;
        }
    }
    if (!found) return abi.ERR_NOT_FOUND;
    const annot = pdfFind(doc, object_num) orelse return abi.ERR_NOT_FOUND;
    const guard_rc = annotEditGuard(doc, dictOf(doc, annot.body));
    if (guard_rc != abi.OK) return guard_rc;
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    var rc = writePageAnnotRefs(&update, doc, page, kept[0..nkept]);
    if (rc != abi.OK) return rc;
    const upd = update.add(annot.num, annot.gen) orelse return abi.ERR_OOM;
    rc = if_buf_append_str(&upd.body, "null");
    if (rc != abi.OK) return rc;
    return update.write(doc, out);
}

fn fieldFullName(doc: *Pdf, obj: *Obj, out: *abi.Buf) void {
    var parts: [16][]const u8 = undefined;
    var part_bufs: [16]abi.Buf = undefined;
    var count: usize = 0;
    var cur: ?*Obj = obj;
    var depth: usize = 0;
    while (cur != null and depth < 16) : (depth += 1) {
        const dict = dictOf(doc, cur.?.body);
        if (dictValueSpan(dict, "T")) |tv| {
            if_buf_init(&part_bufs[count]);
            var raw: abi.Buf = undefined;
            if_buf_init(&raw);
            defer if_buf_free(&raw);
            if (stringValue(doc, tv, &raw)) {
                const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
                _ = pdfDocStringToUtf8(raw_s, &part_bufs[count]);
            }
            parts[count] = if (part_bufs[count].data) |d| d[0..part_bufs[count].len] else "";
            count += 1;
        }
        if (dictValueSpan(dict, "Parent")) |pv| {
            if (refOf(pv)) |num| {
                cur = pdfFind(doc, num);
                continue;
            }
        }
        break;
    }
    var i = count;
    var first = true;
    while (i > 0) {
        i -= 1;
        if (!first) _ = if_buf_append_char(out, '.');
        first = false;
        _ = bufStr(out, parts[i]);
    }
    var j: usize = 0;
    while (j < count) : (j += 1) if_buf_free(&part_bufs[j]);
}
fn inheritedFieldValue(doc: *Pdf, field: *Obj, key: []const u8) ?[]const u8 {
    var cur: ?*Obj = field;
    var depth: usize = 0;
    while (cur != null and depth < 16) : (depth += 1) {
        const dict = dictOf(doc, cur.?.body);
        if (dictValueSpan(dict, key)) |v| return v;
        if (dictValueSpan(dict, "Parent")) |pv| {
            if (refOf(pv)) |num| {
                cur = pdfFind(doc, num);
                continue;
            }
        }
        break;
    }
    return null;
}
fn optDictOf(doc: *Pdf, field: *Obj) []const u8 {
    var cur: ?*Obj = field;
    var depth: usize = 0;
    while (cur != null and depth < 16) : (depth += 1) {
        const dict = dictOf(doc, cur.?.body);
        if (dictValueSpan(dict, "Opt") != null) return dict;
        if (dictValueSpan(dict, "Parent")) |pv| {
            if (refOf(pv)) |num| {
                cur = pdfFind(doc, num);
                continue;
            }
        }
        break;
    }
    return dictOf(doc, field.body);
}
fn optScan(doc: *Pdf, dict: []const u8, out_json: ?*abi.Buf, want: ?[]const u8, found: *bool) c_int {
    var found_index: i64 = -1;
    return optScanEx(doc, dict, out_json, want, found, &found_index);
}
fn optScanEx(doc: *Pdf, dict: []const u8, out_json: ?*abi.Buf, want: ?[]const u8, found: *bool, found_index: *i64) c_int {
    found.* = false;
    found_index.* = -1;
    var opt_index: i64 = 0;
    var rc: c_int = abi.OK;
    if (out_json) |o| rc = if_buf_append_char(o, '[');
    if (rc != abi.OK) return rc;
    const opt_value = dictValueSpan(dict, "Opt") orelse {
        if (out_json) |o| return if_buf_append_char(o, ']');
        return abi.OK;
    };
    const body = resolve(doc, opt_value);
    var pos: usize = 0;
    var depth: c_int = 0;
    var in_pair_first_done = false;
    var first = true;
    while (pos < body.len) {
        const ch = body[pos];
        if (ch == '[') {
            depth += 1;
            if (depth == 2) in_pair_first_done = false;
            pos += 1;
            continue;
        }
        if (ch == ']') {
            depth -= 1;
            pos += 1;
            continue;
        }
        if (ch == '(' or (ch == '<' and !(pos + 1 < body.len and body[pos + 1] == '<'))) {
            var raw: abi.Buf = undefined;
            if_buf_init(&raw);
            defer if_buf_free(&raw);
            if (!readPdfString(body, &pos, &raw)) break;
            const take = depth <= 1 or (depth == 2 and !in_pair_first_done);
            if (depth == 2) in_pair_first_done = true;
            if (!take) continue;
            var text: abi.Buf = undefined;
            if_buf_init(&text);
            defer if_buf_free(&text);
            const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
            _ = pdfDocStringToUtf8(raw_s, &text);
            const text_s: []const u8 = if (text.data) |d| d[0..text.len] else "";
            if (want) |w| {
                if (eq(text_s, w) and !found.*) {
                    found.* = true;
                    found_index.* = opt_index;
                }
            }
            opt_index += 1;
            if (out_json) |o| {
                if (!first) rc = if_buf_append_char(o, ',');
                first = false;
                if (rc == abi.OK) rc = escJson(o, text_s);
                if (rc != abi.OK) return rc;
            }
            continue;
        }
        pos += 1;
    }
    if (out_json) |o| return if_buf_append_char(o, ']');
    return abi.OK;
}
fn widgetOnState(doc: *Pdf, widget: *Obj, buf: *[64]u8) []const u8 {
    const wd = dictOf(doc, widget.body);
    if (dictValueSpan(wd, "AP")) |apv| {
        const ap = dictOf(doc, apv);
        if (dictValueSpan(ap, "N")) |nv| {
            const n_dict = dictOf(doc, nv);
            var pos: usize = 0;
            while (pos < n_dict.len) {
                const tok = readToken(n_dict, &pos);
                if (tok.len == 0) break;
                if (tok.len > 1 and tok[0] == '/' and !eq(tok[1..], "Off")) {
                    const n = @min(tok.len - 1, 63);
                    _ = c.memcpy(buf, tok[1..].ptr, n);
                    return buf[0..n];
                }
            }
        }
    }
    return "Yes";
}
export fn if_pdf_form_fields_json(doc_in: ?*Pdf, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    var hash_cap: usize = 16;
    while (hash_cap < doc.obj_len * 2 + 16) hash_cap *= 2;
    const last_index: ?[*]i64 = @ptrCast(@alignCast(c.malloc(hash_cap * @sizeOf(i64))));
    if (last_index == null) return abi.ERR_OOM;
    defer c.free(last_index);
    var hi: usize = 0;
    while (hi < hash_cap) : (hi += 1) last_index.?[hi] = -1;
    var fi2: usize = 0;
    while (fi2 < doc.obj_len) : (fi2 += 1) {
        var slot: usize = @intCast(@mod(@as(i64, doc.objs.?[fi2].num) * 2654435761, @as(i64, @intCast(hash_cap))));
        while (last_index.?[slot] >= 0 and doc.objs.?[@intCast(last_index.?[slot])].num != doc.objs.?[fi2].num) slot = (slot + 1) % hash_cap;
        last_index.?[slot] = @intCast(fi2);
    }
    var first = true;
    var i: usize = 0;
    while (i < doc.obj_len) : (i += 1) {
        const obj = &doc.objs.?[i];
        {
            var slot: usize = @intCast(@mod(@as(i64, obj.num) * 2654435761, @as(i64, @intCast(hash_cap))));
            while (last_index.?[slot] >= 0 and doc.objs.?[@intCast(last_index.?[slot])].num != obj.num) slot = (slot + 1) % hash_cap;
            if (last_index.?[slot] != @as(i64, @intCast(i))) continue;
        }
        const dict = dictOf(doc, obj.body);
        const ft_val = inheritedFieldValue(doc, obj, "FT") orelse continue;
        if (dictValueSpan(dict, "Kids") != null and dictValueSpan(dict, "T") == null) continue;
        const ft = nameOf(resolve(doc, ft_val));
        var name: abi.Buf = undefined;
        if_buf_init(&name);
        defer if_buf_free(&name);
        fieldFullName(doc, obj, &name);
        if (name.len == 0) continue;
        var value: abi.Buf = undefined;
        if_buf_init(&value);
        defer if_buf_free(&value);
        if (dictValueSpan(dict, "V")) |vv| {
            var raw: abi.Buf = undefined;
            if_buf_init(&raw);
            defer if_buf_free(&raw);
            if (stringValue(doc, vv, &raw)) {
                const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
                _ = pdfDocStringToUtf8(raw_s, &value);
            } else {
                _ = bufStr(&value, nameOf(resolve(doc, vv)));
            }
        }
        var rect: [4]f64 = .{ 0, 0, 0, 0 };
        if (dictValueSpan(dict, "Rect")) |rv| _ = arrayNumbers(doc, rv, &rect, 4);
        var flags: i64 = 0;
        if (inheritedFieldValue(doc, obj, "Ff")) |fv| flags = parseInt(trim(resolve(doc, fv)));
        var max_len: i64 = 0;
        if (inheritedFieldValue(doc, obj, "MaxLen")) |mv| max_len = parseInt(trim(resolve(doc, mv)));
        if (max_len < 0) max_len = 0;
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc == abi.OK) rc = if_buf_append_str(out, "{\"name\":");
        const name_s: []const u8 = if (name.data) |d| d[0..name.len] else "";
        if (rc == abi.OK) rc = escJson(out, name_s);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"type\":");
        if (rc == abi.OK) rc = escJson(out, ft);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"value\":");
        const value_s: []const u8 = if (value.data) |d| d[0..value.len] else "";
        if (rc == abi.OK) rc = escJson(out, value_s);
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"rect\":[%g,%g,%g,%g],\"flags\":%lld,\"object\":%d,\"readOnly\":%s,\"required\":%s,\"multiline\":%s,\"password\":%s,\"comb\":%s,\"multiSelect\":%s,\"maxLen\":%lld,\"options\":", rect[0], rect[1], rect[2], rect[3], @as(c_longlong, flags), obj.num, @as([*:0]const u8, if (flags & 1 != 0) "true" else "false"), @as([*:0]const u8, if (flags & 2 != 0) "true" else "false"), @as([*:0]const u8, if (flags & 4096 != 0) "true" else "false"), @as([*:0]const u8, if (flags & 8192 != 0) "true" else "false"), @as([*:0]const u8, if (flags & 16777216 != 0) "true" else "false"), @as([*:0]const u8, if (flags & 2097152 != 0) "true" else "false"), @as(c_longlong, max_len));
        if (rc == abi.OK) {
            var opt_found = false;
            var opt_dict = dict;
            if (dictValueSpan(dict, "Opt") == null) {
                var cur: ?*Obj = obj;
                var depth: usize = 0;
                while (cur != null and depth < 16) : (depth += 1) {
                    const cd = dictOf(doc, cur.?.body);
                    if (dictValueSpan(cd, "Opt") != null) {
                        opt_dict = cd;
                        break;
                    }
                    if (dictValueSpan(cd, "Parent")) |pv| {
                        if (refOf(pv)) |num| {
                            cur = pdfFind(doc, num);
                            continue;
                        }
                    }
                    break;
                }
            }
            rc = optScan(doc, opt_dict, out, null, &opt_found);
        }
        if (rc == abi.OK) rc = if_buf_append_char(out, '}');
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ']');
}
fn pdfStringLiteral(out: *abi.Buf, s: []const u8) c_int {
    var rc = if_buf_append_char(out, '(');
    if (rc != abi.OK) return rc;
    for (s) |ch| {
        rc = switch (ch) {
            '(', ')', '\\' => blk: {
                var r = if_buf_append_char(out, '\\');
                if (r == abi.OK) r = if_buf_append_char(out, ch);
                break :blk r;
            },
            '\n' => if_buf_append_str(out, "\\n"),
            '\r' => if_buf_append_str(out, "\\r"),
            else => if_buf_append_char(out, ch),
        };
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ')');
}
export fn if_pdf_set_field(doc_in: ?*Pdf, field_name: ?[*:0]const u8, value: ?[*:0]const u8, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    const out = out_pdf orelse return abi.ERR_INVALID;
    return pdfSetFieldWithAppearance(doc, abi.sliceZ(field_name), abi.sliceZ(value), out);
}
const TuEntry = struct { code: u32, off: u32, len: u32, add: u32, span: u32 = 1
};
const FontInfo = struct {
    base_font: []const u8,
    subtype: []const u8,
    encoding: []const u8,
    to_unicode: ?*Obj,
    widths: ?[*]f64,
    width_count: usize,
    first_char: c_int,
    default_width: f64,
    missing_width: f64,
    differences: [256]u32,
    has_differences: bool,
    embedded: ?*Font,
    cid_to_gid: ?[*]u8,
    cid_to_gid_len: usize,
    two_byte: bool,
    tu_text: ?[*]u8 = null,
    tu_len: usize = 0,
    tu_loaded: bool = false,
    tu_entries: ?[*]TuEntry = null,
    tu_entry_count: usize = 0,
    tu_dst: ?[*]u8 = null,
    tu_dst_len: usize = 0,
    tu_table_state: u8 = 0,
    tu_max_span: u32 = 1,
    tu_fallback_scan: usize = 0,
    rev_cp: ?[*]u32 = null,
    rev_count: usize = 0,
    rev_tried: bool = false,
};
fn freeFontInfo(fi: *FontInfo) void {
    c.free(fi.tu_entries);
    c.free(fi.tu_dst);
    c.free(fi.rev_cp);
    c.free(fi.tu_text);
    c.free(fi.widths);
    if (fi.embedded) |f| if_font_destroy(f);
    c.free(fi.cid_to_gid);
}
fn glyphNameCp(name: []const u8) u32 {
    const table = [_]struct { n: []const u8, cp: u32 }{
        .{ .n = "space", .cp = ' ' },           .{ .n = "exclam", .cp = '!' },           .{ .n = "quotedbl", .cp = '"' },
        .{ .n = "numbersign", .cp = '#' },      .{ .n = "dollar", .cp = '$' },           .{ .n = "percent", .cp = '%' },
        .{ .n = "ampersand", .cp = '&' },       .{ .n = "quotesingle", .cp = '\'' },     .{ .n = "parenleft", .cp = '(' },
        .{ .n = "parenright", .cp = ')' },      .{ .n = "asterisk", .cp = '*' },         .{ .n = "plus", .cp = '+' },
        .{ .n = "comma", .cp = ',' },           .{ .n = "hyphen", .cp = '-' },           .{ .n = "minus", .cp = '-' },
        .{ .n = "period", .cp = '.' },          .{ .n = "slash", .cp = '/' },            .{ .n = "colon", .cp = ':' },
        .{ .n = "semicolon", .cp = ';' },       .{ .n = "less", .cp = '<' },             .{ .n = "equal", .cp = '=' },
        .{ .n = "greater", .cp = '>' },         .{ .n = "question", .cp = '?' },         .{ .n = "at", .cp = '@' },
        .{ .n = "bracketleft", .cp = '[' },     .{ .n = "backslash", .cp = '\\' },       .{ .n = "bracketright", .cp = ']' },
        .{ .n = "asciicircum", .cp = '^' },     .{ .n = "underscore", .cp = '_' },       .{ .n = "grave", .cp = '`' },
        .{ .n = "braceleft", .cp = '{' },       .{ .n = "bar", .cp = '|' },              .{ .n = "braceright", .cp = '}' },
        .{ .n = "asciitilde", .cp = '~' },      .{ .n = "bullet", .cp = 0x2022 },        .{ .n = "endash", .cp = 0x2013 },
        .{ .n = "emdash", .cp = 0x2014 },       .{ .n = "quoteleft", .cp = 0x2018 },     .{ .n = "quoteright", .cp = 0x2019 },
        .{ .n = "quotedblleft", .cp = 0x201C }, .{ .n = "quotedblright", .cp = 0x201D }, .{ .n = "ellipsis", .cp = 0x2026 },
        .{ .n = "Euro", .cp = 0x20AC },         .{ .n = "sterling", .cp = 0x00A3 },      .{ .n = "yen", .cp = 0x00A5 },
        .{ .n = "copyright", .cp = 0x00A9 },    .{ .n = "registered", .cp = 0x00AE },    .{ .n = "trademark", .cp = 0x2122 },
        .{ .n = "degree", .cp = 0x00B0 },       .{ .n = "plusminus", .cp = 0x00B1 },     .{ .n = "fi", .cp = 0xFB01 },
        .{ .n = "fl", .cp = 0xFB02 },
    };
    for (table) |e| if (eq(name, e.n)) return e.cp;
    if (name.len == 1) return name[0];
    if (startsWith(name, "uni") and name.len >= 7 and (name.len - 3) % 4 == 0) {
        var v: u32 = 0;
        for (name[3..7]) |ch| {
            const hv = hexVal(ch) orelse return 0xFFFD;
            v = v * 16 + hv;
        }
        if (v >= 0xD800 and v <= 0xDFFF) return 0xFFFD;
        return v;
    }
    if (startsWith(name, "u") and name.len >= 5 and name.len <= 7) {
        var v: u32 = 0;
        for (name[1..]) |ch| {
            const hv = hexVal(ch) orelse return 0xFFFD;
            v = v * 16 + hv;
        }
        if (v > 0x10FFFF or (v >= 0xD800 and v <= 0xDFFF)) return 0xFFFD;
        return v;
    }
    const digits = [_][]const u8{ "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine" };
    for (digits, 0..) |d, i| if (eq(name, d)) return @intCast('0' + i);
    return 0xFFFD;
}
fn startsWith(s: []const u8, p: []const u8) bool {
    return s.len >= p.len and eq(s[0..p.len], p);
}
fn loadFontInfo(doc: *Pdf, font_value: []const u8) FontInfo {
    var fi = FontInfo{
        .base_font = "",
        .subtype = "",
        .encoding = "",
        .to_unicode = null,
        .widths = null,
        .width_count = 0,
        .first_char = 0,
        .default_width = 1000,
        .missing_width = -1,
        .differences = @splat(0),
        .has_differences = false,
        .embedded = null,
        .cid_to_gid = null,
        .cid_to_gid_len = 0,
        .two_byte = false,
    };
    const dict = dictOf(doc, font_value);
    if (dictValueSpan(dict, "BaseFont")) |v| fi.base_font = nameOf(resolve(doc, v));
    if (dictValueSpan(dict, "Subtype")) |v| fi.subtype = nameOf(resolve(doc, v));
    if (eq(fi.subtype, "Type0")) fi.two_byte = true;
    if (dictValueSpan(dict, "Encoding")) |v| {
        const resolved = resolve(doc, v);
        fi.encoding = nameOf(resolved);
        if (indexOf(resolved, "<<")) |at| {
            const enc_dict = resolved[at..valueEnd(resolved, at)];
            if (dictValueSpan(enc_dict, "BaseEncoding")) |bv| fi.encoding = nameOf(resolve(doc, bv));
            if (dictValueSpan(enc_dict, "Differences")) |dv| {
                const arr = resolve(doc, dv);
                var pos: usize = 0;
                var code: c_int = 0;
                while (pos < arr.len) {
                    const tok = readToken(arr, &pos);
                    if (tok.len == 0) break;
                    if (isIntegerToken(tok)) {
                        code = @intCast(parseInt(tok));
                    } else if (tok.len > 1 and tok[0] == '/') {
                        if (code >= 0 and code < 256) {
                            fi.differences[@intCast(code)] = glyphNameCp(tok[1..]);
                            fi.has_differences = true;
                        }
                        code += 1;
                    }
                }
            }
        }
    }
    if (dictValueSpan(dict, "ToUnicode")) |v| {
        if (refOf(v)) |num| fi.to_unicode = pdfFind(doc, num);
    }
    if (dictValueSpan(dict, "FirstChar")) |v| fi.first_char = @intCast(parseInt(trim(resolve(doc, v))));
    if (dictValueSpan(dict, "Widths")) |v| {
        const resolved = resolve(doc, v);
        var count: usize = 0;
        var pos: usize = 0;
        while (pos < resolved.len) {
            const tok = readToken(resolved, &pos);
            if (tok.len == 0) break;
            if ((tok[0] >= '0' and tok[0] <= '9') or tok[0] == '-' or tok[0] == '.') count += 1;
        }
        if (count > 4096) count = 4096;
        if (count > 0) {
            const mem = c.malloc(count * @sizeOf(f64)) orelse return fi;
            fi.widths = @ptrCast(@alignCast(mem));
            fi.width_count = arrayNumbers(doc, v, fi.widths.?, count);
        }
    }
    var descriptor_dict: []const u8 = "";
    if (dictValueSpan(dict, "FontDescriptor")) |v| {
        descriptor_dict = dictOf(doc, v);
    } else if (dictValueSpan(dict, "DescendantFonts")) |v| {
        var refs: [4]c_int = undefined;
        if (arrayRefs(doc, v, &refs, 4) > 0) {
            if (pdfFind(doc, refs[0])) |desc| {
                const desc_dict = dictOf(doc, desc.body);
                if (dictValueSpan(desc_dict, "DW")) |dw| fi.default_width = parseNumber(trim(resolve(doc, dw)));
                if (dictValueSpan(desc_dict, "W")) |wv| parseCidWidths(doc, wv, &fi);
                if (dictValueSpan(desc_dict, "CIDToGIDMap")) |mv| {
                    if (refOf(mv)) |num| {
                        if (pdfFind(doc, num)) |map_obj| {
                            var decoded: abi.Buf = undefined;
                            if_buf_init(&decoded);
                            if (streamData(doc, map_obj, &decoded) == abi.OK and decoded.len > 0) {
                                fi.cid_to_gid = decoded.data;
                                fi.cid_to_gid_len = decoded.len;
                            } else {
                                if_buf_free(&decoded);
                            }
                        }
                    }
                }
                if (dictValueSpan(desc_dict, "FontDescriptor")) |fdv| descriptor_dict = dictOf(doc, fdv);
            }
        }
    }
    if (descriptor_dict.len > 0) {
        if (dictValueSpan(descriptor_dict, "MissingWidth")) |mw| fi.missing_width = parseNumber(trim(resolve(doc, mw)));
        const font_keys = [_][]const u8{ "FontFile2", "FontFile3", "FontFile" };
        for (font_keys) |key| {
            if (dictValueSpan(descriptor_dict, key)) |v| {
                if (refOf(v)) |num| {
                    if (pdfFind(doc, num)) |font_obj| {
                        var decoded: abi.Buf = undefined;
                        if_buf_init(&decoded);
                        defer if_buf_free(&decoded);
                        if (streamData(doc, font_obj, &decoded) == abi.OK and decoded.len > 4) {
                            var font: ?*Font = null;
                            if (if_font_load_memory(decoded.data, decoded.len, 0, &font) == abi.OK) {
                                fi.embedded = font;
                            }
                        }
                    }
                }
                if (fi.embedded != null) break;
            }
        }
    }
    return fi;
}
fn parseCidWidths(doc: *Pdf, value: []const u8, fi: *FontInfo) void {
    const resolved = resolve(doc, value);
    const token_cap: usize = @min(resolved.len / 2 + 16, 262144);
    const nums_mem = c.malloc(token_cap * @sizeOf(f64)) orelse return;
    defer c.free(nums_mem);
    const nums: [*]f64 = @ptrCast(@alignCast(nums_mem));
    const kinds_mem = c.malloc(token_cap) orelse return;
    defer c.free(kinds_mem);
    const kinds: [*]u8 = @ptrCast(kinds_mem);
    var count: usize = 0;
    var pos: usize = 0;
    while (pos < resolved.len and count < token_cap) {
        skipWs(resolved, &pos);
        if (pos >= resolved.len) break;
        if (resolved[pos] == '[') {
            kinds[count] = '[';
            nums[count] = 0;
            count += 1;
            pos += 1;
            continue;
        }
        if (resolved[pos] == ']') {
            kinds[count] = ']';
            nums[count] = 0;
            count += 1;
            pos += 1;
            continue;
        }
        const tok = readToken(resolved, &pos);
        if (tok.len == 0) break;
        if ((tok[0] >= '0' and tok[0] <= '9') or tok[0] == '-' or tok[0] == '.') {
            kinds[count] = 'n';
            nums[count] = parseNumber(tok);
            count += 1;
        }
    }
    var max_cid: usize = 0;
    var scan: usize = 0;
    while (scan < count) {
        if (kinds[scan] != 'n') {
            scan += 1;
            continue;
        }
        const sc: usize = @intFromFloat(@min(@max(nums[scan], 0), 65535));
        if (scan + 1 < count and kinds[scan + 1] == '[') {
            var j = scan + 2;
            var cid = sc;
            while (j < count and kinds[j] == 'n') : (j += 1) {
                if (cid > max_cid and cid <= 65535) max_cid = cid;
                cid += 1;
            }
            scan = j + 1;
        } else if (scan + 2 < count and kinds[scan + 1] == 'n' and kinds[scan + 2] == 'n') {
            const ec: usize = @intFromFloat(@min(@max(nums[scan + 1], 0), 65535));
            if (ec > max_cid) max_cid = ec;
            scan += 3;
        } else scan += 1;
    }
    const cap: usize = @min(max_cid + 1, 65536);
    const mem = c.malloc(cap * @sizeOf(f64)) orelse return;
    const widths: [*]f64 = @ptrCast(@alignCast(mem));
    var i: usize = 0;
    while (i < cap) : (i += 1) widths[i] = fi.default_width;
    i = 0;
    while (i < count) {
        if (kinds[i] != 'n') {
            i += 1;
            continue;
        }
        const start_cid: usize = @intFromFloat(@min(@max(nums[i], 0), 65535));
        if (i + 1 < count and kinds[i + 1] == '[') {
            var j = i + 2;
            var cid = start_cid;
            while (j < count and kinds[j] == 'n') : (j += 1) {
                if (cid < cap) widths[cid] = nums[j];
                cid += 1;
            }
            i = j + 1;
        } else if (i + 2 < count and kinds[i + 1] == 'n' and kinds[i + 2] == 'n') {
            const end_cid: usize = @intFromFloat(@min(@max(nums[i + 1], 0), 65535));
            var cid = start_cid;
            while (cid <= end_cid and cid < cap) : (cid += 1) widths[cid] = nums[i + 2];
            i += 3;
        } else {
            i += 1;
        }
    }
    c.free(fi.widths);
    fi.widths = widths;
    fi.width_count = cap;
    fi.first_char = 0;
}
fn hexCodeOf(buf: *abi.Buf) u32 {
    var v: u32 = 0;
    if (buf.data) |d| {
        var i: usize = 0;
        while (i < buf.len) : (i += 1) v = (v << 8) | d[i];
    }
    return v;
}
fn appendDstUtf8(out: *abi.Buf, dst: []const u8, add: u32) void {
    var i: usize = 0;
    if (dst.len % 2 == 0 and dst.len >= 2) {
        var first = true;
        while (i + 1 < dst.len) : (i += 2) {
            var cp: u32 = (@as(u32, dst[i]) << 8) | dst[i + 1];
            if (cp >= 0xD800 and cp <= 0xDBFF and i + 3 < dst.len) {
                const lo: u32 = (@as(u32, dst[i + 2]) << 8) | dst[i + 3];
                if (lo >= 0xDC00 and lo <= 0xDFFF) {
                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                    i += 2;
                }
            }
            if (first) cp += add;
            first = false;
            _ = appendUtf8(out, cp);
        }
    } else {
        for (dst, 0..) |ch, j| _ = appendUtf8(out, if (j == 0) @as(u32, ch) + add else ch);
    }
}

fn tuEntrySort(entries: [*]TuEntry, tmp: [*]TuEntry, lo: usize, hi: usize) void {
    if (hi - lo < 2) return;
    const mid = lo + (hi - lo) / 2;
    tuEntrySort(entries, tmp, lo, mid);
    tuEntrySort(entries, tmp, mid, hi);
    var i = lo;
    var j = mid;
    var k = lo;
    while (i < mid and j < hi) : (k += 1) {
        if (entries[j].code < entries[i].code) {
            tmp[k] = entries[j];
            j += 1;
        } else {
            tmp[k] = entries[i];
            i += 1;
        }
    }
    while (i < mid) : (i += 1) {
        tmp[k] = entries[i];
        k += 1;
    }
    while (j < hi) : (j += 1) {
        tmp[k] = entries[j];
        k += 1;
    }
    i = lo;
    while (i < hi) : (i += 1) entries[i] = tmp[i];
}
fn tuEnsure(entries: *?[*]TuEntry, cap: *usize, need: usize) bool {
    if (need <= cap.*) return true;
    if (need > 262144) return false;
    var ncap: usize = if (cap.* == 0) 1024 else cap.*;
    while (ncap < need) ncap *= 2;
    if (ncap > 262144) ncap = 262144;
    const mem = c.realloc(entries.*, ncap * @sizeOf(TuEntry)) orelse return false;
    entries.* = @ptrCast(@alignCast(mem));
    cap.* = ncap;
    return true;
}
fn buildTuTable(fi: *FontInfo, text: []const u8) bool {
    var cap: usize = 0;
    var entries_opt: ?[*]TuEntry = null;
    var dst: abi.Buf = undefined;
    if_buf_init(&dst);
    var count: usize = 0;
    var ok = true;
    var pos: usize = 0;
    var mode: u8 = 0;
    while (pos < text.len and ok) {
        skipWs(text, &pos);
        if (pos >= text.len) break;
        if (text[pos] != '<') {
            var tok_end = pos;
            while (tok_end < text.len and text[tok_end] != ' ' and text[tok_end] != '\n' and text[tok_end] != '\r' and text[tok_end] != '\t' and text[tok_end] != '<' and text[tok_end] != '[' and text[tok_end] != ']' and text[tok_end] != '/') tok_end += 1;
            if (tok_end == pos) {
                pos += 1;
                continue;
            }
            const tok = text[pos..tok_end];
            if (eq(tok, "beginbfchar")) mode = 1 else if (eq(tok, "beginbfrange")) mode = 2 else if (eq(tok, "endbfchar") or eq(tok, "endbfrange")) mode = 0;
            pos = tok_end;
            continue;
        }
        if (mode == 0) {
            var skip_buf: abi.Buf = undefined;
            if_buf_init(&skip_buf);
            defer if_buf_free(&skip_buf);
            var p = pos;
            if (readPdfString(text, &p, &skip_buf)) pos = p else pos += 1;
            continue;
        }
        var a_buf: abi.Buf = undefined;
        if_buf_init(&a_buf);
        defer if_buf_free(&a_buf);
        var p = pos;
        if (!readPdfString(text, &p, &a_buf)) {
            pos += 1;
            continue;
        }
        skipWs(text, &p);
        var b_buf: abi.Buf = undefined;
        if_buf_init(&b_buf);
        defer if_buf_free(&b_buf);
        if (p >= text.len or text[p] != '<' or !readPdfString(text, &p, &b_buf)) {
            pos = p;
            continue;
        }
        if (a_buf.len == 0 or a_buf.len > 4 or b_buf.len > 4 and mode == 2) {
            pos = p;
            continue;
        }
        const a_code = hexCodeOf(&a_buf);
        if (mode == 1) {
            const d: []const u8 = if (b_buf.data) |dd| dd[0..b_buf.len] else "";
            if (d.len > 128 or dst.len + d.len > 4194304 or !tuEnsure(&entries_opt, &cap, count + 1)) {
                ok = false;
                break;
            }
            entries_opt.?[count] = .{ .code = a_code, .off = @intCast(dst.len), .len = @intCast(d.len), .add = 0 };
            count += 1;
            if (d.len > 0 and if_buf_append(&dst, d.ptr, d.len) != abi.OK) ok = false;
            pos = p;
            continue;
        }
        const hi_code = hexCodeOf(&b_buf);
        skipWs(text, &p);
        if (p < text.len and text[p] == '[') {
            p += 1;
            var idx: u32 = 0;
            while (p < text.len and ok) {
                skipWs(text, &p);
                if (p >= text.len or text[p] == ']') {
                    p += 1;
                    break;
                }
                if (text[p] != '<') {
                    p += 1;
                    continue;
                }
                var dst_buf: abi.Buf = undefined;
                if_buf_init(&dst_buf);
                defer if_buf_free(&dst_buf);
                if (!readPdfString(text, &p, &dst_buf)) break;
                const d: []const u8 = if (dst_buf.data) |dd| dd[0..dst_buf.len] else "";
                if (idx <= 0xFFFFFFFF - a_code and a_code + idx <= hi_code) {
                    if (d.len > 128 or dst.len + d.len > 4194304 or !tuEnsure(&entries_opt, &cap, count + 1)) {
                        ok = false;
                        break;
                    }
                    entries_opt.?[count] = .{ .code = a_code + idx, .off = @intCast(dst.len), .len = @intCast(d.len), .add = 0 };
                    count += 1;
                    if (d.len > 0 and if_buf_append(&dst, d.ptr, d.len) != abi.OK) ok = false;
                }
                idx += 1;
            }
            pos = p;
            continue;
        }
        var dst_buf: abi.Buf = undefined;
        if_buf_init(&dst_buf);
        defer if_buf_free(&dst_buf);
        if (p < text.len and text[p] == '<' and readPdfString(text, &p, &dst_buf)) {
            const d: []const u8 = if (dst_buf.data) |dd| dd[0..dst_buf.len] else "";
            if (hi_code >= a_code) {
                const span: u64 = @as(u64, hi_code - a_code) + 1;
                if (count >= 262144 or span > 0xFFFFFFFF or d.len > 128 or dst.len + d.len > 4194304 or !tuEnsure(&entries_opt, &cap, count + 1)) {
                    ok = false;
                    break;
                }
                const off: u32 = @intCast(dst.len);
                if (d.len > 0 and if_buf_append(&dst, d.ptr, d.len) != abi.OK) ok = false;
                entries_opt.?[count] = .{ .code = a_code, .off = off, .len = @intCast(d.len), .add = 0, .span = @intCast(span) };
                count += 1;
            }
        }
        pos = p;
    }
    if (!ok) {
        c.free(entries_opt);
        if_buf_free(&dst);
        return false;
    }
    if (count > 1) {
        const tmp_mem = c.malloc(count * @sizeOf(TuEntry)) orelse {
            c.free(entries_opt);
            if_buf_free(&dst);
            return false;
        };
        const tmp: [*]TuEntry = @ptrCast(@alignCast(tmp_mem));
        tuEntrySort(entries_opt.?, tmp, 0, count);
        c.free(tmp_mem);
    }
    fi.tu_entries = entries_opt;
    fi.tu_entry_count = count;
    fi.tu_max_span = 1;
    if (entries_opt) |list| {
        var si: usize = 0;
        while (si < count) : (si += 1) {
            if (list[si].span > fi.tu_max_span) fi.tu_max_span = list[si].span;
        }
    }
    fi.tu_dst = dst.data;
    fi.tu_dst_len = dst.len;
    return true;
}
fn tuTableLookup(fi: *FontInfo, code: u32, out: *abi.Buf) bool {
    const entries = fi.tu_entries orelse return false;
    var lo: usize = 0;
    var hi: usize = fi.tu_entry_count;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (entries[mid].code < code) lo = mid + 1 else hi = mid;
    }
    var idx = lo;
    if (idx >= fi.tu_entry_count or entries[idx].code != code) {
        if (idx == 0) return false;
        var back: usize = 0;
        var found_idx: ?usize = null;
        while (back < 8192 and back < idx) : (back += 1) {
            const cand = entries[idx - 1 - back];
            if (cand.code +| fi.tu_max_span <= code) break;
            if (code >= cand.code and code - cand.code < cand.span) {
                found_idx = idx - 1 - back;
                break;
            }
        }
        idx = found_idx orelse return false;
    }
    const e = entries[idx];
    const dst: []const u8 = if (fi.tu_dst) |d| d[e.off .. e.off + e.len] else "";
    appendDstUtf8(out, dst, e.add + (code - e.code));
    return true;
}
fn toUnicodeMap(doc: *Pdf, fi: *FontInfo, code: u32, out: *abi.Buf) bool {
    const obj = fi.to_unicode orelse return false;
    if (!fi.tu_loaded) {
        fi.tu_loaded = true;
        var decoded: abi.Buf = undefined;
        if_buf_init(&decoded);
        if (streamData(doc, obj, &decoded) == abi.OK and decoded.len <= 16 * 1024 * 1024) {
            fi.tu_text = decoded.data;
            fi.tu_len = decoded.len;
        } else {
            if_buf_free(&decoded);
        }
    }
    const text: []const u8 = if (fi.tu_text) |d| d[0..fi.tu_len] else return false;
    if (fi.tu_table_state == 0) fi.tu_table_state = if (buildTuTable(fi, text)) 1 else 2;
    if (fi.tu_table_state == 1) return tuTableLookup(fi, code, out);
    if (fi.tu_fallback_scan > 67108864) return false;
    fi.tu_fallback_scan += text.len;
    var pos: usize = 0;
    var mode: u8 = 0;
    while (pos < text.len) {
        skipWs(text, &pos);
        if (pos >= text.len) break;
        if (text[pos] != '<') {
            var tok_end = pos;
            while (tok_end < text.len and text[tok_end] != ' ' and text[tok_end] != '\n' and text[tok_end] != '\r' and text[tok_end] != '\t' and text[tok_end] != '<' and text[tok_end] != '[' and text[tok_end] != ']' and text[tok_end] != '/') tok_end += 1;
            if (tok_end == pos) {
                pos += 1;
                continue;
            }
            const tok = text[pos..tok_end];
            if (eq(tok, "beginbfchar")) mode = 1 else if (eq(tok, "beginbfrange")) mode = 2 else if (eq(tok, "endbfchar") or eq(tok, "endbfrange")) mode = 0;
            pos = tok_end;
            continue;
        }
        if (mode == 0) {
            var skip_buf: abi.Buf = undefined;
            if_buf_init(&skip_buf);
            defer if_buf_free(&skip_buf);
            var p = pos;
            if (readPdfString(text, &p, &skip_buf)) {
                pos = p;
            } else {
                pos += 1;
            }
            continue;
        }
        var a_buf: abi.Buf = undefined;
        if_buf_init(&a_buf);
        defer if_buf_free(&a_buf);
        var p = pos;
        if (!readPdfString(text, &p, &a_buf)) {
            pos += 1;
            continue;
        }
        skipWs(text, &p);
        var b_buf: abi.Buf = undefined;
        if_buf_init(&b_buf);
        defer if_buf_free(&b_buf);
        if (p >= text.len or text[p] != '<' or !readPdfString(text, &p, &b_buf)) {
            pos = p;
            continue;
        }
        if (a_buf.len == 0 or a_buf.len > 4 or b_buf.len > 4 and mode == 2) {
            pos = p;
            continue;
        }
        const a_code = hexCodeOf(&a_buf);
        if (mode == 1) {
            if (a_code == code and b_buf.len <= 128) {
                const dst: []const u8 = if (b_buf.data) |d| d[0..b_buf.len] else "";
                appendDstUtf8(out, dst, 0);
                return true;
            }
            pos = p;
            continue;
        }
        const hi_code = hexCodeOf(&b_buf);
        skipWs(text, &p);
        if (p < text.len and text[p] == '[') {
            p += 1;
            var idx: u32 = 0;
            var found = false;
            while (p < text.len) {
                skipWs(text, &p);
                if (p >= text.len or text[p] == ']') {
                    p += 1;
                    break;
                }
                if (text[p] != '<') {
                    p += 1;
                    continue;
                }
                var dst_buf: abi.Buf = undefined;
                if_buf_init(&dst_buf);
                defer if_buf_free(&dst_buf);
                if (!readPdfString(text, &p, &dst_buf)) break;
                if (idx <= 0xFFFFFFFF - a_code and a_code + idx <= hi_code and a_code + idx == code and dst_buf.len <= 128) {
                    const dst: []const u8 = if (dst_buf.data) |d| d[0..dst_buf.len] else "";
                    appendDstUtf8(out, dst, 0);
                    found = true;
                }
                idx += 1;
            }
            if (found) return true;
            pos = p;
            continue;
        }
        var dst_buf: abi.Buf = undefined;
        if_buf_init(&dst_buf);
        defer if_buf_free(&dst_buf);
        if (p < text.len and text[p] == '<' and readPdfString(text, &p, &dst_buf)) {
            if (code >= a_code and code <= hi_code and dst_buf.len <= 128) {
                const dst: []const u8 = if (dst_buf.data) |d| d[0..dst_buf.len] else "";
                appendDstUtf8(out, dst, code - a_code);
                return true;
            }
        }
        pos = p;
    }
    return false;
}
fn identityCodepoint(fi: *FontInfo, code: u32) u32 {
    const font = fi.embedded orelse return 0;
    if (!fi.rev_tried) {
        fi.rev_tried = true;
        var info: FontFaceInfo = undefined;
        if (if_font_info(font, &info) == abi.OK and info.num_glyphs > 0 and info.num_glyphs <= 65536) {
            const count: usize = @intCast(info.num_glyphs);
            const mem = c.calloc(count, @sizeOf(u32)) orelse return 0;
            fi.rev_cp = @ptrCast(@alignCast(mem));
            fi.rev_count = count;
            var unmapped: usize = if (count > 1) count - 1 else 0;
            var cp: u32 = 0x20;
            while (cp <= 0x2FFFF and unmapped > 0) : (cp += 1) {
                if (cp >= 0xD800 and cp <= 0xDFFF) continue;
                if (cp > 0xFFFC and cp < 0x10000) continue;
                const gid = if_font_glyph_id(font, cp);
                if (gid != 0 and gid < count) {
                    const cur = fi.rev_cp.?[gid];
                    const cp_pua = (cp >= 0xE000 and cp <= 0xF8FF) or (cp >= 0xF0000 and cp <= 0x10FFFD);
                    const cur_pua = (cur >= 0xE000 and cur <= 0xF8FF) or (cur >= 0xF0000 and cur <= 0x10FFFD);
                    if (cur == 0 and !cp_pua) unmapped -= 1;
                    if (cur != 0 and cur_pua and !cp_pua) unmapped -= 1;
                    if (cur == 0 or (cur_pua and !cp_pua)) fi.rev_cp.?[gid] = cp;
                }
            }
        }
    }
    const rev = fi.rev_cp orelse return 0;
    var gid: u32 = code;
    if (fi.cid_to_gid) |map| {
        const at = @as(usize, code) * 2;
        if (at + 1 >= fi.cid_to_gid_len) return 0;
        gid = (@as(u32, map[at]) << 8) | map[at + 1];
    }
    if (gid == 0 or gid >= fi.rev_count) return 0;
    return rev[gid];
}
fn codeToUtf8(doc: *Pdf, fi: *FontInfo, code: u32, out: *abi.Buf) void {
    if (toUnicodeMap(doc, fi, code, out)) return;
    if (!fi.two_byte and code < 256 and fi.has_differences and fi.differences[code] != 0) {
        _ = appendUtf8(out, fi.differences[code]);
        return;
    }
    if (fi.two_byte) {
        const unicode_cmap = indexOfCi(fi.encoding, "ucs") != null or indexOfCi(fi.encoding, "utf") != null or indexOfCi(fi.encoding, "unicode") != null;
        if (unicode_cmap and code < 0x110000 and code != 0) {
            _ = appendUtf8(out, code);
        } else {
            const cp = identityCodepoint(fi, code);
            _ = appendUtf8(out, if (cp != 0) cp else 0xFFFD);
        }
        return;
    }
    _ = appendUtf8(out, winAnsiCp(@truncate(code)));
}
fn codeWidth(fi: *FontInfo, code: u32) f64 {
    if (fi.widths) |widths| {
        const idx: i64 = @as(i64, @intCast(code)) - fi.first_char;
        if (idx >= 0 and @as(usize, @intCast(idx)) < fi.width_count) return widths[@intCast(idx)];
        if (fi.missing_width >= 0) return fi.missing_width;
    }
    if (fi.two_byte) return fi.default_width;
    if (fi.missing_width >= 0) return fi.missing_width;
    return 600;
}

const Mat = struct { a: f64, b: f64, cc: f64, d: f64, e: f64, f: f64 };
fn matIdentity() Mat {
    return .{ .a = 1, .b = 0, .cc = 0, .d = 1, .e = 0, .f = 0 };
}
fn matMul(m: Mat, n: Mat) Mat {
    return .{
        .a = m.a * n.a + m.b * n.cc,
        .b = m.a * n.b + m.b * n.d,
        .cc = m.cc * n.a + m.d * n.cc,
        .d = m.cc * n.b + m.d * n.d,
        .e = m.e * n.a + m.f * n.cc + n.e,
        .f = m.e * n.b + m.f * n.d + n.f,
    };
}
fn matPoint(m: Mat, x: f64, y: f64, out_x: *f64, out_y: *f64) void {
    out_x.* = m.a * x + m.cc * y + m.e;
    out_y.* = m.b * x + m.d * y + m.f;
}
const Color = struct { r: u8, g: u8, b: u8, a: u8 };
fn clampByte(v: f64) u8 {
    if (!(v >= 0)) return 0;
    if (v >= 1) return 255;
    return @intFromFloat(v * 255 + 0.5);
}
const Canvas = struct {
    w: c_int,
    h: c_int,
    pixels: [*]u8,
    clip: ?[*]u8,
    mask: ?[*]u8 = null,
    track_alpha: bool = false,
    blend_mode: u8 = 0,
};
fn blendChannel(mode: u8, s: u32, d: u32) u32 {
    return switch (mode) {
        1 => s * d / 255,
        2 => 255 - (255 - s) * (255 - d) / 255,
        3 => @min(s, d),
        4 => @max(s, d),
        5 => if (d < 128) 2 * s * d / 255 else 255 - 2 * (255 - s) * (255 - d) / 255,
        6 => if (s >= 255) 255 else @min(255, d * 255 / (255 - s)),
        7 => if (s == 0) 0 else 255 - @min(255, (255 - d) * 255 / s),
        8 => if (s < 128) 2 * s * d / 255 else 255 - 2 * (255 - s) * (255 - d) / 255,
        9 => blk: {
            const sf: f64 = @as(f64, @floatFromInt(s)) / 255;
            const df: f64 = @as(f64, @floatFromInt(d)) / 255;
            const r: f64 = if (sf <= 0.5) df - (1 - 2 * sf) * df * (1 - df) else df + (2 * sf - 1) * ((if (df <= 0.25) ((16 * df - 12) * df + 4) * df else @sqrt(df)) - df);
            break :blk clampByte(r);
        },
        10 => if (d >= s) d - s else s - d,
        11 => d + s - 2 * d * s / 255,
        else => s,
    };
}
fn blendLum(r: f64, g: f64, b: f64) f64 {
    return 0.3 * r + 0.59 * g + 0.11 * b;
}
fn blendClip(r: *f64, g: *f64, b: *f64) void {
    const lum = blendLum(r.*, g.*, b.*);
    const mn = @min(r.*, @min(g.*, b.*));
    const mx = @max(r.*, @max(g.*, b.*));
    if (mn < 0 and lum > mn) {
        const f = lum / (lum - mn);
        r.* = lum + (r.* - lum) * f;
        g.* = lum + (g.* - lum) * f;
        b.* = lum + (b.* - lum) * f;
    }
    if (mx > 1 and mx > lum) {
        const f = (1 - lum) / (mx - lum);
        r.* = lum + (r.* - lum) * f;
        g.* = lum + (g.* - lum) * f;
        b.* = lum + (b.* - lum) * f;
    }
}
fn blendSetLum(r: *f64, g: *f64, b: *f64, lum: f64) void {
    const d = lum - blendLum(r.*, g.*, b.*);
    r.* += d;
    g.* += d;
    b.* += d;
    blendClip(r, g, b);
}
fn blendSetSat(r: *f64, g: *f64, b: *f64, sat: f64) void {
    const mn = @min(r.*, @min(g.*, b.*));
    const mx = @max(r.*, @max(g.*, b.*));
    if (mx > mn) {
        const f = sat / (mx - mn);
        r.* = (r.* - mn) * f;
        g.* = (g.* - mn) * f;
        b.* = (b.* - mn) * f;
    } else {
        r.* = 0;
        g.* = 0;
        b.* = 0;
    }
}
fn blendRgb(mode: u8, sr: u32, sg: u32, sb: u32, dr: u32, dg: u32, db: u32, out: *[3]u32) void {
    var r: f64 = @as(f64, @floatFromInt(sr)) / 255;
    var g: f64 = @as(f64, @floatFromInt(sg)) / 255;
    var b: f64 = @as(f64, @floatFromInt(sb)) / 255;
    const d_r: f64 = @as(f64, @floatFromInt(dr)) / 255;
    const d_g: f64 = @as(f64, @floatFromInt(dg)) / 255;
    const d_b: f64 = @as(f64, @floatFromInt(db)) / 255;
    const d_sat = @max(d_r, @max(d_g, d_b)) - @min(d_r, @min(d_g, d_b));
    const s_sat = @max(r, @max(g, b)) - @min(r, @min(g, b));
    const d_lum = blendLum(d_r, d_g, d_b);
    switch (mode) {
        12 => {
            blendSetSat(&r, &g, &b, d_sat);
            blendSetLum(&r, &g, &b, d_lum);
        },
        13 => {
            r = d_r;
            g = d_g;
            b = d_b;
            blendSetSat(&r, &g, &b, s_sat);
            blendSetLum(&r, &g, &b, d_lum);
        },
        14 => blendSetLum(&r, &g, &b, d_lum),
        15 => {
            r = d_r;
            g = d_g;
            b = d_b;
            blendSetLum(&r, &g, &b, blendLum(@as(f64, @floatFromInt(sr)) / 255, @as(f64, @floatFromInt(sg)) / 255, @as(f64, @floatFromInt(sb)) / 255));
        },
        else => {},
    }
    out[0] = clampByte(r);
    out[1] = clampByte(g);
    out[2] = clampByte(b);
}
fn canvasBlend(cv: *Canvas, x: c_int, y: c_int, color: Color) void {
    if (x < 0 or y < 0 or x >= cv.w or y >= cv.h) return;
    const idx: usize = (@as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x))) * 4;
    if (cv.clip) |clip| {
        if (clip[@as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x))] == 0) return;
    }
    var a: u32 = color.a;
    if (cv.mask) |mask| {
        a = a * @as(u32, mask[@as(usize, @intCast(y)) * @as(usize, @intCast(cv.w)) + @as(usize, @intCast(x))]) / 255;
    }
    if (a == 0) return;
    if (cv.track_alpha) {
        const da: u32 = cv.pixels[idx + 3];
        const out_a: u32 = a + da * (255 - a) / 255;
        if (out_a == 0) return;
        var src_rgb = [3]u32{ color.r, color.g, color.b };
        if (cv.blend_mode != 0 and da > 0) {
            var blended: [3]u32 = undefined;
            if (cv.blend_mode >= 12) {
                blendRgb(cv.blend_mode, color.r, color.g, color.b, cv.pixels[idx], cv.pixels[idx + 1], cv.pixels[idx + 2], &blended);
            } else {
                blended[0] = blendChannel(cv.blend_mode, color.r, cv.pixels[idx]);
                blended[1] = blendChannel(cv.blend_mode, color.g, cv.pixels[idx + 1]);
                blended[2] = blendChannel(cv.blend_mode, color.b, cv.pixels[idx + 2]);
            }
            for (0..3) |ci| src_rgb[ci] = (src_rgb[ci] * (255 - da) + blended[ci] * da) / 255;
        }
        const dst_w: u32 = da * (255 - a) / 255;
        cv.pixels[idx] = @truncate((src_rgb[0] * a + @as(u32, cv.pixels[idx]) * dst_w) / out_a);
        cv.pixels[idx + 1] = @truncate((src_rgb[1] * a + @as(u32, cv.pixels[idx + 1]) * dst_w) / out_a);
        cv.pixels[idx + 2] = @truncate((src_rgb[2] * a + @as(u32, cv.pixels[idx + 2]) * dst_w) / out_a);
        cv.pixels[idx + 3] = @truncate(out_a);
    } else if (cv.blend_mode != 0) {
        var blended: [3]u32 = undefined;
        if (cv.blend_mode >= 12) {
            blendRgb(cv.blend_mode, color.r, color.g, color.b, cv.pixels[idx], cv.pixels[idx + 1], cv.pixels[idx + 2], &blended);
        } else {
            blended[0] = blendChannel(cv.blend_mode, color.r, cv.pixels[idx]);
            blended[1] = blendChannel(cv.blend_mode, color.g, cv.pixels[idx + 1]);
            blended[2] = blendChannel(cv.blend_mode, color.b, cv.pixels[idx + 2]);
        }
        const br = blended[0];
        const bg = blended[1];
        const bb = blended[2];
        cv.pixels[idx] = @truncate((br * a + @as(u32, cv.pixels[idx]) * (255 - a)) / 255);
        cv.pixels[idx + 1] = @truncate((bg * a + @as(u32, cv.pixels[idx + 1]) * (255 - a)) / 255);
        cv.pixels[idx + 2] = @truncate((bb * a + @as(u32, cv.pixels[idx + 2]) * (255 - a)) / 255);
        cv.pixels[idx + 3] = 255;
    } else if (a == 255) {
        cv.pixels[idx] = color.r;
        cv.pixels[idx + 1] = color.g;
        cv.pixels[idx + 2] = color.b;
        cv.pixels[idx + 3] = 255;
    } else {
        cv.pixels[idx] = @truncate((@as(u32, color.r) * a + @as(u32, cv.pixels[idx]) * (255 - a)) / 255);
        cv.pixels[idx + 1] = @truncate((@as(u32, color.g) * a + @as(u32, cv.pixels[idx + 1]) * (255 - a)) / 255);
        cv.pixels[idx + 2] = @truncate((@as(u32, color.b) * a + @as(u32, cv.pixels[idx + 2]) * (255 - a)) / 255);
        cv.pixels[idx + 3] = 255;
    }
}
const Pt = struct { x: f64, y: f64 };
const Path = struct {
    pts: ?[*]Pt,
    len: usize,
    cap: usize,
    starts: ?[*]usize,
    start_len: usize,
    start_cap: usize,
    closed: ?[*]bool,
};
fn pathInit() Path {
    return .{ .pts = null, .len = 0, .cap = 0, .starts = null, .start_len = 0, .start_cap = 0, .closed = null };
}
fn pathFree(p: *Path) void {
    c.free(p.pts);
    c.free(p.starts);
    c.free(p.closed);
    p.* = pathInit();
}
fn pathAdd(p: *Path, x: f64, y: f64) bool {
    if (p.len == p.cap) {
        const ncap: usize = if (p.cap == 0) 64 else p.cap * 2;
        const mem = c.realloc(p.pts, ncap * @sizeOf(Pt)) orelse return false;
        p.pts = @ptrCast(@alignCast(mem));
        p.cap = ncap;
    }
    p.pts.?[p.len] = .{ .x = x, .y = y };
    p.len += 1;
    return true;
}
fn pathMove(p: *Path, x: f64, y: f64) bool {
    if (p.start_len == p.start_cap) {
        const ncap: usize = if (p.start_cap == 0) 16 else p.start_cap * 2;
        const mem = c.realloc(p.starts, ncap * @sizeOf(usize)) orelse return false;
        p.starts = @ptrCast(@alignCast(mem));
        const mem2 = c.realloc(p.closed, ncap * @sizeOf(bool)) orelse return false;
        p.closed = @ptrCast(mem2);
        p.start_cap = ncap;
    }
    p.starts.?[p.start_len] = p.len;
    p.closed.?[p.start_len] = false;
    p.start_len += 1;
    return pathAdd(p, x, y);
}
fn pathClose(p: *Path) void {
    if (p.start_len > 0) p.closed.?[p.start_len - 1] = true;
}
fn fillPath(cv: *Canvas, p: *Path, color: Color, even_odd: bool) void {
    if (p.len < 3) return;
    var min_y: f64 = p.pts.?[0].y;
    var max_y: f64 = min_y;
    var i: usize = 1;
    while (i < p.len) : (i += 1) {
        min_y = @min(min_y, p.pts.?[i].y);
        max_y = @max(max_y, p.pts.?[i].y);
    }
    const y0: c_int = @max(@as(c_int, @intFromFloat(@floor(min_y))), 0);
    const y1: c_int = @min(@as(c_int, @intFromFloat(@ceil(max_y))), cv.h - 1);
    var y = y0;
    while (y <= y1) : (y += 1) {
        const yc = @as(f64, @floatFromInt(y)) + 0.5;
        var crossings: [512]struct { x: f64, dir: c_int } = undefined;
        var cn: usize = 0;
        var s: usize = 0;
        while (s < p.start_len) : (s += 1) {
            const start = p.starts.?[s];
            const end = if (s + 1 < p.start_len) p.starts.?[s + 1] else p.len;
            if (end - start < 2) continue;
            var j = start;
            while (j < end) : (j += 1) {
                const a = p.pts.?[j];
                const b = p.pts.?[if (j + 1 < end) j + 1 else start];
                if ((a.y <= yc and b.y > yc) or (b.y <= yc and a.y > yc)) {
                    const t = (yc - a.y) / (b.y - a.y);
                    if (cn < 512) {
                        crossings[cn] = .{ .x = a.x + t * (b.x - a.x), .dir = if (b.y > a.y) 1 else -1 };
                        cn += 1;
                    }
                }
            }
        }
        var a_i: usize = 0;
        while (a_i < cn) : (a_i += 1) {
            var b_i = a_i + 1;
            while (b_i < cn) : (b_i += 1) {
                if (crossings[b_i].x < crossings[a_i].x) {
                    const tmp = crossings[a_i];
                    crossings[a_i] = crossings[b_i];
                    crossings[b_i] = tmp;
                }
            }
        }
        var winding: c_int = 0;
        var ci: usize = 0;
        while (ci + 1 < cn) : (ci += 1) {
            winding += crossings[ci].dir;
            const inside = if (even_odd) @mod(ci, 2) == 0 else winding != 0;
            if (!inside) continue;
            const x_start: c_int = @max(@as(c_int, @intFromFloat(@ceil(crossings[ci].x - 0.5))), 0);
            const x_end: c_int = @min(@as(c_int, @intFromFloat(@floor(crossings[ci + 1].x - 0.5))), cv.w - 1);
            var x = x_start;
            while (x <= x_end) : (x += 1) canvasBlend(cv, x, y, color);
        }
    }
}
fn strokeDisc(cv: *Canvas, cx: f64, cy: f64, width: f64, color: Color) void {
    const half = @max(width / 2, 0.5);
    const min_x: c_int = @max(@as(c_int, @intFromFloat(@floor(cx - half - 1))), 0);
    const max_x: c_int = @min(@as(c_int, @intFromFloat(@ceil(cx + half + 1))), cv.w - 1);
    const min_y: c_int = @max(@as(c_int, @intFromFloat(@floor(cy - half - 1))), 0);
    const max_y: c_int = @min(@as(c_int, @intFromFloat(@ceil(cy + half + 1))), cv.h - 1);
    var y = min_y;
    while (y <= max_y) : (y += 1) {
        var x = min_x;
        while (x <= max_x) : (x += 1) {
            const px = @as(f64, @floatFromInt(x)) + 0.5 - cx;
            const py = @as(f64, @floatFromInt(y)) + 0.5 - cy;
            if (px * px + py * py <= half * half) canvasBlend(cv, x, y, color);
        }
    }
}
fn strokeSegmentCap(cv: *Canvas, x0_in: f64, y0_in: f64, x1_in: f64, y1_in: f64, width: f64, color: Color, cap: c_int) void {
    var x0 = x0_in;
    var y0 = y0_in;
    var x1 = x1_in;
    var y1 = y1_in;
    const half = @max(width / 2, 0.5);
    const ddx = x1 - x0;
    const ddy = y1 - y0;
    const dlen = @sqrt(ddx * ddx + ddy * ddy);
    if (cap == 2 and dlen > 0) {
        x0 -= ddx / dlen * half;
        y0 -= ddy / dlen * half;
        x1 += ddx / dlen * half;
        y1 += ddy / dlen * half;
    }
    const min_x: c_int = @max(@as(c_int, @intFromFloat(@floor(@min(x0, x1) - half - 1))), 0);
    const max_x: c_int = @min(@as(c_int, @intFromFloat(@ceil(@max(x0, x1) + half + 1))), cv.w - 1);
    const min_y: c_int = @max(@as(c_int, @intFromFloat(@floor(@min(y0, y1) - half - 1))), 0);
    const max_y: c_int = @min(@as(c_int, @intFromFloat(@ceil(@max(y0, y1) + half + 1))), cv.h - 1);
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len2 = dx * dx + dy * dy;
    var y = min_y;
    while (y <= max_y) : (y += 1) {
        var x = min_x;
        while (x <= max_x) : (x += 1) {
            const px = @as(f64, @floatFromInt(x)) + 0.5;
            const py = @as(f64, @floatFromInt(y)) + 0.5;
            var t: f64 = 0;
            if (len2 > 0) t = ((px - x0) * dx + (py - y0) * dy) / len2;
            if (cap != 1 and (t < 0 or t > 1)) continue;
            t = @max(0, @min(1, t));
            const cx = x0 + t * dx;
            const cy = y0 + t * dy;
            const dist = @sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
            if (dist <= half) canvasBlend(cv, x, y, color);
        }
    }
}
fn strokeJoin(cv: *Canvas, prev: Pt, vertex: Pt, next: Pt, width: f64, color: Color, join: c_int, miter_limit: f64) void {
    const half = @max(width / 2, 0.5);
    if (join == 1) {
        strokeDisc(cv, vertex.x, vertex.y, width, color);
        return;
    }
    const d1x = vertex.x - prev.x;
    const d1y = vertex.y - prev.y;
    const d2x = next.x - vertex.x;
    const d2y = next.y - vertex.y;
    const l1 = @sqrt(d1x * d1x + d1y * d1y);
    const l2 = @sqrt(d2x * d2x + d2y * d2y);
    if (l1 == 0 or l2 == 0) return;
    const n1x = -d1y / l1;
    const n1y = d1x / l1;
    const n2x = -d2y / l2;
    const n2y = d2x / l2;
    const cross = d1x * d2y - d1y * d2x;
    const side: f64 = if (cross >= 0) -1 else 1;
    const ax = vertex.x + side * n1x * half;
    const ay = vertex.y + side * n1y * half;
    const bx = vertex.x + side * n2x * half;
    const by = vertex.y + side * n2y * half;
    var poly = pathInit();
    defer pathFree(&poly);
    _ = pathMove(&poly, vertex.x, vertex.y);
    _ = pathAdd(&poly, ax, ay);
    if (join == 0) {
        const mx = side * (n1x + n2x);
        const my = side * (n1y + n2y);
        const denom = mx * side * n1x + my * side * n1y;
        if (denom > 0.0001) {
            const scale = half / denom;
            if (scale <= miter_limit * half) _ = pathAdd(&poly, vertex.x + mx * scale, vertex.y + my * scale);
        }
    }
    _ = pathAdd(&poly, bx, by);
    pathClose(&poly);
    fillPath(cv, &poly, color, false);
}
fn strokePathEx(cv: *Canvas, p: *Path, width: f64, color: Color, dash: []const f64, dash_phase: f64, cap: c_int, join: c_int, miter_limit: f64) void {
    if (color.a < 255 or cv.blend_mode != 0) {
        const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
        if (abi.allocBytes(total * 4)) |mask_pixels| {
            defer c.free(mask_pixels);
            _ = c.memset(mask_pixels, 0, total * 4);
            var mask_canvas = Canvas{ .w = cv.w, .h = cv.h, .pixels = mask_pixels, .clip = null, .track_alpha = true };
            strokePathEx(&mask_canvas, p, width, .{ .r = 255, .g = 255, .b = 255, .a = 255 }, dash, dash_phase, cap, join, miter_limit);
            var i: usize = 0;
            while (i < total) : (i += 1) {
                const ma: u32 = mask_pixels[i * 4 + 3];
                if (ma == 0) continue;
                const a: u32 = ma * @as(u32, color.a) / 255;
                if (a == 0) continue;
                const x: c_int = @intCast(i % @as(usize, @intCast(cv.w)));
                const y: c_int = @intCast(i / @as(usize, @intCast(cv.w)));
                canvasBlend(cv, x, y, .{ .r = color.r, .g = color.g, .b = color.b, .a = @truncate(a) });
            }
            return;
        }
    }
    var s: usize = 0;
    while (s < p.start_len) : (s += 1) {
        const start = p.starts.?[s];
        const end = if (s + 1 < p.start_len) p.starts.?[s + 1] else p.len;
        if (end - start == 1) {
            if (cap == 1) strokeDisc(cv, p.pts.?[start].x, p.pts.?[start].y, width, color);
            if (cap == 2) {
                var poly = pathInit();
                const half = @max(width / 2, 0.5);
                const cx = p.pts.?[start].x;
                const cy = p.pts.?[start].y;
                _ = pathMove(&poly, cx - half, cy - half);
                _ = pathAdd(&poly, cx + half, cy - half);
                _ = pathAdd(&poly, cx + half, cy + half);
                _ = pathAdd(&poly, cx - half, cy + half);
                pathClose(&poly);
                fillPath(cv, &poly, color, false);
                pathFree(&poly);
            }
            continue;
        }
        if (end - start < 2) continue;
        var dash_pos = dash_phase;
        var dash_idx: usize = 0;
        var j = start;
        const total_segments = if (p.closed.?[s]) end - start else end - start - 1;
        var seg: usize = 0;
        while (seg < total_segments) : (seg += 1) {
            const a = p.pts.?[start + seg];
            const b = p.pts.?[start + @mod(seg + 1, end - start)];
            if (dash.len == 0) {
                strokeSegmentCap(cv, a.x, a.y, b.x, b.y, width, color, cap);
            } else {
                const seg_len = @sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
                var done: f64 = 0;
                while (done < seg_len) {
                    const dash_len = dash[dash_idx % dash.len];
                    const remain = dash_len - dash_pos;
                    const take = @min(remain, seg_len - done);
                    if (dash_idx % 2 == 0 and take > 0) {
                        const t0 = done / seg_len;
                        const t1 = (done + take) / seg_len;
                        strokeSegmentCap(cv, a.x + (b.x - a.x) * t0, a.y + (b.y - a.y) * t0, a.x + (b.x - a.x) * t1, a.y + (b.y - a.y) * t1, width, color, cap);
                    }
                    done += take;
                    dash_pos += take;
                    if (dash_pos >= dash_len) {
                        dash_pos = 0;
                        dash_idx += 1;
                    }
                }
            }
            j += 1;
        }
        if (dash.len == 0 and end - start >= 2) {
            const closed = p.closed.?[s];
            const npts = end - start;
            var vi: usize = 0;
            while (vi < npts) : (vi += 1) {
                if (!closed and (vi == 0 or vi == npts - 1)) continue;
                const prev = p.pts.?[start + (vi + npts - 1) % npts];
                const vertex = p.pts.?[start + vi];
                const next = p.pts.?[start + (vi + 1) % npts];
                strokeJoin(cv, prev, vertex, next, width, color, join, miter_limit);
            }
        }
    }
}
fn strokePath(cv: *Canvas, p: *Path, width: f64, color: Color, dash: []const f64, dash_phase: f64) void {
    strokePathEx(cv, p, width, color, dash, dash_phase, 1, 1, 10);
}
const GState = struct {
    ctm: Mat,
    fill: Color,
    stroke: Color,
    line_width: f64,
    line_cap: c_int,
    line_join: c_int,
    miter_limit: f64,
    dash: [16]f64,
    dash_len: usize,
    dash_phase: f64,
    font_name: [64]u8,
    font_size: f64,
    char_space: f64,
    word_space: f64,
    h_scale: f64,
    leading: f64,
    rise: f64,
    render_mode: c_int,
    fill_alpha: u8,
    stroke_alpha: u8,
    clip: ?[*]u8,
    text_clip: ?[*]u8,
    text_clip_w: c_int,
    text_clip_h: c_int,
    fill_pattern: [64]u8,
    stroke_pattern: [64]u8,
    smask: ?[*]u8,
    blend_mode: u8,
};
fn patternName(buf: *const [64]u8) []const u8 {
    var n: usize = 0;
    while (n < 64 and buf[n] != 0) n += 1;
    return buf[0..n];
}
const TextItem = struct {
    text: abi.Buf,
    x: f64,
    y: f64,
    size: f64,
};
const RenderCtx = struct {
    doc: *Pdf,
    canvas: ?*Canvas,
    resources: []const u8,
    text_out: ?*abi.Buf,
    items_json: ?*abi.Buf,
    items_first: bool,
    page_height: f64,
    depth: usize,
    inherited_smask: ?[*]u8 = null,
    annot_mode: c_int = 0,
};
fn resourceDict(doc: *Pdf, resources: []const u8, category: []const u8) []const u8 {
    const res_dict = dictOf(doc, resources);
    if (dictValueSpan(res_dict, category)) |v| return dictOf(doc, v);
    return "";
}
fn drawGlyphFallback(cv: *Canvas, cp: u32, x: f64, y_baseline: f64, size: f64, color: Color, width: f64, h_scale: f64) void {
    drawGlyphFallbackBasis(cv, cp, x, y_baseline, size, color, width, h_scale, 1, 0, 0, -1);
}
fn drawGlyphFallbackBasis(cv: *Canvas, cp: u32, x: f64, y_baseline: f64, size: f64, color: Color, width: f64, h_scale: f64, ux: f64, uy: f64, vx: f64, vy: f64) void {
    const strokes = glyphStrokes(cp);
    const w = size * 0.6 * (if (h_scale > 0) h_scale else 100) / 100;
    const h = size;
    var rest = strokes;
    while (rest.len > 0) {
        var stroke = rest;
        if (indexOf(rest, ";")) |semi| {
            stroke = rest[0..semi];
            rest = rest[semi + 1 ..];
        } else rest = "";
        var nums: [16]f64 = undefined;
        var count: usize = 0;
        var pos: usize = 0;
        while (pos < stroke.len and count < 16) {
            const tok = readToken(stroke, &pos);
            if (tok.len == 0) break;
            nums[count] = parseNumber(tok);
            count += 1;
        }
        var i: usize = 0;
        while (i + 3 < count) : (i += 2) {
            const gx0 = nums[i] / 4 * w;
            const gy0 = nums[i + 1] / 6 * h;
            const gx1 = nums[i + 2] / 4 * w;
            const gy1 = nums[i + 3] / 6 * h;
            const x0 = x + gx0 * ux + gy0 * vx;
            const y0 = y_baseline + gx0 * uy + gy0 * vy;
            const x1 = x + gx1 * ux + gy1 * vx;
            const y1 = y_baseline + gx1 * uy + gy1 * vy;
            strokeSegmentCap(cv, x0, y0, x1, y1, if (width > 0) width else @max(size * 0.09, 1), color, 1);
        }
    }
}
fn glyphStrokes(cp_in: u32) []const u8 {
    var cp = cp_in;
    if (cp >= 'a' and cp <= 'z') cp = cp - 'a' + 'A';
    return switch (cp) {
        'A' => "0 0 2 6 4 0;1 2 3 2",
        'B' => "0 0 0 6 3 6 4 4.5 3 3 0 3;3 3 4 1.5 3 0 0 0",
        'C' => "4 5 2.5 6 1 6 0 4.5 0 1.5 1 0 2.5 0 4 1",
        'D' => "0 0 0 6 2.5 6 4 4 4 2 2.5 0 0 0",
        'E' => "4 6 0 6 0 0 4 0;0 3 3 3",
        'F' => "4 6 0 6 0 0;0 3 3 3",
        'G' => "4 5 2.5 6 1 6 0 4.5 0 1.5 1 0 3 0 4 1 4 2.5 2.5 2.5",
        'H' => "0 0 0 6;4 0 4 6;0 3 4 3",
        'I' => "2 0 2 6;0.5 6 3.5 6;0.5 0 3.5 0",
        'J' => "4 6 4 1 3 0 1 0 0 1",
        'K' => "0 0 0 6;4 6 0 2.5 4 0",
        'L' => "0 6 0 0 4 0",
        'M' => "0 0 0 6 2 3 4 6 4 0",
        'N' => "0 0 0 6 4 0 4 6",
        'O', '0' => "1 0 0 1.5 0 4.5 1 6 3 6 4 4.5 4 1.5 3 0 1 0",
        'P' => "0 0 0 6 3 6 4 4.5 3 3 0 3",
        'Q' => "1 0 0 1.5 0 4.5 1 6 3 6 4 4.5 4 1.5 3 0 1 0;2.5 1.5 4 0",
        'R' => "0 0 0 6 3 6 4 4.5 3 3 0 3;2 3 4 0",
        'S', '5' => "4 5 3 6 1 6 0 4.5 1 3.5 3 2.5 4 1.5 3 0 1 0 0 1",
        'T' => "0 6 4 6;2 6 2 0",
        'U' => "0 6 0 1.5 1 0 3 0 4 1.5 4 6",
        'V' => "0 6 2 0 4 6",
        'W' => "0 6 1 0 2 3 3 0 4 6",
        'X' => "0 0 4 6;0 6 4 0",
        'Y' => "0 6 2 3 4 6;2 3 2 0",
        'Z', '2' => "0 6 4 6 0 0 4 0",
        '1' => "1 5 2.5 6 2.5 0;1 0 4 0",
        '3' => "0.5 5.5 2 6 3.5 5 2.5 3.2 1 3.2;2.5 3.2 3.8 2 3 0.3 1 0 0.5 0.8",
        '4' => "3 0 3 6 0 2 4 2",
        '6' => "3.5 5.5 1.5 6 0.5 4 0.5 1.5 1.5 0 3 0 4 1.5 3 3 1 3 0.5 2",
        '7' => "0 6 4 6 2 0",
        '8' => "1 3.2 0.5 4.5 1.5 6 2.8 6 3.8 4.5 3 3.2 1 3.2;1 3.2 0.3 1.5 1.2 0 3 0 3.9 1.5 3 3.2",
        '9' => "0.5 0.5 2.5 0 3.5 2 3.5 4.5 2.5 6 1 6 0 4.5 1 3 3 3 3.5 4",
        '.' => "1.8 0.2 2.2 0.2",
        ',' => "2.2 0.8 1.8 0",
        '-' => "0.5 3 3.5 3",
        '_' => "0 0 4 0",
        '/' => "0.5 0 3.5 6",
        '\\' => "0.5 6 3.5 0",
        '(' => "3 6 1.5 4.5 1.5 1.5 3 0",
        ')' => "1 6 2.5 4.5 2.5 1.5 1 0",
        ':' => "2 4.5 2.1 4.5;2 1 2.1 1",
        ';' => "2 4.5 2.1 4.5;2.2 1.2 1.8 0",
        '!' => "2 6 2 1.8;2 0.5 2.1 0.5",
        '?' => "0.5 5 1.5 6 3 6 3.8 4.8 2 3.2 2 2;2 0.5 2.1 0.5",
        '\'' => "2 6 1.8 4.8",
        '"' => "1.2 6 1 4.8;2.8 6 2.6 4.8",
        '+' => "2 1 2 5;0.5 3 3.5 3",
        '=' => "0.5 4 3.5 4;0.5 2 3.5 2",
        '<' => "3.5 5.5 0.5 3 3.5 0.5",
        '>' => "0.5 5.5 3.5 3 0.5 0.5",
        '%' => "0.5 6 3.5 0;0.5 6 1.5 6 1.5 4.8 0.5 4.8 0.5 6;2.5 1.2 3.5 1.2 3.5 0 2.5 0 2.5 1.2",
        '@' => "3.5 1 2 0.3 0.5 1.2 0.5 4.5 2 6 3.8 5 3.8 2 2.8 1.5 1.8 2.2 2 3.8",
        '#' => "1.2 0 1.8 6;2.6 0 3.2 6;0.3 4 3.8 4;0.2 2 3.7 2",
        '$' => "4 5 3 6 1 6 0 4.5 1 3.5 3 2.5 4 1.5 3 0 1 0 0 1;2 6.5 2 -0.5",
        '&' => "3.8 0.5 1 3.5 0.5 5 1.8 6 3 5 1.2 2 0.8 0.8 2 0.2 3.8 1.2",
        '*' => "2 1 2 5;0.5 2 3.5 4;0.5 4 3.5 2",
        '[' => "3 6 1 6 1 0 3 0",
        ']' => "1 6 3 6 3 0 1 0",
        '{' => "3 6 1.8 6 1.8 3.8 0.8 3 1.8 2.2 1.8 0 3 0",
        '}' => "1 6 2.2 6 2.2 3.8 3.2 3 2.2 2.2 2.2 0 1 0",
        '|' => "2 0 2 6",
        '~' => "0.3 3.5 1.3 4.3 2.5 2.8 3.7 3.5",
        '^' => "0.8 4 2 5.5 3.2 4",
        '`' => "1.8 6 2.2 4.8",
        else => "0.5 0.5 3.5 0.5 3.5 5.5 0.5 5.5 0.5 0.5",
    };
}
const Operand = struct {
    kind: u8,
    num: f64,
    str: abi.Buf,
    name: []const u8,
    array_start: usize,
};
fn freeOperands(ops: [*]Operand, n: usize) void {
    var i: usize = 0;
    while (i < n) : (i += 1) if_buf_free(&ops[i].str);
}
fn interpretContent(ctx: *RenderCtx, content: []const u8, resources: []const u8, initial_ctm: Mat) void {
    if (ctx.depth > 12) return;
    ctx.depth += 1;
    defer ctx.depth -= 1;
    var gs = GState{
        .ctm = initial_ctm,
        .fill = .{ .r = 0, .g = 0, .b = 0, .a = 255 },
        .stroke = .{ .r = 0, .g = 0, .b = 0, .a = 255 },
        .line_width = 1,
        .line_cap = 0,
        .line_join = 0,
        .miter_limit = 10,
        .dash = @splat(0),
        .dash_len = 0,
        .dash_phase = 0,
        .font_name = @splat(0),
        .font_size = 12,
        .char_space = 0,
        .word_space = 0,
        .h_scale = 100,
        .leading = 0,
        .rise = 0,
        .render_mode = 0,
        .fill_alpha = 255,
        .stroke_alpha = 255,
        .clip = null,
        .text_clip = null,
        .text_clip_w = 0,
        .text_clip_h = 0,
        .fill_pattern = @splat(0),
        .stroke_pattern = @splat(0),
        .smask = ctx.inherited_smask,
        .blend_mode = 0,
    };
    var stack: [64]GState = undefined;
    var stack_len: usize = 0;
    var path = pathInit();
    defer pathFree(&path);
    var text_mat = matIdentity();
    var line_mat = matIdentity();
    var cur_font: ?FontInfo = null;
    defer if (cur_font) |*f| freeFontInfo(f);
    var ops: [256]Operand = undefined;
    var op_len: usize = 0;
    var i: usize = 0;
    while (i < ops.len) : (i += 1) {
        ops[i] = .{ .kind = 0, .num = 0, .str = undefined, .name = "", .array_start = 0 };
        if_buf_init(&ops[i].str);
    }
    defer freeOperands(&ops, ops.len);
    var pos: usize = 0;
    var in_array_depth: usize = 0;
    var array_ops: [1024]Operand = undefined;
    var array_len: usize = 0;
    i = 0;
    while (i < array_ops.len) : (i += 1) {
        array_ops[i] = .{ .kind = 0, .num = 0, .str = undefined, .name = "", .array_start = 0 };
        if_buf_init(&array_ops[i].str);
    }
    defer freeOperands(&array_ops, array_ops.len);
    while (pos < content.len) {
        skipWs(content, &pos);
        if (pos >= content.len) break;
        const ch = content[pos];
        if (ch == '(' or (ch == '<' and !(pos + 1 < content.len and content[pos + 1] == '<'))) {
            var buf: abi.Buf = undefined;
            if_buf_init(&buf);
            _ = readPdfString(content, &pos, &buf);
            pushOperand(&ops, &op_len, &array_ops, &array_len, in_array_depth, .{ .kind = 's', .num = 0, .str = buf, .name = "", .array_start = 0 });
            continue;
        }
        if (ch == '[') {
            pos += 1;
            if (in_array_depth == 0) array_len = 0;
            in_array_depth += 1;
            continue;
        }
        if (ch == ']') {
            pos += 1;
            if (in_array_depth > 0) in_array_depth -= 1;
            if (in_array_depth == 0 and op_len < ops.len) {
                ops[op_len] = .{ .kind = 'a', .num = @floatFromInt(array_len), .str = ops[op_len].str, .name = "", .array_start = 0 };
                op_len += 1;
            }
            continue;
        }
        if (ch == '<' and pos + 1 < content.len and content[pos + 1] == '<') {
            const end = valueEnd(content, pos);
            var buf: abi.Buf = undefined;
            if_buf_init(&buf);
            _ = bufStr(&buf, content[pos..end]);
            pushOperand(&ops, &op_len, &array_ops, &array_len, in_array_depth, .{ .kind = 'd', .num = 0, .str = buf, .name = "", .array_start = 0 });
            pos = end;
            continue;
        }
        const tok = readToken(content, &pos);
        if (tok.len == 0) break;
        if (tok.len > 0 and tok[0] == '/') {
            var buf: abi.Buf = undefined;
            if_buf_init(&buf);
            pushOperand(&ops, &op_len, &array_ops, &array_len, in_array_depth, .{ .kind = 'n', .num = 0, .str = buf, .name = tok[1..], .array_start = 0 });
            continue;
        }
        if ((tok[0] >= '0' and tok[0] <= '9') or tok[0] == '-' or tok[0] == '+' or tok[0] == '.') {
            var buf: abi.Buf = undefined;
            if_buf_init(&buf);
            pushOperand(&ops, &op_len, &array_ops, &array_len, in_array_depth, .{ .kind = 'f', .num = parseNumber(tok), .str = buf, .name = "", .array_start = 0 });
            continue;
        }
        if (eq(tok, "true") or eq(tok, "false") or eq(tok, "null")) {
            var buf: abi.Buf = undefined;
            if_buf_init(&buf);
            pushOperand(&ops, &op_len, &array_ops, &array_len, in_array_depth, .{ .kind = 'b', .num = if (eq(tok, "true")) 1 else 0, .str = buf, .name = "", .array_start = 0 });
            continue;
        }
        const op = tok;
        const nums = struct {
            fn get(o: [*]Operand, n: usize, idx_from_end: usize) f64 {
                if (idx_from_end >= n) return 0;
                return o[n - 1 - idx_from_end].num;
            }
        };
        if (eq(op, "q")) {
            if (stack_len < stack.len) {
                stack[stack_len] = gs;
                stack_len += 1;
            }
        } else if (eq(op, "Q")) {
            if (stack_len > 0) {
                stack_len -= 1;
                const saved_clip = gs.clip;
                const saved_text_clip = gs.text_clip;
                const saved_text_clip_w = gs.text_clip_w;
                const saved_text_clip_h = gs.text_clip_h;
                const saved_smask = gs.smask;
                gs = stack[stack_len];
                if (saved_clip != gs.clip) c.free(saved_clip);
                gs.text_clip = saved_text_clip;
                gs.text_clip_w = saved_text_clip_w;
                gs.text_clip_h = saved_text_clip_h;
                if (saved_smask != gs.smask and saved_smask != ctx.inherited_smask) c.free(saved_smask);
            }
        } else if (eq(op, "cm")) {
            const m = Mat{ .a = nums.get(&ops, op_len, 5), .b = nums.get(&ops, op_len, 4), .cc = nums.get(&ops, op_len, 3), .d = nums.get(&ops, op_len, 2), .e = nums.get(&ops, op_len, 1), .f = nums.get(&ops, op_len, 0) };
            gs.ctm = matMul(m, gs.ctm);
        } else if (eq(op, "w")) {
            gs.line_width = nums.get(&ops, op_len, 0);
        } else if (eq(op, "J")) {
            const v: c_int = @intFromFloat(nums.get(&ops, op_len, 0));
            if (v >= 0 and v <= 2) gs.line_cap = v;
        } else if (eq(op, "j")) {
            const v: c_int = @intFromFloat(nums.get(&ops, op_len, 0));
            if (v >= 0 and v <= 2) gs.line_join = v;
        } else if (eq(op, "M")) {
            const v = nums.get(&ops, op_len, 0);
            if (v >= 1) gs.miter_limit = v;
        } else if (eq(op, "d")) {
            gs.dash_len = 0;
            if (op_len >= 1 and ops[op_len - 2].kind == 'a') {
                var j: usize = 0;
                while (j < array_len and j < 16) : (j += 1) {
                    gs.dash[j] = array_ops[j].num;
                    gs.dash_len += 1;
                }
            }
            gs.dash_phase = nums.get(&ops, op_len, 0);
        } else if (eq(op, "gs")) {
            if (op_len >= 1 and ops[op_len - 1].kind == 'n') {
                const ext_dict = resourceDict(ctx.doc, resources, "ExtGState");
                if (dictValueSpan(ext_dict, ops[op_len - 1].name)) |gv| {
                    const gdict = dictOf(ctx.doc, gv);
                    if (dictValueSpan(gdict, "ca")) |v| gs.fill_alpha = clampByte(parseNumber(trim(resolve(ctx.doc, v))));
                    if (dictValueSpan(gdict, "CA")) |v| gs.stroke_alpha = clampByte(parseNumber(trim(resolve(ctx.doc, v))));
                    if (dictValueSpan(gdict, "LW")) |v| gs.line_width = parseNumber(trim(resolve(ctx.doc, v)));
                    if (dictValueSpan(gdict, "LC")) |v| {
                        const cap_v: c_int = @intCast(parseInt(trim(resolve(ctx.doc, v))));
                        if (cap_v >= 0 and cap_v <= 2) gs.line_cap = cap_v;
                    }
                    if (dictValueSpan(gdict, "LJ")) |v| {
                        const join_v: c_int = @intCast(parseInt(trim(resolve(ctx.doc, v))));
                        if (join_v >= 0 and join_v <= 2) gs.line_join = join_v;
                    }
                    if (dictValueSpan(gdict, "ML")) |v| {
                        const ml_v = parseNumber(trim(resolve(ctx.doc, v)));
                        if (ml_v >= 1) gs.miter_limit = ml_v;
                    }
                    if (dictValueSpan(gdict, "D")) |v| {
                        const dv = trim(resolve(ctx.doc, v));
                        gs.dash_len = 0;
                        gs.dash_phase = 0;
                        var di: usize = 0;
                        var depth: usize = 0;
                        var num_start: ?usize = null;
                        var seen_close = false;
                        while (di <= dv.len) : (di += 1) {
                            const dch: u8 = if (di < dv.len) dv[di] else ' ';
                            if (dch == '[') depth += 1;
                            if (dch == ']') {
                                depth -|= 1;
                                if (depth == 1) seen_close = true;
                            }
                            const is_num = (dch >= '0' and dch <= '9') or dch == '-' or dch == '+' or dch == '.';
                            if (is_num and num_start == null) num_start = di;
                            if (!is_num and num_start != null) {
                                const val = parseNumber(dv[num_start.?..di]);
                                if (!seen_close) {
                                    if (gs.dash_len < 16) {
                                        gs.dash[gs.dash_len] = val;
                                        gs.dash_len += 1;
                                    }
                                } else {
                                    gs.dash_phase = val;
                                }
                                num_start = null;
                            }
                        }
                    }
                    if (dictValueSpan(gdict, "Font")) |v| {
                        const fv = trim(resolve(ctx.doc, v));
                        var fi: usize = 0;
                        while (fi < fv.len and fv[fi] != '/') fi += 1;
                        if (fi < fv.len) {
                            const fname = nameOf(fv[fi..]);
                            if (fname.len > 0) {
                                _ = c.memset(&gs.font_name, 0, 64);
                                _ = c.memcpy(&gs.font_name, fname.ptr, @min(fname.len, 63));
                                var fj = fi + 1 + fname.len;
                                while (fj < fv.len and !(fv[fj] >= '0' and fv[fj] <= '9') and fv[fj] != '.' and fv[fj] != '-') fj += 1;
                                if (fj < fv.len) {
                                    const fsize = parseNumber(fv[fj..]);
                                    if (fsize > 0) gs.font_size = fsize;
                                }
                            }
                        }
                    }
                    if (dictValueSpan(gdict, "BM")) |v| {
                        const bmv = trim(resolve(ctx.doc, v));
                        var bmi: usize = 0;
                        while (bmi < bmv.len and bmv[bmi] != '/') bmi += 1;
                        const bm = if (bmi < bmv.len) nameOf(bmv[bmi..]) else "";
                        gs.blend_mode = if (eq(bm, "Multiply")) 1 else if (eq(bm, "Screen")) 2 else if (eq(bm, "Darken")) 3 else if (eq(bm, "Lighten")) 4 else if (eq(bm, "Overlay")) 5 else if (eq(bm, "ColorDodge")) 6 else if (eq(bm, "ColorBurn")) 7 else if (eq(bm, "HardLight")) 8 else if (eq(bm, "SoftLight")) 9 else if (eq(bm, "Difference")) 10 else if (eq(bm, "Exclusion")) 11 else if (eq(bm, "Hue")) 12 else if (eq(bm, "Saturation")) 13 else if (eq(bm, "Color")) 14 else if (eq(bm, "Luminosity")) 15 else 0;
                    }
                    if (dictValueSpan(gdict, "SMask")) |v| {
                        const old_smask = gs.smask;
                        const resolved = trim(resolve(ctx.doc, v));
                        if (eq(nameOf(resolved), "None") or eq(resolved, "null")) {
                            gs.smask = null;
                        } else {
                            gs.smask = computeSMask(ctx, &gs, v) orelse gs.smask;
                        }
                        if (old_smask != gs.smask and old_smask != ctx.inherited_smask) c.free(old_smask);
                    }
                }
            }
        } else if (eq(op, "ri") or eq(op, "i")) {
        } else if (eq(op, "m")) {
            var x: f64 = 0;
            var y: f64 = 0;
            matPoint(gs.ctm, nums.get(&ops, op_len, 1), nums.get(&ops, op_len, 0), &x, &y);
            _ = pathMove(&path, x, y);
        } else if (eq(op, "l")) {
            var x: f64 = 0;
            var y: f64 = 0;
            matPoint(gs.ctm, nums.get(&ops, op_len, 1), nums.get(&ops, op_len, 0), &x, &y);
            _ = pathAdd(&path, x, y);
        } else if (eq(op, "c") or eq(op, "v") or eq(op, "y")) {
            const npts: usize = if (eq(op, "c")) 3 else 2;
            var ctrl: [3]Pt = undefined;
            var ci: usize = 0;
            while (ci < npts) : (ci += 1) {
                const px = nums.get(&ops, op_len, (npts - ci) * 2 - 1);
                const py = nums.get(&ops, op_len, (npts - ci) * 2 - 2);
                matPoint(gs.ctm, px, py, &ctrl[ci].x, &ctrl[ci].y);
            }
            const start_pt = if (path.len > 0) path.pts.?[path.len - 1] else ctrl[0];
            const p1 = if (eq(op, "v")) start_pt else ctrl[0];
            const p2 = if (eq(op, "y")) ctrl[1] else if (eq(op, "v")) ctrl[0] else ctrl[1];
            const p3 = ctrl[npts - 1];
            var step: usize = 1;
            while (step <= 24) : (step += 1) {
                const t = @as(f64, @floatFromInt(step)) / 24;
                const mt = 1 - t;
                const x = mt * mt * mt * start_pt.x + 3 * mt * mt * t * p1.x + 3 * mt * t * t * p2.x + t * t * t * p3.x;
                const y = mt * mt * mt * start_pt.y + 3 * mt * mt * t * p1.y + 3 * mt * t * t * p2.y + t * t * t * p3.y;
                _ = pathAdd(&path, x, y);
            }
        } else if (eq(op, "h")) {
            pathClose(&path);
        } else if (eq(op, "re")) {
            const rx = nums.get(&ops, op_len, 3);
            const ry = nums.get(&ops, op_len, 2);
            const rw = nums.get(&ops, op_len, 1);
            const rh = nums.get(&ops, op_len, 0);
            var x0: f64 = 0;
            var y0: f64 = 0;
            var x1: f64 = 0;
            var y1: f64 = 0;
            var x2: f64 = 0;
            var y2: f64 = 0;
            var x3: f64 = 0;
            var y3: f64 = 0;
            matPoint(gs.ctm, rx, ry, &x0, &y0);
            matPoint(gs.ctm, rx + rw, ry, &x1, &y1);
            matPoint(gs.ctm, rx + rw, ry + rh, &x2, &y2);
            matPoint(gs.ctm, rx, ry + rh, &x3, &y3);
            _ = pathMove(&path, x0, y0);
            _ = pathAdd(&path, x1, y1);
            _ = pathAdd(&path, x2, y2);
            _ = pathAdd(&path, x3, y3);
            pathClose(&path);
        } else if (eq(op, "S") or eq(op, "s") or eq(op, "f") or eq(op, "F") or eq(op, "f*") or eq(op, "B") or eq(op, "B*") or eq(op, "b") or eq(op, "b*") or eq(op, "n")) {
            if (eq(op, "s") or eq(op, "b") or eq(op, "b*")) pathClose(&path);
            if (ctx.canvas) |cv| {
                cv.clip = gs.clip;
                cv.mask = gs.smask;
                cv.blend_mode = gs.blend_mode;
                const scale = @sqrt(@abs(gs.ctm.a * gs.ctm.d - gs.ctm.b * gs.ctm.cc));
                if (eq(op, "f") or eq(op, "F") or eq(op, "f*") or eq(op, "B") or eq(op, "B*") or eq(op, "b") or eq(op, "b*")) {
                    const pat_name = patternName(&gs.fill_pattern);
                    if (pat_name.len > 0) {
                        fillPathPattern(ctx, &gs, resources, cv, &path, pat_name, eq(op, "f*") or eq(op, "B*") or eq(op, "b*"));
                    } else {
                        var col = gs.fill;
                        col.a = gs.fill_alpha;
                        fillPath(cv, &path, col, eq(op, "f*") or eq(op, "B*") or eq(op, "b*"));
                    }
                }
                if (eq(op, "S") or eq(op, "s") or eq(op, "B") or eq(op, "B*") or eq(op, "b") or eq(op, "b*")) {
                    var dash_scaled: [16]f64 = undefined;
                    var di: usize = 0;
                    while (di < gs.dash_len) : (di += 1) dash_scaled[di] = gs.dash[di] * scale;
                    const pat_name = patternName(&gs.stroke_pattern);
                    if (pat_name.len > 0) {
                        strokePathPattern(ctx, &gs, resources, cv, &path, pat_name, gs.line_width * scale, dash_scaled[0..gs.dash_len], gs.dash_phase * scale);
                    } else {
                        var col = gs.stroke;
                        col.a = gs.stroke_alpha;
                        strokePathEx(cv, &path, gs.line_width * scale, col, dash_scaled[0..gs.dash_len], gs.dash_phase * scale, gs.line_cap, gs.line_join, gs.miter_limit);
                    }
                }
            }
            pathFree(&path);
        } else if (eq(op, "W") or eq(op, "W*")) {
            if (ctx.canvas) |cv| {
                const clip = abi.allocBytes(@as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h))) orelse null;
                if (clip) |clip_ptr| {
                    _ = c.memset(clip_ptr, 0, @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h)));
                    const tmp_pixels = abi.allocBytes(@as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h)) * 4);
                    if (tmp_pixels) |tp| {
                        _ = c.memset(tp, 0, @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h)) * 4);
                        var tmp = Canvas{ .w = cv.w, .h = cv.h, .pixels = tp, .clip = gs.clip };
                        fillPath(&tmp, &path, .{ .r = 255, .g = 255, .b = 255, .a = 255 }, eq(op, "W*"));
                        var pi: usize = 0;
                        const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
                        while (pi < total) : (pi += 1) {
                            if (tp[pi * 4 + 3] > 0) clip_ptr[pi] = 1;
                        }
                        c.free(tp);
                    }
                    c.free(gs.clip);
                    gs.clip = clip_ptr;
                }
            }
        } else if (eq(op, "g")) {
            const v = clampByte(nums.get(&ops, op_len, 0));
            gs.fill = .{ .r = v, .g = v, .b = v, .a = 255 };
            _ = c.memset(&gs.fill_pattern, 0, 64);
        } else if (eq(op, "G")) {
            const v = clampByte(nums.get(&ops, op_len, 0));
            gs.stroke = .{ .r = v, .g = v, .b = v, .a = 255 };
            _ = c.memset(&gs.stroke_pattern, 0, 64);
        } else if (eq(op, "rg")) {
            gs.fill = .{ .r = clampByte(nums.get(&ops, op_len, 2)), .g = clampByte(nums.get(&ops, op_len, 1)), .b = clampByte(nums.get(&ops, op_len, 0)), .a = 255 };
            _ = c.memset(&gs.fill_pattern, 0, 64);
        } else if (eq(op, "RG")) {
            gs.stroke = .{ .r = clampByte(nums.get(&ops, op_len, 2)), .g = clampByte(nums.get(&ops, op_len, 1)), .b = clampByte(nums.get(&ops, op_len, 0)), .a = 255 };
            _ = c.memset(&gs.stroke_pattern, 0, 64);
        } else if (eq(op, "k")) {
            gs.fill = cmyk(nums.get(&ops, op_len, 3), nums.get(&ops, op_len, 2), nums.get(&ops, op_len, 1), nums.get(&ops, op_len, 0));
            _ = c.memset(&gs.fill_pattern, 0, 64);
        } else if (eq(op, "K")) {
            gs.stroke = cmyk(nums.get(&ops, op_len, 3), nums.get(&ops, op_len, 2), nums.get(&ops, op_len, 1), nums.get(&ops, op_len, 0));
            _ = c.memset(&gs.stroke_pattern, 0, 64);
        } else if (eq(op, "cs") or eq(op, "CS") or eq(op, "sc") or eq(op, "SC") or eq(op, "scn") or eq(op, "SCN")) {
            const is_stroke = eq(op, "CS") or eq(op, "SC") or eq(op, "SCN");
            if (eq(op, "sc") or eq(op, "SC") or eq(op, "scn") or eq(op, "SCN")) {
                var pat_name: []const u8 = "";
                var name_idx: usize = op_len;
                if (op_len >= 1 and ops[op_len - 1].kind == 'n') {
                    pat_name = ops[op_len - 1].name;
                    name_idx = op_len - 1;
                }
                if (is_stroke) {
                    _ = c.memset(&gs.stroke_pattern, 0, 64);
                    if (pat_name.len > 0) _ = c.memcpy(&gs.stroke_pattern, pat_name.ptr, @min(pat_name.len, 63));
                } else {
                    _ = c.memset(&gs.fill_pattern, 0, 64);
                    if (pat_name.len > 0) _ = c.memcpy(&gs.fill_pattern, pat_name.ptr, @min(pat_name.len, 63));
                }
                var count: usize = 0;
                var j = name_idx;
                while (j > 0 and ops[j - 1].kind == 'f') {
                    count += 1;
                    j -= 1;
                }
                if (count > 0) {
                    const col = if (count >= 4)
                        cmyk(nums.get(&ops, name_idx, 3), nums.get(&ops, name_idx, 2), nums.get(&ops, name_idx, 1), nums.get(&ops, name_idx, 0))
                    else if (count == 3)
                        Color{ .r = clampByte(nums.get(&ops, name_idx, 2)), .g = clampByte(nums.get(&ops, name_idx, 1)), .b = clampByte(nums.get(&ops, name_idx, 0)), .a = 255 }
                    else if (count == 1) blk: {
                        const v = clampByte(nums.get(&ops, name_idx, 0));
                        break :blk Color{ .r = v, .g = v, .b = v, .a = 255 };
                    } else Color{ .r = 0, .g = 0, .b = 0, .a = 255 };
                    if (is_stroke) gs.stroke = col else gs.fill = col;
                }
            }
        } else if (eq(op, "BT")) {
            text_mat = matIdentity();
            line_mat = matIdentity();
        } else if (eq(op, "ET")) {
            if (gs.text_clip) |tc| {
                if (ctx.canvas) |cv| {
                    if (gs.text_clip_w == cv.w and gs.text_clip_h == cv.h) {
                        if (gs.clip) |clip_ptr| {
                            const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
                            var pi: usize = 0;
                            while (pi < total) : (pi += 1) {
                                if (tc[pi] == 0) clip_ptr[pi] = 0;
                            }
                            c.free(tc);
                        } else {
                            gs.clip = tc;
                        }
                    } else {
                        c.free(tc);
                    }
                } else {
                    c.free(tc);
                }
                gs.text_clip = null;
                gs.text_clip_w = 0;
                gs.text_clip_h = 0;
            }
            if (ctx.text_out) |t| _ = if_buf_append_char(t, '\n');
        } else if (eq(op, "Tf")) {
            if (op_len >= 2 and ops[op_len - 2].kind == 'n') {
                const name = ops[op_len - 2].name;
                _ = c.memset(&gs.font_name, 0, 64);
                _ = c.memcpy(&gs.font_name, name.ptr, @min(name.len, 63));
                gs.font_size = nums.get(&ops, op_len, 0);
                if (cur_font) |*f| freeFontInfo(f);
                cur_font = null;
                const font_dict = resourceDict(ctx.doc, resources, "Font");
                if (dictValueSpan(font_dict, name)) |fv| {
                    cur_font = loadFontInfo(ctx.doc, fv);
                }
            }
        } else if (eq(op, "Td") or eq(op, "TD")) {
            const tx = nums.get(&ops, op_len, 1);
            const ty = nums.get(&ops, op_len, 0);
            if (eq(op, "TD")) gs.leading = -ty;
            const move = Mat{ .a = 1, .b = 0, .cc = 0, .d = 1, .e = tx, .f = ty };
            line_mat = matMul(move, line_mat);
            text_mat = line_mat;
            if (ctx.text_out) |t| {
                if (ty != 0) _ = if_buf_append_char(t, '\n');
            }
        } else if (eq(op, "Tm")) {
            const m = Mat{ .a = nums.get(&ops, op_len, 5), .b = nums.get(&ops, op_len, 4), .cc = nums.get(&ops, op_len, 3), .d = nums.get(&ops, op_len, 2), .e = nums.get(&ops, op_len, 1), .f = nums.get(&ops, op_len, 0) };
            text_mat = m;
            line_mat = m;
        } else if (eq(op, "T*")) {
            const move = Mat{ .a = 1, .b = 0, .cc = 0, .d = 1, .e = 0, .f = -gs.leading };
            line_mat = matMul(move, line_mat);
            text_mat = line_mat;
            if (ctx.text_out) |t| _ = if_buf_append_char(t, '\n');
        } else if (eq(op, "Tc")) {
            gs.char_space = nums.get(&ops, op_len, 0);
        } else if (eq(op, "Tw")) {
            gs.word_space = nums.get(&ops, op_len, 0);
        } else if (eq(op, "Tz")) {
            gs.h_scale = nums.get(&ops, op_len, 0);
        } else if (eq(op, "TL")) {
            gs.leading = nums.get(&ops, op_len, 0);
        } else if (eq(op, "Tr")) {
            gs.render_mode = @intFromFloat(nums.get(&ops, op_len, 0));
        } else if (eq(op, "Ts")) {
            gs.rise = nums.get(&ops, op_len, 0);
        } else if (eq(op, "Tj") or eq(op, "'") or eq(op, "\"")) {
            if (eq(op, "\"")) {
                gs.word_space = nums.get(&ops, op_len, 2);
                gs.char_space = nums.get(&ops, op_len, 1);
            }
            if (eq(op, "'") or eq(op, "\"")) {
                const move = Mat{ .a = 1, .b = 0, .cc = 0, .d = 1, .e = 0, .f = -gs.leading };
                line_mat = matMul(move, line_mat);
                text_mat = line_mat;
                if (ctx.text_out) |t| _ = if_buf_append_char(t, '\n');
            }
            if (op_len >= 1 and ops[op_len - 1].kind == 's') {
                const s: []const u8 = if (ops[op_len - 1].str.data) |d| d[0..ops[op_len - 1].str.len] else "";
                showText(ctx, &gs, resources, &cur_font, &text_mat, s, 0);
            }
        } else if (eq(op, "TJ")) {
            var j: usize = 0;
            while (j < array_len) : (j += 1) {
                if (array_ops[j].kind == 's') {
                    const s: []const u8 = if (array_ops[j].str.data) |d| d[0..array_ops[j].str.len] else "";
                    showText(ctx, &gs, resources, &cur_font, &text_mat, s, 0);
                } else if (array_ops[j].kind == 'f') {
                    const adj = -array_ops[j].num / 1000 * gs.font_size * gs.h_scale / 100;
                    text_mat.e += adj * text_mat.a;
                    text_mat.f += adj * text_mat.b;
                    if (array_ops[j].num < -180) {
                        if (ctx.text_out) |t| _ = if_buf_append_char(t, ' ');
                    }
                }
            }
        } else if (eq(op, "Do")) {
            if (op_len >= 1 and ops[op_len - 1].kind == 'n') {
                doXObject(ctx, &gs, resources, ops[op_len - 1].name);
            }
        } else if (eq(op, "BI")) {
            pos = skipInlineImage(ctx, &gs, content, pos);
        } else if (eq(op, "sh")) {
            if (op_len >= 1 and ops[op_len - 1].kind == 'n') {
                paintShading(ctx, &gs, resources, ops[op_len - 1].name);
            }
        }
        var oi: usize = 0;
        while (oi < op_len) : (oi += 1) {
            if_buf_free(&ops[oi].str);
            if_buf_init(&ops[oi].str);
        }
        op_len = 0;
        if (array_len > 0 and !eq(op, "TJ") and !eq(op, "d")) {
            var ai: usize = 0;
            while (ai < array_len) : (ai += 1) {
                if_buf_free(&array_ops[ai].str);
                if_buf_init(&array_ops[ai].str);
            }
            array_len = 0;
        } else if (eq(op, "TJ") or eq(op, "d")) {
            var ai: usize = 0;
            while (ai < array_len) : (ai += 1) {
                if_buf_free(&array_ops[ai].str);
                if_buf_init(&array_ops[ai].str);
            }
            array_len = 0;
        }
    }
    c.free(gs.clip);
    c.free(gs.text_clip);
    if (gs.smask != ctx.inherited_smask) c.free(gs.smask);
    var si: usize = 0;
    while (si < stack_len) : (si += 1) {
        if (stack[si].clip != gs.clip) c.free(stack[si].clip);

        if (stack[si].smask != gs.smask and stack[si].smask != ctx.inherited_smask) c.free(stack[si].smask);
    }
}
fn pushOperand(ops: [*]Operand, op_len: *usize, array_ops: [*]Operand, array_len: *usize, in_array: usize, operand: Operand) void {
    if (in_array > 0) {
        if (array_len.* < 1024) {
            if_buf_free(&array_ops[array_len.*].str);
            array_ops[array_len.*] = operand;
            array_len.* += 1;
        } else {
            var tmp = operand;
            if_buf_free(&tmp.str);
        }
    } else {
        if (op_len.* < 256) {
            if_buf_free(&ops[op_len.*].str);
            ops[op_len.*] = operand;
            op_len.* += 1;
        } else {
            var tmp = operand;
            if_buf_free(&tmp.str);
        }
    }
}
fn cmyk(cc: f64, m: f64, y: f64, k: f64) Color {
    return .{
        .r = clampByte((1 - cc) * (1 - k)),
        .g = clampByte((1 - m) * (1 - k)),
        .b = clampByte((1 - y) * (1 - k)),
        .a = 255,
    };
}
fn strokeGlyphOutline(cv: *Canvas, font: *Font, gid: u32, render_mat: Mat, width: f64, color: Color, dash: []const f64, dash_phase: f64) bool {
    var info: FontFaceInfo = undefined;
    _ = c.memset(&info, 0, @sizeOf(FontFaceInfo));
    if (if_font_info(font, &info) != abi.OK or info.units_per_em <= 0) return false;
    var npts: usize = 0;
    var ncontours: usize = 0;
    if (if_font_glyph_outline(font, gid, null, null, null, 0, 0, &npts, &ncontours) != abi.OK) return false;
    if (npts < 2 or ncontours == 0 or npts > 65536 or ncontours > 4096) return false;
    const pts = abi.allocBytes(npts * 8) orelse return false;
    defer c.free(pts);
    const on = abi.allocBytes(npts) orelse return false;
    defer c.free(on);
    const ends = abi.allocBytes(ncontours * 4) orelse return false;
    defer c.free(ends);
    const xy: [*]f32 = @ptrCast(@alignCast(pts));
    const end_idx: [*]u32 = @ptrCast(@alignCast(ends));
    var got_pts: usize = 0;
    var got_contours: usize = 0;
    if (if_font_glyph_outline(font, gid, xy, on, end_idx, npts, ncontours, &got_pts, &got_contours) != abi.OK) return false;
    if (got_pts != npts or got_contours != ncontours) return false;
    const upem: f64 = @floatFromInt(info.units_per_em);
    var path = pathInit();
    defer pathFree(&path);
    var start: usize = 0;
    var ci: usize = 0;
    while (ci < ncontours) : (ci += 1) {
        const end: usize = end_idx[ci];
        if (end < start or end >= npts) return false;
        const n = end - start + 1;
        if (n >= 2) {
            var first_on: ?usize = null;
            var i: usize = 0;
            while (i < n) : (i += 1) {
                if (on[start + i] != 0) {
                    first_on = i;
                    break;
                }
            }
            if (first_on) |fo| {
                const dev = struct {
                    fn pt(mat: Mat, xyv: [*]f32, idx: usize, up: f64) Pt {
                        var dx: f64 = 0;
                        var dy: f64 = 0;
                        matPoint(mat, @as(f64, xyv[idx * 2]) / up, @as(f64, xyv[idx * 2 + 1]) / up, &dx, &dy);
                        return .{ .x = dx, .y = dy };
                    }
                }.pt;
                var cur = dev(render_mat, xy, start + fo, upem);
                _ = pathMove(&path, cur.x, cur.y);
                var step: usize = 1;
                while (step <= n) : (step += 1) {
                    const idx = start + (fo + step) % n;
                    if (on[idx] != 0) {
                        cur = dev(render_mat, xy, idx, upem);
                        _ = pathAdd(&path, cur.x, cur.y);
                    } else {
                        const next_idx = start + (fo + step + 1) % n;
                        const ctrl = dev(render_mat, xy, idx, upem);
                        var end_pt: Pt = undefined;
                        if (on[next_idx] != 0) {
                            end_pt = dev(render_mat, xy, next_idx, upem);
                            step += 1;
                        } else {
                            const np = dev(render_mat, xy, next_idx, upem);
                            end_pt = .{ .x = (ctrl.x + np.x) / 2, .y = (ctrl.y + np.y) / 2 };
                        }
                        const approx = @abs(ctrl.x - cur.x) + @abs(ctrl.y - cur.y) + @abs(end_pt.x - ctrl.x) + @abs(end_pt.y - ctrl.y);
                        var segs: usize = @intFromFloat(@ceil(approx / 4));
                        if (segs < 2) segs = 2;
                        if (segs > 32) segs = 32;
                        var si: usize = 1;
                        while (si <= segs) : (si += 1) {
                            const t = @as(f64, @floatFromInt(si)) / @as(f64, @floatFromInt(segs));
                            const u = 1 - t;
                            _ = pathAdd(&path, u * u * cur.x + 2 * u * t * ctrl.x + t * t * end_pt.x, u * u * cur.y + 2 * u * t * ctrl.y + t * t * end_pt.y);
                        }
                        cur = end_pt;
                    }
                }
                pathClose(&path);
            }
        }
        start = end + 1;
    }
    if (path.len < 2) return false;
    strokePath(cv, &path, width, color, dash, dash_phase);
    return true;
}
fn showText(ctx: *RenderCtx, gs: *GState, resources: []const u8, cur_font: *?FontInfo, text_mat: *Mat, bytes: []const u8, extra_advance: f64) void {
    _ = extra_advance;
    if (gs.render_mode >= 4 and gs.render_mode <= 7) {
        if (ctx.canvas) |cv| {
            const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
            if (abi.allocBytes(total * 4)) |mask_pixels| {
                defer c.free(mask_pixels);
                _ = c.memset(mask_pixels, 0, total * 4);
                var tmp = Canvas{ .w = cv.w, .h = cv.h, .pixels = mask_pixels, .clip = null, .track_alpha = true };
                const saved_mat = text_mat.*;
                const saved_mode = gs.render_mode;
                const saved_fill = gs.fill;
                const saved_fill_alpha = gs.fill_alpha;
                const saved_stroke = gs.stroke;
                const saved_stroke_alpha = gs.stroke_alpha;
                const saved_smask = gs.smask;
                var fill_name_buf: [64]u8 = @splat(0);
                var stroke_name_buf: [64]u8 = @splat(0);
                _ = c.memcpy(&fill_name_buf, &gs.fill_pattern, 64);
                _ = c.memcpy(&stroke_name_buf, &gs.stroke_pattern, 64);
                const saved_text_out = ctx.text_out;
                const saved_items = ctx.items_json;
                ctx.text_out = null;
                ctx.items_json = null;
                gs.render_mode = if (saved_mode == 5) 1 else if (saved_mode == 6) 2 else 0;
                gs.fill = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
                gs.fill_alpha = 255;
                gs.stroke = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
                gs.stroke_alpha = 255;
                gs.smask = null;
                _ = c.memset(&gs.fill_pattern, 0, 64);
                _ = c.memset(&gs.stroke_pattern, 0, 64);
                ctx.canvas = &tmp;
                showText(ctx, gs, resources, cur_font, text_mat, bytes, 0);
                ctx.canvas = cv;
                text_mat.* = saved_mat;
                gs.render_mode = saved_mode;
                gs.fill = saved_fill;
                gs.fill_alpha = saved_fill_alpha;
                gs.stroke = saved_stroke;
                gs.stroke_alpha = saved_stroke_alpha;
                gs.smask = saved_smask;
                _ = c.memcpy(&gs.fill_pattern, &fill_name_buf, 64);
                _ = c.memcpy(&gs.stroke_pattern, &stroke_name_buf, 64);
                ctx.text_out = saved_text_out;
                ctx.items_json = saved_items;
                if (gs.text_clip == null or gs.text_clip_w != cv.w or gs.text_clip_h != cv.h) {
                    c.free(gs.text_clip);
                    gs.text_clip = abi.allocBytes(total) orelse null;
                    if (gs.text_clip) |tc| _ = c.memset(tc, 0, total);
                    gs.text_clip_w = cv.w;
                    gs.text_clip_h = cv.h;
                }
                if (gs.text_clip) |tc| {
                    var pi: usize = 0;
                    while (pi < total) : (pi += 1) {
                        if (mask_pixels[pi * 4 + 3] > 0) tc[pi] = 1;
                    }
                }
            }
        }
    }
    const want_fill = gs.render_mode == 0 or gs.render_mode == 2 or gs.render_mode == 4 or gs.render_mode == 6;
    const want_stroke = gs.render_mode == 1 or gs.render_mode == 2 or gs.render_mode == 5 or gs.render_mode == 6;
    const fill_pat = patternName(&gs.fill_pattern);
    const stroke_pat = patternName(&gs.stroke_pattern);
    if (ctx.canvas != null and ((want_fill and fill_pat.len > 0) or (want_stroke and stroke_pat.len > 0))) {
        const cv = ctx.canvas.?;
        const saved_mat = text_mat.*;
        const saved_mode = gs.render_mode;
        const saved_fill = gs.fill;
        const saved_fill_alpha = gs.fill_alpha;
        const saved_stroke = gs.stroke;
        const saved_stroke_alpha = gs.stroke_alpha;
        const saved_smask = gs.smask;
        var fill_name_buf: [64]u8 = @splat(0);
        var stroke_name_buf: [64]u8 = @splat(0);
        _ = c.memcpy(&fill_name_buf, &gs.fill_pattern, 64);
        _ = c.memcpy(&stroke_name_buf, &gs.stroke_pattern, 64);
        const saved_text_out = ctx.text_out;
        const saved_items = ctx.items_json;
        var first_pass = true;
        var pass: u32 = 0;
        while (pass < 2) : (pass += 1) {
            const is_stroke_pass = pass == 1;
            if (is_stroke_pass and !want_stroke) continue;
            if (!is_stroke_pass and !want_fill) continue;
            const pat_len = if (is_stroke_pass) stroke_pat.len else fill_pat.len;
            text_mat.* = saved_mat;
            gs.render_mode = if (is_stroke_pass) 1 else 0;
            _ = c.memset(&gs.fill_pattern, 0, 64);
            _ = c.memset(&gs.stroke_pattern, 0, 64);
            if (!first_pass) {
                ctx.text_out = null;
                ctx.items_json = null;
            }
            if (pat_len > 0) {
                const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
                if (abi.allocBytes(total * 4)) |mask_pixels| {
                    defer c.free(mask_pixels);
                    _ = c.memset(mask_pixels, 0, total * 4);
                    var tmp = Canvas{ .w = cv.w, .h = cv.h, .pixels = mask_pixels, .clip = null, .track_alpha = true };
                    if (is_stroke_pass) {
                        gs.stroke = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
                        gs.stroke_alpha = 255;
                    } else {
                        gs.fill = .{ .r = 255, .g = 255, .b = 255, .a = 255 };
                        gs.fill_alpha = 255;
                    }
                    gs.smask = null;
                    ctx.canvas = &tmp;
                    showText(ctx, gs, resources, cur_font, text_mat, bytes, 0);
                    ctx.canvas = cv;
                    gs.fill = saved_fill;
                    gs.fill_alpha = saved_fill_alpha;
                    gs.stroke = saved_stroke;
                    gs.stroke_alpha = saved_stroke_alpha;
                    gs.smask = saved_smask;
                    if (is_stroke_pass) {
                        compositePattern(ctx, gs, resources, cv, mask_pixels, patternName(&stroke_name_buf), gs.stroke_alpha, gs.stroke);
                    } else {
                        compositePattern(ctx, gs, resources, cv, mask_pixels, patternName(&fill_name_buf), gs.fill_alpha, gs.fill);
                    }
                }
            } else {
                showText(ctx, gs, resources, cur_font, text_mat, bytes, 0);
            }
            first_pass = false;
        }
        ctx.text_out = saved_text_out;
        ctx.items_json = saved_items;
        gs.render_mode = saved_mode;
        gs.fill = saved_fill;
        gs.fill_alpha = saved_fill_alpha;
        gs.stroke = saved_stroke;
        gs.stroke_alpha = saved_stroke_alpha;
        gs.smask = saved_smask;
        _ = c.memcpy(&gs.fill_pattern, &fill_name_buf, 64);
        _ = c.memcpy(&gs.stroke_pattern, &stroke_name_buf, 64);
        return;
    }
    var default_fi = FontInfo{
        .base_font = "",
        .subtype = "",
        .encoding = "",
        .to_unicode = null,
        .widths = null,
        .width_count = 0,
        .first_char = 0,
        .default_width = 1000,
        .missing_width = -1,
        .differences = @splat(0),
        .has_differences = false,
        .embedded = null,
        .cid_to_gid = null,
        .cid_to_gid_len = 0,
        .two_byte = false,
    };
    const fi = if (cur_font.*) |*f| f else &default_fi;
    var item_text: abi.Buf = undefined;
    if_buf_init(&item_text);
    defer if_buf_free(&item_text);
    var adv_cuts: abi.Buf = undefined;
    if_buf_init(&adv_cuts);
    defer if_buf_free(&adv_cuts);
    var cum_advance: f64 = 0;
    var adv_first = true;
    var start_x: f64 = 0;
    var start_y: f64 = 0;
    matPoint(matMul(text_mat.*, gs.ctm), 0, gs.rise, &start_x, &start_y);
    var i: usize = 0;
    while (i < bytes.len) {
        var code: u32 = bytes[i];
        i += 1;
        if (fi.two_byte and i < bytes.len) {
            code = (code << 8) | bytes[i];
            i += 1;
        }
        var utf8: abi.Buf = undefined;
        if_buf_init(&utf8);
        defer if_buf_free(&utf8);
        codeToUtf8(ctx.doc, fi, code, &utf8);
        const utf8_s: []const u8 = if (utf8.data) |d| d[0..utf8.len] else "";
        if (ctx.text_out) |t| _ = bufStr(t, utf8_s);
        _ = bufStr(&item_text, utf8_s);
        if (ctx.canvas) |cv| {
            if (want_fill or want_stroke) {
                cv.clip = gs.clip;
                cv.mask = gs.smask;
                cv.blend_mode = gs.blend_mode;
                var dev_x: f64 = 0;
                var dev_y: f64 = 0;
                const render_mat = matMul(Mat{ .a = gs.font_size * gs.h_scale / 100, .b = 0, .cc = 0, .d = gs.font_size, .e = 0, .f = gs.rise }, matMul(text_mat.*, gs.ctm));
                matPoint(render_mat, 0, 0, &dev_x, &dev_y);
                var col = gs.fill;
                col.a = gs.fill_alpha;
                const scale = @sqrt(@abs(gs.ctm.a * gs.ctm.d - gs.ctm.b * gs.ctm.cc));
                const dev_size = gs.font_size * scale;
                var gid: u32 = 0;
                var gid_mapped_zero = false;
                if (fi.embedded) |font| {
                    if (fi.cid_to_gid) |map| {
                        const at = @as(usize, code) * 2;
                        if (at + 1 < fi.cid_to_gid_len) {
                            gid = (@as(u32, map[at]) << 8) | map[at + 1];
                            gid_mapped_zero = gid == 0;
                        } else {
                            gid_mapped_zero = true;
                        }
                    } else if (!fi.two_byte) {
                        const cp = firstCodepoint(utf8_s);
                        gid = if_font_glyph_id(font, cp);
                    } else {
                        gid = code;
                    }
                }
                if (want_fill) {
                    var drawn = false;
                    if (fi.embedded) |font| {
                        if (gid != 0 and dev_size > 0) {
                            var bitmap: GlyphBitmap = undefined;
                            _ = c.memset(&bitmap, 0, @sizeOf(GlyphBitmap));
                            if (if_font_rasterize_glyph(font, gid, @floatCast(dev_size), 0, &bitmap) == abi.OK and bitmap.pixels != null) {
                                const ux = render_mat.a / dev_size;
                                const uy = render_mat.b / dev_size;
                                const vx = -render_mat.cc / dev_size;
                                const vy = -render_mat.d / dev_size;
                                const affine = @abs(ux - 1) > 0.01 or @abs(uy) > 0.01 or @abs(vx) > 0.01 or @abs(vy - 1) > 0.01;
                                if (!affine) {
                                    var gy: c_int = 0;
                                    while (gy < bitmap.height) : (gy += 1) {
                                        var gx: c_int = 0;
                                        while (gx < bitmap.width) : (gx += 1) {
                                            const alpha = bitmap.pixels.?[@as(usize, @intCast(gy)) * @as(usize, @intCast(bitmap.stride)) + @as(usize, @intCast(gx))];
                                            if (alpha > 0) {
                                                var gc = col;
                                                gc.a = @truncate(@as(u32, col.a) * alpha / 255);
                                                canvasBlend(cv, @as(c_int, @intFromFloat(@floor(dev_x))) + bitmap.left + gx, @as(c_int, @intFromFloat(@floor(dev_y))) - bitmap.top + gy, gc);
                                            }
                                        }
                                    }
                                } else {
                                    const det = ux * vy - uy * vx;
                                    if (@abs(det) > 1e-9) {
                                        const px0: f64 = @floatFromInt(bitmap.left);
                                        const px1: f64 = @floatFromInt(bitmap.left + bitmap.width);
                                        const py0: f64 = @floatFromInt(-bitmap.top);
                                        const py1: f64 = @floatFromInt(-bitmap.top + bitmap.height);
                                        var min_x: f64 = 1e18;
                                        var max_x: f64 = -1e18;
                                        var min_y: f64 = 1e18;
                                        var max_y: f64 = -1e18;
                                        const corners = [4][2]f64{ .{ px0, py0 }, .{ px1, py0 }, .{ px0, py1 }, .{ px1, py1 } };
                                        for (corners) |cn| {
                                            const dx = dev_x + cn[0] * ux + cn[1] * vx;
                                            const dy = dev_y + cn[0] * uy + cn[1] * vy;
                                            min_x = @min(min_x, dx);
                                            max_x = @max(max_x, dx);
                                            min_y = @min(min_y, dy);
                                            max_y = @max(max_y, dy);
                                        }
                                        var dyi: c_int = @intFromFloat(@floor(min_y));
                                        const dy_end: c_int = @intFromFloat(@ceil(max_y));
                                        while (dyi < dy_end) : (dyi += 1) {
                                            var dxi: c_int = @intFromFloat(@floor(min_x));
                                            const dx_end: c_int = @intFromFloat(@ceil(max_x));
                                            while (dxi < dx_end) : (dxi += 1) {
                                                const rx = @as(f64, @floatFromInt(dxi)) + 0.5 - dev_x;
                                                const ry = @as(f64, @floatFromInt(dyi)) + 0.5 - dev_y;
                                                const sx = (rx * vy - ry * vx) / det - px0;
                                                const sy = (ry * ux - rx * uy) / det - py0;
                                                if (sx >= 0 and sy >= 0 and sx < @as(f64, @floatFromInt(bitmap.width)) and sy < @as(f64, @floatFromInt(bitmap.height))) {
                                                    const alpha = bitmap.pixels.?[@as(usize, @intFromFloat(sy)) * @as(usize, @intCast(bitmap.stride)) + @as(usize, @intFromFloat(sx))];
                                                    if (alpha > 0) {
                                                        var gc = col;
                                                        gc.a = @truncate(@as(u32, col.a) * alpha / 255);
                                                        canvasBlend(cv, dxi, dyi, gc);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                drawn = true;
                            }
                            if_font_bitmap_free(&bitmap);
                        }
                    }
                    if (!drawn and gid_mapped_zero) drawn = true;
                    if (!drawn) {
                        const cp = firstCodepoint(utf8_s);
                        if (cp != ' ' and cp != 0) {
                            const ul = @sqrt(render_mat.a * render_mat.a + render_mat.b * render_mat.b);
                            const vl = @sqrt(render_mat.cc * render_mat.cc + render_mat.d * render_mat.d);
                            if (ul > 0 and vl > 0) {
                                drawGlyphFallbackBasis(cv, cp, dev_x, dev_y, dev_size, col, 0, gs.h_scale, render_mat.a / ul, render_mat.b / ul, render_mat.cc / vl, render_mat.d / vl);
                            } else {
                                drawGlyphFallback(cv, cp, dev_x, dev_y, dev_size, col, 0, gs.h_scale);
                            }
                        }
                    }
                }
                if (want_stroke) {
                    var scol = gs.stroke;
                    scol.a = gs.stroke_alpha;
                    const stroke_width = @max(gs.line_width * scale, 0.5);
                    var dash_scaled: [16]f64 = undefined;
                    var di: usize = 0;
                    while (di < gs.dash_len and di < 16) : (di += 1) dash_scaled[di] = gs.dash[di] * scale;
                    var stroked = false;
                    if (fi.embedded) |font| {
                        if (gid != 0 and dev_size > 0) stroked = strokeGlyphOutline(cv, font, gid, render_mat, stroke_width, scol, dash_scaled[0..di], gs.dash_phase * scale);
                    }
                    if (!stroked) {
                        const cp = firstCodepoint(utf8_s);
                        if (cp != ' ' and cp != 0) {
                            const ul = @sqrt(render_mat.a * render_mat.a + render_mat.b * render_mat.b);
                            const vl = @sqrt(render_mat.cc * render_mat.cc + render_mat.d * render_mat.d);
                            if (ul > 0 and vl > 0) {
                                drawGlyphFallbackBasis(cv, cp, dev_x, dev_y, dev_size, scol, stroke_width, gs.h_scale, render_mat.a / ul, render_mat.b / ul, render_mat.cc / vl, render_mat.d / vl);
                            } else {
                                drawGlyphFallback(cv, cp, dev_x, dev_y, dev_size, scol, stroke_width, gs.h_scale);
                            }
                        }
                    }
                }
            }
        }
        const w = codeWidth(fi, code) / 1000 * gs.font_size;
        var advance = (w + gs.char_space) * gs.h_scale / 100;
        if (!fi.two_byte and code == ' ') advance += gs.word_space * gs.h_scale / 100;
        text_mat.e += advance * text_mat.a;
        text_mat.f += advance * text_mat.b;
        cum_advance += advance;
        if (ctx.items_json != null and item_text.len > 0) {
            if (!adv_first) _ = if_buf_append_char(&adv_cuts, ',');
            adv_first = false;
            _ = if_buf_appendf(&adv_cuts, "[%zu,%.6g]", item_text.len, cum_advance);
        }
    }
    if (ctx.items_json) |out| {
        const item_s: []const u8 = if (item_text.data) |d| d[0..item_text.len] else "";
        if (item_s.len > 0) {
            var rc: c_int = abi.OK;
            if (!ctx.items_first) rc = if_buf_append_char(out, ',');
            ctx.items_first = false;
            if (rc == abi.OK) rc = if_buf_append_str(out, "{\"text\":");
            if (rc == abi.OK) rc = escJson(out, item_s);
            var end_x: f64 = 0;
            var end_y: f64 = 0;
            matPoint(matMul(text_mat.*, gs.ctm), 0, gs.rise, &end_x, &end_y);
            const ctm_scale = @sqrt(@abs(gs.ctm.a * gs.ctm.d - gs.ctm.b * gs.ctm.cc));
            const item_h = gs.font_size * (if (ctm_scale > 0) ctm_scale else 1);
            const item_w = @sqrt((end_x - start_x) * (end_x - start_x) + (end_y - start_y) * (end_y - start_y));
            if (rc == abi.OK) rc = if_buf_appendf(out, ",\"x\":%g,\"y\":%g,\"size\":%g,\"w\":%g,\"h\":%g,\"endX\":%g,\"endY\":%g,\"advTotal\":%.6g,\"adv\":[", start_x, ctx.page_height - start_y, gs.font_size, item_w, item_h, end_x, ctx.page_height - end_y, cum_advance);
            if (rc == abi.OK and adv_cuts.len > 0) rc = if_buf_append(out, adv_cuts.data, adv_cuts.len);
            if (rc == abi.OK) rc = if_buf_append_str(out, "]}");
        }
    }
}
fn firstCodepoint(s: []const u8) u32 {
    if (s.len == 0) return 0;
    if (s[0] < 0x80) return s[0];
    if (s[0] >= 0xF0 and s.len >= 4) return (@as(u32, s[0] & 7) << 18) | (@as(u32, s[1] & 0x3F) << 12) | (@as(u32, s[2] & 0x3F) << 6) | (s[3] & 0x3F);
    if (s[0] >= 0xE0 and s.len >= 3) return (@as(u32, s[0] & 15) << 12) | (@as(u32, s[1] & 0x3F) << 6) | (s[2] & 0x3F);
    if (s[0] >= 0xC0 and s.len >= 2) return (@as(u32, s[0] & 31) << 6) | (s[1] & 0x3F);
    return s[0];
}
fn doXObject(ctx: *RenderCtx, gs: *GState, resources: []const u8, name: []const u8) void {
    const xobj_dict = resourceDict(ctx.doc, resources, "XObject");
    const value = dictValueSpan(xobj_dict, name) orelse return;
    const num = refOf(value) orelse return;
    const obj = pdfFind(ctx.doc, num) orelse return;
    const dict = dictOf(ctx.doc, obj.body);
    var subtype: []const u8 = "";
    if (dictValueSpan(dict, "Subtype")) |v| subtype = nameOf(resolve(ctx.doc, v));
    var decoded: abi.Buf = undefined;
    if_buf_init(&decoded);
    defer if_buf_free(&decoded);
    if (streamData(ctx.doc, obj, &decoded) != abi.OK) return;
    const data: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
    if (eq(subtype, "Form")) {
        var matrix = matIdentity();
        if (dictValueSpan(dict, "Matrix")) |mv| {
            var nums: [6]f64 = undefined;
            if (arrayNumbers(ctx.doc, mv, &nums, 6) == 6) {
                matrix = .{ .a = nums[0], .b = nums[1], .cc = nums[2], .d = nums[3], .e = nums[4], .f = nums[5] };
            }
        }
        var form_resources: []const u8 = resources;
        if (dictValueSpan(dict, "Resources")) |rv| form_resources = rv;
        const saved_smask = ctx.inherited_smask;
        ctx.inherited_smask = gs.smask;
        interpretContent(ctx, data, form_resources, matMul(matrix, gs.ctm));
        ctx.inherited_smask = saved_smask;
    } else if (eq(subtype, "Image")) {
        if (ctx.canvas) |cv| {
            paintImage(ctx, gs, cv, dict, data);
        }
    }
}
fn paintImage(ctx: *RenderCtx, gs: *GState, cv: *Canvas, dict: []const u8, data: []const u8) void {
    cv.mask = gs.smask;
    cv.blend_mode = gs.blend_mode;
    var width: c_int = 0;
    var height: c_int = 0;
    var bpc: c_int = 8;
    if (dictValueSpan(dict, "Width")) |v| width = @intCast(parseInt(trim(resolve(ctx.doc, v))));
    if (dictValueSpan(dict, "Height")) |v| height = @intCast(parseInt(trim(resolve(ctx.doc, v))));
    if (dictValueSpan(dict, "BitsPerComponent")) |v| bpc = @intCast(parseInt(trim(resolve(ctx.doc, v))));
    if (width <= 0 or height <= 0 or width > 20000 or height > 20000) return;
    if (@as(usize, @intCast(width)) * @as(usize, @intCast(height)) > 64 * 1024 * 1024) return;
    var filter_name: []const u8 = "";
    if (dictValueSpan(dict, "Filter")) |v| {
        const resolved = resolve(ctx.doc, v);
        var pos: usize = 0;
        while (pos < resolved.len) {
            const tok = readToken(resolved, &pos);
            if (tok.len > 1 and tok[0] == '/') {
                filter_name = tok[1..];
                break;
            }
            if (tok.len == 0) break;
        }
    }
    var rgba: ?[*]u8 = null;
    var img_w: c_int = width;
    var img_h: c_int = height;
    defer c.free(rgba);
    if (eq(filter_name, "DCTDecode") or eq(filter_name, "DCT") or eq(filter_name, "JPXDecode")) {
        var img: Image = undefined;
        _ = c.memset(&img, 0, @sizeOf(Image));
        if (if_image_decode(data.ptr, data.len, &img) != abi.OK) return;
        rgba = img.pixels;
        img_w = img.width;
        img_h = img.height;
        if (rgba == null) return;
        if (img_w <= 0 or img_h <= 0 or @as(usize, @intCast(img_w)) * @as(usize, @intCast(img_h)) > 64 * 1024 * 1024) return;
    } else {
        var colorspace: []const u8 = "DeviceRGB";
        if (dictValueSpan(dict, "ColorSpace")) |v| {
            const resolved = resolve(ctx.doc, v);
            var pos: usize = 0;
            while (pos < resolved.len) {
                const tok = readToken(resolved, &pos);
                if (tok.len > 1 and tok[0] == '/') {
                    colorspace = tok[1..];
                    break;
                }
                if (tok.len == 0) break;
            }
        }
        const comps: usize = if (eq(colorspace, "DeviceGray") or eq(colorspace, "G")) 1 else if (eq(colorspace, "DeviceCMYK") or eq(colorspace, "CMYK")) 4 else if (eq(colorspace, "Indexed") or eq(colorspace, "I")) 1 else 3;
        const total = @as(usize, @intCast(width)) * @as(usize, @intCast(height));
        rgba = abi.allocBytes(total * 4) orelse return;
        var palette: []const u8 = "";
        var palette_buf: abi.Buf = undefined;
        if_buf_init(&palette_buf);
        defer if_buf_free(&palette_buf);
        if (eq(colorspace, "Indexed") or eq(colorspace, "I")) {
            if (dictValueSpan(dict, "ColorSpace")) |v| {
                const resolved = resolve(ctx.doc, v);
                var refs: [4]c_int = undefined;
                if (arrayRefs(ctx.doc, resolved, &refs, 4) > 0) {
                    if (pdfFind(ctx.doc, refs[0])) |pal_obj| {
                        _ = streamData(ctx.doc, pal_obj, &palette_buf);
                        palette = if (palette_buf.data) |d| d[0..palette_buf.len] else "";
                    }
                }
                if (palette.len == 0) {
                    var pos: usize = 0;
                    while (pos < resolved.len) {
                        skipWs(resolved, &pos);
                        if (pos < resolved.len and (resolved[pos] == '(' or resolved[pos] == '<')) {
                            _ = readPdfString(resolved, &pos, &palette_buf);
                            palette = if (palette_buf.data) |d| d[0..palette_buf.len] else "";
                            break;
                        }
                        pos += 1;
                    }
                }
            }
        }
        var decode: [8]f64 = .{ 0, 1, 0, 1, 0, 1, 0, 1 };
        if (eq(filter_name, "JBIG2Decode")) {
            decode = .{ 1, 0, 1, 0, 1, 0, 1, 0 };
        } else if (eq(filter_name, "CCITTFaxDecode") or eq(filter_name, "CCF")) {
            var black_is_1 = false;
            const parms_value = dictValueSpan(dict, "DecodeParms") orelse dictValueSpan(dict, "DP");
            if (parms_value) |pv| {
                const parms_dict = dictOf(ctx.doc, pv);
                if (dictValueSpan(parms_dict, "BlackIs1")) |bv| black_is_1 = indexOf(resolve(ctx.doc, bv), "true") != null;
            }
            if (black_is_1) decode = .{ 1, 0, 1, 0, 1, 0, 1, 0 };
        }
        if (dictValueSpan(dict, "Decode")) |v| _ = arrayNumbers(ctx.doc, v, &decode, 8);
        const row_bits = @as(usize, @intCast(width)) * comps * @as(usize, @intCast(@max(bpc, 1)));
        const row_bytes = (row_bits + 7) / 8;
        var y: c_int = 0;
        while (y < height) : (y += 1) {
            var x: c_int = 0;
            while (x < width) : (x += 1) {
                var samples: [4]f64 = .{ 0, 0, 0, 0 };
                var comp: usize = 0;
                while (comp < comps) : (comp += 1) {
                    const bit_at = @as(usize, @intCast(y)) * row_bytes * 8 + (@as(usize, @intCast(x)) * comps + comp) * @as(usize, @intCast(@max(bpc, 1)));
                    var sample: u32 = 0;
                    var bit: usize = 0;
                    while (bit < @as(usize, @intCast(@max(bpc, 1)))) : (bit += 1) {
                        const byte_at = (bit_at + bit) / 8;
                        if (byte_at < data.len) {
                            sample = (sample << 1) | ((data[byte_at] >> @intCast(7 - ((bit_at + bit) % 8))) & 1);
                        }
                    }
                    const max_sample: f64 = @floatFromInt((@as(u32, 1) << @intCast(@min(bpc, 16))) - 1);
                    var v = @as(f64, @floatFromInt(sample)) / max_sample;
                    const dmin = decode[comp * 2];
                    const dmax = decode[comp * 2 + 1];
                    v = dmin + v * (dmax - dmin);
                    samples[comp] = v;
                }
                const idx = (@as(usize, @intCast(y)) * @as(usize, @intCast(width)) + @as(usize, @intCast(x))) * 4;
                if (eq(colorspace, "Indexed") or eq(colorspace, "I")) {
                    const pal_idx: usize = @intFromFloat(@max(samples[0], 0) * 255);
                    if (pal_idx * 3 + 2 < palette.len) {
                        rgba.?[idx] = palette[pal_idx * 3];
                        rgba.?[idx + 1] = palette[pal_idx * 3 + 1];
                        rgba.?[idx + 2] = palette[pal_idx * 3 + 2];
                    }
                } else if (comps == 1) {
                    const v = clampByte(samples[0]);
                    rgba.?[idx] = v;
                    rgba.?[idx + 1] = v;
                    rgba.?[idx + 2] = v;
                } else if (comps == 4) {
                    const col = cmyk(samples[0], samples[1], samples[2], samples[3]);
                    rgba.?[idx] = col.r;
                    rgba.?[idx + 1] = col.g;
                    rgba.?[idx + 2] = col.b;
                } else {
                    rgba.?[idx] = clampByte(samples[0]);
                    rgba.?[idx + 1] = clampByte(samples[1]);
                    rgba.?[idx + 2] = clampByte(samples[2]);
                }
                rgba.?[idx + 3] = 255;
            }
        }
    }
    cv.clip = gs.clip;
    var corners: [4]Pt = undefined;
    matPoint(gs.ctm, 0, 0, &corners[0].x, &corners[0].y);
    matPoint(gs.ctm, 1, 0, &corners[1].x, &corners[1].y);
    matPoint(gs.ctm, 1, 1, &corners[2].x, &corners[2].y);
    matPoint(gs.ctm, 0, 1, &corners[3].x, &corners[3].y);
    var min_x = corners[0].x;
    var max_x = corners[0].x;
    var min_y = corners[0].y;
    var max_y = corners[0].y;
    for (corners[1..]) |pt| {
        min_x = @min(min_x, pt.x);
        max_x = @max(max_x, pt.x);
        min_y = @min(min_y, pt.y);
        max_y = @max(max_y, pt.y);
    }
    const det = gs.ctm.a * gs.ctm.d - gs.ctm.b * gs.ctm.cc;
    if (@abs(det) < 1e-9) return;
    const x0: c_int = @max(@as(c_int, @intFromFloat(@floor(min_x))), 0);
    const x1: c_int = @min(@as(c_int, @intFromFloat(@ceil(max_x))), cv.w - 1);
    const y0: c_int = @max(@as(c_int, @intFromFloat(@floor(min_y))), 0);
    const y1: c_int = @min(@as(c_int, @intFromFloat(@ceil(max_y))), cv.h - 1);
    var dy = y0;
    while (dy <= y1) : (dy += 1) {
        var dx = x0;
        while (dx <= x1) : (dx += 1) {
            const px = @as(f64, @floatFromInt(dx)) + 0.5 - gs.ctm.e;
            const py = @as(f64, @floatFromInt(dy)) + 0.5 - gs.ctm.f;
            const u = (gs.ctm.d * px - gs.ctm.cc * py) / det;
            const v = (-gs.ctm.b * px + gs.ctm.a * py) / det;
            if (u < 0 or u >= 1 or v < 0 or v >= 1) continue;
            const sx: c_int = @intFromFloat(u * @as(f64, @floatFromInt(img_w)));
            const sy: c_int = @intFromFloat((1 - v) * @as(f64, @floatFromInt(img_h)));
            const clamped_sy = @max(0, @min(sy, img_h - 1));
            const idx = (@as(usize, @intCast(clamped_sy)) * @as(usize, @intCast(img_w)) + @as(usize, @intCast(@max(0, @min(sx, img_w - 1))))) * 4;
            canvasBlend(cv, dx, dy, .{ .r = rgba.?[idx], .g = rgba.?[idx + 1], .b = rgba.?[idx + 2], .a = rgba.?[idx + 3] });
        }
    }
}
fn skipInlineImage(ctx: *RenderCtx, gs: *GState, content: []const u8, start_pos: usize) usize {
    var pos = start_pos;
    const id_at = indexOfFrom(content, pos, " ID") orelse return content.len;
    const dict_text = content[pos..id_at];
    pos = id_at + 3;
    if (pos < content.len and content[pos] == '\r') pos += 1;
    if (pos < content.len and (content[pos] == '\n' or content[pos] == ' ')) pos += 1;
    const ei_at = indexOfFrom(content, pos, " EI") orelse content.len;
    const raw_data = content[pos..ei_at];
    if (ctx.canvas) |cv| {
        var dict: abi.Buf = undefined;
        if_buf_init(&dict);
        defer if_buf_free(&dict);
        _ = if_buf_append_str(&dict, "<<");
        var dpos: usize = 0;
        while (dpos < dict_text.len) {
            const key = readToken(dict_text, &dpos);
            if (key.len == 0) break;
            if (key[0] != '/') continue;
            const value_start = dpos;
            const value_end = valueEnd(dict_text, dpos);
            const value = trim(dict_text[value_start..value_end]);
            dpos = value_end;
            const full_key: []const u8 = if (eq(key, "/W")) "/Width" else if (eq(key, "/H")) "/Height" else if (eq(key, "/BPC")) "/BitsPerComponent" else if (eq(key, "/CS")) "/ColorSpace" else if (eq(key, "/F")) "/Filter" else if (eq(key, "/DP")) "/DecodeParms" else if (eq(key, "/D")) "/Decode" else if (eq(key, "/IM")) "/ImageMask" else key;
            _ = bufStr(&dict, full_key);
            _ = if_buf_append_char(&dict, ' ');
            if (eq(value, "/G")) {
                _ = if_buf_append_str(&dict, "/DeviceGray");
            } else if (eq(value, "/RGB")) {
                _ = if_buf_append_str(&dict, "/DeviceRGB");
            } else if (eq(value, "/CMYK")) {
                _ = if_buf_append_str(&dict, "/DeviceCMYK");
            } else if (eq(value, "/I")) {
                _ = if_buf_append_str(&dict, "/Indexed");
            } else {
                _ = bufStr(&dict, value);
            }
            _ = if_buf_append_char(&dict, ' ');
        }
        _ = if_buf_append_str(&dict, ">>");
        const dict_s: []const u8 = if (dict.data) |d| d[0..dict.len] else "";
        var fake_body: abi.Buf = undefined;
        if_buf_init(&fake_body);
        defer if_buf_free(&fake_body);
        _ = bufStr(&fake_body, dict_s);
        _ = if_buf_append_str(&fake_body, "\nstream\n");
        _ = bufStr(&fake_body, raw_data);
        _ = if_buf_append_str(&fake_body, "\nendstream");
        const fake_s: []const u8 = if (fake_body.data) |d| d[0..fake_body.len] else "";
        var fake_obj = Obj{ .num = 0, .gen = 0, .body = fake_s, .owned = null };
        var decoded: abi.Buf = undefined;
        if_buf_init(&decoded);
        defer if_buf_free(&decoded);
        const was_encrypted = ctx.doc.encrypted;
        ctx.doc.encrypted = false;
        const stream_rc = streamData(ctx.doc, &fake_obj, &decoded);
        ctx.doc.encrypted = was_encrypted;
        if (stream_rc == abi.OK) {
            const data: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
            paintImage(ctx, gs, cv, dict_s, data);
        }
    }
    return if (ei_at < content.len) ei_at + 3 else content.len;
}
fn pageContent(doc: *Pdf, obj: *Obj, out: *abi.Buf) c_int {
    const dict = dictOf(doc, obj.body);
    const contents_val = dictValueSpan(dict, "Contents") orelse return abi.OK;
    var refs: [256]c_int = undefined;
    const n = arrayRefs(doc, contents_val, &refs, 256);
    if (n == 0) {
        if (refOf(contents_val)) |num| {
            refs[0] = num;
            const content_obj = pdfFind(doc, num) orelse return abi.ERR_NOT_FOUND;
            return streamData(doc, content_obj, out);
        }
        return abi.OK;
    }
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const content_obj = pdfFind(doc, refs[i]) orelse continue;
        const rc = streamData(doc, content_obj, out);
        if (rc != abi.OK) return rc;
        _ = if_buf_append_char(out, '\n');
    }
    return abi.OK;
}
export fn if_pdf_page_text(doc_in: ?*Pdf, page_index: c_int, out_text: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_text orelse return abi.ERR_INVALID;
    var items: ?[*]PdfItem = null;
    var item_count: usize = 0;
    const lrc = loadPdfItems(doc, page_index, &items, &item_count);
    if (lrc == abi.OK) {
        defer freePdfItems(items, item_count);
        var prev: ?*PdfItem = null;
        var prev_text: []const u8 = "";
        var i: usize = 0;
        while (i < item_count) : (i += 1) {
            const item = &items.?[i];
            const text: []const u8 = if (item.text.data) |d| d[0..item.text.len] else "";
            if (text.len == 0) continue;
            if (prev) |pv| {
                const sep = pdfItemSep(pv, item, prev_text, text);
                if (sep != 0) {
                    const src = if_buf_append_char(out, sep);
                    if (src != abi.OK) return src;
                }
            }
            const rc = bufStr(out, text);
            if (rc != abi.OK) return rc;
            prev = item;
            prev_text = text;
        }
        return abi.OK;
    }
    const obj = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    defer if_buf_free(&content);
    const rc = pageContent(doc, obj, &content);
    if (rc != abi.OK) return rc;
    var box: [4]f64 = undefined;
    pageBox(doc, obj, &box);
    const resources = inheritedValue(doc, obj, "Resources") orelse "";
    const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
    var ctx = RenderCtx{ .doc = doc, .canvas = null, .resources = resources, .text_out = out, .items_json = null, .items_first = true, .page_height = box[3] - box[1], .depth = 0 };
    interpretContent(&ctx, content_s, resources, matIdentity());
    return abi.OK;
}
fn rawPdfItemsJson(doc: *Pdf, page_index: c_int, out: *abi.Buf) c_int {
    const obj = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    defer if_buf_free(&content);
    const rc = pageContent(doc, obj, &content);
    if (rc != abi.OK) return rc;
    var box: [4]f64 = undefined;
    pageBox(doc, obj, &box);
    const resources = inheritedValue(doc, obj, "Resources") orelse "";
    const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
    var rc2 = if_buf_append_char(out, '[');
    if (rc2 != abi.OK) return rc2;
    var ctx = RenderCtx{ .doc = doc, .canvas = null, .resources = resources, .text_out = null, .items_json = out, .items_first = true, .page_height = box[3] - box[1], .depth = 0 };
    interpretContent(&ctx, content_s, resources, matIdentity());
    rc2 = if_buf_append_char(out, ']');
    return rc2;
}
export fn if_pdf_page_text_items_json(doc_in: ?*Pdf, page_index: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    const rc = rawPdfItemsJson(doc, page_index, &raw);
    if (rc != abi.OK) return rc;
    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "[]";
    var items: ?[*]PdfItem = null;
    var item_count: usize = 0;
    const lrc = loadPdfItemsFromJson(raw_s, &items, &item_count);
    if (lrc != abi.OK or item_count == 0) {
        if (items) |list| freePdfItems(list, item_count);
        return bufStr(out, raw_s);
    }
    defer freePdfItems(items, item_count);
    const start_len = out.len;
    var rc2 = if_buf_append_char(out, '[');
    var i: usize = 0;
    while (i < item_count and rc2 == abi.OK) : (i += 1) {
        const item = &items.?[i];
        if (item.span_len == 0 or item.span_off + item.span_len > raw_s.len) {
            out.len = start_len;
            return bufStr(out, raw_s);
        }
        if (i > 0) rc2 = if_buf_append_char(out, ',');
        if (rc2 == abi.OK) rc2 = bufStr(out, raw_s[item.span_off .. item.span_off + item.span_len]);
    }
    if (rc2 == abi.OK) rc2 = if_buf_append_char(out, ']');
    return rc2;
}
export fn if_pdf_all_text(doc_in: ?*Pdf, out_text: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_text orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < doc.page_len) : (i += 1) {
        if (i > 0) _ = if_buf_append_str(out, "\n\x0c\n");
        const rc = if_pdf_page_text(doc, @intCast(i), out);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
const PdfCut = struct {
    byte_off: usize,
    frac: f64,
};
const PdfItem = struct {
    text: abi.Buf,
    x: f64,
    y: f64,
    w: f64,
    h: f64,
    end_x: f64,
    end_y: f64,
    cuts: ?[*]PdfCut = null,
    cut_count: usize = 0,
    span_off: usize = 0,
    span_len: usize = 0,
};
fn freePdfItems(items: ?[*]PdfItem, count: usize) void {
    const list = items orelse return;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if_buf_free(&list[i].text);
        c.free(list[i].cuts);
    }
    c.free(list);
}
fn parsePdfCuts(seg: []const u8, text_len: usize, out_cuts: *?[*]PdfCut, out_count: *usize) void {
    out_cuts.* = null;
    out_count.* = 0;
    const total = pdfJsonNumber(seg, "\"advTotal\":");
    if (!(total != 0) or total != total) return;
    const at = indexOf(seg, "\"adv\":[") orelse return;
    var pos = at + 7;
    var cap: usize = 0;
    var count: usize = 0;
    var cuts: ?[*]PdfCut = null;
    var prev_off: usize = 0;
    while (pos < seg.len) {
        while (pos < seg.len and (seg[pos] == ' ' or seg[pos] == ',')) pos += 1;
        if (pos >= seg.len or seg[pos] == ']') break;
        if (seg[pos] != '[') break;
        pos += 1;
        const comma = indexOf(seg[pos..], ",") orelse break;
        const off_f = parseNumber(seg[pos .. pos + comma]);
        pos += comma + 1;
        const close = indexOf(seg[pos..], "]") orelse break;
        const cum = parseNumber(seg[pos .. pos + close]);
        pos += close + 1;
        if (!(off_f >= 0) or off_f > @as(f64, @floatFromInt(text_len + 1))) break;
        const off: usize = @intFromFloat(off_f);
        if (off < prev_off or off > text_len) break;
        prev_off = off;
        const frac = cum / total;
        if (frac != frac or frac < -0.01 or frac > 1.01) break;
        if (count == cap) {
            const new_cap: usize = if (cap == 0) 16 else cap * 2;
            if (new_cap > 100000) break;
            const grown: ?[*]PdfCut = @ptrCast(@alignCast(c.realloc(cuts, new_cap * @sizeOf(PdfCut))));
            if (grown == null) break;
            cuts = grown;
            cap = new_cap;
        }
        cuts.?[count] = .{ .byte_off = off, .frac = @min(@max(frac, 0), 1) };
        count += 1;
    }
    if (count == 0) {
        c.free(cuts);
        return;
    }
    out_cuts.* = cuts;
    out_count.* = count;
}
fn pdfItemFracAt(item: *const PdfItem, text: []const u8, byte_off: usize) f64 {
    if (byte_off == 0) return 0;
    if (byte_off >= text.len) return 1;
    if (item.cut_count > 0) {
        var prev_off: usize = 0;
        var prev_frac: f64 = 0;
        var i: usize = 0;
        while (i < item.cut_count) : (i += 1) {
            const cut = item.cuts.?[i];
            if (byte_off <= cut.byte_off) {
                if (cut.byte_off == prev_off) return cut.frac;
                const t = @as(f64, @floatFromInt(byte_off - prev_off)) / @as(f64, @floatFromInt(cut.byte_off - prev_off));
                return prev_frac + (cut.frac - prev_frac) * t;
            }
            prev_off = cut.byte_off;
            prev_frac = cut.frac;
        }
        return prev_frac;
    }
    const total = pdfCountCp(text, text.len);
    if (total == 0) return 0;
    return @as(f64, @floatFromInt(pdfCountCp(text, byte_off))) / @as(f64, @floatFromInt(total));
}
fn pdfItemByteAtFrac(item: *const PdfItem, text: []const u8, frac_in: f64, round_up: bool) usize {
    const frac = @min(@max(frac_in, 0), 1);
    if (frac <= 0) return 0;
    if (frac >= 1) return text.len;
    if (item.cut_count > 0) {
        var prev_off: usize = 0;
        var prev_frac: f64 = 0;
        var i: usize = 0;
        while (i < item.cut_count) : (i += 1) {
            const cut = item.cuts.?[i];
            if (frac <= cut.frac) {
                if (round_up) return cut.byte_off;
                if (cut.frac == prev_frac) return prev_off;
                const t = (frac - prev_frac) / (cut.frac - prev_frac);
                const off_f = @as(f64, @floatFromInt(prev_off)) + t * @as(f64, @floatFromInt(cut.byte_off - prev_off));
                return @intFromFloat(@floor(off_f));
            }
            prev_off = cut.byte_off;
            prev_frac = cut.frac;
        }
        return text.len;
    }
    const total_cp = pdfCountCp(text, text.len);
    if (total_cp == 0) return 0;
    const want_cp: usize = if (round_up) @intFromFloat(@ceil(frac * @as(f64, @floatFromInt(total_cp)))) else @intFromFloat(@floor(frac * @as(f64, @floatFromInt(total_cp))));
    var cp_seen: usize = 0;
    var bi: usize = 0;
    while (bi < text.len) : (bi += 1) {
        if ((text[bi] & 0xC0) != 0x80) {
            if (cp_seen == want_cp) return bi;
            cp_seen += 1;
        }
    }
    return text.len;
}
const PdfOrderKey = struct {
    idx: usize,
    group: i32,
    qy: f64,
    x: f64,
};
fn pdfOrderLess(a: PdfOrderKey, b: PdfOrderKey) bool {
    if (a.group != b.group) return a.group < b.group;
    if (a.qy != b.qy) return a.qy < b.qy;
    if (a.x != b.x) return a.x < b.x;
    return a.idx < b.idx;
}
fn pdfOrderSort(keys: [*]PdfOrderKey, tmp: [*]PdfOrderKey, lo: usize, hi: usize) void {
    if (hi - lo < 2) return;
    const mid = lo + (hi - lo) / 2;
    pdfOrderSort(keys, tmp, lo, mid);
    pdfOrderSort(keys, tmp, mid, hi);
    var i = lo;
    var j = mid;
    var k = lo;
    while (i < mid and j < hi) : (k += 1) {
        if (pdfOrderLess(keys[j], keys[i])) {
            tmp[k] = keys[j];
            j += 1;
        } else {
            tmp[k] = keys[i];
            i += 1;
        }
    }
    while (i < mid) : (i += 1) {
        tmp[k] = keys[i];
        k += 1;
    }
    while (j < hi) : (j += 1) {
        tmp[k] = keys[j];
        k += 1;
    }
    i = lo;
    while (i < hi) : (i += 1) keys[i] = tmp[i];
}
fn pdfItemCrossesGutter(it: *const PdfItem, gutters: *const [3][2]f64, gutter_count: usize) bool {
    const left = @min(it.x, it.end_x);
    const right = @max(it.x, it.end_x);
    var g: usize = 0;
    while (g < gutter_count) : (g += 1) {
        if (left < gutters[g][1] and right > gutters[g][0]) return true;
    }
    return false;
}
fn orderPdfItems(items: [*]PdfItem, count: usize) void {
    if (count < 8 or count > 200000) return;
    var min_x: f64 = 1e18;
    var max_x: f64 = -1e18;
    var h_sum: f64 = 0;
    var h_count: usize = 0;
    var horizontal: usize = 0;
    var vertical: usize = 0;
    var nonempty_count: usize = 0;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const it = &items[i];
        if (it.text.len == 0) continue;
        if (!(it.x == it.x) or !(it.y == it.y) or !(it.end_x == it.end_x) or !(it.end_y == it.end_y) or !(it.h == it.h)) return;
        if (@abs(it.x) > 1e7 or @abs(it.y) > 1e7 or @abs(it.end_x) > 1e7 or @abs(it.end_y) > 1e7 or @abs(it.h) > 1e7) return;
        nonempty_count += 1;
        const left = @min(it.x, it.end_x);
        const right = @max(it.x, it.end_x);
        if (left < min_x) min_x = left;
        if (right > max_x) max_x = right;
        if (it.h > 0 and it.h < 200) {
            h_sum += it.h;
            h_count += 1;
        }
        if (@abs(it.end_y - it.y) <= @max(it.h, 1)) horizontal += 1;
        if (@abs(it.end_y - it.y) > @abs(it.end_x - it.x) and @abs(it.end_y - it.y) > @max(it.h, 1)) vertical += 1;
    }
    if (h_count == 0) return;
    if (horizontal * 5 < nonempty_count * 4) {
        if (vertical * 5 >= nonempty_count * 4) {
            const v_avg_h = @min(@max(h_sum / @as(f64, @floatFromInt(h_count)), 4), 40);
            const v_keys: ?[*]PdfOrderKey = @ptrCast(@alignCast(c.malloc(count * @sizeOf(PdfOrderKey))));
            const v_tmp: ?[*]PdfOrderKey = @ptrCast(@alignCast(c.malloc(count * @sizeOf(PdfOrderKey))));
            if (v_keys == null or v_tmp == null) {
                c.free(v_keys);
                c.free(v_tmp);
                return;
            }
            defer c.free(v_keys);
            defer c.free(v_tmp);
            var vi: usize = 0;
            while (vi < count) : (vi += 1) {
                const it = &items[vi];
                const sx = if (it.x == it.x and @abs(it.x) <= 1e7) it.x else 0;
                const sy = if (it.y == it.y and @abs(it.y) <= 1e7) it.y else 0;
                v_keys.?[vi] = .{ .idx = vi, .group = -@as(i32, @intFromFloat(@min(@max(@floor(sx / @max(v_avg_h * 0.8, 2)), -100000), 100000))), .qy = sy, .x = sx };
            }
            pdfOrderSort(v_keys.?, v_tmp.?, 0, count);
            const v_sorted: ?[*]PdfItem = @ptrCast(@alignCast(c.malloc(count * @sizeOf(PdfItem))));
            if (v_sorted == null) return;
            defer c.free(v_sorted);
            vi = 0;
            while (vi < count) : (vi += 1) v_sorted.?[vi] = items[v_keys.?[vi].idx];
            _ = c.memcpy(items, v_sorted, count * @sizeOf(PdfItem));
        }
        return;
    }
    const extent = max_x - min_x;
    if (!(extent >= 120) or extent > 10000) return;
    const avg_h = @min(@max(h_sum / @as(f64, @floatFromInt(h_count)), 4), 40);
    const bin_w: f64 = 2;
    const bin_count: usize = @intFromFloat(@ceil(extent / bin_w));
    if (bin_count == 0 or bin_count > 5000) return;
    const covered: ?[*]u8 = @ptrCast(c.calloc(bin_count, 1));
    if (covered == null) return;
    defer c.free(covered);
    const cover_diff: ?[*]i32 = @ptrCast(@alignCast(c.calloc(bin_count + 1, @sizeOf(i32))));
    if (cover_diff == null) return;
    defer c.free(cover_diff);
    i = 0;
    while (i < count) : (i += 1) {
        const it = &items[i];
        if (it.text.len == 0) continue;
        const left = @min(it.x, it.end_x);
        const right = @max(it.x, it.end_x);
        if (right - left > extent * 0.62) continue;
        const b: usize = @intFromFloat(@max(0, @floor((left - min_x) / bin_w)));
        const b_end: usize = @min(bin_count - 1, @as(usize, @intFromFloat(@max(0, @floor((right - min_x) / bin_w)))));
        cover_diff.?[b] += 1;
        cover_diff.?[b_end + 1] -= 1;
    }
    {
        var run: i32 = 0;
        var bi2: usize = 0;
        while (bi2 < bin_count) : (bi2 += 1) {
            run += cover_diff.?[bi2];
            covered.?[bi2] = if (run > 0) 1 else 0;
        }
    }
    const cx_bins: ?[*]i32 = @ptrCast(@alignCast(c.calloc(bin_count + 1, @sizeOf(i32))));
    if (cx_bins == null) return;
    defer c.free(cx_bins);
    {
        var ci: usize = 0;
        while (ci < count) : (ci += 1) {
            const it = &items[ci];
            if (it.text.len == 0) continue;
            const cx = (it.x + it.end_x) / 2;
            if (!(cx >= min_x) or cx > max_x) continue;
            const cb: usize = @min(bin_count - 1, @as(usize, @intFromFloat(@max(0, @floor((cx - min_x) / bin_w)))));
            cx_bins.?[cb + 1] += 1;
        }
        var bi3: usize = 1;
        while (bi3 <= bin_count) : (bi3 += 1) cx_bins.?[bi3] += cx_bins.?[bi3 - 1];
    }
    const gutter_min = @max(14, avg_h * 1.2);
    var gutters: [3][2]f64 = undefined;
    var gutter_count: usize = 0;
    var b: usize = 0;
    while (b < bin_count and gutter_count < 3) {
        if (covered.?[b] != 0) {
            b += 1;
            continue;
        }
        const run_start = b;
        while (b < bin_count and covered.?[b] == 0) b += 1;
        const gs = min_x + @as(f64, @floatFromInt(run_start)) * bin_w;
        const ge = min_x + @as(f64, @floatFromInt(b)) * bin_w;
        const center = (gs + ge) / 2;
        if (ge - gs < gutter_min) continue;
        if (center < min_x + extent * 0.15 or center > min_x + extent * 0.85) continue;
        const seg_lo: f64 = if (gutter_count == 0) min_x else gutters[gutter_count - 1][1];
        const seg_lo_bin: usize = @min(bin_count, @as(usize, @intFromFloat(@max(0, @floor((seg_lo - min_x) / bin_w)))));
        const seg_items: usize = @intCast(cx_bins.?[run_start] - cx_bins.?[seg_lo_bin]);
        const right_items: usize = @intCast(cx_bins.?[bin_count] - cx_bins.?[@min(bin_count, b)]);
        if (seg_items < 3 or right_items < 3) continue;
        gutters[gutter_count] = .{ gs, ge };
        gutter_count += 1;
    }
    if (gutter_count == 0) return;
    const col_count = gutter_count + 1;
    var col_top: [4]f64 = .{ 1e18, 1e18, 1e18, 1e18 };
    var col_bottom: [4]f64 = .{ -1e18, -1e18, -1e18, -1e18 };
    var col_items: [4]usize = .{ 0, 0, 0, 0 };
    i = 0;
    while (i < count) : (i += 1) {
        const it = &items[i];
        if (it.text.len == 0) continue;
        const left = @min(it.x, it.end_x);
        const right = @max(it.x, it.end_x);
        var crosses = false;
        var g: usize = 0;
        while (g < gutter_count) : (g += 1) {
            if (left < gutters[g][1] and right > gutters[g][0]) crosses = true;
        }
        if (crosses) continue;
        const cx = (left + right) / 2;
        var col: usize = 0;
        while (col < gutter_count and cx >= gutters[col][1]) col += 1;
        col_items[col] += 1;
        if (it.y < col_top[col]) col_top[col] = it.y;
        if (it.y > col_bottom[col]) col_bottom[col] = it.y;
    }
    var col: usize = 0;
    while (col < col_count) : (col += 1) {
        if (col_items[col] < 3) return;
    }
    col = 0;
    while (col + 1 < col_count) : (col += 1) {
        const overlap = @min(col_bottom[col], col_bottom[col + 1]) - @max(col_top[col], col_top[col + 1]);
        const min_height = @min(col_bottom[col] - col_top[col], col_bottom[col + 1] - col_top[col + 1]);
        if (overlap < avg_h * 3 or overlap < min_height * 0.4) return;
    }
    var all_top: f64 = 1e18;
    var all_bottom: f64 = -1e18;
    col = 0;
    while (col < col_count) : (col += 1) {
        if (col_top[col] < all_top) all_top = col_top[col];
        if (col_bottom[col] > all_bottom) all_bottom = col_bottom[col];
    }
    {
        var crosses_mid: usize = 0;
        var cp_total: usize = 0;
        var cell_cp_total: usize = 0;
        var cell_nonempty: usize = 0;
        var nonempty: usize = 0;
        i = 0;
        while (i < count) : (i += 1) {
            const it = &items[i];
            if (it.text.len == 0) continue;
            nonempty += 1;
            const item_cp = pdfCountCp(if (it.text.data) |d| d[0..it.text.len] else "", it.text.len);
            cp_total += item_cp;
            if (!pdfItemCrossesGutter(it, &gutters, gutter_count)) {
                cell_cp_total += item_cp;
                cell_nonempty += 1;
            }
            const left = @min(it.x, it.end_x);
            const right = @max(it.x, it.end_x);
            var crosses = false;
            var g: usize = 0;
            while (g < gutter_count) : (g += 1) {
                if (left < gutters[g][1] and right > gutters[g][0]) crosses = true;
            }
            if (crosses and it.y > all_top + avg_h and it.y < all_bottom - avg_h) crosses_mid += 1;
        }
        if (crosses_mid > 2 and crosses_mid * 10 > nonempty) return;
        if (gutter_count >= 1 and count > 0) {
            const avg_cp = if (cell_nonempty > 0) @as(f64, @floatFromInt(cell_cp_total)) / @as(f64, @floatFromInt(cell_nonempty)) else if (nonempty > 0) @as(f64, @floatFromInt(cp_total)) / @as(f64, @floatFromInt(nonempty)) else 0;
            var width_sum: f64 = 0;
            var width_count: usize = 0;
            var fill_count: usize = 0;
            i = 0;
            while (i < count) : (i += 1) {
                const it = &items[i];
                if (it.text.len == 0) continue;
                if (pdfItemCrossesGutter(it, &gutters, gutter_count)) continue;
                width_sum += @abs(it.end_x - it.x);
                width_count += 1;
                {
                    const right = @max(it.x, it.end_x);
                    const cx_fill = (it.x + it.end_x) / 2;
                    var col_fill: usize = 0;
                    while (col_fill < gutter_count and cx_fill >= gutters[col_fill][1]) col_fill += 1;
                    const boundary = if (col_fill < gutter_count) gutters[col_fill][0] else max_x;
                    if (right >= boundary - avg_h) fill_count += 1;
                }
            }
            const avg_w = if (width_count > 0) width_sum / @as(f64, @floatFromInt(width_count)) else extent;
            const fill_ratio = if (width_count > 0) @as(f64, @floatFromInt(fill_count)) / @as(f64, @floatFromInt(width_count)) else 0;
            const column_like = fill_ratio > 0.8 and avg_cp >= 8;
            const table_candidate = if (gutter_count >= 2) avg_cp < 14 else (avg_cp < 14 and (avg_w < extent * 0.42 or avg_cp < 8));
            if (table_candidate) {
                var sampled: usize = 0;
                var aligned: usize = 0;
                const row_cap: usize = 8192;
                const row_keys: ?[*]i64 = @ptrCast(@alignCast(c.malloc(row_cap * @sizeOf(i64))));
                const row_masks: ?[*]u8 = @ptrCast(c.calloc(row_cap, 1));
                if (row_keys != null and row_masks != null) {
                    var rk: usize = 0;
                    while (rk < row_cap) : (rk += 1) row_keys.?[rk] = -9223372036854775807;
                    i = 0;
                    while (i < count) : (i += 1) {
                        const it = &items[i];
                        if (it.text.len == 0) continue;
                        if (pdfItemCrossesGutter(it, &gutters, gutter_count)) continue;
                        const cx = (it.x + it.end_x) / 2;
                        var col_a: usize = 0;
                        while (col_a < gutter_count and cx >= gutters[col_a][1]) col_a += 1;
                        const row_key: i64 = @intFromFloat(@min(@max(@floor(it.y / @max(avg_h * 0.5, 1)), -1000000), 1000000));
                        var slot: usize = @intCast(@mod(row_key * 2654435761, @as(i64, @intCast(row_cap))));
                        var probes: usize = 0;
                        while (probes < 64 and row_keys.?[slot] != -9223372036854775807 and row_keys.?[slot] != row_key) : (probes += 1) slot = (slot + 1) % row_cap;
                        if (probes < 64) {
                            row_keys.?[slot] = row_key;
                            row_masks.?[slot] |= @as(u8, 1) << @intCast(col_a);
                        }
                    }
                    const stride = @max(nonempty / 256, 1);
                    var seen_nonempty: usize = 0;
                    i = 0;
                    while (i < count) : (i += 1) {
                        const it = &items[i];
                        if (it.text.len == 0) continue;
                        seen_nonempty += 1;
                        if ((seen_nonempty - 1) % stride != 0) continue;
                        if (pdfItemCrossesGutter(it, &gutters, gutter_count)) continue;
                        sampled += 1;
                        const cx = (it.x + it.end_x) / 2;
                        var col_a: usize = 0;
                        while (col_a < gutter_count and cx >= gutters[col_a][1]) col_a += 1;
                        const row_key: i64 = @intFromFloat(@min(@max(@floor(it.y / @max(avg_h * 0.5, 1)), -1000000), 1000000));
                        var mask: u8 = 0;
                        var dk: i64 = -1;
                        while (dk <= 1) : (dk += 1) {
                            const want_key = row_key + dk;
                            var slot: usize = @intCast(@mod(want_key * 2654435761, @as(i64, @intCast(row_cap))));
                            var probes: usize = 0;
                            while (probes < 64 and row_keys.?[slot] != -9223372036854775807) : (probes += 1) {
                                if (row_keys.?[slot] == want_key) {
                                    mask |= row_masks.?[slot];
                                    break;
                                }
                                slot = (slot + 1) % row_cap;
                            }
                        }
                        if (mask & ~(@as(u8, 1) << @intCast(col_a)) != 0) aligned += 1;
                    }
                }
                c.free(row_keys);
                c.free(row_masks);
                const aligned_gate = if (column_like) (sampled >= 12 and aligned * 20 > sampled * 19) else if (gutter_count >= 2) (sampled >= 8 and aligned * 10 > sampled * 7) else (sampled >= 12 and aligned * 10 > sampled * 8);
                if (aligned_gate) return;
            }
        }
    }
    const keys: ?[*]PdfOrderKey = @ptrCast(@alignCast(c.malloc(count * @sizeOf(PdfOrderKey))));
    const tmp: ?[*]PdfOrderKey = @ptrCast(@alignCast(c.malloc(count * @sizeOf(PdfOrderKey))));
    if (keys == null or tmp == null) {
        c.free(keys);
        c.free(tmp);
        return;
    }
    defer c.free(keys);
    defer c.free(tmp);
    const line_tol = @max(avg_h * 0.6, 2);
    i = 0;
    while (i < count) : (i += 1) {
        const it = &items[i];
        const bad = !(it.x == it.x) or !(it.y == it.y) or !(it.end_x == it.end_x) or !(it.end_y == it.end_y) or @abs(it.x) > 1e7 or @abs(it.y) > 1e7 or @abs(it.end_x) > 1e7 or @abs(it.end_y) > 1e7;
        const left = if (bad) 0 else @min(it.x, it.end_x);
        const right = if (bad) 0 else @max(it.x, it.end_x);
        const iy = if (bad) all_bottom + line_tol + 1 else it.y;
        var crosses = false;
        var g: usize = 0;
        while (g < gutter_count) : (g += 1) {
            if (left < gutters[g][1] and right > gutters[g][0]) crosses = true;
        }
        var group: i32 = undefined;
        if (bad) {
            group = @intCast(col_count + 1);
        } else if (crosses and iy < all_top - line_tol) {
            group = 0;
        } else if (crosses and iy > all_bottom + line_tol) {
            group = @intCast(col_count + 1);
        } else {
            const cx = (left + right) / 2;
            var cc: usize = 0;
            while (cc < gutter_count and cx >= gutters[cc][1]) cc += 1;
            group = @intCast(cc + 1);
        }
        keys.?[i] = .{ .idx = i, .group = group, .qy = @floor(iy / line_tol), .x = left };
    }
    pdfOrderSort(keys.?, tmp.?, 0, count);
    const sorted: ?[*]PdfItem = @ptrCast(@alignCast(c.malloc(count * @sizeOf(PdfItem))));
    if (sorted == null) return;
    defer c.free(sorted);
    i = 0;
    while (i < count) : (i += 1) sorted.?[i] = items[keys.?[i].idx];
    _ = c.memcpy(items, sorted, count * @sizeOf(PdfItem));
}
fn pdfJsonNumber(seg: []const u8, key: []const u8) f64 {
    const at = indexOf(seg, key) orelse return 0;
    return parseNumber(seg[at + key.len ..]);
}
fn loadPdfItems(doc: *Pdf, page_index: c_int, out_items: *?[*]PdfItem, out_count: *usize) c_int {
    out_items.* = null;
    out_count.* = 0;
    var json: abi.Buf = undefined;
    if_buf_init(&json);
    defer if_buf_free(&json);
    const rc = rawPdfItemsJson(doc, page_index, &json);
    if (rc != abi.OK) return rc;
    const s: []const u8 = if (json.data) |d| d[0..json.len] else "";
    return loadPdfItemsFromJson(s, out_items, out_count);
}
fn pdfItemSep(prev: *const PdfItem, item: *const PdfItem, prev_text: []const u8, text: []const u8) u8 {
    if (prev_text.len == 0 or text.len == 0) return 0;
    const line_h = @max(@max(prev.h, item.h), 1);
    const prev_vertical = @abs(prev.end_y - prev.y) > @abs(prev.end_x - prev.x) and @abs(prev.end_y - prev.y) > line_h;
    const item_vertical = @abs(item.end_y - item.y) > @abs(item.end_x - item.x) and @abs(item.end_y - item.y) > line_h;
    if (prev_vertical and item_vertical) {
        if (@abs(item.x - prev.x) > line_h * 0.6) return '\n';
        const v_gap = item.y - prev.end_y;
        if (v_gap < -line_h * 2 or v_gap > line_h * 1.5) return '\n';
        return 0;
    }
    if (prev_vertical != item_vertical) return '\n';
    if (@abs(item.y - prev.y) > line_h * 0.6 or item.x < prev.x - line_h) return '\n';
    const gap = item.x - prev.end_x;
    if (gap < -line_h * 2) return '\n';
    if (gap > line_h * 0.18 and !pdfIsSpace(prev_text[prev_text.len - 1]) and !pdfIsSpace(text[0])) return ' ';
    return 0;
}
fn loadPdfItemsFromJson(s: []const u8, out_items: *?[*]PdfItem, out_count: *usize) c_int {
    out_items.* = null;
    out_count.* = 0;
    var cap: usize = 0;
    var count: usize = 0;
    var items: ?[*]PdfItem = null;
    var pos: usize = 0;
    while (indexOfFrom(s, pos, "\"text\":\"")) |at| {
        var i = at + 8;
        var text: abi.Buf = undefined;
        if_buf_init(&text);
        var closed = false;
        while (i < s.len) {
            const ch = s[i];
            if (ch == '"') {
                closed = true;
                i += 1;
                break;
            }
            if (ch == '\\' and i + 1 < s.len) {
                const e = s[i + 1];
                i += 2;
                switch (e) {
                    '"' => _ = if_buf_append_char(&text, '"'),
                    '\\' => _ = if_buf_append_char(&text, '\\'),
                    '/' => _ = if_buf_append_char(&text, '/'),
                    'n' => _ = if_buf_append_char(&text, '\n'),
                    'r' => _ = if_buf_append_char(&text, '\r'),
                    't' => _ = if_buf_append_char(&text, '\t'),
                    'b' => _ = if_buf_append_char(&text, 8),
                    'f' => _ = if_buf_append_char(&text, 12),
                    'u' => {
                        if (i + 4 <= s.len) {
                            var cp: u32 = 0;
                            var k: usize = 0;
                            while (k < 4) : (k += 1) {
                                const d = s[i + k];
                                cp <<= 4;
                                if (d >= '0' and d <= '9') cp |= d - '0' else if (d >= 'a' and d <= 'f') cp |= d - 'a' + 10 else if (d >= 'A' and d <= 'F') cp |= d - 'A' + 10;
                            }
                            i += 4;
                            if (cp >= 0xD800 and cp <= 0xDBFF and i + 6 <= s.len and s[i] == '\\' and s[i + 1] == 'u') {
                                var lo: u32 = 0;
                                var k2: usize = 0;
                                while (k2 < 4) : (k2 += 1) {
                                    const d = s[i + 2 + k2];
                                    lo <<= 4;
                                    if (d >= '0' and d <= '9') lo |= d - '0' else if (d >= 'a' and d <= 'f') lo |= d - 'a' + 10 else if (d >= 'A' and d <= 'F') lo |= d - 'A' + 10;
                                }
                                if (lo >= 0xDC00 and lo <= 0xDFFF) {
                                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
                                    i += 6;
                                }
                            }
                            _ = appendUtf8(&text, cp);
                        }
                    },
                    else => _ = if_buf_append_char(&text, e),
                }
            } else {
                _ = if_buf_append_char(&text, ch);
                i += 1;
            }
        }
        if (!closed) {
            if_buf_free(&text);
            break;
        }
        const next_at = indexOfFrom(s, i, "\"text\":\"") orelse s.len;
        const seg = s[i..next_at];
        if (count >= 200000) {
            if_buf_free(&text);
            freePdfItems(items, count);
            return abi.ERR_UNSUPPORTED;
        }
        if (count == cap) {
            const new_cap: usize = if (cap == 0) 64 else cap * 2;
            const grown: ?[*]PdfItem = @ptrCast(@alignCast(c.realloc(items, new_cap * @sizeOf(PdfItem))));
            if (grown == null) {
                if_buf_free(&text);
                freePdfItems(items, count);
                return abi.ERR_OOM;
            }
            items = grown;
            cap = new_cap;
        }
        const ix = pdfJsonNumber(seg, "\"x\":");
        const iy = pdfJsonNumber(seg, "\"y\":");
        const iw = pdfJsonNumber(seg, "\"w\":");
        var iex = pdfJsonNumber(seg, "\"endX\":");
        var iey = pdfJsonNumber(seg, "\"endY\":");
        if (iex == 0 and iey == 0) {
            iex = ix + iw;
            iey = iy;
        }
        var cuts: ?[*]PdfCut = null;
        var cut_count: usize = 0;
        parsePdfCuts(seg, text.len, &cuts, &cut_count);
        const span_off: usize = if (at > 0) at - 1 else at;
        const span_end: usize = if (next_at < s.len) (if (next_at >= 2) next_at - 2 else next_at) else (if (s.len > 0) s.len - 1 else 0);
        items.?[count] = .{
            .span_off = span_off,
            .span_len = if (span_end > span_off) span_end - span_off else 0,
            .text = text,
            .x = ix,
            .y = iy,
            .w = iw,
            .h = pdfJsonNumber(seg, "\"h\":"),
            .end_x = iex,
            .end_y = iey,
            .cuts = cuts,
            .cut_count = cut_count,
        };
        count += 1;
        pos = i;
    }
    if (items) |list| orderPdfItems(list, count);
    out_items.* = items;
    out_count.* = count;
    return abi.OK;
}
fn pdfIsSpace(ch: u8) bool {
    return ch == ' ' or ch == '\n' or ch == '\r' or ch == '\t' or ch == 0x0B or ch == 0x0C;
}
fn pdfSearchSpanAt(starts: [*]const usize, ends: [*]const usize, span_count: usize, pos: usize) ?usize {
    var lo: usize = 0;
    var hi: usize = span_count;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (starts[mid] <= pos) lo = mid + 1 else hi = mid;
    }
    if (lo == 0) return null;
    const idx = lo - 1;
    return if (pos < ends[idx]) idx else null;
}
fn pdfSearchNorm(ch: u8, case_sensitive: bool) u8 {
    if (pdfIsSpace(ch)) return ' ';
    return if (case_sensitive) ch else lower(ch);
}
fn pdfSearchBuildFail(needle: []const u8, case_sensitive: bool, fail: [*]usize) void {
    fail[0] = 0;
    var k: usize = 0;
    var i: usize = 1;
    while (i < needle.len) : (i += 1) {
        while (k > 0 and pdfSearchNorm(needle[i], case_sensitive) != pdfSearchNorm(needle[k], case_sensitive)) k = fail[k - 1];
        if (pdfSearchNorm(needle[i], case_sensitive) == pdfSearchNorm(needle[k], case_sensitive)) k += 1;
        fail[i] = k;
    }
}
fn pdfFindInText(hay: []const u8, needle: []const u8, from: usize, case_sensitive: bool, fail: [*]const usize) ?usize {
    if (needle.len == 0 or hay.len < needle.len or from > hay.len - needle.len) return null;
    if (needle.len > 65536) return null;
    var k: usize = 0;
    var i: usize = from;
    while (i < hay.len) : (i += 1) {
        while (k > 0 and pdfSearchNorm(hay[i], case_sensitive) != pdfSearchNorm(needle[k], case_sensitive)) k = fail[k - 1];
        if (pdfSearchNorm(hay[i], case_sensitive) == pdfSearchNorm(needle[k], case_sensitive)) k += 1;
        if (k == needle.len) return i + 1 - needle.len;
    }
    return null;
}
fn pdfSearchDecode(text: []const u8, pos: usize, out: *[4]u8, case_sensitive: bool) struct { len: usize, adv: usize } {
    const b0 = text[pos];
    if (b0 < 0x80) {
        out[0] = if (pdfIsSpace(b0)) ' ' else b0;
        return .{ .len = 1, .adv = 1 };
    }
    if (b0 == 0xC2 and pos + 1 < text.len and text[pos + 1] == 0xA0) {
        out[0] = ' ';
        return .{ .len = 1, .adv = 2 };
    }
    if (b0 == 0xC2 and pos + 1 < text.len and text[pos + 1] == 0xAD) {
        return .{ .len = 0, .adv = 2 };
    }
    if (b0 == 0xC2 and pos + 1 < text.len and text[pos + 1] == 0xB5) {
        out[0] = 0xCE;
        out[1] = 0xBC;
        return .{ .len = 2, .adv = 2 };
    }
    if (b0 == 0xC2 and pos + 1 < text.len and (text[pos + 1] == 0xB9 or text[pos + 1] == 0xB2 or text[pos + 1] == 0xB3)) {
        out[0] = if (text[pos + 1] == 0xB9) '1' else if (text[pos + 1] == 0xB2) '2' else '3';
        return .{ .len = 1, .adv = 2 };
    }
    if (b0 == 0xC2 and pos + 1 < text.len and text[pos + 1] >= 0xBC and text[pos + 1] <= 0xBE) {
        const frac = [_][]const u8{ "1/4", "1/2", "3/4" };
        const rep = frac[text[pos + 1] - 0xBC];
        for (rep, 0..) |ch, ri| out[ri] = ch;
        return .{ .len = rep.len, .adv = 2 };
    }
    if ((b0 == 0xCC or b0 == 0xCD) and pos + 1 < text.len and text[pos + 1] & 0xC0 == 0x80) {
        const cp: u32 = (@as(u32, b0 & 0x1F) << 6) | (text[pos + 1] & 0x3F);
        if (cp >= 0x300 and cp <= 0x36F) return .{ .len = 0, .adv = 2 };
    }
    if (b0 == 0xCD and pos + 1 < text.len and (text[pos + 1] == 0x90 or text[pos + 1] == 0xB0)) {
        const base_cp: u32 = if (text[pos + 1] == 0x90) 0x3B9 else 0x3C5;
        out[0] = @intCast(0xC0 | (base_cp >> 6));
        out[1] = @intCast(0x80 | (base_cp & 0x3F));
        return .{ .len = 2, .adv = 2 };
    }
    if (!case_sensitive and b0 >= 0xCD and b0 <= 0xD5 and pos + 1 < text.len and text[pos + 1] & 0xC0 == 0x80) {
        var cp: u32 = (@as(u32, b0 & 0x1F) << 6) | (text[pos + 1] & 0x3F);
        const folded_cp: ?u32 = if (cp >= 0x391 and cp <= 0x3A1) cp + 0x20 else if (cp >= 0x3A3 and cp <= 0x3AB) cp + 0x20 else if (cp == 0x3C2) 0x3C3 else if (cp >= 0x410 and cp <= 0x42F) cp + 0x20 else if (cp == 0x401) 0x451 else if (cp >= 0x400 and cp <= 0x40F) cp + 0x50 else if (cp >= 0x531 and cp <= 0x556) cp + 0x30 else if (((cp >= 0x370 and cp <= 0x372) or cp == 0x376 or (cp >= 0x3D8 and cp <= 0x3E0) or (cp >= 0x3E2 and cp <= 0x3EE) or (cp >= 0x500 and cp <= 0x52E)) and cp % 2 == 0) cp + 1 else if (cp == 0x386) 0x3AC else if (cp >= 0x388 and cp <= 0x38A) cp + 0x25 else if (cp == 0x38C) 0x3CC else if (cp == 0x38E or cp == 0x38F) cp + 0x3F else if (cp == 0x3CF) 0x3D7 else if (cp == 0x3F7 or cp == 0x3FA) cp + 1 else null;
        if (folded_cp) |fc| {
            cp = fc;
            out[0] = @intCast(0xC0 | (cp >> 6));
            out[1] = @intCast(0x80 | (cp & 0x3F));
            return .{ .len = 2, .adv = 2 };
        }
    }
    if (b0 == 0xC3 and pos + 1 < text.len and text[pos + 1] & 0xC0 == 0x80) {
        const cp: u32 = 0xC0 + (text[pos + 1] & 0x3F);
        const folded: ?[]const u8 = switch (cp) {
            0xC0...0xC5 => "A",
            0xE0...0xE5 => "a",
            0xC6 => "AE",
            0xE6 => "ae",
            0xC7 => "C",
            0xE7 => "c",
            0xC8...0xCB => "E",
            0xE8...0xEB => "e",
            0xCC...0xCF => "I",
            0xEC...0xEF => "i",
            0xD0 => "D",
            0xF0 => "d",
            0xD1 => "N",
            0xF1 => "n",
            0xD2...0xD6, 0xD8 => "O",
            0xF2...0xF6, 0xF8 => "o",
            0xD9...0xDC => "U",
            0xF9...0xFC => "u",
            0xDD => "Y",
            0xFD, 0xFF => "y",
            0xDE => "TH",
            0xFE => "th",
            0xDF => "ss",
            else => null,
        };
        if (folded) |rep_text| {
            for (rep_text, 0..) |ch, ri| out[ri] = ch;
            return .{ .len = rep_text.len, .adv = 2 };
        }
    }
    if (b0 == 0xC4 and pos + 1 < text.len and (text[pos + 1] == 0xB2 or text[pos + 1] == 0xB3)) {
        out[0] = if (text[pos + 1] == 0xB2) 'I' else 'i';
        out[1] = if (text[pos + 1] == 0xB2) 'J' else 'j';
        return .{ .len = 2, .adv = 2 };
    }
    if (b0 == 0xC5 and pos + 1 < text.len and (text[pos + 1] == 0x92 or text[pos + 1] == 0x93)) {
        out[0] = if (text[pos + 1] == 0x92) 'O' else 'o';
        out[1] = if (text[pos + 1] == 0x92) 'E' else 'e';
        return .{ .len = 2, .adv = 2 };
    }
    if ((b0 == 0xC4 or b0 == 0xC5) and pos + 1 < text.len and text[pos + 1] & 0xC0 == 0x80) {
        const cp: u32 = (@as(u32, b0 & 0x1F) << 6) | (text[pos + 1] & 0x3F);
        const base: ?u8 = switch (cp) {
            0x100...0x105 => 'a',
            0x106...0x10D => 'c',
            0x10E...0x111 => 'd',
            0x112...0x11B => 'e',
            0x11C...0x123 => 'g',
            0x124...0x127 => 'h',
            0x128...0x131 => 'i',
            0x134, 0x135 => 'j',
            0x136, 0x137 => 'k',
            0x139...0x142 => 'l',
            0x143...0x14B => 'n',
            0x14C...0x151 => 'o',
            0x154...0x159 => 'r',
            0x15A...0x161 => 's',
            0x162...0x167 => 't',
            0x168...0x173 => 'u',
            0x174, 0x175 => 'w',
            0x176...0x178 => 'y',
            0x179...0x17E => 'z',
            0x17F => 's',
            else => null,
        };
        if (base) |bb| {
            const upper = if (cp >= 0x139 and cp <= 0x148) (cp % 2 == 1 and cp != 0x149) else if (cp >= 0x179 and cp <= 0x17E) cp % 2 == 1 else (cp != 0x131 and cp != 0x17F and cp % 2 == 0) or cp == 0x130 or cp == 0x178;
            out[0] = if (upper) bb - 32 else bb;
            return .{ .len = 1, .adv = 2 };
        }
    }
    if (b0 == 0xC8 and pos + 1 < text.len and text[pos + 1] >= 0x98 and text[pos + 1] <= 0x9B) {
        out[0] = switch (text[pos + 1]) {
            0x98 => 'S',
            0x99 => 's',
            0x9A => 'T',
            else => 't',
        };
        return .{ .len = 1, .adv = 2 };
    }
    if (!case_sensitive and b0 >= 0xC6 and b0 <= 0xC9 and pos + 1 < text.len and text[pos + 1] & 0xC0 == 0x80) {
        const cp: u32 = (@as(u32, b0 & 0x1F) << 6) | (text[pos + 1] & 0x3F);
        const is_upper = cp == 0x1C4 or cp == 0x1C5 or cp == 0x1C7 or cp == 0x1C8 or cp == 0x1CA or cp == 0x1CB or cp == 0x1F1 or cp == 0x1F2 or cp == 0x182 or cp == 0x184 or cp == 0x187 or cp == 0x18B or cp == 0x191 or cp == 0x198 or cp == 0x1A0 or cp == 0x1A2 or cp == 0x1A4 or cp == 0x1A7 or cp == 0x1AC or cp == 0x1AF or cp == 0x1B3 or cp == 0x1B5 or cp == 0x1B8 or cp == 0x1BC or ((cp >= 0x1CD and cp <= 0x1DB) and cp % 2 == 1) or ((cp >= 0x1DE and cp <= 0x1EE) and cp % 2 == 0) or cp == 0x1F4 or cp == 0x1F8 or cp == 0x1FA or cp == 0x1FC or cp == 0x1FE or ((cp >= 0x200 and cp <= 0x218) and cp % 2 == 0) or cp == 0x21A or cp == 0x21C or cp == 0x21E or ((cp >= 0x222 and cp <= 0x232) and cp % 2 == 0) or cp == 0x23B or cp == 0x241 or cp == 0x246 or cp == 0x248 or cp == 0x24A or cp == 0x24C or cp == 0x24E;
        if (is_upper) {
            const fc = if (cp == 0x1C4 or cp == 0x1C7 or cp == 0x1CA or cp == 0x1F1) cp + 2 else cp + 1;
            out[0] = @intCast(0xC0 | (fc >> 6));
            out[1] = @intCast(0x80 | (fc & 0x3F));
            return .{ .len = 2, .adv = 2 };
        }
    }
    if (pos + 2 < text.len) {
        const b1 = text[pos + 1];
        const b2 = text[pos + 2];
        if (b0 >= 0xE0 and b0 <= 0xEF and b1 & 0xC0 == 0x80 and b2 & 0xC0 == 0x80) {
            const cp3: u32 = (@as(u32, b0 & 0x0F) << 12) | (@as(u32, b1 & 0x3F) << 6) | (b2 & 0x3F);
            if (cp3 < 0x800 or (cp3 >= 0xD800 and cp3 <= 0xDFFF)) {
                out[0] = b0;
                return .{ .len = 1, .adv = 1 };
            }
            if (cp3 == 0x2126) {
                const ohm: u32 = if (case_sensitive) 0x3A9 else 0x3C9;
                out[0] = @intCast(0xC0 | (ohm >> 6));
                out[1] = @intCast(0x80 | (ohm & 0x3F));
                return .{ .len = 2, .adv = 3 };
            }
            if ((cp3 >= 0x24B6 and cp3 <= 0x24CF) or (cp3 >= 0x24D0 and cp3 <= 0x24E9)) {
                out[0] = if (cp3 <= 0x24CF) @intCast('A' + (cp3 - 0x24B6)) else @intCast('a' + (cp3 - 0x24D0));
                return .{ .len = 1, .adv = 3 };
            }
            if (cp3 == 0x24EA or (cp3 >= 0x2460 and cp3 <= 0x2473)) {
                const num: u32 = if (cp3 == 0x24EA) 0 else cp3 - 0x2460 + 1;
                if (num >= 10) {
                    out[0] = '1';
                    out[1] = @intCast('0' + (num - 10));
                    return .{ .len = 2, .adv = 3 };
                }
                out[0] = @intCast('0' + num);
                return .{ .len = 1, .adv = 3 };
            }
            if ((cp3 >= 0x2160 and cp3 <= 0x216F) or (cp3 >= 0x2170 and cp3 <= 0x217F)) {
                const romans = [_][]const u8{ "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "L", "C", "D", "M" };
                const rep = romans[if (cp3 <= 0x216F) cp3 - 0x2160 else cp3 - 0x2170];
                for (rep, 0..) |ch, ri| {
                    out[ri] = if (cp3 >= 0x2170) ch + 32 else ch;
                }
                return .{ .len = rep.len, .adv = 3 };
            }
            if ((cp3 >= 0x2474 and cp3 <= 0x2487) or (cp3 >= 0x32B1 and cp3 <= 0x32BF)) {
                const num: u32 = if (cp3 <= 0x2487) cp3 - 0x2474 + 1 else cp3 - 0x32B1 + 36;
                if (num >= 10) {
                    out[0] = @intCast('0' + num / 10);
                    out[1] = @intCast('0' + num % 10);
                    return .{ .len = 2, .adv = 3 };
                }
                out[0] = @intCast('0' + num);
                return .{ .len = 1, .adv = 3 };
            }
            if (cp3 >= 0x2488 and cp3 <= 0x249B) {
                const num: u32 = cp3 - 0x2488 + 1;
                if (num >= 10) {
                    out[0] = @intCast('0' + num / 10);
                    out[1] = @intCast('0' + num % 10);
                    out[2] = '.';
                    return .{ .len = 3, .adv = 3 };
                }
                out[0] = @intCast('0' + num);
                out[1] = '.';
                return .{ .len = 2, .adv = 3 };
            }
            if (cp3 >= 0x249C and cp3 <= 0x24B5) {
                out[0] = @intCast('a' + (cp3 - 0x249C));
                return .{ .len = 1, .adv = 3 };
            }
            if (cp3 == 0x2070 or (cp3 >= 0x2074 and cp3 <= 0x2079) or (cp3 >= 0x2080 and cp3 <= 0x2089)) {
                const num: u32 = if (cp3 == 0x2070) 0 else if (cp3 <= 0x2079) cp3 - 0x2070 else cp3 - 0x2080;
                out[0] = @intCast('0' + num);
                return .{ .len = 1, .adv = 3 };
            }
            if (cp3 >= 0x2150 and cp3 <= 0x215F) {
                const fracs = [_][]const u8{ "1/7", "1/9", "1/10", "1/3", "2/3", "1/5", "2/5", "3/5", "4/5", "1/6", "5/6", "1/8", "3/8", "5/8", "7/8", "1/" };
                const rep = fracs[cp3 - 0x2150];
                for (rep, 0..) |ch, ri| out[ri] = ch;
                return .{ .len = rep.len, .adv = 3 };
            }
            if (cp3 == 0x2189) {
                out[0] = '0';
                out[1] = '/';
                out[2] = '3';
                return .{ .len = 3, .adv = 3 };
            }
            if ((cp3 >= 0x1AB0 and cp3 <= 0x1AFF) or (cp3 >= 0x1DC0 and cp3 <= 0x1DFF) or (cp3 >= 0x20D0 and cp3 <= 0x20FF) or (cp3 >= 0xFE00 and cp3 <= 0xFE0F) or (cp3 >= 0xFE20 and cp3 <= 0xFE2F)) {
                return .{ .len = 0, .adv = 3 };
            }
            if (cp3 == 0x1E9A or cp3 == 0x1E9B or cp3 == 0x1E9C or cp3 == 0x1E9D) {
                out[0] = if (cp3 == 0x1E9A) 'a' else 's';
                return .{ .len = 1, .adv = 3 };
            }
            if (cp3 == 0x1E9F) {
                out[0] = 0xCE;
                out[1] = 0xB4;
                return .{ .len = 2, .adv = 3 };
            }
            if (!case_sensitive and cp3 >= 0x1C80 and cp3 <= 0x1C88) {
                const cyr_table = [_]u32{ 0x432, 0x434, 0x43E, 0x441, 0x442, 0x442, 0x44A, 0x463, 0xA64B };
                const fc = cyr_table[cp3 - 0x1C80];
                if (fc < 0x800) {
                    out[0] = @intCast(0xC0 | (fc >> 6));
                    out[1] = @intCast(0x80 | (fc & 0x3F));
                    return .{ .len = 2, .adv = 3 };
                }
                out[0] = @intCast(0xE0 | (fc >> 12));
                out[1] = @intCast(0x80 | ((fc >> 6) & 0x3F));
                out[2] = @intCast(0x80 | (fc & 0x3F));
                return .{ .len = 3, .adv = 3 };
            }
            if (!case_sensitive and (cp3 == 0xA77D or cp3 == 0xA78D or (cp3 >= 0xA7AA and cp3 <= 0xA7AE) or (cp3 >= 0xA7B0 and cp3 <= 0xA7B3) or (cp3 >= 0xA7C4 and cp3 <= 0xA7C6))) {
                const fc: u32 = switch (cp3) {
                    0xA77D => 0x1D79,
                    0xA78D => 0x265,
                    0xA7AA => 0x266,
                    0xA7AB => 0x25C,
                    0xA7AC => 0x261,
                    0xA7AD => 0x26C,
                    0xA7AE => 0x26A,
                    0xA7B0 => 0x29E,
                    0xA7B1 => 0x287,
                    0xA7B2 => 0x29D,
                    0xA7B3 => 0xAB53,
                    0xA7C4 => 0xA794,
                    0xA7C5 => 0x282,
                    else => 0x1D8E,
                };
                if (fc < 0x800) {
                    out[0] = @intCast(0xC0 | (fc >> 6));
                    out[1] = @intCast(0x80 | (fc & 0x3F));
                    return .{ .len = 2, .adv = 3 };
                }
                out[0] = @intCast(0xE0 | (fc >> 12));
                out[1] = @intCast(0x80 | ((fc >> 6) & 0x3F));
                out[2] = @intCast(0x80 | (fc & 0x3F));
                return .{ .len = 3, .adv = 3 };
            }
            if (cp3 == 0x1E9E) {
                out[0] = 'S';
                out[1] = 'S';
                return .{ .len = 2, .adv = 3 };
            }
            if (!case_sensitive and ((cp3 >= 0x1C90 and cp3 <= 0x1CBF) or (cp3 >= 0x13A0 and cp3 <= 0x13EF) or (cp3 >= 0x13F0 and cp3 <= 0x13F5) or (cp3 >= 0x2C00 and cp3 <= 0x2C2E) or (cp3 >= 0x10A0 and cp3 <= 0x10C5) or cp3 == 0x10C7 or cp3 == 0x10CD or ((cp3 >= 0x2C80 and cp3 <= 0x2CE2) and cp3 % 2 == 0) or cp3 == 0x2CEB or cp3 == 0x2CED or cp3 == 0x2CF2 or (((cp3 >= 0xA640 and cp3 <= 0xA66C) or (cp3 >= 0xA680 and cp3 <= 0xA69A) or ((cp3 >= 0xA722 and cp3 <= 0xA72E) or (cp3 >= 0xA732 and cp3 <= 0xA76E)) or (cp3 >= 0xA77E and cp3 <= 0xA786) or (cp3 >= 0xA796 and cp3 <= 0xA7A8) or (cp3 >= 0xA7B4 and cp3 <= 0xA7C2)) and cp3 % 2 == 0) or cp3 == 0xA779 or cp3 == 0xA77B or cp3 == 0xA78B or cp3 == 0xA790 or cp3 == 0xA792 or cp3 == 0xA7C7 or cp3 == 0xA7C9 or cp3 == 0xA7D0 or cp3 == 0xA7D6 or cp3 == 0xA7D8 or cp3 == 0xA7F5 or (cp3 >= 0x1F08 and cp3 <= 0x1F0F) or (cp3 >= 0x1F18 and cp3 <= 0x1F1D) or (cp3 >= 0x1F28 and cp3 <= 0x1F2F) or (cp3 >= 0x1F38 and cp3 <= 0x1F3F) or (cp3 >= 0x1F48 and cp3 <= 0x1F4D) or cp3 == 0x1F59 or cp3 == 0x1F5B or cp3 == 0x1F5D or cp3 == 0x1F5F or (cp3 >= 0x1F68 and cp3 <= 0x1F6F) or (cp3 >= 0x1F88 and cp3 <= 0x1F8F) or (cp3 >= 0x1F98 and cp3 <= 0x1F9F) or (cp3 >= 0x1FA8 and cp3 <= 0x1FAF) or cp3 == 0x1FB8 or cp3 == 0x1FB9 or (cp3 >= 0x1FD8 and cp3 <= 0x1FDB) or (cp3 >= 0x1FE8 and cp3 <= 0x1FEB) or (cp3 >= 0x1FF8 and cp3 <= 0x1FFB))) {
                const fc: u32 = if (cp3 >= 0xA640) cp3 + 1 else if (cp3 >= 0x2C80) cp3 + 1 else if (cp3 >= 0x2C00) cp3 + 0x30 else if (cp3 >= 0x1F08) cp3 - 8 else if (cp3 >= 0x1C90) cp3 - 0xBC0 else if (cp3 >= 0x13F0) cp3 + 8 else if (cp3 >= 0x13A0) cp3 + 0x97D0 else cp3 + 0x1D60;
                out[0] = @intCast(0xE0 | (fc >> 12));
                out[1] = @intCast(0x80 | ((fc >> 6) & 0x3F));
                out[2] = @intCast(0x80 | (fc & 0x3F));
                return .{ .len = 3, .adv = 3 };
            }
            if (cp3 == 0x212A or cp3 == 0x212B) {
                out[0] = if (cp3 == 0x212A) 'K' else 'A';
                return .{ .len = 1, .adv = 3 };
            }
            if (cp3 >= 0xFB13 and cp3 <= 0xFB17) {
                const arm_pairs = [_][2]u32{ .{ 0x574, 0x576 }, .{ 0x574, 0x565 }, .{ 0x574, 0x56B }, .{ 0x57E, 0x576 }, .{ 0x574, 0x56D } };
                const pair = arm_pairs[cp3 - 0xFB13];
                out[0] = @intCast(0xC0 | (pair[0] >> 6));
                out[1] = @intCast(0x80 | (pair[0] & 0x3F));
                out[2] = @intCast(0xC0 | (pair[1] >> 6));
                out[3] = @intCast(0x80 | (pair[1] & 0x3F));
                return .{ .len = 4, .adv = 3 };
            }
            if ((cp3 >= 0x3041 and cp3 <= 0x3096) or (cp3 >= 0x309D and cp3 <= 0x309F)) {
                const kata: u32 = cp3 + 0x60;
                out[0] = 0xE3;
                out[1] = @intCast(0x80 | ((kata >> 6) & 0x3F));
                out[2] = @intCast(0x80 | (kata & 0x3F));
                return .{ .len = 3, .adv = 3 };
            }
            if (cp3 >= 0xFF61 and cp3 <= 0xFF9F) {
                const kana_table = [_]u32{ 0x3002, 0x300C, 0x300D, 0x3001, 0x30FB, 0x30F2, 0x30A1, 0x30A3, 0x30A5, 0x30A7, 0x30A9, 0x30E3, 0x30E5, 0x30E7, 0x30C3, 0x30FC, 0x30A2, 0x30A4, 0x30A6, 0x30A8, 0x30AA, 0x30AB, 0x30AD, 0x30AF, 0x30B1, 0x30B3, 0x30B5, 0x30B7, 0x30B9, 0x30BB, 0x30BD, 0x30BF, 0x30C1, 0x30C4, 0x30C6, 0x30C8, 0x30CA, 0x30CB, 0x30CC, 0x30CD, 0x30CE, 0x30CF, 0x30D2, 0x30D5, 0x30D8, 0x30DB, 0x30DE, 0x30DF, 0x30E0, 0x30E1, 0x30E2, 0x30E4, 0x30E6, 0x30E8, 0x30E9, 0x30EA, 0x30EB, 0x30EC, 0x30ED, 0x30EF, 0x30F3, 0x309B, 0x309C };
                var full_cp: u32 = kana_table[cp3 - 0xFF61];
                var adv: usize = 3;
                if (pos + 5 < text.len and text[pos + 3] == 0xEF and text[pos + 4] == 0xBE and (text[pos + 5] == 0x9E or text[pos + 5] == 0x9F)) {
                    const voiced: u32 = if (text[pos + 5] == 0x9E) switch (full_cp) {
                        0x30AB, 0x30AD, 0x30AF, 0x30B1, 0x30B3, 0x30B5, 0x30B7, 0x30B9, 0x30BB, 0x30BD, 0x30BF, 0x30C1, 0x30C4, 0x30C6, 0x30C8, 0x30CF, 0x30D2, 0x30D5, 0x30D8, 0x30DB => full_cp + 1,
                        0x30A6 => 0x30F4,
                        0x30EF => 0x30F7,
                        0x30F2 => 0x30FA,
                        else => 0,
                    } else switch (full_cp) {
                        0x30CF, 0x30D2, 0x30D5, 0x30D8, 0x30DB => full_cp + 2,
                        else => 0,
                    };
                    if (voiced != 0) {
                        full_cp = voiced;
                        adv = 6;
                    }
                }
                out[0] = 0xE3;
                out[1] = @intCast(0x80 | ((full_cp >> 6) & 0x3F));
                out[2] = @intCast(0x80 | (full_cp & 0x3F));
                return .{ .len = 3, .adv = adv };
            }
            if (cp3 >= 0x1E00 and cp3 <= 0x1E99) {
                const base: u8 = switch (cp3) {
                    0x1E00...0x1E01 => 'a',
                    0x1E02...0x1E07 => 'b',
                    0x1E08...0x1E09 => 'c',
                    0x1E0A...0x1E13 => 'd',
                    0x1E14...0x1E1D => 'e',
                    0x1E1E...0x1E1F => 'f',
                    0x1E20...0x1E21 => 'g',
                    0x1E22...0x1E2B, 0x1E96 => 'h',
                    0x1E2C...0x1E2F => 'i',
                    0x1E30...0x1E31 => 'k',
                    0x1E32...0x1E3B => 'l',
                    0x1E3C...0x1E43 => 'm',
                    0x1E44...0x1E4B => 'n',
                    0x1E4C...0x1E53 => 'o',
                    0x1E54...0x1E57 => 'p',
                    0x1E58...0x1E5F => 'r',
                    0x1E60...0x1E69 => 's',
                    0x1E6A...0x1E71, 0x1E97 => 't',
                    0x1E72...0x1E7B => 'u',
                    0x1E7C...0x1E7F => 'v',
                    0x1E80...0x1E89, 0x1E98 => 'w',
                    0x1E8A...0x1E8B => 'x',
                    0x1E8C...0x1E8D, 0x1E99 => 'y',
                    else => 'z',
                };
                out[0] = if (cp3 <= 0x1E95 and cp3 % 2 == 0) base - 32 else base;
                return .{ .len = 1, .adv = 3 };
            }
            if (cp3 >= 0x1EA0 and cp3 <= 0x1EF9) {
                const base: u8 = if (cp3 <= 0x1EB7) 'a' else if (cp3 <= 0x1EC7) 'e' else if (cp3 <= 0x1ECB) 'i' else if (cp3 <= 0x1EE3) 'o' else if (cp3 <= 0x1EF1) 'u' else 'y';
                out[0] = if (cp3 % 2 == 0) base - 32 else base;
                return .{ .len = 1, .adv = 3 };
            }
        }
        if (b0 == 0xE3 and b1 == 0x80 and b2 == 0x80) {
            out[0] = ' ';
            return .{ .len = 1, .adv = 3 };
        }
        if (b0 == 0xE1 and b1 == 0x9A and b2 == 0x80) {
            out[0] = ' ';
            return .{ .len = 1, .adv = 3 };
        }
        if (b0 == 0xE2 and b1 == 0x80 and ((b2 >= 0x80 and b2 <= 0x8A) or b2 == 0xAF)) {
            out[0] = ' ';
            return .{ .len = 1, .adv = 3 };
        }
        if (b0 == 0xE2 and b1 == 0x81 and b2 == 0x9F) {
            out[0] = ' ';
            return .{ .len = 1, .adv = 3 };
        }
        if ((b0 == 0xE2 and b1 == 0x80 and (b2 == 0x8B or b2 == 0x8C or b2 == 0x8D)) or (b0 == 0xE2 and b1 == 0x81 and b2 == 0xA0) or (b0 == 0xEF and b1 == 0xBB and b2 == 0xBF) or (b0 == 0xE1 and b1 == 0xA0 and b2 == 0x8E)) {
            return .{ .len = 0, .adv = 3 };
        }
        if ((b0 == 0xE2 and b1 == 0x80 and (b2 == 0x90 or b2 == 0x91)) or (b0 == 0xE2 and b1 == 0x88 and b2 == 0x92)) {
            out[0] = '-';
            return .{ .len = 1, .adv = 3 };
        }
        if (b0 == 0xE2 and b1 == 0x80 and (b2 == 0x98 or b2 == 0x99)) {
            out[0] = '\'';
            return .{ .len = 1, .adv = 3 };
        }
        if (b0 == 0xE2 and b1 == 0x80 and (b2 == 0x9C or b2 == 0x9D)) {
            out[0] = '"';
            return .{ .len = 1, .adv = 3 };
        }
        if (b0 == 0xEF and b1 == 0xAC and b2 >= 0x80 and b2 <= 0x86) {
            const lig = [_][]const u8{ "ff", "fi", "fl", "ffi", "ffl", "st", "st" };
            const rep = lig[b2 - 0x80];
            for (rep, 0..) |ch, ri| out[ri] = ch;
            return .{ .len = rep.len, .adv = 3 };
        }
        if (b0 == 0xEF and (b1 == 0xBC or b1 == 0xBD)) {
            const cp: u32 = if (b1 == 0xBC) 0xFF00 + @as(u32, b2 -% 0x80) else 0xFF40 + @as(u32, b2 -% 0x80);
            if (cp >= 0xFF01 and cp <= 0xFF5E) {
                out[0] = @intCast(cp - 0xFEE0);
                return .{ .len = 1, .adv = 3 };
            }
            if (cp == 0xFF5F or cp == 0xFF60) {
                out[0] = if (cp == 0xFF5F) '(' else ')';
                return .{ .len = 1, .adv = 3 };
            }
        }
    }
    if (b0 >= 0xF0 and b0 <= 0xF4 and pos + 3 < text.len and text[pos + 1] & 0xC0 == 0x80 and text[pos + 2] & 0xC0 == 0x80 and text[pos + 3] & 0xC0 == 0x80) {
        const cp4: u32 = (@as(u32, b0 & 0x07) << 18) | (@as(u32, text[pos + 1] & 0x3F) << 12) | (@as(u32, text[pos + 2] & 0x3F) << 6) | (text[pos + 3] & 0x3F);
        if (cp4 < 0x10000 or cp4 > 0x10FFFF) {
            out[0] = b0;
            return .{ .len = 1, .adv = 1 };
        }
        if ((cp4 >= 0xE0100 and cp4 <= 0xE01EF) or (cp4 >= 0xE0020 and cp4 <= 0xE007F)) {
            return .{ .len = 0, .adv = 4 };
        }
        const folded4: ?u32 = if (case_sensitive) null else if (cp4 >= 0x10400 and cp4 <= 0x10427) cp4 + 0x28 else if (cp4 >= 0x104B0 and cp4 <= 0x104D3) cp4 + 0x28 else if (cp4 >= 0x118A0 and cp4 <= 0x118BF) cp4 + 0x20 else if (cp4 >= 0x10C80 and cp4 <= 0x10CB2) cp4 + 0x40 else if (cp4 >= 0x16E40 and cp4 <= 0x16E5F) cp4 + 0x20 else if (cp4 >= 0x1E900 and cp4 <= 0x1E921) cp4 + 0x22 else if ((cp4 >= 0x10570 and cp4 <= 0x1057A) or (cp4 >= 0x1057C and cp4 <= 0x1058A) or (cp4 >= 0x1058C and cp4 <= 0x10592)) cp4 + 0x27 else null;
        if (folded4) |fc| {
            out[0] = @intCast(0xF0 | (fc >> 18));
            out[1] = @intCast(0x80 | ((fc >> 12) & 0x3F));
            out[2] = @intCast(0x80 | ((fc >> 6) & 0x3F));
            out[3] = @intCast(0x80 | (fc & 0x3F));
            return .{ .len = 4, .adv = 4 };
        }
    }
    out[0] = b0;
    return .{ .len = 1, .adv = 1 };
}
const PdfSearchMatch = struct { start: usize, end: usize };
const PdfSearchIter = struct {
    hay: []const u8,
    needle: []const u8,
    fail: [*]const usize,
    case_sensitive: bool,
    ring_start: [*]usize,
    ring_end: [*]usize,
    pos: usize = 0,
    k: usize = 0,
    fed: usize = 0,
    prev_space: bool = true,
    pend: [4]u8 = .{ 0, 0, 0, 0 },
    pend_len: usize = 0,
    pend_idx: usize = 0,
    pend_start: usize = 0,
    pend_end: usize = 0,
    fn next(it: *PdfSearchIter) ?PdfSearchMatch {
        while (true) {
            var ch: u8 = 0;
            var orig_start: usize = 0;
            var orig_end: usize = 0;
            if (it.pend_idx < it.pend_len) {
                ch = it.pend[it.pend_idx];
                it.pend_idx += 1;
                orig_start = it.pend_start;
                orig_end = it.pend_end;
            } else {
                if (it.pos >= it.hay.len) return null;
                const dec = pdfSearchDecode(it.hay, it.pos, &it.pend, it.case_sensitive);
                if (dec.len == 0) {
                    it.pos += dec.adv;
                    continue;
                }
                it.pend_len = dec.len;
                it.pend_idx = 1;
                it.pend_start = it.pos;
                it.pos += dec.adv;
                it.pend_end = it.pos;
                ch = it.pend[0];
                orig_start = it.pend_start;
                orig_end = it.pend_end;
            }
            if (ch == ' ') {
                if (it.prev_space) continue;
                it.prev_space = true;
            } else {
                it.prev_space = false;
            }
            it.ring_start[it.fed % it.needle.len] = orig_start;
            it.ring_end[it.fed % it.needle.len] = orig_end;
            it.fed += 1;
            while (it.k > 0 and pdfSearchNorm(ch, it.case_sensitive) != pdfSearchNorm(it.needle[it.k], it.case_sensitive)) it.k = it.fail[it.k - 1];
            if (pdfSearchNorm(ch, it.case_sensitive) == pdfSearchNorm(it.needle[it.k], it.case_sensitive)) it.k += 1;
            if (it.k == it.needle.len) {
                it.k = it.fail[it.k - 1];
                return .{
                    .start = it.ring_start[(it.fed - it.needle.len) % it.needle.len],
                    .end = it.ring_end[(it.fed - 1) % it.needle.len],
                };
            }
        }
    }
};
fn pdfCountCp(text: []const u8, upto: usize) usize {
    var n: usize = 0;
    var i: usize = 0;
    const lim = @min(upto, text.len);
    while (i < lim) : (i += 1) {
        if ((text[i] & 0xC0) != 0x80) n += 1;
    }
    return n;
}
fn pdfItemPoint(item: *const PdfItem, text: []const u8, byte_off: usize, out_x: *f64, out_y: *f64) void {
    const frac = pdfItemFracAt(item, text, byte_off);
    out_x.* = item.x + (item.end_x - item.x) * frac;
    out_y.* = item.y + (item.end_y - item.y) * frac;
}
fn pdfSegmentRect(item: *const PdfItem, text: []const u8, lo: usize, hi: usize, rect: *[4]f64) void {
    var x1: f64 = 0;
    var y1: f64 = 0;
    var x2: f64 = 0;
    var y2: f64 = 0;
    pdfItemPoint(item, text, lo, &x1, &y1);
    pdfItemPoint(item, text, hi, &x2, &y2);
    const h = if (item.h > 0) item.h else 1;
    const dx = @abs(x2 - x1);
    const dy = @abs(y2 - y1);
    const vertical = dy > dx;
    rect[0] = @min(x1, x2) - (if (vertical) h / 2 else 0);
    rect[1] = @min(y1, y2) - h;
    rect[2] = dx + (if (vertical) h else 0);
    rect[3] = dy + h * 1.25;
    for (&rect.*) |*v| {
        if (!(v.* == v.*) or @abs(v.*) > 1e7) v.* = 0;
    }
}
fn pdfUtf8Boundary(text: []const u8, at: usize, forward: bool) usize {
    var i = @min(at, text.len);
    if (forward) {
        while (i < text.len and (text[i] & 0xC0) == 0x80) i += 1;
    } else {
        while (i > 0 and i < text.len and (text[i] & 0xC0) == 0x80) i -= 1;
    }
    return i;
}
export fn if_pdf_search_json(doc_in: ?*Pdf, query: ?[*:0]const u8, case_sensitive: c_int, max_results: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const start_len = out.len;
    const rc = searchJsonInner(doc_in, query, case_sensitive, max_results, out);
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
fn appendSkippedSentinel(out: *abi.Buf, first: *bool, start_page: usize, count: usize) c_int {
    var rc: c_int = abi.OK;
    if (!first.*) rc = if_buf_append_char(out, ',');
    first.* = false;
    if (rc == abi.OK) rc = if_buf_appendf(out, "{{\"page\":%zu,\"offset\":0,\"x\":0,\"y\":0,\"w\":0,\"h\":0,\"rects\":[],\"text\":\"\",\"skipped\":true,\"skippedCount\":%zu,\"skippedTo\":%zu,\"found\":false,\"counted\":false}}", start_page, count, start_page + count - 1);
    return rc;
}
fn searchJsonInner(doc_in: ?*Pdf, query: ?[*:0]const u8, case_sensitive: c_int, max_results: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    const q = abi.sliceZ(query);
    if (q.len == 0) return abi.ERR_INVALID;
    var q_nonspace = false;
    for (q) |ch| if (!pdfIsSpace(ch)) {
        q_nonspace = true;
    };
    if (!q_nonspace) return abi.ERR_INVALID;
    if (q.len > 4096) return abi.ERR_INVALID;
    var qbuf: [4096]u8 = undefined;
    var qn_len: usize = 0;
    {
        var pending_space = false;
        var qpos: usize = 0;
        while (qpos < q.len) {
            var decoded: [4]u8 = undefined;
            const dec = pdfSearchDecode(q, qpos, &decoded, case_sensitive != 0);
            qpos += dec.adv;
            var di: usize = 0;
            while (di < dec.len) : (di += 1) {
                const ch = decoded[di];
                if (ch == ' ') {
                    if (qn_len > 0) pending_space = true;
                } else {
                    if (pending_space) {
                        if (qn_len >= qbuf.len) return abi.ERR_INVALID;
                        qbuf[qn_len] = ' ';
                        qn_len += 1;
                        pending_space = false;
                    }
                    if (qn_len >= qbuf.len) return abi.ERR_INVALID;
                    qbuf[qn_len] = ch;
                    qn_len += 1;
                }
            }
        }
    }
    if (qn_len == 0) return abi.ERR_INVALID;
    const qn: []const u8 = qbuf[0..qn_len];
    const limit: usize = if (max_results <= 0) 1000 else @min(@as(usize, @intCast(max_results)), 100000);
    const fail_table: ?[*]usize = @ptrCast(@alignCast(c.malloc(qn.len * @sizeOf(usize))));
    if (fail_table == null) return abi.ERR_OOM;
    defer c.free(fail_table);
    pdfSearchBuildFail(qn, case_sensitive != 0, fail_table.?);
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    const out_start_len = out.len - 1;
    var first = true;
    var found: usize = 0;
    var truncated = false;
    var truncated_page: usize = 0;
    var output_capped = false;
    var pending_skip_start: usize = 0;
    var pending_skip_count: usize = 0;
    var page: usize = 0;
    while (page < doc.page_len and found < limit and !output_capped) : (page += 1) {
        var items: ?[*]PdfItem = null;
        var item_count: usize = 0;
        rc = loadPdfItems(doc, @intCast(page), &items, &item_count);
        if (rc != abi.OK) return rc;
        defer freePdfItems(items, item_count);
        var concat: abi.Buf = undefined;
        if_buf_init(&concat);
        defer if_buf_free(&concat);
        var total_bytes: usize = 0;
        var ii: usize = 0;
        while (ii < item_count) : (ii += 1) {
            total_bytes +|= items.?[ii].text.len +| 1;
            if (total_bytes > 33554432) break;
        }
        if (total_bytes > 33554432) {
            if (pending_skip_count == 0) pending_skip_start = page;
            pending_skip_count += 1;
            continue;
        }
        if (pending_skip_count > 0) {
            rc = appendSkippedSentinel(out, &first, pending_skip_start, pending_skip_count);
            if (rc != abi.OK) return rc;
            pending_skip_count = 0;
        }
        const span_starts: ?[*]usize = @ptrCast(@alignCast(c.malloc(@max(item_count, 1) * @sizeOf(usize))));
        const span_ends: ?[*]usize = @ptrCast(@alignCast(c.malloc(@max(item_count, 1) * @sizeOf(usize))));
        const span_items: ?[*]usize = @ptrCast(@alignCast(c.malloc(@max(item_count, 1) * @sizeOf(usize))));
        if (span_starts == null or span_ends == null or span_items == null) {
            c.free(span_starts);
            c.free(span_ends);
            c.free(span_items);
            return abi.ERR_OOM;
        }
        defer c.free(span_starts);
        defer c.free(span_ends);
        defer c.free(span_items);
        var span_count: usize = 0;
        var build_rc: c_int = abi.OK;
        var prev_nonempty: ?*PdfItem = null;
        ii = 0;
        while (ii < item_count and build_rc == abi.OK) : (ii += 1) {
            const item = &items.?[ii];
            const text: []const u8 = if (item.text.data) |d| d[0..item.text.len] else "";
            if (text.len == 0) continue;
            if (concat.len > 0) {
                if (prev_nonempty) |pv| {
                    const prev_text: []const u8 = if (pv.text.data) |d| d[0..pv.text.len] else "";
                    const sep = pdfItemSep(pv, item, prev_text, text);
                    if (sep != 0) {
                        build_rc = if_buf_append_char(&concat, sep);
                        if (build_rc != abi.OK) break;
                    }
                }
            }
            span_starts.?[span_count] = concat.len;
            span_ends.?[span_count] = concat.len + text.len;
            span_items.?[span_count] = ii;
            span_count += 1;
            build_rc = bufStr(&concat, text);
            prev_nonempty = item;
        }
        if (build_rc != abi.OK) return build_rc;
        const hay: []const u8 = if (concat.data) |d| d[0..concat.len] else "";
        const ring_start: ?[*]usize = @ptrCast(@alignCast(c.malloc(qn.len * @sizeOf(usize))));
        const ring_end: ?[*]usize = @ptrCast(@alignCast(c.malloc(qn.len * @sizeOf(usize))));
        if (ring_start == null or ring_end == null) {
            c.free(ring_start);
            c.free(ring_end);
            return abi.ERR_OOM;
        }
        defer c.free(ring_start);
        defer c.free(ring_end);
        var search_iter = PdfSearchIter{
            .hay = hay,
            .needle = qn,
            .fail = fail_table.?,
            .case_sensitive = case_sensitive != 0,
            .ring_start = ring_start.?,
            .ring_end = ring_end.?,
        };
        while (found < limit and !output_capped) {
            if (out.len - out_start_len > 64 * 1024 * 1024) {
                truncated = true;
                truncated_page = page;
                output_capped = true;
                break;
            }
            const match = search_iter.next() orelse break;
            const at = match.start;
            var lo = at;
            var hi = match.end;
            while (lo < hi and pdfSearchSpanAt(span_starts.?, span_ends.?, span_count, lo) == null) lo += 1;
            while (hi > lo and pdfSearchSpanAt(span_starts.?, span_ends.?, span_count, hi - 1) == null) hi -= 1;
            if (lo >= hi) continue;
            if (!first) rc = if_buf_append_char(out, ',');
            first = false;
            var first_rect: [4]f64 = .{ -1, -1, 0, 0 };
            var rects: abi.Buf = undefined;
            if_buf_init(&rects);
            defer if_buf_free(&rects);
            var rrc = if_buf_append_char(&rects, '[');
            var rect_first = true;
            var rect_count: usize = 0;
            var rects_truncated = false;
            var pos = lo;
            while (pos < hi and rrc == abi.OK) {
                const span_idx = pdfSearchSpanAt(span_starts.?, span_ends.?, span_count, pos) orelse {
                    pos += 1;
                    continue;
                };
                const cur_item: usize = span_items.?[span_idx];
                const seg_lo = pos - span_starts.?[span_idx];
                const seg_end = @min(hi, span_ends.?[span_idx]);
                var seg_hi = seg_end - span_starts.?[span_idx];
                pos = seg_end;
                const item = &items.?[cur_item];
                const text: []const u8 = if (item.text.data) |d| d[0..item.text.len] else "";
                seg_hi = pdfUtf8Boundary(text, @min(seg_hi, text.len), true);
                if (rect_count >= 4096) {
                    rects_truncated = true;
                    pos = hi;
                    break;
                }
                rect_count += 1;
                var rect: [4]f64 = undefined;
                pdfSegmentRect(item, text, seg_lo, seg_hi, &rect);
                if (rect_first) first_rect = rect;
                if (!rect_first) rrc = if_buf_append_char(&rects, ',');
                rect_first = false;
                if (rrc == abi.OK) rrc = if_buf_appendf(&rects, "{{\"x\":%g,\"y\":%g,\"w\":%g,\"h\":%g}}", rect[0], rect[1], rect[2], rect[3]);
            }
            if (rrc == abi.OK) rrc = if_buf_append_char(&rects, ']');
            if (rrc != abi.OK) return rrc;
            const ctx_lo = pdfUtf8Boundary(hay, if (at > 40) at - 40 else 0, false);
            const ctx_hi = pdfUtf8Boundary(hay, @min(hay.len, match.end + 40), true);
            const item_h_raw = items.?[span_items.?[pdfSearchSpanAt(span_starts.?, span_ends.?, span_count, lo).?]].h;
            const item_h = if (item_h_raw > 0 and item_h_raw < 1e7) item_h_raw else 1;
            var out_y = first_rect[1] + item_h;
            if (!(out_y == out_y) or @abs(out_y) > 1e7) out_y = 0;
            if (rc == abi.OK) rc = if_buf_appendf(out, "{{\"page\":%zu,\"offset\":%zu,\"x\":%g,\"y\":%g,\"w\":%g,\"h\":%g,\"rects\":", page, at, first_rect[0], out_y, first_rect[2], first_rect[3]);
            if (rc == abi.OK and rects.len > 0) rc = if_buf_append(out, rects.data, rects.len);
            if (rc == abi.OK and rects_truncated) rc = if_buf_append_str(out, ",\"rectsTruncated\":true");
            if (rc == abi.OK) rc = if_buf_append_str(out, ",\"text\":");
            if (rc == abi.OK) rc = escJson(out, hay[ctx_lo..ctx_hi]);
            if (rc == abi.OK) rc = if_buf_append_char(out, '}');
            if (rc != abi.OK) return rc;
            found += 1;
        }
        if (!output_capped and found >= limit and search_iter.next() != null) {
            truncated = true;
            truncated_page = page;
        }
    }
    if (pending_skip_count > 0) {
        rc = appendSkippedSentinel(out, &first, pending_skip_start, pending_skip_count);
        if (rc != abi.OK) return rc;
        pending_skip_count = 0;
    }
    if (truncated or (found >= limit and page < doc.page_len)) {
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc == abi.OK) rc = if_buf_appendf(out, "{{\"page\":%zu,\"offset\":0,\"x\":0,\"y\":0,\"w\":0,\"h\":0,\"rects\":[],\"text\":\"\",\"skipped\":true,\"truncated\":true,\"found\":false,\"counted\":false}}", if (truncated) truncated_page else if (page < doc.page_len) page else doc.page_len - 1);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ']');
}
export fn if_pdf_select_text(doc_in: ?*Pdf, page_index: c_int, x1: f64, y1: f64, x2: f64, y2: f64, out_text: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_text orelse return abi.ERR_INVALID;
    if (!(x1 == x1) or !(y1 == y1) or !(x2 == x2) or !(y2 == y2)) return abi.ERR_INVALID;
    if (@abs(x1) > 1e9 or @abs(y1) > 1e9 or @abs(x2) > 1e9 or @abs(y2) > 1e9) return abi.ERR_INVALID;
    var items: ?[*]PdfItem = null;
    var item_count: usize = 0;
    const rc = loadPdfItems(doc, page_index, &items, &item_count);
    if (rc != abi.OK) return rc;
    defer freePdfItems(items, item_count);
    const lo_x = @min(x1, x2);
    const hi_x = @max(x1, x2);
    const lo_y = @min(y1, y2);
    const hi_y = @max(y1, y2);
    var prev_sel: ?*PdfItem = null;
    var prev_sel_text: []const u8 = "";
    var wrote = false;
    var ii: usize = 0;
    while (ii < item_count) : (ii += 1) {
        const item = &items.?[ii];
        if (!(item.x == item.x) or !(item.y == item.y) or !(item.end_x == item.end_x) or !(item.end_y == item.end_y) or !(item.h == item.h)) continue;
        if (@abs(item.x) > 1e7 or @abs(item.y) > 1e7 or @abs(item.end_x) > 1e7 or @abs(item.end_y) > 1e7 or @abs(item.h) > 1e7) continue;
        const item_top = @min(item.y, item.end_y) - item.h;
        const item_bottom = @max(item.y, item.end_y);
        var item_left = @min(item.x, item.end_x);
        var item_right = @max(item.x, item.end_x);
        if (@abs(item.end_y - item.y) > @abs(item.end_x - item.x)) {
            const half = @max(item.h, 1) / 2;
            item_left -= half;
            item_right += half;
        }
        if (item_right < lo_x or item_left > hi_x) continue;
        if (item_top > hi_y or item_bottom < lo_y) continue;
        const text: []const u8 = if (item.text.data) |d| d[0..item.text.len] else "";
        if (text.len == 0) continue;
        var sub_lo: usize = 0;
        var sub_hi: usize = text.len;
        const span_x = item.end_x - item.x;
        const span_y = item.end_y - item.y;
        const vertical = @abs(span_y) > @abs(span_x);
        const partial = if (vertical) (lo_y > @min(item.y, item.end_y) or hi_y < @max(item.y, item.end_y)) else (lo_x > item_left or hi_x < item_right);
        if (partial and (@abs(span_x) > 0.001 or @abs(span_y) > 0.001)) {
            var f_lo: f64 = undefined;
            var f_hi: f64 = undefined;
            if (vertical) {
                f_lo = (lo_y - item.y) / span_y;
                f_hi = (hi_y - item.y) / span_y;
            } else {
                f_lo = (lo_x - item.x) / span_x;
                f_hi = (hi_x - item.x) / span_x;
            }
            if (f_lo > f_hi) {
                const t = f_lo;
                f_lo = f_hi;
                f_hi = t;
            }
            sub_lo = pdfItemByteAtFrac(item, text, f_lo, false);
            sub_hi = pdfItemByteAtFrac(item, text, f_hi, true);
            sub_lo = pdfUtf8Boundary(text, sub_lo, false);
            sub_hi = pdfUtf8Boundary(text, sub_hi, true);
            if (sub_lo >= sub_hi) continue;
        }
        if (wrote) {
            if (prev_sel) |pv| {
                const sep = pdfItemSep(pv, item, prev_sel_text, text[sub_lo..sub_hi]);
                if (sep != 0) {
                    const src = if_buf_append_char(out, sep);
                    if (src != abi.OK) return src;
                }
            }
        }
        const trc = bufStr(out, text[sub_lo..sub_hi]);
        if (trc != abi.OK) return trc;
        wrote = true;
        prev_sel = item;
        prev_sel_text = text[sub_lo..sub_hi];
    }
    return abi.OK;
}
export fn if_pdf_zoom_scale(doc_in: ?*Pdf, page_index: c_int, mode: c_int, viewport_w: f64, viewport_h: f64, current: f64, out_scale: ?*f64) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_scale orelse return abi.ERR_INVALID;
    const obj = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    var box: [4]f64 = undefined;
    pageBox(doc, obj, &box);
    var page_w = box[2] - box[0];
    var page_h = box[3] - box[1];
    const rotate = pageRotate(doc, obj);
    if (rotate == 90 or rotate == 270) {
        const tmp = page_w;
        page_w = page_h;
        page_h = tmp;
    }
    if (!(page_w > 0) or !(page_h > 0)) return abi.ERR_INVALID;
    var scale: f64 = 1;
    switch (mode) {
        0 => scale = 1,
        1 => {
            if (!(viewport_w > 0)) return abi.ERR_INVALID;
            scale = viewport_w / page_w;
        },
        2 => {
            if (!(viewport_w > 0) or !(viewport_h > 0)) return abi.ERR_INVALID;
            scale = @min(viewport_w / page_w, viewport_h / page_h);
        },
        3 => scale = (if (current > 0) current else 1) * 1.25,
        4 => scale = (if (current > 0) current else 1) / 1.25,
        5 => {
            if (!(viewport_h > 0)) return abi.ERR_INVALID;
            scale = viewport_h / page_h;
        },
        else => return abi.ERR_INVALID,
    }
    out.* = @min(@max(scale, 0.1), 16);
    return abi.OK;
}
fn paintAnnotFallback(ctx: *RenderCtx, dict: []const u8, base: Mat) void {
    const doc = ctx.doc;
    var subtype: []const u8 = "";
    if (dictValueSpan(dict, "Subtype")) |v| subtype = nameOf(resolve(doc, v));
    var rect: [4]f64 = .{ 0, 0, 0, 0 };
    if (dictValueSpan(dict, "Rect")) |v| _ = arrayNumbers(doc, v, &rect, 4);
    const rx1 = @min(rect[0], rect[2]);
    const rx2 = @max(rect[0], rect[2]);
    const ry1 = @min(rect[1], rect[3]);
    const ry2 = @max(rect[1], rect[3]);
    var color: [3]f64 = .{ 0, 0, 0 };
    annotColorOf(doc, dict, subtype, &color);
    var opacity: f64 = 1;
    if (dictValueSpan(dict, "CA")) |v| opacity = clampUnit(parseNumber(trim(resolve(doc, v))));
    if (eq(subtype, "Highlight") and dictValueSpan(dict, "CA") == null) opacity = 0.4;
    const blend = color;
    const lw = annotLineWidthOf(doc, dict);
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    defer if_buf_free(&content);
    var rc = abi.OK;
    if (eq(subtype, "Highlight") or eq(subtype, "Underline") or eq(subtype, "StrikeOut") or eq(subtype, "Squiggly")) {
        var quads: [256]f64 = @splat(0);
        var nq: usize = 0;
        if (dictValueSpan(dict, "QuadPoints")) |v| nq = arrayNumbers(doc, v, &quads, 256);
        if (nq < 8) {
            quads[0] = rx1;
            quads[1] = ry2;
            quads[2] = rx2;
            quads[3] = ry2;
            quads[4] = rx1;
            quads[5] = ry1;
            quads[6] = rx2;
            quads[7] = ry1;
            nq = 8;
        }
        var i: usize = 0;
        while (rc == abi.OK and i + 7 < nq) : (i += 8) {
            const qx1 = @min(@min(quads[i], quads[i + 2]), @min(quads[i + 4], quads[i + 6]));
            const qx2 = @max(@max(quads[i], quads[i + 2]), @max(quads[i + 4], quads[i + 6]));
            const qy1 = @min(@min(quads[i + 1], quads[i + 3]), @min(quads[i + 5], quads[i + 7]));
            const qy2 = @max(@max(quads[i + 1], quads[i + 3]), @max(quads[i + 5], quads[i + 7]));
            if (eq(subtype, "Highlight")) {
                rc = if_buf_appendf(&content, "q %g %g %g rg %g %g %g %g re f Q\n", blend[0], blend[1], blend[2], qx1, qy1, qx2 - qx1, qy2 - qy1);
            } else if (eq(subtype, "Underline")) {
                rc = if_buf_appendf(&content, "q %g %g %g RG %g w %g %g m %g %g l S Q\n", blend[0], blend[1], blend[2], lw, qx1, qy1 + lw / 2, qx2, qy1 + lw / 2);
            } else if (eq(subtype, "StrikeOut")) {
                rc = if_buf_appendf(&content, "q %g %g %g RG %g w %g %g m %g %g l S Q\n", blend[0], blend[1], blend[2], lw, qx1, (qy1 + qy2) / 2, qx2, (qy1 + qy2) / 2);
            } else {
                rc = if_buf_appendf(&content, "q %g %g %g RG %g w %g %g m", blend[0], blend[1], blend[2], lw, qx1, qy1 + lw);
                var x = qx1;
                var up = true;
                while (rc == abi.OK and x < qx2) {
                    x = @min(x + 4, qx2);
                    const y: f64 = if (up) qy1 + lw + 2 else qy1 + lw;
                    up = !up;
                    rc = if_buf_appendf(&content, " %g %g l", x, y);
                }
                if (rc == abi.OK) rc = if_buf_append_str(&content, " S Q\n");
            }
        }
    } else if (eq(subtype, "Square") or eq(subtype, "FreeText")) {
        if (dictValueSpan(dict, "IC")) |v| {
            var interior: [3]f64 = .{ 0, 0, 0 };
            if (arrayNumbers(doc, v, &interior, 3) >= 3) {
                rc = if_buf_appendf(&content, "q %g %g %g rg %g %g %g %g re f Q\n", clampUnit(interior[0]), clampUnit(interior[1]), clampUnit(interior[2]), rx1, ry1, rx2 - rx1, ry2 - ry1);
            }
        }
        if (rc == abi.OK) rc = if_buf_appendf(&content, "q %g %g %g RG %g w %g %g %g %g re S Q\n", blend[0], blend[1], blend[2], lw, rx1 + lw / 2, ry1 + lw / 2, @max(rx2 - rx1 - lw, 0), @max(ry2 - ry1 - lw, 0));
    } else if (eq(subtype, "Circle")) {
        const rx = @max((rx2 - rx1 - lw) / 2, 0);
        const ry = @max((ry2 - ry1 - lw) / 2, 0);
        const cx = (rx1 + rx2) / 2;
        const cy = (ry1 + ry2) / 2;
        const k = 0.5522847498;
        rc = if_buf_appendf(&content, "q %g %g %g RG %g w %g %g m %g %g %g %g %g %g c %g %g %g %g %g %g c %g %g %g %g %g %g c %g %g %g %g %g %g c S Q\n", blend[0], blend[1], blend[2], lw, cx + rx, cy, cx + rx, cy + k * ry, cx + k * rx, cy + ry, cx, cy + ry, cx - k * rx, cy + ry, cx - rx, cy + k * ry, cx - rx, cy, cx - rx, cy - k * ry, cx - k * rx, cy - ry, cx, cy - ry, cx + k * rx, cy - ry, cx + rx, cy - k * ry, cx + rx, cy);
    } else if (eq(subtype, "Line")) {
        var line_pts: [4]f64 = .{ rx1, ry1, rx2, ry2 };
        if (dictValueSpan(dict, "L")) |v| _ = arrayNumbers(doc, v, &line_pts, 4);
        rc = if_buf_appendf(&content, "q %g %g %g RG %g w %g %g m %g %g l S Q\n", blend[0], blend[1], blend[2], lw, line_pts[0], line_pts[1], line_pts[2], line_pts[3]);
    } else if (eq(subtype, "Ink")) {
        if (dictValueSpan(dict, "InkList")) |v| {
            const body = resolve(doc, v);
            var pos: usize = 0;
            var depth: i32 = 0;
            var in_stroke = false;
            var pending: [2]f64 = .{ 0, 0 };
            var npending: usize = 0;
            var points: usize = 0;
            while (rc == abi.OK and pos < body.len) {
                skipWs(body, &pos);
                if (pos >= body.len) break;
                if (body[pos] == '[') {
                    depth += 1;
                    pos += 1;
                    continue;
                }
                if (body[pos] == ']') {
                    depth -= 1;
                    pos += 1;
                    if (depth <= 1 and in_stroke) {
                        rc = if_buf_append_str(&content, " S Q\n");
                        in_stroke = false;
                        npending = 0;
                    }
                    continue;
                }
                const tok = readToken(body, &pos);
                if (tok.len == 0) break;
                if (!((tok[0] >= '0' and tok[0] <= '9') or tok[0] == '-' or tok[0] == '+' or tok[0] == '.')) continue;
                pending[npending] = parseNumber(tok);
                npending += 1;
                if (npending == 2) {
                    npending = 0;
                    points += 1;
                    if (points > 8192) break;
                    if (!in_stroke) {
                        rc = if_buf_appendf(&content, "q %g %g %g RG %g w 1 J 1 j %g %g m", blend[0], blend[1], blend[2], lw, pending[0], pending[1]);
                        in_stroke = true;
                    } else {
                        rc = if_buf_appendf(&content, " %g %g l", pending[0], pending[1]);
                    }
                }
            }
            if (rc == abi.OK and in_stroke) rc = if_buf_append_str(&content, " S Q\n");
        }
    } else if (eq(subtype, "Polygon") or eq(subtype, "PolyLine")) {
        var numbers: [8192]f64 = undefined;
        var count: usize = 0;
        if (dictValueSpan(dict, "Vertices")) |v| count = arrayNumbers(doc, v, &numbers, 8192);
        if (count >= 4) {
            var interior: [3]f64 = .{ 0, 0, 0 };
            var has_ic = false;
            if (dictValueSpan(dict, "IC")) |v| has_ic = arrayNumbers(doc, v, &interior, 3) >= 3;
            rc = if_buf_appendf(&content, "q %g %g %g RG %g w 1 J 1 j %g %g m", blend[0], blend[1], blend[2], lw, numbers[0], numbers[1]);
            var i: usize = 2;
            while (rc == abi.OK and i + 1 < count) : (i += 2) {
                rc = if_buf_appendf(&content, " %g %g l", numbers[i], numbers[i + 1]);
            }
            if (rc == abi.OK) {
                if (eq(subtype, "Polygon") and has_ic) {
                    rc = if_buf_appendf(&content, " h %g %g %g rg B Q\n", clampUnit(interior[0]), clampUnit(interior[1]), clampUnit(interior[2]));
                } else if (eq(subtype, "Polygon")) {
                    rc = if_buf_append_str(&content, " h S Q\n");
                } else {
                    rc = if_buf_append_str(&content, " S Q\n");
                }
            }
        }
    } else if (eq(subtype, "Caret")) {
        const mx = (rx1 + rx2) / 2;
        rc = if_buf_appendf(&content, "q %g %g %g rg %g %g m %g %g l %g %g l h f Q\n", blend[0], blend[1], blend[2], mx, ry1, rx1, ry2, rx2, ry2);
    } else if (eq(subtype, "Stamp")) {
        rc = if_buf_appendf(&content, "q %g %g %g RG %g w %g %g %g %g re S Q\n", blend[0], blend[1], blend[2], @max(lw, 1.5), rx1 + 1, ry1 + 1, @max(rx2 - rx1 - 2, 0), @max(ry2 - ry1 - 2, 0));
    } else if (eq(subtype, "FileAttachment") or eq(subtype, "Sound")) {
        rc = if_buf_appendf(&content, "q 1 0.95 0.6 rg %g %g %g %g re f %g %g %g RG %g w %g %g %g %g re S %g %g m %g %g l S Q\n", rx1, ry1, rx2 - rx1, ry2 - ry1, blend[0], blend[1], blend[2], lw, rx1, ry1, rx2 - rx1, ry2 - ry1, rx1, ry2, rx2, ry1);
    } else if (eq(subtype, "Text")) {
        rc = if_buf_appendf(&content, "q 1 0.95 0.6 rg %g %g %g %g re f %g %g %g RG %g w %g %g %g %g re S Q\n", rx1, ry1, rx2 - rx1, ry2 - ry1, blend[0], blend[1], blend[2], lw, rx1, ry1, rx2 - rx1, ry2 - ry1);
    } else {
        return;
    }
    if (rc != abi.OK or content.len == 0) return;
    var full: abi.Buf = undefined;
    if_buf_init(&full);
    defer if_buf_free(&full);
    var resources = ctx.resources;
    var res_buf: [160]u8 = undefined;
    if (opacity < 1) {
        if (if_buf_append_str(&full, "/GSa gs\n") != abi.OK) return;
        const rn = c.snprintf(&res_buf, res_buf.len, "<< /ExtGState << /GSa << /Type /ExtGState /ca %g /CA %g >> >> >>", opacity, opacity);
        if (rn > 0) resources = res_buf[0..@min(@as(usize, @intCast(rn)), res_buf.len - 1)];
    }
    if (if_buf_append(&full, content.data, content.len) != abi.OK) return;
    const content_s: []const u8 = if (full.data) |d| d[0..full.len] else "";
    ctx.depth += 1;
    interpretContent(ctx, content_s, resources, base);
    ctx.depth -= 1;
    if (eq(subtype, "FreeText") or eq(subtype, "Stamp")) drawAnnotText(ctx, dict, subtype, rx1, ry1, rx2, ry2, base, opacity);
}
fn drawAnnotGlyph(cv: *Canvas, cp: u32, dev_x: f64, dev_y: f64, dev_size: f64, col: Color) bool {
    annotFontLock();
    defer annotFontUnlock();
    const font = annot_font orelse return false;
    const gid = if_font_glyph_id(font, cp);
    if (gid == 0 or !(dev_size > 0)) return false;
    var bitmap: GlyphBitmap = undefined;
    _ = c.memset(&bitmap, 0, @sizeOf(GlyphBitmap));
    defer if_font_bitmap_free(&bitmap);
    if (if_font_rasterize_glyph(font, gid, @floatCast(dev_size), 0, &bitmap) != abi.OK or bitmap.pixels == null) return false;
    var gy: c_int = 0;
    while (gy < bitmap.height) : (gy += 1) {
        var gx: c_int = 0;
        while (gx < bitmap.width) : (gx += 1) {
            const alpha = bitmap.pixels.?[@as(usize, @intCast(gy)) * @as(usize, @intCast(bitmap.stride)) + @as(usize, @intCast(gx))];
            if (alpha > 0) {
                var gc = col;
                gc.a = @truncate(@as(u32, col.a) * alpha / 255);
                canvasBlend(cv, @as(c_int, @intFromFloat(dev_x)) + bitmap.left + gx, @as(c_int, @intFromFloat(dev_y)) - bitmap.top + gy, gc);
            }
        }
    }
    return true;
}
fn drawAnnotText(ctx: *RenderCtx, dict: []const u8, subtype: []const u8, rx1: f64, ry1: f64, rx2: f64, ry2: f64, base: Mat, opacity: f64) void {
    const cv = ctx.canvas orelse return;
    const doc = ctx.doc;
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    var have = false;
    if (dictValueSpan(dict, "Contents")) |v| have = stringValue(doc, v, &raw);
    if ((!have or raw.len == 0) and eq(subtype, "Stamp")) {
        if (dictValueSpan(dict, "Name")) |v| have = stringValue(doc, v, &raw);
    }
    if (!have or raw.len == 0) return;
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
    if (pdfDocStringToUtf8(raw_s, &text) != abi.OK or text.len == 0) return;
    const text_s: []const u8 = if (text.data) |d| d[0..text.len] else "";
    var font_size: f64 = 12;
    var tcolor: [3]f64 = .{ 0, 0, 0 };
    if (eq(subtype, "Stamp")) {
        var c3: [3]f64 = .{ 0, 0, 0 };
        annotColorOf(doc, dict, subtype, &c3);
        tcolor = c3;
    }
    if (dictValueSpan(dict, "DA")) |dv| {
        var da: abi.Buf = undefined;
        if_buf_init(&da);
        defer if_buf_free(&da);
        if (stringValue(doc, dv, &da) and da.len > 0) {
            const da_s: []const u8 = if (da.data) |d| d[0..da.len] else "";
            var nums: [4]f64 = @splat(0);
            var nnums: usize = 0;
            var pos: usize = 0;
            while (pos < da_s.len) {
                const tok = readToken(da_s, &pos);
                if (tok.len == 0) break;
                if ((tok[0] >= '0' and tok[0] <= '9') or tok[0] == '-' or tok[0] == '+' or tok[0] == '.') {
                    if (nnums < 4) {
                        nums[nnums] = parseNumber(tok);
                        nnums += 1;
                    }
                } else if (eq(tok, "Tf")) {
                    if (nnums >= 1 and nums[nnums - 1] > 0) font_size = nums[nnums - 1];
                    nnums = 0;
                } else if (eq(tok, "rg") and nnums >= 3) {
                    tcolor = .{ clampUnit(nums[nnums - 3]), clampUnit(nums[nnums - 2]), clampUnit(nums[nnums - 1]) };
                    nnums = 0;
                } else if (eq(tok, "g") and nnums >= 1) {
                    const g = clampUnit(nums[nnums - 1]);
                    tcolor = .{ g, g, g };
                    nnums = 0;
                } else if (eq(tok, "k") and nnums >= 4) {
                    const kk = clampUnit(nums[3]);
                    tcolor = .{ (1 - clampUnit(nums[0])) * (1 - kk), (1 - clampUnit(nums[1])) * (1 - kk), (1 - clampUnit(nums[2])) * (1 - kk) };
                    nnums = 0;
                } else if (tok[0] != '/') {
                    nnums = 0;
                }
            }
        }
    }
    if (!(font_size > 0) or font_size > 512) font_size = 12;
    var align_q: i64 = if (eq(subtype, "Stamp")) 1 else 0;
    if (dictValueSpan(dict, "Q")) |qv| align_q = parseInt(trim(resolve(doc, qv)));
    const scale = @sqrt(@abs(base.a * base.d - base.b * base.cc));
    if (!(scale > 0)) return;
    const dev_size = font_size * scale;
    const col = Color{ .r = clampByte(tcolor[0]), .g = clampByte(tcolor[1]), .b = clampByte(tcolor[2]), .a = clampByte(opacity) };
    const pad: f64 = 2;
    const avail_w = @max(rx2 - rx1 - pad * 2, font_size);
    var line_y = ry2 - pad - font_size;
    var i: usize = 0;
    while (i < text_s.len and line_y >= ry1) {
        const line_start = i;
        var line_w: f64 = 0;
        var last_break: usize = 0;
        var last_break_w: f64 = 0;
        while (i < text_s.len) {
            const cp_len = utf8Len(text_s[i]);
            const cp = firstCodepoint(text_s[i..@min(i + cp_len, text_s.len)]);
            if (cp == '\n' or cp == '\r') break;
            const adv = if (cp >= 0x1100) font_size else font_size * 0.6;
            if (line_w + adv > avail_w and i > line_start) break;
            line_w += adv;
            i += cp_len;
            if (cp == ' ') {
                last_break = i;
                last_break_w = line_w;
            }
        }
        var line_end = i;
        if (i < text_s.len and text_s[i] != '\n' and text_s[i] != '\r' and last_break > line_start) {
            line_end = last_break;
            line_w = last_break_w;
            i = last_break;
        }
        var x = rx1 + pad;
        if (align_q == 1) x = rx1 + @max((rx2 - rx1 - line_w) / 2, pad);
        if (align_q == 2) x = rx2 - pad - line_w;
        var j = line_start;
        var cx = x;
        while (j < line_end) {
            const cp_len = utf8Len(text_s[j]);
            const cp = firstCodepoint(text_s[j..@min(j + cp_len, text_s.len)]);
            const adv = if (cp >= 0x1100) font_size else font_size * 0.6;
            if (cp != ' ' and cp != 0) {
                var dev_x: f64 = 0;
                var dev_y: f64 = 0;
                matPoint(base, cx, line_y, &dev_x, &dev_y);
                if (!drawAnnotGlyph(cv, cp, dev_x, dev_y, dev_size, col)) drawGlyphFallback(cv, cp, dev_x, dev_y, dev_size, col, 0, 100);
            }
            cx += adv;
            j += cp_len;
        }
        if (i < text_s.len and (text_s[i] == '\n' or text_s[i] == '\r')) {
            i += 1;
            if (i < text_s.len and text_s[i] == '\n') i += 1;
        }
        line_y -= font_size * 1.2;
    }
}
fn utf8Len(b: u8) usize {
    if (b >= 0xF0) return 4;
    if (b >= 0xE0) return 3;
    if (b >= 0xC0) return 2;
    return 1;
}
fn paintAnnotAppearances(ctx: *RenderCtx, page: *Obj, base: Mat) void {
    const doc = ctx.doc;
    const annots_value = inheritedValue(doc, page, "Annots") orelse return;
    const resolved = resolve(doc, annots_value);
    var pos: usize = 0;
    var painted: usize = 0;
    while (pos < resolved.len) {
        if (painted >= 8192) break;
        const tok = readToken(resolved, &pos);
        if (tok.len == 0) break;
        if (!isIntegerToken(tok)) continue;
        const save = pos;
        const gen_tok = readToken(resolved, &pos);
        const r_tok = readToken(resolved, &pos);
        if (!isIntegerToken(gen_tok) or !eq(r_tok, "R")) {
            pos = save;
            continue;
        }
        const annot = pdfFind(doc, @intCast(parseInt(tok))) orelse continue;
        painted += 1;
        const dict = dictOf(doc, annot.body);
        const flags: i64 = if (dictValueSpan(dict, "F")) |fv| parseInt(trim(resolve(doc, fv))) else 0;
        if (flags & 1 != 0 or flags & 2 != 0) continue;
        if (ctx.annot_mode == 1) {
            if (flags & 4 == 0) continue;
        } else if (flags & 32 != 0) continue;
        const ap_value = dictValueSpan(dict, "AP") orelse {
            paintAnnotFallback(ctx, dict, base);
            continue;
        };
        const ap_dict = dictOf(doc, ap_value);
        const n_value = dictValueSpan(ap_dict, "N") orelse {
            paintAnnotFallback(ctx, dict, base);
            continue;
        };
        var stream_obj: ?*Obj = null;
        if (refOf(n_value)) |num| {
            stream_obj = pdfFind(doc, num);
        } else {
            const n_dict = dictOf(doc, n_value);
            const as_name = nameOf(resolve(doc, dictValueSpan(dict, "AS") orelse ""));
            if (as_name.len > 0) {
                if (dictValueSpan(n_dict, as_name)) |state_value| {
                    if (refOf(state_value)) |num| stream_obj = pdfFind(doc, num);
                }
            }
        }
        const form = stream_obj orelse {
            paintAnnotFallback(ctx, dict, base);
            continue;
        };
        var rect: [4]f64 = .{ 0, 0, 0, 0 };
        if (dictValueSpan(dict, "Rect")) |rv| _ = arrayNumbers(doc, rv, &rect, 4);
        const form_dict = dictOf(doc, form.body);
        var bbox: [4]f64 = .{ 0, 0, rect[2] - rect[0], rect[3] - rect[1] };
        if (dictValueSpan(form_dict, "BBox")) |bv| _ = arrayNumbers(doc, bv, &bbox, 4);
        var matrix: [6]f64 = .{ 1, 0, 0, 1, 0, 0 };
        if (dictValueSpan(form_dict, "Matrix")) |mv| _ = arrayNumbers(doc, mv, &matrix, 6);
        var content: abi.Buf = undefined;
        if_buf_init(&content);
        defer if_buf_free(&content);
        if (streamData(doc, form, &content) != abi.OK) continue;
        const resources = if (dictValueSpan(form_dict, "Resources")) |rv| rv else ctx.resources;
        const form_mat = Mat{ .a = matrix[0], .b = matrix[1], .cc = matrix[2], .d = matrix[3], .e = matrix[4], .f = matrix[5] };
        const translate = Mat{ .a = 1, .b = 0, .cc = 0, .d = 1, .e = @min(rect[0], rect[2]) - bbox[0], .f = @min(rect[1], rect[3]) - bbox[1] };
        const total = matMul(matMul(form_mat, translate), base);
        const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
        ctx.depth += 1;
        interpretContent(ctx, content_s, resources, total);
        ctx.depth -= 1;
        var subtype: []const u8 = "";
        if (dictValueSpan(dict, "Subtype")) |v| subtype = nameOf(resolve(doc, v));
        if ((eq(subtype, "FreeText") or eq(subtype, "Stamp")) and indexOf(content_s, "Tj") == null and indexOf(content_s, "TJ") == null) {
            var opacity: f64 = 1;
            if (dictValueSpan(dict, "CA")) |v| opacity = clampUnit(parseNumber(trim(resolve(doc, v))));
            drawAnnotText(ctx, dict, subtype, @min(rect[0], rect[2]), @min(rect[1], rect[3]), @max(rect[0], rect[2]), @max(rect[1], rect[3]), base, opacity);
        }
    }
}
export fn if_pdf_render_page(doc_in: ?*Pdf, page_index: c_int, scale: f64, out_rgba: ?*?[*]u8, out_w: ?*c_int, out_h: ?*c_int) callconv(.c) c_int {
    return renderPageMode(doc_in, page_index, scale, 0, out_rgba, out_w, out_h);
}
fn renderPageMode(doc_in: ?*Pdf, page_index: c_int, scale: f64, mode: c_int, out_rgba: ?*?[*]u8, out_w: ?*c_int, out_h: ?*c_int) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const obj = pageObj(doc, page_index) orelse return abi.ERR_NOT_FOUND;
    if (!(scale > 0) or scale > 16) return abi.ERR_INVALID;
    var box: [4]f64 = undefined;
    pageBox(doc, obj, &box);
    const rotate = pageRotate(doc, obj);
    var page_w = box[2] - box[0];
    var page_h = box[3] - box[1];
    if (rotate == 90 or rotate == 270) {
        const tmp = page_w;
        page_w = page_h;
        page_h = tmp;
    }
    const w: c_int = @intFromFloat(@ceil(page_w * scale));
    const h: c_int = @intFromFloat(@ceil(page_h * scale));
    if (w <= 0 or h <= 0 or w > 20000 or h > 20000) return abi.ERR_INVALID;
    const total = @as(usize, @intCast(w)) * @as(usize, @intCast(h));
    if (total > 64 * 1024 * 1024) return abi.ERR_INVALID;
    const pixels = abi.allocBytes(total * 4) orelse return abi.ERR_OOM;
    var pi: usize = 0;
    while (pi < total) : (pi += 1) {
        pixels[pi * 4] = 255;
        pixels[pi * 4 + 1] = 255;
        pixels[pi * 4 + 2] = 255;
        pixels[pi * 4 + 3] = 255;
    }
    var canvas = Canvas{ .w = w, .h = h, .pixels = pixels, .clip = null };
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    defer if_buf_free(&content);
    const rc = pageContent(doc, obj, &content);
    if (rc != abi.OK) {
        c.free(pixels);
        return rc;
    }
    const resources = inheritedValue(doc, obj, "Resources") orelse "";
    const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
    const orig_w = box[2] - box[0];
    const orig_h = box[3] - box[1];
    var base = Mat{ .a = scale, .b = 0, .cc = 0, .d = -scale, .e = -box[0] * scale, .f = (box[1] + orig_h) * scale };
    if (rotate == 90) {
        base = .{ .a = 0, .b = scale, .cc = scale, .d = 0, .e = -box[1] * scale, .f = -box[0] * scale };
    } else if (rotate == 180) {
        base = .{ .a = -scale, .b = 0, .cc = 0, .d = scale, .e = (box[0] + orig_w) * scale, .f = -box[1] * scale };
    } else if (rotate == 270) {
        base = .{ .a = 0, .b = -scale, .cc = -scale, .d = 0, .e = (box[1] + orig_h) * scale, .f = (box[0] + orig_w) * scale };
    }
    var ctx = RenderCtx{ .doc = doc, .canvas = &canvas, .resources = resources, .text_out = null, .items_json = null, .items_first = true, .page_height = orig_h, .depth = 0, .annot_mode = mode };
    interpretContent(&ctx, content_s, resources, base);
    paintAnnotAppearances(&ctx, obj, base);
    if (out_rgba) |p| p.* = pixels else c.free(pixels);
    if (out_w) |p| p.* = w;
    if (out_h) |p| p.* = h;
    return abi.OK;
}
export fn if_pdf_render_page_png(doc_in: ?*Pdf, page_index: c_int, scale: f64, out_png: ?*abi.Buf) callconv(.c) c_int {
    return renderPagePngMode(doc_in, page_index, scale, 0, out_png);
}
fn renderPagePngMode(doc_in: ?*Pdf, page_index: c_int, scale: f64, mode: c_int, out_png: ?*abi.Buf) c_int {
    const out = out_png orelse return abi.ERR_INVALID;
    var rgba: ?[*]u8 = null;
    var w: c_int = 0;
    var h: c_int = 0;
    const rc = renderPageMode(doc_in, page_index, scale, mode, &rgba, &w, &h);
    if (rc != abi.OK) return rc;
    defer c.free(rgba);
    var png_data: ?[*]u8 = null;
    var png_len: usize = 0;
    const rc2 = if_png_encode(rgba, w, h, &png_data, &png_len);
    if (rc2 != abi.OK) return rc2;
    defer c.free(png_data);
    if (png_len > 0) return if_buf_append(out, png_data, png_len);
    return abi.OK;
}
export fn if_pdf_page_html(doc_in: ?*Pdf, page_index: c_int, out_html: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_html orelse return abi.ERR_INVALID;
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    const rc = if_pdf_page_text(doc, page_index, &text);
    if (rc != abi.OK) return rc;
    var links: abi.Buf = undefined;
    if_buf_init(&links);
    defer if_buf_free(&links);
    _ = if_pdf_links_json(doc, page_index, &links);
    var r = if_buf_appendf(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title>Page %d</title><style>body{font-family:sans-serif;max-width:50em;margin:2em auto;padding:0 1em}pre{white-space:pre-wrap}</style></head><body><pre>", page_index + 1);
    if (r != abi.OK) return r;
    const text_s: []const u8 = if (text.data) |d| d[0..text.len] else "";
    for (text_s) |ch| {
        r = switch (ch) {
            '&' => if_buf_append_str(out, "&amp;"),
            '<' => if_buf_append_str(out, "&lt;"),
            '>' => if_buf_append_str(out, "&gt;"),
            else => if_buf_append_char(out, ch),
        };
        if (r != abi.OK) return r;
    }
    r = if_buf_append_str(out, "</pre><script>var links=");
    if (r == abi.OK and links.len > 0) r = if_buf_append(out, links.data, links.len);
    if (r == abi.OK) r = if_buf_append_str(out, ";</script></body></html>");
    return r;
}

fn evalPdfFunction(doc: *Pdf, func_value: []const u8, input: f64, out: *[4]f64) usize {
    const func = dictOf(doc, func_value);
    var ftype: c_int = 2;
    if (dictValueSpan(func, "FunctionType")) |v| ftype = @intCast(parseInt(trim(resolve(doc, v))));
    var domain: [2]f64 = .{ 0, 1 };
    if (dictValueSpan(func, "Domain")) |v| _ = arrayNumbers(doc, v, &domain, 2);
    const x = @min(@max(input, domain[0]), domain[1]);
    if (ftype == 3) {
        var bounds: [16]f64 = @splat(0);
        var encode: [32]f64 = @splat(0);
        var nb: usize = 0;
        if (dictValueSpan(func, "Bounds")) |v| nb = arrayNumbers(doc, v, &bounds, 16);
        if (dictValueSpan(func, "Encode")) |v| _ = arrayNumbers(doc, v, &encode, 32);
        var idx: usize = 0;
        while (idx < nb and x >= bounds[idx]) idx += 1;
        const lo = if (idx == 0) domain[0] else bounds[idx - 1];
        const hi = if (idx < nb) bounds[idx] else domain[1];
        var sub_input = x;
        if (hi > lo) {
            const e0 = encode[idx * 2];
            const e1 = encode[idx * 2 + 1];
            sub_input = e0 + (x - lo) * (e1 - e0) / (hi - lo);
        }
        if (dictValueSpan(func, "Functions")) |fv| {
            var refs: [17]c_int = @splat(0);
            const nrefs = arrayRefs(doc, fv, &refs, 17);
            if (idx < nrefs) {
                if (pdfFind(doc, refs[idx])) |obj| return evalPdfFunction(doc, obj.body, sub_input, out);
            }
        }
        out.* = .{ 0, 0, 0, 0 };
        return 3;
    }
    var c0: [4]f64 = .{ 0, 0, 0, 0 };
    var c1: [4]f64 = .{ 1, 1, 1, 1 };
    var count: usize = 3;
    var exponent: f64 = 1;
    if (dictValueSpan(func, "C0")) |v| count = arrayNumbers(doc, v, &c0, 4);
    if (dictValueSpan(func, "C1")) |v| _ = arrayNumbers(doc, v, &c1, 4);
    if (dictValueSpan(func, "N")) |v| exponent = parseNumber(trim(resolve(doc, v)));
    if (count == 0) count = 3;
    const t = if (domain[1] > domain[0]) (x - domain[0]) / (domain[1] - domain[0]) else 0;
    const f = pow(@min(@max(t, 0), 1), exponent);
    for (0..4) |i| out[i] = c0[i] + f * (c1[i] - c0[i]);
    return count;
}
fn paintShadingDict(ctx: *RenderCtx, gs: *GState, cv: *Canvas, dict: []const u8, ctm: Mat, alpha: u8) void {
    _ = gs;
    var shading_type: c_int = 2;
    if (dictValueSpan(dict, "ShadingType")) |v| shading_type = @intCast(parseInt(trim(resolve(ctx.doc, v))));
    var coords: [6]f64 = .{ 0, 0, 0, 0, 0, 0 };
    var coord_count: usize = 0;
    if (dictValueSpan(dict, "Coords")) |v| coord_count = arrayNumbers(ctx.doc, v, &coords, 6);
    if (coord_count < 4) return;
    var domain: [2]f64 = .{ 0, 1 };
    if (dictValueSpan(dict, "Domain")) |v| _ = arrayNumbers(ctx.doc, v, &domain, 2);
    var extend_start = false;
    var extend_end = false;
    if (dictValueSpan(dict, "Extend")) |v| {
        const resolved = resolve(ctx.doc, v);
        extend_start = indexOf(resolved, "true") != null and (indexOf(resolved, "false") == null or indexOf(resolved, "true").? < indexOf(resolved, "false").?);
        var true_count: usize = 0;
        var search: usize = 0;
        while (indexOf(resolved[search..], "true")) |rel| {
            true_count += 1;
            search += rel + 4;
        }
        extend_end = true_count >= 2 or (true_count == 1 and !extend_start);
    }
    const func_value = dictValueSpan(dict, "Function");
    var x0: f64 = 0;
    var y0: f64 = 0;
    var x1: f64 = 0;
    var y1: f64 = 0;
    if (shading_type == 3 and coord_count >= 6) {
        matPoint(ctm, coords[0], coords[1], &x0, &y0);
        matPoint(ctm, coords[3], coords[4], &x1, &y1);
    } else {
        matPoint(ctm, coords[0], coords[1], &x0, &y0);
        matPoint(ctm, coords[2], coords[3], &x1, &y1);
    }
    const dx = x1 - x0;
    const dy = y1 - y0;
    const len2 = dx * dx + dy * dy;
    const scale = sqrt(@abs(ctm.a * ctm.d - ctm.b * ctm.cc));
    var y: c_int = 0;
    while (y < cv.h) : (y += 1) {
        var x: c_int = 0;
        while (x < cv.w) : (x += 1) {
            var t: f64 = 0;
            if (shading_type == 3) {
                const r0 = if (coord_count >= 6) coords[2] * scale else 0;
                const r1 = if (coord_count >= 6) coords[5] * scale else 1;
                const px = @as(f64, @floatFromInt(x)) + 0.5;
                const py = @as(f64, @floatFromInt(y)) + 0.5;
                const ddx = px - x1;
                const ddy = py - y1;
                const dist = sqrt(ddx * ddx + ddy * ddy);
                t = if (r1 > r0) (dist - r0) / (r1 - r0) else 1;
            } else {
                t = if (len2 > 0) ((@as(f64, @floatFromInt(x)) + 0.5 - x0) * dx + (@as(f64, @floatFromInt(y)) + 0.5 - y0) * dy) / len2 else 0;
            }
            if (t < 0 and !extend_start) continue;
            if (t > 1 and !extend_end) continue;
            const clamped = @min(@max(t, 0), 1);
            const input = domain[0] + clamped * (domain[1] - domain[0]);
            var comps: [4]f64 = .{ 0, 0, 0, 0 };
            var comp_count: usize = 3;
            if (func_value) |fv| comp_count = evalPdfFunction(ctx.doc, fv, input, &comps);
            var col = Color{ .r = 0, .g = 0, .b = 0, .a = alpha };
            if (comp_count == 1) {
                col.r = clampByte(comps[0]);
                col.g = col.r;
                col.b = col.r;
            } else if (comp_count == 4) {
                col.r = clampByte((1 - comps[0]) * (1 - comps[3]));
                col.g = clampByte((1 - comps[1]) * (1 - comps[3]));
                col.b = clampByte((1 - comps[2]) * (1 - comps[3]));
            } else {
                col.r = clampByte(comps[0]);
                col.g = clampByte(comps[1]);
                col.b = clampByte(comps[2]);
            }
            canvasBlend(cv, x, y, col);
        }
    }
}
fn computeSMask(ctx: *RenderCtx, gs: *GState, value: []const u8) ?[*]u8 {
    const cv = ctx.canvas orelse return null;
    const dict = dictOf(ctx.doc, value);
    var subtype: []const u8 = "Alpha";
    if (dictValueSpan(dict, "S")) |v| subtype = nameOf(resolve(ctx.doc, v));
    const g_value = dictValueSpan(dict, "G") orelse return null;
    const num = refOf(g_value) orelse return null;
    const obj = pdfFind(ctx.doc, num) orelse return null;
    const form_dict = dictOf(ctx.doc, obj.body);
    var decoded: abi.Buf = undefined;
    if_buf_init(&decoded);
    defer if_buf_free(&decoded);
    if (streamData(ctx.doc, obj, &decoded) != abi.OK) return null;
    const data: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
    var matrix = matIdentity();
    if (dictValueSpan(form_dict, "Matrix")) |mv| {
        var nums: [6]f64 = undefined;
        if (arrayNumbers(ctx.doc, mv, &nums, 6) == 6) matrix = .{ .a = nums[0], .b = nums[1], .cc = nums[2], .d = nums[3], .e = nums[4], .f = nums[5] };
    }
    const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
    const pixels = abi.allocBytes(total * 4) orelse return null;
    defer c.free(pixels);
    _ = c.memset(pixels, 0, total * 4);
    if (eq(subtype, "Luminosity")) {
        if (dictValueSpan(dict, "BC")) |bcv| {
            var comps: [4]f64 = .{ 0, 0, 0, 0 };
            const ncomp = arrayNumbers(ctx.doc, bcv, &comps, 4);
            var bc = Color{ .r = 0, .g = 0, .b = 0, .a = 255 };
            if (ncomp == 1) {
                bc.r = clampByte(comps[0]);
                bc.g = bc.r;
                bc.b = bc.r;
            } else if (ncomp == 3) {
                bc.r = clampByte(comps[0]);
                bc.g = clampByte(comps[1]);
                bc.b = clampByte(comps[2]);
            } else if (ncomp == 4) {
                bc.r = clampByte((1 - comps[0]) * (1 - comps[3]));
                bc.g = clampByte((1 - comps[1]) * (1 - comps[3]));
                bc.b = clampByte((1 - comps[2]) * (1 - comps[3]));
            }
            if (ncomp == 1 or ncomp == 3 or ncomp == 4) {
                var bi: usize = 0;
                while (bi < total) : (bi += 1) {
                    pixels[bi * 4] = bc.r;
                    pixels[bi * 4 + 1] = bc.g;
                    pixels[bi * 4 + 2] = bc.b;
                    pixels[bi * 4 + 3] = 255;
                }
            }
        }
    }
    var tmp = Canvas{ .w = cv.w, .h = cv.h, .pixels = pixels, .clip = null, .track_alpha = true };
    const saved_canvas = ctx.canvas;
    const saved_smask = ctx.inherited_smask;
    ctx.canvas = &tmp;
    ctx.inherited_smask = null;
    var form_resources: []const u8 = ctx.resources;
    if (dictValueSpan(form_dict, "Resources")) |rv| form_resources = rv;
    interpretContent(ctx, data, form_resources, matMul(matrix, gs.ctm));
    ctx.canvas = saved_canvas;
    ctx.inherited_smask = saved_smask;
    const mask = abi.allocBytes(total) orelse return null;
    var tr_lut: [256]u8 = undefined;
    var has_tr = false;
    if (dictValueSpan(dict, "TR")) |trv| {
        const resolved = trim(resolve(ctx.doc, trv));
        if (!eq(nameOf(resolved), "Identity")) {
            var func_value: []const u8 = trv;
            if (resolved.len > 0 and resolved[0] == '[') {
                var refs: [4]c_int = @splat(0);
                if (arrayRefs(ctx.doc, trv, &refs, 4) > 0) {
                    if (pdfFind(ctx.doc, refs[0])) |fobj| func_value = fobj.body;
                }
            }
            var vi: usize = 0;
            while (vi < 256) : (vi += 1) {
                var out: [4]f64 = .{ 0, 0, 0, 0 };
                _ = evalPdfFunction(ctx.doc, func_value, @as(f64, @floatFromInt(vi)) / 255, &out);
                tr_lut[vi] = clampByte(out[0]);
            }
            has_tr = true;
        }
    }
    var i: usize = 0;
    while (i < total) : (i += 1) {
        const a: u32 = pixels[i * 4 + 3];
        var mv: u32 = a;
        if (eq(subtype, "Luminosity")) {
            const lum: u32 = (@as(u32, pixels[i * 4]) * 77 + @as(u32, pixels[i * 4 + 1]) * 150 + @as(u32, pixels[i * 4 + 2]) * 29) / 256;
            mv = lum * a / 255;
        }
        mask[i] = if (has_tr) tr_lut[@intCast(mv)] else @truncate(mv);
    }
    return mask;
}
fn renderPattern(ctx: *RenderCtx, gs: *GState, resources: []const u8, name: []const u8, base_color: Color) ?[*]u8 {
    const cv = ctx.canvas orelse return null;
    const pat_dict = resourceDict(ctx.doc, resources, "Pattern");
    const value = dictValueSpan(pat_dict, name) orelse return null;
    const dict = dictOf(ctx.doc, value);
    var pattern_type: c_int = 1;
    if (dictValueSpan(dict, "PatternType")) |v| pattern_type = @intCast(parseInt(trim(resolve(ctx.doc, v))));
    var matrix = matIdentity();
    if (dictValueSpan(dict, "Matrix")) |mv| {
        var nums: [6]f64 = undefined;
        if (arrayNumbers(ctx.doc, mv, &nums, 6) == 6) matrix = .{ .a = nums[0], .b = nums[1], .cc = nums[2], .d = nums[3], .e = nums[4], .f = nums[5] };
    }
    const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
    const pixels = abi.allocBytes(total * 4) orelse return null;
    _ = c.memset(pixels, 0, total * 4);
    var tmp = Canvas{ .w = cv.w, .h = cv.h, .pixels = pixels, .clip = null, .track_alpha = true };
    if (pattern_type == 2) {
        const shading_value = dictValueSpan(dict, "Shading") orelse {
            c.free(pixels);
            return null;
        };
        const shading_dict = dictOf(ctx.doc, shading_value);
        paintShadingDict(ctx, gs, &tmp, shading_dict, matMul(matrix, gs.ctm), 255);
        return pixels;
    }
    const num = refOf(value) orelse {
        c.free(pixels);
        return null;
    };
    const obj = pdfFind(ctx.doc, num) orelse {
        c.free(pixels);
        return null;
    };
    var decoded: abi.Buf = undefined;
    if_buf_init(&decoded);
    defer if_buf_free(&decoded);
    if (streamData(ctx.doc, obj, &decoded) != abi.OK) {
        c.free(pixels);
        return null;
    }
    const data: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
    var bbox: [4]f64 = .{ 0, 0, 0, 0 };
    var has_bbox = false;
    if (dictValueSpan(dict, "BBox")) |v| has_bbox = arrayNumbers(ctx.doc, v, &bbox, 4) == 4;
    var xstep: f64 = if (has_bbox) bbox[2] - bbox[0] else 0;
    var ystep: f64 = if (has_bbox) bbox[3] - bbox[1] else 0;
    if (dictValueSpan(dict, "XStep")) |v| xstep = parseNumber(trim(resolve(ctx.doc, v)));
    if (dictValueSpan(dict, "YStep")) |v| ystep = parseNumber(trim(resolve(ctx.doc, v)));
    if (xstep == 0) xstep = 1;
    if (ystep == 0) ystep = 1;
    var paint_type: c_int = 1;
    if (dictValueSpan(dict, "PaintType")) |v| paint_type = @intCast(parseInt(trim(resolve(ctx.doc, v))));
    var pat_resources: []const u8 = resources;
    if (dictValueSpan(dict, "Resources")) |rv| pat_resources = rv;
    const pat_ctm = matMul(matrix, gs.ctm);
    const det = pat_ctm.a * pat_ctm.d - pat_ctm.b * pat_ctm.cc;
    var min_px: f64 = 0;
    var max_px: f64 = 0;
    var min_py: f64 = 0;
    var max_py: f64 = 0;
    if (det != 0) {
        const corners = [4][2]f64{ .{ 0, 0 }, .{ @floatFromInt(cv.w), 0 }, .{ 0, @floatFromInt(cv.h) }, .{ @floatFromInt(cv.w), @floatFromInt(cv.h) } };
        for (corners, 0..) |corner, ci| {
            const dx = corner[0] - pat_ctm.e;
            const dy = corner[1] - pat_ctm.f;
            const px = (pat_ctm.d * dx - pat_ctm.cc * dy) / det;
            const py = (-pat_ctm.b * dx + pat_ctm.a * dy) / det;
            if (ci == 0) {
                min_px = px;
                max_px = px;
                min_py = py;
                max_py = py;
            } else {
                min_px = @min(min_px, px);
                max_px = @max(max_px, px);
                min_py = @min(min_py, py);
                max_py = @max(max_px, py);
            }
        }
    }
    const ti0: i64 = @as(i64, @intFromFloat(@floor(min_px / xstep))) - 1;
    const ti1: i64 = @as(i64, @intFromFloat(@ceil(max_px / xstep))) + 1;
    const tj0: i64 = @as(i64, @intFromFloat(@floor(min_py / ystep))) - 1;
    const tj1: i64 = @as(i64, @intFromFloat(@ceil(max_py / ystep))) + 1;
    if ((ti1 - ti0 + 1) * (tj1 - tj0 + 1) > 4096) {
        c.free(pixels);
        return null;
    }
    const saved_canvas = ctx.canvas;
    const saved_smask = ctx.inherited_smask;
    ctx.canvas = &tmp;
    ctx.inherited_smask = null;
    var saved_fill = gs.fill;
    if (paint_type == 2) {
        saved_fill = gs.fill;
        gs.fill = base_color;
    }
    var tj = tj0;
    while (tj <= tj1) : (tj += 1) {
        var ti = ti0;
        while (ti <= ti1) : (ti += 1) {
            const shift = Mat{ .a = 1, .b = 0, .cc = 0, .d = 1, .e = @as(f64, @floatFromInt(ti)) * xstep, .f = @as(f64, @floatFromInt(tj)) * ystep };
            const tile_ctm = matMul(shift, pat_ctm);
            if (has_bbox) {
                const clip = abi.allocBytes(total) orelse null;
                if (clip) |clip_ptr| {
                    _ = c.memset(clip_ptr, 0, total);
                    const clip_pixels = abi.allocBytes(total * 4) orelse null;
                    if (clip_pixels) |cp| {
                        _ = c.memset(cp, 0, total * 4);
                        var clip_canvas = Canvas{ .w = cv.w, .h = cv.h, .pixels = cp, .clip = null, .track_alpha = true };
                        var rect = pathInit();
                        var rx: f64 = 0;
                        var ry: f64 = 0;
                        matPoint(tile_ctm, bbox[0], bbox[1], &rx, &ry);
                        _ = pathMove(&rect, rx, ry);
                        matPoint(tile_ctm, bbox[2], bbox[1], &rx, &ry);
                        _ = pathAdd(&rect, rx, ry);
                        matPoint(tile_ctm, bbox[2], bbox[3], &rx, &ry);
                        _ = pathAdd(&rect, rx, ry);
                        matPoint(tile_ctm, bbox[0], bbox[3], &rx, &ry);
                        _ = pathAdd(&rect, rx, ry);
                        pathClose(&rect);
                        fillPath(&clip_canvas, &rect, .{ .r = 255, .g = 255, .b = 255, .a = 255 }, false);
                        pathFree(&rect);
                        var pi: usize = 0;
                        while (pi < total) : (pi += 1) {
                            if (cp[pi * 4 + 3] > 0) clip_ptr[pi] = 1;
                        }
                        c.free(cp);
                    }
                    tmp.clip = clip_ptr;
                    interpretContent(ctx, data, pat_resources, tile_ctm);
                    tmp.clip = null;
                    c.free(clip_ptr);
                    continue;
                }
            }
            interpretContent(ctx, data, pat_resources, tile_ctm);
        }
    }
    if (paint_type == 2) gs.fill = saved_fill;
    ctx.canvas = saved_canvas;
    ctx.inherited_smask = saved_smask;
    return pixels;
}
fn compositePattern(ctx: *RenderCtx, gs: *GState, resources: []const u8, cv: *Canvas, mask_pixels: [*]u8, name: []const u8, alpha: u8, base_color: Color) void {
    const pat = renderPattern(ctx, gs, resources, name, base_color) orelse return;
    defer c.free(pat);
    cv.clip = gs.clip;
    cv.mask = gs.smask;
    cv.blend_mode = gs.blend_mode;
    const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
    var i: usize = 0;
    while (i < total) : (i += 1) {
        const ma: u32 = mask_pixels[i * 4 + 3];
        const pa: u32 = pat[i * 4 + 3];
        if (ma == 0 or pa == 0) continue;
        const a: u32 = pa * ma / 255 * @as(u32, alpha) / 255;
        if (a == 0) continue;
        const x: c_int = @intCast(i % @as(usize, @intCast(cv.w)));
        const y: c_int = @intCast(i / @as(usize, @intCast(cv.w)));
        canvasBlend(cv, x, y, .{ .r = pat[i * 4], .g = pat[i * 4 + 1], .b = pat[i * 4 + 2], .a = @truncate(a) });
    }
}
fn fillPathPattern(ctx: *RenderCtx, gs: *GState, resources: []const u8, cv: *Canvas, path: *Path, name: []const u8, even_odd: bool) void {
    const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
    const mask_pixels = abi.allocBytes(total * 4) orelse return;
    defer c.free(mask_pixels);
    _ = c.memset(mask_pixels, 0, total * 4);
    var mask_canvas = Canvas{ .w = cv.w, .h = cv.h, .pixels = mask_pixels, .clip = null, .track_alpha = true };
    fillPath(&mask_canvas, path, .{ .r = 255, .g = 255, .b = 255, .a = 255 }, even_odd);
    compositePattern(ctx, gs, resources, cv, mask_pixels, name, gs.fill_alpha, gs.fill);
}
fn strokePathPattern(ctx: *RenderCtx, gs: *GState, resources: []const u8, cv: *Canvas, path: *Path, name: []const u8, width: f64, dash: []const f64, dash_phase: f64) void {
    const total = @as(usize, @intCast(cv.w)) * @as(usize, @intCast(cv.h));
    const mask_pixels = abi.allocBytes(total * 4) orelse return;
    defer c.free(mask_pixels);
    _ = c.memset(mask_pixels, 0, total * 4);
    var mask_canvas = Canvas{ .w = cv.w, .h = cv.h, .pixels = mask_pixels, .clip = null, .track_alpha = true };
    strokePathEx(&mask_canvas, path, width, .{ .r = 255, .g = 255, .b = 255, .a = 255 }, dash, dash_phase, gs.line_cap, gs.line_join, gs.miter_limit);
    compositePattern(ctx, gs, resources, cv, mask_pixels, name, gs.stroke_alpha, gs.stroke);
}

fn paintShading(ctx: *RenderCtx, gs: *GState, resources: []const u8, name: []const u8) void {
    const cv = ctx.canvas orelse return;
    const shading_dict = resourceDict(ctx.doc, resources, "Shading");
    const value = dictValueSpan(shading_dict, name) orelse return;
    const dict = dictOf(ctx.doc, value);
    cv.clip = gs.clip;
    cv.mask = gs.smask;
    cv.blend_mode = gs.blend_mode;
    paintShadingDict(ctx, gs, cv, dict, gs.ctm, gs.fill_alpha);
}
const FaxCode = struct { bits: u8, code: u16, run: u16 };
const fax_white_codes = [_]FaxCode{
    .{ .bits = 4, .code = 7, .run = 2 },
    .{ .bits = 4, .code = 8, .run = 3 },
    .{ .bits = 4, .code = 11, .run = 4 },
    .{ .bits = 4, .code = 12, .run = 5 },
    .{ .bits = 4, .code = 14, .run = 6 },
    .{ .bits = 4, .code = 15, .run = 7 },
    .{ .bits = 5, .code = 7, .run = 10 },
    .{ .bits = 5, .code = 8, .run = 11 },
    .{ .bits = 5, .code = 18, .run = 128 },
    .{ .bits = 5, .code = 19, .run = 8 },
    .{ .bits = 5, .code = 20, .run = 9 },
    .{ .bits = 5, .code = 27, .run = 64 },
    .{ .bits = 6, .code = 3, .run = 13 },
    .{ .bits = 6, .code = 7, .run = 1 },
    .{ .bits = 6, .code = 8, .run = 12 },
    .{ .bits = 6, .code = 23, .run = 192 },
    .{ .bits = 6, .code = 24, .run = 1664 },
    .{ .bits = 6, .code = 42, .run = 16 },
    .{ .bits = 6, .code = 43, .run = 17 },
    .{ .bits = 6, .code = 52, .run = 14 },
    .{ .bits = 6, .code = 53, .run = 15 },
    .{ .bits = 7, .code = 3, .run = 22 },
    .{ .bits = 7, .code = 4, .run = 23 },
    .{ .bits = 7, .code = 8, .run = 20 },
    .{ .bits = 7, .code = 12, .run = 19 },
    .{ .bits = 7, .code = 19, .run = 26 },
    .{ .bits = 7, .code = 23, .run = 21 },
    .{ .bits = 7, .code = 24, .run = 28 },
    .{ .bits = 7, .code = 36, .run = 27 },
    .{ .bits = 7, .code = 39, .run = 18 },
    .{ .bits = 7, .code = 40, .run = 24 },
    .{ .bits = 7, .code = 43, .run = 25 },
    .{ .bits = 7, .code = 55, .run = 256 },
    .{ .bits = 8, .code = 2, .run = 29 },
    .{ .bits = 8, .code = 3, .run = 30 },
    .{ .bits = 8, .code = 4, .run = 45 },
    .{ .bits = 8, .code = 5, .run = 46 },
    .{ .bits = 8, .code = 10, .run = 47 },
    .{ .bits = 8, .code = 11, .run = 48 },
    .{ .bits = 8, .code = 18, .run = 33 },
    .{ .bits = 8, .code = 19, .run = 34 },
    .{ .bits = 8, .code = 20, .run = 35 },
    .{ .bits = 8, .code = 21, .run = 36 },
    .{ .bits = 8, .code = 22, .run = 37 },
    .{ .bits = 8, .code = 23, .run = 38 },
    .{ .bits = 8, .code = 26, .run = 31 },
    .{ .bits = 8, .code = 27, .run = 32 },
    .{ .bits = 8, .code = 36, .run = 53 },
    .{ .bits = 8, .code = 37, .run = 54 },
    .{ .bits = 8, .code = 40, .run = 39 },
    .{ .bits = 8, .code = 41, .run = 40 },
    .{ .bits = 8, .code = 42, .run = 41 },
    .{ .bits = 8, .code = 43, .run = 42 },
    .{ .bits = 8, .code = 44, .run = 43 },
    .{ .bits = 8, .code = 45, .run = 44 },
    .{ .bits = 8, .code = 50, .run = 61 },
    .{ .bits = 8, .code = 51, .run = 62 },
    .{ .bits = 8, .code = 52, .run = 63 },
    .{ .bits = 8, .code = 53, .run = 0 },
    .{ .bits = 8, .code = 54, .run = 320 },
    .{ .bits = 8, .code = 55, .run = 384 },
    .{ .bits = 8, .code = 74, .run = 59 },
    .{ .bits = 8, .code = 75, .run = 60 },
    .{ .bits = 8, .code = 82, .run = 49 },
    .{ .bits = 8, .code = 83, .run = 50 },
    .{ .bits = 8, .code = 84, .run = 51 },
    .{ .bits = 8, .code = 85, .run = 52 },
    .{ .bits = 8, .code = 88, .run = 55 },
    .{ .bits = 8, .code = 89, .run = 56 },
    .{ .bits = 8, .code = 90, .run = 57 },
    .{ .bits = 8, .code = 91, .run = 58 },
    .{ .bits = 8, .code = 100, .run = 448 },
    .{ .bits = 8, .code = 101, .run = 512 },
    .{ .bits = 8, .code = 103, .run = 640 },
    .{ .bits = 8, .code = 104, .run = 576 },
    .{ .bits = 9, .code = 152, .run = 1472 },
    .{ .bits = 9, .code = 153, .run = 1536 },
    .{ .bits = 9, .code = 154, .run = 1600 },
    .{ .bits = 9, .code = 155, .run = 1728 },
    .{ .bits = 9, .code = 204, .run = 704 },
    .{ .bits = 9, .code = 205, .run = 768 },
    .{ .bits = 9, .code = 210, .run = 832 },
    .{ .bits = 9, .code = 211, .run = 896 },
    .{ .bits = 9, .code = 212, .run = 960 },
    .{ .bits = 9, .code = 213, .run = 1024 },
    .{ .bits = 9, .code = 214, .run = 1088 },
    .{ .bits = 9, .code = 215, .run = 1152 },
    .{ .bits = 9, .code = 216, .run = 1216 },
    .{ .bits = 9, .code = 217, .run = 1280 },
    .{ .bits = 9, .code = 218, .run = 1344 },
    .{ .bits = 9, .code = 219, .run = 1408 },
    .{ .bits = 11, .code = 8, .run = 1792 },
    .{ .bits = 11, .code = 12, .run = 1856 },
    .{ .bits = 11, .code = 13, .run = 1920 },
    .{ .bits = 12, .code = 18, .run = 1984 },
    .{ .bits = 12, .code = 19, .run = 2048 },
    .{ .bits = 12, .code = 20, .run = 2112 },
    .{ .bits = 12, .code = 21, .run = 2176 },
    .{ .bits = 12, .code = 22, .run = 2240 },
    .{ .bits = 12, .code = 23, .run = 2304 },
    .{ .bits = 12, .code = 28, .run = 2368 },
    .{ .bits = 12, .code = 29, .run = 2432 },
    .{ .bits = 12, .code = 30, .run = 2496 },
    .{ .bits = 12, .code = 31, .run = 2560 },
};
const fax_black_codes = [_]FaxCode{
    .{ .bits = 2, .code = 2, .run = 3 },
    .{ .bits = 2, .code = 3, .run = 2 },
    .{ .bits = 3, .code = 2, .run = 1 },
    .{ .bits = 3, .code = 3, .run = 4 },
    .{ .bits = 4, .code = 2, .run = 6 },
    .{ .bits = 4, .code = 3, .run = 5 },
    .{ .bits = 5, .code = 3, .run = 7 },
    .{ .bits = 6, .code = 4, .run = 9 },
    .{ .bits = 6, .code = 5, .run = 8 },
    .{ .bits = 7, .code = 4, .run = 10 },
    .{ .bits = 7, .code = 5, .run = 11 },
    .{ .bits = 7, .code = 7, .run = 12 },
    .{ .bits = 8, .code = 4, .run = 13 },
    .{ .bits = 8, .code = 7, .run = 14 },
    .{ .bits = 9, .code = 24, .run = 15 },
    .{ .bits = 10, .code = 8, .run = 18 },
    .{ .bits = 10, .code = 15, .run = 64 },
    .{ .bits = 10, .code = 23, .run = 16 },
    .{ .bits = 10, .code = 24, .run = 17 },
    .{ .bits = 10, .code = 55, .run = 0 },
    .{ .bits = 11, .code = 8, .run = 1792 },
    .{ .bits = 11, .code = 23, .run = 24 },
    .{ .bits = 11, .code = 24, .run = 25 },
    .{ .bits = 11, .code = 40, .run = 23 },
    .{ .bits = 11, .code = 55, .run = 22 },
    .{ .bits = 11, .code = 103, .run = 19 },
    .{ .bits = 11, .code = 104, .run = 20 },
    .{ .bits = 11, .code = 108, .run = 21 },
    .{ .bits = 11, .code = 12, .run = 1856 },
    .{ .bits = 11, .code = 13, .run = 1920 },
    .{ .bits = 12, .code = 18, .run = 1984 },
    .{ .bits = 12, .code = 19, .run = 2048 },
    .{ .bits = 12, .code = 20, .run = 2112 },
    .{ .bits = 12, .code = 21, .run = 2176 },
    .{ .bits = 12, .code = 22, .run = 2240 },
    .{ .bits = 12, .code = 23, .run = 2304 },
    .{ .bits = 12, .code = 28, .run = 2368 },
    .{ .bits = 12, .code = 29, .run = 2432 },
    .{ .bits = 12, .code = 30, .run = 2496 },
    .{ .bits = 12, .code = 31, .run = 2560 },
    .{ .bits = 12, .code = 36, .run = 52 },
    .{ .bits = 12, .code = 39, .run = 55 },
    .{ .bits = 12, .code = 40, .run = 56 },
    .{ .bits = 12, .code = 43, .run = 59 },
    .{ .bits = 12, .code = 44, .run = 60 },
    .{ .bits = 12, .code = 51, .run = 320 },
    .{ .bits = 12, .code = 52, .run = 384 },
    .{ .bits = 12, .code = 53, .run = 448 },
    .{ .bits = 12, .code = 55, .run = 53 },
    .{ .bits = 12, .code = 56, .run = 54 },
    .{ .bits = 12, .code = 82, .run = 50 },
    .{ .bits = 12, .code = 83, .run = 51 },
    .{ .bits = 12, .code = 84, .run = 44 },
    .{ .bits = 12, .code = 85, .run = 45 },
    .{ .bits = 12, .code = 86, .run = 46 },
    .{ .bits = 12, .code = 87, .run = 47 },
    .{ .bits = 12, .code = 88, .run = 57 },
    .{ .bits = 12, .code = 89, .run = 58 },
    .{ .bits = 12, .code = 90, .run = 61 },
    .{ .bits = 12, .code = 91, .run = 256 },
    .{ .bits = 12, .code = 100, .run = 48 },
    .{ .bits = 12, .code = 101, .run = 49 },
    .{ .bits = 12, .code = 102, .run = 62 },
    .{ .bits = 12, .code = 103, .run = 63 },
    .{ .bits = 12, .code = 104, .run = 30 },
    .{ .bits = 12, .code = 105, .run = 31 },
    .{ .bits = 12, .code = 106, .run = 32 },
    .{ .bits = 12, .code = 107, .run = 33 },
    .{ .bits = 12, .code = 108, .run = 40 },
    .{ .bits = 12, .code = 109, .run = 41 },
    .{ .bits = 12, .code = 200, .run = 128 },
    .{ .bits = 12, .code = 201, .run = 192 },
    .{ .bits = 12, .code = 202, .run = 26 },
    .{ .bits = 12, .code = 203, .run = 27 },
    .{ .bits = 12, .code = 204, .run = 28 },
    .{ .bits = 12, .code = 205, .run = 29 },
    .{ .bits = 12, .code = 210, .run = 34 },
    .{ .bits = 12, .code = 211, .run = 35 },
    .{ .bits = 12, .code = 212, .run = 36 },
    .{ .bits = 12, .code = 213, .run = 37 },
    .{ .bits = 12, .code = 214, .run = 38 },
    .{ .bits = 12, .code = 215, .run = 39 },
    .{ .bits = 12, .code = 218, .run = 42 },
    .{ .bits = 12, .code = 219, .run = 43 },
    .{ .bits = 13, .code = 74, .run = 640 },
    .{ .bits = 13, .code = 75, .run = 704 },
    .{ .bits = 13, .code = 76, .run = 768 },
    .{ .bits = 13, .code = 77, .run = 832 },
    .{ .bits = 13, .code = 82, .run = 1280 },
    .{ .bits = 13, .code = 83, .run = 1344 },
    .{ .bits = 13, .code = 84, .run = 1408 },
    .{ .bits = 13, .code = 85, .run = 1472 },
    .{ .bits = 13, .code = 90, .run = 1536 },
    .{ .bits = 13, .code = 91, .run = 1600 },
    .{ .bits = 13, .code = 100, .run = 1664 },
    .{ .bits = 13, .code = 101, .run = 1728 },
    .{ .bits = 13, .code = 108, .run = 512 },
    .{ .bits = 13, .code = 109, .run = 576 },
    .{ .bits = 13, .code = 114, .run = 896 },
    .{ .bits = 13, .code = 115, .run = 960 },
    .{ .bits = 13, .code = 116, .run = 1024 },
    .{ .bits = 13, .code = 117, .run = 1088 },
    .{ .bits = 13, .code = 118, .run = 1152 },
    .{ .bits = 13, .code = 119, .run = 1216 },
};
const BitReader = struct {
    data: []const u8,
    pos: usize = 0,
    fn bit(self: *BitReader) ?u1 {
        if (self.pos >= self.data.len * 8) return null;
        const b: u1 = @truncate((self.data[self.pos / 8] >> @intCast(7 - (self.pos % 8))) & 1);
        self.pos += 1;
        return b;
    }
    fn peek(self: *BitReader, n: usize) u32 {
        var v: u32 = 0;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const p = self.pos + i;
            const b: u32 = if (p < self.data.len * 8) (self.data[p / 8] >> @intCast(7 - (p % 8))) & 1 else 0;
            v = (v << 1) | b;
        }
        return v;
    }
    fn alignByte(self: *BitReader) void {
        self.pos = (self.pos + 7) / 8 * 8;
    }
    fn bits(self: *BitReader, n: usize) ?u32 {
        if (n > 32 or self.pos + n > self.data.len * 8) return null;
        var v: u32 = 0;
        var i: usize = 0;
        while (i < n) : (i += 1) v = (v << 1) | (self.bit() orelse return null);
        return v;
    }
};
fn faxRun(br: *BitReader, white: bool) ?i32 {
    var total: i32 = 0;
    while (true) {
        var code: u32 = 0;
        var found: ?i32 = null;
        var bits: u8 = 0;
        while (bits < 13) {
            const b = br.bit() orelse return null;
            bits += 1;
            code = (code << 1) | b;
            if (bits == 12 and code == 1) return -1;
            const table: []const FaxCode = if (white) &fax_white_codes else &fax_black_codes;
            for (table) |entry| {
                if (entry.bits == bits and entry.code == code) {
                    found = entry.run;
                    break;
                }
            }
            if (found != null) break;
        }
        const partial = found orelse return null;
        total += partial;
        if (partial < 64) return total;
        if (total > 1000000) return null;
    }
}
fn faxRow1d(br: *BitReader, row: [*]u8, width: usize) bool {
    var x: usize = 0;
    var white = true;
    var guard: usize = 0;
    while (x < width) {
        guard += 1;
        if (guard > width + 1024) return false;
        const r = faxRun(br, white) orelse return false;
        if (r < 0) {
            if (x == 0) continue;
            return false;
        }
        const n: usize = @intCast(r);
        var i: usize = 0;
        while (i < n and x + i < width) : (i += 1) row[x + i] = if (white) 0 else 1;
        x += n;
        white = !white;
    }
    return true;
}
fn faxRefB1(ref: [*]const u8, width: usize, a0: usize, color: u8) usize {
    var x = a0;
    if (a0 > 0) x = a0 + 1;
    while (x < width) : (x += 1) {
        const prev: u8 = if (x == 0) 0 else ref[x - 1];
        if (ref[x] != prev and ref[x] != color) return x;
    }
    return width;
}
fn faxRefB2(ref: [*]const u8, width: usize, b1: usize) usize {
    var x = b1 + 1;
    while (x < width) : (x += 1) {
        if (ref[x] != ref[x - 1]) return x;
    }
    return width;
}
fn faxRow2d(br: *BitReader, row: [*]u8, ref: [*]const u8, width: usize) bool {
    var a0: usize = 0;
    var color: u8 = 0;
    var guard: usize = 0;
    while (a0 < width) {
        guard += 1;
        if (guard > width * 4 + 1024) return false;
        var code: u32 = 0;
        var mode: u8 = 0;
        var offset: i32 = 0;
        var bits: u8 = 0;
        while (bits < 7) {
            const b = br.bit() orelse return false;
            bits += 1;
            code = (code << 1) | b;
            if (bits == 1 and code == 1) {
                mode = 'V';
                offset = 0;
            } else if (bits == 3 and code == 0b011) {
                mode = 'V';
                offset = 1;
            } else if (bits == 3 and code == 0b010) {
                mode = 'V';
                offset = -1;
            } else if (bits == 3 and code == 0b001) {
                mode = 'H';
            } else if (bits == 4 and code == 0b0001) {
                mode = 'P';
            } else if (bits == 6 and code == 0b000011) {
                mode = 'V';
                offset = 2;
            } else if (bits == 6 and code == 0b000010) {
                mode = 'V';
                offset = -2;
            } else if (bits == 7 and code == 0b0000011) {
                mode = 'V';
                offset = 3;
            } else if (bits == 7 and code == 0b0000010) {
                mode = 'V';
                offset = -3;
            } else if (bits == 7 and code == 0b0000001) {
                return false;
            }
            if (mode != 0) break;
        }
        if (mode == 0) return false;
        if (mode == 'P') {
            const b1 = faxRefB1(ref, width, a0, color);
            const b2 = faxRefB2(ref, width, b1);
            var x = a0;
            while (x < b2 and x < width) : (x += 1) row[x] = color;
            if (b2 <= a0) return false;
            a0 = b2;
        } else if (mode == 'H') {
            const r1 = faxRun(br, color == 0) orelse return false;
            const r2 = faxRun(br, color == 1) orelse return false;
            if (r1 < 0 or r2 < 0) return false;
            const e1 = a0 + @as(usize, @intCast(r1));
            const e2 = e1 + @as(usize, @intCast(r2));
            var x = a0;
            while (x < e1 and x < width) : (x += 1) row[x] = color;
            x = e1;
            while (x < e2 and x < width) : (x += 1) row[x] = 1 - color;
            if (e2 <= a0 and width > 0) return false;
            a0 = e2;
        } else {
            const b1 = faxRefB1(ref, width, a0, color);
            const target_i: i64 = @as(i64, @intCast(b1)) + offset;
            if (target_i < @as(i64, @intCast(a0))) return false;
            const target: usize = @min(@as(usize, @intCast(@max(target_i, 0))), width);
            var x = a0;
            while (x < target) : (x += 1) row[x] = color;
            a0 = target;
            color = 1 - color;
        }
    }
    return true;
}
fn packFaxRow(out: *abi.Buf, row: [*]const u8, width: usize, black_is_1: bool) c_int {
    var x: usize = 0;
    while (x < width) {
        var byte: u8 = 0;
        var i: usize = 0;
        while (i < 8) : (i += 1) {
            var bit: u8 = 0;
            if (x + i < width) {
                bit = row[x + i];
                if (!black_is_1) bit = 1 - bit;
            } else {
                bit = if (black_is_1) 0 else 1;
            }
            byte = (byte << 1) | bit;
        }
        const rc = if_buf_append_char(out, byte);
        if (rc != abi.OK) return rc;
        x += 8;
    }
    return abi.OK;
}
fn ccittDecode(doc: *Pdf, dict: []const u8, parms: []const u8, input: []const u8, out: *abi.Buf) c_int {
    var width: usize = 1728;
    var height: usize = 0;
    if (dictValueSpan(dict, "Width")) |v| width = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
    if (dictValueSpan(dict, "Height")) |v| height = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
    var k: i64 = 0;
    var columns: usize = 0;
    var rows_param: usize = 0;
    var black_is_1 = false;
    var byte_align = false;
    var end_of_line = false;
    var damaged_limit: i64 = 0;
    if (parms.len > 0) {
        if (dictValueSpan(parms, "K")) |v| k = parseInt(trim(resolve(doc, v)));
        if (dictValueSpan(parms, "Columns")) |v| columns = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
        if (dictValueSpan(parms, "Rows")) |v| rows_param = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
        if (dictValueSpan(parms, "BlackIs1")) |v| black_is_1 = indexOf(resolve(doc, v), "true") != null;
        if (dictValueSpan(parms, "EncodedByteAlign")) |v| byte_align = indexOf(resolve(doc, v), "true") != null;
        if (dictValueSpan(parms, "EndOfLine")) |v| end_of_line = indexOf(resolve(doc, v), "true") != null;
        if (dictValueSpan(parms, "DamagedRowsBeforeError")) |v| damaged_limit = parseInt(trim(resolve(doc, v)));
    }
    if (columns > 0) width = columns;
    if (rows_param > 0) height = rows_param;
    if (width == 0 or width > 100000) return abi.ERR_PARSE;
    if (height == 0) height = @max(input.len * 8 / width, 1);
    if (height > 100000 or width * height > 512 * 1024 * 1024) return abi.ERR_INVALID;
    const row = abi.allocBytes(width) orelse return abi.ERR_OOM;
    defer c.free(row);
    const ref = abi.allocBytes(width) orelse return abi.ERR_OOM;
    defer c.free(ref);
    _ = c.memset(ref, 0, width);
    var br = BitReader{ .data = input };
    var damaged: i64 = 0;
    var next_is_1d = true;
    var y: usize = 0;
    while (y < height) : (y += 1) {
        _ = c.memset(row, 0, width);
        var use_1d = false;
        if (k < 0) {
            use_1d = false;
        } else if (k == 0) {
            use_1d = true;
        } else {
            if (br.peek(12) == 1) {
                br.pos += 12;
                const tag = br.bit() orelse 1;
                next_is_1d = tag == 1;
                use_1d = next_is_1d;
            } else if (end_of_line) {
                use_1d = next_is_1d;
            } else {
                use_1d = (y % @as(usize, @intCast(k))) == 0;
            }
        }
        if (k == 0 and end_of_line and br.peek(12) == 1) br.pos += 12;
        const ok = if (use_1d) faxRow1d(&br, row, width) else faxRow2d(&br, row, ref, width);
        if (!ok) {
            damaged += 1;
            if (damaged > damaged_limit) return abi.ERR_PARSE;
            _ = c.memcpy(row, ref, width);
            var scan = br.pos;
            var found_eol = false;
            while (scan + 12 <= input.len * 8) : (scan += 1) {
                var probe = BitReader{ .data = input, .pos = scan };
                if (probe.peek(12) == 1) {
                    br.pos = scan;
                    found_eol = true;
                    break;
                }
            }
            if (!found_eol) {
                var yy = y;
                while (yy < height) : (yy += 1) {
                    const rc = packFaxRow(out, ref, width, black_is_1);
                    if (rc != abi.OK) return rc;
                }
                return abi.OK;
            }
        }
        if (byte_align) br.alignByte();
        const rc = packFaxRow(out, row, width, black_is_1);
        if (rc != abi.OK) return rc;
        _ = c.memcpy(ref, row, width);
    }
    return abi.OK;
}
const MqQe = struct { qe: u32, nmps: u8, nlps: u8, sw: u8 };
const mq_table = [_]MqQe{
    .{ .qe = 0x5601, .nmps = 1, .nlps = 1, .sw = 1 },   .{ .qe = 0x3401, .nmps = 2, .nlps = 6, .sw = 0 },   .{ .qe = 0x1801, .nmps = 3, .nlps = 9, .sw = 0 },   .{ .qe = 0x0AC1, .nmps = 4, .nlps = 12, .sw = 0 },
    .{ .qe = 0x0521, .nmps = 5, .nlps = 29, .sw = 0 },  .{ .qe = 0x0221, .nmps = 38, .nlps = 33, .sw = 0 }, .{ .qe = 0x5601, .nmps = 7, .nlps = 6, .sw = 1 },   .{ .qe = 0x5401, .nmps = 8, .nlps = 14, .sw = 0 },
    .{ .qe = 0x4801, .nmps = 9, .nlps = 14, .sw = 0 },  .{ .qe = 0x3801, .nmps = 10, .nlps = 14, .sw = 0 }, .{ .qe = 0x3001, .nmps = 11, .nlps = 17, .sw = 0 }, .{ .qe = 0x2401, .nmps = 12, .nlps = 18, .sw = 0 },
    .{ .qe = 0x1C01, .nmps = 13, .nlps = 20, .sw = 0 }, .{ .qe = 0x1601, .nmps = 29, .nlps = 21, .sw = 0 }, .{ .qe = 0x5601, .nmps = 15, .nlps = 14, .sw = 1 }, .{ .qe = 0x5401, .nmps = 16, .nlps = 14, .sw = 0 },
    .{ .qe = 0x5101, .nmps = 17, .nlps = 15, .sw = 0 }, .{ .qe = 0x4801, .nmps = 18, .nlps = 16, .sw = 0 }, .{ .qe = 0x3801, .nmps = 19, .nlps = 17, .sw = 0 }, .{ .qe = 0x3401, .nmps = 20, .nlps = 18, .sw = 0 },
    .{ .qe = 0x3001, .nmps = 21, .nlps = 19, .sw = 0 }, .{ .qe = 0x2801, .nmps = 22, .nlps = 19, .sw = 0 }, .{ .qe = 0x2401, .nmps = 23, .nlps = 20, .sw = 0 }, .{ .qe = 0x2201, .nmps = 24, .nlps = 21, .sw = 0 },
    .{ .qe = 0x1C01, .nmps = 25, .nlps = 22, .sw = 0 }, .{ .qe = 0x1801, .nmps = 26, .nlps = 23, .sw = 0 }, .{ .qe = 0x1601, .nmps = 27, .nlps = 24, .sw = 0 }, .{ .qe = 0x1401, .nmps = 28, .nlps = 25, .sw = 0 },
    .{ .qe = 0x1201, .nmps = 29, .nlps = 26, .sw = 0 }, .{ .qe = 0x1101, .nmps = 30, .nlps = 27, .sw = 0 }, .{ .qe = 0x0AC1, .nmps = 31, .nlps = 28, .sw = 0 }, .{ .qe = 0x09C1, .nmps = 32, .nlps = 29, .sw = 0 },
    .{ .qe = 0x08A1, .nmps = 33, .nlps = 30, .sw = 0 }, .{ .qe = 0x0521, .nmps = 34, .nlps = 31, .sw = 0 }, .{ .qe = 0x0441, .nmps = 35, .nlps = 32, .sw = 0 }, .{ .qe = 0x02A1, .nmps = 36, .nlps = 33, .sw = 0 },
    .{ .qe = 0x0221, .nmps = 37, .nlps = 34, .sw = 0 }, .{ .qe = 0x0141, .nmps = 38, .nlps = 35, .sw = 0 }, .{ .qe = 0x0111, .nmps = 39, .nlps = 36, .sw = 0 }, .{ .qe = 0x0085, .nmps = 40, .nlps = 37, .sw = 0 },
    .{ .qe = 0x0049, .nmps = 41, .nlps = 38, .sw = 0 }, .{ .qe = 0x0025, .nmps = 42, .nlps = 39, .sw = 0 }, .{ .qe = 0x0015, .nmps = 43, .nlps = 40, .sw = 0 }, .{ .qe = 0x0009, .nmps = 44, .nlps = 41, .sw = 0 },
    .{ .qe = 0x0005, .nmps = 45, .nlps = 42, .sw = 0 }, .{ .qe = 0x0001, .nmps = 45, .nlps = 43, .sw = 0 }, .{ .qe = 0x5601, .nmps = 46, .nlps = 46, .sw = 0 },
};
const MqDecoder = struct {
    data: []const u8,
    bp: usize = 0,
    c_reg: u32 = 0,
    a_reg: u32 = 0x8000,
    ct: i32 = 0,
    fn byteAt(self: *MqDecoder, at: usize) u32 {
        return if (at < self.data.len) self.data[at] else 0xFF;
    }
    fn init(data: []const u8) MqDecoder {
        var mq = MqDecoder{ .data = data };
        mq.c_reg = mq.byteAt(0) << 16;
        mq.byteIn();
        mq.c_reg <<= 7;
        mq.ct -= 7;
        mq.a_reg = 0x8000;
        return mq;
    }
    fn byteIn(self: *MqDecoder) void {
        if (self.byteAt(self.bp) == 0xFF) {
            if (self.byteAt(self.bp + 1) > 0x8F) {
                self.c_reg +%= 0xFF00;
                self.ct = 8;
            } else {
                self.bp += 1;
                self.c_reg +%= self.byteAt(self.bp) << 9;
                self.ct = 7;
            }
        } else {
            self.bp += 1;
            self.c_reg +%= self.byteAt(self.bp) << 8;
            self.ct = 8;
        }
    }
    fn renorm(self: *MqDecoder) void {
        while (true) {
            if (self.ct == 0) self.byteIn();
            self.a_reg <<= 1;
            self.c_reg <<= 1;
            self.ct -= 1;
            if (self.a_reg & 0x8000 != 0) break;
        }
    }
    fn decode(self: *MqDecoder, ctx: *u8) u1 {
        const state = mq_table[ctx.* >> 1];
        var mps: u8 = ctx.* & 1;
        const qe = state.qe;
        self.a_reg -%= qe;
        var d: u8 = mps;
        if ((self.c_reg >> 16) < qe) {
            if (self.a_reg < qe) {
                d = mps;
                ctx.* = (state.nmps << 1) | mps;
            } else {
                d = 1 - mps;
                if (state.sw != 0) mps = 1 - mps;
                ctx.* = (state.nlps << 1) | mps;
            }
            self.a_reg = qe;
            self.renorm();
        } else {
            self.c_reg -%= qe << 16;
            if (self.a_reg & 0x8000 == 0) {
                if (self.a_reg < qe) {
                    d = 1 - mps;
                    if (state.sw != 0) mps = 1 - mps;
                    ctx.* = (state.nlps << 1) | mps;
                } else {
                    d = mps;
                    ctx.* = (state.nmps << 1) | mps;
                }
                self.renorm();
            } else {
                d = mps;
            }
        }
        return @truncate(d);
    }
};
const JbBitmap = struct {
    w: usize,
    h: usize,
    pixels: [*]u8,
    fn create(w: usize, h: usize, fill: u8) ?JbBitmap {
        if (w > 100000 or h > 100000 or w * h > 512 * 1024 * 1024) return null;
        const pixels = abi.allocBytes(@max(w * h, 1)) orelse return null;
        _ = c.memset(pixels, fill, @max(w * h, 1));
        return .{ .w = w, .h = h, .pixels = pixels };
    }
    fn destroy(self: *JbBitmap) void {
        c.free(self.pixels);
    }
    fn get(self: *const JbBitmap, x: i64, y: i64) u8 {
        if (x < 0 or y < 0 or x >= @as(i64, @intCast(self.w)) or y >= @as(i64, @intCast(self.h))) return 0;
        return self.pixels[@as(usize, @intCast(y)) * self.w + @as(usize, @intCast(x))];
    }
    fn set(self: *JbBitmap, x: usize, y: usize, v: u8) void {
        if (x < self.w and y < self.h) self.pixels[y * self.w + x] = v;
    }
    fn combine(self: *JbBitmap, src: *const JbBitmap, ox: i64, oy: i64, op: u8) void {
        var y: usize = 0;
        while (y < src.h) : (y += 1) {
            var x: usize = 0;
            while (x < src.w) : (x += 1) {
                const dx = ox + @as(i64, @intCast(x));
                const dy = oy + @as(i64, @intCast(y));
                if (dx < 0 or dy < 0 or dx >= @as(i64, @intCast(self.w)) or dy >= @as(i64, @intCast(self.h))) continue;
                const at = @as(usize, @intCast(dy)) * self.w + @as(usize, @intCast(dx));
                const sv = src.pixels[y * src.w + x];
                self.pixels[at] = switch (op) {
                    0 => self.pixels[at] | sv,
                    1 => self.pixels[at] & sv,
                    2 => self.pixels[at] ^ sv,
                    3 => ~(self.pixels[at] ^ sv) & 1,
                    else => sv,
                };
            }
        }
    }
};
fn jbTemplatePixels(template: u8, at: *const [4][2]i8, out: *[16][2]i32) usize {
    var n: usize = 0;
    const add = struct {
        fn f(outp: *[16][2]i32, np: *usize, x: i32, y: i32) void {
            outp[np.*] = .{ x, y };
            np.* += 1;
        }
    }.f;
    switch (template) {
        0 => {
            add(out, &n, at[3][0], at[3][1]);
            add(out, &n, -1, -2);
            add(out, &n, 0, -2);
            add(out, &n, 1, -2);
            add(out, &n, at[2][0], at[2][1]);
            add(out, &n, at[1][0], at[1][1]);
            add(out, &n, -2, -1);
            add(out, &n, -1, -1);
            add(out, &n, 0, -1);
            add(out, &n, 1, -1);
            add(out, &n, 2, -1);
            add(out, &n, at[0][0], at[0][1]);
            add(out, &n, -4, 0);
            add(out, &n, -3, 0);
            add(out, &n, -2, 0);
            add(out, &n, -1, 0);
        },
        1 => {
            add(out, &n, -1, -2);
            add(out, &n, 0, -2);
            add(out, &n, 1, -2);
            add(out, &n, 2, -2);
            add(out, &n, -2, -1);
            add(out, &n, -1, -1);
            add(out, &n, 0, -1);
            add(out, &n, 1, -1);
            add(out, &n, 2, -1);
            add(out, &n, at[0][0], at[0][1]);
            add(out, &n, -3, 0);
            add(out, &n, -2, 0);
            add(out, &n, -1, 0);
        },
        2 => {
            add(out, &n, -1, -2);
            add(out, &n, 0, -2);
            add(out, &n, 1, -2);
            add(out, &n, -2, -1);
            add(out, &n, -1, -1);
            add(out, &n, 0, -1);
            add(out, &n, 1, -1);
            add(out, &n, at[0][0], at[0][1]);
            add(out, &n, -2, 0);
            add(out, &n, -1, 0);
        },
        else => {
            add(out, &n, -3, -1);
            add(out, &n, -2, -1);
            add(out, &n, -1, -1);
            add(out, &n, 0, -1);
            add(out, &n, 1, -1);
            add(out, &n, at[0][0], at[0][1]);
            add(out, &n, -4, 0);
            add(out, &n, -3, 0);
            add(out, &n, -2, 0);
            add(out, &n, -1, 0);
        },
    }
    return n;
}
fn jbGenericArithSkip(mq: *MqDecoder, bmp: *JbBitmap, template: u8, at: *const [4][2]i8, tpgdon: bool, contexts: ?[*]u8, skip: ?[*]const u8) c_int {
    var pixels: [16][2]i32 = undefined;
    const n = jbTemplatePixels(template, at, &pixels);
    const ctx_count: usize = @as(usize, 1) << @intCast(n);
    var owned_ctx: ?[*]u8 = null;
    defer c.free(owned_ctx);
    const ctx: [*]u8 = if (contexts) |given| given else blk: {
        owned_ctx = abi.allocBytes(ctx_count) orelse return abi.ERR_OOM;
        _ = c.memset(owned_ctx, 0, ctx_count);
        break :blk owned_ctx.?;
    };
    const sltp: usize = switch (template) {
        0 => 0x9B25,
        1 => 0x0795,
        2 => 0x00E5,
        else => 0x0195,
    };
    var ltp: u1 = 0;
    var y: usize = 0;
    while (y < bmp.h) : (y += 1) {
        if (tpgdon) {
            const sl = mq.decode(&ctx[sltp]);
            ltp ^= sl;
            if (ltp == 1) {
                if (y > 0) _ = c.memcpy(bmp.pixels + y * bmp.w, bmp.pixels + (y - 1) * bmp.w, bmp.w);
                continue;
            }
        }
        var x: usize = 0;
        while (x < bmp.w) : (x += 1) {
            if (skip) |sk| {
                if (sk[y * bmp.w + x] != 0) {
                    bmp.set(x, y, 0);
                    continue;
                }
            }
            var context: usize = 0;
            var i: usize = 0;
            while (i < n) : (i += 1) {
                context = (context << 1) | bmp.get(@as(i64, @intCast(x)) + pixels[i][0], @as(i64, @intCast(y)) + pixels[i][1]);
            }
            bmp.set(x, y, mq.decode(&ctx[context]));
        }
    }
    return abi.OK;
}
fn jbGenericArith(mq: *MqDecoder, bmp: *JbBitmap, template: u8, at: *const [4][2]i8, tpgdon: bool, contexts: ?[*]u8) c_int {
    return jbGenericArithSkip(mq, bmp, template, at, tpgdon, contexts, null);
}
fn jbGenericArithExt(mq: *MqDecoder, bmp: *JbBitmap, at: *const [12][2]i8, tpgdon: bool) c_int {
    const fixed = [12][2]i32{ .{ -1, -2 }, .{ 0, -2 }, .{ 1, -2 }, .{ -2, -1 }, .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ 2, -1 }, .{ -4, 0 }, .{ -3, 0 }, .{ -2, 0 }, .{ -1, 0 } };
    const ctx = abi.allocBytes(1 << 24) orelse return abi.ERR_OOM;
    defer c.free(ctx);
    _ = c.memset(ctx, 0, 1 << 24);
    var ltp: u1 = 0;
    var y: usize = 0;
    while (y < bmp.h) : (y += 1) {
        if (tpgdon) {
            ltp ^= mq.decode(&ctx[0x0025]);
            if (ltp == 1) {
                if (y > 0) _ = c.memcpy(bmp.pixels + y * bmp.w, bmp.pixels + (y - 1) * bmp.w, bmp.w);
                continue;
            }
        }
        var x: usize = 0;
        while (x < bmp.w) : (x += 1) {
            var context: usize = 0;
            var i: usize = 0;
            while (i < 12) : (i += 1) {
                context = (context << 1) | bmp.get(@as(i64, @intCast(x)) + at[i][0], @as(i64, @intCast(y)) + at[i][1]);
            }
            i = 0;
            while (i < 12) : (i += 1) {
                context = (context << 1) | bmp.get(@as(i64, @intCast(x)) + fixed[i][0], @as(i64, @intCast(y)) + fixed[i][1]);
            }
            bmp.set(x, y, mq.decode(&ctx[context]));
        }
    }
    return abi.OK;
}
fn jbGenericMmrBits(br: *BitReader, bmp: *JbBitmap) c_int {
    const row = abi.allocBytes(@max(bmp.w, 1)) orelse return abi.ERR_OOM;
    defer c.free(row);
    const ref = abi.allocBytes(@max(bmp.w, 1)) orelse return abi.ERR_OOM;
    defer c.free(ref);
    _ = c.memset(ref, 0, @max(bmp.w, 1));
    var y: usize = 0;
    while (y < bmp.h) : (y += 1) {
        _ = c.memset(row, 0, @max(bmp.w, 1));
        if (!faxRow2d(br, row, ref, bmp.w)) return abi.ERR_PARSE;
        _ = c.memcpy(bmp.pixels + y * bmp.w, row, bmp.w);
        _ = c.memcpy(ref, row, bmp.w);
    }
    return abi.OK;
}
fn jbGenericMmr(data: []const u8, bmp: *JbBitmap) c_int {
    var br = BitReader{ .data = data };
    return jbGenericMmrBits(&br, bmp);
}
const JbIntCtx = struct {
    ctx: [512]u8 = @splat(0),
    fn decodeBit(self: *JbIntCtx, mq: *MqDecoder, prev: *usize) u1 {
        const bit = mq.decode(&self.ctx[prev.*]);
        prev.* = ((prev.* << 1) | bit);
        if (prev.* >= 256) prev.* = (prev.* & 255) | 256;
        return bit;
    }
    fn decode(self: *JbIntCtx, mq: *MqDecoder, out: *i64) bool {
        var prev: usize = 1;
        const sign = self.decodeBit(mq, &prev);
        var n_tail: usize = 2;
        var offset: i64 = 0;
        if (self.decodeBit(mq, &prev) == 1) {
            if (self.decodeBit(mq, &prev) == 1) {
                if (self.decodeBit(mq, &prev) == 1) {
                    if (self.decodeBit(mq, &prev) == 1) {
                        if (self.decodeBit(mq, &prev) == 1) {
                            n_tail = 32;
                            offset = 4436;
                        } else {
                            n_tail = 12;
                            offset = 340;
                        }
                    } else {
                        n_tail = 8;
                        offset = 84;
                    }
                } else {
                    n_tail = 6;
                    offset = 20;
                }
            } else {
                n_tail = 4;
                offset = 4;
            }
        }
        var v: i64 = 0;
        var i: usize = 0;
        while (i < n_tail) : (i += 1) {
            v = (v << 1) | self.decodeBit(mq, &prev);
        }
        v += offset;
        if (sign == 1) {
            if (v == 0) return true;
            v = -v;
        }
        out.* = v;
        return false;
    }
};
fn jbDecodeId(mq: *MqDecoder, ctx: [*]u8, code_len: usize) usize {
    var prev: usize = 1;
    var i: usize = 0;
    while (i < code_len) : (i += 1) {
        const bit = mq.decode(&ctx[prev]);
        prev = (prev << 1) | bit;
    }
    return prev - (@as(usize, 1) << @intCast(code_len));
}
fn jbCeilLog2(v: usize) usize {
    var n: usize = 0;
    var p: usize = 1;
    while (p < v) {
        p <<= 1;
        n += 1;
    }
    return n;
}

const JbHuffLine = struct { prefix: u8, range_bits: u8, low: i64, kind: u8 };
const JbHuffTable = struct {
    lines: ?[*]JbHuffLine = null,
    codes: ?[*]u32 = null,
    count: usize = 0,
    fn destroy(self: *JbHuffTable) void {
        c.free(self.lines);
        c.free(self.codes);
        self.lines = null;
        self.codes = null;
        self.count = 0;
    }
    fn decode(self: *const JbHuffTable, br: *BitReader, out: *i64) ?bool {
        var code: u32 = 0;
        var len: usize = 0;
        while (len < 32) {
            const bit = br.bit() orelse return null;
            len += 1;
            code = (code << 1) | bit;
            var i: usize = 0;
            while (i < self.count) : (i += 1) {
                const line = self.lines.?[i];
                if (line.prefix == len and self.codes.?[i] == code) {
                    if (line.kind == 2) return true;
                    const offset: i64 = if (line.range_bits > 0) @intCast(br.bits(line.range_bits) orelse return null) else 0;
                    out.* = if (line.kind == 1) line.low - offset else line.low + offset;
                    return false;
                }
            }
        }
        return null;
    }
};
fn jbHuffBuild(lines: []const JbHuffLine) ?JbHuffTable {
    if (lines.len == 0 or lines.len > 65536) return null;
    var counts: [33]u64 = @splat(0);
    for (lines) |line| {
        if (line.prefix > 32 or line.range_bits > 32 or line.kind > 2) return null;
        if (line.prefix > 0) counts[line.prefix] += 1;
    }
    var next_code: [33]u64 = @splat(0);
    var code: u64 = 0;
    var len: usize = 1;
    while (len <= 32) : (len += 1) {
        code = (code + counts[len - 1]) << 1;
        next_code[len] = code;
        if (code + counts[len] > (@as(u64, 1) << @intCast(len))) return null;
    }
    const mem_lines = c.malloc(lines.len * @sizeOf(JbHuffLine)) orelse return null;
    const owned_lines: [*]JbHuffLine = @ptrCast(@alignCast(mem_lines));
    const mem_codes = c.malloc(lines.len * @sizeOf(u32)) orelse {
        c.free(mem_lines);
        return null;
    };
    const owned_codes: [*]u32 = @ptrCast(@alignCast(mem_codes));
    for (lines, 0..) |line, i| {
        owned_lines[i] = line;
        if (line.prefix > 0) {
            owned_codes[i] = @intCast(next_code[line.prefix]);
            next_code[line.prefix] += 1;
        } else {
            owned_codes[i] = 0;
        }
    }
    return .{ .lines = owned_lines, .codes = owned_codes, .count = lines.len };
}
const jb_huff_b1 = [_]JbHuffLine{ .{ .prefix = 1, .range_bits = 4, .low = 0, .kind = 0 }, .{ .prefix = 2, .range_bits = 8, .low = 16, .kind = 0 }, .{ .prefix = 3, .range_bits = 16, .low = 272, .kind = 0 }, .{ .prefix = 3, .range_bits = 32, .low = 65808, .kind = 0 } };
const jb_huff_b2 = [_]JbHuffLine{ .{ .prefix = 1, .range_bits = 0, .low = 0, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 4, .range_bits = 3, .low = 3, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = 11, .kind = 0 }, .{ .prefix = 6, .range_bits = 32, .low = 75, .kind = 0 }, .{ .prefix = 6, .range_bits = 0, .low = 0, .kind = 2 } };
const jb_huff_b3 = [_]JbHuffLine{ .{ .prefix = 8, .range_bits = 8, .low = -256, .kind = 0 }, .{ .prefix = 1, .range_bits = 0, .low = 0, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 4, .range_bits = 3, .low = 3, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = 11, .kind = 0 }, .{ .prefix = 8, .range_bits = 32, .low = -257, .kind = 1 }, .{ .prefix = 7, .range_bits = 32, .low = 75, .kind = 0 }, .{ .prefix = 6, .range_bits = 0, .low = 0, .kind = 2 } };
const jb_huff_b4 = [_]JbHuffLine{ .{ .prefix = 1, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 3, .kind = 0 }, .{ .prefix = 4, .range_bits = 3, .low = 4, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = 12, .kind = 0 }, .{ .prefix = 5, .range_bits = 32, .low = 76, .kind = 0 } };
const jb_huff_b5 = [_]JbHuffLine{ .{ .prefix = 7, .range_bits = 8, .low = -255, .kind = 0 }, .{ .prefix = 1, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 3, .kind = 0 }, .{ .prefix = 4, .range_bits = 3, .low = 4, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = 12, .kind = 0 }, .{ .prefix = 7, .range_bits = 32, .low = -256, .kind = 1 }, .{ .prefix = 6, .range_bits = 32, .low = 76, .kind = 0 } };
const jb_huff_b6 = [_]JbHuffLine{ .{ .prefix = 5, .range_bits = 10, .low = -2048, .kind = 0 }, .{ .prefix = 4, .range_bits = 9, .low = -1024, .kind = 0 }, .{ .prefix = 4, .range_bits = 8, .low = -512, .kind = 0 }, .{ .prefix = 4, .range_bits = 7, .low = -256, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = -128, .kind = 0 }, .{ .prefix = 5, .range_bits = 5, .low = -64, .kind = 0 }, .{ .prefix = 4, .range_bits = 5, .low = -32, .kind = 0 }, .{ .prefix = 2, .range_bits = 7, .low = 0, .kind = 0 }, .{ .prefix = 3, .range_bits = 7, .low = 128, .kind = 0 }, .{ .prefix = 3, .range_bits = 8, .low = 256, .kind = 0 }, .{ .prefix = 4, .range_bits = 9, .low = 512, .kind = 0 }, .{ .prefix = 4, .range_bits = 10, .low = 1024, .kind = 0 }, .{ .prefix = 6, .range_bits = 32, .low = -2049, .kind = 1 }, .{ .prefix = 6, .range_bits = 32, .low = 2048, .kind = 0 } };
const jb_huff_b7 = [_]JbHuffLine{ .{ .prefix = 4, .range_bits = 9, .low = -1024, .kind = 0 }, .{ .prefix = 3, .range_bits = 8, .low = -512, .kind = 0 }, .{ .prefix = 4, .range_bits = 7, .low = -256, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = -128, .kind = 0 }, .{ .prefix = 5, .range_bits = 5, .low = -64, .kind = 0 }, .{ .prefix = 4, .range_bits = 5, .low = -32, .kind = 0 }, .{ .prefix = 4, .range_bits = 5, .low = 0, .kind = 0 }, .{ .prefix = 5, .range_bits = 5, .low = 32, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = 64, .kind = 0 }, .{ .prefix = 4, .range_bits = 7, .low = 128, .kind = 0 }, .{ .prefix = 3, .range_bits = 8, .low = 256, .kind = 0 }, .{ .prefix = 3, .range_bits = 9, .low = 512, .kind = 0 }, .{ .prefix = 3, .range_bits = 10, .low = 1024, .kind = 0 }, .{ .prefix = 5, .range_bits = 32, .low = -1025, .kind = 1 }, .{ .prefix = 5, .range_bits = 32, .low = 2048, .kind = 0 } };
const jb_huff_b8 = [_]JbHuffLine{ .{ .prefix = 8, .range_bits = 3, .low = -15, .kind = 0 }, .{ .prefix = 9, .range_bits = 1, .low = -7, .kind = 0 }, .{ .prefix = 8, .range_bits = 1, .low = -5, .kind = 0 }, .{ .prefix = 9, .range_bits = 0, .low = -3, .kind = 0 }, .{ .prefix = 7, .range_bits = 0, .low = -2, .kind = 0 }, .{ .prefix = 4, .range_bits = 0, .low = -1, .kind = 0 }, .{ .prefix = 2, .range_bits = 1, .low = 0, .kind = 0 }, .{ .prefix = 5, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 6, .range_bits = 0, .low = 3, .kind = 0 }, .{ .prefix = 3, .range_bits = 4, .low = 4, .kind = 0 }, .{ .prefix = 6, .range_bits = 1, .low = 20, .kind = 0 }, .{ .prefix = 4, .range_bits = 4, .low = 22, .kind = 0 }, .{ .prefix = 4, .range_bits = 5, .low = 38, .kind = 0 }, .{ .prefix = 5, .range_bits = 6, .low = 70, .kind = 0 }, .{ .prefix = 5, .range_bits = 7, .low = 134, .kind = 0 }, .{ .prefix = 6, .range_bits = 7, .low = 262, .kind = 0 }, .{ .prefix = 7, .range_bits = 8, .low = 390, .kind = 0 }, .{ .prefix = 6, .range_bits = 10, .low = 646, .kind = 0 }, .{ .prefix = 9, .range_bits = 32, .low = -16, .kind = 1 }, .{ .prefix = 9, .range_bits = 32, .low = 1670, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 0, .kind = 2 } };
const jb_huff_b9 = [_]JbHuffLine{ .{ .prefix = 8, .range_bits = 4, .low = -31, .kind = 0 }, .{ .prefix = 9, .range_bits = 2, .low = -15, .kind = 0 }, .{ .prefix = 8, .range_bits = 2, .low = -11, .kind = 0 }, .{ .prefix = 9, .range_bits = 1, .low = -7, .kind = 0 }, .{ .prefix = 7, .range_bits = 1, .low = -5, .kind = 0 }, .{ .prefix = 4, .range_bits = 1, .low = -3, .kind = 0 }, .{ .prefix = 3, .range_bits = 1, .low = -1, .kind = 0 }, .{ .prefix = 3, .range_bits = 1, .low = 1, .kind = 0 }, .{ .prefix = 5, .range_bits = 1, .low = 3, .kind = 0 }, .{ .prefix = 6, .range_bits = 1, .low = 5, .kind = 0 }, .{ .prefix = 3, .range_bits = 5, .low = 7, .kind = 0 }, .{ .prefix = 6, .range_bits = 2, .low = 39, .kind = 0 }, .{ .prefix = 4, .range_bits = 5, .low = 43, .kind = 0 }, .{ .prefix = 4, .range_bits = 6, .low = 75, .kind = 0 }, .{ .prefix = 5, .range_bits = 7, .low = 139, .kind = 0 }, .{ .prefix = 5, .range_bits = 8, .low = 267, .kind = 0 }, .{ .prefix = 6, .range_bits = 8, .low = 523, .kind = 0 }, .{ .prefix = 7, .range_bits = 9, .low = 779, .kind = 0 }, .{ .prefix = 6, .range_bits = 11, .low = 1291, .kind = 0 }, .{ .prefix = 9, .range_bits = 32, .low = -32, .kind = 1 }, .{ .prefix = 9, .range_bits = 32, .low = 3339, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 0, .kind = 2 } };
const jb_huff_b10 = [_]JbHuffLine{ .{ .prefix = 7, .range_bits = 4, .low = -21, .kind = 0 }, .{ .prefix = 8, .range_bits = 0, .low = -5, .kind = 0 }, .{ .prefix = 7, .range_bits = 0, .low = -4, .kind = 0 }, .{ .prefix = 5, .range_bits = 0, .low = -3, .kind = 0 }, .{ .prefix = 2, .range_bits = 2, .low = -2, .kind = 0 }, .{ .prefix = 5, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 6, .range_bits = 0, .low = 3, .kind = 0 }, .{ .prefix = 7, .range_bits = 0, .low = 4, .kind = 0 }, .{ .prefix = 8, .range_bits = 0, .low = 5, .kind = 0 }, .{ .prefix = 2, .range_bits = 6, .low = 6, .kind = 0 }, .{ .prefix = 5, .range_bits = 5, .low = 70, .kind = 0 }, .{ .prefix = 6, .range_bits = 5, .low = 102, .kind = 0 }, .{ .prefix = 6, .range_bits = 6, .low = 134, .kind = 0 }, .{ .prefix = 6, .range_bits = 7, .low = 198, .kind = 0 }, .{ .prefix = 6, .range_bits = 8, .low = 326, .kind = 0 }, .{ .prefix = 6, .range_bits = 9, .low = 582, .kind = 0 }, .{ .prefix = 6, .range_bits = 10, .low = 1094, .kind = 0 }, .{ .prefix = 7, .range_bits = 11, .low = 2118, .kind = 0 }, .{ .prefix = 8, .range_bits = 32, .low = -22, .kind = 1 }, .{ .prefix = 8, .range_bits = 32, .low = 4166, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 0, .kind = 2 } };
const jb_huff_b11 = [_]JbHuffLine{ .{ .prefix = 1, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 2, .range_bits = 1, .low = 2, .kind = 0 }, .{ .prefix = 4, .range_bits = 0, .low = 4, .kind = 0 }, .{ .prefix = 4, .range_bits = 1, .low = 5, .kind = 0 }, .{ .prefix = 5, .range_bits = 1, .low = 7, .kind = 0 }, .{ .prefix = 5, .range_bits = 2, .low = 9, .kind = 0 }, .{ .prefix = 6, .range_bits = 2, .low = 13, .kind = 0 }, .{ .prefix = 7, .range_bits = 2, .low = 17, .kind = 0 }, .{ .prefix = 7, .range_bits = 3, .low = 21, .kind = 0 }, .{ .prefix = 7, .range_bits = 4, .low = 29, .kind = 0 }, .{ .prefix = 7, .range_bits = 5, .low = 45, .kind = 0 }, .{ .prefix = 7, .range_bits = 6, .low = 77, .kind = 0 }, .{ .prefix = 7, .range_bits = 32, .low = 141, .kind = 0 } };
const jb_huff_b12 = [_]JbHuffLine{ .{ .prefix = 1, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 2, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 3, .range_bits = 1, .low = 3, .kind = 0 }, .{ .prefix = 5, .range_bits = 0, .low = 5, .kind = 0 }, .{ .prefix = 5, .range_bits = 1, .low = 6, .kind = 0 }, .{ .prefix = 6, .range_bits = 1, .low = 8, .kind = 0 }, .{ .prefix = 7, .range_bits = 0, .low = 10, .kind = 0 }, .{ .prefix = 7, .range_bits = 1, .low = 11, .kind = 0 }, .{ .prefix = 7, .range_bits = 2, .low = 13, .kind = 0 }, .{ .prefix = 7, .range_bits = 3, .low = 17, .kind = 0 }, .{ .prefix = 7, .range_bits = 4, .low = 25, .kind = 0 }, .{ .prefix = 8, .range_bits = 5, .low = 41, .kind = 0 }, .{ .prefix = 8, .range_bits = 32, .low = 73, .kind = 0 } };
const jb_huff_b13 = [_]JbHuffLine{ .{ .prefix = 1, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 4, .range_bits = 0, .low = 3, .kind = 0 }, .{ .prefix = 5, .range_bits = 0, .low = 4, .kind = 0 }, .{ .prefix = 4, .range_bits = 1, .low = 5, .kind = 0 }, .{ .prefix = 3, .range_bits = 3, .low = 7, .kind = 0 }, .{ .prefix = 6, .range_bits = 1, .low = 15, .kind = 0 }, .{ .prefix = 6, .range_bits = 2, .low = 17, .kind = 0 }, .{ .prefix = 6, .range_bits = 3, .low = 21, .kind = 0 }, .{ .prefix = 6, .range_bits = 4, .low = 29, .kind = 0 }, .{ .prefix = 6, .range_bits = 5, .low = 45, .kind = 0 }, .{ .prefix = 7, .range_bits = 6, .low = 77, .kind = 0 }, .{ .prefix = 7, .range_bits = 32, .low = 141, .kind = 0 } };
const jb_huff_b14 = [_]JbHuffLine{ .{ .prefix = 3, .range_bits = 0, .low = -2, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = -1, .kind = 0 }, .{ .prefix = 1, .range_bits = 0, .low = 0, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 2, .kind = 0 } };
const jb_huff_b15 = [_]JbHuffLine{ .{ .prefix = 7, .range_bits = 4, .low = -24, .kind = 0 }, .{ .prefix = 6, .range_bits = 2, .low = -8, .kind = 0 }, .{ .prefix = 5, .range_bits = 1, .low = -4, .kind = 0 }, .{ .prefix = 4, .range_bits = 0, .low = -2, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = -1, .kind = 0 }, .{ .prefix = 1, .range_bits = 0, .low = 0, .kind = 0 }, .{ .prefix = 3, .range_bits = 0, .low = 1, .kind = 0 }, .{ .prefix = 4, .range_bits = 0, .low = 2, .kind = 0 }, .{ .prefix = 5, .range_bits = 1, .low = 3, .kind = 0 }, .{ .prefix = 6, .range_bits = 2, .low = 5, .kind = 0 }, .{ .prefix = 7, .range_bits = 4, .low = 9, .kind = 0 }, .{ .prefix = 7, .range_bits = 32, .low = -25, .kind = 1 }, .{ .prefix = 7, .range_bits = 32, .low = 25, .kind = 0 } };
const jb_huff_std = [_][]const JbHuffLine{ &jb_huff_b1, &jb_huff_b2, &jb_huff_b3, &jb_huff_b4, &jb_huff_b5, &jb_huff_b6, &jb_huff_b7, &jb_huff_b8, &jb_huff_b9, &jb_huff_b10, &jb_huff_b11, &jb_huff_b12, &jb_huff_b13, &jb_huff_b14, &jb_huff_b15 };

fn jbParseHuffTable(data: []const u8) ?JbHuffTable {
    if (data.len < 9) return null;
    const flags = data[0];
    if (flags & 0x80 != 0) return null;
    const htoob = flags & 1 != 0;
    const htps: usize = ((flags >> 1) & 7) + 1;
    const htrs: usize = ((flags >> 4) & 7) + 1;
    const low: i64 = @as(i32, @bitCast((@as(u32, data[1]) << 24) | (@as(u32, data[2]) << 16) | (@as(u32, data[3]) << 8) | data[4]));
    const high: i64 = @as(i32, @bitCast((@as(u32, data[5]) << 24) | (@as(u32, data[6]) << 16) | (@as(u32, data[7]) << 8) | data[8]));
    if (high <= low) return null;
    var br = BitReader{ .data = data[9..] };
    var lines: ?[*]JbHuffLine = null;
    var count: usize = 0;
    var cap: usize = 0;
    defer c.free(lines);
    const push = struct {
        fn f(lines_p: *?[*]JbHuffLine, count_p: *usize, cap_p: *usize, line: JbHuffLine) bool {
            if (count_p.* == cap_p.*) {
                const ncap: usize = if (cap_p.* == 0) 16 else cap_p.* * 2;
                const mem = c.realloc(lines_p.*, ncap * @sizeOf(JbHuffLine)) orelse return false;
                lines_p.* = @ptrCast(@alignCast(mem));
                cap_p.* = ncap;
            }
            lines_p.*.?[count_p.*] = line;
            count_p.* += 1;
            return true;
        }
    }.f;
    var current: i64 = low;
    while (current < high) {
        if (count >= 65533) return null;
        const prefix = br.bits(htps) orelse return null;
        const range_bits = br.bits(htrs) orelse return null;
        if (prefix > 32 or range_bits > 32) return null;
        if (!push(&lines, &count, &cap, .{ .prefix = @intCast(prefix), .range_bits = @intCast(range_bits), .low = current, .kind = 0 })) return null;
        current += @as(i64, 1) << @intCast(range_bits);
    }
    const lower_prefix = br.bits(htps) orelse return null;
    const upper_prefix = br.bits(htps) orelse return null;
    if (lower_prefix > 32 or upper_prefix > 32) return null;
    if (!push(&lines, &count, &cap, .{ .prefix = @intCast(lower_prefix), .range_bits = 32, .low = low - 1, .kind = 1 })) return null;
    if (!push(&lines, &count, &cap, .{ .prefix = @intCast(upper_prefix), .range_bits = 32, .low = high, .kind = 0 })) return null;
    if (htoob) {
        const oob_prefix = br.bits(htps) orelse return null;
        if (oob_prefix > 32) return null;
        if (!push(&lines, &count, &cap, .{ .prefix = @intCast(oob_prefix), .range_bits = 0, .low = 0, .kind = 2 })) return null;
    }
    return jbHuffBuild(lines.?[0..count]);
}
const JbHuffEntry = struct { number: u32, table: JbHuffTable };
const JbSymbolDict = struct {
    number: u32,
    symbols: ?[*]JbBitmap = null,
    count: usize = 0,
    cap: usize = 0,
    fn add(self: *JbSymbolDict, bmp: JbBitmap) bool {
        if (self.count == self.cap) {
            const ncap: usize = if (self.cap == 0) 16 else self.cap * 2;
            const mem = c.realloc(self.symbols, ncap * @sizeOf(JbBitmap)) orelse return false;
            self.symbols = @ptrCast(@alignCast(mem));
            self.cap = ncap;
        }
        self.symbols.?[self.count] = bmp;
        self.count += 1;
        return true;
    }
    fn destroy(self: *JbSymbolDict) void {
        var i: usize = 0;
        while (i < self.count) : (i += 1) self.symbols.?[i].destroy();
        c.free(self.symbols);
    }
};
const JbSegment = struct {
    number: u32,
    seg_type: u8,
    page: u32,
    refs: [64]u32 = @splat(0),
    ref_count: usize = 0,
    data: []const u8,
};
fn jbReadU32(data: []const u8, pos: *usize) ?u32 {
    if (pos.* + 4 > data.len) return null;
    const v = (@as(u32, data[pos.*]) << 24) | (@as(u32, data[pos.* + 1]) << 16) | (@as(u32, data[pos.* + 2]) << 8) | data[pos.* + 3];
    pos.* += 4;
    return v;
}
fn jbReadU16(data: []const u8, pos: *usize) ?u16 {
    if (pos.* + 2 > data.len) return null;
    const v = (@as(u16, data[pos.*]) << 8) | data[pos.* + 1];
    pos.* += 2;
    return v;
}
fn jbParseSegment(data: []const u8, pos: *usize, seg: *JbSegment) bool {
    seg.number = jbReadU32(data, pos) orelse return false;
    if (pos.* >= data.len) return false;
    const flags = data[pos.*];
    pos.* += 1;
    seg.seg_type = flags & 0x3F;
    const page_long = flags & 0x40 != 0;
    if (pos.* >= data.len) return false;
    const ref_byte = data[pos.*];
    pos.* += 1;
    var ref_count: usize = ref_byte >> 5;
    if (ref_count == 7) {
        if (pos.* + 3 > data.len) return false;
        ref_count = ((@as(usize, ref_byte & 0x1F)) << 24) | (@as(usize, data[pos.*]) << 16) | (@as(usize, data[pos.* + 1]) << 8) | data[pos.* + 2];
        pos.* += 3;
        const retain_bytes = (ref_count + 7) / 8;
        if (pos.* + retain_bytes > data.len) return false;
        pos.* += retain_bytes;
    }
    seg.ref_count = @min(ref_count, 64);
    const ref_size: usize = if (seg.number <= 256) 1 else if (seg.number <= 65536) 2 else 4;
    var i: usize = 0;
    while (i < ref_count) : (i += 1) {
        var v: u32 = 0;
        var j: usize = 0;
        while (j < ref_size) : (j += 1) {
            if (pos.* >= data.len) return false;
            v = (v << 8) | data[pos.*];
            pos.* += 1;
        }
        if (i < 64) seg.refs[i] = v;
    }
    if (page_long) {
        seg.page = jbReadU32(data, pos) orelse return false;
    } else {
        if (pos.* >= data.len) return false;
        seg.page = data[pos.*];
        pos.* += 1;
    }
    const data_len = jbReadU32(data, pos) orelse return false;
    if (data_len == 0xFFFFFFFF) {
        if (seg.seg_type != 38 and seg.seg_type != 39) return false;
        const rest = data[pos.*..];
        var scan: usize = 0;
        var found: ?usize = null;
        while (scan + 6 <= rest.len) : (scan += 1) {
            if (rest[scan] == 0xFF and rest[scan + 1] == 0xAC) {
                found = scan;
                break;
            }
        }
        const end = found orelse return false;
        seg.data = rest[0..end];
        pos.* += end + 6;
        return true;
    }
    if (pos.* + data_len > data.len) return false;
    seg.data = data[pos.* .. pos.* + data_len];
    pos.* += data_len;
    return true;
}
const JbRegionInfo = struct { w: usize, h: usize, x: i64, y: i64, op: u8 };
fn jbRegionInfo(data: []const u8, pos: *usize) ?JbRegionInfo {
    const w = jbReadU32(data, pos) orelse return null;
    const h = jbReadU32(data, pos) orelse return null;
    const x = jbReadU32(data, pos) orelse return null;
    const y = jbReadU32(data, pos) orelse return null;
    if (pos.* >= data.len) return null;
    const op = data[pos.*] & 7;
    pos.* += 1;
    return .{ .w = w, .h = h, .x = x, .y = y, .op = if (op == 4) 4 else op & 3 };
}
fn jbRefinement(mq: *MqDecoder, ref: *const JbBitmap, out: *JbBitmap, dx: i64, dy: i64, template: u8, at: *const [2][2]i8, contexts: ?[*]u8, tpgdon: bool) c_int {
    const ctx_count: usize = if (template == 0) 8192 else 1024;
    var owned: ?[*]u8 = null;
    defer c.free(owned);
    const ctx: [*]u8 = if (contexts) |given| given else blk: {
        owned = abi.allocBytes(ctx_count) orelse return abi.ERR_OOM;
        _ = c.memset(owned, 0, ctx_count);
        break :blk owned.?;
    };
    var ltp: u1 = 0;
    var y: usize = 0;
    while (y < out.h) : (y += 1) {
        if (tpgdon) {
            const sltp: usize = if (template == 0) 0x0010 else 0x0008;
            ltp ^= mq.decode(&ctx[sltp]);
            if (ltp == 1) {
                var x: usize = 0;
                while (x < out.w) : (x += 1) {
                    out.set(x, y, ref.get(@as(i64, @intCast(x)) - dx, @as(i64, @intCast(y)) - dy));
                }
                continue;
            }
        }
        var x: usize = 0;
        while (x < out.w) : (x += 1) {
            const rx = @as(i64, @intCast(x)) - dx;
            const ry = @as(i64, @intCast(y)) - dy;
            var context: usize = 0;
            if (template == 0) {
                const pts = [_][2]i64{
                    .{ @as(i64, at[0][0]), @as(i64, at[0][1]) }, .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 },
                    .{ @as(i64, at[1][0]), @as(i64, at[1][1]) }, .{ -1, 0 },  .{ 1, 0 },  .{ -1, 1 },
                    .{ 0, 1 },                                   .{ 1, 1 },
                };
                for (pts) |pt| context = (context << 1) | ref.get(rx + pt[0], ry + pt[1]);
                context = (context << 1) | out.get(@as(i64, @intCast(x)) - 1, @as(i64, @intCast(y)) - 1);
                context = (context << 1) | out.get(@as(i64, @intCast(x)), @as(i64, @intCast(y)) - 1);
                context = (context << 1) | out.get(@as(i64, @intCast(x)) + 1, @as(i64, @intCast(y)) - 1);
            } else {
                const pts = [_][2]i64{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };
                for (pts) |pt| context = (context << 1) | ref.get(rx + pt[0], ry + pt[1]);
                context = (context << 1) | out.get(@as(i64, @intCast(x)) - 1, @as(i64, @intCast(y)));
                context = (context << 1) | out.get(@as(i64, @intCast(x)), @as(i64, @intCast(y)) - 1);
            }
            out.set(x, y, mq.decode(&ctx[context]));
        }
    }
    return abi.OK;
}
const JbIntermediate = struct { number: u32, bmp: JbBitmap };
const JbPatternDict = struct {
    number: u32,
    pw: usize,
    ph: usize,
    graymax: usize,
    patterns: ?[*]JbBitmap = null,
    count: usize = 0,
    fn destroy(self: *JbPatternDict) void {
        var i: usize = 0;
        while (i < self.count) : (i += 1) self.patterns.?[i].destroy();
        c.free(self.patterns);
    }
};
const JbState = struct {
    dicts: ?[*]JbSymbolDict = null,
    dict_len: usize = 0,
    dict_cap: usize = 0,
    intermediates: ?[*]JbIntermediate = null,
    inter_len: usize = 0,
    inter_cap: usize = 0,
    tables: ?[*]JbHuffEntry = null,
    table_len: usize = 0,
    table_cap: usize = 0,
    patdicts: ?[*]JbPatternDict = null,
    patdict_len: usize = 0,
    patdict_cap: usize = 0,
    page: ?JbBitmap = null,
    fn destroy(self: *JbState) void {
        var i: usize = 0;
        while (i < self.dict_len) : (i += 1) self.dicts.?[i].destroy();
        c.free(self.dicts);
        i = 0;
        while (i < self.inter_len) : (i += 1) self.intermediates.?[i].bmp.destroy();
        c.free(self.intermediates);
        i = 0;
        while (i < self.table_len) : (i += 1) self.tables.?[i].table.destroy();
        c.free(self.tables);
        i = 0;
        while (i < self.patdict_len) : (i += 1) self.patdicts.?[i].destroy();
        c.free(self.patdicts);
        if (self.page) |*p| p.destroy();
    }
    fn findDict(self: *JbState, number: u32) ?*JbSymbolDict {
        var i = self.dict_len;
        while (i > 0) {
            i -= 1;
            if (self.dicts.?[i].number == number) return &self.dicts.?[i];
        }
        return null;
    }
    fn addDict(self: *JbState, dict: JbSymbolDict) bool {
        if (self.dict_len == self.dict_cap) {
            const ncap: usize = if (self.dict_cap == 0) 8 else self.dict_cap * 2;
            const mem = c.realloc(self.dicts, ncap * @sizeOf(JbSymbolDict)) orelse return false;
            self.dicts = @ptrCast(@alignCast(mem));
            self.dict_cap = ncap;
        }
        self.dicts.?[self.dict_len] = dict;
        self.dict_len += 1;
        return true;
    }
    fn addIntermediate(self: *JbState, number: u32, bmp: JbBitmap) bool {
        if (self.inter_len == self.inter_cap) {
            const ncap: usize = if (self.inter_cap == 0) 8 else self.inter_cap * 2;
            const mem = c.realloc(self.intermediates, ncap * @sizeOf(JbIntermediate)) orelse return false;
            self.intermediates = @ptrCast(@alignCast(mem));
            self.inter_cap = ncap;
        }
        self.intermediates.?[self.inter_len] = .{ .number = number, .bmp = bmp };
        self.inter_len += 1;
        return true;
    }
    fn addTable(self: *JbState, number: u32, table: JbHuffTable) bool {
        if (self.table_len == self.table_cap) {
            const ncap: usize = if (self.table_cap == 0) 8 else self.table_cap * 2;
            const mem = c.realloc(self.tables, ncap * @sizeOf(JbHuffEntry)) orelse return false;
            self.tables = @ptrCast(@alignCast(mem));
            self.table_cap = ncap;
        }
        self.tables.?[self.table_len] = .{ .number = number, .table = table };
        self.table_len += 1;
        return true;
    }
    fn findTable(self: *JbState, number: u32) ?*JbHuffTable {
        var i = self.table_len;
        while (i > 0) {
            i -= 1;
            if (self.tables.?[i].number == number) return &self.tables.?[i].table;
        }
        return null;
    }
    fn addPatternDict(self: *JbState, dict: JbPatternDict) bool {
        if (self.patdict_len == self.patdict_cap) {
            const ncap: usize = if (self.patdict_cap == 0) 8 else self.patdict_cap * 2;
            const mem = c.realloc(self.patdicts, ncap * @sizeOf(JbPatternDict)) orelse return false;
            self.patdicts = @ptrCast(@alignCast(mem));
            self.patdict_cap = ncap;
        }
        self.patdicts.?[self.patdict_len] = dict;
        self.patdict_len += 1;
        return true;
    }
    fn findPatternDict(self: *JbState, number: u32) ?*JbPatternDict {
        var i = self.patdict_len;
        while (i > 0) {
            i -= 1;
            if (self.patdicts.?[i].number == number) return &self.patdicts.?[i];
        }
        return null;
    }
    fn findIntermediate(self: *JbState, number: u32) ?*JbBitmap {
        var i = self.inter_len;
        while (i > 0) {
            i -= 1;
            if (self.intermediates.?[i].number == number) return &self.intermediates.?[i].bmp;
        }
        return null;
    }
};
fn jbCollectSymbols(state: *JbState, seg: *const JbSegment, out: *?[*]*JbBitmap, out_count: *usize) c_int {
    var total: usize = 0;
    var i: usize = 0;
    while (i < seg.ref_count) : (i += 1) {
        if (state.findDict(seg.refs[i])) |dict| total += dict.count;
    }
    out_count.* = total;
    if (total == 0) {
        out.* = null;
        return abi.OK;
    }
    const mem = c.malloc(total * @sizeOf(*JbBitmap)) orelse return abi.ERR_OOM;
    const list: [*]*JbBitmap = @ptrCast(@alignCast(mem));
    var at: usize = 0;
    i = 0;
    while (i < seg.ref_count) : (i += 1) {
        if (state.findDict(seg.refs[i])) |dict| {
            var j: usize = 0;
            while (j < dict.count) : (j += 1) {
                list[at] = &dict.symbols.?[j];
                at += 1;
            }
        }
    }
    out.* = list;
    return abi.OK;
}

fn jbHuffPick(state: *JbState, seg: *const JbSegment, next_custom: *usize, choice: i8, owned: *?JbHuffTable) ?*const JbHuffTable {
    if (choice == 0) return null;
    if (choice > 0) {
        owned.* = jbHuffBuild(jb_huff_std[@intCast(choice - 1)]) orelse return null;
        return &owned.*.?;
    }
    var seen: usize = 0;
    var i: usize = 0;
    while (i < seg.ref_count) : (i += 1) {
        if (state.findTable(seg.refs[i])) |table| {
            if (seen == next_custom.*) {
                next_custom.* += 1;
                return table;
            }
            seen += 1;
        }
    }
    return null;
}
fn jbHuffTableSegment(state: *JbState, seg: *const JbSegment) c_int {
    var table = jbParseHuffTable(seg.data) orelse return abi.ERR_PARSE;
    if (!state.addTable(seg.number, table)) {
        table.destroy();
        return abi.ERR_OOM;
    }
    return abi.OK;
}
const JbTextParams = struct {
    log2_strips: u3 = 0,
    ref_corner: u8 = 0,
    transposed: bool = false,
    comb_op: u8 = 0,
    def_pixel: u8 = 0,
    ds_offset: i64 = 0,
    sbrtemplate: u8 = 0,
    sbrefine: bool = false,
    num_instances: usize = 0,
};
fn jbPlaceSymbol(out_bmp: *JbBitmap, symbol: *const JbBitmap, params: JbTextParams, cur_s: i64, strip_t: i64) void {
    const sw: i64 = @intCast(symbol.w);
    const sh: i64 = @intCast(symbol.h);
    var px: i64 = 0;
    var py: i64 = 0;
    if (!params.transposed) {
        px = if (params.ref_corner == 1 or params.ref_corner == 3) cur_s - sw + 1 else cur_s;
        py = if (params.ref_corner == 2 or params.ref_corner == 3) strip_t - sh + 1 else strip_t;
    } else {
        py = if (params.ref_corner == 1 or params.ref_corner == 3) cur_s - sh + 1 else cur_s;
        px = if (params.ref_corner == 2 or params.ref_corner == 3) strip_t - sw + 1 else strip_t;
    }
    out_bmp.combine(symbol, px, py, params.comb_op);
}
fn jbAdvanceS(params: JbTextParams, symbol: *const JbBitmap, cur_s: *i64, ids: i64) void {
    const advance_base: i64 = if (!params.transposed) @as(i64, @intCast(symbol.w)) - 1 else @as(i64, @intCast(symbol.h)) - 1;
    if (params.ref_corner == 1 or params.ref_corner == 3) {
        cur_s.* -= advance_base;
    } else {
        cur_s.* += advance_base;
    }
    cur_s.* += params.ds_offset + ids;
}
fn jbTextArithCore(mq: *MqDecoder, syms: ?[*]*JbBitmap, sym_count: usize, out_bmp: *JbBitmap, params: JbTextParams, rat: *const [2][2]i8, shared_ref_ctx: ?[*]u8) c_int {
    if (sym_count == 0 and params.num_instances > 0) return abi.ERR_PARSE;
    _ = c.memset(out_bmp.pixels, params.def_pixel, @max(out_bmp.w * out_bmp.h, 1));
    var iadt = JbIntCtx{};
    var iafs = JbIntCtx{};
    var iads = JbIntCtx{};
    var iaai = JbIntCtx{};
    var iardw = JbIntCtx{};
    var iardh = JbIntCtx{};
    var iardx = JbIntCtx{};
    var iardy = JbIntCtx{};
    const id_len = jbCeilLog2(@max(sym_count, 1));
    const id_ctx_count: usize = @as(usize, 1) << @intCast(id_len + 1);
    const id_ctx = abi.allocBytes(id_ctx_count) orelse return abi.ERR_OOM;
    defer c.free(id_ctx);
    _ = c.memset(id_ctx, 0, id_ctx_count);
    const ref_ctx_count: usize = if (params.sbrtemplate == 0) 8192 else 1024;
    var owned_ref_ctx: ?[*]u8 = null;
    defer c.free(owned_ref_ctx);
    var ref_ctx: ?[*]u8 = shared_ref_ctx;
    if (params.sbrefine and ref_ctx == null) {
        owned_ref_ctx = abi.allocBytes(ref_ctx_count) orelse return abi.ERR_OOM;
        _ = c.memset(owned_ref_ctx, 0, ref_ctx_count);
        ref_ctx = owned_ref_ctx;
    }
    const strips: i64 = @as(i64, 1) << params.log2_strips;
    var first_t: i64 = 0;
    if (iadt.decode(mq, &first_t)) return abi.ERR_PARSE;
    var strip_t: i64 = -first_t * strips;
    var first_s: i64 = 0;
    var instances: usize = 0;
    var strip_guard: usize = 0;
    while (instances < params.num_instances) {
        strip_guard += 1;
        if (strip_guard > params.num_instances + 1024) return abi.ERR_PARSE;
        var dt: i64 = 0;
        if (iadt.decode(mq, &dt)) return abi.ERR_PARSE;
        strip_t += dt * strips;
        var dfs: i64 = 0;
        if (iafs.decode(mq, &dfs)) return abi.ERR_PARSE;
        first_s += dfs;
        var cur_s: i64 = first_s;
        while (instances < params.num_instances) {
            var refine_flag: i64 = 0;
            if (params.sbrefine) {
                if (iaai.decode(mq, &refine_flag)) return abi.ERR_PARSE;
            }
            const id = jbDecodeId(mq, id_ctx, id_len);
            if (id >= sym_count) return abi.ERR_PARSE;
            var symbol = syms.?[id];
            var refined: ?JbBitmap = null;
            defer if (refined) |*r| r.destroy();
            if (refine_flag != 0) {
                var rdw: i64 = 0;
                var rdh: i64 = 0;
                var rdx: i64 = 0;
                var rdy: i64 = 0;
                if (iardw.decode(mq, &rdw)) return abi.ERR_PARSE;
                if (iardh.decode(mq, &rdh)) return abi.ERR_PARSE;
                if (iardx.decode(mq, &rdx)) return abi.ERR_PARSE;
                if (iardy.decode(mq, &rdy)) return abi.ERR_PARSE;
                const out_w: i64 = @as(i64, @intCast(symbol.w)) + rdw;
                const out_h: i64 = @as(i64, @intCast(symbol.h)) + rdh;
                if (out_w <= 0 or out_h <= 0) return abi.ERR_PARSE;
                refined = JbBitmap.create(@intCast(out_w), @intCast(out_h), 0) orelse return abi.ERR_OOM;
                const rc = jbRefinement(mq, symbol, &refined.?, @divFloor(rdw, 2) + rdx, @divFloor(rdh, 2) + rdy, params.sbrtemplate, rat, ref_ctx, false);
                if (rc != abi.OK) return rc;
                symbol = &refined.?;
            }
            jbPlaceSymbol(out_bmp, symbol, params, cur_s, strip_t);
            instances += 1;
            var ids: i64 = 0;
            const oob = iads.decode(mq, &ids);
            if (oob) break;
            jbAdvanceS(params, symbol, &cur_s, ids);
        }
    }
    return abi.OK;
}
const JbTextHuffTables = struct {
    fs: *const JbHuffTable,
    ds: *const JbHuffTable,
    dt: *const JbHuffTable,
    rdw: *const JbHuffTable,
    rdh: *const JbHuffTable,
    rdx: *const JbHuffTable,
    rdy: *const JbHuffTable,
    rsize: *const JbHuffTable,
};
fn jbHuffRefine(br: *BitReader, symbol: *const JbBitmap, tables: *const JbTextHuffTables, sbrtemplate: u8, rat: *const [2][2]i8, ref_ctx: ?[*]u8, out: *JbBitmap) c_int {
    var rdw: i64 = 0;
    var rdh: i64 = 0;
    var rdx: i64 = 0;
    var rdy: i64 = 0;
    var rsize: i64 = 0;
    if ((tables.rdw.decode(br, &rdw) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
    if ((tables.rdh.decode(br, &rdh) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
    if ((tables.rdx.decode(br, &rdx) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
    if ((tables.rdy.decode(br, &rdy) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
    if ((tables.rsize.decode(br, &rsize) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
    const out_w: i64 = @as(i64, @intCast(symbol.w)) + rdw;
    const out_h: i64 = @as(i64, @intCast(symbol.h)) + rdh;
    if (out_w <= 0 or out_h <= 0 or rsize < 0) return abi.ERR_PARSE;
    br.alignByte();
    const byte_pos = br.pos / 8;
    if (byte_pos + @as(usize, @intCast(rsize)) > br.data.len) return abi.ERR_PARSE;
    out.* = JbBitmap.create(@intCast(out_w), @intCast(out_h), 0) orelse return abi.ERR_OOM;
    var mq = MqDecoder.init(br.data[byte_pos .. byte_pos + @as(usize, @intCast(rsize))]);
    const rc = jbRefinement(&mq, symbol, out, @divFloor(rdw, 2) + rdx, @divFloor(rdh, 2) + rdy, sbrtemplate, rat, ref_ctx, false);
    br.pos = (byte_pos + @as(usize, @intCast(rsize))) * 8;
    if (rc != abi.OK) out.destroy();
    return rc;
}
fn jbTextHuffCore(br: *BitReader, syms: ?[*]*JbBitmap, sym_count: usize, out_bmp: *JbBitmap, params: JbTextParams, rat: *const [2][2]i8, tables: *const JbTextHuffTables, id_table: ?*const JbHuffTable, shared_ref_ctx: ?[*]u8) c_int {
    if (sym_count == 0 and params.num_instances > 0) return abi.ERR_PARSE;
    _ = c.memset(out_bmp.pixels, params.def_pixel, @max(out_bmp.w * out_bmp.h, 1));
    const ref_ctx_count: usize = if (params.sbrtemplate == 0) 8192 else 1024;
    var owned_ref_ctx: ?[*]u8 = null;
    defer c.free(owned_ref_ctx);
    var ref_ctx: ?[*]u8 = shared_ref_ctx;
    if (params.sbrefine and ref_ctx == null) {
        owned_ref_ctx = abi.allocBytes(ref_ctx_count) orelse return abi.ERR_OOM;
        _ = c.memset(owned_ref_ctx, 0, ref_ctx_count);
        ref_ctx = owned_ref_ctx;
    }
    const id_len = jbCeilLog2(@max(sym_count, 1));
    const strips: i64 = @as(i64, 1) << params.log2_strips;
    var first_t: i64 = 0;
    if ((tables.dt.decode(br, &first_t) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
    var strip_t: i64 = -first_t * strips;
    var first_s: i64 = 0;
    var instances: usize = 0;
    var strip_guard: usize = 0;
    while (instances < params.num_instances) {
        strip_guard += 1;
        if (strip_guard > params.num_instances + 1024) return abi.ERR_PARSE;
        var dt: i64 = 0;
        if ((tables.dt.decode(br, &dt) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
        strip_t += dt * strips;
        var dfs: i64 = 0;
        if ((tables.fs.decode(br, &dfs) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
        first_s += dfs;
        var cur_s: i64 = first_s;
        while (instances < params.num_instances) {
            var refine_flag: u1 = 0;
            if (params.sbrefine) refine_flag = br.bit() orelse return abi.ERR_PARSE;
            var id: usize = 0;
            if (sym_count > 1) {
                if (id_table) |table| {
                    var id_value: i64 = 0;
                    if ((table.decode(br, &id_value) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
                    if (id_value < 0) return abi.ERR_PARSE;
                    id = @intCast(id_value);
                } else {
                    id = br.bits(id_len) orelse return abi.ERR_PARSE;
                }
            }
            if (id >= sym_count) return abi.ERR_PARSE;
            var symbol = syms.?[id];
            var refined: ?JbBitmap = null;
            defer if (refined) |*r| r.destroy();
            if (refine_flag != 0) {
                var bmp: JbBitmap = undefined;
                const rc = jbHuffRefine(br, symbol, tables, params.sbrtemplate, rat, ref_ctx, &bmp);
                if (rc != abi.OK) return rc;
                refined = bmp;
                symbol = &refined.?;
            }
            jbPlaceSymbol(out_bmp, symbol, params, cur_s, strip_t);
            instances += 1;
            var ids: i64 = 0;
            const oob = tables.ds.decode(br, &ids) orelse return abi.ERR_PARSE;
            if (oob) break;
            jbAdvanceS(params, symbol, &cur_s, ids);
        }
    }
    return abi.OK;
}
fn jbSymbolDict(state: *JbState, seg: *const JbSegment) c_int {
    var pos: usize = 0;
    const flags = jbReadU16(seg.data, &pos) orelse return abi.ERR_PARSE;
    if (flags & 0xE000 != 0) return abi.ERR_PARSE;
    const sdhuff = flags & 1 != 0;
    const sdrefagg = flags & 2 != 0;
    const sel_dh: u8 = @truncate((flags >> 2) & 3);
    const sel_dw: u8 = @truncate((flags >> 4) & 3);
    const sel_bmsize: u8 = @truncate((flags >> 6) & 1);
    const sel_agginst: u8 = @truncate((flags >> 7) & 1);
    const sdtemplate: u8 = @truncate((flags >> 10) & 3);
    const sdrtemplate: u8 = @truncate((flags >> 12) & 1);
    var at: [4][2]i8 = .{ .{ 3, -1 }, .{ -3, -1 }, .{ 2, -2 }, .{ -2, -2 } };
    if (sdtemplate != 0) at[0] = .{ 2, -1 };
    if (!sdhuff and !sdrefagg) {
        const at_count: usize = if (sdtemplate == 0) 4 else 1;
        var i: usize = 0;
        while (i < at_count) : (i += 1) {
            if (pos + 2 > seg.data.len) return abi.ERR_PARSE;
            at[i] = .{ @bitCast(seg.data[pos]), @bitCast(seg.data[pos + 1]) };
            pos += 2;
        }
    }
    var rat: [2][2]i8 = .{ .{ -1, -1 }, .{ -1, -1 } };
    if (sdrefagg and sdrtemplate == 0) {
        var i: usize = 0;
        while (i < 2) : (i += 1) {
            if (pos + 2 > seg.data.len) return abi.ERR_PARSE;
            rat[i] = .{ @bitCast(seg.data[pos]), @bitCast(seg.data[pos + 1]) };
            pos += 2;
        }
    }
    const num_ex = jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE;
    const num_new = jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE;
    if (num_new > 1000000 or num_ex > 1000000) return abi.ERR_INVALID;
    var input_syms: ?[*]*JbBitmap = null;
    var input_count: usize = 0;
    var rc = jbCollectSymbols(state, seg, &input_syms, &input_count);
    if (rc != abi.OK) return rc;
    defer c.free(@ptrCast(input_syms));
    const total_syms = input_count + num_new;
    const id_len = jbCeilLog2(@max(total_syms, 1));
    var new_syms: ?[*]JbBitmap = null;
    var new_count: usize = 0;
    defer {
        var j: usize = 0;
        while (j < new_count) : (j += 1) new_syms.?[j].destroy();
        c.free(new_syms);
    }
    if (num_new > 0) {
        const mem = c.malloc(num_new * @sizeOf(JbBitmap)) orelse return abi.ERR_OOM;
        new_syms = @ptrCast(@alignCast(mem));
    }
    const ref_ctx_count: usize = if (sdrtemplate == 0) 8192 else 1024;
    var ref_ctx: ?[*]u8 = null;
    defer c.free(ref_ctx);
    if (sdrefagg) {
        ref_ctx = abi.allocBytes(ref_ctx_count) orelse return abi.ERR_OOM;
        _ = c.memset(ref_ctx, 0, ref_ctx_count);
    }
    var mq = MqDecoder.init(seg.data[pos..]);
    var br = BitReader{ .data = seg.data[pos..] };
    var owned: [8]?JbHuffTable = @splat(null);
    defer for (&owned) |*o| {
        if (o.*) |*t| t.destroy();
    };
    var dh_table: ?*const JbHuffTable = null;
    var dw_table: ?*const JbHuffTable = null;
    var bmsize_table: ?*const JbHuffTable = null;
    var agginst_table: ?*const JbHuffTable = null;
    var export_table: ?*const JbHuffTable = null;
    if (sdhuff) {
        var next_custom: usize = 0;
        dh_table = jbHuffPick(state, seg, &next_custom, switch (sel_dh) {
            0 => 4,
            1 => 5,
            3 => -1,
            else => 0,
        }, &owned[0]) orelse return abi.ERR_PARSE;
        dw_table = jbHuffPick(state, seg, &next_custom, switch (sel_dw) {
            0 => 2,
            1 => 3,
            3 => -1,
            else => 0,
        }, &owned[1]) orelse return abi.ERR_PARSE;
        bmsize_table = jbHuffPick(state, seg, &next_custom, if (sel_bmsize == 0) 1 else -1, &owned[2]) orelse return abi.ERR_PARSE;
        agginst_table = jbHuffPick(state, seg, &next_custom, if (sel_agginst == 0) 1 else -1, &owned[3]) orelse return abi.ERR_PARSE;
        owned[4] = jbHuffBuild(&jb_huff_b1) orelse return abi.ERR_OOM;
        export_table = &owned[4].?;
        owned[5] = jbHuffBuild(&jb_huff_b15) orelse return abi.ERR_OOM;
        owned[6] = jbHuffBuild(&jb_huff_b6) orelse return abi.ERR_OOM;
        owned[7] = jbHuffBuild(&jb_huff_b8) orelse return abi.ERR_OOM;
    }
    var iadw = JbIntCtx{};
    var iadh = JbIntCtx{};
    var iaex = JbIntCtx{};
    var iaai = JbIntCtx{};
    var iardw = JbIntCtx{};
    var iardh = JbIntCtx{};
    var iardx = JbIntCtx{};
    var iardy = JbIntCtx{};
    const id_ctx_count: usize = @as(usize, 1) << @intCast(id_len + 1);
    const id_ctx = abi.allocBytes(id_ctx_count) orelse return abi.ERR_OOM;
    defer c.free(id_ctx);
    _ = c.memset(id_ctx, 0, id_ctx_count);
    const gb_ctx_count: usize = @as(usize, 1) << @intCast(switch (sdtemplate) {
        0 => @as(usize, 16),
        1 => 13,
        else => 10,
    });
    var gb_ctx: ?[*]u8 = null;
    defer c.free(gb_ctx);
    if (!sdrefagg and !sdhuff) {
        gb_ctx = abi.allocBytes(gb_ctx_count) orelse return abi.ERR_OOM;
        _ = c.memset(gb_ctx, 0, gb_ctx_count);
    }
    if (!sdrefagg and !sdhuff) {
        var hc_height: i64 = 0;
        while (new_count < num_new) {
            var dh: i64 = 0;
            if (iadh.decode(&mq, &dh)) return abi.ERR_PARSE;
            hc_height += dh;
            if (hc_height <= 0 or hc_height > 100000) return abi.ERR_PARSE;
            var widths: [4096]i64 = undefined;
            var width_count: usize = 0;
            var sym_width: i64 = 0;
            while (true) {
                var dw: i64 = 0;
                const oob = iadw.decode(&mq, &dw);
                if (oob) break;
                sym_width += dw;
                if (sym_width <= 0 or sym_width > 100000) return abi.ERR_PARSE;
                if (width_count >= widths.len or new_count + width_count >= num_new) return abi.ERR_PARSE;
                widths[width_count] = sym_width;
                width_count += 1;
            }
            var wi: usize = 0;
            while (wi < width_count) : (wi += 1) {
                var bmp = JbBitmap.create(@intCast(widths[wi]), @intCast(hc_height), 0) orelse return abi.ERR_OOM;
                rc = jbGenericArith(&mq, &bmp, sdtemplate, &at, false, gb_ctx);
                if (rc != abi.OK) {
                    bmp.destroy();
                    return rc;
                }
                new_syms.?[new_count] = bmp;
                new_count += 1;
            }
        }
    } else if (!sdrefagg and sdhuff) {
        const widths_mem = c.malloc(@max(num_new, 1) * @sizeOf(i64)) orelse return abi.ERR_OOM;
        defer c.free(widths_mem);
        const widths: [*]i64 = @ptrCast(@alignCast(widths_mem));
        var hc_height: i64 = 0;
        while (new_count < num_new) {
            var dh: i64 = 0;
            if ((dh_table.?.decode(&br, &dh) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
            hc_height += dh;
            if (hc_height <= 0 or hc_height > 100000) return abi.ERR_PARSE;
            var width_count: usize = 0;
            var sym_width: i64 = 0;
            var total_width: i64 = 0;
            while (true) {
                var dw: i64 = 0;
                const oob = dw_table.?.decode(&br, &dw) orelse return abi.ERR_PARSE;
                if (oob) break;
                sym_width += dw;
                if (sym_width <= 0 or sym_width > 100000) return abi.ERR_PARSE;
                if (new_count + width_count >= num_new) return abi.ERR_PARSE;
                widths[width_count] = sym_width;
                width_count += 1;
                total_width += sym_width;
                if (total_width > 1000000) return abi.ERR_PARSE;
            }
            if (width_count == 0) return abi.ERR_PARSE;
            var bmsize: i64 = 0;
            if ((bmsize_table.?.decode(&br, &bmsize) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
            if (bmsize < 0) return abi.ERR_PARSE;
            var collective = JbBitmap.create(@intCast(total_width), @intCast(hc_height), 0) orelse return abi.ERR_OOM;
            defer collective.destroy();
            br.alignByte();
            const byte_pos = br.pos / 8;
            if (bmsize == 0) {
                const row_bytes: usize = (@as(usize, @intCast(total_width)) + 7) / 8;
                if (byte_pos + row_bytes * @as(usize, @intCast(hc_height)) > br.data.len) return abi.ERR_PARSE;
                var y: usize = 0;
                while (y < @as(usize, @intCast(hc_height))) : (y += 1) {
                    var x: usize = 0;
                    while (x < @as(usize, @intCast(total_width))) : (x += 1) {
                        const byte = br.data[byte_pos + y * row_bytes + x / 8];
                        collective.set(x, y, @truncate((byte >> @intCast(7 - (x % 8))) & 1));
                    }
                }
                br.pos = (byte_pos + row_bytes * @as(usize, @intCast(hc_height))) * 8;
            } else {
                if (byte_pos + @as(usize, @intCast(bmsize)) > br.data.len) return abi.ERR_PARSE;
                rc = jbGenericMmr(br.data[byte_pos .. byte_pos + @as(usize, @intCast(bmsize))], &collective);
                if (rc != abi.OK) return rc;
                br.pos = (byte_pos + @as(usize, @intCast(bmsize))) * 8;
            }
            var xoff: usize = 0;
            var wi: usize = 0;
            while (wi < width_count) : (wi += 1) {
                const w: usize = @intCast(widths[wi]);
                const bmp = JbBitmap.create(w, @intCast(hc_height), 0) orelse return abi.ERR_OOM;
                var y: usize = 0;
                while (y < @as(usize, @intCast(hc_height))) : (y += 1) {
                    _ = c.memcpy(bmp.pixels + y * w, collective.pixels + y * collective.w + xoff, w);
                }
                new_syms.?[new_count] = bmp;
                new_count += 1;
                xoff += w;
            }
        }
    } else {
        while (new_count < num_new) {
            var dh: i64 = 0;
            var dw: i64 = 0;
            var n_inst: i64 = 0;
            if (sdhuff) {
                if ((dh_table.?.decode(&br, &dh) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
                if ((dw_table.?.decode(&br, &dw) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
                if ((agginst_table.?.decode(&br, &n_inst) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
            } else {
                if (iadh.decode(&mq, &dh)) return abi.ERR_PARSE;
                if (iadw.decode(&mq, &dw)) return abi.ERR_PARSE;
                if (iaai.decode(&mq, &n_inst)) return abi.ERR_PARSE;
            }
            if (dh <= 0 or dw <= 0 or dh > 100000 or dw > 100000 or n_inst <= 0 or n_inst > 10000000) return abi.ERR_PARSE;
            if (n_inst > 1) {
                const avail = input_count + new_count;
                if (avail == 0) return abi.ERR_PARSE;
                const mem = c.malloc(avail * @sizeOf(*JbBitmap)) orelse return abi.ERR_OOM;
                const list: [*]*JbBitmap = @ptrCast(@alignCast(mem));
                defer c.free(mem);
                var li: usize = 0;
                while (li < input_count) : (li += 1) list[li] = input_syms.?[li];
                li = 0;
                while (li < new_count) : (li += 1) list[input_count + li] = &new_syms.?[li];
                var bmp = JbBitmap.create(@intCast(dw), @intCast(dh), 0) orelse return abi.ERR_OOM;
                const params = JbTextParams{ .sbrefine = true, .sbrtemplate = sdrtemplate, .num_instances = @intCast(n_inst) };
                if (sdhuff) {
                    var dt_owned: ?JbHuffTable = jbHuffBuild(&jb_huff_b11) orelse {
                        bmp.destroy();
                        return abi.ERR_OOM;
                    };
                    defer if (dt_owned) |*t| t.destroy();
                    const tables = JbTextHuffTables{
                        .fs = &owned[6].?,
                        .ds = &owned[7].?,
                        .dt = &dt_owned.?,
                        .rdw = &owned[5].?,
                        .rdh = &owned[5].?,
                        .rdx = &owned[5].?,
                        .rdy = &owned[5].?,
                        .rsize = export_table.?,
                    };
                    rc = jbTextHuffCore(&br, list, avail, &bmp, params, &rat, &tables, null, ref_ctx);
                } else {
                    rc = jbTextArithCore(&mq, list, avail, &bmp, params, &rat, ref_ctx);
                }
                if (rc != abi.OK) {
                    bmp.destroy();
                    return rc;
                }
                new_syms.?[new_count] = bmp;
                new_count += 1;
                continue;
            }
            const id: usize = if (sdhuff) (br.bits(id_len) orelse return abi.ERR_PARSE) else jbDecodeId(&mq, id_ctx, id_len);
            var ref_bmp: *JbBitmap = undefined;
            if (id < input_count) {
                ref_bmp = input_syms.?[id];
            } else if (id - input_count < new_count) {
                ref_bmp = &new_syms.?[id - input_count];
            } else return abi.ERR_PARSE;
            var bmp: JbBitmap = undefined;
            if (sdhuff) {
                const tables = JbTextHuffTables{
                    .fs = &owned[6].?,
                    .ds = &owned[7].?,
                    .dt = export_table.?,
                    .rdw = &owned[5].?,
                    .rdh = &owned[5].?,
                    .rdx = &owned[5].?,
                    .rdy = &owned[5].?,
                    .rsize = export_table.?,
                };
                rc = jbHuffRefine(&br, ref_bmp, &tables, sdrtemplate, &rat, ref_ctx, &bmp);
                if (rc != abi.OK) return rc;
            } else {
                var rdw: i64 = 0;
                var rdh: i64 = 0;
                var rdx: i64 = 0;
                var rdy: i64 = 0;
                if (iardw.decode(&mq, &rdw)) return abi.ERR_PARSE;
                if (iardh.decode(&mq, &rdh)) return abi.ERR_PARSE;
                if (iardx.decode(&mq, &rdx)) return abi.ERR_PARSE;
                if (iardy.decode(&mq, &rdy)) return abi.ERR_PARSE;
                const out_w: i64 = @as(i64, @intCast(ref_bmp.w)) + rdw;
                const out_h: i64 = @as(i64, @intCast(ref_bmp.h)) + rdh;
                if (out_w <= 0 or out_h <= 0) return abi.ERR_PARSE;
                bmp = JbBitmap.create(@intCast(out_w), @intCast(out_h), 0) orelse return abi.ERR_OOM;
                rc = jbRefinement(&mq, ref_bmp, &bmp, @divFloor(rdw, 2) + rdx, @divFloor(rdh, 2) + rdy, sdrtemplate, &rat, ref_ctx, false);
                if (rc != abi.OK) {
                    bmp.destroy();
                    return rc;
                }
            }
            new_syms.?[new_count] = bmp;
            new_count += 1;
        }
    }
    var dict = JbSymbolDict{ .number = seg.number };
    var exported: usize = 0;
    var idx: usize = 0;
    var flag: u8 = 0;
    while (idx < total_syms) {
        var run_len: i64 = 0;
        if (sdhuff) {
            if ((export_table.?.decode(&br, &run_len) orelse {
                dict.destroy();
                return abi.ERR_PARSE;
            })) {
                dict.destroy();
                return abi.ERR_PARSE;
            }
        } else {
            if (iaex.decode(&mq, &run_len)) {
                dict.destroy();
                return abi.ERR_PARSE;
            }
        }
        if (run_len < 0) {
            dict.destroy();
            return abi.ERR_PARSE;
        }
        var j: i64 = 0;
        while (j < run_len and idx < total_syms) : (j += 1) {
            if (flag == 1) {
                var copy: JbBitmap = undefined;
                if (idx < input_count) {
                    const src = input_syms.?[idx];
                    copy = JbBitmap.create(src.w, src.h, 0) orelse {
                        dict.destroy();
                        return abi.ERR_OOM;
                    };
                    _ = c.memcpy(copy.pixels, src.pixels, src.w * src.h);
                } else {
                    copy = new_syms.?[idx - input_count];
                    new_syms.?[idx - input_count] = JbBitmap{ .w = 0, .h = 0, .pixels = abi.allocBytes(1).? };
                }
                if (!dict.add(copy)) {
                    copy.destroy();
                    dict.destroy();
                    return abi.ERR_OOM;
                }
                exported += 1;
            }
            idx += 1;
        }
        flag = 1 - flag;
    }
    if (exported != num_ex) {
        dict.destroy();
        return abi.ERR_PARSE;
    }
    if (!state.addDict(dict)) {
        dict.destroy();
        return abi.ERR_OOM;
    }
    return abi.OK;
}
fn jbTextRegion(state: *JbState, seg: *const JbSegment, out_bmp: *JbBitmap, region: JbRegionInfo) c_int {
    _ = region;
    var pos: usize = 17;
    const flags = jbReadU16(seg.data, &pos) orelse return abi.ERR_PARSE;
    const sbhuff = flags & 1 != 0;
    const sbrefine = flags & 2 != 0;
    var params = JbTextParams{
        .log2_strips = @truncate((flags >> 2) & 3),
        .ref_corner = @truncate((flags >> 4) & 3),
        .transposed = flags & 0x40 != 0,
        .comb_op = @truncate((flags >> 7) & 3),
        .def_pixel = @truncate((flags >> 9) & 1),
        .sbrtemplate = @truncate((flags >> 15) & 1),
        .sbrefine = sbrefine,
    };
    var ds_offset: i64 = @intCast((flags >> 10) & 0x1F);
    if (ds_offset >= 16) ds_offset -= 32;
    params.ds_offset = ds_offset;
    var huff_flags: u16 = 0;
    if (sbhuff) {
        huff_flags = jbReadU16(seg.data, &pos) orelse return abi.ERR_PARSE;
        if (huff_flags & 0x8000 != 0) return abi.ERR_PARSE;
    }
    var rat: [2][2]i8 = .{ .{ -1, -1 }, .{ -1, -1 } };
    if (sbrefine and params.sbrtemplate == 0) {
        var i: usize = 0;
        while (i < 2) : (i += 1) {
            if (pos + 2 > seg.data.len) return abi.ERR_PARSE;
            rat[i] = .{ @bitCast(seg.data[pos]), @bitCast(seg.data[pos + 1]) };
            pos += 2;
        }
    }
    const num_instances = jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE;
    if (num_instances > 10000000) return abi.ERR_INVALID;
    params.num_instances = num_instances;
    var syms: ?[*]*JbBitmap = null;
    var sym_count: usize = 0;
    const rc = jbCollectSymbols(state, seg, &syms, &sym_count);
    if (rc != abi.OK) return rc;
    defer c.free(@ptrCast(syms));
    if (!sbhuff) {
        var mq = MqDecoder.init(seg.data[pos..]);
        return jbTextArithCore(&mq, syms, sym_count, out_bmp, params, &rat, null);
    }
    var owned: [9]?JbHuffTable = @splat(null);
    defer for (&owned) |*o| {
        if (o.*) |*t| t.destroy();
    };
    var next_custom: usize = 0;
    const sel_fs: u8 = @truncate(huff_flags & 3);
    const sel_ds: u8 = @truncate((huff_flags >> 2) & 3);
    const sel_dt: u8 = @truncate((huff_flags >> 4) & 3);
    const sel_rdw: u8 = @truncate((huff_flags >> 6) & 3);
    const sel_rdh: u8 = @truncate((huff_flags >> 8) & 3);
    const sel_rdx: u8 = @truncate((huff_flags >> 10) & 3);
    const sel_rdy: u8 = @truncate((huff_flags >> 12) & 3);
    const sel_rsize: u8 = @truncate((huff_flags >> 14) & 1);
    const rd_choice = struct {
        fn f(sel: u8) i8 {
            return switch (sel) {
                0 => 15,
                1 => 14,
                3 => -1,
                else => 0,
            };
        }
    }.f;
    const tables = JbTextHuffTables{
        .fs = jbHuffPick(state, seg, &next_custom, switch (sel_fs) {
            0 => 6,
            1 => 7,
            3 => -1,
            else => 0,
        }, &owned[0]) orelse return abi.ERR_PARSE,
        .ds = jbHuffPick(state, seg, &next_custom, switch (sel_ds) {
            0 => 8,
            1 => 9,
            2 => 10,
            else => -1,
        }, &owned[1]) orelse return abi.ERR_PARSE,
        .dt = jbHuffPick(state, seg, &next_custom, switch (sel_dt) {
            0 => 11,
            1 => 12,
            2 => 13,
            else => -1,
        }, &owned[2]) orelse return abi.ERR_PARSE,
        .rdw = jbHuffPick(state, seg, &next_custom, rd_choice(sel_rdw), &owned[3]) orelse return abi.ERR_PARSE,
        .rdh = jbHuffPick(state, seg, &next_custom, rd_choice(sel_rdh), &owned[4]) orelse return abi.ERR_PARSE,
        .rdx = jbHuffPick(state, seg, &next_custom, rd_choice(sel_rdx), &owned[5]) orelse return abi.ERR_PARSE,
        .rdy = jbHuffPick(state, seg, &next_custom, rd_choice(sel_rdy), &owned[6]) orelse return abi.ERR_PARSE,
        .rsize = jbHuffPick(state, seg, &next_custom, if (sel_rsize == 0) 1 else -1, &owned[7]) orelse return abi.ERR_PARSE,
    };
    var br = BitReader{ .data = seg.data[pos..] };
    var run_lines: [35]JbHuffLine = undefined;
    var ri: usize = 0;
    while (ri < 35) : (ri += 1) {
        const len = br.bits(4) orelse return abi.ERR_PARSE;
        run_lines[ri] = .{ .prefix = @intCast(len), .range_bits = 0, .low = @intCast(ri), .kind = 0 };
    }
    var run_table = jbHuffBuild(&run_lines) orelse return abi.ERR_PARSE;
    defer run_table.destroy();
    const lengths_mem = c.malloc(@max(sym_count, 1) * @sizeOf(u8)) orelse return abi.ERR_OOM;
    defer c.free(lengths_mem);
    const lengths: [*]u8 = @ptrCast(lengths_mem);
    var filled: usize = 0;
    while (filled < sym_count) {
        var code_value: i64 = 0;
        if ((run_table.decode(&br, &code_value) orelse return abi.ERR_PARSE)) return abi.ERR_PARSE;
        if (code_value < 0 or code_value > 34) return abi.ERR_PARSE;
        if (code_value <= 31) {
            lengths[filled] = @intCast(code_value);
            filled += 1;
        } else if (code_value == 32) {
            if (filled == 0) return abi.ERR_PARSE;
            const repeat = 3 + (br.bits(2) orelse return abi.ERR_PARSE);
            if (filled + repeat > sym_count) return abi.ERR_PARSE;
            var k: usize = 0;
            while (k < repeat) : (k += 1) {
                lengths[filled] = lengths[filled - 1];
                filled += 1;
            }
        } else if (code_value == 33) {
            const repeat = 3 + (br.bits(3) orelse return abi.ERR_PARSE);
            if (filled + repeat > sym_count) return abi.ERR_PARSE;
            var k: usize = 0;
            while (k < repeat) : (k += 1) {
                lengths[filled] = 0;
                filled += 1;
            }
        } else {
            const repeat = 11 + (br.bits(7) orelse return abi.ERR_PARSE);
            if (filled + repeat > sym_count) return abi.ERR_PARSE;
            var k: usize = 0;
            while (k < repeat) : (k += 1) {
                lengths[filled] = 0;
                filled += 1;
            }
        }
    }
    br.alignByte();
    const id_lines_mem = c.malloc(@max(sym_count, 1) * @sizeOf(JbHuffLine)) orelse return abi.ERR_OOM;
    defer c.free(id_lines_mem);
    const id_lines: [*]JbHuffLine = @ptrCast(@alignCast(id_lines_mem));
    var li: usize = 0;
    var any_code = false;
    while (li < sym_count) : (li += 1) {
        if (lengths[li] > 0) any_code = true;
        id_lines[li] = .{ .prefix = lengths[li], .range_bits = 0, .low = @intCast(li), .kind = 0 };
    }
    if (sym_count > 1 and !any_code) return abi.ERR_PARSE;
    if (sym_count == 0) {
        return jbTextHuffCore(&br, syms, sym_count, out_bmp, params, &rat, &tables, null, null);
    }
    owned[8] = jbHuffBuild(id_lines[0..sym_count]) orelse return abi.ERR_PARSE;
    return jbTextHuffCore(&br, syms, sym_count, out_bmp, params, &rat, &tables, &owned[8].?, null);
}
fn jbPatternDictSegment(state: *JbState, seg: *const JbSegment) c_int {
    if (seg.data.len < 7) return abi.ERR_PARSE;
    const flags = seg.data[0];
    if (flags & 0xFE != 0) return abi.ERR_PARSE;
    const hdmmr = flags & 1 != 0;
    const hdpw: usize = seg.data[1];
    const hdph: usize = seg.data[2];
    var pos: usize = 3;
    const graymax = jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE;
    if (hdpw == 0 or hdph == 0 or hdpw > 256 or hdph > 256 or graymax > 65535) return abi.ERR_PARSE;
    const count: usize = @as(usize, graymax) + 1;
    var collective = JbBitmap.create(count * hdpw, hdph, 0) orelse return abi.ERR_OOM;
    defer collective.destroy();
    var rc: c_int = abi.OK;
    if (hdmmr) {
        rc = jbGenericMmr(seg.data[pos..], &collective);
    } else {
        var at: [4][2]i8 = .{ .{ @intCast(-@as(i32, @intCast(hdpw))), 0 }, .{ -3, -1 }, .{ 2, -2 }, .{ -2, -2 } };
        var mq = MqDecoder.init(seg.data[pos..]);
        rc = jbGenericArith(&mq, &collective, 0, &at, false, null);
    }
    if (rc != abi.OK) return rc;
    var dict = JbPatternDict{ .number = seg.number, .pw = hdpw, .ph = hdph, .graymax = graymax };
    const mem = c.malloc(count * @sizeOf(JbBitmap)) orelse return abi.ERR_OOM;
    dict.patterns = @ptrCast(@alignCast(mem));
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const bmp = JbBitmap.create(hdpw, hdph, 0) orelse {
            dict.destroy();
            return abi.ERR_OOM;
        };
        var y: usize = 0;
        while (y < hdph) : (y += 1) {
            _ = c.memcpy(bmp.pixels + y * hdpw, collective.pixels + y * collective.w + i * hdpw, hdpw);
        }
        dict.patterns.?[dict.count] = bmp;
        dict.count += 1;
    }
    if (!state.addPatternDict(dict)) {
        dict.destroy();
        return abi.ERR_OOM;
    }
    return abi.OK;
}
fn jbHalftoneRegion(state: *JbState, seg: *const JbSegment, out_bmp: *JbBitmap, region: JbRegionInfo) c_int {
    var pos: usize = 17;
    if (pos >= seg.data.len) return abi.ERR_PARSE;
    const flags = seg.data[pos];
    pos += 1;
    const hmmr = flags & 1 != 0;
    const htemplate: u8 = @truncate((flags >> 1) & 3);
    const henableskip = flags & 8 != 0;
    const hcombop: u8 = @truncate((flags >> 4) & 7);
    const hdefpixel: u8 = @truncate((flags >> 7) & 1);
    if (hcombop > 4) return abi.ERR_PARSE;
    const hgw = jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE;
    const hgh = jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE;
    const hgx: i64 = @as(i32, @bitCast(jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE));
    const hgy: i64 = @as(i32, @bitCast(jbReadU32(seg.data, &pos) orelse return abi.ERR_PARSE));
    const hrx: i64 = jbReadU16(seg.data, &pos) orelse return abi.ERR_PARSE;
    const hry: i64 = jbReadU16(seg.data, &pos) orelse return abi.ERR_PARSE;
    if (hgw == 0 or hgh == 0 or hgw > 100000 or hgh > 100000 or @as(u64, hgw) * hgh > 512 * 1024 * 1024) return abi.ERR_PARSE;
    if (seg.ref_count == 0) return abi.ERR_PARSE;
    const dict = state.findPatternDict(seg.refs[0]) orelse return abi.ERR_PARSE;
    const bpb = jbCeilLog2(dict.graymax + 1);
    if (bpb == 0 or bpb > 16) return abi.ERR_PARSE;
    const grid_w: usize = hgw;
    const grid_h: usize = hgh;
    const cells = grid_w * grid_h;
    const gsval = abi.allocBytes(cells) orelse return abi.ERR_OOM;
    defer c.free(gsval);
    _ = c.memset(gsval, 0, cells);
    var skip: ?[*]u8 = null;
    defer c.free(skip);
    if (henableskip and !hmmr) {
        skip = abi.allocBytes(cells) orelse return abi.ERR_OOM;
        _ = c.memset(skip, 0, cells);
        var m: usize = 0;
        while (m < grid_h) : (m += 1) {
            var n: usize = 0;
            while (n < grid_w) : (n += 1) {
                const x = @divFloor(hgx + @as(i64, @intCast(m)) * hry + @as(i64, @intCast(n)) * hrx, 256);
                const y = @divFloor(hgy + @as(i64, @intCast(m)) * hrx - @as(i64, @intCast(n)) * hry, 256);
                if (x + @as(i64, @intCast(dict.pw)) <= 0 or x >= @as(i64, @intCast(region.w)) or y + @as(i64, @intCast(dict.ph)) <= 0 or y >= @as(i64, @intCast(region.h))) {
                    skip.?[m * grid_w + n] = 1;
                }
            }
        }
    }
    var at: [4][2]i8 = .{ .{ 3, -1 }, .{ -3, -1 }, .{ 2, -2 }, .{ -2, -2 } };
    if (htemplate != 0) at[0] = .{ 2, -1 };
    var mq = MqDecoder.init(seg.data[pos..]);
    var br = BitReader{ .data = seg.data[pos..] };
    var plane = JbBitmap.create(grid_w, grid_h, 0) orelse return abi.ERR_OOM;
    defer plane.destroy();
    var j: usize = bpb;
    while (j > 0) {
        j -= 1;
        _ = c.memset(plane.pixels, 0, cells);
        var rc: c_int = abi.OK;
        if (hmmr) {
            rc = jbGenericMmrBits(&br, &plane);
        } else {
            rc = jbGenericArithSkip(&mq, &plane, htemplate, &at, false, null, skip);
        }
        if (rc != abi.OK) return rc;
        var i: usize = 0;
        while (i < cells) : (i += 1) {
            var bit = plane.pixels[i] & 1;
            if (j + 1 < bpb) bit ^= @truncate((gsval[i] >> @intCast(j + 1)) & 1);
            if (bit != 0) gsval[i] |= @as(u8, 1) << @intCast(j);
        }
    }
    _ = c.memset(out_bmp.pixels, hdefpixel, @max(out_bmp.w * out_bmp.h, 1));
    var m: usize = 0;
    while (m < grid_h) : (m += 1) {
        var n: usize = 0;
        while (n < grid_w) : (n += 1) {
            const value: usize = gsval[m * grid_w + n];
            if (value > dict.graymax) return abi.ERR_PARSE;
            const x = @divFloor(hgx + @as(i64, @intCast(m)) * hry + @as(i64, @intCast(n)) * hrx, 256);
            const y = @divFloor(hgy + @as(i64, @intCast(m)) * hrx - @as(i64, @intCast(n)) * hry, 256);
            out_bmp.combine(&dict.patterns.?[value], x, y, hcombop);
        }
    }
    return abi.OK;
}
fn jbProcessSegments(state: *JbState, data: []const u8) c_int {
    var pos: usize = 0;
    if (data.len >= 8 and eq(data[0..8], "\x97JB2\r\n\x1a\n")) {
        if (data.len < 13) return abi.ERR_PARSE;
        const file_flags = data[8];
        pos = 9;
        if (file_flags & 1 == 0) pos += 4;
        if (pos > data.len) return abi.ERR_PARSE;
    }
    while (pos < data.len) {
        var seg: JbSegment = undefined;
        if (!jbParseSegment(data, &pos, &seg)) return abi.ERR_PARSE;
        switch (seg.seg_type) {
            0 => {
                const rc = jbSymbolDict(state, &seg);
                if (rc != abi.OK) return rc;
            },
            4, 6, 7 => {
                var p: usize = 0;
                const region = jbRegionInfo(seg.data, &p) orelse return abi.ERR_PARSE;
                var bmp = JbBitmap.create(region.w, region.h, 0) orelse return abi.ERR_OOM;
                const rc = jbTextRegion(state, &seg, &bmp, region);
                if (rc != abi.OK) {
                    bmp.destroy();
                    return rc;
                }
                if (seg.seg_type == 4) {
                    if (!state.addIntermediate(seg.number, bmp)) {
                        bmp.destroy();
                        return abi.ERR_OOM;
                    }
                } else {
                    if (state.page) |*page| {
                        page.combine(&bmp, region.x, region.y, region.op);
                    }
                    bmp.destroy();
                }
            },
            36, 38, 39 => {
                var p: usize = 0;
                const region = jbRegionInfo(seg.data, &p) orelse return abi.ERR_PARSE;
                if (p >= seg.data.len) return abi.ERR_PARSE;
                const gflags = seg.data[p];
                p += 1;
                const mmr = gflags & 1 != 0;
                const template: u8 = @truncate((gflags >> 1) & 3);
                const tpgdon = gflags & 8 != 0;
                const ext_template = gflags & 16 != 0;
                if (gflags & 0xE0 != 0) return abi.ERR_PARSE;
                if (ext_template and (mmr or template != 0)) return abi.ERR_PARSE;
                var at: [4][2]i8 = .{ .{ 3, -1 }, .{ -3, -1 }, .{ 2, -2 }, .{ -2, -2 } };
                if (template != 0) at[0] = .{ 2, -1 };
                var ext_at: [12][2]i8 = @splat(.{ 0, 0 });
                if (!mmr) {
                    const at_count: usize = if (ext_template) 12 else if (template == 0) 4 else 1;
                    var i: usize = 0;
                    while (i < at_count) : (i += 1) {
                        if (p + 2 > seg.data.len) return abi.ERR_PARSE;
                        if (ext_template) {
                            ext_at[i] = .{ @bitCast(seg.data[p]), @bitCast(seg.data[p + 1]) };
                        } else {
                            at[i] = .{ @bitCast(seg.data[p]), @bitCast(seg.data[p + 1]) };
                        }
                        p += 2;
                    }
                }
                var bmp = JbBitmap.create(region.w, region.h, 0) orelse return abi.ERR_OOM;
                var rc: c_int = abi.OK;
                if (mmr) {
                    rc = jbGenericMmr(seg.data[p..], &bmp);
                } else if (ext_template) {
                    var mq = MqDecoder.init(seg.data[p..]);
                    rc = jbGenericArithExt(&mq, &bmp, &ext_at, tpgdon);
                } else {
                    var mq = MqDecoder.init(seg.data[p..]);
                    rc = jbGenericArith(&mq, &bmp, template, &at, tpgdon, null);
                }
                if (rc != abi.OK) {
                    bmp.destroy();
                    return rc;
                }
                if (seg.seg_type == 36) {
                    if (!state.addIntermediate(seg.number, bmp)) {
                        bmp.destroy();
                        return abi.ERR_OOM;
                    }
                } else {
                    if (state.page) |*page| page.combine(&bmp, region.x, region.y, region.op);
                    bmp.destroy();
                }
            },
            40, 42, 43 => {
                var p: usize = 0;
                const region = jbRegionInfo(seg.data, &p) orelse return abi.ERR_PARSE;
                if (p >= seg.data.len) return abi.ERR_PARSE;
                const rflags = seg.data[p];
                p += 1;
                const template: u8 = @truncate(rflags & 1);
                const tpgron = rflags & 2 != 0;
                var rat: [2][2]i8 = .{ .{ -1, -1 }, .{ -1, -1 } };
                if (template == 0) {
                    var i: usize = 0;
                    while (i < 2) : (i += 1) {
                        if (p + 2 > seg.data.len) return abi.ERR_PARSE;
                        rat[i] = .{ @bitCast(seg.data[p]), @bitCast(seg.data[p + 1]) };
                        p += 2;
                    }
                }
                if (seg.ref_count == 0) return abi.ERR_PARSE;
                const ref = state.findIntermediate(seg.refs[0]) orelse return abi.ERR_PARSE;
                var bmp = JbBitmap.create(region.w, region.h, 0) orelse return abi.ERR_OOM;
                var mq = MqDecoder.init(seg.data[p..]);
                const rc = jbRefinement(&mq, ref, &bmp, 0, 0, template, &rat, null, tpgron);
                if (rc != abi.OK) {
                    bmp.destroy();
                    return rc;
                }
                if (seg.seg_type == 40) {
                    if (!state.addIntermediate(seg.number, bmp)) {
                        bmp.destroy();
                        return abi.ERR_OOM;
                    }
                } else {
                    if (state.page) |*page| page.combine(&bmp, region.x, region.y, region.op);
                    bmp.destroy();
                }
            },
            48 => {
                if (seg.data.len < 19) return abi.ERR_PARSE;
                var p: usize = 0;
                const w = jbReadU32(seg.data, &p).?;
                const h = jbReadU32(seg.data, &p).?;
                p += 8;
                const page_flags = seg.data[p];
                const def_pixel: u8 = @truncate((page_flags >> 1) & 1);
                if (state.page) |*old| old.destroy();
                state.page = JbBitmap.create(w, h, def_pixel) orelse return abi.ERR_OOM;
            },
            16 => {
                const rc = jbPatternDictSegment(state, &seg);
                if (rc != abi.OK) return rc;
            },
            20, 22, 23 => {
                var p: usize = 0;
                const region = jbRegionInfo(seg.data, &p) orelse return abi.ERR_PARSE;
                var bmp = JbBitmap.create(region.w, region.h, 0) orelse return abi.ERR_OOM;
                const rc = jbHalftoneRegion(state, &seg, &bmp, region);
                if (rc != abi.OK) {
                    bmp.destroy();
                    return rc;
                }
                if (seg.seg_type == 20) {
                    if (!state.addIntermediate(seg.number, bmp)) {
                        bmp.destroy();
                        return abi.ERR_OOM;
                    }
                } else {
                    if (state.page) |*page| page.combine(&bmp, region.x, region.y, region.op);
                    bmp.destroy();
                }
            },
            53 => {
                const rc = jbHuffTableSegment(state, &seg);
                if (rc != abi.OK) return rc;
            },
            49, 50, 51, 52, 62 => {},
            else => return abi.ERR_UNSUPPORTED,
        }
    }
    return abi.OK;
}
fn jbig2Decode(doc: *Pdf, dict: []const u8, parms: []const u8, input: []const u8, out: *abi.Buf) c_int {
    var width: usize = 0;
    var height: usize = 0;
    if (dictValueSpan(dict, "Width")) |v| width = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
    if (dictValueSpan(dict, "Height")) |v| height = @intCast(@max(parseInt(trim(resolve(doc, v))), 0));
    var state = JbState{};
    defer state.destroy();
    if (parms.len > 0) {
        if (dictValueSpan(parms, "JBIG2Globals")) |gv| {
            var globals: abi.Buf = undefined;
            if_buf_init(&globals);
            defer if_buf_free(&globals);
            const globals_obj = if (refOf(gv)) |num| pdfFind(doc, num) else null;
            const rc = if (globals_obj) |go| streamData(doc, go, &globals) else abi.ERR_PARSE;
            if (rc != abi.OK) return rc;
            const gdata: []const u8 = if (globals.data) |d| d[0..globals.len] else "";
            const grc = jbProcessSegments(&state, gdata);
            if (grc != abi.OK) return grc;
        }
    }
    if (width > 0 and height > 0 and state.page == null) {
        state.page = JbBitmap.create(width, height, 0) orelse return abi.ERR_OOM;
    }
    const rc = jbProcessSegments(&state, input);
    if (rc != abi.OK) return rc;
    const page = if (state.page) |*p| p else return abi.ERR_PARSE;
    const out_w = if (width > 0) width else page.w;
    const out_h = if (height > 0) height else page.h;
    const row = abi.allocBytes(@max(out_w, 1)) orelse return abi.ERR_OOM;
    defer c.free(row);
    var y: usize = 0;
    while (y < out_h) : (y += 1) {
        _ = c.memset(row, 0, @max(out_w, 1));
        if (y < page.h) {
            const copy_w = @min(out_w, page.w);
            _ = c.memcpy(row, page.pixels + y * page.w, copy_w);
        }
        const prc = packFaxRow(out, row, out_w, true);
        if (prc != abi.OK) return prc;
    }
    return abi.OK;
}
const PdfUpdateObj = struct { num: c_int, gen: c_int, body: abi.Buf, offset: usize = 0 };
const PdfUpdate = struct {
    objs: ?[*]PdfUpdateObj = null,
    len: usize = 0,
    cap: usize = 0,
    next_num: c_int = 1,
    fn init(doc: *Pdf) PdfUpdate {
        var u = PdfUpdate{};
        var i: usize = 0;
        while (i < doc.obj_len) : (i += 1) {
            if (doc.objs.?[i].num >= u.next_num) u.next_num = doc.objs.?[i].num + 1;
        }
        return u;
    }
    fn destroy(self: *PdfUpdate) void {
        var i: usize = 0;
        while (i < self.len) : (i += 1) if_buf_free(&self.objs.?[i].body);
        c.free(self.objs);
    }
    fn add(self: *PdfUpdate, num: c_int, gen: c_int) ?*PdfUpdateObj {
        if (self.len >= 100000) return null;
        var i: usize = 0;
        while (i < self.len) : (i += 1) {
            if (self.objs.?[i].num == num) {
                if_buf_free(&self.objs.?[i].body);
                if_buf_init(&self.objs.?[i].body);
                self.objs.?[i].gen = gen;
                return &self.objs.?[i];
            }
        }
        if (self.len == self.cap) {
            const ncap: usize = if (self.cap == 0) 16 else self.cap * 2;
            const mem = c.realloc(self.objs, ncap * @sizeOf(PdfUpdateObj)) orelse return null;
            self.objs = @ptrCast(@alignCast(mem));
            self.cap = ncap;
        }
        self.objs.?[self.len] = .{ .num = num, .gen = gen, .body = undefined };
        if_buf_init(&self.objs.?[self.len].body);
        self.len += 1;
        return &self.objs.?[self.len - 1];
    }
    fn addNew(self: *PdfUpdate) ?*PdfUpdateObj {
        const num = self.next_num;
        self.next_num += 1;
        return self.add(num, 0);
    }
    fn write(self: *PdfUpdate, doc: *Pdf, out: *abi.Buf) c_int {
        const start_len = out.len;
        const rc = self.writeInner(doc, out);
        if (rc != abi.OK) out.len = start_len;
        return rc;
    }
    fn writeInner(self: *PdfUpdate, doc: *Pdf, out: *abi.Buf) c_int {
        var rc = if_buf_append(out, doc.data, doc.len);
        if (rc != abi.OK) return rc;
        if (doc.len == 0 or doc.data[doc.len - 1] != '\n') rc = if_buf_append_char(out, '\n');
        if (rc != abi.OK) return rc;
        var i: usize = 0;
        while (i < self.len) : (i += 1) {
            self.objs.?[i].offset = out.len;
            rc = if_buf_appendf(out, "%d %d obj\n", self.objs.?[i].num, self.objs.?[i].gen);
            if (rc != abi.OK) return rc;
            const body: []const u8 = if (self.objs.?[i].body.data) |d| d[0..self.objs.?[i].body.len] else "";
            rc = bufStr(out, body);
            if (rc != abi.OK) return rc;
            rc = if_buf_append_str(out, "\nendobj\n");
            if (rc != abi.OK) return rc;
        }
        const xref_pos = out.len;
        rc = if_buf_append_str(out, "xref\n");
        if (rc != abi.OK) return rc;
        i = 0;
        while (i < self.len) : (i += 1) {
            rc = if_buf_appendf(out, "%d 1\n%010zu %05d n \n", self.objs.?[i].num, self.objs.?[i].offset, self.objs.?[i].gen);
            if (rc != abi.OK) return rc;
        }
        rc = if_buf_append_str(out, "trailer\n");
        if (rc != abi.OK) return rc;
        if (doc.trailer.len > 0) {
            var prev_buf: [32]u8 = undefined;
            _ = c.snprintf(&prev_buf, prev_buf.len, "%zu", pdfPrevXref(doc));
            var size_buf: [32]u8 = undefined;
            _ = c.snprintf(&size_buf, size_buf.len, "%d", self.next_num);
            var new_trailer: abi.Buf = undefined;
            if_buf_init(&new_trailer);
            defer if_buf_free(&new_trailer);
            const trc = dictSetEntries(&new_trailer, doc.trailer, &.{ "Prev", "Size" }, &.{ abi.sliceZ(@ptrCast(&prev_buf)), abi.sliceZ(@ptrCast(&size_buf)) });
            if (trc == abi.OK and new_trailer.len > 0) {
                rc = bufStr(out, new_trailer.data.?[0..new_trailer.len]);
            } else {
                rc = bufStr(out, doc.trailer);
            }
        } else {
            rc = if_buf_appendf(out, "<< /Size %d >>", self.next_num);
        }
        if (rc != abi.OK) return rc;
        return if_buf_appendf(out, "\nstartxref\n%zu\n%%EOF\n", xref_pos);
    }
};
fn pdfPrevXref(doc: *Pdf) usize {
    const text = doc.data[0..doc.len];
    var search: usize = 0;
    var last: usize = 0;
    while (indexOfFrom(text, search, "startxref")) |at| {
        var pos = at + 9;
        const tok = readToken(text, &pos);
        if (isIntegerToken(tok)) last = @intCast(@max(parseInt(tok), 0));
        search = at + 9;
    }
    return last;
}
fn dictSetEntry(out: *abi.Buf, dict: []const u8, key: []const u8, value: []const u8) c_int {
    const trimmed = trim(dict);
    if (trimmed.len < 4 or !eq(trimmed[0..2], "<<")) return abi.ERR_PARSE;
    var rc = if_buf_append_str(out, "<<");
    if (rc != abi.OK) return rc;
    var pos: usize = 2;
    while (pos < trimmed.len) {
        skipWs(trimmed, &pos);
        if (pos + 1 < trimmed.len and trimmed[pos] == '>' and trimmed[pos + 1] == '>') break;
        if (pos >= trimmed.len) break;
        const tok_start = pos;
        const tok = readToken(trimmed, &pos);
        if (tok.len > 1 and tok[0] == '/') {
            skipWs(trimmed, &pos);
            const vstart = pos;
            const vend = valueEnd(trimmed, pos);
            if (!eq(tok[1..], key)) {
                rc = if_buf_append_char(out, ' ');
                if (rc != abi.OK) return rc;
                rc = bufStr(out, trimmed[tok_start..vend]);
                if (rc != abi.OK) return rc;
            }
            _ = vstart;
            pos = vend;
        } else if (tok.len == 0) {
            break;
        }
    }
    rc = if_buf_append_str(out, " /");
    if (rc != abi.OK) return rc;
    rc = bufStr(out, key);
    if (rc != abi.OK) return rc;
    rc = if_buf_append_char(out, ' ');
    if (rc != abi.OK) return rc;
    rc = bufStr(out, value);
    if (rc != abi.OK) return rc;
    return if_buf_append_str(out, " >>");
}
fn dictSetEntries(out: *abi.Buf, dict: []const u8, keys: []const []const u8, values: []const []const u8) c_int {
    var cur: abi.Buf = undefined;
    if_buf_init(&cur);
    defer if_buf_free(&cur);
    var rc = bufStr(&cur, dict);
    if (rc != abi.OK) return rc;
    var i: usize = 0;
    while (i < keys.len) : (i += 1) {
        var next: abi.Buf = undefined;
        if_buf_init(&next);
        const cur_s: []const u8 = if (cur.data) |d| d[0..cur.len] else "";
        rc = dictSetEntry(&next, cur_s, keys[i], values[i]);
        if_buf_free(&cur);
        cur = next;
        if (rc != abi.OK) return rc;
    }
    const cur_s: []const u8 = if (cur.data) |d| d[0..cur.len] else "";
    return bufStr(out, cur_s);
}
fn objectBodyWithDict(doc: *Pdf, obj: *Obj, new_dict: []const u8, out: *abi.Buf) c_int {
    const dict = dictOf(doc, obj.body);
    const dict_start = @intFromPtr(dict.ptr) - @intFromPtr(obj.body.ptr);
    var rc = bufStr(out, obj.body[0..dict_start]);
    if (rc != abi.OK) return rc;
    rc = bufStr(out, new_dict);
    if (rc != abi.OK) return rc;
    return bufStr(out, obj.body[dict_start + dict.len ..]);
}
fn utf8ToWinAnsi(out: *abi.Buf, s: []const u8) c_int {
    var i: usize = 0;
    while (i < s.len) {
        var cp: u32 = s[i];
        var adv: usize = 1;
        if (s[i] >= 0xC0 and i + 1 < s.len and (s[i + 1] & 0xC0) == 0x80) {
            cp = (@as(u32, s[i] & 0x1F) << 6) | (s[i + 1] & 0x3F);
            adv = 2;
            if (s[i] >= 0xE0 and i + 2 < s.len and (s[i + 2] & 0xC0) == 0x80) {
                cp = (@as(u32, s[i] & 0x0F) << 12) | (@as(u32, s[i + 1] & 0x3F) << 6) | (s[i + 2] & 0x3F);
                adv = 3;
                if (s[i] >= 0xF0 and i + 3 < s.len and (s[i + 3] & 0xC0) == 0x80) {
                    cp = (@as(u32, s[i] & 0x07) << 18) | (@as(u32, s[i + 1] & 0x3F) << 12) | (@as(u32, s[i + 2] & 0x3F) << 6) | (s[i + 3] & 0x3F);
                    adv = 4;
                }
            }
        }
        i += adv;
        const byte: u8 = switch (cp) {
            0x20AC => 0x80,
            0x201A => 0x82,
            0x0192 => 0x83,
            0x201E => 0x84,
            0x2026 => 0x85,
            0x2020 => 0x86,
            0x2021 => 0x87,
            0x02C6 => 0x88,
            0x2030 => 0x89,
            0x0160 => 0x8A,
            0x2039 => 0x8B,
            0x0152 => 0x8C,
            0x017D => 0x8E,
            0x2018 => 0x91,
            0x2019 => 0x92,
            0x201C => 0x93,
            0x201D => 0x94,
            0x2022 => 0x95,
            0x2013 => 0x96,
            0x2014 => 0x97,
            0x02DC => 0x98,
            0x2122 => 0x99,
            0x0161 => 0x9A,
            0x203A => 0x9B,
            0x0153 => 0x9C,
            0x017E => 0x9E,
            0x0178 => 0x9F,
            else => if (cp < 0x100) @truncate(cp) else '?',
        };
        const rc = if_buf_append_char(out, byte);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn helveticaWidth(s: []const u8, size: f64) f64 {
    var total: f64 = 0;
    for (s) |ch| {
        total += switch (ch) {
            ' ' => 278,
            'i', 'j', 'l', '.', ',', ':', ';', '\'', '|' => 278,
            'f', 't', 'r', '(', ')', '[', ']', '{', '}' => 333,
            'm', 'w' => 833,
            '0'...'9' => 556,
            'A'...'H', 'J'...'Z' => 667,
            else => 500,
        };
    }
    return total * size / 1000.0;
}
fn parseDa(doc: *Pdf, dict: []const u8, parent_dict: []const u8, size_out: *f64, color_out: *abi.Buf) void {
    size_out.* = 0;
    var da: []const u8 = "";
    if (dictValueSpan(dict, "DA")) |v| {
        var raw: abi.Buf = undefined;
        if_buf_init(&raw);
        defer if_buf_free(&raw);
        if (stringValue(doc, v, &raw)) da = if (raw.data) |d| d[0..raw.len] else "";
        parseDaString(da, size_out, color_out);
        if (size_out.* != 0 or color_out.len > 0) return;
    }
    if (parent_dict.len > 0) {
        if (dictValueSpan(parent_dict, "DA")) |v| {
            var raw: abi.Buf = undefined;
            if_buf_init(&raw);
            defer if_buf_free(&raw);
            if (stringValue(doc, v, &raw)) da = if (raw.data) |d| d[0..raw.len] else "";
            parseDaString(da, size_out, color_out);
        }
    }
}
fn parseDaString(da: []const u8, size_out: *f64, color_out: *abi.Buf) void {
    var numbers: [4]f64 = .{ 0, 0, 0, 0 };
    var ncount: usize = 0;
    var pos: usize = 0;
    while (pos < da.len) {
        const tok = readToken(da, &pos);
        if (tok.len == 0) break;
        if ((tok[0] >= '0' and tok[0] <= '9') or tok[0] == '-' or tok[0] == '+' or tok[0] == '.') {
            if (ncount < 4) {
                numbers[ncount] = parseNumber(tok);
                ncount += 1;
            }
        } else if (eq(tok, "Tf")) {
            if (ncount > 0) size_out.* = numbers[ncount - 1];
            ncount = 0;
        } else if (eq(tok, "g") or eq(tok, "rg") or eq(tok, "k")) {
            color_out.len = 0;
            var i: usize = 0;
            while (i < ncount) : (i += 1) {
                _ = if_buf_appendf(color_out, "%g ", numbers[i]);
            }
            _ = bufStr(color_out, tok);
            ncount = 0;
        } else if (tok[0] == '/') {
            ncount = 0;
        }
    }
}
fn appearanceStream(update: *PdfUpdate, width: f64, height: f64, content: []const u8) ?c_int {
    const obj = update.addNew() orelse return null;
    const num = obj.num;
    var rc = if_buf_appendf(&obj.body, "<< /Type /XObject /Subtype /Form /BBox [0 0 %g %g] /Resources << /Font << /Helv << /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >> >> /ExtGState << /GS0 << /Type /ExtGState /CA 0.4 /ca 0.4 >> >> >> /Length %zu >>\nstream\n", width, height, content.len);
    if (rc != abi.OK) return null;
    rc = bufStr(&obj.body, content);
    if (rc != abi.OK) return null;
    rc = if_buf_append_str(&obj.body, "\nendstream");
    if (rc != abi.OK) return null;
    return num;
}
fn textAppearanceContent(doc: *Pdf, field_dict: []const u8, widget_dict: []const u8, value_utf8: []const u8, width: f64, height: f64, out: *abi.Buf) c_int {
    var flags: i64 = 0;
    if (dictValueSpan(field_dict, "Ff")) |v| flags = parseInt(trim(resolve(doc, v)));
    var max_len: i64 = 0;
    if (dictValueSpan(field_dict, "MaxLen")) |v| max_len = parseInt(trim(resolve(doc, v)));
    var q_align: i64 = 0;
    if (dictValueSpan(field_dict, "Q")) |v| q_align = parseInt(trim(resolve(doc, v)));
    const multiline = flags & 4096 != 0;
    const password = flags & 8192 != 0;
    const comb = flags & 16777216 != 0 and max_len > 0;
    var display: abi.Buf = undefined;
    if_buf_init(&display);
    defer if_buf_free(&display);
    var rc = utf8ToWinAnsi(&display, value_utf8);
    if (rc != abi.OK) return rc;
    if (password) {
        var i: usize = 0;
        while (i < display.len) : (i += 1) display.data.?[i] = '*';
    }
    const text: []const u8 = if (display.data) |d| d[0..display.len] else "";
    var font_size: f64 = 0;
    var color: abi.Buf = undefined;
    if_buf_init(&color);
    defer if_buf_free(&color);
    parseDa(doc, widget_dict, field_dict, &font_size, &color);
    if (font_size <= 0) {
        if (multiline) {
            font_size = 12;
        } else {
            font_size = @max(@min(height * 0.7, 24), 4);
            if (text.len > 0 and !comb) {
                const w_at_size = helveticaWidth(text, font_size);
                if (w_at_size > width - 4 and w_at_size > 0) font_size *= (width - 4) / w_at_size;
                if (font_size < 4) font_size = 4;
            }
        }
    }
    rc = if_buf_appendf(out, "q\n0 0 %g %g re W n\n/Tx BMC\n", width, height);
    if (rc != abi.OK) return rc;
    if (comb) {
        const cell = width / @as(f64, @floatFromInt(max_len));
        if (font_size > cell * 1.4) font_size = cell * 1.4;
        const baseline = @max((height - font_size) / 2, 1);
        var i: usize = 0;
        while (i < text.len and i < @as(usize, @intCast(max_len))) : (i += 1) {
            const ch_w = helveticaWidth(text[i .. i + 1], font_size);
            const x = cell * @as(f64, @floatFromInt(i)) + (cell - ch_w) / 2;
            rc = if_buf_appendf(out, "BT /Helv %g Tf ", font_size);
            if (rc != abi.OK) return rc;
            if (color.len > 0) {
                rc = bufStr(out, color.data.?[0..color.len]);
                if (rc != abi.OK) return rc;
                rc = if_buf_append_char(out, ' ');
                if (rc != abi.OK) return rc;
            }
            rc = if_buf_appendf(out, "%g %g Td ", x, baseline);
            if (rc != abi.OK) return rc;
            rc = pdfStringLiteral(out, text[i .. i + 1]);
            if (rc != abi.OK) return rc;
            rc = if_buf_append_str(out, " Tj ET\n");
            if (rc != abi.OK) return rc;
        }
    } else if (multiline) {
        const line_h = font_size * 1.2;
        var y = height - font_size - 2;
        var start: usize = 0;
        while (start <= text.len) {
            var end = start;
            while (end < text.len and text[end] != '\n' and text[end] != '\r') end += 1;
            const line = text[start..end];
            const line_w = helveticaWidth(line, font_size);
            var x: f64 = 2;
            if (q_align == 1) x = @max((width - line_w) / 2, 0);
            if (q_align == 2) x = @max(width - line_w - 2, 0);
            rc = if_buf_appendf(out, "BT /Helv %g Tf ", font_size);
            if (rc != abi.OK) return rc;
            if (color.len > 0) {
                rc = bufStr(out, color.data.?[0..color.len]);
                if (rc != abi.OK) return rc;
                rc = if_buf_append_char(out, ' ');
                if (rc != abi.OK) return rc;
            }
            rc = if_buf_appendf(out, "%g %g Td ", x, y);
            if (rc != abi.OK) return rc;
            rc = pdfStringLiteral(out, line);
            if (rc != abi.OK) return rc;
            rc = if_buf_append_str(out, " Tj ET\n");
            if (rc != abi.OK) return rc;
            y -= line_h;
            if (end >= text.len) break;
            start = end + 1;
            if (start < text.len and text[end] == '\r' and text[start] == '\n') start += 1;
        }
    } else {
        const text_w = helveticaWidth(text, font_size);
        var x: f64 = 2;
        if (q_align == 1) x = @max((width - text_w) / 2, 0);
        if (q_align == 2) x = @max(width - text_w - 2, 0);
        const baseline = @max((height - font_size) / 2, 1);
        rc = if_buf_appendf(out, "BT /Helv %g Tf ", font_size);
        if (rc != abi.OK) return rc;
        if (color.len > 0) {
            rc = bufStr(out, color.data.?[0..color.len]);
            if (rc != abi.OK) return rc;
            rc = if_buf_append_char(out, ' ');
            if (rc != abi.OK) return rc;
        }
        rc = if_buf_appendf(out, "%g %g Td ", x, baseline);
        if (rc != abi.OK) return rc;
        rc = pdfStringLiteral(out, text);
        if (rc != abi.OK) return rc;
        rc = if_buf_append_str(out, " Tj ET\n");
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_str(out, "/Tx EMC\nQ\n");
}
fn checkboxAppearanceContent(width: f64, height: f64, on: bool, out: *abi.Buf) c_int {
    var rc = if_buf_appendf(out, "q\n0 0 %g %g re W n\n1 1 %g %g re S\n", width, height, @max(width - 2, 1), @max(height - 2, 1));
    if (rc != abi.OK) return rc;
    if (on) {
        rc = if_buf_appendf(out, "%g w\n%g %g m %g %g l %g %g l S\n", @max(@min(width, height) * 0.12, 1), width * 0.18, height * 0.5, width * 0.42, height * 0.22, width * 0.85, height * 0.82);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_str(out, "Q\n");
}
fn fieldWidgets(doc: *Pdf, field: *Obj, out_nums: *[64]c_int) usize {
    const dict = dictOf(doc, field.body);
    var count: usize = 0;
    if (dictValueSpan(dict, "Kids")) |kids| {
        const resolved = resolve(doc, kids);
        var pos: usize = 0;
        while (pos < resolved.len and count < 64) {
            const tok = readToken(resolved, &pos);
            if (tok.len == 0) break;
            if (isIntegerToken(tok)) {
                const save = pos;
                const gen_tok = readToken(resolved, &pos);
                const r_tok = readToken(resolved, &pos);
                if (isIntegerToken(gen_tok) and eq(r_tok, "R")) {
                    const num: c_int = @intCast(parseInt(tok));
                    if (pdfFind(doc, num)) |kid| {
                        const kid_dict = dictOf(doc, kid.body);
                        if (dictValueSpan(kid_dict, "Rect") != null or eq(nameOf(resolve(doc, dictValueSpan(kid_dict, "Subtype") orelse "")), "Widget")) {
                            out_nums[count] = num;
                            count += 1;
                        }
                    }
                } else {
                    pos = save;
                }
            }
        }
    }
    if (count == 0) {
        out_nums[0] = field.num;
        count = 1;
    }
    return count;
}
fn widgetRect(doc: *Pdf, field_dict: []const u8, widget_dict: []const u8, width: *f64, height: *f64) void {
    var rect: [4]f64 = .{ 0, 0, 100, 20 };
    if (dictValueSpan(widget_dict, "Rect")) |v| {
        _ = arrayNumbers(doc, v, &rect, 4);
    } else if (dictValueSpan(field_dict, "Rect")) |v| {
        _ = arrayNumbers(doc, v, &rect, 4);
    }
    width.* = @abs(rect[2] - rect[0]);
    height.* = @abs(rect[3] - rect[1]);
    if (width.* <= 0) width.* = 100;
    if (height.* <= 0) height.* = 20;
}
fn updateFieldAppearance(doc: *Pdf, update: *PdfUpdate, field: *Obj, value_utf8: ?[]const u8) c_int {
    const field_dict = dictOf(doc, field.body);
    const ft = nameOf(resolve(doc, inheritedFieldValue(doc, field, "FT") orelse return abi.ERR_INVALID));
    if (value_utf8) |v| {
        if (v.len > 1048576) return abi.ERR_INVALID;
    }
    var value_buf: abi.Buf = undefined;
    if_buf_init(&value_buf);
    defer if_buf_free(&value_buf);
    if (value_utf8) |v| {
        const rc = bufStr(&value_buf, v);
        if (rc != abi.OK) return rc;
    } else if (dictValueSpan(field_dict, "V")) |vv| {
        var raw: abi.Buf = undefined;
        if_buf_init(&raw);
        defer if_buf_free(&raw);
        if (stringValue(doc, vv, &raw)) {
            const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
            const rc = pdfDocStringToUtf8(raw_s, &value_buf);
            if (rc != abi.OK) return rc;
        } else {
            const rc = bufStr(&value_buf, nameOf(resolve(doc, vv)));
            if (rc != abi.OK) return rc;
        }
    }
    const value: []const u8 = if (value_buf.data) |d| d[0..value_buf.len] else "";
    var widget_nums: [64]c_int = undefined;
    const widget_count = fieldWidgets(doc, field, &widget_nums);
    const is_button = eq(ft, "Btn");
    var on_state_buf: [64]u8 = undefined;
    var on_state: []const u8 = "Yes";
    if (is_button) {
        var wi: usize = 0;
        outer: while (wi < widget_count) : (wi += 1) {
            const widget = pdfFind(doc, widget_nums[wi]) orelse continue;
            const wd = dictOf(doc, widget.body);
            if (dictValueSpan(wd, "AP")) |apv| {
                const ap = dictOf(doc, apv);
                if (dictValueSpan(ap, "N")) |nv| {
                    const n_dict = dictOf(doc, nv);
                    var pos: usize = 0;
                    while (pos < n_dict.len) {
                        const tok = readToken(n_dict, &pos);
                        if (tok.len == 0) break;
                        if (tok.len > 1 and tok[0] == '/' and !eq(tok[1..], "Off")) {
                            const n = @min(tok.len - 1, 63);
                            _ = c.memcpy(&on_state_buf, tok[1..].ptr, n);
                            on_state = on_state_buf[0..n];
                            break :outer;
                        }
                    }
                }
            }
        }
    }
    var field_flags: i64 = 0;
    if (inheritedFieldValue(doc, field, "Ff")) |fv| field_flags = parseInt(trim(resolve(doc, fv)));
    const is_radio = is_button and (field_flags & 32768 != 0);
    const is_push = is_button and (field_flags & 65536 != 0);
    if (is_push and value_utf8 != null) return abi.ERR_UNSUPPORTED;
    if (eq(ft, "Tx") and value_utf8 != null) {
        if (inheritedFieldValue(doc, field, "MaxLen")) |mv| {
            const max_len = parseInt(trim(resolve(doc, mv)));
            if (max_len > 0 and pdfCountCp(value, value.len) > @as(usize, @intCast(max_len))) return abi.ERR_INVALID;
        }
        if (field_flags & 4096 == 0) {
            for (value) |ch| {
                if (ch == '\n' or ch == '\r') return abi.ERR_INVALID;
            }
        }
    }
    var choice_index: i64 = -1;
    var choice_indices: [64]i64 = undefined;
    var choice_count: usize = 0;
    var choice_values: [64][]const u8 = undefined;
    const multi_select = eq(ft, "Ch") and (field_flags & 2097152 != 0);
    if (eq(ft, "Ch") and value.len > 0 and inheritedFieldValue(doc, field, "Opt") != null) {
        if (multi_select and indexOf(value, "\n") != null) {
            var rest = value;
            while (rest.len > 0) {
                var one = rest;
                if (indexOf(rest, "\n")) |nl| {
                    one = rest[0..nl];
                    rest = rest[nl + 1 ..];
                } else rest = "";
                one = trim(one);
                if (one.len == 0) continue;
                if (choice_count >= 64) return abi.ERR_INVALID;
                var found_one = false;
                var index_one: i64 = -1;
                const orc = optScanEx(doc, optDictOf(doc, field), null, one, &found_one, &index_one);
                if (orc != abi.OK) return orc;
                if (value_utf8 != null and (field_flags & 262144 == 0) and !found_one) return abi.ERR_INVALID;
                var dup = false;
                var di: usize = 0;
                while (di < choice_count) : (di += 1) {
                    if (eq(choice_values[di], one)) dup = true;
                }
                if (!dup) {
                    choice_values[choice_count] = one;
                    choice_indices[choice_count] = index_one;
                    choice_count += 1;
                }
            }
            var si: usize = 1;
            while (si < choice_count) : (si += 1) {
                var sj = si;
                while (sj > 0 and choice_indices[sj] >= 0 and choice_indices[sj - 1] > choice_indices[sj]) : (sj -= 1) {
                    const ti = choice_indices[sj];
                    choice_indices[sj] = choice_indices[sj - 1];
                    choice_indices[sj - 1] = ti;
                    const tv = choice_values[sj];
                    choice_values[sj] = choice_values[sj - 1];
                    choice_values[sj - 1] = tv;
                }
            }
            if (choice_count > 0) choice_index = choice_indices[0];
        } else {
            var opt_found = false;
            const orc = optScanEx(doc, optDictOf(doc, field), null, value, &opt_found, &choice_index);
            if (orc != abi.OK) return orc;
            if (value_utf8 != null and (field_flags & 262144 == 0) and !opt_found) return abi.ERR_INVALID;
            if (!opt_found) choice_index = -1;
            if (value.len > 0) {
                choice_values[0] = value;
                choice_indices[0] = choice_index;
                choice_count = 1;
            }
        }
    }
    var radio_selected: []const u8 = "Off";
    if (is_radio and value.len > 0 and !ciEq(value, "off") and !ciEq(value, "false")) {
        var matched = false;
        var wi2: usize = 0;
        while (wi2 < widget_count) : (wi2 += 1) {
            const widget = pdfFind(doc, widget_nums[wi2]) orelse continue;
            var state_buf: [64]u8 = undefined;
            const state = widgetOnState(doc, widget, &state_buf);
            if (eq(value, state)) {
                matched = true;
                break;
            }
        }
        if (!matched) return abi.ERR_INVALID;
        radio_selected = value;
    }
    const button_on = is_button and !is_radio and (ciEq(value, "true") or ciEq(value, "1") or ciEq(value, "yes") or ciEq(value, "on") or eq(value, on_state));
    var value_pdf: abi.Buf = undefined;
    if_buf_init(&value_pdf);
    defer if_buf_free(&value_pdf);
    var rc: c_int = abi.OK;
    if (is_button) {
        rc = if_buf_append_char(&value_pdf, '/');
        if (rc == abi.OK) rc = bufStr(&value_pdf, if (is_radio) radio_selected else if (button_on) on_state else "Off");
    } else if (eq(ft, "Sig")) {
        return abi.ERR_UNSUPPORTED;
    } else if (multi_select and choice_count > 1) {
        rc = if_buf_append_char(&value_pdf, '[');
        var ci: usize = 0;
        while (rc == abi.OK and ci < choice_count) : (ci += 1) {
            if (ci > 0) rc = if_buf_append_char(&value_pdf, ' ');
            if (rc == abi.OK) rc = pdfStringLiteral(&value_pdf, choice_values[ci]);
        }
        if (rc == abi.OK) rc = if_buf_append_char(&value_pdf, ']');
    } else {
        rc = pdfStringLiteral(&value_pdf, value);
    }
    if (rc != abi.OK) return rc;
    const value_pdf_s: []const u8 = if (value_pdf.data) |d| d[0..value_pdf.len] else "";
    const field_is_widget = widget_count == 1 and widget_nums[0] == field.num;
    var choice_i_buf: [512]u8 = undefined;
    const choice_i: []const u8 = blk: {
        var pos: usize = 0;
        choice_i_buf[pos] = '[';
        pos += 1;
        var ci: usize = 0;
        var first_i = true;
        while (ci < choice_count) : (ci += 1) {
            if (choice_indices[ci] < 0) continue;
            const written = c.snprintf(choice_i_buf[pos..].ptr, choice_i_buf.len - pos, if (first_i) "%lld" else " %lld", @as(c_longlong, choice_indices[ci]));
            if (written <= 0) break;
            pos += @intCast(written);
            first_i = false;
        }
        if (pos + 1 < choice_i_buf.len) {
            choice_i_buf[pos] = ']';
            pos += 1;
            choice_i_buf[pos] = 0;
        }
        break :blk abi.sliceZ(@ptrCast(&choice_i_buf));
    };
    if (!field_is_widget) {
        var new_dict: abi.Buf = undefined;
        if_buf_init(&new_dict);
        defer if_buf_free(&new_dict);
        if (eq(ft, "Ch")) {
            rc = dictSetEntries(&new_dict, field_dict, &.{ "V", "I" }, &.{ value_pdf_s, choice_i });
        } else {
            rc = dictSetEntry(&new_dict, field_dict, "V", value_pdf_s);
        }
        if (rc != abi.OK) return rc;
        const upd = update.add(field.num, field.gen) orelse return abi.ERR_OOM;
        const nd: []const u8 = if (new_dict.data) |d| d[0..new_dict.len] else "";
        rc = objectBodyWithDict(doc, field, nd, &upd.body);
        if (rc != abi.OK) return rc;
    }
    var wi: usize = 0;
    while (wi < widget_count) : (wi += 1) {
        const widget = pdfFind(doc, widget_nums[wi]) orelse continue;
        const widget_dict = dictOf(doc, widget.body);
        var width: f64 = 100;
        var height: f64 = 20;
        widgetRect(doc, field_dict, widget_dict, &width, &height);
        var ap_value: abi.Buf = undefined;
        if_buf_init(&ap_value);
        defer if_buf_free(&ap_value);
        var w_state_buf: [64]u8 = undefined;
        const w_state: []const u8 = if (is_button) widgetOnState(doc, widget, &w_state_buf) else on_state;
        const w_on = if (is_radio) eq(radio_selected, w_state) else button_on;
        if (is_button) {
            var on_content: abi.Buf = undefined;
            if_buf_init(&on_content);
            defer if_buf_free(&on_content);
            rc = checkboxAppearanceContent(width, height, true, &on_content);
            if (rc != abi.OK) return rc;
            var off_content: abi.Buf = undefined;
            if_buf_init(&off_content);
            defer if_buf_free(&off_content);
            rc = checkboxAppearanceContent(width, height, false, &off_content);
            if (rc != abi.OK) return rc;
            const on_s: []const u8 = if (on_content.data) |d| d[0..on_content.len] else "";
            const off_s: []const u8 = if (off_content.data) |d| d[0..off_content.len] else "";
            const on_num = appearanceStream(update, width, height, on_s) orelse return abi.ERR_OOM;
            const off_num = appearanceStream(update, width, height, off_s) orelse return abi.ERR_OOM;
            rc = if_buf_append_str(&ap_value, "<< /N << /");
            if (rc == abi.OK) rc = bufStr(&ap_value, w_state);
            if (rc == abi.OK) rc = if_buf_appendf(&ap_value, " %d 0 R /Off %d 0 R >> >>", on_num, off_num);
            if (rc != abi.OK) return rc;
        } else {
            var content: abi.Buf = undefined;
            if_buf_init(&content);
            defer if_buf_free(&content);
            rc = textAppearanceContent(doc, field_dict, widget_dict, value, width, height, &content);
            if (rc != abi.OK) return rc;
            const content_s: []const u8 = if (content.data) |d| d[0..content.len] else "";
            const ap_num = appearanceStream(update, width, height, content_s) orelse return abi.ERR_OOM;
            rc = if_buf_appendf(&ap_value, "<< /N %d 0 R >>", ap_num);
            if (rc != abi.OK) return rc;
        }
        const ap_s: []const u8 = if (ap_value.data) |d| d[0..ap_value.len] else "";
        var new_dict: abi.Buf = undefined;
        if_buf_init(&new_dict);
        defer if_buf_free(&new_dict);
        if (field_is_widget) {
            if (is_button) {
                var as_buf: abi.Buf = undefined;
                if_buf_init(&as_buf);
                defer if_buf_free(&as_buf);
                rc = if_buf_append_char(&as_buf, '/');
                if (rc == abi.OK) rc = bufStr(&as_buf, if (w_on) w_state else "Off");
                if (rc != abi.OK) return rc;
                const as_s: []const u8 = if (as_buf.data) |d| d[0..as_buf.len] else "";
                rc = dictSetEntries(&new_dict, widget_dict, &.{ "V", "AP", "AS" }, &.{ value_pdf_s, ap_s, as_s });
            } else if (eq(ft, "Ch")) {
                rc = dictSetEntries(&new_dict, widget_dict, &.{ "V", "AP", "I" }, &.{ value_pdf_s, ap_s, choice_i });
            } else {
                rc = dictSetEntries(&new_dict, widget_dict, &.{ "V", "AP" }, &.{ value_pdf_s, ap_s });
            }
        } else if (is_button) {
            var as_buf: abi.Buf = undefined;
            if_buf_init(&as_buf);
            defer if_buf_free(&as_buf);
            rc = if_buf_append_char(&as_buf, '/');
            if (rc == abi.OK) rc = bufStr(&as_buf, if (w_on) w_state else "Off");
            if (rc != abi.OK) return rc;
            const as_s: []const u8 = if (as_buf.data) |d| d[0..as_buf.len] else "";
            rc = dictSetEntries(&new_dict, widget_dict, &.{ "AP", "AS" }, &.{ ap_s, as_s });
        } else {
            rc = dictSetEntry(&new_dict, widget_dict, "AP", ap_s);
        }
        if (rc != abi.OK) return rc;
        const upd = update.add(widget.num, widget.gen) orelse return abi.ERR_OOM;
        const nd: []const u8 = if (new_dict.data) |d| d[0..new_dict.len] else "";
        rc = objectBodyWithDict(doc, widget, nd, &upd.body);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn pdfSetFieldWithAppearance(doc: *Pdf, want: []const u8, value: []const u8, out: *abi.Buf) c_int {
    var target: ?*Obj = null;
    var i = doc.obj_len;
    while (i > 0) {
        i -= 1;
        const obj = &doc.objs.?[i];
        const obj_dict = dictOf(doc, obj.body);
        if (dictValueSpan(obj_dict, "T") == null and dictValueSpan(obj_dict, "FT") == null) continue;
        if (inheritedFieldValue(doc, obj, "FT") == null) continue;
        var name: abi.Buf = undefined;
        if_buf_init(&name);
        defer if_buf_free(&name);
        fieldFullName(doc, obj, &name);
        const name_s: []const u8 = if (name.data) |d| d[0..name.len] else "";
        if (eq(name_s, want)) {
            target = obj;
            break;
        }
    }
    const field = target orelse return abi.ERR_NOT_FOUND;
    {
        var ff: i64 = 0;
        if (inheritedFieldValue(doc, field, "Ff")) |fv| ff = parseInt(trim(resolve(doc, fv)));
        if (ff & 1 != 0) return abi.ERR_UNSUPPORTED;
    }
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    var rc = updateFieldAppearance(doc, &update, field, value);
    if (rc != abi.OK) return rc;
    rc = pdfClearNeedAppearances(doc, &update);
    if (rc != abi.OK) return rc;
    return update.write(doc, out);
}
fn pdfClearNeedAppearances(doc: *Pdf, update: *PdfUpdate) c_int {
    const catalog_num = findCatalog(doc) orelse return abi.OK;
    const catalog = pdfFind(doc, catalog_num) orelse return abi.OK;
    const catalog_dict = dictOf(doc, catalog.body);
    const acro_value = dictValueSpan(catalog_dict, "AcroForm") orelse return abi.OK;
    if (refOf(acro_value)) |acro_num| {
        const acro = pdfFind(doc, acro_num) orelse return abi.OK;
        const acro_dict = dictOf(doc, acro.body);
        if (dictValueSpan(acro_dict, "NeedAppearances") == null) return abi.OK;
        var new_dict: abi.Buf = undefined;
        if_buf_init(&new_dict);
        defer if_buf_free(&new_dict);
        var rc = dictSetEntry(&new_dict, acro_dict, "NeedAppearances", "false");
        if (rc != abi.OK) return rc;
        const upd = update.add(acro.num, acro.gen) orelse return abi.ERR_OOM;
        const nd: []const u8 = if (new_dict.data) |d| d[0..new_dict.len] else "";
        rc = objectBodyWithDict(doc, acro, nd, &upd.body);
        return rc;
    }
    const acro_dict = dictOf(doc, acro_value);
    if (dictValueSpan(acro_dict, "NeedAppearances") == null) return abi.OK;
    var new_acro: abi.Buf = undefined;
    if_buf_init(&new_acro);
    defer if_buf_free(&new_acro);
    var rc = dictSetEntry(&new_acro, acro_dict, "NeedAppearances", "false");
    if (rc != abi.OK) return rc;
    const na: []const u8 = if (new_acro.data) |d| d[0..new_acro.len] else "";
    var new_catalog: abi.Buf = undefined;
    if_buf_init(&new_catalog);
    defer if_buf_free(&new_catalog);
    rc = dictSetEntry(&new_catalog, catalog_dict, "AcroForm", na);
    if (rc != abi.OK) return rc;
    const upd = update.add(catalog.num, catalog.gen) orelse return abi.ERR_OOM;
    const nd: []const u8 = if (new_catalog.data) |d| d[0..new_catalog.len] else "";
    return objectBodyWithDict(doc, catalog, nd, &upd.body);
}
export fn if_pdf_regenerate_appearances(doc_in: ?*Pdf, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    const out = out_pdf orelse return abi.ERR_INVALID;
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    var i: usize = 0;
    var field_count: usize = 0;
    while (i < doc.obj_len) : (i += 1) {
        const obj = &doc.objs.?[i];
        if (pdfFind(doc, obj.num) != obj) continue;
        const dict = dictOf(doc, obj.body);
        const ft_value = dictValueSpan(dict, "FT") orelse continue;
        const ft = nameOf(resolve(doc, ft_value));
        if (eq(ft, "Sig")) continue;
        if (dictValueSpan(dict, "Kids") != null and dictValueSpan(dict, "T") == null) continue;
        var name: abi.Buf = undefined;
        if_buf_init(&name);
        defer if_buf_free(&name);
        fieldFullName(doc, obj, &name);
        if (name.len == 0) continue;
        field_count += 1;
        if (field_count > 100000) return abi.ERR_UNSUPPORTED;
        const rc = updateFieldAppearance(doc, &update, obj, null);
        if (rc != abi.OK) return rc;
    }
    var rc = pdfClearNeedAppearances(doc, &update);
    if (rc != abi.OK) return rc;
    rc = update.write(doc, out);
    return rc;
}
const DerNode = struct { tag: u8, header_len: usize, content: []const u8, full: []const u8 };
fn derRead(data: []const u8, pos: *usize) ?DerNode {
    if (pos.* + 2 > data.len) return null;
    const start = pos.*;
    const tag = data[pos.*];
    pos.* += 1;
    if (tag & 0x1F == 0x1F) {
        while (pos.* < data.len and data[pos.*] & 0x80 != 0) pos.* += 1;
        if (pos.* >= data.len) return null;
        pos.* += 1;
    }
    if (pos.* >= data.len) return null;
    const first_len = data[pos.*];
    pos.* += 1;
    var len: usize = 0;
    if (first_len & 0x80 == 0) {
        len = first_len;
    } else {
        const count = first_len & 0x7F;
        if (count == 0 or count > 4 or pos.* + count > data.len) return null;
        var i: usize = 0;
        while (i < count) : (i += 1) {
            len = (len << 8) | data[pos.*];
            pos.* += 1;
        }
    }
    if (pos.* + len > data.len) return null;
    const node = DerNode{ .tag = tag, .header_len = pos.* - start, .content = data[pos.* .. pos.* + len], .full = data[start .. pos.* + len] };
    pos.* += len;
    return node;
}
fn derChildren(content: []const u8, out: *[32]DerNode) usize {
    var pos: usize = 0;
    var count: usize = 0;
    while (pos < content.len and count < 32) {
        out[count] = derRead(content, &pos) orelse break;
        count += 1;
    }
    return count;
}
fn oidEq(content: []const u8, oid: []const u8) bool {
    return eq(content, oid);
}
const oid_data = "\x2a\x86\x48\x86\xf7\x0d\x01\x07\x01";
const oid_signed_data = "\x2a\x86\x48\x86\xf7\x0d\x01\x07\x02";
const oid_content_type = "\x2a\x86\x48\x86\xf7\x0d\x01\x09\x03";
const oid_signing_time = "\x2a\x86\x48\x86\xf7\x0d\x01\x09\x05";
const oid_message_digest = "\x2a\x86\x48\x86\xf7\x0d\x01\x09\x04";
const oid_sha1 = "\x2b\x0e\x03\x02\x1a";
const oid_sha256 = "\x60\x86\x48\x01\x65\x03\x04\x02\x01";
const oid_sha384 = "\x60\x86\x48\x01\x65\x03\x04\x02\x02";
const oid_sha512 = "\x60\x86\x48\x01\x65\x03\x04\x02\x03";
const oid_rsa_encryption = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x01";
const oid_ec_public_key = "\x2a\x86\x48\xce\x3d\x02\x01";
const oid_ecdsa_sha256 = "\x2a\x86\x48\xce\x3d\x04\x03\x02";
const oid_ecdsa_sha384 = "\x2a\x86\x48\xce\x3d\x04\x03\x03";
const oid_ecdsa_sha512 = "\x2a\x86\x48\xce\x3d\x04\x03\x04";
const oid_p256 = "\x2a\x86\x48\xce\x3d\x03\x01\x07";
const oid_p384 = "\x2b\x81\x04\x00\x22";
const oid_p521 = "\x2b\x81\x04\x00\x23";
const oid_common_name = "\x55\x04\x03";
fn digestAlgFromOid(oid: []const u8) i32 {
    if (oidEq(oid, oid_sha256)) return crypto.HASH_SHA256;
    if (oidEq(oid, oid_sha384)) return crypto.HASH_SHA384;
    if (oidEq(oid, oid_sha512)) return crypto.HASH_SHA512;
    if (oidEq(oid, oid_sha1)) return 3;
    return -1;
}
fn digestName(alg: i32) []const u8 {
    return switch (alg) {
        0 => "SHA-256",
        1 => "SHA-384",
        2 => "SHA-512",
        3 => "SHA-1",
        else => "unknown",
    };
}
fn hashRanges(doc: *Pdf, ranges: *const [4]i64, alg: i32, out: [*]u8) usize {
    if (alg == 3) {
        var ctx = crypto.Sha1.init();
        var i: usize = 0;
        while (i < 2) : (i += 1) {
            const start: usize = @intCast(@max(ranges[i * 2], 0));
            const len: usize = @intCast(@max(ranges[i * 2 + 1], 0));
            if (start < doc.len and len > 0) ctx.update(doc.data + start, @min(len, doc.len - start));
        }
        ctx.final(out);
        return 20;
    }
    var ctx = crypto.HashCtx.init(@intCast(alg));
    var i: usize = 0;
    while (i < 2) : (i += 1) {
        const start: usize = @intCast(@max(ranges[i * 2], 0));
        const len: usize = @intCast(@max(ranges[i * 2 + 1], 0));
        if (start < doc.len and len > 0) ctx.update(doc.data + start, @min(len, doc.len - start));
    }
    ctx.final(out);
    return crypto.hashLen(@intCast(alg));
}
const oid_sha1_rsa = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x05";
const oid_sha256_rsa = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0b";
const oid_sha384_rsa = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0c";
const oid_sha512_rsa = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0d";
const oid_rsa_pss = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0a";
const oid_ecdsa_sha1 = "\x2a\x86\x48\xce\x3d\x04\x01";
const oid_basic_constraints = "\x55\x1d\x13";
const oid_subject_key_id = "\x55\x1d\x0e";
const oid_ed25519 = "\x2b\x65\x70";
const CertInfo = struct {
    der: []const u8 = "",
    tbs_der: []const u8 = "",
    subject_der: []const u8 = "",
    subject_cn: []const u8 = "",
    issuer_der: []const u8 = "",
    issuer_cn: []const u8 = "",
    serial: []const u8 = "",
    not_before: []const u8 = "",
    not_after: []const u8 = "",
    not_before_unix: i64 = 0,
    not_after_unix: i64 = 0,
    sig_alg_oid: []const u8 = "",
    sig_alg_params: []const u8 = "",
    cert_sig: []const u8 = "",
    ski: []const u8 = "",
    is_ca: i8 = -1,
    path_len: i64 = -1,
    key_alg: u8 = 0,
    rsa_n: []const u8 = "",
    rsa_e: []const u8 = "",
    ec_curve: u8 = 0,
    ec_point: []const u8 = "",
};
fn derStringValue(node: DerNode) []const u8 {
    return node.content;
}
fn parseNameCn(name: DerNode) []const u8 {
    var rdns: [32]DerNode = undefined;
    const n = derChildren(name.content, &rdns);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        var atvs: [32]DerNode = undefined;
        const m = derChildren(rdns[i].content, &atvs);
        var j: usize = 0;
        while (j < m) : (j += 1) {
            var parts: [32]DerNode = undefined;
            const k = derChildren(atvs[j].content, &parts);
            if (k >= 2 and parts[0].tag == 0x06 and oidEq(parts[0].content, oid_common_name)) return derStringValue(parts[1]);
        }
    }
    return "";
}
fn daysFromCivil(y_in: i64, m: i64, d: i64) i64 {
    const y = if (m <= 2) y_in - 1 else y_in;
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const mp = @mod(m + 9, 12);
    const doy = @divFloor(153 * mp + 2, 5) + d - 1;
    const doe = yoe * 365 + @divFloor(yoe, 4) - @divFloor(yoe, 100) + doy;
    return era * 146097 + doe - 719468;
}
fn parseAsn1Time(tag: u8, text: []const u8) i64 {
    var pos: usize = 0;
    const digits = struct {
        fn f(text_: []const u8, pos_: *usize, count: usize) ?i64 {
            if (pos_.* + count > text_.len) return null;
            var v: i64 = 0;
            var i: usize = 0;
            while (i < count) : (i += 1) {
                const ch = text_[pos_.* + i];
                if (ch < '0' or ch > '9') return null;
                v = v * 10 + (ch - '0');
            }
            pos_.* += count;
            return v;
        }
    }.f;
    var year: i64 = 0;
    if (tag == 0x17) {
        const yy = digits(text, &pos, 2) orelse return 0;
        year = if (yy < 50) 2000 + yy else 1900 + yy;
    } else if (tag == 0x18) {
        year = digits(text, &pos, 4) orelse return 0;
    } else return 0;
    const month = digits(text, &pos, 2) orelse return 0;
    const day = digits(text, &pos, 2) orelse return 0;
    const hour = digits(text, &pos, 2) orelse return 0;
    const minute = digits(text, &pos, 2) orelse return 0;
    var second: i64 = 0;
    if (pos + 2 <= text.len and text[pos] >= '0' and text[pos] <= '9') {
        second = digits(text, &pos, 2) orelse return 0;
    }
    if (pos < text.len and text[pos] == '.') {
        pos += 1;
        while (pos < text.len and text[pos] >= '0' and text[pos] <= '9') pos += 1;
    }
    var offset: i64 = 0;
    if (pos < text.len and (text[pos] == '+' or text[pos] == '-')) {
        const sign: i64 = if (text[pos] == '-') -1 else 1;
        pos += 1;
        const oh = digits(text, &pos, 2) orelse return 0;
        const om = digits(text, &pos, 2) orelse return 0;
        offset = sign * (oh * 3600 + om * 60);
    }
    if (month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 60) return 0;
    return daysFromCivil(year, month, day) * 86400 + hour * 3600 + minute * 60 + second - offset;
}
fn parseCertificate(der: []const u8, info: *CertInfo) bool {
    var pos: usize = 0;
    const cert = derRead(der, &pos) orelse return false;
    if (cert.tag != 0x30) return false;
    info.der = cert.full;
    var parts: [32]DerNode = undefined;
    const n = derChildren(cert.content, &parts);
    if (n < 3 or parts[0].tag != 0x30) return false;
    info.tbs_der = parts[0].full;
    var alg_parts: [32]DerNode = undefined;
    const an0 = derChildren(parts[1].content, &alg_parts);
    if (an0 >= 1 and alg_parts[0].tag == 0x06) {
        info.sig_alg_oid = alg_parts[0].content;
        if (an0 >= 2) info.sig_alg_params = alg_parts[1].full;
    }
    if (parts[2].tag == 0x03 and parts[2].content.len > 0 and parts[2].content[0] == 0) {
        info.cert_sig = parts[2].content[1..];
    }
    var tbs: [32]DerNode = undefined;
    const m = derChildren(parts[0].content, &tbs);
    var idx: usize = 0;
    if (m > 0 and tbs[0].tag == 0xA0) idx = 1;
    if (m < idx + 6) return false;
    info.serial = tbs[idx].content;
    info.issuer_der = tbs[idx + 2].full;
    info.issuer_cn = parseNameCn(tbs[idx + 2]);
    var validity: [32]DerNode = undefined;
    const vn = derChildren(tbs[idx + 3].content, &validity);
    if (vn >= 2) {
        info.not_before = validity[0].content;
        info.not_after = validity[1].content;
        info.not_before_unix = parseAsn1Time(validity[0].tag, validity[0].content);
        info.not_after_unix = parseAsn1Time(validity[1].tag, validity[1].content);
    }
    info.subject_der = tbs[idx + 4].full;
    info.subject_cn = parseNameCn(tbs[idx + 4]);
    var ei = idx + 6;
    while (ei < m) : (ei += 1) {
        if (tbs[ei].tag != 0xA3) continue;
        var ext_seq_pos: usize = 0;
        const ext_seq = derRead(tbs[ei].content, &ext_seq_pos) orelse continue;
        var exts: [32]DerNode = undefined;
        const en = derChildren(ext_seq.content, &exts);
        var e: usize = 0;
        while (e < en) : (e += 1) {
            var ep: [32]DerNode = undefined;
            const epn = derChildren(exts[e].content, &ep);
            if (epn < 2 or ep[0].tag != 0x06) continue;
            const value = ep[epn - 1].content;
            if (oidEq(ep[0].content, oid_subject_key_id)) {
                var vp: usize = 0;
                if (derRead(value, &vp)) |ski_node| info.ski = ski_node.content;
            } else if (oidEq(ep[0].content, oid_basic_constraints)) {
                info.is_ca = 0;
                var vp: usize = 0;
                if (derRead(value, &vp)) |bc| {
                    var bcp: [32]DerNode = undefined;
                    const bcn = derChildren(bc.content, &bcp);
                    var b: usize = 0;
                    while (b < bcn) : (b += 1) {
                        if (bcp[b].tag == 0x01 and bcp[b].content.len > 0 and bcp[b].content[0] != 0) info.is_ca = 1;
                        if (bcp[b].tag == 0x02) {
                            var v: i64 = 0;
                            for (bcp[b].content) |byte| v = (v << 8) | byte;
                            info.path_len = v;
                        }
                    }
                }
            }
        }
    }
    const spki = tbs[idx + 5];
    var spki_parts: [32]DerNode = undefined;
    const sn = derChildren(spki.content, &spki_parts);
    if (sn < 2) return false;
    var spki_alg: [32]DerNode = undefined;
    const an = derChildren(spki_parts[0].content, &spki_alg);
    if (an < 1 or spki_alg[0].tag != 0x06) return false;
    const key_bits = spki_parts[1].content;
    if (key_bits.len < 1 or key_bits[0] != 0) return false;
    const key_der = key_bits[1..];
    if (oidEq(spki_alg[0].content, oid_rsa_encryption) or oidEq(spki_alg[0].content, oid_rsa_pss)) {
        info.key_alg = 1;
        var kpos: usize = 0;
        const rsa = derRead(key_der, &kpos) orelse return false;
        var rsa_parts: [32]DerNode = undefined;
        const rn = derChildren(rsa.content, &rsa_parts);
        if (rn < 2) return false;
        info.rsa_n = rsa_parts[0].content;
        info.rsa_e = rsa_parts[1].content;
        while (info.rsa_n.len > 1 and info.rsa_n[0] == 0) info.rsa_n = info.rsa_n[1..];
        while (info.rsa_e.len > 1 and info.rsa_e[0] == 0) info.rsa_e = info.rsa_e[1..];
        return true;
    }
    if (oidEq(spki_alg[0].content, oid_ec_public_key)) {
        info.key_alg = 2;
        if (an < 2 or spki_alg[1].tag != 0x06) return false;
        if (oidEq(spki_alg[1].content, oid_p256)) {
            info.ec_curve = crypto.CURVE_P256;
        } else if (oidEq(spki_alg[1].content, oid_p384)) {
            info.ec_curve = crypto.CURVE_P384;
        } else if (oidEq(spki_alg[1].content, oid_p521)) {
            info.ec_curve = crypto.CURVE_P521;
        } else return false;
        info.ec_point = key_der;
        return true;
    }
    if (oidEq(spki_alg[0].content, oid_ed25519)) {
        if (key_der.len != 32) return false;
        info.key_alg = 3;
        info.ec_point = key_der;
        return true;
    }
    return false;
}
fn hashAny(alg: i32, data: []const u8, out: [*]u8) usize {
    if (alg == 3) {
        crypto.sha1(data.ptr, data.len, out);
        return 20;
    }
    crypto.hashOnce(@intCast(alg), data.ptr, data.len, out);
    return crypto.hashLen(@intCast(alg));
}
fn verifyRsaPkcs1Any(alg: i32, info: *const CertInfo, digest: []const u8, signature: []const u8) bool {
    if (alg != 3) {
        return crypto.rsaPkcs1Verify(@intCast(alg), info.rsa_n.ptr, info.rsa_n.len, info.rsa_e.ptr, info.rsa_e.len, digest.ptr, digest.len, signature.ptr, signature.len);
    }
    if (digest.len != 20 or signature.len != info.rsa_n.len or info.rsa_n.len > 1024 or info.rsa_n.len < 62) return false;
    var em: [1024]u8 = undefined;
    if (!crypto.rsaPublicOp(info.rsa_n.ptr, info.rsa_n.len, info.rsa_e.ptr, info.rsa_e.len, signature.ptr, signature.len, &em)) return false;
    const prefix = "\x30\x21\x30\x09\x06\x05\x2b\x0e\x03\x02\x1a\x05\x00\x04\x14";
    const tail_len = prefix.len + 20;
    if (em[0] != 0 or em[1] != 1) return false;
    var i: usize = 2;
    while (i < info.rsa_n.len - tail_len - 1) : (i += 1) {
        if (em[i] != 0xFF) return false;
    }
    if (em[i] != 0) return false;
    if (!eq(em[i + 1 .. i + 1 + prefix.len], prefix)) return false;
    return eq(em[i + 1 + prefix.len .. info.rsa_n.len], digest);
}
fn parsePssParams(params: []const u8, hash_alg: *i32, mgf_alg: *i32, salt_len: *i32) bool {
    hash_alg.* = 0;
    mgf_alg.* = 0;
    salt_len.* = 32;
    if (params.len == 0) return true;
    var pos: usize = 0;
    const seq = derRead(params, &pos) orelse return false;
    if (seq.tag != 0x30) return false;
    var fields: [32]DerNode = undefined;
    const fn_count = derChildren(seq.content, &fields);
    var i: usize = 0;
    while (i < fn_count) : (i += 1) {
        const field = fields[i];
        var inner_pos: usize = 0;
        const inner = derRead(field.content, &inner_pos) orelse continue;
        if (field.tag == 0xA0 or field.tag == 0xA1) {
            var alg_parts: [32]DerNode = undefined;
            const an = derChildren(inner.content, &alg_parts);
            if (an < 1 or alg_parts[0].tag != 0x06) return false;
            if (field.tag == 0xA0) {
                hash_alg.* = digestAlgFromOid(alg_parts[0].content);
                if (hash_alg.* < 0 or hash_alg.* == 3) return false;
            } else {
                if (an < 2) return false;
                var mgf_parts: [32]DerNode = undefined;
                const mn = derChildren(alg_parts[1].content, &mgf_parts);
                if (mn < 1 or mgf_parts[0].tag != 0x06) return false;
                mgf_alg.* = digestAlgFromOid(mgf_parts[0].content);
                if (mgf_alg.* < 0 or mgf_alg.* == 3) return false;
            }
        } else if (field.tag == 0xA2) {
            if (inner.tag != 0x02) return false;
            var v: i64 = 0;
            for (inner.content) |byte| v = (v << 8) | byte;
            if (v < 0 or v > 512) return false;
            salt_len.* = @intCast(v);
        }
    }
    return true;
}
fn verifyWithCertKey(info: *const CertInfo, sig_alg_oid: []const u8, sig_alg_params: []const u8, digest_alg: i32, digest: []const u8, signature: []const u8, data: []const u8) bool {
    if (info.key_alg == 1) {
        if (oidEq(sig_alg_oid, oid_rsa_pss)) {
            var hash_alg: i32 = 0;
            var mgf_alg: i32 = 0;
            var salt_len: i32 = 32;
            if (!parsePssParams(sig_alg_params, &hash_alg, &mgf_alg, &salt_len)) return false;
            if (hash_alg != digest_alg) return false;
            return crypto.rsaPssVerify(@intCast(hash_alg), @intCast(mgf_alg), salt_len, info.rsa_n.ptr, info.rsa_n.len, info.rsa_e.ptr, info.rsa_e.len, digest.ptr, digest.len, signature.ptr, signature.len);
        }
        return verifyRsaPkcs1Any(digest_alg, info, digest, signature);
    }
    if (info.key_alg == 2) {
        return crypto.ecdsaVerifyDer(info.ec_curve, info.ec_point.ptr, info.ec_point.len, digest.ptr, digest.len, signature.ptr, signature.len);
    }
    if (info.key_alg == 3) {
        if (signature.len != 64 or info.ec_point.len != 32) return false;
        return crypto.ed25519Verify(info.ec_point.ptr, data.ptr, data.len, signature.ptr);
    }
    return false;
}
fn certSigDigestAlg(sig_alg_oid: []const u8, sig_alg_params: []const u8) i32 {
    if (oidEq(sig_alg_oid, oid_sha256_rsa) or oidEq(sig_alg_oid, oid_ecdsa_sha256)) return 0;
    if (oidEq(sig_alg_oid, oid_sha384_rsa) or oidEq(sig_alg_oid, oid_ecdsa_sha384)) return 1;
    if (oidEq(sig_alg_oid, oid_sha512_rsa) or oidEq(sig_alg_oid, oid_ecdsa_sha512)) return 2;
    if (oidEq(sig_alg_oid, oid_sha1_rsa) or oidEq(sig_alg_oid, oid_ecdsa_sha1)) return 3;
    if (oidEq(sig_alg_oid, oid_ed25519)) return 4;
    if (oidEq(sig_alg_oid, oid_rsa_pss)) {
        var hash_alg: i32 = 0;
        var mgf_alg: i32 = 0;
        var salt_len: i32 = 32;
        if (parsePssParams(sig_alg_params, &hash_alg, &mgf_alg, &salt_len)) return hash_alg;
    }
    return -1;
}
fn verifyCertSignature(child: *const CertInfo, issuer: *const CertInfo) bool {
    const alg = certSigDigestAlg(child.sig_alg_oid, child.sig_alg_params);
    if (alg < 0 or child.cert_sig.len == 0) return false;
    var digest: [64]u8 = undefined;
    const digest_len: usize = if (alg == 4) 0 else hashAny(alg, child.tbs_der, &digest);
    return verifyWithCertKey(issuer, child.sig_alg_oid, child.sig_alg_params, alg, digest[0..digest_len], child.cert_sig, child.tbs_der);
}
fn certValidAt(info: *const CertInfo, when: i64) bool {
    if (when == 0) return true;
    if (info.not_before_unix != 0 and when < info.not_before_unix) return false;
    if (info.not_after_unix != 0 and when > info.not_after_unix) return false;
    return true;
}
fn appendPemCert(out: *abi.Buf, der: []const u8) void {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    _ = if_buf_append_str(out, "-----BEGIN CERTIFICATE-----\n");
    var i: usize = 0;
    var col: usize = 0;
    while (i < der.len) {
        const remain = der.len - i;
        const b0: u32 = der[i];
        const b1: u32 = if (remain > 1) der[i + 1] else 0;
        const b2: u32 = if (remain > 2) der[i + 2] else 0;
        var quad: [4]u8 = undefined;
        quad[0] = alphabet[(b0 >> 2) & 63];
        quad[1] = alphabet[((b0 << 4) | (b1 >> 4)) & 63];
        quad[2] = if (remain > 1) alphabet[((b1 << 2) | (b2 >> 6)) & 63] else '=';
        quad[3] = if (remain > 2) alphabet[b2 & 63] else '=';
        _ = if_buf_append(out, &quad, 4);
        col += 4;
        if (col >= 64) {
            _ = if_buf_append_char(out, '\n');
            col = 0;
        }
        i += 3;
    }
    if (col > 0) _ = if_buf_append_char(out, '\n');
    _ = if_buf_append_str(out, "-----END CERTIFICATE-----\n");
}
const SigVerify = struct {
    digest_alg: i32 = -1,
    digest_match: bool = false,
    signature_valid: bool = false,
    signer_cn: []const u8 = "",
    issuer_cn: []const u8 = "",
    signer_serial: []const u8 = "",
    not_before: []const u8 = "",
    not_after: []const u8 = "",
    signing_time: i64 = 0,
    cert_valid_at_signing_time: bool = false,
    chain_length: usize = 0,
    chain_valid: bool = false,
    chain_complete: bool = false,
    self_signed: bool = false,
    signer_count: usize = 0,
    signers_valid: usize = 0,
    all_signers_valid: bool = false,
    pades: bool = false,
    ess_cert_match: bool = false,
    doc_mdp_p: i64 = 0,
    certification: bool = false,
    gap_exact: i64 = -1,
    contents_padding_ok: bool = true,
    timestamp_token: bool = false,
    signer_names: [8][]const u8 = @splat(""),
    signer_valid_flags: [8]bool = @splat(false),
    signer_chain_pems: [8]abi.Buf = undefined,
    signer_chain_init: [8]bool = @splat(false),
    unsigned_gap: i64 = 0,
    chain_cns: [10][]const u8 = @splat(""),
    chain_pem: abi.Buf = undefined,
    chain_pem_init: bool = false,
    err: []const u8 = "",
    fn deinit(self: *SigVerify) void {
        if (self.chain_pem_init) if_buf_free(&self.chain_pem);
        self.chain_pem_init = false;
        var i: usize = 0;
        while (i < 8) : (i += 1) {
            if (self.signer_chain_init[i]) if_buf_free(&self.signer_chain_pems[i]);
            self.signer_chain_init[i] = false;
        }
    }
};
const oid_signing_cert_v2 = "\x2a\x86\x48\x86\xf7\x0d\x01\x09\x10\x02\x2f";
fn sigRangeValue(v: f64, doc_len: usize) i64 {
    if (!(v == v) or v < 0) return -1;
    const cap: f64 = @floatFromInt(doc_len + 1);
    if (v > cap) return @intCast(doc_len + 1);
    return @intFromFloat(v);
}
fn sigContentsGapExact(doc: *Pdf, ranges: *const [4]i64, sig_dict: []const u8) i64 {
    const base = @intFromPtr(doc.data);
    const dict_at = @intFromPtr(sig_dict.ptr);
    if (dict_at < base or dict_at + sig_dict.len > base + doc.len) return -1;
    const dict_off: i64 = @intCast(dict_at - base);
    const key_at = indexOf(sig_dict, "/Contents") orelse return -1;
    var pos = key_at + 9;
    while (pos < sig_dict.len and isWs(sig_dict[pos])) pos += 1;
    if (pos >= sig_dict.len) return -1;
    var inner_start: usize = 0;
    var inner_end: usize = 0;
    var token_end: usize = 0;
    if (sig_dict[pos] == '<' and (pos + 1 >= sig_dict.len or sig_dict[pos + 1] != '<')) {
        const close = indexOfFrom(sig_dict, pos + 1, ">") orelse return -1;
        inner_start = pos + 1;
        inner_end = close;
        token_end = close + 1;
    } else if (sig_dict[pos] == '(') {
        var depth: usize = 1;
        var i = pos + 1;
        while (i < sig_dict.len and depth > 0) : (i += 1) {
            if (sig_dict[i] == '\\') {
                i += 1;
            } else if (sig_dict[i] == '(') {
                depth += 1;
            } else if (sig_dict[i] == ')') {
                depth -= 1;
            }
        }
        if (depth != 0) return -1;
        inner_start = pos + 1;
        inner_end = i - 1;
        token_end = i;
    } else return -1;
    const gap_start = ranges[0] + ranges[1];
    const gap_end = ranges[2];
    if (ranges[0] != 0) return 0;
    if (gap_start == dict_off + @as(i64, @intCast(pos)) and gap_end == dict_off + @as(i64, @intCast(token_end))) return 1;
    if (gap_start == dict_off + @as(i64, @intCast(inner_start)) and gap_end == dict_off + @as(i64, @intCast(inner_end))) return 1;
    return 0;
}
fn sigDocMdpP(doc: *Pdf, sig_dict: []const u8) i64 {
    const ref_val = dictValueSpan(sig_dict, "Reference") orelse return 0;
    const resolved = resolve(doc, ref_val);
    const hay = if (indexOf(resolved, "DocMDP") != null) resolved else sig_dict;
    const at = indexOf(hay, "DocMDP") orelse return 0;
    var pos = at + 6;
    while (pos < hay.len) {
        if (hay[pos] == '/' and pos + 1 < hay.len and hay[pos + 1] == 'P' and (pos + 2 >= hay.len or isWs(hay[pos + 2]))) {
            var q = pos + 2;
            while (q < hay.len and isWs(hay[q])) q += 1;
            if (q < hay.len and hay[q] >= '1' and hay[q] <= '3') return hay[q] - '0';
            return 0;
        }
        pos += 1;
    }
    return 0;
}
fn verifyPkcs7(doc: *Pdf, ranges: *const [4]i64, cms_der: []const u8, sub_filter: []const u8, sig_dict: []const u8, result: *SigVerify) void {
    const doc_len: i64 = @intCast(doc.len);
    if (ranges[0] < 0 or ranges[1] < 0 or ranges[2] < 0 or ranges[3] < 0 or
        ranges[0] + ranges[1] > ranges[2] or ranges[2] + ranges[3] > doc_len or
        ranges[1] + ranges[3] == 0)
    {
        result.err = "invalid ByteRange";
        return;
    }
    result.unsigned_gap = ranges[2] - (ranges[0] + ranges[1]);
    result.gap_exact = sigContentsGapExact(doc, ranges, sig_dict);
    result.doc_mdp_p = sigDocMdpP(doc, sig_dict);
    result.certification = result.doc_mdp_p > 0;
    result.pades = eq(sub_filter, "ETSI.CAdES.detached");
    result.timestamp_token = eq(sub_filter, "ETSI.RFC3161");
    const sha1_sub = eq(sub_filter, "adbe.pkcs7.sha1");
    if (sub_filter.len > 0 and !sha1_sub and !result.pades and !result.timestamp_token and !eq(sub_filter, "adbe.pkcs7.detached")) {
        result.err = "unsupported SubFilter";
        return;
    }
    var pos: usize = 0;
    const content_info = derRead(cms_der, &pos) orelse {
        result.err = "invalid PKCS#7";
        return;
    };
    if (pos < cms_der.len) {
        for (cms_der[pos..]) |byte| {
            if (byte != 0) result.contents_padding_ok = false;
        }
        if (!result.contents_padding_ok) {
            result.err = "non-zero padding after CMS in Contents";
            return;
        }
    }
    var ci_parts: [32]DerNode = undefined;
    const ci_n = derChildren(content_info.content, &ci_parts);
    if (ci_n < 2 or ci_parts[0].tag != 0x06 or !oidEq(ci_parts[0].content, oid_signed_data) or ci_parts[1].tag != 0xA0) {
        result.err = "not signedData";
        return;
    }
    var sd_pos: usize = 0;
    const signed_data = derRead(ci_parts[1].content, &sd_pos) orelse {
        result.err = "invalid signedData";
        return;
    };
    var sd_parts: [32]DerNode = undefined;
    const sd_n = derChildren(signed_data.content, &sd_parts);
    if (sd_n < 4) {
        result.err = "invalid signedData fields";
        return;
    }
    var certs_node: ?DerNode = null;
    var signer_infos: ?DerNode = null;
    var encap_content: []const u8 = "";
    var has_encap = false;
    var i: usize = 0;
    while (i < sd_n) : (i += 1) {
        if (sd_parts[i].tag == 0xA0 and i >= 3) certs_node = sd_parts[i];
        if (sd_parts[i].tag == 0x31 and i == sd_n - 1) signer_infos = sd_parts[i];
    }
    if (sd_n >= 3 and sd_parts[2].tag == 0x30) {
        var enc_parts: [32]DerNode = undefined;
        const enc_n = derChildren(sd_parts[2].content, &enc_parts);
        if (enc_n >= 2 and enc_parts[1].tag == 0xA0) {
            var oct_pos: usize = 0;
            if (derRead(enc_parts[1].content, &oct_pos)) |oct| {
                if (oct.tag == 0x04) {
                    encap_content = oct.content;
                    has_encap = true;
                }
            }
        }
    }
    if (sha1_sub) {
        if (!has_encap or encap_content.len != 20) {
            result.err = "adbe.pkcs7.sha1 requires encapsulated SHA-1 digest";
            return;
        }
        var sha1_digest: [20]u8 = undefined;
        _ = hashRanges(doc, ranges, 3, &sha1_digest);
        if (!eq(encap_content, &sha1_digest)) {
            result.err = "encapsulated SHA-1 does not match ByteRange";
            return;
        }
    } else if (has_encap and !result.timestamp_token) {
        result.err = "detached signature carries encapsulated content";
        return;
    }
    const si_set = signer_infos orelse {
        result.err = "no signerInfos";
        return;
    };
    var si_list: [32]DerNode = undefined;
    const si_n = derChildren(si_set.content, &si_list);
    if (si_n < 1) {
        result.err = "no signerInfo";
        return;
    }
    result.signer_count = si_n;
    const certs = certs_node orelse {
        result.err = "no certificates";
        return;
    };
    var cert_list: [32]DerNode = undefined;
    const cert_n = derChildren(certs.content, &cert_list);
    var infos: [32]CertInfo = @splat(.{});
    var info_count: usize = 0;
    var ci: usize = 0;
    while (ci < cert_n) : (ci += 1) {
        if (cert_list[ci].tag != 0x30) continue;
        var info = CertInfo{};
        if (!parseCertificate(cert_list[ci].full, &info)) continue;
        infos[info_count] = info;
        info_count += 1;
    }
    if (info_count == 0) {
        result.err = "no usable certificates";
        return;
    }
    var all_valid = true;
    var all_digest = true;
    var signer_idx: usize = 0;
    while (signer_idx < si_n) : (signer_idx += 1) {
        var one_err: []const u8 = "";
        var si: [32]DerNode = undefined;
        const si_fields = derChildren(si_list[signer_idx].content, &si);
        if (si_fields < 5) {
            all_valid = false;
            if (result.err.len == 0) result.err = "invalid signerInfo";
            continue;
        }
        const sid = si[1];
        var sid_issuer: []const u8 = "";
        var sid_serial: []const u8 = "";
        var sid_ski: []const u8 = "";
        if (sid.tag == 0x30) {
            var sid_parts: [32]DerNode = undefined;
            const sid_n = derChildren(sid.content, &sid_parts);
            if (sid_n >= 2) {
                sid_issuer = sid_parts[0].full;
                sid_serial = sid_parts[1].content;
            }
        } else if (sid.tag == 0x80) {
            sid_ski = sid.content;
        }
        var idx: usize = 2;
        var digest_alg_node: ?DerNode = null;
        var signed_attrs: ?DerNode = null;
        var signature: []const u8 = "";
        var sig_alg_oid: []const u8 = "";
        var sig_alg_params: []const u8 = "";
        while (idx < si_fields) : (idx += 1) {
            const field = si[idx];
            if (field.tag == 0x30 and digest_alg_node == null) {
                digest_alg_node = field;
            } else if (field.tag == 0xA0) {
                signed_attrs = field;
            } else if (field.tag == 0x30 and sig_alg_oid.len == 0) {
                var alg_parts: [32]DerNode = undefined;
                const an = derChildren(field.content, &alg_parts);
                if (an >= 1 and alg_parts[0].tag == 0x06) {
                    sig_alg_oid = alg_parts[0].content;
                    if (an >= 2) sig_alg_params = alg_parts[1].full;
                }
            } else if (field.tag == 0x04) {
                signature = field.content;
            }
        }
        const da_node = digest_alg_node orelse {
            all_valid = false;
            if (result.err.len == 0) result.err = "no digestAlgorithm";
            continue;
        };
        var da_parts: [32]DerNode = undefined;
        const da_n = derChildren(da_node.content, &da_parts);
        if (da_n < 1 or da_parts[0].tag != 0x06) {
            all_valid = false;
            if (result.err.len == 0) result.err = "invalid digestAlgorithm";
            continue;
        }
        const digest_alg = digestAlgFromOid(da_parts[0].content);
        if (digest_alg < 0) {
            all_valid = false;
            if (result.err.len == 0) result.err = "unsupported digest";
            continue;
        }
        if (signer_idx == 0) result.digest_alg = digest_alg;
        const alg_mismatch = (oidEq(sig_alg_oid, oid_ecdsa_sha256) and digest_alg != 0) or
            (oidEq(sig_alg_oid, oid_ecdsa_sha384) and digest_alg != 1) or
            (oidEq(sig_alg_oid, oid_ecdsa_sha512) and digest_alg != 2) or
            (oidEq(sig_alg_oid, oid_sha256_rsa) and digest_alg != 0) or
            (oidEq(sig_alg_oid, oid_sha384_rsa) and digest_alg != 1) or
            (oidEq(sig_alg_oid, oid_sha512_rsa) and digest_alg != 2) or
            (oidEq(sig_alg_oid, oid_sha1_rsa) and digest_alg != 3) or
            (oidEq(sig_alg_oid, oid_ecdsa_sha1) and digest_alg != 3);
        if (alg_mismatch) one_err = "signature algorithm digest mismatch";
        var doc_digest: [64]u8 = undefined;
        var doc_digest_len: usize = 0;
        if (sha1_sub) {
            doc_digest_len = hashAny(digest_alg, encap_content, &doc_digest);
        } else {
            doc_digest_len = hashRanges(doc, ranges, digest_alg, &doc_digest);
        }
        var digest_match = false;
        var signing_time: i64 = 0;
        var ess_hash: []const u8 = "";
        var ess_alg: i32 = 0;
        var range_buf: abi.Buf = undefined;
        if_buf_init(&range_buf);
        defer if_buf_free(&range_buf);
        var set_buf: abi.Buf = undefined;
        if_buf_init(&set_buf);
        defer if_buf_free(&set_buf);
        var signed_bytes: []const u8 = "";
        var attrs_digest: [64]u8 = undefined;
        var attrs_digest_len: usize = 0;
        if (signed_attrs) |attrs| {
            var attr_list: [32]DerNode = undefined;
            const attr_n = derChildren(attrs.content, &attr_list);
            var seen_md: usize = 0;
            var seen_ct: usize = 0;
            var a: usize = 0;
            while (a < attr_n) : (a += 1) {
                var attr_parts: [32]DerNode = undefined;
                const ap_n = derChildren(attr_list[a].content, &attr_parts);
                if (ap_n < 2 or attr_parts[0].tag != 0x06) continue;
                var b: usize = 0;
                while (b < a) : (b += 1) {
                    var prev_parts: [32]DerNode = undefined;
                    const pp_n = derChildren(attr_list[b].content, &prev_parts);
                    if (pp_n >= 1 and prev_parts[0].tag == 0x06 and eq(prev_parts[0].content, attr_parts[0].content)) {
                        one_err = "duplicate signed attribute";
                    }
                }
                var values: [32]DerNode = undefined;
                const v_n = derChildren(attr_parts[1].content, &values);
                if (v_n != 1) {
                    one_err = "signed attribute must have one value";
                    continue;
                }
                if (oidEq(attr_parts[0].content, oid_message_digest)) {
                    seen_md += 1;
                    const md = values[0].content;
                    digest_match = md.len == doc_digest_len and eq(md, doc_digest[0..doc_digest_len]);
                } else if (oidEq(attr_parts[0].content, oid_content_type)) {
                    seen_ct += 1;
                    const want_data = !result.timestamp_token;
                    if (values[0].tag != 0x06 or (want_data and !oidEq(values[0].content, oid_data))) one_err = "contentType is not data";
                } else if (oidEq(attr_parts[0].content, oid_signing_time)) {
                    signing_time = parseAsn1Time(values[0].tag, values[0].content);
                } else if (oidEq(attr_parts[0].content, oid_signing_cert_v2)) {
                    var ess_parts: [32]DerNode = undefined;
                    const ess_n = derChildren(values[0].content, &ess_parts);
                    var eidx: usize = 0;
                    if (ess_n >= 1 and ess_parts[0].tag == 0x30) {
                        var alg_parts2: [32]DerNode = undefined;
                        const an2 = derChildren(ess_parts[0].content, &alg_parts2);
                        if (an2 >= 1 and alg_parts2[0].tag == 0x06) ess_alg = digestAlgFromOid(alg_parts2[0].content);
                        eidx = 1;
                    }
                    if (ess_n > eidx and ess_parts[eidx].tag == 0x04) ess_hash = ess_parts[eidx].content;
                }
            }
            if (seen_md != 1) one_err = "missing messageDigest attribute";
            if (seen_ct != 1) one_err = "missing contentType attribute";
            _ = if_buf_append_char(&set_buf, 0x31);
            _ = bufStr(&set_buf, attrs.full[1..]);
            signed_bytes = if (set_buf.data) |d| d[0..set_buf.len] else "";
            attrs_digest_len = hashAny(digest_alg, signed_bytes, &attrs_digest);
        } else {
            if (result.pades) one_err = "PAdES requires signed attributes";
            digest_match = true;
            _ = c.memcpy(&attrs_digest, &doc_digest, doc_digest_len);
            attrs_digest_len = doc_digest_len;
            if (sha1_sub) {
                signed_bytes = encap_content;
            } else {
                _ = if_buf_append(&range_buf, doc.data + @as(usize, @intCast(ranges[0])), @intCast(ranges[1]));
                _ = if_buf_append(&range_buf, doc.data + @as(usize, @intCast(ranges[2])), @intCast(ranges[3]));
                signed_bytes = if (range_buf.data) |d| d[0..range_buf.len] else "";
            }
        }
        var signer_index: ?usize = null;
        ci = 0;
        while (ci < info_count) : (ci += 1) {
            const info = &infos[ci];
            if (sid_ski.len > 0 and info.ski.len > 0 and eq(info.ski, sid_ski)) signer_index = ci;
            if (sid_issuer.len > 0 and eq(info.issuer_der, sid_issuer) and eq(info.serial, sid_serial)) signer_index = ci;
        }
        if (signer_index == null and (sid_issuer.len > 0 or sid_ski.len > 0)) {
            all_valid = false;
            all_digest = false;
            if (result.err.len == 0) result.err = "signer certificate not found";
            continue;
        }
        var signature_valid = false;
        if (signer_index) |si_idx| {
            const info = &infos[si_idx];
            signature_valid = one_err.len == 0 and verifyWithCertKey(info, sig_alg_oid, sig_alg_params, digest_alg, attrs_digest[0..attrs_digest_len], signature, signed_bytes);
        } else {
            ci = 0;
            while (ci < info_count) : (ci += 1) {
                const info = &infos[ci];
                if (verifyWithCertKey(info, sig_alg_oid, sig_alg_params, digest_alg, attrs_digest[0..attrs_digest_len], signature, signed_bytes)) {
                    signer_index = ci;
                    signature_valid = one_err.len == 0;
                    break;
                }
            }
        }
        const start_index = signer_index orelse {
            all_valid = false;
            all_digest = false;
            if (result.err.len == 0) result.err = "signature does not verify";
            continue;
        };
        const signer_info = &infos[start_index];
        if (result.pades) {
            if (ess_hash.len == 0 or ess_alg < 0) {
                one_err = "PAdES missing signing-certificate-v2";
                signature_valid = false;
            } else {
                var cert_hash: [64]u8 = undefined;
                const cert_hash_len = hashAny(ess_alg, signer_info.der, &cert_hash);
                if (signer_idx == 0) result.ess_cert_match = ess_hash.len == cert_hash_len and eq(ess_hash, cert_hash[0..cert_hash_len]);
                if (!(ess_hash.len == cert_hash_len and eq(ess_hash, cert_hash[0..cert_hash_len]))) {
                    one_err = "signing-certificate-v2 hash mismatch";
                    signature_valid = false;
                }
            }
            if (signing_time == 0) {
                one_err = "PAdES missing signing-time";
                signature_valid = false;
            }
        }
        if (!digest_match) {
            if (one_err.len == 0) one_err = "document digest does not match";
            signature_valid = false;
        }
        if (!signature_valid and one_err.len == 0) one_err = "signature does not verify";
        var chain_pem: abi.Buf = undefined;
        if_buf_init(&chain_pem);
        var chain_length: usize = 0;
        var chain_cns: [10][]const u8 = @splat("");
        var visited: [32]bool = @splat(false);
        var current: usize = start_index;
        var chain_ok = true;
        var chain_complete = false;
        var below_ca: i64 = 0;
        while (true) {
            if (visited[current] or chain_length >= 10) {
                chain_ok = false;
                break;
            }
            visited[current] = true;
            const info = &infos[current];
            chain_cns[chain_length] = info.subject_cn;
            chain_length += 1;
            appendPemCert(&chain_pem, info.der);
            if (!certValidAt(info, signing_time)) chain_ok = false;
            if (eq(info.issuer_der, info.subject_der)) {
                if (!verifyCertSignature(info, info)) chain_ok = false;
                chain_complete = true;
                break;
            }
            var issuer_index: ?usize = null;
            ci = 0;
            while (ci < info_count) : (ci += 1) {
                if (ci != current and eq(infos[ci].subject_der, info.issuer_der)) {
                    issuer_index = ci;
                    break;
                }
            }
            const next = issuer_index orelse break;
            const issuer = &infos[next];
            if (!verifyCertSignature(info, issuer)) chain_ok = false;
            if (issuer.is_ca == 0) chain_ok = false;
            if (issuer.path_len >= 0 and below_ca > issuer.path_len) chain_ok = false;
            if (info.is_ca == 1) below_ca += 1;
            current = next;
        }
        if (signer_idx < 8) {
            result.signer_names[signer_idx] = signer_info.subject_cn;
            result.signer_valid_flags[signer_idx] = signature_valid;
            result.signer_chain_pems[signer_idx] = chain_pem;
            result.signer_chain_init[signer_idx] = true;
        } else {
            if_buf_free(&chain_pem);
        }
        if (signature_valid) result.signers_valid += 1;
        if (!signature_valid) all_valid = false;
        if (!digest_match) all_digest = false;
        if (one_err.len > 0 and result.err.len == 0) result.err = one_err;
        if (signer_idx == 0) {
            result.signer_cn = signer_info.subject_cn;
            result.issuer_cn = signer_info.issuer_cn;
            result.signer_serial = signer_info.serial;
            result.not_before = signer_info.not_before;
            result.not_after = signer_info.not_after;
            result.self_signed = eq(signer_info.issuer_der, signer_info.subject_der);
            result.signing_time = signing_time;
            result.cert_valid_at_signing_time = certValidAt(signer_info, signing_time);
            result.chain_length = chain_length;
            result.chain_cns = chain_cns;
            result.chain_complete = chain_complete;
            result.chain_valid = chain_ok and chain_complete;
            if (result.signer_chain_init[0]) {
                if_buf_init(&result.chain_pem);
                result.chain_pem_init = true;
                const pem_s: []const u8 = if (result.signer_chain_pems[0].data) |d| d[0..result.signer_chain_pems[0].len] else "";
                _ = bufStr(&result.chain_pem, pem_s);
            }
        }
    }
    result.all_signers_valid = all_valid and result.signers_valid == si_n;
    result.signature_valid = result.all_signers_valid;
    result.digest_match = all_digest;
    if (result.gap_exact == 0) {
        result.signature_valid = false;
        result.all_signers_valid = false;
        if (result.err.len == 0) result.err = "ByteRange gap does not match Contents";
    }
    if (result.timestamp_token) {
        result.signature_valid = false;
        if (result.err.len == 0) result.err = "timestamp token not verified";
    }
}

fn sigDictString(doc: *Pdf, dict: []const u8, key: []const u8, out: *abi.Buf) void {
    if (dictValueSpan(dict, key)) |v| {
        var raw: abi.Buf = undefined;
        if_buf_init(&raw);
        defer if_buf_free(&raw);
        if (stringValue(doc, v, &raw)) {
            const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
            _ = pdfDocStringToUtf8(raw_s, out);
        }
    }
}
export fn if_pdf_signatures_json(doc_in: ?*Pdf, out_json: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    var referenced: [64]c_int = undefined;
    var referenced_count: usize = 0;
    var scan: usize = 0;
    while (scan < doc.obj_len) : (scan += 1) {
        const sobj = &doc.objs.?[scan];
        if (pdfFind(doc, sobj.num) != sobj) continue;
        const sdict = dictOf(doc, sobj.body);
        if (!eq(nameOf(resolve(doc, dictValueSpan(sdict, "FT") orelse "")), "Sig")) continue;
        if (dictValueSpan(sdict, "V")) |vv| {
            if (refOf(vv)) |num| {
                if (referenced_count < 64) {
                    referenced[referenced_count] = num;
                    referenced_count += 1;
                }
            }
        }
    }
    var first = true;
    var i: usize = 0;
    while (i < doc.obj_len) : (i += 1) {
        const obj = &doc.objs.?[i];
        if (pdfFind(doc, obj.num) != obj) continue;
        const dict = dictOf(doc, obj.body);
        const type_name = nameOf(resolve(doc, dictValueSpan(dict, "Type") orelse ""));
        if (eq(type_name, "Sig")) {
            var r: usize = 0;
            var is_referenced = false;
            while (r < referenced_count) : (r += 1) {
                if (referenced[r] == obj.num) is_referenced = true;
            }
            if (is_referenced) continue;
        }
        const ft_name = nameOf(resolve(doc, dictValueSpan(dict, "FT") orelse ""));
        var sig_dict: []const u8 = "";
        var field_name: abi.Buf = undefined;
        if_buf_init(&field_name);
        defer if_buf_free(&field_name);
        if (eq(type_name, "Sig")) {
            sig_dict = dict;
        } else if (eq(ft_name, "Sig")) {
            fieldFullName(doc, obj, &field_name);
            if (dictValueSpan(dict, "V")) |vv| sig_dict = dictOf(doc, vv);
            if (sig_dict.len == 0) continue;
        } else continue;
        var ranges: [4]i64 = .{ 0, 0, 0, 0 };
        var range_count: usize = 0;
        if (dictValueSpan(sig_dict, "ByteRange")) |brv| {
            var nums: [4]f64 = .{ 0, 0, 0, 0 };
            range_count = arrayNumbers(doc, brv, &nums, 4);
            var r: usize = 0;
            while (r < 4) : (r += 1) ranges[r] = sigRangeValue(nums[r], doc.len);
        }
        var contents: abi.Buf = undefined;
        if_buf_init(&contents);
        defer if_buf_free(&contents);
        var has_contents = false;
        if (dictValueSpan(sig_dict, "Contents")) |cv| {
            has_contents = stringValue(doc, cv, &contents);
        }
        while (contents.len > 0 and contents.data.?[contents.len - 1] == 0) contents.len -= 1;
        const sub_filter = nameOf(resolve(doc, dictValueSpan(sig_dict, "SubFilter") orelse ""));
        var reason: abi.Buf = undefined;
        if_buf_init(&reason);
        defer if_buf_free(&reason);
        sigDictString(doc, sig_dict, "Reason", &reason);
        var location: abi.Buf = undefined;
        if_buf_init(&location);
        defer if_buf_free(&location);
        sigDictString(doc, sig_dict, "Location", &location);
        var signer_name: abi.Buf = undefined;
        if_buf_init(&signer_name);
        defer if_buf_free(&signer_name);
        sigDictString(doc, sig_dict, "Name", &signer_name);
        var date: abi.Buf = undefined;
        if_buf_init(&date);
        defer if_buf_free(&date);
        sigDictString(doc, sig_dict, "M", &date);
        var verify = SigVerify{};
        if (range_count == 4 and has_contents and contents.len > 0) {
            const cms: []const u8 = if (contents.data) |d| d[0..contents.len] else "";
            verifyPkcs7(doc, &ranges, cms, sub_filter, sig_dict, &verify);
        } else {
            verify.err = "missing ByteRange or Contents";
        }
        const covers = range_count == 4 and ranges[0] == 0 and ranges[2] + ranges[3] == @as(i64, @intCast(doc.len));
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc == abi.OK) rc = if_buf_append_str(out, "{\"field\":");
        const field_s: []const u8 = if (field_name.data) |d| d[0..field_name.len] else "";
        if (rc == abi.OK) rc = escJson(out, field_s);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"subFilter\":");
        if (rc == abi.OK) rc = escJson(out, sub_filter);
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"byteRange\":[%lld,%lld,%lld,%lld],\"digestAlgorithm\":", @as(c_longlong, ranges[0]), @as(c_longlong, ranges[1]), @as(c_longlong, ranges[2]), @as(c_longlong, ranges[3]));
        if (rc == abi.OK) rc = escJson(out, digestName(verify.digest_alg));
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"digestMatch\":%s,\"signatureValid\":%s,\"coversWholeFile\":%s,\"signer\":", if (verify.digest_match) @as([*:0]const u8, "true") else "false", if (verify.signature_valid) @as([*:0]const u8, "true") else "false", if (covers) @as([*:0]const u8, "true") else "false");
        if (rc == abi.OK) rc = escJson(out, verify.signer_cn);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"certNotBefore\":");
        if (rc == abi.OK) rc = escJson(out, verify.not_before);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"certNotAfter\":");
        if (rc == abi.OK) rc = escJson(out, verify.not_after);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"reason\":");
        const reason_s: []const u8 = if (reason.data) |d| d[0..reason.len] else "";
        if (rc == abi.OK) rc = escJson(out, reason_s);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"location\":");
        const location_s: []const u8 = if (location.data) |d| d[0..location.len] else "";
        if (rc == abi.OK) rc = escJson(out, location_s);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"name\":");
        const name_s: []const u8 = if (signer_name.data) |d| d[0..signer_name.len] else "";
        if (rc == abi.OK) rc = escJson(out, name_s);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"date\":");
        const date_s: []const u8 = if (date.data) |d| d[0..date.len] else "";
        if (rc == abi.OK) rc = escJson(out, date_s);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"issuer\":");
        if (rc == abi.OK) rc = escJson(out, verify.issuer_cn);
        if (rc == abi.OK) rc = if_buf_append_str(out, ",\"signerSerial\":\"");
        if (rc == abi.OK) {
            const hexd = "0123456789abcdef";
            for (verify.signer_serial) |byte| {
                var pair: [2]u8 = .{ hexd[byte >> 4], hexd[byte & 15] };
                rc = if_buf_append(out, &pair, 2);
                if (rc != abi.OK) break;
            }
        }
        if (rc == abi.OK) rc = if_buf_appendf(out, "\",\"signingTime\":%lld,\"certValidAtSigningTime\":%s,\"chainLength\":%zu,\"chainValid\":%s,\"chainComplete\":%s,\"selfSigned\":%s,\"signerCount\":%zu,\"signersValid\":%zu,\"allSignersValid\":%s,\"pades\":%s,\"essCertMatch\":%s,\"docMdpP\":%lld,\"certification\":%s,\"gapExact\":%lld,\"contentsPaddingOk\":%s,\"timestampToken\":%s,\"unsignedGapBytes\":%lld,\"chain\":[", @as(c_longlong, verify.signing_time), if (verify.cert_valid_at_signing_time) @as([*:0]const u8, "true") else "false", verify.chain_length, if (verify.chain_valid) @as([*:0]const u8, "true") else "false", if (verify.chain_complete) @as([*:0]const u8, "true") else "false", if (verify.self_signed) @as([*:0]const u8, "true") else "false", verify.signer_count, verify.signers_valid, if (verify.all_signers_valid) @as([*:0]const u8, "true") else "false", if (verify.pades) @as([*:0]const u8, "true") else "false", if (verify.ess_cert_match) @as([*:0]const u8, "true") else "false", @as(c_longlong, verify.doc_mdp_p), if (verify.certification) @as([*:0]const u8, "true") else "false", @as(c_longlong, verify.gap_exact), if (verify.contents_padding_ok) @as([*:0]const u8, "true") else "false", if (verify.timestamp_token) @as([*:0]const u8, "true") else "false", @as(c_longlong, verify.unsigned_gap));
        if (rc == abi.OK) {
            var cn_i: usize = 0;
            while (cn_i < verify.chain_length) : (cn_i += 1) {
                if (cn_i > 0) rc = if_buf_append_char(out, ',');
                if (rc == abi.OK) rc = escJson(out, verify.chain_cns[cn_i]);
                if (rc != abi.OK) break;
            }
        }
        if (rc == abi.OK) rc = if_buf_append_str(out, "],\"signers\":[");
        if (rc == abi.OK) {
            var s_i: usize = 0;
            const s_n = @min(verify.signer_count, 8);
            while (s_i < s_n) : (s_i += 1) {
                if (s_i > 0) rc = if_buf_append_char(out, ',');
                if (rc == abi.OK) rc = if_buf_append_str(out, "{\"signer\":");
                if (rc == abi.OK) rc = escJson(out, verify.signer_names[s_i]);
                if (rc == abi.OK) rc = if_buf_appendf(out, ",\"signatureValid\":%s}", if (verify.signer_valid_flags[s_i]) @as([*:0]const u8, "true") else "false");
                if (rc != abi.OK) break;
            }
        }
        if (rc == abi.OK) rc = if_buf_append_str(out, "],\"error\":");
        if (rc == abi.OK) rc = escJson(out, verify.err);
        if (rc == abi.OK) rc = if_buf_append_char(out, '}');
        verify.deinit();
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ']');
}

export fn if_pdf_signatures_verify_trust(doc_in: ?*Pdf, anchors_pem: ?[*]const u8, anchors_len: usize, now_unix: i64, out_json: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    if (anchors_pem == null or anchors_len == 0 or anchors_len > 4194304) {
        abi.setErr(err, errcap, "no trust anchors");
        return abi.ERR_INVALID;
    }
    if (now_unix <= 0) {
        abi.setErr(err, errcap, "trust verification time required");
        return abi.ERR_INVALID;
    }
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    var referenced: [64]c_int = undefined;
    var referenced_count: usize = 0;
    var scan: usize = 0;
    while (scan < doc.obj_len) : (scan += 1) {
        const sobj = &doc.objs.?[scan];
        if (pdfFind(doc, sobj.num) != sobj) continue;
        const sdict = dictOf(doc, sobj.body);
        if (!eq(nameOf(resolve(doc, dictValueSpan(sdict, "FT") orelse "")), "Sig")) continue;
        if (dictValueSpan(sdict, "V")) |vv| {
            if (refOf(vv)) |num| {
                if (referenced_count < 64) {
                    referenced[referenced_count] = num;
                    referenced_count += 1;
                }
            }
        }
    }
    var first = true;
    var i: usize = 0;
    while (i < doc.obj_len) : (i += 1) {
        const obj = &doc.objs.?[i];
        if (pdfFind(doc, obj.num) != obj) continue;
        const dict = dictOf(doc, obj.body);
        const type_name = nameOf(resolve(doc, dictValueSpan(dict, "Type") orelse ""));
        const ft_name = nameOf(resolve(doc, dictValueSpan(dict, "FT") orelse ""));
        if (eq(type_name, "Sig")) {
            var r: usize = 0;
            var is_referenced = false;
            while (r < referenced_count) : (r += 1) {
                if (referenced[r] == obj.num) is_referenced = true;
            }
            if (is_referenced) continue;
        }
        var sig_dict: []const u8 = "";
        var field_name: abi.Buf = undefined;
        if_buf_init(&field_name);
        defer if_buf_free(&field_name);
        if (eq(ft_name, "Sig")) {
            fieldFullName(doc, obj, &field_name);
            if (dictValueSpan(dict, "V")) |vv| sig_dict = dictOf(doc, vv);
            if (sig_dict.len == 0) continue;
        } else if (eq(type_name, "Sig")) {
            sig_dict = dict;
        } else continue;
        var ranges: [4]i64 = .{ 0, 0, 0, 0 };
        var range_count: usize = 0;
        if (dictValueSpan(sig_dict, "ByteRange")) |brv| {
            var nums: [4]f64 = .{ 0, 0, 0, 0 };
            range_count = arrayNumbers(doc, brv, &nums, 4);
            var r: usize = 0;
            while (r < 4) : (r += 1) ranges[r] = sigRangeValue(nums[r], doc.len);
        }
        var contents: abi.Buf = undefined;
        if_buf_init(&contents);
        defer if_buf_free(&contents);
        var has_contents = false;
        if (dictValueSpan(sig_dict, "Contents")) |cv| has_contents = stringValue(doc, cv, &contents);
        while (contents.len > 0 and contents.data.?[contents.len - 1] == 0) contents.len -= 1;
        var verify = SigVerify{};
        defer verify.deinit();
        const sub_filter = nameOf(resolve(doc, dictValueSpan(sig_dict, "SubFilter") orelse ""));
        if (range_count == 4 and has_contents and contents.len > 0) {
            const cms: []const u8 = if (contents.data) |d| d[0..contents.len] else "";
            verifyPkcs7(doc, &ranges, cms, sub_filter, sig_dict, &verify);
        } else {
            verify.err = "missing ByteRange or Contents";
        }
        var trust_err: [256]u8 = @splat(0);
        var trusted = false;
        if (verify.signature_valid and verify.digest_match and verify.signer_count > 0 and verify.signer_count <= 8) {
            const when = now_unix;
            trusted = true;
            var chain_i: usize = 0;
            while (chain_i < verify.signer_count) : (chain_i += 1) {
                if (!verify.signer_chain_init[chain_i] or verify.signer_chain_pems[chain_i].len == 0) {
                    trusted = false;
                    break;
                }
                const vrc = if_x509_verify_pem(verify.signer_chain_pems[chain_i].data, verify.signer_chain_pems[chain_i].len, anchors_pem, anchors_len, null, when, &trust_err, trust_err.len);
                if (vrc != abi.OK) {
                    trusted = false;
                    break;
                }
            }
        }
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc == abi.OK) rc = if_buf_append_str(out, "{\"field\":");
        const field_s: []const u8 = if (field_name.data) |d| d[0..field_name.len] else "";
        if (rc == abi.OK) rc = escJson(out, field_s);
        if (rc == abi.OK) rc = if_buf_appendf(out, ",\"trusted\":%s,\"signatureValid\":%s,\"digestMatch\":%s,\"chainValid\":%s,\"chainLength\":%zu,\"signerCount\":%zu,\"signersValid\":%zu,\"error\":", if (trusted) @as([*:0]const u8, "true") else "false", if (verify.signature_valid) @as([*:0]const u8, "true") else "false", if (verify.digest_match) @as([*:0]const u8, "true") else "false", if (verify.chain_valid) @as([*:0]const u8, "true") else "false", verify.chain_length, verify.signer_count, verify.signers_valid);
        const trust_err_s = abi.sliceZ(@ptrCast(&trust_err));
        if (rc == abi.OK) rc = escJson(out, if (verify.err.len > 0) verify.err else trust_err_s);
        if (rc == abi.OK) rc = if_buf_append_char(out, '}');
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ']');
}
fn derEncodeLen(out: *abi.Buf, len: usize) c_int {
    if (len < 128) return if_buf_append_char(out, @truncate(len));
    var tmp: [4]u8 = undefined;
    var n: usize = 0;
    var v = len;
    while (v > 0) {
        tmp[3 - n] = @truncate(v);
        v >>= 8;
        n += 1;
    }
    const rc = if_buf_append_char(out, @truncate(0x80 | n));
    if (rc != abi.OK) return rc;
    return bufStr(out, tmp[4 - n .. 4]);
}
fn derEncodeTlv(out: *abi.Buf, tag: u8, content: []const u8) c_int {
    var rc = if_buf_append_char(out, tag);
    if (rc != abi.OK) return rc;
    rc = derEncodeLen(out, content.len);
    if (rc != abi.OK) return rc;
    return bufStr(out, content);
}
fn derEncodeOid(out: *abi.Buf, oid: []const u8) c_int {
    return derEncodeTlv(out, 0x06, oid);
}
fn derEncodeNull(out: *abi.Buf) c_int {
    return bufStr(out, "\x05\x00");
}
fn derEncodeInt(out: *abi.Buf, value: i64) c_int {
    var tmp: [8]u8 = undefined;
    var n: usize = 0;
    var v: u64 = @bitCast(value);
    if (value == 0) {
        tmp[7] = 0;
        n = 1;
    } else {
        while (v > 0) {
            tmp[7 - n] = @truncate(v);
            v >>= 8;
            n += 1;
        }
        if (tmp[8 - n] & 0x80 != 0) {
            n += 1;
            tmp[8 - n] = 0;
        }
    }
    return derEncodeTlv(out, 0x02, tmp[8 - n .. 8]);
}
fn derEncodeOctetString(out: *abi.Buf, data: []const u8) c_int {
    return derEncodeTlv(out, 0x04, data);
}
fn derEncodeUtcTime(out: *abi.Buf, pdf_date: []const u8) c_int {
    var digits: [14]u8 = undefined;
    var n: usize = 0;
    for (pdf_date) |ch| {
        if (ch >= '0' and ch <= '9' and n < 14) {
            digits[n] = ch;
            n += 1;
        }
    }
    if (n < 14) return derEncodeTlv(out, 0x17, "700101000000Z");
    var text: [13]u8 = undefined;
    _ = c.memcpy(&text, digits[2..14].ptr, 12);
    text[12] = 'Z';
    return derEncodeTlv(out, 0x17, &text);
}
fn derWrap(out: *abi.Buf, tag: u8, content: *abi.Buf) c_int {
    const s: []const u8 = if (content.data) |d| d[0..content.len] else "";
    return derEncodeTlv(out, tag, s);
}
const PrivateKey = struct {
    alg: u8 = 0,
    rsa_n: []const u8 = "",
    rsa_d: []const u8 = "",
    ec_curve: u8 = 0,
    ec_priv: []const u8 = "",
};
fn parsePrivateKey(der: []const u8, cert: *const CertInfo, key: *PrivateKey) bool {
    var pos: usize = 0;
    const seq = derRead(der, &pos) orelse return false;
    if (seq.tag != 0x30) return false;
    var parts: [32]DerNode = undefined;
    const n = derChildren(seq.content, &parts);
    if (n < 3) return false;
    if (parts[1].tag == 0x30 and parts[2].tag == 0x04) {
        var alg_parts: [32]DerNode = undefined;
        const an = derChildren(parts[1].content, &alg_parts);
        if (an < 1 or alg_parts[0].tag != 0x06) return false;
        if (oidEq(alg_parts[0].content, oid_rsa_encryption)) {
            return parseRsaPrivate(parts[2].content, key);
        }
        if (oidEq(alg_parts[0].content, oid_ec_public_key)) {
            key.alg = 2;
            if (an >= 2 and alg_parts[1].tag == 0x06) {
                if (oidEq(alg_parts[1].content, oid_p256)) key.ec_curve = crypto.CURVE_P256;
                if (oidEq(alg_parts[1].content, oid_p384)) key.ec_curve = crypto.CURVE_P384;
                if (oidEq(alg_parts[1].content, oid_p521)) key.ec_curve = crypto.CURVE_P521;
            } else {
                key.ec_curve = cert.ec_curve;
            }
            return parseEcPrivate(parts[2].content, key);
        }
        return false;
    }
    if (cert.key_alg == 1) return parseRsaPrivate(der, key);
    if (cert.key_alg == 2) {
        key.alg = 2;
        key.ec_curve = cert.ec_curve;
        return parseEcPrivate(der, key);
    }
    return false;
}
fn parseRsaPrivate(der: []const u8, key: *PrivateKey) bool {
    var pos: usize = 0;
    const seq = derRead(der, &pos) orelse return false;
    var parts: [32]DerNode = undefined;
    const n = derChildren(seq.content, &parts);
    if (n < 4) return false;
    key.alg = 1;
    key.rsa_n = parts[1].content;
    key.rsa_d = parts[3].content;
    while (key.rsa_n.len > 1 and key.rsa_n[0] == 0) key.rsa_n = key.rsa_n[1..];
    while (key.rsa_d.len > 1 and key.rsa_d[0] == 0) key.rsa_d = key.rsa_d[1..];
    return true;
}
fn parseEcPrivate(der: []const u8, key: *PrivateKey) bool {
    var pos: usize = 0;
    const seq = derRead(der, &pos) orelse return false;
    var parts: [32]DerNode = undefined;
    const n = derChildren(seq.content, &parts);
    if (n < 2 or parts[1].tag != 0x04) return false;
    key.ec_priv = parts[1].content;
    var i: usize = 2;
    while (i < n) : (i += 1) {
        if (parts[i].tag == 0xA0) {
            var inner_pos: usize = 0;
            if (derRead(parts[i].content, &inner_pos)) |oid_node| {
                if (oid_node.tag == 0x06) {
                    if (oidEq(oid_node.content, oid_p256)) key.ec_curve = crypto.CURVE_P256;
                    if (oidEq(oid_node.content, oid_p384)) key.ec_curve = crypto.CURVE_P384;
                    if (oidEq(oid_node.content, oid_p521)) key.ec_curve = crypto.CURVE_P521;
                }
            }
        }
    }
    return true;
}
fn rsaSignSha256(key: *const PrivateKey, digest: *const [32]u8, out: *abi.Buf) c_int {
    const prefix = "\x30\x31\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x01\x05\x00\x04\x20";
    const n_len = key.rsa_n.len;
    if (n_len < prefix.len + 32 + 11 or n_len > 1024) return abi.ERR_INVALID;
    var em: [1024]u8 = undefined;
    em[0] = 0;
    em[1] = 1;
    const ps_len = n_len - prefix.len - 32 - 3;
    var i: usize = 0;
    while (i < ps_len) : (i += 1) em[2 + i] = 0xFF;
    em[2 + ps_len] = 0;
    _ = c.memcpy(em[3 + ps_len ..].ptr, prefix.ptr, prefix.len);
    _ = c.memcpy(em[3 + ps_len + prefix.len ..].ptr, digest, 32);
    const n_big = crypto.Big.fromBytes(key.rsa_n.ptr, n_len) orelse return abi.ERR_INVALID;
    const d_big = crypto.Big.fromBytes(key.rsa_d.ptr, key.rsa_d.len) orelse return abi.ERR_INVALID;
    const m_big = crypto.Big.fromBytes(&em, n_len) orelse return abi.ERR_INVALID;
    const ctx = crypto.MontCtx.init(n_big) orelse return abi.ERR_INVALID;
    const s_big = ctx.powPlain(&m_big, &d_big);
    var sig: [1024]u8 = undefined;
    if (!s_big.toBytes(&sig, n_len)) return abi.ERR_INVALID;
    return bufStr(out, sig[0..n_len]);
}
fn buildCmsSignedData(cert_der: []const u8, cert: *const CertInfo, key: *const PrivateKey, doc_digest: *const [32]u8, pdf_date: []const u8, out: *abi.Buf) c_int {
    var attr_ct: abi.Buf = undefined;
    if_buf_init(&attr_ct);
    defer if_buf_free(&attr_ct);
    var rc = derEncodeOid(&attr_ct, oid_content_type);
    if (rc != abi.OK) return rc;
    var ct_values: abi.Buf = undefined;
    if_buf_init(&ct_values);
    defer if_buf_free(&ct_values);
    rc = derEncodeOid(&ct_values, oid_data);
    if (rc != abi.OK) return rc;
    rc = derWrap(&attr_ct, 0x31, &ct_values);
    if (rc != abi.OK) return rc;
    var attr_ct_full: abi.Buf = undefined;
    if_buf_init(&attr_ct_full);
    defer if_buf_free(&attr_ct_full);
    rc = derWrap(&attr_ct_full, 0x30, &attr_ct);
    if (rc != abi.OK) return rc;
    var attr_time: abi.Buf = undefined;
    if_buf_init(&attr_time);
    defer if_buf_free(&attr_time);
    rc = derEncodeOid(&attr_time, oid_signing_time);
    if (rc != abi.OK) return rc;
    var time_values: abi.Buf = undefined;
    if_buf_init(&time_values);
    defer if_buf_free(&time_values);
    rc = derEncodeUtcTime(&time_values, pdf_date);
    if (rc != abi.OK) return rc;
    rc = derWrap(&attr_time, 0x31, &time_values);
    if (rc != abi.OK) return rc;
    var attr_time_full: abi.Buf = undefined;
    if_buf_init(&attr_time_full);
    defer if_buf_free(&attr_time_full);
    rc = derWrap(&attr_time_full, 0x30, &attr_time);
    if (rc != abi.OK) return rc;
    var attr_md: abi.Buf = undefined;
    if_buf_init(&attr_md);
    defer if_buf_free(&attr_md);
    rc = derEncodeOid(&attr_md, oid_message_digest);
    if (rc != abi.OK) return rc;
    var md_values: abi.Buf = undefined;
    if_buf_init(&md_values);
    defer if_buf_free(&md_values);
    rc = derEncodeOctetString(&md_values, doc_digest);
    if (rc != abi.OK) return rc;
    rc = derWrap(&attr_md, 0x31, &md_values);
    if (rc != abi.OK) return rc;
    var attr_md_full: abi.Buf = undefined;
    if_buf_init(&attr_md_full);
    defer if_buf_free(&attr_md_full);
    rc = derWrap(&attr_md_full, 0x30, &attr_md);
    if (rc != abi.OK) return rc;
    const ct_s: []const u8 = if (attr_ct_full.data) |d| d[0..attr_ct_full.len] else "";
    const time_s: []const u8 = if (attr_time_full.data) |d| d[0..attr_time_full.len] else "";
    const md_s: []const u8 = if (attr_md_full.data) |d| d[0..attr_md_full.len] else "";
    var ordered: [3][]const u8 = .{ ct_s, time_s, md_s };
    var a: usize = 0;
    while (a < 3) : (a += 1) {
        var b: usize = a + 1;
        while (b < 3) : (b += 1) {
            const min_len = @min(ordered[a].len, ordered[b].len);
            var cmp: i32 = 0;
            var k: usize = 0;
            while (k < min_len) : (k += 1) {
                if (ordered[a][k] != ordered[b][k]) {
                    cmp = if (ordered[a][k] < ordered[b][k]) -1 else 1;
                    break;
                }
            }
            if (cmp == 0 and ordered[a].len != ordered[b].len) cmp = if (ordered[a].len < ordered[b].len) -1 else 1;
            if (cmp > 0) {
                const tmp = ordered[a];
                ordered[a] = ordered[b];
                ordered[b] = tmp;
            }
        }
    }
    var attrs_content: abi.Buf = undefined;
    if_buf_init(&attrs_content);
    defer if_buf_free(&attrs_content);
    for (ordered) |attr| {
        rc = bufStr(&attrs_content, attr);
        if (rc != abi.OK) return rc;
    }
    var attrs_set: abi.Buf = undefined;
    if_buf_init(&attrs_set);
    defer if_buf_free(&attrs_set);
    rc = derWrap(&attrs_set, 0x31, &attrs_content);
    if (rc != abi.OK) return rc;
    const attrs_set_s: []const u8 = if (attrs_set.data) |d| d[0..attrs_set.len] else "";
    var attrs_digest: [32]u8 = undefined;
    crypto.hashOnce(crypto.HASH_SHA256, attrs_set_s.ptr, attrs_set_s.len, &attrs_digest);
    var signature: abi.Buf = undefined;
    if_buf_init(&signature);
    defer if_buf_free(&signature);
    if (key.alg == 1) {
        rc = rsaSignSha256(key, &attrs_digest, &signature);
        if (rc != abi.OK) return rc;
    } else if (key.alg == 2) {
        var sig_buf: [256]u8 = undefined;
        var sig_len: usize = 0;
        if (!crypto.ecdsaSignDer(key.ec_curve, key.ec_priv.ptr, key.ec_priv.len, &attrs_digest, 32, &sig_buf, sig_buf.len, &sig_len)) return abi.ERR_INVALID;
        rc = bufStr(&signature, sig_buf[0..sig_len]);
        if (rc != abi.OK) return rc;
    } else return abi.ERR_UNSUPPORTED;
    var signer: abi.Buf = undefined;
    if_buf_init(&signer);
    defer if_buf_free(&signer);
    rc = derEncodeInt(&signer, 1);
    if (rc != abi.OK) return rc;
    var issuer_serial: abi.Buf = undefined;
    if_buf_init(&issuer_serial);
    defer if_buf_free(&issuer_serial);
    rc = bufStr(&issuer_serial, cert.issuer_der);
    if (rc != abi.OK) return rc;
    rc = derEncodeTlv(&issuer_serial, 0x02, cert.serial);
    if (rc != abi.OK) return rc;
    rc = derWrap(&signer, 0x30, &issuer_serial);
    if (rc != abi.OK) return rc;
    var digest_alg: abi.Buf = undefined;
    if_buf_init(&digest_alg);
    defer if_buf_free(&digest_alg);
    rc = derEncodeOid(&digest_alg, oid_sha256);
    if (rc != abi.OK) return rc;
    rc = derEncodeNull(&digest_alg);
    if (rc != abi.OK) return rc;
    rc = derWrap(&signer, 0x30, &digest_alg);
    if (rc != abi.OK) return rc;
    rc = derWrap(&signer, 0xA0, &attrs_content);
    if (rc != abi.OK) return rc;
    var sig_alg: abi.Buf = undefined;
    if_buf_init(&sig_alg);
    defer if_buf_free(&sig_alg);
    if (key.alg == 1) {
        rc = derEncodeOid(&sig_alg, oid_rsa_encryption);
        if (rc != abi.OK) return rc;
        rc = derEncodeNull(&sig_alg);
        if (rc != abi.OK) return rc;
    } else {
        rc = derEncodeOid(&sig_alg, oid_ecdsa_sha256);
        if (rc != abi.OK) return rc;
    }
    rc = derWrap(&signer, 0x30, &sig_alg);
    if (rc != abi.OK) return rc;
    const sig_s: []const u8 = if (signature.data) |d| d[0..signature.len] else "";
    rc = derEncodeOctetString(&signer, sig_s);
    if (rc != abi.OK) return rc;
    var signer_full: abi.Buf = undefined;
    if_buf_init(&signer_full);
    defer if_buf_free(&signer_full);
    rc = derWrap(&signer_full, 0x30, &signer);
    if (rc != abi.OK) return rc;
    var signed_data: abi.Buf = undefined;
    if_buf_init(&signed_data);
    defer if_buf_free(&signed_data);
    rc = derEncodeInt(&signed_data, 1);
    if (rc != abi.OK) return rc;
    var digest_algs: abi.Buf = undefined;
    if_buf_init(&digest_algs);
    defer if_buf_free(&digest_algs);
    rc = derWrap(&digest_algs, 0x30, &digest_alg);
    if (rc != abi.OK) return rc;
    rc = derWrap(&signed_data, 0x31, &digest_algs);
    if (rc != abi.OK) return rc;
    var encap: abi.Buf = undefined;
    if_buf_init(&encap);
    defer if_buf_free(&encap);
    rc = derEncodeOid(&encap, oid_data);
    if (rc != abi.OK) return rc;
    rc = derWrap(&signed_data, 0x30, &encap);
    if (rc != abi.OK) return rc;
    var certs: abi.Buf = undefined;
    if_buf_init(&certs);
    defer if_buf_free(&certs);
    rc = bufStr(&certs, cert_der);
    if (rc != abi.OK) return rc;
    rc = derWrap(&signed_data, 0xA0, &certs);
    if (rc != abi.OK) return rc;
    rc = derWrap(&signed_data, 0x31, &signer_full);
    if (rc != abi.OK) return rc;
    var signed_data_full: abi.Buf = undefined;
    if_buf_init(&signed_data_full);
    defer if_buf_free(&signed_data_full);
    rc = derWrap(&signed_data_full, 0x30, &signed_data);
    if (rc != abi.OK) return rc;
    var content_info: abi.Buf = undefined;
    if_buf_init(&content_info);
    defer if_buf_free(&content_info);
    rc = derEncodeOid(&content_info, oid_signed_data);
    if (rc != abi.OK) return rc;
    rc = derWrap(&content_info, 0xA0, &signed_data_full);
    if (rc != abi.OK) return rc;
    return derWrap(out, 0x30, &content_info);
}
extern "c" fn time(t: ?*i64) i64;
extern "c" fn gmtime_r(timep: *const i64, result: *Tm) ?*Tm;
const Tm = extern struct { tm_sec: c_int, tm_min: c_int, tm_hour: c_int, tm_mday: c_int, tm_mon: c_int, tm_year: c_int, tm_wday: c_int, tm_yday: c_int, tm_isdst: c_int, tm_gmtoff: i64, tm_zone: ?[*:0]const u8 };
fn currentPdfDate(out: *abi.Buf) c_int {
    var now: i64 = 0;
    _ = time(&now);
    var tm: Tm = undefined;
    _ = c.memset(&tm, 0, @sizeOf(Tm));
    if (gmtime_r(&now, &tm) == null) return if_buf_append_str(out, "D:19700101000000Z");
    return if_buf_appendf(out, "D:%04d%02d%02d%02d%02d%02dZ", tm.tm_year + 1900, tm.tm_mon + 1, tm.tm_mday, tm.tm_hour, tm.tm_min, tm.tm_sec);
}
export fn if_pdf_sign(doc_in: ?*Pdf, field_name: ?[*:0]const u8, cert_der: ?[*]const u8, cert_len: usize, key_der: ?[*]const u8, key_len: usize, reason: ?[*:0]const u8, location: ?[*:0]const u8, name: ?[*:0]const u8, date_string: ?[*:0]const u8, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const doc = doc_in orelse return abi.ERR_INVALID;
    if (doc.encrypted) return abi.ERR_UNSUPPORTED;
    if (doc.page_len == 0) return abi.ERR_INVALID;
    const out = out_pdf orelse return abi.ERR_INVALID;
    if (out.len != 0) return abi.ERR_INVALID;
    if (cert_len == 0 or cert_len > 65536 or key_len == 0 or key_len > 65536) return abi.ERR_INVALID;
    if (abi.sliceZ(field_name).len > 1024 or abi.sliceZ(reason).len > 1024 or abi.sliceZ(location).len > 1024 or abi.sliceZ(name).len > 1024) return abi.ERR_INVALID;
    const cert_bytes = (cert_der orelse return abi.ERR_INVALID)[0..cert_len];
    const key_bytes = (key_der orelse return abi.ERR_INVALID)[0..key_len];
    var cert = CertInfo{};
    if (!parseCertificate(cert_bytes, &cert)) return abi.ERR_PARSE;
    var key = PrivateKey{};
    defer _ = c.memset(&key, 0, @sizeOf(PrivateKey));
    if (!parsePrivateKey(key_bytes, &cert, &key)) return abi.ERR_PARSE;
    var existing_sig_field: ?*Obj = null;
    {
        const want_name = if (abi.sliceZ(field_name).len > 0) abi.sliceZ(field_name) else "Signature1";
        var dup_i: usize = 0;
        while (dup_i < doc.obj_len) : (dup_i += 1) {
            const obj = &doc.objs.?[dup_i];
            const obj_dict = dictOf(doc, obj.body);
            if (dictValueSpan(obj_dict, "T") == null and dictValueSpan(obj_dict, "Parent") == null) continue;
            if (inheritedFieldValue(doc, obj, "FT") == null) continue;
            var existing: abi.Buf = undefined;
            if_buf_init(&existing);
            defer if_buf_free(&existing);
            fieldFullName(doc, obj, &existing);
            const existing_s: []const u8 = if (existing.data) |d| d[0..existing.len] else "";
            if (eq(existing_s, want_name)) {
                const ft_value = inheritedFieldValue(doc, obj, "FT") orelse return abi.ERR_INVALID;
                if (!eq(nameOf(resolve(doc, ft_value)), "Sig")) return abi.ERR_INVALID;
                if (dictValueSpan(dictOf(doc, obj.body), "V")) |vv| {
                    if (!eq(trim(resolve(doc, vv)), "null")) return abi.ERR_INVALID;
                }
                if (existing_sig_field != null) return abi.ERR_INVALID;
                existing_sig_field = obj;
            }
        }
    }
    var date_buf: abi.Buf = undefined;
    if_buf_init(&date_buf);
    defer if_buf_free(&date_buf);
    const given_date = abi.sliceZ(date_string);
    if (given_date.len > 0) {
        if (given_date.len < 16 or given_date.len > 32) return abi.ERR_INVALID;
        if (given_date[0] != 'D' or given_date[1] != ':') return abi.ERR_INVALID;
        var di: usize = 2;
        while (di < 16) : (di += 1) {
            if (given_date[di] < '0' or given_date[di] > '9') return abi.ERR_INVALID;
        }
        const month = parseInt(given_date[6..8]);
        const day = parseInt(given_date[8..10]);
        const hour = parseInt(given_date[10..12]);
        const minute = parseInt(given_date[12..14]);
        const second = parseInt(given_date[14..16]);
        if (month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 60) return abi.ERR_INVALID;
    }
    var rc: c_int = abi.OK;
    if (given_date.len > 0) {
        rc = bufStr(&date_buf, given_date);
    } else {
        rc = currentPdfDate(&date_buf);
    }
    if (rc != abi.OK) return rc;
    const pdf_date: []const u8 = if (date_buf.data) |d| d[0..date_buf.len] else "";
    var update = PdfUpdate.init(doc);
    defer update.destroy();
    const sig_obj = update.addNew() orelse return abi.ERR_OOM;
    const sig_num = sig_obj.num;
    rc = if_buf_append_str(&sig_obj.body, "<< /Type /Sig /Filter /Adobe.PPKLite /SubFilter /adbe.pkcs7.detached /ByteRange [0 ********** ********** **********] /Contents <");
    if (rc != abi.OK) return rc;
    var z: usize = 0;
    while (z < 16384) : (z += 1) {
        rc = if_buf_append_char(&sig_obj.body, '0');
        if (rc != abi.OK) return rc;
    }
    rc = if_buf_append_char(&sig_obj.body, '>');
    if (rc != abi.OK) return rc;
    const reason_s = abi.sliceZ(reason);
    if (reason_s.len > 0) {
        rc = if_buf_append_str(&sig_obj.body, " /Reason ");
        if (rc == abi.OK) rc = pdfStringLiteral(&sig_obj.body, reason_s);
        if (rc != abi.OK) return rc;
    }
    const location_s = abi.sliceZ(location);
    if (location_s.len > 0) {
        rc = if_buf_append_str(&sig_obj.body, " /Location ");
        if (rc == abi.OK) rc = pdfStringLiteral(&sig_obj.body, location_s);
        if (rc != abi.OK) return rc;
    }
    const name_s = abi.sliceZ(name);
    if (name_s.len > 0) {
        rc = if_buf_append_str(&sig_obj.body, " /Name ");
        if (rc == abi.OK) rc = pdfStringLiteral(&sig_obj.body, name_s);
        if (rc != abi.OK) return rc;
    }
    rc = if_buf_append_str(&sig_obj.body, " /M ");
    if (rc == abi.OK) rc = pdfStringLiteral(&sig_obj.body, pdf_date);
    if (rc != abi.OK) return rc;
    rc = if_buf_append_str(&sig_obj.body, " >>");
    if (rc != abi.OK) return rc;
    var field_num: c_int = 0;
    var page_num: c_int = 0;
    if (doc.page_len > 0) page_num = doc.pages.?[0];
    if (existing_sig_field) |existing_field| {
        field_num = existing_field.num;
        var v_buf: [32]u8 = undefined;
        _ = c.snprintf(&v_buf, v_buf.len, "%d 0 R", sig_num);
        var new_dict: abi.Buf = undefined;
        if_buf_init(&new_dict);
        defer if_buf_free(&new_dict);
        rc = dictSetEntry(&new_dict, dictOf(doc, existing_field.body), "V", abi.sliceZ(@ptrCast(&v_buf)));
        if (rc != abi.OK) return rc;
        const upd = update.add(existing_field.num, existing_field.gen) orelse return abi.ERR_OOM;
        const nd: []const u8 = if (new_dict.data) |d| d[0..new_dict.len] else "";
        rc = objectBodyWithDict(doc, existing_field, nd, &upd.body);
        if (rc != abi.OK) return rc;
    } else {
        const field_obj = update.addNew() orelse return abi.ERR_OOM;
        field_num = field_obj.num;
        const fname = abi.sliceZ(field_name);
        rc = if_buf_append_str(&field_obj.body, "<< /Type /Annot /Subtype /Widget /FT /Sig /T ");
        if (rc == abi.OK) rc = pdfStringLiteral(&field_obj.body, if (fname.len > 0) fname else "Signature1");
        if (rc == abi.OK) rc = if_buf_appendf(&field_obj.body, " /V %d 0 R /Rect [0 0 0 0] /F 132", sig_num);
        if (rc != abi.OK) return rc;
        if (page_num > 0) {
            rc = if_buf_appendf(&field_obj.body, " /P %d 0 R", page_num);
            if (rc != abi.OK) return rc;
        }
        rc = if_buf_append_str(&field_obj.body, " >>");
        if (rc != abi.OK) return rc;
    }
    if (existing_sig_field == null and page_num > 0) {
        if (pdfFind(doc, page_num)) |page| {
            const page_dict = dictOf(doc, page.body);
            var annots: abi.Buf = undefined;
            if_buf_init(&annots);
            defer if_buf_free(&annots);
            rc = if_buf_append_char(&annots, '[');
            if (rc != abi.OK) return rc;
            if (dictValueSpan(page_dict, "Annots")) |av| {
                const resolved = trim(resolve(doc, av));
                if (resolved.len >= 2 and resolved[0] == '[') {
                    rc = bufStr(&annots, trim(resolved[1 .. resolved.len - 1]));
                    if (rc != abi.OK) return rc;
                    rc = if_buf_append_char(&annots, ' ');
                    if (rc != abi.OK) return rc;
                } else if (refOf(av)) |existing_num| {
                    rc = if_buf_appendf(&annots, "%d 0 R ", existing_num);
                    if (rc != abi.OK) return rc;
                }
            }
            rc = if_buf_appendf(&annots, "%d 0 R]", field_num);
            if (rc != abi.OK) return rc;
            const annots_s: []const u8 = if (annots.data) |d| d[0..annots.len] else "";
            var new_dict: abi.Buf = undefined;
            if_buf_init(&new_dict);
            defer if_buf_free(&new_dict);
            rc = dictSetEntry(&new_dict, page_dict, "Annots", annots_s);
            if (rc != abi.OK) return rc;
            const upd = update.add(page.num, page.gen) orelse return abi.ERR_OOM;
            const nd: []const u8 = if (new_dict.data) |d| d[0..new_dict.len] else "";
            rc = objectBodyWithDict(doc, page, nd, &upd.body);
            if (rc != abi.OK) return rc;
        }
    }
    const catalog_num = findCatalog(doc) orelse return abi.ERR_PARSE;
    const catalog = pdfFind(doc, catalog_num) orelse return abi.ERR_PARSE;
    const catalog_dict = dictOf(doc, catalog.body);
    var acro_fields: abi.Buf = undefined;
    if_buf_init(&acro_fields);
    defer if_buf_free(&acro_fields);
    rc = if_buf_append_char(&acro_fields, '[');
    if (rc != abi.OK) return rc;
    var acro_dict_existing: []const u8 = "";
    if (dictValueSpan(catalog_dict, "AcroForm")) |av| {
        acro_dict_existing = dictOf(doc, av);
        if (dictValueSpan(acro_dict_existing, "Fields")) |fv| {
            const resolved = trim(resolve(doc, fv));
            if (resolved.len >= 2 and resolved[0] == '[') {
                rc = bufStr(&acro_fields, trim(resolved[1 .. resolved.len - 1]));
                if (rc != abi.OK) return rc;
                rc = if_buf_append_char(&acro_fields, ' ');
                if (rc != abi.OK) return rc;
            } else if (refOf(fv)) |existing_num| {
                rc = if_buf_appendf(&acro_fields, "%d 0 R ", existing_num);
                if (rc != abi.OK) return rc;
            }
        }
    }
    if (existing_sig_field == null or acro_dict_existing.len == 0) {
        rc = if_buf_appendf(&acro_fields, "%d 0 R]", field_num);
        if (rc != abi.OK) return rc;
    }
    const fields_s: []const u8 = if (acro_fields.data) |d| d[0..acro_fields.len] else "";
    var acro_new: abi.Buf = undefined;
    if_buf_init(&acro_new);
    defer if_buf_free(&acro_new);
    if (existing_sig_field != null and acro_dict_existing.len > 0) {
        rc = dictSetEntry(&acro_new, acro_dict_existing, "SigFlags", "3");
    } else if (acro_dict_existing.len > 0) {
        rc = dictSetEntries(&acro_new, acro_dict_existing, &.{ "Fields", "SigFlags" }, &.{ fields_s, "3" });
    } else {
        rc = if_buf_append_str(&acro_new, "<< /Fields ");
        if (rc == abi.OK) rc = bufStr(&acro_new, fields_s);
        if (rc == abi.OK) rc = if_buf_append_str(&acro_new, " /SigFlags 3 >>");
    }
    if (rc != abi.OK) return rc;
    const acro_s: []const u8 = if (acro_new.data) |d| d[0..acro_new.len] else "";
    var new_catalog: abi.Buf = undefined;
    if_buf_init(&new_catalog);
    defer if_buf_free(&new_catalog);
    rc = dictSetEntry(&new_catalog, catalog_dict, "AcroForm", acro_s);
    if (rc != abi.OK) return rc;
    const cat_upd = update.add(catalog.num, catalog.gen) orelse return abi.ERR_OOM;
    const nd: []const u8 = if (new_catalog.data) |d| d[0..new_catalog.len] else "";
    rc = objectBodyWithDict(doc, catalog, nd, &cat_upd.body);
    if (rc != abi.OK) return rc;
    const base_len = out.len + doc.len;
    rc = update.write(doc, out);
    if (rc != abi.OK) return rc;
    const out_data = out.data.?;
    const out_slice = out_data[0..out.len];
    const br_at = indexOfFrom(out_slice, @min(base_len, out.len), "/ByteRange [0 ********** ********** **********]") orelse {
        out.len = 0;
        return abi.ERR_PARSE;
    };
    const contents_marker = "/Contents <";
    const contents_at = indexOfFrom(out_slice, br_at, contents_marker) orelse {
        out.len = 0;
        return abi.ERR_PARSE;
    };
    const hex_start = contents_at + contents_marker.len;
    const hex_end = hex_start + 16384;
    const range1_len = hex_start - 1;
    const range2_start = hex_end + 1;
    const range2_len = out.len - range2_start;
    var br_text: [64]u8 = undefined;
    _ = c.snprintf(&br_text, br_text.len, "/ByteRange [0 %010zu %010zu %010zu]", range1_len, range2_start, range2_len);
    const br_len = c.strlen(@ptrCast(&br_text));
    _ = c.memcpy(out_data + br_at, &br_text, br_len);
    var hash_ctx = crypto.HashCtx.init(crypto.HASH_SHA256);
    hash_ctx.update(out_data, range1_len);
    hash_ctx.update(out_data + range2_start, range2_len);
    var doc_digest: [32]u8 = undefined;
    hash_ctx.final(&doc_digest);
    var cms: abi.Buf = undefined;
    if_buf_init(&cms);
    defer if_buf_free(&cms);
    rc = buildCmsSignedData(cert_bytes, &cert, &key, &doc_digest, pdf_date, &cms);
    if (rc != abi.OK) {
        out.len = 0;
        return rc;
    }
    if (cms.len > 8192) {
        out.len = 0;
        return abi.ERR_INVALID;
    }
    const hexdigits = "0123456789abcdef";
    var i: usize = 0;
    while (i < cms.len) : (i += 1) {
        const byte = cms.data.?[i];
        out_data[hex_start + i * 2] = hexdigits[byte >> 4];
        out_data[hex_start + i * 2 + 1] = hexdigits[byte & 15];
    }
    return abi.OK;
}
