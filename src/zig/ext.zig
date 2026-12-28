const abi = @import("abi.zig");
const c = abi.c;
extern "c" fn ferror(stream: ?*anyopaque) c_int;

extern fn if_arena_new(block_size: usize) ?*abi.Arena;
extern fn if_arena_destroy(a: ?*abi.Arena) void;
extern fn if_arena_alloc(a: ?*abi.Arena, size: usize, alignment: usize) ?*anyopaque;
extern fn if_arena_alloc_zero(a: ?*abi.Arena, size: usize, alignment: usize) ?*anyopaque;
extern fn if_arena_strdup(a: ?*abi.Arena, s: ?[*:0]const u8) ?[*:0]u8;
extern fn if_arena_strndup(a: ?*abi.Arena, s: [*]const u8, n: usize) ?[*:0]u8;
extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;
extern fn if_buf_cstr(b: *abi.Buf) ?[*:0]const u8;
extern fn if_json_parse(arena: ?*abi.Arena, text: ?[*]const u8, len: usize, out: *?*abi.Json, err: ?[*]u8, errcap: usize) c_int;
extern fn if_json_get(obj: ?*const abi.Json, key: [*:0]const u8) ?*const abi.Json;
extern fn if_json_get_str(obj: ?*const abi.Json, key: [*:0]const u8, fallback: ?[*:0]const u8) ?[*:0]const u8;
extern fn if_json_get_num(obj: ?*const abi.Json, key: [*:0]const u8, fallback: f64) f64;
extern fn if_json_stringify(v: ?*const abi.Json, out: *abi.Buf) c_int;
extern fn if_url_parse(arena: ?*abi.Arena, input: ?[*:0]const u8, out: *abi.Url) c_int;
extern fn if_js_new() ?*abi.JsRuntime;
extern fn if_js_destroy(rt: ?*abi.JsRuntime) void;
extern fn if_js_set_document(rt: ?*abi.JsRuntime, doc: ?*abi.Document) void;
extern fn if_js_set_console(rt: ?*abi.JsRuntime, fn_ptr: ?*const fn (?[*:0]const u8, ?*anyopaque) callconv(.c) void, ud: ?*anyopaque) void;
extern fn if_js_eval(rt: ?*abi.JsRuntime, source: ?[*:0]const u8, out: ?*abi.JsValue, err: ?[*]u8, errcap: usize) c_int;
extern fn if_js_make_undefined() abi.JsValue;
extern fn if_js_make_string(rt: ?*abi.JsRuntime, s: ?[*:0]const u8) abi.JsValue;
extern fn if_js_make_native(rt: ?*abi.JsRuntime, name: ?[*:0]const u8, fn_ptr: ?abi.JsNativeFn, ud: ?*anyopaque) abi.JsValue;
extern fn if_js_define_global(rt: ?*abi.JsRuntime, name: [*:0]const u8, value: abi.JsValue) c_int;
extern fn if_ext_capture_visible_tab(tab_id: c_int, format: ?[*:0]const u8, quality: c_int, out_data_url: ?*abi.Buf) c_int;
extern fn if_ext_locales_open(ext_dir: ?[*:0]const u8, locale: ?[*:0]const u8, default_locale: ?[*:0]const u8) ?*anyopaque;
extern fn if_ext_locales_close(set_in: ?*anyopaque) void;
extern fn if_ext_locales_all_json(set_in: ?*anyopaque, out_json: ?*abi.Buf) c_int;
extern fn if_ext_locales_get_message(set_in: ?*anyopaque, name: ?[*:0]const u8, substitutions_json: ?[*:0]const u8, out: ?*abi.Buf) c_int;
extern fn if_ext_locales_locale(set_in: ?*anyopaque) ?[*:0]const u8;

const json_bool: c_int = 1;
const json_number: c_int = 2;
const json_str: c_int = 3;
const json_array: c_int = 4;
const json_object: c_int = 5;
const js_string: c_int = 4;

fn lower(ch: u8) u8 {
    if (ch >= 'A' and ch <= 'Z') return ch + 32;
    return ch;
}

fn isAlnum(ch: u8) bool {
    return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9');
}

fn ciEqSlice(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    var i: usize = 0;
    while (i < a.len) : (i += 1) {
        if (lower(a[i]) != lower(b[i])) return false;
    }
    return true;
}

fn ciEqZ(a: ?[*:0]const u8, b: [*:0]const u8) bool {
    const p = a orelse return false;
    return ciEqSlice(abi.sliceZ(p), abi.sliceZ(b));
}

fn indexOf(hay: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return 0;
    if (hay.len < needle.len) return null;
    var i: usize = 0;
    const last_start = hay.len - needle.len;
    while (i <= last_start) {
        const hit = c.memchr(hay.ptr + i, needle[0], last_start + 1 - i) orelse return null;
        i = @intFromPtr(hit) - @intFromPtr(hay.ptr);
        if (hay[i + needle.len - 1] == needle[needle.len - 1] and c.memcmp(hay.ptr + i, needle.ptr, needle.len) == 0) return i;
        i += 1;
    }
    return null;
}

fn setErr(err: ?[*]u8, cap: usize, msg: [*:0]const u8) void {
    abi.setErr(err, cap, msg);
}

fn appendJsonEscaped(out: *abi.Buf, s: ?[*:0]const u8) c_int {
    const text: []const u8 = if (s) |p| abi.sliceZ(p) else "";
    var rc = if_buf_append_char(out, '"');
    if (rc != abi.OK) return rc;
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const ch = text[i];
        if (ch == '"' or ch == '\\') {
            rc = if_buf_append_char(out, '\\');
            if (rc == abi.OK) rc = if_buf_append_char(out, ch);
        } else if (ch == '\n') {
            rc = if_buf_append_str(out, "\\n");
        } else if (ch == '\r') {
            rc = if_buf_append_str(out, "\\r");
        } else if (ch == '\t') {
            rc = if_buf_append_str(out, "\\t");
        } else if (ch < 0x20) {
            rc = if_buf_appendf(out, "\\u%04x", @as(c_uint, ch));
        } else {
            rc = if_buf_append_char(out, ch);
        }
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, '"');
}


fn appendJsonEscapedSlice(out: *abi.Buf, text: []const u8) c_int {
    var rc = if_buf_append_char(out, '"');
    if (rc != abi.OK) return rc;
    for (text) |ch| {
        if (ch == '"' or ch == '\\') {
            rc = if_buf_append_char(out, '\\');
            if (rc == abi.OK) rc = if_buf_append_char(out, ch);
        } else if (ch < 0x20) {
            rc = if_buf_appendf(out, "\\u%04x", @as(c_uint, ch));
        } else rc = if_buf_append_char(out, ch);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, '"');
}

fn globMatchCs(pattern: []const u8, text: []const u8) bool {
    var p: usize = 0;
    var t: usize = 0;
    var star_p: ?usize = null;
    var star_t: usize = 0;
    while (t < text.len) {
        if (p < pattern.len and pattern[p] == '*') {
            star_p = p;
            p += 1;
            star_t = t;
        } else if (p < pattern.len and pattern[p] == text[t]) {
            p += 1;
            t += 1;
        } else if (star_p) |sp| {
            p = sp + 1;
            star_t += 1;
            t = star_t;
        } else return false;
    }
    while (p < pattern.len and pattern[p] == '*') p += 1;
    return p == pattern.len;
}


export fn if_ext_format_name(f: c_int) callconv(.c) [*:0]const u8 {
    return switch (f) {
        1 => "chrome",
        2 => "firefox",
        3 => "opera",
        4 => "safari",
        else => "unknown",
    };
}

fn intFromFloatClamped(v: f64) c_int {
    if (!(v >= -2147483648.0)) return -2147483648;
    if (v > 2147483647.0) return 2147483647;
    return @intFromFloat(v);
}

fn inferFormat(root: ?*const abi.Json, manifest_version: c_int) c_int {
    const specific = if_json_get(root, "browser_specific_settings");
    const background = if_json_get(root, "background");
    if (specific) |spec| {
        if (spec.type == json_object) {
            if (if_json_get(spec, "safari") != null) return 4;
            if (if_json_get(spec, "gecko") != null or if_json_get(spec, "gecko_android") != null) return 2;
        }
    }
    if (if_json_get(root, "sidebar_action") != null and manifest_version >= 3 and if_json_get(root, "action") != null) return 3;
    if (background) |bg| {
        if (bg.type == json_object and if_json_get(bg, "service_worker") != null) return 1;
    }
    if (if_json_get(root, "sidebar_action") != null and if_json_get(root, "browser_action") != null) return 2;
    if (if_json_get(root, "action") != null or if_json_get(root, "host_permissions") != null or if_json_get(root, "side_panel") != null) return 1;
    if (manifest_version >= 3) return 1;
    if (if_json_get(root, "browser_action") != null or if_json_get(root, "page_action") != null) return 2;
    return 0;
}

fn validVersionString(v: []const u8) bool {
    if (v.len == 0 or v.len > 64) return false;
    var parts: usize = 0;
    var i: usize = 0;
    while (i <= v.len) {
        var value: u32 = 0;
        var digits: usize = 0;
        while (i < v.len and v[i] >= '0' and v[i] <= '9') : (i += 1) {
            digits += 1;
            if (digits > 5) return false;
            value = value * 10 + (v[i] - '0');
            if (value > 65535) return false;
        }
        if (digits == 0) return false;
        parts += 1;
        if (parts > 4) return false;
        if (i == v.len) break;
        if (v[i] != '.') return false;
        i += 1;
        if (i == v.len) return false;
    }
    return parts >= 1;
}

fn validMatchPattern(pattern: []const u8) bool {
    if (ciEqSlice(pattern, "<all_urls>")) return true;
    if (pattern.len == 0 or pattern.len > 2048) return false;
    const sep = indexOf(pattern, "://") orelse return false;
    if (sep == 0 or sep > 32) return false;
    const scheme = pattern[0..sep];
    const scheme_ok = ciEqSlice(scheme, "*") or ciEqSlice(scheme, "http") or ciEqSlice(scheme, "https") or
        ciEqSlice(scheme, "file") or ciEqSlice(scheme, "ftp") or ciEqSlice(scheme, "ws") or ciEqSlice(scheme, "wss") or
        ciEqSlice(scheme, "chrome-extension") or ciEqSlice(scheme, "moz-extension") or ciEqSlice(scheme, "safari-web-extension");
    if (!scheme_ok) return false;
    const rest = pattern[sep + 3 ..];
    var host_end: usize = 0;
    while (host_end < rest.len and rest[host_end] != '/') host_end += 1;
    if (host_end >= rest.len) return false;
    const host = rest[0..host_end];
    const path = rest[host_end..];
    if (indexOf(path, "#") != null) return false;
    for (path) |ch| {
        if (ch <= 0x20 or ch == 0x7f) return false;
    }
    if (ciEqSlice(scheme, "file")) {
        return host.len == 0 or ciEqSlice(host, "*") or ciEqSlice(host, "localhost");
    }
    if (host.len == 0) return false;
    if (ciEqSlice(host, "*")) return true;
    var host_only = host;
    if (host[0] == '[') {
        const close = indexOf(host, "]") orelse return false;
        if (close < 2) return false;
        for (host[1..close]) |ch| {
            const ok = (ch >= 'a' and ch <= 'f') or (ch >= 'A' and ch <= 'F') or (ch >= '0' and ch <= '9') or ch == ':' or ch == '.';
            if (!ok) return false;
        }
        if (close + 1 == host.len) return true;
        if (host[close + 1] != ':') return false;
        const port = host[close + 2 ..];
        return validPatternPort(port);
    }
    if (indexOf(host, ":")) |colon| {
        if (!validPatternPort(host[colon + 1 ..])) return false;
        host_only = host[0..colon];
        if (ciEqSlice(host_only, "*")) return true;
    }
    var domain = host_only;
    if (host_only.len > 2 and host_only[0] == '*' and host_only[1] == '.') domain = host_only[2..];
    if (domain.len == 0 or domain[0] == '.' or domain[domain.len - 1] == '.') return false;
    if (indexOf(domain, "..") != null) return false;
    if (domain.len > 253) return false;
    var label_start: usize = 0;
    var li: usize = 0;
    while (li <= domain.len) : (li += 1) {
        if (li == domain.len or domain[li] == '.') {
            const label = domain[label_start..li];
            if (label.len == 0 or label.len > 63) return false;
            if (label[0] == '-' or label[label.len - 1] == '-') return false;
            label_start = li + 1;
        } else {
            const ch = domain[li];
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-';
            if (!ok) return false;
        }
    }
    return true;
}
fn validPatternPort(port: []const u8) bool {
    if (ciEqSlice(port, "*")) return true;
    if (port.len == 0 or port.len > 5) return false;
    var value: u32 = 0;
    for (port) |ch| {
        if (ch < '0' or ch > '9') return false;
        value = value * 10 + (ch - '0');
    }
    return value <= 65535;
}
fn patternPortValue(host: []const u8) ?c_int {
    var colon: ?usize = null;
    if (host.len > 0 and host[0] == '[') {
        const close = indexOf(host, "]") orelse return null;
        if (close + 1 < host.len and host[close + 1] == ':') colon = close + 1;
    } else {
        colon = indexOf(host, ":");
    }
    const col = colon orelse return null;
    const port = host[col + 1 ..];
    if (ciEqSlice(port, "*")) return null;
    var value: c_int = 0;
    for (port) |ch| {
        if (ch < '0' or ch > '9') return null;
        value = value * 10 + (ch - '0');
    }
    return value;
}
fn containsCiExt(hay: []const u8, needle: []const u8) bool {
    if (needle.len == 0 or hay.len < needle.len) return false;
    var i: usize = 0;
    while (i + needle.len <= hay.len) : (i += 1) {
        if (ciEqSlice(hay[i .. i + needle.len], needle)) return true;
    }
    return false;
}

fn validRelPath(path: []const u8) bool {
    if (path.len == 0 or path.len > 1024) return false;
    if (path[0] == '/' or path[0] == '\\') return false;
    if (indexOf(path, "://") != null) return false;
    if (containsCiExt(path, "%00") or containsCiExt(path, "%2e") or containsCiExt(path, "%2f") or containsCiExt(path, "%5c")) return false;
    if (containsCiExt(path, "%2500") or containsCiExt(path, "%252e") or containsCiExt(path, "%252f") or containsCiExt(path, "%255c") or containsCiExt(path, "%2525")) return false;
    if (path.len >= 2 and path[1] == ':') return false;
    var seg_start: usize = 0;
    var i: usize = 0;
    while (i <= path.len) : (i += 1) {
        if (i == path.len or path[i] == '/') {
            const seg = path[seg_start..i];
            if (seg.len == 0 or ciEqSlice(seg, "..")) return false;
            var base_end: usize = 0;
            while (base_end < seg.len and seg[base_end] != '.') base_end += 1;
            const seg_base = seg[0..base_end];
            if (ciEqSlice(seg_base, "con") or ciEqSlice(seg_base, "prn") or ciEqSlice(seg_base, "aux") or ciEqSlice(seg_base, "nul")) return false;
            if (seg_base.len == 4 and (ciEqSlice(seg_base[0..3], "com") or ciEqSlice(seg_base[0..3], "lpt")) and seg_base[3] >= '1' and seg_base[3] <= '9') return false;
            if (seg[seg.len - 1] == '.' or seg[seg.len - 1] == ' ') {
                if (!ciEqSlice(seg, ".")) return false;
            }
            seg_start = i + 1;
        } else if (path[i] == '\\' or path[i] < 0x20 or path[i] == 0x7f or path[i] == ':' or path[i] == '<' or path[i] == '>' or path[i] == '|' or path[i] == '"') return false;
    }
    return true;
}

fn isHostPermission(s: [*:0]const u8) bool {
    return validMatchPattern(abi.sliceZ(s));
}

const ArenaStrList = struct {
    items: ?[*]?[*:0]u8 = null,
    len: usize = 0,
    cap: usize = 0,
    arena: ?*abi.Arena = null,
};

fn listPush(list: *ArenaStrList, s: ?[*:0]const u8) c_int {
    if (list.len >= 4096) return abi.ERR_INVALID;
    if (list.len == list.cap) {
        const next_cap: usize = if (list.cap != 0) list.cap * 2 else 8;
        if (next_cap > 8192) return abi.ERR_INVALID;
        const mem = if_arena_alloc(list.arena, next_cap * @sizeOf(?[*:0]u8), @alignOf(?[*:0]u8)) orelse return abi.ERR_OOM;
        const next: [*]?[*:0]u8 = @ptrCast(@alignCast(mem));
        if (list.items) |old| _ = c.memcpy(@ptrCast(next), @ptrCast(old), list.len * @sizeOf(?[*:0]u8));
        list.items = next;
        list.cap = next_cap;
    }
    const items = list.items orelse return abi.ERR_OOM;
    items[list.len] = if_arena_strdup(list.arena, if (s) |p| p else "");
    if (items[list.len] == null) return abi.ERR_OOM;
    list.len += 1;
    return abi.OK;
}

fn listContains(list: *const ArenaStrList, s: [*:0]const u8) bool {
    const items = list.items orelse return false;
    var i: usize = 0;
    while (i < list.len) : (i += 1) {
        if (items[i]) |item| {
            if (c.strcmp(item, s) == 0) return true;
        }
    }
    return false;
}

fn listPushUnique(list: *ArenaStrList, s: [*:0]const u8) c_int {
    if (listContains(list, s)) return abi.OK;
    return listPush(list, s);
}

fn listPushJsonStrings(list: *ArenaStrList, arr: ?*const abi.Json) c_int {
    const value = arr orelse return abi.OK;
    if (value.type != json_array) return abi.ERR_INVALID;
    if (value.len == 0) return abi.OK;
    const items = value.items orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < value.len) : (i += 1) {
        const item: ?*const abi.Json = items[i];
        const entry = item orelse return abi.ERR_INVALID;
        if (entry.type != json_str) return abi.ERR_INVALID;
        const str = entry.string orelse return abi.ERR_INVALID;
        const rc = listPush(list, str);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}

fn listPushJsonStringsUnique(list: *ArenaStrList, arr: ?*const abi.Json) c_int {
    const value = arr orelse return abi.OK;
    if (value.type != json_array or value.len > 8192) return abi.ERR_INVALID;
    if (value.len == 0) return abi.OK;
    const items = value.items orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < value.len) : (i += 1) {
        const entry = items[i];
        if (entry.type != json_str) return abi.ERR_INVALID;
        const str = entry.string orelse return abi.ERR_INVALID;
        const rc = listPushUnique(list, str);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}

fn arenaDupOrNull(arena: ?*abi.Arena, s: ?[*:0]const u8) ?[*:0]u8 {
    const p = s orelse return null;
    return if_arena_strdup(arena, p);
}

fn arenaDupNonEmptyOrNull(arena: ?*abi.Arena, s: ?[*:0]const u8) ?[*:0]u8 {
    const p = s orelse return null;
    if (p[0] == 0) return null;
    return if_arena_strdup(arena, p);
}

fn hasPermissionImpl(m: ?*const abi.ExtManifest, permission: ?[*:0]const u8) bool {
    const manifest = m orelse return false;
    const wanted = permission orelse return false;
    if (manifest.permissions) |items| {
        var i: usize = 0;
        while (i < manifest.permission_len) : (i += 1) {
            if (items[i]) |item| {
                if (c.strcmp(item, wanted) == 0) return true;
            }
        }
    }
    if (manifest.host_permissions) |items| {
        var i: usize = 0;
        while (i < manifest.host_permission_len) : (i += 1) {
            if (items[i]) |item| {
                if (c.strcmp(item, wanted) == 0) return true;
            }
        }
    }
    return false;
}

export fn if_ext_has_permission(m: ?*const abi.ExtManifest, permission: ?[*:0]const u8) callconv(.c) bool {
    return hasPermissionImpl(m, permission);
}

export fn if_ext_parse_manifest(json_text: ?[*]const u8, len: usize, hint: c_int, out: ?*?*abi.ExtManifest, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const text = json_text orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    const out_ptr = out orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    out_ptr.* = null;
    if (len == 0 or len > 16 * 1024 * 1024) {
        setErr(err, errcap, "manifest is missing or too large");
        return abi.ERR_PARSE;
    }
    const arena = if_arena_new(8192) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    var root: ?*abi.Json = null;
    var rc = if_json_parse(arena, text, len, &root, err, errcap);
    const root_ptr = root orelse {
        if_arena_destroy(arena);
        if (rc == abi.OK) {
            setErr(err, errcap, "manifest is not a JSON object");
            rc = abi.ERR_PARSE;
        }
        return rc;
    };
    if (rc != abi.OK or root_ptr.type != json_object) {
        if_arena_destroy(arena);
        if (rc == abi.OK) {
            setErr(err, errcap, "manifest is not a JSON object");
            rc = abi.ERR_PARSE;
        }
        return rc;
    }
    const m = abi.create(abi.ExtManifest) orelse {
        if_arena_destroy(arena);
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    var success = false;
    defer {
        if (!success) {
            if_arena_destroy(arena);
            c.free(m);
        }
    }
    m.arena = arena;
    if (if_json_get(root_ptr, "manifest_version")) |mv| {
        if (mv.type != json_number or mv.number != @floor(mv.number) or mv.number < 1 or mv.number > 3) {
            setErr(err, errcap, "'manifest_version' key is missing or invalid. It must be an integer between 1 and 3.");
            return abi.ERR_PARSE;
        }
        m.manifest_version = intFromFloatClamped(mv.number);
    } else {
        m.manifest_version = 1;
    }
    m.format = if (hint != 0) hint else inferFormat(root_ptr, m.manifest_version);
    const name_value = if_json_get(root_ptr, "name");
    if (name_value == null or name_value.?.type != json_str or abi.sliceZ(name_value.?.string).len == 0) {
        setErr(err, errcap, "Required value 'name' is missing or invalid.");
        return abi.ERR_PARSE;
    }
    const version_value = if_json_get(root_ptr, "version");
    const version_ok = blk: {
        if (version_value == null or version_value.?.type != json_str) break :blk false;
        const version_slice = abi.sliceZ(version_value.?.string);
        if (validVersionString(version_slice)) break :blk true;
        if (m.format != 2 and m.format != 4) break :blk false;
        if (version_slice.len == 0 or version_slice.len > 64) break :blk false;
        if (version_slice[0] < '0' or version_slice[0] > '9') break :blk false;
        for (version_slice) |ch| {
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '.' or ch == '-' or ch == '_' or ch == '+';
            if (!ok) break :blk false;
        }
        break :blk true;
    };
    if (!version_ok) {
        setErr(err, errcap, "Required value 'version' is missing or invalid. It must be between 1-4 dot-separated integers each between 0 and 65535.");
        return abi.ERR_PARSE;
    }
    if (if_json_get(root_ptr, "description")) |desc| {
        if (desc.type != json_str) {
            setErr(err, errcap, "Invalid value for 'description'. It must be a string.");
            return abi.ERR_PARSE;
        }
    }
    m.name = if_arena_strdup(arena, if_json_get_str(root_ptr, "name", ""));
    m.version = if_arena_strdup(arena, if_json_get_str(root_ptr, "version", ""));
    m.description = if_arena_strdup(arena, if_json_get_str(root_ptr, "description", ""));
    m.raw_json = if_arena_strndup(arena, text, len);
    if (m.name == null or m.version == null or m.description == null or m.raw_json == null) {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    }
    var permissions = ArenaStrList{ .arena = arena };
    var host_permissions = ArenaStrList{ .arena = arena };
    if (if_json_get(root_ptr, "permissions")) |perms| {
        if (perms.type != json_array or perms.len > 8192) {
            setErr(err, errcap, "Invalid value for 'permissions'. It must be an array of strings.");
            return abi.ERR_PARSE;
        }
        if (perms.items) |items| {
            var i: usize = 0;
            while (i < perms.len) : (i += 1) {
                const entry = items[i];
                if (entry.type != json_str or entry.string == null) {
                    setErr(err, errcap, "Invalid value for 'permissions'. It must be an array of strings.");
                    return abi.ERR_PARSE;
                }
                const str = entry.string.?;
                if (abi.sliceZ(str).len == 0) continue;
                if (isHostPermission(str)) {
                    rc = listPushUnique(&host_permissions, str);
                } else if (indexOf(abi.sliceZ(str), "://") != null or ciEqZ(str, "<all_urls>")) {
                    setErr(err, errcap, "Invalid match pattern in 'permissions'.");
                    return abi.ERR_PARSE;
                } else {
                    rc = listPushUnique(&permissions, str);
                }
                if (rc != abi.OK) {
                    setErr(err, errcap, if (rc == abi.ERR_INVALID) "Invalid value for 'permissions'. Too many entries." else "out of memory");
                    return if (rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM;
                }
            }
        } else if (perms.len != 0) {
            setErr(err, errcap, "Invalid value for 'permissions'.");
            return abi.ERR_PARSE;
        }
    }
    {
        const host_rc = listPushJsonStringsUnique(&host_permissions, if_json_get(root_ptr, "host_permissions"));
        if (host_rc == abi.ERR_INVALID) {
            setErr(err, errcap, "Invalid value for 'host_permissions'. It must be an array of match patterns.");
            return abi.ERR_PARSE;
        }
        if (host_rc != abi.OK) {
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        }
        if (host_permissions.items) |items| {
            var i: usize = 0;
            while (i < host_permissions.len) : (i += 1) {
                const item = items[i] orelse continue;
                if (!validMatchPattern(abi.sliceZ(item))) {
                    setErr(err, errcap, "Invalid value for 'host_permissions': Invalid match pattern.");
                    return abi.ERR_PARSE;
                }
            }
        }
    }
    var optional_permissions = ArenaStrList{ .arena = arena };
    var optional_host_permissions = ArenaStrList{ .arena = arena };
    if (if_json_get(root_ptr, "optional_permissions")) |perms| {
        if (perms.type != json_array or perms.len > 8192) {
            setErr(err, errcap, "Invalid value for 'optional_permissions'. It must be an array of strings.");
            return abi.ERR_PARSE;
        }
        if (perms.items) |items| {
            var i: usize = 0;
            while (i < perms.len) : (i += 1) {
                const entry = items[i];
                if (entry.type != json_str or entry.string == null) {
                    setErr(err, errcap, "Invalid value for 'optional_permissions'.");
                    return abi.ERR_PARSE;
                }
                const str = entry.string.?;
                if (abi.sliceZ(str).len == 0) continue;
                if (isHostPermission(str)) {
                    rc = listPushUnique(&optional_host_permissions, str);
                } else if (indexOf(abi.sliceZ(str), "://") != null or ciEqZ(str, "<all_urls>")) {
                    setErr(err, errcap, "Invalid match pattern in 'optional_permissions'.");
                    return abi.ERR_PARSE;
                } else rc = listPushUnique(&optional_permissions, str);
                if (rc != abi.OK) { setErr(err, errcap, if (rc == abi.ERR_INVALID) "Invalid value for 'optional_permissions'. Too many entries." else "out of memory"); return if (rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM; }
            }
        }
    }
    {
        const oh_rc = listPushJsonStringsUnique(&optional_host_permissions, if_json_get(root_ptr, "optional_host_permissions"));
        if (oh_rc == abi.ERR_INVALID) {
            setErr(err, errcap, "Invalid value for 'optional_host_permissions'. It must be an array of match patterns.");
            return abi.ERR_PARSE;
        }
        if (oh_rc != abi.OK) {
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        }
        if (optional_host_permissions.items) |items| {
            var i: usize = 0;
            while (i < optional_host_permissions.len) : (i += 1) {
                const item = items[i] orelse continue;
                if (!validMatchPattern(abi.sliceZ(item))) {
                    setErr(err, errcap, "Invalid value for 'optional_host_permissions': Invalid match pattern.");
                    return abi.ERR_PARSE;
                }
            }
        }
    }
    m.optional_permissions = optional_permissions.items;
    m.optional_permission_len = optional_permissions.len;
    m.optional_host_permissions = optional_host_permissions.items;
    m.optional_host_permission_len = optional_host_permissions.len;
    var war_list = ArenaStrList{ .arena = arena };
    if (if_json_get(root_ptr, "web_accessible_resources")) |war| {
        if (war.type != json_array or war.len > 8192) {
            setErr(err, errcap, "Invalid value for 'web_accessible_resources'.");
            return abi.ERR_PARSE;
        }
        if (war.items) |items| {
            var i: usize = 0;
            while (i < war.len) : (i += 1) {
                const entry = items[i];
                if (entry.type == json_object) {
                    const resources = if_json_get(entry, "resources");
                    if (resources == null or resources.?.type != json_array or resources.?.len == 0) {
                        setErr(err, errcap, "Invalid value for 'web_accessible_resources': 'resources' must be a non-empty array.");
                        return abi.ERR_PARSE;
                    }
                    const matches_v = if_json_get(entry, "matches");
                    const ext_ids_v = if_json_get(entry, "extension_ids");
                    const has_matches = matches_v != null and matches_v.?.type == json_array and matches_v.?.len > 0;
                    const has_ext_ids = ext_ids_v != null and ext_ids_v.?.type == json_array and ext_ids_v.?.len > 0;
                    if (!has_matches and !has_ext_ids) {
                        setErr(err, errcap, "Invalid value for 'web_accessible_resources': each entry must specify 'matches' or 'extension_ids'.");
                        return abi.ERR_PARSE;
                    }
                    if (matches_v) |mv2| {
                        if (mv2.type != json_array or mv2.len == 0 or mv2.len > 4096) {
                            setErr(err, errcap, "Invalid value for 'web_accessible_resources': 'matches' must be a non-empty array.");
                            return abi.ERR_PARSE;
                        }
                    }
                    if (ext_ids_v) |ev| {
                        if (ev.type != json_array or ev.len == 0 or ev.len > 4096) {
                            setErr(err, errcap, "Invalid value for 'web_accessible_resources': 'extension_ids' must be a non-empty array.");
                            return abi.ERR_PARSE;
                        }
                        var probe_ids = ArenaStrList{ .arena = arena };
                        if (listPushJsonStrings(&probe_ids, ev) != abi.OK) {
                            setErr(err, errcap, "Invalid value for 'web_accessible_resources': 'extension_ids' must be strings.");
                            return abi.ERR_PARSE;
                        }
                    }
                    if (if_json_get(entry, "use_dynamic_url")) |ud| {
                        if (ud.type != json_bool) {
                            setErr(err, errcap, "Invalid value for 'web_accessible_resources': 'use_dynamic_url' must be a boolean.");
                            return abi.ERR_PARSE;
                        }
                    }
                    if (resources.?.len > 4096) {
                        setErr(err, errcap, "Invalid value for 'web_accessible_resources': too many resources.");
                        return abi.ERR_PARSE;
                    }
                    if (matches_v) |mv| {
                        var probe = ArenaStrList{ .arena = arena };
                        if (listPushJsonStrings(&probe, mv) != abi.OK) {
                            setErr(err, errcap, "Invalid value for 'web_accessible_resources': 'matches' must be match patterns.");
                            return abi.ERR_PARSE;
                        }
                        if (probe.items) |pitems| {
                            var j: usize = 0;
                            while (j < probe.len) : (j += 1) {
                                if (pitems[j]) |pat| {
                                    if (!validMatchPattern(abi.sliceZ(pat))) {
                                        setErr(err, errcap, "Invalid value for 'web_accessible_resources': Invalid match pattern.");
                                        return abi.ERR_PARSE;
                                    }
                                }
                            }
                        }
                    }
                    const war_rc = listPushJsonStrings(&war_list, resources);
                    if (war_rc != abi.OK) { setErr(err, errcap, if (war_rc == abi.ERR_INVALID) "Invalid value for 'web_accessible_resources'." else "out of memory"); return if (war_rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM; }
                } else {
                    if (entry.type != json_str or entry.string == null) {
                        setErr(err, errcap, "Invalid value for 'web_accessible_resources'. Each entry must be a string or an object with 'resources' and 'matches' or 'extension_ids'.");
                        return abi.ERR_PARSE;
                    }
                    const war_rc2 = listPushUnique(&war_list, entry.string.?);
                    if (war_rc2 != abi.OK) { setErr(err, errcap, if (war_rc2 == abi.ERR_INVALID) "Invalid value for 'web_accessible_resources'. Too many entries." else "out of memory"); return if (war_rc2 == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM; }
                }
            }
        }
    }
    m.web_accessible_resources = war_list.items;
    m.web_accessible_resource_len = war_list.len;
    m.homepage_url = arenaDupNonEmptyOrNull(arena, if_json_get_str(root_ptr, "homepage_url", null));
    m.update_url = arenaDupNonEmptyOrNull(arena, if_json_get_str(root_ptr, "update_url", null));
    m.minimum_chrome_version = arenaDupNonEmptyOrNull(arena, if_json_get_str(root_ptr, "minimum_chrome_version", null));
    m.permissions = permissions.items;
    m.permission_len = permissions.len;
    m.host_permissions = host_permissions.items;
    m.host_permission_len = host_permissions.len;
    m.background_kind = if_arena_strdup(arena, "none");
    if (m.background_kind == null) {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    }
    if (if_json_get(root_ptr, "background")) |background| {
        if (background.type != json_object) {
            setErr(err, errcap, "Invalid value for 'background'. It must be an object.");
            return abi.ERR_PARSE;
        }
        if (background.type == json_object) {
            if (if_json_get(background, "service_worker")) |swv| {
                if (swv.type != json_str or abi.sliceZ(swv.string).len == 0) {
                    setErr(err, errcap, "Invalid value for 'background.service_worker'. It must be a non-empty string.");
                    return abi.ERR_PARSE;
                }
            }
            if (if_json_get(background, "page")) |pgv| {
                if (pgv.type != json_str or abi.sliceZ(pgv.string).len == 0) {
                    setErr(err, errcap, "Invalid value for 'background.page'. It must be a non-empty string.");
                    return abi.ERR_PARSE;
                }
            }
            if (if_json_get(background, "scripts")) |scv| {
                if (scv.type != json_array or scv.len == 0 or scv.len > 1024) {
                    setErr(err, errcap, "Invalid value for 'background.scripts'. It must be a non-empty array.");
                    return abi.ERR_PARSE;
                }
            }
            const service_worker = if_json_get_str(background, "service_worker", null);
            const page = if_json_get_str(background, "page", null);
            var script_list = ArenaStrList{ .arena = arena };
            const scripts_rc = listPushJsonStrings(&script_list, if_json_get(background, "scripts"));
            if (scripts_rc != abi.OK) {
                setErr(err, errcap, if (scripts_rc == abi.ERR_INVALID) "Invalid value for 'background.scripts'. It must be an array of strings." else "out of memory");
                return if (scripts_rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM;
            }
            if (if_json_get(background, "persistent")) |pers| {
                if (pers.type != json_bool) {
                    setErr(err, errcap, "Invalid value for 'background.persistent'. It must be a boolean.");
                    return abi.ERR_PARSE;
                }
                m.background_persistent = pers.boolean;
            }
            if (if_json_get(background, "type")) |type_v| {
                if (type_v.type != json_str) {
                    setErr(err, errcap, "Invalid value for 'background.type'. It must be a string.");
                    return abi.ERR_PARSE;
                }
            }
            if (if_json_get_str(background, "type", null)) |bg_type| {
                if (!ciEqZ(bg_type, "module") and !ciEqZ(bg_type, "classic")) {
                    setErr(err, errcap, "Invalid value for 'background.type'. It must be \"module\" or \"classic\".");
                    return abi.ERR_PARSE;
                }
            }
            if (m.manifest_version >= 3 or service_worker != null) {
                m.background_persistent = false;
            } else if (if_json_get(background, "persistent") == null) {
                m.background_persistent = true;
            }
            if (service_worker) |sw| {
                if (!validRelPath(abi.sliceZ(sw))) {
                    setErr(err, errcap, "Invalid value for 'background.service_worker'.");
                    return abi.ERR_PARSE;
                }
            }
            if (page) |pg| {
                if (!validRelPath(abi.sliceZ(pg))) {
                    setErr(err, errcap, "Invalid value for 'background.page'.");
                    return abi.ERR_PARSE;
                }
            }
            if (script_list.items) |sitems| {
                var si: usize = 0;
                while (si < script_list.len) : (si += 1) {
                    if (sitems[si]) |sp| {
                        if (!validRelPath(abi.sliceZ(sp))) {
                            setErr(err, errcap, "Invalid value for 'background.scripts'.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
            }
            m.background_type = arenaDupOrNull(arena, if_json_get_str(background, "type", null));
            m.background_scripts = script_list.items;
            m.background_script_len = script_list.len;
            m.background_service_worker = arenaDupOrNull(arena, service_worker);
            m.background_page = arenaDupOrNull(arena, page);
            if (service_worker != null) {
                m.background_kind = if_arena_strdup(arena, "service_worker");
            } else if (script_list.len > 0) {
                m.background_kind = if_arena_strdup(arena, "scripts");
            } else if (page != null) {
                m.background_kind = if_arena_strdup(arena, "page");
            }
            if (m.background_kind == null) {
                setErr(err, errcap, "out of memory");
                return abi.ERR_OOM;
            }
        }
    }
    if (if_json_get(root_ptr, "background_page")) |bpv| {
        if (bpv.type != json_str or abi.sliceZ(bpv.string).len == 0) {
            setErr(err, errcap, "Invalid value for 'background_page'. It must be a non-empty string.");
            return abi.ERR_PARSE;
        }
    }
    if (m.background_page == null and ciEqZ(m.background_kind orelse "none", "none")) {
        if (if_json_get_str(root_ptr, "background_page", null)) |bp| {
            if (!validRelPath(abi.sliceZ(bp))) {
                setErr(err, errcap, "Invalid value for 'background_page'.");
                return abi.ERR_PARSE;
            }
            m.background_page = arenaDupOrNull(arena, bp);
            m.background_persistent = m.manifest_version < 3;
            m.background_kind = if_arena_strdup(arena, "page");
            if (m.background_kind == null) {
                setErr(err, errcap, "out of memory");
                return abi.ERR_OOM;
            }
        }
    }
    var action = if_json_get(root_ptr, "action");
    if (action == null or (action orelse root_ptr).type != json_object) action = if_json_get(root_ptr, "browser_action");
    if (action == null or (action orelse root_ptr).type != json_object) action = if_json_get(root_ptr, "page_action");
    if (action) |act| {
        if (act.type == json_object) {
            m.action_popup = arenaDupNonEmptyOrNull(arena, if_json_get_str(act, "default_popup", null));
            m.action_title = arenaDupOrNull(arena, if_json_get_str(act, "default_title", null));
        }
    }
    if (if_json_get(root_ptr, "sidebar_action")) |sidebar| {
        if (sidebar.type == json_object) {
            m.sidebar_panel = arenaDupNonEmptyOrNull(arena, if_json_get_str(sidebar, "default_panel", null));
            if (m.action_title == null) {
                m.action_title = arenaDupOrNull(arena, if_json_get_str(sidebar, "default_title", null));
            }
        }
    }
    if (m.sidebar_panel == null) {
        if (if_json_get(root_ptr, "side_panel")) |side_panel| {
            if (side_panel.type == json_object) {
                m.sidebar_panel = arenaDupNonEmptyOrNull(arena, if_json_get_str(side_panel, "default_path", null));
            }
        }
    }
    m.options_page = arenaDupNonEmptyOrNull(arena, if_json_get_str(root_ptr, "options_page", null));
    if (m.options_page == null) {
        if (if_json_get(root_ptr, "options_ui")) |options_ui| {
            if (options_ui.type == json_object) {
                m.options_page = arenaDupNonEmptyOrNull(arena, if_json_get_str(options_ui, "page", null));
            }
        }
    }
    m.devtools_page = arenaDupNonEmptyOrNull(arena, if_json_get_str(root_ptr, "devtools_page", null));
    m.default_locale = arenaDupNonEmptyOrNull(arena, if_json_get_str(root_ptr, "default_locale", null));
    if (m.default_locale) |dl| {
        const dl_slice = abi.sliceZ(dl);
        var dl_ok = dl_slice.len > 0 and dl_slice.len <= 32;
        for (dl_slice) |ch| {
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '_';
            if (!ok) dl_ok = false;
        }
        if (!dl_ok) {
            setErr(err, errcap, "Invalid value for 'default_locale'.");
            return abi.ERR_PARSE;
        }
    }
    if (m.minimum_chrome_version) |mcv| {
        if (!validVersionString(abi.sliceZ(mcv))) {
            setErr(err, errcap, "Invalid value for 'minimum_chrome_version'.");
            return abi.ERR_PARSE;
        }
    }
    if (m.default_locale == null) {
        const name_slice = abi.sliceZ(m.name);
        const desc_slice = abi.sliceZ(m.description);
        const uses_msg = (name_slice.len >= 6 and ciEqSlice(name_slice[0..6], "__MSG_")) or
            (desc_slice.len >= 6 and ciEqSlice(desc_slice[0..6], "__MSG_"));
        if (uses_msg) {
            setErr(err, errcap, "'default_locale' must be specified when '__MSG_' placeholders are used.");
            return abi.ERR_PARSE;
        }
    }
    m.has_declarative_net_request = if_json_get(root_ptr, "declarative_net_request") != null or
        hasPermissionImpl(m, "declarativeNetRequest") or
        hasPermissionImpl(m, "declarativeNetRequestWithHostAccess");
    if (if_json_get(root_ptr, "content_scripts")) |content_scripts| {
        if (content_scripts.type != json_array) {
            setErr(err, errcap, "Invalid value for 'content_scripts'. It must be an array.");
            return abi.ERR_PARSE;
        }
        if (content_scripts.len > 1024) {
            setErr(err, errcap, "Invalid value for 'content_scripts'. Too many entries.");
            return abi.ERR_PARSE;
        }
        if (content_scripts.type == json_array and content_scripts.len > 0) {
            const mem = if_arena_alloc_zero(arena, content_scripts.len * @sizeOf(abi.ExtContentScript), @alignOf(abi.ExtContentScript)) orelse {
                setErr(err, errcap, "out of memory");
                return abi.ERR_OOM;
            };
            m.content_scripts = @ptrCast(@alignCast(mem));
            const entries = content_scripts.items orelse {
                setErr(err, errcap, "out of memory");
                return abi.ERR_OOM;
            };
            var i: usize = 0;
            while (i < content_scripts.len) : (i += 1) {
                const item: ?*const abi.Json = entries[i];
                const entry = item orelse {
                    setErr(err, errcap, "Invalid value for 'content_scripts'. Each entry must be an object.");
                    return abi.ERR_PARSE;
                };
                if (entry.type != json_object) {
                    setErr(err, errcap, "Invalid value for 'content_scripts'. Each entry must be an object.");
                    return abi.ERR_PARSE;
                }
                const scripts = m.content_scripts orelse return abi.ERR_OOM;
                const cs = &scripts[m.content_script_len];
                var matches = ArenaStrList{ .arena = arena };
                var js_list = ArenaStrList{ .arena = arena };
                var css_list = ArenaStrList{ .arena = arena };
                {
                    const list_rc = listPushJsonStrings(&matches, if_json_get(entry, "matches"));
                    if (list_rc != abi.OK) {
                        setErr(err, errcap, if (list_rc == abi.ERR_INVALID) "Invalid value for 'content_scripts': 'matches' must be an array of strings." else "out of memory");
                        return if (list_rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM;
                    }
                }
                {
                    const list_rc = listPushJsonStrings(&js_list, if_json_get(entry, "js"));
                    if (list_rc != abi.OK) {
                        setErr(err, errcap, if (list_rc == abi.ERR_INVALID) "Invalid value for 'content_scripts': 'js' must be an array of strings." else "out of memory");
                        return if (list_rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM;
                    }
                }
                {
                    const list_rc = listPushJsonStrings(&css_list, if_json_get(entry, "css"));
                    if (list_rc != abi.OK) {
                        setErr(err, errcap, if (list_rc == abi.ERR_INVALID) "Invalid value for 'content_scripts': 'css' must be an array of strings." else "out of memory");
                        return if (list_rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM;
                    }
                }
                var exclude_matches = ArenaStrList{ .arena = arena };
                {
                    const list_rc = listPushJsonStrings(&exclude_matches, if_json_get(entry, "exclude_matches"));
                    if (list_rc != abi.OK) {
                        setErr(err, errcap, if (list_rc == abi.ERR_INVALID) "Invalid value for 'content_scripts': 'exclude_matches' must be an array of strings." else "out of memory");
                        return if (list_rc == abi.ERR_INVALID) abi.ERR_PARSE else abi.ERR_OOM;
                    }
                }
                cs.exclude_matches = exclude_matches.items;
                cs.exclude_match_len = exclude_matches.len;
                if (matches.len == 0) {
                    setErr(err, errcap, "Invalid value for 'content_scripts': 'matches' is required and must not be empty.");
                    return abi.ERR_PARSE;
                }
                if (js_list.len == 0 and css_list.len == 0) {
                    setErr(err, errcap, "Invalid value for 'content_scripts': at least one of 'js' or 'css' is required.");
                    return abi.ERR_PARSE;
                }
                if (matches.items) |mitems| {
                    var j: usize = 0;
                    while (j < matches.len) : (j += 1) {
                        if (mitems[j]) |pat| {
                            if (!validMatchPattern(abi.sliceZ(pat))) {
                                setErr(err, errcap, "Invalid value for 'content_scripts': Invalid match pattern in 'matches'.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
                if (exclude_matches.items) |eitems| {
                    var j: usize = 0;
                    while (j < exclude_matches.len) : (j += 1) {
                        if (eitems[j]) |pat| {
                            if (!validMatchPattern(abi.sliceZ(pat))) {
                                setErr(err, errcap, "Invalid value for 'content_scripts': Invalid match pattern in 'exclude_matches'.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
                if (js_list.items) |jitems| {
                    var j: usize = 0;
                    while (j < js_list.len) : (j += 1) {
                        if (jitems[j]) |fp| {
                            if (!validRelPath(abi.sliceZ(fp))) {
                                setErr(err, errcap, "Invalid value for 'content_scripts': 'js' entries must be relative paths.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
                if (css_list.items) |citems| {
                    var j: usize = 0;
                    while (j < css_list.len) : (j += 1) {
                        if (citems[j]) |fp| {
                            if (!validRelPath(abi.sliceZ(fp))) {
                                setErr(err, errcap, "Invalid value for 'content_scripts': 'css' entries must be relative paths.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
                {
                    const glob_keys = [_][*:0]const u8{ "include_globs", "exclude_globs" };
                    for (glob_keys) |gk| {
                        if (if_json_get(entry, gk)) |gv| {
                            var probe_globs = ArenaStrList{ .arena = arena };
                            if (gv.type != json_array or gv.len > 1024 or listPushJsonStrings(&probe_globs, gv) != abi.OK) {
                                setErr(err, errcap, "Invalid value for 'content_scripts': glob fields must be arrays of strings.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                    if (if_json_get(entry, "match_origin_as_fallback")) |mof| {
                        if (mof.type != json_bool) {
                            setErr(err, errcap, "Invalid value for 'content_scripts': 'match_origin_as_fallback' must be a boolean.");
                            return abi.ERR_PARSE;
                        }
                    }
                    if (if_json_get(entry, "world")) |wv| {
                        if (wv.type != json_str) {
                            setErr(err, errcap, "Invalid value for 'content_scripts': 'world' must be a string.");
                            return abi.ERR_PARSE;
                        }
                    }
                    if (if_json_get(entry, "run_at")) |rv| {
                        if (rv.type != json_str) {
                            setErr(err, errcap, "Invalid value for 'content_scripts': 'run_at' must be a string.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
                if (if_json_get(entry, "match_about_blank")) |mab| {
                    if (mab.type != json_bool) {
                        setErr(err, errcap, "Invalid value for 'content_scripts': 'match_about_blank' must be a boolean.");
                        return abi.ERR_PARSE;
                    }
                    cs.match_about_blank = mab.boolean;
                }
                if (if_json_get_str(entry, "world", null)) |world| {
                    if (!ciEqZ(world, "ISOLATED") and !ciEqZ(world, "MAIN")) {
                        setErr(err, errcap, "Invalid value for 'content_scripts': 'world' must be \"ISOLATED\" or \"MAIN\".");
                        return abi.ERR_PARSE;
                    }
                    cs.world = if_arena_strdup(arena, if (ciEqZ(world, "MAIN")) "MAIN" else "ISOLATED");
                    if (cs.world == null) {
                        setErr(err, errcap, "out of memory");
                        return abi.ERR_OOM;
                    }
                }
                cs.matches = matches.items;
                cs.match_len = matches.len;
                cs.js = js_list.items;
                cs.js_len = js_list.len;
                cs.css = css_list.items;
                cs.css_len = css_list.len;
                if (if_json_get_str(entry, "run_at", null)) |run_at| {
                    if (!ciEqZ(run_at, "document_start") and !ciEqZ(run_at, "document_end") and !ciEqZ(run_at, "document_idle")) {
                        setErr(err, errcap, "Invalid value for 'content_scripts': 'run_at' must be \"document_start\", \"document_end\" or \"document_idle\".");
                        return abi.ERR_PARSE;
                    }
                }
                const run_at_raw = if_json_get_str(entry, "run_at", "document_idle");
                cs.run_at = if_arena_strdup(arena, if (ciEqZ(run_at_raw, "document_start")) "document_start" else if (ciEqZ(run_at_raw, "document_end")) "document_end" else "document_idle");
                if (cs.run_at == null) {
                    setErr(err, errcap, "out of memory");
                    return abi.ERR_OOM;
                }
                if (if_json_get(entry, "all_frames")) |all_frames| {
                    if (all_frames.type != json_bool) {
                        setErr(err, errcap, "Invalid value for 'content_scripts': 'all_frames' must be a boolean.");
                        return abi.ERR_PARSE;
                    }
                    cs.all_frames = all_frames.boolean;
                }
                m.content_script_len += 1;
            }
        }
    }
    {
        const str_fields = [_][*:0]const u8{ "short_name", "homepage_url", "update_url", "options_page", "devtools_page", "minimum_chrome_version", "default_locale", "version_name" };
        for (str_fields) |field| {
            if (if_json_get(root_ptr, field)) |fv| {
                if (fv.type != json_str) {
                    setErr(err, errcap, "Invalid manifest field type. Expected a string.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "author")) |author| {
            if (author.type == json_object) {
                const author_keys = [_][*:0]const u8{ "name", "email", "url" };
                for (author_keys) |key| {
                    if (if_json_get(author, key)) |kv| {
                        if (kv.type != json_str) {
                            setErr(err, errcap, "Invalid value for 'author'. Expected a string or an object with string fields.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
            } else if (author.type != json_str) {
                setErr(err, errcap, "Invalid value for 'author'. Expected a string or an object with string fields.");
                return abi.ERR_PARSE;
            }
        }
        if (if_json_get(root_ptr, "developer")) |developer| {
            if (developer.type != json_object) {
                setErr(err, errcap, "Invalid value for 'developer'. It must be an object.");
                return abi.ERR_PARSE;
            }
            const developer_keys = [_][*:0]const u8{ "name", "url" };
            for (developer_keys) |key| {
                if (if_json_get(developer, key)) |kv| {
                    if (kv.type != json_str) {
                        setErr(err, errcap, "Invalid value for 'developer'. Fields must be strings.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
        if (if_json_get_str(root_ptr, "homepage_url", null)) |u| {
            const us = abi.sliceZ(u);
            if (us.len > 0 and indexOf(us, "https://") != 0 and indexOf(us, "http://") != 0) {
                setErr(err, errcap, "Invalid value for 'homepage_url'.");
                return abi.ERR_PARSE;
            }
        }
        if (if_json_get_str(root_ptr, "update_url", null)) |u| {
            const us = abi.sliceZ(u);
            if (us.len > 0 and indexOf(us, "https://") != 0 and indexOf(us, "http://") != 0) {
                setErr(err, errcap, "Invalid value for 'update_url'.");
                return abi.ERR_PARSE;
            }
        }
        const rel_fields = [_][*:0]const u8{ "options_page", "devtools_page" };
        for (rel_fields) |field| {
            if (if_json_get_str(root_ptr, field, null)) |rp| {
                if (abi.sliceZ(rp).len > 0 and !validRelPath(abi.sliceZ(rp))) {
                    setErr(err, errcap, "Invalid relative path in manifest.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (m.action_popup) |popup| {
            const ps = abi.sliceZ(popup);
            const qpos = indexOf(ps, "?") orelse ps.len;
            if (!validRelPath(ps[0..qpos])) {
                setErr(err, errcap, "Invalid value for 'default_popup'.");
                return abi.ERR_PARSE;
            }
        }
        if (m.sidebar_panel) |panel| {
            if (!validRelPath(abi.sliceZ(panel))) {
                setErr(err, errcap, "Invalid value for sidebar/side panel path.");
                return abi.ERR_PARSE;
            }
        }
        if (if_json_get(root_ptr, "icons")) |icons| {
            if (icons.type != json_object) {
                setErr(err, errcap, "Invalid value for 'icons'. It must be an object.");
                return abi.ERR_PARSE;
            }
            if (icons.items) |items| {
                var ii: usize = 0;
                while (ii < icons.len) : (ii += 1) {
                    const item = items[ii];
                    if (item.type != json_str or (abi.sliceZ(item.string).len > 0 and !validRelPath(abi.sliceZ(item.string)))) {
                        setErr(err, errcap, "Invalid value for 'icons'. Values must be relative paths.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "incognito")) |inc| {
            if (inc.type != json_str or (!ciEqZ(inc.string, "spanning") and !ciEqZ(inc.string, "split") and !ciEqZ(inc.string, "not_allowed"))) {
                setErr(err, errcap, "Invalid value for 'incognito'.");
                return abi.ERR_PARSE;
            }
        }
        if (if_json_get(root_ptr, "offline_enabled")) |oe| {
            if (oe.type != json_bool) {
                setErr(err, errcap, "Invalid value for 'offline_enabled'.");
                return abi.ERR_PARSE;
            }
        }
        if (if_json_get(root_ptr, "content_security_policy")) |csp| {
            if (csp.type == json_object) {
                const csp_fields = [_][*:0]const u8{ "extension_pages", "sandbox" };
                for (csp_fields) |field| {
                    if (if_json_get(csp, field)) |fv| {
                        if (fv.type != json_str) {
                            setErr(err, errcap, "Invalid value for 'content_security_policy'.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
            } else if (csp.type != json_str) {
                setErr(err, errcap, "Invalid value for 'content_security_policy'. It must be a string or an object.");
                return abi.ERR_PARSE;
            }
        }
        if (if_json_get(root_ptr, "declarative_net_request")) |dnr| {
            if (dnr.type != json_object) {
                setErr(err, errcap, "Invalid value for 'declarative_net_request'.");
                return abi.ERR_PARSE;
            }
            if (if_json_get(dnr, "rule_resources")) |resources| {
                if (resources.type != json_array) {
                    setErr(err, errcap, "Invalid value for 'declarative_net_request.rule_resources'.");
                    return abi.ERR_PARSE;
                }
                if (resources.len > 100) {
                    setErr(err, errcap, "Invalid value for 'declarative_net_request.rule_resources'. Too many static rulesets.");
                    return abi.ERR_PARSE;
                }
                if (resources.items) |items| {
                    var ri: usize = 0;
                    while (ri < resources.len) : (ri += 1) {
                        const item = items[ri];
                        if (item.type != json_object) {
                            setErr(err, errcap, "Invalid rule resource entry.");
                            return abi.ERR_PARSE;
                        }
                        const id_v = if_json_get(item, "id");
                        const path_v = if_json_get(item, "path");
                        if (id_v == null or id_v.?.type != json_str or abi.sliceZ(id_v.?.string).len == 0) {
                            setErr(err, errcap, "Rule resource 'id' is required.");
                            return abi.ERR_PARSE;
                        }
                        if (path_v == null or path_v.?.type != json_str or !validRelPath(abi.sliceZ(path_v.?.string))) {
                            setErr(err, errcap, "Rule resource 'path' must be a relative path.");
                            return abi.ERR_PARSE;
                        }
                        if (if_json_get(item, "enabled")) |ev| {
                            if (ev.type != json_bool) {
                                setErr(err, errcap, "Rule resource 'enabled' must be a boolean.");
                                return abi.ERR_PARSE;
                            }
                        }
                        var rj: usize = 0;
                        while (rj < ri) : (rj += 1) {
                            const other = items[rj];
                            if (other.type == json_object) {
                                if (if_json_get(other, "id")) |oid| {
                                    if (oid.type == json_str and ciEqSlice(abi.sliceZ(oid.string), abi.sliceZ(id_v.?.string))) {
                                        setErr(err, errcap, "Duplicate rule resource id.");
                                        return abi.ERR_PARSE;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "externally_connectable")) |ec| {
            if (ec.type != json_object) {
                setErr(err, errcap, "Invalid value for 'externally_connectable'.");
                return abi.ERR_PARSE;
            }
            if (if_json_get(ec, "matches")) |matches_v| {
                var probe = ArenaStrList{ .arena = arena };
                if (listPushJsonStrings(&probe, matches_v) != abi.OK) {
                    setErr(err, errcap, "Invalid value for 'externally_connectable.matches'.");
                    return abi.ERR_PARSE;
                }
                if (probe.items) |pitems| {
                    var pi: usize = 0;
                    while (pi < probe.len) : (pi += 1) {
                        if (pitems[pi]) |pat| {
                            if (!validMatchPattern(abi.sliceZ(pat))) {
                                setErr(err, errcap, "Invalid match pattern in 'externally_connectable.matches'.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
            }
            if (if_json_get(ec, "ids")) |ids_v| {
                var probe = ArenaStrList{ .arena = arena };
                if (listPushJsonStrings(&probe, ids_v) != abi.OK) {
                    setErr(err, errcap, "Invalid value for 'externally_connectable.ids'.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "commands")) |commands| {
            if (commands.type != json_object) {
                setErr(err, errcap, "Invalid value for 'commands'.");
                return abi.ERR_PARSE;
            }
            if (commands.items) |items| {
                var ci2: usize = 0;
                while (ci2 < commands.len) : (ci2 += 1) {
                    const item = items[ci2];
                    if (item.type != json_object) {
                        setErr(err, errcap, "Invalid command entry.");
                        return abi.ERR_PARSE;
                    }
                    if (if_json_get(item, "description")) |dv| {
                        if (dv.type != json_str) {
                            setErr(err, errcap, "Invalid command description.");
                            return abi.ERR_PARSE;
                        }
                    }
                    if (if_json_get(item, "global")) |gv| {
                        if (gv.type != json_bool) {
                            setErr(err, errcap, "Invalid command 'global' value.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "sandbox")) |sandbox| {
            if (sandbox.type != json_object) {
                setErr(err, errcap, "Invalid value for 'sandbox'.");
                return abi.ERR_PARSE;
            }
            if (if_json_get(sandbox, "pages")) |pages| {
                var probe = ArenaStrList{ .arena = arena };
                if (listPushJsonStrings(&probe, pages) != abi.OK or probe.len == 0) {
                    setErr(err, errcap, "Invalid value for 'sandbox.pages'.");
                    return abi.ERR_PARSE;
                }
                if (probe.items) |pitems| {
                    var pi: usize = 0;
                    while (pi < probe.len) : (pi += 1) {
                        if (pitems[pi]) |pg| {
                            if (!validRelPath(abi.sliceZ(pg))) {
                                setErr(err, errcap, "Invalid value for 'sandbox.pages'.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "chrome_url_overrides")) |overrides| {
            if (overrides.type != json_object) {
                setErr(err, errcap, "Invalid value for 'chrome_url_overrides'.");
                return abi.ERR_PARSE;
            }
            if (overrides.items) |items| {
                var oi: usize = 0;
                while (oi < overrides.len) : (oi += 1) {
                    const item = items[oi];
                    if (item.type != json_str or (abi.sliceZ(item.string).len > 0 and !validRelPath(abi.sliceZ(item.string)))) {
                        setErr(err, errcap, "Invalid value for 'chrome_url_overrides'.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "browser_specific_settings")) |bss| {
            if (bss.type != json_object) {
                setErr(err, errcap, "Invalid value for 'browser_specific_settings'.");
                return abi.ERR_PARSE;
            }
            const bss_objs = [_][*:0]const u8{ "gecko_android", "safari" };
            for (bss_objs) |key| {
                if (if_json_get(bss, key)) |sub| {
                    if (sub.type != json_object) {
                        setErr(err, errcap, "Invalid value for 'browser_specific_settings'. Entries must be objects.");
                        return abi.ERR_PARSE;
                    }
                }
            }
            if (if_json_get(bss, "gecko")) |gecko| {
                if (gecko.type != json_object) {
                    setErr(err, errcap, "Invalid value for 'browser_specific_settings.gecko'.");
                    return abi.ERR_PARSE;
                }
                if (if_json_get(gecko, "id")) |id_v| {
                    if (id_v.type != json_str or abi.sliceZ(id_v.string).len == 0 or abi.sliceZ(id_v.string).len > 256) {
                        setErr(err, errcap, "Invalid value for 'browser_specific_settings.gecko.id'.");
                        return abi.ERR_PARSE;
                    }
                }
                const gecko_str_keys = [_][*:0]const u8{ "strict_min_version", "strict_max_version", "update_url" };
                for (gecko_str_keys) |key| {
                    if (if_json_get(gecko, key)) |kv| {
                        if (kv.type != json_str) {
                            setErr(err, errcap, "Invalid value for 'browser_specific_settings.gecko'. Fields must be strings.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "applications")) |apps| {
            if (apps.type != json_object) {
                setErr(err, errcap, "Invalid value for 'applications'. It must be an object.");
                return abi.ERR_PARSE;
            }
            if (if_json_get(apps, "gecko")) |gecko| {
                if (gecko.type != json_object) {
                    setErr(err, errcap, "Invalid value for 'applications.gecko'. It must be an object.");
                    return abi.ERR_PARSE;
                }
                if (if_json_get(gecko, "id")) |id_v| {
                    if (id_v.type != json_str or abi.sliceZ(id_v.string).len == 0 or abi.sliceZ(id_v.string).len > 256) {
                        setErr(err, errcap, "Invalid value for 'applications.gecko.id'.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
    }

    {
        const obj_fields = [_][*:0]const u8{ "action", "browser_action", "page_action", "sidebar_action", "side_panel", "options_ui", "oauth2", "storage", "chrome_settings_overrides", "tts_engine", "file_handlers", "externally_connectable" };
        for (obj_fields) |field| {
            if (if_json_get(root_ptr, field)) |fv| {
                if (fv.type != json_object) {
                    setErr(err, errcap, "Invalid manifest field type. Expected an object.");
                    return abi.ERR_PARSE;
                }
            }
        }
        const action_objs = [_][*:0]const u8{ "action", "browser_action", "page_action", "sidebar_action" };
        for (action_objs) |field| {
            if (if_json_get(root_ptr, field)) |act| {
                const str_keys = [_][*:0]const u8{ "default_popup", "default_title", "default_panel", "default_icon" };
                for (str_keys) |key| {
                    if (if_json_get(act, key)) |kv| {
                        if (kv.type != json_str and !(ciEqZ(key, "default_icon") and kv.type == json_object)) {
                            setErr(err, errcap, "Invalid action field type. Expected a string.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "side_panel")) |sp| {
            if (if_json_get(sp, "default_path")) |dp| {
                if (dp.type != json_str or (abi.sliceZ(dp.string).len > 0 and !validRelPath(abi.sliceZ(dp.string)))) {
                    setErr(err, errcap, "Invalid value for 'side_panel.default_path'.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "options_ui")) |oui| {
            if (if_json_get(oui, "page")) |pg| {
                if (pg.type != json_str or (abi.sliceZ(pg.string).len > 0 and !validRelPath(abi.sliceZ(pg.string)))) {
                    setErr(err, errcap, "Invalid value for 'options_ui.page'.");
                    return abi.ERR_PARSE;
                }
            }
            const bool_keys = [_][*:0]const u8{ "open_in_tab", "chrome_style" };
            for (bool_keys) |key| {
                if (if_json_get(oui, key)) |bv| {
                    if (bv.type != json_bool) {
                        setErr(err, errcap, "Invalid value for 'options_ui'. Boolean expected.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "protocol_handlers")) |ph| {
            if (ph.type != json_array or ph.len > 256) {
                setErr(err, errcap, "Invalid value for 'protocol_handlers'.");
                return abi.ERR_PARSE;
            }
            if (ph.items) |items| {
                var pi: usize = 0;
                while (pi < ph.len) : (pi += 1) {
                    const item = items[pi];
                    if (item.type != json_object) {
                        setErr(err, errcap, "Invalid value for 'protocol_handlers'.");
                        return abi.ERR_PARSE;
                    }
                    const req = [_][*:0]const u8{ "protocol", "name", "uri" };
                    for (req) |key| {
                        const kv = if_json_get(item, key);
                        if (kv == null or kv.?.type != json_str or abi.sliceZ(kv.?.string).len == 0) {
                            setErr(err, errcap, "Invalid value for 'protocol_handlers'. protocol, name and uri are required strings.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "chrome_settings_overrides")) |cso| {
            if (if_json_get(cso, "search_provider")) |sp| {
                if (sp.type != json_object) {
                    setErr(err, errcap, "Invalid value for 'chrome_settings_overrides.search_provider'.");
                    return abi.ERR_PARSE;
                }
                const req = [_][*:0]const u8{ "name", "search_url" };
                for (req) |key| {
                    const kv = if_json_get(sp, key);
                    if (kv == null or kv.?.type != json_str or abi.sliceZ(kv.?.string).len == 0) {
                        setErr(err, errcap, "Invalid value for 'search_provider'. name and search_url are required strings.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "tts_engine")) |tts| {
            if (if_json_get(tts, "voices")) |voices| {
                if (voices.type != json_array or voices.len > 1024) {
                    setErr(err, errcap, "Invalid value for 'tts_engine.voices'.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "file_handlers")) |fh| {
            if (fh.items) |items| {
                var fi: usize = 0;
                while (fi < fh.len) : (fi += 1) {
                    if (items[fi].type != json_object) {
                        setErr(err, errcap, "Invalid value for 'file_handlers'.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "storage")) |st| {
            if (if_json_get(st, "managed_schema")) |ms| {
                if (ms.type != json_str or (abi.sliceZ(ms.string).len > 0 and !validRelPath(abi.sliceZ(ms.string)))) {
                    setErr(err, errcap, "Invalid value for 'storage.managed_schema'.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "key")) |kv| {
            if (kv.type != json_str) {
                setErr(err, errcap, "Invalid value for 'key'. It must be a string.");
                return abi.ERR_PARSE;
            }
        }
        if (if_json_get(root_ptr, "omnibox")) |omni| {
            if (omni.type != json_object) {
                setErr(err, errcap, "Invalid value for 'omnibox'. It must be an object.");
                return abi.ERR_PARSE;
            }
            if (if_json_get(omni, "keyword")) |kw| {
                if (kw.type != json_str or abi.sliceZ(kw.string).len == 0) {
                    setErr(err, errcap, "Invalid value for 'omnibox.keyword'.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "oauth2")) |oauth| {
            if (if_json_get(oauth, "client_id")) |cid| {
                if (cid.type != json_str or abi.sliceZ(cid.string).len == 0) {
                    setErr(err, errcap, "Invalid value for 'oauth2.client_id'.");
                    return abi.ERR_PARSE;
                }
            }
            if (if_json_get(oauth, "scopes")) |scopes| {
                var probe_scopes = ArenaStrList{ .arena = arena };
                if (scopes.type != json_array or scopes.len > 1024 or listPushJsonStrings(&probe_scopes, scopes) != abi.OK) {
                    setErr(err, errcap, "Invalid value for 'oauth2.scopes'.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "commands")) |commands2| {
            if (commands2.items) |citems| {
                var cix: usize = 0;
                while (cix < commands2.len) : (cix += 1) {
                    const item = citems[cix];
                    if (item.type != json_object) continue;
                    if (if_json_get(item, "suggested_key")) |sk| {
                        if (sk.type != json_object) {
                            setErr(err, errcap, "Invalid value for 'commands.suggested_key'.");
                            return abi.ERR_PARSE;
                        }
                        if (sk.items) |skitems| {
                            var ski: usize = 0;
                            while (ski < sk.len) : (ski += 1) {
                                if (skitems[ski].type != json_str) {
                                    setErr(err, errcap, "Invalid value for 'commands.suggested_key'. Values must be strings.");
                                    return abi.ERR_PARSE;
                                }
                            }
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "sandbox")) |sandbox2| {
            if (if_json_get(sandbox2, "content_security_policy")) |scp| {
                if (scp.type != json_str) {
                    setErr(err, errcap, "Invalid value for 'sandbox.content_security_policy'.");
                    return abi.ERR_PARSE;
                }
            }
        }
        if (if_json_get(root_ptr, "chrome_settings_overrides")) |cso2| {
            const cso_str = [_][*:0]const u8{ "homepage" };
            for (cso_str) |key| {
                if (if_json_get(cso2, key)) |kv| {
                    if (kv.type != json_str) {
                        setErr(err, errcap, "Invalid value for 'chrome_settings_overrides'.");
                        return abi.ERR_PARSE;
                    }
                }
            }
            if (if_json_get(cso2, "startup_pages")) |spages| {
                var probe_pages = ArenaStrList{ .arena = arena };
                if (spages.type != json_array or spages.len > 1024 or listPushJsonStrings(&probe_pages, spages) != abi.OK) {
                    setErr(err, errcap, "Invalid value for 'chrome_settings_overrides.startup_pages'.");
                    return abi.ERR_PARSE;
                }
            }
            if (if_json_get(cso2, "search_provider")) |sp2| {
                const sp_str = [_][*:0]const u8{ "keyword", "favicon_url", "suggest_url", "instant_url", "image_url", "search_url_post_params", "suggest_url_post_params", "instant_url_post_params", "image_url_post_params", "encoding" };
                for (sp_str) |key| {
                    if (if_json_get(sp2, key)) |kv| {
                        if (kv.type != json_str) {
                            setErr(err, errcap, "Invalid value for 'search_provider'. String expected.");
                            return abi.ERR_PARSE;
                        }
                    }
                }
                const sp_bool = [_][*:0]const u8{ "is_default", "prepopulated_id" };
                if (if_json_get(sp2, sp_bool[0])) |bv| {
                    if (bv.type != json_bool) {
                        setErr(err, errcap, "Invalid value for 'search_provider.is_default'.");
                        return abi.ERR_PARSE;
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "tts_engine")) |tts2| {
            if (if_json_get(tts2, "voices")) |voices2| {
                if (voices2.items) |vitems| {
                    var vix: usize = 0;
                    while (vix < voices2.len) : (vix += 1) {
                        const voice = vitems[vix];
                        if (voice.type != json_object) {
                            setErr(err, errcap, "Invalid value for 'tts_engine.voices'. Entries must be objects.");
                            return abi.ERR_PARSE;
                        }
                        const voice_str = [_][*:0]const u8{ "voice_name", "lang", "gender" };
                        for (voice_str) |key| {
                            if (if_json_get(voice, key)) |kv| {
                                if (kv.type != json_str) {
                                    setErr(err, errcap, "Invalid value for 'tts_engine.voices'. String expected.");
                                    return abi.ERR_PARSE;
                                }
                            }
                        }
                        if (if_json_get(voice, "event_types")) |et| {
                            var probe_et = ArenaStrList{ .arena = arena };
                            if (et.type != json_array or et.len > 64 or listPushJsonStrings(&probe_et, et) != abi.OK) {
                                setErr(err, errcap, "Invalid value for 'tts_engine.voices.event_types'.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "file_handlers")) |fh2| {
            if (fh2.items) |fhitems| {
                var fhix: usize = 0;
                while (fhix < fh2.len) : (fhix += 1) {
                    const handler = fhitems[fhix];
                    if (handler.type != json_object) continue;
                    const fh_str = [_][*:0]const u8{ "name", "launch_type" };
                    for (fh_str) |key| {
                        if (if_json_get(handler, key)) |kv| {
                            if (kv.type != json_str) {
                                setErr(err, errcap, "Invalid value for 'file_handlers'. String expected.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                    const fh_list = [_][*:0]const u8{ "extensions", "types" };
                    for (fh_list) |key| {
                        if (if_json_get(handler, key)) |lv| {
                            var probe_fh = ArenaStrList{ .arena = arena };
                            if (lv.type != json_array or lv.len > 1024 or listPushJsonStrings(&probe_fh, lv) != abi.OK) {
                                setErr(err, errcap, "Invalid value for 'file_handlers'. List expected.");
                                return abi.ERR_PARSE;
                            }
                        }
                    }
                }
            }
        }
        if (if_json_get(root_ptr, "user_scripts")) |us| {
            if (us.type != json_object) {
                setErr(err, errcap, "Invalid value for 'user_scripts'. It must be an object.");
                return abi.ERR_PARSE;
            }
            if (if_json_get(us, "api_script")) |api_script| {
                if (api_script.type != json_str or (abi.sliceZ(api_script.string).len > 0 and !validRelPath(abi.sliceZ(api_script.string)))) {
                    setErr(err, errcap, "Invalid value for 'user_scripts.api_script'.");
                    return abi.ERR_PARSE;
                }
            }
        }
    }

    success = true;
    out_ptr.* = m;
    return abi.OK;
}

export fn if_ext_manifest_destroy(m: ?*abi.ExtManifest) callconv(.c) void {
    const manifest = m orelse return;
    if (manifest.arena) |arena| if_arena_destroy(arena);
    c.free(manifest);
}

export fn if_ext_match_pattern(pattern: ?[*:0]const u8, url: ?[*:0]const u8) callconv(.c) bool {
    const pattern_ptr = pattern orelse return false;
    const url_ptr = url orelse return false;
    const arena = if_arena_new(4096) orelse return false;
    defer if_arena_destroy(arena);
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, url_ptr, &parsed) != abi.OK or parsed.scheme == null) return false;
    const pattern_slice = abi.sliceZ(pattern_ptr);
    if (!validMatchPattern(pattern_slice)) return false;
    if (c.strcmp(pattern_ptr, "<all_urls>") == 0) {
        return ciEqZ(parsed.scheme, "http") or ciEqZ(parsed.scheme, "https") or ciEqZ(parsed.scheme, "file") or ciEqZ(parsed.scheme, "ftp") or ciEqZ(parsed.scheme, "ws") or ciEqZ(parsed.scheme, "wss");
    }
    const sep = indexOf(pattern_slice, "://") orelse return false;
    if (sep == 0 or sep >= 32) return false;
    const scheme_slice = pattern_slice[0..sep];
    if (ciEqSlice(scheme_slice, "*")) {
        if (!ciEqZ(parsed.scheme, "http") and !ciEqZ(parsed.scheme, "https")) return false;
    } else if (!ciEqSlice(scheme_slice, abi.sliceZ(parsed.scheme orelse return false))) {
        return false;
    }
    const rest = pattern_slice[sep + 3 ..];
    var host_end: usize = 0;
    while (host_end < rest.len and rest[host_end] != '/') host_end += 1;
    const path_pattern: []const u8 = if (host_end < rest.len) rest[host_end..] else "/*";
    var host_len = host_end;
    var colon: ?usize = null;
    var i: usize = 0;
    while (i < host_len) : (i += 1) {
        if (rest[i] == ':') colon = i;
    }
    if (colon) |col| {
        if (host_len > 0 and rest[0] == '[') {
            if (indexOf(rest[0..host_len], "]")) |close| host_len = close + 1;
        } else host_len = col;
    }
    const host_pattern = rest[0..host_len];
    var host_ok = false;
    if (ciEqZ(parsed.scheme, "file")) {
        host_ok = host_len == 0 or (host_len == 1 and host_pattern[0] == '*') or ciEqSlice(host_pattern, "localhost");
    } else if (host_len == 1 and host_pattern[0] == '*') {
        if (parsed.host) |h| host_ok = h[0] != 0;
    } else if (host_len > 2 and host_pattern[0] == '*' and host_pattern[1] == '.') {
        const suffix = host_pattern[1..];
        if (parsed.host) |h| {
            const url_host = abi.sliceZ(h);
            if (url_host.len == suffix.len - 1) {
                host_ok = ciEqSlice(suffix[1..], url_host);
            } else if (url_host.len > suffix.len) {
                host_ok = ciEqSlice(url_host[url_host.len - suffix.len ..], suffix);
            }
        }
    } else {
        if (parsed.host) |h| host_ok = ciEqSlice(host_pattern, abi.sliceZ(h));
    }
    if (!host_ok) return false;
    if (patternPortValue(rest[0..host_end])) |want_port| {
        var have_port = parsed.port;
        if (have_port <= 0) {
            have_port = if (ciEqZ(parsed.scheme, "https") or ciEqZ(parsed.scheme, "wss")) 443 else if (ciEqZ(parsed.scheme, "ftp")) 21 else 80;
        }
        if (have_port != want_port) return false;
    }
    var path_buf: abi.Buf = undefined;
    if_buf_init(&path_buf);
    defer if_buf_free(&path_buf);
    var path_text: [*:0]const u8 = "/";
    if (parsed.path) |p| {
        if (p[0] != 0) path_text = p;
    }
    if (if_buf_append_str(&path_buf, path_text) != abi.OK) return false;
    if (parsed.query) |query| {
        if (query[0] != 0) {
            if (if_buf_append_char(&path_buf, '?') != abi.OK) return false;
            if (if_buf_append_str(&path_buf, query) != abi.OK) return false;
        }
    }
    const target: [*:0]const u8 = if_buf_cstr(&path_buf) orelse return false;
    return globMatchCs(path_pattern, abi.sliceZ(target));
}

fn dumpList(out: *abi.Buf, label: [*:0]const u8, items: ?[*]?[*:0]u8, len: usize) c_int {
    if (if_buf_appendf(out, "%s (%zu):", label, len) != abi.OK) return abi.ERR_OOM;
    if (items) |arr| {
        var i: usize = 0;
        while (i < len) : (i += 1) {
            const item: [*:0]const u8 = arr[i] orelse "";
            if (if_buf_appendf(out, " %s", item) != abi.OK) return abi.ERR_OOM;
        }
    }
    if (if_buf_append_char(out, '\n') != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}

export fn if_ext_manifest_dump(m: ?*const abi.ExtManifest, out: ?*abi.Buf) callconv(.c) c_int {
    const manifest = m orelse return abi.ERR_INVALID;
    const out_buf = out orelse return abi.ERR_INVALID;
    const name: [*:0]const u8 = manifest.name orelse "";
    const version: [*:0]const u8 = manifest.version orelse "";
    const description: [*:0]const u8 = manifest.description orelse "";
    if (if_buf_appendf(out_buf, "format: %s\nname: %s\nversion: %s\nmanifest_version: %d\ndescription: %s\n", if_ext_format_name(manifest.format), name, version, manifest.manifest_version, description) != abi.OK) return abi.ERR_OOM;
    if (dumpList(out_buf, "permissions", manifest.permissions, manifest.permission_len) != abi.OK) return abi.ERR_OOM;
    if (dumpList(out_buf, "host_permissions", manifest.host_permissions, manifest.host_permission_len) != abi.OK) return abi.ERR_OOM;
    const background_kind: [*:0]const u8 = manifest.background_kind orelse "none";
    if (if_buf_appendf(out_buf, "background: %s\n", background_kind) != abi.OK) return abi.ERR_OOM;
    if (manifest.background_service_worker) |sw| {
        if (if_buf_appendf(out_buf, "background_service_worker: %s\n", sw) != abi.OK) return abi.ERR_OOM;
    }
    if (manifest.background_page) |page| {
        if (if_buf_appendf(out_buf, "background_page: %s\n", page) != abi.OK) return abi.ERR_OOM;
    }
    if (dumpList(out_buf, "background_scripts", manifest.background_scripts, manifest.background_script_len) != abi.OK) return abi.ERR_OOM;
    const action_popup: [*:0]const u8 = manifest.action_popup orelse "";
    const action_title: [*:0]const u8 = manifest.action_title orelse "";
    const options_page: [*:0]const u8 = manifest.options_page orelse "";
    const sidebar_panel: [*:0]const u8 = manifest.sidebar_panel orelse "";
    const devtools_page: [*:0]const u8 = manifest.devtools_page orelse "";
    const default_locale: [*:0]const u8 = manifest.default_locale orelse "";
    const dnr_text: [*:0]const u8 = if (manifest.has_declarative_net_request) "yes" else "no";
    if (if_buf_appendf(out_buf, "action_popup: %s\naction_title: %s\noptions_page: %s\nsidebar_panel: %s\ndevtools_page: %s\ndefault_locale: %s\ndeclarative_net_request: %s\n", action_popup, action_title, options_page, sidebar_panel, devtools_page, default_locale, dnr_text) != abi.OK) return abi.ERR_OOM;
    if (if_buf_appendf(out_buf, "content_scripts: %zu\n", manifest.content_script_len) != abi.OK) return abi.ERR_OOM;
    if (manifest.content_scripts) |scripts| {
        var i: usize = 0;
        while (i < manifest.content_script_len) : (i += 1) {
            const cs = &scripts[i];
            const run_at: [*:0]const u8 = cs.run_at orelse "";
            const all_frames_text: [*:0]const u8 = if (cs.all_frames) "yes" else "no";
            if (if_buf_appendf(out_buf, "content_script[%zu] run_at=%s all_frames=%s matches:", i, run_at, all_frames_text) != abi.OK) return abi.ERR_OOM;
            if (cs.matches) |matches| {
                var j: usize = 0;
                while (j < cs.match_len) : (j += 1) {
                    const item: [*:0]const u8 = matches[j] orelse "";
                    if (if_buf_appendf(out_buf, " %s", item) != abi.OK) return abi.ERR_OOM;
                }
            }
            if (if_buf_append_str(out_buf, " js:") != abi.OK) return abi.ERR_OOM;
            if (cs.js) |js_items| {
                var j: usize = 0;
                while (j < cs.js_len) : (j += 1) {
                    const item: [*:0]const u8 = js_items[j] orelse "";
                    if (if_buf_appendf(out_buf, " %s", item) != abi.OK) return abi.ERR_OOM;
                }
            }
            if (if_buf_append_str(out_buf, " css:") != abi.OK) return abi.ERR_OOM;
            if (cs.css) |css_items| {
                var j: usize = 0;
                while (j < cs.css_len) : (j += 1) {
                    const item: [*:0]const u8 = css_items[j] orelse "";
                    if (if_buf_appendf(out_buf, " %s", item) != abi.OK) return abi.ERR_OOM;
                }
            }
            if (if_buf_append_char(out_buf, '\n') != abi.OK) return abi.ERR_OOM;
        }
    }
    return abi.OK;
}


fn appendManifestJson(out: *abi.Buf, m: *const abi.ExtManifest) c_int {
    var rc = if_buf_append_str(out, "{\"format\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, if_ext_format_name(m.format));
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"name\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.name);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"version\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.version);
    if (rc == abi.OK) rc = if_buf_appendf(out, ",\"manifest_version\":%d,\"description\":", m.manifest_version);
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.description);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"default_locale\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.default_locale);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"permissions\":[");
    if (rc == abi.OK) {
        if (m.permissions) |items| {
            var i: usize = 0;
            while (i < m.permission_len and rc == abi.OK) : (i += 1) {
                if (i > 0) rc = if_buf_append_char(out, ',');
                if (rc == abi.OK) rc = appendJsonEscaped(out, items[i]);
            }
        }
    }
    if (rc == abi.OK) rc = if_buf_append_str(out, "],\"host_permissions\":[");
    if (rc == abi.OK) {
        if (m.host_permissions) |items| {
            var i: usize = 0;
            while (i < m.host_permission_len and rc == abi.OK) : (i += 1) {
                if (i > 0) rc = if_buf_append_char(out, ',');
                if (rc == abi.OK) rc = appendJsonEscaped(out, items[i]);
            }
        }
    }
    if (rc == abi.OK) rc = if_buf_append_str(out, "],\"background_kind\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.background_kind);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"background_service_worker\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.background_service_worker);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"action_popup\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.action_popup);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"action_title\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.action_title);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"options_page\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.options_page);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"sidebar_panel\":");
    if (rc == abi.OK) rc = appendJsonEscaped(out, m.sidebar_panel);
    if (rc == abi.OK) rc = if_buf_appendf(out, ",\"content_scripts\":%zu,\"declarative_net_request\":%s}", m.content_script_len, if (m.has_declarative_net_request) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"));
    return rc;
}
fn packageKindHint(kind: c_int) c_int {
    return switch (kind) {
        1 => 1,
        2 => 2,
        3 => 3,
        4 => 4,
        else => 0,
    };
}
fn entryBasename(name: []const u8) []const u8 {
    var i = name.len;
    while (i > 0) {
        i -= 1;
        if (name[i] == '/') return name[i + 1 ..];
    }
    return name;
}
fn entryDirPrefix(name: []const u8) []const u8 {
    var i = name.len;
    while (i > 0) {
        i -= 1;
        if (name[i] == '/') return name[0 .. i + 1];
    }
    return "";
}
fn findEntryShallow(entries: [*]const ZipEntry, count: usize, basename: []const u8) ?usize {
    var best: ?usize = null;
    var best_depth: usize = 0;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (!ciEqSlice(entryBasename(entries[i].name), basename)) continue;
        var depth: usize = 0;
        for (entries[i].name) |ch| {
            if (ch == '/') depth += 1;
        }
        if (best == null or depth < best_depth) {
            best = i;
            best_depth = depth;
        }
    }
    return best;
}
fn xmlTextBetween(text: []const u8, open_tag: []const u8, close_tag: []const u8) ?[]const u8 {
    const at = indexOf(text, open_tag) orelse return null;
    const start = at + open_tag.len;
    const end_rel = indexOf(text[start..], close_tag) orelse return null;
    return text[start .. start + end_rel];
}
fn plistStringValue(text: []const u8, key: []const u8) ?[]const u8 {
    var needle_buf: [128]u8 = undefined;
    if (key.len + 11 > needle_buf.len) return null;
    _ = c.memcpy(&needle_buf, "<key>", 5);
    _ = c.memcpy(needle_buf[5..].ptr, key.ptr, key.len);
    _ = c.memcpy(needle_buf[5 + key.len ..].ptr, "</key>", 6);
    const at = indexOf(text, needle_buf[0 .. 11 + key.len]) orelse return null;
    const rest = text[at + 11 + key.len ..];
    return xmlTextBetween(rest, "<string>", "</string>");
}
fn synthManifestJson(text: []const u8, kind: c_int, out: *abi.Buf) bool {
    var name: []const u8 = "";
    var version: []const u8 = "";
    var description: []const u8 = "";
    if (kind == 4) {
        name = plistStringValue(text, "CFBundleDisplayName") orelse plistStringValue(text, "CFBundleName") orelse "";
        version = plistStringValue(text, "CFBundleShortVersionString") orelse plistStringValue(text, "CFBundleVersion") orelse "";
        description = plistStringValue(text, "CFBundleGetInfoString") orelse "";
    } else {
        name = xmlTextBetween(text, "<name>", "</name>") orelse "";
        description = xmlTextBetween(text, "<description>", "</description>") orelse "";
        if (indexOf(text, "version=\"")) |at| {
            const start = at + 9;
            var end = start;
            while (end < text.len and text[end] != '"') end += 1;
            version = text[start..end];
        } else if (indexOf(text, "version='")) |at| {
            const start = at + 9;
            var end = start;
            while (end < text.len and text[end] != '\'') end += 1;
            version = text[start..end];
        }
    }
    if (name.len == 0 and version.len == 0) return false;
    if (name.len == 0) name = "Extension";
    if (!validVersionString(version)) version = "1.0";
    var rc = if_buf_append_str(out, "{\"manifest_version\":2,\"name\":");
    if (rc == abi.OK) rc = appendJsonEscapedSlice(out, name);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"version\":");
    if (rc == abi.OK) rc = appendJsonEscapedSlice(out, version);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"description\":");
    if (rc == abi.OK) rc = appendJsonEscapedSlice(out, description);
    if (rc == abi.OK) rc = if_buf_append_char(out, '}');
    return rc == abi.OK;
}
fn resolveMsgField(m: *abi.ExtManifest, field: *?[*:0]u8, set: ?*anyopaque) void {
    const value = field.* orelse return;
    const text = abi.sliceZ(value);
    if (text.len < 9 or !ciEqSlice(text[0..6], "__MSG_") or !ciEqSlice(text[text.len - 2 ..], "__")) return;
    const name = text[6 .. text.len - 2];
    var name_buf: [256]u8 = undefined;
    if (name.len >= name_buf.len) return;
    _ = c.memcpy(&name_buf, name.ptr, name.len);
    name_buf[name.len] = 0;
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_ext_locales_get_message(set, @ptrCast(&name_buf), "[]", &buf) != abi.OK or buf.len == 0) return;
    const resolved = if_buf_cstr(&buf) orelse return;
    if (if_arena_strdup(m.arena, resolved)) |dup| field.* = dup;
}
fn wireLocalesAndResolve(dest_dir: [*:0]const u8, prefix: []const u8, manifest: ?*abi.ExtManifest) void {
    var dir = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(dir.data);
    if (if_buf_append_str(&dir, dest_dir) != abi.OK) return;
    const dest = abi.sliceZ(dest_dir);
    if (prefix.len > 0) {
        if (dest.len == 0 or dest[dest.len - 1] != '/') {
            if (if_buf_append_char(&dir, '/') != abi.OK) return;
        }
        if (if_buf_append(&dir, prefix.ptr, prefix.len) != abi.OK) return;
        while (dir.len > 1) {
            const d = dir.data orelse break;
            if (d[dir.len - 1] != '/') break;
            dir.len -= 1;
            d[dir.len] = 0;
        }
    }
    const dir_z: [*:0]const u8 = @ptrCast(dir.data orelse return);
    var keep_buf: [64]u8 = undefined;
    var keep_z: ?[*:0]const u8 = null;
    if (localeForManifest(manifest)) |loc| {
        const loc_slice = abi.sliceZ(loc);
        if (loc_slice.len < keep_buf.len) {
            _ = c.memcpy(&keep_buf, loc_slice.ptr, loc_slice.len);
            keep_buf[loc_slice.len] = 0;
            keep_z = @ptrCast(&keep_buf);
        }
    }
    const m = manifest orelse {
        _ = if_ext_set_locale_source(dir_z, keep_z);
        return;
    };
    var default_locale: [*:0]const u8 = "en";
    if (m.default_locale) |d| {
        if (d[0] != 0) default_locale = d;
    }
    _ = registerLocaleSource(m, dir_z, keep_z);
    const want: [*:0]const u8 = keep_z orelse default_locale;
    const set = if_ext_locales_open(dir_z, want, default_locale) orelse return;
    defer if_ext_locales_close(set);
    resolveMsgField(m, &m.name, set);
    resolveMsgField(m, &m.description, set);
    resolveMsgField(m, &m.action_title, set);
    _ = registerLocaleSource(m, dir_z, keep_z);
}

const StorageEntry = extern struct {
    key: ?[*:0]u8,
    json_value: ?[*:0]u8,
};

const StorageInternal = extern struct {
    path: ?[*:0]u8,
    entries: ?[*]StorageEntry,
    len: usize,
    cap: usize,
    total_bytes: usize = 0,
};
var storage_tmp_seq: u64 = 0;

fn storagePersist(s: *StorageInternal) c_int {
    const path = s.path orelse return abi.OK;
    var out: abi.Buf = undefined;
    if_buf_init(&out);
    defer if_buf_free(&out);
    if (if_buf_append_char(&out, '{') != abi.OK) return abi.ERR_OOM;
    if (s.entries) |entries| {
        var i: usize = 0;
        while (i < s.len) : (i += 1) {
            if (i > 0) if (if_buf_append_char(&out, ',') != abi.OK) return abi.ERR_OOM;
            if (appendJsonEscaped(&out, entries[i].key) != abi.OK) return abi.ERR_OOM;
            if (if_buf_append_char(&out, ':') != abi.OK) return abi.ERR_OOM;
            if (if_buf_append_str(&out, entries[i].json_value) != abi.OK) return abi.ERR_OOM;
        }
    }
    if (if_buf_append_char(&out, '}') != abi.OK) return abi.ERR_OOM;
    var tmp: abi.Buf = undefined;
    if_buf_init(&tmp);
    defer if_buf_free(&tmp);
    if (if_buf_append_str(&tmp, path) != abi.OK) return abi.ERR_OOM;
    storage_tmp_seq += 1;
    if (if_buf_appendf(&tmp, ".tmp%llu", storage_tmp_seq) != abi.OK) return abi.ERR_OOM;
    if (if_buf_append_char(&tmp, 0) != abi.OK) return abi.ERR_OOM;
    const tmp_path: [*:0]const u8 = @ptrCast(tmp.data orelse return abi.ERR_OOM);
    const fp = c.fopen(tmp_path, "wb") orelse return abi.ERR_IO;
    var ok = true;
    if (out.len > 0 and c.fwrite(out.data, 1, out.len, fp) != out.len) ok = false;
    if (c.fclose(fp) != 0) ok = false;
    if (!ok) {
        _ = c.remove(tmp_path);
        return abi.ERR_IO;
    }
    if (c.rename(tmp_path, path) != 0) {
        _ = c.remove(tmp_path);
        return abi.ERR_IO;
    }
    return abi.OK;
}

fn storageTotalBytes(s: *const StorageInternal) usize {
    return s.total_bytes;
}

fn storageSetMemory(s: *StorageInternal, key: [*:0]const u8, json_value: [*:0]const u8) c_int {
    if (key[0] == 0 or c.strlen(key) > 8192) return abi.ERR_INVALID;
    if (c.strlen(json_value) > 16 * 1024 * 1024) return abi.ERR_INVALID;
    if (s.entries) |entries| {
        var i: usize = 0;
        while (i < s.len) : (i += 1) {
            if (entries[i].key) |existing| {
                if (c.strcmp(existing, key) == 0) {
                    const old_len = c.strlen(entries[i].json_value orelse "");
                    if (s.total_bytes - old_len + c.strlen(json_value) > 64 * 1024 * 1024) return abi.ERR_INVALID;
                    const copy = abi.dupeZ(json_value) orelse return abi.ERR_OOM;
                    c.free(entries[i].json_value);
                    entries[i].json_value = copy;
                    s.total_bytes = s.total_bytes - old_len + c.strlen(json_value);
                    return abi.OK;
                }
            }
        }
    }
    if (storageTotalBytes(s) + c.strlen(key) + c.strlen(json_value) > 64 * 1024 * 1024) return abi.ERR_INVALID;
    if (s.len >= 100000) return abi.ERR_INVALID;
    if (s.len == s.cap) {
        const next_cap: usize = if (s.cap != 0) s.cap * 2 else 16;
        if (next_cap > 131072) return abi.ERR_INVALID;
        const mem = c.realloc(s.entries, next_cap * @sizeOf(StorageEntry)) orelse return abi.ERR_OOM;
        s.entries = @ptrCast(@alignCast(mem));
        s.cap = next_cap;
    }
    const entries = s.entries orelse return abi.ERR_OOM;
    entries[s.len].key = abi.dupeZ(key);
    entries[s.len].json_value = abi.dupeZ(json_value);
    s.total_bytes += c.strlen(key) + c.strlen(json_value);
    if (entries[s.len].key == null or entries[s.len].json_value == null) {
        s.total_bytes -= c.strlen(key) + c.strlen(json_value);
        c.free(entries[s.len].key);
        c.free(entries[s.len].json_value);
        entries[s.len].key = null;
        entries[s.len].json_value = null;
        return abi.ERR_OOM;
    }
    s.len += 1;
    return abi.OK;
}

export fn if_ext_storage_open(path: ?[*:0]const u8) callconv(.c) ?*abi.ExtStorage {
    const s = abi.create(StorageInternal) orelse return null;
    if (path) |p| {
        s.path = abi.dupeZ(p);
        if (s.path == null) {
            c.free(s);
            return null;
        }
    }
    const path_ptr = path orelse return @ptrCast(s);
    const fp = c.fopen(path_ptr, "rb") orelse return @ptrCast(s);
    var content: abi.Buf = undefined;
    if_buf_init(&content);
    var load_failed = false;
    while (true) {
        var chunk: [8192]u8 = undefined;
        const n = c.fread(&chunk, 1, chunk.len, fp);
        if (n > 0) {
            if (content.len + n > 64 * 1024 * 1024) {
                load_failed = true;
                break;
            }
            if (if_buf_append(&content, &chunk, n) != abi.OK) {
                load_failed = true;
                break;
            }
        }
        if (n < chunk.len) {
            if (ferror(fp) != 0) load_failed = true;
            break;
        }
    }
    _ = c.fclose(fp);
    if (!load_failed and content.len > 0) {
        const arena = if_arena_new(8192);
        if (arena == null) {
            load_failed = true;
        } else {
            var root: ?*abi.Json = null;
            if (if_json_parse(arena, content.data, content.len, &root, null, 0) != abi.OK or root == null) {
                load_failed = true;
            } else if (root.?.type != json_object or (root.?.len > 0 and (root.?.keys == null or root.?.items == null))) {
                load_failed = true;
            } else if (root.?.keys) |keys| {
                if (root.?.items) |items| {
                    var i: usize = 0;
                    while (i < root.?.len) : (i += 1) {
                        var value: abi.Buf = undefined;
                        if_buf_init(&value);
                        const key = keys[i];
                        const item: ?*const abi.Json = items[i];
                        if (key == null or item == null or if_json_stringify(item, &value) != abi.OK) {
                            load_failed = true;
                        } else {
                            const value_text: [*:0]const u8 = if_buf_cstr(&value) orelse "";
                            if (storageSetMemory(s, key.?, value_text) != abi.OK) load_failed = true;
                        }
                        if_buf_free(&value);
                        if (load_failed) break;
                    }
                }
            }
            if_arena_destroy(arena);
        }
    }
    if_buf_free(&content);
    if (load_failed) {
        if_ext_storage_close(@ptrCast(s));
        return null;
    }
    return @ptrCast(s);
}

export fn if_ext_storage_close(s_in: ?*abi.ExtStorage) callconv(.c) void {
    const raw = s_in orelse return;
    const s: *StorageInternal = @ptrCast(@alignCast(raw));
    if (s.entries) |entries| {
        var i: usize = 0;
        while (i < s.len) : (i += 1) {
            c.free(entries[i].key);
            c.free(entries[i].json_value);
        }
    }
    c.free(s.entries);
    c.free(s.path);
    c.free(s);
}

export fn if_ext_storage_set(s_in: ?*abi.ExtStorage, key: ?[*:0]const u8, json_value: ?[*:0]const u8) callconv(.c) c_int {
    const raw = s_in orelse return abi.ERR_INVALID;
    const key_ptr = key orelse return abi.ERR_INVALID;
    const value_ptr = json_value orelse return abi.ERR_INVALID;
    const s: *StorageInternal = @ptrCast(@alignCast(raw));
    const arena = if_arena_new(4096) orelse return abi.ERR_OOM;
    var parsed: ?*abi.Json = null;
    const rc = if_json_parse(arena, value_ptr, c.strlen(value_ptr), &parsed, null, 0);
    if_arena_destroy(arena);
    if (rc != abi.OK or parsed == null) return abi.ERR_INVALID;
    var old_value: ?[*:0]u8 = null;
    const get_rc = if_ext_storage_get(s_in, key_ptr, &old_value);
    if (get_rc != abi.OK and get_rc != abi.ERR_NOT_FOUND) return get_rc;
    const had_old = get_rc == abi.OK;
    defer c.free(old_value);
    const set_rc = storageSetMemory(s, key_ptr, value_ptr);
    if (set_rc != abi.OK) return set_rc;
    const persist_rc = storagePersist(s);
    if (persist_rc != abi.OK) {
        if (had_old) {
            _ = storageSetMemory(s, key_ptr, old_value orelse "null");
        } else {
            _ = storageRemoveMemory(s, key_ptr);
        }
        return persist_rc;
    }
    return abi.OK;
}

export fn if_ext_storage_get(s_in: ?*abi.ExtStorage, key: ?[*:0]const u8, out_json: ?*?[*:0]u8) callconv(.c) c_int {
    const raw = s_in orelse return abi.ERR_INVALID;
    const key_ptr = key orelse return abi.ERR_INVALID;
    const out_ptr = out_json orelse return abi.ERR_INVALID;
    const s: *StorageInternal = @ptrCast(@alignCast(raw));
    out_ptr.* = null;
    if (s.entries) |entries| {
        var i: usize = 0;
        while (i < s.len) : (i += 1) {
            if (entries[i].key) |existing| {
                if (c.strcmp(existing, key_ptr) == 0) {
                    const value: [*:0]const u8 = entries[i].json_value orelse "";
                    out_ptr.* = abi.dupeZ(value);
                    return if (out_ptr.* != null) abi.OK else abi.ERR_OOM;
                }
            }
        }
    }
    return abi.ERR_NOT_FOUND;
}

fn storageRemoveMemory(s: *StorageInternal, key: [*:0]const u8) bool {
    if (s.entries) |entries| {
        var i: usize = 0;
        while (i < s.len) : (i += 1) {
            if (entries[i].key) |existing| {
                if (c.strcmp(existing, key) == 0) {
                    s.total_bytes -= c.strlen(entries[i].key orelse "") + c.strlen(entries[i].json_value orelse "");
                    c.free(entries[i].key);
                    c.free(entries[i].json_value);
                    if (i + 1 < s.len) {
                        _ = c.memmove(&entries[i], &entries[i + 1], (s.len - i - 1) * @sizeOf(StorageEntry));
                    }
                    s.len -= 1;
                    return true;
                }
            }
        }
    }
    return false;
}
export fn if_ext_storage_remove(s_in: ?*abi.ExtStorage, key: ?[*:0]const u8) callconv(.c) c_int {
    const raw = s_in orelse return abi.ERR_INVALID;
    const key_ptr = key orelse return abi.ERR_INVALID;
    const s: *StorageInternal = @ptrCast(@alignCast(raw));
    var old_value: ?[*:0]u8 = null;
    const get_rc = if_ext_storage_get(s_in, key_ptr, &old_value);
    if (get_rc == abi.ERR_NOT_FOUND) return abi.OK;
    if (get_rc != abi.OK) return get_rc;
    defer c.free(old_value);
    if (!storageRemoveMemory(s, key_ptr)) return abi.OK;
    const persist_rc = storagePersist(s);
    if (persist_rc != abi.OK) {
        _ = storageSetMemory(s, key_ptr, old_value orelse "null");
        return persist_rc;
    }
    return abi.OK;
}

extern fn if_ea_dnr_regex_matches(regex: ?[*:0]const u8, text: ?[*:0]const u8, case_sensitive: bool) bool;
extern fn if_ea_dnr_url_filter_matches(filter: ?[*:0]const u8, url: ?[*:0]const u8, case_sensitive: bool) bool;
extern fn if_ea_dnr_url_filter_maybe_matches(filter: ?[*:0]const u8, url: ?[*:0]const u8, case_sensitive: bool) bool;
extern fn if_ea_dnr_regex_maybe_matches(regex: ?[*:0]const u8, url: ?[*:0]const u8, case_sensitive: bool) bool;
extern fn if_ea_dnr_regex_substitute(regex: ?[*:0]const u8, text: ?[*:0]const u8, case_sensitive: bool, substitution: ?[*:0]const u8, out: *?[*:0]u8) c_int;
extern fn if_ea_dnr_is_regex_supported(regex: ?[*:0]const u8, case_sensitive: bool, out_supported: *bool, out_reason: *?[*:0]u8) c_int;
extern fn if_ea_dnr_transform_url(url: ?[*:0]const u8, transform_json: ?[*:0]const u8, out: *?[*:0]u8) c_int;
extern fn if_ea_dnr_validate_transform(transform_json: ?[*:0]const u8) bool;

fn dnrActionRank(action: c_int) c_int {
    return switch (action) {
        6 => 6,
        3 => 5,
        1 => 4,
        4 => 3,
        2 => 2,
        else => 1,
    };
}

const multi_suffixes_ext = [_][]const u8{
        "ac.ae", "ac.cn", "ac.cr", "ac.cy", "ac.fj", "ac.id",
        "ac.il", "ac.in", "ac.ir", "ac.jp", "ac.ke", "ac.kr",
        "ac.ma", "ac.mz", "ac.ni", "ac.nz", "ac.pa", "ac.ru",
        "ac.th", "ac.tz", "ac.ug", "ac.uk", "ac.za", "ac.zm",
        "ac.zw", "ad.jp", "aero.mv", "afraid.org", "ah.cn", "alwaysdata.net",
        "appspot.com", "art.br", "art.dz", "arts.ro", "asn.au", "azurewebsites.net",
        "bel.tr", "bitbucket.io", "biz.cy", "biz.mv", "biz.pl", "biz.tr",
        "biz.vn", "bj.cn", "blogspot.com", "busan.kr", "chungbuk.kr", "chungnam.kr",
        "cloudfront.net", "club.tw", "co.ao", "co.at", "co.cr", "co.gy",
        "co.hu", "co.id", "co.il", "co.in", "co.ir", "co.jp",
        "co.ke", "co.kr", "co.ma", "co.mz", "co.nz", "co.th",
        "co.tt", "co.tz", "co.ug", "co.uk", "co.za", "co.zm",
        "co.zw", "codepen.io", "codesandbox.io", "com.ae", "com.af", "com.am",
        "com.ar", "com.at", "com.au", "com.az", "com.bd", "com.be",
        "com.bg", "com.bn", "com.bo", "com.br", "com.bs", "com.bt",
        "com.by", "com.bz", "com.ch", "com.cn", "com.co", "com.cu",
        "com.cy", "com.cz", "com.dk", "com.do", "com.dz", "com.ec",
        "com.ee", "com.eg", "com.es", "com.et", "com.fi", "com.fj",
        "com.ge", "com.gh", "com.gr", "com.gt", "com.gu", "com.gy",
        "com.hk", "com.hn", "com.hr", "com.hu", "com.ie", "com.iq",
        "com.is", "com.jm", "com.jo", "com.kh", "com.kw", "com.kz",
        "com.la", "com.lb", "com.lk", "com.lt", "com.lv", "com.ly",
        "com.md", "com.mm", "com.mt", "com.mv", "com.mx", "com.my",
        "com.nc", "com.ng", "com.ni", "com.nl", "com.no", "com.np",
        "com.pa", "com.pe", "com.pf", "com.pg", "com.ph", "com.pk",
        "com.pl", "com.pr", "com.pt", "com.py", "com.qa", "com.ro",
        "com.rs", "com.ru", "com.sa", "com.sb", "com.sd", "com.se",
        "com.sg", "com.sk", "com.sr", "com.sv", "com.tn", "com.tr",
        "com.tt", "com.tw", "com.ua", "com.uy", "com.uz", "com.ve",
        "com.vn", "com.vu", "com.zm", "cq.cn", "daegu.kr", "daejeon.kr",
        "deno.dev", "desa.id", "dreamwidth.org", "duckdns.org", "dyndns.org", "ebiz.tw",
        "eco.br", "ed.ao", "ed.cr", "ed.jp", "edu.af", "edu.am",
        "edu.ar", "edu.au", "edu.az", "edu.bd", "edu.bn", "edu.bo",
        "edu.br", "edu.bs", "edu.bt", "edu.by", "edu.bz", "edu.cn",
        "edu.co", "edu.cu", "edu.do", "edu.dz", "edu.ec", "edu.eg",
        "edu.es", "edu.et", "edu.fj", "edu.ge", "edu.gh", "edu.gr",
        "edu.gt", "edu.gu", "edu.gy", "edu.hk", "edu.hn", "edu.in",
        "edu.iq", "edu.jm", "edu.jo", "edu.kh", "edu.kw", "edu.kz",
        "edu.la", "edu.lb", "edu.lk", "edu.ly", "edu.md", "edu.mm",
        "edu.mt", "edu.mv", "edu.mx", "edu.my", "edu.mz", "edu.ng",
        "edu.ni", "edu.np", "edu.pa", "edu.pe", "edu.pf", "edu.pg",
        "edu.ph", "edu.pk", "edu.pl", "edu.pr", "edu.pt", "edu.py",
        "edu.qa", "edu.ru", "edu.sa", "edu.sb", "edu.sd", "edu.sg",
        "edu.sr", "edu.sv", "edu.tn", "edu.tr", "edu.tt", "edu.tw",
        "edu.ua", "edu.uy", "edu.uz", "edu.ve", "edu.vn", "edu.vu",
        "edu.za", "edu.zm", "ekloges.cy", "emp.br", "eng.br", "es.kr",
        "esp.br", "etc.br", "far.br", "fi.cr", "firebaseapp.com", "firm.in",
        "firm.ro", "fj.cn", "fly.dev", "fm.br", "framer.website", "g12.br",
        "game.tw", "gangwon.kr", "gc.ca", "gd.cn", "geek.nz", "gen.in",
        "gen.nz", "gg.br", "gitbook.io", "github.io", "gitlab.io", "glitch.me",
        "go.cr", "go.id", "go.jp", "go.ke", "go.kr", "go.th",
        "go.tz", "go.ug", "gob.ar", "gob.bo", "gob.cl", "gob.do",
        "gob.ec", "gob.es", "gob.gt", "gob.hn", "gob.mx", "gob.ni",
        "gob.pa", "gob.pe", "gob.sv", "gob.ve", "gov.ae", "gov.af",
        "gov.am", "gov.ar", "gov.au", "gov.az", "gov.bd", "gov.bn",
        "gov.br", "gov.bs", "gov.bt", "gov.by", "gov.bz", "gov.ca",
        "gov.cl", "gov.cn", "gov.co", "gov.cu", "gov.cy", "gov.do",
        "gov.dz", "gov.eg", "gov.et", "gov.fj", "gov.ge", "gov.gh",
        "gov.gr", "gov.gu", "gov.gy", "gov.hk", "gov.il", "gov.in",
        "gov.iq", "gov.ir", "gov.jm", "gov.jo", "gov.kh", "gov.kw",
        "gov.kz", "gov.la", "gov.lb", "gov.lk", "gov.ly", "gov.ma",
        "gov.md", "gov.mm", "gov.mt", "gov.mv", "gov.my", "gov.mz",
        "gov.ng", "gov.np", "gov.pf", "gov.pg", "gov.ph", "gov.pk",
        "gov.pl", "gov.pr", "gov.pt", "gov.py", "gov.qa", "gov.ru",
        "gov.sa", "gov.sb", "gov.sd", "gov.sg", "gov.sr", "gov.tn",
        "gov.tr", "gov.tt", "gov.tw", "gov.ua", "gov.uk", "gov.uz",
        "gov.vn", "gov.vu", "gov.za", "gov.zm", "gov.zw", "gr.jp",
        "gradio.app", "gs.cn", "gub.uy", "gv.ao", "gwangju.kr", "gx.cn",
        "gyeongbuk.kr", "gyeonggi.kr", "gyeongnam.kr", "gz.cn", "ha.cn", "hb.cn",
        "he.cn", "health.vn", "herokuapp.com", "hf.space", "hi.cn", "hk.cn",
        "hl.cn", "hn.cn", "hopto.org", "hotel.tz", "hs.kr", "i.ph",
        "id.au", "id.ir", "idf.il", "idv.hk", "idv.tw", "imb.br",
        "in.th", "in.ua", "incheon.kr", "ind.br", "ind.in", "ind.tn",
        "inf.br", "inf.cu", "info.az", "info.hu", "info.ke", "info.md",
        "info.mv", "info.pl", "info.ro", "info.sd", "info.tr", "info.tz",
        "info.vn", "int.ar", "int.pt", "int.ru", "intl.tn", "isla.pr",
        "it.ao", "jeju.kr", "jeonbuk.kr", "jeonnam.kr", "jl.cn", "jor.br",
        "js.cn", "jsfiddle.net", "jus.br", "jx.cn", "k12.il",
        "k12.jp", "k12.tr", "kg.kr", "kiwi.nz", "leg.br", "lel.br",
        "lg.jp", "livejournal.com", "ln.cn", "ltd.cy", "ltd.uk", "maori.nz",
        "mat.br", "me.ke", "me.tz", "me.uk", "med.br", "med.ly",
        "med.sa", "med.sd", "mi.th", "mil.ae", "mil.ar", "mil.az",
        "mil.bo", "mil.br", "mil.by", "mil.cl", "mil.cn", "mil.co",
        "mil.do", "mil.ec", "mil.eg", "mil.et", "mil.fj", "mil.gh",
        "mil.gt", "mil.id", "mil.in", "mil.iq", "mil.jm", "mil.jo",
        "mil.kh", "mil.kr", "mil.kz", "mil.mv", "mil.my", "mil.nz",
        "mil.pe", "mil.pg", "mil.ph", "mil.py", "mil.qa", "mil.ru",
        "mil.tn", "mil.tr", "mil.tt", "mil.tw", "mil.tz", "mil.uy",
        "mil.ve", "mil.za", "mil.zw", "mo.cn", "mobi.ke", "mobi.tz",
        "mod.uk", "ms.kr", "muni.il", "mus.br", "museum.mv", "my.id",
        "myftp.org", "myshopify.com", "name.az", "name.cy", "name.fj", "name.mv",
        "name.my", "name.vn", "nat.tn", "ne.jp", "ne.ke", "ne.kr",
        "ne.tz", "ne.ug", "neocities.org", "net.ae", "net.af", "net.am",
        "net.ar", "net.au", "net.az", "net.bd", "net.bn", "net.bo",
        "net.br", "net.bs", "net.bt", "net.by", "net.bz", "net.cn",
        "net.co", "net.cu", "net.cy", "net.do", "net.dz", "net.ec",
        "net.eg", "net.et", "net.fj", "net.ge", "net.gh", "net.gr",
        "net.gt", "net.gu", "net.gy", "net.hk", "net.hn", "net.id",
        "net.il", "net.in", "net.iq", "net.ir", "net.jm", "net.jo",
        "net.kh", "net.kw", "net.kz", "net.la", "net.lb", "net.lk",
        "net.ly", "net.ma", "net.md", "net.mm", "net.mt", "net.mv",
        "net.mx", "net.my", "net.ng", "net.ni", "net.np", "net.nz",
        "net.pa", "net.pe", "net.pf", "net.pg", "net.ph", "net.pk",
        "net.pl", "net.pr", "net.pt", "net.py", "net.qa", "net.ru",
        "net.sa", "net.sb", "net.sd", "net.sg", "net.sr", "net.th",
        "net.tn", "net.tr", "net.tt", "net.tw", "net.ua", "net.uk",
        "net.uy", "net.uz", "net.ve", "net.vn", "net.vu", "net.za",
        "net.zm", "netlify.app", "nhs.uk", "nic.in", "nm.cn", "no-ip.org",
        "nom.co", "nom.es", "nom.ni", "nom.pe", "nom.ro", "nome.pt",
        "not.br", "notion.site", "nt.ro", "nts.br", "nx.cn", "observablehq.com",
        "odo.br", "og.ao", "onrender.com", "or.cr", "or.id", "or.jp",
        "or.ke", "or.kr", "or.th", "or.tz", "or.ug", "org.ae",
        "org.af", "org.am", "org.ar", "org.au", "org.az", "org.bd",
        "org.bn", "org.bo", "org.br", "org.bs", "org.bt", "org.by",
        "org.bz", "org.cn", "org.co", "org.cu", "org.cy", "org.do",
        "org.dz", "org.ec", "org.eg", "org.es", "org.et", "org.fj",
        "org.ge", "org.gh", "org.gr", "org.gt", "org.gu", "org.gy",
        "org.hk", "org.hn", "org.hu", "org.il", "org.in", "org.iq",
        "org.ir", "org.jm", "org.jo", "org.kh", "org.kw", "org.kz",
        "org.la", "org.lb", "org.lk", "org.ly", "org.ma", "org.md",
        "org.mm", "org.mt", "org.mv", "org.mx", "org.my", "org.mz",
        "org.ng", "org.ni", "org.np", "org.nz", "org.pa", "org.pe",
        "org.pf", "org.pg", "org.ph", "org.pk", "org.pl", "org.pr",
        "org.pt", "org.py", "org.qa", "org.ro", "org.ru", "org.sa",
        "org.sb", "org.sd", "org.sg", "org.sr", "org.sv", "org.tn",
        "org.tr", "org.tt", "org.tw", "org.ua", "org.uk", "org.uy",
        "org.uz", "org.ve", "org.vn", "org.vu", "org.za", "org.zm",
        "org.zw", "pages.dev", "parliament.cy", "pb.ao", "pe.kr", "per.kh",
        "per.sg", "plc.ly", "plc.uk", "police.uk", "ponpes.id", "pp.az",
        "pp.ru", "ppg.br", "press.cy", "press.ma", "priv.hu", "pro.az",
        "pro.br", "pro.cy", "pro.ec", "pro.mv", "pro.vn", "prof.pr",
        "psc.br", "psi.br", "pub.sa", "publ.pt", "pythonanywhere.com", "qh.cn",
        "qsl.br", "r2.dev", "railway.app", "re.kr", "readthedocs.io", "rec.br",
        "rec.ro", "red.sv", "repl.co", "replit.dev", "res.in",
        "sa.cr", "sc.cn", "sc.ke", "sc.kr", "sc.ug", "sch.ae",
        "sch.id", "sch.ir", "sch.jo", "sch.lk", "sch.ly", "sch.ng",
        "sch.qa", "sch.sa", "sch.uk", "sch.zm", "school.fj", "school.nz",
        "sci.eg", "sd.cn", "sejong.kr", "seoul.kr", "servegame.com", "sh.cn",
        "sld.pa", "slg.br", "sn.cn", "soc.dz", "sourceforge.io", "sport.hu",
        "squarespace.com", "srv.br", "stackblitz.io", "store.ro", "streamlit.app", "surge.sh",
        "sx.cn", "tj.cn", "tm.hu", "tm.ro", "tmp.br", "trd.br",
        "tumblr.com", "tur.ar", "tur.br", "tv.br", "tv.sd", "tv.tz",
        "tw.cn", "typepad.com", "ulsan.kr", "vercel.app", "vet.br", "vlog.br",
        "web.app", "web.do", "web.id", "web.za", "webflow.io", "wiki.br",
        "wixsite.com", "wordpress.com", "workers.dev", "www.ro", "xj.cn", "xz.cn",
        "yn.cn", "zapto.org", "zj.cn", "zlg.br",
};
const extra_suffixes_ext = [_][]const u8{ "de.com", "dreamhosters.com", "eu.org", "pantheonsite.io", "uk.com", "us.com" };
fn isMultiSuffixExt(suffix2: []const u8) bool {
    for (extra_suffixes_ext) |cand| {
        if (ciEqSlice(suffix2, cand)) return true;
    }
    var lo: usize = 0;
    var hi: usize = multi_suffixes_ext.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        const cand = multi_suffixes_ext[mid];
        var cmp: i32 = 0;
        const n = @min(cand.len, suffix2.len);
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const a = lower(suffix2[i]);
            const b = cand[i];
            if (a != b) {
                cmp = if (a < b) -1 else 1;
                break;
            }
        }
        if (cmp == 0) {
            if (suffix2.len == cand.len) return true;
            cmp = if (suffix2.len < cand.len) -1 else 1;
        }
        if (cmp < 0) {
            hi = mid;
        } else {
            lo = mid + 1;
        }
    }
    return false;
}
fn labelCountExt(host: []const u8) usize {
    var n: usize = 1;
    for (host) |ch| {
        if (ch == '.') n += 1;
    }
    return n;
}
fn suffixLabelsExt(host: []const u8, count: usize) []const u8 {
    var seen: usize = 0;
    var i = host.len;
    while (i > 0) {
        i -= 1;
        if (host[i] == '.') {
            seen += 1;
            if (seen == count) return host[i + 1 ..];
        }
    }
    return host;
}
fn isWildcardSuffixBaseExt(base: []const u8) bool {
    const bases = [_][]const u8{ "bd", "ck", "er", "fk", "jm", "kh", "mm", "np", "pg", "sch.uk", "kawasaki.jp", "kitakyushu.jp", "kobe.jp", "nagoya.jp", "sapporo.jp", "sendai.jp", "yokohama.jp" };
    for (bases) |b| {
        if (ciEqSlice(base, b)) return true;
    }
    return false;
}
fn suffixExceptionLabelsExt(host: []const u8) usize {
    if (labelCountExt(host) >= 2 and ciEqSlice(suffixLabelsExt(host, 2), "www.ck")) return 1;
    const exceptions = [_][]const u8{ "city.kawasaki.jp", "city.kitakyushu.jp", "city.kobe.jp", "city.nagoya.jp", "city.sapporo.jp", "city.sendai.jp", "city.yokohama.jp" };
    if (labelCountExt(host) >= 3) {
        for (exceptions) |e| {
            if (ciEqSlice(suffixLabelsExt(host, 3), e)) return 2;
        }
    }
    return 0;
}
fn isThreeLabelSuffixExt(suffix3: []const u8) bool {
    if (ciEqSlice(suffix3, "s3.amazonaws.com")) return true;
    if (ciEqSlice(suffixLabelsExt(suffix3, 1), "us")) {
        const first = suffix3[0 .. suffix3.len - suffixLabelsExt(suffix3, 2).len - 1];
        if (ciEqSlice(first, "k12") or ciEqSlice(first, "lib") or ciEqSlice(first, "cc") or ciEqSlice(first, "pvt")) return true;
    }
    return false;
}
fn publicSuffixLabelsExt(host: []const u8) usize {
    const labels = labelCountExt(host);
    if (labels <= 1) return labels;
    const exception_labels = suffixExceptionLabelsExt(host);
    if (exception_labels != 0) return exception_labels;
    if (labels >= 3 and isThreeLabelSuffixExt(suffixLabelsExt(host, 3))) return 3;
    if (labels >= 3 and isWildcardSuffixBaseExt(suffixLabelsExt(host, 2))) return 3;
    if (labels >= 2 and isWildcardSuffixBaseExt(suffixLabelsExt(host, 1))) return 2;
    if (labels >= 2 and isMultiSuffixExt(suffixLabelsExt(host, 2))) return 2;
    return 1;
}
fn registrableDomainExt(host_in: []const u8) []const u8 {
    var host = host_in;
    if (host.len > 0 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    if (host.len == 0) return host;
    if (host[0] == '[') return host;
    if (ciEqSlice(host, "localhost")) return host;
    var ip_like = true;
    var has_digit = false;
    for (host) |ch| {
        if (ch >= '0' and ch <= '9') {
            has_digit = true;
        } else if (ch != '.') ip_like = false;
    }
    if (ip_like and has_digit) return host;
    if (indexOf(host, "..") != null or host[0] == '.') return host;
    const labels = labelCountExt(host);
    if (labels <= 1) return host;
    const suffix_len = publicSuffixLabelsExt(host);
    if (labels <= suffix_len) return host;
    return suffixLabelsExt(host, suffix_len + 1);
}
fn validHostForSuffixExt(h: []const u8) bool {
    if (h.len == 0 or h.len > 253) return false;
    if (h[0] == '.') return false;
    var any_alnum = false;
    for (h) |ch| {
        if (isAlnum(ch) or ch >= 0x80) any_alnum = true;
    }
    if (!any_alnum) return false;
    if (h[0] == '[') return h[h.len - 1] == ']';
    var label_len: usize = 0;
    var label_first: u8 = 0;
    var label_last: u8 = 0;
    for (h, 0..) |ch, i| {
        if (ch <= 0x20 or ch == 0x7f or ch == ':' or ch == '/' or ch == '?' or ch == '#' or ch == '@' or ch == '[' or ch == ']' or ch == '_' or ch == '*') return false;
        if (ch == '.') {
            if (label_len == 0 and i != h.len - 1) return false;
            if (label_len > 0 and (!isAlnum(label_first) and label_first < 0x80)) return false;
            if (label_len > 0 and (!isAlnum(label_last) and label_last < 0x80)) return false;
            label_len = 0;
        } else {
            if (label_len == 0) label_first = ch;
            label_last = ch;
            label_len += 1;
            if (label_len > 63) return false;
        }
    }
    if (label_len > 0 and (!isAlnum(label_first) and label_first < 0x80)) return false;
    if (label_len > 0 and (!isAlnum(label_last) and label_last < 0x80)) return false;
    return true;
}
fn sameSiteExt(a: []const u8, b: []const u8) bool {
    if (a.len == 0 or b.len == 0) return false;
    return ciEqSlice(registrableDomainExt(a), registrableDomainExt(b));
}
fn jsonStringArrayContains(arr: ?*const abi.Json, value: [*:0]const u8) bool {
    const value_arr = arr orelse return false;
    if (value_arr.type != json_array) return false;
    const items = value_arr.items orelse return false;
    var i: usize = 0;
    while (i < value_arr.len) : (i += 1) {
        const entry = items[i];
        if (entry.type == json_str and ciEqZ(entry.string, value)) return true;
    }
    return false;
}

fn dnrHostOf(url: ?[*:0]const u8, buf: *[8192]u8) []const u8 {
    const url_ptr = url orelse return "";
    const arena = if_arena_new(4096) orelse return "";
    defer if_arena_destroy(arena);
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, url_ptr, &parsed) != abi.OK or parsed.host == null) return "";
    const host = abi.sliceZ(parsed.host orelse "");
    if (host.len >= buf.len) return "";
    _ = c.memcpy(buf, host.ptr, host.len);
    return buf[0..host.len];
}
fn jsonDomainListMatchesHost(arr: ?*const abi.Json, host_slice: []const u8) bool {
    const value_arr = arr orelse return false;
    if (value_arr.type != json_array or value_arr.len == 0 or host_slice.len == 0) return false;
    const items = value_arr.items orelse return false;
    var i: usize = 0;
    while (i < value_arr.len) : (i += 1) {
        const entry = items[i];
        if (entry.type != json_str) continue;
        const domain_slice = abi.sliceZ(entry.string);
        if (domain_slice.len == 0) continue;
        if (host_slice.len == domain_slice.len and ciEqSlice(host_slice, domain_slice)) return true;
        if (host_slice.len > domain_slice.len + 1 and host_slice[host_slice.len - domain_slice.len - 1] == '.' and ciEqSlice(host_slice[host_slice.len - domain_slice.len ..], domain_slice)) return true;
    }
    return false;
}

fn extNowMs() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    _ = c.clock_gettime(0, &ts);
    if (ts.sec > 9223372036854775) return 9223372036854775807;
    if (ts.sec < -9223372036854775) return -9223372036854775808;
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
}
export fn if_ext_dnr_evaluate(rules_json: ?[*]const u8, len: usize, url: ?[*:0]const u8, resource_type: ?[*:0]const u8, out: ?*abi.DnrDecision) callconv(.c) c_int {
    return dnrEvaluate(rules_json, len, url, resource_type, null, null, -1, out, null, null, null, null, null, null, 0, null);
}
export fn if_ext_dnr_evaluate_ex(rules_json: ?[*]const u8, len: usize, url: ?[*:0]const u8, resource_type: ?[*:0]const u8, initiator_url: ?[*:0]const u8, method: ?[*:0]const u8, tab_id: c_int, out: ?*abi.DnrDecision) callconv(.c) c_int {
    return dnrEvaluate(rules_json, len, url, resource_type, initiator_url, method, tab_id, out, null, null, null, null, null, null, 0, null);
}
export fn if_ext_dnr_evaluate_ex2(rules_json: ?[*]const u8, len: usize, url: ?[*:0]const u8, resource_type: ?[*:0]const u8, initiator_url: ?[*:0]const u8, method: ?[*:0]const u8, tab_id: c_int, out: ?*abi.DnrDecision, out_headers: ?*abi.Buf, out_matched: ?*abi.Buf) callconv(.c) c_int {
    var headers_tmp: abi.Buf = undefined;
    if_buf_init(&headers_tmp);
    defer if_buf_free(&headers_tmp);
    if (if_buf_append_char(&headers_tmp, '[') != abi.OK) return abi.ERR_OOM;
    const rc = dnrEvaluate(rules_json, len, url, resource_type, initiator_url, method, tab_id, out, null, null, &headers_tmp, out_matched, null, null, 0, null);
    if (rc != abi.OK) return rc;
    if (out_headers) |headers_out| {
        const decision = out orelse return abi.ERR_INVALID;
        if (decision.action == 1 or decision.action == 2) {
            if (if_buf_append_str(headers_out, "[]") != abi.OK) return abi.ERR_OOM;
        } else {
            if (if_buf_append_char(&headers_tmp, ']') != abi.OK) return abi.ERR_OOM;
            const text: [*:0]const u8 = if_buf_cstr(&headers_tmp) orelse return abi.ERR_OOM;
            if (if_buf_append_str(headers_out, text) != abi.OK) return abi.ERR_OOM;
        }
    }
    return abi.OK;
}
fn jsonIdArrayContains(arr: ?*const abi.Json, value: c_int) bool {
    const a = arr orelse return false;
    if (a.type != json_array) return false;
    const items = a.items orelse return false;
    var i: usize = 0;
    while (i < a.len) : (i += 1) {
        const entry = items[i];
        if (entry.type == json_number and entry.number == @floor(entry.number) and intFromFloatClamped(entry.number) == value) return true;
    }
    return false;
}
fn appendDnrHeaderOps(action: *const abi.Json, headers_out: ?*abi.Buf) bool {
    const sides = [_]struct { key: [*:0]const u8, side: []const u8 }{
        .{ .key = "requestHeaders", .side = "request" },
        .{ .key = "responseHeaders", .side = "response" },
    };
    var tmp: abi.Buf = undefined;
    if_buf_init(&tmp);
    defer if_buf_free(&tmp);
    var any = false;
    var total_ops: usize = 0;
    for (sides) |side| {
        const list = if_json_get(action, side.key) orelse continue;
        if (list.type != json_array or list.len > 256) return false;
        total_ops += list.len;
        if (total_ops > 256) return false;
        if (list.len == 0) continue;
        const items = list.items orelse return false;
        var i: usize = 0;
        while (i < list.len) : (i += 1) {
            const op = items[i];
            if (op.type != json_object) return false;
            if (op.keys) |op_keys| {
                var ki: usize = 0;
                while (ki < op.len) : (ki += 1) {
                    const key = abi.sliceZ(op_keys[ki]);
                    if (!identityEq(key, "header") and !identityEq(key, "operation") and !identityEq(key, "value")) return false;
                }
            }
            const header = if_json_get_str(op, "header", null) orelse return false;
            const operation = if_json_get_str(op, "operation", null) orelse return false;
            const header_slice = abi.sliceZ(header);
            if (header_slice.len == 0 or header_slice.len > 256) return false;
            for (header_slice) |ch| {
                const ok = isAlnum(ch) or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == '\'' or ch == '*' or ch == '+' or ch == '-' or ch == '.' or ch == '^' or ch == '_' or ch == '`' or ch == '~';
                if (!ok) return false;
            }
            const canonical_op: []const u8 = if (ciEqZ(operation, "append")) "append" else if (ciEqZ(operation, "set")) "set" else if (ciEqZ(operation, "remove")) "remove" else return false;
            const value = if_json_get_str(op, "value", null);
            if (if_json_get(op, "value") != null and value == null) return false;
            if (identityEq(canonical_op, "remove") and value != null) return false;
            if (!identityEq(canonical_op, "remove") and value == null) return false;
            if (value) |v| {
                const value_slice = abi.sliceZ(v);
                if (value_slice.len > 8192) return false;
                for (value_slice) |ch| {
                    if ((ch < 0x20 and ch != '\t') or ch == 0x7f) return false;
                }
            }
            if (any) {
                if (if_buf_append_char(&tmp, ',') != abi.OK) return false;
            }
            any = true;
            if (if_buf_append_str(&tmp, "{\"side\":") != abi.OK) return false;
            if (appendJsonEscapedSlice(&tmp, side.side) != abi.OK) return false;
            if (if_buf_append_str(&tmp, ",\"header\":") != abi.OK) return false;
            if (appendJsonEscaped(&tmp, header) != abi.OK) return false;
            if (if_buf_append_str(&tmp, ",\"operation\":") != abi.OK) return false;
            if (appendJsonEscapedSlice(&tmp, canonical_op) != abi.OK) return false;
            if (value) |v| {
                if (if_buf_append_str(&tmp, ",\"value\":") != abi.OK) return false;
                if (appendJsonEscaped(&tmp, v) != abi.OK) return false;
            }
            if (if_buf_append_char(&tmp, '}') != abi.OK) return false;
        }
    }
    if (!any) return false;
    if (headers_out) |buf| {
        if (buf.len > 1024 * 1024 or tmp.len > 1024 * 1024 or buf.len + tmp.len + 1 > 1024 * 1024) return false;
        if (buf.len > 1) {
            if (if_buf_append_char(buf, ',') != abi.OK) return false;
        }
        const text: [*:0]const u8 = if_buf_cstr(&tmp) orelse return false;
        if (if_buf_append_str(buf, text) != abi.OK) return false;
    }
    return true;
}
fn dnrKeysOnly(obj: *const abi.Json, allowed: []const []const u8) bool {
    const keys = obj.keys orelse return obj.len == 0;
    var i: usize = 0;
    while (i < obj.len) : (i += 1) {
        const key = abi.sliceZ(keys[i]);
        var ok = false;
        for (allowed) |name| {
            if (identityEq(key, name)) ok = true;
        }
        if (!ok) return false;
    }
    return true;
}
fn dnrValidDomainList(arr: ?*const abi.Json) bool {
    const value = arr orelse return true;
    if (value.type != json_array or value.len == 0 or value.len > 4096) return false;
    const items = value.items orelse return false;
    var i: usize = 0;
    while (i < value.len) : (i += 1) {
        const entry = items[i];
        if (entry.type != json_str) return false;
        const domain = abi.sliceZ(entry.string);
        if (domain.len == 0 or domain.len > 253 or domain[0] == '.' or domain[domain.len - 1] == '.') return false;
        var label_start: usize = 0;
        var j: usize = 0;
        while (j <= domain.len) : (j += 1) {
            if (j == domain.len or domain[j] == '.') {
                const label = domain[label_start..j];
                if (label.len == 0 or label.len > 63 or label[0] == '-' or label[label.len - 1] == '-') return false;
                label_start = j + 1;
            } else {
                const ch = domain[j];
                const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-';
                if (!ok) return false;
            }
        }
    }
    return true;
}
fn dnrValidStringList(arr: ?*const abi.Json, allowed: []const []const u8) bool {
    const value = arr orelse return true;
    if (value.type != json_array or value.len == 0 or value.len > 64) return false;
    const items = value.items orelse return false;
    var i: usize = 0;
    while (i < value.len) : (i += 1) {
        const entry = items[i];
        if (entry.type != json_str) return false;
        var ok = false;
        for (allowed) |name| {
            if (ciEqSlice(abi.sliceZ(entry.string), name)) ok = true;
        }
        if (!ok) return false;
    }
    return true;
}
fn dnrValidIdList(arr: ?*const abi.Json) bool {
    const value = arr orelse return true;
    if (value.type != json_array or value.len == 0 or value.len > 4096) return false;
    const items = value.items orelse return false;
    var i: usize = 0;
    while (i < value.len) : (i += 1) {
        const entry = items[i];
        if (entry.type != json_number or entry.number != @floor(entry.number) or entry.number < -1 or entry.number > 2147483647) return false;
    }
    return true;
}
const DnrParseCacheEntry = struct {
    arena: ?*abi.Arena = null,
    root: ?*abi.Json = null,
    text: ?[*]u8 = null,
    len: usize = 0,
    seq: u64 = 0,
    busy: bool = false,
    nodes: usize = 0,
};
var dnr_parse_cache: [4]DnrParseCacheEntry = @splat(.{});
var dnr_parse_cache_seq: u64 = 0;
fn dnrParseCacheClear(entry: *DnrParseCacheEntry) void {
    if (entry.arena) |arena| if_arena_destroy(arena);
    c.free(entry.text);
    entry.* = .{};
}
fn dnrTextNodeEstimate(text: [*]const u8, len: usize) usize {
    var nodes: usize = 0;
    var in_string = false;
    var escaped = false;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        const ch = text[i];
        if (in_string) {
            if (escaped) {
                escaped = false;
            } else if (ch == '\\') {
                escaped = true;
            } else if (ch == '"') in_string = false;
            continue;
        }
        if (ch == '"') {
            in_string = true;
            nodes += 1;
        } else if (ch == ',' or ch == ':' or ch == '[' or ch == '{') nodes += 1;
        if (nodes > 400000) return nodes;
    }
    return nodes;
}
fn dnrParseCacheNextSeq() u64 {
    if (dnr_parse_cache_seq == 18446744073709551615) {
        for (&dnr_parse_cache) |*entry| entry.seq = 0;
        dnr_parse_cache_seq = 0;
    }
    dnr_parse_cache_seq += 1;
    return dnr_parse_cache_seq;
}
fn dnrParseCached(rules_text: [*]const u8, len: usize, out_root: *?*abi.Json, out_entry: *?*DnrParseCacheEntry) c_int {
    out_root.* = null;
    out_entry.* = null;
    if (len == 0 or len > 4 * 1024 * 1024) return abi.OK;
    const nodes = dnrTextNodeEstimate(rules_text, len);
    if (nodes > 400000) return abi.OK;
    for (&dnr_parse_cache) |*entry| {
        if (entry.root != null and entry.len == len and entry.text != null and c.memcmp(entry.text.?, rules_text, len) == 0) {
            if (entry.busy) return abi.OK;
            entry.busy = true;
            entry.seq = dnrParseCacheNextSeq();
            out_entry.* = entry;
            out_root.* = entry.root;
            return abi.OK;
        }
    }
    const arena = if_arena_new(8192) orelse return abi.ERR_OOM;
    var root: ?*abi.Json = null;
    const parse_rc = if_json_parse(arena, rules_text, len, &root, null, 0);
    if (parse_rc != abi.OK or root == null) {
        if_arena_destroy(arena);
        return if (parse_rc != abi.OK) parse_rc else abi.ERR_PARSE;
    }
    var victim: ?*DnrParseCacheEntry = null;
    for (&dnr_parse_cache) |*entry| {
        if (entry.busy) continue;
        if (entry.root == null) {
            victim = entry;
            break;
        }
        if (victim == null or entry.seq < victim.?.seq) victim = entry;
    }
    const entry = victim orelse {
        if_arena_destroy(arena);
        return abi.OK;
    };
    const copy = c.malloc(len) orelse {
        if_arena_destroy(arena);
        return abi.ERR_OOM;
    };
    _ = c.memcpy(copy, rules_text, len);
    dnrParseCacheClear(entry);
    entry.text = @ptrCast(copy);
    entry.len = len;
    entry.arena = arena;
    entry.root = root;
    entry.nodes = nodes;
    entry.busy = true;
    entry.seq = dnrParseCacheNextSeq();
    var retained: usize = 0;
    var retained_nodes: usize = 0;
    for (&dnr_parse_cache) |*other| {
        if (other != entry and other.root != null) {
            retained += other.len;
            retained_nodes += other.nodes;
        }
    }
    while (retained + len > 8 * 1024 * 1024 or retained_nodes + nodes > 800000) {
        var oldest: ?*DnrParseCacheEntry = null;
        for (&dnr_parse_cache) |*other| {
            if (other == entry or other.busy or other.root == null) continue;
            if (oldest == null or other.seq < oldest.?.seq) oldest = other;
        }
        const victim_entry = oldest orelse break;
        retained -= victim_entry.len;
        retained_nodes -= victim_entry.nodes;
        dnrParseCacheClear(victim_entry);
    }
    out_entry.* = entry;
    out_root.* = entry.root;
    return abi.OK;
}
fn dnrEvaluate(rules_json: ?[*]const u8, len: usize, url: ?[*:0]const u8, resource_type: ?[*:0]const u8, initiator_url: ?[*:0]const u8, method: ?[*:0]const u8, tab_id: c_int, out: ?*abi.DnrDecision, out_priority: ?*c_int, out_rank: ?*c_int, out_headers: ?*abi.Buf, out_matched: ?*abi.Buf, matched_source: ?[*:0]const u8, matched_ruleset: ?[*:0]const u8, header_source_rank: c_int, header_collector: ?*DnrHeaderCollector) c_int {
    if (len > 64 * 1024 * 1024) return abi.ERR_INVALID;
    const rules_text = rules_json orelse return abi.ERR_INVALID;
    const url_ptr = url orelse return abi.ERR_INVALID;
    if (c.strlen(url_ptr) > 16384) return abi.ERR_INVALID;
    const out_ptr = out orelse return abi.ERR_INVALID;
    _ = c.memset(out_ptr, 0, @sizeOf(abi.DnrDecision));
    out_ptr.action = 0;
    out_ptr.rule_id = 0;
    if (out_priority) |p| p.* = 0;
    if (out_rank) |r| r.* = 0;
    var cache_entry: ?*DnrParseCacheEntry = null;
    var fresh_arena: ?*abi.Arena = null;
    defer if (fresh_arena) |arena| if_arena_destroy(arena);
    defer if (cache_entry) |entry| {
        entry.busy = false;
    };
    var rules: ?*abi.Json = null;
    const cache_rc = dnrParseCached(rules_text, len, &rules, &cache_entry);
    if (cache_rc != abi.OK) return cache_rc;
    if (rules == null) {
        fresh_arena = if_arena_new(8192) orelse return abi.ERR_OOM;
        const rc = if_json_parse(fresh_arena, rules_text, len, &rules, null, 0);
        if (rc != abi.OK) return rc;
        if (rules == null) return abi.ERR_PARSE;
    }
    const rules_ptr = rules orelse return abi.ERR_PARSE;
    if (rules_ptr.type != json_array) return abi.ERR_INVALID;
    if (rules_ptr.len > 100000) return abi.ERR_INVALID;
    return dnrEvaluateParsed(rules_ptr, url_ptr, resource_type, initiator_url, method, tab_id, out_ptr, out_priority, out_rank, out_headers, out_matched, matched_source, matched_ruleset, header_source_rank, header_collector);
}
fn dnrCheapSkip(condition: *const abi.Json, resource_type: ?[*:0]const u8, method: ?[*:0]const u8, tab_id: c_int, request_host: []const u8, initiator_url: ?[*:0]const u8, initiator_host: []const u8) bool {
    if (resource_type) |rt| {
        if (if_json_get(condition, "resourceTypes")) |list| {
            if (list.type != json_array or list.len == 0 or !jsonStringArrayContains(list, rt)) return true;
        }
        if (jsonStringArrayContains(if_json_get(condition, "excludedResourceTypes"), rt)) return true;
    } else if (if_json_get(condition, "resourceTypes") != null) return true;
    if (if_json_get(condition, "requestMethods")) |list| {
        if (method == null or list.type != json_array or list.len == 0 or !jsonStringArrayContains(list, method.?)) return true;
    }
    if (method) |m| {
        if (jsonStringArrayContains(if_json_get(condition, "excludedRequestMethods"), m)) return true;
    } else if (if_json_get(condition, "excludedRequestMethods") != null) return true;
    if (if_json_get(condition, "tabIds")) |list| {
        if (list.type != json_array or list.len == 0 or !jsonIdArrayContains(list, tab_id)) return true;
    }
    if (jsonIdArrayContains(if_json_get(condition, "excludedTabIds"), tab_id)) return true;
    if (if_json_get(condition, "requestDomains")) |list| {
        if (!jsonDomainListMatchesHost(list, request_host)) return true;
    }
    if (jsonDomainListMatchesHost(if_json_get(condition, "excludedRequestDomains"), request_host)) return true;
    if (if_json_get(condition, "initiatorDomains")) |list| {
        if (initiator_url == null or !jsonDomainListMatchesHost(list, initiator_host)) return true;
    }
    if (if_json_get(condition, "excludedInitiatorDomains")) |list| {
        if (initiator_url == null or jsonDomainListMatchesHost(list, initiator_host)) return true;
    }
    return false;
}
const DnrHeaderSegment = struct {
    priority: c_int,
    source_rank: c_int,
    rule_id: c_int,
    seq: usize,
    text: ?[*]u8,
    len: usize,
};
const DnrHeaderCollector = struct {
    segments: ?[*]DnrHeaderSegment = null,
    len: usize = 0,
    cap: usize = 0,
    bytes: usize = 0,
    seq: usize = 0,
};
fn dnrHeaderCollectorFree(coll: *DnrHeaderCollector) void {
    if (coll.segments) |segments| {
        var si: usize = 0;
        while (si < coll.len) : (si += 1) c.free(segments[si].text);
        c.free(segments);
    }
    coll.* = .{};
}
fn dnrHeaderCollectorAppend(coll: *DnrHeaderCollector, priority: c_int, source_rank: c_int, rule_id: c_int, text: [*]const u8, len: usize) bool {
    if (len > 1024 * 1024 or coll.bytes + len > 1024 * 1024) return false;
    if (coll.len == coll.cap) {
        const next_cap: usize = if (coll.cap != 0) coll.cap * 2 else 8;
        const mem = c.realloc(coll.segments, next_cap * @sizeOf(DnrHeaderSegment)) orelse return false;
        coll.segments = @ptrCast(@alignCast(mem));
        coll.cap = next_cap;
    }
    const copy = c.malloc(len + 1) orelse return false;
    if (len > 0) _ = c.memcpy(copy, text, len);
    const copy_ptr: [*]u8 = @ptrCast(copy);
    copy_ptr[len] = 0;
    coll.segments.?[coll.len] = .{ .priority = priority, .source_rank = source_rank, .rule_id = rule_id, .seq = coll.seq, .text = copy_ptr, .len = len };
    coll.len += 1;
    coll.bytes += len;
    coll.seq += 1;
    return true;
}
fn dnrHeaderSegmentBefore(a: DnrHeaderSegment, b: DnrHeaderSegment) bool {
    if (a.priority != b.priority) return a.priority < b.priority;
    if (a.source_rank != b.source_rank) return a.source_rank < b.source_rank;
    return a.seq < b.seq;
}
fn dnrHeaderCollectorFlush(coll: *DnrHeaderCollector, headers_buf: *abi.Buf) c_int {
    if (headers_buf.len + coll.bytes + coll.len > 1024 * 1024) return abi.ERR_OOM;
    const segments = coll.segments orelse return abi.OK;
    var gap: usize = coll.len / 2;
    while (gap > 0) : (gap /= 2) {
        var a: usize = gap;
        while (a < coll.len) : (a += 1) {
            const tmp = segments[a];
            var b = a;
            while (b >= gap and dnrHeaderSegmentBefore(tmp, segments[b - gap])) : (b -= gap) {
                segments[b] = segments[b - gap];
            }
            segments[b] = tmp;
        }
    }
    var si: usize = 0;
    while (si < coll.len) : (si += 1) {
        if (headers_buf.len > 1) {
            if (if_buf_append_char(headers_buf, ',') != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_append(headers_buf, segments[si].text, segments[si].len) != abi.OK) return abi.ERR_OOM;
    }
    return abi.OK;
}
fn dnrEvaluateParsed(rules_ptr: *const abi.Json, url_ptr: [*:0]const u8, resource_type: ?[*:0]const u8, initiator_url: ?[*:0]const u8, method: ?[*:0]const u8, tab_id: c_int, out_ptr: *abi.DnrDecision, out_priority: ?*c_int, out_rank: ?*c_int, out_headers: ?*abi.Buf, out_matched: ?*abi.Buf, matched_source: ?[*:0]const u8, matched_ruleset: ?[*:0]const u8, header_source_rank: c_int, header_collector: ?*DnrHeaderCollector) c_int {
    if (rules_ptr.type != json_array or rules_ptr.len > 100000) return abi.ERR_INVALID;
    const rule_items = rules_ptr.items orelse return abi.OK;
    var request_host_buf: [8192]u8 = undefined;
    var initiator_host_buf: [8192]u8 = undefined;
    const request_host = dnrHostOf(url_ptr, &request_host_buf);
    const initiator_host = dnrHostOf(initiator_url, &initiator_host_buf);
    var best_priority: c_int = 0;
    var best_rank: c_int = 0;
    var have_match = false;
    var header_priority: c_int = 0;
    var header_rule_id: c_int = 0;
    var header_segments: ?[*]DnrHeaderSegment = null;
    var header_segment_len: usize = 0;
    var header_segment_cap: usize = 0;
    var header_segment_bytes: usize = 0;
    defer {
        if (header_segments) |segments| {
            var si: usize = 0;
            while (si < header_segment_len) : (si += 1) c.free(segments[si].text);
            c.free(segments);
        }
    }
    var matched_appended: usize = if (out_matched) |mb| matchedEntryCount(abi.sliceZ(if_buf_cstr(mb) orelse "[]")) else 0;
    var i: usize = 0;
    while (i < rules_ptr.len) : (i += 1) {
        const item: ?*const abi.Json = rule_items[i];
        const rule = item orelse continue;
        if (rule.type != json_object) continue;
        const id_v = if_json_get(rule, "id") orelse continue;
        if (id_v.type != json_number or id_v.number != @floor(id_v.number) or id_v.number < 1 or id_v.number > 2147483647) continue;
        const rule_id: c_int = intFromFloatClamped(id_v.number);
        var priority: c_int = 1;
        if (if_json_get(rule, "priority")) |pv| {
            if (pv.type != json_number or pv.number != @floor(pv.number) or pv.number < 1 or pv.number > 2147483647) continue;
            priority = intFromFloatClamped(pv.number);
        }
        if (!dnrKeysOnly(rule, &.{ "id", "priority", "action", "condition" })) continue;
        const action = if_json_get(rule, "action") orelse continue;
        if (action.type != json_object) continue;
        if (!dnrKeysOnly(action, &.{ "type", "redirect", "requestHeaders", "responseHeaders" })) continue;
        const condition = if_json_get(rule, "condition") orelse continue;
        if (condition.type != json_object) continue;
        if (!dnrKeysOnly(condition, &.{ "urlFilter", "regexFilter", "isUrlFilterCaseSensitive", "resourceTypes", "excludedResourceTypes", "requestDomains", "excludedRequestDomains", "initiatorDomains", "excludedInitiatorDomains", "requestMethods", "excludedRequestMethods", "tabIds", "excludedTabIds", "domainType" })) continue;
        if (dnrCheapSkip(condition, resource_type, method, tab_id, request_host, initiator_url, initiator_host)) continue;
        {
            const cs_flag = if (if_json_get(condition, "isUrlFilterCaseSensitive")) |flag| flag.type == json_bool and flag.boolean else false;
            if (if_json_get_str(condition, "urlFilter", null)) |filter| {
                if (!if_ea_dnr_url_filter_maybe_matches(filter, url_ptr, cs_flag)) continue;
            }
            if (if_json_get_str(condition, "regexFilter", null)) |regex| {
                if (!if_ea_dnr_regex_maybe_matches(regex, url_ptr, cs_flag)) continue;
            }
        }
        if (!dnrValidDomainList(if_json_get(condition, "requestDomains")) or !dnrValidDomainList(if_json_get(condition, "excludedRequestDomains")) or !dnrValidDomainList(if_json_get(condition, "initiatorDomains")) or !dnrValidDomainList(if_json_get(condition, "excludedInitiatorDomains"))) continue;
        if (!dnrValidStringList(if_json_get(condition, "resourceTypes"), &.{ "main_frame", "sub_frame", "stylesheet", "script", "image", "font", "object", "xmlhttprequest", "ping", "csp_report", "media", "websocket", "webtransport", "webbundle", "other" })) continue;
        if (!dnrValidStringList(if_json_get(condition, "excludedResourceTypes"), &.{ "main_frame", "sub_frame", "stylesheet", "script", "image", "font", "object", "xmlhttprequest", "ping", "csp_report", "media", "websocket", "webtransport", "webbundle", "other" })) continue;
        if (!dnrValidStringList(if_json_get(condition, "requestMethods"), &.{ "connect", "delete", "get", "head", "options", "patch", "post", "put", "other" })) continue;
        if (!dnrValidStringList(if_json_get(condition, "excludedRequestMethods"), &.{ "connect", "delete", "get", "head", "options", "patch", "post", "put", "other" })) continue;
        if (!dnrValidIdList(if_json_get(condition, "tabIds")) or !dnrValidIdList(if_json_get(condition, "excludedTabIds"))) continue;
        if (if_json_get(condition, "isUrlFilterCaseSensitive")) |flag| {
            if (flag.type != json_bool) continue;
        }
        const type_text: [*:0]const u8 = if_json_get_str(action, "type", "") orelse "";
        var decision_action: c_int = 0;
        var redirect_overflow = false;
        var redirect_url: ?[*:0]const u8 = null;
        var regex_substitution: ?[*:0]const u8 = null;
        var extension_path: ?[*:0]const u8 = null;
        var transform_node: ?*const abi.Json = null;
        if (ciEqZ(type_text, "block")) {
            decision_action = 1;
        } else if (ciEqZ(type_text, "redirect")) {
            decision_action = 2;
            if (if_json_get(action, "redirect")) |redirect| {
                if (redirect.type == json_object and dnrKeysOnly(redirect, &.{ "url", "regexSubstitution", "extensionPath", "transform" })) {
                    redirect_url = if_json_get_str(redirect, "url", null);
                    regex_substitution = if_json_get_str(redirect, "regexSubstitution", null);
                    extension_path = if_json_get_str(redirect, "extensionPath", null);
                    transform_node = if_json_get(redirect, "transform");
                }
            }
            var kinds: usize = 0;
            if (redirect_url != null) kinds += 1;
            if (regex_substitution != null) kinds += 1;
            if (extension_path != null) kinds += 1;
            if (transform_node != null) kinds += 1;
            if (kinds != 1) continue;
            if (redirect_url) |ru| {
                const rus = abi.sliceZ(ru);
                if (rus.len >= 1024) {
                    decision_action = 1;
                    redirect_overflow = true;
                    redirect_url = null;
                }
                var bad_char = false;
                for (rus) |ch| {
                    if (ch <= 0x20 or ch == 0x7f) bad_char = true;
                }
                if (bad_char) continue;
                if (indexOf(rus, "https://") != 0 and indexOf(rus, "http://") != 0 and indexOf(rus, "chrome-extension://") != 0 and indexOf(rus, "moz-extension://") != 0 and indexOf(rus, "data:") != 0) continue;
            }
            if (extension_path) |ep| {
                if (!validRelPath(abi.sliceZ(ep))) continue;
                if (abi.sliceZ(ep).len + 24 >= 1024) {
                    decision_action = 1;
                    redirect_overflow = true;
                    extension_path = null;
                }
            }
        } else if (ciEqZ(type_text, "allow")) {
            decision_action = 3;
        } else if (ciEqZ(type_text, "allowAllRequests")) {
            decision_action = 6;
            if (resource_type) |rt| {
                if (!ciEqZ(rt, "main_frame") and !ciEqZ(rt, "sub_frame")) continue;
            } else continue;
        } else if (ciEqZ(type_text, "upgradeScheme")) {
            decision_action = 4;
        } else if (ciEqZ(type_text, "modifyHeaders")) {
            decision_action = 5;
            if (if_json_get(action, "redirect") != null) continue;
            if (!appendDnrHeaderOps(action, null)) continue;
        } else {
            continue;
        }
        if (decision_action != 2 and !redirect_overflow and if_json_get(action, "redirect") != null) continue;
        if (decision_action != 5 and (if_json_get(action, "requestHeaders") != null or if_json_get(action, "responseHeaders") != null)) continue;
        var skip = false;
        const cond = condition;
        if (resource_type) |rt| {
            if (if_json_get(cond, "resourceTypes")) |resource_types| {
                if (resource_types.type != json_array or resource_types.len == 0) {
                    skip = true;
                } else if (!jsonStringArrayContains(resource_types, rt)) skip = true;
            }
            if (!skip and jsonStringArrayContains(if_json_get(cond, "excludedResourceTypes"), rt)) skip = true;
            if (!skip and decision_action == 6) {
                if (if_json_get(cond, "resourceTypes")) |resource_types| {
                    if (jsonStringArrayContains(resource_types, "image") or jsonStringArrayContains(resource_types, "script") or jsonStringArrayContains(resource_types, "stylesheet") or jsonStringArrayContains(resource_types, "xmlhttprequest") or jsonStringArrayContains(resource_types, "media") or jsonStringArrayContains(resource_types, "font") or jsonStringArrayContains(resource_types, "websocket") or jsonStringArrayContains(resource_types, "other")) skip = true;
                }
            }
        } else if (if_json_get(cond, "resourceTypes") != null) {
            skip = true;
        }
        if (!skip) {
            if (if_json_get(cond, "requestDomains")) |request_domains| {
                if (request_domains.type != json_array or request_domains.len == 0 or !jsonDomainListMatchesHost(request_domains, request_host)) skip = true;
            }
        }
        if (!skip and jsonDomainListMatchesHost(if_json_get(cond, "excludedRequestDomains"), request_host)) skip = true;
        if (!skip) {
            if (if_json_get(cond, "initiatorDomains")) |initiator_domains| {
                if (initiator_url == null or initiator_domains.type != json_array or initiator_domains.len == 0 or !jsonDomainListMatchesHost(initiator_domains, initiator_host)) skip = true;
            }
            if (!skip and if_json_get(cond, "excludedInitiatorDomains") != null) {
                if (initiator_url == null or jsonDomainListMatchesHost(if_json_get(cond, "excludedInitiatorDomains"), initiator_host)) skip = true;
            }
            if (!skip) {
                if (if_json_get(cond, "requestMethods")) |methods_v| {
                    if (method == null or methods_v.type != json_array or methods_v.len == 0 or !jsonStringArrayContains(methods_v, method.?)) skip = true;
                }
            }
            if (!skip and method != null and jsonStringArrayContains(if_json_get(cond, "excludedRequestMethods"), method.?)) skip = true;
            if (!skip and if_json_get(cond, "excludedRequestMethods") != null and method == null) skip = true;
            if (!skip) {
                if (if_json_get(cond, "tabIds")) |tab_ids| {
                    if (tab_ids.type != json_array or tab_ids.len == 0 or !jsonIdArrayContains(tab_ids, tab_id)) skip = true;
                }
            }
            if (!skip and jsonIdArrayContains(if_json_get(cond, "excludedTabIds"), tab_id)) skip = true;
            if (!skip) {
                if (if_json_get_str(cond, "domainType", null)) |domain_type| {
                    if (initiator_url == null or request_host.len == 0 or initiator_host.len == 0) {
                        skip = true;
                    } else {
                        const first_party = sameSiteExt(initiator_host, request_host);
                        if (ciEqZ(domain_type, "firstParty") and !first_party) skip = true;
                        if (ciEqZ(domain_type, "thirdParty") and first_party) skip = true;
                        if (!ciEqZ(domain_type, "firstParty") and !ciEqZ(domain_type, "thirdParty")) skip = true;
                    }
                }
            }
        }
        var computed_redirect: ?[*:0]u8 = null;
        defer c.free(computed_redirect);
        if (!skip) {
            const url_filter = if_json_get_str(cond, "urlFilter", null);
            const regex_filter = if_json_get_str(cond, "regexFilter", null);
            if (if_json_get(cond, "urlFilter") != null and url_filter == null) skip = true;
            if (if_json_get(cond, "regexFilter") != null and regex_filter == null) skip = true;
            if (url_filter) |filter| {
                const fs = abi.sliceZ(filter);
                if (fs.len == 0 or fs.len > 2048) skip = true;
                for (fs) |ch| {
                    if (ch < 0x20 or ch > 0x7e) skip = true;
                }
            }
            if (regex_filter) |regex| {
                const rs = abi.sliceZ(regex);
                if (rs.len == 0 or rs.len > 16384) skip = true;
            }
            if (!skip and url_filter != null and regex_filter != null) {
                skip = true;
            } else if (!skip) {
                if (regex_filter) |regex| {
                    const case_sensitive = if (if_json_get(cond, "isUrlFilterCaseSensitive")) |flag| flag.type == json_bool and flag.boolean else false;
                    var supported = false;
                    var reason: ?[*:0]u8 = null;
                    _ = if_ea_dnr_is_regex_supported(regex, case_sensitive, &supported, &reason);
                    c.free(reason);
                    if (!supported) {
                        skip = true;
                    } else if (!if_ea_dnr_regex_matches(regex, url_ptr, case_sensitive)) {
                        skip = true;
                    } else if (regex_substitution) |sub| {
                        if (if_ea_dnr_regex_substitute(regex, url_ptr, case_sensitive, sub, &computed_redirect) != abi.OK) skip = true;
                    }
                } else if (url_filter) |filter| {
                    const case_sensitive = if (if_json_get(cond, "isUrlFilterCaseSensitive")) |flag| flag.type == json_bool and flag.boolean else false;
                    if (!if_ea_dnr_url_filter_matches(filter, url_ptr, case_sensitive)) skip = true;
                }
                if (!skip and regex_substitution != null and regex_filter == null) skip = true;
            }
        }
        var transform_buf: abi.Buf = undefined;
        if_buf_init(&transform_buf);
        defer if_buf_free(&transform_buf);
        if (!skip and transform_node != null) {
            if (if_json_stringify(transform_node, &transform_buf) != abi.OK) {
                skip = true;
            } else {
                const transform_text: [*:0]const u8 = if_buf_cstr(&transform_buf) orelse "";
                if (!if_ea_dnr_validate_transform(transform_text)) {
                    skip = true;
                } else if (if_ea_dnr_transform_url(url_ptr, transform_text, &computed_redirect) != abi.OK) {
                    skip = true;
                }
            }
        }
        if (!skip and computed_redirect != null and c.strlen(computed_redirect.?) >= 1024) {
            decision_action = 1;
            c.free(computed_redirect);
            computed_redirect = null;
            redirect_url = null;
            regex_substitution = null;
            extension_path = null;
            transform_node = null;
        }
        if (!skip and decision_action == 4 and abi.sliceZ(url_ptr).len + 1 >= 1024) decision_action = 1;
        if (decision_action == 4) {
            const us = abi.sliceZ(url_ptr);
            if (indexOf(us, "http://") != 0 and indexOf(us, "ws://") != 0) skip = true;
        }
        if (skip) continue;
        if (decision_action == 5 and (out_headers != null or header_collector != null)) {
            var segment_buf: abi.Buf = undefined;
            if_buf_init(&segment_buf);
            if (!appendDnrHeaderOps(action, &segment_buf)) {
                if_buf_free(&segment_buf);
                return abi.ERR_OOM;
            }
            if (header_collector) |coll| {
                const seg_data: [*]const u8 = if (segment_buf.data) |d| d else "";
                const appended = dnrHeaderCollectorAppend(coll, priority, header_source_rank, rule_id, seg_data, segment_buf.len);
                if_buf_free(&segment_buf);
                if (!appended) return abi.ERR_OOM;
            } else if (segment_buf.len > 1024 * 1024 or header_segment_bytes + segment_buf.len > 1024 * 1024) {
                if_buf_free(&segment_buf);
                return abi.ERR_OOM;
            } else {
            if (header_segment_len == header_segment_cap) {
                const next_cap: usize = if (header_segment_cap != 0) header_segment_cap * 2 else 8;
                const mem = c.realloc(header_segments, next_cap * @sizeOf(DnrHeaderSegment)) orelse {
                    if_buf_free(&segment_buf);
                    return abi.ERR_OOM;
                };
                header_segments = @ptrCast(@alignCast(mem));
                header_segment_cap = next_cap;
            }
            const segment_text = c.malloc(segment_buf.len + 1) orelse {
                if_buf_free(&segment_buf);
                return abi.ERR_OOM;
            };
            if (segment_buf.len > 0) _ = c.memcpy(segment_text, segment_buf.data, segment_buf.len);
            const segment_ptr: [*]u8 = @ptrCast(segment_text);
            segment_ptr[segment_buf.len] = 0;
            header_segments.?[header_segment_len] = .{ .priority = priority, .source_rank = header_source_rank, .rule_id = rule_id, .seq = header_segment_len, .text = segment_ptr, .len = segment_buf.len };
            header_segment_len += 1;
            header_segment_bytes += segment_buf.len;
            if_buf_free(&segment_buf);
            }
        }
        if (out_matched) |matched_buf| {
            if (matched_appended < 1000) {
                var matched_rc: c_int = abi.OK;
                if (matched_buf.len > 1) matched_rc = if_buf_append_char(matched_buf, ',');
                if (matched_rc == abi.OK) matched_rc = if_buf_appendf(matched_buf, "{{\"rule\":{{\"ruleId\":%d,\"rulesetId\":", rule_id);
                if (matched_rc == abi.OK) {
                    if (matched_ruleset) |rid| {
                        matched_rc = appendJsonEscaped(matched_buf, rid);
                    } else if (matched_source) |src| {
                        matched_rc = appendJsonEscaped(matched_buf, src);
                    } else {
                        matched_rc = if_buf_append_str(matched_buf, "\"_dynamic\"");
                    }
                }
                if (matched_rc == abi.OK) matched_rc = if_buf_appendf(matched_buf, "},\"tabId\":%d,\"timeStamp\":%lld}", tab_id, extNowMs());
                if (matched_rc != abi.OK) return abi.ERR_OOM;
                matched_appended += 1;
            }
        }
        if (decision_action == 5) {
            if (priority > header_priority) {
                header_priority = priority;
                header_rule_id = rule_id;
            }
            continue;
        }
        const rank = dnrActionRank(decision_action);
        if (!have_match or priority > best_priority or (priority == best_priority and rank > best_rank)) {
            have_match = true;
            best_priority = priority;
            best_rank = rank;
            if (out_priority) |p| p.* = priority;
            if (out_rank) |r| r.* = rank;
            out_ptr.action = decision_action;
            out_ptr.rule_id = rule_id;
            out_ptr.redirect_url[0] = 0;
            if (decision_action == 4) {
                const us = abi.sliceZ(url_ptr);
                if (indexOf(us, "http://") == 0) {
                    _ = c.snprintf(&out_ptr.redirect_url, out_ptr.redirect_url.len, "https://%s", @as([*:0]const u8, @ptrCast(url_ptr + 7)));
                } else if (indexOf(us, "ws://") == 0) {
                    _ = c.snprintf(&out_ptr.redirect_url, out_ptr.redirect_url.len, "wss://%s", @as([*:0]const u8, @ptrCast(url_ptr + 5)));
                }
            } else if (computed_redirect) |redirect| {
                _ = c.snprintf(&out_ptr.redirect_url, out_ptr.redirect_url.len, "%s", redirect);
            } else if (extension_path) |ep| {
                _ = c.snprintf(&out_ptr.redirect_url, out_ptr.redirect_url.len, "chrome-extension://extension/%s", ep);
            } else if (redirect_url) |redirect| {
                _ = c.snprintf(&out_ptr.redirect_url, out_ptr.redirect_url.len, "%s", redirect);
            }
        }
    }
    if (!have_match and header_priority > 0) {
        out_ptr.action = 5;
        out_ptr.rule_id = header_rule_id;
        if (out_priority) |p| p.* = header_priority;
        if (out_rank) |r| r.* = 1;
    }
    if (header_collector == null) {
        if (out_headers) |headers_buf| {
        if (!(have_match and (out_ptr.action == 1 or out_ptr.action == 2))) {
            if (headers_buf.len + header_segment_bytes + header_segment_len > 1024 * 1024) return abi.ERR_OOM;
            if (header_segments) |segments| {
                var gap: usize = header_segment_len / 2;
                while (gap > 0) : (gap /= 2) {
                    var a: usize = gap;
                    while (a < header_segment_len) : (a += 1) {
                        const tmp = segments[a];
                        var b = a;
                        while (b >= gap and dnrHeaderSegmentBefore(tmp, segments[b - gap])) : (b -= gap) {
                            segments[b] = segments[b - gap];
                        }
                        segments[b] = tmp;
                    }
                }
                var si: usize = 0;
                while (si < header_segment_len) : (si += 1) {
                    if (headers_buf.len > 1) {
                        if (if_buf_append_char(headers_buf, ',') != abi.OK) return abi.ERR_OOM;
                    }
                    if (if_buf_append(headers_buf, segments[si].text, segments[si].len) != abi.OK) return abi.ERR_OOM;
                }
            }
        }
        }
    }
    return abi.OK;
}

const WebRequestListener = extern struct {
    pattern: ?[*:0]u8,
    fn_ptr: ?abi.WebRequestFn,
    ud: ?*anyopaque,
};

const RegistryInternal = extern struct {
    listeners: ?[*]WebRequestListener,
    len: usize,
    cap: usize,
    dispatch_depth: usize,
    destroy_pending: bool,
};

export fn if_webrequest_new() callconv(.c) ?*abi.WebRequestRegistry {
    const registry = abi.create(RegistryInternal) orelse return null;
    return @ptrCast(registry);
}

export fn if_webrequest_destroy(r_in: ?*abi.WebRequestRegistry) callconv(.c) void {
    const raw = r_in orelse return;
    const r: *RegistryInternal = @ptrCast(@alignCast(raw));
    if (r.dispatch_depth > 0) {
        r.destroy_pending = true;
        return;
    }
    if (r.listeners) |listeners| {
        var i: usize = 0;
        while (i < r.len) : (i += 1) c.free(listeners[i].pattern);
    }
    c.free(r.listeners);
    c.free(r);
}

export fn if_webrequest_add_listener(r_in: ?*abi.WebRequestRegistry, url_pattern: ?[*:0]const u8, fn_ptr: ?abi.WebRequestFn, ud: ?*anyopaque) callconv(.c) c_int {
    const raw = r_in orelse return abi.ERR_INVALID;
    const pattern = url_pattern orelse return abi.ERR_INVALID;
    const callback = fn_ptr orelse return abi.ERR_INVALID;
    if (!validMatchPattern(abi.sliceZ(pattern))) return abi.ERR_INVALID;
    const r: *RegistryInternal = @ptrCast(@alignCast(raw));
    if (r.destroy_pending) return abi.ERR_INVALID;
    if (r.len >= 1024) return abi.ERR_INVALID;
    if (r.len == r.cap) {
        const next_cap: usize = if (r.cap != 0) r.cap * 2 else 8;
        const mem = c.realloc(r.listeners, next_cap * @sizeOf(WebRequestListener)) orelse return abi.ERR_OOM;
        r.listeners = @ptrCast(@alignCast(mem));
        r.cap = next_cap;
    }
    const listeners = r.listeners orelse return abi.ERR_OOM;
    listeners[r.len].pattern = abi.dupeZ(pattern);
    if (listeners[r.len].pattern == null) return abi.ERR_OOM;
    listeners[r.len].fn_ptr = callback;
    listeners[r.len].ud = ud;
    r.len += 1;
    return abi.OK;
}

export fn if_webrequest_dispatch(r_in: ?*abi.WebRequestRegistry, url: ?[*:0]const u8, out: ?*abi.DnrDecision) callconv(.c) c_int {
    const raw = r_in orelse return abi.ERR_INVALID;
    const url_ptr = url orelse return abi.ERR_INVALID;
    const out_ptr = out orelse return abi.ERR_INVALID;
    if (c.strlen(url_ptr) == 0 or c.strlen(url_ptr) > 16384) return abi.ERR_INVALID;
    const r: *RegistryInternal = @ptrCast(@alignCast(raw));
    _ = c.memset(out_ptr, 0, @sizeOf(abi.DnrDecision));
    out_ptr.action = 0;
    out_ptr.rule_id = 0;
    if (r.dispatch_depth >= 16) {
        out_ptr.action = 1;
        return abi.OK;
    }
    const listeners = r.listeners orelse {
        if (r.destroy_pending) out_ptr.action = 1;
        return abi.OK;
    };
    const count = @min(r.len, 1024);
    var snapshot: [1024]WebRequestListener = undefined;
    var copied: usize = 0;
    while (copied < count) : (copied += 1) {
        snapshot[copied] = .{ .pattern = null, .fn_ptr = listeners[copied].fn_ptr, .ud = listeners[copied].ud };
        if (listeners[copied].pattern) |pattern| {
            snapshot[copied].pattern = abi.dupeZ(pattern) orelse {
                var j: usize = 0;
                while (j <= copied) : (j += 1) c.free(snapshot[j].pattern);
                return abi.ERR_OOM;
            };
        }
    }
    defer {
        var j: usize = 0;
        while (j < copied) : (j += 1) c.free(snapshot[j].pattern);
    }
    r.dispatch_depth += 1;
    var i: usize = 0;
    blk: while (i < copied) : (i += 1) {
        if (r.destroy_pending) {
            out_ptr.action = 1;
            break :blk;
        }
        const pattern: [*:0]const u8 = snapshot[i].pattern orelse continue;
        if (!if_ext_match_pattern(pattern, url_ptr)) continue;
        const callback = snapshot[i].fn_ptr orelse continue;
        var redirect: [1024]u8 = undefined;
        redirect[0] = 0;
        const verdict = callback(snapshot[i].ud, url_ptr, &redirect, redirect.len);
        redirect[redirect.len - 1] = 0;
        if (redirect[0] != 0) {
            const redirect_slice = abi.sliceZ(@as([*:0]const u8, @ptrCast(&redirect)));
            var redirect_ok = indexOf(redirect_slice, "https://") == 0 or indexOf(redirect_slice, "http://") == 0 or indexOf(redirect_slice, "chrome-extension://") == 0 or indexOf(redirect_slice, "moz-extension://") == 0 or indexOf(redirect_slice, "data:") == 0;
            for (redirect_slice) |ch| {
                if (ch <= 0x20 or ch == 0x7f) redirect_ok = false;
            }
            out_ptr.action = if (redirect_ok) 2 else 1;
            out_ptr.rule_id = @intCast(i + 1);
            if (redirect_ok) {
                _ = c.snprintf(&out_ptr.redirect_url, out_ptr.redirect_url.len, "%s", @as([*:0]const u8, @ptrCast(&redirect)));
            }
            break :blk;
        }
        if (verdict == 1 or verdict == 2) {
            out_ptr.action = 1;
            out_ptr.rule_id = @intCast(i + 1);
            break :blk;
        }
    }
    r.dispatch_depth -= 1;
    if (r.destroy_pending and r.dispatch_depth == 0) {
        if (r.listeners) |live| {
            var j: usize = 0;
            while (j < r.len) : (j += 1) c.free(live[j].pattern);
        }
        c.free(r.listeners);
        c.free(r);
    }
    return abi.OK;
}

const ExtJsContext = extern struct {
    host: ?*abi.ExtHost,
    manifest: ?*const abi.ExtManifest,
    runtime_id: [128]u8,
    listeners: ?[*]abi.JsValue,
    listener_len: usize,
    listener_cap: usize,
    locale_dir: ?[*:0]u8,
    locale: ?[*:0]u8,
    warned: ?[*]?[*:0]u8 = null,
    warned_len: usize = 0,
    warned_cap: usize = 0,
    pending_message: ?[*:0]u8 = null,
    is_content: bool = false,
    runtime: ?*abi.JsRuntime = null,
    seq: u64 = 0,
    busy: u32 = 0,
    zombie: bool = false,
    fingerprint: u64 = 0,
    started_ms: i64 = 0,
    last_activity_ms: i64 = 0,
    persistent: bool = false,
    busy_reasons: u32 = 0,
    warn_total: u64 = 0,
    warn_dropped: u64 = 0,
};

fn jsArgString(args: ?[*]abi.JsValue, argc: usize, index: usize) [*:0]const u8 {
    const arr = args orelse return "";
    if (index >= argc) return "";
    if (arr[index].type != js_string) return "";
    return arr[index].string orelse "";
}

fn makeRuntimeId(manifest: ?*const abi.ExtManifest, out: [*]u8, cap: usize) void {
    var name: []const u8 = "extension";
    if (manifest) |m| {
        if (m.name) |n| name = abi.sliceZ(n);
    }
    const prefix = "illca-";
    var pos: usize = 0;
    var i: usize = 0;
    while (i < prefix.len and pos + 1 < cap) : (i += 1) {
        out[pos] = prefix[i];
        pos += 1;
    }
    i = 0;
    while (i < name.len and pos + 1 < cap) : (i += 1) {
        const ch = name[i];
        if (isAlnum(ch)) {
            out[pos] = lower(ch);
            pos += 1;
        } else if (pos > 0 and out[pos - 1] != '-') {
            out[pos] = '-';
            pos += 1;
        }
    }
    while (pos > 0 and out[pos - 1] == '-') pos -= 1;
    if (pos == 0 and cap > 1) {
        out[pos] = 'x';
        pos += 1;
    }
    if (cap > 0) out[pos] = 0;
}

fn ctxFromUd(ud: ?*anyopaque) ?*ExtJsContext {
    const raw = ud orelse return null;
    return @ptrCast(@alignCast(raw));
}


const ExtStateSlot = struct { name: [*:0]const u8, cap: usize, is_array: bool };
const ext_state_slots = [_]ExtStateSlot{
    .{ .name = "action", .cap = 1024 * 1024, .is_array = false },
    .{ .name = "menus", .cap = 4 * 1024 * 1024, .is_array = false },
    .{ .name = "alarms", .cap = 1024 * 1024, .is_array = false },
    .{ .name = "dnrDynamic", .cap = 32 * 1024 * 1024, .is_array = true },
    .{ .name = "dnrSession", .cap = 16 * 1024 * 1024, .is_array = true },
    .{ .name = "dnrStatic", .cap = 32 * 1024 * 1024, .is_array = false },
    .{ .name = "dnrEnabled", .cap = 64 * 1024, .is_array = true },
    .{ .name = "dnrMatched", .cap = 4 * 1024 * 1024, .is_array = true },
    .{ .name = "dnrActionOptions", .cap = 64 * 1024, .is_array = false },
    .{ .name = "storageSync", .cap = 256 * 1024, .is_array = false },
    .{ .name = "storageSession", .cap = 11 * 1024 * 1024, .is_array = false },
    .{ .name = "permissions", .cap = 256 * 1024, .is_array = false },
    .{ .name = "sidePanel", .cap = 256 * 1024, .is_array = false },
    .{ .name = "omnibox", .cap = 64 * 1024, .is_array = false },
    .{ .name = "commands", .cap = 256 * 1024, .is_array = true },
    .{ .name = "notifications", .cap = 1024 * 1024, .is_array = false },
    .{ .name = "storageSyncMeta", .cap = 256 * 1024, .is_array = false },
    .{ .name = "contentScripts", .cap = 4 * 1024 * 1024, .is_array = true },
};
const ExtAllowedFrame = struct {
    tab_id: c_int = -1,
    frame_id: c_int = -1,
    parent_frame_id: c_int = -1,
    is_main: bool = false,
    priority: c_int = 0,
    rule_id: c_int = -1,
    seq: u64 = 0,
};
const ExtStateEntry = struct {
    host: ?*abi.ExtHost = null,
    manifest: ?*const abi.ExtManifest = null,
    fingerprint: u64 = 0,
    identity: ?[*:0]u8 = null,
    matched_recording: bool = false,
    values: [ext_state_slots.len]?[*:0]u8 = @splat(null),
    revs: [ext_state_slots.len]u64 = @splat(0),
    allowed_frames: [1024]ExtAllowedFrame = @splat(.{}),
    allowed_frame_len: usize = 0,
    allowed_frame_seq: u64 = 0,
    seq: u64 = 0,
    used: bool = false,
};
var ext_state_entries: [64]ExtStateEntry = @splat(.{});
var ext_state_seq: u64 = 0;
fn extStateSlotIndex(name: []const u8) ?usize {
    for (ext_state_slots, 0..) |slot, i| {
        if (ciEqSlice(abi.sliceZ(slot.name), name) and abi.sliceZ(slot.name).len == name.len) {
            var exact = true;
            const slot_name = abi.sliceZ(slot.name);
            for (slot_name, 0..) |ch, j| {
                if (ch != name[j]) exact = false;
            }
            if (exact) return i;
        }
    }
    return null;
}
fn extStateEntryClear(entry: *ExtStateEntry) void {
    for (&entry.values) |*value| {
        c.free(value.*);
        value.* = null;
    }
    entry.revs = @splat(0);
    entry.host = null;
    entry.manifest = null;
    entry.fingerprint = 0;
    c.free(entry.identity);
    entry.identity = null;
    entry.matched_recording = false;
    entry.allowed_frame_len = 0;
    entry.used = false;
}
fn fingerprintMix(hash: *u64, text: []const u8) void {
    for (text) |byte| {
        hash.* ^= byte;
        hash.* *%= 0x100000001b3;
    }
    hash.* ^= 0xff;
    hash.* *%= 0x100000001b3;
}
fn fingerprintMixList(hash: *u64, items: ?[*]?[*:0]u8, len: usize) void {
    hash.* ^= @as(u64, @intCast(len)) *% 0x9e3779b97f4a7c15;
    hash.* ^= if (items == null) @as(u64, 0xa5) else @as(u64, 0x5a);
    hash.* *%= 0x100000001b3;
    if (items) |list| {
        var i: usize = 0;
        while (i < len) : (i += 1) {
            if (list[i]) |item| {
                hash.* ^= 0x01;
                hash.* *%= 0x100000001b3;
                fingerprintMix(hash, abi.sliceZ(item));
            } else {
                hash.* ^= 0x00;
                hash.* *%= 0x100000001b3;
            }
        }
    }
}
fn fingerprintMixOpt(hash: *u64, field: ?[*:0]const u8) void {
    if (field) |text| {
        hash.* ^= 0x01;
        hash.* *%= 0x100000001b3;
        fingerprintMix(hash, abi.sliceZ(text));
    } else {
        hash.* ^= 0x00;
        hash.* *%= 0x100000001b3;
    }
}
fn manifestFingerprint(manifest: ?*const abi.ExtManifest) u64 {
    const m = manifest orelse return 0;
    var hash: u64 = 0xcbf29ce484222325;
    const raw_hash = manifestRawHash(manifest);
    hash ^= raw_hash *% 0x9e3779b97f4a7c15;
    if (m.raw_json) |raw| hash ^= @as(u64, @intCast(abi.sliceZ(raw).len)) *% 0xbf58476d1ce4e5b9;
    const fields = [_]?[*:0]const u8{ m.name, m.version, m.default_locale, m.description, m.background_kind, m.background_service_worker, m.background_page, m.background_type, m.action_popup, m.action_title, m.options_page, m.sidebar_panel, m.devtools_page, m.homepage_url, m.update_url, m.minimum_chrome_version };
    for (fields) |field| fingerprintMixOpt(&hash, field);
    hash ^= @as(u64, @bitCast(@as(i64, m.format))) *% 0xbf58476d1ce4e5b9;
    fingerprintMixList(&hash, m.permissions, m.permission_len);
    fingerprintMixList(&hash, m.host_permissions, m.host_permission_len);
    fingerprintMixList(&hash, m.optional_permissions, m.optional_permission_len);
    fingerprintMixList(&hash, m.optional_host_permissions, m.optional_host_permission_len);
    fingerprintMixList(&hash, m.background_scripts, m.background_script_len);
    fingerprintMixList(&hash, m.web_accessible_resources, m.web_accessible_resource_len);
    hash ^= @as(u64, @bitCast(@as(i64, m.manifest_version))) *% 0x9e3779b97f4a7c15;
    hash ^= @as(u64, @intCast(m.content_script_len)) *% 0x94d049bb133111eb;
    if (m.content_scripts) |scripts| {
        var ci: usize = 0;
        while (ci < m.content_script_len) : (ci += 1) {
            const cs = scripts[ci];
            fingerprintMixList(&hash, cs.matches, cs.match_len);
            fingerprintMixList(&hash, cs.js, cs.js_len);
            fingerprintMixList(&hash, cs.css, cs.css_len);
            fingerprintMixList(&hash, cs.exclude_matches, cs.exclude_match_len);
            fingerprintMixOpt(&hash, cs.run_at);
            fingerprintMixOpt(&hash, cs.world);
            hash ^= if (cs.all_frames) @as(u64, 0x2545f4914f6cdd1d) else @as(u64, 0x165667919e3779f9);
            hash *%= 0x100000001b3;
            hash ^= if (cs.match_about_blank) @as(u64, 0x369dea0f31a53f85) else @as(u64, 0x27d4eb2f165667c5);
            hash *%= 0x100000001b3;
            hash ^= 0xfd;
            hash *%= 0x100000001b3;
        }
    } else if (m.content_script_len != 0) {
        hash ^= 0x9e3779b97f4a7c15;
    }
    hash ^= if (m.background_persistent) @as(u64, 0x9e3779b97f4a7c15) else @as(u64, 0xc2b2ae3d27d4eb4f);
    hash *%= 0x100000001b3;
    hash ^= if (m.has_declarative_net_request) @as(u64, 0x165667b19e3779f9) else @as(u64, 0x85ebca77c2b2ae63);
    hash *%= 0x100000001b3;
    hash ^= hash >> 33;
    hash *%= 0xff51afd7ed558ccd;
    hash ^= hash >> 33;
    if (hash == 0) hash = 1;
    return hash;
}
const ExtIdentityEntry = struct {
    host: ?*abi.ExtHost = null,
    manifest: ?*const abi.ExtManifest = null,
    identity: ?[*:0]u8 = null,
    used: bool = false,
};
var ext_identities: [64]ExtIdentityEntry = @splat(.{});
fn boundIdentity(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest) ?[]const u8 {
    for (&ext_identities) |*entry| {
        if (entry.used and entry.host == host and entry.manifest == manifest) {
            if (entry.identity) |id| return abi.sliceZ(id);
            return null;
        }
    }
    return null;
}
fn identityEq(a: []const u8, b: []const u8) bool {
    return a.len == b.len and (a.len == 0 or c.memcmp(a.ptr, b.ptr, a.len) == 0);
}
fn validExtensionIdentity(id: []const u8) bool {
    if (id.len == 0 or id.len > 256) return false;
    for (id) |ch| {
        const ok = isAlnum(ch) or ch == '.' or ch == '_' or ch == '-' or ch == '@';
        if (!ok) return false;
    }
    return true;
}
fn extStateFind(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, create: bool) ?*ExtStateEntry {
    const fingerprint = manifestFingerprint(manifest);
    const bound = boundIdentity(host, manifest);
    for (&ext_state_entries) |*entry| {
        if (entry.used and entry.host == host and entry.manifest == manifest) {
            const identity_match = bound != null and (entry.identity == null or identityEq(abi.sliceZ(entry.identity.?), bound.?));
            if (bound != null and entry.identity != null and !identity_match) {
                if (!create) return null;
                extStateEntryClear(entry);
                break;
            }
            if (fingerprint != 0 and entry.fingerprint != 0 and fingerprint != entry.fingerprint and !identity_match) {
                if (!create) return null;
                extStateEntryClear(entry);
                break;
            }
            if (bound != null and entry.identity == null) {
                entry.identity = abi.dupeZN(bound.?.ptr, bound.?.len) orelse return null;
            }
            entry.fingerprint = fingerprint;
            ext_state_seq += 1;
            entry.seq = ext_state_seq;
            return entry;
        }
    }
    if (!create) return null;
    for (&ext_state_entries) |*entry| {
        if (!entry.used) {
            entry.host = host;
            entry.manifest = manifest;
            entry.fingerprint = fingerprint;
            if (bound) |id| {
                entry.identity = abi.dupeZN(id.ptr, id.len) orelse return null;
            }
            entry.used = true;
            ext_state_seq += 1;
            entry.seq = ext_state_seq;
            return entry;
        }
    }
    return null;
}
fn extContentScriptsValid(root: *const abi.Json) bool {
    if (root.type != json_array or root.len > 1024) return false;
    const items = root.items orelse return root.len == 0;
    var i: usize = 0;
    while (i < root.len) : (i += 1) {
        const entry = items[i];
        if (entry.type != json_object) return false;
        if (!dnrKeysOnly(entry, &.{ "id", "matches", "excludeMatches", "includeGlobs", "excludeGlobs", "js", "css", "runAt", "world", "allFrames", "matchAboutBlank", "matchOriginAsFallback", "persistAcrossSessions" })) return false;
        const id_v = if_json_get(entry, "id") orelse return false;
        if (id_v.type != json_str or abi.sliceZ(id_v.string).len == 0 or abi.sliceZ(id_v.string).len > 256) return false;
        var j: usize = 0;
        while (j < i) : (j += 1) {
            const other_id = if_json_get(items[j], "id") orelse return false;
            if (other_id.type == json_str and identityEq(abi.sliceZ(other_id.string), abi.sliceZ(id_v.string))) return false;
        }
        const list_keys = [_][*:0]const u8{ "matches", "excludeMatches", "includeGlobs", "excludeGlobs", "js", "css" };
        for (list_keys) |key| {
            if (if_json_get(entry, key)) |list| {
                if (list.type != json_array or list.len > 1024) return false;
                const list_items = list.items orelse {
                    if (list.len != 0) return false;
                    continue;
                };
                var k: usize = 0;
                while (k < list.len) : (k += 1) {
                    const item = list_items[k];
                    if (item.type != json_str or abi.sliceZ(item.string).len == 0 or abi.sliceZ(item.string).len > 2048) return false;
                    if (ciEqZ(key, "matches") or ciEqZ(key, "excludeMatches")) {
                        if (!validMatchPattern(abi.sliceZ(item.string))) return false;
                    }
                    if (ciEqZ(key, "js") or ciEqZ(key, "css")) {
                        if (!validRelPath(abi.sliceZ(item.string))) return false;
                    }
                }
            }
        }
        const matches_v = if_json_get(entry, "matches") orelse return false;
        if (matches_v.type != json_array or matches_v.len == 0) return false;
        const js_len = if (if_json_get(entry, "js")) |v| v.len else 0;
        const css_len = if (if_json_get(entry, "css")) |v| v.len else 0;
        if (js_len == 0 and css_len == 0) return false;
        if (if_json_get(entry, "runAt")) |rv| {
            if (rv.type != json_str or (!ciEqZ(rv.string, "document_start") and !ciEqZ(rv.string, "document_end") and !ciEqZ(rv.string, "document_idle"))) return false;
        }
        if (if_json_get(entry, "world")) |wv| {
            if (wv.type != json_str or (!ciEqZ(wv.string, "ISOLATED") and !ciEqZ(wv.string, "MAIN"))) return false;
        }
        const bool_keys = [_][*:0]const u8{ "allFrames", "matchAboutBlank", "matchOriginAsFallback", "persistAcrossSessions" };
        for (bool_keys) |key| {
            if (if_json_get(entry, key)) |bv| {
                if (bv.type != json_bool) return false;
            }
        }
    }
    return true;
}
fn extStateValidate(slot: ExtStateSlot, json_text: []const u8) bool {
    if (json_text.len == 0 or json_text.len > slot.cap) return false;
    const arena = if_arena_new(8192) orelse return false;
    defer if_arena_destroy(arena);
    var root: ?*abi.Json = null;
    if (if_json_parse(arena, json_text.ptr, json_text.len, &root, null, 0) != abi.OK) return false;
    const parsed = root orelse return false;
    if (parsed.type != if (slot.is_array) json_array else json_object) return false;
    if (ciEqZ(slot.name, "contentScripts")) return extContentScriptsValid(parsed);
    return true;
}
fn extContentScriptsPersistentText(value: [*:0]const u8, out: *abi.Buf) bool {
    const arena = if_arena_new(8192) orelse return false;
    defer if_arena_destroy(arena);
    const text = abi.sliceZ(value);
    var root: ?*abi.Json = null;
    if (if_json_parse(arena, text.ptr, text.len, &root, null, 0) != abi.OK) return false;
    const parsed = root orelse return false;
    if (!extContentScriptsValid(parsed)) return false;
    if (if_buf_append_char(out, '[') != abi.OK) return false;
    var first = true;
    if (parsed.items) |items| {
        var i: usize = 0;
        while (i < parsed.len) : (i += 1) {
            const entry = items[i];
            if (if_json_get(entry, "persistAcrossSessions")) |pv| {
                if (pv.type == json_bool and !pv.boolean) continue;
            }
            if (!first and if_buf_append_char(out, ',') != abi.OK) return false;
            first = false;
            if (if_json_stringify(entry, out) != abi.OK) return false;
        }
    }
    return if_buf_append_char(out, ']') == abi.OK;
}
const ext_state_rev_max: u64 = 9007199254740991;
fn extStateSet(entry: *ExtStateEntry, idx: usize, json_text: []const u8, expected_rev: i64, out_rev: ?*u64) c_int {
    if (out_rev) |r| r.* = entry.revs[idx];
    if (expected_rev < -1) return abi.ERR_INVALID;
    if (expected_rev >= 0 and @as(u64, @intCast(expected_rev)) != entry.revs[idx]) return 2;
    if (!extStateValidate(ext_state_slots[idx], json_text)) return abi.ERR_INVALID;
    if (entry.values[idx]) |old| {
        if (identityEq(abi.sliceZ(old), json_text)) return abi.OK;
    }
    if (entry.revs[idx] >= ext_state_rev_max) return abi.ERR_INVALID;
    const copy = abi.dupeZN(json_text.ptr, json_text.len) orelse return abi.ERR_OOM;
    c.free(entry.values[idx]);
    entry.values[idx] = copy;
    entry.revs[idx] += 1;
    if (out_rev) |r| r.* = entry.revs[idx];
    return abi.OK;
}
fn extStateSnapshot(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, out_ptr: *abi.Buf, persistent_only: bool) c_int {
    var tmp: abi.Buf = undefined;
    if_buf_init(&tmp);
    defer if_buf_free(&tmp);
    var rc = if_buf_append_char(&tmp, '{');
    if (rc != abi.OK) return rc;
    const entry = extStateFind(host, manifest, false);
    var first = true;
    for (ext_state_slots, 0..) |slot, i| {
        if (persistent_only and (ciEqZ(slot.name, "dnrSession") or ciEqZ(slot.name, "storageSession") or ciEqZ(slot.name, "dnrMatched"))) continue;
        const value: ?[*:0]u8 = if (entry) |e| e.values[i] else null;
        if (value == null) continue;
        var filtered: abi.Buf = undefined;
        if_buf_init(&filtered);
        defer if_buf_free(&filtered);
        var emit_value: [*:0]const u8 = value.?;
        if (persistent_only and ciEqZ(slot.name, "contentScripts")) {
            if (!extContentScriptsPersistentText(value.?, &filtered)) continue;
            emit_value = if_buf_cstr(&filtered) orelse continue;
            if (filtered.len <= 2) continue;
        }
        if (!first) {
            rc = if_buf_append_char(&tmp, ',');
            if (rc != abi.OK) return rc;
        }
        first = false;
        rc = appendJsonEscaped(&tmp, slot.name);
        if (rc != abi.OK) return rc;
        rc = if_buf_appendf(&tmp, ":{\"rev\":%llu,\"data\":", @as(c_ulonglong, if (entry) |e| e.revs[i] else 0));
        if (rc != abi.OK) return rc;
        rc = if_buf_append_str(&tmp, emit_value);
        if (rc != abi.OK) return rc;
        rc = if_buf_append_char(&tmp, '}');
        if (rc != abi.OK) return rc;
    }
    rc = if_buf_append_char(&tmp, '}');
    if (rc != abi.OK) return rc;
    const text: [*:0]const u8 = if_buf_cstr(&tmp) orelse "{}";
    return if_buf_append_str(out_ptr, text);
}
export fn if_ext_state_clear_slot(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, slot_name: ?[*:0]const u8) callconv(.c) c_int {
    const idx = extStateSlotIndex(abi.sliceZ(slot_name)) orelse return abi.ERR_INVALID;
    const entry = extStateFind(host, manifest, false) orelse return abi.ERR_NOT_FOUND;
    if (entry.values[idx] != null) {
        c.free(entry.values[idx]);
        entry.values[idx] = null;
        if (entry.revs[idx] < ext_state_rev_max) entry.revs[idx] += 1;
    }
    return abi.OK;
}
export fn if_ext_state_replace_all_ex(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, snapshot_json: ?[*:0]const u8, force: bool, format: c_int, clear_missing: bool) callconv(.c) c_int {
    if (format < 0 or format > 2) return abi.ERR_INVALID;
    const text = abi.sliceZ(snapshot_json);
    if (text.len == 0 or text.len > 128 * 1024 * 1024) return abi.ERR_INVALID;
    const arena = if_arena_new(8192) orelse return abi.ERR_OOM;
    defer if_arena_destroy(arena);
    var root: ?*abi.Json = null;
    if (if_json_parse(arena, text.ptr, text.len, &root, null, 0) != abi.OK) return abi.ERR_PARSE;
    const obj = root orelse return abi.ERR_PARSE;
    if (obj.type != json_object) return abi.ERR_PARSE;
    if (obj.len == 0) {
        if (!clear_missing) return abi.OK;
        if (!force) return 2;
        const existing = extStateFind(host, manifest, false) orelse {
            for (&ext_state_entries) |*raw| {
                if (raw.used and raw.host == host and raw.manifest == manifest) extStateEntryClear(raw);
            }
            return abi.OK;
        };
        for (&existing.values, 0..) |*value, idx| {
            if (value.* != null) {
                c.free(value.*);
                value.* = null;
                if (existing.revs[idx] < ext_state_rev_max) existing.revs[idx] += 1;
            }
        }
        return abi.OK;
    }
    if (obj.keys == null or obj.items == null) return abi.ERR_PARSE;
    const prior = extStateFind(host, manifest, false);
    if (prior == null and !force) {
        for (&ext_state_entries) |*raw| {
            if (raw.used and raw.host == host and raw.manifest == manifest) return 2;
        }
    }
    const keys = obj.keys.?;
    const items = obj.items.?;
    var staged_idx: [ext_state_slots.len]usize = undefined;
    var staged_text: [ext_state_slots.len]?[*:0]u8 = @splat(null);
    var staged_len: usize = 0;
    defer {
        for (staged_text[0..staged_len]) |t| c.free(t);
    }
    var i: usize = 0;
    while (i < obj.len) : (i += 1) {
        const key = keys[i] orelse return abi.ERR_PARSE;
        const idx = extStateSlotIndex(abi.sliceZ(key)) orelse return abi.ERR_INVALID;
        for (staged_idx[0..staged_len]) |seen| {
            if (seen == idx) return abi.ERR_INVALID;
        }
        var data_node: *const abi.Json = items[i];
        const looks_wrapped = data_node.type == json_object and data_node.len == 2 and if_json_get(data_node, "rev") != null and if_json_get(data_node, "data") != null;
        const unwrap = format == 2 or (format == 0 and looks_wrapped);
        if (format == 2 and !looks_wrapped) return abi.ERR_INVALID;
        if (unwrap) {
            const inner = if_json_get(data_node, "data") orelse return abi.ERR_INVALID;
            const rev_node = if_json_get(data_node, "rev") orelse return abi.ERR_INVALID;
            if (rev_node.type != json_number or rev_node.number != @floor(rev_node.number) or rev_node.number < 0 or rev_node.number > @as(f64, @floatFromInt(ext_state_rev_max))) return abi.ERR_INVALID;
            const current_rev: u64 = if (prior) |e| e.revs[idx] else 0;
            if (!force and rev_node.number != @as(f64, @floatFromInt(current_rev))) return 2;
            data_node = inner;
        } else if (!force) {
            return abi.ERR_INVALID;
        }
        var buf: abi.Buf = undefined;
        if_buf_init(&buf);
        defer if_buf_free(&buf);
        if (if_json_stringify(data_node, &buf) != abi.OK) return abi.ERR_OOM;
        const data_text: [*:0]const u8 = if_buf_cstr(&buf) orelse return abi.ERR_OOM;
        if (!extStateValidate(ext_state_slots[idx], abi.sliceZ(data_text))) return abi.ERR_INVALID;
        staged_text[staged_len] = abi.dupeZ(data_text) orelse return abi.ERR_OOM;
        staged_idx[staged_len] = idx;
        staged_len += 1;
    }
    const entry = extStateFind(host, manifest, true) orelse return abi.ERR_OOM;
    for (staged_idx[0..staged_len], 0..) |idx, j| {
        const identical = entry.values[idx] != null and identityEq(abi.sliceZ(entry.values[idx].?), abi.sliceZ(staged_text[j].?));
        if (!identical and entry.revs[idx] >= ext_state_rev_max) return abi.ERR_INVALID;
    }
    if (clear_missing) {
        for (entry.values, 0..) |value, idx| {
            var present = false;
            for (staged_idx[0..staged_len]) |seen| {
                if (seen == idx) present = true;
            }
            if (!present and value != null) {
                if (!force) return 2;
                if (entry.revs[idx] >= ext_state_rev_max) return abi.ERR_INVALID;
            }
        }
    }
    for (staged_idx[0..staged_len], 0..) |idx, j| {
        const new_text = staged_text[j].?;
        if (entry.values[idx]) |old| {
            if (identityEq(abi.sliceZ(old), abi.sliceZ(new_text))) continue;
            c.free(old);
        }
        entry.values[idx] = new_text;
        staged_text[j] = null;
        entry.revs[idx] += 1;
    }
    if (clear_missing) {
        for (&entry.values, 0..) |*value, idx| {
            var present = false;
            for (staged_idx[0..staged_len]) |seen| {
                if (seen == idx) present = true;
            }
            if (!present and value.* != null) {
                c.free(value.*);
                value.* = null;
                if (entry.revs[idx] < ext_state_rev_max) entry.revs[idx] += 1;
            }
        }
    }
    return abi.OK;
}
fn matchedEntryCount(text: []const u8) usize {
    var count: usize = 0;
    var depth: i32 = 0;
    var in_str = false;
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const ch = text[i];
        if (in_str) {
            if (ch == '\\') i += 1 else if (ch == '"') in_str = false;
        } else if (ch == '"') {
            in_str = true;
        } else if (ch == '{' or ch == '[') {
            if (depth == 1 and ch == '{') count += 1;
            depth += 1;
        } else if (ch == '}' or ch == ']') {
            depth -= 1;
        }
    }
    return count;
}
fn dropFirstMatchedEntry(text: []const u8) []const u8 {
    var depth: i32 = 0;
    var in_str = false;
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const ch = text[i];
        if (in_str) {
            if (ch == '\\') i += 1 else if (ch == '"') in_str = false;
        } else if (ch == '"') {
            in_str = true;
        } else if (ch == '{' or ch == '[') {
            depth += 1;
        } else if (ch == '}' or ch == ']') {
            depth -= 1;
            if (depth == 0 and ch == '}') {
                var rest = text[i + 1 ..];
                if (rest.len > 0 and rest[0] == ',') rest = rest[1..];
                return rest;
            }
        }
    }
    return "";
}
fn extDnrRecordMatched(entry: *ExtStateEntry, matched: *abi.Buf) bool {
    if (matched.len <= 2) return true;
    const idx = extStateSlotIndex("dnrMatched") orelse return false;
    const matched_text = abi.sliceZ(if_buf_cstr(matched) orelse "[]");
    if (matched_text.len < 2 or matched_text[0] != '[' or matched_text[matched_text.len - 1] != ']') return false;
    var new_inner = matched_text[1 .. matched_text.len - 1];
    var new_count = matchedEntryCount(matched_text);
    while (new_inner.len > 0 and (new_count > 1000 or new_inner.len > 3 * 1024 * 1024)) {
        const rest = dropFirstMatchedEntry(new_inner);
        if (rest.len == new_inner.len) break;
        new_inner = rest;
        if (new_count > 0) new_count -= 1;
    }
    if (new_inner.len == 0) return false;
    var merged: abi.Buf = undefined;
    if_buf_init(&merged);
    defer if_buf_free(&merged);
    if (if_buf_append_char(&merged, '[') != abi.OK) return false;
    var wrote = false;
    if (entry.values[idx]) |existing| {
        const text = abi.sliceZ(existing);
        if (text.len > 2 and text[0] == '[' and text[text.len - 1] == ']') {
            var inner = text[1 .. text.len - 1];
            var inner_count = matchedEntryCount(text);
            while (inner.len > 0 and (inner_count + new_count > 1000 or inner.len + new_inner.len + 1 > 3 * 1024 * 1024)) {
                const rest = dropFirstMatchedEntry(inner);
                if (rest.len == inner.len) break;
                inner = rest;
                if (inner_count > 0) inner_count -= 1;
            }
            if (inner.len > 0) {
                if (if_buf_append(&merged, inner.ptr, inner.len) != abi.OK) return false;
                wrote = true;
            }
        }
    }
    if (wrote and if_buf_append_char(&merged, ',') != abi.OK) return false;
    if (if_buf_append(&merged, new_inner.ptr, new_inner.len) != abi.OK) return false;
    if (if_buf_append_char(&merged, ']') != abi.OK) return false;
    const merged_text: [*:0]const u8 = if_buf_cstr(&merged) orelse return false;
    var rev: u64 = 0;
    return extStateSet(entry, idx, abi.sliceZ(merged_text), -1, &rev) == abi.OK;
}
export fn if_ext_dnr_evaluate_all(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, url: ?[*:0]const u8, resource_type: ?[*:0]const u8, initiator_url: ?[*:0]const u8, method: ?[*:0]const u8, tab_id: c_int, out: ?*abi.DnrDecision) callconv(.c) c_int {
    return if_ext_dnr_evaluate_all_ex(host, manifest, url, resource_type, initiator_url, method, tab_id, -1, -1, false, out, null);
}
export fn if_ext_dnr_evaluate_all_ex(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, url: ?[*:0]const u8, resource_type: ?[*:0]const u8, initiator_url: ?[*:0]const u8, method: ?[*:0]const u8, tab_id: c_int, frame_id: c_int, parent_frame_id: c_int, record_matched: bool, out: ?*abi.DnrDecision, out_info: ?*abi.Buf) callconv(.c) c_int {
    const out_ptr = out orelse return abi.ERR_INVALID;
    _ = c.memset(out_ptr, 0, @sizeOf(abi.DnrDecision));
    if (url == null or c.strlen(url.?) == 0 or c.strlen(url.?) > 16384) return abi.ERR_INVALID;
    const entry = extStateFind(host, manifest, false) orelse {
        if (out_info) |info| {
            if (if_buf_append_str(info, "{\"action\":\"none\",\"actionCode\":0,\"ruleId\":0,\"rulesetId\":null,\"source\":null,\"priority\":0,\"redirectUrl\":null,\"headers\":[],\"matched\":[],\"errors\":0}") != abi.OK) return abi.ERR_OOM;
        }
        return abi.OK;
    };
    var headers: abi.Buf = undefined;
    if_buf_init(&headers);
    defer if_buf_free(&headers);
    if (if_buf_append_char(&headers, '[') != abi.OK) return abi.ERR_OOM;
    var header_collector = DnrHeaderCollector{};
    defer dnrHeaderCollectorFree(&header_collector);
    var matched: abi.Buf = undefined;
    if_buf_init(&matched);
    defer if_buf_free(&matched);
    if (if_buf_append_char(&matched, '[') != abi.OK) return abi.ERR_OOM;
    var best_priority: c_int = 0;
    var best_rank: c_int = 0;
    var best_source: c_int = -1;
    var best_source_name: [*:0]const u8 = "";
    var best_ruleset: ?[*:0]u8 = null;
    defer c.free(best_ruleset);
    var have_best = false;
    var header_priority: c_int = 0;
    var header_rule_id: c_int = 0;
    var header_source_name: [*:0]const u8 = "";
    var eval_errors: usize = 0;
    const sources = [_]struct { slot: [*:0]const u8, rank: c_int, name: [*:0]const u8 }{
        .{ .slot = "dnrDynamic", .rank = 1, .name = "_dynamic" },
        .{ .slot = "dnrSession", .rank = 2, .name = "_session" },
    };
    for (sources) |source| {
        const idx = extStateSlotIndex(abi.sliceZ(source.slot)) orelse continue;
        const text = entry.values[idx] orelse continue;
        var decision: abi.DnrDecision = undefined;
        var priority: c_int = 0;
        var rank: c_int = 0;
        const rc = dnrEvaluate(@ptrCast(text), c.strlen(text), url, resource_type, initiator_url, method, tab_id, &decision, &priority, &rank, null, &matched, source.name, null, source.rank, &header_collector);
        if (rc != abi.OK) {
            eval_errors += 1;
            continue;
        }
        if (priority == 0) continue;
        if (decision.action == 5) {
            if (priority > header_priority) {
                header_priority = priority;
                header_rule_id = decision.rule_id;
                header_source_name = source.name;
            }
            continue;
        }
        if (!have_best or priority > best_priority or (priority == best_priority and (rank > best_rank or (rank == best_rank and source.rank > best_source)))) {
            have_best = true;
            best_priority = priority;
            best_rank = rank;
            best_source = source.rank;
            best_source_name = source.name;
            c.free(best_ruleset);
            best_ruleset = null;
            out_ptr.* = decision;
        }
    }
    const static_idx = extStateSlotIndex("dnrStatic");
    const enabled_idx = extStateSlotIndex("dnrEnabled");
    if (static_idx != null and enabled_idx != null) {
        if (entry.values[static_idx.?]) |static_text| {
            const arena = if_arena_new(8192) orelse return abi.ERR_OOM;
            defer if_arena_destroy(arena);
            var static_root: ?*abi.Json = null;
            var static_cache_entry: ?*DnrParseCacheEntry = null;
            defer if (static_cache_entry) |cache_entry| {
                cache_entry.busy = false;
            };
            const static_rc = dnrParseCached(@ptrCast(static_text), c.strlen(static_text), &static_root, &static_cache_entry);
            if (static_rc != abi.OK) eval_errors += 1;
            if (static_root == null and static_rc == abi.OK) {
                if (if_json_parse(arena, @ptrCast(static_text), c.strlen(static_text), &static_root, null, 0) != abi.OK) eval_errors += 1;
            }
            if (static_root != null) {
                if (static_root) |static_obj| {
                    if (static_obj.type != json_object) eval_errors += 1;
                    if (static_obj.type == json_object) {
                        var enabled_root: ?*abi.Json = null;
                        if (entry.values[enabled_idx.?] == null) eval_errors += 1;
                        if (entry.values[enabled_idx.?]) |enabled_text| {
                            if (if_json_parse(arena, @ptrCast(enabled_text), c.strlen(enabled_text), &enabled_root, null, 0) != abi.OK) eval_errors += 1;
                            if (enabled_root) |enabled_arr| {
                                if (enabled_arr.type != json_array or enabled_arr.len > 50) {
                                    enabled_root = null;
                                    eval_errors += 1;
                                }
                            }
                        }
                        if (static_obj.keys != null and static_obj.items != null) {
                            const keys = static_obj.keys.?;
                            const items = static_obj.items.?;
                            if (static_obj.len > 100) eval_errors += 1;
                            var i: usize = 0;
                            while (i < static_obj.len and i < 100) : (i += 1) {
                                const set_id = keys[i] orelse continue;
                                var is_enabled = false;
                                if (enabled_root) |enabled_arr| {
                                    if (enabled_arr.type == json_array) {
                                        if (enabled_arr.items) |enabled_items| {
                                            var j: usize = 0;
                                            while (j < enabled_arr.len) : (j += 1) {
                                                const item = enabled_items[j];
                                                if (item.type == json_str and item.string != null and c.strcmp(item.string.?, set_id) == 0) is_enabled = true;
                                            }
                                        }
                                    }
                                }
                                if (!is_enabled) continue;
                                const rules = items[i];
                                if (rules.type != json_array) {
                                    eval_errors += 1;
                                    continue;
                                }
                                var decision: abi.DnrDecision = undefined;
                                _ = c.memset(&decision, 0, @sizeOf(abi.DnrDecision));
                                var priority: c_int = 0;
                                var rank: c_int = 0;
                                const url_ptr = url orelse continue;
                                const rc = dnrEvaluateParsed(rules, url_ptr, resource_type, initiator_url, method, tab_id, &decision, &priority, &rank, null, &matched, null, set_id, 0, &header_collector);
                                if (rc != abi.OK) {
                                    eval_errors += 1;
                                    continue;
                                }
                                if (priority == 0) continue;
                                if (decision.action == 5) {
                                    if (priority > header_priority) {
                                        header_priority = priority;
                                        header_rule_id = decision.rule_id;
                                        header_source_name = "static";
                                    }
                                    continue;
                                }
                                if (!have_best or priority > best_priority or (priority == best_priority and (rank > best_rank or (rank == best_rank and 0 > best_source)))) {
                                    have_best = true;
                                    best_priority = priority;
                                    best_rank = rank;
                                    best_source = 0;
                                    best_source_name = "static";
                                    c.free(best_ruleset);
                                    best_ruleset = abi.dupeZ(set_id);
                                    out_ptr.* = decision;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    const is_main_frame = frame_id == 0 or (resource_type != null and ciEqZ(resource_type, "main_frame"));
    if (have_best and out_ptr.action == 6 and tab_id >= 0 and frame_id >= 0) {
        entry.allowed_frame_seq += 1;
        var slot: ?*ExtAllowedFrame = null;
        var fi: usize = 0;
        while (fi < entry.allowed_frame_len) : (fi += 1) {
            if (entry.allowed_frames[fi].tab_id == tab_id and entry.allowed_frames[fi].frame_id == frame_id) slot = &entry.allowed_frames[fi];
        }
        if (slot == null and entry.allowed_frame_len < entry.allowed_frames.len) {
            slot = &entry.allowed_frames[entry.allowed_frame_len];
            entry.allowed_frame_len += 1;
        }
        if (slot == null) {
            slot = &entry.allowed_frames[0];
            fi = 1;
            while (fi < entry.allowed_frame_len) : (fi += 1) {
                if (entry.allowed_frames[fi].seq < slot.?.seq) slot = &entry.allowed_frames[fi];
            }
        }
        if (slot) |frame| {
            frame.* = .{ .tab_id = tab_id, .frame_id = if (frame_id >= 0) frame_id else 0, .parent_frame_id = parent_frame_id, .is_main = is_main_frame, .priority = best_priority, .rule_id = out_ptr.rule_id, .seq = entry.allowed_frame_seq };
        }
    } else if (!is_main_frame and tab_id >= 0) {
        var frame_priority: c_int = 0;
        var frame_rule: c_int = -1;
        var fi: usize = 0;
        while (fi < entry.allowed_frame_len) : (fi += 1) {
            const frame = entry.allowed_frames[fi];
            if (frame.tab_id != tab_id) continue;
            const applies = frame.is_main or (frame_id >= 0 and frame.frame_id == frame_id) or (parent_frame_id >= 0 and frame.frame_id == parent_frame_id);
            if (applies and frame.priority > frame_priority) {
                frame_priority = frame.priority;
                frame_rule = frame.rule_id;
            }
        }
        if (frame_priority > 0 and (!have_best or frame_priority > best_priority or (frame_priority == best_priority and best_rank < 6))) {
            have_best = true;
            best_priority = frame_priority;
            best_source_name = "allowedFrame";
            c.free(best_ruleset);
            best_ruleset = null;
            _ = c.memset(out_ptr, 0, @sizeOf(abi.DnrDecision));
            out_ptr.action = 6;
            out_ptr.rule_id = frame_rule;
        }
    }
    if (header_collector.len > 0) {
        header_priority = 0;
        header_rule_id = 0;
        var winner_source_rank: c_int = -1;
        const segments = header_collector.segments.?;
        var si: usize = 0;
        while (si < header_collector.len) : (si += 1) {
            const seg = segments[si];
            if (seg.priority > header_priority or (seg.priority == header_priority and seg.source_rank > winner_source_rank)) {
                winner_source_rank = seg.source_rank;
                header_priority = seg.priority;
                header_rule_id = seg.rule_id;
                header_source_name = if (seg.source_rank == 2) "_session" else if (seg.source_rank == 1) "_dynamic" else "static";
            }
        }
    }
    if (!have_best and header_priority > 0) {
        have_best = true;
        best_priority = header_priority;
        best_source_name = header_source_name;
        out_ptr.action = 5;
        out_ptr.rule_id = header_rule_id;
    }
    if (!(have_best and (out_ptr.action == 1 or out_ptr.action == 2))) {
        if (dnrHeaderCollectorFlush(&header_collector, &headers) != abi.OK) return abi.ERR_OOM;
    }
    if (if_buf_append_char(&headers, ']') != abi.OK) return abi.ERR_OOM;
    if (if_buf_append_char(&matched, ']') != abi.OK) return abi.ERR_OOM;
    const want_record = record_matched or entry.matched_recording;
    const matched_recorded = if (want_record) extDnrRecordMatched(entry, &matched) else false;
    if (out_info) |info| {
        var tmp: abi.Buf = undefined;
        if_buf_init(&tmp);
        defer if_buf_free(&tmp);
        const action_name: [*:0]const u8 = switch (out_ptr.action) {
            1 => "block",
            2 => "redirect",
            3 => "allow",
            4 => "upgradeScheme",
            5 => "modifyHeaders",
            6 => "allowAllRequests",
            else => if (headers.len > 2 and out_ptr.action != 1 and out_ptr.action != 2) "modifyHeaders" else "none",
        };
        if (if_buf_append_str(&tmp, "{\"action\":") != abi.OK) return abi.ERR_OOM;
        if (appendJsonEscaped(&tmp, action_name) != abi.OK) return abi.ERR_OOM;
        if (if_buf_appendf(&tmp, ",\"actionCode\":%d,\"ruleId\":%d,\"rulesetId\":", out_ptr.action, out_ptr.rule_id) != abi.OK) return abi.ERR_OOM;
        if (best_ruleset) |rid| {
            if (appendJsonEscaped(&tmp, rid) != abi.OK) return abi.ERR_OOM;
        } else if (have_best) {
            if (appendJsonEscaped(&tmp, best_source_name) != abi.OK) return abi.ERR_OOM;
        } else {
            if (if_buf_append_str(&tmp, "null") != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_append_str(&tmp, ",\"source\":") != abi.OK) return abi.ERR_OOM;
        if (have_best) {
            if (appendJsonEscaped(&tmp, best_source_name) != abi.OK) return abi.ERR_OOM;
        } else {
            if (if_buf_append_str(&tmp, "null") != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_appendf(&tmp, ",\"priority\":%d,\"redirectUrl\":", best_priority) != abi.OK) return abi.ERR_OOM;
        if (out_ptr.redirect_url[0] != 0) {
            if (appendJsonEscaped(&tmp, @ptrCast(&out_ptr.redirect_url)) != abi.OK) return abi.ERR_OOM;
        } else {
            if (if_buf_append_str(&tmp, "null") != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_append_str(&tmp, ",\"headers\":") != abi.OK) return abi.ERR_OOM;
        if (out_ptr.action == 1 or out_ptr.action == 2) {
            if (if_buf_append_str(&tmp, "[]") != abi.OK) return abi.ERR_OOM;
        } else {
            if (if_buf_append_str(&tmp, if_buf_cstr(&headers) orelse "[]") != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_append_str(&tmp, ",\"matched\":") != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_str(&tmp, if_buf_cstr(&matched) orelse "[]") != abi.OK) return abi.ERR_OOM;
        if (if_buf_appendf(&tmp, ",\"matchedRecorded\":%s,\"matchedCount\":%llu,\"errors\":%llu}", @as([*:0]const u8, if (matched_recorded) "true" else "false"), @as(c_ulonglong, matchedEntryCount(abi.sliceZ(if_buf_cstr(&matched) orelse "[]"))), @as(c_ulonglong, eval_errors)) != abi.OK) return abi.ERR_OOM;
        const text: [*:0]const u8 = if_buf_cstr(&tmp) orelse return abi.ERR_OOM;
        if (if_buf_append_str(info, text) != abi.OK) return abi.ERR_OOM;
    }
    return abi.OK;
}
fn nativeStateGet(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const idx = extStateSlotIndex(abi.sliceZ(jsArgString(args, argc, 0))) orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    const entry = extStateFind(ctx.host, ctx.manifest, false) orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    const value = entry.values[idx] orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_buf_appendf(&buf, "%llu\n", @as(c_ulonglong, entry.revs[idx])) != abi.OK) return abi.ERR_OOM;
    if (if_buf_append_str(&buf, value) != abi.OK) return abi.ERR_OOM;
    const text: [*:0]const u8 = if_buf_cstr(&buf) orelse return abi.ERR_OOM;
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}
fn nativeStateSet(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const idx = extStateSlotIndex(abi.sliceZ(jsArgString(args, argc, 0))) orelse {
        out_ptr.* = if_js_make_string(rt, "error");
        return abi.OK;
    };
    const entry = extStateFind(ctx.host, ctx.manifest, true) orelse {
        out_ptr.* = if_js_make_string(rt, "error");
        return abi.OK;
    };
    const expected = parseInt64Z(jsArgString(args, argc, 2));
    var rev: u64 = 0;
    const rc = extStateSet(entry, idx, abi.sliceZ(jsArgString(args, argc, 1)), expected, &rev);
    var buf: [64]u8 = undefined;
    if (rc == abi.OK) {
        _ = c.snprintf(&buf, buf.len, "ok:%llu", @as(c_ulonglong, rev));
    } else if (rc == 2) {
        _ = c.snprintf(&buf, buf.len, "conflict:%llu", @as(c_ulonglong, rev));
    } else {
        _ = c.snprintf(&buf, buf.len, "error");
    }
    out_ptr.* = if_js_make_string(rt, @ptrCast(&buf));
    return abi.OK;
}
fn nativeReadFile(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const rel = abi.sliceZ(jsArgString(args, argc, 0));
    const dir = ctx.locale_dir orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    if (!validRelPath(rel)) {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    }
    var path: abi.Buf = undefined;
    if_buf_init(&path);
    defer if_buf_free(&path);
    var path_ok = if_buf_append_str(&path, dir) == abi.OK;
    const dir_slice = abi.sliceZ(dir);
    if (path_ok and (dir_slice.len == 0 or dir_slice[dir_slice.len - 1] != '/')) path_ok = if_buf_append_char(&path, '/') == abi.OK;
    if (path_ok) path_ok = if_buf_append(&path, rel.ptr, rel.len) == abi.OK;
    if (path_ok) path_ok = if_buf_append_char(&path, 0) == abi.OK;
    if (!path_ok) {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    }
    const path_text: [*:0]const u8 = @ptrCast(path.data orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    });
    const fp = c.fopen(path_text, "rb") orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    defer _ = c.fclose(fp);
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    while (true) {
        var chunk: [32768]u8 = undefined;
        const n = c.fread(&chunk, 1, chunk.len, fp);
        if (n > 0) {
            if (data.len + n > 16 * 1024 * 1024) {
                out_ptr.* = if_js_make_string(rt, "");
                return abi.OK;
            }
            if (if_buf_append(&data, &chunk, n) != abi.OK) {
                out_ptr.* = if_js_make_string(rt, "");
                return abi.OK;
            }
        }
        if (n < chunk.len) break;
    }
    const text: [*:0]const u8 = if_buf_cstr(&data) orelse "";
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}

fn nativeManifest(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = args;
    _ = argc;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    if (ctx.manifest) |m| {
        if (m.raw_json) |raw| {
            if (raw[0] != 0) {
                out_ptr.* = if_js_make_string(rt, raw);
                return abi.OK;
            }
        }
    }
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_buf_append_str(&buf, "{\"name\":") != abi.OK) return abi.ERR_OOM;
    if (ctx.manifest) |m| {
        if (appendJsonEscaped(&buf, m.name) != abi.OK) return abi.ERR_OOM;
    } else {
        if (appendJsonEscaped(&buf, "") != abi.OK) return abi.ERR_OOM;
    }
    if (if_buf_append_str(&buf, ",\"version\":") != abi.OK) return abi.ERR_OOM;
    if (ctx.manifest) |m| {
        if (appendJsonEscaped(&buf, m.version) != abi.OK) return abi.ERR_OOM;
    } else {
        if (appendJsonEscaped(&buf, "") != abi.OK) return abi.ERR_OOM;
    }
    const manifest_version: c_int = if (ctx.manifest) |m| m.manifest_version else 0;
    if (if_buf_appendf(&buf, ",\"manifest_version\":%d,\"description\":", manifest_version) != abi.OK) return abi.ERR_OOM;
    if (ctx.manifest) |m| {
        if (appendJsonEscaped(&buf, m.description) != abi.OK) return abi.ERR_OOM;
    } else {
        if (appendJsonEscaped(&buf, "") != abi.OK) return abi.ERR_OOM;
    }
    if (if_buf_append_str(&buf, ",\"permissions\":[") != abi.OK) return abi.ERR_OOM;
    if (ctx.manifest) |m| {
        if (m.permissions) |items| {
            var i: usize = 0;
            while (i < m.permission_len) : (i += 1) {
                if (i > 0) if (if_buf_append_char(&buf, ',') != abi.OK) return abi.ERR_OOM;
                if (appendJsonEscaped(&buf, items[i]) != abi.OK) return abi.ERR_OOM;
            }
        }
    }
    if (if_buf_append_str(&buf, "],\"host_permissions\":[") != abi.OK) return abi.ERR_OOM;
    if (ctx.manifest) |m| {
        if (m.host_permissions) |items| {
            var i: usize = 0;
            while (i < m.host_permission_len) : (i += 1) {
                if (i > 0) if (if_buf_append_char(&buf, ',') != abi.OK) return abi.ERR_OOM;
                if (appendJsonEscaped(&buf, items[i]) != abi.OK) return abi.ERR_OOM;
            }
        }
    }
    if (if_buf_append_str(&buf, "]}") != abi.OK) return abi.ERR_OOM;
    const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "{}";
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}

fn nativeRuntimeId
(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = args;
    _ = argc;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    out_ptr.* = if_js_make_string(rt, @ptrCast(&ctx.runtime_id));
    return abi.OK;
}

fn nativeSendMessage(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const message_json = jsArgString(args, argc, 0);
    if (ctx.host) |host| {
        if (host.message_fn) |message_fn| {
            var response_json: ?[*:0]u8 = null;
            const rc = message_fn(host.message_ud, message_json, &response_json);
            if (rc != abi.OK or response_json == null) {
                c.free(response_json);
                out_ptr.* = if_js_make_string(rt, "");
                return abi.OK;
            }
            out_ptr.* = if_js_make_string(rt, response_json);
            c.free(response_json);
            return abi.OK;
        }
    }
    out_ptr.* = if_js_make_string(rt, "");
    return abi.OK;
}

fn nativeStorageGet(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    if (ctx.host) |host| {
        if (host.storage) |storage| {
            var value: ?[*:0]u8 = null;
            if (if_ext_storage_get(storage, jsArgString(args, argc, 0), &value) == abi.OK and value != null) {
                out_ptr.* = if_js_make_string(rt, value);
                c.free(value);
                return abi.OK;
            }
        }
    }
    out_ptr.* = if_js_make_string(rt, "null");
    return abi.OK;
}

fn nativeStorageSet(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    if (ctx.host) |host| {
        if (host.storage) |storage| {
            const rc = if_ext_storage_set(storage, jsArgString(args, argc, 0), jsArgString(args, argc, 1));
            out_ptr.* = if_js_make_string(rt, if (rc == abi.OK) "ok" else "error");
            return abi.OK;
        }
    }
    out_ptr.* = if_js_make_string(rt, "error");
    return abi.OK;
}

fn nativeStorageRemove(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    if (ctx.host) |host| {
        if (host.storage) |storage| {
            const rc = if_ext_storage_remove(storage, jsArgString(args, argc, 0));
            out_ptr.* = if_js_make_string(rt, if (rc == abi.OK) "ok" else "error");
            return abi.OK;
        }
    }
    out_ptr.* = if_js_make_string(rt, "error");
    return abi.OK;
}

fn nativeStorageAll(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = args;
    _ = argc;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_buf_append_char(&buf, '{') != abi.OK) return abi.ERR_OOM;
    if (ctx.host) |host| {
        if (host.storage) |storage_raw| {
            const storage: *StorageInternal = @ptrCast(@alignCast(storage_raw));
            if (storage.entries) |entries| {
                var i: usize = 0;
                while (i < storage.len) : (i += 1) {
                    if (i > 0) if (if_buf_append_char(&buf, ',') != abi.OK) return abi.ERR_OOM;
                    if (appendJsonEscaped(&buf, entries[i].key) != abi.OK) return abi.ERR_OOM;
                    if (if_buf_append_char(&buf, ':') != abi.OK) return abi.ERR_OOM;
                    if (if_buf_append_str(&buf, entries[i].json_value) != abi.OK) return abi.ERR_OOM;
                }
            }
        }
    }
    if (if_buf_append_char(&buf, '}') != abi.OK) return abi.ERR_OOM;
    const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "";
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}

fn nativeTabs(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = args;
    _ = argc;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    var tabs: [64]abi.ExtTab = undefined;
    _ = c.memset(&tabs, 0, @sizeOf(@TypeOf(tabs)));
    var tab_len: usize = 0;
    if (ctx.host) |host| {
        if (host.tabs_fn) |tabs_fn| {
            if (tabs_fn(host.tabs_ud, &tabs, 64, &tab_len) != abi.OK) tab_len = 0;
            if (tab_len > 64) tab_len = 64;
        }
    }
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_buf_append_char(&buf, '[') != abi.OK) return abi.ERR_OOM;
    var i: usize = 0;
    while (i < tab_len) : (i += 1) {
        if (i > 0) if (if_buf_append_char(&buf, ',') != abi.OK) return abi.ERR_OOM;
        if (if_buf_appendf(&buf, "{\"id\":%d,\"url\":", tabs[i].id) != abi.OK) return abi.ERR_OOM;
        if (appendJsonEscaped(&buf, tabs[i].url) != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_str(&buf, ",\"title\":") != abi.OK) return abi.ERR_OOM;
        if (appendJsonEscaped(&buf, tabs[i].title) != abi.OK) return abi.ERR_OOM;
        const active_text: [*:0]const u8 = if (tabs[i].active) "true" else "false";
        if (if_buf_appendf(&buf, ",\"active\":%s}", active_text) != abi.OK) return abi.ERR_OOM;
    }
    if (if_buf_append_char(&buf, ']') != abi.OK) return abi.ERR_OOM;
    const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "";
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}

fn extConsoleTrim(host: *abi.ExtHost) void {
    if (host.console.len <= 1024 * 1024) return;
    const data = host.console.data orelse return;
    var drop = host.console.len / 2;
    while (drop < host.console.len and data[drop - 1] != '\n') drop += 1;
    const keep = host.console.len - drop;
    _ = c.memmove(data, data + drop, keep);
    host.console.len = keep;
    if (host.console.cap > keep) data[keep] = 0;
}
fn nativeWarn(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = rt;
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const api_name = jsArgString(args, argc, 0);
    const name_slice = abi.sliceZ(api_name);
    const shown_len = @min(name_slice.len, 255);
    ctx.warn_total += 1;
    var already = false;
    if (ctx.warned) |warned| {
        var i: usize = 0;
        while (i < ctx.warned_len) : (i += 1) {
            if (warned[i]) |entry| {
                if (c.strncmp(entry, api_name, shown_len) == 0 and c.strlen(entry) == shown_len) already = true;
            }
        }
    }
    if (!already and ctx.warned_len >= 128) ctx.warn_dropped += 1;
    if (!already and ctx.warned_len < 128) {
        if (ctx.warned_len == ctx.warned_cap) {
            const next_cap: usize = if (ctx.warned_cap != 0) ctx.warned_cap * 2 else 8;
            if (c.realloc(@ptrCast(ctx.warned), next_cap * @sizeOf(?[*:0]u8))) |mem| {
                ctx.warned = @ptrCast(@alignCast(mem));
                ctx.warned_cap = next_cap;
            }
        }
        if (ctx.warned_len < ctx.warned_cap) {
            if (ctx.warned) |warned| {
                warned[ctx.warned_len] = abi.dupeZN(api_name, shown_len);
                if (warned[ctx.warned_len] != null) ctx.warned_len += 1;
            }
        }
        if (ctx.host) |host| {
            extConsoleTrim(host);
            _ = if_buf_appendf(&host.console, "Illca extension API not supported: %.255s\n", api_name);
        }
    }
    out_ptr.* = if_js_make_undefined();
    return abi.OK;
}

fn nativeOnMessage(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = rt;
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    if (args) |arr| {
        if (argc > 0 and ctx.listener_len < 1024) {
            if (ctx.listener_len == ctx.listener_cap) {
                const next_cap: usize = if (ctx.listener_cap != 0) ctx.listener_cap * 2 else 8;
                if (c.realloc(ctx.listeners, next_cap * @sizeOf(abi.JsValue))) |mem| {
                    ctx.listeners = @ptrCast(@alignCast(mem));
                    ctx.listener_cap = next_cap;
                }
            }
            if (ctx.listener_len < ctx.listener_cap) {
                if (ctx.listeners) |listeners| {
                    listeners[ctx.listener_len] = arr[0];
                    ctx.listener_len += 1;
                }
            }
        }
    }
    out_ptr.* = if_js_make_undefined();
    return abi.OK;
}

const LocaleSourceEntry = struct {
    manifest: ?*const abi.ExtManifest = null,
    name: ?[*:0]u8 = null,
    version: ?[*:0]u8 = null,
    dir: ?[*:0]u8 = null,
    locale: ?[*:0]u8 = null,
    seq: u64 = 0,
    raw_hash: u64 = 0,
};
fn manifestRawHash(manifest: ?*const abi.ExtManifest) u64 {
    const m = manifest orelse return 0;
    const raw = m.raw_json orelse return 0;
    const text = abi.sliceZ(raw);
    if (text.len == 0) return 0;
    var hash: u64 = 0xcbf29ce484222325;
    for (text) |byte| {
        hash ^= byte;
        hash *%= 0x100000001b3;
    }
    return hash;
}
var locale_sources: [256]LocaleSourceEntry = @splat(.{});
var locale_source_seq: u64 = 0;
var locale_default_dir: ?[*:0]u8 = null;
var locale_default_locale: ?[*:0]u8 = null;
fn localeEntryClear(entry: *LocaleSourceEntry) void {
    c.free(entry.name);
    c.free(entry.version);
    c.free(entry.dir);
    c.free(entry.locale);
    entry.* = .{};
}
fn manifestFieldEq(stored: ?[*:0]u8, manifest: ?*const abi.ExtManifest, comptime field: []const u8) bool {
    const want = stored orelse return true;
    const m = manifest orelse return false;
    const actual = @field(m, field) orelse return false;
    return ciEqSlice(abi.sliceZ(want), abi.sliceZ(actual));
}
fn findLocaleSource(manifest: ?*const abi.ExtManifest) ?*LocaleSourceEntry {
    const m = manifest orelse return null;
    for (&locale_sources) |*entry| {
        if (entry.dir == null or entry.manifest != m) continue;
        if (manifestFieldEq(entry.name, m, "name") and manifestFieldEq(entry.version, m, "version")) return entry;
    }
    const raw_hash = manifestRawHash(m);
    if (raw_hash != 0) {
        for (&locale_sources) |*entry| {
            if (entry.dir != null and entry.raw_hash == raw_hash and manifestFieldEq(entry.name, m, "name") and manifestFieldEq(entry.version, m, "version")) return entry;
        }
    }
    for (&locale_sources) |*entry| {
        if (entry.dir == null) continue;
        if (entry.name != null and entry.version != null and m.name != null and m.version != null) {
            if (manifestFieldEq(entry.name, m, "name") and manifestFieldEq(entry.version, m, "version")) return entry;
        }
    }
    return null;
}
fn localeForManifest(manifest: ?*const abi.ExtManifest) ?[*:0]const u8 {
    if (findLocaleSource(manifest)) |entry| {
        if (entry.locale) |loc| return loc;
    }
    return locale_default_locale;
}
fn registerLocaleSource(manifest: ?*const abi.ExtManifest, ext_dir: [*:0]const u8, locale: ?[*:0]const u8) c_int {
    const m = manifest orelse return abi.ERR_INVALID;
    var slot: ?*LocaleSourceEntry = null;
    for (&locale_sources) |*entry| {
        if (entry.dir != null and entry.manifest == m) {
            slot = entry;
            break;
        }
    }
    if (slot == null) {
        for (&locale_sources) |*entry| {
            if (entry.dir == null) {
                slot = entry;
                break;
            }
        }
    }
    if (slot == null) {
        var oldest: *LocaleSourceEntry = &locale_sources[0];
        for (&locale_sources) |*entry| {
            if (entry.seq < oldest.seq) oldest = entry;
        }
        slot = oldest;
    }
    if (abi.sliceZ(ext_dir).len > 4096) return abi.ERR_INVALID;
    if (locale) |loc| {
        if (abi.sliceZ(loc).len > 64) return abi.ERR_INVALID;
    }
    const new_dir = abi.dupeZ(ext_dir) orelse return abi.ERR_OOM;
    var new_locale: ?[*:0]u8 = null;
    if (locale) |loc| {
        if (loc[0] != 0) {
            new_locale = abi.dupeZ(loc) orelse {
                c.free(new_dir);
                return abi.ERR_OOM;
            };
        }
    }
    var new_name: ?[*:0]u8 = null;
    if (m.name) |name| {
        new_name = abi.dupeZ(name) orelse {
            c.free(new_dir);
            c.free(new_locale);
            return abi.ERR_OOM;
        };
    }
    var new_version: ?[*:0]u8 = null;
    if (m.version) |version| {
        new_version = abi.dupeZ(version) orelse {
            c.free(new_dir);
            c.free(new_locale);
            c.free(new_name);
            return abi.ERR_OOM;
        };
    }
    const entry = slot.?;
    localeEntryClear(entry);
    entry.manifest = m;
    entry.dir = new_dir;
    entry.locale = new_locale;
    entry.name = new_name;
    entry.version = new_version;
    entry.raw_hash = manifestRawHash(m);
    locale_source_seq += 1;
    entry.seq = locale_source_seq;
    return abi.OK;
}
export fn if_ext_set_locale_source_for(manifest: ?*const abi.ExtManifest, ext_dir: ?[*:0]const u8, locale: ?[*:0]const u8) callconv(.c) c_int {
    const m = manifest orelse return if_ext_set_locale_source(ext_dir, locale);
    if (ext_dir) |dir| {
        if (dir[0] != 0) return registerLocaleSource(m, dir, locale);
    }
    const entry = findLocaleSource(m) orelse return abi.ERR_NOT_FOUND;
    var new_locale: ?[*:0]u8 = null;
    if (locale) |loc| {
        if (abi.sliceZ(loc).len > 64) return abi.ERR_INVALID;
        if (loc[0] != 0) new_locale = abi.dupeZ(loc) orelse return abi.ERR_OOM;
    }
    c.free(entry.locale);
    entry.locale = new_locale;
    locale_source_seq += 1;
    entry.seq = locale_source_seq;
    return abi.OK;
}
export fn if_ext_clear_locale_source_for(manifest: ?*const abi.ExtManifest) callconv(.c) c_int {
    const m = manifest orelse return abi.ERR_INVALID;
    for (&locale_sources) |*entry| {
        if (entry.dir != null and entry.manifest == m) localeEntryClear(entry);
    }
    return abi.OK;
}
export fn if_ext_locale_source_count() callconv(.c) usize {
    var count: usize = 0;
    for (&locale_sources) |*entry| {
        if (entry.dir != null) count += 1;
    }
    return count;
}
export fn if_ext_set_locale_source(ext_dir: ?[*:0]const u8, locale: ?[*:0]const u8) callconv(.c) c_int {
    const has_dir = ext_dir != null and ext_dir.?[0] != 0;
    const has_locale = locale != null and locale.?[0] != 0;
    if (has_dir and abi.sliceZ(ext_dir.?).len > 4096) return abi.ERR_INVALID;
    if (has_locale and abi.sliceZ(locale.?).len > 64) return abi.ERR_INVALID;
    var new_default_dir: ?[*:0]u8 = null;
    var new_default_locale: ?[*:0]u8 = null;
    if (has_dir) new_default_dir = abi.dupeZ(ext_dir.?) orelse return abi.ERR_OOM;
    if (has_locale) {
        new_default_locale = abi.dupeZ(locale.?) orelse {
            c.free(new_default_dir);
            return abi.ERR_OOM;
        };
    }
    var entry_copies: [256]?[*:0]u8 = @splat(null);
    var entry_copy_failed = false;
    for (&locale_sources, 0..) |*entry, ei| {
        const entry_dir = entry.dir orelse continue;
        const applies = !has_dir or ciEqSlice(abi.sliceZ(entry_dir), abi.sliceZ(ext_dir.?));
        if (!applies or !has_locale) continue;
        entry_copies[ei] = abi.dupeZ(locale.?) orelse {
            entry_copy_failed = true;
            break;
        };
    }
    if (entry_copy_failed) {
        for (&entry_copies) |copy| c.free(copy);
        c.free(new_default_dir);
        c.free(new_default_locale);
        return abi.ERR_OOM;
    }
    if (!has_dir and has_locale) {
        c.free(locale_default_locale);
        locale_default_locale = new_default_locale;
        for (&locale_sources, 0..) |*entry, ei| {
            if (entry.dir == null) continue;
            c.free(entry.locale);
            entry.locale = entry_copies[ei];
            entry_copies[ei] = null;
        }
        return abi.OK;
    }
    c.free(locale_default_dir);
    c.free(locale_default_locale);
    locale_default_dir = new_default_dir;
    locale_default_locale = new_default_locale;
    if (has_dir) {
        for (&locale_sources, 0..) |*entry, ei| {
            const entry_dir = entry.dir orelse continue;
            if (!ciEqSlice(abi.sliceZ(entry_dir), abi.sliceZ(ext_dir.?))) continue;
            c.free(entry.locale);
            entry.locale = entry_copies[ei];
            entry_copies[ei] = null;
        }
    }
    for (&entry_copies) |copy| c.free(copy);
    return abi.OK;
}
fn snapshotLocaleSource(ctx: *ExtJsContext) void {
    var dir: ?[*:0]const u8 = locale_default_dir;
    var locale: ?[*:0]const u8 = locale_default_locale;
    if (findLocaleSource(ctx.manifest)) |entry| {
        if (entry.dir) |entry_dir| dir = entry_dir;
        if (entry.locale) |entry_locale| locale = entry_locale;
    }
    if (dir) |d| ctx.locale_dir = abi.dupeZ(d);
    if (locale) |loc| ctx.locale = abi.dupeZ(loc);
}
fn openLocales(ctx: *ExtJsContext) ?*anyopaque {
    const dir = ctx.locale_dir orelse return null;
    var default_locale: [*:0]const u8 = "en";
    if (ctx.manifest) |m| {
        if (m.default_locale) |d| {
            if (d[0] != 0) default_locale = d;
        }
    }
    const want: [*:0]const u8 = ctx.locale orelse default_locale;
    return if_ext_locales_open(dir, want, default_locale);
}
fn nativeMessages(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = args;
    _ = argc;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const set = openLocales(ctx) orelse {
        out_ptr.* = if_js_make_string(rt, "{}");
        return abi.OK;
    };
    defer if_ext_locales_close(set);
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_ext_locales_all_json(set, &buf) != abi.OK) {
        out_ptr.* = if_js_make_string(rt, "{}");
        return abi.OK;
    }
    const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "{}";
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}
fn nativeGetMessage(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const set = openLocales(ctx) orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    defer if_ext_locales_close(set);
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_ext_locales_get_message(set, jsArgString(args, argc, 0), jsArgString(args, argc, 1), &buf) != abi.OK) {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    }
    const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "";
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}
fn parseInt64Z(text: [*:0]const u8) i64 {
    var value: i64 = 0;
    var sign: i64 = 1;
    var i: usize = 0;
    if (text[0] == '-') {
        sign = -1;
        i = 1;
    }
    var any = false;
    while (text[i] >= '0' and text[i] <= '9') : (i += 1) {
        any = true;
        const digit: i64 = text[i] - '0';
        if (value > @divTrunc(9223372036854775807 - digit, 10)) {
            value = 9223372036854775807;
        } else {
            value = value * 10 + digit;
        }
    }
    if (!any) return -2;
    return sign * value;
}
fn parseIntZ(text: [*:0]const u8) c_int {
    const value = parseInt64Z(text);
    if (value > 2147483647) return 2147483647;
    if (value < -2147483647) return -2147483647;
    return @intCast(value);
}
fn nativeCapture(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    _ = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    const tab_id = parseIntZ(jsArgString(args, argc, 0));
    var format = jsArgString(args, argc, 1);
    if (format[0] == 0) format = "png";
    if (!ciEqZ(format, "png") and !ciEqZ(format, "jpeg") and !ciEqZ(format, "jpg")) {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    }
    var quality = parseIntZ(jsArgString(args, argc, 2));
    if (quality < 0) quality = 0;
    if (quality > 100) quality = 100;
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    const rc = if_ext_capture_visible_tab(tab_id, format, quality, &buf);
    if (rc != abi.OK or buf.len == 0) {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    }
    const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "";
    out_ptr.* = if_js_make_string(rt, text);
    return abi.OK;
}
fn nativeLocale(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = args;
    _ = argc;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    if (openLocales(ctx)) |set| {
        defer if_ext_locales_close(set);
        if (if_ext_locales_locale(set)) |loc| {
            if (loc[0] != 0) {
                out_ptr.* = if_js_make_string(rt, loc);
                return abi.OK;
            }
        }
    }
    if (ctx.locale) |loc| {
        out_ptr.* = if_js_make_string(rt, loc);
        return abi.OK;
    }
    if (ctx.manifest) |m| {
        if (m.default_locale) |d| {
            if (d[0] != 0) {
                out_ptr.* = if_js_make_string(rt, d);
                return abi.OK;
            }
        }
    }
    out_ptr.* = if_js_make_string(rt, "en");
    return abi.OK;
}
fn nativePendingMessage(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    _ = args;
    _ = argc;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    out_ptr.* = if_js_make_string(rt, ctx.pending_message orelse "null");
    return abi.OK;
}

fn hostConsoleLine(line: ?[*:0]const u8, ud: ?*anyopaque) callconv(.c) void {
    const raw = ud orelse return;
    const line_ptr = line orelse return;
    const host: *abi.ExtHost = @ptrCast(@alignCast(raw));
    extConsoleTrim(host);
    _ = if_buf_append(&host.console, @ptrCast(line_ptr), @min(c.strlen(line_ptr), 65536));
    if (host.console.len == 0) {
        _ = if_buf_append_char(&host.console, '\n');
    } else if (host.console.data) |data| {
        if (data[host.console.len - 1] != '\n') {
            _ = if_buf_append_char(&host.console, '\n');
        }
    }
}

const ext_prelude_text: [*:0]const u8 =
"function __if_promise(value){if(typeof Promise!==\"undefined\"){return Promise.resolve(value);}return{then:function(f,r){var n=value;try{if(f){n=f(value);}}catch(e){if(r){n=r(e);}}return __if_promise(n);}};}\nfunction __if_cb(args,value){for(var i=0;i<args.length;i++){if(typeof args[i]===\"function\"){args[i](value);break;}}return __if_promise(value);}\nfunction __if_event(){var listeners=[];var ev={addListener:function(fn){if(typeof fn!==\"function\"){throw new TypeError(\"Invalid listener\");}if(listeners.indexOf(fn)>=0){return;}if(listeners.length>=1000){throw new Error(\"Too many listeners\");}listeners.push(fn);},removeListener:function(fn){for(var i=0;i<listeners.length;i++){if(listeners[i]===fn){listeners.splice(i,1);break;}}},hasListener:function(fn){return listeners.indexOf(fn)>=0;},hasListeners:function(){return listeners.length>0;},_fire:function(){var snapshot=listeners.slice();var out;for(var i=0;i<snapshot.length;i++){try{var r=snapshot[i].apply(null,arguments);if(r!==undefined){out=r;}}catch(e){}}return out;},_listeners:listeners};return ev;}\nfunction __if_clone(v){if(v===undefined){return undefined;}return JSON.parse(JSON.stringify(v));}\nvar __if_state={tabs:null,windows:null,nextTab:100,nextWindow:10,cookies:[],bookmarks:null,nextBookmark:10,history:[],downloads:[],nextDownload:1,notifications:{},alarms:{},menus:{},commands:[],dnrDynamic:[],dnrSession:[],dnrMatched:[],contentScripts:[],css:[],readingList:[],groups:{},nextGroup:1,sessions:[],actionState:{},permissions:nul" ++
    "l,authTokens:{},messages:{},offscreen:null,sidePanel:{},omniboxDefault:\"\",identityAccounts:[]};\nfunction __if_manifest(){try{return JSON.parse(__if_ext_manifest());}catch(e){return{};}}\nfunction __if_tabs_seed(){if(__if_state.tabs===null){try{__if_state.tabs=JSON.parse(__if_ext_tabs());}catch(e){__if_state.tabs=[];}for(var i=0;i<__if_state.tabs.length;i++){var t=__if_state.tabs[i];if(t.id>=__if_state.nextTab){__if_state.nextTab=t.id+1;}if(t.windowId===undefined){t.windowId=1;}if(t.index===undefined){t.index=i;}if(t.pinned===undefined){t.pinned=false;}if(t.status===undefined){t.status=\"complete\";}}if(__if_state.windows===null){__if_state.windows=[{id:1,focused:true,state:\"normal\",type:\"normal\",incognito:false,top:0,left:0,width:1280,height:800}];}}return __if_state.tabs;}\nfunction __if_find_tab(id){var tabs=__if_tabs_seed();for(var i=0;i<tabs.length;i++){if(tabs[i].id===id){return tabs[i];}}return null;}\nfunction __if_storage_area(name,nativeBacked){var data={};var area={get:function(key,cb){var all=nativeBacked?JSON.parse(__if_ext_storage_all()):__if_clone(data);var result={};var i;var k;if(key===null||key===undefined){result=all;}else if(typeof key===\"string\"){if(all[key]!==undefined){result[key]=all[key];}}else if(Array.isArray(key)){for(i=0;i<key.length;i++){k=key[i];if(all[k]!==undefined){result[k]=all[k];}}}else{var keys=Object.keys(key);for(i=0;i<keys.length;i++){k=keys[i];result[k]=all[k]!==undefined?all[k]:key[k];}}return __if_cb(arguments,result);},set:function(obj,c" ++
    "b){var changes={};var keys=Object.keys(obj||{});for(var i=0;i<keys.length;i++){var k=keys[i];var old=nativeBacked?JSON.parse(__if_ext_storage_all())[k]:data[k];changes[k]={oldValue:old,newValue:obj[k]};if(nativeBacked){__if_ext_storage_set(k,JSON.stringify(obj[k]===undefined?null:obj[k]));}else{data[k]=__if_clone(obj[k]);}}__if_api.storage.onChanged._fire(changes,name);return __if_cb(arguments,undefined);},remove:function(key,cb){var keys=Array.isArray(key)?key:[key];var changes={};for(var i=0;i<keys.length;i++){var old=nativeBacked?JSON.parse(__if_ext_storage_all())[keys[i]]:data[keys[i]];changes[keys[i]]={oldValue:old};if(nativeBacked){__if_ext_storage_remove(keys[i]);}else{delete data[keys[i]];}}__if_api.storage.onChanged._fire(changes,name);return __if_cb(arguments,undefined);},clear:function(cb){var all=nativeBacked?JSON.parse(__if_ext_storage_all()):data;var keys=Object.keys(all);for(var i=0;i<keys.length;i++){if(nativeBacked){__if_ext_storage_remove(keys[i]);}}data={};__if_api.storage.onChanged._fire({},name);return __if_cb(arguments,undefined);},getBytesInUse:function(key,cb){var all=nativeBacked?JSON.parse(__if_ext_storage_all()):data;var size=JSON.stringify(all).length;return __if_cb(arguments,size);},getKeys:function(cb){var all=nativeBacked?JSON.parse(__if_ext_storage_all()):data;return __if_cb(arguments,Object.keys(all));},setAccessLevel:function(opts,cb){return __if_cb(arguments,undefined);}};area.QUOTA_BYTES=nativeBacked?10485760:102400;return area;}\nfunction _" ++
    "_if_action_api(){var st=__if_state.actionState;function field(name){return{set:function(v,cb){st[name]=v;return __if_cb(arguments,undefined);}};}return{setBadgeText:function(o,cb){st.badgeText=o&&o.text;return __if_cb(arguments,undefined);},getBadgeText:function(o,cb){return __if_cb(arguments,st.badgeText||\"\");},setBadgeBackgroundColor:function(o,cb){st.badgeColor=o&&o.color;return __if_cb(arguments,undefined);},getBadgeBackgroundColor:function(o,cb){return __if_cb(arguments,st.badgeColor||[0,0,0,0]);},setTitle:function(o,cb){st.title=o&&o.title;return __if_cb(arguments,undefined);},getTitle:function(o,cb){return __if_cb(arguments,st.title||\"\");},setIcon:function(o,cb){st.icon=o&&(o.path||o.imageData);return __if_cb(arguments,undefined);},setPopup:function(o,cb){st.popup=o&&o.popup;return __if_cb(arguments,undefined);},getPopup:function(o,cb){return __if_cb(arguments,st.popup||\"\");},enable:function(id,cb){st.enabled=true;return __if_cb(arguments,undefined);},disable:function(id,cb){st.enabled=false;return __if_cb(arguments,undefined);},isEnabled:function(o,cb){return __if_cb(arguments,st.enabled!==false);},openPopup:function(o,cb){return __if_cb(arguments,undefined);},onClicked:__if_event()};}\nvar __if_on_message_listeners=[];\nvar __if_api={\nruntime:{id:__if_ext_id(),lastError:undefined,getManifest:function(){return __if_manifest();},getURL:function(path){return \"illca-extension://\"+__if_ext_id()+\"/\"+String(path||\"\").replace(/^\\//,\"\");},sendMessage:function(){var cb=null;var " ++
    "msg=arguments[0];for(var i=0;i<arguments.length;i++){if(typeof arguments[i]===\"function\"){cb=arguments[i];}}if(typeof arguments[0]===\"string\"&&arguments.length>1&&typeof arguments[1]!==\"function\"){msg=arguments[1];}var response=JSON.parse(__if_ext_send(JSON.stringify(msg===undefined?null:msg)));if(cb){cb(response);}return __if_promise(response);},onMessage:__if_event(),onInstalled:__if_event(),onStartup:__if_event(),onSuspend:__if_event(),onConnect:__if_event(),onMessageExternal:__if_event(),connect:function(opts){var name=(opts&&opts.name)||\"\";var local={name:name,onMessage:__if_event(),onDisconnect:__if_event(),sender:{id:__if_ext_id()}};var remote={name:name,onMessage:__if_event(),onDisconnect:__if_event(),sender:{id:__if_ext_id()}};local.postMessage=function(m){remote.onMessage._fire(__if_clone(m),remote);};remote.postMessage=function(m){local.onMessage._fire(__if_clone(m),local);};local.disconnect=function(){remote.onDisconnect._fire(remote);};remote.disconnect=function(){local.onDisconnect._fire(local);};__if_api.runtime.onConnect._fire(remote);return local;},getPlatformInfo:function(cb){var info={os:\"illca\",arch:\"unknown\",nacl_arch:\"unknown\"};return __if_cb(arguments,info);},getContexts:function(filter,cb){return __if_cb(arguments,[{contextType:\"BACKGROUND\",documentUrl:__if_api.runtime.getURL(\"background.html\"),frameId:0,tabId:-1,windowId:-1}]);},openOptionsPage:function(cb){return __if_cb(arguments,undefined);},reload:function(){},setUninstallURL:function(url,cb){__if" ++
    "_state.uninstallURL=url;return __if_cb(arguments,undefined);},requestUpdateCheck:function(cb){return __if_cb(arguments,{status:\"no_update\"});}},\nstorage:{local:__if_storage_area(\"local\",true),sync:__if_storage_area(\"sync\",false),session:__if_storage_area(\"session\",false),managed:__if_storage_area(\"managed\",false),onChanged:__if_event()},\ntabs:{query:function(q,cb){var tabs=__if_tabs_seed();var result=[];q=q||{};for(var i=0;i<tabs.length;i++){var t=tabs[i];if(q.active!==undefined&&t.active!==q.active){continue;}if(q.pinned!==undefined&&t.pinned!==q.pinned){continue;}if(q.windowId!==undefined&&t.windowId!==q.windowId){continue;}if(q.currentWindow&&t.windowId!==1){continue;}if(q.url&&String(t.url||\"\").indexOf(String(q.url).replace(/\\*/g,\"\"))<0){continue;}if(q.title&&String(t.title||\"\").indexOf(String(q.title).replace(/\\*/g,\"\"))<0){continue;}if(q.status&&t.status!==q.status){continue;}result.push(__if_clone(t));}return __if_cb(arguments,result);},get:function(id,cb){var t=__if_find_tab(id);return __if_cb(arguments,t?__if_clone(t):undefined);},getCurrent:function(cb){var tabs=__if_tabs_seed();for(var i=0;i<tabs.length;i++){if(tabs[i].active){return __if_cb(arguments,__if_clone(tabs[i]));}}return __if_cb(arguments,undefined);},create:function(props,cb){var tabs=__if_tabs_seed();props=props||{};if(tabs.length>=10000){return __if_fail(arguments,\"tabs quota exceeded\");}var tab={id:__if_state.nextTab++,url:props.url||\"about:blank\",title:\"\",active:props.active!==false,pinned:!!props.pinned,windowId:props.windowId||1,index:tabs.length,status:\"loading\",groupId:" ++
    "-1};if(tab.active){for(var i=0;i<tabs.length;i++){if(tabs[i].windowId===tab.windowId){tabs[i].active=false;}}}tabs.push(tab);__if_api.tabs.onCreated._fire(__if_clone(tab));return __if_cb(arguments,__if_clone(tab));},update:function(id,props,cb){if(typeof id===\"object\"){props=id;var cur=__if_tabs_seed();id=null;for(var i=0;i<cur.length;i++){if(cur[i].active){id=cur[i].id;}}}var t=__if_find_tab(id);if(t&&props){var keys=Object.keys(props);for(var j=0;j<keys.length;j++){t[keys[j]]=props[keys[j]];}if(props.active){var tabs=__if_tabs_seed();for(var k=0;k<tabs.length;k++){if(tabs[k].id!==id&&tabs[k].windowId===t.windowId){tabs[k].active=false;}}__if_api.tabs.onActivated._fire({tabId:id,windowId:t.windowId});}__if_api.tabs.onUpdated._fire(id,props,__if_clone(t));}return __if_cb(arguments,t?__if_clone(t):undefined);},remove:function(ids,cb){var list=Array.isArray(ids)?ids:[ids];var tabs=__if_tabs_seed();for(var i=0;i<list.length;i++){for(var j=0;j<tabs.length;j++){if(tabs[j].id===list[i]){__if_state.sessions.unshift({lastModified:Date.now(),tab:__if_clone(tabs[j])});if(__if_state.sessions.length>25){__if_state.sessions.length=25;}tabs.splice(j,1);__if_api.tabs.onRemoved._fire(list[i],{windowId:1,isWindowClosing:false});break;}}}return __if_cb(arguments,undefined);},reload:function(id,props,cb){var t=__if_find_tab(typeof id===\"number\"?id:undefined);if(t){t.status=\"loading\";__if_api.tabs.onUpdated._fire(t.id,{status:\"loading\"},__if_clone(t));t.status=\"complete\";}return __if_cb(arguments,undefined);},duplicate:function(id,cb){var t=__if_find_tab(id);" ++
    "if(!t){return __if_cb(arguments,undefined);}return __if_api.tabs.create({url:t.url,active:false,pinned:t.pinned,windowId:t.windowId},cb);},move:function(ids,props,cb){var list=Array.isArray(ids)?ids:[ids];var result=[];for(var i=0;i<list.length;i++){var t=__if_find_tab(list[i]);if(t){if(props&&props.windowId!==undefined){t.windowId=props.windowId;}if(props&&props.index!==undefined){t.index=props.index+i;}result.push(__if_clone(t));__if_api.tabs.onMoved._fire(t.id,{windowId:t.windowId,fromIndex:0,toIndex:t.index});}}return __if_cb(arguments,Array.isArray(ids)?result:result[0]);},highlight:function(info,cb){return __if_cb(arguments,{id:(info&&info.windowId)||1});},sendMessage:function(id,msg,opts,cb){var response=JSON.parse(__if_ext_send(JSON.stringify(msg===undefined?null:msg)));return __if_cb(arguments,response);},executeScript:function(id,details,cb){if(typeof id===\"object\"){details=id;}var result=[undefined];if(details&&details.code){try{result=[eval(details.code)];}catch(e){result=[undefined];}}return __if_cb(arguments,result);},insertCSS:function(id,details,cb){var code=String(details&&details.code||\"\");if(__if_state.css.length>=1024||code.length>1048576){return __if_fail(arguments,\"insertCSS quota exceeded\");}__if_state.css.push(code);return __if_cb(arguments,undefined);},removeCSS:function(id,details,cb){var code=details&&details.code;__if_state.css=code?__if_state.css.filter(function(x){return x!==code;}):[];return __if_cb(arguments,undefined);},captureVisibleTab:function(win,opts,cb){var o=opts;var winId=null;if(typeof win===\"number\"){winId=win;}else if(win&&typeof win===\"object\"){o=win;}var fmt=(o&&o.format)||\"png\";if(fmt!==\"png\"&&fmt!==\"jpeg\"){__if_api.runtime.lastError={message:\"captureVisibleTab f" ++
    "ailed: unsupported format \"+fmt};var fn0=null;for(var a=0;a<arguments.length;a++){if(typeof arguments[a]===\"function\"){fn0=arguments[a];}}if(fn0){fn0(undefined);}return __if_promise(undefined);}var quality=(o&&typeof o.quality===\"number\")?Math.max(0,Math.min(100,Math.round(o.quality))):0;var tabs=__if_tabs_seed();var tabId=-1;for(var i=0;i<tabs.length;i++){if(tabs[i].active&&(winId===null||tabs[i].windowId===winId)){tabId=tabs[i].id;break;}}if(winId!==null&&tabId<0){__if_api.runtime.lastError={message:\"captureVisibleTab failed: no visible tab in window \"+winId};var fn1=null;for(var b=0;b<arguments.length;b++){if(typeof arguments[b]===\"function\"){fn1=arguments[b];}}if(fn1){fn1(undefined);}return __if_promise(undefined);}var data=\"\";try{data=__if_ext_capture(String(tabId),String(fmt),String(quality));}catch(e){data=\"\";}if(!data){__if_api.runtime.lastError={message:\"captureVisibleTab failed: no captured frame for the visible tab\"};var fn=null;for(var j=0;j<arguments.length;j++){if(typeof arguments[j]===\"function\"){fn=arguments[j];}}if(fn){fn(undefined);}return __if_promise(undefined);}__if_api.runtime.lastError=undefined;return __if_cb(arguments,data);},detectLanguage:function(id,cb){__if_ext_warn(\"chrome.tabs.detectLanguage\");return __if_fail(arguments,\"chrome.tabs.detectLanguage is not supported in this browser\");},group:function(opts,cb){if(!(opts&&opts.groupId)&&Object.keys(__if_state.groups).length>=1000){return __if_fail(arguments,\"tabGroups quota exceeded\");}var gid=(opts&&opts.groupId)||__if_state.nextGroup++;__if_state.groups[gid]={id:gid,title:\"\",color:\"grey\",collapsed:false,windowId:1};var ids=(opts&&opts.tabIds)||[];if(!Array.isArray(ids)){ids=[ids];}for(var i=0;i<ids.length;i++){var t=__if_f" ++
    "ind_tab(ids[i]);if(t){t.groupId=gid;}}return __if_cb(arguments,gid);},ungroup:function(ids,cb){var list=Array.isArray(ids)?ids:[ids];for(var i=0;i<list.length;i++){var t=__if_find_tab(list[i]);if(t){t.groupId=-1;}}return __if_cb(arguments,undefined);},onCreated:__if_event(),onUpdated:__if_event(),onRemoved:__if_event(),onActivated:__if_event(),onMoved:__if_event(),onAttached:__if_event(),onDetached:__if_event(),onHighlighted:__if_event(),onReplaced:__if_event(),onZoomChange:__if_event()},\nwindows:{getAll:function(opts,cb){__if_tabs_seed();var wins=__if_clone(__if_state.windows);if(opts&&opts.populate){for(var i=0;i<wins.length;i++){wins[i].tabs=[];var tabs=__if_tabs_seed();for(var j=0;j<tabs.length;j++){if(tabs[j].windowId===wins[i].id){wins[i].tabs.push(__if_clone(tabs[j]));}}}}return __if_cb(arguments,wins);},get:function(id,opts,cb){__if_tabs_seed();for(var i=0;i<__if_state.windows.length;i++){if(__if_state.windows[i].id===id){return __if_cb(arguments,__if_clone(__if_state.windows[i]));}}return __if_cb(arguments,undefined);},getCurrent:function(opts,cb){return __if_api.windows.get(1,opts,cb);},getLastFocused:function(opts,cb){return __if_api.windows.get(1,opts,cb);},create:function(props,cb){__if_tabs_seed();props=props||{};var urlCount=props.url?(Array.isArray(props.url)?props.url.length:1):1;if(__if_state.windows.length>=1000||urlCount>1000||__if_tabs_seed().length+urlCount>10000){return __if_fail(arguments,\"windows quota exceeded\");}var win={id:__if_state.nextWindow++,focused:props.focused!==false,state:props.state||\"normal\",type:props.type||\"normal\",incognito:!!props.incognito,top:props.top||0,left:props.left||0,width:props.width||1280,height:props.height||800};__if_state.windows." ++
    "push(win);var urls=props.url?(Array.isArray(props.url)?props.url:[props.url]):[\"about:blank\"];for(var i=0;i<urls.length;i++){__if_api.tabs.create({url:urls[i],windowId:win.id,active:i===0});}__if_api.windows.onCreated._fire(__if_clone(win));return __if_cb(arguments,__if_clone(win));},update:function(id,props,cb){__if_tabs_seed();for(var i=0;i<__if_state.windows.length;i++){var w=__if_state.windows[i];if(w.id===id){var keys=Object.keys(props||{});for(var j=0;j<keys.length;j++){w[keys[j]]=props[keys[j]];}__if_api.windows.onFocusChanged._fire(id);return __if_cb(arguments,__if_clone(w));}}return __if_cb(arguments,undefined);},remove:function(id,cb){__if_tabs_seed();for(var i=0;i<__if_state.windows.length;i++){if(__if_state.windows[i].id===id){__if_state.windows.splice(i,1);break;}}var tabs=__if_tabs_seed();for(var j=tabs.length-1;j>=0;j--){if(tabs[j].windowId===id){tabs.splice(j,1);}}__if_api.windows.onRemoved._fire(id);return __if_cb(arguments,undefined);},onCreated:__if_event(),onRemoved:__if_event(),onFocusChanged:__if_event(),onBoundsChanged:__if_event()},\ni18n:{getMessage:function(name,subs){if(name===\"@@ui_locale\"){return __if_api.i18n.getUILanguage();}if(name===\"@@bidi_dir\"){return \"ltr\";}if(name===\"@@bidi_reversed_dir\"){return \"rtl\";}if(name===\"@@bidi_start_edge\"){return \"left\";}if(name===\"@@bidi_end_edge\"){return \"right\";}try{var list0=Array.isArray(subs)?subs:(subs!==undefined?[subs]:[]);var nativeMsg=__if_ext_get_message(String(name),JSON.stringify(list0.map(function(v" ++
    "){return String(v);})));if(nativeMsg){return nativeMsg;}}catch(e){}if(!__if_state.messagesLoaded){__if_state.messagesLoaded=true;try{__if_state.messages=JSON.parse(__if_ext_messages());}catch(e2){}}var entry=__if_state.messages[name];if(!entry){return \"\";}var msg=typeof entry===\"string\"?entry:entry.message||\"\";var list=Array.isArray(subs)?subs:(subs!==undefined?[subs]:[]);msg=msg.split(\"$$\").join(\"\\u0001\");for(var i=0;i<list.length;i++){msg=msg.split(\"$\"+(i+1)).join(String(list[i]));}return msg.split(\"\\u0001\").join(\"$\");},getUILanguage:function(){try{var loc=__if_ext_locale();if(loc){return String(loc).replace(/_/g,\"-\");}}catch(e){}return (__if_manifest().default_locale||\"en\").replace(/_/g,\"-\");},getAcceptLanguages:function(cb){return __if_cb(arguments,[__if_api.i18n.getUILanguage(),\"en\"]);},detectLanguage:function(text,cb){var lang=/[\\u3040-\\u30ff]/.test(text)?\"ja\":/[\\u4e00-\\u9fff]/.test(text)?\"zh\":/[\\u0400-\\u04ff]/.test(text)?\"ru\":\"en\";return __if_cb(arguments,{isReliable:false,languages:[{language:lang,percentage:100}]});} },\naction:__if_action_api(),browserAction:__if_action_api(),pageAction:__if_action_api(),sidebarAction:__if_action_api(),\ncookies:{get:function(details,cb){for(var i=0;i<__if_state.cookies.length;i++){var ck=__if_state.cookies[i];if(ck.name===details.name){return __if_cb(arguments,__if_clone(ck));}}return __if_cb(arguments,null);},getAll:function(details,cb){var result=[];details=details||{};for(var i=0;i<__if_state.cookies.length;i++){var ck=__if_state.c" ++
    "ookies[i];if(details.name&&ck.name!==details.name){continue;}if(details.domain&&ck.domain!==details.domain){continue;}result.push(__if_clone(ck));}return __if_cb(arguments,result);},set:function(details,cb){var ck={name:details.name,value:details.value||\"\",domain:details.domain||\"\",path:details.path||\"/\",secure:!!details.secure,httpOnly:!!details.httpOnly,sameSite:details.sameSite||\"unspecified\",session:!details.expirationDate,expirationDate:details.expirationDate,hostOnly:!details.domain,storeId:\"0\"};var replaced=false;for(var i=0;i<__if_state.cookies.length;i++){if(__if_state.cookies[i].name===ck.name&&__if_state.cookies[i].domain===ck.domain&&__if_state.cookies[i].path===ck.path){__if_state.cookies[i]=ck;replaced=true;}}if(!replaced){if(__if_state.cookies.length>=10000){return __if_fail(arguments,\"cookies quota exceeded\");}__if_state.cookies.push(ck);}__if_api.cookies.onChanged._fire({removed:false,cookie:__if_clone(ck),cause:\"explicit\"});return __if_cb(arguments,__if_clone(ck));},remove:function(details,cb){for(var i=0;i<__if_state.cookies.length;i++){if(__if_state.cookies[i].name===details.name){var ck=__if_state.cookies[i];__if_state.cookies.splice(i,1);__if_api.cookies.onChanged._fire({removed:true,cookie:ck,cause:\"explicit\"});break;}}return __if_cb(arguments,details);},getAllCookieStores:function(cb){return __if_cb(arguments,[{id:\"0\",tabIds:[]}]);},onChanged:__if_event()},\nbookmarks:{_tree:function(){if(__if_state.bookmarks===null){__if_state.bookmarks=[{id:\"0\",title:\"\",children:[{id:\"1\",parentId:\"0\",title:\"Bookmarks Bar\",children:[]},{id:\"2\",parentId:\"0\",t" ++
    "itle:\"Other Bookmarks\",children:[]}]}];}return __if_state.bookmarks;},_find:function(id,nodes){nodes=nodes||__if_api.bookmarks._tree();for(var i=0;i<nodes.length;i++){if(nodes[i].id===String(id)){return nodes[i];}if(nodes[i].children){var found=__if_api.bookmarks._find(id,nodes[i].children);if(found){return found;}}}return null;},getTree:function(cb){return __if_cb(arguments,__if_clone(__if_api.bookmarks._tree()));},get:function(ids,cb){var list=Array.isArray(ids)?ids:[ids];var result=[];for(var i=0;i<list.length;i++){var node=__if_api.bookmarks._find(list[i]);if(node){result.push(__if_clone(node));}}return __if_cb(arguments,result);},getChildren:function(id,cb){var node=__if_api.bookmarks._find(id);return __if_cb(arguments,node&&node.children?__if_clone(node.children):[]);},getSubTree:function(id,cb){var node=__if_api.bookmarks._find(id);return __if_cb(arguments,node?[__if_clone(node)]:[]);},create:function(props,cb){if(!props||__if_state.nextBookmark>=100010){return __if_fail(arguments,\"bookmarks quota exceeded\");}var parent=__if_api.bookmarks._find(props.parentId||\"1\")||__if_api.bookmarks._tree()[0].children[0];var node={id:String(__if_state.nextBookmark++),parentId:parent.id,title:props.title||\"\",url:props.url,dateAdded:Date.now()};if(!props.url){node.children=[];}if(!parent.children){parent.children=[];}var idx=props.index!==undefined?props.index:parent.children.length;parent.children.splice(idx,0,node);__if_api.bookmarks.onCreated._fire(node.id,__if_clone(node));return __if_cb(arguments,__if_clone(node));},update:function(id,changes,cb){var node=__if_api.bookmarks._fi" ++
    "nd(id);if(node){if(changes.title!==undefined){node.title=changes.title;}if(changes.url!==undefined){node.url=changes.url;}__if_api.bookmarks.onChanged._fire(node.id,changes);}return __if_cb(arguments,node?__if_clone(node):undefined);},remove:function(id,cb){function walk(nodes){for(var i=0;i<nodes.length;i++){if(nodes[i].id===String(id)){nodes.splice(i,1);return true;}if(nodes[i].children&&walk(nodes[i].children)){return true;}}return false;}walk(__if_api.bookmarks._tree());__if_api.bookmarks.onRemoved._fire(String(id),{});return __if_cb(arguments,undefined);},removeTree:function(id,cb){return __if_api.bookmarks.remove(id,cb);},move:function(id,dest,cb){var node=__if_api.bookmarks._find(id);if(node){__if_api.bookmarks.remove(id);var parent=__if_api.bookmarks._find(dest.parentId||\"1\");if(parent){if(!parent.children){parent.children=[];}node.parentId=parent.id;parent.children.splice(dest.index!==undefined?dest.index:parent.children.length,0,node);}}return __if_cb(arguments,node?__if_clone(node):undefined);},search:function(query,cb){var text=typeof query===\"string\"?query:(query&&query.query)||\"\";var result=[];function walk(nodes){for(var i=0;i<nodes.length;i++){if(String(nodes[i].title||\"\").indexOf(text)>=0||String(nodes[i].url||\"\").indexOf(text)>=0){result.push(__if_clone(nodes[i]));}if(nodes[i].children){walk(nodes[i].children);}}}walk(__if_api.bookmarks._tree());return __if_cb(arguments,result);},onCreated:__if_event(),onRemoved:__if_event(),onChanged:__if_event(),onMoved:__" ++
    "if_event()},\nhistory:{addUrl:function(details,cb){if(__if_state.history.length>=10000){__if_state.history.length=9999;}__if_state.history.unshift({id:String(__if_state.history.length+1),url:details.url,title:details.title||\"\",lastVisitTime:Date.now(),visitCount:1,typedCount:1});__if_api.history.onVisited._fire(__if_clone(__if_state.history[0]));return __if_cb(arguments,undefined);},search:function(query,cb){query=query||{};var result=[];for(var i=0;i<__if_state.history.length;i++){var h=__if_state.history[i];if(query.text&&String(h.url+\" \"+h.title).indexOf(query.text)<0){continue;}if(query.startTime&&h.lastVisitTime<query.startTime){continue;}if(query.endTime&&h.lastVisitTime>query.endTime){continue;}result.push(__if_clone(h));if(query.maxResults&&result.length>=query.maxResults){break;}}return __if_cb(arguments,result);},getVisits:function(details,cb){var result=[];for(var i=0;i<__if_state.history.length;i++){if(__if_state.history[i].url===details.url){result.push({id:__if_state.history[i].id,visitId:String(i+1),visitTime:__if_state.history[i].lastVisitTime,transition:\"link\"});}}return __if_cb(arguments,result);},deleteUrl:function(details,cb){for(var i=__if_state.history.length-1;i>=0;i--){if(__if_state.history[i].url===details.url){__if_state.history.splice(i,1);}}return __if_cb(arguments,undefined);},deleteRange:function(range,cb){for(var i=__if_state.history.length-1;i>=0;i--){var t=__if_state.history[i].lastVisitTime;if(t>=range.startTime&&t<=range.endTime){__if_state.history.splice(i,1);}}return __if_cb(arguments,undefined);},deleteAll:" ++
    "function(cb){__if_state.history=[];return __if_cb(arguments,undefined);},onVisited:__if_event(),onVisitRemoved:__if_event()},\ndownloads:{download:function(opts,cb){if(__if_state.downloads.length>=10000){return __if_fail(arguments,\"downloads quota exceeded\");}var item={id:__if_state.nextDownload++,url:opts.url,filename:opts.filename||\"\",state:\"in_progress\",bytesReceived:0,totalBytes:-1,exists:true};__if_state.downloads.push(item);__if_api.downloads.onCreated._fire(__if_clone(item));return __if_cb(arguments,item.id);},search:function(query,cb){query=query||{};var result=[];for(var i=0;i<__if_state.downloads.length;i++){var d=__if_state.downloads[i];if(query.id!==undefined&&d.id!==query.id){continue;}if(query.state&&d.state!==query.state){continue;}result.push(__if_clone(d));}return __if_cb(arguments,result);},pause:function(id,cb){for(var i=0;i<__if_state.downloads.length;i++){if(__if_state.downloads[i].id===id){__if_state.downloads[i].paused=true;}}return __if_cb(arguments,undefined);},resume:function(id,cb){for(var i=0;i<__if_state.downloads.length;i++){if(__if_state.downloads[i].id===id){__if_state.downloads[i].paused=false;}}return __if_cb(arguments,undefined);},cancel:function(id,cb){for(var i=0;i<__if_state.downloads.length;i++){if(__if_state.downloads[i].id===id){__if_state.downloads[i].state=\"interrupted\";__if_api.downloads.onChanged._fire({id:id,state:{current:\"interrupted\"}});}}return __if_cb(arguments,undefined);},erase:function(query,cb){var erased=[];for(var i=__if_state.downloads.length-1;i>=0;i--){if(!query||query.id===undefined||__if_state.downloads[i].id" ++
    "===query.id){erased.push(__if_state.downloads[i].id);__if_state.downloads.splice(i,1);}}return __if_cb(arguments,erased);},removeFile:function(id,cb){return __if_cb(arguments,undefined);},open:function(id){},show:function(id){},showDefaultFolder:function(){},onCreated:__if_event(),onChanged:__if_event(),onDeterminingFilename:__if_event()},\nnotifications:{create:function(id,opts,cb){if(typeof id===\"object\"){opts=id;id=\"\";}if(!id){id=\"notif-\"+Date.now()+\"-\"+Math.floor(Math.random()*100000);}__if_state.notifications[id]=opts||{};return __if_cb(arguments,id);},update:function(id,opts,cb){var existed=!!__if_state.notifications[id];__if_state.notifications[id]=opts||{};return __if_cb(arguments,existed);},clear:function(id,cb){var existed=!!__if_state.notifications[id];delete __if_state.notifications[id];__if_api.notifications.onClosed._fire(id,true);return __if_cb(arguments,existed);},getAll:function(cb){return __if_cb(arguments,__if_clone(__if_state.notifications));},getPermissionLevel:function(cb){return __if_cb(arguments,\"granted\");},onClicked:__if_event(),onClosed:__if_event(),onButtonClicked:__if_event(),onPermissionLevelChanged:__if_event()},\nalarms:{create:function(name,info){if(typeof name===\"object\"){info=name;name=\"\";}info=info||{};var when=info.when||(Date.now()+((info.delayInMinutes||0)*60000));var alarm={name:name||\"\",scheduledTime:when,periodInMinutes:info.periodInMinutes};__if_state.alarms[alarm.name]=alarm;if(typeof setTimeout!==\"undefined\"){var delay=Math.max(0,whe" ++
    "n-Date.now());setTimeout(function(){__if_api.alarms.onAlarm._fire(__if_clone(alarm));if(alarm.periodInMinutes){__if_api.alarms.create(alarm.name,{delayInMinutes:alarm.periodInMinutes,periodInMinutes:alarm.periodInMinutes});}else{delete __if_state.alarms[alarm.name];}},delay);}return __if_promise(undefined);},get:function(name,cb){return __if_cb(arguments,__if_clone(__if_state.alarms[name||\"\"]));},getAll:function(cb){var result=[];var keys=Object.keys(__if_state.alarms);for(var i=0;i<keys.length;i++){result.push(__if_clone(__if_state.alarms[keys[i]]));}return __if_cb(arguments,result);},clear:function(name,cb){var existed=!!__if_state.alarms[name||\"\"];delete __if_state.alarms[name||\"\"];return __if_cb(arguments,existed);},clearAll:function(cb){__if_state.alarms={};return __if_cb(arguments,true);},onAlarm:__if_event()},\ncontextMenus:{create:function(props,cb){props=props||{};var id=props.id||(\"menu-\"+Object.keys(__if_state.menus).length);if(__if_state.menus[id]!==undefined||Object.keys(__if_state.menus).length>=1000){__if_api.runtime.lastError={message:\"contextMenus quota exceeded or duplicate id\"};if(cb){cb();}return undefined;}__if_state.menus[id]=props;if(cb){cb();}return id;},update:function(id,props,cb){if(__if_state.menus[id]){var keys=Object.keys(props||{});for(var i=0;i<keys.length;i++){__if_state.menus[id][keys[i]]=props[keys[i]];}}return __if_cb(arguments,undefined);},remove:function(id,cb){delete __if_state.menus[id];return __if_cb(arguments,undefined);},removeAll:function(cb){__if_state.menus={};return __if_cb(arguments,undefined);},onClicked:__if_event()},\nwebRequest:{onBeforeRequest:__if_event(),onBeforeSendHeaders:__if_event(),onSendHeaders:__if_event(),onHeadersReceived" ++
    ":__if_event(),onAuthRequired:__if_event(),onResponseStarted:__if_event(),onBeforeRedirect:__if_event(),onCompleted:__if_event(),onErrorOccurred:__if_event(),handlerBehaviorChanged:function(cb){return __if_cb(arguments,undefined);}},\ndeclarativeNetRequest:{updateDynamicRules:function(opts,cb){opts=opts||{};var remove=opts.removeRuleIds||[];var add=opts.addRules||[];if(!Array.isArray(remove)||!Array.isArray(add)){return __if_fail(arguments,\"Invalid rule update\");}var next=__if_state.dnrDynamic.filter(function(r){return remove.indexOf(r.id)<0;});if(next.length+add.length>30000){return __if_fail(arguments,\"declarativeNetRequest quota exceeded\");}var seen={};for(var j=0;j<next.length;j++){seen[next[j].id]=1;}for(var i=0;i<add.length;i++){var id=add[i]&&add[i].id;if(typeof id!==\"number\"||id<1||Math.floor(id)!==id||seen[id]){return __if_fail(arguments,\"Invalid or duplicate rule id\");}seen[id]=1;next.push(add[i]);}__if_state.dnrDynamic=next;return __if_cb(arguments,undefined);},getDynamicRules:function(cb){return __if_cb(arguments,__if_clone(__if_state.dnrDynamic));},updateSessionRules:function(opts,cb){opts=opts||{};var remove=opts.removeRuleIds||[];var add=opts.addRules||[];if(!Array.isArray(remove)||!Array.isArray(add)){return __if_fail(arguments,\"Invalid rule update\");}var next=__if_state.dnrSession.filter(function(r){return remove.indexOf(r.id)<0;});if(next.length+add.length>5000){return __if_fail(arguments,\"declarativeNetRequest quota exceeded\");}var seen={};for(var j=0;j<next.length;j++){seen[next[j].id]=1;}for(var i=0;i<add.length;i++){var id=add[i]&&add[i].id;if(typeof id!==\"number\"||id<1||Math.floor(id)!==id||seen[id]){return __if_fail(arguments,\"Invalid or duplicate rule id\");}seen[id]=1;next.push(add[i]);}__if_state.dnrSession=next;return __if_cb(arguments,undefined);},getSessionRules:function(cb){return __if_cb(arguments,__if_clone(__if_state.dnrSession));},getEnabledRulesets:function(cb){return __if_cb(arguments,[\"ruleset_1\"]);},updateEnabledRulesets:function(opts,cb){return __if_cb(arguments,undefined);},getMatchedRules:function(filter,cb){return __if_cb(arguments,{rulesMatchedInfo:__if_clone(__if_state.dnrMatched)});},isRegexSupported:function(opts,cb){var ok=true;var re=String((opts&&opts.regex)||\"\");if(/\\(\\?[=!]|\\(\\?<[=!]|\\(\\?>|\\(\\?P=/.test(re)){ok=false;}else{try{new RegExp(re);}catc" ++
    "h(e){ok=false;}}return __if_cb(arguments,ok?{isSupported:true}:{isSupported:false,reason:\"syntaxError\"});},setExtensionActionOptions:function(opts,cb){return __if_cb(arguments,undefined);},onRuleMatchedDebug:__if_event()},\nscripting:{executeScript:function(injection,cb){var results=[];try{if(injection.func){var args=injection.args||[];results.push({frameId:0,result:injection.func.apply(null,args)});}else if(injection.files){results.push({frameId:0,result:undefined});}}catch(e){results.push({frameId:0,result:undefined});}return __if_cb(arguments,results);},insertCSS:function(injection,cb){var code=String(injection&&injection.css||\"\");if(__if_state.css.length>=1024||code.length>1048576){return __if_fail(arguments,\"insertCSS quota exceeded\");}__if_state.css.push(code);return __if_cb(arguments,undefined);},removeCSS:function(injection,cb){var code=injection&&injection.css;__if_state.css=code?__if_state.css.filter(function(x){return x!==code;}):[];return __if_cb(arguments,undefined);},registerContentScripts:function(scripts,cb){if(!Array.isArray(scripts)||__if_state.contentScripts.length+scripts.length>1024){return __if_fail(arguments,\"registerContentScripts quota exceeded\");}for(var i=0;i<scripts.length;i++){__if_state.contentScripts.push(scripts[i]);}return __if_cb(arguments,undefined);},unregisterContentScripts:function(filter,cb){if(filter&&filter.ids){__if_state.contentScripts=__if_state.contentScripts.filter(function(s){return filter.ids.indexOf(s.id)<0;});}else{__if_state.contentScripts=[];}return __if_cb(arguments,undefined);},getRegisteredContentScripts:function(filter,cb){return __if_cb(arguments,__if_clone(__if_state.contentScripts));},updateContentScripts:function(scripts,cb){for(var i=0;i<scripts.length;i++){for(var j=0;j<__if_state.contentScripts.length;j++){if(__if_state.contentScripts[j].id===scripts[i].id){__if_state.contentScripts[j]=scripts[i];}}}return __i" ++
    "f_cb(arguments,undefined);}},\npermissions:{_granted:function(){if(__if_state.permissions===null){var m=__if_manifest();__if_state.permissions={permissions:(m.permissions||[]).slice(),origins:(m.host_permissions||[]).slice()};}return __if_state.permissions;},contains:function(perms,cb){var granted=__if_api.permissions._granted();var ok=true;var list=(perms&&perms.permissions)||[];for(var i=0;i<list.length;i++){if(granted.permissions.indexOf(list[i])<0){ok=false;}}var origins=(perms&&perms.origins)||[];for(var j=0;j<origins.length;j++){if(granted.origins.indexOf(origins[j])<0){ok=false;}}return __if_cb(arguments,ok);},request:function(perms,cb){var granted=__if_api.permissions._granted();var list=(perms&&perms.permissions)||[];for(var i=0;i<list.length;i++){if(granted.permissions.indexOf(list[i])<0){granted.permissions.push(list[i]);}}var origins=(perms&&perms.origins)||[];for(var j=0;j<origins.length;j++){if(granted.origins.indexOf(origins[j])<0){granted.origins.push(origins[j]);}}__if_api.permissions.onAdded._fire(perms);return __if_cb(arguments,true);},remove:function(perms,cb){var granted=__if_api.permissions._granted();var list=(perms&&perms.permissions)||[];granted.permissions=granted.permissions.filter(function(p){return list.indexOf(p)<0;});__if_api.permissions.onRemoved._fire(perms);return __if_cb(arguments,true);},getAll:function(cb){return __if_cb(arguments,__if_clone(__if_api.permissions._granted()));},onAdded:__if_event(),onRemoved:__if_event()},\ncommands:{getAll:f" ++
    "unction(cb){var m=__if_manifest();var result=[];if(m.commands){var names=Object.keys(m.commands);for(var i=0;i<names.length;i++){result.push({name:names[i],description:m.commands[names[i]].description||\"\",shortcut:(m.commands[names[i]].suggested_key&&m.commands[names[i]].suggested_key.default)||\"\"});}}return __if_cb(arguments,result);},onCommand:__if_event()},\nextension:{getURL:function(path){return __if_api.runtime.getURL(path);},getBackgroundPage:function(cb){return __if_cb(arguments,null);},isAllowedIncognitoAccess:function(cb){return __if_cb(arguments,false);},isAllowedFileSchemeAccess:function(cb){return __if_cb(arguments,false);},setUpdateUrlData:function(data,cb){return __if_cb(arguments,undefined);}},\nomnibox:{setDefaultSuggestion:function(suggestion){__if_state.omniboxDefault=suggestion&&suggestion.description||\"\";},onInputStarted:__if_event(),onInputChanged:__if_event(),onInputEntered:__if_event(),onInputCancelled:__if_event()},\ndevtools:{panels:{create:function(title,icon,page,cb){var panel={onShown:__if_event(),onHidden:__if_event()};return __if_cb(arguments,panel);},elements:{createSidebarPane:function(title,cb){return __if_cb(arguments,{setObject:function(){},setExpression:function(){},setPage:function(){}});},onSelectionChanged:__if_event()}},inspectedWindow:{tabId:1,eval:function(expr,opts,cb){var result;var error;try{result=eval(expr);}catch(e){error={isError:true,description:String(e)};}if(typeof opts===\"function\"){cb=opts;}if(cb){cb(result,error);}return __" ++
    "if_promise(result);},reload:function(opts){},getResources:function(cb){return __if_cb(arguments,[]);},onResourceAdded:__if_event(),onResourceContentCommitted:__if_event()},network:{getHAR:function(cb){return __if_cb(arguments,{entries:[]});},onRequestFinished:__if_event(),onNavigated:__if_event()}},\nsidePanel:{open:function(opts,cb){__if_state.sidePanel.open=true;return __if_cb(arguments,undefined);},setOptions:function(opts,cb){__if_state.sidePanel.options=opts;return __if_cb(arguments,undefined);},getOptions:function(opts,cb){return __if_cb(arguments,__if_state.sidePanel.options||{enabled:true});},setPanelBehavior:function(behavior,cb){__if_state.sidePanel.behavior=behavior;return __if_cb(arguments,undefined);},getPanelBehavior:function(cb){return __if_cb(arguments,__if_state.sidePanel.behavior||{openPanelOnActionClick:false});}},\nidentity:{getAuthToken:function(opts,cb){var key=(opts&&opts.account&&opts.account.id)||\"default\";var token=__if_state.authTokens[key];if(!token){__if_api.runtime.lastError={message:\"OAuth2 not granted or revoked.\"};if(cb){cb(undefined);}return __if_promise(undefined);}__if_api.runtime.lastError=undefined;return __if_cb(arguments,token);},removeCachedAuthToken:function(opts,cb){var keys=Object.keys(__if_state.authTokens);for(var i=0;i<keys.length;i++){if(__if_state.authTokens[keys[i]]===(opts&&opts.token)){delete __if_state.authTokens[keys[i]];}}return __if_cb(arguments,undefined);},clearAllCachedAuthTokens:function(cb){__if_state.authTokens={};re" ++
    "turn __if_cb(arguments,undefined);},launchWebAuthFlow:function(opts,cb){__if_api.runtime.lastError={message:\"Web auth flow requires host interaction.\"};if(cb){cb(undefined);}return __if_promise(undefined);},getRedirectURL:function(path){return \"https://\"+__if_ext_id()+\".chromiumapp.org/\"+(path||\"\");},getProfileUserInfo:function(opts,cb){return __if_cb(arguments,{email:\"\",id:\"\"});},getAccounts:function(cb){return __if_cb(arguments,__if_clone(__if_state.identityAccounts));}},\nmanagement:{getAll:function(cb){return __if_cb(arguments,[__if_api.management._self()]);},get:function(id,cb){return __if_cb(arguments,__if_api.management._self());},getSelf:function(cb){return __if_cb(arguments,__if_api.management._self());},_self:function(){var m=__if_manifest();return{id:__if_ext_id(),name:m.name||\"\",version:m.version||\"\",description:m.description||\"\",enabled:true,type:\"extension\",installType:\"other\",permissions:m.permissions||[],hostPermissions:m.host_permissions||[]};},setEnabled:function(id,enabled,cb){return __if_cb(arguments,undefined);},uninstall:function(id,opts,cb){return __if_cb(arguments,undefined);},uninstallSelf:function(opts,cb){return __if_cb(arguments,undefined);},onInstalled:__if_event(),onUninstalled:__if_event(),onEnabled:__if_event(),onDisabled:__if_event()},\nsessions:{getRecentlyClosed:function(filter,cb){return __if_cb(arguments,__if_clone(__if_state.sessions));},getDevices:function(filter,cb){return __if_cb(arguments,[]);},restore:function(sessionId,cb){var e" ++
    "ntry=__if_state.sessions[0];if(entry&&entry.tab){return __if_api.tabs.create({url:entry.tab.url},function(tab){if(cb){cb({tab:tab});}});}return __if_cb(arguments,{});},MAX_SESSION_RESULTS:25,onChanged:__if_event()},\ntopSites:{get:function(cb){var result=[];for(var i=0;i<__if_state.history.length&&result.length<20;i++){result.push({url:__if_state.history[i].url,title:__if_state.history[i].title});}return __if_cb(arguments,result);}},\nreadingList:{addEntry:function(entry,cb){for(var i=0;i<__if_state.readingList.length;i++){if(__if_state.readingList[i].url===(entry&&entry.url)){return __if_fail(arguments,\"Duplicate URL\");}}if(__if_state.readingList.length>=10000){return __if_fail(arguments,\"readingList quota exceeded\");}__if_state.readingList.unshift({url:entry.url,title:entry.title||\"\",hasBeenRead:!!entry.hasBeenRead,creationTime:Date.now(),lastUpdateTime:Date.now()});__if_api.readingList.onEntryAdded._fire(__if_clone(__if_state.readingList[0]));return __if_cb(arguments,undefined);},query:function(info,cb){info=info||{};var result=[];for(var i=0;i<__if_state.readingList.length;i++){var e=__if_state.readingList[i];if(info.url&&e.url!==info.url){continue;}if(info.title&&e.title!==info.title){continue;}if(info.hasBeenRead!==undefined&&e.hasBeenRead!==info.hasBeenRead){continue;}result.push(__if_clone(e));}return __if_cb(arguments,result);},updateEntry:function(entry,cb){for(var i=0;i<__if_state.readingList.length;i++){if(__if_state.readingList[i].url===entry.url){if(entry.title!==undefined){__if_state.readingList[i].title=entry.title;}if(entry.hasBeenRead!==undefined){__if_state.readingList[i].hasBeenRead=entry.hasBeenRead;}__if_state.readingList[i].lastUpdateTime=Date.now();}}return __if_cb(arguments,undefined);},removeEntr" ++
    "y:function(entry,cb){for(var i=__if_state.readingList.length-1;i>=0;i--){if(__if_state.readingList[i].url===entry.url){__if_state.readingList.splice(i,1);}}return __if_cb(arguments,undefined);},onEntryAdded:__if_event(),onEntryRemoved:__if_event(),onEntryUpdated:__if_event()},\ntabGroups:{query:function(info,cb){var result=[];var keys=Object.keys(__if_state.groups);for(var i=0;i<keys.length;i++){result.push(__if_clone(__if_state.groups[keys[i]]));}return __if_cb(arguments,result);},get:function(id,cb){return __if_cb(arguments,__if_clone(__if_state.groups[id]));},update:function(id,props,cb){var g=__if_state.groups[id];if(g){var keys=Object.keys(props||{});for(var i=0;i<keys.length;i++){g[keys[i]]=props[keys[i]];}__if_api.tabGroups.onUpdated._fire(__if_clone(g));}return __if_cb(arguments,g?__if_clone(g):undefined);},move:function(id,props,cb){var g=__if_state.groups[id];if(g&&props&&props.windowId!==undefined){g.windowId=props.windowId;}return __if_cb(arguments,g?__if_clone(g):undefined);},onCreated:__if_event(),onUpdated:__if_event(),onMoved:__if_event(),onRemoved:__if_event()},\noffscreen:{createDocument:function(opts,cb){__if_state.offscreen=opts;return __if_cb(arguments,undefined);},closeDocument:function(cb){__if_state.offscreen=null;return __if_cb(arguments,undefined);},hasDocument:function(cb){return __if_cb(arguments,!!__if_state.offscreen);}},\nsearch:{query:function(opts,cb){__if_api.tabs.create({url:\"https://www.google.com/search?q=\"+encodeURIComponent(opts.text||\"\")})" ++
    ";return __if_cb(arguments,undefined);}},\ntts:{speak:function(text,opts,cb){return __if_cb(arguments,undefined);},stop:function(){},getVoices:function(cb){return __if_cb(arguments,[]);},isSpeaking:function(cb){return __if_cb(arguments,false);}},\nproxy:{settings:{get:function(opts,cb){return __if_cb(arguments,{value:{mode:\"system\"},levelOfControl:\"controllable_by_this_extension\"});},set:function(opts,cb){__if_state.proxy=opts.value;return __if_cb(arguments,undefined);},clear:function(opts,cb){__if_state.proxy=null;return __if_cb(arguments,undefined);},onChange:__if_event()}},\nprivacy:{network:{},services:{},websites:{}},\nsystem:{cpu:{getInfo:function(cb){return __if_cb(arguments,{numOfProcessors:1,archName:\"unknown\",modelName:\"unknown\",features:[]});}},memory:{getInfo:function(cb){return __if_cb(arguments,{capacity:0,availableCapacity:0});}},storage:{getInfo:function(cb){return __if_cb(arguments,[]);},onAttached:__if_event(),onDetached:__if_event()},display:{getInfo:function(cb){return __if_cb(arguments,[{id:\"0\",name:\"Display\",isPrimary:true,isEnabled:true,bounds:{left:0,top:0,width:1280,height:800},workArea:{left:0,top:0,width:1280,height:800}}]);}}}\n};\n__if_api.menus=__if_api.contextMenus;\n__if_api.runtime.onMessage.addListener=function(fn){__if_on_message_listeners.push(fn);__if_api.runtime.onMessage._listeners.push(fn);__if_ext_on_message(fn);};\nvar chrome=__if_api;\nvar browser=__if_api;\nvar __if_wrap_cache=(typeof WeakMap!==\"undefined\")?new WeakMap():null;\nfunction __if_wr" ++
    "ap_api(api,path){if(typeof Proxy===\"undefined\"||!api||typeof api!==\"object\"){return api;}if(__if_wrap_cache&&__if_wrap_cache.has(api)){return __if_wrap_cache.get(api);}var wrapped;try{wrapped=new Proxy(api,{get:function(t,prop){if(prop in t){var v=t[prop];if(v&&typeof v===\"object\"&&!Array.isArray(v)&&!v._listeners&&path.split(\".\").length<4){return __if_wrap_api(v,path+\".\"+String(prop));}return v;}if(typeof prop===\"string\"&&prop!==\"then\"&&prop!==\"toJSON\"&&prop!==\"inspect\"){__if_ext_warn(path+\".\"+prop);}return undefined;}});}catch(e){return api;}if(__if_wrap_cache){__if_wrap_cache.set(api,wrapped);}return wrapped;}\nchrome=__if_wrap_api(__if_api,\"chrome\");browser=__if_wrap_api(__if_api,\"browser\");\n__if_api.downloads.open=function(){__if_ext_warn(\"chrome.downloads.open\");};\n__if_api.downloads.show=function(){__if_ext_warn(\"chrome.downloads.show\");};\n__if_api.downloads.showDefaultFolder=function(){__if_ext_warn(\"chrome.downloads.showDefaultFolder\");};\n__if_api.runtime.reload=function(){__if_ext_warn(\"chrome.runtime.reload\");};\nfunction __if_is_host_pattern(v){return v===\"<all_urls>\"||/^[a-z*][a-z0-9+.-]*:\\/\\//i.test(String(v));}\nfunction __if_match_pattern(pattern,url){pattern=String(pattern);url=String(url);if(pattern===\"<all_urls>\"){return /^(https?|file|ftp|wss?):\\/\\//i.test(url);}var pm=/^([^:]+):\\/\\/([^\\/]*)(\\/.*)$/.exec(pattern);var um=/^([^:]+):\\/\\/([^\\/:]*)(?::[0-9]+)?(\\/.*)?$/.exec(url);if(!pm||!um){return pattern===url;}if(pm[1]!==\"*\"&&pm[1].toLowerCase()!==um[1].toLower" ++
    "Case()){return false;}if(pm[1]===\"*\"&&!/^https?$/i.test(um[1])){return false;}var ph=pm[2].toLowerCase();var uh=(um[2]||\"\").toLowerCase();if(ph===\"*\"){}else if(ph.indexOf(\"*.\")===0){var suf=ph.slice(2);if(uh!==suf&&uh.slice(-(suf.length+1))!==\".\"+suf){return false;}}else if(ph!==uh){return false;}var path=(um[3]||\"/\");var re=new RegExp(\"^\"+pm[3].split(\"*\").map(function(x){return x.replace(/[.*+?^${}()|[\\]\\\\]/g,\"\\\\$&\");}).join(\".*\")+\"$\");return re.test(path);}\nvar __if_restore_api_for_permissions=null;\nvar __if_channels={};\nvar __if_channel_next=1;\nfunction __if_fail(args,message){\n  var cb=null;\n  for(var i=0;i<args.length;i++){if(typeof args[i]===\"function\"){cb=args[i];break;}}\n  __if_api.runtime.lastError={message:message};\n  if(cb){try{cb(undefined);}finally{__if_api.runtime.lastError=undefined;}return __if_promise(undefined);}\n  __if_api.runtime.lastError=undefined;\n  if(typeof Promise!==\"undefined\"){var p=Promise.reject(new Error(message));if(p&&p.catch){p.catch(function(){});}return p;}\n  return __if_promise(undefined);\n}\nvar __if_bridge_pending = (typeof Object.create === \"function\") ? Object.create(null) : {};\nvar __if_bridge_timer = null;\nfunction __if_mono_now() {\n  if (typeof performance !== \"undefined\" && performance && typeof performance.now === \"function\") return performance.now();\n  return Date.now();\n}\nfunction __if_is_plain_object(v) {\n  return !!v && typeof v === \"object\" && !Array.isArray(v);\n}\nfunction __if_has(obj, key) {\n  return !!obj && Object.prototype.hasOwnProperty.call(obj, key);\n}\nfunction __if_set_own(obj, key, value) {\n  if (key === \"__proto__\" && typeof Object.defineProperty === \"function\") {\n    Object.defineProperty(obj, key, { value: value, writable: true, enumerable: true, configurable: true });\n  } else {\n    obj[key] = value;\n  }\n}\nfunction __if_deferred() {\n  var resolveFn = null;\n  var rejectFn = null;\n  var promise;\n  if (typeof Promise !== \"undefined\") {\n    promise = new Promise(function (resolve, reject) { resolveFn = resolve; rejectFn = reject; });\n    if (promise && promise.catch) promise.catch(function () {});\n  } else {\n    var state = 0;\n    var value;\n    var queue = [];\n    promise = { then: function (onOk, onErr) {\n      var next = __if_deferred();\n      function run() {\n        try {\n          if (state === 2 && !onErr) { next.reject(value); return; }\n          var r = state === 1 ? (onOk ? onOk(value) : value) : onErr(value);\n          if (r && typeof r.then === \"function\") r.then(next.resolve, next.reject);\n          else next.resolve(r);\n        } catch (e) { next.reject(e); }\n      }\n      if (state === 0) queue.push(run); else run();\n      return next.promise;\n    } };\n    resolveFn = function (v) { if (state !== 0) return; state = 1; value = v; queue.forEach(function (f) { f(); }); queue = []; };\n    rejectFn = function (e) { if (state !== 0) return; state = 2; value = e; queue.forEach(function (f) { f(); }); queue = []; };\n  }\n  return { promise: promise, resolve: function (v) { if (resolveFn) resolveFn(v); }, reject: function (e) { if (rejectFn) rejectFn(e); } };\n}\nfunction __if_bridge_arm_timer() {\n  if (__if_bridge_timer !== null || typeof setTimeout === \"undefined\") return;\n  var ids = Object.keys(__if_bridge_pending);\n  if (ids.length === 0) return;\n  var now = __if_mono_now();\n  var earliest = null;\n  ids.forEach(function (id) {\n    var entry = __if_bridge_pending[id];\n    if (entry && (earliest === null || entry.at < earliest)) earliest = entry.at;\n  });\n  if (earliest === null) return;\n  var delay = Math.max(0, earliest + 300001 - now);\n  __if_bridge_timer = setTimeout(function () {\n    __if_bridge_timer = null;\n    __if_bridge_sweep();\n    __if_bridge_arm_timer();\n  }, delay);\n}\nvar __if_bridge_sweeping = false;\nfunction __if_bridge_sweep() {\n  if (__if_bridge_sweeping) return;\n  __if_bridge_sweeping = true;\n  try {\n    var now = __if_mono_now();\n    Object.keys(__if_bridge_pending).forEach(function (id) {\n      var entry = __if_bridge_pending[id];\n" ++
    "      if (entry && now - entry.at > 300000) {\n        delete __if_bridge_pending[id];\n        try { entry.fn({ ok: false, error: \"Host bridge call timed out.\" }); } catch (e) {}\n      }\n    });\n  } finally {\n    __if_bridge_sweeping = false;\n  }\n}\nfunction __if_bridge_register(id, fn) {\n  __if_bridge_sweep();\n  if (!id || String(id).length > 256 || typeof fn !== \"function\") return false;\n  if (Object.keys(__if_bridge_pending).length >= 256) return false;\n  if (Object.prototype.hasOwnProperty.call(__if_bridge_pending, String(id))) return false;\n  __if_bridge_pending[String(id)] = { fn: fn, at: __if_mono_now() };\n" ++
    "  __if_bridge_arm_timer();\n  return true;\n}\nfunction __if_bridge_complete(id, env) {\n  if (!Object.prototype.hasOwnProperty.call(__if_bridge_pending, String(id))) return false;\n  var entry = __if_bridge_pending[String(id)];\n  delete __if_bridge_pending[String(id)];\n  if (__if_mono_now() - entry.at > 300000) {\n    try { entry.fn({ ok: false, error: \"Host bridge call timed out.\" }); } catch (e) {}\n    return false;\n  }\n  try { entry.fn(env || { ok: false, error: \"Host bridge call failed.\" }); } catch (e) {\n    __if_ext_warn(\"chrome host bridge completion callback threw\");\n  }\n  return true;\n}\nfunction __if_bridge_pending_count() {\n  __if_bridge_sweep();\n  return Object.keys(__if_bridge_pending).length;\n}\nfunction __if_unsupported(name){\n  return function(){__if_ext_warn(name);return __if_fail(arguments,name+\" is not supported in this browser\");};\n}\nfunction __if_pattern_contains(granted,requested){\n  granted=String(granted);requested=String(requested);\n" ++
    "  if(granted===\"<all_urls>\"){return requested===\"<all_urls>\"||/^(\\*|https?|file|ftp|wss?):\\/\\//i.test(requested);}\n  if(requested===\"<all_urls>\"){return false;}\n  var gm=/^([^:]+):\\/\\/([^\\/]*)(\\/.*)$/.ex" ++
    "ec(granted);\n  var rm=/^([^:]+):\\/\\/([^\\/]*)(\\/.*)$/.exec(requested);\n  if(!gm||!rm){return false;}\n  if(gm[1]===\"*\"){if(!/^https?$/i.test(rm[1])){return false;}}\n  else if(gm[1].toLowerCase()!==rm[1].toLowerCase()){return false;}\n  var gh=gm[2].toLowerCase(),rh=rm[2].toLowerCase();\n  if(gm[1].toLowerCase()===\"file\"){\n    if(gh!==\"\"&&gh!==\"*\"&&gh!==rh){return false;}\n  }else if(gh===\"*\"){\n  }else if(gh.indexOf(\"*.\")===0){\n    var suf=gh.slice(2);\n    var rd=rh.indexOf(\"*.\")===0?rh.slice(2):rh;\n    if(rh===\"*\"){return false;}\n    if(rd!==suf&&rd.slice(-(suf.length+1))!==\".\"+suf){return false;}\n  }else if(gh!==rh){return false;}\n  var re=new RegExp(\"^\"+gm[3].split(\"*\").map(function(x){return x.replace(/[.*+?^${}()|[\\]\\\\]/g,\"\\\\$&\");}).join(\".*\")+\"$\");\n  return re.test(rm[3]);\n}\nfunction __if_is_gecko_or_safari(m){\n  return !!(m.browser_specific_settings&&(m.browser_specific_settings.gecko||m.browser_specific_settings.gecko_android||m.browser_specific_settings.safari));\n}\n__if_api.permissions._granted=function(){\n  if(__if_state.permissions===null){\n    var m=__if_manifest();\n    var perms=[];\n    var origins=[];\n    var list=m.permissions||[];\n    for(var i=0;i<list.length;i++){\n      if(__if_is_host_pattern(list[i])){\n        if(m.manifest_version<3&&origins.indexOf(list[i])<0){origins.push(list[i]);}\n      }else{perms.push(list[i]);}\n    }\n    var hosts=m.host_permissions||[];\n    if(!(m.manifest_version>=3&&__if_is_gecko_or_safari(m))){\n      for(var j=0;j<hosts.length;j++){i" ++
    "f(origins.indexOf(hosts[j])<0){origins.push(hosts[j]);}}\n    }\n    __if_state.permissions={permissions:perms,origins:origins};\n  }\n  return __if_state.permissions;\n};\n__if_api.permissions.contains=function(perms,cb){\n  var granted=__if_api.permissions._granted();\n  var ok=true;\n  var list=(perms&&perms.permissions)||[];\n  for(var i=0;i<list.length;i++){if(granted.permissions.indexOf(list[i])<0){ok=false;}}\n  var origins=(perms&&perms.origins)||[];\n  for(var j=0;j<origins.length;j++){\n    var hit=false;\n    for(var k=0;k<granted.origins.length;k++){if(__if_pattern_contains(granted.origins[k],origins[j])){hit=true;break;}}\n    if(!hit){ok=false;}\n  }\n  __if_api.runtime.lastError=undefined;\n  return __if_cb(arguments,ok);\n};\n__if_api.permissions.getAll=function(cb){\n  var g=__if_api.permissions._granted();\n  return __if_cb(arguments,{permissions:g.permissions.slice(),origins:g.origins.slice()});\n};\n__if_api.permissions.request=function(perms,cb){\n  var m=__if_manifest();\n  var list=(perms&&perms.permissions)||[];\n  var origins=(perms&&perms.origins)||[];\n  if(list.length===0&&origins.length===0){\n    __if_api.runtime.lastError={message:\"At least one permission or origin is required.\"};\n    return __if_cb(arguments,false);\n  }\n  var optP=(m.optional_permissions||[]).filter(function(p){return !__if_is_host_pattern(p);});\n  var optO=(m.optional_host_permissions||[]).slice();\n  if(m.manifest_version<3){\n    (m.optional_permissions||[]).forEach(function(p){if(__if_is_host_pattern(p))" ++
    "{optO.push(p);}});\n  }\n  if(m.manifest_version>=3&&__if_is_gecko_or_safari(m)){\n    (m.host_permissions||[]).forEach(function(p){if(optO.indexOf(p)<0){optO.push(p);}});\n  }\n  var granted=__if_api.permissions._granted();\n  for(var i=0;i<list.length;i++){\n    if(granted.permissions.indexOf(list[i])>=0){continue;}\n    if(optP.indexOf(list[i])<0){\n      __if_api.runtime.lastError={message:\"Only permissions specified in the manifest may be requested.\"};\n      return __if_cb(arguments,false);\n    }\n  }\n  for(var j=0;j<origins.length;j++){\n    var already=false,allowed=false;\n    for(var k=0;k<granted.origins.length;k++){if(__if_pattern_contains(granted.origins[k],origins[j])){already=true;}}\n    for(var q=0;q<optO.length;q++){if(__if_pattern_contains(optO[q],origins[j])){allowed=true;}}\n    if(!already&&!allowed){\n      __if_api.runtime.lastError={message:\"Only permissions specified in the manifest may be requested.\"};\n      return __if_cb(arguments,false);\n    }\n  }\n  __if_ext_warn(\"chrome.permissions.request (no user prompt available)\");\n  var added={permissions:[],origins:[]};\n  list.forEach(function(p){if(granted.permissions.indexOf(p)<0){granted.permissions.push(p);added.permissions.push(p);}});\n  origins.forEach(function(o){if(granted.origins.indexOf(o)<0){granted.origins.push(o);added.origins.push(o);}});\n  if(typeof __if_restore_api_for_permissions===\"function\"){__if_restore_api_for_permissions(granted.permissions);}\n  __if_api.runtime.lastError=undefined;\n  if(added.permis" ++
    "sions.length||added.origins.length){__if_api.permissions.onAdded._fire(added);}\n  return __if_cb(arguments,true);\n};\n__if_api.permissions.remove=function(perms,cb){\n  var m=__if_manifest();\n  var list=(perms&&perms.permissions)||[];\n  var origins=(perms&&perms.origins)||[];\n  var granted=__if_api.permissions._granted();\n  var required=(m.permissions||[]).filter(function(p){return !__if_is_host_pattern(p);});\n  for(var i=0;i<list.length;i++){\n    if(required.indexOf(list[i])>=0){\n      __if_api.runtime.lastError={message:\"You cannot remove required permissions.\"};\n      return __if_cb(arguments,false);\n    }\n    if(granted.permissions.indexOf(list[i])<0){\n      __if_api.runtime.lastError=undefined;\n      return __if_cb(arguments,false);\n    }\n  }\n  for(var j=0;j<origins.length;j++){\n    if(granted.origins.indexOf(origins[j])<0){\n      __if_api.runtime.lastError=undefined;\n      return __if_cb(arguments,false);\n    }\n  }\n  granted.permissions=granted.permissions.filter(function(p){return list.indexOf(p)<0;});\n  granted.origins=granted.origins.filter(function(o){return origins.indexOf(o)<0;});\n  __if_api.runtime.lastError=undefined;\n  if(list.length||origins.length){__if_api.permissions.onRemoved._fire({permissions:list,origins:origins});}\n  return __if_cb(arguments,true);\n};\n__if_api.runtime.onMessage.removeListener=function(fn){\n  var i=__if_on_message_listeners.indexOf(fn);\n  if(i>=0){__if_on_message_listeners.splice(i,1);}\n  var j=__if_api.runtime.onMessage._listeners.indexO" ++
    "f(fn);\n  if(j>=0){__if_api.runtime.onMessage._listeners.splice(j,1);}\n};\n__if_api.runtime.onMessage.hasListener=function(fn){\n  return __if_api.runtime.onMessage._listeners.indexOf(fn)>=0;\n};\n__if_api.runtime.getURL=function(path){\n  var parts=String(path||\"\").split(\"/\");\n  var out=[];\n  for(var i=0;i<parts.length;i++){\n    var seg=parts[i];\n    if(seg===\"\"||seg===\".\"){continue;}\n    if(seg===\"..\"){out.pop();continue;}\n    out.push(seg);\n  }\n  return \"illca-extension://\"+__if_ext_id()+\"/\"+out.join(\"/\");\n};\n__if_api.runtime.sendMessage=function(){\n  var cb=null,msg=null,extId=null;\n  for(var i=0;i<arguments.length;i++){\n    if(typeof arguments[i]===\"function\"){cb=arguments[i];}\n  }\n  if(typeof arguments[0]===\"string\"&&arguments.length>1&&typeof arguments[1]!==\"function\"){\n    extId=arguments[0];msg=arguments[1];\n  }else{msg=arguments[0];}\n  if(extId!==null&&extId!==__if_ext_id()){\n    __if_ext_warn(\"chrome.runtime.sendMessage (external extension)\");\n    return __if_fail(arguments,\"Could not establish connection. Receiving end does not exist.\");\n  }\n  var raw=__if_ext_send(JSON.stringify(msg===undefined?null:msg));\n  if(raw===\"\"||raw===undefined||raw===null){\n    return __if_fail(arguments,\"Could not establish connection. Receiving end does not exist.\");\n  }\n  var response;\n  try{response=JSON.parse(raw);}catch(e){response=null;}\n  __if_api.runtime.lastError=undefined;\n  if(cb){cb(response);return __if_promise(response);}\n  return __if_promise(response);\n};\n__if_state.ports=[];" ++
    "\nfunction __if_make_port(name){\n  var local={name:name,onMessage:__if_event(),onDisconnect:__if_event(),sender:{id:__if_ext_id(),url:__if_api.runtime.getURL(\"\")}};\n  var remote={name:name,onMessage:__if_event(),onDisconnect:__if_event(),sender:{id:__if_ext_id(),url:__if_api.runtime.getURL(\"\")}};\n  var closed=false;\n  function close(from){\n    if(closed){return;}\n    closed=true;\n    var other=(from===local)?remote:local;\n    __if_state.ports=__if_state.ports.filter(function(p){return p!==local&&p!==remote;});\n    other.onDisconnect._fire(other);\n  }\n  local.postMessage=function(m){\n    if(closed){throw new Error(\"Attempting to use a disconnected port object\");}\n    var text=JSON.stringify(m===undefined?null:m);\n    if(text.length>16*1024*1024){throw new Error(\"Message length exceeded maximum allowed length.\");}\n    remote.onMessage._fire(JSON.parse(text),remote);\n  };\n  remote.postMessage=function(m){\n    if(closed){throw new Error(\"Attempting to use a disconnected port object\");}\n    var text=JSON.stringify(m===undefined?null:m);\n    if(text.length>16*1024*1024){throw new Error(\"Message length exceeded maximum allowed length.\");}\n    local.onMessage._fire(JSON.parse(text),local);\n  };\n  local.disconnect=function(){close(local);};\n  remote.disconnect=function(){close(remote);};\n  __if_state.ports.push(local,remote);\n  return {local:local,remote:remote};\n}\n__if_api.runtime.connect=function(){\n  var opts=null,extId=null;\n  for(var i=0;i<arguments.length;i++){\n    if(typeof argu" ++
    "ments[i]===\"string\"){extId=arguments[i];}\n    else if(arguments[i]&&typeof arguments[i]===\"object\"){opts=arguments[i];}\n  }\n  if(extId!==null&&extId!==__if_ext_id()){\n    __if_ext_warn(\"chrome.runtime.connect (external extension)\");\n    throw new Error(\"Could not establish connection. Receiving end does not exist.\");\n  }\n  if(__if_state.ports.length>=512){throw new Error(\"Too many open ports.\");}\n  __if_ext_warn(\"chrome.runtime.connect (local loopback, no host routing)\");\n  var pair=__if_make_port((opts&&opts.name)||\"\");\n  __if_api.runtime.onConnect._fire(pair.remote);\n  return pair.local;\n};\n__if_api.runtime.openOptionsPage=__if_unsupported(\"chrome.runtime.openOptionsPage\");\n__if_api.runtime.requestUpdateCheck=__if_unsupported(\"chrome.runtime.requestUpdateCheck\");\n(function(){\n  var origSetUninstall=__if_api.runtime.setUninstallURL;\n  __if_api.runtime.setUninstallURL=function(url,cb){\n    __if_ext_warn(\"chrome.runtime.setUninstallURL (stored only)\");\n    return origSetUninstall.call(__if_api.runtime,url,cb);\n  };\n  var origPlatform=__if_api.runtime.getPlatformInfo;\n  __if_api.runtime.getPlatformInfo=function(cb){\n    __if_ext_warn(\"chrome.runtime.getPlatformInfo (host info unavailable)\");\n    return origPlatform.call(__if_api.runtime,cb);\n  };\n})();\n__if_state.storageData={sync:{},session:{}};\nfunction __if_storage_override(name){\n  var nativeBacked=(name===\"local\");\n  var readOnly=(name===\"managed\");\n  function all(){\n    if(nativeBacked){try{return JSON.parse(__if_ext_stor" ++
    "age_all());}catch(e){return{};}}\n    return __if_clone(__if_state.storageData[name]||{});\n  }\n  function quota(){\n    if(name===\"sync\"){return {total:102400,item:8192,items:512};}\n    return {total:10485760,item:10485760,items:100000};\n  }\n  function sizeOf(obj){return JSON.stringify(obj).length;}\n  var area={\n    get:function(key,cb){\n      var data=all();var result={};\n      if(key===null||key===undefined){result=data;}\n      else if(typeof key===\"string\"){if(__if_has(data,key)){__if_set_own(result,key,data[key]);}}\n      else if(Array.isArray(key)){key.forEach(function(k){if(typeof k!==\"string\"){return;}if(__if_has(data,k)){__if_set_own(result,k,data[k]);}});}\n      else if(typeof key===\"object\"){Object.keys(key).forEach(function(k){__if_set_own(result,k,__if_has(data,k)?data[k]:key[k]);});}\n      else{return __if_fail(arguments,\"Invalid argument: key must be a string, array, object or null\");}\n      __if_api.runtime.lastError=undefined;\n      return __if_cb(arguments,result);\n    },\n    set:function(obj,cb){\n      if(readOnly){return __if_fail(arguments,\"storage.managed is read-only\");}\n      if(!obj||typeof obj!==\"object\"||Array.isArray(obj)){return __if_fail(arguments,\"Invalid argument: items must be an object\");}\n      var before=all();\n      var next=__if_clone(before);\n      var keys=Object.keys(obj);\n      for(var i=0;i<keys.length;i++){\n        var v=obj[keys[i]];\n        if(v===undefined){delete next[keys[i]];}\n        else{\n          try{JSON.stringify(v);}catch(e){return __if_fail(arguments,\"Invalid argument: value is not JSON-serializable\");}\n          __if_set_own(next,keys[i],__if_clone(v));\n        }\n      }\n      var q=quota();\n      var perms=__if_api.permissions._granted().permissions;\n      if(perms.indexOf(\"unlimitedStorage\")<0){\n        if(Object.keys(next).length>q.items||sizeOf(next)>q.total){\n          return __if_fail(arguments,\"QUOTA_BYTES quota exceeded\");\n        }\n        for(var j=0;j<keys.length;j++){\n          if(next[keys[j]]!==undefined&&keys[j].length+JSON.stringify(next[keys[j]]).length>q.item){\n            return __if_fail(arguments,\"QUOTA_BYTES_PER_ITEM quota exceeded\");\n          }\n        }\n      }\n      var changes={};\n      keys.forEach(function(k){\n        var oldHas=__if_has(before,k),newHas=__if_has(next,k);\n        var oldV=before[k],newV=next[k];\n        if(oldHas!==newHas||JSON.stringify(oldV)!==JSON.stringify(newV)){\n          __if_set_own(changes,k,{});\n          if(oldHas){changes[k].oldValue=oldV;}\n          if(newHas){changes[k].newValue=newV;}\n        }\n      });\n      if(Object.keys(changes).length===0){\n        __if_api.runtime.lastError=undefined;\n        return __if_cb(arguments,undefined);\n      }\n      if(nativeBacked){\n        var done=[];\n        for(var d=0;d<keys.length;d++){\n          var k2=keys[d];\n          if(changes[k2]===undefined){continue;}\n          var rc=(next[k2]===undefined)?__if_ext_storage_remove(k2):__if_ext_storage_set(k2,JSON.stringify(next[k2]));\n          if(rc!==\"ok\"){\n            done.forEach(function(k3){\n              if(before[k3]===undefined){__if_ext_storage_remove(k3);}\n              else{__if_ext" ++
    "_storage_set(k3,JSON.stringify(before[k3]));}\n            });\n            return __if_fail(arguments,\"storage write failed\");\n          }\n          done.push(k2);\n        }\n      }else{\n        __if_state.storageData[name]=next;\n      }\n      __if_api.storage.onChanged._fire(changes,name);\n      __if_api.runtime.lastError=undefined;\n      return __if_cb(arguments,undefined);\n    },\n    remove:function(key,cb){\n      if(readOnly){return __if_fail(arguments,\"storage.managed is read-only\");}\n      var keys=Array.isArray(key)?key:[key];\n      var before=all();\n      var changes={};\n      keys.forEach(function(k){\n        if(typeof k===\"string\"&&__if_has(before,k)){__if_set_own(changes,k,{oldValue:before[k]});}\n      });\n      if(Object.keys(changes).length===0){\n        __if_api.runtime.lastError=undefined;\n        return __if_cb(arguments,undefined);\n      }\n      if(nativeBacked){\n        var done=[];\n        for(var i=0;i<keys.length;i++){\n          if(changes[keys[i]]===undefined){continue;}\n          if(__if_ext_storage_remove(keys[i])!==\"ok\"){\n            done.forEach(function(k){__if_ext_storage_set(k,JSON.stringify(before[k]));});\n            return __if_fail(arguments,\"storage write failed\");\n          }\n          done.push(keys[i]);\n        }\n      }else{\n        keys.forEach(function(k){delete __if_state.storageData[name][k];});\n      }\n      __if_api.storage.onChanged._fire(changes,name);\n      __if_api.runtime.lastError=undefined;\n      return __if_cb(arguments,undefined);\n    },\n    clear:functio" ++
    "n(cb){\n      if(readOnly){return __if_fail(arguments,\"storage.managed is read-only\");}\n      var before=all();\n      var keys=Object.keys(before);\n      if(keys.length===0){\n        __if_api.runtime.lastError=undefined;\n        return __if_cb(arguments,undefined);\n      }\n      return area.remove(keys,cb);\n    },\n    getBytesInUse:function(key,cb){\n      var data=all();var total=0;\n      var keys=(key===null||key===undefined)?Object.keys(data):(Array.isArray(key)?key:[key]);\n      keys.forEach(function(k){\n        if(data[k]!==undefined){total+=String(k).length+JSON.stringify(data[k]).length;}\n      });\n      return __if_cb(arguments,total);\n    },\n    getKeys:function(cb){return __if_cb(arguments,Object.keys(all()));},\n    setAccessLevel:function(opts,cb){\n      var level=opts&&opts.accessLevel;\n      if(level!==\"TRUSTED_CONTEXTS\"&&level!==\"TRUSTED_AND_UNTRUSTED_CONTEXTS\"){\n        return __if_fail(arguments,\"Invalid argument: accessLevel is invalid\");\n      }\n      __if_ext_warn(\"chrome.storage.\"+name+\".setAccessLevel (not enforced)\");\n      area._accessLevel=level;\n      return __if_cb(arguments,undefined);\n    }\n  };\n  area.QUOTA_BYTES=(name===\"sync\")?102400:10485760;\n  if(name===\"sync\"){area.QUOTA_BYTES_PER_ITEM=8192;area.MAX_ITEMS=512;area.MAX_WRITE_OPERATIONS_PER_HOUR=1800;area.MAX_WRITE_OPERATIONS_PER_MINUTE=120;}\n  return area;\n}\n__if_api.storage.local=__if_storage_override(\"local\");\n__if_api.storage.sync=__if_storage_override(\"sync\");\n__if_api.storage.session=__if_s" ++
    "torage_override(\"session\");\n__if_api.storage.managed=__if_storage_override(\"managed\");\n(function(){\n  function stripTab(t){\n    var perms=__if_api.permissions._granted().permissions;\n    var copy=__if_clone(t);\n    if(perms.indexOf(\"tabs\")<0){\n      delete copy.url;delete copy.title;delete copy.favIconUrl;\n    }\n    return copy;\n  }\n  __if_api.tabs.query=function(q,cb){\n    q=q||{};\n    var tabs=__if_tabs_seed();var result=[];\n    for(var i=0;i<tabs.length;i++){\n      var t=tabs[i];\n      if(q.active!==undefined&&t.active!==q.active){continue;}\n      if(q.pinned!==undefined&&t.pinned!==q.pinned){continue;}\n      if(q.audible!==undefined&&!!t.audible!==q.audible){continue;}\n      if(q.discarded!==undefined&&!!t.discarded!==q.discarded){continue;}\n      if(q.windowId!==undefined&&t.windowId!==q.windowId){continue;}\n      if(q.currentWindow&&t.windowId!==1){continue;}\n      if(q.status&&t.status!==q.status){continue;}\n      if(q.groupId!==undefined&&t.groupId!==q.groupId){continue;}\n      if(q.url){\n        var patterns=Array.isArray(q.url)?q.url:[q.url];\n        var hit=false;\n        for(var j=0;j<patterns.length;j++){if(__if_match_pattern(patterns[j],t.url||\"\")){hit=true;}}\n        if(!hit){continue;}\n      }\n      if(q.title){\n        var re=new RegExp(\"^\"+String(q.title).split(\"*\").map(function(x){return x.replace(/[.*+?^${}()|[\\]\\\\]/g,\"\\\\$&\");}).join(\".*\")+\"$\");\n        if(!re.test(t.title||\"\")){continue;}\n      }\n      result.push(stripTab(t));\n    }\n    __if_api.runtime." ++
    "lastError=undefined;\n    return __if_cb(arguments,result);\n  };\n  __if_api.tabs.get=function(id,cb){\n    var t=__if_find_tab(id);\n    if(!t){return __if_fail(arguments,\"No tab with id: \"+id);}\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,stripTab(t));\n  };\n  __if_api.tabs.sendMessage=function(id,msg,opts,cb){\n    var t=__if_find_tab(id);\n    if(!t){return __if_fail(arguments,\"No tab with id: \"+id);}\n    __if_ext_warn(\"chrome.tabs.sendMessage (tab routing requires host wiring)\");\n    var raw=__if_ext_send(JSON.stringify(msg===undefined?null:msg));\n    if(raw===\"\"||raw===undefined||raw===null){\n      return __if_fail(arguments,\"Could not establish connection. Receiving end does not exist.\");\n    }\n    var response;\n    try{response=JSON.parse(raw);}catch(e){response=null;}\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,response);\n  };\n  __if_api.tabs.connect=function(){\n    __if_ext_warn(\"chrome.tabs.connect\");\n    throw new Error(\"chrome.tabs.connect is not supported in this browser\");\n  };\n  [\"create\",\"update\",\"remove\",\"reload\",\"duplicate\",\"move\",\"highlight\",\"executeScript\",\"insertCSS\",\"removeCSS\",\"discard\",\"goBack\",\"goForward\",\"group\",\"ungroup\"].forEach(function(name){\n    __if_api.tabs[name]=__if_unsupported(\"chrome.tabs.\"+name);\n  });\n  [\"create\",\"update\",\"remove\"].forEach(function(name){\n    __if_api.windows[name]=__if_unsupported(\"chrome.windows.\"+name);\n  });\n  var origWinGet=__if_api.windows.get;\n  __if_api.windows.get=" ++
    "function(id,opts,cb){\n    __if_tabs_seed();\n    var found=false;\n    (__if_state.windows||[]).forEach(function(w){if(w.id===id){found=true;}});\n    if(!found){return __if_fail(arguments,\"No window with id: \"+id);}\n    return origWinGet.apply(__if_api.windows,arguments);\n  };\n})();\n[\"get\",\"getAll\",\"set\",\"remove\",\"getAllCookieStores\"].forEach(function(name){\n  __if_api.cookies[name]=__if_unsupported(\"chrome.cookies.\"+name);\n});\n(function(){\n  __if_state.alarmTimers={};\n  function cancelTimer(name){\n    var id=__if_state.alarmTimers[name];\n    if(id!==undefined&&typeof clearTimeout!==\"undefined\"){clearTimeout(id);}\n    delete __if_state.alarmTimers[name];\n  }\n  function schedule(alarm){\n    cancelTimer(alarm.name);\n    if(typeof setTimeout===\"undefined\"){return;}\n    var delay=Math.max(0,alarm.scheduledTime-Date.now());\n    if(delay>2147483647){delay=2147483647;}\n    __if_state.alarmTimers[alarm.name]=setTimeout(function(){\n      delete __if_state.alarmTimers[alarm.name];\n      var current=__if_state.alarms[alarm.name];\n      if(!current||current.scheduledTime!==alarm.scheduledTime){return;}\n      __if_api.alarms.onAlarm._fire(__if_clone(current));\n      if(current.periodInMinutes){\n        current.scheduledTime=Date.now()+current.periodInMinutes*60000;\n        schedule(current);\n      }else{\n        delete __if_state.alarms[alarm.name];\n      }\n    },delay);\n  }\n  __if_api.alarms.create=function(name,info){\n    if(typeof name===\"object\"){info=name;name=\"\";}\n    name=String(name" ++
    "||\"\");\n    info=info||{};\n    var when=null;\n    if(info.when!==undefined){\n      if(typeof info.when!==\"number\"||!isFinite(info.when)){return __if_fail(arguments,\"Invalid argument: when must be a number\");}\n      when=info.when;\n    }else if(info.delayInMinutes!==undefined){\n      if(typeof info.delayInMinutes!==\"number\"||!(info.delayInMinutes>=0)){return __if_fail(arguments,\"Invalid argument: delayInMinutes must be a non-negative number\");}\n      when=Date.now()+info.delayInMinutes*60000;\n    }else if(info.periodInMinutes!==undefined){\n      if(typeof info.periodInMinutes!==\"number\"||!(info.periodInMinutes>0)){return __if_fail(arguments,\"Invalid argument: periodInMinutes must be a positive number\");}\n      when=Date.now()+info.periodInMinutes*60000;\n    }else{\n      return __if_fail(arguments,\"Invalid argument: when, delayInMinutes or periodInMinutes is required\");\n    }\n    var period=info.periodInMinutes;\n    if(period!==undefined&&period<0.5){period=0.5;}\n    if(__if_state.alarms[name]===undefined&&Object.keys(__if_state.alarms).length>=500){\n      return __if_fail(arguments,\"Too many alarms\");\n    }\n    var alarm={name:name,scheduledTime:when,periodInMinutes:period};\n    __if_state.alarms[name]=alarm;\n    schedule(alarm);\n    __if_api.runtime.lastError=undefined;\n    return __if_promise(undefined);\n  };\n  __if_api.alarms.get=function(name,cb){\n    if(typeof name===\"function\"){cb=name;name=\"\";}\n    return __if_cb(arguments,__if_clone(__if_state.alarms[String(name||\"\")]))" ++
    ";\n  };\n  __if_api.alarms.clear=function(name,cb){\n    if(typeof name===\"function\"){cb=name;name=\"\";}\n    name=String(name||\"\");\n    var existed=__if_state.alarms[name]!==undefined;\n    cancelTimer(name);\n    delete __if_state.alarms[name];\n    return __if_cb(arguments,existed);\n  };\n  __if_api.alarms.clearAll=function(cb){\n    var existed=Object.keys(__if_state.alarms).length>0;\n    Object.keys(__if_state.alarmTimers).forEach(cancelTimer);\n    __if_state.alarms={};\n    return __if_cb(arguments,existed);\n  };\n})();\n__if_api.notifications.create=__if_unsupported(\"chrome.notifications.create\");\n__if_api.notifications.update=__if_unsupported(\"chrome.notifications.update\");\n__if_api.notifications.getPermissionLevel=function(cb){return __if_cb(arguments,\"denied\");};\n(function(){\n  var resourceTypes=[\"main_frame\",\"sub_frame\",\"stylesheet\",\"script\",\"image\",\"font\",\"object\",\"xmlhttprequest\",\"ping\",\"csp_report\",\"media\",\"websocket\",\"webtransport\",\"webbundle\",\"other\"];\n  var methods=[\"connect\",\"delete\",\"get\",\"head\",\"options\",\"patch\",\"post\",\"put\",\"other\"];\n  function validDomain(d){\n    return typeof d===\"string\"&&d.length>0&&d.length<=253&&/^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$/i.test(d);\n  }\n  function regexProblem(re){\n    if(typeof re!==\"string\"||re.length===0||re.length>16384){return \"syntaxError\";}\n    if(/\\(\\?[=!]|\\(\\?<[=!]|\\(\\?>|\\(\\?P=|\\\\[1-9]/.test(re)){return \"syntaxError\";}\n    var i=0;\n    while(i<re.length){\n      if(re[i]===\"\\\\\"){i+=2;continue;}\n   " ++
    "   if(re[i]===\"[\" ){i++;while(i<re.length&&re[i]!==\"]\"){if(re[i]===\"\\\\\"){i++;}i++;}}\n      if((re[i]===\"*\"||re[i]===\"+\"||re[i]===\"?\")&&re[i+1]===\"+\"){return \"syntaxError\";}\n      i++;\n    }\n    try{new RegExp(re);}catch(e){return \"syntaxError\";}\n    return null;\n  }\n  function validateRule(rule,existingIds){\n    if(!rule||typeof rule!==\"object\"||Array.isArray(rule)){return \"rule must be an object\";}\n    var ruleKeys=Object.keys(rule);\n    for(var rk=0;rk<ruleKeys.length;rk++){if([\"id\",\"priority\",\"action\",\"condition\"].indexOf(ruleKeys[rk])<0){return \"unknown rule field \"+ruleKeys[rk];}}\n    if(!Number.isInteger(rule.id)||rule.id<1||rule.id>2147483647){return \"rule id must be a positive integer\";}\n    if(existingIds[rule.id]){return \"duplicate rule id \"+rule.id;}\n    var priority=(rule.priority===undefined)?1:rule.priority;\n    if(!Number.isInteger(priority)||priority<1||priority>2147483647){return \"priority must be at least 1\";}\n    var action=rule.action;\n    if(!action||typeof action!==\"object\"||Array.isArray(action)){return \"action is required\";}\n    var actionKeys=Object.keys(action);\n    for(var ak=0;ak<actionKeys.length;ak++){if([\"type\",\"redirect\",\"requestHeaders\",\"responseHeaders\"].indexOf(actionKeys[ak])<0){return \"unknown action field \"+actionKeys[ak];}}\n    if(action.type!==\"redirect\"&&action.redirect!==undefined){return \"redirect requires a redirect action\";}\n    if(action.type!==\"modifyHeaders\"&&(action.requestHeaders!==undefined||action.responseHeaders!==undefined)){return \"header operations require a modifyHeaders action\";}\n    var types=[\"block\",\"redirect\",\"allow\",\"upgradeScheme\",\"modifyHeaders\",\"allowAllRequests\"];\n    if(types.indexOf(action.type)<0){return \"unknown action type\";}\n    var cond=rule.condition;\n    if(!cond||typeof cond!==\"object\"||Array.isArray(cond)){return \"condition is required\";}\n    var condKeys=Object.keys(cond);\n    var allowedCond=[\"urlFilter\",\"regexFilter\",\"isUrlFilterCaseSensitive\",\"resourceTypes\",\"excludedResourceTypes\",\"requestDomains\",\"excludedRequestDomains\",\"initiatorDomains\",\"excludedInitiatorDomains\",\"requestMethods\",\"excludedRequestMethods\",\"tabIds\",\"excludedTabIds\",\"domainType\"];\n    for(var ck=0;ck<condKeys.length;ck++){if(allowedCond.indexOf(condKeys[ck])<0){return \"unknown condition field \"+condKeys[ck];}}\n    if(cond.isUrlFilterCaseSensitive!==undefined&&typeof cond.isUrlFilterCaseSensitive!==\"boolean\"){return \"isUrlFilterCaseSensitive must be a boolean\";}\n    if(cond.urlFilter!==undefined&&cond.regexFilter!==undefined){return \"urlFilter and regexFilter are mutually exclusive\";}\n    if(cond.urlFilter!==undefined){\n      if(typeof cond.urlFilter!==\"string\"||cond.urlFilter.length===0||cond.urlFilter.length>2048){return \"urlFilter is invalid\";}\n      if(/[^\\x20-\\x7e]/.test(cond.urlFilter)){return \"urlFilter must be ASCII\";}\n    }\n    if(cond.regexFilter!==undefined){\n      var problem=regexProblem(" ++
    "cond.regexFilter);\n      if(problem){return \"regexFilter is not a valid RE2 regular expression (\"+problem+\")\";}\n    }\n    function checkList(list,allowed,label){\n      if(list===undefined){return null;}\n      if(!Array.isArray(list)||list.length===0){return label+\" must be a non-empty array\";}\n      for(var i=0;i<list.length;i++){if(allowed.indexOf(list[i])<0){return \"unknown value in \"+label;}}\n      return null;\n    }\n    var err=checkList(cond.resourceTypes,resourceTypes,\"resourceTypes\")||\n      checkList(cond.excludedResourceTypes,resourceTypes,\"excludedResourceTypes\")||\n      checkList(cond.requestMethods,methods,\"requestMethods\")||\n      checkList(cond.excludedRequestMethods,methods,\"excludedRequestMethods\");\n    if(err){return err;}\n    var domainLists=[\"requestDomains\",\"excludedRequestDomains\",\"initiatorDomains\",\"excludedInitiatorDomains\"];\n    for(var d=0;d<domainLists.length;d++){\n      var list=cond[domainLists[d]];\n      if(list!==undefined){\n        if(!Array.isArray(list)||list.length===0){return domainLists[d]+\" must be a non-empty array\";}\n        for(var k=0;k<list.length;k++){if(!validDomain(list[k])){return \"invalid domain in \"+domainLists[d];}}\n      }\n    }\n    var idLists=[\"tabIds\",\"excludedTabIds\"];\n    for(var t=0;t<idLists.length;t++){\n      var ids=cond[idLists[t]];\n      if(ids!==undefined){\n        if(!Array.isArray(ids)||ids.length===0){return idLists[t]+\" must be a non-empty array\";}\n        for(var m=0;m<ids.length;m++){if(!Number.isInteger(ids[" ++
    "m])){return idLists[t]+\" must contain integers\";}}\n      }\n    }\n    if(cond.domainType!==undefined&&cond.domainType!==\"firstParty\"&&cond.domainType!==\"thirdParty\"){\n      return \"domainType must be firstParty or thirdParty\";\n    }\n    if(action.type===\"allowAllRequests\"&&cond.resourceTypes){\n      for(var a=0;a<cond.resourceTypes.length;a++){\n        if(cond.resourceTypes[a]!==\"main_frame\"&&cond.resourceTypes[a]!==\"sub_frame\"){\n          return \"allowAllRequests is only supported for main_frame and sub_frame\";\n        }\n      }\n    }\n    if(action.type===\"redirect\"){\n      var redirect=action.redirect||{};\n      var kinds=0;\n      if(redirect.url!==undefined){kinds++;}\n      if(redirect.regexSubstitution!==undefined){kinds++;}\n      if(redirect.extensionPath!==undefined){kinds++;}\n      if(redirect.transform!==undefined){kinds++;}\n      if(kinds!==1){return \"redirect requires exactly one of url, regexSubstitution, extensionPath or transform\";}\n      if(redirect.transform!==undefined){\n        var tr=redirect.transform;\n        if(!tr||typeof tr!==\"object\"||Array.isArray(tr)){return \"redirect transform must be an object\";}\n        var trKeys=Object.keys(tr);\n        if(trKeys.length===0){return \"redirect transform must not be empty\";}\n        var allowedTr=[\"scheme\",\"host\",\"port\",\"path\",\"query\",\"fragment\",\"username\",\"password\",\"queryTransform\"];\n        for(var tk=0;tk<trKeys.length;tk++){\n          if(allowedTr.indexOf(trKeys[tk])<0){return \"unknown redirect transform field \"+trKeys[tk];}\n          if(trKeys[tk]!==\"queryTransform\"&&typeof tr[trKeys[tk]]!==\"string\"){return \"redirect transform \"+trKeys[tk]+\" must be a string\";}\n          if(typeof tr[trKeys[tk]]===\"string\"&&/[\\s\\x00-\\x1f\\x7f]/.test(tr[trKeys[tk]])){return \"redirect transform \"+trKeys[tk]+\" contains invalid characters\";}\n        }\n        if(tr.scheme!==undefined&&[\"http\",\"https\",\"ws\",\"wss\",\"ftp\"].indexOf(tr.scheme)<0){return \"redirect transform scheme is not allowed\";}\n        if(tr.host!==undefined&&tr.host===\"\"){return \"redirect transform host must not be empty\";}\n        if(tr.port!==undefined&&tr.port!==\"\"&&(!/^\\d+$/.test(tr.port)||Number(tr.port)>65535)){return \"redirect transform port is invalid\";}\n        if(tr.path!==undefined&&tr.path!==\"\"&&tr.path.charAt(0)!==\"/\"){return \"redirect transform path must start with /\";}\n        if(tr.query!==undefined&&tr.queryTransform!==undefined){return \"redirect transform query and queryTransform are mutually exclusive\";}\n        if(tr.queryTransform!==undefined){\n          var qt=tr.queryTransform;\n          if(!qt||typeof qt!==\"object\"||Array.isArray(qt)){return \"queryTransform must be an object\";}\n          var qtKeys=Object.keys(qt);\n          if(qtKeys.length===0){return \"queryTransform must not be empty\";}\n          for(var qk=0;qk<qtKeys.length;qk++){\n            if([\"removeParams\",\"addOrReplaceParams\"].indexOf(qtKeys[qk])<0){return \"unknown queryTransform field \"+qtKeys[qk];}\n          }\n          if(qt.removeParams!==undefined){\n            if(!Array.isArray(qt.removeParams)||qt.removeParams.length>256){return \"removeParams must be an array\";}\n            for(var rp=0;rp<qt.removeParams.length;rp++){\n              if(typeof qt.removeParams[rp]!==\"string\"||qt.removeParams[rp]===\"\"){return \"removeParams must contain non-empty strings\";}\n            }\n          }\n          if(qt.addOrReplaceParams!==undefined){\n            if(!Array.isArray(qt.addOrReplaceParams)||qt.addOrReplaceParams.length>256){return \"addOrReplaceParams must be an array\";}\n            for(var ap=0;ap<qt.addOrReplaceParams.length;ap++){\n              var param=qt.addOrReplaceParams[ap];\n              if(!param||typeof param.key!==\"string\"||param.key===\"\"||typeof param.value!==\"string\"){return \"addOrReplaceParams entries require key and value strings\";}\n              if(param.replaceOnly!==undefined&&typeof param.replaceOnly!==\"boolean\"){return \"replaceOnly must be a boolean\";}\n            }\n          }\n        }\n      }\n" ++
    "      if(redirect.url!==undefined&&!/^(https?|chrome-extension|moz-extension):\\/\\/|^data:/.test(String(redirect.url))){\n        return \"redirect url scheme is not allowed\";\n      }\n      if(redirect.regexSubstitution!==undefined){\n        if(cond.regexFilter===undefined){return \"regexSubstitution requires a regexFilter\";}\n        var sub=String(redirect.regexSubstitution);\n        var groups=(String(cond.regexFilter).match(/\\((?!\\?)/g)||[]).length;\n        for(var s2=0;s2<sub.length;s2++){\n          if(sub[s2]===\"\\\\\"&&s2+1<sub.length){\n            var nx=sub[s2+1];\n            if(nx>=\"0\"&&nx<=\"9\"" ++
    "){\n              if(Number(nx)>groups){return \"regexSubstitution references a capture group that does not exist\";}\n              s2++;\n            }else if(nx===\"\\\\\"){s2++;}\n            else{return \"regexSubstitution contains an invalid escape sequence\";}\n          }\n        }\n      }\n      if(redirect.extensionPath!==undefined){\n        var ep=String(redirect.extensionPath);\n        if(ep.charAt(0)===\"/\"||ep.indexOf(\"..\")>=0||ep.indexOf(\"://\")>=0){return \"extensionPath must be a relative path\";}\n      }\n    }\n    if(action.type===\"modifyHeaders\"){\n      var has=false;\n      var opTotal=0;\n      [\"requestHeaders\",\"responseHeaders\"].forEach(function(key){\n        if(Array.isArray(action[key])){opTotal+=action[key].length;}\n      });\n      if(opTotal>256){return \"too many header operations\";}\n      [\"requestHeaders\",\"responseHeaders\"].forEach(function(key){\n        var list=action[key];\n        if(Array.isArray(list)&&list.length){has=true;}\n        if(list!==undefined){\n          if(!Array.isArray(list)){err=key+\" must be an array\";return;}\n          list.forEach(function(op){\n            if(!op||typeof op.header!==\"string\"||op.header.length===0){err=\"header operation requires a header name\";return;}\n            if([\"append\",\"set\",\"remove\"].indexOf(op.operation)<0){err=\"header operation must be append, set or remove\";return;}\n            if(op.operation!==\"remove\"&&typeof op.value!==\"string\"){err=\"header operation requires a value\";}\n            if(op.operation===\"remove\"&&op.value!==undefined){err=\"header remove operation must not have a value\";}\n            if(typeof op.value===\"string\"&&(op.value.length>8192||/[\\x00-\\x08\\x0a-\\x1f\\x7f]/.test(op.value))){err=\"header operation value is invalid\";}\n            if(typeof op.header===\"string\"&&!/^[A-Za-z0-9!#$%&'*+.^_`~-]+$/.test(op.header)){err=\"header operation requires a valid header name\";}\n          });\n        }\n      });\n      if(err){return err;}\n      if(!has){return \"modifyHeaders requires requestHeaders or responseHeaders\";}\n    }\n    return null;\n  }\n  __if_dnr_validate_rule=validateRule;\n  function updateRules(storeName,limit,opts,args){\n    opts=opts||{};\n    var remove=opts.removeRuleIds||[];\n    var add=opts.addRules||[];\n    if(!Array.isArray(remove)||!Array.isArray(add)){\n      return __if_fail(args,\"Invalid argument: removeRuleIds and addRules must be arrays\");\n    }\n    var removeSet={};\n    for(var ri=0;ri<remove.length;ri++){\n      if(!Number.isInteger(remove[ri])||remove[ri]<1||remove[ri]>2147483647){\n        return __if_fail(args,\"Invalid argument: removeRuleIds must contain positive integers\");\n      }\n      removeSet[remove[ri]]=true;\n    }\n    var current=__if_state[storeName];\n    var remaining=current.filter(function(r){return !removeSet[r.id];});\n    var ids={};\n    remaining.forEach(function(r){ids[r.id]=true;});\n    for(var i=0;i<add.length;i++){\n      var problem=validateRule(add[i],ids);\n      if(problem){\n        var idText=(add[i]&&add[i].id!==undefined)?add[i].id:\"?\";\n        return __if_fail(args,\"Invalid rule with id \"+idText+\": \"+problem+\".\");\n      }\n      ids[add[i].id]=true;\n    }\n    if(remaining.length+add.length>limit){\n      return __if_fail(args,\"Rule count limit exceeded\");\n    }\n    var regexTotal=0;\n    [\"dnrDynamic\",\"dnrSession\"].forEach(function(name){\n      var list=(name===storeName)?remaining.concat(add):__if_state[name];\n      list.forEach(function(r){if(r.condition&&r.condition.regexFilter!==undefined){regexTotal++;}});\n    });\n    if(regexTotal>1000){\n      return __if_fail(args,\"Regex rule count limit exceeded\");\n    }\n    __if_ext_warn(\"chrome.declarativeNetRequest (rules stored, network enforcement requires host wiring)\");\n    __if_state[storeName]=remaining.concat(__if_clone(add));\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(args,undefined);\n  }\n  var dnr=__if_api.declarativeNetRequest;\n  dnr.updateDynamicRules=function(opts,cb){return updateRules(\"dnrDynamic\",300" ++
    "00,opts,arguments);};\n  dnr.updateSessionRules=function(opts,cb){return updateRules(\"dnrSession\",5000,opts,arguments);};\n  dnr.getDynamicRules=function(cb){return __if_cb(arguments,__if_clone(__if_state.dnrDynamic));};\n  dnr.getSessionRules=function(cb){return __if_cb(arguments,__if_clone(__if_state.dnrSession));};\n  function manifestRulesets(){\n    var m=__if_manifest();\n    var resources=(m.declarative_net_request&&m.declarative_net_request.rule_resources)||[];\n    return Array.isArray(resources)?resources:[];\n  }\n  if(__if_state.dnrEnabledRulesets===undefined){\n    __if_state.dnrEnabledRulesets=manifestRulesets().filter(function(r){return r.enabled!==false;}).map(function(r){return r.id;});\n  }\n  dnr.getEnabledRulesets=function(cb){\n    return __if_cb(arguments,__if_state.dnrEnabledRulesets.slice());\n  };\n  dnr.updateEnabledRulesets=function(opts,cb){\n    opts=opts||{};\n    var enable=opts.enableRulesetIds||[];\n    var disable=opts.disableRulesetIds||[];\n    var known=manifestRulesets().map(function(r){return r.id;});\n    var all=enable.concat(disable);\n    for(var i=0;i<all.length;i++){\n      if(known.indexOf(all[i])<0){\n        return __if_fail(arguments,\"Invalid ruleset id: \"+all[i]);\n      }\n    }\n    var next=__if_state.dnrEnabledRulesets.filter(function(id){return disable.indexOf(id)<0;});\n    enable.forEach(function(id){if(next.indexOf(id)<0){next.push(id);}});\n    if(next.length>50){\n      return __if_fail(arguments,\"Enabled ruleset count limit exceeded\");\n    }\n  " ++
    "  __if_state.dnrEnabledRulesets=next;\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,undefined);\n  };\n  dnr.getMatchedRules=function(filter,cb){\n    if(typeof filter===\"function\"){cb=filter;filter=null;}\n    filter=filter||{};\n    var list=(__if_state.dnrMatched||[]).filter(function(entry){\n      if(filter.tabId!==undefined&&entry.tabId!==filter.tabId){return false;}\n      if(filter.minTimeStamp!==undefined&&entry.timeStamp<filter.minTimeStamp){return false;}\n      return true;\n    });\n    return __if_cb(arguments,{rulesMatchedInfo:__if_clone(list)});\n  };\n  dnr.isRegexSupported=function(opts,cb){\n    var problem=regexProblem(opts&&opts.regex);\n    if(problem){return __if_cb(arguments,{isSupported:false,reason:problem});}\n    return __if_cb(arguments,{isSupported:true});\n  };\n  dnr.setExtensionActionOptions=function(opts,cb){\n    if(!opts||typeof opts.displayActionCountAsBadgeText!==\"boolean\"){\n      return __if_fail(arguments,\"Invalid argument: displayActionCountAsBadgeText must be a boolean\");\n    }\n    __if_state.dnrActionOptions=__if_clone(opts);\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,undefined);\n  };\n  dnr.MAX_NUMBER_OF_DYNAMIC_RULES=30000;\n  dnr.MAX_NUMBER_OF_SESSION_RULES=5000;\n  dnr.MAX_NUMBER_OF_REGEX_RULES=1000;\n  dnr.MAX_NUMBER_OF_ENABLED_STATIC_RULESETS=50;\n  dnr.RuleActionType={BLOCK:\"block\",REDIRECT:\"redirect\",ALLOW:\"allow\",UPGRADE_SCHEME:\"upgradeScheme\",MODIFY_HEADERS:\"modifyHeaders\",ALLOW_ALL_REQUESTS:\"al" ++
    "lowAllRequests\"};\n  dnr.ResourceType={MAIN_FRAME:\"main_frame\",SUB_FRAME:\"sub_frame\",STYLESHEET:\"stylesheet\",SCRIPT:\"script\",IMAGE:\"image\",FONT:\"font\",OBJECT:\"object\",XMLHTTPREQUEST:\"xmlhttprequest\",PING:\"ping\",CSP_REPORT:\"csp_report\",MEDIA:\"media\",WEBSOCKET:\"websocket\",WEBTRANSPORT:\"webtransport\",WEBBUNDLE:\"webbundle\",OTHER:\"other\"};\n})();\n[\"executeScript\",\"insertCSS\",\"removeCSS\"].forEach(function(name){\n  __if_api.scripting[name]=__if_unsupported(\"chrome.scripting.\"+name);\n});\n(function(){\n  function validateScript(script){\n    if(!script||typeof script!==\"object\"||Array.isArray(script)){return \"content script must be an object\";}\n    var allowed=[\"id\",\"matches\",\"excludeMatches\",\"includeGlobs\",\"excludeGlobs\",\"css\",\"js\",\"runAt\",\"world\",\"allFrames\",\"matchAboutBlank\",\"matchOriginAsFallback\",\"persistAcrossSessions\"];\n    var keys=Object.keys(script);\n    for(var i=0;i<keys.length;i++){if(allowed.indexOf(keys[i])<0){return \"unknown content script field \"+keys[i];}}\n    if(typeof script.id!==\"string\"||script.id.length===0||script.id.length>256){return \"content script id is required\";}\n    if(!Array.isArray(script.matches)||script.matches.length===0||script.matches.length>1024){return \"content script matches must be a non-empty array\";}\n    var listKeys=[\"matches\",\"excludeMatches\",\"includeGlobs\",\"excludeGlobs\",\"css\",\"js\"];\n    for(var j=0;j<listKeys.length;j++){\n      var list=script[listKeys[j]];\n      if(list===undefined){continue;}\n      if(!Array.isArray(list)||list.length>1024){return \"content script \"+listKeys[j]+\" must be an array\";}\n      for(var k=0;k<list.length;k++){\n        if(typeof list[k]!==\"string\"||list[k].length===0||list[k].length>2048){return \"content script \"+listKeys[j]+\" entries must be non-empty strings\";}\n      }\n    }\n    var hasJs=Array.isArray(script.js)&&script.js.length>0;\n    var hasCss=Array.isArray(script.css)&&script.css.length>0;\n    if(!hasJs&&!hasCss){return \"content script requires js or css\";}\n    var patterns=(script.matches||[]).concat(script.excludeMatches||[]);\n    for(var q=0;q<patterns.length;q++){\n      if(patterns[q]!==\"<all_urls>\"&&!/^(\\*|https?|file|ftp|wss?|chrome-extension|moz-extension|safari-web-extension):\\/\\/[^\\s]+$/.test(patterns[q])){return \"content script matches must be match patterns\";}\n    }\n    var paths=(script.js||[]).concat(script.css||[]);\n    for(var p=0;p<paths.length;p++){\n      var segs=paths[p].split(\"/\");\n      if(paths[p].charAt(0)===\"/\"||segs.indexOf(\"..\")>=0||segs.indexOf(\"\")>=0||paths[p].indexOf(\"://\")>=0||paths[p].indexOf(\"\\\\\")>=0){return \"content script files must be relative paths\";}\n    }\n    if(script.runAt!==undefined&&[\"document_start\",\"document_end\",\"document_idle\"].indexOf(script.runAt)<0){return \"content script runAt is invalid\";}\n    if(script.world!==undefined&&[\"ISOLATED\",\"MAIN\"].indexOf(script.world)<0){return \"content script world is invalid\";}\n    var boolKeys=[\"allFrames\",\"matchAboutBlank\",\"matchOriginAsFallback\",\"persistAcrossSessions\"];\n    for(var b=0;b<boolKeys.length;b++){\n      if(script[boolKeys[b]]!==undefined&&typeof script[boolKeys[b]]!==\"boolean\"){return \"content script \"+boolKeys[b]+\" must be a boolean\";}\n    }\n    return null;\n  }\n  var registryLoaded=false;\n  function ensureLoaded(){\n    if(registryLoaded){return;}\n    registryLoaded=true;\n    try{\n      var stored=__if_slot_load(\"contentScripts\",[]);\n      if(Array.isArray(stored)){\n        var seenLoaded=Object.create(null);\n        stored.forEach(function(s){\n          if(s&&s.persistAcrossSessions!==false&&!validateScript(s)&&!seenLoaded[s.id]&&__if_state.contentScripts.length<1024){seenLoaded[s.id]=true;__if_state.contentScripts.push(normalize(s));}\n        });\n      }\n    }catch(e){}\n  }\n  function commitRegistry(before){\n    try{\n      var persistentOnly=__if_state.contentScripts.filter(function(s){return s.persistAcrossSessions!==false;});\n      if(__if_slot_commit(\"contentScripts\",persistentOnly)){return true;}\n    }catch(e){}\n    __if_state.contentScripts=before;\n" ++
    "    return false;\n  }\n  function normalize(script){\n    var copy=__if_clone(script);\n" ++
    "    if(copy.runAt===undefined){copy.runAt=\"document_idle\";}\n    if(copy.world===undefined){copy.world=\"ISOLATED\";}\n    if(copy.allFrames===undefined){copy.allFrames=false;}\n    if(copy.persistAcrossSessions===undefined){copy.persistAcrossSessions=true;}\n    return copy;\n  }\n  __if_api.scripting.registerContentScripts=function(scripts,cb){\n    ensureLoaded();\n    if(!Array.isArray(scripts)||scripts.length===0){return __if_fail(arguments,\"Invalid argument: scripts must be a non-empty array\");}\n    if(__if_state.contentScripts.length+scripts.length>1024){return __if_fail(arguments,\"Too many registered content scripts\");}\n    var seen=Object.create(null);\n    __if_state.contentScripts.forEach(function(s){seen[s.id]=true;});\n    for(var i=0;i<scripts.length;i++){\n" ++
    "      var problem=validateScript(scripts[i]);\n      if(problem){return __if_fail(arguments,\"Invalid argument: \"+problem);}\n      if(seen[scripts[i].id]){return __if_fail(arguments,\"Invalid argument: duplicate content script id \"+scripts[i].id);}\n      seen[scripts[i].id]=true;\n    }\n    var beforeRegister=__if_clone(__if_state.contentScripts);\n    scripts.forEach(function(s){__if_state.contentScripts.push(normalize(s));});\n    if(!commitRegistry(beforeRegister)){return __if_fail(arguments,\"Failed to commit registered content scripts\");}\n    __if_ext_warn(\"chrome.scripting.registerContentScripts (registered; injection requires host wiring)\");\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,undefined);\n  };\n  __if_api.scripting.unregisterContentScripts=function(filter,cb){\n    ensureLoaded();\n    var beforeUnregister=__if_clone(__if_state.contentScripts);\n    if(filter===undefined||filter===null||typeof filter===\"function\"){\n      __if_state.contentScripts=[];\n      if(!commitRegistry(beforeUnregister)){return __if_fail(arguments,\"Failed to commit registered content scripts\");}\n      __if_api.runtime.lastError=undefined;\n      return __if_cb(arguments,undefined);\n    }\n    if(!filter||typeof filter!==\"object\"||!Array.isArray(filter.ids)||filter.ids.length>1024||filter.ids.some(function(id){return typeof id!==\"string\";})){return __if_fail(arguments,\"Invalid argument: filter.ids must be an array of strings\");}\n    var ids=Object.create(null);\n    filter.ids.forEach(function(id){ids[id]=true;});\n    __if_state.contentScripts=__if_state.contentScripts.filter(function(s){return !ids[s.id];});\n    if(!commitRegistry(beforeUnregister)){return __if_fail(arguments,\"Failed to commit registered content scripts\");}\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,undefined);\n  };\n  __if_api.scripting.updateContentScripts=function(scripts,cb){\n    ensureLoaded();\n    if(!Array.isArray(scripts)||scripts.length===0||scripts.length>1024){return __if_fail(arguments,\"Invalid argument: scripts must be a non-empty array\");}\n    var byId=Object.create(null);\n    __if_state.contentScripts.forEach(function(s){byId[s.id]=s;});\n    var merged=[];\n    var seenUpdate=Object.create(null);\n    for(var i=0;i<scripts.length;i++){\n      var patch=scripts[i];\n      if(!patch||typeof patch!==\"object\"||Array.isArray(patch)||typeof patch.id!==\"string\"||patch.id.length===0){return __if_fail(arguments,\"Invalid argument: content script id is required\");}\n      if(seenUpdate[patch.id]){return __if_fail(arguments,\"Invalid argument: duplicate content script id \"+patch.id);}\n      seenUpdate[patch.id]=true;\n      if(!byId[patch.id]){return __if_fail(arguments,\"Invalid argument: no registered content script with id \"+patch.id);}\n      var next=__if_clone(byId[patch.id]);\n      Object.keys(patch).forEach(function(k){next[k]=__if_clone(patch[k]);});\n      var problem=validateScript(next);\n      if(problem){return __if_fail(arguments,\"Invalid argument: \"+problem);}\n      merged.push(normalize(next));\n    }\n    var beforeUpdate=__if_clone(__if_state.contentScripts);\n    merged.forEach(function(s){\n      for(var j=0;j<__if_state.contentScripts.length;j++){\n        if(__if_state.contentScripts[j].id===s.id){__if_state.contentScripts[j]=s;}\n      }\n    });\n    if(!commitRegistry(beforeUpdate)){return __if_fail(arguments,\"Failed to commit registered content scripts\");}\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,undefined);\n  };\n  __if_api.scripting.getRegisteredContentScripts=function(filter,cb){\n    ensureLoaded();\n    var list=__if_state.contentScripts;\n    if(filter!==undefined&&filter!==null&&typeof filter!==\"function\"&&(typeof filter!==\"object\"||(filter.ids!==undefined&&(!Array.isArray(filter.ids)||filter.ids.length>1024||filter.ids.some(function(id){return typeof id!==\"string\";}))))){return __if_fail(arguments,\"Invalid argument: filter.ids must be an array of strings\");}\n" ++
    "    if(filter&&Array.isArray(filter.ids)){\n" ++
    "      var ids=Object.create(null);\n      filter.ids.forEach(function(id){ids[id]=true;});\n      list=list.filter(function(s){return ids[s.id];});\n    }\n" ++
    "    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,__if_clone(list));\n  };\n})();\n(function(){\n  var menus=__if_api.contextMenus;\n" ++
    "  var origCreate=menus.create;\n  menus.create=function(props,cb){\n    props=props||{};\n    __if_ext_warn(\"chrome.contextMenus (menu display requires host wiring)\");\n" ++
    "    if(props.id!==undefined&&__if_state.menus[props.id]!==undefined){\n      if(cb){__if_api.runtime.lastError={message:\"Cannot create item with duplicate id \"+props.id};try{cb();}finally{__if_api.runtime.lastError=undefined;}}\n      return props.id;\n    }\n    if(props.parentId!==undefined&&__if_state.menus[props.parentId]===undefined){\n      if(cb){__if_api.runtime.lastError={message:\"Cannot find menu item with id \"+props.parentId};try{cb();}finally{__if_api.runtime.lastError=undefined;}}\n      return props.id;\n    }\n    var contexts=props.contexts||[\"page\"];\n" ++
    "    var validContexts=[\"all\",\"page\",\"frame\",\"selection\",\"lin" ++
    "k\",\"editable\",\"image\",\"video\",\"audio\",\"launcher\",\"browser_action\",\"page_action\",\"action\"];\n    for(var i=0;i<contexts.length;i++){\n      if(validContexts.indexOf(contexts[i])<0){\n        if(cb){__if_api.runtime.lastError={message:\"Invalid context: \"+contexts[i]};try{cb();}finally{__if_api.runtime.lastError=undefined;}}\n        return props.id;\n      }\n    }\n    if(Object.keys(__if_state.menus).length>=1000){\n      if(cb){__if_api.runtime.lastError={message:\"Too many menu items\"};try{cb();}finally{__if_api.runtime.lastError=undefined;}}\n      return props.id;\n    }\n    return origCreate.call(menus,props,cb);\n  };\n  menus.update=function(id,props,cb){\n    if(__if_state.menus[id]===undefined){return __if_fail(arguments,\"Cannot find menu item with id \"+id);}\n    Object.keys(props||{}).forEach(function(k){__if_state.menus[id][k]=props[k];});\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,undefined);\n  };\n  menus.remove=function(id,cb){\n    if(__if_state.menus[id]===undefined){return __if_fail(arguments,\"Cannot find menu item with id \"+id);}\n    delete __if_state.menus[id];\n    __if_api.runtime.lastError=undefined;\n    return __if_cb(arguments,undefined);\n  };\n})();\n(function(){\n  [\"action\",\"browserAction\",\"pageAction\",\"sidebarAction\"].forEach(function(ns){\n    var api=__if_api[ns];\n    if(!api){return;}\n    api.openPopup=__if_unsupported(\"chrome.\"+ns+\".openPopup\");\n    [\"setBadgeText\",\"setBadgeBackgroundColor\",\"setTitle\",\"setIcon\",\"setPopup\",\"enable\",\"disab" ++
    "le\"].forEach(function(name){\n      var orig=api[name];\n      if(typeof orig!==\"function\"){return;}\n      api[name]=function(){\n        __if_ext_warn(\"chrome.\"+ns+\" (toolbar display requires host wiring)\");\n        return orig.apply(api,arguments);\n      };\n    });\n  });\n})();\n[\"download\",\"pause\",\"resume\",\"cancel\",\"erase\",\"removeFile\",\"open\",\"show\",\"showDefaultFolder\"].forEach(function(name){\n  __if_api.downloads[name]=__if_unsupported(\"chrome.downloads.\"+name);\n});\n[\"addUrl\",\"search\",\"getVisits\",\"deleteUrl\",\"deleteRange\",\"deleteAll\"].forEach(function(name){\n  __if_api.history[name]=__if_unsupported(\"chrome.history.\"+name);\n});\n[\"create\",\"get\",\"getChildren\",\"getTree\",\"getSubTree\",\"update\",\"move\",\"remove\",\"removeTree\",\"search\"].forEach(function(name){\n  if(__if_api.bookmarks[name]){__if_api.bookmarks[name]=__if_unsupported(\"chrome.bookmarks.\"+name);}\n});\n__if_api.topSites.get=__if_unsupported(\"chrome.topSites.get\");\n[\"addEntry\",\"updateEntry\",\"removeEntry\",\"query\"].forEach(function(name){\n  if(__if_api.readingList[name]){__if_api.readingList[name]=__if_unsupported(\"chrome.readingList.\"+name);}\n});\n__if_api.sessions.getRecentlyClosed=__if_unsupported(\"chrome.sessions.getRecentlyClosed\");\n__if_api.sessions.getDevices=__if_unsupported(\"chrome.sessions.getDevices\");\n__if_api.sessions.restore=__if_unsupported(\"chrome.sessions.restore\");\n[\"query\",\"get\",\"update\",\"move\"].forEach(function(name){\n  if(__if_api.tabGroups[name]){__if_api.tabGroups[name]=__if_unsupported(\"chrome.tabGroups.\"+" ++
    "name);}\n});\n__if_api.management.getAll=__if_unsupported(\"chrome.management.getAll\");\n__if_api.management.setEnabled=__if_unsupported(\"chrome.management.setEnabled\");\n__if_api.management.uninstall=__if_unsupported(\"chrome.management.uninstall\");\n__if_api.management.uninstallSelf=__if_unsupported(\"chrome.management.uninstallSelf\");\n__if_api.runtime.reload=__if_unsupported(\"chrome.runtime.reload\");\n(function(){\n  var origGet=__if_api.management.get;\n  __if_api.management.get=function(id,cb){\n    if(id!==__if_ext_id()){return __if_fail(arguments,\"No extension with id: \"+id);}\n    return origGet.apply(__if_api.management,arguments);\n  };\n})();\n__if_api.extension.getBackgroundPage=__if_unsupported(\"chrome.extension.getBackgroundPage\");\n__if_api.extension.setUpdateUrlData=__if_unsupported(\"chrome.extension.setUpdateUrlData\");\n__if_api.devtools.panels.create=__if_unsupported(\"chrome.devtools.panels.create\");\n__if_api.devtools.panels.elements.createSidebarPane=__if_unsupported(\"chrome.devtools.panels.elements.createSidebarPane\");\n__if_api.devtools.inspectedWindow.eval=__if_unsupported(\"chrome.devtools.inspectedWindow.eval\");\n__if_api.devtools.inspectedWindow.reload=__if_unsupported(\"chrome.devtools.inspectedWindow.reload\");\n__if_api.devtools.inspectedWindow.getResources=__if_unsupported(\"chrome.devtools.inspectedWindow.getResources\");\n__if_api.devtools.network.getHAR=__if_unsupported(\"chrome.devtools.network.getHAR\");\n__if_api.sidePanel.open=__if_unsupported(\"chrome.sidePanel.open\");\n__if_api.sidePanel.setPanelBehavior=function(behavior,cb){\n  __if_ext_warn(\"chrome.sidePanel (panel display requires host wiring)\");\n  __if_state.sidePanel.behavior=behavior;\n  return __if_cb(arguments,undefined);\n};\n[\"setOptions\",\"getOptions\",\"getPanelBehavior\"].forEach(function(name){\n  var orig=__if_api.sidePanel[name];\n  if(typeof orig===\"function\"){__if_api.sidePanel[name]=function(){__if_ext_warn(\"chrome.sidePanel (panel display requires host wiring)\");return orig.apply(__if_api.sidePanel,arguments);};}\n});\n__if_api.offscreen.createDocument=__if_unsupported(\"chrome.offscreen.createDocument\");\n__if_api.offscreen.closeDocument=__if_unsupported(\"chrome.offscreen.closeDocument\");\n__if_api.offscreen.hasDocument=function(cb){return __if_cb(arguments,false);};\n__if_api.search.query=__if_unsupported(\"chrome.search.query\");\n__if_api.tts.speak=__if_unsupported(\"chrome.tts.speak\");\n__if_api.tts.stop=function(){__if_ext_warn(\"chrome.tts.stop\");};\n__if_api.proxy.settings.get=__if_unsupported(\"chrome.proxy.settings.get\");\n__if_api.proxy.settings.set=__if_unsupported(\"chrome.proxy.settings.set\");\n__if_api.proxy.settings.clear=__if_unsupported(\"chrome.proxy.settings.clear\");\n__if_api.system.cpu.getInfo=__if_unsupported(\"chrome.system.cpu.getInfo\");\n__if_api.system.memory.getInfo=__if_unsupported(\"chrome.system.memory.getInfo\");\n__if_api.system.storage.getInfo=__if_unsupported(\"chrome.system.storage.getInfo\");\n__if_api.system.display.getInfo=__if_unsupported(\"chrome.system.display.getInfo\");\n(function(){\n  var wr=__if_api.webRequest;\n  var validTypes=[\"main_frame\",\"sub_frame\",\"stylesheet\",\"script\",\"image\",\"font\",\"object\",\"xmlhttprequest\",\"ping\",\"csp_report\",\"media\",\"websocket\",\"webtransport\",\"webbundle\",\"other\"];\n  var validExtra=[\"blocking\",\"requestBody\",\"requestHeaders\",\"responseHeaders\",\"extraHeaders\",\"asyncBlocking\"];\n  Object.keys(wr).forEach(function(name){\n    var ev=wr[name];\n    if(!ev||typeof ev.addLi" ++
    "stener!==\"function\"){return;}\n    var origAdd=ev.addListener;\n    ev.addListener=function(fn,filter,extra){\n      if(typeof fn!==\"function\"){throw new TypeError(\"Invalid listener\");}\n      if(filter!==undefined){\n        if(!filter||!Array.isArray(filter.urls)||filter.urls.length===0){\n          throw new TypeError(\"Invalid filter: urls is required\");\n        }\n        filter.urls.forEach(function(pattern){\n          if(pattern!==\"<all_urls>\"&&!/^[^:]+:\\/\\/[^\\/]*\\//.test(String(pattern))){\n            throw new TypeError(\"Invalid url pattern: \"+pattern);\n          }\n        });\n        if(filter.types){\n          filter.types.forEach(function(t){\n            if(validTypes.indexOf(t)<0){throw new TypeError(\"Invalid resource type: \"+t);}\n          });\n        }\n      }\n      if(extra!==undefined){\n        if(!Array.isArray(extra)){throw new TypeError(\"Invalid extraInfoSpec\");}\n        extra.forEach(function(x){\n          if(validExtra.indexOf(x)<0){throw new TypeError(\"Invalid extraInfoSpec value: \"+x);}\n        });\n        var m=__if_manifest();\n        if(m.manifest_version>=3&&extra.indexOf(\"blocking\")>=0){\n          __if_ext_warn(\"chrome.webRequest blocking is not available in Manifest V3\");\n        }\n      }\n      __if_ext_warn(\"chrome.webRequest.\"+name+\" (network events require host wiring)\");\n      return origAdd.call(ev,fn);\n    };\n  });\n  wr.handlerBehaviorChanged=__if_unsupported(\"chrome.webRequest.handlerBehaviorChanged\");\n  wr.MAX_HANDLER_BEHAVIOR_CHANGED_CALLS_PER_" ++
    "10_MINUTES=20;\n})();\nfunction __if_setting(name){\n  return {\n    get:__if_unsupported(name+\".get\"),\n    set:__if_unsupported(name+\".set\"),\n    clear:__if_unsupported(name+\".clear\"),\n    onChange:__if_event()\n  };\n}\n__if_api.privacy={\n  network:{\n    networkPredictionEnabled:__if_setting(\"chrome.privacy.network.networkPredictionEnabled\"),\n    webRTCIPHandlingPolicy:__if_setting(\"chrome.privacy.network.webRTCIPHandlingPolicy\"),\n    webRTCMultipleRoutesEnabled:__if_setting(\"chrome.privacy.network.webRTCMultipleRoutesEnabled\"),\n    webRTCNonProxiedUdpEnabled:__if_setting(\"chrome.privacy.network.webRTCNonProxiedUdpEnabled\")\n  },\n  services:{\n    alternateErrorPagesEnabled:__if_setting(\"chrome.privacy.services.alternateErrorPagesEnabled\"),\n    autofillAddressEnabled:__if_setting(\"chrome.privacy.services.autofillAddressEnabled\"),\n    autofillCreditCardEnabled:__if_setting(\"chrome.privacy.services.autofillCreditCardEnabled\"),\n    autologinEnabled:__if_setting(\"chrome.privacy.services.autologinEnabled\"),\n    hotwordSearchEnabled:__if_setting(\"chrome.privacy.services.hotwordSearchEnabled\"),\n    passwordSavingEnabled:__if_setting(\"chrome.privacy.services.passwordSavingEnabled\"),\n    safeBrowsingEnabled:__if_setting(\"chrome.privacy.services.safeBrowsingEnabled\"),\n    safeBrowsingExtendedReportingEnabled:__if_setting(\"chrome.privacy.services.safeBrowsingExtendedReportingEnabled\"),\n    searchSuggestEnabled:__if_setting(\"chrome.privacy.services.searchSuggestEnabled\"),\n    spellingServiceEna" ++
    "bled:__if_setting(\"chrome.privacy.services.spellingServiceEnabled\"),\n    translationServiceEnabled:__if_setting(\"chrome.privacy.services.translationServiceEnabled\")\n  },\n  websites:{\n    adMeasurementEnabled:__if_setting(\"chrome.privacy.websites.adMeasurementEnabled\"),\n    doNotTrackEnabled:__if_setting(\"chrome.privacy.websites.doNotTrackEnabled\"),\n    hyperlinkAuditingEnabled:__if_setting(\"chrome.privacy.websites.hyperlinkAuditingEnabled\"),\n    protectedContentEnabled:__if_setting(\"chrome.privacy.websites.protectedContentEnabled\"),\n    referrersEnabled:__if_setting(\"chrome.privacy.websites.referrersEnabled\"),\n    thirdPartyCookiesAllowed:__if_setting(\"chrome.privacy.websites.thirdPartyCookiesAllowed\"),\n    topicsEnabled:__if_setting(\"chrome.privacy.websites.topicsEnabled\")\n  }\n};\n__if_api.browsingData={\n  remove:__if_unsupported(\"chrome.browsingData.remove\"),\n  removeAppcache:__if_unsupported(\"chrome.browsingData.removeAppcache\"),\n  removeCache:__if_unsupported(\"chrome.browsingData.removeCache\"),\n  removeCacheStorage:__if_unsupported(\"chrome.browsingData.removeCacheStorage\"),\n  removeCookies:__if_unsupported(\"chrome.browsingData.removeCookies\"),\n  removeDownloads:__if_unsupported(\"chrome.browsingData.removeDownloads\"),\n  removeFileSystems:__if_unsupported(\"chrome.browsingData.removeFileSystems\"),\n  removeFormData:__if_unsupported(\"chrome.browsingData.removeFormData\"),\n  removeHistory:__if_unsupported(\"chrome.browsingData.removeHistory\"),\n  removeIndexedDB:__if_unsupported(\"c" ++
    "hrome.browsingData.removeIndexedDB\"),\n  removeLocalStorage:__if_unsupported(\"chrome.browsingData.removeLocalStorage\"),\n  removePasswords:__if_unsupported(\"chrome.browsingData.removePasswords\"),\n  removeServiceWorkers:__if_unsupported(\"chrome.browsingData.removeServiceWorkers\"),\n  removeWebSQL:__if_unsupported(\"chrome.browsingData.removeWebSQL\"),\n  settings:__if_unsupported(\"chrome.browsingData.settings\")\n};\n__if_api.idle={\n  queryState:__if_unsupported(\"chrome.idle.queryState\"),\n  setDetectionInterval:function(){__if_ext_warn(\"chrome.idle.setDetectionInterval\");},\n  getAutoLockDelay:__if_unsupported(\"chrome.idle.getAutoLockDelay\"),\n  onStateChanged:__if_event()\n};\n__if_api.power={\n  requestKeepAwake:function(){__if_ext_warn(\"chrome.power.requestKeepAwake\");},\n  releaseKeepAwake:function(){__if_ext_warn(\"chrome.power.releaseKeepAwake\");}\n};\n__if_api.declarativeContent={\n  onPageChanged:{\n    addListener:function(){__if_ext_warn(\"chrome.declarativeContent.onPageChanged\");},\n    removeListener:function(){},\n    hasListener:function(){return false;},\n    addRules:__if_unsupported(\"chrome.declarativeContent.onPageChanged.addRules\"),\n    removeRules:__if_unsupported(\"chrome.declarativeContent.onPageChanged.removeRules\"),\n    getRules:__if_unsupported(\"chrome.declarativeContent.onPageChanged.getRules\")\n  },\n  PageStateMatcher:function(){__if_ext_warn(\"chrome.declarativeContent.PageStateMatcher\");},\n  ShowAction:function(){__if_ext_warn(\"chrome.declarativeContent.ShowAction\");},\n  Sh" ++
    "owPageAction:function(){__if_ext_warn(\"chrome.declarativeContent.ShowPageAction\");},\n  SetIcon:function(){__if_ext_warn(\"chrome.declarativeContent.SetIcon\");}\n};\n__if_api.webNavigation={\n  getFrame:__if_unsupported(\"chrome.webNavigation.getFrame\"),\n  getAllFrames:__if_unsupported(\"chrome.webNavigation.getAllFrames\"),\n  onBeforeNavigate:__if_event(),\n  onCommitted:__if_event(),\n  onDOMContentLoaded:__if_event(),\n  onCompleted:__if_event(),\n  onErrorOccurred:__if_event(),\n  onCreatedNavigationTarget:__if_event(),\n  onReferenceFragmentUpdated:__if_event(),\n  onTabReplaced:__if_event(),\n  onHistoryStateUpdated:__if_event()\n};\n__if_api.tabCapture={\n  capture:__if_unsupported(\"chrome.tabCapture.capture\"),\n  getCapturedTabs:__if_unsupported(\"chrome.tabCapture.getCapturedTabs\"),\n  getMediaStreamId:__if_unsupported(\"chrome.tabCapture.getMediaStreamId\"),\n  onStatusChanged:__if_event()\n};\n__if_api.desktopCapture={\n  chooseDesktopMedia:__if_unsupported(\"chrome.desktopCapture.chooseDesktopMedia\"),\n  cancelChooseDesktopMedia:function(){__if_ext_warn(\"chrome.desktopCapture.cancelChooseDesktopMedia\");}\n};\n__if_api.pageCapture={\n  saveAsMHTML:__if_unsupported(\"chrome.pageCapture.saveAsMHTML\")\n};\n__if_api.gcm={\n  register:__if_unsupported(\"chrome.gcm.register\"),\n  unregister:__if_unsupported(\"chrome.gcm.unregister\"),\n  send:__if_unsupported(\"chrome.gcm.send\"),\n  onMessage:__if_event(),\n  onMessagesDeleted:__if_event(),\n  onSendError:__if_event(),\n  MAX_MESSAGE_SIZE:4096\n};\n__if_api.userScripts" ++
    "={\n  register:__if_unsupported(\"chrome.userScripts.register\"),\n  unregister:__if_unsupported(\"chrome.userScripts.unregister\"),\n  getScripts:__if_unsupported(\"chrome.userScripts.getScripts\"),\n  update:__if_unsupported(\"chrome.userScripts.update\"),\n  configureWorld:__if_unsupported(\"chrome.userScripts.configureWorld\"),\n  getWorldConfigurations:__if_unsupported(\"chrome.userScripts.getWorldConfigurations\"),\n  resetWorldConfiguration:__if_unsupported(\"chrome.userScripts.resetWorldConfiguration\")\n};\n__if_api.contentSettings=(function(){\n  var out={};\n  [\"cookies\",\"images\",\"javascript\",\"location\",\"plugins\",\"popups\",\"notifications\",\"fullscreen\",\"mouselock\",\"microphone\",\"camera\",\"unsandboxedPlugins\",\"automaticDownloads\"].forEach(function(name){\n    out[name]={\n      get:__if_unsupported(\"chrome.contentSettings.\"+name+\".get\"),\n      set:__if_unsupported(\"chrome.contentSettings.\"+name+\".set\"),\n      clear:__if_unsupported(\"chrome.contentSettings.\"+name+\".clear\"),\n      getResourceIdentifiers:__if_unsupported(\"chrome.contentSettings.\"+name+\".getResourceIdentifiers\")\n    };\n  });\n  return out;\n})();\n__if_api.fontSettings={\n  clearFont:__if_unsupported(\"chrome.fontSettings.clearFont\"),\n  getFont:__if_unsupported(\"chrome.fontSettings.getFont\"),\n  setFont:__if_unsupported(\"chrome.fontSettings.setFont\"),\n  getFontList:__if_unsupported(\"chrome.fontSettings.getFontList\"),\n  clearDefaultFontSize:__if_unsupported(\"chrome.fontSettings.clearDefaultFontSize\"),\n  getDefaultFontSize:__if_unsupported(\"" ++
    "chrome.fontSettings.getDefaultFontSize\"),\n  setDefaultFontSize:__if_unsupported(\"chrome.fontSettings.setDefaultFontSize\"),\n  onFontChanged:__if_event(),\n  onDefaultFontSizeChanged:__if_event()\n};\n(function(){\n  var stash={};\n  var gates={\n    cookies:[\"cookies\"],history:[\"history\"],bookmarks:[\"bookmarks\"],downloads:[\"downloads\"],\n    notifications:[\"notifications\"],alarms:[\"alarms\"],contextMenus:[\"contextMenus\",\"menus\"],menus:[\"contextMenus\",\"menus\"],\n    scripting:[\"scripting\"],declarativeNetRequest:[\"declarativeNetRequest\",\"declarativeNetRequestWithHostAccess\",\"declarativeNetRequestFeedback\"],\n    webRequest:[\"webRequest\"],identity:[\"identity\"],management:[\"management\"],sessions:[\"sessions\"],\n    topSites:[\"topSites\"],readingList:[\"readingList\"],tabGroups:[\"tabGroups\"],offscreen:[\"offscreen\"],\n    sidePanel:[\"sidePanel\"],search:[\"search\"],tts:[\"tts\"],proxy:[\"proxy\"],privacy:[\"privacy\"],\n    storage:[\"storage\"],browsingData:[\"browsingData\"],idle:[\"idle\"],power:[\"power\"],\n    declarativeContent:[\"declarativeContent\"],webNavigation:[\"webNavigation\"],tabCapture:[\"tabCapture\"],\n    desktopCapture:[\"desktopCapture\"],pageCapture:[\"pageCapture\"],gcm:[\"gcm\"],userScripts:[\"userScripts\"],\n    contentSettings:[\"contentSettings\"],fontSettings:[\"fontSettings\"]\n  };\n  function applyGates(grantedPerms){\n    Object.keys(gates).forEach(function(ns){\n      var allowed=gates[ns].some(function(p){return grantedPerms.indexOf(p)>=0;});\n      if(!allowed&&__if_api[ns]!==undefined){\n        stash[n" ++
    "s]=__if_api[ns];\n        delete __if_api[ns];\n      }else if(allowed&&__if_api[ns]===undefined&&stash[ns]!==undefined){\n        __if_api[ns]=stash[ns];\n      }\n    });\n    var m=__if_manifest();\n    if(!m.omnibox&&__if_api.omnibox!==undefined){stash.omnibox=__if_api.omnibox;delete __if_api.omnibox;}\n    if(!m.commands&&__if_api.commands!==undefined){stash.commands=__if_api.commands;delete __if_api.commands;}\n    if(!m.devtools_page&&__if_api.devtools!==undefined){stash.devtools=__if_api.devtools;delete __if_api.devtools;}\n    if(!m.action&&!m.browser_action&&!m.page_action&&__if_api.action!==undefined){stash.action=__if_api.action;delete __if_api.action;}\n    if(!m.browser_action&&__if_api.browserAction!==undefined){stash.browserAction=__if_api.browserAction;delete __if_api.browserAction;}\n    if(!m.page_action&&__if_api.pageAction!==undefined){stash.pageAction=__if_api.pageAction;delete __if_api.pageAction;}\n    if(!m.sidebar_action&&__if_api.sidebarAction!==undefined){stash.sidebarAction=__if_api.sidebarAction;delete __if_api.sidebarAction;}\n  }\n  __if_restore_api_for_permissions=function(grantedPerms){applyGates(grantedPerms);};\n  applyGates(__if_api.permissions._granted().permissions);\n})();\n" ++
    "var __if_slot_rev = {};\nfunction __if_slot_load(name, fallback) {\n  try {\n    var raw = __if_ext_state_get(name);\n    if (!raw) { __if_slot_rev[name] = 0; return __if_clone(fallback); }\n    var nl = raw.indexOf(\"\\n\");\n    if (nl < 0) { __if_slot_rev[name] = -1; return __if_clone(fallback); }\n    var revText = raw.slice(0, nl);\n    if (!/^(0|[1-9][0-9]*)$/.test(revText)) { __if_slot_rev[name] = -1; return __if_clone(fallback); }\n    var revNum = Number(revText);\n    if (!isFinite(revNum) || revNum > 9007199254740991) { __if_slot_rev[name] = -1; return __if_clone(fallback); }\n    __if_slot_rev[name] = revNum;\n    return JSON.parse(raw.slice(nl + 1));\n  } catch (e) {\n    __if_slot_rev[name] = -1;\n    __if_ext_warn(\"chrome state slot \" + name + \" could not be parsed; using fallback\");\n    return __if_clone(fallback);\n  }\n}\nfunction __if_slot_commit(name, value) {\n  var rev = __if_slot_rev[name];\n  if (typeof rev !== \"number\" || rev < 0) {\n    __if_ext_warn(\"chrome state slot \" + name + \" is unreadable; refusing to overwrite it\");\n    return false;\n  }\n  var rc = null;\n" ++
    "  try { rc = __if_ext_state_set(name, JSON.stringify(value), String(rev)); } catch (e) { return false; }\n  if (rc && rc.indexOf(\"ok:\") === 0) {\n    var okRevText = rc.slice(3);\n    if (!/^(0|[1-9][0-9]*)$/.test(okRevText) || Number(okRevText) > 9007199254740991) return false;\n    __if_slot_rev[name] = Number(okRevText);\n    return true;\n  }\n  if (rc && rc.indexOf(\"conflict:\") === 0) {\n    __if_ext_warn(\"chrome state conflict on \" + name + \" (host state changed underneath; reloaded)\");\n    __if_slot_load(name, value);\n  }\n  return false;\n}\n" ++
    "function __if_wrap_commit(obj, name, slot, getState, setState, syncReturn) {\n  if (!obj || typeof obj[name] !== \"function\") return;\n  var orig = obj[name];\n  obj[name] = function () {\n    var args = Array.prototype.slice.call(arguments);\n    var userCb = null;\n    var cbIdx = -1;\n    for (var i = 0; i < args.length; i++) {\n" ++
    "      if (typeof args[i] === \"function\") { userCb = args[i]; cbIdx = i; break; }\n    }\n    setState(__if_slot_load(slot, getState()));\n    var before = __if_clone(getState());\n    var captured = false;\n    var capturedValue;\n    var capturedErr = null;\n    function intercept(v) {\n" ++
    "      captured = true;\n      capturedValue = v;\n      if (__if_api.runtime.lastError && __if_api.runtime.lastError.message) {\n        capturedErr = __if_api.runtime.lastError.message;\n      }\n    }\n    if (cbIdx >= 0) { args[cbIdx] = intercept; } else { args.push(intercept); }\n    var result;\n" ++
    "    try {\n      result = orig.apply(obj, args);\n    } catch (e) {\n      setState(before);\n      throw e;\n    }\n    function finish(value, errMsg) {\n      if (!errMsg) {\n" ++
    "        if (!__if_slot_commit(slot, getState())) {\n          setState(__if_slot_load(slot, before));\n          errMsg = \"Failed to commit \" + slot + \" state\";\n        }\n      } else {\n        setState(before);\n      }\n      if (userCb) {\n" ++
    "        if (errMsg) {\n          __if_api.runtime.lastError = { message: errMsg };\n          try { userCb(undefined); } finally { __if_api.runtime.lastError = undefined; }\n        } else {\n          userCb(value);\n        }\n      }\n      if (syncReturn) return result;\n" ++
    "      if (errMsg) return __if_fail([], errMsg);\n      return __if_promise(value);\n    }\n    if (captured) return finish(capturedValue, capturedErr);\n    if (result && typeof result.then === \"function\") {\n      return result.then(function (v) { return finish(v, null); }, function (e) {\n        return finish(undefined, String((e && e.message) || e));\n      });\n" ++
    "    }\n    return finish(result, null);\n  };\n}\n(function () {\n  var slotPerms = __if_slot_load(\"permissions\", null);\n  if (slotPerms && Array.isArray(slotPerms.permissions) && Array.isArray(slotPerms.origins)) {\n    __if_state.permissions = slotPerms;\n" ++
    "    if (typeof __if_restore_api_for_permissions === \"function\") {\n      __if_restore_api_for_permissions(slotPerms.permissions);\n    }\n  } else {\n    __if_slot_commit(\"permissions\", __if_api.permissions._granted());\n  }\n  __if_api.permissions.request = function (perms, cb) {\n    var m = __if_manifest();\n" ++
    "    var list = (perms && perms.permissions) || [];\n    var origins = (perms && perms.origins) || [];\n    if (!Array.isArray(list) || !Array.isArray(origins)) {\n      return __if_fail(arguments, \"Invalid argument: permissions and origins must be arrays\");\n    }\n    if (list.length === 0 && origins.length === 0) {\n      __if_api.runtime.lastError = { message: \"At least one permission or origin is required.\" };\n      return __if_cb(arguments, false);\n" ++
    "    }\n    var granted = __if_api.permissions._granted();\n    var allGranted = true;\n    list.forEach(function (p) { if (granted.permissions.indexOf(p) < 0) allGranted = false; });\n    origins.forEach(function (o) {\n      var hit = false;\n      granted.origins.forEach(function (g) { if (__if_pattern_contains(g, o)) hit = true; });\n      if (!hit) allGranted = false;\n" ++
    "    });\n    if (allGranted) {\n      __if_api.runtime.lastError = undefined;\n      return __if_cb(arguments, true);\n    }\n    var optP = (m.optional_permissions || []).filter(function (p) { return !__if_is_host_pattern(p); });\n    var optO = (m.optional_host_permissions || []).slice();\n    if (m.manifest_version < 3) {\n" ++
    "      (m.optional_permissions || []).forEach(function (p) { if (__if_is_host_pattern(p)) optO.push(p); });\n    }\n    if (m.manifest_version >= 3 && __if_is_gecko_or_safari(m)) {\n      (m.host_permissions || []).forEach(function (p) { if (optO.indexOf(p) < 0) optO.push(p); });\n    }\n    var allowed = true;\n    list.forEach(function (p) {\n      if (granted.permissions.indexOf(p) < 0 && optP.indexOf(p) < 0) allowed = false;\n" ++
    "    });\n    origins.forEach(function (o) {\n      var hit = false;\n      optO.forEach(function (g) { if (__if_pattern_contains(g, o)) hit = true; });\n      var already = false;\n      granted.origins.forEach(function (g) { if (__if_pattern_contains(g, o)) already = true; });\n      if (!hit && !already) allowed = false;\n    });\n" ++
    "    if (!allowed) {\n      __if_api.runtime.lastError = { message: \"Only permissions specified in the manifest may be requested.\" };\n      return __if_cb(arguments, false);\n    }\n    var requestArgs = arguments;\n    var requestCb = null;\n    for (var rci = 0; rci < requestArgs.length; rci++) {\n      if (typeof requestArgs[rci] === \"function\") requestCb = requestArgs[rci];\n    }\n    function finishVerdict(verdict) {\n      function done(result) {\n        if (requestCb) requestCb(result);\n        return result;\n      }\n      if (verdict === \"granted\") {\n        var current = __if_slot_load(\"permissions\", granted);\n        if (!__if_is_plain_object(current) || !Array.isArray(current.permissions) || !Array.isArray(current.origins)) {\n          current = __if_clone(granted);\n        }\n        var next = __if_clone(current);\n        list.forEach(function (p) { if (next.permissions.indexOf(p) < 0) next.permissions.push(p); });\n        origins.forEach(function (o) { if (next.origins.indexOf(o) < 0) next.origins.push(o); });\n        __if_state.permissions = next;\n        if (!__if_slot_commit(\"permissions\", next)) {\n          __if_state.permissions = __if_slot_load(\"permissions\", granted);\n          __if_api.runtime.lastError = { message: \"Failed to commit permissions state\" };\n          return done(false);\n        }\n        if (typeof __if_restore_api_for_permissions === \"function\") {\n          __if_restore_api_for_permissions(next.permissions);\n        }\n        if (__if_api.permissions.onAdded) {\n          __if_api.permissions.onAdded._fire({ permissions: list.slice(), origins: origins.slice() });\n        }\n        __if_api.runtime.lastError = undefined;\n        return done(true);\n      }\n      if (verdict === \"denied\") {\n        __if_api.runtime.lastError = { message: \"Permission request was denied.\" };\n        return done(false);\n      }\n      __if_ext_warn(\"chrome.permissions.request (no user prompt available; not granted)\");\n      __if_api.runtime.lastError = { message: \"Permission prompt is not available in this browser.\" };\n      return done(false);\n    }\n    var verdict = \"\";\n    try { verdict = __if_ext_permission_prompt(JSON.stringify({ permissions: list, origins: origins })); } catch (e) { verdict = \"\"; }\n    if (typeof verdict === \"string\" && verdict.indexOf(\"pending:\") === 0) {\n      var deferred = __if_deferred();\n      var bridgeId = verdict.slice(8);\n      var registered = __if_bridge_register(bridgeId, function (env) {\n        var v = \"\";\n        if (env && env.ok) v = env.granted ? \"granted\" : \"denied\";\n        try { deferred.resolve(finishVerdict(v)); } catch (e) {\n          __if_api.runtime.lastError = { message: \"Permission request failed.\" };\n          deferred.resolve(false);\n        }\n      });\n      if (!registered) return __if_promise(finishVerdict(\"\"));\n      return deferred.promise;\n    }\n    return __if_promise(finishVerdict(verdict));\n  };\n" ++
    "  var origRemove = __if_api.permissions.remove;\n  __if_api.permissions.remove = function (perms, cb) {\n    __if_state.permissions = __if_slot_load(\"permissions\", __if_api.permissions._granted());\n    var before = __if_clone(__if_state.permissions);\n    var userCb = null;\n    for (var i = 0; i < arguments.length; i++) {\n      if (typeof arguments[i] === \"function\") userCb = arguments[i];\n    }\n" ++
    "    var captured = false;\n    var capturedValue;\n    var capturedErr = null;\n    var result = origRemove.call(__if_api.permissions, perms, function (v) {\n      captured = true;\n      capturedValue = v;\n      if (__if_api.runtime.lastError && __if_api.runtime.lastError.message) {\n        capturedErr = __if_api.runtime.lastError.message;\n" ++
    "      }\n    });\n    function finish() {\n      var errMsg = capturedErr;\n      if (!errMsg && capturedValue) {\n        if (!__if_slot_commit(\"permissions\", __if_state.permissions)) {\n          __if_state.permissions = __if_slot_load(\"permissions\", before);\n          errMsg = \"Failed to commit permissions state\";\n" ++
    "          capturedValue = false;\n        } else if (typeof __if_restore_api_for_permissions === \"function\") {\n          __if_restore_api_for_permissions(__if_state.permissions.permissions);\n        }\n      } else if (errMsg) {\n        __if_state.permissions = before;\n      }\n      if (userCb) {\n" ++
    "        if (errMsg) {\n          __if_api.runtime.lastError = { message: errMsg };\n          try { userCb(capturedValue); } finally { __if_api.runtime.lastError = undefined; }\n        } else {\n          userCb(capturedValue);\n        }\n      }\n      if (errMsg) return __if_fail([], errMsg);\n" ++
    "      return __if_promise(capturedValue);\n    }\n    if (captured) return finish();\n    if (result && typeof result.then === \"function\") return result.then(finish, finish);\n    return finish();\n  };\n})();\n(function () {\n" ++
    "  if (!__if_api.storage) return;\n  function slotArea(name, slot, quotaTotal, quotaItem, maxItems) {\n    function all() { return __if_slot_load(slot, {}); }\n    function reserveSyncWrite() {\n      if (name !== \"sync\") return null;\n      for (var attempt = 0; attempt < 3; attempt++) {\n        var meta = __if_slot_load(\"storageSyncMeta\", { times: [] });\n        if (!__if_is_plain_object(meta) || !Array.isArray(meta.times)) return \"storage write failed\";\n        var now = Date.now();\n        var rawTimes = meta.times.length > 10000 ? meta.times.slice(meta.times.length - 10000) : meta.times;\n        var times = rawTimes.filter(function (t) { return typeof t === \"number\" && isFinite(t) && t > 0 && t <= now + 60000 && (t > now || now - t < 3600000); });\n        var perMinute = 0;\n        times.forEach(function (t) { if (t <= now && now - t < 60000) perMinute++; });\n        if (perMinute >= 120) return \"MAX_WRITE_OPERATIONS_PER_MINUTE quota exceeded\";\n        if (times.length >= 1800) return \"MAX_WRITE_OPERATIONS_PER_HOUR quota exceeded\";\n        times.push(now);\n        if (__if_slot_commit(\"storageSyncMeta\", { times: times })) return null;\n      }\n      return \"storage write failed\";\n    }\n    function byteLen(text) {\n      if (typeof TextEncoder !== \"undefined\") { try { return new TextEncoder().encode(text).length; } catch (e) {} }\n      var n = 0;\n      for (var i = 0; i < text.length; i++) {\n        var code = text.charCodeAt(i);\n        if (code < 128) n += 1;\n        else if (code < 2048) n += 2;\n        else if (code >= 55296 && code <= 56319 && i + 1 < text.length) {\n          var next = text.charCodeAt(i + 1);\n          if (next >= 56320 && next <= 57343) { n += 4; i++; } else n += 3;\n        } else n += 3;\n      }\n      return n;\n    }\n    function accessDenied() {\n      if (name !== \"session\") return false;\n      if (area._accessLevel === \"TRUSTED_AND_UNTRUSTED_CONTEXTS\") return false;\n      return __if_api.tabs === undefined;\n    }\n" ++
    "    var area = {\n      get: function (key, cb) {\n        if (accessDenied()) return __if_fail(arguments, \"Access to storage.session is not allowed from this context\");\n        var data = all();\n        var result = {};\n        if (key === null || key === undefined) { result = data; }\n        else if (typeof key === \"string\") { if (__if_has(data, key)) __if_set_own(result, key, data[key]); }\n        else if (Array.isArray(key)) {\n          if (key.length > 100000 || key.some(function (k) { return typeof k !== \"string\"; })) return __if_fail(arguments, \"Invalid argument: keys must be strings\");\n          key.forEach(function (k) { if (__if_has(data, k)) __if_set_own(result, k, data[k]); });\n        }\n        else if (typeof key === \"object\") { Object.keys(key).forEach(function (k) { __if_set_own(result, k, __if_has(data, k) ? data[k] : __if_clone(key[k])); }); }\n        else { return __if_fail(arguments, \"Invalid argument: key must be a string, array, object or null\"); }\n        __if_api.runtime.lastError = undefined;\n        return __if_cb(arguments, result);\n      },\n      set: function (obj, cb) {\n        if (accessDenied()) return __if_fail(arguments, \"Access to storage.session is not allowed from this context\");\n        if (!obj || typeof obj !== \"object\" || Array.isArray(obj)) return __if_fail(arguments, \"Invalid argument: items must be an object\");\n" ++
    "        var before = all();\n        if (!__if_is_plain_object(before)) return __if_fail(arguments, \"storage state is corrupted\");\n        var next = __if_clone(before);\n        var keys = Object.keys(obj);\n        if (keys.length > Math.max(maxItems, 4096)) return __if_fail(arguments, \"Invalid argument: too many items\");\n        for (var i = 0; i < keys.length; i++) {\n          var v = obj[keys[i]];\n          if (v === undefined) { delete next[keys[i]]; }\n          else {\n            try { JSON.stringify(v); } catch (e) { return __if_fail(arguments, \"Invalid argument: value is not JSON-serializable\"); }\n" ++
    "            __if_set_own(next, keys[i], __if_clone(v));\n          }\n        }\n        var perms = __if_api.permissions._granted().permissions;\n        if (perms.indexOf(\"unlimitedStorage\") < 0) {\n          if (Object.keys(next).length > maxItems || byteLen(JSON.stringify(next)) > quotaTotal) {\n            return __if_fail(arguments, \"QUOTA_BYTES quota exceeded\");\n          }\n" ++
    "          for (var j = 0; j < keys.length; j++) {\n            if (next[keys[j]] !== undefined && byteLen(keys[j]) + byteLen(JSON.stringify(next[keys[j]])) > quotaItem) {\n              return __if_fail(arguments, \"QUOTA_BYTES_PER_ITEM quota exceeded\");\n            }\n          }\n        }\n        var changes = {};\n        keys.forEach(function (k) {\n          var beforeHas = __if_has(before, k);\n          var nextHas = __if_has(next, k);\n          if (beforeHas !== nextHas || JSON.stringify(before[k]) !== JSON.stringify(next[k])) {\n            __if_set_own(changes, k, {});\n            if (beforeHas) changes[k].oldValue = before[k];\n            if (nextHas) changes[k].newValue = next[k];\n          }\n        });\n        if (Object.keys(changes).length === 0) {\n          __if_api.runtime.lastError = undefined;\n          return __if_cb(arguments, undefined);\n        }\n        var writeErr = reserveSyncWrite();\n        if (writeErr) return __if_fail(arguments, writeErr);\n        if (!__if_slot_commit(slot, next)) return __if_fail(arguments, \"storage write failed\");\n        __if_api.storage.onChanged._fire(changes, name);\n        __if_api.runtime.lastError = undefined;\n        return __if_cb(arguments, undefined);\n      },\n      remove: function (key, cb) {\n" ++
    "        if (accessDenied()) return __if_fail(arguments, \"Access to storage.session is not allowed from this context\");\n        var keys = Array.isArray(key) ? key : [key];\n        if (keys.length > 100000 || keys.some(function (k) { return typeof k !== \"string\"; })) return __if_fail(arguments, \"Invalid argument: keys must be strings\");\n        var before = all();\n        if (!__if_is_plain_object(before)) return __if_fail(arguments, \"storage state is corrupted\");\n        var next = __if_clone(before);\n        var changes = {};\n        keys.forEach(function (k) {\n          if (__if_has(before, k)) { __if_set_own(changes, k, { oldValue: before[k] }); delete next[k]; }\n        });\n" ++
    "        if (Object.keys(changes).length === 0) {\n          __if_api.runtime.lastError = undefined;\n          return __if_cb(arguments, undefined);\n        }\n        var writeErr2 = reserveSyncWrite();\n        if (writeErr2) return __if_fail(arguments, writeErr2);\n        if (!__if_slot_commit(slot, next)) return __if_fail(arguments, \"storage write failed\");\n        __if_api.storage.onChanged._fire(changes, name);\n        __if_api.runtime.lastError = undefined;\n        return __if_cb(arguments, undefined);\n      },\n      clear: function (cb) {\n        if (accessDenied()) return __if_fail(arguments, \"Access to storage.session is not allowed from this context\");\n        var before = all();\n        var keys = Object.keys(before);\n        if (keys.length === 0) {\n          __if_api.runtime.lastError = undefined;\n          return __if_cb(arguments, undefined);\n" ++
    "        }\n        return area.remove(keys, cb);\n      },\n      getBytesInUse: function (key, cb) {\n        if (accessDenied()) return __if_fail(arguments, \"Access to storage.session is not allowed from this context\");\n        var data = all();\n        var total = 0;\n        var keys = (key === null || key === undefined || typeof key === \"function\") ? Object.keys(data) : (Array.isArray(key) ? key : [key]);\n        if (keys.length > 100000 || keys.some(function (k) { return typeof k !== \"string\"; })) return __if_fail(arguments, \"Invalid argument: keys must be strings\");\n        keys.forEach(function (k) {\n          if (__if_has(data, k)) total += byteLen(k) + byteLen(JSON.stringify(data[k]));\n        });\n        return __if_cb(arguments, total);\n      },\n      getKeys: function (cb) {\n        if (accessDenied()) return __if_fail(arguments, \"Access to storage.session is not allowed from this context\");\n        return __if_cb(arguments, Object.keys(all()));\n      },\n      setAccessLevel: function (opts, cb) {\n        var level = opts && opts.accessLevel;\n        if (level !== \"TRUSTED_CONTEXTS\" && level !== \"TRUSTED_AND_UNTRUSTED_CONTEXTS\") {\n          return __if_fail(arguments, \"Invalid argument: accessLevel is invalid\");\n        }\n        if (name !== \"session\") __if_ext_warn(\"chrome.storage.\" + name + \".setAccessLevel (session access level only; stored only)\");\n        area._accessLevel = level;\n        return __if_cb(arguments, undefined);\n      }\n    };\n    area.QUOTA_BYTES = quotaTotal;\n    if (name === \"sync\") {\n" ++
    "      area.QUOTA_BYTES_PER_ITEM = 8192;\n      area.MAX_ITEMS = 512;\n      area.MAX_WRITE_OPERATIONS_PER_HOUR = 1800;\n      area.MAX_WRITE_OPERATIONS_PER_MINUTE = 120;\n    }\n    return area;\n  }\n  __if_api.storage.sync = slotArea(\"sync\", \"storageSync\", 102400, 8192, 512);\n" ++
    "  __if_api.storage.session = slotArea(\"session\", \"storageSession\", 10485760, 10485760, 100000);\n})();\n(function () {\n  if (!__if_api.alarms) return;\n  __if_state.alarms = __if_slot_load(\"alarms\", {});\n  if (!__if_is_plain_object(__if_state.alarms)) __if_state.alarms = {};\n  var alarmLoadCount = 0;\n  Object.keys(__if_state.alarms).forEach(function (name) {\n    var entry = __if_state.alarms[name];\n    if (name.length > 1024 || alarmLoadCount >= 500 || !__if_is_plain_object(entry) || typeof entry.scheduledTime !== \"number\" || !isFinite(entry.scheduledTime) || entry.scheduledTime < 0) {\n      delete __if_state.alarms[name];\n    } else {\n      alarmLoadCount++;\n      entry.name = name;\n      if (typeof entry.periodInMinutes !== \"number\" || !isFinite(entry.periodInMinutes) || !(entry.periodInMinutes > 0) || entry.periodInMinutes > 52560000) delete entry.periodInMinutes;\n      else if (entry.periodInMinutes < 0.5) entry.periodInMinutes = 0.5;\n    }\n  });\n  __if_state.alarmTimers = {};\n  function cancelTimer(name) {\n    var id = __if_state.alarmTimers[name];\n" ++
    "    if (id !== undefined && typeof clearTimeout !== \"undefined\") clearTimeout(id);\n    delete __if_state.alarmTimers[name];\n  }\n  function schedule(alarm) {\n    cancelTimer(alarm.name);\n    if (typeof setTimeout === \"undefined\") {\n      __if_ext_warn(\"chrome.alarms (no timer available in this context; alarm stored only)\");\n      return;\n" ++
    "    }\n    var delay = Math.max(0, alarm.scheduledTime - Date.now());\n    if (delay > 2147483647) delay = 2147483647;\n    __if_set_own(__if_state.alarmTimers, alarm.name, setTimeout(function () {\n      delete __if_state.alarmTimers[alarm.name];\n      if (alarm.scheduledTime - Date.now() > 1000) { schedule(alarm); return; }\n      var current = __if_slot_load(\"alarms\", __if_state.alarms);\n      if (!__if_is_plain_object(current)) current = {};\n      __if_state.alarms = current;\n      var live = current[alarm.name];\n" ++
    "      if (!live || live.scheduledTime !== alarm.scheduledTime) return;\n      __if_api.alarms.onAlarm._fire(__if_clone(live));\n      if (live.periodInMinutes) {\n        live.scheduledTime = Date.now() + live.periodInMinutes * 60000;\n        if (__if_slot_commit(\"alarms\", current)) schedule(live);\n      } else {\n        delete current[alarm.name];\n        __if_slot_commit(\"alarms\", current);\n" ++
    "      }\n    }, delay));\n  }\n  Object.keys(__if_state.alarms).forEach(function (name) { schedule(__if_state.alarms[name]); });\n  __if_api.alarms.create = function (name, info, cb) {\n    if (typeof name === \"object\") { info = name; name = \"\"; }\n    name = String(name || \"\");\n    if (name.length > 1024) return __if_fail(arguments, \"Invalid argument: alarm name is too long\");\n    info = info || {};\n" ++
    "    var when = null;\n    if (info.when !== undefined) {\n      if (typeof info.when !== \"number\" || !isFinite(info.when)) return __if_fail(arguments, \"Invalid argument: when must be a number\");\n      when = info.when;\n    } else if (info.delayInMinutes !== undefined) {\n      if (typeof info.delayInMinutes !== \"number\" || !isFinite(info.delayInMinutes) || !(info.delayInMinutes >= 0)) return __if_fail(arguments, \"Invalid argument: delayInMinutes must be a non-negative number\");\n      when = Date.now() + info.delayInMinutes * 60000;\n    } else if (info.periodInMinutes !== undefined) {\n" ++
    "      if (typeof info.periodInMinutes !== \"number\" || !(info.periodInMinutes > 0)) return __if_fail(arguments, \"Invalid argument: periodInMinutes must be a positive number\");\n      when = Date.now() + info.periodInMinutes * 60000;\n    } else {\n      return __if_fail(arguments, \"Invalid argument: when, delayInMinutes or periodInMinutes is required\");\n    }\n    var period = info.periodInMinutes;\n    if (period !== undefined && (typeof period !== \"number\" || !isFinite(period) || !(period > 0))) {\n      return __if_fail(arguments, \"Invalid argument: periodInMinutes must be a positive number\");\n    }\n    if (period !== undefined && period < 0.5) period = 0.5;\n    __if_state.alarms = __if_slot_load(\"alarms\", __if_state.alarms);\n    if (!__if_has(__if_state.alarms, name) && Object.keys(__if_state.alarms).length >= 500) {\n      return __if_fail(arguments, \"Too many alarms\");\n    }\n    var before = __if_clone(__if_state.alarms);\n    if (!isFinite(when)) return __if_fail(arguments, \"Invalid argument: alarm time is out of range\");\n    var alarm = { name: name, scheduledTime: when, periodInMinutes: period };\n    __if_set_own(__if_state.alarms, name, alarm);\n    if (!__if_slot_commit(\"alarms\", __if_state.alarms)) {\n      __if_state.alarms = __if_slot_load(\"alarms\", before);\n" ++
    "      return __if_fail(arguments, \"Failed to commit alarms state\");\n    }\n    schedule(alarm);\n    __if_api.runtime.lastError = undefined;\n    return __if_cb(arguments, undefined);\n  };\n  __if_api.alarms.get = function (name, cb) {\n    if (typeof name === \"function\") { cb = name; name = \"\"; }\n" ++
    "    __if_state.alarms = __if_slot_load(\"alarms\", __if_state.alarms);\n    var alarmName = String(name || \"\");\n    return __if_cb(arguments, __if_has(__if_state.alarms, alarmName) ? __if_clone(__if_state.alarms[alarmName]) : undefined);\n  };\n  __if_api.alarms.getAll = function (cb) {\n    __if_state.alarms = __if_slot_load(\"alarms\", __if_state.alarms);\n    var result = [];\n    Object.keys(__if_state.alarms).forEach(function (name) { result.push(__if_clone(__if_state.alarms[name])); });\n    return __if_cb(arguments, result);\n" ++
    "  };\n  __if_api.alarms.clear = function (name, cb) {\n    if (typeof name === \"function\") { cb = name; name = \"\"; }\n    name = String(name || \"\");\n    __if_state.alarms = __if_slot_load(\"alarms\", __if_state.alarms);\n    var existed = __if_has(__if_state.alarms, name);\n    if (!existed) return __if_cb(arguments, false);\n    var before = __if_clone(__if_state.alarms);\n" ++
    "    delete __if_state.alarms[name];\n    if (!__if_slot_commit(\"alarms\", __if_state.alarms)) {\n      __if_state.alarms = __if_slot_load(\"alarms\", before);\n      return __if_fail(arguments, \"Failed to commit alarms state\");\n    }\n    cancelTimer(name);\n    return __if_cb(arguments, true);\n  };\n" ++
    "  __if_api.alarms.clearAll = function (cb) {\n    __if_state.alarms = __if_slot_load(\"alarms\", __if_state.alarms);\n    var existed = Object.keys(__if_state.alarms).length > 0;\n    if (!existed) return __if_cb(arguments, false);\n    var before = __if_clone(__if_state.alarms);\n    __if_state.alarms = {};\n    if (!__if_slot_commit(\"alarms\", __if_state.alarms)) {\n      __if_state.alarms = __if_slot_load(\"alarms\", before);\n" ++
    "      return __if_fail(arguments, \"Failed to commit alarms state\");\n    }\n    Object.keys(__if_state.alarmTimers).forEach(cancelTimer);\n    return __if_cb(arguments, true);\n  };\n})();\n(function () {\n  var menus = __if_api.contextMenus;\n" ++
    "  if (!menus) return;\n  function serializableMenus(source) {\n    var out = {};\n    Object.keys(source).forEach(function (id) {\n      var copy = {};\n      Object.keys(source[id] || {}).forEach(function (k) {\n        if (typeof source[id][k] !== \"function\") copy[k] = __if_clone(source[id][k]);\n      });\n" ++
    "      out[id] = copy;\n    });\n    return out;\n  }\n  function getMenus() { return serializableMenus(__if_state.menus); }\n  function setMenus(value) {\n    var onclick = {};\n    Object.keys(__if_state.menus).forEach(function (id) {\n" ++
    "      if (__if_state.menus[id] && typeof __if_state.menus[id].onclick === \"function\") {\n        onclick[id] = __if_state.menus[id].onclick;\n      }\n    });\n    __if_state.menus = value || {};\n    Object.keys(onclick).forEach(function (id) {\n      if (__if_state.menus[id]) __if_state.menus[id].onclick = onclick[id];\n    });\n" ++
    "  }\n  setMenus(__if_slot_load(\"menus\", {}));\n  __if_wrap_commit(menus, \"create\", \"menus\", getMenus, setMenus, true);\n  __if_wrap_commit(menus, \"update\", \"menus\", getMenus, setMenus, false);\n  __if_wrap_commit(menus, \"remove\", \"menus\", getMenus, setMenus, false);\n  if (typeof menus.removeAll === \"function\") {\n    __if_wrap_commit(menus, \"removeAll\", \"menus\", getMenus, setMenus, false);\n  }\n" ++
    "})();\n(function () {\n  var state = __if_slot_load(\"action\", { global: {}, tabs: {} });\n  if (!state.global) state.global = {};\n  if (!state.tabs) state.tabs = {};\n  function reload() {\n    state = __if_slot_load(\"action\", state);\n    if (!state.global) state.global = {};\n" ++
    "    if (!state.tabs) state.tabs = {};\n    return state;\n  }\n  function bucket(tabId, create) {\n    if (tabId === undefined || tabId === null || tabId < 0) return state.global;\n    var key = String(tabId);\n    if (!state.tabs[key] && create) state.tabs[key] = {};\n    return state.tabs[key] || {};\n" ++
    "  }\n  function field(tabId, name, fallback) {\n    reload();\n    var perTab = bucket(tabId, false);\n    if (perTab[name] !== undefined) return perTab[name];\n    if (state.global[name] !== undefined) return state.global[name];\n    return fallback;\n  }\n" ++
    "  function commit(args, tabId, name, value) {\n    reload();\n    var before = __if_clone(state);\n    bucket(tabId, true)[name] = value;\n    __if_ext_warn(\"chrome.action (toolbar display requires host wiring; state stored)\");\n    if (!__if_slot_commit(\"action\", state)) {\n      state = __if_slot_load(\"action\", before);\n      return __if_fail(args, \"Failed to commit action state\");\n" ++
    "    }\n    __if_api.runtime.lastError = undefined;\n    return __if_cb(args, undefined);\n  }\n  function tabIdOf(opts) {\n    if (opts && typeof opts === \"object\") return opts.tabId;\n    if (typeof opts === \"number\") return opts;\n    return undefined;\n" ++
    "  }\n  function validTabId(tabId) {\n    return tabId === undefined || tabId === null || (Number.isInteger(tabId) && tabId >= 0);\n  }\n  [\"action\", \"browserAction\", \"pageAction\", \"sidebarAction\"].forEach(function (ns) {\n    var api = __if_api[ns];\n    if (!api) return;\n    api.setBadgeText = function (opts, cb) {\n" ++
    "      if (!opts || typeof opts.text !== \"string\") return __if_fail(arguments, \"Invalid argument: text must be a string\");\n      if (!validTabId(opts.tabId)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      return commit(arguments, opts.tabId, \"badgeText\", opts.text);\n    };\n    api.getBadgeText = function (opts, cb) { return __if_cb(arguments, field(tabIdOf(opts), \"badgeText\", \"\")); };\n    api.setBadgeBackgroundColor = function (opts, cb) {\n      var color = opts && opts.color;\n      var ok = typeof color === \"string\" || (Array.isArray(color) && color.length === 4 && color.every(function (v) { return Number.isInteger(v) && v >= 0 && v <= 255; }));\n" ++
    "      if (!ok) return __if_fail(arguments, \"Invalid argument: color is invalid\");\n      if (!validTabId(opts.tabId)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      return commit(arguments, opts.tabId, \"badgeColor\", __if_clone(color));\n    };\n    api.getBadgeBackgroundColor = function (opts, cb) { return __if_cb(arguments, __if_clone(field(tabIdOf(opts), \"badgeColor\", [0, 0, 0, 0]))); };\n    api.setBadgeTextColor = function (opts, cb) {\n      var color = opts && opts.color;\n      var ok = typeof color === \"string\" || (Array.isArray(color) && color.length === 4 && color.every(function (v) { return Number.isInteger(v) && v >= 0 && v <= 255; }));\n" ++
    "      if (!ok) return __if_fail(arguments, \"Invalid argument: color is invalid\");\n      return commit(arguments, opts.tabId, \"badgeTextColor\", __if_clone(color));\n    };\n    api.getBadgeTextColor = function (opts, cb) { return __if_cb(arguments, __if_clone(field(tabIdOf(opts), \"badgeTextColor\", [255, 255, 255, 255]))); };\n    api.setTitle = function (opts, cb) {\n      if (!opts || typeof opts.title !== \"string\") return __if_fail(arguments, \"Invalid argument: title must be a string\");\n      if (!validTabId(opts.tabId)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      return commit(arguments, opts.tabId, \"title\", opts.title);\n" ++
    "    };\n    api.getTitle = function (opts, cb) {\n      var fallback = \"\";\n      var m = __if_manifest();\n      var decl = m.action || m.browser_action || m.page_action || {};\n      fallback = decl.default_title || m.name || \"\";\n      return __if_cb(arguments, field(tabIdOf(opts), \"title\", fallback));\n    };\n" ++
    "    api.setIcon = function (opts, cb) {\n      if (!opts || (opts.path === undefined && opts.imageData === undefined)) return __if_fail(arguments, \"Invalid argument: path or imageData is required\");\n      if (!validTabId(opts.tabId)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      if (opts.imageData !== undefined) {\n        __if_ext_warn(\"chrome.\" + ns + \".setIcon (imageData is not persisted)\");\n        return commit(arguments, opts.tabId, \"icon\", { imageData: true });\n      }\n      var path = opts.path;\n" ++
    "      var ok = typeof path === \"string\" || (path && typeof path === \"object\" && Object.keys(path).every(function (k) { return typeof path[k] === \"string\"; }));\n      if (!ok) return __if_fail(arguments, \"Invalid argument: path is invalid\");\n      return commit(arguments, opts.tabId, \"icon\", __if_clone(path));\n    };\n    api.setPopup = function (opts, cb) {\n      if (!opts || typeof opts.popup !== \"string\") return __if_fail(arguments, \"Invalid argument: popup must be a string\");\n      if (!validTabId(opts.tabId)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      return commit(arguments, opts.tabId, \"popup\", opts.popup);\n" ++
    "    };\n    api.getPopup = function (opts, cb) {\n      var m = __if_manifest();\n      var decl = m.action || m.browser_action || m.page_action || {};\n      return __if_cb(arguments, field(tabIdOf(opts), \"popup\", decl.default_popup || \"\"));\n    };\n    api.enable = function (tabId, cb) {\n      if (typeof tabId === \"function\") { cb = tabId; tabId = undefined; }\n" ++
    "      if (!validTabId(tabId)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      return commit(arguments, tabId, \"enabled\", true);\n    };\n    api.disable = function (tabId, cb) {\n      if (typeof tabId === \"function\") { cb = tabId; tabId = undefined; }\n      if (!validTabId(tabId)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      return commit(arguments, tabId, \"enabled\", false);\n    };\n" ++
    "    api.isEnabled = function (opts, cb) { return __if_cb(arguments, field(tabIdOf(opts), \"enabled\", true) !== false); };\n    api.getUserSettings = __if_unsupported(\"chrome.\" + ns + \".getUserSettings\");\n  });\n})();\n(function () {\n  var dnr = __if_api.declarativeNetRequest;\n  if (!dnr) return;\n  __if_state.dnrDynamic = __if_slot_load(\"dnrDynamic\", []);\n" ++
    "  __if_state.dnrSession = __if_slot_load(\"dnrSession\", []);\n  __if_state.dnrMatched = __if_slot_load(\"dnrMatched\", []);\n  __if_state.dnrActionOptions = __if_slot_load(\"dnrActionOptions\", {});\n  var m = __if_manifest();\n  var resources = (m.declarative_net_request && m.declarative_net_request.rule_resources) || [];\n  if (!Array.isArray(resources)) resources = [];\n  var cachedStatic = __if_slot_load(\"dnrStatic\", {});\n  var staticSets = {};\n" ++
    "  var totalStatic = 0;\n  var totalRegex = 0;\n  resources.slice(0, 100).forEach(function (resource) {\n    if (!resource || typeof resource.id !== \"string\" || typeof resource.path !== \"string\") return;\n    var text = \"\";\n    try { text = __if_ext_read_file(resource.path); } catch (e) { text = \"\"; }\n    if (!text) {\n      __if_ext_warn(\"chrome.declarativeNetRequest static ruleset \" + resource.id + \" could not be read\");\n" ++
    "      staticSets[resource.id] = Array.isArray(cachedStatic[resource.id]) ? cachedStatic[resource.id] : [];\n      totalStatic += staticSets[resource.id].length;\n      return;\n    }\n    var rules = null;\n    try { rules = JSON.parse(text); } catch (e) { rules = null; }\n    if (!Array.isArray(rules)) {\n      __if_ext_warn(\"chrome.declarativeNetRequest static ruleset \" + resource.id + \" is not a JSON array\");\n" ++
    "      staticSets[resource.id] = [];\n      return;\n    }\n    var ids = {};\n    var valid = true;\n    var regexCount = 0;\n    rules.forEach(function (rule) {\n      if (typeof __if_dnr_validate_rule === \"function\") {\n        if (__if_dnr_validate_rule(rule, ids)) valid = false;\n      } else if (!rule || !Number.isInteger(rule.id) || rule.id < 1 || ids[rule.id]) {\n        valid = false;\n      }\n      if (rule && Number.isInteger(rule.id)) ids[rule.id] = true;\n      if (rule && rule.condition && rule.condition.regexFilter !== undefined) regexCount++;\n    });\n    if (!valid || totalStatic + rules.length > 30000 || totalRegex + regexCount > 1000) {\n" ++
    "      __if_ext_warn(\"chrome.declarativeNetRequest static ruleset \" + resource.id + \" failed validation and was not loaded\");\n      staticSets[resource.id] = [];\n      return;\n    }\n    totalStatic += rules.length;\n    totalRegex += regexCount;\n    staticSets[resource.id] = rules;\n  });\n" ++
    "  if (JSON.stringify(staticSets) !== JSON.stringify(cachedStatic)) {\n    __if_slot_commit(\"dnrStatic\", staticSets);\n  }\n  __if_state.dnrStatic = staticSets;\n  var enabledSlot = __if_slot_load(\"dnrEnabled\", null);\n  if (Array.isArray(enabledSlot)) {\n    __if_state.dnrEnabledRulesets = enabledSlot.filter(function (id) {\n      return resources.some(function (r) { return r && r.id === id; });\n" ++
    "    });\n  } else {\n    __if_state.dnrEnabledRulesets = resources.filter(function (r) { return r && r.enabled !== false; }).map(function (r) { return r.id; }).slice(0, 50);\n    __if_slot_commit(\"dnrEnabled\", __if_state.dnrEnabledRulesets);\n  }\n  __if_wrap_commit(dnr, \"updateDynamicRules\", \"dnrDynamic\",\n    function () { return __if_state.dnrDynamic; },\n    function (v) { __if_state.dnrDynamic = v; }, false);\n" ++
    "  __if_wrap_commit(dnr, \"updateSessionRules\", \"dnrSession\",\n    function () { return __if_state.dnrSession; },\n    function (v) { __if_state.dnrSession = v; }, false);\n  __if_wrap_commit(dnr, \"updateEnabledRulesets\", \"dnrEnabled\",\n    function () { return __if_state.dnrEnabledRulesets; },\n    function (v) { __if_state.dnrEnabledRulesets = v; }, false);\n  __if_wrap_commit(dnr, \"setExtensionActionOptions\", \"dnrActionOptions\",\n    function () { return __if_state.dnrActionOptions; },\n" ++
    "    function (v) { __if_state.dnrActionOptions = v; }, false);\n  var origGetDynamic = dnr.getDynamicRules;\n  dnr.getDynamicRules = function (cb) {\n    __if_state.dnrDynamic = __if_slot_load(\"dnrDynamic\", __if_state.dnrDynamic);\n    return origGetDynamic.call(dnr, cb);\n  };\n  var origGetSession = dnr.getSessionRules;\n  dnr.getSessionRules = function (cb) {\n" ++
    "    __if_state.dnrSession = __if_slot_load(\"dnrSession\", __if_state.dnrSession);\n    return origGetSession.call(dnr, cb);\n  };\n  var origGetEnabled = dnr.getEnabledRulesets;\n  dnr.getEnabledRulesets = function (cb) {\n    var loaded = __if_slot_load(\"dnrEnabled\", __if_state.dnrEnabledRulesets);\n    if (Array.isArray(loaded)) __if_state.dnrEnabledRulesets = loaded;\n    return origGetEnabled.call(dnr, cb);\n" ++
    "  };\n  dnr.getMatchedRules = function (filter, cb) {\n    if (typeof filter === \"function\") { cb = filter; filter = null; }\n    var perms = __if_api.permissions._granted();\n    if (perms.permissions.indexOf(\"declarativeNetRequestFeedback\") < 0 && perms.origins.length === 0) {\n      return __if_fail(arguments, \"declarativeNetRequestFeedback permission or host access is required\");\n    }\n    __if_state.dnrMatched = __if_slot_load(\"dnrMatched\", __if_state.dnrMatched);\n" ++
    "    filter = filter || {};\n    var list = (__if_state.dnrMatched || []).filter(function (entry) {\n      if (filter.tabId !== undefined && entry.tabId !== filter.tabId) return false;\n      if (filter.minTimeStamp !== undefined && entry.timeStamp < filter.minTimeStamp) return false;\n      return true;\n    });\n    return __if_cb(arguments, { rulesMatchedInfo: __if_clone(list) });\n  };\n" ++
    "  if (dnr.onRuleMatchedDebug && typeof dnr.onRuleMatchedDebug.addListener === \"function\") {\n    var origAddDebug = dnr.onRuleMatchedDebug.addListener;\n    dnr.onRuleMatchedDebug.addListener = function (fn) {\n      __if_ext_warn(\"chrome.declarativeNetRequest.onRuleMatchedDebug (requires host network wiring)\");\n      return origAddDebug.call(dnr.onRuleMatchedDebug, fn);\n    };\n  }\n  dnr.MAX_NUMBER_OF_STATIC_RULESETS = 100;\n" ++
    "  dnr.MAX_NUMBER_OF_ENABLED_STATIC_RULESETS = 50;\n})();\n(function () {\n  var rt = __if_api.runtime;\n  rt.onMessageExternal = __if_event();\n  rt.onConnectExternal = __if_event();\n  rt.onUserScriptMessage = __if_event();\n  rt.onUserScriptConnect = __if_event();\n" ++
    "  var origConnect = rt.connect;\n  rt.connect = function () {\n    var port = origConnect.apply(rt, arguments);\n    var listeners = (rt.onConnect && rt.onConnect._listeners) || [];\n    if (listeners.length === 0) {\n      var disconnect = function () { try { port.disconnect(); } catch (e) {} };\n      if (typeof setTimeout !== \"undefined\") setTimeout(disconnect, 0);\n      else if (typeof queueMicrotask !== \"undefined\") queueMicrotask(disconnect);\n" ++
    "      else disconnect();\n    }\n    return port;\n  };\n  rt.getContexts = function (filter, cb) {\n    __if_ext_warn(\"chrome.runtime.getContexts (context list is approximate)\");\n    var m = __if_manifest();\n    var bg = m.background || {};\n" ++
    "    var url = \"\";\n    if (bg.service_worker) url = rt.getURL(bg.service_worker);\n    else if (bg.page) url = rt.getURL(bg.page);\n    else if (Array.isArray(bg.scripts) && bg.scripts.length) url = rt.getURL(\"_generated_background_page.html\");\n    else if (m.background_page) url = rt.getURL(m.background_page);\n    var result = url ? [{ contextType: \"BACKGROUND\", documentUrl: url, frameId: -1, tabId: -1, windowId: -1, incognito: false }] : [];\n    if (filter && Array.isArray(filter.contextTypes) && filter.contextTypes.indexOf(\"BACKGROUND\") < 0) result = [];\n    return __if_cb(arguments, result);\n" ++
    "  };\n  var origSetUninstall = rt.setUninstallURL;\n  rt.setUninstallURL = function (url, cb) {\n    if (typeof url !== \"string\" || (url !== \"\" && !/^https?:\\/\\//.test(url))) {\n      return __if_fail(arguments, \"Invalid argument: url must be an http(s) URL or empty\");\n    }\n    return origSetUninstall.call(rt, url, cb);\n  };\n" ++
    "})();\n(function () {\n  if (__if_api.sidePanel) {\n    var sideState = __if_slot_load(\"sidePanel\", {});\n    __if_state.sidePanel = sideState;\n    __if_api.sidePanel.setOptions = function (opts, cb) {\n      if (!opts || typeof opts !== \"object\") return __if_fail(arguments, \"Invalid argument: options must be an object\");\n      if (opts.path !== undefined && typeof opts.path !== \"string\") return __if_fail(arguments, \"Invalid argument: path must be a string\");\n" ++
    "      if (opts.enabled !== undefined && typeof opts.enabled !== \"boolean\") return __if_fail(arguments, \"Invalid argument: enabled must be a boolean\");\n      if (opts.tabId !== undefined && (!Number.isInteger(opts.tabId) || opts.tabId < 0)) return __if_fail(arguments, \"Invalid argument: tabId is invalid\");\n      sideState = __if_slot_load(\"sidePanel\", sideState);\n      var before = __if_clone(sideState);\n      var key = opts.tabId === undefined ? \"global\" : String(opts.tabId);\n      sideState.options = sideState.options || {};\n      sideState.options[key] = __if_clone(opts);\n      __if_ext_warn(\"chrome.sidePanel (panel display requires host wiring; options stored)\");\n" ++
    "      if (!__if_slot_commit(\"sidePanel\", sideState)) {\n        sideState = __if_slot_load(\"sidePanel\", before);\n        return __if_fail(arguments, \"Failed to commit sidePanel state\");\n      }\n      __if_state.sidePanel = sideState;\n      return __if_cb(arguments, undefined);\n    };\n    __if_api.sidePanel.getOptions = function (opts, cb) {\n" ++
    "      sideState = __if_slot_load(\"sidePanel\", sideState);\n      var key = (opts && opts.tabId !== undefined) ? String(opts.tabId) : \"global\";\n      var stored = (sideState.options && (sideState.options[key] || sideState.options.global)) || null;\n      if (stored) return __if_cb(arguments, __if_clone(stored));\n      var m = __if_manifest();\n      var decl = m.side_panel || {};\n      return __if_cb(arguments, { enabled: true, path: decl.default_path || \"\" });\n    };\n" ++
    "    __if_api.sidePanel.setPanelBehavior = function (behavior, cb) {\n      if (!behavior || typeof behavior.openPanelOnActionClick !== \"boolean\") {\n        return __if_fail(arguments, \"Invalid argument: openPanelOnActionClick must be a boolean\");\n      }\n      sideState = __if_slot_load(\"sidePanel\", sideState);\n      var before = __if_clone(sideState);\n      sideState.behavior = __if_clone(behavior);\n      __if_ext_warn(\"chrome.sidePanel (panel display requires host wiring; behavior stored)\");\n" ++
    "      if (!__if_slot_commit(\"sidePanel\", sideState)) {\n        sideState = __if_slot_load(\"sidePanel\", before);\n        return __if_fail(arguments, \"Failed to commit sidePanel state\");\n      }\n      __if_state.sidePanel = sideState;\n      return __if_cb(arguments, undefined);\n    };\n    __if_api.sidePanel.getPanelBehavior = function (cb) {\n" ++
    "      sideState = __if_slot_load(\"sidePanel\", sideState);\n      return __if_cb(arguments, __if_clone(sideState.behavior || { openPanelOnActionClick: false }));\n    };\n  }\n  if (__if_api.omnibox) {\n    var omniboxState = __if_slot_load(\"omnibox\", {});\n    __if_state.omniboxDefault = omniboxState.defaultSuggestion || \"\";\n    __if_api.omnibox.setDefaultSuggestion = function (suggestion) {\n" ++
    "      if (!suggestion || typeof suggestion.description !== \"string\" || suggestion.description.length === 0) {\n        throw new TypeError(\"Invalid argument: description is required\");\n      }\n      omniboxState = __if_slot_load(\"omnibox\", omniboxState);\n      omniboxState.defaultSuggestion = suggestion.description;\n      __if_state.omniboxDefault = suggestion.description;\n      __if_ext_warn(\"chrome.omnibox (address bar display requires host wiring; suggestion stored)\");\n      __if_slot_commit(\"omnibox\", omniboxState);\n" ++
    "    };\n  }\n  if (__if_api.commands) {\n    var commandShortcuts = __if_slot_load(\"commands\", []);\n    var origGetAll = __if_api.commands.getAll;\n    __if_api.commands.getAll = function (cb) {\n      commandShortcuts = __if_slot_load(\"commands\", commandShortcuts);\n      var userCb = null;\n" ++
    "      for (var i = 0; i < arguments.length; i++) {\n        if (typeof arguments[i] === \"function\") userCb = arguments[i];\n      }\n      var captured;\n      var result = origGetAll.call(__if_api.commands, function (v) { captured = v; });\n      function applyShortcuts(list) {\n        (list || []).forEach(function (command) {\n          commandShortcuts.forEach(function (entry) {\n" ++
    "            if (entry.name === command.name) command.shortcut = entry.shortcut;\n          });\n        });\n        return list;\n      }\n      if (captured !== undefined) {\n        var value = applyShortcuts(captured);\n        if (userCb) userCb(value);\n" ++
    "        return __if_promise(value);\n      }\n      if (result && typeof result.then === \"function\") {\n        return result.then(function (v) {\n          var value = applyShortcuts(v);\n          if (userCb) userCb(value);\n          return value;\n        });\n" ++
    "      }\n      return result;\n    };\n    __if_api.commands.update = function (command, cb) {\n      if (!command || typeof command.name !== \"string\") return __if_fail(arguments, \"Invalid argument: name is required\");\n      var m = __if_manifest();\n      if (!m.commands || !m.commands[command.name]) return __if_fail(arguments, \"Invalid argument: unknown command\");\n      if (command.shortcut !== undefined && typeof command.shortcut !== \"string\") return __if_fail(arguments, \"Invalid argument: shortcut must be a string\");\n" ++
    "      commandShortcuts = __if_slot_load(\"commands\", commandShortcuts);\n      var before = __if_clone(commandShortcuts);\n      var found = false;\n      commandShortcuts.forEach(function (entry) {\n        if (entry.name === command.name) { entry.shortcut = command.shortcut || \"\"; found = true; }\n      });\n      if (!found) commandShortcuts.push({ name: command.name, shortcut: command.shortcut || \"\" });\n      __if_ext_warn(\"chrome.commands.update (shortcut registration requires host wiring; stored)\");\n" ++
    "      if (!__if_slot_commit(\"commands\", commandShortcuts)) {\n        commandShortcuts = __if_slot_load(\"commands\", before);\n        return __if_fail(arguments, \"Failed to commit commands state\");\n      }\n      return __if_cb(arguments, undefined);\n    };\n    __if_api.commands.reset = function (name, cb) {\n      commandShortcuts = __if_slot_load(\"commands\", commandShortcuts);\n" ++
    "      var before = __if_clone(commandShortcuts);\n      commandShortcuts = commandShortcuts.filter(function (entry) { return entry.name !== name; });\n      if (!__if_slot_commit(\"commands\", commandShortcuts)) {\n        commandShortcuts = __if_slot_load(\"commands\", before);\n        return __if_fail(arguments, \"Failed to commit commands state\");\n      }\n      return __if_cb(arguments, undefined);\n    };\n" ++
    "  }\n  if (__if_api.devtools && __if_api.devtools.inspectedWindow) {\n    __if_api.devtools.inspectedWindow.tabId = -1;\n  }\n  if (__if_api.offscreen) {\n    __if_api.offscreen.Reason = {\n      TESTING: \"TESTING\", AUDIO_PLAYBACK: \"AUDIO_PLAYBACK\", IFRAME_SCRIPTING: \"IFRAME_SCRIPTING\",\n      DOM_SCRAPING: \"DOM_SCRAPING\", BLOBS: \"BLOBS\", DOM_PARSER: \"DOM_PARSER\",\n" ++
    "      USER_MEDIA: \"USER_MEDIA\", DISPLAY_MEDIA: \"DISPLAY_MEDIA\", WEB_RTC: \"WEB_RTC\",\n      CLIPBOARD: \"CLIPBOARD\", LOCAL_STORAGE: \"LOCAL_STORAGE\", WORKERS: \"WORKERS\",\n      BATTERY_STATUS: \"BATTERY_STATUS\", MATCH_MEDIA: \"MATCH_MEDIA\", GEOLOCATION: \"GEOLOCATION\"\n    };\n  }\n  if (__if_api.extension) {\n    __if_api.extension.getViews = function (fetchProperties) {\n      __if_ext_warn(\"chrome.extension.getViews (no extension views are tracked)\");\n" ++
    "      return [];\n    };\n  }\n  if (__if_api.tts) {\n    var origGetVoices = __if_api.tts.getVoices;\n    __if_api.tts.getVoices = function (cb) {\n      __if_ext_warn(\"chrome.tts.getVoices (no speech host)\");\n      return origGetVoices.call(__if_api.tts, cb);\n" ++
    "    };\n    var origIsSpeaking = __if_api.tts.isSpeaking;\n    __if_api.tts.isSpeaking = function (cb) {\n      __if_ext_warn(\"chrome.tts.isSpeaking (no speech host)\");\n      return origIsSpeaking.call(__if_api.tts, cb);\n    };\n  }\n  if (__if_api.identity) {\n" ++
    "    var origGetAccounts = __if_api.identity.getAccounts;\n    __if_api.identity.getAccounts = function (cb) {\n      __if_ext_warn(\"chrome.identity.getAccounts (no account host)\");\n      return origGetAccounts.call(__if_api.identity, cb);\n    };\n    var origProfile = __if_api.identity.getProfileUserInfo;\n    __if_api.identity.getProfileUserInfo = function (opts, cb) {\n      __if_ext_warn(\"chrome.identity.getProfileUserInfo (no account host)\");\n" ++
    "      return origProfile.apply(__if_api.identity, arguments);\n    };\n  }\n  var hostEvents = {\n    tabs: [\"onCreated\", \"onUpdated\", \"onRemoved\", \"onActivated\", \"onMoved\", \"onAttached\", \"onDetached\", \"onHighlighted\", \"onReplaced\", \"onZoomChange\"],\n    windows: [\"onCreated\", \"onRemoved\", \"onFocusChanged\", \"onBoundsChanged\"],\n    cookies: [\"onChanged\"],\n    downloads: [\"onCreated\", \"onChanged\", \"onDeterminingFilename\", \"onErased\"],\n" ++
    "    history: [\"onVisited\", \"onVisitRemoved\"],\n    bookmarks: [\"onCreated\", \"onRemoved\", \"onChanged\", \"onMoved\", \"onChildrenReordered\", \"onImportBegan\", \"onImportEnded\"],\n    contextMenus: [\"onClicked\"],\n    menus: [\"onClicked\"],\n    commands: [\"onCommand\"],\n    omnibox: [\"onInputStarted\", \"onInputChanged\", \"onInputEntered\", \"onInputCancelled\"],\n    sessions: [\"onChanged\"],\n    tabGroups: [\"onCreated\", \"onUpdated\", \"onMoved\", \"onRemoved\"],\n" ++
    "    readingList: [\"onEntryAdded\", \"onEntryRemoved\", \"onEntryUpdated\"],\n    notifications: [\"onClicked\", \"onClosed\", \"onButtonClicked\", \"onPermissionLevelChanged\", \"onShowSettings\"],\n    webNavigation: [\"onBeforeNavigate\", \"onCommitted\", \"onDOMContentLoaded\", \"onCompleted\", \"onErrorOccurred\", \"onCreatedNavigationTarget\", \"onReferenceFragmentUpdated\", \"onTabReplaced\", \"onHistoryStateUpdated\"],\n    idle: [\"onStateChanged\"],\n    runtime: [\"onInstalled\", \"onStartup\", \"onSuspend\", \"onSuspendCanceled\", \"onUpdateAvailable\", \"onBrowserUpdateAvailable\", \"onRestartRequired\"]\n  };\n  Object.keys(hostEvents).forEach(function (ns) {\n    var api = __if_api[ns];\n" ++
    "    if (!api) return;\n    hostEvents[ns].forEach(function (eventName) {\n      var ev = api[eventName];\n      if (!ev || typeof ev.addListener !== \"function\" || ev._hostWarned) return;\n      var origAdd = ev.addListener;\n      ev.addListener = function (fn) {\n        __if_ext_warn(\"chrome.\" + ns + \".\" + eventName + \" (event delivery requires host wiring)\");\n        return origAdd.call(ev, fn);\n" ++
    "      };\n      ev._hostWarned = true;\n    });\n  });\n  [\"action\", \"browserAction\", \"pageAction\", \"sidebarAction\"].forEach(function (ns) {\n    var api = __if_api[ns];\n    if (!api || !api.onClicked || api.onClicked._hostWarned) return;\n    var origAdd = api.onClicked.addListener;\n" ++
    "    api.onClicked.addListener = function (fn) {\n      __if_ext_warn(\"chrome.\" + ns + \".onClicked (event delivery requires host wiring)\");\n      return origAdd.call(api.onClicked, fn);\n    };\n    api.onClicked._hostWarned = true;\n  });\n})();\n\n(function () {\n  function bridgeCall(nativeName, payload) {\n    var raw = \"\";\n    try {\n      raw = nativeName === \"route\" ? __if_ext_route_message(JSON.stringify(payload)) : __if_ext_host_call(JSON.stringify(payload));\n    } catch (e) { return null; }\n    if (!raw) return null;\n    try { return JSON.parse(raw); } catch (e) { return { ok: false, error: \"Host bridge returned an invalid response.\" }; }\n  }\n  function hostCall(kind, args) { return bridgeCall(\"host\", { kind: kind, args: args }); }\n  function pendingPromise(env, deliver) {\n    if (!env || !env.pending) return null;\n    var deferred = __if_deferred();\n    var registered = __if_bridge_register(env.bridgeId, function (result) { deliver(result, deferred); });\n    if (!registered) deliver({ ok: false, error: \"Too many pending host bridge calls.\" }, deferred);\n    return deferred.promise;\n  }\n  function deliverResult(result, deferred, cb, valueKey) {\n    if (result && result.ok) {\n      __if_api.runtime.lastError = undefined;\n      if (cb) cb(result[valueKey]);\n      deferred.resolve(result[valueKey]);\n      return;\n    }\n    var message = (result && result.error) || \"Host call failed.\";\n    if (cb) {\n      __if_api.runtime.lastError = { message: message };\n      try { cb(undefined); } finally { __if_api.runtime.lastError = undefined; }\n      deferred.resolve(undefined);\n    } else {\n      deferred.reject(new Error(message));\n    }\n  }\n  function routeCall(payload) { return bridgeCall(\"route\", payload); }\n  function splitArgs(argumentsObj) {\n    var cb = null;\n    var args = [];\n    for (var i = 0; i < argumentsObj.length; i++) {\n      if (typeof argumentsObj[i] === \"function\") cb = argumentsObj[i];\n      else args.push(argumentsObj[i]);\n    }\n    return { cb: cb, args: args };\n  }\n  function wrapMethod(ns, name) {\n    var api = __if_api[ns];\n    if (!api || typeof api[name] !== \"function\" || api[name]._hostWrapped) return;\n    var orig = api[name];\n    var wrapped = function () {\n      var split = splitArgs(arguments);\n      var env = hostCall(ns + \".\" + name, split.args);\n      if (env === null) return orig.apply(api, arguments);\n      var pending = pendingPromise(env, function (result, deferred) { deliverResult(result, deferred, split.cb, \"result\"); });\n      if (pending) return pending;\n      if (env.ok) {\n        __if_api.runtime.lastError = undefined;\n        if (split.cb) split.cb(env.result);\n        return __if_promise(env.result);\n      }\n      return __if_fail(arguments, env.error || \"Host call failed.\");\n    };\n    wrapped._hostWrapped = true;\n    api[name] = wrapped;\n  }\n  var wrapList = {\n    tabs: [\"query\", \"get\", \"getCurrent\", \"create\", \"update\", \"remove\", \"reload\", \"duplicate\", \"move\", \"highlight\", \"group\", \"ungroup\", \"discard\", \"goBack\", \"goForward\", \"executeScript\", \"insertCSS\", \"removeCSS\", \"captureVisibleTab\"],\n    windows: [\"getAll\", \"get\", \"getCurrent\", \"getLastFocused\", \"create\", \"update\", \"remove\"],\n    cookies: [\"get\", \"getAll\", \"set\", \"remove\", \"getAllCookieStores\"],\n    downloads: [\"download\", \"search\", \"pause\", \"resume\", \"cancel\", \"erase\", \"removeFile\"],\n    history: [\"search\", \"getVisits\", \"addUrl\", \"deleteUrl\", \"deleteRange\", \"deleteAll\"],\n    bookmarks: [\"get\", \"getChildren\", \"getRecent\", \"getTree\", \"getSubTree\", \"search\", \"create\", \"move\", \"update\", \"remove\", \"removeTree\"],\n    notifications: [\"create\", \"update\", \"clear\", \"getAll\", \"getPermissionLevel\"],\n    sessions: [\"getRecentlyClosed\", \"getDevices\", \"restore\"],\n    tabGroups: [\"get\", \"query\", \"update\", \"move\"],\n    readingList: [\"query\", \"addEntry\", \"removeEntry\", \"updateEntry\"],\n    management: [\"getAll\", \"get\", \"getSelf\", \"setEnabled\", \"uninstall\", \"uninstallSelf\"],\n" ++
    "    runtime: [\"openOptionsPage\", \"requestUpdateCheck\", \"reload\", \"setUninstallURL\"],\n    topSites: [\"get\"],\n    search: [\"query\"]\n  };\n  Object.keys(wrapList).forEach(function (ns) {\n" ++
    "    wrapList[ns].forEach(function (name) { wrapMethod(ns, name); });\n  });\n  [\"open\", \"show\", \"showDefaultFolder\"].forEach(function (name) {\n    var api = __if_api.downloads;\n    if (!api || typeof api[name] !== \"function\") return;\n    var orig = api[name];\n    api[name] = function () {\n      var split = splitArgs(arguments);\n      var env = hostCall(\"downloads.\" + name, split.args);\n      if (env === null) return orig.apply(api, arguments);\n      if (!env.ok && !env.pending) __if_ext_warn(\"chrome.downloads.\" + name + \" failed: \" + (env.error || \"host error\"));\n      return undefined;\n    };\n  });\n  var origSendMessage = __if_api.runtime.sendMessage;\n  __if_api.runtime.sendMessage = function () {\n    var cb = null;\n    var extId = null;\n    var msg = null;\n    var options = null;\n    for (var i = 0; i < arguments.length; i++) {\n      if (typeof arguments[i] === \"function\") cb = arguments[i];\n    }\n" ++
    "    if (typeof arguments[0] === \"string\" && arguments.length > 1 && typeof arguments[1] !== \"function\") {\n      extId = arguments[0];\n      msg = arguments[1];\n      if (arguments[2] && typeof arguments[2] === \"object\") options = arguments[2];\n    } else {\n      msg = arguments[0];\n      if (arguments[1] && typeof arguments[1] === \"object\") options = arguments[1];\n    }\n    var env = routeCall({ kind: \"sendMessage\", extensionId: extId, options: options, message: msg === undefined ? null : msg });\n    if (env === null) return origSendMessage.apply(__if_api.runtime, arguments);\n    var pendingMsg = pendingPromise(env, function (result, deferred) { deliverResult(result, deferred, cb, \"response\"); });\n    if (pendingMsg) return pendingMsg;\n    if (env.ok) {\n      __if_api.runtime.lastError = undefined;\n      if (cb) cb(env.response);\n      return __if_promise(env.response);\n    }\n    return __if_fail(arguments, env.error || \"Could not establish connection. Receiving end does not exist.\");\n  };\n  if (__if_api.tabs && typeof __if_api.tabs.sendMessage === \"function\") {\n    var origTabsSend = __if_api.tabs.sendMessage;\n    __if_api.tabs.sendMessage = function (tabId, msg, options, cb) {\n      var callback = null;\n      var opts = null;\n      for (var i = 0; i < arguments.length; i++) {\n        if (typeof arguments[i] === \"function\") callback = arguments[i];\n        else if (i >= 2 && arguments[i] && typeof arguments[i] === \"object\") opts = arguments[i];\n      }\n      var env = routeCall({ kind: \"tabsSendMessage\", tabId: tabId, frameId: opts && opts.frameId !== undefined ? opts.frameId : null, message: msg === undefined ? null : msg });\n      if (env === null) return origTabsSend.apply(__if_api.tabs, arguments);\n      var pendingTabMsg = pendingPromise(env, function (result, deferred) { deliverResult(result, deferred, callback, \"response\"); });\n      if (pendingTabMsg) return pendingTabMsg;\n      if (env.ok) {\n        __if_api.runtime.lastError = undefined;\n        if (callback) callback(env.response);\n        return __if_promise(env.response);\n      }\n      return __if_fail(arguments, env.error || \"Could not establish connection. Receiving end does not exist.\");\n    };\n  }\n  __if_host_ports = {};\n  function makeHostPort(name, portId, sender) {\n    var port = { name: name || \"\", onMessage: __if_event(), onDisconnect: __if_event(), sender: sender || { id: __if_ext_id() } };\n    var closed = false;\n    port.postMessage = function (m) {\n      if (closed) throw new Error(\"Attempting to use a disconnected port object\");\n      var text = JSON.stringify(m === undefined ? null : m);\n      if (text.length > 16 * 1024 * 1024) throw new Error(\"Message length exceeded maximum allowed length.\");\n      var env = routeCall({ kind: \"portMessage\", portId: String(portId), message: JSON.parse(text) });\n      if (env === null || (!env.ok && !env.pending)) {\n        closed = true;\n        delete __if_host_ports[String(portId)];\n        port.onDisconnect._fire(port);\n      }\n    };\n    port.disconnect = function () {\n      if (closed) return;\n      closed = true;\n      delete __if_host_ports[String(portId)];\n      routeCall({ kind: \"portDisconnect\", portId: String(portId) });\n    };\n    __if_host_ports[String(portId)] = port;\n    return port;\n  }\n  __if_host_accept_connect = function (name, senderId, portId, external, senderTab) {\n    if (!portId || Object.keys(__if_host_ports).length >= 512) return false;\n    var sender = { id: senderId || __if_ext_id(), url: __if_api.runtime.getURL(\"\") };\n    if (senderTab) sender.tab = senderTab;\n    var port = makeHostPort(name, portId, sender);\n    var event = external ? __if_api.runtime.onConnectExternal : __if_api.runtime.onConnect;\n    var listeners = (event && event._listeners) || [];\n    if (listeners.length === 0) {\n      delete __if_host_ports[String(portId)];\n      return false;\n    }\n    event._fire(port);\n    return true;\n  };\n  var origConnect = __if_api.runtime.connect;\n" ++
    "  __if_api.runtime.connect = function () {\n" ++
    "    var extId = null;\n    var opts = null;\n    for (var i = 0; i < arguments.length; i++) {\n      if (typeof arguments[i] === \"string\") extId = arguments[i];\n" ++
    "      else if (arguments[i] && typeof arguments[i] === \"object\") opts = arguments[i];\n    }\n" ++
    "    var env = routeCall({ kind: \"connect\", extensionId: extId, name: (opts && opts.name) || \"\", includeTlsChannelId: !!(opts && opts.includeTlsChannelId) });\n    if (env === null) return origConnect.apply(__if_api.runtime, arguments);\n    if (!env.ok || env.portId === undefined || env.portId === null) {\n      throw new Error(env.error || \"Could not establish connection. Receiving end does not exist.\");\n    }\n    return makeHostPort((opts && opts.name) || \"\", env.portId, { id: extId || __if_ext_id() });\n  };\n  if (__if_api.tabs) {\n    var origTabsConnect = __if_api.tabs.connect;\n    __if_api.tabs.connect = function (tabId, opts) {\n      var env = routeCall({ kind: \"tabsConnect\", tabId: tabId, name: (opts && opts.name) || \"\", frameId: opts && opts.frameId !== undefined ? opts.frameId : null });\n      if (env === null) {\n        if (typeof origTabsConnect === \"function\") return origTabsConnect.apply(__if_api.tabs, arguments);\n        throw new Error(\"chrome.tabs.connect is not supported in this browser\");\n      }\n      if (!env.ok || env.portId === undefined || env.portId === null) {\n        throw new Error(env.error || \"Could not establish connection. Receiving end does not exist.\");\n      }\n      return makeHostPort((opts && opts.name) || \"\", env.portId, { id: __if_ext_id() });\n    };\n  }\n})();\n";

const ext_content_restrict_text: [*:0]const u8 =
    "(function(){var keep={runtime:1,i18n:1,storage:1,extension:1};for(var k in __if_api){if(!keep[k]){delete __if_api[k];}}var rtKeep={id:1,lastError:1,getManifest:1,getURL:1,sendMessage:1,connect:1,onMessage:1,onConnect:1,getPlatformInfo:1};for(var r in __if_api.runtime){if(!rtKeep[r]){delete __if_api.runtime[r];}}})();\n";
const ext_background_prune_text: [*:0]const u8 =
    "(function(){var m=__if_manifest();var gecko=!!(m.browser_specific_settings&&(m.browser_specific_settings.gecko||m.browser_specific_settings.gecko_android));if(m.manifest_version>=3){if(!gecko){delete __if_api.browserAction;delete __if_api.pageAction;delete __if_api.sidebarAction;}}else{delete __if_api.action;delete __if_api.scripting;delete __if_api.declarativeNetRequest;delete __if_api.offscreen;delete __if_api.sidePanel;}})();\n";
const ext_dispatch_text: [*:0]const u8 =
    "(function(){var msg=JSON.parse(__if_ext_pending_message());var listeners=(__if_api.runtime.onMessage._listeners||[]).slice();if(listeners.length===0){return JSON.stringify({s:0});}var ch={done:false,response:null,keep:false};var sendResponse=function(v){if(!ch.done){ch.done=true;ch.response=(v===undefined?null:v);}};var sender={id:__if_ext_id(),url:__if_api.runtime.getURL(\"\"),origin:\"illca-extension://\"+__if_ext_id()};for(var i=0;i<listeners.length;i++){var ret;try{ret=listeners[i](__if_clone(msg),sender,sendResponse);}catch(e){__if_ext_warn(\"chrome.runtime.onMessage listener threw: \"+String(e&&e.message||e).slice(0,120));continue;}if(ret===true){ch.keep=true;}else if(ret&&typeof ret.then===\"function\"){ch.keep=true;(function(p){p.then(function(v){sendResponse(v);},function(e){__if_ext_warn(\"chrome.runtime.onMessage promise rejected: \"+String(e&&e.message||e).slice(0,120));if(!ch.done){ch.done=true;ch.response=null;}});})(ret);}}if(ch.done){return JSON.stringify({s:1,r:ch.response});}if(ch.keep){if(typeof __if_channels===\"undefined\"){__if_channels={};__if_channel_next=1;}var ids=Object.keys(__if_channels);if(ids.length>=256){delete __if_channels[ids[0]];}var id=__if_channel_next++;__if_channels[id]=ch;return JSON.stringify({s:2,id:id});}return JSON.stringify({s:0});})();\n";
const ext_poll_text: [*:0]const u8 =
    "(function(){if(typeof __if_channels===\"undefined\"){return JSON.stringify({s:0});}var want=JSON.parse(__if_ext_pending_message());var ids=Object.keys(__if_channels);for(var i=0;i<ids.length;i++){var id=ids[i];if(want!==0&&String(want)!==String(id)){continue;}var ch=__if_channels[id];if(ch.done){delete __if_channels[id];return JSON.stringify({s:1,id:Number(id),r:ch.response});}if(want!==0){return JSON.stringify({s:2,id:Number(id)});}}return JSON.stringify({s:0});})();\n";

fn destroyExtContextNow(ctx: *ExtJsContext) void {
    if (ctx.runtime) |rt| if_js_destroy(rt);
    c.free(ctx.listeners);
    if (ctx.warned) |warned| {
        var i: usize = 0;
        while (i < ctx.warned_len) : (i += 1) c.free(warned[i]);
    }
    c.free(@ptrCast(ctx.warned));
    c.free(ctx.locale_dir);
    c.free(ctx.locale);
    c.free(ctx.pending_message);
    c.free(ctx);
}
fn destroyExtContext(ctx: *ExtJsContext) void {
    if (ctx.busy > 0) {
        ctx.zombie = true;
        return;
    }
    destroyExtContextNow(ctx);
}
fn releaseExtContext(ctx: *ExtJsContext) void {
    if (ctx.busy > 0) ctx.busy -= 1;
    if (ctx.busy == 0 and ctx.zombie) destroyExtContextNow(ctx);
}

pub const ExtPermissionPromptFn = *const fn (ud: ?*anyopaque, extension_id: [*:0]const u8, payload_json: [*:0]const u8) callconv(.c) c_int;
pub const ExtMessageRouterFn = *const fn (ud: ?*anyopaque, extension_id: [*:0]const u8, payload_json: [*:0]const u8, out_response: *?[*:0]u8) callconv(.c) c_int;
pub const ExtHostCallFn = *const fn (ud: ?*anyopaque, extension_id: [*:0]const u8, payload_json: [*:0]const u8, out_response: *?[*:0]u8) callconv(.c) c_int;
pub const ExtPermissionPromptAsyncFn = *const fn (ud: ?*anyopaque, extension_id: [*:0]const u8, payload_json: [*:0]const u8, out_bridge_id: *?[*:0]u8) callconv(.c) c_int;
const ExtBridgeEntry = struct {
    host: ?*abi.ExtHost = null,
    prompt_fn: ?ExtPermissionPromptFn = null,
    prompt_ud: ?*anyopaque = null,
    router_fn: ?ExtMessageRouterFn = null,
    router_ud: ?*anyopaque = null,
    host_call_fn: ?ExtHostCallFn = null,
    host_call_ud: ?*anyopaque = null,
    async_prompt_fn: ?ExtPermissionPromptAsyncFn = null,
    async_prompt_ud: ?*anyopaque = null,
    used: bool = false,
};
var ext_bridges: [64]ExtBridgeEntry = @splat(.{});
fn extBridgeFind(host: ?*abi.ExtHost, create: bool) ?*ExtBridgeEntry {
    for (&ext_bridges) |*entry| {
        if (entry.used and entry.host == host) return entry;
    }
    if (!create) return null;
    for (&ext_bridges) |*entry| {
        if (!entry.used) {
            entry.* = .{ .host = host, .used = true };
            return entry;
        }
    }
    return null;
}
fn validBridgeId(id: []const u8) bool {
    if (id.len == 0 or id.len > 256) return false;
    for (id) |ch| {
        const ok = isAlnum(ch) or ch == '.' or ch == '_' or ch == '-' or ch == ':';
        if (!ok) return false;
    }
    return true;
}
fn nativePermissionPrompt(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    ctx.last_activity_ms = extNowMs();
    const entry = extBridgeFind(ctx.host, false) orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    const payload = jsArgString(args, argc, 0);
    if (c.strlen(payload) > 1024 * 1024) {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    }
    if (entry.async_prompt_fn) |async_fn| {
        var bridge_id: ?[*:0]u8 = null;
        const verdict = async_fn(entry.async_prompt_ud, @ptrCast(&ctx.runtime_id), payload, &bridge_id);
        defer c.free(bridge_id);
        if (verdict == 2) {
            const id = abi.sliceZ(bridge_id);
            if (!validBridgeId(id)) {
                out_ptr.* = if_js_make_string(rt, "");
                return abi.OK;
            }
            var buf: abi.Buf = undefined;
            if_buf_init(&buf);
            defer if_buf_free(&buf);
            if (if_buf_append_str(&buf, "pending:") != abi.OK or if_buf_append(&buf, id.ptr, id.len) != abi.OK) {
                out_ptr.* = if_js_make_string(rt, "");
                return abi.OK;
            }
            const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "";
            out_ptr.* = if_js_make_string(rt, text);
            return abi.OK;
        }
        out_ptr.* = if_js_make_string(rt, if (verdict == 1) "granted" else if (verdict == 0) "denied" else "");
        return abi.OK;
    }
    const prompt_fn = entry.prompt_fn orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    const verdict = prompt_fn(entry.prompt_ud, @ptrCast(&ctx.runtime_id), payload);
    out_ptr.* = if_js_make_string(rt, if (verdict == 1) "granted" else if (verdict == 0) "denied" else "");
    return abi.OK;
}
fn nativeBridgeCall(rt: ?*abi.JsRuntime, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque, comptime which: enum { router, host_call }) c_int {
    const out_ptr = out orelse return abi.ERR_INVALID;
    const ctx = ctxFromUd(ud) orelse return abi.ERR_INVALID;
    ctx.last_activity_ms = extNowMs();
    const entry = extBridgeFind(ctx.host, false) orelse {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    };
    const payload = jsArgString(args, argc, 0);
    if (c.strlen(payload) > 16 * 1024 * 1024) {
        out_ptr.* = if_js_make_string(rt, "{\"ok\":false,\"error\":\"Message length exceeded maximum allowed length.\"}");
        return abi.OK;
    }
    var response: ?[*:0]u8 = null;
    const rc = switch (which) {
        .router => blk: {
            const router_fn = entry.router_fn orelse {
                out_ptr.* = if_js_make_string(rt, "");
                return abi.OK;
            };
            break :blk router_fn(entry.router_ud, @ptrCast(&ctx.runtime_id), payload, &response);
        },
        .host_call => blk: {
            const host_call_fn = entry.host_call_fn orelse {
                out_ptr.* = if_js_make_string(rt, "");
                return abi.OK;
            };
            break :blk host_call_fn(entry.host_call_ud, @ptrCast(&ctx.runtime_id), payload, &response);
        },
    };
    defer c.free(response);
    if (rc == 1) {
        const id = abi.sliceZ(response);
        if (!validBridgeId(id)) {
            out_ptr.* = if_js_make_string(rt, "{\"ok\":false,\"error\":\"Host bridge returned an invalid pending id.\"}");
            return abi.OK;
        }
        var buf: abi.Buf = undefined;
        if_buf_init(&buf);
        defer if_buf_free(&buf);
        var buf_ok = if_buf_append_str(&buf, "{\"ok\":false,\"pending\":true,\"bridgeId\":") == abi.OK;
        if (buf_ok) buf_ok = appendJsonEscapedSlice(&buf, id) == abi.OK;
        if (buf_ok) buf_ok = if_buf_append_str(&buf, ",\"error\":\"Host bridge call is pending.\"}") == abi.OK;
        if (!buf_ok) {
            out_ptr.* = if_js_make_string(rt, "{\"ok\":false,\"error\":\"Host bridge call failed.\"}");
            return abi.OK;
        }
        const text: [*:0]const u8 = if_buf_cstr(&buf) orelse "";
        out_ptr.* = if_js_make_string(rt, text);
        return abi.OK;
    }
    if (rc == abi.ERR_NOT_FOUND) {
        out_ptr.* = if_js_make_string(rt, "{\"ok\":false,\"error\":\"Could not establish connection. Receiving end does not exist.\"}");
        return abi.OK;
    }
    if (rc == abi.ERR_UNSUPPORTED) {
        out_ptr.* = if_js_make_string(rt, "");
        return abi.OK;
    }
    if (rc != abi.OK or response == null) {
        out_ptr.* = if_js_make_string(rt, "{\"ok\":false,\"error\":\"Host bridge call failed.\"}");
        return abi.OK;
    }
    if (c.strlen(response.?) > 16 * 1024 * 1024) {
        out_ptr.* = if_js_make_string(rt, "{\"ok\":false,\"error\":\"Host bridge response is too large.\"}");
        return abi.OK;
    }
    out_ptr.* = if_js_make_string(rt, response.?);
    return abi.OK;
}
fn nativeRouteMessage(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    return nativeBridgeCall(rt, args, argc, out, ud, .router);
}
fn nativeHostCall(rt: ?*abi.JsRuntime, this_val: ?*abi.JsValue, args: ?[*]abi.JsValue, argc: usize, out: ?*abi.JsValue, ud: ?*anyopaque) callconv(.c) c_int {
    _ = this_val;
    return nativeBridgeCall(rt, args, argc, out, ud, .host_call);
}

var kept_contexts: [64]?*ExtJsContext = @splat(null);
var kept_seq: u64 = 0;

fn keepExtContext(ctx: *ExtJsContext) void {
    kept_seq += 1;
    ctx.seq = kept_seq;
    for (&kept_contexts) |*slot| {
        if (slot.*) |old| {
            if (old.host == ctx.host and old.manifest == ctx.manifest and old.is_content == ctx.is_content) {
                destroyExtContext(old);
                slot.* = ctx;
                return;
            }
        }
    }
    for (&kept_contexts) |*slot| {
        if (slot.* == null) {
            slot.* = ctx;
            return;
        }
    }
    var oldest: ?usize = null;
    var pass: usize = 0;
    while (pass < 3 and oldest == null) : (pass += 1) {
        for (&kept_contexts, 0..) |slot, i| {
            if (slot) |old| {
                if (pass == 0 and (old.persistent or old.busy_reasons != 0 or old.busy > 0)) continue;
                if (pass == 1 and old.busy > 0) continue;
                if (oldest == null or old.seq < kept_contexts[oldest.?].?.seq) oldest = i;
            }
        }
    }
    const victim = oldest orelse 0;
    if (kept_contexts[victim]) |old| destroyExtContext(old);
    kept_contexts[victim] = ctx;
}

export fn if_ext_stop_extension(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest) callconv(.c) c_int {
    if (host == null and manifest == null) return abi.ERR_INVALID;
    var found = false;
    for (&kept_contexts) |*slot| {
        if (slot.*) |ctx| {
            if ((host == null or ctx.host == host) and (manifest == null or ctx.manifest == manifest)) {
                slot.* = null;
                destroyExtContext(ctx);
                found = true;
            }
        }
    }
    return if (found) abi.OK else abi.ERR_NOT_FOUND;
}

fn findKeptContext(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, is_content: bool) ?*ExtJsContext {
    const wanted_fingerprint = manifestFingerprint(manifest);
    var best: ?*ExtJsContext = null;
    for (kept_contexts) |slot| {
        if (slot) |ctx| {
            if (ctx.zombie) continue;
            if (ctx.is_content != is_content) continue;
            if (host != null and ctx.host != host) continue;
            if (manifest != null and ctx.manifest != manifest) continue;
            if (manifest != null and ctx.fingerprint != 0 and wanted_fingerprint != 0 and ctx.fingerprint != wanted_fingerprint) {
                const bound = boundIdentity(host, manifest);
                const runtime_id = abi.sliceZ(@ptrCast(&ctx.runtime_id));
                if (bound == null or !identityEq(runtime_id, bound.?)) continue;
            }
            if (best == null or ctx.seq > best.?.seq) best = ctx;
        }
    }
    return best;
}
fn evalDispatch(ctx: *ExtJsContext, script: [*:0]const u8, pending: [*:0]const u8, out_response: ?*?[*:0]u8, out_channel: ?*i64) c_int {
    const rt = ctx.runtime orelse return abi.ERR_NOT_FOUND;
    ctx.last_activity_ms = extNowMs();
    ctx.busy += 1;
    defer releaseExtContext(ctx);
    const saved_pending = ctx.pending_message;
    ctx.pending_message = abi.dupeZ(pending) orelse {
        ctx.pending_message = saved_pending;
        return abi.ERR_OOM;
    };
    defer {
        c.free(ctx.pending_message);
        ctx.pending_message = saved_pending;
    }
    var out: abi.JsValue = undefined;
    _ = c.memset(&out, 0, @sizeOf(abi.JsValue));
    var err_buf: [512]u8 = undefined;
    const rc = if_js_eval(rt, script, &out, &err_buf, err_buf.len);
    if (rc != abi.OK) return rc;
    if (out.type != js_string or out.string == null) return abi.ERR_INVALID;
    const text = abi.sliceZ(out.string.?);
    if (out_channel) |ch| ch.* = 0;
    if (indexOf(text, "{\"s\":1") == 0) {
        const rpos = indexOf(text, ",\"r\":") orelse return abi.ERR_INVALID;
        var value = text[rpos + 5 ..];
        if (value.len > 0 and value[value.len - 1] == '}') value = value[0 .. value.len - 1];
        if (out_response) |out_ptr| {
            out_ptr.* = abi.dupeZN(value.ptr, value.len) orelse return abi.ERR_OOM;
        }
        return abi.OK;
    }
    if (indexOf(text, "{\"s\":2") == 0) {
        if (indexOf(text, "\"id\":")) |ipos| {
            var n: i64 = 0;
            var j = ipos + 5;
            var digits: usize = 0;
            while (j < text.len and text[j] >= '0' and text[j] <= '9') : (j += 1) {
                digits += 1;
                if (digits > 15) return abi.ERR_INVALID;
                n = n * 10 + (text[j] - '0');
            }
            if (digits == 0) return abi.ERR_INVALID;
            if (out_channel) |ch| ch.* = n;
        }
        if (out_response) |out_ptr| out_ptr.* = null;
        return 1;
    }
    if (out_response) |out_ptr| out_ptr.* = null;
    return abi.ERR_NOT_FOUND;
}
export fn if_ext_dispatch_message_async(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, is_content: bool, message_json: ?[*:0]const u8, out_response: ?*?[*:0]u8, out_channel: ?*i64) callconv(.c) c_int {
    const message = message_json orelse return abi.ERR_INVALID;
    if (c.strlen(message) > 16 * 1024 * 1024) return abi.ERR_INVALID;
    if (out_response) |out_ptr| out_ptr.* = null;
    if (out_channel) |ch| ch.* = 0;
    const ctx = findKeptContext(host, manifest, is_content) orelse return abi.ERR_NOT_FOUND;
    return evalDispatch(ctx, ext_dispatch_text, message, out_response, out_channel);
}
export fn if_ext_poll_message_response(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, is_content: bool, channel_id: i64, out_response: ?*?[*:0]u8) callconv(.c) c_int {
    if (out_response) |out_ptr| out_ptr.* = null;
    if (channel_id <= 0) return abi.ERR_INVALID;
    const ctx = findKeptContext(host, manifest, is_content) orelse return abi.ERR_NOT_FOUND;
    var id_buf: [32]u8 = undefined;
    _ = c.snprintf(&id_buf, id_buf.len, "%lld", channel_id);
    var channel: i64 = 0;
    return evalDispatch(ctx, ext_poll_text, @ptrCast(&id_buf), out_response, &channel);
}

const ext_event_dispatch_text: [*:0]const u8 =
    "(function(){var env;try{env=JSON.parse(__if_ext_pending_message());}catch(e){return JSON.stringify({s:0});}var parts=String(env.event||\"\").split(\".\");var obj=__if_api;for(var i=0;i<parts.length;i++){if(!obj){return JSON.stringify({s:0});}obj=obj[parts[i]];}if(!obj||typeof obj._fire!==\"function\"){return JSON.stringify({s:0});}var args=Array.isArray(env.args)?env.args:[];var count=(obj._listeners||[]).length;obj._fire.apply(obj,args);return JSON.stringify({s:1,r:count});})();\n";
const ext_port_dispatch_text: [*:0]const u8 =
    "(function(){var env;try{env=JSON.parse(__if_ext_pending_message());}catch(e){return JSON.stringify({s:0});}if(typeof __if_host_ports===\"undefined\"){return JSON.stringify({s:0});}var port=__if_host_ports[String(env.portId)];if(!port){return JSON.stringify({s:0});}if(env.disconnect){delete __if_host_ports[String(env.portId)];port.onDisconnect._fire(port);return JSON.stringify({s:1,r:null});}port.onMessage._fire(env.message===undefined?null:env.message,port);return JSON.stringify({s:1,r:null});})();\n";
const ext_connect_dispatch_text: [*:0]const u8 =
    "(function(){var env;try{env=JSON.parse(__if_ext_pending_message());}catch(e){return JSON.stringify({s:0});}if(typeof __if_host_accept_connect!==\"function\"){return JSON.stringify({s:0});}var ok=__if_host_accept_connect(String(env.name||\"\"),String(env.senderId||\"\"),String(env.portId||\"\"),!!env.external,env.senderTab||null);return JSON.stringify(ok?{s:1,r:null}:{s:0});})();\n";
export fn if_ext_dispatch_event(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, is_content: bool, event_name: ?[*:0]const u8, args_json: ?[*:0]const u8, out_listener_count: ?*c_int) callconv(.c) c_int {
    const name = event_name orelse return abi.ERR_INVALID;
    if (c.strlen(name) == 0 or c.strlen(name) > 128) return abi.ERR_INVALID;
    const args_text: [*:0]const u8 = args_json orelse "[]";
    if (c.strlen(args_text) > 16 * 1024 * 1024) return abi.ERR_INVALID;
    const ctx = findKeptContext(host, manifest, is_content) orelse return abi.ERR_NOT_FOUND;
    var envelope: abi.Buf = undefined;
    if_buf_init(&envelope);
    defer if_buf_free(&envelope);
    var env_ok = if_buf_append_str(&envelope, "{\"event\":") == abi.OK;
    if (env_ok) env_ok = appendJsonEscaped(&envelope, name) == abi.OK;
    if (env_ok) env_ok = if_buf_append_str(&envelope, ",\"args\":") == abi.OK;
    if (env_ok) env_ok = if_buf_append_str(&envelope, args_text) == abi.OK;
    if (env_ok) env_ok = if_buf_append_char(&envelope, '}') == abi.OK;
    if (!env_ok) return abi.ERR_OOM;
    const pending: [*:0]const u8 = if_buf_cstr(&envelope) orelse return abi.ERR_OOM;
    var response: ?[*:0]u8 = null;
    defer c.free(response);
    const rc = evalDispatch(ctx, ext_event_dispatch_text, pending, &response, null);
    if (out_listener_count) |count_ptr| {
        count_ptr.* = 0;
        if (response) |text| count_ptr.* = parseIntZ(text);
    }
    return rc;
}

const ext_bridge_complete_text: [*:0]const u8 =
    "(function(){var env;try{env=JSON.parse(__if_ext_pending_message());}catch(e){return JSON.stringify({s:0});}if(typeof __if_bridge_complete!==\"function\"){return JSON.stringify({s:0});}var ok=__if_bridge_complete(String(env.bridgeId||\"\"),env.result||{ok:false,error:\"Host bridge call failed.\"});return JSON.stringify(ok?{s:1,r:null}:{s:0});})();\n";
const ext_bridge_pending_text: [*:0]const u8 =
    "(function(){if(typeof __if_bridge_pending_count!==\"function\"){return JSON.stringify({s:1,r:0});}return JSON.stringify({s:1,r:__if_bridge_pending_count()});})();\n";
fn runExtensionScript(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, source: ?[*:0]const u8, is_content: bool, err: ?[*]u8, errcap: usize) c_int {
    const host_ptr = host orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    const source_ptr = source orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    if (c.strlen(source_ptr) > 16 * 1024 * 1024) {
        setErr(err, errcap, "extension script is too large");
        return abi.ERR_INVALID;
    }
    const ctx = abi.create(ExtJsContext) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    ctx.host = host_ptr;
    ctx.manifest = manifest;
    ctx.is_content = is_content;
    ctx.fingerprint = manifestFingerprint(manifest);
    ctx.started_ms = extNowMs();
    ctx.last_activity_ms = ctx.started_ms;
    snapshotLocaleSource(ctx);
    makeRuntimeId(manifest, &ctx.runtime_id, ctx.runtime_id.len);
    if (boundIdentity(host_ptr, manifest)) |bound_id| {
        const n = @min(bound_id.len, ctx.runtime_id.len - 1);
        _ = c.memcpy(&ctx.runtime_id, bound_id.ptr, n);
        ctx.runtime_id[n] = 0;
    }
    const rt = if_js_new() orelse {
        destroyExtContext(ctx);
        setErr(err, errcap, "failed to create JavaScript runtime");
        return abi.ERR_OOM;
    };
    ctx.runtime = rt;
    if_js_set_console(rt, hostConsoleLine, host_ptr);
    if (is_content and host_ptr.document != null) {
        if_js_set_document(rt, host_ptr.document);
    }
    var define_rc: c_int = abi.OK;
    const natives = [_]struct { name: [*:0]const u8, fn_ptr: abi.JsNativeFn }{
        .{ .name = "__if_ext_manifest", .fn_ptr = nativeManifest },
        .{ .name = "__if_ext_id", .fn_ptr = nativeRuntimeId },
        .{ .name = "__if_ext_send", .fn_ptr = nativeSendMessage },
        .{ .name = "__if_ext_storage_get", .fn_ptr = nativeStorageGet },
        .{ .name = "__if_ext_storage_set", .fn_ptr = nativeStorageSet },
        .{ .name = "__if_ext_storage_remove", .fn_ptr = nativeStorageRemove },
        .{ .name = "__if_ext_storage_all", .fn_ptr = nativeStorageAll },
        .{ .name = "__if_ext_tabs", .fn_ptr = nativeTabs },
        .{ .name = "__if_ext_warn", .fn_ptr = nativeWarn },
        .{ .name = "__if_ext_on_message", .fn_ptr = nativeOnMessage },
        .{ .name = "__if_ext_messages", .fn_ptr = nativeMessages },
        .{ .name = "__if_ext_get_message", .fn_ptr = nativeGetMessage },
        .{ .name = "__if_ext_capture", .fn_ptr = nativeCapture },
        .{ .name = "__if_ext_locale", .fn_ptr = nativeLocale },
        .{ .name = "__if_ext_pending_message", .fn_ptr = nativePendingMessage },
        .{ .name = "__if_ext_state_get", .fn_ptr = nativeStateGet },
        .{ .name = "__if_ext_state_set", .fn_ptr = nativeStateSet },
        .{ .name = "__if_ext_read_file", .fn_ptr = nativeReadFile },
        .{ .name = "__if_ext_permission_prompt", .fn_ptr = nativePermissionPrompt },
        .{ .name = "__if_ext_route_message", .fn_ptr = nativeRouteMessage },
        .{ .name = "__if_ext_host_call", .fn_ptr = nativeHostCall },
    };
    for (natives) |native| {
        const rc = if_js_define_global(rt, native.name, if_js_make_native(rt, native.name, native.fn_ptr, ctx));
        if (rc != abi.OK) define_rc = rc;
    }
    if (define_rc != abi.OK) {
        destroyExtContext(ctx);
        setErr(err, errcap, "failed to install extension API");
        return define_rc;
    }
    if (manifest == null) {
        extConsoleTrim(host_ptr);
        _ = if_buf_append_str(&host_ptr.console, "Illca extension API not supported: manifest (running without a manifest)\n");
    }
    var out: abi.JsValue = undefined;
    _ = c.memset(&out, 0, @sizeOf(abi.JsValue));
    var rc = if_js_eval(rt, ext_prelude_text, &out, err, errcap);
    if (rc == abi.OK) {
        _ = c.memset(&out, 0, @sizeOf(abi.JsValue));
        rc = if_js_eval(rt, if (is_content) ext_content_restrict_text else ext_background_prune_text, &out, err, errcap);
    }
    if (rc == abi.OK) {
        _ = c.memset(&out, 0, @sizeOf(abi.JsValue));
        rc = if_js_eval(rt, source_ptr, &out, err, errcap);
    }
    if (rc != abi.OK) {
        destroyExtContext(ctx);
        return rc;
    }
    ctx.last_activity_ms = extNowMs();
    keepExtContext(ctx);
    return rc;
}

export fn if_ext_run_content_script(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, source: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return runExtensionScript(host, manifest, source, true, err, errcap);
}

export fn if_ext_run_background(host: ?*abi.ExtHost, manifest: ?*const abi.ExtManifest, source: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return runExtensionScript(host, manifest, source, false, err, errcap);
}
extern fn if_sha1(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_sha256(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_sha384(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_sha512(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_ecdsa_verify(curve: c_int, pubkey: ?[*]const u8, pubkey_len: usize, digest: ?[*]const u8, digest_len: usize, sig_der: ?[*]const u8, sig_len: usize) c_int;
extern fn if_rsa_pss_verify(alg: c_int, mgf_alg: c_int, salt_len: c_int, n: ?[*]const u8, n_len: usize, e: ?[*]const u8, e_len: usize, digest: ?[*]const u8, digest_len: usize, sig: ?[*]const u8, sig_len: usize) c_int;
extern fn if_ed25519_verify(pubkey: ?[*]const u8, msg: ?[*]const u8, msg_len: usize, sig: ?[*]const u8) c_int;
extern fn if_rsa_pkcs1_verify(alg: c_int, n: ?[*]const u8, n_len: usize, e: ?[*]const u8, e_len: usize, digest: ?[*]const u8, digest_len: usize, sig: ?[*]const u8, sig_len: usize) c_int;
extern fn if_ecdsa_p256_verify(pubkey: ?[*]const u8, pubkey_len: usize, digest: ?[*]const u8, digest_len: usize, sig_der: ?[*]const u8, sig_len: usize) c_int;
extern "c" fn mkdir(path: [*:0]const u8, mode: c_uint) c_int;

fn rd16le(p: [*]const u8) u16 {
    return @as(u16, p[0]) | (@as(u16, p[1]) << 8);
}
fn rd32le(p: [*]const u8) u32 {
    return @as(u32, p[0]) | (@as(u32, p[1]) << 8) | (@as(u32, p[2]) << 16) | (@as(u32, p[3]) << 24);
}
fn rd32be(p: [*]const u8) u32 {
    return (@as(u32, p[0]) << 24) | (@as(u32, p[1]) << 16) | (@as(u32, p[2]) << 8) | p[3];
}
fn crc32Of(data: [*]const u8, len: usize) u32 {
    var crc: u32 = 0xFFFFFFFF;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        crc ^= data[i];
        var k: usize = 0;
        while (k < 8) : (k += 1) {
            crc = if (crc & 1 != 0) (crc >> 1) ^ 0xEDB88320 else crc >> 1;
        }
    }
    return crc ^ 0xFFFFFFFF;
}
const Inflater = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    bitbuf: u32 = 0,
    bitcnt: u32 = 0,
    fn bits(self: *Inflater, count: u32) ?u32 {
        while (self.bitcnt < count) {
            if (self.pos >= self.len) return null;
            self.bitbuf |= @as(u32, self.data[self.pos]) << @intCast(self.bitcnt);
            self.pos += 1;
            self.bitcnt += 8;
        }
        const value = self.bitbuf & ((@as(u32, 1) << @intCast(count)) - 1);
        self.bitbuf >>= @intCast(count);
        self.bitcnt -= count;
        return value;
    }
};
const Huff = struct {
    counts: [16]u16 = @splat(0),
    symbols: [288]u16 = undefined,
    fn build(self: *Huff, lengths: []const u8) bool {
        for (&self.counts) |*x| x.* = 0;
        for (lengths) |l| {
            if (l > 15) return false;
            self.counts[l] += 1;
        }
        if (self.counts[0] == lengths.len) return false;
        var bits_len: usize = 1;
        var left: i32 = 1;
        bits_len = 1;
        while (bits_len <= 15) : (bits_len += 1) {
            left <<= 1;
            left -= self.counts[bits_len];
            if (left < 0) return false;
        }
        var next: [16]u16 = @splat(0);
        bits_len = 1;
        var total: u16 = 0;
        while (bits_len <= 15) : (bits_len += 1) {
            next[bits_len] = total;
            total += self.counts[bits_len];
        }
        var sym: usize = 0;
        while (sym < lengths.len) : (sym += 1) {
            const l = lengths[sym];
            if (l != 0) {
                self.symbols[next[l]] = @intCast(sym);
                next[l] += 1;
            }
        }
        return true;
    }
    fn decode(self: *const Huff, inf: *Inflater) ?u16 {
        var code: i32 = 0;
        var first: i32 = 0;
        var index: i32 = 0;
        var len: usize = 1;
        while (len <= 15) : (len += 1) {
            const bit = inf.bits(1) orelse return null;
            code |= @intCast(bit);
            const count: i32 = self.counts[len];
            if (code - first < count) return self.symbols[@intCast(index + (code - first))];
            index += count;
            first = (first + count) << 1;
            code <<= 1;
        }
        return null;
    }
};
fn inflateRaw(data: [*]const u8, len: usize, expected: usize, out: *abi.Buf) c_int {
    const start_len = out.len;
    var inf = Inflater{ .data = data, .len = len };
    const length_base = [_]u16{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
    const length_extra = [_]u32{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
    const dist_base = [_]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
    const dist_extra = [_]u32{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };
    while (true) {
        const final = inf.bits(1) orelse return abi.ERR_PARSE;
        const block_type = inf.bits(2) orelse return abi.ERR_PARSE;
        if (block_type == 0) {
            inf.bitbuf = 0;
            inf.bitcnt = 0;
            if (inf.pos + 4 > len) return abi.ERR_PARSE;
            const block_len = rd16le(data + inf.pos);
            const block_nlen = rd16le(data + inf.pos + 2);
            if (block_len != ~block_nlen) return abi.ERR_PARSE;
            inf.pos += 4;
            if (inf.pos + block_len > len) return abi.ERR_PARSE;
            if (out.len - start_len > expected or block_len > expected - (out.len - start_len)) return abi.ERR_PARSE;
            if (if_buf_append(out, data + inf.pos, block_len) != abi.OK) return abi.ERR_OOM;
            inf.pos += block_len;
        } else if (block_type == 1 or block_type == 2) {
            var lit_lengths: [288]u8 = undefined;
            var dist_lengths: [32]u8 = undefined;
            if (block_type == 1) {
                var i: usize = 0;
                while (i < 144) : (i += 1) lit_lengths[i] = 8;
                while (i < 256) : (i += 1) lit_lengths[i] = 9;
                while (i < 280) : (i += 1) lit_lengths[i] = 7;
                while (i < 288) : (i += 1) lit_lengths[i] = 8;
                i = 0;
                while (i < 32) : (i += 1) dist_lengths[i] = 5;
            } else {
                const hlit = (inf.bits(5) orelse return abi.ERR_PARSE) + 257;
                const hdist = (inf.bits(5) orelse return abi.ERR_PARSE) + 1;
                const hclen = (inf.bits(4) orelse return abi.ERR_PARSE) + 4;
                if (hlit > 288 or hdist > 32) return abi.ERR_PARSE;
                const order = [_]usize{ 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };
                var code_lengths: [19]u8 = @splat(0);
                var i: usize = 0;
                while (i < hclen) : (i += 1) {
                    code_lengths[order[i]] = @intCast(inf.bits(3) orelse return abi.ERR_PARSE);
                }
                var code_huff = Huff{};
                if (!code_huff.build(code_lengths[0..19])) return abi.ERR_PARSE;
                var all_lengths: [320]u8 = @splat(0);
                var idx: usize = 0;
                const total = hlit + hdist;
                while (idx < total) {
                    const sym = code_huff.decode(&inf) orelse return abi.ERR_PARSE;
                    if (sym < 16) {
                        all_lengths[idx] = @intCast(sym);
                        idx += 1;
                    } else if (sym == 16) {
                        if (idx == 0) return abi.ERR_PARSE;
                        const prev = all_lengths[idx - 1];
                        var repeat = 3 + (inf.bits(2) orelse return abi.ERR_PARSE);
                        if (idx + repeat > total) return abi.ERR_PARSE;
                        while (repeat > 0) : (repeat -= 1) {
                            all_lengths[idx] = prev;
                            idx += 1;
                        }
                    } else if (sym == 17) {
                        var repeat = 3 + (inf.bits(3) orelse return abi.ERR_PARSE);
                        if (idx + repeat > total) return abi.ERR_PARSE;
                        idx += repeat;
                        _ = &repeat;
                    } else if (sym == 18) {
                        const repeat = 11 + (inf.bits(7) orelse return abi.ERR_PARSE);
                        if (idx + repeat > total) return abi.ERR_PARSE;
                        idx += repeat;
                    } else return abi.ERR_PARSE;
                }
                _ = c.memcpy(&lit_lengths, &all_lengths, hlit);
                var j: usize = hlit;
                while (j < 288) : (j += 1) lit_lengths[j] = 0;
                _ = c.memcpy(&dist_lengths, all_lengths[hlit..].ptr, hdist);
                j = hdist;
                while (j < 32) : (j += 1) dist_lengths[j] = 0;
            }
            var lit_huff = Huff{};
            var dist_huff = Huff{};
            if (!lit_huff.build(lit_lengths[0..288])) return abi.ERR_PARSE;
            if (!dist_huff.build(dist_lengths[0..32])) return abi.ERR_PARSE;
            while (true) {
                const sym = lit_huff.decode(&inf) orelse return abi.ERR_PARSE;
                if (sym < 256) {
                    if (if_buf_append_char(out, @intCast(sym)) != abi.OK) return abi.ERR_OOM;
                } else if (sym == 256) {
                    break;
                } else {
                    const li = sym - 257;
                    if (li >= 29) return abi.ERR_PARSE;
                    var copy_len: usize = length_base[li];
                    if (length_extra[li] > 0) copy_len += inf.bits(length_extra[li]) orelse return abi.ERR_PARSE;
                    const dist_sym = dist_huff.decode(&inf) orelse return abi.ERR_PARSE;
                    if (dist_sym >= 30) return abi.ERR_PARSE;
                    var dist: usize = dist_base[dist_sym];
                    if (dist_extra[dist_sym] > 0) dist += inf.bits(dist_extra[dist_sym]) orelse return abi.ERR_PARSE;
                    if (dist == 0 or dist > out.len - start_len) return abi.ERR_PARSE;
                    var k: usize = 0;
                    while (k < copy_len) : (k += 1) {
                        const out_data = out.data orelse return abi.ERR_OOM;
                        const byte = out_data[out.len - dist];
                        if (if_buf_append_char(out, byte) != abi.OK) return abi.ERR_OOM;
                    }
                }
                if (out.len - start_len > expected) return abi.ERR_PARSE;
            }
        } else return abi.ERR_PARSE;
        if (final == 1) break;
    }
    if (out.len - start_len != expected) return abi.ERR_PARSE;
    return abi.OK;
}
fn bzip2CrcByte(crc: u32, byte: u8) u32 {
    var value = crc ^ (@as(u32, byte) << 24);
    var i: usize = 0;
    while (i < 8) : (i += 1) {
        value = if (value & 0x80000000 != 0) (value << 1) ^ 0x04C11DB7 else value << 1;
    }
    return value;
}
const BzReader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    bitbuf: u64 = 0,
    bitcnt: u32 = 0,
    fn bits(self: *BzReader, count: u32) ?u32 {
        while (self.bitcnt < count) {
            if (self.pos >= self.len) return null;
            self.bitbuf = (self.bitbuf << 8) | self.data[self.pos];
            self.pos += 1;
            self.bitcnt += 8;
        }
        const shift: u6 = @intCast(self.bitcnt - count);
        const mask: u64 = if (count == 32) 0xFFFFFFFF else (@as(u64, 1) << @intCast(count)) - 1;
        const value: u32 = @intCast((self.bitbuf >> shift) & mask);
        self.bitcnt -= count;
        if (self.bitcnt == 0) {
            self.bitbuf = 0;
        } else {
            self.bitbuf &= (@as(u64, 1) << @intCast(self.bitcnt)) - 1;
        }
        return value;
    }
};
const BzHuff = struct {
    limit: [23]i32 = @splat(0),
    base: [23]i32 = @splat(0),
    perm: [258]i32 = @splat(0),
    min_len: i32 = 0,
    max_len: i32 = 0,
    fn build(self: *BzHuff, lengths: []const u8) bool {
        var pp: usize = 0;
        var i: usize = 0;
        while (i < 23) : (i += 1) {
            self.limit[i] = 0;
            self.base[i] = 0;
        }
        self.min_len = 32;
        self.max_len = 0;
        for (lengths) |l| {
            if (l == 0 or l > 20) return false;
            if (l > self.max_len) self.max_len = l;
            if (l < self.min_len) self.min_len = l;
        }
        var len: i32 = self.min_len;
        while (len <= self.max_len) : (len += 1) {
            var sym: usize = 0;
            while (sym < lengths.len) : (sym += 1) {
                if (lengths[sym] == len) {
                    self.perm[pp] = @intCast(sym);
                    pp += 1;
                }
            }
        }
        if (pp != lengths.len) return false;
        i = 0;
        while (i < lengths.len) : (i += 1) self.base[lengths[i] + 1] += 1;
        i = 1;
        while (i < 23) : (i += 1) self.base[i] += self.base[i - 1];
        var vec: i32 = 0;
        len = self.min_len;
        while (len <= self.max_len) : (len += 1) {
            const idx: usize = @intCast(len);
            vec += self.base[idx + 1] - self.base[idx];
            self.limit[idx] = vec - 1;
            vec <<= 1;
        }
        len = self.min_len + 1;
        while (len <= self.max_len) : (len += 1) {
            const idx: usize = @intCast(len);
            self.base[idx] = ((self.limit[idx - 1] + 1) << 1) - self.base[idx];
        }
        return true;
    }
    fn decode(self: *const BzHuff, reader: *BzReader) ?usize {
        var zn: i32 = self.min_len;
        var zvec: i32 = @intCast(reader.bits(@intCast(zn)) orelse return null);
        while (true) {
            if (zn > self.max_len) return null;
            if (zvec <= self.limit[@intCast(zn)]) break;
            zn += 1;
            const bit = reader.bits(1) orelse return null;
            zvec = (zvec << 1) | @as(i32, @intCast(bit));
        }
        const idx = zvec - self.base[@intCast(zn)];
        if (idx < 0 or idx >= 258) return null;
        return @intCast(self.perm[@intCast(idx)]);
    }
};
fn bzip2Decompress(data: [*]const u8, len: usize, expected: usize, out: *abi.Buf) c_int {
    const start_len = out.len;
    if (len < 4 or c.memcmp(data, "BZh", 3) != 0 or data[3] < '1' or data[3] > '9') return abi.ERR_PARSE;
    const block_cap: usize = @as(usize, data[3] - '0') * 100000;
    var reader = BzReader{ .data = data, .len = len, .pos = 4 };
    const ll_mem = c.malloc(block_cap) orelse return abi.ERR_OOM;
    defer c.free(ll_mem);
    const ll8: [*]u8 = @ptrCast(ll_mem);
    const t_mem = c.malloc(block_cap * 4) orelse return abi.ERR_OOM;
    defer c.free(t_mem);
    const tpos: [*]u32 = @ptrCast(@alignCast(t_mem));
    var combined_crc: u32 = 0;
    var saw_end = false;
    while (true) {
        const magic_hi = reader.bits(24) orelse return abi.ERR_PARSE;
        const magic_lo = reader.bits(24) orelse return abi.ERR_PARSE;
        if (magic_hi == 0x177245 and magic_lo == 0x385090) {
            const stored = reader.bits(32) orelse return abi.ERR_PARSE;
            if (stored != combined_crc) return abi.ERR_PARSE;
            saw_end = true;
            break;
        }
        if (magic_hi != 0x314159 or magic_lo != 0x265359) return abi.ERR_PARSE;
        const block_crc = reader.bits(32) orelse return abi.ERR_PARSE;
        const randomised = reader.bits(1) orelse return abi.ERR_PARSE;
        if (randomised != 0) return abi.ERR_UNSUPPORTED;
        const orig_ptr: usize = reader.bits(24) orelse return abi.ERR_PARSE;
        var in_use16: [16]bool = @splat(false);
        var i: usize = 0;
        while (i < 16) : (i += 1) in_use16[i] = (reader.bits(1) orelse return abi.ERR_PARSE) != 0;
        var in_use: [256]bool = @splat(false);
        i = 0;
        while (i < 16) : (i += 1) {
            if (!in_use16[i]) continue;
            var j: usize = 0;
            while (j < 16) : (j += 1) in_use[i * 16 + j] = (reader.bits(1) orelse return abi.ERR_PARSE) != 0;
        }
        var yy: [256]u8 = undefined;
        var n_in_use: usize = 0;
        i = 0;
        while (i < 256) : (i += 1) {
            if (in_use[i]) {
                yy[n_in_use] = @intCast(i);
                n_in_use += 1;
            }
        }
        if (n_in_use == 0) return abi.ERR_PARSE;
        const alpha_size = n_in_use + 2;
        const n_groups: usize = reader.bits(3) orelse return abi.ERR_PARSE;
        if (n_groups < 2 or n_groups > 6) return abi.ERR_PARSE;
        const n_selectors: usize = reader.bits(15) orelse return abi.ERR_PARSE;
        if (n_selectors == 0 or n_selectors > 18002) return abi.ERR_PARSE;
        var selector_mtf: [18002]u8 = undefined;
        i = 0;
        while (i < n_selectors) : (i += 1) {
            var j: usize = 0;
            while (true) {
                const bit = reader.bits(1) orelse return abi.ERR_PARSE;
                if (bit == 0) break;
                j += 1;
                if (j >= n_groups) return abi.ERR_PARSE;
            }
            selector_mtf[i] = @intCast(j);
        }
        var selector: [18002]u8 = undefined;
        var pos_list: [6]u8 = .{ 0, 1, 2, 3, 4, 5 };
        i = 0;
        while (i < n_selectors) : (i += 1) {
            const v = selector_mtf[i];
            const chosen = pos_list[v];
            var j = v;
            while (j > 0) : (j -= 1) pos_list[j] = pos_list[j - 1];
            pos_list[0] = chosen;
            selector[i] = chosen;
        }
        var tables: [6]BzHuff = @splat(.{});
        var g: usize = 0;
        while (g < n_groups) : (g += 1) {
            var lengths: [258]u8 = @splat(0);
            var curr: i32 = @intCast(reader.bits(5) orelse return abi.ERR_PARSE);
            var sym: usize = 0;
            while (sym < alpha_size) : (sym += 1) {
                while (true) {
                    if (curr < 1 or curr > 20) return abi.ERR_PARSE;
                    const bit = reader.bits(1) orelse return abi.ERR_PARSE;
                    if (bit == 0) break;
                    const bit2 = reader.bits(1) orelse return abi.ERR_PARSE;
                    curr += if (bit2 == 0) 1 else -1;
                }
                lengths[sym] = @intCast(curr);
            }
            if (!tables[g].build(lengths[0..alpha_size])) return abi.ERR_PARSE;
        }
        var n_block: usize = 0;
        var group_no: i32 = -1;
        var group_pos: usize = 0;
        var table: *const BzHuff = &tables[0];
        while (true) {
            if (group_pos == 0) {
                group_no += 1;
                if (group_no >= @as(i32, @intCast(n_selectors))) return abi.ERR_PARSE;
                group_pos = 50;
                table = &tables[selector[@intCast(group_no)]];
            }
            group_pos -= 1;
            var sym = table.decode(&reader) orelse return abi.ERR_PARSE;
            if (sym == n_in_use + 1) break;
            if (sym == 0 or sym == 1) {
                var z_pend: usize = 0;
                var s: usize = 1;
                while (sym == 0 or sym == 1) {
                    z_pend += (if (sym == 0) @as(usize, 1) else 2) * s;
                    s *= 2;
                    if (z_pend > block_cap) return abi.ERR_PARSE;
                    if (group_pos == 0) {
                        group_no += 1;
                        if (group_no >= @as(i32, @intCast(n_selectors))) return abi.ERR_PARSE;
                        group_pos = 50;
                        table = &tables[selector[@intCast(group_no)]];
                    }
                    group_pos -= 1;
                    sym = table.decode(&reader) orelse return abi.ERR_PARSE;
                }
                if (n_block + z_pend > block_cap) return abi.ERR_PARSE;
                const uc = yy[0];
                var k: usize = 0;
                while (k < z_pend) : (k += 1) {
                    ll8[n_block] = uc;
                    n_block += 1;
                }
                if (sym == n_in_use + 1) break;
            }
            if (sym > n_in_use + 1) return abi.ERR_PARSE;
            const idx = sym - 1;
            const uc = yy[idx];
            var j = idx;
            while (j > 0) : (j -= 1) yy[j] = yy[j - 1];
            yy[0] = uc;
            if (n_block >= block_cap) return abi.ERR_PARSE;
            ll8[n_block] = uc;
            n_block += 1;
        }
        if (orig_ptr >= n_block and n_block > 0) return abi.ERR_PARSE;
        var counts: [256]usize = @splat(0);
        i = 0;
        while (i < n_block) : (i += 1) counts[ll8[i]] += 1;
        var next_pos: [256]usize = undefined;
        var acc: usize = 0;
        i = 0;
        while (i < 256) : (i += 1) {
            next_pos[i] = acc;
            acc += counts[i];
        }
        i = 0;
        while (i < n_block) : (i += 1) {
            const b = ll8[i];
            tpos[next_pos[b]] = @intCast(i);
            next_pos[b] += 1;
        }
        var crc: u32 = 0xFFFFFFFF;
        var run_char: u8 = 0;
        var run_len: usize = 0;
        var expect_count = false;
        var idx = orig_ptr;
        i = 0;
        while (i < n_block) : (i += 1) {
            idx = tpos[idx];
            const byte = ll8[idx];
            if (expect_count) {
                var extra: usize = byte;
                expect_count = false;
                run_len = 0;
                while (extra > 0) : (extra -= 1) {
                    if (if_buf_append_char(out, run_char) != abi.OK) return abi.ERR_OOM;
                    crc = bzip2CrcByte(crc, run_char);
                }
                continue;
            }
            if (if_buf_append_char(out, byte) != abi.OK) return abi.ERR_OOM;
            crc = bzip2CrcByte(crc, byte);
            if (run_len > 0 and byte == run_char) {
                run_len += 1;
            } else {
                run_char = byte;
                run_len = 1;
            }
            if (run_len == 4) expect_count = true;
            if (out.len - start_len > expected) return abi.ERR_PARSE;
        }
        if (expect_count) return abi.ERR_PARSE;
        crc ^= 0xFFFFFFFF;
        if (crc != block_crc) return abi.ERR_PARSE;
        combined_crc = ((combined_crc << 1) | (combined_crc >> 31)) ^ block_crc;
    }
    if (!saw_end) return abi.ERR_PARSE;
    if (out.len - start_len != expected) return abi.ERR_PARSE;
    return abi.OK;
}
const lzma_is_match = 0;
const lzma_is_rep = 192;
const lzma_is_rep_g0 = 204;
const lzma_is_rep_g1 = 216;
const lzma_is_rep_g2 = 228;
const lzma_is_rep_long = 240;
const lzma_pos_slot = 432;
const lzma_spec_pos = 688;
const lzma_align = 880;
const lzma_len_coder = 896;
const lzma_rep_len_coder = 1410;
const lzma_literal = 1924;
const lzma_prob_count = lzma_literal + 0x300 * 256;
const LzmaDecoder = struct {
    data: [*]const u8 = undefined,
    len: usize = 0,
    pos: usize = 0,
    range: u32 = 0,
    code: u32 = 0,
    corrupt: bool = false,
    lc: u32 = 3,
    lp: u32 = 0,
    pb: u32 = 2,
    state: u32 = 0,
    reps: [4]u32 = .{ 0, 0, 0, 0 },
    probs: ?[*]u16 = null,
    dict_base: usize = 0,
    fn allocProbs(self: *LzmaDecoder) bool {
        if (self.probs != null) return true;
        const mem = c.malloc(lzma_prob_count * 2) orelse return false;
        self.probs = @ptrCast(@alignCast(mem));
        return true;
    }
    fn freeProbs(self: *LzmaDecoder) void {
        c.free(self.probs);
        self.probs = null;
    }
    fn setProps(self: *LzmaDecoder, props: u8) bool {
        if (props > 224) return false;
        self.pb = props / 45;
        const rem = props % 45;
        self.lp = rem / 9;
        self.lc = rem % 9;
        if (self.lc + self.lp > 4) return false;
        return true;
    }
    fn resetState(self: *LzmaDecoder) void {
        self.state = 0;
        self.reps = .{ 0, 0, 0, 0 };
        const probs = self.probs orelse return;
        var i: usize = 0;
        while (i < lzma_prob_count) : (i += 1) probs[i] = 1024;
    }
    fn rcInit(self: *LzmaDecoder, data: [*]const u8, len: usize) bool {
        self.data = data;
        self.len = len;
        self.pos = 0;
        self.range = 0xFFFFFFFF;
        self.code = 0;
        self.corrupt = false;
        if (len < 5) return false;
        if (data[0] != 0) self.corrupt = true;
        var i: usize = 0;
        while (i < 5) : (i += 1) {
            self.code = (self.code << 8) | data[self.pos];
            self.pos += 1;
        }
        return true;
    }
    fn rcNormalize(self: *LzmaDecoder) void {
        if (self.range < 0x01000000) {
            self.range <<= 8;
            if (self.pos < self.len) {
                self.code = (self.code << 8) | self.data[self.pos];
                self.pos += 1;
            } else {
                self.code <<= 8;
                self.corrupt = true;
            }
        }
    }
    fn rcBit(self: *LzmaDecoder, prob_index: usize) u32 {
        const probs = self.probs.?;
        const prob = probs[prob_index];
        const bound = (self.range >> 11) * prob;
        var bit: u32 = 0;
        if (self.code < bound) {
            self.range = bound;
            probs[prob_index] = prob + ((2048 - prob) >> 5);
        } else {
            self.code -= bound;
            self.range -= bound;
            probs[prob_index] = prob - (prob >> 5);
            bit = 1;
        }
        self.rcNormalize();
        return bit;
    }
    fn rcBits(self: *LzmaDecoder, count: u32) u32 {
        var value: u32 = 0;
        var i: u32 = 0;
        while (i < count) : (i += 1) {
            self.range >>= 1;
            value <<= 1;
            if (self.code >= self.range) {
                self.code -= self.range;
                value |= 1;
            }
            self.rcNormalize();
        }
        return value;
    }
    fn bitTree(self: *LzmaDecoder, base: usize, bits_count: u32) u32 {
        var m: usize = 1;
        var i: u32 = 0;
        while (i < bits_count) : (i += 1) {
            m = (m << 1) | self.rcBit(base + m);
        }
        return @intCast(m - (@as(usize, 1) << @intCast(bits_count)));
    }
    fn reverseBitTree(self: *LzmaDecoder, base: usize, bits_count: u32) u32 {
        var m: usize = 1;
        var value: u32 = 0;
        var i: u32 = 0;
        while (i < bits_count) : (i += 1) {
            const bit = self.rcBit(base + m);
            m = (m << 1) | bit;
            value |= bit << @intCast(i);
        }
        return value;
    }
    fn lenDecode(self: *LzmaDecoder, base: usize, pos_state: usize) u32 {
        if (self.rcBit(base) == 0) return self.bitTree(base + 2 + pos_state * 8, 3);
        if (self.rcBit(base + 1) == 0) return 8 + self.bitTree(base + 2 + 128 + pos_state * 8, 3);
        return 16 + self.bitTree(base + 2 + 256, 8);
    }
    fn distDecode(self: *LzmaDecoder, len: u32) u32 {
        const len_state: usize = if (len < 3) len else 3;
        const slot = self.bitTree(lzma_pos_slot + len_state * 64, 6);
        if (slot < 4) return slot;
        const direct_bits = (slot >> 1) - 1;
        var dist: u32 = (2 | (slot & 1)) << @intCast(direct_bits);
        if (slot < 14) {
            dist += self.reverseBitTree(lzma_spec_pos + dist - slot, direct_bits);
        } else {
            dist += self.rcBits(direct_bits - 4) << 4;
            dist += self.reverseBitTree(lzma_align, 4);
        }
        return dist;
    }
    fn decodeInto(self: *LzmaDecoder, out: *abi.Buf, target_len: ?usize) c_int {
        const start_len = out.len;
        while (target_len == null or out.len < target_len.?) {
            if (out.len - start_len > 2 * 1024 * 1024 * 1024) return abi.ERR_PARSE;
            const dict_pos = out.len - self.dict_base;
            const pos_state: usize = dict_pos & ((@as(usize, 1) << @intCast(self.pb)) - 1);
            if (self.rcBit(lzma_is_match + self.state * 16 + pos_state) == 0) {
                const prev: u8 = if (dict_pos > 0) (out.data orelse return abi.ERR_OOM)[out.len - 1] else 0;
                const lp_mask: usize = (@as(usize, 1) << @intCast(self.lp)) - 1;
                const lit_index: usize = ((dict_pos & lp_mask) << @intCast(self.lc)) + if (self.lc > 0) @as(usize, prev >> @intCast(8 - self.lc)) else 0;
                const lit_base = lzma_literal + lit_index * 0x300;
                var symbol: usize = 1;
                if (self.state >= 7) {
                    if (self.reps[0] >= dict_pos) return abi.ERR_PARSE;
                    const out_data = out.data orelse return abi.ERR_OOM;
                    var match_byte = out_data[out.len - self.reps[0] - 1];
                    while (true) {
                        const match_bit: usize = (match_byte >> 7) & 1;
                        match_byte <<= 1;
                        const bit = self.rcBit(lit_base + 0x100 + (match_bit << 8) + symbol);
                        symbol = (symbol << 1) | bit;
                        if (match_bit != bit or symbol >= 0x100) break;
                    }
                }
                while (symbol < 0x100) {
                    symbol = (symbol << 1) | self.rcBit(lit_base + symbol);
                }
                if (if_buf_append_char(out, @intCast(symbol - 0x100)) != abi.OK) return abi.ERR_OOM;
                if (self.state < 4) {
                    self.state = 0;
                } else if (self.state < 10) {
                    self.state -= 3;
                } else {
                    self.state -= 6;
                }
                continue;
            }
            var copy_len: u32 = 0;
            if (self.rcBit(lzma_is_rep + self.state) != 0) {
                if (self.rcBit(lzma_is_rep_g0 + self.state) == 0) {
                    if (self.rcBit(lzma_is_rep_long + self.state * 16 + pos_state) == 0) {
                        self.state = if (self.state < 7) 9 else 11;
                        copy_len = 1;
                    }
                } else {
                    var dist: u32 = undefined;
                    if (self.rcBit(lzma_is_rep_g1 + self.state) == 0) {
                        dist = self.reps[1];
                    } else {
                        if (self.rcBit(lzma_is_rep_g2 + self.state) == 0) {
                            dist = self.reps[2];
                        } else {
                            dist = self.reps[3];
                            self.reps[3] = self.reps[2];
                        }
                        self.reps[2] = self.reps[1];
                    }
                    self.reps[1] = self.reps[0];
                    self.reps[0] = dist;
                }
                if (copy_len == 0) {
                    copy_len = self.lenDecode(lzma_rep_len_coder, pos_state) + 2;
                    self.state = if (self.state < 7) 8 else 11;
                }
            } else {
                self.reps[3] = self.reps[2];
                self.reps[2] = self.reps[1];
                self.reps[1] = self.reps[0];
                copy_len = self.lenDecode(lzma_len_coder, pos_state) + 2;
                self.state = if (self.state < 7) 7 else 10;
                const dist = self.distDecode(copy_len - 2);
                if (dist == 0xFFFFFFFF) {
                    if (target_len != null and out.len != target_len.?) return abi.ERR_PARSE;
                    return abi.OK;
                }
                self.reps[0] = dist;
            }
            if (self.reps[0] >= out.len - self.dict_base) return abi.ERR_PARSE;
            if (target_len) |target| {
                if (copy_len > target - out.len) return abi.ERR_PARSE;
            }
            var k: u32 = 0;
            while (k < copy_len) : (k += 1) {
                const out_data = out.data orelse return abi.ERR_OOM;
                const byte = out_data[out.len - self.reps[0] - 1];
                if (if_buf_append_char(out, byte) != abi.OK) return abi.ERR_OOM;
            }
        }
        return abi.OK;
    }
};
fn lzmaRawDecompress(data: [*]const u8, len: usize, props: u8, expected: usize, has_expected: bool, out: *abi.Buf) c_int {
    if (has_expected and expected == 0) return abi.OK;
    var decoder = LzmaDecoder{};
    if (!decoder.allocProbs()) return abi.ERR_OOM;
    defer decoder.freeProbs();
    if (!decoder.setProps(props)) return abi.ERR_PARSE;
    decoder.resetState();
    decoder.dict_base = out.len;
    if (!decoder.rcInit(data, len)) return abi.ERR_PARSE;
    const target: ?usize = if (has_expected) out.len + expected else null;
    return decoder.decodeInto(out, target);
}
fn lzmaAloneDecompress(data: [*]const u8, len: usize, expected: usize, has_expected: bool, out: *abi.Buf) c_int {
    if (len < 13) return abi.ERR_PARSE;
    const stored_size = rd64le(data + 5);
    var use_expected = expected;
    var use_has = has_expected;
    if (!use_has and stored_size != 0xFFFFFFFFFFFFFFFF) {
        if (stored_size > 2 * 1024 * 1024 * 1024) return abi.ERR_PARSE;
        use_expected = @intCast(stored_size);
        use_has = true;
    }
    return lzmaRawDecompress(data + 13, len - 13, data[0], use_expected, use_has, out);
}
fn zipLzmaDecompress(data: [*]const u8, len: usize, expected: usize, out: *abi.Buf) c_int {
    if (len < 4) return abi.ERR_PARSE;
    const props_size = rd16le(data + 2);
    if (props_size < 1 or 4 + props_size > len) return abi.ERR_PARSE;
    return lzmaRawDecompress(data + 4 + props_size, len - 4 - props_size, data[4], expected, true, out);
}
fn xzVarint(data: [*]const u8, len: usize, pos: *usize, out_value: *u64) bool {
    var value: u64 = 0;
    var shift: u6 = 0;
    var i: usize = 0;
    while (i < 9) : (i += 1) {
        if (pos.* >= len) return false;
        const byte = data[pos.*];
        pos.* += 1;
        value |= @as(u64, byte & 0x7F) << shift;
        if (byte & 0x80 == 0) {
            if (i > 0 and byte == 0) return false;
            out_value.* = value;
            return true;
        }
        shift += 7;
    }
    return false;
}
fn crc64Xz(data: [*]const u8, len: usize) u64 {
    var crc: u64 = 0xFFFFFFFFFFFFFFFF;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        crc ^= data[i];
        var k: usize = 0;
        while (k < 8) : (k += 1) {
            crc = if (crc & 1 != 0) (crc >> 1) ^ 0xC96C5795D7870F42 else crc >> 1;
        }
    }
    return crc ^ 0xFFFFFFFFFFFFFFFF;
}
const XzFilter = struct {
    id: u64 = 0,
    props: []const u8 = "",
};
fn xzCheckSize(check_type: u8) ?usize {
    return switch (check_type) {
        0 => 0,
        1 => 4,
        4 => 8,
        10 => 32,
        else => null,
    };
}
fn xzDecompress(data: [*]const u8, len: usize, expected: usize, has_expected: bool, out: *abi.Buf) c_int {
    const start_len = out.len;
    var pos: usize = 0;
    var streams: usize = 0;
    while (pos < len) {
        while (pos < len and data[pos] == 0) pos += 1;
        if (pos >= len) break;
        if (pos + 12 > len) return abi.ERR_PARSE;
        const magic = [_]u8{ 0xFD, '7', 'z', 'X', 'Z', 0 };
        if (c.memcmp(data + pos, &magic, 6) != 0) return abi.ERR_PARSE;
        const stream_flags = data[pos + 6 .. pos + 8];
        if (stream_flags[0] != 0 or stream_flags[1] & 0xF0 != 0) return abi.ERR_PARSE;
        const check_type: u8 = stream_flags[1] & 0x0F;
        const check_size = xzCheckSize(check_type) orelse return abi.ERR_UNSUPPORTED;
        if (rd32le(data + pos + 8) != crc32Of(stream_flags.ptr, 2)) return abi.ERR_PARSE;
        pos += 12;
        streams += 1;
        var index_pos: usize = 0;
        var block_count: usize = 0;
        while (true) {
            if (pos >= len) return abi.ERR_PARSE;
            if (data[pos] == 0) {
                index_pos = pos;
                break;
            }
            const header_size: usize = (@as(usize, data[pos]) + 1) * 4;
            if (pos + header_size > len or header_size < 8) return abi.ERR_PARSE;
            const header = data[pos .. pos + header_size];
            if (rd32le(header[header_size - 4 ..].ptr) != crc32Of(header.ptr, header_size - 4)) return abi.ERR_PARSE;
            var hp: usize = 1;
            const block_flags = header[hp];
            hp += 1;
            const filter_count: usize = (block_flags & 0x03) + 1;
            if (block_flags & 0x3C != 0) return abi.ERR_PARSE;
            var comp_size: ?u64 = null;
            var uncomp_size: ?u64 = null;
            if (block_flags & 0x40 != 0) {
                var value: u64 = 0;
                if (!xzVarint(header.ptr, header_size - 4, &hp, &value)) return abi.ERR_PARSE;
                comp_size = value;
            }
            if (block_flags & 0x80 != 0) {
                var value: u64 = 0;
                if (!xzVarint(header.ptr, header_size - 4, &hp, &value)) return abi.ERR_PARSE;
                uncomp_size = value;
            }
            var filters: [4]XzFilter = @splat(.{});
            var fi: usize = 0;
            while (fi < filter_count) : (fi += 1) {
                var filter_id: u64 = 0;
                var props_size: u64 = 0;
                if (!xzVarint(header.ptr, header_size - 4, &hp, &filter_id)) return abi.ERR_PARSE;
                if (!xzVarint(header.ptr, header_size - 4, &hp, &props_size)) return abi.ERR_PARSE;
                if (props_size > header_size or hp + props_size > header_size - 4) return abi.ERR_PARSE;
                filters[fi] = .{ .id = filter_id, .props = header[hp .. hp + @as(usize, @intCast(props_size))] };
                hp += @intCast(props_size);
            }
            while (hp < header_size - 4) : (hp += 1) {
                if (header[hp] != 0) return abi.ERR_PARSE;
            }
            var lzma2_index: ?usize = null;
            fi = 0;
            while (fi < filter_count) : (fi += 1) {
                if (filters[fi].id == 0x21) {
                    if (lzma2_index != null) return abi.ERR_PARSE;
                    lzma2_index = fi;
                    if (filters[fi].props.len != 1 or filters[fi].props[0] > 40) return abi.ERR_PARSE;
                } else if (filters[fi].id == 0x03) {
                    if (filters[fi].props.len != 1) return abi.ERR_PARSE;
                } else return abi.ERR_UNSUPPORTED;
            }
            if (lzma2_index == null) return abi.ERR_UNSUPPORTED;
            pos += header_size;
            const block_data_start = pos;
            var block = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(block.data);
            var decoder = LzmaDecoder{};
            if (!decoder.allocProbs()) return abi.ERR_OOM;
            defer decoder.freeProbs();
            decoder.dict_base = 0;
            var need_dict_reset = true;
            var need_state_reset = true;
            var need_props = true;
            while (true) {
                if (pos >= len) return abi.ERR_PARSE;
                const control = data[pos];
                pos += 1;
                if (control == 0) break;
                if (control == 1 or control == 2) {
                    if (pos + 2 > len) return abi.ERR_PARSE;
                    const chunk_size: usize = ((@as(usize, data[pos]) << 8) | data[pos + 1]) + 1;
                    pos += 2;
                    if (pos + chunk_size > len) return abi.ERR_PARSE;
                    if (control == 1) decoder.dict_base = block.len;
                    if (need_dict_reset and control != 1) return abi.ERR_PARSE;
                    need_dict_reset = false;
                    if (if_buf_append(&block, data + pos, chunk_size) != abi.OK) return abi.ERR_OOM;
                    pos += chunk_size;
                    continue;
                }
                if (control < 0x80) return abi.ERR_PARSE;
                if (pos + 4 > len) return abi.ERR_PARSE;
                const unpacked_size: usize = ((@as(usize, control & 0x1F) << 16) | (@as(usize, data[pos]) << 8) | data[pos + 1]) + 1;
                const packed_size: usize = ((@as(usize, data[pos + 2]) << 8) | data[pos + 3]) + 1;
                pos += 4;
                const reset: u8 = (control >> 5) & 0x03;
                var props_byte: ?u8 = null;
                if (reset >= 2) {
                    if (pos >= len) return abi.ERR_PARSE;
                    props_byte = data[pos];
                    pos += 1;
                }
                if (pos + packed_size > len) return abi.ERR_PARSE;
                if (reset == 3) decoder.dict_base = block.len;
                if (need_dict_reset and reset != 3) return abi.ERR_PARSE;
                if (need_state_reset and reset == 0) return abi.ERR_PARSE;
                if (need_props and props_byte == null) return abi.ERR_PARSE;
                if (props_byte) |props| {
                    if (!decoder.setProps(props)) return abi.ERR_PARSE;
                    need_props = false;
                }
                if (reset >= 1) {
                    decoder.resetState();
                    need_state_reset = false;
                }
                need_dict_reset = false;
                if (!decoder.rcInit(data + pos, packed_size)) return abi.ERR_PARSE;
                const target = block.len + unpacked_size;
                const rc = decoder.decodeInto(&block, target);
                if (rc != abi.OK) return rc;
                pos += packed_size;
            }
            const block_data_len = pos - block_data_start;
            if (comp_size) |value| {
                const padding_len = (4 - block_data_len % 4) % 4;
                if (value != header_size + block_data_len + padding_len + check_size) return abi.ERR_PARSE;
            }
            if (uncomp_size) |value| {
                if (value != block.len) return abi.ERR_PARSE;
            }
            var rfi = filter_count;
            while (rfi > 0) {
                rfi -= 1;
                if (rfi == lzma2_index.?) continue;
                if (filters[rfi].id == 0x03) {
                    const distance: usize = @as(usize, filters[rfi].props[0]) + 1;
                    const block_data = block.data orelse return abi.ERR_OOM;
                    var i: usize = distance;
                    while (i < block.len) : (i += 1) block_data[i] +%= block_data[i - distance];
                }
            }
            while ((pos - block_data_start) % 4 != 0) {
                if (pos >= len or data[pos] != 0) return abi.ERR_PARSE;
                pos += 1;
            }
            if (pos + check_size > len) return abi.ERR_PARSE;
            const block_data = block.data orelse return abi.ERR_OOM;
            if (check_type == 1) {
                if (rd32le(data + pos) != crc32Of(block_data, block.len)) return abi.ERR_PARSE;
            } else if (check_type == 4) {
                if (rd64le(data + pos) != crc64Xz(block_data, block.len)) return abi.ERR_PARSE;
            } else if (check_type == 10) {
                var digest: [32]u8 = undefined;
                if (if_sha256(block_data, block.len, &digest) != abi.OK) return abi.ERR_PARSE;
                if (c.memcmp(data + pos, &digest, 32) != 0) return abi.ERR_PARSE;
            }
            pos += check_size;
            if (block.len > 0 and if_buf_append(out, block_data, block.len) != abi.OK) return abi.ERR_OOM;
            if (has_expected and out.len - start_len > expected) return abi.ERR_PARSE;
            block_count += 1;
        }
        var ip = index_pos + 1;
        var record_count: u64 = 0;
        if (!xzVarint(data, len, &ip, &record_count)) return abi.ERR_PARSE;
        if (record_count != block_count) return abi.ERR_PARSE;
        var ri: u64 = 0;
        while (ri < record_count) : (ri += 1) {
            var unpadded: u64 = 0;
            var uncompressed: u64 = 0;
            if (!xzVarint(data, len, &ip, &unpadded)) return abi.ERR_PARSE;
            if (!xzVarint(data, len, &ip, &uncompressed)) return abi.ERR_PARSE;
        }
        while ((ip - index_pos) % 4 != 0) {
            if (ip >= len or data[ip] != 0) return abi.ERR_PARSE;
            ip += 1;
        }
        if (ip + 4 > len) return abi.ERR_PARSE;
        if (rd32le(data + ip) != crc32Of(data + index_pos, ip - index_pos)) return abi.ERR_PARSE;
        ip += 4;
        const index_size = ip - index_pos;
        if (ip + 12 > len) return abi.ERR_PARSE;
        if (rd32le(data + ip) != crc32Of(data + ip + 4, 6)) return abi.ERR_PARSE;
        const backward_size: usize = (@as(usize, rd32le(data + ip + 4)) + 1) * 4;
        if (backward_size != index_size) return abi.ERR_PARSE;
        if (data[ip + 8] != stream_flags[0] or data[ip + 9] != stream_flags[1]) return abi.ERR_PARSE;
        if (data[ip + 10] != 'Y' or data[ip + 11] != 'Z') return abi.ERR_PARSE;
        pos = ip + 12;
    }
    if (streams == 0) return abi.ERR_PARSE;
    if (has_expected and out.len - start_len != expected) return abi.ERR_PARSE;
    return abi.OK;
}
fn lzmaFamilyDecompress(data: [*]const u8, len: usize, expected: usize, has_expected: bool, out: *abi.Buf) c_int {
    const xz_magic = [_]u8{ 0xFD, '7', 'z', 'X', 'Z', 0 };
    if (len >= 6 and c.memcmp(data, &xz_magic, 6) == 0) return xzDecompress(data, len, expected, has_expected, out);
    return lzmaAloneDecompress(data, len, expected, has_expected, out);
}
const ZipEntry = struct {
    name: []const u8,
    method: u16,
    crc: u32,
    comp_size: usize,
    size: usize,
    local_offset: usize,
    flags: u16 = 0,
};
fn rd64le(p: [*]const u8) u64 {
    var v: u64 = 0;
    var i: usize = 0;
    while (i < 8) : (i += 1) v |= @as(u64, p[i]) << @intCast(i * 8);
    return v;
}
fn zipFindEocd(data: [*]const u8, len: usize) ?usize {
    if (len < 22) return null;
    var i = len - 22;
    const limit = if (len > 22 + 65536) len - 22 - 65536 else 0;
    while (true) {
        if (rd32le(data + i) == 0x06054B50) {
            const comment_len = rd16le(data + i + 20);
            if (i + 22 + comment_len == len) return i;
        }
        if (i == limit) break;
        i -= 1;
    }
    return null;
}
fn zipCentralDir(data: [*]const u8, len: usize, out_total: *usize, out_pos: *usize) bool {
    const eocd = zipFindEocd(data, len) orelse return false;
    var total: u64 = rd16le(data + eocd + 10);
    var pos: u64 = rd32le(data + eocd + 16);
    const cd_size: u64 = rd32le(data + eocd + 12);
    if (total == 0xFFFF or pos == 0xFFFFFFFF or cd_size == 0xFFFFFFFF) {
        if (eocd < 20) return false;
        const locator = eocd - 20;
        if (rd32le(data + locator) != 0x07064B50) return false;
        const rec64: usize = @intCast(rd64le(data + locator + 8));
        if (rec64 + 56 > len or rd32le(data + rec64) != 0x06064B50) return false;
        total = rd64le(data + rec64 + 32);
        pos = rd64le(data + rec64 + 48);
    }
    if (total > 200000 or pos > len) return false;
    out_total.* = @intCast(total);
    out_pos.* = @intCast(pos);
    return true;
}
fn zipEntries(data: [*]const u8, len: usize, entries: [*]ZipEntry, cap: usize) ?usize {
    var total: usize = 0;
    var pos: usize = 0;
    if (!zipCentralDir(data, len, &total, &pos)) return null;
    var count: usize = 0;
    while (count < total) {
        if (pos + 46 > len or rd32le(data + pos) != 0x02014B50) return null;
        const flags = rd16le(data + pos + 8);
        const method = rd16le(data + pos + 10);
        const crc = rd32le(data + pos + 16);
        var comp_size: u64 = rd32le(data + pos + 20);
        var size: u64 = rd32le(data + pos + 24);
        const name_len = rd16le(data + pos + 28);
        const extra_len = rd16le(data + pos + 30);
        const comment_len = rd16le(data + pos + 32);
        var local_offset: u64 = rd32le(data + pos + 42);
        if (pos + 46 + name_len + extra_len + comment_len > len) return null;
        if (size == 0xFFFFFFFF or comp_size == 0xFFFFFFFF or local_offset == 0xFFFFFFFF) {
            var ep = pos + 46 + name_len;
            const eend = ep + extra_len;
            var found = false;
            while (ep + 4 <= eend) {
                const tag = rd16le(data + ep);
                const elen = rd16le(data + ep + 2);
                if (ep + 4 + elen > eend) return null;
                if (tag == 0x0001) {
                    var vp = ep + 4;
                    const vend = vp + elen;
                    if (size == 0xFFFFFFFF) {
                        if (vp + 8 > vend) return null;
                        size = rd64le(data + vp);
                        vp += 8;
                    }
                    if (comp_size == 0xFFFFFFFF) {
                        if (vp + 8 > vend) return null;
                        comp_size = rd64le(data + vp);
                        vp += 8;
                    }
                    if (local_offset == 0xFFFFFFFF) {
                        if (vp + 8 > vend) return null;
                        local_offset = rd64le(data + vp);
                        vp += 8;
                    }
                    found = true;
                }
                ep += 4 + elen;
            }
            if (!found) return null;
        }
        if (size > 2 * 1024 * 1024 * 1024 or comp_size > len or local_offset > len) return null;
        if (count < cap) {
            entries[count] = .{
                .name = data[pos + 46 .. pos + 46 + name_len],
                .method = method,
                .crc = crc,
                .comp_size = @intCast(comp_size),
                .size = @intCast(size),
                .local_offset = @intCast(local_offset),
                .flags = flags,
            };
        }
        count += 1;
        pos += 46 + name_len + extra_len + comment_len;
    }
    return count;
}
fn zipEntriesAlloc(data: [*]const u8, len: usize, out_entries: *?[*]ZipEntry) ?usize {
    out_entries.* = null;
    var total: usize = 0;
    var pos: usize = 0;
    if (!zipCentralDir(data, len, &total, &pos)) return null;
    if (total == 0) return 0;
    const mem = c.malloc(total * @sizeOf(ZipEntry)) orelse return null;
    const entries: [*]ZipEntry = @ptrCast(@alignCast(mem));
    const count = zipEntries(data, len, entries, total) orelse {
        c.free(mem);
        return null;
    };
    if (count != total) {
        c.free(mem);
        return null;
    }
    out_entries.* = entries;
    return count;
}
fn nameHashCi(name: []const u8) usize {
    var h: usize = 1469598103934665603;
    for (name) |ch| {
        h ^= lower(ch);
        h *%= 1099511628211;
    }
    return h;
}
fn zipHasDuplicates(entries: [*]const ZipEntry, count: usize) bool {
    if (count < 2) return false;
    if (count > 200000) return true;
    var cap: usize = 16;
    while (cap < count * 2) cap *= 2;
    const raw = c.calloc(cap, @sizeOf(usize)) orelse return true;
    defer c.free(raw);
    const table: [*]usize = @ptrCast(@alignCast(raw));
    var i: usize = 0;
    while (i < count) : (i += 1) {
        var slot = nameHashCi(entries[i].name) & (cap - 1);
        var probes: usize = 0;
        while (table[slot] != 0) {
            if (ciEqSlice(entries[table[slot] - 1].name, entries[i].name)) return true;
            slot = (slot + 1) & (cap - 1);
            probes += 1;
            if (probes >= cap) return true;
        }
        table[slot] = i + 1;
    }
    return false;
}
fn zipExtractEntry(data: [*]const u8, len: usize, entry: *const ZipEntry, out: *abi.Buf) c_int {
    if (entry.flags & 1 != 0) return abi.ERR_UNSUPPORTED;
    const pos = entry.local_offset;
    if (pos + 30 > len or rd32le(data + pos) != 0x04034B50) return abi.ERR_PARSE;
    const name_len = rd16le(data + pos + 26);
    const extra_len = rd16le(data + pos + 28);
    if (pos + 30 + name_len + extra_len > len) return abi.ERR_PARSE;
    if (!ciEqSlice(data[pos + 30 .. pos + 30 + name_len], entry.name)) return abi.ERR_PARSE;
    const data_start = pos + 30 + name_len + extra_len;
    if (data_start + entry.comp_size > len) return abi.ERR_PARSE;
    const before = out.len;
    if (entry.method == 0) {
        if (entry.comp_size != entry.size) return abi.ERR_PARSE;
        if (if_buf_append(out, data + data_start, entry.comp_size) != abi.OK) return abi.ERR_OOM;
    } else if (entry.method == 8 or entry.method == 12 or entry.method == 14 or entry.method == 95) {
        const rc = if (entry.method == 8)
            inflateRaw(data + data_start, entry.comp_size, entry.size, out)
        else if (entry.method == 12)
            bzip2Decompress(data + data_start, entry.comp_size, entry.size, out)
        else if (entry.method == 14)
            zipLzmaDecompress(data + data_start, entry.comp_size, entry.size, out)
        else
            xzDecompress(data + data_start, entry.comp_size, entry.size, true, out);
        if (rc != abi.OK) {
            out.len = before;
            return rc;
        }
    } else return abi.ERR_UNSUPPORTED;
    if (out.len - before != entry.size) {
        out.len = before;
        return abi.ERR_PARSE;
    }
    if (entry.size == 0) {
        if (entry.crc != 0) {
            out.len = before;
            return abi.ERR_PARSE;
        }
        return abi.OK;
    }
    const out_data = out.data orelse return abi.ERR_OOM;
    if (crc32Of(out_data + before, out.len - before) != entry.crc) {
        out.len = before;
        return abi.ERR_PARSE;
    }
    return abi.OK;
}
fn zipFindEntry(data: [*]const u8, len: usize, name: []const u8, out_entry: *ZipEntry) bool {
    var entries: ?[*]ZipEntry = null;
    const count = zipEntriesAlloc(data, len, &entries) orelse return false;
    defer c.free(entries);
    const list = entries orelse return false;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (ciEqSlice(list[i].name, name)) {
            out_entry.* = list[i];
            return true;
        }
    }
    return false;
}
const Der = struct { tag: u8, header_len: usize, content_off: usize, content_len: usize, total_len: usize };
fn derRead(data: [*]const u8, len: usize, pos: usize) ?Der {
    if (pos + 2 > len) return null;
    const tag = data[pos];
    var p = pos + 1;
    if ((tag & 0x1F) == 0x1F) {
        while (p < len and data[p] & 0x80 != 0) p += 1;
        if (p >= len) return null;
        p += 1;
    }
    if (p >= len) return null;
    const first_len = data[p];
    p += 1;
    var content_len: usize = 0;
    if (first_len & 0x80 == 0) {
        content_len = first_len;
    } else {
        const num = first_len & 0x7F;
        if (num == 0 or num > 4 or p + num > len) return null;
        var j: usize = 0;
        while (j < num) : (j += 1) content_len = (content_len << 8) | data[p + j];
        p += num;
    }
    if (p + content_len > len) return null;
    return .{ .tag = tag, .header_len = p - pos, .content_off = p, .content_len = content_len, .total_len = (p - pos) + content_len };
}
fn spkiRsaParts(spki: [*]const u8, len: usize, out_n: *[*]const u8, out_n_len: *usize, out_e: *[*]const u8, out_e_len: *usize) bool {
    const outer = derRead(spki, len, 0) orelse return false;
    if (outer.tag != 0x30) return false;
    const alg = derRead(spki, len, outer.content_off) orelse return false;
    const bitstr = derRead(spki, len, outer.content_off + alg.total_len) orelse return false;
    if (bitstr.tag != 0x03 or bitstr.content_len < 1) return false;
    const key_start = bitstr.content_off + 1;
    const key_len = bitstr.content_len - 1;
    const seq = derRead(spki + key_start, key_len, 0) orelse return false;
    if (seq.tag != 0x30) return false;
    const n_der = derRead(spki + key_start, key_len, seq.content_off) orelse return false;
    const e_der = derRead(spki + key_start, key_len, seq.content_off + n_der.total_len) orelse return false;
    var n_off = key_start + n_der.content_off;
    var n_len = n_der.content_len;
    while (n_len > 1 and spki[n_off] == 0) {
        n_off += 1;
        n_len -= 1;
    }
    var e_off = key_start + e_der.content_off;
    var e_len = e_der.content_len;
    while (e_len > 1 and spki[e_off] == 0) {
        e_off += 1;
        e_len -= 1;
    }
    out_n.* = spki + n_off;
    out_n_len.* = n_len;
    out_e.* = spki + e_off;
    out_e_len.* = e_len;
    return true;
}
fn spkiEcPoint(spki: [*]const u8, len: usize, out_point: *[*]const u8, out_len: *usize) bool {
    const outer = derRead(spki, len, 0) orelse return false;
    if (outer.tag != 0x30) return false;
    const alg = derRead(spki, len, outer.content_off) orelse return false;
    const bitstr = derRead(spki, len, outer.content_off + alg.total_len) orelse return false;
    if (bitstr.tag != 0x03 or bitstr.content_len < 2) return false;
    out_point.* = spki + bitstr.content_off + 1;
    out_len.* = bitstr.content_len - 1;
    return true;
}
fn protoVarint(data: [*]const u8, len: usize, pos: *usize) ?u64 {
    var value: u64 = 0;
    var shift: u6 = 0;
    while (pos.* < len) {
        const byte = data[pos.*];
        pos.* += 1;
        value |= @as(u64, byte & 0x7F) << shift;
        if (byte & 0x80 == 0) return value;
        shift += 7;
        if (shift >= 64) return null;
    }
    return null;
}
const CrxInfo = struct {
    version: u32 = 0,
    zip_offset: usize = 0,
    pubkey: ?[*]const u8 = null,
    pubkey_len: usize = 0,
    signature: ?[*]const u8 = null,
    signature_len: usize = 0,
    is_ecdsa: bool = false,
    signed_header: ?[*]const u8 = null,
    signed_header_len: usize = 0,
    crx_id: [16]u8 = @splat(0),
    has_crx_id: bool = false,
    proofs: [8]CrxProof = @splat(.{}),
    proof_len: usize = 0,
};
const CrxProof = struct {
    pubkey: ?[*]const u8 = null,
    pubkey_len: usize = 0,
    signature: ?[*]const u8 = null,
    signature_len: usize = 0,
    is_ecdsa: bool = false,
};
fn crxParse(data: [*]const u8, len: usize, info: *CrxInfo) bool {
    if (len < 16 or c.memcmp(data, "Cr24", 4) != 0) return false;
    info.version = rd32le(data + 4);
    if (info.version == 2) {
        const pubkey_len = rd32le(data + 8);
        const sig_len = rd32le(data + 12);
        if (16 + pubkey_len + sig_len > len) return false;
        info.pubkey = data + 16;
        info.pubkey_len = pubkey_len;
        info.signature = data + 16 + pubkey_len;
        info.signature_len = sig_len;
        info.zip_offset = 16 + pubkey_len + sig_len;
        info.proofs[0] = .{ .pubkey = info.pubkey, .pubkey_len = pubkey_len, .signature = info.signature, .signature_len = sig_len, .is_ecdsa = false };
        info.proof_len = 1;
        return true;
    }
    if (info.version != 3) return false;
    const header_len = rd32le(data + 8);
    if (12 + header_len > len) return false;
    info.zip_offset = 12 + header_len;
    const header = data + 12;
    var pos: usize = 0;
    while (pos < header_len) {
        const tag = protoVarint(header, header_len, &pos) orelse return false;
        const field = tag >> 3;
        const wire = tag & 7;
        if (wire == 0) {
            _ = protoVarint(header, header_len, &pos) orelse return false;
            continue;
        }
        if (wire == 1) {
            if (pos + 8 > header_len) return false;
            pos += 8;
            continue;
        }
        if (wire == 5) {
            if (pos + 4 > header_len) return false;
            pos += 4;
            continue;
        }
        if (wire != 2) return false;
        const field_len64 = protoVarint(header, header_len, &pos) orelse return false;
        if (field_len64 > header_len) return false;
        const field_len: usize = @intCast(field_len64);
        if (pos + field_len > header_len) return false;
        const field_data = header + pos;
        if (field == 2 or field == 3) {
            var proof = CrxProof{ .is_ecdsa = field == 3 };
            var p2: usize = 0;
            while (p2 < field_len) {
                const tag2 = protoVarint(field_data, field_len, &p2) orelse return false;
                const wire2 = tag2 & 7;
                if (wire2 == 0) {
                    _ = protoVarint(field_data, field_len, &p2) orelse return false;
                    continue;
                }
                if (wire2 != 2) return false;
                const len2_64 = protoVarint(field_data, field_len, &p2) orelse return false;
                if (len2_64 > field_len) return false;
                const len2: usize = @intCast(len2_64);
                if (p2 + len2 > field_len) return false;
                if ((tag2 >> 3) == 1) {
                    proof.pubkey = field_data + p2;
                    proof.pubkey_len = len2;
                } else if ((tag2 >> 3) == 2) {
                    proof.signature = field_data + p2;
                    proof.signature_len = len2;
                }
                p2 += len2;
            }
            if (proof.pubkey != null and proof.signature != null and info.proof_len < info.proofs.len) {
                info.proofs[info.proof_len] = proof;
                info.proof_len += 1;
                if (info.pubkey == null) {
                    info.pubkey = proof.pubkey;
                    info.pubkey_len = proof.pubkey_len;
                    info.signature = proof.signature;
                    info.signature_len = proof.signature_len;
                    info.is_ecdsa = proof.is_ecdsa;
                }
            }
        } else if (field == 10000) {
            info.signed_header = field_data;
            info.signed_header_len = field_len;
            var p2: usize = 0;
            while (p2 < field_len) {
                const tag2 = protoVarint(field_data, field_len, &p2) orelse break;
                if ((tag2 & 7) != 2) break;
                const len2_64 = protoVarint(field_data, field_len, &p2) orelse break;
                if (len2_64 > field_len) break;
                const len2: usize = @intCast(len2_64);
                if (p2 + len2 > field_len) break;
                if ((tag2 >> 3) == 1 and len2 == 16) {
                    _ = c.memcpy(&info.crx_id, field_data + p2, 16);
                    info.has_crx_id = true;
                }
                p2 += len2;
            }
        }
        pos += field_len;
    }
    return info.proof_len > 0;
}
fn extensionIdFromPubkey(pubkey: [*]const u8, len: usize, out: *abi.Buf) bool {
    var digest: [32]u8 = undefined;
    if (if_sha256(pubkey, len, &digest) != abi.OK) return false;
    var i: usize = 0;
    while (i < 16) : (i += 1) {
        const hi: u8 = 'a' + (digest[i] >> 4);
        const lo: u8 = 'a' + (digest[i] & 0x0F);
        if (if_buf_append_char(out, hi) != abi.OK) return false;
        if (if_buf_append_char(out, lo) != abi.OK) return false;
    }
    return true;
}

const BigLimbs = 128;
fn bigFromBytes(bytes: [*]const u8, len: usize, out: *[BigLimbs]u32) usize {
    for (out) |*limb| limb.* = 0;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        const byte = bytes[len - 1 - i];
        const limb = i / 4;
        if (limb >= BigLimbs) break;
        out[limb] |= @as(u32, byte) << @intCast((i % 4) * 8);
    }
    var n: usize = BigLimbs;
    while (n > 1 and out[n - 1] == 0) n -= 1;
    return n;
}
fn bigCmp(a: *const [BigLimbs]u32, b: *const [BigLimbs]u32) i32 {
    var i: usize = BigLimbs;
    while (i > 0) {
        i -= 1;
        if (a[i] != b[i]) return if (a[i] > b[i]) 1 else -1;
    }
    return 0;
}
fn bigSub(a: *[BigLimbs]u32, b: *const [BigLimbs]u32) void {
    var borrow: i64 = 0;
    var i: usize = 0;
    while (i < BigLimbs) : (i += 1) {
        const diff = @as(i64, a[i]) - @as(i64, b[i]) - borrow;
        if (diff < 0) {
            a[i] = @intCast(diff + 0x100000000);
            borrow = 1;
        } else {
            a[i] = @intCast(diff);
            borrow = 0;
        }
    }
}
fn bigModMul(a: *const [BigLimbs]u32, b: *const [BigLimbs]u32, modulus: *const [BigLimbs]u32, mod_limbs: usize, out: *[BigLimbs]u32) void {
    var product: [BigLimbs * 2]u32 = @splat(0);
    var i: usize = 0;
    while (i < mod_limbs) : (i += 1) {
        var carry: u64 = 0;
        var j: usize = 0;
        while (j < mod_limbs) : (j += 1) {
            const cur = @as(u64, product[i + j]) + @as(u64, a[i]) * @as(u64, b[j]) + carry;
            product[i + j] = @intCast(cur & 0xFFFFFFFF);
            carry = cur >> 32;
        }
        var k = i + mod_limbs;
        while (carry != 0 and k < BigLimbs * 2) : (k += 1) {
            const cur = @as(u64, product[k]) + carry;
            product[k] = @intCast(cur & 0xFFFFFFFF);
            carry = cur >> 32;
        }
    }
    var remainder: [BigLimbs]u32 = @splat(0);
    var bit: usize = BigLimbs * 2 * 32;
    while (bit > 0) {
        bit -= 1;
        var carry: u32 = 0;
        var limb: usize = 0;
        while (limb < BigLimbs) : (limb += 1) {
            const next_carry = remainder[limb] >> 31;
            remainder[limb] = (remainder[limb] << 1) | carry;
            carry = next_carry;
        }
        remainder[0] |= (product[bit / 32] >> @intCast(bit % 32)) & 1;
        if (bigCmp(&remainder, modulus) >= 0) bigSub(&remainder, modulus);
    }
    out.* = remainder;
}
fn rsaPkcs1Sha1Verify(spki: [*]const u8, spki_len: usize, signature: [*]const u8, sig_len: usize, data: [*]const u8, data_len: usize) bool {
    var n_ptr: [*]const u8 = undefined;
    var n_len: usize = 0;
    var e_ptr: [*]const u8 = undefined;
    var e_len: usize = 0;
    if (!spkiRsaParts(spki, spki_len, &n_ptr, &n_len, &e_ptr, &e_len)) return false;
    if (sig_len == 0 or sig_len > 512 or n_len > 512) return false;
    var modulus: [BigLimbs]u32 = undefined;
    const mod_limbs = bigFromBytes(n_ptr, n_len, &modulus);
    var base: [BigLimbs]u32 = undefined;
    _ = bigFromBytes(signature, sig_len, &base);
    if (bigCmp(&base, &modulus) >= 0) return false;
    var result: [BigLimbs]u32 = @splat(0);
    result[0] = 1;
    var exp_bits: usize = e_len * 8;
    var started = false;
    while (exp_bits > 0) {
        exp_bits -= 1;
        const byte = e_ptr[(e_len * 8 - 1 - exp_bits) / 8];
        const bit_set = (byte >> @intCast(exp_bits % 8)) & 1 == 1;
        if (!started and !bit_set) continue;
        if (started) {
            var squared: [BigLimbs]u32 = undefined;
            bigModMul(&result, &result, &modulus, mod_limbs, &squared);
            result = squared;
        }
        started = true;
        if (bit_set) {
            var multiplied: [BigLimbs]u32 = undefined;
            bigModMul(&result, &base, &modulus, mod_limbs, &multiplied);
            result = multiplied;
        }
    }
    var em: [512]u8 = @splat(0);
    const em_len = sig_len;
    var i: usize = 0;
    while (i < em_len) : (i += 1) {
        const limb = i / 4;
        em[em_len - 1 - i] = if (limb < BigLimbs) @intCast((result[limb] >> @intCast((i % 4) * 8)) & 0xFF) else 0;
    }
    if (em_len < 11 + 35) return false;
    if (em[0] != 0 or em[1] != 1) return false;
    var pos: usize = 2;
    while (pos < em_len and em[pos] == 0xFF) pos += 1;
    if (pos < 10 or pos >= em_len or em[pos] != 0) return false;
    pos += 1;
    const digest_info_prefix = [_]u8{ 0x30, 0x21, 0x30, 0x09, 0x06, 0x05, 0x2B, 0x0E, 0x03, 0x02, 0x1A, 0x05, 0x00, 0x04, 0x14 };
    if (em_len - pos != digest_info_prefix.len + 20) return false;
    if (c.memcmp(em[pos..].ptr, &digest_info_prefix, digest_info_prefix.len) != 0) return false;
    var digest: [20]u8 = undefined;
    if (if_sha1(data, data_len, &digest) != abi.OK) return false;
    return c.memcmp(em[pos + digest_info_prefix.len ..].ptr, &digest, 20) == 0;
}
fn crxProofMatchesId(proof: *const CrxProof, info: *const CrxInfo) bool {
    const pubkey = proof.pubkey orelse return false;
    var digest: [32]u8 = undefined;
    if (if_sha256(pubkey, proof.pubkey_len, &digest) != abi.OK) return false;
    return c.memcmp(&digest, &info.crx_id, 16) == 0;
}
fn crxVerify(data: [*]const u8, len: usize, info: *const CrxInfo) bool {
    if (info.proof_len == 0) return false;
    if (info.version == 2) {
        const proof = &info.proofs[0];
        const pubkey = proof.pubkey orelse return false;
        const signature = proof.signature orelse return false;
        return rsaPkcs1Sha1Verify(pubkey, proof.pubkey_len, signature, proof.signature_len, data + info.zip_offset, len - info.zip_offset);
    }
    if (info.version != 3 or !info.has_crx_id) return false;
    const signed_header = info.signed_header orelse return false;
    var hash_input = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(hash_input.data);
    if (if_buf_append_str(&hash_input, "CRX3 SignedData") != abi.OK) return false;
    if (if_buf_append_char(&hash_input, 0) != abi.OK) return false;
    var len_bytes: [4]u8 = undefined;
    len_bytes[0] = @intCast(info.signed_header_len & 0xFF);
    len_bytes[1] = @intCast((info.signed_header_len >> 8) & 0xFF);
    len_bytes[2] = @intCast((info.signed_header_len >> 16) & 0xFF);
    len_bytes[3] = @intCast((info.signed_header_len >> 24) & 0xFF);
    if (if_buf_append(&hash_input, &len_bytes, 4) != abi.OK) return false;
    if (if_buf_append(&hash_input, signed_header, info.signed_header_len) != abi.OK) return false;
    if (if_buf_append(&hash_input, data + info.zip_offset, len - info.zip_offset) != abi.OK) return false;
    const hi_data = hash_input.data orelse return false;
    var digest: [32]u8 = undefined;
    if (if_sha256(hi_data, hash_input.len, &digest) != abi.OK) return false;
    var i: usize = 0;
    while (i < info.proof_len) : (i += 1) {
        const proof = &info.proofs[i];
        if (!crxProofMatchesId(proof, info)) continue;
        const pubkey = proof.pubkey orelse continue;
        const signature = proof.signature orelse continue;
        if (proof.is_ecdsa) {
            var point: [*]const u8 = undefined;
            var point_len: usize = 0;
            if (!spkiEcPoint(pubkey, proof.pubkey_len, &point, &point_len)) continue;
            if (if_ecdsa_p256_verify(point, point_len, &digest, 32, signature, proof.signature_len) == abi.OK) return true;
        } else {
            var n: [*]const u8 = undefined;
            var n_len: usize = 0;
            var e: [*]const u8 = undefined;
            var e_len: usize = 0;
            if (!spkiRsaParts(pubkey, proof.pubkey_len, &n, &n_len, &e, &e_len)) continue;
            if (if_rsa_pkcs1_verify(0, n, n_len, e, e_len, &digest, 32, signature, proof.signature_len) == abi.OK) return true;
        }
    }
    return false;
}
fn readWholeFile(path: [*:0]const u8, out: *abi.Buf) c_int {
    if (out.data != null) return abi.ERR_INVALID;
    const f = c.fopen(path, "rb") orelse return abi.ERR_IO;
    defer _ = c.fclose(f);
    if (c.fseek(f, 0, 2) != 0) return abi.ERR_IO;
    const size_long = c.ftell(f);
    if (size_long < 0) return abi.ERR_IO;
    if (c.fseek(f, 0, 0) != 0) return abi.ERR_IO;
    const size: usize = @intCast(size_long);
    if (size > 512 * 1024 * 1024) return abi.ERR_INVALID;
    const raw = c.malloc(size + 1) orelse return abi.ERR_OOM;
    const data: [*]u8 = @ptrCast(raw);
    if (size > 0 and c.fread(data, 1, size, f) != size) {
        c.free(raw);
        return abi.ERR_IO;
    }
    data[size] = 0;
    out.data = data;
    out.len = size;
    out.cap = size + 1;
    return abi.OK;
}
fn packageKind(data: [*]const u8, len: usize, path: ?[*:0]const u8) c_int {
    if (len >= 4 and c.memcmp(data, "Cr24", 4) == 0) return 1;
    if (len >= 4 and c.memcmp(data, "xar!", 4) == 0) return 4;
    if (path) |p| {
        const s = abi.sliceZ(p);
        const lower_end = s.len;
        _ = lower_end;
        if (s.len >= 4 and ciEqSlice(s[s.len - 4 ..], ".xpi")) return 2;
        if (s.len >= 4 and ciEqSlice(s[s.len - 4 ..], ".crx")) return 1;
        if (s.len >= 4 and ciEqSlice(s[s.len - 4 ..], ".nex")) return 3;
        if (s.len >= 4 and ciEqSlice(s[s.len - 4 ..], ".oex")) return 3;
        if (s.len >= 12 and ciEqSlice(s[s.len - 12 ..], ".safariextz")) return 4;
    }
    if (len >= 2 and data[0] == 'P' and data[1] == 'K') return 5;
    return 0;
}
export fn if_ext_package_info(path: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const path_ptr = path orelse return abi.ERR_INVALID;
    var file = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(file.data);
    const rc = readWholeFile(path_ptr, &file);
    if (rc != abi.OK) return rc;
    const data = file.data orelse return abi.ERR_OOM;
    const kind = packageKind(data, file.len, path_ptr);
    var zip_data = data;
    var zip_len = file.len;
    var verified = false;
    var has_signature = false;
    var id_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(id_buf.data);
    if (kind == 1 or (kind == 3 and file.len >= 4 and c.memcmp(data, "Cr24", 4) == 0)) {
        var info = CrxInfo{};
        if (!crxParse(data, file.len, &info)) return abi.ERR_PARSE;
        zip_data = data + info.zip_offset;
        zip_len = file.len - info.zip_offset;
        has_signature = true;
        verified = crxVerify(data, file.len, &info);
        var id_proof: ?*const CrxProof = null;
        var pi: usize = 0;
        while (pi < info.proof_len) : (pi += 1) {
            if (info.has_crx_id and crxProofMatchesId(&info.proofs[pi], &info)) {
                id_proof = &info.proofs[pi];
                break;
            }
        }
        if (id_proof == null and info.proof_len > 0) id_proof = &info.proofs[0];
        if (id_proof) |proof| {
            if (proof.pubkey) |pk| _ = extensionIdFromPubkey(pk, proof.pubkey_len, &id_buf);
        }
        if (if_buf_appendf(o, "{\"kind\":\"%s\",\"crx_version\":%u,\"verified\":%s,\"has_signature\":true,\"proofs\":%zu,\"id\":\"", if (kind == 3) @as([*:0]const u8, "opera") else @as([*:0]const u8, "crx"), info.version, if (verified) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), info.proof_len) != abi.OK) return abi.ERR_OOM;
        if (id_buf.len > 0) {
            const id_data = id_buf.data orelse return abi.ERR_OOM;
            if (if_buf_append(o, id_data, id_buf.len) != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_append_str(o, "\"") != abi.OK) return abi.ERR_OOM;
    } else if (kind == 4) {
        return xarInfo(data, file.len, o);
    } else {
        var entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
        const has_rsa = zipFindEntry(data, file.len, "META-INF/mozilla.rsa", &entry);
        const has_cose = zipFindEntry(data, file.len, "META-INF/cose.sig", &entry);
        has_signature = has_rsa or has_cose;
        const has_digests = zipFindEntry(data, file.len, "META-INF/manifest.mf", &entry) or zipFindEntry(data, file.len, "META-INF/cose.manifest", &entry);
        if (has_signature or has_digests) verified = xpiVerifyFull(data, file.len);
        const cose_verified = has_cose and xpiCoseVerify(data, file.len);
        const kind_name: [*:0]const u8 = switch (kind) {
            2 => "xpi",
            3 => "opera",
            else => "zip",
        };
        if (if_buf_appendf(o, "{\"kind\":\"%s\",\"verified\":%s,\"has_signature\":%s,\"has_digests\":%s,\"has_cose\":%s,\"cose_verified\":%s", kind_name, if (verified) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (has_signature) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (has_digests) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (has_cose) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (cose_verified) @as([*:0]const u8, "true") else @as([*:0]const u8, "false")) != abi.OK) return abi.ERR_OOM;
    }
    var entries: ?[*]ZipEntry = null;
    const count = zipEntriesAlloc(zip_data, zip_len, &entries) orelse return abi.ERR_PARSE;
    defer c.free(entries);
    const list = entries orelse return abi.ERR_PARSE;
    if (if_buf_appendf(o, ",\"entries\":%zu,\"duplicate_entries\":%s,\"files\":[", count, if (zipHasDuplicates(list, count)) @as([*:0]const u8, "true") else @as([*:0]const u8, "false")) != abi.OK) return abi.ERR_OOM;
    const scan = if (count > 10000) 10000 else count;
    var i: usize = 0;
    while (i < scan) : (i += 1) {
        if (i > 0 and if_buf_append_char(o, ',') != abi.OK) return abi.ERR_OOM;
        if (appendJsonEscapedSlice(o, list[i].name) != abi.OK) return abi.ERR_OOM;
    }
    if (if_buf_append_char(o, ']') != abi.OK) return abi.ERR_OOM;
    if (count > scan) {
        if (if_buf_append_str(o, ",\"files_truncated\":true") != abi.OK) return abi.ERR_OOM;
    }
    const manifest_idx = findEntryShallow(list, count, "manifest.json");
    const synth_idx = if (manifest_idx == null) (findEntryShallow(list, count, "config.xml") orelse findEntryShallow(list, count, "Info.plist")) else null;
    const chosen = manifest_idx orelse synth_idx;
    if (chosen) |idx| {
        var text = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(text.data);
        if (zipExtractEntry(zip_data, zip_len, &list[idx], &text) == abi.OK and text.len > 0) {
            var json_text = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(json_text.data);
            var use_text: ?[*]const u8 = text.data;
            var use_len = text.len;
            var synth_kind: c_int = kind;
            if (manifest_idx == null) {
                if (ciEqSlice(entryBasename(list[idx].name), "Info.plist")) synth_kind = 4;
                const tdata = text.data orelse return abi.ERR_OOM;
                if (!synthManifestJson(tdata[0..text.len], synth_kind, &json_text)) {
                    use_text = null;
                } else {
                    use_text = json_text.data;
                    use_len = json_text.len;
                }
            }
            if (use_text) |ut| {
                var manifest: ?*abi.ExtManifest = null;
                var err_buf: [128]u8 = undefined;
                if (if_ext_parse_manifest(ut, use_len, packageKindHint(kind), &manifest, &err_buf, err_buf.len) == abi.OK) {
                    if (manifest) |m| {
                        defer if_ext_manifest_destroy(m);
                        if (if_buf_append_str(o, ",\"manifest_prefix\":") != abi.OK) return abi.ERR_OOM;
                        if (appendJsonEscapedSlice(o, entryDirPrefix(list[idx].name)) != abi.OK) return abi.ERR_OOM;
                        if (if_buf_append_str(o, ",\"manifest\":") != abi.OK) return abi.ERR_OOM;
                        if (appendManifestJson(o, m) != abi.OK) return abi.ERR_OOM;
                    }
                }
            }
        }
    }
    if (if_buf_append_char(o, '}') != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}
fn base64DecodeInto(text: []const u8, out: *abi.Buf) bool {
    var vals: [4]u8 = undefined;
    var n: usize = 0;
    for (text) |ch| {
        if (ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n') continue;
        if (ch == '=') break;
        const v: ?u8 = if (ch >= 'A' and ch <= 'Z') ch - 'A' else if (ch >= 'a' and ch <= 'z') ch - 'a' + 26 else if (ch >= '0' and ch <= '9') ch - '0' + 52 else if (ch == '+') 62 else if (ch == '/') 63 else null;
        vals[n] = v orelse return false;
        n += 1;
        if (n == 4) {
            const triple = [_]u8{ (vals[0] << 2) | (vals[1] >> 4), (vals[1] << 4) | (vals[2] >> 2), (vals[2] << 6) | vals[3] };
            if (if_buf_append(out, &triple, 3) != abi.OK) return false;
            n = 0;
        }
    }
    if (n == 2) {
        const byte = (vals[0] << 2) | (vals[1] >> 4);
        if (if_buf_append_char(out, byte) != abi.OK) return false;
    } else if (n == 3) {
        const pair = [_]u8{ (vals[0] << 2) | (vals[1] >> 4), (vals[1] << 4) | (vals[2] >> 2) };
        if (if_buf_append(out, &pair, 2) != abi.OK) return false;
    } else if (n == 1) return false;
    return true;
}
fn xpiDigestExempt(name: []const u8) bool {
    if (name.len > 0 and name[name.len - 1] == '/') return true;
    if (ciEqSlice(name, "META-INF/manifest.mf")) return true;
    if (ciEqSlice(name, "META-INF/mozilla.sf")) return true;
    if (ciEqSlice(name, "META-INF/mozilla.rsa")) return true;
    if (ciEqSlice(name, "META-INF/cose.manifest")) return true;
    if (ciEqSlice(name, "META-INF/cose.sig")) return true;
    if (name.len > 9 and ciEqSlice(name[0..9], "META-INF/")) {
        const base = entryBasename(name);
        if (base.len > 3 and ciEqSlice(base[base.len - 3 ..], ".sf")) return true;
        if (base.len > 4 and ciEqSlice(base[base.len - 4 ..], ".rsa")) return true;
        if (base.len > 3 and ciEqSlice(base[base.len - 3 ..], ".ec")) return true;
        if (base.len > 4 and ciEqSlice(base[base.len - 4 ..], ".dsa")) return true;
    }
    return false;
}
fn digestLineKind(line: []const u8) c_int {
    if (line.len > 16 and ciEqSlice(line[0..16], "SHA-256-Digest: ")) return 256;
    if (line.len > 16 and ciEqSlice(line[0..16], "SHA-384-Digest: ")) return 384;
    if (line.len > 16 and ciEqSlice(line[0..16], "SHA-512-Digest: ")) return 512;
    if (line.len > 13 and ciEqSlice(line[0..13], "SHA-1-Digest: ")) return 1;
    if (line.len > 12 and ciEqSlice(line[0..12], "SHA1-Digest: ")) return 2;
    return 0;
}
fn digestLinePrefixLen(kind: c_int) usize {
    return if (kind == 1) 13 else if (kind == 2) 12 else 16;
}
fn xpiVerifyDigests(data: [*]const u8, len: usize) bool {
    return xpiVerifyDigestsFor(data, len, "META-INF/manifest.mf");
}
fn xpiVerifyDigestsFor(data: [*]const u8, len: usize, manifest_name: []const u8) bool {
    var entries: ?[*]ZipEntry = null;
    const count = zipEntriesAlloc(data, len, &entries) orelse return false;
    defer c.free(entries);
    const list = entries orelse return false;
    if (zipHasDuplicates(list, count)) return false;
    var manifest_entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
    if (!zipFindEntry(data, len, manifest_name, &manifest_entry)) return false;
    var manifest = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(manifest.data);
    if (zipExtractEntry(data, len, &manifest_entry, &manifest) != abi.OK) return false;
    const mdata = manifest.data orelse return false;
    const raw = mdata[0..manifest.len];
    var unfolded = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(unfolded.data);
    var rp: usize = 0;
    while (rp < raw.len) {
        var end = rp;
        while (end < raw.len and raw[end] != '\n') end += 1;
        var line = raw[rp..end];
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        rp = end + 1;
        if (line.len > 0 and line[0] == ' ' and unfolded.len > 0) {
            const ud = unfolded.data orelse return false;
            if (ud[unfolded.len - 1] == '\n') unfolded.len -= 1;
            if (if_buf_append(&unfolded, line[1..].ptr, line.len - 1) != abi.OK) return false;
            if (if_buf_append_char(&unfolded, '\n') != abi.OK) return false;
        } else {
            if (line.len > 0 and if_buf_append(&unfolded, line.ptr, line.len) != abi.OK) return false;
            if (if_buf_append_char(&unfolded, '\n') != abi.OK) return false;
        }
    }
    const udata = unfolded.data orelse return false;
    const text = udata[0..unfolded.len];
    var listed = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(listed.data);
    var checked: usize = 0;
    var pos: usize = 0;
    var current_name: ?[]const u8 = null;
    var current_checked = false;
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        const line = text[pos..end];
        pos = end + 1;
        if (line.len > 6 and ciEqSlice(line[0..6], "Name: ")) {
            if (current_name != null and !current_checked) return false;
            current_name = line[6..];
            current_checked = false;
            if (if_buf_append_char(&listed, '\n') != abi.OK) return false;
            if (if_buf_append(&listed, line[6..].ptr, line.len - 6) != abi.OK) return false;
            if (if_buf_append_char(&listed, '\n') != abi.OK) return false;
        } else if (current_name != null and digestLineKind(line) != 0) {
            const digest_kind = digestLineKind(line);
            const digest_text = line[digestLinePrefixLen(digest_kind)..];
            const name = current_name.?;
            var entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
            if (!zipFindEntry(data, len, name, &entry)) return false;
            var content = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(content.data);
            if (zipExtractEntry(data, len, &entry, &content) != abi.OK) return false;
            const cdata = content.data orelse return false;
            var expected = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(expected.data);
            if (!base64DecodeInto(digest_text, &expected)) return false;
            const edata = expected.data orelse return false;
            var digest: [64]u8 = undefined;
            const digest_len: usize = switch (digest_kind) {
                1, 2 => 20,
                256 => 32,
                384 => 48,
                else => 64,
            };
            if (expected.len != digest_len) return false;
            const hash_rc = switch (digest_kind) {
                1, 2 => if_sha1(cdata, content.len, &digest),
                256 => if_sha256(cdata, content.len, &digest),
                384 => if_sha384(cdata, content.len, &digest),
                else => if_sha512(cdata, content.len, &digest),
            };
            if (hash_rc != abi.OK) return false;
            if (c.memcmp(&digest, edata, digest_len) != 0) return false;
            checked += 1;
            current_checked = true;
        }
    }
    if (current_name != null and !current_checked) return false;
    if (checked == 0) return false;
    const ldata = listed.data orelse return false;
    const listed_text = ldata[0..listed.len];
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const name = list[i].name;
        if (xpiDigestExempt(name)) continue;
        var needle = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(needle.data);
        if (if_buf_append_char(&needle, '\n') != abi.OK) return false;
        if (if_buf_append(&needle, name.ptr, name.len) != abi.OK) return false;
        if (if_buf_append_char(&needle, '\n') != abi.OK) return false;
        const ndata = needle.data orelse return false;
        const needle_text = ndata[0..needle.len];
        const first = indexOf(listed_text, needle_text) orelse return false;
        if (indexOf(listed_text[first + 1 ..], needle_text) != null) return false;
    }
    return true;
}
export fn if_ext_package_verify(path: ?[*:0]const u8) callconv(.c) c_int {
    const path_ptr = path orelse return abi.ERR_INVALID;
    var file = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(file.data);
    const rc = readWholeFile(path_ptr, &file);
    if (rc != abi.OK) return rc;
    const data = file.data orelse return abi.ERR_OOM;
    const kind = packageKind(data, file.len, path_ptr);
    if (kind == 1 or (kind == 3 and file.len >= 4 and c.memcmp(data, "Cr24", 4) == 0)) {
        var info = CrxInfo{};
        if (!crxParse(data, file.len, &info)) return abi.ERR_PARSE;
        return if (crxVerify(data, file.len, &info)) abi.OK else abi.ERR_INVALID;
    }
    if (kind == 2 or kind == 3 or kind == 5) {
        var entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
        const has_manifest = zipFindEntry(data, file.len, "META-INF/manifest.mf", &entry);
        const has_cose = zipFindEntry(data, file.len, "META-INF/cose.sig", &entry);
        if (!has_manifest and !has_cose) return abi.ERR_NOT_FOUND;
        return if (xpiVerifyFull(data, file.len)) abi.OK else abi.ERR_INVALID;
    }
    if (kind == 4) return xarVerify(data, file.len);
    return abi.ERR_UNSUPPORTED;
}
fn isSafeEntryName(name: []const u8) bool {
    if (name.len == 0) return false;
    if (name[0] == '/' or name[0] == '\\') return false;
    for (name) |ch| {
        if (ch < 0x20 or ch == 0x7F) return false;
    }
    var i: usize = 0;
    while (i < name.len) {
        var j = i;
        while (j < name.len and name[j] != '/' and name[j] != '\\') j += 1;
        const part = name[i..j];
        if (part.len == 0 and j != name.len) return false;
        if (ciEqSlice(part, "..") or ciEqSlice(part, ".")) return false;
        if (part.len >= 2 and part[1] == ':') return false;
        if (part.len > 0 and (part[part.len - 1] == ' ' or part[part.len - 1] == '.')) {
            if (!(part.len == 1 and j == name.len)) return false;
        }
        i = j + 1;
    }
    return true;
}
fn makeDirsFor(path: []const u8) void {
    const raw = c.malloc(path.len + 1) orelse return;
    defer c.free(raw);
    const buf: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(buf, path.ptr, path.len);
    buf[path.len] = 0;
    var i: usize = 1;
    while (i < path.len) : (i += 1) {
        if (buf[i] == '/') {
            buf[i] = 0;
            _ = mkdir(@ptrCast(buf), 0o755);
            buf[i] = '/';
        }
    }
}
export fn if_ext_package_extract(path: ?[*:0]const u8, dest_dir: ?[*:0]const u8, out_manifest: ?*?*abi.ExtManifest) callconv(.c) c_int {
    const path_ptr = path orelse return abi.ERR_INVALID;
    const dest_ptr = dest_dir orelse return abi.ERR_INVALID;
    var file = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(file.data);
    const rc = readWholeFile(path_ptr, &file);
    if (rc != abi.OK) return rc;
    const data = file.data orelse return abi.ERR_OOM;
    const kind = packageKind(data, file.len, path_ptr);
    var zip_data = data;
    var zip_len = file.len;
    if (kind == 1 or (kind == 3 and file.len >= 4 and c.memcmp(data, "Cr24", 4) == 0)) {
        var info = CrxInfo{};
        if (!crxParse(data, file.len, &info)) return abi.ERR_PARSE;
        zip_data = data + info.zip_offset;
        zip_len = file.len - info.zip_offset;
    } else if (kind == 4) {
        return xarExtract(data, file.len, dest_ptr, out_manifest);
    }
    var entries: ?[*]ZipEntry = null;
    const count = zipEntriesAlloc(zip_data, zip_len, &entries) orelse return abi.ERR_PARSE;
    defer c.free(entries);
    const list = entries orelse return abi.ERR_PARSE;
    if (zipHasDuplicates(list, count)) return abi.ERR_INVALID;
    var total_size: u64 = 0;
    var vi: usize = 0;
    while (vi < count) : (vi += 1) {
        if (!isSafeEntryName(list[vi].name)) return abi.ERR_INVALID;
        total_size += list[vi].size;
        if (total_size > 2 * 1024 * 1024 * 1024) return abi.ERR_INVALID;
    }
    const manifest_idx = findEntryShallow(list, count, "manifest.json");
    const synth_idx = if (manifest_idx == null) (findEntryShallow(list, count, "config.xml") orelse findEntryShallow(list, count, "Info.plist")) else null;
    const chosen = manifest_idx orelse synth_idx;
    var strip_prefix: []const u8 = "";
    var manifest_prefix: []const u8 = "";
    if (chosen) |idx| {
        manifest_prefix = entryDirPrefix(list[idx].name);
        if (manifest_prefix.len > 0) {
            var all_under = true;
            var ai: usize = 0;
            while (ai < count) : (ai += 1) {
                const nm = list[ai].name;
                if (ciEqSlice(nm, manifest_prefix)) continue;
                if (nm.len < manifest_prefix.len or !ciEqSlice(nm[0..manifest_prefix.len], manifest_prefix)) {
                    all_under = false;
                    break;
                }
            }
            if (all_under) strip_prefix = manifest_prefix;
        }
    }
    const dest = abi.sliceZ(dest_ptr);
    makeDirsFor(dest);
    _ = mkdir(dest_ptr, 0o755);
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const entry = &list[i];
        var rel = entry.name;
        if (strip_prefix.len > 0) {
            if (ciEqSlice(rel, strip_prefix)) continue;
            rel = rel[strip_prefix.len..];
            if (rel.len == 0) continue;
        }
        var full = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(full.data);
        if (if_buf_append_str(&full, dest_ptr) != abi.OK) return abi.ERR_OOM;
        if (dest.len == 0 or dest[dest.len - 1] != '/') {
            if (if_buf_append_char(&full, '/') != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_append(&full, rel.ptr, rel.len) != abi.OK) return abi.ERR_OOM;
        const full_data = full.data orelse return abi.ERR_OOM;
        const full_z: [*:0]const u8 = @ptrCast(full_data);
        if (rel.len > 0 and rel[rel.len - 1] == '/') {
            makeDirsFor(full_data[0..full.len]);
            _ = mkdir(full_z, 0o755);
            continue;
        }
        makeDirsFor(full_data[0..full.len]);
        var content = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(content.data);
        const erc = zipExtractEntry(zip_data, zip_len, entry, &content);
        if (erc != abi.OK) return erc;
        const f = c.fopen(full_z, "wb") orelse return abi.ERR_IO;
        if (content.len > 0) {
            const cdata = content.data orelse {
                _ = c.fclose(f);
                return abi.ERR_OOM;
            };
            if (c.fwrite(cdata, 1, content.len, f) != content.len) {
                _ = c.fclose(f);
                return abi.ERR_IO;
            }
        }
        _ = c.fclose(f);
    }
    const effective_prefix: []const u8 = if (strip_prefix.len > 0) "" else manifest_prefix;
    if (out_manifest) |out_ptr| {
        const idx = chosen orelse return abi.ERR_NOT_FOUND;
        var text = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(text.data);
        if (zipExtractEntry(zip_data, zip_len, &list[idx], &text) != abi.OK) return abi.ERR_PARSE;
        var json_text = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(json_text.data);
        var use_text: ?[*]const u8 = text.data;
        var use_len = text.len;
        if (manifest_idx == null) {
            var synth_kind: c_int = kind;
            if (ciEqSlice(entryBasename(list[idx].name), "Info.plist")) synth_kind = 4;
            const tdata = text.data orelse return abi.ERR_OOM;
            if (!synthManifestJson(tdata[0..text.len], synth_kind, &json_text)) return abi.ERR_PARSE;
            use_text = json_text.data;
            use_len = json_text.len;
        }
        var err_buf: [128]u8 = undefined;
        const mdata = use_text orelse return abi.ERR_OOM;
        const prc = if_ext_parse_manifest(mdata, use_len, packageKindHint(kind), out_ptr, &err_buf, err_buf.len);
        if (prc != abi.OK) return prc;
        wireLocalesAndResolve(dest_ptr, effective_prefix, out_ptr.*);
        return abi.OK;
    }
    wireLocalesAndResolve(dest_ptr, effective_prefix, null);
    return abi.OK;
}
fn urlHostAndPath(url: []const u8, out_host: *[]const u8, out_path: *[]const u8) bool {
    const sep = indexOf(url, "://") orelse return false;
    const scheme = url[0..sep];
    if (!ciEqSlice(scheme, "https") and !ciEqSlice(scheme, "http")) return false;
    const rest = url[sep + 3 ..];
    var host_end: usize = 0;
    while (host_end < rest.len and rest[host_end] != '/' and rest[host_end] != '?' and rest[host_end] != '#') host_end += 1;
    var authority = rest[0..host_end];
    if (indexOf(authority, "@")) |at| authority = authority[at + 1 ..];
    if (authority.len > 0 and authority[0] == '[') return false;
    if (indexOf(authority, ":")) |colon| authority = authority[0..colon];
    if (authority.len == 0) return false;
    out_host.* = authority;
    out_path.* = if (host_end < rest.len and rest[host_end] == '/') rest[host_end..] else "/";
    return true;
}
fn hostIsOrSub(host: []const u8, domain: []const u8) bool {
    if (ciEqSlice(host, domain)) return true;
    if (host.len > domain.len + 1 and host[host.len - domain.len - 1] == '.') {
        return ciEqSlice(host[host.len - domain.len ..], domain);
    }
    return false;
}
export fn if_ext_store_classify(url: ?[*:0]const u8) callconv(.c) c_int {
    const url_ptr = url orelse return 0;
    const s = abi.sliceZ(url_ptr);
    var host: []const u8 = "";
    var path: []const u8 = "/";
    if (!urlHostAndPath(s, &host, &path)) return 0;
    if (ciEqSlice(host, "chromewebstore.google.com")) return 1;
    if (ciEqSlice(host, "chrome.google.com") and indexOf(path, "/webstore") != null) return 1;
    if (ciEqSlice(host, "clients2.google.com") and indexOf(path, "/service/update2/crx") != null) return 1;
    if (hostIsOrSub(host, "addons.mozilla.org")) return 2;
    if (ciEqSlice(host, "versioncheck.addons.mozilla.org")) return 2;
    if (hostIsOrSub(host, "addons.opera.com")) return 3;
    if (ciEqSlice(host, "safari-extensions.apple.com") or ciEqSlice(host, "apps.apple.com")) return 4;
    if (ciEqSlice(host, "microsoftedge.microsoft.com") and indexOf(path, "/addons") != null) return 5;
    return 0;
}
fn xmlAttrValue(text: []const u8, attr: []const u8, out: *abi.Buf) bool {
    var search_from: usize = 0;
    while (search_from < text.len) {
        const at_rel = indexOf(text[search_from..], attr) orelse return false;
        const at = search_from + at_rel;
        var i = at + attr.len;
        while (i < text.len and (text[i] == ' ' or text[i] == '\t')) i += 1;
        if (i < text.len and text[i] == '=') {
            i += 1;
            while (i < text.len and (text[i] == ' ' or text[i] == '\t')) i += 1;
            if (i < text.len and (text[i] == '"' or text[i] == '\'')) {
                const quote = text[i];
                i += 1;
                const start = i;
                while (i < text.len and text[i] != quote) i += 1;
                if (i >= text.len) return false;
                var value = text[start..i];
                while (indexOf(value, "&amp;")) |amp| {
                    if (if_buf_append(out, value[0..amp].ptr, amp) != abi.OK) return false;
                    if (if_buf_append_char(out, '&') != abi.OK) return false;
                    value = value[amp + 5 ..];
                }
                if (value.len > 0 and if_buf_append(out, value.ptr, value.len) != abi.OK) return false;
                return true;
            }
        }
        search_from = at + attr.len;
    }
    return false;
}
fn jsonStringField(text: []const u8, key: []const u8, out: *abi.Buf) bool {
    var needle_buf: [64]u8 = undefined;
    if (key.len + 2 > needle_buf.len) return false;
    needle_buf[0] = '"';
    _ = c.memcpy(needle_buf[1..].ptr, key.ptr, key.len);
    needle_buf[key.len + 1] = '"';
    var search_from: usize = 0;
    while (search_from < text.len) {
        const at_rel = indexOf(text[search_from..], needle_buf[0 .. key.len + 2]) orelse return false;
        var i = search_from + at_rel + key.len + 2;
        while (i < text.len and (text[i] == ' ' or text[i] == '\t' or text[i] == '\n' or text[i] == '\r')) i += 1;
        if (i < text.len and text[i] == ':') {
            i += 1;
            while (i < text.len and (text[i] == ' ' or text[i] == '\t' or text[i] == '\n' or text[i] == '\r')) i += 1;
            if (i < text.len and text[i] == '"') {
                i += 1;
                while (i < text.len and text[i] != '"') {
                    if (text[i] == '\\' and i + 1 < text.len) {
                        i += 1;
                        const esc = text[i];
                        const ch: u8 = switch (esc) {
                            'n' => '\n',
                            't' => '\t',
                            'r' => '\r',
                            else => esc,
                        };
                        if (if_buf_append_char(out, ch) != abi.OK) return false;
                        i += 1;
                    } else {
                        if (if_buf_append_char(out, text[i]) != abi.OK) return false;
                        i += 1;
                    }
                }
                return i < text.len;
            }
        }
        search_from += at_rel + key.len + 2;
    }
    return false;
}
export fn if_ext_update_manifest_parse(text: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const p = text orelse return abi.ERR_INVALID;
    const s = p[0..len];
    var start: usize = 0;
    while (start < s.len and (s[start] == ' ' or s[start] == '\t' or s[start] == '\n' or s[start] == '\r')) start += 1;
    if (start >= s.len) return abi.ERR_PARSE;
    const is_json = s[start] == '{' or s[start] == '[';
    const fields = [_][]const u8{ "appid", "codebase", "version" };
    var values: [3]abi.Buf = .{ .{ .data = null, .len = 0, .cap = 0 }, .{ .data = null, .len = 0, .cap = 0 }, .{ .data = null, .len = 0, .cap = 0 } };
    defer {
        for (&values) |*v| c.free(v.data);
    }
    var found_any = false;
    for (fields, 0..) |field, fi| {
        const ok = if (is_json) jsonStringField(s, field, &values[fi]) else xmlAttrValue(s, field, &values[fi]);
        if (ok and values[fi].len > 0) found_any = true;
    }
    if (is_json and values[1].len == 0) {
        if (jsonStringField(s, "download_url", &values[1]) or jsonStringField(s, "update_link", &values[1])) found_any = true;
    }
    if (!found_any) return abi.ERR_PARSE;
    if (if_buf_append_char(o, '{') != abi.OK) return abi.ERR_OOM;
    var first = true;
    for (fields, 0..) |field, fi| {
        if (values[fi].len == 0) continue;
        if (!first and if_buf_append_char(o, ',') != abi.OK) return abi.ERR_OOM;
        first = false;
        if (appendJsonEscapedSlice(o, field) != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_char(o, ':') != abi.OK) return abi.ERR_OOM;
        const vdata = values[fi].data orelse return abi.ERR_OOM;
        if (appendJsonEscapedSlice(o, vdata[0..values[fi].len]) != abi.OK) return abi.ERR_OOM;
    }
    if (if_buf_append_char(o, '}') != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_ext_install_package(path: ?[*:0]const u8, dest_dir: ?[*:0]const u8, require_verified: bool, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const verify_rc = if_ext_package_verify(path);
    const verified = verify_rc == abi.OK;
    if (require_verified and !verified) return verify_rc;
    var manifest: ?*abi.ExtManifest = null;
    const rc = if_ext_package_extract(path, dest_dir, &manifest);
    if (rc != abi.OK) return rc;
    const m = manifest orelse return abi.ERR_PARSE;
    defer if_ext_manifest_destroy(m);
    if (if_buf_appendf(o, "{\"installed\":false,\"extracted\":true,\"registered\":false,\"self_consistent\":%s,\"trusted\":false,\"dest\":", if (verified) @as([*:0]const u8, "true") else @as([*:0]const u8, "false")) != abi.OK) return abi.ERR_OOM;
    if (appendJsonEscaped(o, dest_dir) != abi.OK) return abi.ERR_OOM;
    if (if_buf_append_str(o, ",\"manifest\":") != abi.OK) return abi.ERR_OOM;
    if (appendManifestJson(o, m) != abi.OK) return abi.ERR_OOM;
    if (if_buf_append_char(o, '}') != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}
fn rd64be(p: [*]const u8) u64 {
    var v: u64 = 0;
    var i: usize = 0;
    while (i < 8) : (i += 1) v = (v << 8) | p[i];
    return v;
}
fn derChild(data: [*]const u8, len: usize, parent: Der, index: usize, out_pos: *usize) ?Der {
    var pos = parent.content_off;
    const end = parent.content_off + parent.content_len;
    var i: usize = 0;
    while (pos < end) {
        const child = derRead(data, len, pos) orelse return null;
        if (i == index) {
            out_pos.* = pos;
            return child;
        }
        pos += child.total_len;
        i += 1;
    }
    return null;
}
fn certSpki(cert: [*]const u8, len: usize, out: *[*]const u8, out_len: *usize) bool {
    const outer = derRead(cert, len, 0) orelse return false;
    var tbs_pos: usize = 0;
    const tbs = derChild(cert, len, outer, 0, &tbs_pos) orelse return false;
    var pos = tbs.content_off;
    const end = tbs.content_off + tbs.content_len;
    var field: usize = 0;
    while (pos < end) {
        const child = derRead(cert, len, pos) orelse return false;
        if (child.tag == 0xA0 and field == 0) {
            pos += child.total_len;
            continue;
        }
        if (field == 5) {
            out.* = cert + pos;
            out_len.* = child.total_len;
            return true;
        }
        field += 1;
        pos += child.total_len;
    }
    return false;
}
fn xpiPkcs7Verify(pkcs7: [*]const u8, pkcs7_len: usize, sf_data: [*]const u8, sf_len: usize) bool {
    const outer = derRead(pkcs7, pkcs7_len, 0) orelse return false;
    if (outer.tag != 0x30) return false;
    var pos: usize = 0;
    _ = derChild(pkcs7, pkcs7_len, outer, 0, &pos) orelse return false;
    const explicit = derChild(pkcs7, pkcs7_len, outer, 1, &pos) orelse return false;
    if (explicit.tag != 0xA0) return false;
    const signed_data = derRead(pkcs7, pkcs7_len, explicit.content_off) orelse return false;
    var certs: ?Der = null;
    var signer_infos: ?Der = null;
    var child_pos = signed_data.content_off;
    const sd_end = signed_data.content_off + signed_data.content_len;
    while (child_pos < sd_end) {
        const child = derRead(pkcs7, pkcs7_len, child_pos) orelse return false;
        if (child.tag == 0xA0) certs = child;
        if (child.tag == 0x31) signer_infos = child;
        child_pos += child.total_len;
    }
    const cert_set = certs orelse return false;
    const signers = signer_infos orelse return false;
    const cert = derRead(pkcs7, pkcs7_len, cert_set.content_off) orelse return false;
    var spki: [*]const u8 = undefined;
    var spki_len: usize = 0;
    if (!certSpki(pkcs7 + cert_set.content_off, cert.total_len, &spki, &spki_len)) return false;
    const signer = derRead(pkcs7, pkcs7_len, signers.content_off) orelse return false;
    var signed_attrs: ?Der = null;
    var signed_attrs_pos: usize = 0;
    var signature: ?Der = null;
    var sp = signer.content_off;
    const signer_end = signer.content_off + signer.content_len;
    while (sp < signer_end) {
        const child = derRead(pkcs7, pkcs7_len, sp) orelse return false;
        if (child.tag == 0xA0) {
            signed_attrs = child;
            signed_attrs_pos = sp;
        }
        if (child.tag == 0x04) signature = child;
        sp += child.total_len;
    }
    const sig = signature orelse return false;
    var sf_digest: [32]u8 = undefined;
    if (if_sha256(sf_data, sf_len, &sf_digest) != abi.OK) return false;
    var n_ptr: [*]const u8 = undefined;
    var n_len: usize = 0;
    var e_ptr: [*]const u8 = undefined;
    var e_len: usize = 0;
    if (!spkiRsaParts(spki, spki_len, &n_ptr, &n_len, &e_ptr, &e_len)) return false;
    if (signed_attrs) |attrs| {
        var message_digest_ok = false;
        var ap = attrs.content_off;
        const attrs_end = attrs.content_off + attrs.content_len;
        const md_oid = [_]u8{ 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x09, 0x04 };
        while (ap < attrs_end) {
            const attr = derRead(pkcs7, pkcs7_len, ap) orelse return false;
            var attr_pos: usize = 0;
            const oid = derChild(pkcs7, pkcs7_len, attr, 0, &attr_pos) orelse return false;
            if (oid.content_len == md_oid.len and c.memcmp(pkcs7 + oid.content_off, &md_oid, md_oid.len) == 0) {
                const values = derChild(pkcs7, pkcs7_len, attr, 1, &attr_pos) orelse return false;
                const octet = derRead(pkcs7, pkcs7_len, values.content_off) orelse return false;
                if (octet.content_len == 32 and c.memcmp(pkcs7 + octet.content_off, &sf_digest, 32) == 0) message_digest_ok = true;
            }
            ap += attr.total_len;
        }
        if (!message_digest_ok) return false;
        var attrs_copy = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(attrs_copy.data);
        if (if_buf_append(&attrs_copy, pkcs7 + signed_attrs_pos, attrs.total_len) != abi.OK) return false;
        const copy_data = attrs_copy.data orelse return false;
        copy_data[0] = 0x31;
        var attrs_digest: [32]u8 = undefined;
        if (if_sha256(copy_data, attrs_copy.len, &attrs_digest) != abi.OK) return false;
        return if_rsa_pkcs1_verify(0, n_ptr, n_len, e_ptr, e_len, &attrs_digest, 32, pkcs7 + sig.content_off, sig.content_len) == abi.OK;
    }
    return if_rsa_pkcs1_verify(0, n_ptr, n_len, e_ptr, e_len, &sf_digest, 32, pkcs7 + sig.content_off, sig.content_len) == abi.OK;
}
const CborItem = struct {
    major: u8,
    arg: u64,
    head_len: usize,
    content_off: usize,
};
fn cborRead(data: [*]const u8, len: usize, pos: usize) ?CborItem {
    if (pos >= len) return null;
    const first = data[pos];
    const major = first >> 5;
    const info = first & 0x1F;
    var arg: u64 = info;
    var head_len: usize = 1;
    if (info < 24) {
        arg = info;
    } else if (info == 24) {
        if (pos + 2 > len) return null;
        arg = data[pos + 1];
        head_len = 2;
    } else if (info == 25) {
        if (major == 7) {
            if (pos + 3 > len) return null;
            arg = (@as(u64, data[pos + 1]) << 8) | data[pos + 2];
            head_len = 3;
        } else {
            if (pos + 3 > len) return null;
            arg = (@as(u64, data[pos + 1]) << 8) | data[pos + 2];
            head_len = 3;
        }
    } else if (info == 26) {
        if (pos + 5 > len) return null;
        arg = rd32be(data + pos + 1);
        head_len = 5;
    } else if (info == 27) {
        if (pos + 9 > len) return null;
        arg = rd64be(data + pos + 1);
        head_len = 9;
    } else return null;
    if ((major == 2 or major == 3) and arg > len - pos - head_len) return null;
    if ((major == 4 or major == 5) and arg > 100000) return null;
    return .{ .major = major, .arg = arg, .head_len = head_len, .content_off = pos + head_len };
}
fn cborSkip(data: [*]const u8, len: usize, pos: usize, depth: usize) ?usize {
    if (depth > 16) return null;
    const item = cborRead(data, len, pos) orelse return null;
    switch (item.major) {
        0, 1, 7 => return pos + item.head_len,
        2, 3 => return item.content_off + @as(usize, @intCast(item.arg)),
        4 => {
            var p = item.content_off;
            var i: u64 = 0;
            while (i < item.arg) : (i += 1) p = cborSkip(data, len, p, depth + 1) orelse return null;
            return p;
        },
        5 => {
            var p = item.content_off;
            var i: u64 = 0;
            while (i < item.arg * 2) : (i += 1) p = cborSkip(data, len, p, depth + 1) orelse return null;
            return p;
        },
        6 => return cborSkip(data, len, item.content_off, depth + 1),
        else => return null,
    }
}
fn cborIntValue(item: CborItem) ?i64 {
    if (item.major == 0) {
        if (item.arg > 0x7FFFFFFFFFFFFFFF) return null;
        return @intCast(item.arg);
    }
    if (item.major == 1) {
        if (item.arg > 0x7FFFFFFFFFFFFFFF) return null;
        return -1 - @as(i64, @intCast(item.arg));
    }
    return null;
}
const CoseCerts = struct {
    ptrs: [24][*]const u8 = undefined,
    lens: [24]usize = @splat(0),
    count: usize = 0,
    fn addDer(self: *CoseCerts, bytes: [*]const u8, len: usize) void {
        var pos: usize = 0;
        while (pos < len) {
            const der = derRead(bytes, len, pos) orelse return;
            if (der.tag != 0x30 or der.total_len == 0) return;
            var spki: [*]const u8 = undefined;
            var spki_len: usize = 0;
            if (!certSpki(bytes + pos, der.total_len, &spki, &spki_len)) return;
            var duplicate = false;
            var i: usize = 0;
            while (i < self.count) : (i += 1) {
                if (self.lens[i] == der.total_len and c.memcmp(self.ptrs[i], bytes + pos, der.total_len) == 0) duplicate = true;
            }
            if (!duplicate and self.count < self.ptrs.len) {
                self.ptrs[self.count] = bytes + pos;
                self.lens[self.count] = der.total_len;
                self.count += 1;
            }
            pos += der.total_len;
        }
    }
    fn addValue(self: *CoseCerts, data: [*]const u8, len: usize, pos: usize) void {
        const item = cborRead(data, len, pos) orelse return;
        if (item.major == 2) {
            self.addDer(data + item.content_off, @intCast(item.arg));
        } else if (item.major == 4) {
            var p = item.content_off;
            var i: u64 = 0;
            while (i < item.arg) : (i += 1) {
                const child = cborRead(data, len, p) orelse return;
                if (child.major == 2) self.addDer(data + child.content_off, @intCast(child.arg));
                p = cborSkip(data, len, p, 0) orelse return;
            }
        }
    }
};
const CoseHeaders = struct {
    alg: ?i64 = null,
    certs: CoseCerts = .{},
};
fn coseParseHeaderMap(data: [*]const u8, len: usize, pos: usize, headers: *CoseHeaders) bool {
    const item = cborRead(data, len, pos) orelse return false;
    if (item.major != 5) return false;
    var p = item.content_off;
    var i: u64 = 0;
    while (i < item.arg) : (i += 1) {
        const key = cborRead(data, len, p) orelse return false;
        const value_pos = cborSkip(data, len, p, 0) orelse return false;
        const value = cborRead(data, len, value_pos) orelse return false;
        var label: ?i64 = cborIntValue(key);
        if (key.major == 3) {
            const text = data[key.content_off .. key.content_off + @as(usize, @intCast(key.arg))];
            if (ciEqSlice(text, "alg")) label = 1;
            if (ciEqSlice(text, "kid")) label = 4;
            if (ciEqSlice(text, "x5chain")) label = 33;
            if (ciEqSlice(text, "x5bag")) label = 32;
        }
        if (label) |known| {
            if (known == 1) {
                if (cborIntValue(value)) |alg| headers.alg = alg;
            } else if (known == 4 or known == 32 or known == 33) {
                headers.certs.addValue(data, len, value_pos);
            }
        }
        p = cborSkip(data, len, value_pos, 0) orelse return false;
    }
    return p == (cborSkip(data, len, pos, 0) orelse return false);
}
fn coseParseProtected(bytes: [*]const u8, len: usize, headers: *CoseHeaders) bool {
    if (len == 0) return true;
    const item = cborRead(bytes, len, 0) orelse return false;
    if (item.major != 5) return false;
    const end = cborSkip(bytes, len, 0, 0) orelse return false;
    if (end != len) return false;
    return coseParseHeaderMap(bytes, len, 0, headers);
}
fn cborAppendHead(out: *abi.Buf, major: u8, value: u64) bool {
    const base: u8 = major << 5;
    if (value < 24) {
        return if_buf_append_char(out, base | @as(u8, @intCast(value))) == abi.OK;
    } else if (value < 256) {
        const bytes = [_]u8{ base | 24, @intCast(value) };
        return if_buf_append(out, &bytes, 2) == abi.OK;
    } else if (value < 65536) {
        const bytes = [_]u8{ base | 25, @intCast(value >> 8), @intCast(value & 0xFF) };
        return if_buf_append(out, &bytes, 3) == abi.OK;
    } else if (value < 4294967296) {
        var bytes: [5]u8 = undefined;
        bytes[0] = base | 26;
        var i: usize = 0;
        while (i < 4) : (i += 1) bytes[1 + i] = @intCast((value >> @intCast((3 - i) * 8)) & 0xFF);
        return if_buf_append(out, &bytes, 5) == abi.OK;
    }
    var bytes: [9]u8 = undefined;
    bytes[0] = base | 27;
    var i: usize = 0;
    while (i < 8) : (i += 1) bytes[1 + i] = @intCast((value >> @intCast((7 - i) * 8)) & 0xFF);
    return if_buf_append(out, &bytes, 9) == abi.OK;
}
fn cborAppendBstr(out: *abi.Buf, bytes: [*]const u8, len: usize) bool {
    if (!cborAppendHead(out, 2, len)) return false;
    if (len > 0 and if_buf_append(out, bytes, len) != abi.OK) return false;
    return true;
}
fn coseSigStructure(context: []const u8, body_protected: [*]const u8, body_protected_len: usize, signer_protected: ?[*]const u8, signer_protected_len: usize, external_null: bool, payload: [*]const u8, payload_len: usize, out: *abi.Buf) bool {
    const field_count: u64 = if (signer_protected != null) 5 else 4;
    if (!cborAppendHead(out, 4, field_count)) return false;
    if (!cborAppendHead(out, 3, context.len)) return false;
    if (if_buf_append(out, context.ptr, context.len) != abi.OK) return false;
    if (!cborAppendBstr(out, body_protected, body_protected_len)) return false;
    if (signer_protected) |signer| {
        if (!cborAppendBstr(out, signer, signer_protected_len)) return false;
    }
    if (external_null) {
        if (if_buf_append_char(out, 0xF6) != abi.OK) return false;
    } else {
        if (!cborAppendBstr(out, payload, 0)) return false;
    }
    if (!cborAppendBstr(out, payload, payload_len)) return false;
    return true;
}
fn ecdsaRawToDer(raw: [*]const u8, raw_len: usize, out: *[160]u8, out_len: *usize) bool {
    if (raw_len == 0 or raw_len % 2 != 0 or raw_len > 132) return false;
    const half = raw_len / 2;
    var pos: usize = 2;
    var part: usize = 0;
    while (part < 2) : (part += 1) {
        var start = part * half;
        var end = start + half;
        while (start + 1 < end and raw[start] == 0) start += 1;
        const need_pad = raw[start] & 0x80 != 0;
        const int_len = (end - start) + @as(usize, if (need_pad) 1 else 0);
        if (pos + 2 + int_len > out.len) return false;
        out[pos] = 0x02;
        out[pos + 1] = @intCast(int_len);
        pos += 2;
        if (need_pad) {
            out[pos] = 0;
            pos += 1;
        }
        _ = c.memcpy(out[pos..].ptr, raw + start, end - start);
        pos += end - start;
        _ = &end;
    }
    out[0] = 0x30;
    out[1] = @intCast(pos - 2);
    out_len.* = pos;
    return true;
}
fn coseVerifyWithCert(alg: i64, cert: [*]const u8, cert_len: usize, message: [*]const u8, message_len: usize, signature: [*]const u8, signature_len: usize) bool {
    var spki: [*]const u8 = undefined;
    var spki_len: usize = 0;
    if (!certSpki(cert, cert_len, &spki, &spki_len)) return false;
    const hash_alg: ?c_int = switch (alg) {
        -7, -9, -37, -257 => 0,
        -35, -51, -38, -258 => 1,
        -36, -52, -39, -259 => 2,
        else => null,
    };
    if (alg == -8) {
        var point: [*]const u8 = undefined;
        var point_len: usize = 0;
        if (!spkiEcPoint(spki, spki_len, &point, &point_len)) return false;
        if (point_len != 32 or signature_len != 64) return false;
        return if_ed25519_verify(point, message, message_len, signature) == abi.OK;
    }
    const hash = hash_alg orelse return false;
    var digest: [64]u8 = undefined;
    const digest_len: usize = if (hash == 0) 32 else if (hash == 1) 48 else 64;
    const hash_rc = if (hash == 0) if_sha256(message, message_len, &digest) else if (hash == 1) if_sha384(message, message_len, &digest) else if_sha512(message, message_len, &digest);
    if (hash_rc != abi.OK) return false;
    if (alg == -7 or alg == -9 or alg == -35 or alg == -51 or alg == -36 or alg == -52) {
        var point: [*]const u8 = undefined;
        var point_len: usize = 0;
        if (!spkiEcPoint(spki, spki_len, &point, &point_len)) return false;
        const curve: c_int = switch (point_len) {
            65 => 0,
            97 => 1,
            133 => 2,
            else => return false,
        };
        const coord_len: usize = (point_len - 1) / 2;
        if (signature_len != coord_len * 2) return false;
        var der: [160]u8 = undefined;
        var der_len: usize = 0;
        if (!ecdsaRawToDer(signature, signature_len, &der, &der_len)) return false;
        return if_ecdsa_verify(curve, point, point_len, &digest, digest_len, &der, der_len) == abi.OK;
    }
    var n_ptr: [*]const u8 = undefined;
    var n_len: usize = 0;
    var e_ptr: [*]const u8 = undefined;
    var e_len: usize = 0;
    if (!spkiRsaParts(spki, spki_len, &n_ptr, &n_len, &e_ptr, &e_len)) return false;
    if (alg == -37 or alg == -38 or alg == -39) {
        return if_rsa_pss_verify(hash, hash, @intCast(digest_len), n_ptr, n_len, e_ptr, e_len, &digest, digest_len, signature, signature_len) == abi.OK;
    }
    return if_rsa_pkcs1_verify(hash, n_ptr, n_len, e_ptr, e_len, &digest, digest_len, signature, signature_len) == abi.OK;
}
fn coseAlgSupported(alg: i64) bool {
    return switch (alg) {
        -7, -8, -9, -35, -36, -37, -38, -39, -51, -52, -257, -258, -259 => true,
        else => false,
    };
}
fn coseVerifySignature(alg: i64, certs: *const CoseCerts, context: []const u8, body_protected: [*]const u8, body_protected_len: usize, signer_protected: ?[*]const u8, signer_protected_len: usize, payload: [*]const u8, payload_len: usize, signature: [*]const u8, signature_len: usize) bool {
    var attempt: usize = 0;
    while (attempt < 2) : (attempt += 1) {
        var message = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(message.data);
        if (!coseSigStructure(context, body_protected, body_protected_len, signer_protected, signer_protected_len, attempt == 0, payload, payload_len, &message)) return false;
        const message_data = message.data orelse return false;
        var i: usize = 0;
        while (i < certs.count) : (i += 1) {
            if (coseVerifyWithCert(alg, certs.ptrs[i], certs.lens[i], message_data, message.len, signature, signature_len)) return true;
        }
    }
    return false;
}
fn xpiCoseVerify(data: [*]const u8, len: usize) bool {
    var manifest_entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
    var sig_entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
    if (!zipFindEntry(data, len, "META-INF/cose.manifest", &manifest_entry)) return false;
    if (!zipFindEntry(data, len, "META-INF/cose.sig", &sig_entry)) return false;
    if (!xpiVerifyDigestsFor(data, len, "META-INF/cose.manifest")) return false;
    var manifest = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(manifest.data);
    var sig = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(sig.data);
    if (zipExtractEntry(data, len, &manifest_entry, &manifest) != abi.OK) return false;
    if (zipExtractEntry(data, len, &sig_entry, &sig) != abi.OK) return false;
    const manifest_data = manifest.data orelse return false;
    const sig_data = sig.data orelse return false;
    var pos: usize = 0;
    var first = cborRead(sig_data, sig.len, pos) orelse return false;
    if (first.major == 6) {
        if (first.arg != 98 and first.arg != 18) return false;
        pos = first.content_off;
        first = cborRead(sig_data, sig.len, pos) orelse return false;
    }
    if (first.major != 4 or first.arg != 4) return false;
    if ((cborSkip(sig_data, sig.len, pos, 0) orelse return false) != sig.len) return false;
    var field_pos: [4]usize = undefined;
    var p = first.content_off;
    var fi: usize = 0;
    while (fi < 4) : (fi += 1) {
        field_pos[fi] = p;
        p = cborSkip(sig_data, sig.len, p, 0) orelse return false;
    }
    const body_protected_item = cborRead(sig_data, sig.len, field_pos[0]) orelse return false;
    if (body_protected_item.major != 2) return false;
    const body_protected = sig_data + body_protected_item.content_off;
    const body_protected_len: usize = @intCast(body_protected_item.arg);
    var body_headers = CoseHeaders{};
    if (!coseParseProtected(body_protected, body_protected_len, &body_headers)) return false;
    if (!coseParseHeaderMap(sig_data, sig.len, field_pos[1], &body_headers)) return false;
    const payload_item = cborRead(sig_data, sig.len, field_pos[2]) orelse return false;
    if (payload_item.major == 2) {
        if (payload_item.arg != manifest.len) return false;
        if (manifest.len > 0 and c.memcmp(sig_data + payload_item.content_off, manifest_data, manifest.len) != 0) return false;
    } else if (!(payload_item.major == 7 and payload_item.arg == 22)) return false;
    const fourth = cborRead(sig_data, sig.len, field_pos[3]) orelse return false;
    if (fourth.major == 2) {
        const alg = body_headers.alg orelse return false;
        if (!coseAlgSupported(alg) or body_headers.certs.count == 0) return false;
        return coseVerifySignature(alg, &body_headers.certs, "Signature1", body_protected, body_protected_len, null, 0, manifest_data, manifest.len, sig_data + fourth.content_off, @intCast(fourth.arg));
    }
    if (fourth.major != 4 or fourth.arg == 0 or fourth.arg > 16) return false;
    var verified_any = false;
    var sp = fourth.content_off;
    var si: u64 = 0;
    while (si < fourth.arg) : (si += 1) {
        const signer = cborRead(sig_data, sig.len, sp) orelse return false;
        if (signer.major != 4 or signer.arg != 3) return false;
        var signer_fields: [3]usize = undefined;
        var q = signer.content_off;
        var qi: usize = 0;
        while (qi < 3) : (qi += 1) {
            signer_fields[qi] = q;
            q = cborSkip(sig_data, sig.len, q, 0) orelse return false;
        }
        const signer_protected_item = cborRead(sig_data, sig.len, signer_fields[0]) orelse return false;
        if (signer_protected_item.major != 2) return false;
        const signer_protected = sig_data + signer_protected_item.content_off;
        const signer_protected_len: usize = @intCast(signer_protected_item.arg);
        var headers = CoseHeaders{};
        headers.certs = body_headers.certs;
        if (!coseParseProtected(signer_protected, signer_protected_len, &headers)) return false;
        if (!coseParseHeaderMap(sig_data, sig.len, signer_fields[1], &headers)) return false;
        const signature_item = cborRead(sig_data, sig.len, signer_fields[2]) orelse return false;
        if (signature_item.major != 2) return false;
        const alg = headers.alg orelse body_headers.alg orelse return false;
        if (coseAlgSupported(alg) and headers.certs.count > 0) {
            if (coseVerifySignature(alg, &headers.certs, "Signature", body_protected, body_protected_len, signer_protected, signer_protected_len, manifest_data, manifest.len, sig_data + signature_item.content_off, @intCast(signature_item.arg))) {
                verified_any = true;
            }
        }
        sp = cborSkip(sig_data, sig.len, sp, 0) orelse return false;
    }
    return verified_any;
}
fn xpiVerifyFull(data: [*]const u8, len: usize) bool {
    var probe = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
    const has_cose_manifest = zipFindEntry(data, len, "META-INF/cose.manifest", &probe);
    const has_cose_sig = zipFindEntry(data, len, "META-INF/cose.sig", &probe);
    if (has_cose_manifest != has_cose_sig) return false;
    if (has_cose_sig and !xpiCoseVerify(data, len)) return false;
    const has_manifest = zipFindEntry(data, len, "META-INF/manifest.mf", &probe);
    const has_rsa = zipFindEntry(data, len, "META-INF/mozilla.rsa", &probe);
    if (!has_manifest) return has_cose_sig;
    if (!xpiVerifyDigests(data, len)) return false;
    if (!has_rsa) return has_cose_sig;
    var rsa_entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
    _ = zipFindEntry(data, len, "META-INF/mozilla.rsa", &rsa_entry);
    var sf_entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
    if (!zipFindEntry(data, len, "META-INF/mozilla.sf", &sf_entry)) return false;
    var rsa = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(rsa.data);
    var sf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(sf.data);
    if (zipExtractEntry(data, len, &rsa_entry, &rsa) != abi.OK) return false;
    if (zipExtractEntry(data, len, &sf_entry, &sf) != abi.OK) return false;
    const rsa_data = rsa.data orelse return false;
    const sf_data = sf.data orelse return false;
    var manifest_entry = ZipEntry{ .name = "", .method = 0, .crc = 0, .comp_size = 0, .size = 0, .local_offset = 0 };
    if (zipFindEntry(data, len, "META-INF/manifest.mf", &manifest_entry)) {
        var manifest = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(manifest.data);
        if (zipExtractEntry(data, len, &manifest_entry, &manifest) != abi.OK) return false;
        const mdata = manifest.data orelse return false;
        var digest: [32]u8 = undefined;
        if (if_sha256(mdata, manifest.len, &digest) != abi.OK) return false;
        var encoded = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(encoded.data);
        if (!base64EncodeBuf(&digest, 32, &encoded)) return false;
        const enc_data = encoded.data orelse return false;
        if (indexOf(sf_data[0..sf.len], enc_data[0..encoded.len]) == null) return false;
    }
    return xpiPkcs7Verify(rsa_data, rsa.len, sf_data, sf.len);
}
fn base64EncodeBuf(data: [*]const u8, len: usize, out: *abi.Buf) bool {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var i: usize = 0;
    while (i < len) : (i += 3) {
        const rem = len - i;
        const v: u32 = (@as(u32, data[i]) << 16) | (if (rem > 1) @as(u32, data[i + 1]) << 8 else 0) | (if (rem > 2) @as(u32, data[i + 2]) else 0);
        var chars: [4]u8 = .{ alphabet[(v >> 18) & 63], alphabet[(v >> 12) & 63], '=', '=' };
        if (rem > 1) chars[2] = alphabet[(v >> 6) & 63];
        if (rem > 2) chars[3] = alphabet[v & 63];
        if (if_buf_append(out, &chars, 4) != abi.OK) return false;
    }
    return true;
}
fn base64DecodeText(text: []const u8, out: *abi.Buf) bool {
    var vals: [4]u8 = undefined;
    var n: usize = 0;
    for (text) |ch| {
        if (ch == '=' or ch == ' ' or ch == '\n' or ch == '\r' or ch == '\t') continue;
        const value: ?u8 = if (ch >= 'A' and ch <= 'Z') ch - 'A' else if (ch >= 'a' and ch <= 'z') ch - 'a' + 26 else if (ch >= '0' and ch <= '9') ch - '0' + 52 else if (ch == '+' or ch == '-') 62 else if (ch == '/' or ch == '_') 63 else null;
        vals[n] = value orelse return false;
        n += 1;
        if (n == 4) {
            var bytes: [3]u8 = .{ (vals[0] << 2) | (vals[1] >> 4), (vals[1] << 4) | (vals[2] >> 2), (vals[2] << 6) | vals[3] };
            if (if_buf_append(out, &bytes, 3) != abi.OK) return false;
            n = 0;
        }
    }
    if (n == 2) {
        const byte: u8 = (vals[0] << 2) | (vals[1] >> 4);
        if (if_buf_append(out, @ptrCast(&byte), 1) != abi.OK) return false;
    } else if (n == 3) {
        var bytes: [2]u8 = .{ (vals[0] << 2) | (vals[1] >> 4), (vals[1] << 4) | (vals[2] >> 2) };
        if (if_buf_append(out, &bytes, 2) != abi.OK) return false;
    } else if (n == 1) return false;
    return true;
}
fn gzipDecompress(data: [*]const u8, len: usize, expected: usize, out: *abi.Buf) c_int {
    if (len < 18 or data[0] != 0x1F or data[1] != 0x8B or data[2] != 8) return abi.ERR_PARSE;
    const flg = data[3];
    var hdr: usize = 10;
    if (flg & 0x04 != 0) {
        if (hdr + 2 > len) return abi.ERR_PARSE;
        hdr += 2 + (@as(usize, data[hdr]) | (@as(usize, data[hdr + 1]) << 8));
    }
    if (flg & 0x08 != 0) {
        while (hdr < len and data[hdr] != 0) hdr += 1;
        hdr += 1;
    }
    if (flg & 0x10 != 0) {
        while (hdr < len and data[hdr] != 0) hdr += 1;
        hdr += 1;
    }
    if (flg & 0x02 != 0) hdr += 2;
    if (hdr + 8 > len) return abi.ERR_PARSE;
    const before = out.len;
    const rc = inflateRaw(data + hdr, len - hdr - 8, expected, out);
    if (rc != abi.OK) {
        out.len = before;
        return rc;
    }
    const stored_crc = rd32le(data + len - 8);
    const stored_size = rd32le(data + len - 4);
    if (out.len > before) {
        const out_data = out.data orelse return abi.ERR_OOM;
        if (crc32Of(out_data + before, out.len - before) != stored_crc) {
            out.len = before;
            return abi.ERR_PARSE;
        }
    } else if (stored_crc != 0) {
        out.len = before;
        return abi.ERR_PARSE;
    }
    if ((out.len - before) & 0xFFFFFFFF != stored_size) {
        out.len = before;
        return abi.ERR_PARSE;
    }
    return abi.OK;
}
fn sniffDecompress(data: [*]const u8, len: usize, expected: usize, out: *abi.Buf) c_int {
    const before = out.len;
    var rc: c_int = abi.ERR_UNSUPPORTED;
    if (len >= 3 and c.memcmp(data, "BZh", 3) == 0) {
        rc = bzip2Decompress(data, len, expected, out);
    } else if (len >= 6 and data[0] == 0xFD and data[1] == '7' and data[2] == 'z' and data[3] == 'X' and data[4] == 'Z' and data[5] == 0) {
        rc = xzDecompress(data, len, expected, true, out);
    } else if (len >= 2 and data[0] == 0x1F and data[1] == 0x8B) {
        rc = gzipDecompress(data, len, expected, out);
    } else if (len >= 2 and data[0] == 0x78) {
        rc = inflateRaw(data + 2, len - 2, expected, out);
    } else if (len >= 13 and data[0] <= 224) {
        rc = lzmaAloneDecompress(data, len, expected, true, out);
    }
    if (rc != abi.OK) out.len = before;
    return rc;
}
fn xarToc(data: [*]const u8, len: usize, out_toc: *abi.Buf, out_heap: *usize) c_int {
    if (len < 28 or c.memcmp(data, "xar!", 4) != 0) return abi.ERR_PARSE;
    const header_size: usize = (@as(usize, data[4]) << 8) | data[5];
    const toc_comp_u = rd64be(data + 8);
    const toc_uncomp_u = rd64be(data + 16);
    if (toc_comp_u > len or toc_uncomp_u > 64 * 1024 * 1024) return abi.ERR_PARSE;
    const toc_comp: usize = @intCast(toc_comp_u);
    const toc_uncomp: usize = @intCast(toc_uncomp_u);
    if (header_size > len or toc_comp > len - header_size) return abi.ERR_PARSE;
    out_heap.* = header_size + toc_comp;
    const toc_data = data + header_size;
    if (toc_comp == toc_uncomp and (toc_comp < 2 or toc_data[0] == '<')) {
        if (if_buf_append(out_toc, toc_data, toc_comp) != abi.OK) return abi.ERR_OOM;
        return abi.OK;
    }
    return sniffDecompress(toc_data, toc_comp, toc_uncomp, out_toc);
}
fn xmlTagText(xml: []const u8, tag: []const u8, from: usize) ?[]const u8 {
    var open_buf: [64]u8 = undefined;
    if (tag.len + 2 > open_buf.len) return null;
    open_buf[0] = '<';
    _ = c.memcpy(open_buf[1..], tag.ptr, tag.len);
    open_buf[tag.len + 1] = '>';
    const idx = indexOf(xml[from..], open_buf[0 .. tag.len + 2]) orelse return null;
    const start = from + idx + tag.len + 2;
    var close_buf: [64]u8 = undefined;
    close_buf[0] = '<';
    close_buf[1] = '/';
    _ = c.memcpy(close_buf[2..], tag.ptr, tag.len);
    close_buf[tag.len + 2] = '>';
    const end_idx = indexOf(xml[start..], close_buf[0 .. tag.len + 3]) orelse return null;
    return xml[start .. start + end_idx];
}
fn parseUsizeText(s: []const u8) usize {
    var v: usize = 0;
    for (s) |ch| {
        if (ch >= '0' and ch <= '9') v = v * 10 + (ch - '0');
    }
    return v;
}
const XarEntry = struct {
    name_buf: [1024]u8 = @splat(0),
    name_len: usize = 0,
    offset: usize = 0,
    size: usize = 0,
    length: usize = 0,
    encoding: []const u8 = "application/octet-stream",
    fn name(self: *const XarEntry) []const u8 {
        return self.name_buf[0..self.name_len];
    }
};
const XarFrame = struct {
    name: []const u8 = "",
    is_dir: bool = false,
    has_data: bool = false,
    offset: usize = 0,
    size: usize = 0,
    length: usize = 0,
    encoding: []const u8 = "application/octet-stream",
};
fn xarParseFrameHeader(segment: []const u8, frame: *XarFrame) void {
    if (xmlTagText(segment, "name", 0)) |n| frame.name = n;
    if (xmlTagText(segment, "type", 0)) |t| frame.is_dir = ciEqSlice(t, "directory");
    if (xmlTagText(segment, "offset", 0)) |o| {
        frame.offset = parseUsizeText(o);
        frame.has_data = true;
    }
    if (xmlTagText(segment, "size", 0)) |z| frame.size = parseUsizeText(z);
    if (xmlTagText(segment, "length", 0)) |l| frame.length = parseUsizeText(l);
    if (indexOf(segment, "style=\"")) |enc_idx| {
        const enc_start = enc_idx + 7;
        var enc_end = enc_start;
        while (enc_end < segment.len and segment[enc_end] != '"') enc_end += 1;
        frame.encoding = segment[enc_start..enc_end];
    }
}
fn xarEntries(toc: []const u8, entries: ?[*]XarEntry, cap: usize) usize {
    var count: usize = 0;
    var frames: [32]XarFrame = @splat(.{});
    var depth: usize = 0;
    var pos: usize = 0;
    while (pos < toc.len) {
        const open_rel = indexOf(toc[pos..], "<file");
        const close_rel = indexOf(toc[pos..], "</file>");
        if (open_rel == null and close_rel == null) break;
        const is_close = close_rel != null and (open_rel == null or close_rel.? < open_rel.?);
        if (is_close) {
            const at = pos + close_rel.?;
            if (depth > 0) {
                xarParseFrameHeader(toc[pos..at], &frames[depth - 1]);
                const frame = frames[depth - 1];
                if (!frame.is_dir and frame.has_data and frame.name.len > 0) {
                    if (count < cap) {
                        if (entries) |list| {
                            var entry = XarEntry{ .offset = frame.offset, .size = frame.size, .length = frame.length, .encoding = frame.encoding };
                            var nlen: usize = 0;
                            var fi: usize = 0;
                            while (fi < depth) : (fi += 1) {
                                const part = frames[fi].name;
                                if (part.len == 0) continue;
                                if (nlen > 0 and nlen < entry.name_buf.len) {
                                    entry.name_buf[nlen] = '/';
                                    nlen += 1;
                                }
                                const take = @min(part.len, entry.name_buf.len - nlen);
                                _ = c.memcpy(entry.name_buf[nlen..].ptr, part.ptr, take);
                                nlen += take;
                            }
                            entry.name_len = nlen;
                            list[count] = entry;
                        }
                    }
                    count += 1;
                }
                depth -= 1;
            }
            pos = at + 7;
        } else {
            const at = pos + open_rel.?;
            if (depth > 0) xarParseFrameHeader(toc[pos..at], &frames[depth - 1]);
            var tag_end = at;
            while (tag_end < toc.len and toc[tag_end] != '>') tag_end += 1;
            if (tag_end >= toc.len) break;
            const self_closing = tag_end > at and toc[tag_end - 1] == '/';
            if (!self_closing and depth < frames.len) {
                frames[depth] = .{};
                depth += 1;
            }
            pos = tag_end + 1;
        }
    }
    return count;
}
fn xarEntriesAlloc(toc: []const u8, out_entries: *?[*]XarEntry) usize {
    out_entries.* = null;
    const count = xarEntries(toc, null, 0);
    if (count == 0) return 0;
    const mem = c.malloc(count * @sizeOf(XarEntry)) orelse return 0;
    const entries: [*]XarEntry = @ptrCast(@alignCast(mem));
    _ = xarEntries(toc, entries, count);
    out_entries.* = entries;
    return count;
}
fn xarEntryContent(data: [*]const u8, len: usize, heap: usize, entry: *const XarEntry, out: *abi.Buf) c_int {
    const stored_len = if (entry.length > 0) entry.length else entry.size;
    if (heap > len or entry.offset > len - heap or stored_len > len - heap - entry.offset) return abi.ERR_PARSE;
    const stored = data + heap + entry.offset;
    const before = out.len;
    var rc: c_int = abi.ERR_UNSUPPORTED;
    if (ciEqSlice(entry.encoding, "application/x-gzip") or ciEqSlice(entry.encoding, "application/gzip")) {
        rc = gzipDecompress(stored, stored_len, entry.size, out);
    } else if (ciEqSlice(entry.encoding, "application/x-bzip2") or ciEqSlice(entry.encoding, "application/bzip2")) {
        rc = bzip2Decompress(stored, stored_len, entry.size, out);
    } else if (ciEqSlice(entry.encoding, "application/x-lzma") or ciEqSlice(entry.encoding, "application/x-xz") or ciEqSlice(entry.encoding, "application/xz")) {
        rc = lzmaFamilyDecompress(stored, stored_len, entry.size, true, out);
    } else if (ciEqSlice(entry.encoding, "application/x-deflate") or ciEqSlice(entry.encoding, "application/deflate") or ciEqSlice(entry.encoding, "application/zlib")) {
        rc = sniffDecompress(stored, stored_len, entry.size, out);
    } else if (ciEqSlice(entry.encoding, "application/octet-stream") or entry.encoding.len == 0) {
        if (stored_len < entry.size) return abi.ERR_PARSE;
        if (if_buf_append(out, stored, entry.size) != abi.OK) return abi.ERR_OOM;
        return abi.OK;
    }
    if (rc != abi.OK) {
        out.len = before;
        return rc;
    }
    if (out.len - before != entry.size) {
        out.len = before;
        return abi.ERR_PARSE;
    }
    return abi.OK;
}
fn xarInfo(data: [*]const u8, len: usize, out: *abi.Buf) c_int {
    var toc = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(toc.data);
    var heap: usize = 0;
    const rc = xarToc(data, len, &toc, &heap);
    if (rc != abi.OK) return rc;
    const toc_data = toc.data orelse return abi.ERR_OOM;
    var entries: ?[*]XarEntry = null;
    const count = xarEntriesAlloc(toc_data[0..toc.len], &entries);
    defer c.free(entries);
    if (if_buf_appendf(out, "{\"kind\":\"safariextz\",\"verified\":%s,\"has_signature\":%s,\"entries\":%zu,\"files\":[", if (xarVerify(data, len) == abi.OK) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (indexOf(toc_data[0..toc.len], "<signature") != null) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), count) != abi.OK) return abi.ERR_OOM;
    if (entries) |list| {
        var i: usize = 0;
        while (i < count) : (i += 1) {
            if (i > 0 and if_buf_append_char(out, ',') != abi.OK) return abi.ERR_OOM;
            if (appendJsonEscapedSlice(out, list[i].name()) != abi.OK) return abi.ERR_OOM;
        }
    }
    if (if_buf_append_char(out, ']') != abi.OK) return abi.ERR_OOM;
    if (entries) |list| {
        var best: ?usize = null;
        var best_depth: usize = 0;
        var i: usize = 0;
        while (i < count) : (i += 1) {
            const base = entryBasename(list[i].name());
            if (!ciEqSlice(base, "manifest.json") and !ciEqSlice(base, "Info.plist")) continue;
            var depth: usize = 0;
            for (list[i].name()) |ch| {
                if (ch == '/') depth += 1;
            }
            const better = best == null or depth < best_depth or (depth == best_depth and ciEqSlice(base, "manifest.json"));
            if (better) {
                best = i;
                best_depth = depth;
            }
        }
        if (best) |idx| {
            var content = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(content.data);
            if (xarEntryContent(data, len, heap, &list[idx], &content) == abi.OK and content.len > 0) {
                var json_text = abi.Buf{ .data = null, .len = 0, .cap = 0 };
                defer c.free(json_text.data);
                var use_text: ?[*]const u8 = content.data;
                var use_len = content.len;
                if (ciEqSlice(entryBasename(list[idx].name()), "Info.plist")) {
                    const cdata = content.data orelse return abi.ERR_OOM;
                    if (synthManifestJson(cdata[0..content.len], 4, &json_text)) {
                        use_text = json_text.data;
                        use_len = json_text.len;
                    } else {
                        use_text = null;
                    }
                }
                if (use_text) |ut| {
                    var manifest: ?*abi.ExtManifest = null;
                    var err_buf: [128]u8 = undefined;
                    if (if_ext_parse_manifest(ut, use_len, 4, &manifest, &err_buf, err_buf.len) == abi.OK) {
                        if (manifest) |m| {
                            defer if_ext_manifest_destroy(m);
                            if (if_buf_append_str(out, ",\"manifest\":") != abi.OK) return abi.ERR_OOM;
                            if (appendManifestJson(out, m) != abi.OK) return abi.ERR_OOM;
                        }
                    }
                }
            }
        }
    }
    if (if_buf_append_char(out, '}') != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}
fn xarVerify(data: [*]const u8, len: usize) c_int {
    var toc = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(toc.data);
    var heap: usize = 0;
    const rc = xarToc(data, len, &toc, &heap);
    if (rc != abi.OK) return rc;
    const toc_data = toc.data orelse return abi.ERR_OOM;
    const toc_text = toc_data[0..toc.len];
    var signature_verified = false;
    if (indexOf(toc_text, "<checksum")) |checksum_pos| {
        const block = toc_text[checksum_pos..];
        const offset_text = xmlTagText(block, "offset", 0) orelse return abi.ERR_PARSE;
        const size_text = xmlTagText(block, "size", 0) orelse return abi.ERR_PARSE;
        const offset = parseUsizeText(offset_text);
        const size = parseUsizeText(size_text);
        if (heap + offset + size > len) return abi.ERR_PARSE;
        if (size == 20) {
            var digest: [20]u8 = undefined;
            if (if_sha1(toc_data, toc.len, &digest) != abi.OK) return abi.ERR_INVALID;
            if (c.memcmp(data + heap + offset, &digest, 20) != 0) return abi.ERR_INVALID;
        } else if (size == 32) {
            var digest: [32]u8 = undefined;
            if (if_sha256(toc_data, toc.len, &digest) != abi.OK) return abi.ERR_INVALID;
            if (c.memcmp(data + heap + offset, &digest, 32) != 0) return abi.ERR_INVALID;
        }
    }
    if (indexOf(toc_text, "<signature")) |sig_pos| {
        const block = toc_text[sig_pos..];
        const offset_text = xmlTagText(block, "offset", 0) orelse return abi.ERR_PARSE;
        const size_text = xmlTagText(block, "size", 0) orelse return abi.ERR_PARSE;
        const offset = parseUsizeText(offset_text);
        const size = parseUsizeText(size_text);
        if (heap + offset + size > len) return abi.ERR_PARSE;
        const cert_text = xmlTagText(block, "cert", 0) orelse return abi.ERR_NOT_FOUND;
        var cert = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(cert.data);
        if (!base64DecodeText(cert_text, &cert)) return abi.ERR_PARSE;
        const cert_data = cert.data orelse return abi.ERR_OOM;
        var spki: [*]const u8 = undefined;
        var spki_len: usize = 0;
        if (!certSpki(cert_data, cert.len, &spki, &spki_len)) return abi.ERR_PARSE;
        if (!rsaPkcs1Sha1Verify(spki, spki_len, data + heap + offset, size, toc_data, toc.len)) {
            var n_ptr: [*]const u8 = undefined;
            var n_len: usize = 0;
            var e_ptr: [*]const u8 = undefined;
            var e_len: usize = 0;
            var digest: [32]u8 = undefined;
            const ok256 = spkiRsaParts(spki, spki_len, &n_ptr, &n_len, &e_ptr, &e_len) and if_sha256(toc_data, toc.len, &digest) == abi.OK and if_rsa_pkcs1_verify(0, n_ptr, n_len, e_ptr, e_len, &digest, 32, data + heap + offset, size) == abi.OK;
            if (!ok256) return abi.ERR_INVALID;
        }
        signature_verified = true;
    }
    if (!signature_verified) return abi.ERR_NOT_FOUND;
    return abi.OK;
}
fn xarExtract(data: [*]const u8, len: usize, dest_dir: [*:0]const u8, out_manifest: ?*?*abi.ExtManifest) c_int {
    var toc = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(toc.data);
    var heap: usize = 0;
    const rc = xarToc(data, len, &toc, &heap);
    if (rc != abi.OK) return rc;
    const toc_data = toc.data orelse return abi.ERR_OOM;
    var entries: ?[*]XarEntry = null;
    const count = xarEntriesAlloc(toc_data[0..toc.len], &entries);
    defer c.free(entries);
    const list = entries orelse return abi.ERR_PARSE;
    var i: usize = 0;
    while (i < count) : (i += 1) {
        if (!isSafeEntryName(list[i].name())) return abi.ERR_INVALID;
    }
    if (count >= 2) {
        if (count > 1000000) return abi.ERR_INVALID;
        var dup_cap: usize = 16;
        while (dup_cap < count * 2) dup_cap *= 2;
        const dup_raw = c.calloc(dup_cap, @sizeOf(usize)) orelse return abi.ERR_OOM;
        defer c.free(dup_raw);
        const dup_table: [*]usize = @ptrCast(@alignCast(dup_raw));
        i = 0;
        while (i < count) : (i += 1) {
            var slot = nameHashCi(list[i].name()) & (dup_cap - 1);
            var probes: usize = 0;
            while (dup_table[slot] != 0) {
                if (ciEqSlice(list[dup_table[slot] - 1].name(), list[i].name())) return abi.ERR_INVALID;
                slot = (slot + 1) & (dup_cap - 1);
                probes += 1;
                if (probes >= dup_cap) return abi.ERR_INVALID;
            }
            dup_table[slot] = i + 1;
        }
    }
    var manifest_idx: ?usize = null;
    var synth_idx: ?usize = null;
    var manifest_depth: usize = 0;
    var synth_depth: usize = 0;
    i = 0;
    while (i < count) : (i += 1) {
        const base = entryBasename(list[i].name());
        var depth: usize = 0;
        for (list[i].name()) |ch| {
            if (ch == '/') depth += 1;
        }
        if (ciEqSlice(base, "manifest.json")) {
            if (manifest_idx == null or depth < manifest_depth) {
                manifest_idx = i;
                manifest_depth = depth;
            }
        } else if (ciEqSlice(base, "Info.plist") or ciEqSlice(base, "config.xml")) {
            if (synth_idx == null or depth < synth_depth) {
                synth_idx = i;
                synth_depth = depth;
            }
        }
    }
    const chosen = manifest_idx orelse synth_idx;
    var strip_prefix: []const u8 = "";
    var manifest_prefix: []const u8 = "";
    if (chosen) |idx| {
        manifest_prefix = entryDirPrefix(list[idx].name());
        if (manifest_prefix.len > 0) {
            var all_under = true;
            var ai: usize = 0;
            while (ai < count) : (ai += 1) {
                const nm = list[ai].name();
                if (nm.len < manifest_prefix.len or !ciEqSlice(nm[0..manifest_prefix.len], manifest_prefix)) {
                    all_under = false;
                    break;
                }
            }
            if (all_under) strip_prefix = manifest_prefix;
        }
    }
    const dest = abi.sliceZ(dest_dir);
    makeDirsFor(dest);
    _ = mkdir(dest_dir, 0o755);
    i = 0;
    while (i < count) : (i += 1) {
        const entry = &list[i];
        var rel = entry.name();
        if (strip_prefix.len > 0) rel = rel[strip_prefix.len..];
        if (rel.len == 0) continue;
        var content = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(content.data);
        const crc = xarEntryContent(data, len, heap, entry, &content);
        if (crc != abi.OK) return crc;
        var full = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(full.data);
        if (if_buf_append_str(&full, dest_dir) != abi.OK) return abi.ERR_OOM;
        if (dest.len == 0 or dest[dest.len - 1] != '/') {
            if (if_buf_append_char(&full, '/') != abi.OK) return abi.ERR_OOM;
        }
        if (if_buf_append(&full, rel.ptr, rel.len) != abi.OK) return abi.ERR_OOM;
        const full_data = full.data orelse return abi.ERR_OOM;
        makeDirsFor(full_data[0..full.len]);
        const f = c.fopen(@ptrCast(full_data), "wb") orelse return abi.ERR_IO;
        if (content.len > 0) {
            const cdata = content.data orelse {
                _ = c.fclose(f);
                return abi.ERR_OOM;
            };
            if (c.fwrite(cdata, 1, content.len, f) != content.len) {
                _ = c.fclose(f);
                return abi.ERR_IO;
            }
        }
        _ = c.fclose(f);
    }
    const effective_prefix: []const u8 = if (strip_prefix.len > 0) "" else manifest_prefix;
    if (out_manifest) |out_ptr| {
        const idx = chosen orelse return abi.ERR_NOT_FOUND;
        var content = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(content.data);
        if (xarEntryContent(data, len, heap, &list[idx], &content) != abi.OK) return abi.ERR_PARSE;
        var json_text = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(json_text.data);
        var use_text: ?[*]const u8 = content.data;
        var use_len = content.len;
        if (manifest_idx == null) {
            const cdata = content.data orelse return abi.ERR_OOM;
            if (!synthManifestJson(cdata[0..content.len], 4, &json_text)) return abi.ERR_PARSE;
            use_text = json_text.data;
            use_len = json_text.len;
        }
        var err_buf: [128]u8 = undefined;
        const mdata = use_text orelse return abi.ERR_OOM;
        const prc = if_ext_parse_manifest(mdata, use_len, 4, out_ptr, &err_buf, err_buf.len);
        if (prc != abi.OK) return prc;
        wireLocalesAndResolve(dest_dir, effective_prefix, out_ptr.*);
        return abi.OK;
    }
    wireLocalesAndResolve(dest_dir, effective_prefix, null);
    return abi.OK;
}
