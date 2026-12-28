const abi = @import("abi.zig");
const builtin = @import("builtin");
const c = abi.c;
const crypto = @import("crypto.zig");

extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;
extern fn if_ftp_fetch(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf, err: ?[*]u8, errcap: usize) c_int;
extern fn if_http_get(url: ?[*:0]const u8, max_redirects: c_int, out: ?*abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int;
extern fn if_http_response_free(r: ?*abi.HttpResponse) void;
extern fn if_http_header(r: ?*const abi.HttpResponse, name: ?[*:0]const u8) ?[*:0]const u8;
extern fn if_http_request(url: ?[*:0]const u8, method: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, max_redirects: c_int, out: ?*abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int;
extern fn if_http_set_cancel_flag(flag: ?*i32) void;
extern fn if_http_get_cancel_flag() ?*i32;
extern fn if_http_parse_content_range(value: ?[*:0]const u8, start_out: ?*u64, end_exclusive_out: ?*u64, total_out: ?*i64) c_int;
extern fn if_http_cancel_shutdown(flag: ?*i32) c_int;
const DlStreamConfig = extern struct { max_header_bytes: usize = 0, max_body_bytes: u64 = 0, max_chunk_bytes: usize = 0, recv_bytes: usize = 0, max_buffered_bytes: usize = 0, flags: u32 = 0, reserved: u32 = 0 };
extern fn if_http_stream_request(url: ?[*:0]const u8, method: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, max_redirects: c_int, config: ?*const DlStreamConfig, on_headers: ?*const fn (?*anyopaque, c_int, [*:0]const u8, usize) callconv(.c) c_int, on_data: ?*const fn (?*anyopaque, [*]const u8, usize) callconv(.c) c_int, ctx: ?*anyopaque, status_out: ?*c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int;
extern "c" fn qsort(base: ?*anyopaque, nmemb: usize, size: usize, compar: *const fn (?*const anyopaque, ?*const anyopaque) callconv(.c) c_int) void;

extern "c" fn opendir(name: [*:0]const u8) ?*anyopaque;
extern "c" fn readdir(dir: ?*anyopaque) ?*anyopaque;
extern "c" fn closedir(dir: ?*anyopaque) c_int;
extern "c" fn stat(path: [*:0]const u8, buf: ?*anyopaque) c_int;
extern "c" fn mkdir(path: [*:0]const u8, mode: c_uint) c_int;
extern "c" fn time(t: ?*i64) i64;
extern "c" fn rename(oldpath: [*:0]const u8, newpath: [*:0]const u8) c_int;

pub const SCHEME_UNKNOWN: c_int = 0;
pub const SCHEME_HTTP: c_int = 1;
pub const SCHEME_HTTPS: c_int = 2;
pub const SCHEME_FILE: c_int = 3;
pub const SCHEME_DATA: c_int = 4;
pub const SCHEME_BLOB: c_int = 5;
pub const SCHEME_ABOUT: c_int = 6;
pub const SCHEME_VIEW_SOURCE: c_int = 7;
pub const SCHEME_FTP: c_int = 8;
pub const SCHEME_FTPS: c_int = 9;
pub const SCHEME_WS: c_int = 10;
pub const SCHEME_WSS: c_int = 11;
pub const SCHEME_JAVASCRIPT: c_int = 12;
pub const SCHEME_MAILTO: c_int = 13;
pub const SCHEME_TEL: c_int = 14;
pub const SCHEME_CHROME_EXTENSION: c_int = 15;
pub const SCHEME_MOZ_EXTENSION: c_int = 16;
pub const SCHEME_SAFARI_EXTENSION: c_int = 17;
pub const SCHEME_PDF: c_int = 18;
pub const SCHEME_READER: c_int = 19;
pub const SCHEME_DOWNLOADS: c_int = 20;

fn torEnvEnabled() bool {
    const v = c.getenv("IF_TOR") orelse return false;
    const s = abi.sliceZ(v);
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and (s[a] == ' ' or s[a] == '\t')) a += 1;
    while (b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\r' or s[b - 1] == '\n')) b -= 1;
    const t = s[a..b];
    return ciEq(t, "1") or ciEq(t, "true") or ciEq(t, "on");
}
fn lower(ch: u8) u8 {
    return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch;
}
fn ciEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, 0..) |ch, i| if (lower(ch) != lower(b[i])) return false;
    return true;
}
fn eq(a: []const u8, b: []const u8) bool {
    return a.len == b.len and (a.len == 0 or c.memcmp(a.ptr, b.ptr, a.len) == 0);
}
fn startsCi(s: []const u8, prefix: []const u8) bool {
    return s.len >= prefix.len and ciEq(s[0..prefix.len], prefix);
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
fn indexOfCi(s: []const u8, needle: []const u8) ?usize {
    if (s.len < needle.len) return null;
    var i: usize = 0;
    while (i + needle.len <= s.len) : (i += 1) {
        if (ciEq(s[i .. i + needle.len], needle)) return i;
    }
    return null;
}
fn trim(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and (s[a] == ' ' or s[a] == '\t' or s[a] == '\r' or s[a] == '\n')) a += 1;
    while (b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\r' or s[b - 1] == '\n')) b -= 1;
    return s[a..b];
}
fn bufStr(out: *abi.Buf, s: []const u8) c_int {
    if (s.len == 0) return abi.OK;
    return if_buf_append(out, s.ptr, s.len);
}
fn bufZ(out: *abi.Buf, s: [*:0]const u8) c_int {
    return if_buf_append_str(out, s);
}
fn escHtml(out: *abi.Buf, s: []const u8) c_int {
    for (s) |ch| {
        const rc = switch (ch) {
            '&' => bufZ(out, "&amp;"),
            '<' => bufZ(out, "&lt;"),
            '>' => bufZ(out, "&gt;"),
            '"' => bufZ(out, "&quot;"),
            '\'' => bufZ(out, "&#39;"),
            else => if_buf_append_char(out, ch),
        };
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn escJson(out: *abi.Buf, s: []const u8) c_int {
    var rc = if_buf_append_char(out, '"');
    if (rc != abi.OK) return rc;
    for (s) |ch| {
        rc = switch (ch) {
            '"' => bufZ(out, "\\\""),
            '\\' => bufZ(out, "\\\\"),
            '\n' => bufZ(out, "\\n"),
            '\r' => bufZ(out, "\\r"),
            '\t' => bufZ(out, "\\t"),
            else => if (ch < 0x20) if_buf_appendf(out, "\\u%04x", @as(c_uint, ch)) else if_buf_append_char(out, ch),
        };
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, '"');
}
fn hexVal(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn percentDecode(out: *abi.Buf, s: []const u8, plus_space: bool) c_int {
    if (s.len > 67108864) return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '%' and i + 2 < s.len) {
            if (hexVal(s[i + 1])) |hi| {
                if (hexVal(s[i + 2])) |lo| {
                    const rc = if_buf_append_char(out, (hi << 4) | lo);
                    if (rc != abi.OK) return rc;
                    i += 3;
                    continue;
                }
            }
        }
        const ch: u8 = if (plus_space and s[i] == '+') ' ' else s[i];
        const rc = if_buf_append_char(out, ch);
        if (rc != abi.OK) return rc;
        i += 1;
    }
    return abi.OK;
}
fn b64Val(ch: u8) ?u8 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '+' or ch == '-') return 62;
    if (ch == '/' or ch == '_') return 63;
    return null;
}
fn base64Decode(out: *abi.Buf, s: []const u8) c_int {
    if (s.len > 100663296) return abi.ERR_INVALID;
    var acc: u32 = 0;
    var nbits: u32 = 0;
    var data_chars: usize = 0;
    var pad: usize = 0;
    for (s) |ch| {
        if (ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n' or ch == 0x0c) continue;
        if (ch == '=') {
            pad += 1;
            if (pad > 2) return abi.ERR_PARSE;
            continue;
        }
        if (pad > 0) return abi.ERR_PARSE;
        const v = b64Val(ch) orelse return abi.ERR_PARSE;
        data_chars += 1;
        acc = (acc << 6) | v;
        nbits += 6;
        if (nbits >= 8) {
            nbits -= 8;
            const rc = if_buf_append_char(out, @truncate(acc >> @intCast(nbits)));
            if (rc != abi.OK) return rc;
        }
    }
    if (data_chars % 4 == 1) return abi.ERR_PARSE;
    if (pad > 0 and (data_chars + pad) % 4 != 0) return abi.ERR_PARSE;
    return abi.OK;
}
const b64tab = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
fn base64Encode(out: *abi.Buf, s: []const u8) c_int {
    var i: usize = 0;
    while (i < s.len) {
        const rem = s.len - i;
        const a: u32 = s[i];
        const b: u32 = if (rem > 1) s[i + 1] else 0;
        const d: u32 = if (rem > 2) s[i + 2] else 0;
        const v = (a << 16) | (b << 8) | d;
        var rc = if_buf_append_char(out, b64tab[(v >> 18) & 63]);
        if (rc == abi.OK) rc = if_buf_append_char(out, b64tab[(v >> 12) & 63]);
        if (rc == abi.OK) rc = if_buf_append_char(out, if (rem > 1) b64tab[(v >> 6) & 63] else '=');
        if (rc == abi.OK) rc = if_buf_append_char(out, if (rem > 2) b64tab[v & 63] else '=');
        if (rc != abi.OK) return rc;
        i += 3;
    }
    return abi.OK;
}

export fn if_scheme_classify(url: ?[*:0]const u8) callconv(.c) c_int {
    const raw = abi.sliceZ(url);
    var cleaned: [512]u8 = undefined;
    var n: usize = 0;
    var started = false;
    for (raw) |ch| {
        if (ch == '\t' or ch == '\r' or ch == '\n') continue;
        if (!started and ch <= 0x20) continue;
        started = true;
        if (ch == '?' or ch == '#') break;
        if (n < cleaned.len) {
            cleaned[n] = ch;
            n += 1;
        }
    }
    const s = cleaned[0..n];
    if (s.len == 0) return SCHEME_UNKNOWN;
    const colon = indexOf(s, ":") orelse return SCHEME_UNKNOWN;
    if (colon == 0) return SCHEME_UNKNOWN;
    for (s[0..colon], 0..) |ch, i| {
        const alpha = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z');
        const rest_ok = alpha or (ch >= '0' and ch <= '9') or ch == '+' or ch == '-' or ch == '.';
        if (if (i == 0) !alpha else !rest_ok) return SCHEME_UNKNOWN;
    }
    if (startsCi(s, "about:downloads")) {
        const rest = s[15..];
        if (rest.len == 0 or rest[0] == '/') return SCHEME_DOWNLOADS;
    }
    const table = [_]struct { p: []const u8, id: c_int }{
        .{ .p = "https:", .id = SCHEME_HTTPS },
        .{ .p = "http:", .id = SCHEME_HTTP },
        .{ .p = "file:", .id = SCHEME_FILE },
        .{ .p = "data:", .id = SCHEME_DATA },
        .{ .p = "blob:", .id = SCHEME_BLOB },
        .{ .p = "view-source:", .id = SCHEME_VIEW_SOURCE },
        .{ .p = "about:", .id = SCHEME_ABOUT },
        .{ .p = "ftps:", .id = SCHEME_FTPS },
        .{ .p = "ftp:", .id = SCHEME_FTP },
        .{ .p = "wss:", .id = SCHEME_WSS },
        .{ .p = "ws:", .id = SCHEME_WS },
        .{ .p = "javascript:", .id = SCHEME_JAVASCRIPT },
        .{ .p = "mailto:", .id = SCHEME_MAILTO },
        .{ .p = "tel:", .id = SCHEME_TEL },
        .{ .p = "chrome-extension:", .id = SCHEME_CHROME_EXTENSION },
        .{ .p = "moz-extension:", .id = SCHEME_MOZ_EXTENSION },
        .{ .p = "safari-web-extension:", .id = SCHEME_SAFARI_EXTENSION },
        .{ .p = "illca-pdf:", .id = SCHEME_PDF },
        .{ .p = "reader:", .id = SCHEME_READER },
    };
    for (table) |e| if (startsCi(s, e.p)) return e.id;
    return SCHEME_UNKNOWN;
}
export fn if_scheme_name(id: c_int) callconv(.c) [*:0]const u8 {
    return switch (id) {
        SCHEME_HTTP => "http",
        SCHEME_HTTPS => "https",
        SCHEME_FILE => "file",
        SCHEME_DATA => "data",
        SCHEME_BLOB => "blob",
        SCHEME_ABOUT => "about",
        SCHEME_VIEW_SOURCE => "view-source",
        SCHEME_FTP => "ftp",
        SCHEME_FTPS => "ftps",
        SCHEME_WS => "ws",
        SCHEME_WSS => "wss",
        SCHEME_JAVASCRIPT => "javascript",
        SCHEME_MAILTO => "mailto",
        SCHEME_TEL => "tel",
        SCHEME_CHROME_EXTENSION => "chrome-extension",
        SCHEME_MOZ_EXTENSION => "moz-extension",
        SCHEME_SAFARI_EXTENSION => "safari-web-extension",
        SCHEME_PDF => "illca-pdf",
        SCHEME_READER => "reader",
        SCHEME_DOWNLOADS => "downloads",
        else => "unknown",
    };
}
export fn if_scheme_is_navigable(url: ?[*:0]const u8) callconv(.c) bool {
    return switch (if_scheme_classify(url)) {
        SCHEME_JAVASCRIPT, SCHEME_MAILTO, SCHEME_TEL, SCHEME_UNKNOWN => false,
        else => true,
    };
}

export fn if_data_url_parse(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf) callconv(.c) c_int {
    var s = abi.sliceZ(url);
    if (!startsCi(s, "data:")) return abi.ERR_INVALID;
    if (indexOf(s, "#")) |h| s = s[0..h];
    const rest = s[5..];
    const comma = indexOf(rest, ",") orelse return abi.ERR_PARSE;
    const meta = rest[0..comma];
    for (meta) |ch| {
        if ((ch < 0x20 and ch != '\t') or ch == 0x7f) return abi.ERR_PARSE;
    }
    const payload = rest[comma + 1 ..];
    const meta_trim = trim(meta);
    const is_b64 = blk: {
        if (meta_trim.len >= 7 and ciEq(meta_trim[meta_trim.len - 7 ..], ";base64")) break :blk true;
        if (meta_trim.len >= 8 and ciEq(meta_trim[meta_trim.len - 8 ..], "; base64")) break :blk true;
        if (ciEq(meta_trim, "base64")) break :blk true;
        break :blk false;
    };
    var mime: []const u8 = if (is_b64 and meta_trim.len >= 8 and ciEq(meta_trim[meta_trim.len - 8 ..], "; base64")) meta_trim[0 .. meta_trim.len - 8] else if (is_b64 and meta_trim.len >= 7) meta_trim[0 .. meta_trim.len - 7] else meta_trim;
    if (ciEq(mime, "base64")) mime = "";
    mime = trim(mime);
    if (mime.len > 0 and mime[mime.len - 1] == ';') mime = trim(mime[0 .. mime.len - 1]);
    if (mime.len > 0 and mime[0] != ';') {
        const semi0 = indexOf(mime, ";") orelse mime.len;
        const type0 = trim(mime[0..semi0]);
        const slash0 = indexOf(type0, "/");
        var mime_ok = false;
        if (slash0) |sl| {
            if (sl > 0 and sl + 1 < type0.len and indexOf(type0[sl + 1 ..], "/") == null) {
                mime_ok = true;
                for (type0) |ch| {
                    if (ch == '/') continue;
                    const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '&' or ch == '^' or ch == '_' or ch == '.' or ch == '+' or ch == '-';
                    if (!ok) mime_ok = false;
                }
            }
        }
        if (!mime_ok) mime = if (semi0 < mime.len) mime[semi0..] else "";
    }
    if (mime_out) |m| {
        var rc: c_int = abi.OK;
        if (mime.len == 0) {
            rc = bufZ(m, "text/plain;charset=US-ASCII");
        } else if (mime[0] == ';') {
            rc = bufZ(m, "text/plain");
            if (rc == abi.OK) rc = bufStr(m, mime);
        } else {
            const semi = indexOf(mime, ";") orelse mime.len;
            const type_part = trim(mime[0..semi]);
            var i: usize = 0;
            while (i < type_part.len) : (i += 1) {
                rc = if_buf_append_char(m, lower(type_part[i]));
                if (rc != abi.OK) break;
            }
            if (rc == abi.OK and semi < mime.len) {
                var params = trim(mime[semi + 1 ..]);
                while (params.len > 0 and params[params.len - 1] == ';') params = trim(params[0 .. params.len - 1]);
                if (params.len > 0) {
                    var pi: usize = 0;
                    var need_semi = true;
                    while (pi < params.len) {
                        while (pi < params.len and (params[pi] == ' ' or params[pi] == '\t' or params[pi] == ';')) pi += 1;
                        if (pi >= params.len) break;
                        const pstart = pi;
                        var in_quote = false;
                        while (pi < params.len and (in_quote or params[pi] != ';')) : (pi += 1) {
                            if (params[pi] == '"') in_quote = !in_quote;
                        }
                        var part = trim(params[pstart..pi]);
                        if (part.len == 0) continue;
                        if (need_semi) {
                            rc = if_buf_append_char(m, ';');
                            need_semi = false;
                        } else {
                            rc = if_buf_append_char(m, ';');
                        }
                        if (rc != abi.OK) break;
                        if (indexOf(part, "=")) |eqpos| {
                            for (trim(part[0..eqpos])) |pch| {
                                rc = if_buf_append_char(m, lower(pch));
                                if (rc != abi.OK) break;
                            }
                            if (rc == abi.OK) rc = if_buf_append_char(m, '=');
                            if (rc == abi.OK) rc = bufStr(m, trim(part[eqpos + 1 ..]));
                        } else {
                            rc = bufStr(m, part);
                        }
                        if (rc != abi.OK) break;
                        part = "";
                    }
                }
            }
        }
        if (rc != abi.OK) return rc;
        rc = if_buf_append_char(m, 0);
        if (rc != abi.OK) return rc;
        m.len -= 1;
    }
    if (body_out) |b| {
        if (is_b64) return base64Decode(b, payload);
        return percentDecode(b, payload, false);
    }
    return abi.OK;
}
export fn if_data_url_encode(mime: ?[*:0]const u8, data: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (len > 67108864) return abi.ERR_INVALID;
    for (abi.sliceZ(mime)) |ch| {
        if (ch <= 0x20 or ch == 0x7f or ch == ',') return abi.ERR_INVALID;
    }
    var rc = bufZ(o, "data:");
    if (rc == abi.OK) rc = bufStr(o, abi.sliceZ(mime));
    if (rc == abi.OK) rc = bufZ(o, ";base64,");
    if (rc != abi.OK) return rc;
    if (len == 0) return abi.OK;
    const d = data orelse return abi.ERR_INVALID;
    return base64Encode(o, d[0..len]);
}

const BlobEntry = struct {
    id: [*:0]u8,
    mime: [*:0]u8,
    data: [*]u8,
    len: usize,
    origin: [*:0]u8,
    created: i64,
    refs: i32 = 1,
};
var blobs: ?[*]*BlobEntry = null;
fn blobRelease(e: *BlobEntry) void {
    if (@atomicRmw(i32, &e.refs, .Sub, 1, .acq_rel) == 1) {
        c.free(e.id);
        c.free(e.mime);
        c.free(e.origin);
        c.free(e.data);
        c.free(e);
    }
}
const BlobOriginAgg = struct {
    origin: ?[*:0]u8 = null,
    count: usize = 0,
    bytes: usize = 0,
};
var blob_agg: [4096]BlobOriginAgg = @splat(.{});
var blob_agg_used: usize = 0;
var blob_agg_overflow: bool = false;
fn blobAggHash(org: []const u8) usize {
    var h: u64 = 1469598103934665603;
    for (org) |ch| {
        h ^= lower(ch);
        h *%= 1099511628211;
    }
    return @intCast(h & (blob_agg.len - 1));
}
fn blobAggSlot(org: []const u8) ?*BlobOriginAgg {
    var idx = blobAggHash(org);
    var probes: usize = 0;
    while (probes < blob_agg.len) : (probes += 1) {
        const slot = &blob_agg[idx];
        if (slot.origin) |o| {
            if (ciEq(abi.sliceZ(o), org)) return slot;
        } else {
            return null;
        }
        idx = (idx + 1) & (blob_agg.len - 1);
    }
    return null;
}
fn blobAggGet(org: []const u8, count_out: *usize, bytes_out: *usize) bool {
    if (blob_agg_overflow) return false;
    if (blobAggSlot(org)) |slot| {
        count_out.* = slot.count;
        bytes_out.* = slot.bytes;
    } else {
        count_out.* = 0;
        bytes_out.* = 0;
    }
    return true;
}
fn blobAggAdd(org: []const u8, len: usize) void {
    if (blob_agg_overflow) return;
    if (blobAggSlot(org)) |slot| {
        slot.count += 1;
        slot.bytes += len;
        return;
    }
    if (blob_agg_used >= 3072) {
        blob_agg_overflow = true;
        return;
    }
    var idx = blobAggHash(org);
    while (blob_agg[idx].origin != null) idx = (idx + 1) & (blob_agg.len - 1);
    const copy = abi.dupeZN(org.ptr, org.len) orelse {
        blob_agg_overflow = true;
        return;
    };
    blob_agg[idx] = .{ .origin = copy, .count = 1, .bytes = len };
    blob_agg_used += 1;
}
fn blobAggDelete(idx_in: usize) void {
    const mask = blob_agg.len - 1;
    var hole = idx_in;
    c.free(blob_agg[hole].origin);
    while (true) {
        blob_agg[hole] = .{};
        var scan = hole;
        while (true) {
            scan = (scan + 1) & mask;
            const entry = blob_agg[scan];
            const origin = entry.origin orelse return;
            const home = blobAggHash(abi.sliceZ(origin));
            const in_interval = if (hole < scan) (home > hole and home <= scan) else (home > hole or home <= scan);
            if (!in_interval) {
                blob_agg[hole] = entry;
                hole = scan;
                break;
            }
        }
    }
}
fn blobAggSub(org: []const u8, len: usize) void {
    if (blob_agg_overflow) return;
    if (blobAggSlot(org)) |slot| {
        if (slot.count > 0) slot.count -= 1;
        slot.bytes -= @min(slot.bytes, len);
        if (slot.count == 0) {
            const idx = (@intFromPtr(slot) - @intFromPtr(&blob_agg)) / @sizeOf(BlobOriginAgg);
            blobAggDelete(idx);
            if (blob_agg_used > 0) blob_agg_used -= 1;
        }
    }
}
fn blobAggReset() void {
    for (&blob_agg) |*slot| {
        c.free(slot.origin);
        slot.* = .{};
    }
    blob_agg_used = 0;
    blob_agg_overflow = false;
}
var blob_len: usize = 0;
var blob_cap: usize = 0;
var blob_counter: u64 = 0;
var blob_bytes: usize = 0;
var blob_lock_word: u32 = 0;
extern "c" fn sched_yield() c_int;
extern "c" fn nanosleep(req: *const abi.c.Timespec, rem: ?*abi.c.Timespec) c_int;
fn blobLock() void {
    var spins: u32 = 0;
    var rounds: u32 = 0;
    while (@atomicRmw(u32, &blob_lock_word, .Xchg, 1, .seq_cst) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            rounds += 1;
            if (rounds >= 64) {
                rounds = 0;
                var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 50000 };
                _ = nanosleep(&ts, null);
            } else if (comptime builtin.os.tag != .windows) {
                _ = sched_yield();
            }
        }
    }
}
fn blobUnlock() void {
    @atomicStore(u32, &blob_lock_word, 0, .seq_cst);
}
fn normalizeOrigin(origin: ?[*:0]const u8, buf: *[2048]u8) []const u8 {
    var raw: []const u8 = if (origin) |ptr| trim(abi.sliceZ(ptr)) else "null";
    if (raw.len == 0) raw = "null";
    var eff_len: usize = 0;
    while (eff_len < raw.len and raw[eff_len] > 0x20 and raw[eff_len] != '#' and raw[eff_len] != '?') eff_len += 1;
    if (indexOf(raw[0..eff_len], "://")) |sep| {
        var ai = sep + 3;
        while (ai < eff_len) : (ai += 1) {
            if (raw[ai] == '/') {
                eff_len = ai;
                break;
            }
        }
    }
    var len: usize = 0;
    for (raw[0..eff_len]) |ch| {
        if (len >= buf.len - 1) break;
        buf[len] = ch;
        len += 1;
    }
    if (eff_len > buf.len - 1) {
        var h: u64 = 1469598103934665603;
        for (raw[0..eff_len]) |ch| {
            h ^= ch;
            h *%= 1099511628211;
        }
        const hex = "0123456789abcdef";
        len = buf.len - 18;
        buf[len] = '~';
        len += 1;
        var shift: u6 = 60;
        while (true) {
            buf[len] = hex[@intCast((h >> shift) & 15)];
            len += 1;
            if (shift == 0) break;
            shift -= 4;
        }
    }
    if (len == 0) {
        buf[0] = 'n';
        buf[1] = 'u';
        buf[2] = 'l';
        buf[3] = 'l';
        len = 4;
    }
    if (indexOf(buf[0..len], "://")) |sep| {
        var i: usize = 0;
        while (i < len) : (i += 1) {
            if (i > sep + 2 and buf[i] == '/') {
                len = i;
                break;
            }
            if (buf[i] >= 'A' and buf[i] <= 'Z') buf[i] += 32;
        }
    }
    if (indexOf(buf[0..len], "://")) |sep| {
        const auth_start = sep + 3;
        var at: ?usize = null;
        var ai = auth_start;
        while (ai < len) : (ai += 1) {
            if (buf[ai] == '@') at = ai;
        }
        if (at) |at_pos| {
            var si = at_pos + 1;
            var di = auth_start;
            while (si < len) : ({
                si += 1;
                di += 1;
            }) buf[di] = buf[si];
            len = di;
        }
    }
    if (indexOf(buf[0..len], "://")) |sep| {
        const scheme = buf[0..sep];
        const rest = buf[sep + 3 .. len];
        const is_https = eq(scheme, "https") or eq(scheme, "wss");
        const is_http = eq(scheme, "http") or eq(scheme, "ws");
        if (is_https or is_http) {
            var colon: ?usize = null;
            var ci: usize = 0;
            while (ci < rest.len) : (ci += 1) {
                if (rest[ci] == ':') colon = ci;
            }
            if (colon) |cp| {
                if (cp > 0 and cp + 1 < rest.len) {
                    var port_val: usize = 0;
                    var port_ok = true;
                    for (rest[cp + 1 ..]) |ch| {
                        if (ch < '0' or ch > '9') port_ok = false;
                        if (port_ok) {
                            port_val = port_val * 10 + (ch - '0');
                            if (port_val > 65535) port_ok = false;
                        }
                    }
                    const default_port: usize = if (is_https) 443 else 80;
                    if (port_ok and port_val == default_port) len = sep + 3 + cp;
                }
            }
        }
        {
            var colon2: ?usize = null;
            var ci2 = sep + 3;
            while (ci2 < len) : (ci2 += 1) {
                if (buf[ci2] == ':') colon2 = ci2;
            }
            if (colon2) |cp| {
                if (cp > sep + 4 and cp + 1 < len and buf[cp - 1] == '.' and buf[cp - 2] != ']') {
                    var digits_ok = true;
                    for (buf[cp + 1 .. len]) |ch| {
                        if (ch < '0' or ch > '9') digits_ok = false;
                    }
                    if (digits_ok) {
                        var si = cp;
                        while (si < len) : (si += 1) buf[si - 1] = buf[si];
                        len -= 1;
                        colon2 = cp - 1;
                    }
                }
            }
            if (colon2) |cp| {
                if (cp + 2 < len and buf[cp + 1] == '0') {
                    var digits_ok = true;
                    for (buf[cp + 1 .. len]) |ch| {
                        if (ch < '0' or ch > '9') digits_ok = false;
                    }
                    if (digits_ok) {
                        var zeros: usize = 0;
                        while (cp + 1 + zeros + 1 < len and buf[cp + 1 + zeros] == '0') zeros += 1;
                        if (zeros > 0) {
                            var si = cp + 1 + zeros;
                            var di = cp + 1;
                            while (si < len) : ({
                                si += 1;
                                di += 1;
                            }) buf[di] = buf[si];
                            len -= zeros;
                        }
                    }
                }
            }
        }
        if (len > sep + 4 and buf[len - 1] == '.' and buf[len - 2] != ']') {
            var has_colon = false;
            var ci3 = sep + 3;
            while (ci3 < len) : (ci3 += 1) {
                if (buf[ci3] == ':') has_colon = true;
            }
            if (!has_colon) len -= 1;
        }
    }
    buf[len] = 0;
    return buf[0..len];
}

fn blobCompactLocked() void {
    if (blob_cap <= 1024) return;
    if (blob_len > blob_cap / 4) return;
    if (blob_len == 0) {
        c.free(@ptrCast(blobs));
        blobs = null;
        blob_cap = 0;
        return;
    }
    var new_cap: usize = 16;
    while (new_cap < blob_len) new_cap *= 2;
    if (new_cap >= blob_cap) return;
    const mem = c.realloc(@ptrCast(blobs), new_cap * @sizeOf(*BlobEntry)) orelse return;
    blobs = @ptrCast(@alignCast(mem));
    blob_cap = new_cap;
}
var blob_last: i64 = -1;
fn blobFind(id: []const u8) ?usize {
    if (blob_last >= 0 and @as(usize, @intCast(blob_last)) < blob_len) {
        const li: usize = @intCast(blob_last);
        if (ciEq(abi.sliceZ(blobs.?[li].id), id)) return li;
    }
    var i: usize = 0;
    while (i < blob_len) : (i += 1) {
        if (ciEq(abi.sliceZ(blobs.?[i].id), id)) {
            blob_last = @intCast(i);
            return i;
        }
    }
    return null;
}
fn normalizeMime(mime: ?[*:0]const u8, buf: *[256]u8) []const u8 {
    const raw = trim(abi.sliceZ(mime));
    {
        var mime_bad = false;
        for (raw) |ch| {
            if ((ch < 0x20 and ch != '\t') or ch == 0x7f) mime_bad = true;
        }
        const semi = indexOf(raw, ";") orelse raw.len;
        const type_part = trim(raw[0..semi]);
        if (type_part.len > 0) {
            const slash = indexOf(type_part, "/");
            if (slash == null or slash.? == 0 or slash.? + 1 >= type_part.len) mime_bad = true;
            for (type_part) |ch| {
                const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '&' or ch == '^' or ch == '_' or ch == '.' or ch == '+' or ch == '-' or ch == '/';
                if (!ok) mime_bad = true;
            }
        }
        if (mime_bad) {
            const fallback = "application/octet-stream";
            for (fallback, 0..) |ch, i| buf[i] = ch;
            buf[fallback.len] = 0;
            return buf[0..fallback.len];
        }
    }
    if (raw.len >= buf.len) {
        const fallback = "application/octet-stream";
        for (fallback, 0..) |ch, i| buf[i] = ch;
        buf[fallback.len] = 0;
        return buf[0..fallback.len];
    }
    if (raw.len == 0) {
        const fallback = "application/octet-stream";
        for (fallback, 0..) |ch, i| buf[i] = ch;
        buf[fallback.len] = 0;
        return buf[0..fallback.len];
    }
    var out_len: usize = 0;
    var part_idx: usize = 0;
    var rest = raw;
    while (true) {
        var part = rest;
        var more = false;
        var in_quote = false;
        var si: usize = 0;
        while (si < rest.len) : (si += 1) {
            if (rest[si] == '"') in_quote = !in_quote;
            if (!in_quote and rest[si] == ';') {
                part = rest[0..si];
                rest = rest[si + 1 ..];
                more = true;
                break;
            }
        }
        part = trim(part);
        if (part.len > 0) {
            if (part_idx > 0 and out_len < buf.len - 1) {
                buf[out_len] = ';';
                out_len += 1;
            }
            if (part_idx == 0) {
                for (part) |ch| {
                    if (out_len >= buf.len - 1) break;
                    buf[out_len] = lower(ch);
                    out_len += 1;
                }
            } else if (indexOf(part, "=")) |eqpos| {
                for (trim(part[0..eqpos])) |ch| {
                    if (out_len >= buf.len - 1) break;
                    buf[out_len] = lower(ch);
                    out_len += 1;
                }
                if (out_len < buf.len - 1) {
                    buf[out_len] = '=';
                    out_len += 1;
                }
                for (trim(part[eqpos + 1 ..])) |ch| {
                    if (out_len >= buf.len - 1) break;
                    buf[out_len] = ch;
                    out_len += 1;
                }
            } else {
                for (part) |ch| {
                    if (out_len >= buf.len - 1) break;
                    buf[out_len] = lower(ch);
                    out_len += 1;
                }
            }
            part_idx += 1;
        }
        if (!more) break;
    }
    if (out_len == 0) {
        const fallback = "application/octet-stream";
        for (fallback, 0..) |ch, i| buf[i] = ch;
        buf[fallback.len] = 0;
        return buf[0..fallback.len];
    }
    buf[out_len] = 0;
    return buf[0..out_len];
}
export fn if_blob_create(origin: ?[*:0]const u8, mime: ?[*:0]const u8, data: ?[*]const u8, len: usize, out_url: ?*abi.Buf) callconv(.c) c_int {
    const o = out_url orelse return abi.ERR_INVALID;
    if (len > 256 * 1024 * 1024) return abi.ERR_INVALID;
    if (len > 100 * 1024 * 1024) return abi.ERR_OOM;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var org_buf: [2048]u8 = undefined;
    const org: []const u8 = normalizeOrigin(origin, &org_buf);
    blobLock();
    const over_budget = blob_len >= 10000 or len > 256 * 1024 * 1024 -| blob_bytes;
    blobUnlock();
    if (over_budget) return abi.ERR_OOM;
    var rnd: [16]u8 = undefined;
    if (!crypto.randomBytes(&rnd, rnd.len)) return abi.ERR_IO;
    rnd[6] = (rnd[6] & 0x0f) | 0x40;
    rnd[8] = (rnd[8] & 0x3f) | 0x80;
    var uuid_buf: [40]u8 = undefined;
    _ = c.snprintf(&uuid_buf, uuid_buf.len, "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x", rnd[0], rnd[1], rnd[2], rnd[3], rnd[4], rnd[5], rnd[6], rnd[7], rnd[8], rnd[9], rnd[10], rnd[11], rnd[12], rnd[13], rnd[14], rnd[15]);
    var idbuf: [2176]u8 = undefined;
    const id_written = c.snprintf(&idbuf, idbuf.len, "blob:%s/%s", @as([*:0]const u8, @ptrCast(org.ptr)), @as([*:0]const u8, @ptrCast(&uuid_buf)));
    if (id_written < 0 or @as(usize, @intCast(id_written)) >= idbuf.len) return abi.ERR_INVALID;
    const entry_mem = c.malloc(@sizeOf(BlobEntry)) orelse return abi.ERR_OOM;
    const entry: *BlobEntry = @ptrCast(@alignCast(entry_mem));
    entry.* = .{ .id = @ptrCast(@constCast("")), .mime = @ptrCast(@constCast("")), .data = @ptrCast(@constCast("")), .len = 0, .origin = @ptrCast(@constCast("")), .created = 0, .refs = 1 };
    entry.id = abi.dupeZ(@ptrCast(&idbuf)) orelse {
        c.free(entry);
        return abi.ERR_OOM;
    };
    var mime_buf: [256]u8 = undefined;
    const mime_norm = normalizeMime(mime, &mime_buf);
    entry.mime = abi.dupeZ(@ptrCast(mime_norm.ptr)) orelse {
        c.free(entry.id);
        c.free(entry);
        return abi.ERR_OOM;
    };
    entry.origin = abi.dupeZ(@ptrCast(org.ptr)) orelse {
        c.free(entry.id);
        c.free(entry.mime);
        c.free(entry);
        return abi.ERR_OOM;
    };
    entry.data = abi.allocBytes(if (len == 0) 1 else len) orelse {
        c.free(entry.id);
        c.free(entry.mime);
        c.free(entry.origin);
        c.free(entry);
        return abi.ERR_OOM;
    };
    if (len > 0) _ = c.memcpy(entry.data, data.?, len);
    entry.len = len;
    entry.created = time(null);
    blobLock();
    var origin_count: usize = 0;
    var origin_bytes: usize = 0;
    if (!blobAggGet(org, &origin_count, &origin_bytes)) {
        if (blobs) |all| {
            for (0..blob_len) |i| {
                if (ciEq(abi.sliceZ(all[i].origin), org)) {
                    origin_count += 1;
                    origin_bytes += all[i].len;
                    if (origin_count >= 1000 or origin_bytes > 100 * 1024 * 1024 -| len) break;
                }
            }
        }
    }
    if (blob_len >= 10000 or len > 256 * 1024 * 1024 -| blob_bytes or origin_count >= 1000 or origin_bytes > 100 * 1024 * 1024 -| len) {
        blobUnlock();
        blobRelease(entry);
        return abi.ERR_OOM;
    }
    if (blob_len == blob_cap) {
        const ncap: usize = if (blob_cap == 0) 16 else blob_cap * 2;
        const mem = c.realloc(@ptrCast(blobs), ncap * @sizeOf(*BlobEntry)) orelse {
            blobUnlock();
            blobRelease(entry);
            return abi.ERR_OOM;
        };
        blobs = @ptrCast(@alignCast(mem));
        blob_cap = ncap;
    }
    blob_counter += 1;
    blobs.?[blob_len] = entry;
    blob_len += 1;
    blob_bytes += len;
    blobAggAdd(org, len);
    blobUnlock();
    const url_rc = bufStr(o, abi.sliceZ(@as([*:0]const u8, @ptrCast(&idbuf))));
    if (url_rc != abi.OK) {
        blobLock();
        if (blobFind(abi.sliceZ(@as([*:0]const u8, @ptrCast(&idbuf))))) |idx| blobRemoveAt(idx);
        blobUnlock();
        return url_rc;
    }
    return abi.OK;
}
fn blobKey(url: ?[*:0]const u8) []const u8 {
    var s = abi.sliceZ(url);
    if (indexOf(s, "#")) |h| s = s[0..h];
    if (indexOf(s, "?")) |q| s = s[0..q];
    return s;
}
export fn if_blob_resolve(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf) callconv(.c) c_int {
    blobLock();
    const idx = blobFind(blobKey(url)) orelse {
        blobUnlock();
        return abi.ERR_NOT_FOUND;
    };
    const e = blobs.?[idx];
    _ = @atomicRmw(i32, &e.refs, .Add, 1, .acq_rel);
    blobUnlock();
    defer blobRelease(e);
    if (mime_out) |m| {
        var rc = bufStr(m, abi.sliceZ(e.mime));
        if (rc == abi.OK) rc = if_buf_append_char(m, 0);
        if (rc != abi.OK) return rc;
        m.len -= 1;
    }
    if (body_out) |b| {
        if (e.len > 0) return if_buf_append(b, e.data, e.len);
    }
    return abi.OK;
}
fn blobRemoveAt(idx: usize) void {
    const e = blobs.?[idx];
    blob_bytes -= e.len;
    blobAggSub(abi.sliceZ(e.origin), e.len);
    if (blob_last == @as(i64, @intCast(idx))) {
        blob_last = -1;
    } else if (blob_last == @as(i64, @intCast(blob_len - 1))) {
        blob_last = @intCast(idx);
    }
    blobs.?[idx] = blobs.?[blob_len - 1];
    blob_len -= 1;
    blobRelease(e);
}
export fn if_blob_revoke(url: ?[*:0]const u8) callconv(.c) c_int {
    blobLock();
    defer blobUnlock();
    const idx = blobFind(blobKey(url)) orelse return abi.ERR_NOT_FOUND;
    blobRemoveAt(idx);
    return abi.OK;
}
fn blobIndexCmp(a: ?*const anyopaque, b: ?*const anyopaque) callconv(.c) c_int {
    const ia: *const usize = @ptrCast(@alignCast(a.?));
    const ib: *const usize = @ptrCast(@alignCast(b.?));
    const ca = blobs.?[ia.*].created;
    const cb = blobs.?[ib.*].created;
    if (ca < cb) return -1;
    if (ca > cb) return 1;
    if (ia.* < ib.*) return -1;
    if (ia.* > ib.*) return 1;
    return 0;
}
fn blobEvictSorted(max_bytes: usize, origin: ?[]const u8) usize {
    blobLock();
    if (blob_len == 0) {
        blobUnlock();
        return 0;
    }
    var total: usize = 0;
    if (origin) |org| {
        var agg_count: usize = 0;
        if (!blobAggGet(org, &agg_count, &total)) {
            for (0..blob_len) |i| {
                if (ciEq(abi.sliceZ(blobs.?[i].origin), org)) total += blobs.?[i].len;
            }
        }
    } else {
        total = blob_bytes;
    }
    if (total <= max_bytes) {
        blobUnlock();
        return 0;
    }
    const idx_mem = c.malloc(blob_len * @sizeOf(usize)) orelse {
        blobUnlock();
        return 0;
    };
    defer c.free(idx_mem);
    const mark_mem = c.malloc(blob_len) orelse {
        blobUnlock();
        return 0;
    };
    defer c.free(mark_mem);
    const removed_mem = c.malloc(blob_len * @sizeOf(*BlobEntry)) orelse {
        blobUnlock();
        return 0;
    };
    defer c.free(removed_mem);
    const idx: [*]usize = @ptrCast(@alignCast(idx_mem));
    const mark: [*]u8 = @ptrCast(mark_mem);
    const removed_list: [*]*BlobEntry = @ptrCast(@alignCast(removed_mem));
    _ = c.memset(mark, 0, blob_len);
    var cand: usize = 0;
    for (0..blob_len) |i| {
        if (origin) |org| {
            if (!ciEq(abi.sliceZ(blobs.?[i].origin), org)) continue;
        }
        idx[cand] = i;
        cand += 1;
    }
    if (cand > 1) qsort(idx, cand, @sizeOf(usize), blobIndexCmp);
    var removed: usize = 0;
    var left = total;
    for (0..cand) |k| {
        if (left <= max_bytes) break;
        const i = idx[k];
        mark[i] = 1;
        left -= @min(left, blobs.?[i].len);
    }
    var write: usize = 0;
    for (0..blob_len) |i| {
        const e = blobs.?[i];
        if (mark[i] != 0) {
            removed_list[removed] = e;
            removed += 1;
            blob_bytes -= e.len;
            blobAggSub(abi.sliceZ(e.origin), e.len);
        } else {
            blobs.?[write] = e;
            write += 1;
        }
    }
    blob_len = write;
    blob_last = -1;
    blobCompactLocked();
    blobUnlock();
    for (0..removed) |i| blobRelease(removed_list[i]);
    return removed;
}
export fn if_blob_count() callconv(.c) usize {
    blobLock();
    defer blobUnlock();
    return blob_len;
}
export fn if_blob_clear() callconv(.c) void {
    blobLock();
    defer blobUnlock();
    var i: usize = 0;
    while (i < blob_len) : (i += 1) blobRelease(blobs.?[i]);
    blob_len = 0;
    blob_bytes = 0;
    blob_last = -1;
    blobAggReset();
    blobCompactLocked();
}

fn mimeForPath(path_in: []const u8) [*:0]const u8 {
    var path = path_in;
    if (indexOf(path, "?")) |q| path = path[0..q];
    if (indexOf(path, "#")) |h| path = path[0..h];
    const dot = blk: {
        var i = path.len;
        while (i > 0) {
            i -= 1;
            if (path[i] == '.') break :blk i;
            if (path[i] == '/') break :blk path.len;
        }
        break :blk path.len;
    };
    if (dot >= path.len) return "application/octet-stream";
    if (dot == 0 or path[dot - 1] == '/') return "application/octet-stream";
    const ext = path[dot + 1 ..];
    const table = [_]struct { e: []const u8, m: [*:0]const u8 }{
        .{ .e = "html", .m = "text/html" }, .{ .e = "htm", .m = "text/html" },
        .{ .e = "css", .m = "text/css" }, .{ .e = "js", .m = "text/javascript" },
        .{ .e = "mjs", .m = "text/javascript" }, .{ .e = "json", .m = "application/json" },
        .{ .e = "txt", .m = "text/plain" }, .{ .e = "md", .m = "text/markdown" },
        .{ .e = "xml", .m = "application/xml" }, .{ .e = "svg", .m = "image/svg+xml" },
        .{ .e = "png", .m = "image/png" }, .{ .e = "jpg", .m = "image/jpeg" },
        .{ .e = "jpeg", .m = "image/jpeg" }, .{ .e = "gif", .m = "image/gif" },
        .{ .e = "webp", .m = "image/webp" }, .{ .e = "avif", .m = "image/avif" },
        .{ .e = "ico", .m = "image/x-icon" }, .{ .e = "pdf", .m = "application/pdf" },
        .{ .e = "mp3", .m = "audio/mpeg" }, .{ .e = "wav", .m = "audio/wav" },
        .{ .e = "ogg", .m = "audio/ogg" }, .{ .e = "mp4", .m = "video/mp4" },
        .{ .e = "webm", .m = "video/webm" }, .{ .e = "zip", .m = "application/zip" },
        .{ .e = "wasm", .m = "application/wasm" }, .{ .e = "woff", .m = "font/woff" },
        .{ .e = "woff2", .m = "font/woff2" }, .{ .e = "ttf", .m = "font/ttf" },
        .{ .e = "otf", .m = "font/otf" }, .{ .e = "csv", .m = "text/csv" },
        .{ .e = "m4a", .m = "audio/mp4" }, .{ .e = "aac", .m = "audio/aac" },
        .{ .e = "flac", .m = "audio/flac" }, .{ .e = "opus", .m = "audio/opus" },
        .{ .e = "mov", .m = "video/quicktime" }, .{ .e = "mkv", .m = "video/x-matroska" },
        .{ .e = "avi", .m = "video/x-msvideo" }, .{ .e = "epub", .m = "application/epub+zip" },
        .{ .e = "docx", .m = "application/vnd.openxmlformats-officedocument.wordprocessingml.document" },
        .{ .e = "xlsx", .m = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" },
        .{ .e = "pptx", .m = "application/vnd.openxmlformats-officedocument.presentationml.presentation" },
        .{ .e = "odt", .m = "application/vnd.oasis.opendocument.text" },
        .{ .e = "webmanifest", .m = "application/manifest+json" },
        .{ .e = "bmp", .m = "image/bmp" }, .{ .e = "tif", .m = "image/tiff" },
        .{ .e = "tiff", .m = "image/tiff" }, .{ .e = "heic", .m = "image/heic" },
        .{ .e = "heif", .m = "image/heif" }, .{ .e = "tar", .m = "application/x-tar" },
        .{ .e = "gz", .m = "application/gzip" }, .{ .e = "bz2", .m = "application/x-bzip2" },
        .{ .e = "xz", .m = "application/x-xz" }, .{ .e = "7z", .m = "application/x-7z-compressed" },
        .{ .e = "rar", .m = "application/vnd.rar" }, .{ .e = "ics", .m = "text/calendar" },
        .{ .e = "vcf", .m = "text/vcard" }, .{ .e = "xhtml", .m = "application/xhtml+xml" },
        .{ .e = "rss", .m = "application/rss+xml" }, .{ .e = "atom", .m = "application/atom+xml" },
        .{ .e = "dmg", .m = "application/x-apple-diskimage" }, .{ .e = "iso", .m = "application/x-iso9660-image" },
        .{ .e = "apk", .m = "application/vnd.android.package-archive" },
        .{ .e = "ipa", .m = "application/octet-stream" }, .{ .e = "xpi", .m = "application/x-xpinstall" },
        .{ .e = "crx", .m = "application/x-chrome-extension" },
    };
    for (table) |t| if (ciEq(ext, t.e)) return t.m;
    return "application/octet-stream";
}
export fn if_mime_for_path(path: ?[*:0]const u8) callconv(.c) [*:0]const u8 {
    return mimeForPath(abi.sliceZ(path));
}

fn fileUrlToPath(url: []const u8, out: *abi.Buf) c_int {
    var rest = url;
    if (startsCi(rest, "file://")) {
        rest = rest[7..];
        if (rest.len > 0 and rest[0] != '/') {
            const slash = indexOf(rest, "/") orelse rest.len;
            const host = rest[0..slash];
            if (!ciEq(host, "localhost") and host.len != 0) return abi.ERR_UNSUPPORTED;
            rest = if (slash < rest.len) rest[slash..] else "/";
        }
    } else if (startsCi(rest, "file:")) {
        rest = rest[5..];
    }
    var path = rest;
    if (indexOf(path, "?")) |q| path = path[0..q];
    if (indexOf(path, "#")) |h| path = path[0..h];
    if (path.len >= 3 and path[0] == '/' and path[2] == ':' and ((path[1] >= 'A' and path[1] <= 'Z') or (path[1] >= 'a' and path[1] <= 'z'))) {
        path = path[1..];
    }
    const is_drive = path.len >= 2 and ((path[0] >= 'A' and path[0] <= 'Z') or (path[0] >= 'a' and path[0] <= 'z')) and path[1] == ':';
    if (path.len == 0) path = "/";
    if (path[0] != '/' and !is_drive) {
        const prc = if_buf_append_char(out, '/');
        if (prc != abi.OK) return prc;
    }
    const rc = percentDecode(out, path, false);
    if (rc != abi.OK) return rc;
    if (out.data) |d| {
        for (d[0..out.len]) |ch| if (ch < 0x20 or ch == 0x7f) return abi.ERR_INVALID;
    }
    return abi.OK;
}
fn isDirPath(path_z: [*:0]const u8) bool {
    const dir = opendir(path_z) orelse return false;
    _ = closedir(dir);
    return true;
}
fn dirEntryName(ent: *anyopaque) ?[]const u8 {
    const base: [*]const u8 = @ptrCast(ent);
    const off: ?usize = switch (builtin.os.tag) {
        .macos, .ios, .tvos, .watchos, .visionos => 21,
        .linux => 19,
        .freebsd, .openbsd, .illumos => 20,
        .netbsd => 12,
        .windows => 8,
        else => null,
    };
    const offset = off orelse return null;
    const name_ptr: [*:0]const u8 = @ptrCast(base + offset);
    var n: usize = 0;
    while (n <= 255 and name_ptr[n] != 0) n += 1;
    if (n == 0 or n > 255) return null;
    return name_ptr[0..n];
}
fn readFileInto(path_z: [*:0]const u8, out: *abi.Buf, max_bytes: usize) c_int {
    const fp = c.fopen(path_z, "rb") orelse return abi.ERR_NOT_FOUND;
    defer _ = c.fclose(fp);
    while (true) {
        var chunk: [32768]u8 = undefined;
        const n = c.fread(&chunk, 1, chunk.len, fp);
        if (n > 0) {
            if (out.len > max_bytes or n > max_bytes - out.len) return abi.ERR_INVALID;
            const rc = if_buf_append(out, &chunk, n);
            if (rc != abi.OK) return rc;
        }
        if (n < chunk.len) break;
    }
    return abi.OK;
}
fn percentEncodePath(out: *abi.Buf, s: []const u8) c_int {
    const hex = "0123456789ABCDEF";
    for (s) |ch| {
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '/' or ch == '-' or ch == '.' or ch == '_' or ch == '~' or ch == ':' or ch >= 0x80;
        var rc: c_int = abi.OK;
        if (ok) {
            rc = if_buf_append_char(out, ch);
        } else {
            rc = if_buf_append_char(out, '%');
            if (rc == abi.OK) rc = if_buf_append_char(out, hex[ch >> 4]);
            if (rc == abi.OK) rc = if_buf_append_char(out, hex[ch & 15]);
        }
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn listDirHtml(path: []const u8, path_z: [*:0]const u8, out: *abi.Buf) c_int {
    var rc = bufZ(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title>Index of ");
    if (rc == abi.OK) rc = escHtml(out, path);
    if (rc == abi.OK) rc = bufZ(out, "</title></head><body><h1>Index of ");
    if (rc == abi.OK) rc = escHtml(out, path);
    if (rc == abi.OK) rc = bufZ(out, "</h1><ul>");
    if (rc != abi.OK) return rc;
    if (path.len > 1) {
        var parent = path;
        while (parent.len > 1 and parent[parent.len - 1] == '/') parent = parent[0 .. parent.len - 1];
        var slash = parent.len;
        while (slash > 0 and parent[slash - 1] != '/') slash -= 1;
        parent = if (slash <= 1) "/" else parent[0 .. slash - 1];
        rc = bufZ(out, "<li><a href=\"file://");
        if (rc == abi.OK) rc = percentEncodePath(out, parent);
        if (rc == abi.OK) rc = bufZ(out, "/\">../</a></li>");
        if (rc != abi.OK) return rc;
    }
    var pass: usize = 0;
    while (pass < 2) : (pass += 1) {
        const dir = opendir(path_z) orelse return abi.ERR_IO;
        defer _ = closedir(dir);
        var listed: usize = 0;
        while (readdir(dir)) |ent| {
            if (listed >= 10000 or out.len > 8388608) break;
            listed += 1;
            const name = dirEntryName(ent) orelse continue;
            if (ciEq(name, ".") or ciEq(name, "..")) continue;
            var full: abi.Buf = undefined;
            if_buf_init(&full);
            defer if_buf_free(&full);
            rc = bufStr(&full, path);
            if (rc == abi.OK and (path.len == 0 or path[path.len - 1] != '/')) rc = if_buf_append_char(&full, '/');
            if (rc == abi.OK) rc = bufStr(&full, name);
            if (rc == abi.OK) rc = if_buf_append_char(&full, 0);
            if (rc != abi.OK) return rc;
            const is_dir = isDirPath(@ptrCast(full.data.?));
            if ((pass == 0) != is_dir) continue;
            rc = bufZ(out, "<li><a href=\"file://");
            if (rc == abi.OK) rc = percentEncodePath(out, full.data.?[0 .. full.len - 1]);
            if (rc == abi.OK and is_dir) rc = if_buf_append_char(out, '/');
            if (rc == abi.OK) rc = bufZ(out, "\">");
            if (rc == abi.OK) rc = escHtml(out, name);
            if (rc == abi.OK and is_dir) rc = if_buf_append_char(out, '/');
            if (rc == abi.OK) rc = bufZ(out, "</a></li>");
            if (rc != abi.OK) return rc;
        }
    }
    return bufZ(out, "</ul></body></html>");
}
export fn if_file_url_read(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf) callconv(.c) c_int {
    const body = body_out orelse return abi.ERR_INVALID;
    var path_buf: abi.Buf = undefined;
    if_buf_init(&path_buf);
    defer if_buf_free(&path_buf);
    var rc = fileUrlToPath(abi.sliceZ(url), &path_buf);
    if (rc != abi.OK) return rc;
    rc = if_buf_append_char(&path_buf, 0);
    if (rc != abi.OK) return rc;
    const path = path_buf.data.?[0 .. path_buf.len - 1];
    const path_z: [*:0]const u8 = @ptrCast(path_buf.data.?);
    if (isDirPath(path_z)) {
        if (mime_out) |m| {
            rc = bufZ(m, "text/html;charset=utf-8");
            if (rc != abi.OK) return rc;
        }
        return listDirHtml(path, path_z, body);
    }
    if (mime_out) |m| {
        rc = bufZ(m, mimeForPath(path));
        if (rc != abi.OK) return rc;
    }
    return readFileInto(path_z, body, 128 * 1024 * 1024);
}

export fn if_about_page(url: ?[*:0]const u8, out_html: ?*abi.Buf) callconv(.c) c_int {
    const out = out_html orelse return abi.ERR_INVALID;
    var name = abi.sliceZ(url);
    if (startsCi(name, "about:")) name = name[6..];
    if (indexOf(name, "?")) |q| name = name[0..q];
    if (indexOf(name, "#")) |h| name = name[0..h];
    name = trim(name);
    if (name.len == 0 or ciEq(name, "blank")) return bufZ(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title></title></head><body></body></html>");
    const pages = [_]struct { n: []const u8, t: [*:0]const u8, b: [*:0]const u8 }{
        .{ .n = "version", .t = "About Illca", .b = "<h1>Illca</h1><p>Version 0.1.0-alpha.1</p><p>Browser engine written from scratch.</p>" },
        .{ .n = "illca", .t = "About Illca", .b = "<h1>Illca</h1><p>Version 0.1.0-alpha.1</p>" },
        .{ .n = "home", .t = "Home", .b = "<h1>Illca</h1>" },
        .{ .n = "newtab", .t = "New Tab", .b = "<h1>Illca</h1>" },
        .{ .n = "settings", .t = "Settings", .b = "<h1>Settings</h1>" },
        .{ .n = "config", .t = "Config", .b = "<h1>Config</h1>" },
        .{ .n = "downloads", .t = "Downloads", .b = "<h1>Downloads</h1><div id=\"downloads\"></div>" },
        .{ .n = "history", .t = "History", .b = "<h1>History</h1>" },
        .{ .n = "bookmarks", .t = "Bookmarks", .b = "<h1>Bookmarks</h1>" },
        .{ .n = "extensions", .t = "Extensions", .b = "<h1>Extensions</h1>" },
        .{ .n = "memory", .t = "Memory", .b = "<h1>Memory</h1>" },
        .{ .n = "net-internals", .t = "Network Internals", .b = "<h1>Network Internals</h1>" },
        .{ .n = "certificate-transparency", .t = "Certificate Transparency", .b = "<h1>Certificate Transparency</h1>" },
        .{ .n = "gpu", .t = "GPU", .b = "<h1>GPU</h1>" },
        .{ .n = "crash", .t = "Crash", .b = "<h1>Aw, Snap!</h1>" },
        .{ .n = "srcdoc", .t = "", .b = "" },
    };
    for (pages) |p| {
        if (ciEq(name, p.n)) {
            var rc = bufZ(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title>");
            if (rc == abi.OK) rc = bufZ(out, p.t);
            if (rc == abi.OK) rc = bufZ(out, "</title></head><body>");
            if (rc == abi.OK) rc = bufZ(out, p.b);
            if (rc == abi.OK) rc = bufZ(out, "</body></html>");
            return rc;
        }
    }
    var rc = bufZ(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title>About</title></head><body><h1>about:");
    if (rc == abi.OK) rc = escHtml(out, name);
    if (rc == abi.OK) rc = bufZ(out, "</h1><p>This about page is not available.</p></body></html>");
    return rc;
}

export fn if_view_source_wrap(source_url: ?[*:0]const u8, source: ?[*]const u8, len: usize, out_html: ?*abi.Buf) callconv(.c) c_int {
    const out = out_html orelse return abi.ERR_INVALID;
    if (len > 67108864) return abi.ERR_INVALID;
    var rc = bufZ(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title>view-source:");
    if (rc == abi.OK) rc = escHtml(out, abi.sliceZ(source_url));
    if (rc == abi.OK) rc = bufZ(out, "</title><style>body{font-family:monospace;white-space:pre-wrap;word-break:break-all}</style></head><body><pre>");
    if (rc != abi.OK) return rc;
    if (len > 0) {
        const s = source orelse return abi.ERR_INVALID;
        rc = escHtml(out, s[0..len]);
        if (rc != abi.OK) return rc;
    }
    return bufZ(out, "</pre></body></html>");
}
export fn if_view_source_inner(url: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const s = abi.sliceZ(url);
    if (!startsCi(s, "view-source:")) return abi.ERR_INVALID;
    const inner = s[12..];
    if (inner.len == 0 or startsCi(inner, "view-source:")) return abi.ERR_INVALID;
    return bufStr(o, inner);
}

pub const DL_QUEUED: c_int = 0;
pub const DL_ACTIVE: c_int = 1;
pub const DL_PAUSED: c_int = 2;
pub const DL_COMPLETE: c_int = 3;
pub const DL_FAILED: c_int = 4;
pub const DL_CANCELED: c_int = 5;

const Download = struct {
    id: c_int,
    url: [*:0]u8,
    filename: [*:0]u8,
    dest_path: [*:0]u8,
    mime: [*:0]u8,
    state: c_int,
    received: i64,
    total: i64,
    started: i64,
    finished: i64,
    err: [*:0]u8,
    name_locked: bool = false,
    etag: [*:0]u8 = @ptrCast(@constCast("")),
    last_modified: [*:0]u8 = @ptrCast(@constCast("")),
    stream_fp: ?*anyopaque = null,
    running: bool = false,
    refs: i32 = 1,
    lock_word: u32 = 0,
    cancel_requested: bool = false,
    pause_requested: bool = false,
    erased: bool = false,
    cancel_word: i32 = 0,
    stream_io_busy: bool = false,
    tor_blocked: bool = false,
    dangerous: bool = false,
    danger_accepted: bool = false,
    updated: i64 = 0,
};
const DL_ERR_DANGER: c_int = -22;
var dl_version: u64 = 0;
fn dlBumpVersion() void {
    _ = @atomicRmw(u64, &dl_version, .Add, 1, .acq_rel);
}
export fn if_download_version() callconv(.c) u64 {
    return @atomicLoad(u64, &dl_version, .acquire);
}
fn dlTorEnvOn() bool {
    const v = c.getenv("IF_TOR") orelse return false;
    return c.strcmp(v, "1") == 0 or c.strcasecmp(v, "true") == 0 or c.strcasecmp(v, "on") == 0;
}
fn dlUrlIsOnion(url: []const u8) bool {
    var rest = url;
    if (indexOf(rest, "://")) |i| rest = rest[i + 3 ..];
    if (indexOf(rest, "@")) |i| rest = rest[i + 1 ..];
    var end: usize = 0;
    while (end < rest.len and rest[end] != '/' and rest[end] != '?' and rest[end] != '#' and rest[end] != ':') : (end += 1) {}
    var host = rest[0..end];
    if (host.len > 0 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    return host.len > 6 and ciEq(host[host.len - 6 ..], ".onion");
}
fn dlNameDangerous(name: []const u8) bool {
    var bi: usize = 0;
    while (bi + 2 < name.len) : (bi += 1) {
        if (name[bi] == 0xe2 and name[bi + 1] == 0x80 and (name[bi + 2] == 0xaa or name[bi + 2] == 0xab or name[bi + 2] == 0xac or name[bi + 2] == 0xad or name[bi + 2] == 0xae)) return true;
    }
    var dot: ?usize = null;
    var i: usize = 0;
    while (i < name.len) : (i += 1) {
        if (name[i] == '.') {
            if (dot != null) {
                const mid = name[dot.? + 1 .. i];
                const docs = [_][]const u8{ "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "jpg", "jpeg", "png", "gif", "zip" };
                for (docs) |d| {
                    if (ciEq(mid, d)) {
                        const tail = name[i + 1 ..];
                        const execs = [_][]const u8{ "exe", "msi", "bat", "cmd", "scr", "com", "pif", "lnk", "url", "apk", "dmg", "pkg", "deb", "rpm", "jar", "ps1", "vbs", "js", "jse", "wsf", "hta", "sh", "appimage" };
                        for (execs) |e| if (ciEq(tail, e)) return true;
                    }
                }
            }
            dot = i;
        }
    }
    const d = dot orelse return false;
    if (d + 1 >= name.len) return false;
    const ext = name[d + 1 ..];
    const execs = [_][]const u8{ "exe", "msi", "bat", "cmd", "scr", "com", "pif", "lnk", "url", "apk", "dmg", "pkg", "deb", "rpm", "jar", "ps1", "vbs", "jse", "wsf", "hta", "appimage", "msix", "appx" };
    for (execs) |e| if (ciEq(ext, e)) return true;
    return false;
}
fn dlEntryLock(d: *Download) void {
    var spins: u32 = 0;
    var rounds: u32 = 0;
    while (@atomicRmw(u32, &d.lock_word, .Xchg, 1, .acquire) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            rounds += 1;
            if (rounds >= 64) {
                rounds = 0;
                var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 50000 };
                _ = nanosleep(&ts, null);
            } else if (comptime builtin.os.tag != .windows) {
                _ = sched_yield();
            }
        }
    }
}
fn dlEntryUnlock(d: *Download) void {
    @atomicStore(u32, &d.lock_word, 0, .release);
}
fn dlEntryTryLock(d: *Download) bool {
    return @atomicRmw(u32, &d.lock_word, .Xchg, 1, .acquire) == 0;
}
fn dlRelease(d: *Download) void {
    if (@atomicRmw(i32, &d.refs, .Sub, 1, .acq_rel) == 1) {
        if (d.stream_fp) |fp| _ = c.fclose(fp);
        c.free(d.etag);
        c.free(d.last_modified);
        c.free(d.url);
        c.free(d.filename);
        c.free(d.dest_path);
        c.free(d.mime);
        c.free(d.err);
        c.free(d);
    }
}
fn dlLookupRetain(id: c_int) ?*Download {
    dlLock();
    defer dlUnlock();
    const idx = dlFind(id) orelse return null;
    const d = downloads.?[idx];
    _ = @atomicRmw(i32, &d.refs, .Add, 1, .acq_rel);
    return d;
}
fn dlSetState(d: *Download, state: c_int) void {
    dlEntryLock(d);
    d.state = state;
    dlEntryUnlock(d);
}
fn dlFlags(d: *Download) struct { cancel: bool, pause: bool, state: c_int } {
    dlEntryLock(d);
    defer dlEntryUnlock(d);
    return .{ .cancel = d.cancel_requested, .pause = d.pause_requested, .state = d.state };
}
var downloads: ?[*]*Download = null;
var dl_len: usize = 0;
var dl_cap: usize = 0;
var dl_next_id: c_int = 1;
var dl_lock_word: u32 = 0;
fn dlLock() void {
    var spins: u32 = 0;
    var rounds: u32 = 0;
    while (@atomicRmw(u32, &dl_lock_word, .Xchg, 1, .acquire) != 0) {
        spins += 1;
        if (spins > 1000) {
            spins = 0;
            rounds += 1;
            if (rounds >= 64) {
                rounds = 0;
                var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 50000 };
                _ = nanosleep(&ts, null);
            } else if (comptime builtin.os.tag != .windows) {
                _ = sched_yield();
            }
        }
    }
}
fn dlUnlock() void {
    @atomicStore(u32, &dl_lock_word, 0, .release);
}
fn dlTryLock() bool {
    return @atomicRmw(u32, &dl_lock_word, .Xchg, 1, .acquire) == 0;
}

fn dlFind(id: c_int) ?usize {
    var i: usize = 0;
    while (i < dl_len) : (i += 1) if (downloads.?[i].id == id) return i;
    return null;
}
fn sanitizeFilename(name: []const u8, out: *abi.Buf) c_int {
    var base = name;
    var i = base.len;
    while (i > 0) {
        i -= 1;
        if (base[i] == '/' or base[i] == '\\') {
            base = base[i + 1 ..];
            break;
        }
    }
    if (indexOf(base, "?")) |q| base = base[0..q];
    if (indexOf(base, "#")) |h| base = base[0..h];
    var tmp: abi.Buf = undefined;
    if_buf_init(&tmp);
    defer if_buf_free(&tmp);
    var rc = percentDecode(&tmp, base, false);
    if (rc != abi.OK) return rc;
    var decoded: []const u8 = if (tmp.data) |d| d[0..tmp.len] else "";
    while (decoded.len > 0 and (decoded[0] == ' ' or decoded[0] == '.')) decoded = decoded[1..];
    while (decoded.len > 0 and (decoded[decoded.len - 1] == ' ' or decoded[decoded.len - 1] == '.')) decoded = decoded[0 .. decoded.len - 1];
    if (decoded.len == 0) return bufZ(out, "download");
    var clean: abi.Buf = undefined;
    if_buf_init(&clean);
    defer if_buf_free(&clean);
    for (decoded) |ch| {
        const bad = ch < 0x20 or ch == 0x7f or ch == '/' or ch == '\\' or ch == ':' or ch == '*' or ch == '?' or ch == '"' or ch == '<' or ch == '>' or ch == '|';
        rc = if_buf_append_char(&clean, if (bad) '_' else ch);
        if (rc != abi.OK) return rc;
    }
    var name_s: []const u8 = if (clean.data) |d| d[0..clean.len] else "";
    while (name_s.len > 0 and (name_s[name_s.len - 1] == ' ' or name_s[name_s.len - 1] == '.')) name_s = name_s[0 .. name_s.len - 1];
    if (name_s.len == 0) return bufZ(out, "download");
    const dot = indexOf(name_s, ".") orelse name_s.len;
    const stem = name_s[0..dot];
    const reserved = [_][]const u8{ "CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9" };
    var is_reserved = false;
    for (reserved) |r| if (ciEq(stem, r)) {
        is_reserved = true;
    };
    if (is_reserved) {
        rc = if_buf_append_char(out, '_');
        if (rc != abi.OK) return rc;
    }
    const max_len: usize = 200;
    if (name_s.len <= max_len) return bufStr(out, name_s);
    var ext_start = name_s.len;
    var j = name_s.len;
    while (j > 0) {
        j -= 1;
        if (name_s[j] == '.') {
            ext_start = j;
            break;
        }
    }
    const ext = if (ext_start < name_s.len and name_s.len - ext_start <= 16) name_s[ext_start..] else "";
    var keep = max_len - ext.len;
    while (keep > 0 and (name_s[keep] & 0xC0) == 0x80) keep -= 1;
    rc = bufStr(out, name_s[0..keep]);
    if (rc == abi.OK) rc = bufStr(out, ext);
    return rc;
}
export fn if_download_sanitize_filename(name: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    return sanitizeFilename(abi.sliceZ(name), o);
}
fn dispositionParam(header: []const u8, name: []const u8, out: *abi.Buf) bool {
    var pos: usize = 0;
    while (pos < header.len) {
        var end = pos;
        var in_quote = false;
        while (end < header.len) {
            if (header[end] == '\\' and in_quote) {
                end = @min(end + 2, header.len);
                continue;
            }
            if (header[end] == '"') in_quote = !in_quote;
            if (header[end] == ';' and !in_quote) break;
            end += 1;
        }
        const part = trim(header[pos..end]);
        pos = if (end < header.len) end + 1 else end;
        if (indexOf(part, "=")) |eq_at| {
            const key = trim(part[0..eq_at]);
            if (!ciEq(key, name)) continue;
            var value = trim(part[eq_at + 1 ..]);
            if (value.len >= 2 and value[0] == '"' and value[value.len - 1] == '"') {
                value = value[1 .. value.len - 1];
                var i: usize = 0;
                while (i < value.len) : (i += 1) {
                    if (value[i] == '\\' and i + 1 < value.len) {
                        i += 1;
                        if (if_buf_append_char(out, value[i]) != abi.OK) return false;
                    } else {
                        if (if_buf_append_char(out, value[i]) != abi.OK) return false;
                    }
                }
                return out.len > 0;
            }
            return bufStr(out, value) == abi.OK and out.len > 0;
        }
    }
    return false;
}
export fn if_download_filename_from_disposition(header: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const h = abi.sliceZ(header);
    if (h.len == 0) return abi.ERR_INVALID;
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    var star: abi.Buf = undefined;
    if_buf_init(&star);
    defer if_buf_free(&star);
    if (dispositionParam(h, "filename*", &star)) {
        const star_s: []const u8 = if (star.data) |d| d[0..star.len] else "";
        var value = star_s;
        if (indexOf(value, "'")) |first_quote| {
            const charset = value[0..first_quote];
            const rest = value[first_quote + 1 ..];
            if (indexOf(rest, "'")) |second_quote| {
                if (ciEq(charset, "utf-8") or ciEq(charset, "utf8")) {
                    value = rest[second_quote + 1 ..];
                    var decoded: abi.Buf = undefined;
                    if_buf_init(&decoded);
                    defer if_buf_free(&decoded);
                    if (percentDecode(&decoded, value, false) != abi.OK) return abi.ERR_PARSE;
                    const decoded_s: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
                    return sanitizeFilename(decoded_s, o);
                }
            }
        }
        return sanitizeFilename(value, o);
    }
    if (dispositionParam(h, "filename", &raw)) {
        const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
        return sanitizeFilename(raw_s, o);
    }
    return abi.ERR_NOT_FOUND;
}
fn partPath(d: *Download, out: *abi.Buf) c_int {
    dlEntryLock(d);
    const dest_copy = abi.dupeZ(d.dest_path);
    dlEntryUnlock(d);
    const dest = dest_copy orelse return abi.ERR_OOM;
    defer c.free(dest);
    var rc = bufStr(out, abi.sliceZ(dest));
    if (rc == abi.OK) rc = bufZ(out, ".part");
    if (rc == abi.OK) rc = if_buf_append_char(out, 0);
    return rc;
}
fn fileSize(path_z: [*:0]const u8) i64 {
    const fp = c.fopen(path_z, "rb") orelse return -1;
    defer _ = c.fclose(fp);
    if (c.fseek(fp, 0, 2) != 0) return -1;
    return @intCast(c.ftell(fp));
}
fn dlAdoptDispositionName(d: *Download, header: []const u8) void {
    if (d.name_locked) return;
    var name_buf: abi.Buf = undefined;
    if_buf_init(&name_buf);
    defer if_buf_free(&name_buf);
    var header_z: abi.Buf = undefined;
    if_buf_init(&header_z);
    defer if_buf_free(&header_z);
    if (bufStr(&header_z, header) != abi.OK or if_buf_append_char(&header_z, 0) != abi.OK or header_z.data == null) return;
    if (if_download_filename_from_disposition(@ptrCast(header_z.data.?), &name_buf) != abi.OK) return;
    if (name_buf.len == 0) return;
    const dest = abi.sliceZ(d.dest_path);
    var dir_end: usize = 0;
    var i: usize = 0;
    while (i < dest.len) : (i += 1) {
        if (dest[i] == '/') dir_end = i;
    }
    const dir = if (dir_end > 0) dest[0..dir_end] else ".";
    const name_s: []const u8 = name_buf.data.?[0..name_buf.len];
    if (eq(name_s, abi.sliceZ(d.filename))) return;
    var new_dest: abi.Buf = undefined;
    if_buf_init(&new_dest);
    defer if_buf_free(&new_dest);
    if (!dlTryLock()) return;
    dl_registry_exclude = d;
    const unique_rc = uniqueDestEx(dir, name_s, &new_dest, true);
    dl_registry_exclude = null;
    dlUnlock();
    if (unique_rc != abi.OK) return;
    if (if_buf_append_char(&new_dest, 0) != abi.OK or if_buf_append_char(&name_buf, 0) != abi.OK) return;
    const name_copy = abi.dupeZ(@ptrCast(name_buf.data.?)) orelse return;
    const dest_copy = abi.dupeZ(@ptrCast(new_dest.data.?)) orelse {
        c.free(name_copy);
        return;
    };
    c.free(d.filename);
    d.filename = name_copy;
    c.free(d.dest_path);
    d.dest_path = dest_copy;
}
fn dlFinishPart(d: *Download) c_int {
    var part: abi.Buf = undefined;
    if_buf_init(&part);
    defer if_buf_free(&part);
    if (partPath(d, &part) != abi.OK) return abi.ERR_OOM;
    dlEntryLock(d);
    const dest_copy = abi.dupeZ(d.dest_path);
    dlEntryUnlock(d);
    const dest = dest_copy orelse return abi.ERR_OOM;
    defer c.free(dest);
    if (rename(@ptrCast(part.data.?), dest) == 0) return abi.OK;
    _ = c.remove(dest);
    if (rename(@ptrCast(part.data.?), dest) != 0) return abi.ERR_IO;
    return abi.OK;
}
threadlocal var dl_registry_exclude: ?*Download = null;
fn destTakenByRegistry(candidate: []const u8) bool {
    for (0..dl_len) |i| {
        const other = downloads.?[i];
        if (dl_registry_exclude != null and other == dl_registry_exclude.?) continue;
        if (!dlEntryTryLock(other)) return true;
        const taken = eq(abi.sliceZ(other.dest_path), candidate);
        dlEntryUnlock(other);
        if (taken) return true;
    }
    return false;
}
fn uniqueDest(dir: []const u8, filename: []const u8, out: *abi.Buf) c_int {
    return uniqueDestEx(dir, filename, out, false);
}
fn uniqueDestEx(dir: []const u8, filename: []const u8, out: *abi.Buf, check_registry: bool) c_int {
    var attempt: usize = 0;
    while (attempt < 10000) : (attempt += 1) {
        var cand: abi.Buf = undefined;
        if_buf_init(&cand);
        defer if_buf_free(&cand);
        var rc = bufStr(&cand, dir);
        if (rc == abi.OK and dir.len > 0 and dir[dir.len - 1] != '/') rc = if_buf_append_char(&cand, '/');
        if (attempt == 0) {
            if (rc == abi.OK) rc = bufStr(&cand, filename);
        } else {
            const dot = blk: {
                var i = filename.len;
                while (i > 0) {
                    i -= 1;
                    if (filename[i] == '.') break :blk i;
                }
                break :blk filename.len;
            };
            if (rc == abi.OK) rc = bufStr(&cand, filename[0..dot]);
            if (rc == abi.OK) rc = if_buf_appendf(&cand, " (%zu)", attempt);
            if (rc == abi.OK and dot < filename.len) rc = bufStr(&cand, filename[dot..]);
        }
        if (rc != abi.OK) return rc;
        rc = if_buf_append_char(&cand, 0);
        if (rc != abi.OK) return rc;
        var st: [256]u8 align(8) = undefined;
        if (stat(@ptrCast(cand.data.?), &st) != 0 and !(check_registry and destTakenByRegistry(cand.data.?[0 .. cand.len - 1]))) {
            return bufStr(out, cand.data.?[0 .. cand.len - 1]);
        }
    }
    return abi.ERR_IO;
}
fn dlAddInner(url: ?[*:0]const u8, dest_dir: ?[*:0]const u8, suggested_name: ?[*:0]const u8, tor_context: bool, out_id: ?*c_int) c_int {
    const u = url orelse return abi.ERR_INVALID;
    var name_buf: abi.Buf = undefined;
    if_buf_init(&name_buf);
    defer if_buf_free(&name_buf);
    var suggested: []const u8 = if (suggested_name) |p| abi.sliceZ(p) else abi.sliceZ(u);
    if (suggested_name == null) {
        switch (if_scheme_classify(u)) {
            SCHEME_DATA => {
                var mime_buf: abi.Buf = undefined;
                if_buf_init(&mime_buf);
                defer if_buf_free(&mime_buf);
                _ = if_data_url_parse(u, &mime_buf, null);
                const mime_s: []const u8 = if (mime_buf.data) |d| d[0..mime_buf.len] else "";
                suggested = if (startsCi(mime_s, "image/png")) "download.png" else if (startsCi(mime_s, "image/jpeg")) "download.jpg" else if (startsCi(mime_s, "image/gif")) "download.gif" else if (startsCi(mime_s, "image/webp")) "download.webp" else if (startsCi(mime_s, "image/svg")) "download.svg" else if (startsCi(mime_s, "application/pdf")) "download.pdf" else if (startsCi(mime_s, "text/html")) "download.html" else if (startsCi(mime_s, "application/json")) "download.json" else "download.txt";
            },
            SCHEME_BLOB => {
                var mime_buf: abi.Buf = undefined;
                if_buf_init(&mime_buf);
                defer if_buf_free(&mime_buf);
                _ = if_blob_resolve(u, &mime_buf, null);
                const mime_s: []const u8 = if (mime_buf.data) |d| d[0..mime_buf.len] else "";
                suggested = if (startsCi(mime_s, "image/png")) "download.png" else if (startsCi(mime_s, "image/jpeg")) "download.jpg" else if (startsCi(mime_s, "application/pdf")) "download.pdf" else if (startsCi(mime_s, "text/html")) "download.html" else "download";
            },
            else => {},
        }
    }
    var rc = sanitizeFilename(suggested, &name_buf);
    if (rc != abi.OK) return rc;
    rc = if_buf_append_char(&name_buf, 0);
    if (rc != abi.OK) return rc;
    const filename: []const u8 = name_buf.data.?[0 .. name_buf.len - 1];
    var dest_buf: abi.Buf = undefined;
    if_buf_init(&dest_buf);
    defer if_buf_free(&dest_buf);
    const dir: []const u8 = if (dest_dir) |p| abi.sliceZ(p) else ".";
    rc = uniqueDest(dir, filename, &dest_buf);
    if (rc != abi.OK) return rc;
    rc = if_buf_append_char(&dest_buf, 0);
    if (rc != abi.OK) return rc;
    const url_copy = abi.dupeZ(u) orelse return abi.ERR_OOM;
    const filename_copy = abi.dupeZ(@ptrCast(name_buf.data.?)) orelse {
        c.free(url_copy);
        return abi.ERR_OOM;
    };
    const dest_copy = abi.dupeZ(@ptrCast(dest_buf.data.?)) orelse {
        c.free(url_copy);
        c.free(filename_copy);
        return abi.ERR_OOM;
    };
    const mime_copy = abi.dupeZ(mimeForPath(filename)) orelse {
        c.free(url_copy);
        c.free(filename_copy);
        c.free(dest_copy);
        return abi.ERR_OOM;
    };
    const scheme_id = if_scheme_classify(u);
    const network_scheme = scheme_id == SCHEME_HTTP or scheme_id == SCHEME_HTTPS or scheme_id == SCHEME_FTP or scheme_id == SCHEME_FTPS;
    const tor_blocked = network_scheme and (tor_context or dlUrlIsOnion(abi.sliceZ(u)) or dlTorEnvOn());
    const dangerous = dlNameDangerous(filename);
    const err_copy = abi.dupeZ(if (tor_blocked) "tor download blocked: direct transfer would leak" else "") orelse {
        c.free(url_copy);
        c.free(filename_copy);
        c.free(dest_copy);
        c.free(mime_copy);
        return abi.ERR_OOM;
    };
    const etag_copy = abi.dupeZ("") orelse {
        c.free(url_copy);
        c.free(filename_copy);
        c.free(dest_copy);
        c.free(mime_copy);
        c.free(err_copy);
        return abi.ERR_OOM;
    };
    const lm_copy = abi.dupeZ("") orelse {
        c.free(url_copy);
        c.free(filename_copy);
        c.free(dest_copy);
        c.free(mime_copy);
        c.free(err_copy);
        c.free(etag_copy);
        return abi.ERR_OOM;
    };
    const d_mem = c.malloc(@sizeOf(Download)) orelse {
        c.free(url_copy);
        c.free(filename_copy);
        c.free(dest_copy);
        c.free(mime_copy);
        c.free(err_copy);
        c.free(etag_copy);
        c.free(lm_copy);
        return abi.ERR_OOM;
    };
    const d: *Download = @ptrCast(@alignCast(d_mem));
    d.* = .{ .id = 0, .url = url_copy, .filename = filename_copy, .dest_path = dest_copy, .mime = mime_copy, .state = if (tor_blocked) DL_FAILED else DL_QUEUED, .received = 0, .total = -1, .started = 0, .finished = if (tor_blocked) time(null) else 0, .err = err_copy, .name_locked = suggested_name != null and suggested_name.?[0] != 0, .etag = etag_copy, .last_modified = lm_copy, .stream_fp = null, .running = false, .refs = 1, .lock_word = 0, .cancel_requested = false, .pause_requested = false, .cancel_word = 0, .tor_blocked = tor_blocked, .dangerous = dangerous, .danger_accepted = false, .updated = time(null) };
    dlLock();
    if (destTakenByRegistry(abi.sliceZ(d.dest_path))) {
        var alt: abi.Buf = undefined;
        if_buf_init(&alt);
        defer if_buf_free(&alt);
        if (uniqueDestEx(dir, filename, &alt, true) == abi.OK and if_buf_append_char(&alt, 0) == abi.OK) {
            if (abi.dupeZ(@ptrCast(alt.data.?))) |copy| {
                c.free(d.dest_path);
                d.dest_path = copy;
            }
        }
    }
    if (dl_len >= 10000) {
        dlUnlock();
        dlRelease(d);
        return abi.ERR_OOM;
    }
    if (dl_len == dl_cap) {
        const ncap: usize = if (dl_cap == 0) 16 else dl_cap * 2;
        const mem = c.realloc(@ptrCast(downloads), ncap * @sizeOf(*Download)) orelse {
            dlUnlock();
            dlRelease(d);
            return abi.ERR_OOM;
        };
        downloads = @ptrCast(@alignCast(mem));
        dl_cap = ncap;
    }
    d.id = dl_next_id;
    dl_next_id += 1;
    downloads.?[dl_len] = d;
    dl_len += 1;
    if (out_id) |p| p.* = d.id;
    _ = @atomicRmw(i32, &d.refs, .Add, 1, .acq_rel);
    dlUnlock();
    dlBumpVersion();
    if (tor_blocked) dlHistoryAppend(d);
    dlRelease(d);
    return abi.OK;
}
export fn if_download_add(url: ?[*:0]const u8, dest_dir: ?[*:0]const u8, suggested_name: ?[*:0]const u8, out_id: ?*c_int) callconv(.c) c_int {
    return dlAddInner(url, dest_dir, suggested_name, false, out_id);
}
export fn if_download_add_ex(url: ?[*:0]const u8, dest_dir: ?[*:0]const u8, suggested_name: ?[*:0]const u8, tor_context: c_int, out_id: ?*c_int) callconv(.c) c_int {
    return dlAddInner(url, dest_dir, suggested_name, tor_context != 0, out_id);
}
export fn if_download_is_dangerous(id: c_int) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return 0;
    defer dlRelease(d);
    dlEntryLock(d);
    defer dlEntryUnlock(d);
    return if (d.dangerous and !d.danger_accepted) 1 else 0;
}
export fn if_download_accept_danger(id: c_int) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    dlEntryLock(d);
    d.danger_accepted = true;
    if (d.state == DL_FAILED and !d.tor_blocked) d.state = DL_QUEUED;
    d.updated = time(null);
    dlEntryUnlock(d);
    dlBumpVersion();
    return abi.OK;
}
fn writeFile(path_z: [*:0]const u8, data: [*]const u8, len: usize) c_int {
    const fp = c.fopen(path_z, "wb") orelse return abi.ERR_IO;
    defer _ = c.fclose(fp);
    if (len > 0 and c.fwrite(data, 1, len, fp) != len) return abi.ERR_IO;
    return abi.OK;
}
export fn if_download_run(id: c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const entry = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(entry);
    dlEntryLock(entry);
    if (entry.running or entry.erased or entry.state == DL_PAUSED or entry.state == DL_CANCELED) {
        dlEntryUnlock(entry);
        return abi.ERR_INVALID;
    }
    entry.running = true;
    entry.cancel_requested = false;
    entry.pause_requested = false;
    @atomicStore(i32, &entry.cancel_word, 0, .release);
    dlEntryUnlock(entry);
    defer {
        dlEntryLock(entry);
        entry.running = false;
        dlEntryUnlock(entry);
    }
    return dlRunInner(entry, err, errcap);
}

const DlStreamCtx = struct {
    d: *Download,
    resume_from: i64 = 0,
    status: c_int = 0,
    fp: ?*anyopaque = null,
    written: i64 = 0,
    range_total: i64 = -1,
    range_end: u64 = 0,
    declared_len: i64 = -1,
    encoded: bool = false,
    err_rc: c_int = 0,
    mime: *abi.Buf,
};
fn dlHeaderValue(text: [*]const u8, len: usize, name: []const u8, buf: []u8) ?usize {
    var line: usize = 0;
    var first = true;
    while (line < len) {
        var end = line;
        while (end < len and text[end] != '\n') end += 1;
        var n = end - line;
        if (n > 0 and text[line + n - 1] == '\r') n -= 1;
        if (!first and n > name.len and text[line + name.len] == ':' and ciEq(text[line .. line + name.len], name)) {
            var vstart = line + name.len + 1;
            var vend = line + n;
            while (vstart < vend and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
            while (vend > vstart and (text[vend - 1] == ' ' or text[vend - 1] == '\t')) vend -= 1;
            const vlen = vend - vstart;
            if (vlen >= buf.len) return null;
            if (vlen > 0) _ = c.memcpy(buf.ptr, text + vstart, vlen);
            buf[vlen] = 0;
            return vlen;
        }
        first = false;
        if (end >= len) break;
        line = end + 1;
    }
    return null;
}
fn dlParseU64(text: []const u8) ?u64 {
    if (text.len == 0) return null;
    var v: u64 = 0;
    for (text) |ch| {
        if (ch < '0' or ch > '9') return null;
        if (v > 1844674407370955161) return null;
        v = v * 10 + (ch - '0');
    }
    return v;
}
fn dlStreamHeaders(ctx_in: ?*anyopaque, status: c_int, text: [*:0]const u8, len: usize) callconv(.c) c_int {
    const ctx: *DlStreamCtx = @ptrCast(@alignCast(ctx_in.?));
    const d = ctx.d;
    ctx.status = status;
    var buf: [8192]u8 = undefined;
    if (dlHeaderValue(text, len, "location", &buf)) |vlen| {
        if (dlUrlIsOnion(buf[0..vlen])) {
            ctx.err_rc = abi.ERR_UNSUPPORTED;
            return abi.ERR_UNSUPPORTED;
        }
    }
    if (dlHeaderValue(text, len, "content-encoding", &buf)) |vlen| {
        if (!ciEq(buf[0..vlen], "identity")) ctx.encoded = true;
    }
    if (dlHeaderValue(text, len, "content-length", &buf)) |vlen| {
        if (dlParseU64(buf[0..vlen])) |v| {
            if (v <= 9223372036854775807) ctx.declared_len = @intCast(v);
        }
    }
    if (dlHeaderValue(text, len, "content-type", &buf)) |vlen| {
        _ = bufStr(ctx.mime, buf[0..vlen]);
    }
    if (status == 416) {
        if (ctx.resume_from <= 0) {
            ctx.err_rc = abi.ERR_NETWORK;
            return abi.ERR_NETWORK;
        }
        var total_416: i64 = -1;
        var s0: u64 = 0;
        var e0: u64 = 0;
        if (dlHeaderValue(text, len, "content-range", &buf)) |_| {
            _ = if_http_parse_content_range(@ptrCast(&buf), &s0, &e0, &total_416);
        }
        if (total_416 != ctx.resume_from) {
            ctx.err_rc = abi.ERR_NETWORK;
            return abi.ERR_NETWORK;
        }
    } else if (status == 206) {
        var ok = false;
        if (dlHeaderValue(text, len, "content-range", &buf)) |_| {
            var got_start: u64 = 0;
            var got_end: u64 = 0;
            var got_total: i64 = -1;
            if (if_http_parse_content_range(@ptrCast(&buf), &got_start, &got_end, &got_total) == abi.OK and got_start == @as(u64, @intCast(ctx.resume_from)) and got_end >= got_start and (got_total < 0 or got_end <= @as(u64, @intCast(got_total)))) {
                ok = true;
                ctx.range_total = got_total;
                ctx.range_end = got_end;
                if (!ctx.encoded and ctx.declared_len >= 0 and ctx.declared_len != @as(i64, @intCast(got_end - got_start))) ok = false;
            }
        }
        if (!ok) {
            ctx.err_rc = abi.ERR_NETWORK;
            return abi.ERR_NETWORK;
        }
    } else if (status < 200 or status >= 300) {
        ctx.err_rc = abi.ERR_NETWORK;
        return abi.ERR_NETWORK;
    }
    var old_part: abi.Buf = undefined;
    if_buf_init(&old_part);
    defer if_buf_free(&old_part);
    _ = partPath(d, &old_part);
    if (dlHeaderValue(text, len, "content-disposition", &buf)) |vlen| {
        dlEntryLock(d);
        dlAdoptDispositionName(d, buf[0..vlen]);
        dlEntryUnlock(d);
    }
    if (dlHeaderValue(text, len, "etag", &buf)) |_| {
        if (abi.dupeZ(@ptrCast(&buf))) |copy| {
            dlEntryLock(d);
            c.free(d.etag);
            d.etag = copy;
            dlEntryUnlock(d);
        }
    }
    if (dlHeaderValue(text, len, "last-modified", &buf)) |_| {
        if (abi.dupeZ(@ptrCast(&buf))) |copy| {
            dlEntryLock(d);
            c.free(d.last_modified);
            d.last_modified = copy;
            dlEntryUnlock(d);
        }
    }
    var part: abi.Buf = undefined;
    if_buf_init(&part);
    defer if_buf_free(&part);
    if (partPath(d, &part) != abi.OK or part.data == null) {
        ctx.err_rc = abi.ERR_OOM;
        return abi.ERR_OOM;
    }
    if (ctx.resume_from > 0 and old_part.data != null and !eq(abi.sliceZ(@ptrCast(old_part.data.?)), abi.sliceZ(@ptrCast(part.data.?)))) {
        const new_size = fileSize(@ptrCast(part.data.?));
        if (new_size < 0) {
            if (rename(@ptrCast(old_part.data.?), @ptrCast(part.data.?)) != 0) {
                ctx.err_rc = abi.ERR_IO;
                return abi.ERR_IO;
            }
        } else if (new_size != ctx.resume_from) {
            ctx.err_rc = abi.ERR_IO;
            return abi.ERR_IO;
        } else {
            _ = c.remove(@ptrCast(old_part.data.?));
        }
    }
    dlEntryLock(d);
    d.dangerous = dlNameDangerous(abi.sliceZ(d.filename));
    if (status == 206) {
        d.received = ctx.resume_from;
        if (ctx.range_total >= 0) d.total = ctx.range_total;
    } else if (status >= 200 and status < 300) {
        d.received = 0;
        if (!ctx.encoded and ctx.declared_len >= 0) d.total = ctx.declared_len;
    }
    d.updated = time(null);
    dlEntryUnlock(d);
    dlBumpVersion();
    if (status == 416) return abi.OK;
    if (status == 206) {
        const part_size = fileSize(@ptrCast(part.data.?));
        if ((part_size < 0 and ctx.resume_from > 0) or (part_size >= 0 and part_size != ctx.resume_from)) {
            ctx.err_rc = abi.ERR_IO;
            return abi.ERR_IO;
        }
    }
    const fp = c.fopen(@ptrCast(part.data.?), if (status == 206) "ab" else "wb") orelse {
        ctx.err_rc = abi.ERR_IO;
        return abi.ERR_IO;
    };
    ctx.fp = fp;
    return abi.OK;
}
fn dlStreamData(ctx_in: ?*anyopaque, data: [*]const u8, len: usize) callconv(.c) c_int {
    const ctx: *DlStreamCtx = @ptrCast(@alignCast(ctx_in.?));
    if (ctx.status == 416) return abi.OK;
    const fp = ctx.fp orelse return abi.ERR_IO;
    const next_written = ctx.written + @as(i64, @intCast(len));
    if (ctx.status == 206 and !ctx.encoded and next_written > @as(i64, @intCast(ctx.range_end)) - ctx.resume_from) {
        ctx.err_rc = abi.ERR_NETWORK;
        return abi.ERR_NETWORK;
    }
    if (ctx.status != 206 and !ctx.encoded and ctx.declared_len >= 0 and next_written > ctx.declared_len) {
        ctx.err_rc = abi.ERR_NETWORK;
        return abi.ERR_NETWORK;
    }
    if (len > 0 and c.fwrite(data, 1, len, fp) != len) {
        ctx.err_rc = abi.ERR_IO;
        return abi.ERR_IO;
    }
    ctx.written = next_written;
    dlEntryLock(ctx.d);
    ctx.d.received = (if (ctx.status == 206) ctx.resume_from else 0) + ctx.written;
    ctx.d.updated = time(null);
    dlEntryUnlock(ctx.d);
    dlBumpVersion();
    const fl = dlFlags(ctx.d);
    if (fl.cancel or fl.pause) return abi.ERR_INVALID;
    return abi.OK;
}
fn dlHttpStreamRun(d: *Download, url_z: [*:0]const u8, headers_z: [*:0]const u8, resume_from: i64, mime: *abi.Buf, http_written: *bool) c_int {
    var ctx = DlStreamCtx{ .d = d, .resume_from = resume_from, .mime = mime };
    const cfg = DlStreamConfig{ .max_chunk_bytes = 65536, .flags = 1 };
    var status: c_int = 0;
    var ebuf: [256]u8 = undefined;
    ebuf[0] = 0;
    const saved_cancel_flag = if_http_get_cancel_flag();
    if_http_set_cancel_flag(&d.cancel_word);
    var rc = if_http_stream_request(url_z, "GET", headers_z, null, 0, 10, &cfg, dlStreamHeaders, dlStreamData, &ctx, &status, &ebuf, ebuf.len);
    if_http_set_cancel_flag(saved_cancel_flag);
    if (ctx.fp) |fp| {
        _ = c.fclose(fp);
        ctx.fp = null;
    }
    if (ctx.err_rc != 0) rc = ctx.err_rc;
    if (rc != abi.OK) return rc;
    if (ctx.status == 416) {
        dlEntryLock(d);
        d.received = resume_from;
        d.total = resume_from;
        dlEntryUnlock(d);
        rc = dlFinishPart(d);
        http_written.* = rc == abi.OK;
        return rc;
    }
    if (ctx.status == 206) {
        if (!ctx.encoded and ctx.written != @as(i64, @intCast(ctx.range_end)) - resume_from) return abi.ERR_NETWORK;
        if (ctx.encoded and ctx.written == 0 and ctx.range_end > @as(u64, @intCast(resume_from))) return abi.ERR_NETWORK;
        dlEntryLock(d);
        d.received = resume_from + ctx.written;
        d.total = if (ctx.range_total >= 0) ctx.range_total else d.received;
        dlEntryUnlock(d);
        if (ctx.range_total >= 0 and ctx.range_end < @as(u64, @intCast(ctx.range_total))) return abi.ERR_NETWORK;
        rc = dlFinishPart(d);
        http_written.* = rc == abi.OK;
        return rc;
    }
    if (ctx.status >= 200 and ctx.status < 300) {
        dlEntryLock(d);
        d.received = ctx.written;
        d.total = if (!ctx.encoded and ctx.declared_len >= 0) ctx.declared_len else ctx.written;
        dlEntryUnlock(d);
        if (!ctx.encoded and ctx.declared_len >= 0 and ctx.declared_len != ctx.written) return abi.ERR_NETWORK;
        if (ctx.encoded and ctx.declared_len > 0 and ctx.written == 0) return abi.ERR_NETWORK;
        rc = dlFinishPart(d);
        http_written.* = rc == abi.OK;
        return rc;
    }
    return abi.ERR_NETWORK;
}
fn dlRunInner(d: *Download, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    dlEntryLock(d);
    const init_state = d.state;
    const url_copy = abi.dupeZ(d.url);
    const etag_copy = abi.dupeZ(d.etag);
    const lm_copy = abi.dupeZ(d.last_modified);
    dlEntryUnlock(d);
    const url_z = url_copy orelse return abi.ERR_OOM;
    defer c.free(url_z);
    defer c.free(etag_copy);
    defer c.free(lm_copy);
    if (init_state == DL_COMPLETE) return abi.OK;
    if (init_state == DL_CANCELED) return abi.ERR_INVALID;
    {
        dlEntryLock(d);
        const scheme_id = if_scheme_classify(url_z);
        const network_scheme = scheme_id == SCHEME_HTTP or scheme_id == SCHEME_HTTPS or scheme_id == SCHEME_FTP or scheme_id == SCHEME_FTPS;
        const tor_blocked = d.tor_blocked or (network_scheme and (dlUrlIsOnion(abi.sliceZ(url_z)) or dlTorEnvOn()));
        const danger_blocked = d.dangerous and !d.danger_accepted;
        if (tor_blocked) {
            d.tor_blocked = true;
            d.state = DL_FAILED;
            d.finished = time(null);
            d.updated = time(null);
            dlEntryUnlock(d);
            dlBumpVersion();
            dlHistoryAppend(d);
            abi.setErr(err, errcap, "tor download blocked: direct transfer would leak");
            return abi.ERR_UNSUPPORTED;
        }
        if (danger_blocked) {
            d.updated = time(null);
            dlEntryUnlock(d);
            dlBumpVersion();
            abi.setErr(err, errcap, "dangerous download not accepted");
            return DL_ERR_DANGER;
        }
        dlEntryUnlock(d);
    }
    dlEntryLock(d);
    d.state = DL_ACTIVE;
    d.started = time(null);
    d.updated = time(null);
    dlEntryUnlock(d);
    dlBumpVersion();
    var body: abi.Buf = undefined;
    if_buf_init(&body);
    defer if_buf_free(&body);
    var mime: abi.Buf = undefined;
    if_buf_init(&mime);
    defer if_buf_free(&mime);
    var rc: c_int = abi.ERR_UNSUPPORTED;
    var http_written = false;
    switch (if_scheme_classify(url_z)) {
        SCHEME_DATA => rc = if_data_url_parse(url_z, &mime, &body),
        SCHEME_BLOB => rc = if_blob_resolve(url_z, &mime, &body),
        SCHEME_FILE => rc = if (torEnvEnabled()) abi.ERR_UNSUPPORTED else if_file_url_read(url_z, &mime, &body),
        SCHEME_FTP, SCHEME_FTPS => if (torEnvEnabled()) {
            rc = abi.ERR_UNSUPPORTED;
        } else {
            rc = if_ftp_fetch(url_z, &mime, &body, err, errcap);
            if (rc == abi.OK and body.len >= 38) {
                const head: []const u8 = body.data.?[0..@min(body.len, 128)];
                if (indexOf(head, "<title>Index of ") != null) {
                    body.len = 0;
                    abi.setErr(err, errcap, "ftp file not found");
                    rc = abi.ERR_NOT_FOUND;
                }
            }
        },
        SCHEME_HTTP, SCHEME_HTTPS => {
            var part: abi.Buf = undefined;
            if_buf_init(&part);
            defer if_buf_free(&part);
            rc = partPath(d, &part);
            var resume_from: i64 = 0;
            if (rc == abi.OK) {
                const existing = fileSize(@ptrCast(part.data.?));
                if (existing > 0) resume_from = existing;
            }
            var headers: abi.Buf = undefined;
            if_buf_init(&headers);
            defer if_buf_free(&headers);
            if (resume_from > 0) {
                _ = if_buf_appendf(&headers, "Range: bytes=%lld-\r\n", @as(c_longlong, resume_from));
                if (etag_copy != null and abi.sliceZ(etag_copy.?).len > 0) {
                    _ = if_buf_append_str(&headers, "If-Range: ");
                    _ = bufStr(&headers, abi.sliceZ(etag_copy.?));
                    _ = if_buf_append_str(&headers, "\r\n");
                } else if (lm_copy != null and abi.sliceZ(lm_copy.?).len > 0) {
                    _ = if_buf_append_str(&headers, "If-Range: ");
                    _ = bufStr(&headers, abi.sliceZ(lm_copy.?));
                    _ = if_buf_append_str(&headers, "\r\n");
                }
            }
            _ = if_buf_append_char(&headers, 0);
            if (rc == abi.OK) {
                rc = dlHttpStreamRun(d, url_z, @ptrCast(headers.data.?), resume_from, &mime, &http_written);
            }
        },
        else => rc = abi.ERR_UNSUPPORTED,
    }
    if (rc != abi.OK) {
        const fl = dlFlags(d);
        if (fl.cancel or fl.pause) {
            dlEntryLock(d);
            d.state = if (fl.cancel) DL_CANCELED else DL_PAUSED;
            d.finished = time(null);
            const dest_copy = abi.dupeZ(d.dest_path);
            dlEntryUnlock(d);
            if (fl.cancel) {
                if (dest_copy) |dest| {
                    _ = c.remove(dest);
                    var part: abi.Buf = undefined;
                    if_buf_init(&part);
                    defer if_buf_free(&part);
                    if (partPath(d, &part) == abi.OK) _ = c.remove(@ptrCast(part.data.?));
                    c.free(dest);
                }
            } else {
                c.free(dest_copy);
            }
            dlBumpVersion();
            if (fl.cancel) dlHistoryAppend(d);
            abi.setErr(err, errcap, if (fl.cancel) "download canceled" else "download paused");
            return abi.ERR_INVALID;
        }
        dlEntryLock(d);
        d.state = DL_FAILED;
        d.finished = time(null);
        dlEntryUnlock(d);
        const msg: [*:0]const u8 = switch (rc) {
            abi.ERR_NETWORK => "network error during download",
            abi.ERR_NOT_FOUND => "download source not found",
            abi.ERR_UNSUPPORTED => "unsupported download scheme",
            abi.ERR_PARSE => "could not parse download source",
            else => "download transfer failed",
        };
        if (abi.dupeZ(msg)) |copy| {
            dlEntryLock(d);
            c.free(d.err);
            d.err = copy;
            dlEntryUnlock(d);
        }
        dlBumpVersion();
        dlHistoryAppend(d);
        abi.setErr(err, errcap, msg);
        return rc;
    }
    const data_ptr: [*]const u8 = if (body.data) |p| p else @ptrCast("");
    if (!http_written) {
        dlEntryLock(d);
        const dest_copy = abi.dupeZ(d.dest_path);
        dlEntryUnlock(d);
        if (dest_copy) |dest| {
            rc = writeFile(dest, data_ptr, body.len);
            c.free(dest);
        } else rc = abi.ERR_OOM;
    }
    if (rc != abi.OK) {
        dlEntryLock(d);
        d.state = DL_FAILED;
        d.finished = time(null);
        dlEntryUnlock(d);
        if (abi.dupeZ("cannot write download destination")) |copy| {
            dlEntryLock(d);
            c.free(d.err);
            d.err = copy;
            dlEntryUnlock(d);
        }
        dlBumpVersion();
        dlHistoryAppend(d);
        abi.setErr(err, errcap, "cannot write download destination");
        return rc;
    }
    dlEntryLock(d);
    if (!http_written) {
        d.received = @intCast(body.len);
        if (d.total < 0) d.total = @intCast(body.len);
    }
    dlEntryUnlock(d);
    if (mime.len > 0) {
        _ = if_buf_append_char(&mime, 0);
        const copy = abi.dupeZ(@ptrCast(mime.data.?));
        if (copy) |cp| {
            dlEntryLock(d);
            c.free(d.mime);
            d.mime = cp;
            dlEntryUnlock(d);
        }
    }
    dlEntryLock(d);
    d.state = DL_COMPLETE;
    d.finished = time(null);
    d.updated = time(null);
    dlEntryUnlock(d);
    dlBumpVersion();
    dlHistoryAppend(d);
    return abi.OK;
}
export fn if_download_pause(id: c_int) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    dlEntryLock(d);
    if (d.state == DL_ACTIVE or d.state == DL_QUEUED) {
        d.state = DL_PAUSED;
        if (d.running) {
            d.pause_requested = true;
            @atomicStore(i32, &d.cancel_word, 1, .release);
            _ = if_http_cancel_shutdown(&d.cancel_word);
        }
    }
    dlEntryUnlock(d);
    dlBumpVersion();
    return abi.OK;
}
export fn if_download_resume(id: c_int) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    dlEntryLock(d);
    if (d.state == DL_PAUSED or d.state == DL_FAILED) {
        d.state = DL_QUEUED;
        d.pause_requested = false;
        d.cancel_requested = false;
        @atomicStore(i32, &d.cancel_word, 0, .release);
    }
    dlEntryUnlock(d);
    dlBumpVersion();
    return abi.OK;
}
export fn if_download_stream_begin(id: c_int, total_bytes: i64, content_disposition: ?[*:0]const u8, etag: ?[*:0]const u8) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    dlEntryLock(d);
    defer dlEntryUnlock(d);
    if (d.erased or d.state == DL_COMPLETE or d.state == DL_CANCELED or d.stream_io_busy) return abi.ERR_INVALID;
    if (total_bytes < -1) return abi.ERR_INVALID;
    var old_part: abi.Buf = undefined;
    if_buf_init(&old_part);
    defer if_buf_free(&old_part);
    if (bufStr(&old_part, abi.sliceZ(d.dest_path)) == abi.OK and bufZ(&old_part, ".part") == abi.OK) {
        _ = if_buf_append_char(&old_part, 0);
    }
    if (content_disposition) |cd| dlAdoptDispositionName(d, abi.sliceZ(cd));
    var part: abi.Buf = undefined;
    if_buf_init(&part);
    defer if_buf_free(&part);
    if (bufStr(&part, abi.sliceZ(d.dest_path)) != abi.OK or bufZ(&part, ".part") != abi.OK or if_buf_append_char(&part, 0) != abi.OK) return abi.ERR_OOM;
    var existing = fileSize(@ptrCast(part.data.?));
    if (old_part.data != null and !eq(abi.sliceZ(@ptrCast(old_part.data.?)), abi.sliceZ(@ptrCast(part.data.?)))) {
        const old_size = fileSize(@ptrCast(old_part.data.?));
        if (old_size > 0 and existing < 0) {
            if (rename(@ptrCast(old_part.data.?), @ptrCast(part.data.?)) != 0) return abi.ERR_IO;
            existing = fileSize(@ptrCast(part.data.?));
        } else if (old_size > 0 and existing >= 0 and old_size != existing) {
            return abi.ERR_IO;
        } else if (old_size > 0 and existing == old_size) {
            _ = c.remove(@ptrCast(old_part.data.?));
        }
    }
    if (total_bytes >= 0 and existing > total_bytes and (d.state == DL_PAUSED or d.state == DL_FAILED or d.received > 0)) return abi.ERR_IO;
    if (etag) |et| {
        if (abi.dupeZ(et)) |copy| {
            c.free(d.etag);
            d.etag = copy;
        }
    }
    const append = existing > 0 and (d.state == DL_PAUSED or d.state == DL_FAILED or d.received > 0);
    const fp = c.fopen(@ptrCast(part.data.?), if (append) "ab" else "wb") orelse return abi.ERR_IO;
    if (d.stream_fp) |old| _ = c.fclose(old);
    d.stream_fp = fp;
    d.received = if (append) existing else 0;
    d.total = total_bytes;
    d.state = DL_ACTIVE;
    d.started = time(null);
    d.updated = time(null);
    dlBumpVersion();
    return abi.OK;
}
export fn if_download_stream_chunk(id: c_int, data: ?[*]const u8, len: usize) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    dlEntryLock(d);
    if (d.erased or d.state == DL_PAUSED or d.state == DL_CANCELED or d.stream_io_busy) {
        dlEntryUnlock(d);
        return abi.ERR_INVALID;
    }
    const fp = d.stream_fp orelse {
        dlEntryUnlock(d);
        return abi.ERR_INVALID;
    };
    if (len == 0) {
        dlEntryUnlock(d);
        return abi.OK;
    }
    const bytes = data orelse {
        dlEntryUnlock(d);
        return abi.ERR_INVALID;
    };
    if (len > 1073741824 or d.received > 17592186044416) {
        dlEntryUnlock(d);
        return abi.ERR_INVALID;
    }
    if (d.total >= 0 and d.received + @as(i64, @intCast(len)) > d.total) {
        dlEntryUnlock(d);
        return abi.ERR_INVALID;
    }
    d.stream_io_busy = true;
    dlEntryUnlock(d);
    const written = c.fwrite(bytes, 1, len, fp);
    dlEntryLock(d);
    d.stream_io_busy = false;
    if (written == len) d.received += @intCast(len);
    const canceled = d.state == DL_CANCELED;
    if (canceled) {
        if (d.stream_fp) |open_fp| _ = c.fclose(open_fp);
        d.stream_fp = null;
    }
    const dest_copy = if (canceled) abi.dupeZ(d.dest_path) else null;
    dlEntryUnlock(d);
    if (canceled) {
        if (dest_copy) |dest| {
            _ = c.remove(dest);
            c.free(dest);
        }
        var part: abi.Buf = undefined;
        if_buf_init(&part);
        defer if_buf_free(&part);
        if (partPath(d, &part) == abi.OK) _ = c.remove(@ptrCast(part.data.?));
        return abi.ERR_INVALID;
    }
    if (written != len) return abi.ERR_IO;
    dlEntryLock(d);
    d.updated = time(null);
    dlEntryUnlock(d);
    dlBumpVersion();
    return abi.OK;
}
export fn if_download_stream_finish(id: c_int, ok: bool, err_text: ?[*:0]const u8) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    dlEntryLock(d);
    defer dlEntryUnlock(d);
    if (d.stream_io_busy) return abi.ERR_INVALID;
    if (d.stream_fp) |fp| {
        _ = c.fclose(fp);
        d.stream_fp = null;
    }
    d.finished = time(null);
    if (!ok) {
        d.state = DL_FAILED;
        const msg = if (err_text) |e| e else "download transfer failed";
        if (abi.dupeZ(msg)) |copy| {
            c.free(d.err);
            d.err = copy;
        }
        return abi.ERR_NETWORK;
    }
    if (d.erased or (d.total >= 0 and d.received != d.total)) {
        d.state = DL_FAILED;
        if (abi.dupeZ("download incomplete")) |copy| {
            c.free(d.err);
            d.err = copy;
        }
        return abi.ERR_NETWORK;
    }
    var part: abi.Buf = undefined;
    if_buf_init(&part);
    defer if_buf_free(&part);
    var rc: c_int = abi.OK;
    if (bufStr(&part, abi.sliceZ(d.dest_path)) != abi.OK or bufZ(&part, ".part") != abi.OK or if_buf_append_char(&part, 0) != abi.OK) {
        rc = abi.ERR_OOM;
    } else if (rename(@ptrCast(part.data.?), d.dest_path) != 0) {
        _ = c.remove(d.dest_path);
        if (rename(@ptrCast(part.data.?), d.dest_path) != 0) rc = abi.ERR_IO;
    }
    if (rc != abi.OK) {
        d.state = DL_FAILED;
        return rc;
    }
    if (d.total < 0) d.total = d.received;
    d.state = DL_COMPLETE;
    return abi.OK;
}
export fn if_download_cancel(id: c_int) callconv(.c) c_int {
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    dlEntryLock(d);
    if (d.state == DL_COMPLETE) {
        dlEntryUnlock(d);
        return abi.OK;
    }
    d.state = DL_CANCELED;
    d.finished = time(null);
    if (d.running) {
        d.cancel_requested = true;
        @atomicStore(i32, &d.cancel_word, 1, .release);
        _ = if_http_cancel_shutdown(&d.cancel_word);
        dlEntryUnlock(d);
        return abi.OK;
    }
    if (d.stream_io_busy) {
        d.cancel_requested = true;
        @atomicStore(i32, &d.cancel_word, 1, .release);
        dlEntryUnlock(d);
        return abi.OK;
    }
    if (d.stream_fp) |fp| {
        _ = c.fclose(fp);
        d.stream_fp = null;
    }
    const dest_copy = abi.dupeZ(d.dest_path);
    dlEntryUnlock(d);
    if (dest_copy) |dest| {
        _ = c.remove(dest);
        c.free(dest);
    }
    var part: abi.Buf = undefined;
    if_buf_init(&part);
    defer if_buf_free(&part);
    if (partPath(d, &part) == abi.OK) _ = c.remove(@ptrCast(part.data.?));
    return abi.OK;
}
export fn if_download_erase(id: c_int, delete_file: bool) callconv(.c) c_int {
    dlLock();
    const idx = dlFind(id) orelse {
        dlUnlock();
        return abi.ERR_NOT_FOUND;
    };
    const d = downloads.?[idx];
    dlEntryLock(d);
    const is_running = d.running or d.stream_io_busy;
    if (!is_running) {
        d.erased = true;
        @atomicStore(i32, &d.cancel_word, 1, .release);
    }
    dlEntryUnlock(d);
    if (is_running) {
        dlUnlock();
        return abi.ERR_INVALID;
    }
    var i = idx;
    while (i + 1 < dl_len) : (i += 1) downloads.?[i] = downloads.?[i + 1];
    dl_len -= 1;
    dlUnlock();
    if (delete_file) {
        dlEntryLock(d);
        const dest_copy = abi.dupeZ(d.dest_path);
        dlEntryUnlock(d);
        if (dest_copy) |dest| {
            _ = c.remove(dest);
            c.free(dest);
        }
        var part: abi.Buf = undefined;
        if_buf_init(&part);
        defer if_buf_free(&part);
        if (partPath(d, &part) == abi.OK) _ = c.remove(@ptrCast(part.data.?));
    }
    dlRelease(d);
    return abi.OK;
}
fn dlStateName(state: c_int) [*:0]const u8 {
    return switch (state) {
        DL_QUEUED => "queued",
        DL_ACTIVE => "in_progress",
        DL_PAUSED => "paused",
        DL_COMPLETE => "complete",
        DL_FAILED => "failed",
        DL_CANCELED => "canceled",
        else => "unknown",
    };
}
fn dlJson(d: *Download, out: *abi.Buf) c_int {
    dlEntryLock(d);
    const id_v = d.id;
    const state_v = d.state;
    const received_v = d.received;
    const total_v = d.total;
    const started_v = d.started;
    const finished_v = d.finished;
    const updated_v = d.updated;
    const tor_blocked_v = d.tor_blocked;
    const dangerous_v = d.dangerous;
    const danger_accepted_v = d.danger_accepted;
    const url_copy = abi.dupeZ(d.url);
    const filename_copy = abi.dupeZ(d.filename);
    const dest_copy = abi.dupeZ(d.dest_path);
    const mime_copy = abi.dupeZ(d.mime);
    const err_copy = abi.dupeZ(d.err);
    dlEntryUnlock(d);
    defer c.free(url_copy);
    defer c.free(filename_copy);
    defer c.free(dest_copy);
    defer c.free(mime_copy);
    defer c.free(err_copy);
    if (url_copy == null or filename_copy == null or dest_copy == null or mime_copy == null or err_copy == null) return abi.ERR_OOM;
    var rc = if_buf_appendf(out, "{\"id\":%d,\"state\":", id_v);
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(dlStateName(state_v)));
    if (rc == abi.OK) rc = bufZ(out, ",\"url\":");
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(url_copy.?));
    if (rc == abi.OK) rc = bufZ(out, ",\"filename\":");
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(filename_copy.?));
    if (rc == abi.OK) rc = bufZ(out, ",\"path\":");
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(dest_copy.?));
    if (rc == abi.OK) rc = bufZ(out, ",\"mime\":");
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(mime_copy.?));
    var st: [256]u8 align(8) = undefined;
    const exists = stat(dest_copy.?, &st) == 0;
    if (rc == abi.OK) rc = if_buf_appendf(out, ",\"bytesReceived\":%lld,\"totalBytes\":%lld,\"startTime\":%lld,\"endTime\":%lld,\"exists\":%s,\"error\":", @as(c_longlong, received_v), @as(c_longlong, total_v), @as(c_longlong, started_v * 1000), @as(c_longlong, finished_v * 1000), @as([*:0]const u8, if (exists) "true" else "false"));
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(err_copy.?));
    const percent_v: i64 = if (total_v > 0) @divTrunc(@max(received_v, 0) * 100, total_v) else -1;
    if (rc == abi.OK) rc = if_buf_appendf(out, ",\"percent\":%lld,\"updatedTime\":%lld,\"torBlocked\":%s,\"danger\":\"%s\"}", @as(c_longlong, percent_v), @as(c_longlong, updated_v * 1000), @as([*:0]const u8, if (tor_blocked_v) "true" else "false"), @as([*:0]const u8, if (dangerous_v and !danger_accepted_v) "dangerous" else if (dangerous_v) "accepted" else "unknown"));
    return rc;
}
fn dlHistoryAppend(d: *Download) void {
    const path = c.getenv("IF_DOWNLOAD_HISTORY_FILE") orelse return;
    if (path[0] == 0) return;
    var json: abi.Buf = undefined;
    if_buf_init(&json);
    defer if_buf_free(&json);
    if (dlJson(d, &json) != abi.OK or json.len == 0) return;
    const fp = c.fopen(path, "a") orelse return;
    defer _ = c.fclose(fp);
    _ = c.fwrite(json.data, 1, json.len, fp);
    _ = c.fwrite("\n", 1, 1, fp);
}
export fn if_download_info(id: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const d = dlLookupRetain(id) orelse return abi.ERR_NOT_FOUND;
    defer dlRelease(d);
    return dlJson(d, out);
}
export fn if_download_list(out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    dlLock();
    const count = dl_len;
    const snap_mem = if (count > 0) c.malloc(count * @sizeOf(*Download)) else null;
    if (count > 0 and snap_mem == null) {
        dlUnlock();
        return abi.ERR_OOM;
    }
    const snap: ?[*]*Download = if (snap_mem) |m| @ptrCast(@alignCast(m)) else null;
    for (0..count) |i| {
        snap.?[i] = downloads.?[i];
        _ = @atomicRmw(i32, &snap.?[i].refs, .Add, 1, .acq_rel);
    }
    dlUnlock();
    defer {
        for (0..count) |i| dlRelease(snap.?[i]);
        c.free(snap_mem);
    }
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (i > 0) {
            rc = if_buf_append_char(out, ',');
            if (rc != abi.OK) return rc;
        }
        rc = dlJson(snap.?[i], out);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, ']');
}
export fn if_download_count() callconv(.c) usize {
    dlLock();
    defer dlUnlock();
    return dl_len;
}
export fn if_download_clear_finished() callconv(.c) void {
    var ids: [256]c_int = undefined;
    while (true) {
        dlLock();
        var n: usize = 0;
        var i: usize = 0;
        while (i < dl_len and n < ids.len) : (i += 1) {
            const d = downloads.?[i];
            dlEntryLock(d);
            const st = d.state;
            const is_running = d.running;
            dlEntryUnlock(d);
            if (!is_running and (st == DL_COMPLETE or st == DL_FAILED or st == DL_CANCELED)) {
                ids[n] = d.id;
                n += 1;
            }
        }
        dlUnlock();
        if (n == 0) return;
        for (0..n) |k| _ = if_download_erase(ids[k], false);
    }
}

fn decodeEntities(out: *abi.Buf, s: []const u8) c_int {
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '&') {
            const semi = indexOf(s[i..], ";");
            if (semi != null and semi.? <= 12) {
                const ent = s[i + 1 .. i + semi.?];
                const named = [_]struct { n: []const u8, v: []const u8 }{
                    .{ .n = "amp", .v = "&" }, .{ .n = "lt", .v = "<" }, .{ .n = "gt", .v = ">" },
                    .{ .n = "quot", .v = "\"" }, .{ .n = "apos", .v = "'" }, .{ .n = "nbsp", .v = " " },
                    .{ .n = "copy", .v = "\xc2\xa9" }, .{ .n = "reg", .v = "\xc2\xae" },
                    .{ .n = "hellip", .v = "\xe2\x80\xa6" }, .{ .n = "mdash", .v = "\xe2\x80\x94" },
                    .{ .n = "ndash", .v = "\xe2\x80\x93" }, .{ .n = "lsquo", .v = "\xe2\x80\x98" },
                    .{ .n = "rsquo", .v = "\xe2\x80\x99" }, .{ .n = "ldquo", .v = "\xe2\x80\x9c" },
                    .{ .n = "rdquo", .v = "\xe2\x80\x9d" },
                };
                var done = false;
                for (named) |e| {
                    if (ciEq(ent, e.n)) {
                        const rc = bufStr(out, e.v);
                        if (rc != abi.OK) return rc;
                        done = true;
                        break;
                    }
                }
                if (done) {
                    i += semi.? + 1;
                    continue;
                }
                if (ent.len > 1 and ent[0] == '#') {
                    var cp: u32 = 0;
                    var ok = true;
                    if (ent.len > 2 and (ent[1] == 'x' or ent[1] == 'X')) {
                        for (ent[2..]) |ch| {
                            const v = hexVal(ch) orelse {
                                ok = false;
                                break;
                            };
                            cp = cp * 16 + v;
                        }
                    } else {
                        for (ent[1..]) |ch| {
                            if (ch < '0' or ch > '9') {
                                ok = false;
                                break;
                            }
                            cp = cp * 10 + (ch - '0');
                        }
                    }
                    if (ok and cp > 0 and cp < 0x110000) {
                        if (cp >= 0xd800 and cp <= 0xdfff) cp = 0xfffd;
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
                        const rc = bufStr(out, enc[0..n]);
                        if (rc != abi.OK) return rc;
                        i += semi.? + 1;
                        continue;
                    }
                }
            }
        }
        const rc = if_buf_append_char(out, s[i]);
        if (rc != abi.OK) return rc;
        i += 1;
    }
    return abi.OK;
}
fn stripTags(html: []const u8, out: *abi.Buf, keep_paragraphs: bool) c_int {
    var i: usize = 0;
    var skip_tag: ?[]const u8 = null;
    var skip_depth: usize = 0;
    while (i < html.len) {
        if (html[i] == '<') {
            if (startsCi(html[i..], "<!--")) {
                const end = indexOf(html[i..], "-->") orelse break;
                i += end + 3;
                continue;
            }
            const gt = indexOf(html[i..], ">") orelse break;
            const tag_inner = trim(html[i + 1 .. i + gt]);
            var name_end: usize = 0;
            const closing = tag_inner.len > 0 and tag_inner[0] == '/';
            const name_start: usize = if (closing) 1 else 0;
            while (name_start + name_end < tag_inner.len) {
                const ch = tag_inner[name_start + name_end];
                if (!((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9'))) break;
                name_end += 1;
            }
            const tag = tag_inner[name_start .. name_start + name_end];
            if (skip_tag) |st| {
                if (!closing and ciEq(tag, st)) {
                    skip_depth += 1;
                } else if (closing and ciEq(tag, st)) {
                    skip_depth -= 1;
                    if (skip_depth == 0) skip_tag = null;
                }
            } else if (!closing and (ciEq(tag, "script") or ciEq(tag, "style") or ciEq(tag, "noscript") or ciEq(tag, "svg") or ciEq(tag, "head") or ciEq(tag, "nav") or ciEq(tag, "footer") or ciEq(tag, "header") or ciEq(tag, "aside") or ciEq(tag, "form"))) {
                skip_tag = if (ciEq(tag, "script")) "script" else if (ciEq(tag, "style")) "style" else if (ciEq(tag, "noscript")) "noscript" else if (ciEq(tag, "svg")) "svg" else if (ciEq(tag, "head")) "head" else if (ciEq(tag, "nav")) "nav" else if (ciEq(tag, "footer")) "footer" else if (ciEq(tag, "header")) "header" else if (ciEq(tag, "aside")) "aside" else "form";
                skip_depth = 1;
            } else if (keep_paragraphs and (ciEq(tag, "p") or ciEq(tag, "div") or ciEq(tag, "li") or ciEq(tag, "h1") or ciEq(tag, "h2") or ciEq(tag, "h3") or ciEq(tag, "h4") or ciEq(tag, "br") or ciEq(tag, "tr") or ciEq(tag, "blockquote") or ciEq(tag, "article") or ciEq(tag, "section"))) {
                const rc = bufZ(out, "\n\n");
                if (rc != abi.OK) return rc;
            }
            i += gt + 1;
            continue;
        }
        if (skip_tag == null) {
            const next_lt = indexOf(html[i..], "<") orelse (html.len - i);
            const rc = decodeEntities(out, html[i .. i + next_lt]);
            if (rc != abi.OK) return rc;
            i += next_lt;
        } else {
            i += 1;
        }
    }
    return abi.OK;
}
fn collapseWs(s: []const u8, out: *abi.Buf) c_int {
    var prev_space = true;
    var newlines: usize = 0;
    for (s) |ch| {
        if (ch == '\n') {
            newlines += 1;
            if (newlines == 2) {
                const rc = bufZ(out, "\n\n");
                if (rc != abi.OK) return rc;
            }
            prev_space = true;
        } else if (ch == ' ' or ch == '\t' or ch == '\r') {
            if (!prev_space and newlines == 0) {
                const rc = if_buf_append_char(out, ' ');
                if (rc != abi.OK) return rc;
                prev_space = true;
            }
        } else {
            newlines = 0;
            prev_space = false;
            const rc = if_buf_append_char(out, ch);
            if (rc != abi.OK) return rc;
        }
    }
    return abi.OK;
}
fn extractTagText(html: []const u8, tag: []const u8, out: *abi.Buf) c_int {
    var open_buf: [32]u8 = undefined;
    _ = c.snprintf(&open_buf, open_buf.len, "<%s", @as([*:0]const u8, @ptrCast(tag.ptr)));
    const start = indexOfCi(html, abi.sliceZ(@ptrCast(&open_buf))) orelse return abi.OK;
    const gt = indexOf(html[start..], ">") orelse return abi.OK;
    var close_buf: [32]u8 = undefined;
    _ = c.snprintf(&close_buf, close_buf.len, "</%s>", @as([*:0]const u8, @ptrCast(tag.ptr)));
    const end_rel = indexOfCi(html[start + gt ..], abi.sliceZ(@ptrCast(&close_buf))) orelse return abi.OK;
    const inner = html[start + gt + 1 .. start + gt + end_rel];
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    var rc = stripTags(inner, &raw, false);
    if (rc != abi.OK) return rc;
    const text: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
    rc = collapseWs(trim(text), out);
    return rc;
}
fn extractMetaContent(html: []const u8, prop: []const u8, out: *abi.Buf) c_int {
    var pos: usize = 0;
    while (indexOfCi(html[pos..], "<meta")) |rel| {
        const start = pos + rel;
        const gt = indexOf(html[start..], ">") orelse return abi.OK;
        const tag = html[start .. start + gt];
        if (indexOfCi(tag, prop) != null) {
            if (indexOfCi(tag, "content")) |cat| {
                var i = cat + 7;
                while (i < tag.len and (tag[i] == ' ' or tag[i] == '\t' or tag[i] == '=')) i += 1;
                if (i < tag.len and (tag[i] == '"' or tag[i] == '\'')) {
                    const quote = tag[i];
                    i += 1;
                    const vstart = i;
                    while (i < tag.len and tag[i] != quote) i += 1;
                    if (i > vstart) {
                        var raw: abi.Buf = undefined;
                        if_buf_init(&raw);
                        defer if_buf_free(&raw);
                        var rc = decodeEntities(&raw, tag[vstart..i]);
                        if (rc != abi.OK) return rc;
                        const text: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
                        rc = collapseWs(trim(text), out);
                        return rc;
                    }
                }
            }
        }
        pos = start + gt + 1;
        if (pos >= html.len) break;
    }
    return abi.OK;
}
export fn if_reader_extract(html: ?[*]const u8, len: usize, base_url: ?[*:0]const u8, out_html: ?*abi.Buf, out_title: ?*abi.Buf) callconv(.c) c_int {
    const out = out_html orelse return abi.ERR_INVALID;
    if (len == 0) return abi.ERR_INVALID;
    const src = (html orelse return abi.ERR_INVALID)[0..len];
    var title: abi.Buf = undefined;
    if_buf_init(&title);
    defer if_buf_free(&title);
    var rc = extractMetaContent(src, "og:title", &title);
    if (rc != abi.OK) return rc;
    if (title.len == 0) {
        rc = extractMetaContent(src, "twitter:title", &title);
        if (rc != abi.OK) return rc;
    }
    if (title.len == 0) {
        rc = extractTagText(src, "title", &title);
        if (rc != abi.OK) return rc;
    }
    if (title.len == 0) {
        rc = extractTagText(src, "h1", &title);
        if (rc != abi.OK) return rc;
    }
    const title_s: []const u8 = if (title.data) |d| trim(d[0..title.len]) else "";
    if (out_title) |t| {
        rc = bufStr(t, title_s);
        if (rc != abi.OK) return rc;
    }
    var body_region = src;
    if (indexOfCi(src, "<article")) |a| {
        if (indexOfCi(src[a..], "</article>")) |e| body_region = src[a .. a + e + 10];
    } else if (indexOfCi(src, "<main")) |m| {
        if (indexOfCi(src[m..], "</main>")) |e| body_region = src[m .. m + e + 7];
    } else if (indexOfCi(src, "<body")) |b| {
        body_region = src[b..];
    }
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    rc = stripTags(body_region, &raw, true);
    if (rc != abi.OK) return rc;
    var clean: abi.Buf = undefined;
    if_buf_init(&clean);
    defer if_buf_free(&clean);
    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
    rc = collapseWs(trim(raw_s), &clean);
    if (rc != abi.OK) return rc;
    const clean_s: []const u8 = if (clean.data) |d| trim(d[0..clean.len]) else "";
    rc = bufZ(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title>");
    if (rc == abi.OK) rc = escHtml(out, title_s);
    if (rc == abi.OK) rc = bufZ(out, "</title><style>body{max-width:42em;margin:2em auto;padding:0 1em;font:18px/1.7 serif;color:#111;background:#fff}h1{font-size:1.8em;line-height:1.3}p{margin:1em 0}</style></head><body><article>");
    if (rc == abi.OK and title_s.len > 0) {
        rc = bufZ(out, "<h1>");
        if (rc == abi.OK) rc = escHtml(out, title_s);
        if (rc == abi.OK) rc = bufZ(out, "</h1>");
    }
    if (rc != abi.OK) return rc;
    var rest = clean_s;
    while (rest.len > 0) {
        const split = indexOf(rest, "\n\n");
        const para = trim(if (split) |sp| rest[0..sp] else rest);
        if (para.len > 0 and !ciEq(para, title_s)) {
            rc = bufZ(out, "<p>");
            if (rc == abi.OK) rc = escHtml(out, para);
            if (rc == abi.OK) rc = bufZ(out, "</p>");
            if (rc != abi.OK) return rc;
        }
        if (split) |sp| {
            rest = rest[sp + 2 ..];
        } else break;
    }
    if (base_url) |bu| {
        rc = bufZ(out, "<p><a href=\"");
        if (rc == abi.OK) rc = escHtml(out, abi.sliceZ(bu));
        if (rc == abi.OK) rc = bufZ(out, "\">Original page</a></p>");
        if (rc != abi.OK) return rc;
    }
    return bufZ(out, "</article></body></html>");
}
export fn if_reader_is_readable(html: ?[*]const u8, len: usize) callconv(.c) bool {
    if (len < 500) return false;
    const src = (html orelse return false)[0..len];
    var paragraphs: usize = 0;
    var text_len: usize = 0;
    var pos: usize = 0;
    while (indexOfCi(src[pos..], "<p")) |rel| {
        const at = pos + rel;
        const after = at + 2;
        if (after < src.len and (src[after] == '>' or src[after] == ' ' or src[after] == '\t' or src[after] == '\n' or src[after] == '\r' or src[after] == '/')) {
            paragraphs += 1;
            if (indexOf(src[at..], ">")) |gt| {
                const inner_start = at + gt + 1;
                if (indexOfCi(src[inner_start..], "</p>")) |end_rel| {
                    text_len += end_rel;
                }
            }
        }
        pos = at + 2;
        if (pos >= src.len) break;
    }
    return paragraphs >= 3 and text_len >= 500;
}

fn pdfEscape(out: *abi.Buf, s: []const u8) c_int {
    for (s) |ch| {
        const rc = switch (ch) {
            '(' => bufZ(out, "\\("),
            ')' => bufZ(out, "\\)"),
            '\\' => bufZ(out, "\\\\"),
            '\n', '\r' => if_buf_append_char(out, ' '),
            else => if (ch < 0x20) if_buf_append_char(out, ' ') else if_buf_append_char(out, ch),
        };
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn utf8Decode(s: []const u8, pos: *usize) u32 {
    if (pos.* >= s.len) return 0;
    const b0 = s[pos.*];
    if (b0 < 0x80) {
        pos.* += 1;
        return b0;
    }
    var cp: u32 = 0;
    var need: usize = 0;
    if (b0 & 0xE0 == 0xC0) {
        cp = b0 & 0x1F;
        need = 1;
    } else if (b0 & 0xF0 == 0xE0) {
        cp = b0 & 0x0F;
        need = 2;
    } else if (b0 & 0xF8 == 0xF0) {
        cp = b0 & 0x07;
        need = 3;
    } else {
        pos.* += 1;
        return 0xFFFD;
    }
    var k: usize = 0;
    while (k < need) : (k += 1) {
        if (pos.* + 1 + k >= s.len or s[pos.* + 1 + k] & 0xC0 != 0x80) {
            pos.* += 1;
            return 0xFFFD;
        }
        cp = (cp << 6) | (s[pos.* + 1 + k] & 0x3F);
    }
    pos.* += 1 + need;
    if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) return 0xFFFD;
    return cp;
}
fn isWinAnsiText(s: []const u8) bool {
    var pos: usize = 0;
    while (pos < s.len) {
        const cp = utf8Decode(s, &pos);
        if (cp == 0xFFFD and s[pos - 1] >= 0x80) return false;
        if (cp > 0xFF) return false;
    }
    return true;
}
fn cpWidthUnits(cp: u32) usize {
    if (cp < 0x1100) return 1;
    if ((cp >= 0x1100 and cp <= 0x115F) or (cp >= 0x2E80 and cp <= 0xA4CF) or (cp >= 0xAC00 and cp <= 0xD7A3) or (cp >= 0xF900 and cp <= 0xFAFF) or (cp >= 0xFE30 and cp <= 0xFE4F) or (cp >= 0xFF00 and cp <= 0xFF60) or (cp >= 0x20000)) return 2;
    return 1;
}
fn pdfHexUtf16(out: *abi.Buf, s: []const u8, used: *abi.Buf) c_int {
    var rc = if_buf_append_char(out, '<');
    if (rc != abi.OK) return rc;
    var pos: usize = 0;
    while (pos < s.len) {
        var cp = utf8Decode(s, &pos);
        if (cp == '\n' or cp == '\r' or cp < 0x20) cp = ' ';
        var units: [2]u16 = undefined;
        var nunits: usize = 1;
        if (cp >= 0x10000) {
            const v = cp - 0x10000;
            units[0] = @truncate(0xD800 + (v >> 10));
            units[1] = @truncate(0xDC00 + (v & 0x3FF));
            nunits = 2;
        } else {
            units[0] = @truncate(cp);
        }
        var u: usize = 0;
        while (u < nunits) : (u += 1) {
            rc = if_buf_appendf(out, "%04X", @as(c_uint, units[u]));
            if (rc != abi.OK) return rc;
            const hi: u8 = @truncate(units[u] >> 8);
            const lo: u8 = @truncate(units[u]);
            var found = false;
            if (used.data) |d| {
                var k: usize = 0;
                while (k + 1 < used.len) : (k += 2) {
                    if (d[k] == hi and d[k + 1] == lo) found = true;
                }
            }
            if (!found) {
                rc = if_buf_append_char(used, hi);
                if (rc == abi.OK) rc = if_buf_append_char(used, lo);
                if (rc != abi.OK) return rc;
            }
        }
    }
    return if_buf_append_char(out, '>');
}
export fn if_print_text_to_pdf(title: ?[*:0]const u8, text: ?[*]const u8, len: usize, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    const out = out_pdf orelse return abi.ERR_INVALID;
    const src: []const u8 = if (len == 0) "" else (text orelse return abi.ERR_INVALID)[0..len];
    const title_s = abi.sliceZ(title);
    const cid_mode = !isWinAnsiText(title_s) or !isWinAnsiText(src);
    const lines_per_page: usize = 48;
    const chars_per_line: usize = 92;
    var used: abi.Buf = undefined;
    if_buf_init(&used);
    defer if_buf_free(&used);
    var content_pages: ?[*]abi.Buf = null;
    var page_count: usize = 0;
    var page_cap: usize = 0;
    defer {
        var i: usize = 0;
        while (i < page_count) : (i += 1) if_buf_free(&content_pages.?[i]);
        c.free(content_pages);
    }
    var cur: abi.Buf = undefined;
    if_buf_init(&cur);
    var cur_lines: usize = 0;
    var rc: c_int = abi.OK;
    if (cid_mode) {
        rc = bufZ(&cur, "BT /F1 16 Tf 48 756 Td ");
        if (rc == abi.OK) rc = pdfHexUtf16(&cur, title_s, &used);
        if (rc == abi.OK) rc = bufZ(&cur, " Tj ET\nBT /F1 11 Tf 48 724 Td 14 TL\n");
    } else {
        rc = bufZ(&cur, "BT /F1 16 Tf 48 756 Td (");
        if (rc == abi.OK) rc = pdfEscape(&cur, title_s);
        if (rc == abi.OK) rc = bufZ(&cur, ") Tj ET\nBT /F1 11 Tf 48 724 Td 14 TL\n");
    }
    if (rc != abi.OK) {
        if_buf_free(&cur);
        return rc;
    }
    cur_lines = 2;
    var pos: usize = 0;
    while (true) {
        var line_end = pos;
        while (line_end < src.len and src[line_end] != '\n') line_end += 1;
        var line = src[pos..line_end];
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        while (true) {
            var take: usize = 0;
            if (cid_mode) {
                var units: usize = 0;
                var p2: usize = 0;
                var last_space: usize = 0;
                while (p2 < line.len) {
                    const save = p2;
                    const cp = utf8Decode(line, &p2);
                    const w = cpWidthUnits(cp);
                    if (units + w > chars_per_line) {
                        p2 = save;
                        break;
                    }
                    units += w;
                    if (cp == ' ') last_space = p2;
                }
                take = p2;
                if (take < line.len and last_space > line.len / 3) take = last_space - 1;
                if (take == 0 and line.len > 0) {
                    var p3: usize = 0;
                    _ = utf8Decode(line, &p3);
                    take = p3;
                }
            } else {
                take = @min(line.len, chars_per_line);
                if (take < line.len) {
                    var br = take;
                    while (br > chars_per_line / 2 and line[br] != ' ') br -= 1;
                    if (line[br] == ' ') take = br;
                }
            }
            if (cur_lines >= lines_per_page) {
                rc = bufZ(&cur, "ET\n");
                if (rc != abi.OK) {
                    if_buf_free(&cur);
                    return rc;
                }
                if (page_count == page_cap) {
                    const ncap: usize = if (page_cap == 0) 8 else page_cap * 2;
                    const mem = c.realloc(content_pages, ncap * @sizeOf(abi.Buf)) orelse {
                        if_buf_free(&cur);
                        return abi.ERR_OOM;
                    };
                    content_pages = @ptrCast(@alignCast(mem));
                    page_cap = ncap;
                }
                content_pages.?[page_count] = cur;
                page_count += 1;
                if_buf_init(&cur);
                rc = bufZ(&cur, "BT /F1 11 Tf 48 756 Td 14 TL\n");
                if (rc != abi.OK) {
                    if_buf_free(&cur);
                    return rc;
                }
                cur_lines = 0;
            }
            if (cid_mode) {
                rc = pdfHexUtf16(&cur, line[0..take], &used);
                if (rc == abi.OK) rc = bufZ(&cur, " Tj T*\n");
            } else {
                rc = if_buf_append_char(&cur, '(');
                if (rc == abi.OK) rc = pdfEscape(&cur, line[0..take]);
                if (rc == abi.OK) rc = bufZ(&cur, ") Tj T*\n");
            }
            if (rc != abi.OK) {
                if_buf_free(&cur);
                return rc;
            }
            cur_lines += 1;
            if (take >= line.len) break;
            line = trim(line[take..]);
            if (line.len == 0) break;
        }
        if (line_end >= src.len) break;
        pos = line_end + 1;
    }
    rc = bufZ(&cur, "ET\n");
    if (rc != abi.OK) {
        if_buf_free(&cur);
        return rc;
    }
    if (page_count == page_cap) {
        const ncap: usize = if (page_cap == 0) 8 else page_cap * 2;
        const mem = c.realloc(content_pages, ncap * @sizeOf(abi.Buf)) orelse {
            if_buf_free(&cur);
            return abi.ERR_OOM;
        };
        content_pages = @ptrCast(@alignCast(mem));
        page_cap = ncap;
    }
    content_pages.?[page_count] = cur;
    page_count += 1;
    const font_objs: usize = if (cid_mode) 3 else 1;
    const first_page_obj = 3 + font_objs;
    const total_objs = first_page_obj - 1 + page_count * 2;
    const offsets = abi.allocBytes((total_objs + 1) * @sizeOf(usize)) orelse return abi.ERR_OOM;
    defer c.free(offsets);
    const offs: [*]usize = @ptrCast(@alignCast(offsets));
    rc = bufZ(out, "%PDF-1.7\n%\xe2\xe3\xcf\xd3\n");
    if (rc != abi.OK) return rc;
    offs[1] = out.len;
    rc = bufZ(out, "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");
    if (rc != abi.OK) return rc;
    offs[2] = out.len;
    rc = bufZ(out, "2 0 obj\n<< /Type /Pages /Kids [");
    if (rc != abi.OK) return rc;
    var i: usize = 0;
    while (i < page_count) : (i += 1) {
        rc = if_buf_appendf(out, "%zu 0 R ", first_page_obj + i * 2);
        if (rc != abi.OK) return rc;
    }
    rc = if_buf_appendf(out, "] /Count %zu >>\nendobj\n", page_count);
    if (rc != abi.OK) return rc;
    offs[3] = out.len;
    if (cid_mode) {
        rc = bufZ(out, "3 0 obj\n<< /Type /Font /Subtype /Type0 /BaseFont /HeiseiKakuGo-W5 /Encoding /Identity-H /DescendantFonts [4 0 R] /ToUnicode 5 0 R >>\nendobj\n");
        if (rc != abi.OK) return rc;
        offs[4] = out.len;
        rc = bufZ(out, "4 0 obj\n<< /Type /Font /Subtype /CIDFontType0 /BaseFont /HeiseiKakuGo-W5 /CIDSystemInfo << /Registry (Adobe) /Ordering (Japan1) /Supplement 5 >> /DW 1000 /W [0 [500] 8192 [1000]] >>\nendobj\n");
        if (rc != abi.OK) return rc;
        var cmap: abi.Buf = undefined;
        if_buf_init(&cmap);
        defer if_buf_free(&cmap);
        rc = bufZ(&cmap, "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n/CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n");
        if (rc != abi.OK) return rc;
        const used_s: []const u8 = if (used.data) |d| d[0..used.len] else "";
        var ui: usize = 0;
        while (ui + 1 < used_s.len) {
            const chunk: usize = @min((used_s.len - ui) / 2, 100);
            rc = if_buf_appendf(&cmap, "%zu beginbfchar\n", @as(usize, chunk));
            if (rc != abi.OK) return rc;
            var k: usize = 0;
            while (k < chunk) : (k += 1) {
                const at = ui + k * 2;
                rc = if_buf_appendf(&cmap, "<%02X%02X> <%02X%02X>\n", used_s[at], used_s[at + 1], used_s[at], used_s[at + 1]);
                if (rc != abi.OK) return rc;
            }
            rc = bufZ(&cmap, "endbfchar\n");
            if (rc != abi.OK) return rc;
            ui += chunk * 2;
        }
        rc = bufZ(&cmap, "endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n");
        if (rc != abi.OK) return rc;
        offs[5] = out.len;
        rc = if_buf_appendf(out, "5 0 obj\n<< /Length %zu >>\nstream\n", cmap.len);
        if (rc == abi.OK and cmap.len > 0) rc = if_buf_append(out, cmap.data, cmap.len);
        if (rc == abi.OK) rc = bufZ(out, "endstream\nendobj\n");
        if (rc != abi.OK) return rc;
    } else {
        rc = bufZ(out, "3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\nendobj\n");
        if (rc != abi.OK) return rc;
    }
    i = 0;
    while (i < page_count) : (i += 1) {
        const page_obj = first_page_obj + i * 2;
        const content_obj = page_obj + 1;
        offs[page_obj] = out.len;
        rc = if_buf_appendf(out, "%zu 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents %zu 0 R >>\nendobj\n", page_obj, content_obj);
        if (rc != abi.OK) return rc;
        offs[content_obj] = out.len;
        const content = &content_pages.?[i];
        rc = if_buf_appendf(out, "%zu 0 obj\n<< /Length %zu >>\nstream\n", content_obj, content.len);
        if (rc == abi.OK and content.len > 0) rc = if_buf_append(out, content.data, content.len);
        if (rc == abi.OK) rc = bufZ(out, "endstream\nendobj\n");
        if (rc != abi.OK) return rc;
    }
    const xref_pos = out.len;
    rc = if_buf_appendf(out, "xref\n0 %zu\n0000000000 65535 f \n", total_objs + 1);
    if (rc != abi.OK) return rc;
    i = 1;
    while (i <= total_objs) : (i += 1) {
        rc = if_buf_appendf(out, "%010zu 00000 n \n", offs[i]);
        if (rc != abi.OK) return rc;
    }
    return if_buf_appendf(out, "trailer\n<< /Size %zu /Root 1 0 R >>\nstartxref\n%zu\n%%EOF\n", total_objs + 1, xref_pos);
}
export fn if_print_html_to_pdf(html: ?[*]const u8, len: usize, title: ?[*:0]const u8, out_pdf: ?*abi.Buf) callconv(.c) c_int {
    if (len == 0) return abi.ERR_INVALID;
    const src = (html orelse return abi.ERR_INVALID)[0..len];
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    var rc = stripTags(src, &raw, true);
    if (rc != abi.OK) return rc;
    var clean: abi.Buf = undefined;
    if_buf_init(&clean);
    defer if_buf_free(&clean);
    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
    rc = collapseWs(trim(raw_s), &clean);
    if (rc != abi.OK) return rc;
    const clean_s: []const u8 = if (clean.data) |d| d[0..clean.len] else "";
    return if_print_text_to_pdf(title, clean_s.ptr, clean_s.len, out_pdf);
}
