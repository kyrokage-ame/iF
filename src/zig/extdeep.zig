const abi = @import("abi.zig");
const crypto = @import("crypto.zig");
const c = abi.c;
extern "c" fn mkdir(path: [*:0]const u8, mode: c_uint) c_int;
extern "c" fn ferror(stream: ?*anyopaque) c_int;
extern "c" fn cos(x: f64) f64;
extern "c" fn round(x: f64) f64;

extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;
extern fn if_arena_new(block_size: usize) ?*abi.Arena;
extern fn if_arena_destroy(a: ?*abi.Arena) void;
extern fn if_arena_strndup(a: ?*abi.Arena, s: [*]const u8, n: usize) ?[*:0]u8;
extern fn if_json_parse(arena: ?*abi.Arena, text: ?[*]const u8, len: usize, out: *?*abi.Json, err: ?[*]u8, errcap: usize) c_int;
extern fn if_json_get(obj: ?*const abi.Json, key: [*:0]const u8) ?*const abi.Json;
extern fn if_json_get_str(obj: ?*const abi.Json, key: [*:0]const u8, fallback: ?[*:0]const u8) ?[*:0]const u8;
extern fn if_png_encode(rgba: ?[*]const u8, width: c_int, height: c_int, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_zlib_decompress(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_deflate_decompress(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
extern fn if_x509_verify(chain_der: ?[*]const u8, chain_len: usize, anchors_der: ?[*]const u8, anchors_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) c_int;
extern fn if_x509_verify_pem(chain_pem: ?[*]const u8, chain_len: usize, anchors_pem: ?[*]const u8, anchors_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) c_int;
extern fn if_ext_install_package(path: ?[*:0]const u8, dest_dir: ?[*:0]const u8, require_verified: bool, out: ?*abi.Buf) c_int;
extern fn if_ext_store_classify(url: ?[*:0]const u8) c_int;
extern fn if_ext_match_pattern(pattern: ?[*:0]const u8, url: ?[*:0]const u8) bool;
extern fn if_http_get(url: ?[*:0]const u8, max_redirects: c_int, out: ?*abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int;
extern fn if_http_response_free(r: ?*abi.HttpResponse) void;

const json_bool: c_int = 1;
const json_number: c_int = 2;
const json_str: c_int = 3;
const json_array: c_int = 4;
const json_object: c_int = 5;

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
fn startsCi(s: []const u8, p: []const u8) bool {
    return s.len >= p.len and ciEq(s[0..p.len], p);
}
fn indexOf(s: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return 0;
    if (s.len < needle.len) return null;
    var i: usize = 0;
    const last_start = s.len - needle.len;
    while (i <= last_start) {
        const hit = c.memchr(s.ptr + i, needle[0], last_start + 1 - i) orelse return null;
        i = @intFromPtr(hit) - @intFromPtr(s.ptr);
        if (s[i + needle.len - 1] == needle[needle.len - 1] and c.memcmp(s.ptr + i, needle.ptr, needle.len) == 0) return i;
        i += 1;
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
fn readFile(path_z: [*:0]const u8, out: *abi.Buf, max_bytes: usize) c_int {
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
        if (n < chunk.len) {
            if (ferror(fp) != 0) return abi.ERR_IO;
            break;
        }
    }
    return abi.OK;
}
fn joinPath(out: *abi.Buf, parts: []const []const u8) c_int {
    for (parts, 0..) |part, i| {
        if (i > 0) {
            const prev = parts[i - 1];
            if (prev.len == 0 or prev[prev.len - 1] != '/') {
                const rc = if_buf_append_char(out, '/');
                if (rc != abi.OK) return rc;
            }
        }
        const rc = bufStr(out, part);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, 0);
}

const LocaleSet = struct {
    arena: ?*abi.Arena,
    root: ?*abi.Json,
    fallback_root: ?*abi.Json,
    locale: [*:0]u8,
    default_locale: [*:0]u8,
    ext_dir: [*:0]u8,
};
fn lastIndexOf(hay: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0 or hay.len < needle.len) return null;
    var i: usize = hay.len - needle.len;
    while (true) {
        if (eq(hay[i .. i + needle.len], needle)) return i;
        if (i == 0) return null;
        i -= 1;
    }
}
fn normalizeLocale(locale: []const u8, out: *[32]u8) []const u8 {
    if (locale.len > 31) {
        out[0] = 0;
        return out[0..0];
    }
    var n: usize = 0;
    for (locale) |ch| {
        const mapped: u8 = if (ch == '-') '_' else ch;
        const ok = (mapped >= 'a' and mapped <= 'z') or (mapped >= 'A' and mapped <= 'Z') or (mapped >= '0' and mapped <= '9') or mapped == '_';
        if (!ok) {
            out[0] = 0;
            return out[0..0];
        }
        out[n] = mapped;
        n += 1;
    }
    out[n] = 0;
    return out[0..n];
}
fn tryLoadMessages(ext_dir: []const u8, locale: []const u8, arena: ?*abi.Arena, out_root: *?*abi.Json) bool {
    if (locale.len == 0) return false;
    var path: abi.Buf = undefined;
    if_buf_init(&path);
    defer if_buf_free(&path);
    if (joinPath(&path, &.{ ext_dir, "_locales", locale, "messages.json" }) != abi.OK) return false;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    if (readFile(@ptrCast(path.data.?), &data, 16 * 1024 * 1024) != abi.OK) return false;
    var err_buf: [128]u8 = undefined;
    var root: ?*abi.Json = null;
    if (if_json_parse(arena, data.data, data.len, &root, &err_buf, err_buf.len) != abi.OK) return false;
    const root_ptr = root orelse return false;
    if (root_ptr.type != json_object) return false;
    out_root.* = root;
    return true;
}
export fn if_ext_locales_open(ext_dir: ?[*:0]const u8, locale: ?[*:0]const u8, default_locale: ?[*:0]const u8) callconv(.c) ?*LocaleSet {
    const dir = abi.sliceZ(ext_dir);
    if (dir.len == 0 or dir.len > 4096) return null;
    const set = abi.create(LocaleSet) orelse return null;
    _ = c.memset(set, 0, @sizeOf(LocaleSet));
    set.arena = if_arena_new(0);
    if (set.arena == null) {
        c.free(set);
        return null;
    }
    const want_raw = if (locale) |p| abi.sliceZ(p) else "en";
    const def_raw = if (default_locale) |p| abi.sliceZ(p) else "en";
    var want_buf: [32]u8 = undefined;
    var def_buf: [32]u8 = undefined;
    const want = normalizeLocale(want_raw, &want_buf);
    const def = normalizeLocale(def_raw, &def_buf);
    var root: ?*abi.Json = null;
    var loaded_locale: []const u8 = "";
    var candidates: [8][]const u8 = undefined;
    var cand_count: usize = 0;
    candidates[cand_count] = want;
    cand_count += 1;
    {
        var cur = want;
        while (cand_count < 5) {
            const us = lastIndexOf(cur, "_") orelse break;
            cur = cur[0..us];
            candidates[cand_count] = cur;
            cand_count += 1;
        }
    }
    candidates[cand_count] = def;
    cand_count += 1;
    {
        var cur = def;
        while (cand_count < 7) {
            const us = lastIndexOf(cur, "_") orelse break;
            cur = cur[0..us];
            candidates[cand_count] = cur;
            cand_count += 1;
        }
    }
    candidates[cand_count] = "en";
    cand_count += 1;
    var ci: usize = 0;
    while (ci < cand_count) : (ci += 1) {
        if (tryLoadMessages(dir, candidates[ci], set.arena, &root)) {
            loaded_locale = candidates[ci];
            break;
        }
    }
    if (root == null) {
        if_arena_destroy(set.arena);
        c.free(set);
        return null;
    }
    set.root = root;
    var fallback_root: ?*abi.Json = null;
    const fallback_candidates = [_][]const u8{ def, if (indexOf(def, "_")) |us| def[0..us] else def, "en", "en_US" };
    for (fallback_candidates) |cand| {
        if (cand.len == 0 or eq(cand, loaded_locale)) continue;
        if (tryLoadMessages(dir, cand, set.arena, &fallback_root)) break;
    }
    set.fallback_root = fallback_root;
    set.locale = abi.dupeZN(loaded_locale.ptr, loaded_locale.len) orelse {
        if_arena_destroy(set.arena);
        c.free(set);
        return null;
    };
    set.default_locale = abi.dupeZN(def.ptr, def.len) orelse {
        c.free(set.locale);
        if_arena_destroy(set.arena);
        c.free(set);
        return null;
    };
    set.ext_dir = abi.dupeZ(ext_dir.?) orelse {
        c.free(set.locale);
        c.free(set.default_locale);
        if_arena_destroy(set.arena);
        c.free(set);
        return null;
    };
    return set;
}
export fn if_ext_locales_close(set_in: ?*LocaleSet) callconv(.c) void {
    const set = set_in orelse return;
    if_arena_destroy(set.arena);
    c.free(set.locale);
    c.free(set.default_locale);
    c.free(set.ext_dir);
    c.free(set);
}
export fn if_ext_locales_locale(set_in: ?*const LocaleSet) callconv(.c) ?[*:0]const u8 {
    const set = set_in orelse return null;
    return set.locale;
}
fn substitutePlaceholders(entry: *const abi.Json, message: []const u8, subs: []const []const u8, out: *abi.Buf, depth: usize) c_int {
    if (depth > 16) return abi.ERR_PARSE;
    if (out.len > 1024 * 1024) return abi.ERR_INVALID;
    const placeholders = if_json_get(entry, "placeholders");
    var i: usize = 0;
    while (i < message.len) {
        if (out.len > 1024 * 1024) return abi.ERR_INVALID;
        if (message[i] == '$' and i + 1 < message.len) {
            if (message[i + 1] == '$') {
                const rc = if_buf_append_char(out, '$');
                if (rc != abi.OK) return rc;
                i += 2;
                continue;
            }
            if (message[i + 1] >= '1' and message[i + 1] <= '9') {
                const idx: usize = message[i + 1] - '1';
                if (idx < subs.len) {
                    const rc = bufStr(out, subs[idx]);
                    if (rc != abi.OK) return rc;
                }
                i += 2;
                continue;
            }
            var j = i + 1;
            while (j < message.len and message[j] != '$' and j - i <= 128) j += 1;
            if (j < message.len and j > i + 1) {
                const name = message[i + 1 .. j];
                var replaced = false;
                if (placeholders) |ph| {
                    if (ph.type == json_object and ph.keys != null and ph.items != null) {
                        var k: usize = 0;
                        while (k < ph.len) : (k += 1) {
                            const key = abi.sliceZ(ph.keys.?[k]);
                            if (ciEq(key, name)) {
                                const content = if_json_get_str(ph.items.?[k], "content", "");
                                const content_s = abi.sliceZ(content);
                                const rc = substitutePlaceholders(entry, content_s, subs, out, depth + 1);
                                if (rc != abi.OK) return rc;
                                replaced = true;
                                break;
                            }
                        }
                    }
                }
                if (!replaced) {
                    const rc = bufStr(out, message[i .. j + 1]);
                    if (rc != abi.OK) return rc;
                }
                i = j + 1;
                continue;
            }
        }
        const rc = if_buf_append_char(out, message[i]);
        if (rc != abi.OK) return rc;
        i += 1;
    }
    return abi.OK;
}
fn localeIsRtl(locale: []const u8) bool {
    var lang_end: usize = 0;
    while (lang_end < locale.len and locale[lang_end] != '_') lang_end += 1;
    const lang = locale[0..lang_end];
    return ciEq(lang, "ar") or ciEq(lang, "he") or ciEq(lang, "fa") or ciEq(lang, "ur") or ciEq(lang, "ps") or ciEq(lang, "sd") or ciEq(lang, "yi") or ciEq(lang, "dv");
}
fn predefinedMessage(set: *LocaleSet, key: []const u8) ?[]const u8 {
    const rtl = localeIsRtl(abi.sliceZ(set.locale));
    if (eq(key, "@@ui_locale")) return abi.sliceZ(set.locale);
    if (eq(key, "@@bidi_dir")) return if (rtl) "rtl" else "ltr";
    if (eq(key, "@@bidi_reversed_dir")) return if (rtl) "ltr" else "rtl";
    if (eq(key, "@@bidi_start_edge")) return if (rtl) "right" else "left";
    if (eq(key, "@@bidi_end_edge")) return if (rtl) "left" else "right";
    return null;
}
fn localeEntryMessage(entry: *const abi.Json) []const u8 {
    if (entry.type == json_str) return abi.sliceZ(entry.string);
    return abi.sliceZ(if_json_get_str(entry, "message", ""));
}
export fn if_ext_locales_get_message(set_in: ?*LocaleSet, name: ?[*:0]const u8, substitutions_json: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const set = set_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const key = name orelse return abi.ERR_INVALID;
    if (abi.sliceZ(key).len == 0 or abi.sliceZ(key).len > 1024) return abi.ERR_INVALID;
    if (predefinedMessage(set, abi.sliceZ(key))) |pre| return bufStr(o, pre);
    var entry = if_json_get(set.root, key);
    if (entry == null or localeEntryMessage(entry.?).len == 0) {
        if (if_json_get(set.fallback_root, key)) |fb| entry = fb;
    }
    const found = entry orelse return abi.ERR_NOT_FOUND;
    const message = localeEntryMessage(found);
    if (message.len == 0) return abi.ERR_NOT_FOUND;
    var subs_storage: [16][]const u8 = undefined;
    var sub_count: usize = 0;
    var sub_arena: ?*abi.Arena = null;
    defer if_arena_destroy(sub_arena);
    if (substitutions_json) |sj| {
        const text = abi.sliceZ(sj);
        if (text.len > 0) {
            if (text.len > 1024 * 1024) return abi.ERR_INVALID;
            sub_arena = if_arena_new(0) orelse return abi.ERR_OOM;
            var parsed: ?*abi.Json = null;
            var err_buf: [128]u8 = undefined;
            if (if_json_parse(sub_arena, text.ptr, text.len, &parsed, &err_buf, err_buf.len) != abi.OK or parsed == null) return abi.ERR_PARSE;
            {
                if (parsed) |pp| {
                    if (pp.type == json_array and pp.items != null) {
                        if (pp.len > 16) return abi.ERR_INVALID;
                        var k: usize = 0;
                        while (k < pp.len and sub_count < 16) : (k += 1) {
                            const item = pp.items.?[k];
                            if (item.type == json_str) {
                                subs_storage[sub_count] = abi.sliceZ(item.string);
                            } else if (item.type == json_bool) {
                                subs_storage[sub_count] = if (item.boolean) "true" else "false";
                            } else if (item.type == json_number) {
                                var num_buf: [40]u8 = undefined;
                                const written = c.snprintf(&num_buf, num_buf.len, "%g", item.number);
                                if (written > 0 and written < @as(c_int, @intCast(num_buf.len))) {
                                    const dup = if_arena_strndup(sub_arena, &num_buf, @intCast(written)) orelse return abi.ERR_OOM;
                                    subs_storage[sub_count] = abi.sliceZ(dup);
                                } else {
                                    return abi.ERR_INVALID;
                                }
                            } else {
                                return abi.ERR_INVALID;
                            }
                            sub_count += 1;
                        }
                    } else if (pp.type == json_str) {
                        subs_storage[0] = abi.sliceZ(pp.string);
                        sub_count = 1;
                    } else return abi.ERR_INVALID;
                }
            }
        }
    }
    return substitutePlaceholders(found, message, subs_storage[0..sub_count], o, 0);
}
export fn if_ext_locales_resolve_manifest(set_in: ?*LocaleSet, manifest_text: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    const set = set_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (len > 16 * 1024 * 1024) return abi.ERR_INVALID;
    if (len == 0) return abi.OK;
    const text = (manifest_text orelse return abi.ERR_INVALID)[0..len];
    const out_start_len = o.len;
    var pos: usize = 0;
    while (pos < text.len) {
        if (o.len - out_start_len > 32 * 1024 * 1024) return abi.ERR_INVALID;
        if (indexOf(text[pos..], "__MSG_")) |rel| {
            const start = pos + rel;
            var rc = bufStr(o, text[pos..start]);
            if (rc != abi.OK) return rc;
            const name_start = start + 6;
            if (indexOf(text[name_start..], "__")) |end_rel| {
                const name = text[name_start .. name_start + end_rel];
                if (name.len >= 128) {
                    rc = bufStr(o, text[start .. name_start + end_rel + 2]);
                    if (rc != abi.OK) return rc;
                    pos = name_start + end_rel + 2;
                    continue;
                }
                var name_z_buf: [128]u8 = undefined;
                _ = c.memcpy(&name_z_buf, name.ptr, name.len);
                name_z_buf[name.len] = 0;
                var msg: abi.Buf = undefined;
                if_buf_init(&msg);
                defer if_buf_free(&msg);
                var name_ok = name.len > 0;
                for (name) |ch| {
                    const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '_' or ch == '@';
                    if (!ok) name_ok = false;
                }
                if (name_ok and if_ext_locales_get_message(set, @ptrCast(&name_z_buf), null, &msg) == abi.OK) {
                    const msg_text: []const u8 = if (msg.data) |d| d[0..msg.len] else "";
                    for (msg_text) |ch| {
                        if (ch == '"' or ch == '\\') {
                            rc = if_buf_append_char(o, '\\');
                            if (rc == abi.OK) rc = if_buf_append_char(o, ch);
                        } else if (ch == '\n') {
                            rc = bufStr(o, "\\n");
                        } else if (ch == '\r') {
                            rc = bufStr(o, "\\r");
                        } else if (ch == '\t') {
                            rc = bufStr(o, "\\t");
                        } else if (ch < 0x20) {
                            rc = if_buf_append_char(o, ' ');
                        } else {
                            rc = if_buf_append_char(o, ch);
                        }
                        if (rc != abi.OK) break;
                    }
                } else {
                    rc = bufStr(o, text[start .. name_start + end_rel + 2]);
                }
                if (rc != abi.OK) return rc;
                pos = name_start + end_rel + 2;
                continue;
            } else {
                return bufStr(o, text[start..]);
            }
        } else {
            return bufStr(o, text[pos..]);
        }
    }
    return abi.OK;
}
fn emitLocaleEntry(out: *abi.Buf, first: *bool, key: []const u8, message: []const u8) c_int {
    var rc: c_int = abi.OK;
    if (!first.*) rc = if_buf_append_char(out, ',');
    first.* = false;
    if (rc == abi.OK) rc = escJson(out, key);
    if (rc == abi.OK) rc = if_buf_append_str(out, ":{\"message\":");
    if (rc == abi.OK) rc = escJson(out, message);
    if (rc == abi.OK) rc = if_buf_append_char(out, '}');
    return rc;
}
fn localeKeyHash(key: []const u8) usize {
    var h: usize = 1469598103934665603;
    for (key) |ch| {
        h ^= ch;
        h *%= 1099511628211;
    }
    return h;
}
fn emitLocaleRoot(out: *abi.Buf, first: *bool, root: ?*abi.Json, skip_root: ?*abi.Json) c_int {
    const r = root orelse return abi.OK;
    if (r.type != json_object or r.keys == null or r.items == null) return abi.OK;
    var table: ?[*]?[*:0]const u8 = null;
    var table_cap: usize = 0;
    defer c.free(@ptrCast(table));
    if (skip_root) |sr| {
        if (sr.type == json_object and sr.keys != null and sr.len > 0) {
            if (sr.len > 1000000) return abi.ERR_INVALID;
            table_cap = 16;
            while (table_cap < sr.len * 2) table_cap *= 2;
            const raw = c.calloc(table_cap, @sizeOf(?[*:0]const u8)) orelse return abi.ERR_OOM;
            table = @ptrCast(@alignCast(raw));
            var si: usize = 0;
            while (si < sr.len) : (si += 1) {
                const sk = sr.keys.?[si] orelse continue;
                var slot = localeKeyHash(abi.sliceZ(sk)) & (table_cap - 1);
                var probes: usize = 0;
                while (table.?[slot] != null) {
                    slot = (slot + 1) & (table_cap - 1);
                    probes += 1;
                    if (probes >= table_cap) return abi.ERR_INVALID;
                }
                table.?[slot] = sk;
            }
        }
    }
    var i: usize = 0;
    while (i < r.len) : (i += 1) {
        const key_z = r.keys.?[i] orelse continue;
        const key = abi.sliceZ(key_z);
        if (table) |t| {
            var slot = localeKeyHash(key) & (table_cap - 1);
            var skipped = false;
            var probes: usize = 0;
            while (t[slot]) |sk| {
                if (eq(abi.sliceZ(sk), key)) {
                    skipped = true;
                    break;
                }
                slot = (slot + 1) & (table_cap - 1);
                probes += 1;
                if (probes >= table_cap) return abi.ERR_INVALID;
            }
            if (skipped) continue;
        } else if (skip_root != null and if_json_get(skip_root, key_z) != null) continue;
        const rc = emitLocaleEntry(out, first, key, localeEntryMessage(r.items.?[i]));
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
export fn if_ext_locales_all_json(set_in: ?*LocaleSet, out_json: ?*abi.Buf) callconv(.c) c_int {
    const set = set_in orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var rc = if_buf_append_char(out, '{');
    if (rc != abi.OK) return rc;
    var first = true;
    rc = emitLocaleRoot(out, &first, set.root, null);
    if (rc == abi.OK) rc = emitLocaleRoot(out, &first, set.fallback_root, set.root);
    const predefined = [_][]const u8{ "@@ui_locale", "@@bidi_dir", "@@bidi_reversed_dir", "@@bidi_start_edge", "@@bidi_end_edge" };
    for (predefined) |key| {
        if (rc != abi.OK) break;
        var key_buf: [32]u8 = undefined;
        _ = c.memcpy(&key_buf, key.ptr, key.len);
        key_buf[key.len] = 0;
        if (if_json_get(set.root, @ptrCast(&key_buf)) != null) continue;
        if (predefinedMessage(set, key)) |msg| rc = emitLocaleEntry(out, &first, key, msg);
    }
    if (rc != abi.OK) return rc;
    return if_buf_append_char(out, '}');
}

const TabFrame = struct {
    tab_id: c_int,
    width: c_int,
    height: c_int,
    rgba: [*]u8,
    url: [*:0]u8,
    seq: u64,
};
const CaptureProvider = *const fn (tab_id: c_int, ctx: ?*anyopaque) callconv(.c) c_int;
var capture_provider: ?CaptureProvider = null;
var capture_provider_ctx: ?*anyopaque = null;
var capture_provider_depth: usize = 0;
var capture_active_tab: c_int = -1;
var capture_seq: u64 = 0;
export fn if_ext_capture_set_provider(provider: ?CaptureProvider, ctx: ?*anyopaque) callconv(.c) void {
    capture_provider = provider;
    capture_provider_ctx = ctx;
}
export fn if_ext_capture_set_active_tab(tab_id: c_int) callconv(.c) void {
    capture_active_tab = if (tab_id < -1) -1 else tab_id;
}
export fn if_ext_capture_active_tab() callconv(.c) c_int {
    return capture_active_tab;
}
fn captureResolveTab(tab_id: c_int) c_int {
    if (tab_id < -1) return -1;
    return if (tab_id < 0) capture_active_tab else tab_id;
}
var frames: ?[*]TabFrame = null;
var frame_len: usize = 0;
var frame_cap: usize = 0;
fn frameFind(tab_id: c_int) ?usize {
    var i: usize = 0;
    while (i < frame_len) : (i += 1) if (frames.?[i].tab_id == tab_id) return i;
    return null;
}
fn captureTotalBytes() usize {
    var total: usize = 0;
    var i: usize = 0;
    while (i < frame_len) : (i += 1) {
        total += @as(usize, @intCast(frames.?[i].width)) * @as(usize, @intCast(frames.?[i].height)) * 4;
    }
    return total;
}
fn captureEvictOldest(except_tab: c_int) bool {
    var best: ?usize = null;
    var i: usize = 0;
    while (i < frame_len) : (i += 1) {
        if (frames.?[i].tab_id == except_tab) continue;
        if (best == null or frames.?[i].seq < frames.?[best.?].seq) best = i;
    }
    const idx = best orelse return false;
    c.free(frames.?[idx].rgba);
    c.free(frames.?[idx].url);
    var j = idx;
    while (j + 1 < frame_len) : (j += 1) frames.?[j] = frames.?[j + 1];
    frame_len -= 1;
    return true;
}
export fn if_ext_capture_register_frame(tab_id: c_int, url: ?[*:0]const u8, rgba: ?[*]const u8, width: c_int, height: c_int) callconv(.c) c_int {
    if (tab_id < 0) return abi.ERR_INVALID;
    if (width <= 0 or height <= 0 or width > 20000 or height > 20000) return abi.ERR_INVALID;
    if (abi.sliceZ(url).len > 8192) return abi.ERR_INVALID;
    const src = rgba orelse return abi.ERR_INVALID;
    const total = @as(usize, @intCast(width)) * @as(usize, @intCast(height)) * 4;
    if (total > 256 * 1024 * 1024) return abi.ERR_INVALID;
    const copy = abi.allocBytes(total) orelse return abi.ERR_OOM;
    _ = c.memcpy(copy, src, total);
    const url_copy_pre = abi.dupeZ(url orelse "") orelse {
        c.free(copy);
        return abi.ERR_OOM;
    };
    while (frame_len >= 64 and frameFind(tab_id) == null) {
        if (!captureEvictOldest(tab_id)) {
            c.free(copy);
            c.free(url_copy_pre);
            return abi.ERR_INVALID;
        }
    }
    while (true) {
        var current = captureTotalBytes();
        if (frameFind(tab_id)) |idx| {
            current -= @as(usize, @intCast(frames.?[idx].width)) * @as(usize, @intCast(frames.?[idx].height)) * 4;
        }
        if (total <= 512 * 1024 * 1024 and current <= 512 * 1024 * 1024 - total) break;
        if (!captureEvictOldest(tab_id)) {
            c.free(copy);
            c.free(url_copy_pre);
            return abi.ERR_INVALID;
        }
    }
    if (capture_seq == 18446744073709551615) {
        var ri: usize = 0;
        while (ri < frame_len) : (ri += 1) frames.?[ri].seq = ri + 1;
        capture_seq = frame_len;
    }
    capture_seq += 1;
    if (frameFind(tab_id)) |idx| {
        const url_copy = url_copy_pre;
        c.free(frames.?[idx].rgba);
        c.free(frames.?[idx].url);
        frames.?[idx].seq = capture_seq;
        frames.?[idx].width = width;
        frames.?[idx].height = height;
        frames.?[idx].rgba = copy;
        frames.?[idx].url = url_copy;
        return abi.OK;
    }
    if (frame_len == frame_cap) {
        const ncap: usize = if (frame_cap == 0) 8 else frame_cap * 2;
        const mem = c.realloc(frames, ncap * @sizeOf(TabFrame)) orelse {
            c.free(copy);
            c.free(url_copy_pre);
            return abi.ERR_OOM;
        };
        frames = @ptrCast(@alignCast(mem));
        frame_cap = ncap;
    }
    const url_copy = url_copy_pre;
    frames.?[frame_len] = .{
        .tab_id = tab_id,
        .width = width,
        .height = height,
        .rgba = copy,
        .url = url_copy,
        .seq = capture_seq,
    };
    frame_len += 1;
    return abi.OK;
}
export fn if_ext_capture_unregister_frame(tab_id: c_int) callconv(.c) c_int {
    const idx = frameFind(tab_id) orelse return abi.ERR_NOT_FOUND;
    c.free(frames.?[idx].rgba);
    c.free(frames.?[idx].url);
    var i = idx;
    while (i + 1 < frame_len) : (i += 1) frames.?[i] = frames.?[i + 1];
    frame_len -= 1;
    return abi.OK;
}
const b64tab = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
fn base64Encode(out: *abi.Buf, s: []const u8) c_int {
    var i: usize = 0;
    while (i < s.len) {
        const rem = s.len - i;
        const v: u32 = (@as(u32, s[i]) << 16) | (@as(u32, if (rem > 1) s[i + 1] else 0) << 8) | (if (rem > 2) s[i + 2] else 0);
        var rc = if_buf_append_char(out, b64tab[(v >> 18) & 63]);
        if (rc == abi.OK) rc = if_buf_append_char(out, b64tab[(v >> 12) & 63]);
        if (rc == abi.OK) rc = if_buf_append_char(out, if (rem > 1) b64tab[(v >> 6) & 63] else '=');
        if (rc == abi.OK) rc = if_buf_append_char(out, if (rem > 2) b64tab[v & 63] else '=');
        if (rc != abi.OK) return rc;
        i += 3;
    }
    return abi.OK;
}
export fn if_ext_capture_visible_tab(tab_id_in: c_int, format: ?[*:0]const u8, quality: c_int, out_data_url: ?*abi.Buf) callconv(.c) c_int {
    const out = out_data_url orelse return abi.ERR_INVALID;
    const fmt = abi.sliceZ(format);
    if (fmt.len > 0 and !ciEq(fmt, "png") and !ciEq(fmt, "jpeg") and !ciEq(fmt, "jpg")) return abi.ERR_UNSUPPORTED;
    if (quality < 0 or quality > 100) return abi.ERR_INVALID;
    const tab_id = captureResolveTab(tab_id_in);
    if (tab_id < 0) return abi.ERR_NOT_FOUND;
    if (capture_provider) |provider| {
        if (capture_provider_depth == 0) {
            capture_provider_depth += 1;
            const prc = provider(tab_id, capture_provider_ctx);
            capture_provider_depth -= 1;
            if (prc != abi.OK and frameFind(tab_id) == null) return prc;
        }
    }
    const idx = frameFind(tab_id) orelse return abi.ERR_NOT_FOUND;
    const frame = &frames.?[idx];
    if (ciEq(fmt, "jpeg") or ciEq(fmt, "jpg")) {
        var jpeg: abi.Buf = undefined;
        if_buf_init(&jpeg);
        defer if_buf_free(&jpeg);
        const jrc = jpegEncode(frame.rgba, frame.width, frame.height, quality, &jpeg);
        if (jrc != abi.OK) return jrc;
        var jr = if_buf_append_str(out, "data:image/jpeg;base64,");
        if (jr != abi.OK) return jr;
        const jpeg_s: []const u8 = if (jpeg.data) |d| d[0..jpeg.len] else "";
        jr = base64Encode(out, jpeg_s);
        return jr;
    }
    var png_data: ?[*]u8 = null;
    var png_len: usize = 0;
    const rc = if_png_encode(frame.rgba, frame.width, frame.height, &png_data, &png_len);
    if (rc != abi.OK) return rc;
    defer c.free(png_data);
    var r = if_buf_append_str(out, "data:image/png;base64,");
    if (r != abi.OK) return r;
    if (png_len > 0) { const png_slice: []const u8 = png_data.?[0..png_len]; r = base64Encode(out, png_slice); }
    return r;
}
export fn if_ext_capture_frame_info(tab_id_in: c_int, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const tab_id = captureResolveTab(tab_id_in);
    const idx = frameFind(tab_id) orelse return abi.ERR_NOT_FOUND;
    const frame = &frames.?[idx];
    var rc = if_buf_appendf(out, "{\"tabId\":%d,\"width\":%d,\"height\":%d,\"seq\":%llu,\"active\":%s,\"url\":", frame.tab_id, frame.width, frame.height, @as(c_ulonglong, frame.seq), @as([*:0]const u8, if (frame.tab_id == capture_active_tab) "true" else "false"));
    if (rc == abi.OK) rc = escJson(out, abi.sliceZ(frame.url));
    if (rc == abi.OK) rc = if_buf_append_char(out, '}');
    return rc;
}

export fn if_ext_capture_visible_tab_options(tab_id: c_int, options_json: ?[*:0]const u8, out_data_url: ?*abi.Buf) callconv(.c) c_int {
    const opts = abi.sliceZ(options_json);
    if (opts.len > 65536) return abi.ERR_INVALID;
    var format: [*:0]const u8 = "png";
    var quality: c_int = 0;
    if (opts.len > 0) {
        const arena = if_arena_new(0) orelse return abi.ERR_OOM;
        defer if_arena_destroy(arena);
        var root: ?*abi.Json = null;
        var err_buf: [128]u8 = undefined;
        if (if_json_parse(arena, opts.ptr, opts.len, &root, &err_buf, err_buf.len) != abi.OK) return abi.ERR_PARSE;
        const obj = root orelse return abi.ERR_PARSE;
        if (obj.type != json_object) return abi.ERR_PARSE;
        if (if_json_get(obj, "format")) |fv| {
            if (fv.type != json_str) return abi.ERR_INVALID;
            const f = abi.sliceZ(fv.string);
            if (ciEq(f, "jpeg") or ciEq(f, "jpg")) {
                format = "jpeg";
            } else if (ciEq(f, "png")) {
                format = "png";
            } else return abi.ERR_UNSUPPORTED;
        }
        if (if_json_get(obj, "quality")) |qv| {
            if (qv.type != json_number) return abi.ERR_INVALID;
            if (qv.number != qv.number or qv.number < 0 or qv.number > 100) return abi.ERR_INVALID;
            quality = @intFromFloat(round(qv.number));
        }
    }
    return if_ext_capture_visible_tab(tab_id, format, quality, out_data_url);
}
fn readU16le(data: []const u8, at: usize) usize {
    if (at + 1 >= data.len) return 0;
    return @as(usize, data[at]) | (@as(usize, data[at + 1]) << 8);
}
fn readU32le(data: []const u8, at: usize) usize {
    if (at + 3 >= data.len) return 0;
    return @as(usize, data[at]) | (@as(usize, data[at + 1]) << 8) | (@as(usize, data[at + 2]) << 16) | (@as(usize, data[at + 3]) << 24);
}
fn readU64le(data: []const u8, at: usize) u64 {
    if (at + 7 >= data.len) return 0;
    var v: u64 = 0;
    var i: usize = 0;
    while (i < 8) : (i += 1) v |= @as(u64, data[at + i]) << @intCast(i * 8);
    return v;
}
fn crc32(data: []const u8) u32 {
    var crc: u32 = 0xFFFFFFFF;
    for (data) |byte| {
        crc ^= byte;
        var k: usize = 0;
        while (k < 8) : (k += 1) {
            crc = if (crc & 1 != 0) (crc >> 1) ^ 0xEDB88320 else crc >> 1;
        }
    }
    return crc ^ 0xFFFFFFFF;
}
const ZipDir = struct { offset: usize, count: usize, end: usize };
fn zipLocate(data: []const u8) ?ZipDir {
    if (data.len < 22) return null;
    var i = data.len - 22;
    const min_i = if (data.len > 22 + 65535) data.len - 22 - 65535 else 0;
    while (true) {
        if (data[i] == 'P' and data[i + 1] == 'K' and data[i + 2] == 5 and data[i + 3] == 6) {
            const comment_len = readU16le(data, i + 20);
            if (i + 22 + comment_len == data.len) {
                var count: u64 = readU16le(data, i + 10);
                var cd_size: u64 = readU32le(data, i + 12);
                var cd_offset: u64 = readU32le(data, i + 16);
                if (count == 0xFFFF or cd_size == 0xFFFFFFFF or cd_offset == 0xFFFFFFFF) {
                    if (i < 20) return null;
                    const loc = i - 20;
                    if (!(data[loc] == 'P' and data[loc + 1] == 'K' and data[loc + 2] == 6 and data[loc + 3] == 7)) return null;
                    const rec64 = readU64le(data, loc + 8);
                    if (rec64 > data.len or rec64 + 56 > data.len) return null;
                    const r: usize = @intCast(rec64);
                    if (!(data[r] == 'P' and data[r + 1] == 'K' and data[r + 2] == 6 and data[r + 3] == 6)) return null;
                    count = readU64le(data, r + 32);
                    cd_size = readU64le(data, r + 40);
                    cd_offset = readU64le(data, r + 48);
                }
                if (cd_offset > data.len or cd_size > data.len or cd_offset + cd_size > i + 22) return null;
                if (count > 1000000) return null;
                return .{ .offset = @intCast(cd_offset), .count = @intCast(count), .end = @intCast(cd_offset + cd_size) };
            }
        }
        if (i == min_i) break;
        i -= 1;
    }
    return null;
}
const ZipEntry = struct {
    name: []const u8,
    method: usize,
    flags: usize,
    crc: u32,
    comp_size: u64,
    uncomp_size: u64,
    local_offset: u64,
};
fn zipEntryAt(data: []const u8, dir: ZipDir, pos_in: usize, entry: *ZipEntry, next_pos: *usize) bool {
    const pos = pos_in;
    if (pos + 46 > dir.end or pos + 46 > data.len) return false;
    if (!(data[pos] == 'P' and data[pos + 1] == 'K' and data[pos + 2] == 1 and data[pos + 3] == 2)) return false;
    const name_len = readU16le(data, pos + 28);
    const extra_len = readU16le(data, pos + 30);
    const comment_len = readU16le(data, pos + 32);
    if (pos + 46 + name_len + extra_len + comment_len > dir.end) return false;
    entry.name = data[pos + 46 .. pos + 46 + name_len];
    entry.flags = readU16le(data, pos + 8);
    entry.method = readU16le(data, pos + 10);
    entry.crc = @truncate(readU32le(data, pos + 16));
    entry.comp_size = readU32le(data, pos + 20);
    entry.uncomp_size = readU32le(data, pos + 24);
    entry.local_offset = readU32le(data, pos + 42);
    const extra = data[pos + 46 + name_len .. pos + 46 + name_len + extra_len];
    var ep: usize = 0;
    while (ep + 4 <= extra.len) {
        const tag = readU16le(extra, ep);
        const size = readU16le(extra, ep + 2);
        if (ep + 4 + size > extra.len) break;
        if (tag == 0x0001) {
            var vp = ep + 4;
            const vend = ep + 4 + size;
            if (entry.uncomp_size == 0xFFFFFFFF and vp + 8 <= vend) {
                entry.uncomp_size = readU64le(extra, vp);
                vp += 8;
            }
            if (entry.comp_size == 0xFFFFFFFF and vp + 8 <= vend) {
                entry.comp_size = readU64le(extra, vp);
                vp += 8;
            }
            if (entry.local_offset == 0xFFFFFFFF and vp + 8 <= vend) {
                entry.local_offset = readU64le(extra, vp);
                vp += 8;
            }
        }
        ep += 4 + size;
    }
    next_pos.* = pos + 46 + name_len + extra_len + comment_len;
    return true;
}
fn zipExtract(data: []const u8, entry: ZipEntry, out: *abi.Buf) c_int {
    if (entry.flags & 1 != 0) return abi.ERR_UNSUPPORTED;
    if (entry.uncomp_size > 256 * 1024 * 1024) return abi.ERR_PARSE;
    if (entry.comp_size > 272 * 1024 * 1024) return abi.ERR_PARSE;
    if (entry.method == 0 and entry.comp_size != entry.uncomp_size) return abi.ERR_PARSE;
    if (entry.local_offset > data.len) return abi.ERR_PARSE;
    const lo: usize = @intCast(entry.local_offset);
    if (lo + 30 > data.len) return abi.ERR_PARSE;
    if (!(data[lo] == 'P' and data[lo + 1] == 'K' and data[lo + 2] == 3 and data[lo + 3] == 4)) return abi.ERR_PARSE;
    const lname_len = readU16le(data, lo + 26);
    const lextra_len = readU16le(data, lo + 28);
    if (lo + 30 + lname_len + lextra_len > data.len) return abi.ERR_PARSE;
    if (!eq(data[lo + 30 .. lo + 30 + lname_len], entry.name)) return abi.ERR_PARSE;
    const data_start = lo + 30 + lname_len + lextra_len;
    if (entry.comp_size > data.len or data_start + @as(usize, @intCast(entry.comp_size)) > data.len) return abi.ERR_PARSE;
    const comp = data[data_start .. data_start + @as(usize, @intCast(entry.comp_size))];
    var plain: abi.Buf = undefined;
    if_buf_init(&plain);
    defer if_buf_free(&plain);
    if (entry.method == 0) {
        const rc = bufStr(&plain, comp);
        if (rc != abi.OK) return rc;
    } else if (entry.method == 8) {
        var out_data: ?[*]u8 = null;
        var out_len: usize = 0;
        const rc = if_deflate_decompress(comp.ptr, comp.len, &out_data, &out_len);
        if (rc != abi.OK) return rc;
        defer c.free(out_data);
        if (out_len > entry.uncomp_size) return abi.ERR_PARSE;
        if (out_len > 0) {
            const arc = if_buf_append(&plain, out_data, out_len);
            if (arc != abi.OK) return arc;
        }
    } else return abi.ERR_UNSUPPORTED;
    if (plain.len != entry.uncomp_size) return abi.ERR_PARSE;
    const plain_s: []const u8 = if (plain.data) |d| d[0..plain.len] else "";
    if (crc32(plain_s) != entry.crc) return abi.ERR_PARSE;
    return bufStr(out, plain_s);
}
fn zipFindEntryCi(data: []const u8, want_name: []const u8, ci: bool, out: *abi.Buf) c_int {
    const dir = zipLocate(data) orelse return abi.ERR_PARSE;
    var pos = dir.offset;
    var idx: usize = 0;
    while (idx < dir.count) : (idx += 1) {
        var entry: ZipEntry = undefined;
        var next: usize = pos;
        if (!zipEntryAt(data, dir, pos, &entry, &next)) return abi.ERR_PARSE;
        pos = next;
        const hit = if (ci) ciEq(entry.name, want_name) else eq(entry.name, want_name);
        if (hit) return zipExtract(data, entry, out);
    }
    return abi.ERR_NOT_FOUND;
}
fn zipFindEntry(data: []const u8, want_name: []const u8, out: *abi.Buf) c_int {
    return zipFindEntryCi(data, want_name, false, out);
}
fn zipFindSigner(data: []const u8, out: *abi.Buf) c_int {
    const exact = zipFindEntryCi(data, "META-INF/mozilla.rsa", true, out);
    if (exact == abi.OK) return exact;
    const dir = zipLocate(data) orelse return abi.ERR_PARSE;
    var pos = dir.offset;
    var idx: usize = 0;
    while (idx < dir.count) : (idx += 1) {
        var entry: ZipEntry = undefined;
        var next: usize = pos;
        if (!zipEntryAt(data, dir, pos, &entry, &next)) return abi.ERR_PARSE;
        pos = next;
        if (entry.name.len <= 9 or !ciEq(entry.name[0..9], "META-INF/")) continue;
        const base = entry.name[9..];
        if (indexOf(base, "/") != null) continue;
        if (endsCi(base, ".rsa") or endsCi(base, ".dsa") or endsCi(base, ".ec")) {
            return zipExtract(data, entry, out);
        }
    }
    return abi.ERR_NOT_FOUND;
}
fn endsCi(s: []const u8, suffix: []const u8) bool {
    if (s.len < suffix.len) return false;
    return ciEq(s[s.len - suffix.len ..], suffix);
}
const Der = struct { tag: u8, content_off: usize, content_len: usize, total_len: usize };
fn derRead(data: []const u8, pos: usize) ?Der {
    if (pos + 2 > data.len) return null;
    const tag = data[pos];
    var len_byte = data[pos + 1];
    var header_len: usize = 2;
    var content_len: usize = 0;
    if (len_byte & 0x80 == 0) {
        content_len = len_byte;
    } else {
        const n = len_byte & 0x7F;
        if (n == 0 or n > 4 or pos + 2 + n > data.len) return null;
        var i: usize = 0;
        while (i < n) : (i += 1) content_len = (content_len << 8) | data[pos + 2 + i];
        header_len = 2 + n;
        len_byte = len_byte;
    }
    if (pos + header_len + content_len > data.len) return null;
    return .{ .tag = tag, .content_off = pos + header_len, .content_len = content_len, .total_len = header_len + content_len };
}
fn pkcs7Certs(pkcs7: []const u8, out_der: *abi.Buf, out_count: *usize) bool {
    const outer = derRead(pkcs7, 0) orelse return false;
    if (outer.tag != 0x30) return false;
    var pos = outer.content_off;
    const first = derRead(pkcs7, pos) orelse return false;
    pos += first.total_len;
    const explicit = derRead(pkcs7, pos) orelse return false;
    if (explicit.tag != 0xA0) return false;
    const signed_data = derRead(pkcs7, explicit.content_off) orelse return false;
    if (signed_data.tag != 0x30) return false;
    var p = signed_data.content_off;
    const sd_end = signed_data.content_off + signed_data.content_len;
    var field: usize = 0;
    while (p < sd_end) {
        const child = derRead(pkcs7, p) orelse return false;
        if (child.tag == 0xA0 and field >= 2) {
            var cp = child.content_off;
            const cend = child.content_off + child.content_len;
            while (cp < cend) {
                const cert = derRead(pkcs7, cp) orelse break;
                if (cert.tag == 0x30) {
                    if (if_buf_append(out_der, pkcs7.ptr + cp, cert.total_len) != abi.OK) return false;
                    out_count.* += 1;
                }
                cp += cert.total_len;
            }
            return out_count.* > 0;
        }
        field += 1;
        p += child.total_len;
    }
    return false;
}
fn base64DecodeInto(text: []const u8, out: *abi.Buf) bool {
    if (text.len > 64 * 1024 * 1024) return false;
    var acc: u32 = 0;
    var nbits: u32 = 0;
    var seen_padding = false;
    for (text) |ch| {
        if (ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n') continue;
        if (ch == '=') {
            seen_padding = true;
            continue;
        }
        if (seen_padding) return false;
        var v: ?u8 = null;
        if (ch >= 'A' and ch <= 'Z') v = ch - 'A';
        if (ch >= 'a' and ch <= 'z') v = ch - 'a' + 26;
        if (ch >= '0' and ch <= '9') v = ch - '0' + 52;
        if (ch == '+' or ch == '-') v = 62;
        if (ch == '/' or ch == '_') v = 63;
        const val = v orelse return false;
        acc = (acc << 6) | val;
        nbits += 6;
        if (nbits >= 8) {
            nbits -= 8;
            if (if_buf_append_char(out, @truncate(acc >> @intCast(nbits))) != abi.OK) return false;
        }
    }
    return true;
}
export fn if_ext_package_certs_der(path: ?[*:0]const u8, out_der: ?*abi.Buf, out_count: ?*usize) callconv(.c) c_int {
    const out = out_der orelse return abi.ERR_INVALID;
    const p = path orelse return abi.ERR_INVALID;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    var rc = readFile(p, &data, 256 * 1024 * 1024);
    if (rc != abi.OK) return rc;
    const bytes: []const u8 = if (data.data) |d| d[0..data.len] else "";
    var count: usize = 0;
    if (bytes.len >= 4 and eq(bytes[0..4], "Cr24")) {
        if (out_count) |oc| oc.* = 0;
        return abi.ERR_UNSUPPORTED;
    }
    if (bytes.len >= 4 and bytes[0] == 'P' and bytes[1] == 'K') {
        var pkcs7: abi.Buf = undefined;
        if_buf_init(&pkcs7);
        defer if_buf_free(&pkcs7);
        rc = zipFindSigner(bytes, &pkcs7);
        if (rc != abi.OK) {
            if (out_count) |oc| oc.* = 0;
            return rc;
        }
        const pkcs7_s: []const u8 = if (pkcs7.data) |d| d[0..pkcs7.len] else "";
        if (!pkcs7Certs(pkcs7_s, out, &count)) return abi.ERR_PARSE;
        if (out_count) |oc| oc.* = count;
        return abi.OK;
    }
    if (bytes.len >= 4 and eq(bytes[0..4], "xar!")) {
        if (bytes.len < 28) return abi.ERR_PARSE;
        const header_size: usize = (@as(usize, bytes[4]) << 8) | bytes[5];
        const toc_compressed = readU64be(bytes, 8);
        if (header_size + toc_compressed > bytes.len) return abi.ERR_PARSE;
        const toc_comp = bytes[header_size .. header_size + toc_compressed];
        var toc_data: ?[*]u8 = null;
        var toc_len: usize = 0;
        rc = if_zlib_decompress(toc_comp.ptr, toc_comp.len, &toc_data, &toc_len);
        if (rc != abi.OK) return rc;
        defer c.free(toc_data);
        const toc: []const u8 = toc_data.?[0..toc_len];
        var search: usize = 0;
        while (indexOf(toc[search..], "<x509certificate>")) |rel| {
            const start = search + rel + 17;
            const end_rel = indexOf(toc[start..], "</x509certificate>") orelse break;
            const b64 = trim(toc[start .. start + end_rel]);
            if (base64DecodeInto(b64, out)) count += 1;
            search = start + end_rel + 18;
        }
        if (out_count) |oc| oc.* = count;
        return if (count > 0) abi.OK else abi.ERR_NOT_FOUND;
    }
    return abi.ERR_UNSUPPORTED;
}
fn readU32be(data: []const u8, at: usize) usize {
    if (at + 3 >= data.len) return 0;
    return (@as(usize, data[at]) << 24) | (@as(usize, data[at + 1]) << 16) | (@as(usize, data[at + 2]) << 8) | data[at + 3];
}
fn readU64be(data: []const u8, at: usize) usize {
    if (at + 7 >= data.len) return 0;
    var v: usize = 0;
    var i: usize = 0;
    while (i < 8) : (i += 1) v = (v << 8) | data[at + i];
    return v;
}
fn certIssuerSubject(cert: []const u8, issuer: *[]const u8, subject: *[]const u8) bool {
    const outer = derRead(cert, 0) orelse return false;
    if (outer.tag != 0x30) return false;
    const tbs = derRead(cert, outer.content_off) orelse return false;
    if (tbs.tag != 0x30) return false;
    var pos = tbs.content_off;
    const end = tbs.content_off + tbs.content_len;
    var field: usize = 0;
    var issuer_at: usize = 0;
    var subject_at: usize = 0;
    while (pos < end) {
        const child = derRead(cert, pos) orelse return false;
        if (field == 0 and child.tag == 0xA0) {
            pos += child.total_len;
            continue;
        }
        if (field == 2) issuer_at = pos;
        if (field == 4) subject_at = pos;
        field += 1;
        pos += child.total_len;
        if (field > 5) break;
    }
    if (issuer_at == 0 or subject_at == 0) return false;
    const iss = derRead(cert, issuer_at) orelse return false;
    const sub = derRead(cert, subject_at) orelse return false;
    issuer.* = cert[issuer_at .. issuer_at + iss.total_len];
    subject.* = cert[subject_at .. subject_at + sub.total_len];
    return true;
}
export fn if_ext_package_verify_trust_anchor(path: ?[*:0]const u8, anchors_pem: ?[*]const u8, anchors_len: usize, now_unix: i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    var certs: abi.Buf = undefined;
    if_buf_init(&certs);
    defer if_buf_free(&certs);
    var count: usize = 0;
    const rc = if_ext_package_certs_der(path, &certs, &count);
    if (rc != abi.OK) {
        if (rc == abi.ERR_UNSUPPORTED) abi.setErr(err, errcap, "package format carries no certificate chain; trust is by publisher key");
        return rc;
    }
    if (count == 0 or certs.len == 0) {
        abi.setErr(err, errcap, "no certificates in package");
        return abi.ERR_NOT_FOUND;
    }
    const anchors = anchors_pem orelse return abi.ERR_INVALID;
    if (anchors_len == 0) return abi.ERR_INVALID;
    const cert_bytes: []const u8 = certs.data.?[0..certs.len];
    var offsets: [32]usize = undefined;
    var lens: [32]usize = undefined;
    var ncert: usize = 0;
    var pos: usize = 0;
    while (pos < cert_bytes.len and ncert < 32) {
        const cert = derRead(cert_bytes, pos) orelse return abi.ERR_PARSE;
        offsets[ncert] = pos;
        lens[ncert] = cert.total_len;
        ncert += 1;
        pos += cert.total_len;
    }
    var order: [32]usize = undefined;
    var used: [32]bool = undefined;
    _ = c.memset(&used, 0, @sizeOf(@TypeOf(used)));
    var norder: usize = 0;
    var leaf: usize = 0;
    var li: usize = 0;
    while (li < ncert) : (li += 1) {
        var iss: []const u8 = "";
        var sub: []const u8 = "";
        if (!certIssuerSubject(cert_bytes[offsets[li] .. offsets[li] + lens[li]], &iss, &sub)) continue;
        var is_issuer_of_other = false;
        var lj: usize = 0;
        while (lj < ncert) : (lj += 1) {
            if (lj == li) continue;
            var oiss: []const u8 = "";
            var osub: []const u8 = "";
            if (certIssuerSubject(cert_bytes[offsets[lj] .. offsets[lj] + lens[lj]], &oiss, &osub) and eq(oiss, sub)) is_issuer_of_other = true;
        }
        if (!is_issuer_of_other) {
            leaf = li;
            break;
        }
    }
    var current = leaf;
    while (norder < ncert) {
        order[norder] = current;
        norder += 1;
        used[current] = true;
        var iss: []const u8 = "";
        var sub: []const u8 = "";
        if (!certIssuerSubject(cert_bytes[offsets[current] .. offsets[current] + lens[current]], &iss, &sub)) break;
        if (eq(iss, sub)) break;
        var found: ?usize = null;
        var lj: usize = 0;
        while (lj < ncert) : (lj += 1) {
            if (used[lj]) continue;
            var oiss: []const u8 = "";
            var osub: []const u8 = "";
            if (certIssuerSubject(cert_bytes[offsets[lj] .. offsets[lj] + lens[lj]], &oiss, &osub) and eq(osub, iss)) {
                found = lj;
                break;
            }
        }
        current = found orelse break;
    }
    var ri: usize = 0;
    while (ri < ncert) : (ri += 1) {
        if (!used[ri]) {
            order[norder] = ri;
            norder += 1;
        }
    }
    var pem: abi.Buf = undefined;
    if_buf_init(&pem);
    defer if_buf_free(&pem);
    var oi: usize = 0;
    while (oi < norder) : (oi += 1) {
        const off = offsets[order[oi]];
        var r = if_buf_append_str(&pem, "-----BEGIN CERTIFICATE-----\n");
        if (r != abi.OK) return r;
        r = base64Encode(&pem, cert_bytes[off .. off + lens[order[oi]]]);
        if (r != abi.OK) return r;
        r = if_buf_append_str(&pem, "\n-----END CERTIFICATE-----\n");
        if (r != abi.OK) return r;
    }
    return if_x509_verify_pem(pem.data, pem.len, anchors, anchors_len, null, now_unix, err, errcap);
}
const StoreUrl = struct { host: []const u8, path: []const u8 };
fn parseStoreUrl(url_in: []const u8) ?StoreUrl {
    var url = url_in;
    if (indexOf(url, "#")) |h| url = url[0..h];
    if (!startsCi(url, "https://")) return null;
    const rest = url[8..];
    var auth_end: usize = 0;
    while (auth_end < rest.len and rest[auth_end] != '/' and rest[auth_end] != '?') auth_end += 1;
    const authority = rest[0..auth_end];
    if (authority.len == 0 or indexOf(authority, "@") != null) return null;
    var host = authority;
    if (indexOf(authority, ":")) |colon| {
        host = authority[0..colon];
        const port = authority[colon + 1 ..];
        if (!eq(port, "443")) return null;
    }
    for (host) |ch| {
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '.';
        if (!ok) return null;
    }
    var path = if (auth_end < rest.len and rest[auth_end] == '/') rest[auth_end..] else "/";
    if (indexOf(path, "?")) |q| path = path[0..q];
    return .{ .host = host, .path = path };
}
fn validSlug(slug: []const u8) bool {
    if (slug.len == 0 or slug.len > 128) return false;
    if (eq(slug, ".") or eq(slug, "..")) return false;
    for (slug) |ch| {
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_' or ch == '.';
        if (!ok) return false;
    }
    return indexOf(slug, "..") == null;
}
fn slugAfter(path: []const u8, marker: []const u8) ?[]const u8 {
    const at = indexOf(path, marker) orelse return null;
    const start = at + marker.len;
    var end = start;
    while (end < path.len and path[end] != '/') end += 1;
    const slug = path[start..end];
    return if (validSlug(slug)) slug else null;
}
export fn if_ext_store_download_url(store_url: ?[*:0]const u8, out_url: ?*abi.Buf) callconv(.c) c_int {
    const out = out_url orelse return abi.ERR_INVALID;
    const url = abi.sliceZ(store_url);
    if (url.len == 0 or url.len > 16384) return abi.ERR_PARSE;
    const parsed = parseStoreUrl(url) orelse return abi.ERR_PARSE;
    const host = parsed.host;
    const path = parsed.path;
    const direct_host = ciEq(host, "clients2.google.com") or ciEq(host, "addons.mozilla.org") or ciEq(host, "addons.opera.com");
    if ((direct_host and (startsCi(path, "/service/update2/crx") or startsCi(path, "/firefox/downloads/") or startsCi(path, "/extensions/download/"))) or endsCi(path, ".crx") or endsCi(path, ".xpi") or endsCi(path, ".safariextz")) {
        return bufStr(out, url);
    }
    if (ciEq(host, "chromewebstore.google.com") or ciEq(host, "chrome.google.com")) {
        if (ciEq(host, "chrome.google.com") and !startsCi(path, "/webstore/detail/")) return abi.ERR_PARSE;
        if (ciEq(host, "chromewebstore.google.com") and indexOf(path, "/detail/") == null) return abi.ERR_PARSE;
        const id = lastPathSegment(path);
        if (id.len < 16 or id.len > 64) return abi.ERR_PARSE;
        for (id) |ch| {
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9');
            if (!ok) return abi.ERR_PARSE;
        }
        var rc = if_buf_append_str(out, "https://clients2.google.com/service/update2/crx?response=redirect&prodversion=120.0&acceptformat=crx2,crx3&x=id%3D");
        if (rc == abi.OK) rc = bufStr(out, id);
        if (rc == abi.OK) rc = if_buf_append_str(out, "%26installsource%3Dondemand%26uc");
        return rc;
    }
    if (ciEq(host, "addons.mozilla.org")) {
        const slug = slugAfter(path, "/addon/") orelse return abi.ERR_PARSE;
        var rc = if_buf_append_str(out, "https://addons.mozilla.org/firefox/downloads/latest/");
        if (rc == abi.OK) rc = bufStr(out, slug);
        if (rc == abi.OK) rc = if_buf_append_str(out, "/addon-");
        if (rc == abi.OK) rc = bufStr(out, slug);
        if (rc == abi.OK) rc = if_buf_append_str(out, "-latest.xpi");
        return rc;
    }
    if (ciEq(host, "addons.opera.com")) {
        const slug = slugAfter(path, "/extensions/details/") orelse return abi.ERR_PARSE;
        var rc = if_buf_append_str(out, "https://addons.opera.com/extensions/download/");
        if (rc == abi.OK) rc = bufStr(out, slug);
        if (rc == abi.OK) rc = if_buf_append_char(out, '/');
        return rc;
    }
    return abi.ERR_UNSUPPORTED;
}
fn lastPathSegment(url: []const u8) []const u8 {
    var end = url.len;
    if (indexOf(url, "?")) |q| end = @min(end, q);
    if (indexOf(url, "#")) |h| end = @min(end, h);
    while (end > 0 and url[end - 1] == '/') end -= 1;
    var start = end;
    while (start > 0 and url[start - 1] != '/') start -= 1;
    return url[start..end];
}
export fn if_ext_store_install(store_url: ?[*:0]const u8, dest_dir: ?[*:0]const u8, require_verified: bool, out_json: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    var download_url: abi.Buf = undefined;
    if_buf_init(&download_url);
    defer if_buf_free(&download_url);
    var rc = if_ext_store_download_url(store_url, &download_url);
    if (rc != abi.OK) {
        abi.setErr(err, errcap, "cannot derive extension download URL from store URL");
        return rc;
    }
    rc = if_buf_append_char(&download_url, 0);
    if (rc != abi.OK) return rc;
    var resp: abi.HttpResponse = undefined;
    _ = c.memset(&resp, 0, @sizeOf(abi.HttpResponse));
    rc = if_http_get(@ptrCast(download_url.data.?), 10, &resp, err, errcap);
    if (rc != abi.OK) return rc;
    defer if_http_response_free(&resp);
    if (resp.status < 200 or resp.status >= 300) {
        abi.setErr(err, errcap, "extension download failed");
        return abi.ERR_NETWORK;
    }
    const dest = abi.sliceZ(dest_dir);
    if (dest.len == 0 or dest.len > 4096) {
        abi.setErr(err, errcap, "extension install destination is invalid");
        return abi.ERR_INVALID;
    }
    if (resp.body.len > 256 * 1024 * 1024) {
        abi.setErr(err, errcap, "downloaded extension package is too large");
        return abi.ERR_INVALID;
    }
    if (dest_dir) |dd| _ = mkdir(dd, 0o755);
    var tmp_path: abi.Buf = undefined;
    if_buf_init(&tmp_path);
    defer if_buf_free(&tmp_path);
    rc = joinPath(&tmp_path, &.{ dest, ".illca-download.pkg" });
    if (rc != abi.OK) return rc;
    _ = c.remove(@ptrCast(tmp_path.data.?));
    const fp = c.fopen(@ptrCast(tmp_path.data.?), "wb") orelse {
        abi.setErr(err, errcap, "cannot write downloaded extension package");
        return abi.ERR_IO;
    };
    if (resp.body.len > 0) {
        if (c.fwrite(resp.body.data, 1, resp.body.len, fp) != resp.body.len) {
            _ = c.fclose(fp);
            _ = c.remove(@ptrCast(tmp_path.data.?));
            return abi.ERR_IO;
        }
    }
    if (c.fclose(fp) != 0) {
        _ = c.remove(@ptrCast(tmp_path.data.?));
        abi.setErr(err, errcap, "cannot write downloaded extension package");
        return abi.ERR_IO;
    }
    rc = if_ext_install_package(@ptrCast(tmp_path.data.?), dest_dir, require_verified, out);
    _ = c.remove(@ptrCast(tmp_path.data.?));
    return rc;
}
fn versionSegment(s: []const u8, pos: *usize) struct { num: u64, suffix: []const u8, present: bool } {
    if (pos.* >= s.len) return .{ .num = 0, .suffix = "", .present = false };
    var num: u64 = 0;
    var any_digit = false;
    while (pos.* < s.len and s[pos.*] >= '0' and s[pos.*] <= '9') : (pos.* += 1) {
        any_digit = true;
        const d: u64 = s[pos.*] - '0';
        num = if (num > (18446744073709551615 - d) / 10) 18446744073709551615 else num * 10 + d;
    }
    const suffix_start = pos.*;
    while (pos.* < s.len and s[pos.*] != '.') pos.* += 1;
    const suffix = s[suffix_start..pos.*];
    if (pos.* < s.len and s[pos.*] == '.') pos.* += 1;
    return .{ .num = num, .suffix = suffix, .present = any_digit or suffix.len > 0 };
}
fn compareVersion(a: []const u8, b: []const u8) c_int {
    var ai: usize = 0;
    var bi: usize = 0;
    while (ai < a.len or bi < b.len) {
        const sa = versionSegment(a, &ai);
        const sb = versionSegment(b, &bi);
        if (!sa.present and !sb.present) break;
        if (sa.num < sb.num) return -1;
        if (sa.num > sb.num) return 1;
        if (sa.suffix.len == 0 and sb.suffix.len > 0) return 1;
        if (sa.suffix.len > 0 and sb.suffix.len == 0) return -1;
        if (sa.suffix.len > 0 and sb.suffix.len > 0) {
            const n = @min(sa.suffix.len, sb.suffix.len);
            var k: usize = 0;
            while (k < n) : (k += 1) {
                const ca = lower(sa.suffix[k]);
                const cb = lower(sb.suffix[k]);
                if (ca < cb) return -1;
                if (ca > cb) return 1;
            }
            if (sa.suffix.len < sb.suffix.len) return -1;
            if (sa.suffix.len > sb.suffix.len) return 1;
        }
    }
    return 0;
}
export fn if_ext_version_compare(a: ?[*:0]const u8, b: ?[*:0]const u8) callconv(.c) c_int {
    const av = abi.sliceZ(a);
    const bv = abi.sliceZ(b);
    if (av.len > 256 or bv.len > 256) return if (av.len > bv.len) 1 else if (av.len < bv.len) -1 else compareVersion(av[0..256], bv[0..256]);
    return compareVersion(av, bv);
}
const UpdateCandidate = struct { version: []const u8, codebase: []const u8 };
fn scanUpdateJson(node: ?*const abi.Json, best: *UpdateCandidate, depth: usize) void {
    if (depth > 8) return;
    const n = node orelse return;
    if (n.type == json_object) {
        const ver = abi.sliceZ(if_json_get_str(n, "version", ""));
        if (ver.len > 0) {
            var link = abi.sliceZ(if_json_get_str(n, "update_link", ""));
            if (link.len == 0) link = abi.sliceZ(if_json_get_str(n, "codebase", ""));
            if (best.version.len == 0 or compareVersion(ver, best.version) > 0) {
                best.version = ver;
                best.codebase = link;
            }
        }
        if (n.items != null) {
            var i: usize = 0;
            while (i < n.len) : (i += 1) scanUpdateJson(n.items.?[i], best, depth + 1);
        }
    } else if (n.type == json_array and n.items != null) {
        var i: usize = 0;
        while (i < n.len) : (i += 1) scanUpdateJson(n.items.?[i], best, depth + 1);
    }
}
fn xmlAttr(tag: []const u8, name: []const u8) ?[]const u8 {
    var search: usize = 0;
    while (indexOf(tag[search..], name)) |rel| {
        const at = search + rel;
        var i = at + name.len;
        while (i < tag.len and (tag[i] == ' ' or tag[i] == '\t')) i += 1;
        if (i < tag.len and tag[i] == '=') {
            i += 1;
            while (i < tag.len and (tag[i] == ' ' or tag[i] == '\t')) i += 1;
            if (i < tag.len and (tag[i] == '"' or tag[i] == '\'')) {
                const quote = tag[i];
                i += 1;
                const start = i;
                while (i < tag.len and tag[i] != quote) i += 1;
                if (i < tag.len) return tag[start..i];
            }
        }
        search = at + name.len;
    }
    return null;
}
export fn if_ext_update_available(current_version: ?[*:0]const u8, update_manifest_text: ?[*]const u8, len: usize, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    if (len == 0 or len > 16 * 1024 * 1024) return abi.ERR_INVALID;
    const text = (update_manifest_text orelse return abi.ERR_INVALID)[0..len];
    var best = UpdateCandidate{ .version = "", .codebase = "" };
    const arena = if_arena_new(0);
    defer if_arena_destroy(arena);
    if (arena != null) {
        var root: ?*abi.Json = null;
        var err_buf: [128]u8 = undefined;
        if (if_json_parse(arena, text.ptr, text.len, &root, &err_buf, err_buf.len) == abi.OK) {
            scanUpdateJson(root, &best, 0);
        }
    }
    var version = best.version;
    var codebase = best.codebase;
    if (version.len == 0) {
        if (indexOf(text, "updatecheck")) |at| {
            const tag_end = indexOf(text[at..], ">") orelse text.len - at;
            const tag = text[at .. at + tag_end];
            version = xmlAttr(tag, "version") orelse "";
            codebase = xmlAttr(tag, "codebase") orelse codebase;
        }
    }
    if (version.len == 0) {
        if (indexOf(text, "\"version\"")) |at| version = jsonStringAfter(text[at..]) orelse "";
        if (indexOf(text, "version=")) |at| {
            const rest = text[at + 8 ..];
            if (rest.len > 0 and rest[0] == '"') {
                if (indexOf(rest[1..], "\"")) |end| version = rest[1 .. 1 + end];
            }
        }
        if (indexOf(text, "codebase=")) |at| {
            const rest = text[at + 9 ..];
            if (rest.len > 0 and rest[0] == '"') {
                if (indexOf(rest[1..], "\"")) |end| codebase = rest[1 .. 1 + end];
            }
        }
        if (indexOf(text, "\"update_link\"")) |at| codebase = jsonStringAfter(text[at..]) orelse codebase;
    }
    if (version.len == 0 or version.len > 64 or codebase.len > 8192) return abi.ERR_PARSE;
    const cmp = compareVersion(abi.sliceZ(current_version), version);
    var rc = if_buf_appendf(out, "{\"updateAvailable\":%s,\"version\":", @as([*:0]const u8, if (cmp < 0) "true" else "false"));
    if (rc == abi.OK) rc = escJson(out, version);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"codebase\":");
    if (rc == abi.OK) rc = escJson(out, codebase);
    if (rc == abi.OK) rc = if_buf_append_char(out, '}');
    return rc;
}
fn jsonStringAfter(text: []const u8) ?[]const u8 {
    const colon = indexOf(text, ":") orelse return null;
    var i = colon + 1;
    while (i < text.len and (text[i] == ' ' or text[i] == '\t' or text[i] == '\n' or text[i] == '\r')) i += 1;
    if (i >= text.len or text[i] != '"') return null;
    i += 1;
    const start = i;
    while (i < text.len and text[i] != '"') {
        if (text[i] == '\\') i += 1;
        i += 1;
    }
    if (i >= text.len) return null;
    return text[start..i];
}
fn jsonBoolField(entry: *const abi.Json, key: [*:0]const u8) bool {
    const v = if_json_get(entry, key) orelse return false;
    return v.type == json_bool and v.boolean;
}
fn globListMatches(entry: *const abi.Json, key: [*:0]const u8, page_url: []const u8, present: *bool) bool {
    present.* = false;
    const arr = if_json_get(entry, key) orelse return false;
    if (arr.type != json_array or arr.len > 1024) return false;
    present.* = true;
    if (arr.items == null) return false;
    var j: usize = 0;
    while (j < arr.len) : (j += 1) {
        const pat = arr.items.?[j];
        if (pat.type != json_str) continue;
        if (globMatchUrl(abi.sliceZ(pat.string), page_url)) return true;
    }
    return false;
}
fn manifestVersionOf(root: ?*abi.Json) c_int {
    const mv = if_json_get(root, "manifest_version") orelse return 1;
    if (mv.type != json_number) return 0;
    if (mv.number != @floor(mv.number) or mv.number < 1 or mv.number > 3) return 0;
    return @intFromFloat(mv.number);
}
fn containsCiDeep(hay: []const u8, needle: []const u8) bool {
    if (needle.len == 0 or hay.len < needle.len) return false;
    var i: usize = 0;
    while (i + needle.len <= hay.len) : (i += 1) {
        if (ciEq(hay[i .. i + needle.len], needle)) return true;
    }
    return false;
}
fn validRelPathDeep(path: []const u8) bool {
    if (path.len == 0 or path.len > 1024) return false;
    if (path[0] == '/' or path[0] == '\\') return false;
    if (indexOf(path, "://") != null) return false;
    if (containsCiDeep(path, "%00") or containsCiDeep(path, "%2e") or containsCiDeep(path, "%2f") or containsCiDeep(path, "%5c")) return false;
    if (containsCiDeep(path, "%2500") or containsCiDeep(path, "%252e") or containsCiDeep(path, "%252f") or containsCiDeep(path, "%255c") or containsCiDeep(path, "%2525")) return false;
    if (path.len >= 2 and path[1] == ':') return false;
    var seg_start: usize = 0;
    var i: usize = 0;
    while (i <= path.len) : (i += 1) {
        if (i == path.len or path[i] == '/') {
            const seg = path[seg_start..i];
            if (seg.len == 0 or eq(seg, "..")) return false;
            var base_end: usize = 0;
            while (base_end < seg.len and seg[base_end] != '.') base_end += 1;
            const seg_base = seg[0..base_end];
            if (ciEq(seg_base, "con") or ciEq(seg_base, "prn") or ciEq(seg_base, "aux") or ciEq(seg_base, "nul")) return false;
            if (seg_base.len == 4 and (ciEq(seg_base[0..3], "com") or ciEq(seg_base[0..3], "lpt")) and seg_base[3] >= '1' and seg_base[3] <= '9') return false;
            if (seg[seg.len - 1] == '.' or seg[seg.len - 1] == ' ') {
                if (!eq(seg, ".")) return false;
            }
            seg_start = i + 1;
        } else if (path[i] == '\\' or path[i] < 0x20 or path[i] == 0x7f or path[i] == ':' or path[i] == '<' or path[i] == '>' or path[i] == '|' or path[i] == '"') return false;
    }
    return true;
}
fn stringArrayAllRelPaths(arr: ?*const abi.Json) bool {
    const value = arr orelse return true;
    if (value.type != json_array) return false;
    const items = value.items orelse return value.len == 0;
    var i: usize = 0;
    while (i < value.len) : (i += 1) {
        const item = items[i];
        if (item.type != json_str) return false;
        if (!validRelPathDeep(abi.sliceZ(item.string))) return false;
    }
    return true;
}
export fn if_ext_content_script_plan(ext_dir: ?[*:0]const u8, page_url: ?[*:0]const u8, out_json: ?*abi.Buf) callconv(.c) c_int {
    return contentScriptPlan(ext_dir, page_url, null, out_json);
}
export fn if_ext_content_script_plan_ex(ext_dir: ?[*:0]const u8, page_url: ?[*:0]const u8, initiator_url: ?[*:0]const u8, out_json: ?*abi.Buf) callconv(.c) c_int {
    return contentScriptPlan(ext_dir, page_url, initiator_url, out_json);
}
fn contentScriptPlan(ext_dir: ?[*:0]const u8, page_url: ?[*:0]const u8, initiator_url: ?[*:0]const u8, out_json: ?*abi.Buf) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const dir = abi.sliceZ(ext_dir);
    var path: abi.Buf = undefined;
    if_buf_init(&path);
    defer if_buf_free(&path);
    var rc = joinPath(&path, &.{ dir, "manifest.json" });
    if (rc != abi.OK) return rc;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    rc = readFile(@ptrCast(path.data.?), &data, 16 * 1024 * 1024);
    if (rc != abi.OK) return rc;
    const arena = if_arena_new(0) orelse return abi.ERR_OOM;
    defer if_arena_destroy(arena);
    var root: ?*abi.Json = null;
    var err_buf: [128]u8 = undefined;
    rc = if_json_parse(arena, data.data, data.len, &root, &err_buf, err_buf.len);
    if (rc != abi.OK) return rc;
    if (root == null or root.?.type != json_object) return abi.ERR_PARSE;
    const manifest_version = manifestVersionOf(root);
    if (manifest_version == 0) return abi.ERR_PARSE;
    rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    var first = true;
    const scripts = if_json_get(root, "content_scripts");
    if (scripts) |arr| {
        if (arr.type == json_array and arr.items != null) {
            var i: usize = 0;
            while (i < arr.len and i < 1024) : (i += 1) {
                const entry = arr.items.?[i];
                if (entry.type != json_object) continue;
                {
                    var bad_early = false;
                    const early_keys = [_][*:0]const u8{ "matches", "exclude_matches", "include_globs", "exclude_globs", "js", "css" };
                    for (early_keys) |list_key| {
                        if (if_json_get(entry, list_key)) |list_node| {
                            if (list_node.type != json_array or list_node.len > 1024) bad_early = true;
                        }
                    }
                    if (bad_early) continue;
                }
                var matched = false;
                const page_slice = abi.sliceZ(page_url);
                const blank_page = eq(page_slice, "about:blank") or eq(page_slice, "about:srcdoc");
                const opaque_page = startsCi(page_slice, "data:") or startsCi(page_slice, "blob:") or startsCi(page_slice, "filesystem:");
                const use_initiator = (blank_page and (jsonBoolField(entry, "match_about_blank") or jsonBoolField(entry, "match_origin_as_fallback"))) or (opaque_page and jsonBoolField(entry, "match_origin_as_fallback"));
                const match_target: ?[*:0]const u8 = if (use_initiator) initiator_url else page_url;
                const matches = if_json_get(entry, "matches");
                if (matches) |marr| {
                    if (marr.type == json_array and marr.items != null and match_target != null) {
                        var j: usize = 0;
                        while (j < marr.len) : (j += 1) {
                            const pat = marr.items.?[j];
                            if (pat.type == json_str and if_ext_match_pattern(pat.string, match_target)) matched = true;
                        }
                    }
                }
                const exclude = if_json_get(entry, "exclude_matches");
                if (exclude) |earr| {
                    if (earr.type == json_array and earr.items != null and match_target != null) {
                        var j: usize = 0;
                        while (j < earr.len) : (j += 1) {
                            const pat = earr.items.?[j];
                            if (pat.type == json_str and if_ext_match_pattern(pat.string, match_target)) matched = false;
                        }
                    }
                }
                const page = abi.sliceZ(page_url);
                var include_present = false;
                if (globListMatches(entry, "include_globs", page, &include_present) == false and include_present) matched = false;
                var exclude_present = false;
                if (globListMatches(entry, "exclude_globs", page, &exclude_present)) matched = false;
                if (!matched) continue;
                if (if_json_get(entry, "run_at")) |rv| {
                    if (rv.type != json_str) continue;
                }
                if (if_json_get(entry, "world")) |wv| {
                    if (wv.type != json_str) continue;
                }
                if (if_json_get(entry, "all_frames")) |av| {
                    if (av.type != json_bool) continue;
                }
                if (if_json_get(entry, "match_about_blank")) |av| {
                    if (av.type != json_bool) continue;
                }
                if (if_json_get(entry, "match_origin_as_fallback")) |av| {
                    if (av.type != json_bool) continue;
                }
                {
                    var bad_list = false;
                    const list_keys = [_][*:0]const u8{ "matches", "exclude_matches", "include_globs", "exclude_globs" };
                    for (list_keys) |list_key| {
                        if (if_json_get(entry, list_key)) |list_node| {
                            if (list_node.type != json_array or list_node.items == null) {
                                bad_list = true;
                            } else if (list_node.len > 1024) {
                                bad_list = true;
                            } else {
                                var li: usize = 0;
                                while (li < list_node.len) : (li += 1) {
                                    if (list_node.items.?[li].type != json_str) bad_list = true;
                                }
                            }
                        }
                    }
                    if (bad_list) continue;
                }
                const run_at_raw = abi.sliceZ(if_json_get_str(entry, "run_at", "document_idle"));
                if (!ciEq(run_at_raw, "document_start") and !ciEq(run_at_raw, "document_end") and !ciEq(run_at_raw, "document_idle")) continue;
                const run_at: []const u8 = if (ciEq(run_at_raw, "document_start")) "document_start" else if (ciEq(run_at_raw, "document_end")) "document_end" else "document_idle";
                const world_raw = abi.sliceZ(if_json_get_str(entry, "world", "ISOLATED"));
                if (!ciEq(world_raw, "ISOLATED") and !ciEq(world_raw, "MAIN")) continue;
                const world: []const u8 = if (ciEq(world_raw, "MAIN")) "MAIN" else "ISOLATED";
                const js_arr = if_json_get(entry, "js");
                const css_arr = if_json_get(entry, "css");
                const has_js = js_arr != null and js_arr.?.type == json_array and js_arr.?.len > 0;
                const has_css = css_arr != null and css_arr.?.type == json_array and css_arr.?.len > 0;
                if (!has_js and !has_css) continue;
                if (!stringArrayAllRelPaths(js_arr) or !stringArrayAllRelPaths(css_arr)) continue;
                if (!first) rc = if_buf_append_char(out, ',');
                first = false;
                const phase: c_int = if (eq(run_at, "document_start")) 0 else if (eq(run_at, "document_end")) 1 else 2;
                if (rc == abi.OK) rc = if_buf_appendf(out, "{\"index\":%llu,\"phase\":%d,\"isolatedWorld\":%s,\"runAt\":", @as(c_ulonglong, i), phase, @as([*:0]const u8, if (eq(world, "ISOLATED")) "true" else "false"));
                if (rc == abi.OK) rc = escJson(out, run_at);
                if (rc == abi.OK) rc = if_buf_append_str(out, ",\"js\":[");
                if (rc == abi.OK) rc = appendStringArray(out, js_arr);
                if (rc == abi.OK) rc = if_buf_append_str(out, "],\"css\":[");
                if (rc == abi.OK) rc = appendStringArray(out, css_arr);
                if (rc == abi.OK) rc = if_buf_append_str(out, "],\"allFrames\":");
                if (rc == abi.OK) rc = if_buf_append_str(out, if (jsonBoolField(entry, "all_frames")) "true" else "false");
                if (rc == abi.OK) rc = if_buf_append_str(out, ",\"matchAboutBlank\":");
                if (rc == abi.OK) rc = if_buf_append_str(out, if (jsonBoolField(entry, "match_about_blank")) "true" else "false");
                if (rc == abi.OK) rc = if_buf_append_str(out, ",\"matchOriginAsFallback\":");
                if (rc == abi.OK) rc = if_buf_append_str(out, if (jsonBoolField(entry, "match_origin_as_fallback")) "true" else "false");
                if (rc == abi.OK) rc = if_buf_append_str(out, ",\"world\":");
                if (rc == abi.OK) rc = escJson(out, world);
                if (rc == abi.OK) rc = if_buf_append_str(out, ",\"includeGlobs\":[");
                if (rc == abi.OK) rc = appendStringArray(out, if_json_get(entry, "include_globs"));
                if (rc == abi.OK) rc = if_buf_append_str(out, "],\"excludeGlobs\":[");
                if (rc == abi.OK) rc = appendStringArray(out, if_json_get(entry, "exclude_globs"));
                if (rc == abi.OK) rc = if_buf_append_str(out, "]}");
                if (rc != abi.OK) return rc;
            }
        }
    }
    return if_buf_append_char(out, ']');
}
fn appendStringArray(out: *abi.Buf, arr: ?*const abi.Json) c_int {
    const a = arr orelse return abi.OK;
    if (a.type != json_array or a.items == null) return abi.OK;
    var i: usize = 0;
    var first = true;
    while (i < a.len and i < 1024) : (i += 1) {
        const item = a.items.?[i];
        if (item.type != json_str) continue;
        var rc: c_int = abi.OK;
        if (!first) rc = if_buf_append_char(out, ',');
        first = false;
        if (rc == abi.OK) rc = escJson(out, abi.sliceZ(item.string));
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}

fn loadManifestRoot(ext_dir: ?[*:0]const u8, arena: ?*abi.Arena, data: *abi.Buf, root: *?*abi.Json) c_int {
    const dir = abi.sliceZ(ext_dir);
    if (dir.len == 0 or dir.len > 4096) return abi.ERR_INVALID;
    var path: abi.Buf = undefined;
    if_buf_init(&path);
    defer if_buf_free(&path);
    var rc = joinPath(&path, &.{ dir, "manifest.json" });
    if (rc != abi.OK) return rc;
    rc = readFile(@ptrCast(path.data.?), data, 16 * 1024 * 1024);
    if (rc != abi.OK) return rc;
    var err_buf: [128]u8 = undefined;
    rc = if_json_parse(arena, data.data, data.len, root, &err_buf, err_buf.len);
    if (rc != abi.OK) return rc;
    if (root.* == null or root.*.?.type != json_object) return abi.ERR_PARSE;
    if (manifestVersionOf(root.*) == 0) return abi.ERR_PARSE;
    return abi.OK;
}
fn jsonStringFieldValid(entry: *const abi.Json, key: [*:0]const u8) bool {
    const v = if_json_get(entry, key) orelse return false;
    return v.type == json_str and abi.sliceZ(v.string).len > 0;
}
fn manifestStringListHas(root: ?*abi.Json, key: [*:0]const u8, value: []const u8) bool {
    const arr = if_json_get(root, key) orelse return false;
    if (arr.type != json_array or arr.items == null) return false;
    var i: usize = 0;
    while (i < arr.len and i < 4096) : (i += 1) {
        const item = arr.items.?[i];
        if (item.type == json_str and eq(abi.sliceZ(item.string), value)) return true;
    }
    return false;
}
fn manifestListNonEmpty(root: ?*abi.Json, key: [*:0]const u8) bool {
    const arr = if_json_get(root, key) orelse return false;
    return arr.type == json_array and arr.len > 0;
}
export fn if_ext_web_accessible(ext_dir: ?[*:0]const u8, resource_path: ?[*:0]const u8, page_url: ?[*:0]const u8) callconv(.c) bool {
    return extWebAccessible(ext_dir, resource_path, page_url, null, null, null);
}
export fn if_ext_web_accessible_for(ext_dir: ?[*:0]const u8, resource_path: ?[*:0]const u8, page_url: ?[*:0]const u8, caller_extension_id: ?[*:0]const u8) callconv(.c) bool {
    return extWebAccessible(ext_dir, resource_path, page_url, caller_extension_id, null, null);
}
fn constantTimeEq(a: []const u8, b: []const u8) bool {
    if (a.len < 16 or b.len < 16 or a.len > 512 or b.len > 512) return false;
    var diff: u8 = if (a.len == b.len) 0 else 1;
    const n = @max(a.len, b.len);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const x: u8 = if (i < a.len) a[i] else 0;
        const y: u8 = if (i < b.len) b[i] else 0;
        diff |= x ^ y;
    }
    return diff == 0;
}
fn extWebAccessible(ext_dir: ?[*:0]const u8, resource_path: ?[*:0]const u8, page_url: ?[*:0]const u8, caller_extension_id: ?[*:0]const u8, expected_token: ?[*:0]const u8, presented_token: ?[*:0]const u8) bool {
    const dir = abi.sliceZ(ext_dir);
    if (dir.len == 0 or dir.len > 4096) return false;
    if (abi.sliceZ(page_url).len > 16384 or abi.sliceZ(caller_extension_id).len > 256) return false;
    var resource = abi.sliceZ(resource_path);
    while (resource.len > 0 and resource[0] == '/') resource = resource[1..];
    if (resource.len == 0) return false;
    {
        var seg_start: usize = 0;
        var si: usize = 0;
        while (si <= resource.len) : (si += 1) {
            if (si == resource.len or resource[si] == '/') {
                const seg = resource[seg_start..si];
                if (seg.len == 0 or eq(seg, "..") or eq(seg, ".")) return false;
                if (seg[seg.len - 1] == '.' or seg[seg.len - 1] == ' ' or indexOf(seg, ":") != null) return false;
                seg_start = si + 1;
            }
        }
        for (resource) |ch| if (ch == '\\' or ch < 0x20 or ch == 0x7f or ch == '?' or ch == '#' or ch == '<' or ch == '>' or ch == '|' or ch == '"') return false;
        if (containsCiDeep(resource, "%00") or containsCiDeep(resource, "%2e") or containsCiDeep(resource, "%2f") or containsCiDeep(resource, "%5c")) return false;
        if (containsCiDeep(resource, "%2500") or containsCiDeep(resource, "%252e") or containsCiDeep(resource, "%252f") or containsCiDeep(resource, "%255c") or containsCiDeep(resource, "%2525")) return false;
    }
    if (resource.len > 2048) return false;
    var path: abi.Buf = undefined;
    if_buf_init(&path);
    defer if_buf_free(&path);
    if (joinPath(&path, &.{ dir, "manifest.json" }) != abi.OK) return false;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    if (readFile(@ptrCast(path.data.?), &data, 16 * 1024 * 1024) != abi.OK) return false;
    const arena = if_arena_new(0) orelse return false;
    defer if_arena_destroy(arena);
    var root: ?*abi.Json = null;
    var err_buf: [128]u8 = undefined;
    if (if_json_parse(arena, data.data, data.len, &root, &err_buf, err_buf.len) != abi.OK) return false;
    const war = if_json_get(root, "web_accessible_resources") orelse return false;
    if (war.type != json_array or war.items == null) return false;
    const manifest_version = manifestVersionOf(root);
    if (manifest_version == 0) return false;
    var i: usize = 0;
    while (i < war.len and i < 4096) : (i += 1) {
        const entry = war.items.?[i];
        if (entry.type == json_str) {
            var pat = abi.sliceZ(entry.string);
            while (pat.len > 0 and pat[0] == '/') pat = pat[1..];
            if (pat.len > 2048) continue;
            if (globMatch(pat, resource)) return true;
        } else if (entry.type == json_object) {
            const resources = if_json_get(entry, "resources");
            var resource_match = false;
            if (resources) |rarr| {
                if (rarr.type == json_array and rarr.items != null and rarr.len <= 4096) {
                    var j: usize = 0;
                    while (j < rarr.len) : (j += 1) {
                        const item = rarr.items.?[j];
                        if (item.type == json_str) {
                            var pat = abi.sliceZ(item.string);
                            while (pat.len > 0 and pat[0] == '/') pat = pat[1..];
                            if (pat.len <= 2048 and globMatch(pat, resource)) resource_match = true;
                        }
                    }
                }
            }
            if (!resource_match) continue;
            if (if_json_get(entry, "use_dynamic_url")) |dyn| {
                const dynamic_required = !(dyn.type == json_bool and !dyn.boolean);
                if (dynamic_required and !constantTimeEq(abi.sliceZ(expected_token), abi.sliceZ(presented_token))) continue;
            }
            const matches = if_json_get(entry, "matches");
            const ext_ids = if_json_get(entry, "extension_ids");
            const has_matches = matches != null and matches.?.type == json_array and matches.?.len > 0 and matches.?.len <= 4096;
            const has_ext_ids = ext_ids != null and ext_ids.?.type == json_array and ext_ids.?.len > 0 and ext_ids.?.len <= 4096;
            if (matches != null and !has_matches and matches.?.len > 0) continue;
            if (ext_ids != null and !has_ext_ids and ext_ids.?.len > 0) continue;
            if (!has_matches and !has_ext_ids) continue;
            if (matches) |marr| {
                if (marr.type == json_array and marr.items != null and page_url != null) {
                    var j: usize = 0;
                    while (j < marr.len) : (j += 1) {
                        const pat = marr.items.?[j];
                        if (pat.type == json_str and if_ext_match_pattern(pat.string, page_url)) return true;
                    }
                }
            }
            if (ext_ids) |iarr| {
                const caller = abi.sliceZ(caller_extension_id);
                if (caller.len > 0 and iarr.type == json_array and iarr.items != null) {
                    var j: usize = 0;
                    while (j < iarr.len) : (j += 1) {
                        const item = iarr.items.?[j];
                        if (item.type == json_str and (eq(abi.sliceZ(item.string), caller) or eq(abi.sliceZ(item.string), "*"))) return true;
                    }
                }
            }
        }
    }
    return false;
}
fn globMatchUrl(pattern: []const u8, text: []const u8) bool {
    var p: usize = 0;
    var t: usize = 0;
    var star_p: ?usize = null;
    var star_t: usize = 0;
    while (t < text.len) {
        if (p < pattern.len and pattern[p] == '*') {
            star_p = p;
            p += 1;
            star_t = t;
        } else if (p < pattern.len and (pattern[p] == '?' or pattern[p] == text[t])) {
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
fn globMatch(pattern: []const u8, text: []const u8) bool {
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

const jpeg_lum_quant: [64]u8 = .{ 16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55, 14, 13, 16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62, 18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104, 113, 92, 49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99 };
const jpeg_chr_quant: [64]u8 = .{ 17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99, 24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99 };
const jpeg_zigzag: [64]u8 = .{ 0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63 };
const jpeg_dc_lum_bits: [16]u8 = .{ 0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0 };
const jpeg_dc_lum_vals: [12]u8 = .{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 };
const jpeg_dc_chr_bits: [16]u8 = .{ 0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0 };
const jpeg_dc_chr_vals: [12]u8 = .{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 };
const jpeg_ac_lum_bits: [16]u8 = .{ 0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 0x7d };
const jpeg_ac_lum_vals: [162]u8 = .{ 0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12, 0x21, 0x31, 0x41, 0x06, 0x13, 0x51, 0x61, 0x07, 0x22, 0x71, 0x14, 0x32, 0x81, 0x91, 0xa1, 0x08, 0x23, 0x42, 0xb1, 0xc1, 0x15, 0x52, 0xd1, 0xf0, 0x24, 0x33, 0x62, 0x72, 0x82, 0x09, 0x0a, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x25, 0x26, 0x27, 0x28, 0x29, 0x2a, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7a, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, 0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe1, 0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8, 0xf9, 0xfa };
const jpeg_ac_chr_bits: [16]u8 = .{ 0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 0x77 };
const jpeg_ac_chr_vals: [162]u8 = .{ 0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21, 0x31, 0x06, 0x12, 0x41, 0x51, 0x07, 0x61, 0x71, 0x13, 0x22, 0x32, 0x81, 0x08, 0x14, 0x42, 0x91, 0xa1, 0xb1, 0xc1, 0x09, 0x23, 0x33, 0x52, 0xf0, 0x15, 0x62, 0x72, 0xd1, 0x0a, 0x16, 0x24, 0x34, 0xe1, 0x25, 0xf1, 0x17, 0x18, 0x19, 0x1a, 0x26, 0x27, 0x28, 0x29, 0x2a, 0x35, 0x36, 0x37, 0x38, 0x39, 0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, 0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, 0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7a, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, 0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8, 0xf9, 0xfa };
const JpegHuff = struct {
    code: [256]u32,
    size: [256]u8,
};
fn jpegBuildHuff(bits: *const [16]u8, vals: []const u8) JpegHuff {
    var h = JpegHuff{ .code = @splat(0), .size = @splat(0) };
    var code: u32 = 0;
    var k: usize = 0;
    var i: usize = 0;
    while (i < 16) : (i += 1) {
        var j: usize = 0;
        while (j < bits[i]) : (j += 1) {
            h.code[vals[k]] = code;
            h.size[vals[k]] = @intCast(i + 1);
            k += 1;
            code += 1;
        }
        code <<= 1;
    }
    return h;
}
const JpegBitWriter = struct {
    out: *abi.Buf,
    acc: u32,
    bits: u32,
    ok: bool,
};
fn jpegPutBits(w: *JpegBitWriter, code: u32, size: u8) void {
    if (size == 0) return;
    w.acc = (w.acc << @intCast(size)) | (code & ((@as(u32, 1) << @intCast(size)) - 1));
    w.bits += size;
    while (w.bits >= 8) {
        const shift: u5 = @intCast(w.bits - 8);
        const byte: u8 = @truncate(w.acc >> shift);
        if (if_buf_append_char(w.out, byte) != abi.OK) w.ok = false;
        if (byte == 0xFF and if_buf_append_char(w.out, 0) != abi.OK) w.ok = false;
        w.bits -= 8;
        w.acc &= (@as(u32, 1) << @intCast(w.bits)) - 1;
    }
}
fn jpegFlushBits(w: *JpegBitWriter) void {
    if (w.bits > 0) jpegPutBits(w, (@as(u32, 1) << @intCast(8 - w.bits)) - 1, @intCast(8 - w.bits));
}
fn jpegScaledQuant(base: *const [64]u8, quality: c_int, out: *[64]u8) void {
    var q = quality;
    if (q <= 0) q = 85;
    if (q > 100) q = 100;
    const scale: c_int = if (q < 50) @divTrunc(5000, q) else 200 - q * 2;
    for (0..64) |i| {
        var v: c_int = @divTrunc(@as(c_int, base[i]) * scale + 50, 100);
        if (v < 1) v = 1;
        if (v > 255) v = 255;
        out[i] = @intCast(v);
    }
}
fn jpegEncodeBlock(w: *JpegBitWriter, samples: *const [64]f64, quant: *const [64]u8, dc_huff: *const JpegHuff, ac_huff: *const JpegHuff, prev_dc: *i32) void {
    var coeff: [64]i32 = undefined;
    var v: usize = 0;
    while (v < 8) : (v += 1) {
        var u: usize = 0;
        while (u < 8) : (u += 1) {
            var sum: f64 = 0;
            var y: usize = 0;
            while (y < 8) : (y += 1) {
                var x: usize = 0;
                while (x < 8) : (x += 1) {
                    sum += samples[y * 8 + x] * cos((2.0 * @as(f64, @floatFromInt(x)) + 1.0) * @as(f64, @floatFromInt(u)) * 3.141592653589793 / 16.0) * cos((2.0 * @as(f64, @floatFromInt(y)) + 1.0) * @as(f64, @floatFromInt(v)) * 3.141592653589793 / 16.0);
                }
            }
            const cu: f64 = if (u == 0) 0.7071067811865476 else 1.0;
            const cv: f64 = if (v == 0) 0.7071067811865476 else 1.0;
            const value = sum * cu * cv / 4.0;
            const q: f64 = @floatFromInt(quant[v * 8 + u]);
            coeff[v * 8 + u] = @intFromFloat(round(value / q));
        }
    }
    var zig: [64]i32 = undefined;
    for (0..64) |i| zig[i] = coeff[jpeg_zigzag[i]];
    const diff = zig[0] - prev_dc.*;
    prev_dc.* = zig[0];
    var category: u8 = 0;
    var mag: u32 = @intCast(if (diff < 0) -diff else diff);
    while (mag > 0) : (mag >>= 1) category += 1;
    jpegPutBits(w, dc_huff.code[category], dc_huff.size[category]);
    if (category > 0) {
        const encoded: u32 = if (diff < 0) @intCast(diff - 1 + (@as(i32, 1) << @intCast(category))) else @intCast(diff);
        jpegPutBits(w, encoded, category);
    }
    var run: usize = 0;
    var i: usize = 1;
    while (i < 64) : (i += 1) {
        if (zig[i] == 0) {
            run += 1;
            continue;
        }
        while (run > 15) {
            jpegPutBits(w, ac_huff.code[0xF0], ac_huff.size[0xF0]);
            run -= 16;
        }
        var cat: u8 = 0;
        var m: u32 = @intCast(if (zig[i] < 0) -zig[i] else zig[i]);
        while (m > 0) : (m >>= 1) cat += 1;
        const symbol: u8 = @intCast((run << 4) | cat);
        jpegPutBits(w, ac_huff.code[symbol], ac_huff.size[symbol]);
        const encoded: u32 = if (zig[i] < 0) @intCast(zig[i] - 1 + (@as(i32, 1) << @intCast(cat))) else @intCast(zig[i]);
        jpegPutBits(w, encoded, cat);
        run = 0;
    }
    if (run > 0) jpegPutBits(w, ac_huff.code[0x00], ac_huff.size[0x00]);
}
fn jpegEncode(rgba: [*]const u8, width: c_int, height: c_int, quality: c_int, out: *abi.Buf) c_int {
    if (width <= 0 or height <= 0) return abi.ERR_INVALID;
    var lum_q: [64]u8 = undefined;
    var chr_q: [64]u8 = undefined;
    jpegScaledQuant(&jpeg_lum_quant, quality, &lum_q);
    jpegScaledQuant(&jpeg_chr_quant, quality, &chr_q);
    const dc_lum = jpegBuildHuff(&jpeg_dc_lum_bits, &jpeg_dc_lum_vals);
    const dc_chr = jpegBuildHuff(&jpeg_dc_chr_bits, &jpeg_dc_chr_vals);
    const ac_lum = jpegBuildHuff(&jpeg_ac_lum_bits, &jpeg_ac_lum_vals);
    const ac_chr = jpegBuildHuff(&jpeg_ac_chr_bits, &jpeg_ac_chr_vals);
    var rc = if_buf_append(out, "\xFF\xD8\xFF\xE0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00", 20);
    if (rc != abi.OK) return rc;
    var table_id: u8 = 0;
    while (table_id < 2) : (table_id += 1) {
        var header: [5]u8 = .{ 0xFF, 0xDB, 0, 67, table_id };
        rc = if_buf_append(out, &header, 5);
        if (rc != abi.OK) return rc;
        const quant = if (table_id == 0) &lum_q else &chr_q;
        for (0..64) |i| {
            rc = if_buf_append_char(out, quant[jpeg_zigzag[i]]);
            if (rc != abi.OK) return rc;
        }
    }
    var sof: [19]u8 = .{ 0xFF, 0xC0, 0, 17, 8, @truncate(@as(u32, @bitCast(height)) >> 8), @truncate(@as(u32, @bitCast(height))), @truncate(@as(u32, @bitCast(width)) >> 8), @truncate(@as(u32, @bitCast(width))), 3, 1, 0x11, 0, 2, 0x11, 1, 3, 0x11, 1 };
    rc = if_buf_append(out, &sof, sof.len);
    if (rc != abi.OK) return rc;
    const huff_tables = [_]struct { class_id: u8, bits: *const [16]u8, vals: []const u8 }{
        .{ .class_id = 0x00, .bits = &jpeg_dc_lum_bits, .vals = &jpeg_dc_lum_vals },
        .{ .class_id = 0x10, .bits = &jpeg_ac_lum_bits, .vals = &jpeg_ac_lum_vals },
        .{ .class_id = 0x01, .bits = &jpeg_dc_chr_bits, .vals = &jpeg_dc_chr_vals },
        .{ .class_id = 0x11, .bits = &jpeg_ac_chr_bits, .vals = &jpeg_ac_chr_vals },
    };
    for (huff_tables) |table| {
        const seg_len: u16 = @intCast(2 + 1 + 16 + table.vals.len);
        var header: [5]u8 = .{ 0xFF, 0xC4, @truncate(seg_len >> 8), @truncate(seg_len), table.class_id };
        rc = if_buf_append(out, &header, 5);
        if (rc != abi.OK) return rc;
        rc = if_buf_append(out, table.bits, 16);
        if (rc != abi.OK) return rc;
        rc = if_buf_append(out, table.vals.ptr, table.vals.len);
        if (rc != abi.OK) return rc;
    }
    var sos: [14]u8 = .{ 0xFF, 0xDA, 0, 12, 3, 1, 0x00, 2, 0x11, 3, 0x11, 0, 63, 0 };
    rc = if_buf_append(out, &sos, sos.len);
    if (rc != abi.OK) return rc;
    var writer = JpegBitWriter{ .out = out, .acc = 0, .bits = 0, .ok = true };
    var prev_dc: [3]i32 = .{ 0, 0, 0 };
    var by: c_int = 0;
    while (by < height) : (by += 8) {
        var bx: c_int = 0;
        while (bx < width) : (bx += 8) {
            var comp: usize = 0;
            while (comp < 3) : (comp += 1) {
                var samples: [64]f64 = undefined;
                var y: c_int = 0;
                while (y < 8) : (y += 1) {
                    var x: c_int = 0;
                    while (x < 8) : (x += 1) {
                        const sx = @min(bx + x, width - 1);
                        const sy = @min(by + y, height - 1);
                        const at: usize = @intCast((sy * width + sx) * 4);
                        const r: f64 = @floatFromInt(rgba[at]);
                        const g: f64 = @floatFromInt(rgba[at + 1]);
                        const b: f64 = @floatFromInt(rgba[at + 2]);
                        samples[@intCast(y * 8 + x)] = switch (comp) {
                            0 => 0.299 * r + 0.587 * g + 0.114 * b - 128.0,
                            1 => -0.16873589 * r - 0.33126411 * g + 0.5 * b,
                            else => 0.5 * r - 0.41868759 * g - 0.08131241 * b,
                        };
                    }
                }
                if (comp == 0) {
                    jpegEncodeBlock(&writer, &samples, &lum_q, &dc_lum, &ac_lum, &prev_dc[0]);
                } else {
                    jpegEncodeBlock(&writer, &samples, &chr_q, &dc_chr, &ac_chr, &prev_dc[comp]);
                }
            }
        }
    }
    jpegFlushBits(&writer);
    if (!writer.ok) return abi.ERR_OOM;
    return if_buf_append(out, "\xFF\xD9", 2);
}


const CborHead = struct { major: u8, arg: u64, len: usize };
fn cborHead(data: []const u8, pos: usize) ?CborHead {
    if (pos >= data.len) return null;
    const first = data[pos];
    const major: u8 = first >> 5;
    const ai: u8 = first & 31;
    if (ai < 24) return .{ .major = major, .arg = ai, .len = 1 };
    const n: usize = switch (ai) {
        24 => 1,
        25 => 2,
        26 => 4,
        27 => 8,
        else => return null,
    };
    if (pos + 1 + n > data.len) return null;
    var arg: u64 = 0;
    var i: usize = 0;
    while (i < n) : (i += 1) arg = (arg << 8) | data[pos + 1 + i];
    return .{ .major = major, .arg = arg, .len = 1 + n };
}
fn cborSkip(data: []const u8, pos_in: usize) ?usize {
    var pos = pos_in;
    const head = cborHead(data, pos) orelse return null;
    pos += head.len;
    switch (head.major) {
        0, 1 => return pos,
        2, 3 => {
            if (head.arg > data.len or pos + @as(usize, @intCast(head.arg)) > data.len) return null;
            return pos + @as(usize, @intCast(head.arg));
        },
        4 => {
            var i: u64 = 0;
            while (i < head.arg) : (i += 1) pos = cborSkip(data, pos) orelse return null;
            return pos;
        },
        5 => {
            var i: u64 = 0;
            while (i < head.arg * 2) : (i += 1) pos = cborSkip(data, pos) orelse return null;
            return pos;
        },
        6 => return cborSkip(data, pos),
        7 => {
            if (head.arg == 25) return pos;
            return pos;
        },
        else => return null,
    }
}
fn cborIntAt(data: []const u8, pos: usize) ?i64 {
    const head = cborHead(data, pos) orelse return null;
    if (head.major == 0) return @intCast(head.arg);
    if (head.major == 1) return -1 - @as(i64, @intCast(head.arg));
    return null;
}
fn cborBytesAt(data: []const u8, pos: usize) ?[]const u8 {
    const head = cborHead(data, pos) orelse return null;
    if (head.major != 2) return null;
    const start = pos + head.len;
    if (head.arg > data.len or start + @as(usize, @intCast(head.arg)) > data.len) return null;
    return data[start .. start + @as(usize, @intCast(head.arg))];
}
const CoseHeader = struct {
    alg: i64 = 0,
    has_alg: bool = false,
    kid: []const u8 = "",
    x5chain_first: []const u8 = "",
    x5chain_count: usize = 0,
    x5chain_all: [8][]const u8 = @splat(""),
};
fn coseParseHeaderMap(data: []const u8, out: *CoseHeader) void {
    if (data.len == 0) return;
    const head = cborHead(data, 0) orelse return;
    if (head.major != 5) return;
    var pos = head.len;
    var i: u64 = 0;
    while (i < head.arg) : (i += 1) {
        const label = cborIntAt(data, pos);
        const value_pos = cborSkip(data, pos) orelse return;
        const next = cborSkip(data, value_pos) orelse return;
        if (label) |lab| {
            if (lab == 1) {
                if (cborIntAt(data, value_pos)) |alg| {
                    out.alg = alg;
                    out.has_alg = true;
                }
            } else if (lab == 4) {
                if (cborBytesAt(data, value_pos)) |kid| out.kid = kid;
            } else if (lab == 33) {
                const vhead = cborHead(data, value_pos) orelse return;
                if (vhead.major == 2) {
                    if (cborBytesAt(data, value_pos)) |cert| {
                        out.x5chain_first = cert;
                        out.x5chain_all[0] = cert;
                        out.x5chain_count = 1;
                    }
                } else if (vhead.major == 4) {
                    var cp = value_pos + vhead.len;
                    var k: u64 = 0;
                    while (k < vhead.arg) : (k += 1) {
                        if (cborBytesAt(data, cp)) |cert| {
                            if (out.x5chain_count < 8) out.x5chain_all[out.x5chain_count] = cert;
                            if (out.x5chain_count == 0) out.x5chain_first = cert;
                            out.x5chain_count += 1;
                        }
                        cp = cborSkip(data, cp) orelse return;
                    }
                }
            }
        }
        pos = next;
    }
}
const CoseKey = struct {
    kind: u8 = 0,
    curve: u8 = 0,
    ec_point: []const u8 = "",
    ec_x: []const u8 = "",
    ec_y: []const u8 = "",
    rsa_n: []const u8 = "",
    rsa_e: []const u8 = "",
    ed_key: []const u8 = "",
};
fn coseKeyFromSpki(spki: []const u8, key: *CoseKey) bool {
    const outer = derRead(spki, 0) orelse return false;
    if (outer.tag != 0x30) return false;
    const alg_node = derRead(spki, outer.content_off) orelse return false;
    if (alg_node.tag != 0x30) return false;
    const oid_node = derRead(spki, alg_node.content_off) orelse return false;
    if (oid_node.tag != 0x06) return false;
    const oid = spki[oid_node.content_off .. oid_node.content_off + oid_node.content_len];
    const bits = derRead(spki, outer.content_off + alg_node.total_len) orelse return false;
    if (bits.tag != 0x03 or bits.content_len < 1) return false;
    const key_bytes = spki[bits.content_off + 1 .. bits.content_off + bits.content_len];
    if (eq(oid, "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x01")) {
        const rsa = derRead(key_bytes, 0) orelse return false;
        if (rsa.tag != 0x30) return false;
        const n_node = derRead(key_bytes, rsa.content_off) orelse return false;
        const e_node = derRead(key_bytes, rsa.content_off + n_node.total_len) orelse return false;
        key.kind = 3;
        key.rsa_n = key_bytes[n_node.content_off .. n_node.content_off + n_node.content_len];
        key.rsa_e = key_bytes[e_node.content_off .. e_node.content_off + e_node.content_len];
        while (key.rsa_n.len > 1 and key.rsa_n[0] == 0) key.rsa_n = key.rsa_n[1..];
        while (key.rsa_e.len > 1 and key.rsa_e[0] == 0) key.rsa_e = key.rsa_e[1..];
        return true;
    }
    if (eq(oid, "\x2a\x86\x48\xce\x3d\x02\x01")) {
        const curve_node = derRead(spki, alg_node.content_off + oid_node.total_len) orelse return false;
        if (curve_node.tag != 0x06) return false;
        const curve_oid = spki[curve_node.content_off .. curve_node.content_off + curve_node.content_len];
        key.kind = 2;
        if (eq(curve_oid, "\x2a\x86\x48\xce\x3d\x03\x01\x07")) {
            key.curve = crypto.CURVE_P256;
        } else if (eq(curve_oid, "\x2b\x81\x04\x00\x22")) {
            key.curve = crypto.CURVE_P384;
        } else if (eq(curve_oid, "\x2b\x81\x04\x00\x23")) {
            key.curve = crypto.CURVE_P521;
        } else return false;
        key.ec_point = key_bytes;
        return true;
    }
    if (eq(oid, "\x2b\x65\x70")) {
        if (key_bytes.len != 32) return false;
        key.kind = 1;
        key.ed_key = key_bytes;
        return true;
    }
    return false;
}
fn coseKeyFromCert(cert: []const u8, key: *CoseKey) bool {
    const outer = derRead(cert, 0) orelse return false;
    if (outer.tag != 0x30) return false;
    const tbs = derRead(cert, outer.content_off) orelse return false;
    if (tbs.tag != 0x30) return false;
    var pos = tbs.content_off;
    const end = tbs.content_off + tbs.content_len;
    var field: usize = 0;
    while (pos < end) {
        const child = derRead(cert, pos) orelse return false;
        if (field == 0 and child.tag == 0xA0) {
            pos += child.total_len;
            continue;
        }
        if (field == 5) {
            return coseKeyFromSpki(cert[pos .. pos + child.total_len], key);
        }
        field += 1;
        pos += child.total_len;
    }
    return false;
}
fn coseKeyFromCoseKey(data: []const u8, key: *CoseKey) bool {
    const head = cborHead(data, 0) orelse return false;
    if (head.major != 5) return false;
    var kty: i64 = 0;
    var crv: i64 = 0;
    var x: []const u8 = "";
    var y: []const u8 = "";
    var pos = head.len;
    var i: u64 = 0;
    while (i < head.arg) : (i += 1) {
        const label = cborIntAt(data, pos);
        const value_pos = cborSkip(data, pos) orelse return false;
        const next = cborSkip(data, value_pos) orelse return false;
        if (label) |lab| {
            if (lab == 1) kty = cborIntAt(data, value_pos) orelse 0;
            if (lab == -1) {
                if (kty == 3) {
                    x = cborBytesAt(data, value_pos) orelse "";
                } else {
                    crv = cborIntAt(data, value_pos) orelse 0;
                }
            }
            if (lab == -2) {
                if (kty == 3) {
                    y = cborBytesAt(data, value_pos) orelse "";
                } else {
                    x = cborBytesAt(data, value_pos) orelse "";
                }
            }
            if (lab == -3) y = cborBytesAt(data, value_pos) orelse "";
        }
        pos = next;
    }
    if (kty == 2) {
        key.kind = 2;
        key.curve = switch (crv) {
            1 => crypto.CURVE_P256,
            2 => crypto.CURVE_P384,
            3 => crypto.CURVE_P521,
            else => return false,
        };
        key.ec_x = x;
        key.ec_y = y;
        return x.len > 0 and y.len > 0;
    }
    if (kty == 1) {
        if (crv != 6 or x.len != 32) return false;
        key.kind = 1;
        key.ed_key = x;
        return true;
    }
    if (kty == 3) {
        key.kind = 3;
        key.rsa_n = x;
        key.rsa_e = y;
        return x.len > 0 and y.len > 0;
    }
    return false;
}
fn cborEncodeHead(out: *abi.Buf, major: u8, arg: u64) c_int {
    if (arg < 24) return if_buf_append_char(out, (major << 5) | @as(u8, @truncate(arg)));
    if (arg <= 0xFF) {
        var bytes: [2]u8 = .{ (major << 5) | 24, @truncate(arg) };
        return if_buf_append(out, &bytes, 2);
    }
    if (arg <= 0xFFFF) {
        var bytes: [3]u8 = .{ (major << 5) | 25, @truncate(arg >> 8), @truncate(arg) };
        return if_buf_append(out, &bytes, 3);
    }
    if (arg <= 0xFFFFFFFF) {
        var bytes: [5]u8 = .{ (major << 5) | 26, @truncate(arg >> 24), @truncate(arg >> 16), @truncate(arg >> 8), @truncate(arg) };
        return if_buf_append(out, &bytes, 5);
    }
    var bytes: [9]u8 = undefined;
    bytes[0] = (major << 5) | 27;
    var i: usize = 0;
    while (i < 8) : (i += 1) bytes[1 + i] = @truncate(arg >> @intCast(56 - i * 8));
    return if_buf_append(out, &bytes, 9);
}
fn cborEncodeBytes(out: *abi.Buf, data: []const u8) c_int {
    var rc = cborEncodeHead(out, 2, data.len);
    if (rc == abi.OK) rc = bufStr(out, data);
    return rc;
}
fn coseVerifyWithKey(alg: i64, key: *const CoseKey, sig_structure: []const u8, signature: []const u8) bool {
    var digest: [64]u8 = undefined;
    switch (alg) {
        -7, -9, -35, -51, -36, -52 => {
            if (key.kind != 2) return false;
            const want_curve: u8 = if (alg == -7 or alg == -9) crypto.CURVE_P256 else if (alg == -35 or alg == -51) crypto.CURVE_P384 else crypto.CURVE_P521;
            if (key.curve != want_curve) return false;
            const hash_alg: u8 = if (alg == -7 or alg == -9) crypto.HASH_SHA256 else if (alg == -35 or alg == -51) crypto.HASH_SHA384 else crypto.HASH_SHA512;
            crypto.hashOnce(hash_alg, sig_structure.ptr, sig_structure.len, &digest);
            const digest_len = crypto.hashLen(hash_alg);
            if (signature.len % 2 != 0 or signature.len == 0) return false;
            const half = signature.len / 2;
            var der: [160]u8 = undefined;
            var dn: usize = 0;
            const parts = [2][]const u8{ signature[0..half], signature[half..] };
            var body: [144]u8 = undefined;
            var bn: usize = 0;
            for (parts) |part| {
                var v = part;
                while (v.len > 1 and v[0] == 0) v = v[1..];
                const pad: usize = if (v.len > 0 and v[0] & 0x80 != 0) 1 else 0;
                if (bn + 2 + pad + v.len > body.len) return false;
                body[bn] = 0x02;
                body[bn + 1] = @truncate(pad + v.len);
                bn += 2;
                if (pad > 0) {
                    body[bn] = 0;
                    bn += 1;
                }
                _ = c.memcpy(body[bn..].ptr, v.ptr, v.len);
                bn += v.len;
            }
            der[dn] = 0x30;
            dn += 1;
            if (bn < 128) {
                der[dn] = @truncate(bn);
                dn += 1;
            } else {
                der[dn] = 0x81;
                der[dn + 1] = @truncate(bn);
                dn += 2;
            }
            _ = c.memcpy(der[dn..].ptr, &body, bn);
            dn += bn;
            if (key.ec_point.len > 0) {
                return crypto.ecdsaVerifyDer(key.curve, key.ec_point.ptr, key.ec_point.len, &digest, digest_len, &der, dn);
            }
            var point: [133]u8 = undefined;
            if (1 + key.ec_x.len + key.ec_y.len > point.len) return false;
            point[0] = 4;
            _ = c.memcpy(point[1..].ptr, key.ec_x.ptr, key.ec_x.len);
            _ = c.memcpy(point[1 + key.ec_x.len ..].ptr, key.ec_y.ptr, key.ec_y.len);
            return crypto.ecdsaVerifyDer(key.curve, &point, 1 + key.ec_x.len + key.ec_y.len, &digest, digest_len, &der, dn);
        },
        -8 => {
            if (key.kind != 1 or signature.len != 64) return false;
            return crypto.ed25519Verify(key.ed_key.ptr, sig_structure.ptr, sig_structure.len, signature.ptr);
        },
        -257, -258, -259, -37, -38, -39 => {
            if (key.kind != 3) return false;
            const hash_alg: u8 = switch (alg) {
                -257, -37 => crypto.HASH_SHA256,
                -258, -38 => crypto.HASH_SHA384,
                else => crypto.HASH_SHA512,
            };
            crypto.hashOnce(hash_alg, sig_structure.ptr, sig_structure.len, &digest);
            const digest_len = crypto.hashLen(hash_alg);
            if (alg <= -37 and alg >= -39) {
                return crypto.rsaPssVerify(hash_alg, hash_alg, @intCast(digest_len), key.rsa_n.ptr, key.rsa_n.len, key.rsa_e.ptr, key.rsa_e.len, &digest, digest_len, signature.ptr, signature.len);
            }
            return crypto.rsaPkcs1Verify(hash_alg, key.rsa_n.ptr, key.rsa_n.len, key.rsa_e.ptr, key.rsa_e.len, &digest, digest_len, signature.ptr, signature.len);
        },
        else => return false,
    }
}
fn coseVerifyAttempt(alg: i64, supplied_key: ?*const CoseKey, x5chain: [8][]const u8, x5chain_count: usize, context: []const u8, body_protected: []const u8, signer_protected: ?[]const u8, payload: []const u8, signature: []const u8) bool {
    var attempt: usize = 0;
    while (attempt < 2) : (attempt += 1) {
        var structure: abi.Buf = undefined;
        if_buf_init(&structure);
        defer if_buf_free(&structure);
        var rc = cborEncodeHead(&structure, 4, if (signer_protected != null) 5 else 4);
        if (rc == abi.OK) rc = cborEncodeHead(&structure, 3, context.len);
        if (rc == abi.OK) rc = bufStr(&structure, context);
        if (rc == abi.OK) rc = cborEncodeBytes(&structure, body_protected);
        if (rc == abi.OK and signer_protected != null) rc = cborEncodeBytes(&structure, signer_protected.?);
        if (rc == abi.OK) {
            if (attempt == 0) {
                rc = if_buf_append_char(&structure, 0xF6);
            } else {
                rc = cborEncodeBytes(&structure, "");
            }
        }
        if (rc == abi.OK) rc = cborEncodeBytes(&structure, payload);
        if (rc != abi.OK) return false;
        const structure_s: []const u8 = if (structure.data) |d| d[0..structure.len] else "";
        if (supplied_key) |sk| {
            if (coseVerifyWithKey(alg, sk, structure_s, signature)) return true;
        } else {
            var ci: usize = 0;
            while (ci < x5chain_count and ci < 8) : (ci += 1) {
                var key = CoseKey{};
                if (coseKeyFromCert(x5chain[ci], &key) and coseVerifyWithKey(alg, &key, structure_s, signature)) return true;
            }
        }
    }
    return false;
}
const CoseResult = struct {
    is_sign1: bool = false,
    alg: i64 = 0,
    kid: []const u8 = "",
    payload_len: usize = 0,
    detached: bool = false,
    signers: usize = 0,
    signers_valid: usize = 0,
    x5chain_count: usize = 0,
    x5chain: [8][]const u8 = @splat(""),
};
fn coseVerifyCore(data_in: []const u8, supplied_key: ?*const CoseKey, payload_override: ?[]const u8, result: *CoseResult) c_int {
    var data = data_in;
    var head = cborHead(data, 0) orelse return abi.ERR_PARSE;
    if (head.major == 6) {
        const inner = head.len;
        data = data[inner..];
        head = cborHead(data, 0) orelse return abi.ERR_PARSE;
    }
    if (head.major != 4 or head.arg != 4) return abi.ERR_PARSE;
    var pos = head.len;
    const protected_bytes = cborBytesAt(data, pos) orelse return abi.ERR_PARSE;
    pos = cborSkip(data, pos) orelse return abi.ERR_PARSE;
    const unprotected_pos = pos;
    pos = cborSkip(data, pos) orelse return abi.ERR_PARSE;
    var payload: []const u8 = "";
    var detached = false;
    const payload_head = cborHead(data, pos) orelse return abi.ERR_PARSE;
    if (payload_head.major == 2) {
        payload = cborBytesAt(data, pos) orelse return abi.ERR_PARSE;
    } else if (payload_head.major == 7) {
        detached = true;
        payload = payload_override orelse return abi.ERR_PARSE;
    } else return abi.ERR_PARSE;
    pos = cborSkip(data, pos) orelse return abi.ERR_PARSE;
    result.payload_len = payload.len;
    result.detached = detached;
    var body_header = CoseHeader{};
    coseParseHeaderMap(protected_bytes, &body_header);
    var unprot_header = CoseHeader{};
    coseParseHeaderMap(data[unprotected_pos..pos], &unprot_header);
    if (!body_header.has_alg and unprot_header.has_alg) body_header.alg = unprot_header.alg;
    if (body_header.kid.len == 0) body_header.kid = unprot_header.kid;
    if (body_header.x5chain_count == 0 and unprot_header.x5chain_count > 0) {
        body_header.x5chain_first = unprot_header.x5chain_first;
        body_header.x5chain_count = unprot_header.x5chain_count;
        body_header.x5chain_all = unprot_header.x5chain_all;
    }
    const sig_head = cborHead(data, pos) orelse return abi.ERR_PARSE;
    if (sig_head.major == 2) {
        result.is_sign1 = true;
        result.signers = 1;
        result.alg = body_header.alg;
        result.kid = body_header.kid;
        result.x5chain_count = body_header.x5chain_count;
        result.x5chain = body_header.x5chain_all;
        const signature = cborBytesAt(data, pos) orelse return abi.ERR_PARSE;
        if (supplied_key == null and body_header.x5chain_count == 0) return abi.ERR_NOT_FOUND;
        if (coseVerifyAttempt(body_header.alg, supplied_key, body_header.x5chain_all, body_header.x5chain_count, "Signature1", protected_bytes, null, payload, signature)) result.signers_valid = 1;
        return abi.OK;
    }
    if (sig_head.major != 4) return abi.ERR_PARSE;
    result.is_sign1 = false;
    result.signers = @intCast(sig_head.arg);
    var spos = pos + sig_head.len;
    var si: u64 = 0;
    while (si < sig_head.arg) : (si += 1) {
        const signer_head = cborHead(data, spos) orelse return abi.ERR_PARSE;
        if (signer_head.major != 4 or signer_head.arg != 3) return abi.ERR_PARSE;
        var p2 = spos + signer_head.len;
        const signer_protected = cborBytesAt(data, p2) orelse return abi.ERR_PARSE;
        p2 = cborSkip(data, p2) orelse return abi.ERR_PARSE;
        const signer_unprot_pos = p2;
        p2 = cborSkip(data, p2) orelse return abi.ERR_PARSE;
        const signature = cborBytesAt(data, p2) orelse return abi.ERR_PARSE;
        const signer_end = cborSkip(data, p2) orelse return abi.ERR_PARSE;
        var signer_header = CoseHeader{};
        coseParseHeaderMap(signer_protected, &signer_header);
        var signer_unprot = CoseHeader{};
        coseParseHeaderMap(data[signer_unprot_pos..p2], &signer_unprot);
        if (!signer_header.has_alg) signer_header.alg = if (signer_unprot.has_alg) signer_unprot.alg else body_header.alg;
        if (signer_header.kid.len == 0) signer_header.kid = signer_unprot.kid;
        if (signer_header.x5chain_count == 0 and signer_unprot.x5chain_count > 0) {
            signer_header.x5chain_first = signer_unprot.x5chain_first;
            signer_header.x5chain_count = signer_unprot.x5chain_count;
            signer_header.x5chain_all = signer_unprot.x5chain_all;
        }
        if (si == 0) {
            result.alg = signer_header.alg;
            result.kid = signer_header.kid;
            result.x5chain_count = signer_header.x5chain_count;
            result.x5chain = signer_header.x5chain_all;
        }
        var chain_all = signer_header.x5chain_all;
        var chain_count = signer_header.x5chain_count;
        if (chain_count == 0 and body_header.x5chain_count > 0) {
            chain_all = body_header.x5chain_all;
            chain_count = body_header.x5chain_count;
            if (result.x5chain_count == 0) {
                result.x5chain_count = body_header.x5chain_count;
                result.x5chain = body_header.x5chain_all;
            }
        }
        if (coseVerifyAttempt(signer_header.alg, supplied_key, chain_all, chain_count, "Signature", protected_bytes, signer_protected, payload, signature)) result.signers_valid += 1;
        spos = signer_end;
    }
    return abi.OK;
}
fn coseResultJson(result: *const CoseResult, out: *abi.Buf) c_int {
    var rc = if_buf_appendf(out, "{\"type\":\"%s\",\"alg\":%lld,\"payloadLen\":%zu,\"detached\":%s,\"signers\":%zu,\"signersValid\":%zu,\"valid\":%s,\"x5chainCount\":%zu,\"kid\":\"", if (result.is_sign1) @as([*:0]const u8, "COSE_Sign1") else "COSE_Sign", @as(c_longlong, result.alg), result.payload_len, if (result.detached) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), result.signers, result.signers_valid, if (result.signers > 0 and result.signers_valid == result.signers) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), result.x5chain_count);
    if (rc != abi.OK) return rc;
    const hexd = "0123456789abcdef";
    for (result.kid) |byte| {
        var pair: [2]u8 = .{ hexd[byte >> 4], hexd[byte & 15] };
        rc = if_buf_append(out, &pair, 2);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_str(out, "\"}");
}
export fn if_ext_cose_verify(cose: ?[*]const u8, cose_len: usize, spki_der: ?[*]const u8, spki_len: usize, out_json: ?*abi.Buf) callconv(.c) c_int {
    const data = (cose orelse return abi.ERR_INVALID)[0..cose_len];
    const out = out_json orelse return abi.ERR_INVALID;
    var key = CoseKey{};
    var key_ptr: ?*const CoseKey = null;
    if (spki_der) |spki| {
        if (!coseKeyFromSpki(spki[0..spki_len], &key)) return abi.ERR_PARSE;
        key_ptr = &key;
    }
    var result = CoseResult{};
    const rc = coseVerifyCore(data, key_ptr, null, &result);
    if (rc != abi.OK) return rc;
    return coseResultJson(&result, out);
}
export fn if_ext_cose_key_verify(cose: ?[*]const u8, cose_len: usize, cose_key: ?[*]const u8, cose_key_len: usize, out_json: ?*abi.Buf) callconv(.c) c_int {
    const data = (cose orelse return abi.ERR_INVALID)[0..cose_len];
    const key_data = (cose_key orelse return abi.ERR_INVALID)[0..cose_key_len];
    const out = out_json orelse return abi.ERR_INVALID;
    var key = CoseKey{};
    if (!coseKeyFromCoseKey(key_data, &key)) return abi.ERR_PARSE;
    var result = CoseResult{};
    const rc = coseVerifyCore(data, &key, null, &result);
    if (rc != abi.OK) return rc;
    return coseResultJson(&result, out);
}
export fn if_ext_package_cose_verify(path: ?[*:0]const u8, anchors_pem: ?[*]const u8, anchors_len: usize, now_unix: i64, out_json: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const pth = path orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    var rc = readFile(pth, &data, 256 * 1024 * 1024);
    if (rc != abi.OK) return rc;
    const bytes: []const u8 = if (data.data) |d| d[0..data.len] else "";
    if (bytes.len < 4 or !(bytes[0] == 'P' and bytes[1] == 'K')) return abi.ERR_UNSUPPORTED;
    var sig: abi.Buf = undefined;
    if_buf_init(&sig);
    defer if_buf_free(&sig);
    rc = zipFindEntryCi(bytes, "META-INF/cose.sig", true, &sig);
    if (rc != abi.OK) {
        abi.setErr(err, errcap, "no META-INF/cose.sig in package");
        return rc;
    }
    var manifest: abi.Buf = undefined;
    if_buf_init(&manifest);
    defer if_buf_free(&manifest);
    rc = zipFindEntryCi(bytes, "META-INF/cose.manifest", true, &manifest);
    if (rc != abi.OK) {
        abi.setErr(err, errcap, "no META-INF/cose.manifest in package");
        return rc;
    }
    const sig_s: []const u8 = if (sig.data) |d| d[0..sig.len] else "";
    const manifest_s: []const u8 = if (manifest.data) |d| d[0..manifest.len] else "";
    var result = CoseResult{};
    rc = coseVerifyCore(sig_s, null, manifest_s, &result);
    if (rc != abi.OK) return rc;
    var trusted: ?bool = null;
    if (anchors_pem != null and anchors_len > 0) {
        trusted = false;
        if (result.x5chain_count > 0) {
            var pem: abi.Buf = undefined;
            if_buf_init(&pem);
            defer if_buf_free(&pem);
            var i: usize = 0;
            while (i < result.x5chain_count and i < 8) : (i += 1) {
                if (if_buf_append_str(&pem, "-----BEGIN CERTIFICATE-----\n") != abi.OK) return abi.ERR_OOM;
                if (base64Encode(&pem, result.x5chain[i]) != abi.OK) return abi.ERR_OOM;
                if (if_buf_append_str(&pem, "\n-----END CERTIFICATE-----\n") != abi.OK) return abi.ERR_OOM;
            }
            trusted = if_x509_verify_pem(pem.data, pem.len, anchors_pem, anchors_len, null, now_unix, err, errcap) == abi.OK;
        }
    }
    rc = coseResultJson(&result, out);
    if (rc != abi.OK) return rc;
    if (out.len > 0) out.len -= 1;
    return if_buf_appendf(out, ",\"trusted\":%s}", if (trusted == null) @as([*:0]const u8, "null") else if (trusted.?) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"));
}
fn protoVarint(data: []const u8, pos: *usize) ?u64 {
    var value: u64 = 0;
    var shift: u6 = 0;
    while (pos.* < data.len) {
        const byte = data[pos.*];
        pos.* += 1;
        value |= @as(u64, byte & 0x7F) << shift;
        if (byte & 0x80 == 0) return value;
        shift += 7;
        if (shift >= 64) return null;
    }
    return null;
}
fn rsaSha1Verify(key: *const CoseKey, digest: []const u8, signature: []const u8) bool {
    if (digest.len != 20 or signature.len != key.rsa_n.len or key.rsa_n.len > 1024 or key.rsa_n.len < 62) return false;
    var em: [1024]u8 = undefined;
    if (!crypto.rsaPublicOp(key.rsa_n.ptr, key.rsa_n.len, key.rsa_e.ptr, key.rsa_e.len, signature.ptr, signature.len, &em)) return false;
    const prefix = "\x30\x21\x30\x09\x06\x05\x2b\x0e\x03\x02\x1a\x05\x00\x04\x14";
    const tail_len = prefix.len + 20;
    if (em[0] != 0 or em[1] != 1) return false;
    var i: usize = 2;
    while (i < key.rsa_n.len - tail_len - 1) : (i += 1) {
        if (em[i] != 0xFF) return false;
    }
    if (em[i] != 0) return false;
    if (!eq(em[i + 1 .. i + 1 + prefix.len], prefix)) return false;
    return eq(em[i + 1 + prefix.len .. key.rsa_n.len], digest);
}
export fn if_ext_crx_verify(path: ?[*:0]const u8, out_json: ?*abi.Buf) callconv(.c) c_int {
    const pth = path orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    const rc = readFile(pth, &data, 256 * 1024 * 1024);
    if (rc != abi.OK) return rc;
    const bytes: []const u8 = if (data.data) |d| d[0..data.len] else "";
    if (bytes.len < 16 or !eq(bytes[0..4], "Cr24")) return abi.ERR_PARSE;
    const version = readU32le(bytes, 4);
    const hexd = "0123456789abcdef";
    if (version == 2) {
        const pubkey_len = readU32le(bytes, 8);
        const sig_len = readU32le(bytes, 12);
        if (16 + pubkey_len + sig_len > bytes.len) return abi.ERR_PARSE;
        const spki = bytes[16 .. 16 + pubkey_len];
        const signature = bytes[16 + pubkey_len .. 16 + pubkey_len + sig_len];
        const zip_bytes = bytes[16 + pubkey_len + sig_len ..];
        var key = CoseKey{};
        if (!coseKeyFromSpki(spki, &key) or key.kind != 3) return abi.ERR_PARSE;
        var digest: [20]u8 = undefined;
        crypto.sha1(zip_bytes.ptr, zip_bytes.len, &digest);
        const valid = rsaSha1Verify(&key, &digest, signature);
        var id_hash: [32]u8 = undefined;
        crypto.hashOnce(crypto.HASH_SHA256, spki.ptr, spki.len, &id_hash);
        var id_hex: [33]u8 = @splat(0);
        var i: usize = 0;
        while (i < 16) : (i += 1) {
            id_hex[i * 2] = hexd[id_hash[i] >> 4];
            id_hex[i * 2 + 1] = hexd[id_hash[i] & 15];
        }
        return if_buf_appendf(out, "{\"format\":\"crx2\",\"version\":2,\"zipOffset\":%zu,\"crxId\":\"%s\",\"proofs\":[{\"alg\":\"sha1WithRsa\",\"developer\":true,\"signatureValid\":%s}],\"valid\":%s}", 16 + pubkey_len + sig_len, @as([*:0]const u8, @ptrCast(&id_hex)), if (valid) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (valid) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"));
    }
    if (version != 3) return abi.ERR_UNSUPPORTED;
    const header_len = readU32le(bytes, 8);
    if (12 + header_len > bytes.len) return abi.ERR_PARSE;
    const header = bytes[12 .. 12 + header_len];
    const zip_bytes = bytes[12 + header_len ..];
    var signed_header: []const u8 = "";
    var crx_id: []const u8 = "";
    const Proof = struct { is_rsa: bool, spki: []const u8, signature: []const u8 };
    var proofs: [8]Proof = undefined;
    var proof_count: usize = 0;
    var pos: usize = 0;
    while (pos < header.len) {
        const tag = protoVarint(header, &pos) orelse return abi.ERR_PARSE;
        const field = tag >> 3;
        const wire = tag & 7;
        if (wire != 2) return abi.ERR_PARSE;
        const len = protoVarint(header, &pos) orelse return abi.ERR_PARSE;
        if (len > header.len or pos + @as(usize, @intCast(len)) > header.len) return abi.ERR_PARSE;
        const value = header[pos .. pos + @as(usize, @intCast(len))];
        pos += @intCast(len);
        if (field == 10000) {
            signed_header = value;
            var sp: usize = 0;
            while (sp < value.len) {
                const stag = protoVarint(value, &sp) orelse break;
                const slen = protoVarint(value, &sp) orelse break;
                if (slen > value.len or sp + @as(usize, @intCast(slen)) > value.len) break;
                if (stag >> 3 == 1) crx_id = value[sp .. sp + @as(usize, @intCast(slen))];
                sp += @intCast(slen);
            }
        } else if (field == 2 or field == 3) {
            var pubkey: []const u8 = "";
            var signature: []const u8 = "";
            var pp: usize = 0;
            while (pp < value.len) {
                const ptag = protoVarint(value, &pp) orelse break;
                const plen = protoVarint(value, &pp) orelse break;
                if (plen > value.len or pp + @as(usize, @intCast(plen)) > value.len) break;
                const pvalue = value[pp .. pp + @as(usize, @intCast(plen))];
                if (ptag >> 3 == 1) pubkey = pvalue;
                if (ptag >> 3 == 2) signature = pvalue;
                pp += @intCast(plen);
            }
            if (proof_count < 8 and pubkey.len > 0 and signature.len > 0) {
                proofs[proof_count] = .{ .is_rsa = field == 2, .spki = pubkey, .signature = signature };
                proof_count += 1;
            }
        }
    }
    if (signed_header.len == 0 or crx_id.len != 16 or proof_count == 0) return abi.ERR_PARSE;
    var signed_msg: abi.Buf = undefined;
    if_buf_init(&signed_msg);
    defer if_buf_free(&signed_msg);
    if (bufStr(&signed_msg, "CRX3 SignedData\x00") != abi.OK) return abi.ERR_OOM;
    var len_bytes: [4]u8 = .{ @truncate(signed_header.len), @truncate(signed_header.len >> 8), @truncate(signed_header.len >> 16), @truncate(signed_header.len >> 24) };
    if (if_buf_append(&signed_msg, &len_bytes, 4) != abi.OK) return abi.ERR_OOM;
    if (bufStr(&signed_msg, signed_header) != abi.OK) return abi.ERR_OOM;
    if (bufStr(&signed_msg, zip_bytes) != abi.OK) return abi.ERR_OOM;
    const signed_s: []const u8 = if (signed_msg.data) |d| d[0..signed_msg.len] else "";
    var digest: [32]u8 = undefined;
    crypto.hashOnce(crypto.HASH_SHA256, signed_s.ptr, signed_s.len, &digest);
    var id_hex: [33]u8 = @splat(0);
    var i: usize = 0;
    while (i < 16) : (i += 1) {
        id_hex[i * 2] = hexd[crx_id[i] >> 4];
        id_hex[i * 2 + 1] = hexd[crx_id[i] & 15];
    }
    var out_rc = if_buf_appendf(out, "{\"format\":\"crx3\",\"version\":3,\"zipOffset\":%zu,\"crxId\":\"%s\",\"proofs\":[", 12 + header_len, @as([*:0]const u8, @ptrCast(&id_hex)));
    if (out_rc != abi.OK) return out_rc;
    var all_valid = true;
    var any_developer = false;
    i = 0;
    while (i < proof_count) : (i += 1) {
        const proof = proofs[i];
        var key = CoseKey{};
        var valid = false;
        if (coseKeyFromSpki(proof.spki, &key)) {
            if (proof.is_rsa and key.kind == 3) {
                valid = crypto.rsaPkcs1Verify(crypto.HASH_SHA256, key.rsa_n.ptr, key.rsa_n.len, key.rsa_e.ptr, key.rsa_e.len, &digest, 32, proof.signature.ptr, proof.signature.len);
            } else if (!proof.is_rsa and key.kind == 2) {
                valid = crypto.ecdsaVerifyDer(key.curve, key.ec_point.ptr, key.ec_point.len, &digest, 32, proof.signature.ptr, proof.signature.len);
            }
        }
        var key_hash: [32]u8 = undefined;
        crypto.hashOnce(crypto.HASH_SHA256, proof.spki.ptr, proof.spki.len, &key_hash);
        const developer = eq(key_hash[0..16], crx_id);
        if (developer) any_developer = true;
        if (!valid) all_valid = false;
        if (i > 0) out_rc = if_buf_append_char(out, ',');
        if (out_rc == abi.OK) out_rc = if_buf_appendf(out, "{\"alg\":\"%s\",\"developer\":%s,\"signatureValid\":%s}", if (proof.is_rsa) @as([*:0]const u8, "sha256WithRsa") else @as([*:0]const u8, "sha256WithEcdsa"), if (developer) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (valid) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"));
        if (out_rc != abi.OK) return out_rc;
    }
    return if_buf_appendf(out, "],\"hasDeveloperProof\":%s,\"valid\":%s}", if (any_developer) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (all_valid and any_developer) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"));
}
export fn if_ext_package_signer_info(path: ?[*:0]const u8, out_json: ?*abi.Buf) callconv(.c) c_int {
    const pth = path orelse return abi.ERR_INVALID;
    const out = out_json orelse return abi.ERR_INVALID;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    const rc = readFile(pth, &data, 256 * 1024 * 1024);
    if (rc != abi.OK) return rc;
    const bytes: []const u8 = if (data.data) |d| d[0..data.len] else "";
    if (bytes.len >= 4 and eq(bytes[0..4], "Cr24")) {
        const version = if (bytes.len >= 8) readU32le(bytes, 4) else 0;
        return if_buf_appendf(out, "{\"format\":\"crx\",\"version\":%zu,\"certificateChain\":false,\"publisherKey\":true}", version);
    }
    if (bytes.len >= 4 and eq(bytes[0..4], "xar!")) {
        return if_buf_append_str(out, "{\"format\":\"xar\",\"certificateChain\":true,\"publisherKey\":false}");
    }
    if (bytes.len >= 4 and bytes[0] == 'P' and bytes[1] == 'K') {
        var probe: abi.Buf = undefined;
        if_buf_init(&probe);
        defer if_buf_free(&probe);
        const has_pkcs7 = zipFindSigner(bytes, &probe) == abi.OK;
        if_buf_free(&probe);
        if_buf_init(&probe);
        const has_cose_sig = zipFindEntryCi(bytes, "META-INF/cose.sig", true, &probe) == abi.OK;
        if_buf_free(&probe);
        if_buf_init(&probe);
        const has_cose_manifest = zipFindEntryCi(bytes, "META-INF/cose.manifest", true, &probe) == abi.OK;
        return if_buf_appendf(out, "{\"format\":\"zip\",\"pkcs7Signer\":%s,\"coseSig\":%s,\"coseManifest\":%s,\"certificateChain\":%s}", if (has_pkcs7) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (has_cose_sig) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (has_cose_manifest) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (has_pkcs7) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"));
    }
    return abi.ERR_UNSUPPORTED;
}

fn deepNowMs() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    _ = c.clock_gettime(0, &ts);
    if (ts.sec > 9223372036854775) return 9223372036854775807;
    if (ts.sec < -9223372036854775) return -9223372036854775808;
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
}
const InjectionEntry = struct {
    phase: i64 = 2,
    index: i64 = 0,
    node: *const abi.Json,
};
const WarTokenEntry = struct {
    digest: [32]u8 = @splat(0),
    ext_dir: ?[*:0]u8 = null,
    caller: ?[*:0]u8 = null,
    resource_glob: ?[*:0]u8 = null,
    expires_ms: i64 = 0,
    single_use: bool = false,
    used: bool = false,
};
var war_tokens: [1024]WarTokenEntry = @splat(.{});
fn warTokenDigest(token: []const u8, ext_dir: []const u8, caller: []const u8, out: *[32]u8) void {
    var hasher = crypto.Sha256.init();
    const parts = [_][]const u8{ token, ext_dir, caller };
    for (parts) |part| {
        var len_buf: [8]u8 = undefined;
        var n: u64 = @intCast(part.len);
        for (&len_buf) |*byte| {
            byte.* = @intCast(n & 0xff);
            n >>= 8;
        }
        hasher.update(&len_buf, len_buf.len);
        if (part.len > 0) hasher.update(part.ptr, part.len);
    }
    hasher.final(out);
}
fn warTokenDigestEq(a: *const [32]u8, b: *const [32]u8) bool {
    var diff: u8 = 0;
    for (a, 0..) |byte, i| diff |= byte ^ b[i];
    return diff == 0;
}
fn warTokenClear(entry: *WarTokenEntry) void {
    c.free(entry.ext_dir);
    c.free(entry.caller);
    c.free(entry.resource_glob);
    entry.* = .{};
}
fn warTokenPrune(now: i64) void {
    for (&war_tokens) |*entry| {
        if (entry.used and entry.expires_ms > 0 and now >= entry.expires_ms) warTokenClear(entry);
    }
}
fn compatHasKey(root: ?*abi.Json, key: [*:0]const u8) bool {
    return if_json_get(root, key) != null;
}
fn compatListHas(root: ?*abi.Json, key: [*:0]const u8, value: []const u8) bool {
    const node = if_json_get(root, key) orelse return false;
    if (node.type != json_array or node.items == null) return false;
    var i: usize = 0;
    while (i < node.len) : (i += 1) {
        const item = node.items.?[i];
        if (item.type == json_str and eq(abi.sliceZ(item.string), value)) return true;
    }
    return false;
}
fn compatListHasHostPattern(root: ?*abi.Json, key: [*:0]const u8) bool {
    const node = if_json_get(root, key) orelse return false;
    if (node.type != json_array or node.items == null) return false;
    var i: usize = 0;
    while (i < node.len) : (i += 1) {
        const item = node.items.?[i];
        if (item.type == json_str and indexOf(abi.sliceZ(item.string), "://") != null) return true;
    }
    return false;
}
