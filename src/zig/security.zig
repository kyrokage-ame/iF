const abi = @import("abi.zig");
extern fn if_registrable_domain_ex(host: ?[*:0]const u8, include_private: bool, out: ?*abi.Buf) c_int;
const c = abi.c;

extern fn if_arena_new(block_size: usize) ?*abi.Arena;
extern fn if_arena_destroy(a: ?*abi.Arena) void;
extern fn if_arena_alloc(a: ?*abi.Arena, size: usize, alignment: usize) ?*anyopaque;
extern fn if_arena_alloc_zero(a: ?*abi.Arena, size: usize, alignment: usize) ?*anyopaque;
extern fn if_arena_strndup(a: ?*abi.Arena, s: [*]const u8, n: usize) ?[*:0]u8;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;
extern fn if_url_parse(arena: ?*abi.Arena, input: ?[*:0]const u8, out: *abi.Url) c_int;
extern fn if_url_resolve(arena: ?*abi.Arena, base: ?[*:0]const u8, rel: ?[*:0]const u8, out: *?[*:0]u8) c_int;
extern fn if_url_same_origin(a: ?[*:0]const u8, b: ?[*:0]const u8) bool;
extern fn if_url_default_port(scheme: ?[*:0]const u8) c_int;

const Directive = extern struct {
    name: ?[*:0]u8,
    sources: ?[*]?[*:0]u8,
    source_len: usize,
};

const CspInternal = extern struct {
    arena: ?*abi.Arena,
    directives: ?[*]Directive,
    directive_len: usize,
    directive_cap: usize,
    invalid: bool = false,
    next: ?*CspInternal = null,
};
fn cspHead(csp_in: ?*const abi.Csp) ?*const CspInternal {
    const raw = csp_in orelse return null;
    return @ptrCast(@alignCast(raw));
}
fn cspInvalid(csp_in: ?*const abi.Csp) bool {
    var cur = cspHead(csp_in);
    var steps: usize = 0;
    while (cur) |csp| : (cur = csp.next) {
        steps += 1;
        if (steps > 64) return true;
        if (csp.invalid) return true;
    }
    return false;
}
fn cspChainTooLong(csp_in: ?*const abi.Csp) bool {
    var cur = cspHead(csp_in);
    var steps: usize = 0;
    while (cur) |csp| : (cur = csp.next) {
        steps += 1;
        if (steps > 64) return true;
    }
    return false;
}
fn ctEqSlice(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    if (a.len == 0) return true;
    return if_ct_equal(a.ptr, b.ptr, a.len);
}

fn lower(ch: u8) u8 {
    if (ch >= 'A' and ch <= 'Z') return ch + 32;
    return ch;
}

fn isAlpha(ch: u8) bool {
    return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z');
}

fn isAlnum(ch: u8) bool {
    return isAlpha(ch) or (ch >= '0' and ch <= '9');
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

fn ciEqSliceZ(a: []const u8, b: ?[*:0]const u8) bool {
    const p = b orelse return false;
    return ciEqSlice(a, abi.sliceZ(p));
}

fn eqSlice(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    if (a.len == 0) return true;
    return c.memcmp(a.ptr, b.ptr, a.len) == 0;
}

fn trimSlice(v: []const u8) []const u8 {
    var out = v;
    while (out.len > 0 and (out[0] == ' ' or out[0] == '\t' or out[0] == '\r' or out[0] == '\n')) out = out[1..];
    while (out.len > 0 and (out[out.len - 1] == ' ' or out[out.len - 1] == '\t' or out[out.len - 1] == '\r' or out[out.len - 1] == '\n')) out = out[0 .. out.len - 1];
    return out;
}

fn indexOf(hay: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0) return 0;
    if (hay.len < needle.len) return null;
    var i: usize = 0;
    while (i + needle.len <= hay.len) {
        const hit = c.memchr(hay.ptr + i, needle[0], hay.len - needle.len + 1 - i) orelse return null;
        i = @intFromPtr(hit) - @intFromPtr(hay.ptr);
        if (c.memcmp(hay.ptr + i, needle.ptr, needle.len) == 0) return i;
        i += 1;
    }
    return null;
}

fn arenaLowerDupN(arena: ?*abi.Arena, s: [*]const u8, n: usize) ?[*:0]u8 {
    const p = if_arena_strndup(arena, s, n) orelse return null;
    var i: usize = 0;
    while (p[i] != 0) : (i += 1) p[i] = lower(p[i]);
    return p;
}

fn findDirective(csp: *const CspInternal, name: [*:0]const u8) ?*const Directive {
    const dirs = csp.directives orelse return null;
    var i: usize = 0;
    while (i < csp.directive_len) : (i += 1) {
        if (ciEqZ(dirs[i].name, name)) return &dirs[i];
    }
    return null;
}

fn cspParseOne(arena: ?*abi.Arena, text: []const u8, csp: *CspInternal) c_int {
    var pos: usize = 0;
    while (pos < text.len) {
        while (pos < text.len and (text[pos] == ';' or text[pos] == ' ' or text[pos] == '\t' or text[pos] == '\r' or text[pos] == '\n')) pos += 1;
        if (pos >= text.len) break;
        const seg_start = pos;
        while (pos < text.len and text[pos] != ';') pos += 1;
        const seg_end = pos;
        var q = seg_start;
        var name: ?[*:0]u8 = null;
        var sources: ?[*]?[*:0]u8 = null;
        var source_len: usize = 0;
        var source_cap: usize = 0;
        while (q < seg_end) {
            while (q < seg_end and (text[q] == ' ' or text[q] == '\t' or text[q] == '\r' or text[q] == '\n' or text[q] == ',')) q += 1;
            if (q >= seg_end) break;
            const tok_start = q;
            while (q < seg_end and text[q] != ' ' and text[q] != '\t' and text[q] != '\r' and text[q] != '\n' and text[q] != ',') q += 1;
            const tok_len = q - tok_start;
            if (tok_len > 16 * 1024) {
                csp.invalid = true;
                if (name == null) break;
                continue;
            }
            if (name == null) {
                name = arenaLowerDupN(arena, text.ptr + tok_start, tok_len);
                if (name == null) return abi.ERR_OOM;
                if (findDirective(csp, name.?) != null) {
                    q = seg_end;
                    break;
                }
            } else {
                if (source_len >= 4096) {
                    csp.invalid = true;
                    continue;
                }
                if (source_len == source_cap) {
                    const next_cap: usize = if (source_cap != 0) source_cap * 2 else 8;
                    const mem = if_arena_alloc(arena, next_cap * @sizeOf(?[*:0]u8), @alignOf(?[*:0]u8)) orelse return abi.ERR_OOM;
                    const next: [*]?[*:0]u8 = @ptrCast(@alignCast(mem));
                    if (sources) |old| _ = c.memcpy(@ptrCast(next), @ptrCast(old), source_len * @sizeOf(?[*:0]u8));
                    sources = next;
                    source_cap = next_cap;
                }
                const arr = sources orelse return abi.ERR_OOM;
                arr[source_len] = if_arena_strndup(arena, text.ptr + tok_start, tok_len);
                if (arr[source_len] == null) return abi.ERR_OOM;
                source_len += 1;
            }
        }
        if (csp.directive_len >= 128) {
            csp.invalid = true;
            break;
        }
        const dir_name = name orelse continue;
        var name_ok = dir_name[0] != 0;
        var ni: usize = 0;
        while (dir_name[ni] != 0) : (ni += 1) {
            if (!(isAlnum(dir_name[ni]) or dir_name[ni] == '-')) name_ok = false;
        }
        if (!name_ok) {
            csp.invalid = true;
            continue;
        }
        if (findDirective(csp, dir_name) != null) continue;
        if (csp.directive_len == csp.directive_cap) {
            const next_cap: usize = if (csp.directive_cap != 0) csp.directive_cap * 2 else 8;
            const mem = if_arena_alloc(arena, next_cap * @sizeOf(Directive), @alignOf(Directive)) orelse return abi.ERR_OOM;
            const next: [*]Directive = @ptrCast(@alignCast(mem));
            if (csp.directives) |old| _ = c.memcpy(@ptrCast(next), @ptrCast(old), csp.directive_len * @sizeOf(Directive));
            csp.directives = next;
            csp.directive_cap = next_cap;
        }
        const dirs = csp.directives orelse return abi.ERR_OOM;
        dirs[csp.directive_len].name = dir_name;
        dirs[csp.directive_len].sources = sources;
        dirs[csp.directive_len].source_len = source_len;
        csp.directive_len += 1;
    }
    return abi.OK;
}

export fn if_csp_parse(arena_in: ?*abi.Arena, header: ?[*:0]const u8, out: ?*?*abi.Csp) callconv(.c) c_int {
    const out_ptr = out orelse return abi.ERR_INVALID;
    out_ptr.* = null;
    var arena = arena_in;
    if (arena == null) {
        arena = if_arena_new(4096);
        if (arena == null) return abi.ERR_OOM;
    }
    const raw = if_arena_alloc_zero(arena, @sizeOf(CspInternal), @alignOf(CspInternal)) orelse return abi.ERR_OOM;
    const head: *CspInternal = @ptrCast(@alignCast(raw));
    head.arena = arena;
    out_ptr.* = @ptrCast(head);
    const header_ptr = header orelse return abi.OK;
    const header_len = abi.boundedLen(header_ptr, 1024 * 1024) orelse {
        head.invalid = true;
        return abi.ERR_INVALID;
    };
    const text = header_ptr[0..header_len];
    var tail = head;
    var policy_count: usize = 0;
    var seg_start: usize = 0;
    var i: usize = 0;
    var in_single = false;
    var in_double = false;
    while (i <= text.len) : (i += 1) {
        const at_end = i == text.len;
        const ch: u8 = if (at_end) ',' else text[i];
        if (!at_end and ch == '\'' and !in_double) in_single = !in_single;
        if (!at_end and ch == '"' and !in_single) in_double = !in_double;
        if (ch != ',' or in_single or in_double) continue;
        const seg = trimSlice(text[seg_start..i]);
        seg_start = i + 1;
        if (seg.len == 0) continue;
        policy_count += 1;
        if (policy_count > 32) {
            head.invalid = true;
            return abi.ERR_INVALID;
        }
        var node = head;
        if (policy_count > 1) {
            const nraw = if_arena_alloc_zero(arena, @sizeOf(CspInternal), @alignOf(CspInternal)) orelse return abi.ERR_OOM;
            node = @ptrCast(@alignCast(nraw));
            node.arena = arena;
            tail.next = node;
            tail = node;
        }
        const rc = cspParseOne(arena, seg, node);
        if (rc != abi.OK) return rc;
    }
    if (in_single or in_double) {
        head.invalid = true;
        return abi.ERR_INVALID;
    }
    return abi.OK;
}

fn effectiveDirective(csp: *const CspInternal, directive: [*:0]const u8) ?*const Directive {
    if (findDirective(csp, directive)) |found| return found;
    if (ciEqZ(directive, "worker-src")) {
        if (findDirective(csp, "child-src")) |found| return found;
        if (findDirective(csp, "script-src")) |found| return found;
    }
    if (ciEqZ(directive, "frame-src")) {
        if (findDirective(csp, "child-src")) |found| return found;
    }
    if (ciEqZ(directive, "script-src-elem") or ciEqZ(directive, "script-src-attr")) {
        if (findDirective(csp, "script-src")) |found| return found;
    }
    if (ciEqZ(directive, "style-src-elem") or ciEqZ(directive, "style-src-attr")) {
        if (findDirective(csp, "style-src")) |found| return found;
    }
    const no_fallback = [_][*:0]const u8{
        "default-src",   "frame-ancestors", "base-uri",                  "form-action",             "sandbox",
        "report-uri",    "report-to",       "upgrade-insecure-requests", "block-all-mixed-content", "require-trusted-types-for",
        "trusted-types",
    };
    for (no_fallback) |item| {
        if (ciEqZ(directive, item)) return null;
    }
    return findDirective(csp, "default-src");
}

fn hasScheme(url: []const u8) bool {
    if (url.len == 0 or !isAlpha(url[0])) return false;
    var i: usize = 1;
    while (i < url.len) : (i += 1) {
        if (url[i] == ':') return true;
        if (!(isAlnum(url[i]) or url[i] == '+' or url[i] == '-' or url[i] == '.')) return false;
    }
    return false;
}

fn schemeMatches(source_scheme: []const u8, url_scheme: ?[*:0]const u8) bool {
    const scheme = url_scheme orelse return false;
    if (ciEqSliceZ(source_scheme, scheme)) return true;
    if (ciEqSlice(source_scheme, "http") and ciEqZ(scheme, "https")) return true;
    if (ciEqSlice(source_scheme, "ws") and ciEqZ(scheme, "wss")) return true;
    return false;
}

fn hostMatches(pattern_in: []const u8, host: ?[*:0]const u8) bool {
    const host_ptr = host orelse return false;
    var host_slice = abi.sliceZ(host_ptr);
    var pattern = pattern_in;
    if (pattern.len > 2 and pattern[0] == '[' and pattern[pattern.len - 1] == ']') pattern = pattern[1 .. pattern.len - 1];
    if (host_slice.len > 2 and host_slice[0] == '[' and host_slice[host_slice.len - 1] == ']') host_slice = host_slice[1 .. host_slice.len - 1];
    if (pattern.len == 1 and pattern[0] == '*') return host_slice.len > 0;
    if (pattern.len > 2 and pattern[0] == '*' and pattern[1] == '.') {
        const suffix = pattern[1..];
        if (host_slice.len <= suffix.len) return false;
        return ciEqSlice(host_slice[host_slice.len - suffix.len ..], suffix);
    }
    return ciEqSlice(pattern, host_slice);
}

fn sourceMatchesUrl(source: [*:0]const u8, url: *const abi.Url, url_text: [*:0]const u8, page_url: ?[*:0]const u8) bool {
    const src = abi.sliceZ(source);
    if (src.len == 0) return false;
    if (src[0] == '\'') {
        if (ciEqSlice(src, "'self'")) {
            const page = page_url orelse return false;
            if (!hasScheme(abi.sliceZ(url_text))) return true;
            return if_url_same_origin(url_text, page);
        }
        return false;
    }
    if (ciEqSlice(src, "*")) {
        const scheme = url.scheme orelse return false;
        return ciEqZ(scheme, "http") or ciEqZ(scheme, "https") or ciEqZ(scheme, "ws") or ciEqZ(scheme, "wss") or ciEqZ(scheme, "ftp");
    }
    if (src[src.len - 1] == ':' and indexOf(src, "://") == null) {
        const scheme_len = src.len - 1;
        if (scheme_len >= 32) return false;
        return schemeMatches(src[0..scheme_len], url.scheme);
    }
    var rest = src;
    var have_scheme = false;
    if (indexOf(src, "://")) |sep| {
        if (sep >= 32) return false;
        if (!schemeMatches(src[0..sep], url.scheme)) return false;
        have_scheme = true;
        rest = src[sep + 3 ..];
    }
    if (!have_scheme) {
        if (page_url) |page| {
            const page_slice = abi.sliceZ(page);
            if (indexOf(page_slice, "://")) |sep| {
                if (sep < 32 and !schemeMatches(page_slice[0..sep], url.scheme)) return false;
            }
        }
    }
    const host_ptr = url.host orelse return false;
    if (host_ptr[0] == 0) return false;
    var host_end: usize = 0;
    if (rest.len > 0 and rest[0] == '[') {
        while (host_end < rest.len and rest[host_end] != ']') host_end += 1;
        if (host_end >= rest.len) return false;
        host_end += 1;
    } else {
        while (host_end < rest.len and rest[host_end] != '/' and rest[host_end] != ':') host_end += 1;
    }
    if (host_end == 0) return false;
    var path_start: ?usize = null;
    var saw_port = false;
    if (host_end < rest.len and rest[host_end] == ':') {
        saw_port = true;
        const port_start = host_end + 1;
        var port_end = port_start;
        while (port_end < rest.len and rest[port_end] != '/') port_end += 1;
        const port_slice = rest[port_start..port_end];
        if (!(port_slice.len == 1 and port_slice[0] == '*')) {
            if (port_slice.len == 0 or port_slice.len > 5) return false;
            var source_port: c_int = 0;
            for (port_slice) |ch| {
                if (ch < '0' or ch > '9') return false;
                source_port = source_port * 10 + @as(c_int, ch - '0');
            }
            if (source_port > 65535) return false;
            const url_port: c_int = if (url.port > 0) url.port else if_url_default_port(url.scheme);
            if (source_port != url_port) return false;
        }
        if (port_end < rest.len and rest[port_end] == '/') path_start = port_end;
    } else if (host_end < rest.len and rest[host_end] == '/') {
        path_start = host_end;
    }
    if (!saw_port) {
        const default_port = if_url_default_port(url.scheme);
        const effective_port: c_int = if (url.port > 0) url.port else default_port;
        if (default_port > 0 and effective_port != default_port) return false;
    }
    if (!hostMatches(rest[0..host_end], url.host)) return false;
    if (path_start) |ps| {
        const path_pattern = rest[ps..];
        if (path_pattern.len > 0 and !ciEqSlice(path_pattern, "/")) {
            var url_path: []const u8 = "/";
            if (url.path) |p| {
                if (p[0] != 0) url_path = abi.sliceZ(p);
            }
            if (path_pattern[path_pattern.len - 1] == '/') {
                if (url_path.len < path_pattern.len) return false;
                if (c.memcmp(url_path.ptr, path_pattern.ptr, path_pattern.len) != 0) return false;
            } else {
                if (!ciEqSlice(url_path, path_pattern) or c.memcmp(url_path.ptr, path_pattern.ptr, url_path.len) != 0) return false;
            }
        }
    }
    return true;
}

fn cspAllowsOne(csp: *const CspInternal, directive: ?[*:0]const u8, url: ?[*:0]const u8, page_url: ?[*:0]const u8) bool {
    if (csp.invalid) return false;
    const directive_ptr = directive orelse return false;
    const dir = effectiveDirective(csp, directive_ptr) orelse return true;
    if (dir.source_len == 0) return false;
    const sources = dir.sources orelse return false;
    var only_none = true;
    var i: usize = 0;
    while (i < dir.source_len) : (i += 1) {
        if (!ciEqZ(sources[i], "'none'")) only_none = false;
    }
    if (only_none) return false;
    const url_ptr = url orelse {
        if (dirHasAnyNonceOrHash(dir)) return false;
        var j: usize = 0;
        while (j < dir.source_len) : (j += 1) {
            if (ciEqZ(sources[j], "'unsafe-inline'")) return true;
        }
        return false;
    };
    const arena = if_arena_new(4096) orelse return false;
    defer if_arena_destroy(arena);
    var effective_url: [*:0]const u8 = url_ptr;
    if (!hasScheme(abi.sliceZ(url_ptr))) {
        if (page_url) |page| {
            var resolved: ?[*:0]u8 = null;
            if (if_url_resolve(arena, page, url_ptr, &resolved) == abi.OK) {
                if (resolved) |r| effective_url = r;
            }
        }
    }
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, effective_url, &parsed) != abi.OK) return false;
    const skipped = [_][*:0]const u8{
        "'none'",           "'unsafe-inline'", "'unsafe-eval'",      "'unsafe-hashes'",
        "'strict-dynamic'", "'report-sample'", "'wasm-unsafe-eval'",
    };
    i = 0;
    while (i < dir.source_len) : (i += 1) {
        const source = sources[i] orelse continue;
        var skip = false;
        for (skipped) |item| {
            if (ciEqZ(source, item)) skip = true;
        }
        if (skip) continue;
        if (source[0] == '\'' and source[1] != 0 and !ciEqZ(source, "'self'")) continue;
        if (sourceMatchesUrl(source, &parsed, effective_url, page_url)) return true;
    }
    return false;
}

export fn if_csp_allows(csp_in: ?*const abi.Csp, directive: ?[*:0]const u8, url: ?[*:0]const u8, page_url: ?[*:0]const u8) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return false;
    var cur = cspHead(csp_in) orelse return true;
    while (true) {
        if (!cspAllowsOne(cur, directive, url, page_url)) return false;
        cur = cur.next orelse break;
    }
    return true;
}

export fn if_csp_dump(csp_in: ?*const abi.Csp, out: ?*abi.Buf) callconv(.c) c_int {
    const out_buf = out orelse return abi.ERR_INVALID;
    if (cspChainTooLong(csp_in)) return abi.ERR_INVALID;
    var cur = cspHead(csp_in) orelse return if_buf_append_str(out_buf, "csp: none\n");
    while (true) {
    const csp = cur;
    if (if_buf_appendf(out_buf, "csp directives: %zu\n", csp.directive_len) != abi.OK) return abi.ERR_OOM;
    const dirs = csp.directives;
    var i: usize = 0;
    while (i < csp.directive_len) : (i += 1) {
        const arr = dirs orelse return abi.ERR_OOM;
        const name: [*:0]const u8 = arr[i].name orelse "";
        if (if_buf_appendf(out_buf, "%s:", name) != abi.OK) return abi.ERR_OOM;
        if (arr[i].sources) |sources| {
            var j: usize = 0;
            while (j < arr[i].source_len) : (j += 1) {
                const src: [*:0]const u8 = sources[j] orelse "";
                if (if_buf_appendf(out_buf, " %s", src) != abi.OK) return abi.ERR_OOM;
            }
        }
        if (if_buf_append_char(out_buf, '\n') != abi.OK) return abi.ERR_OOM;
    }
    cur = cur.next orelse break;
    }
    return abi.OK;
}
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_sha256(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_sha384(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_sha512(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_hmac(alg: c_int, key: ?[*]const u8, key_len: usize, data: ?[*]const u8, data_len: usize, out: ?[*]u8) c_int;
extern fn if_chacha20_poly1305_seal(key: ?[*]const u8, nonce: ?[*]const u8, aad: ?[*]const u8, aad_len: usize, plain: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_chacha20_poly1305_open(key: ?[*]const u8, nonce: ?[*]const u8, aad: ?[*]const u8, aad_len: usize, ct: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_random_bytes(out: ?[*]u8, len: usize) c_int;
extern fn if_secure_zero(p: ?[*]u8, len: usize) void;
extern fn if_ct_equal(a: ?[*]const u8, b: ?[*]const u8, len: usize) bool;

fn secBufAppend(out: *abi.Buf, s: []const u8) bool {
    if (s.len == 0) return true;
    return if_buf_append(out, s.ptr, s.len) == abi.OK;
}
fn secDupeZ(s: [*:0]const u8) ?[*:0]u8 {
    const n = abi.boundedLen(s, 16 * 1024 * 1024) orelse return null;
    const raw = c.malloc(n + 1) orelse return null;
    const p: [*]u8 = @ptrCast(raw);
    _ = c.memcpy(p, s, n + 1);
    return @ptrCast(p);
}
fn secDupeSlice(s: []const u8) ?[*:0]u8 {
    const raw = c.malloc(s.len + 1) orelse return null;
    const p: [*]u8 = @ptrCast(raw);
    if (s.len > 0) _ = c.memcpy(p, s.ptr, s.len);
    p[s.len] = 0;
    return @ptrCast(p);
}
extern fn if_hash_new(initial_capacity: usize) ?*abi.Hash;
extern fn if_hash_destroy(h: ?*abi.Hash) void;
extern fn if_hash_clear(h: ?*abi.Hash) void;
extern fn if_hash_set(h: ?*abi.Hash, key: ?[*:0]const u8, value: ?*anyopaque) c_int;
extern fn if_hash_get(h: ?*const abi.Hash, key: ?[*:0]const u8) ?*anyopaque;
extern fn if_hash_remove(h: ?*abi.Hash, key: ?[*:0]const u8) c_int;
fn secFreeZeroZ(p: ?[*:0]u8) void {
    if (p) |ptr| {
        const n = abi.boundedLen(ptr, 16 * 1024 * 1024) orelse 16 * 1024 * 1024;
        if_secure_zero(ptr, n);
        c.free(ptr);
    }
}
fn secHasControl(text: []const u8) bool {
    for (text) |ch| if (ch < 0x20 or ch == 0x7f) return true;
    return false;
}
fn secIndexKey(a: []const u8, b: []const u8, lower_a: bool) ?[*:0]u8 {
    const raw = c.malloc(a.len + 1 + b.len + 1) orelse return null;
    const p: [*]u8 = @ptrCast(raw);
    for (a, 0..) |ch, i| p[i] = if (lower_a) lower(ch) else ch;
    p[a.len] = 0x1f;
    if (b.len > 0) _ = c.memcpy(p + a.len + 1, b.ptr, b.len);
    p[a.len + 1 + b.len] = 0;
    return @ptrCast(p);
}
fn cspSources(csp: *const CspInternal, directive: [*:0]const u8) ?*const Directive {
    return effectiveDirective(csp, directive);
}
fn dirHas(dir: *const Directive, want: [*:0]const u8) bool {
    const sources = dir.sources orelse return false;
    var i: usize = 0;
    while (i < dir.source_len) : (i += 1) {
        if (ciEqZ(sources[i], want)) return true;
    }
    return false;
}
fn dirHasNonce(dir: *const Directive, nonce: [*:0]const u8) bool {
    const sources = dir.sources orelse return false;
    var i: usize = 0;
    while (i < dir.source_len) : (i += 1) {
        const src = sources[i] orelse continue;
        const s = abi.sliceZ(src);
        if (s.len > 8 and ciEqSlice(s[0..7], "'nonce-") and s[s.len - 1] == '\'') {
            if (ctEqSlice(s[7 .. s.len - 1], abi.sliceZ(nonce))) return true;
        }
    }
    return false;
}
fn dirHasHash(dir: *const Directive, alg: [*:0]const u8, b64: [*:0]const u8) bool {
    const sources = dir.sources orelse return false;
    var i: usize = 0;
    while (i < dir.source_len) : (i += 1) {
        const src = sources[i] orelse continue;
        const s = abi.sliceZ(src);
        if (s.len < 10 or s[0] != '\'' or s[s.len - 1] != '\'') continue;
        const inner = s[1 .. s.len - 1];
        const dash = indexOf(inner, "-") orelse continue;
        if (ciEqSlice(inner[0..dash], abi.sliceZ(alg)) and ctEqSlice(inner[dash + 1 ..], abi.sliceZ(b64))) return true;
    }
    return false;
}
fn dirHasAnyNonceOrHash(dir: *const Directive) bool {
    const sources = dir.sources orelse return false;
    var i: usize = 0;
    while (i < dir.source_len) : (i += 1) {
        const src = sources[i] orelse continue;
        const s = abi.sliceZ(src);
        if (s.len > 8 and ciEqSlice(s[0..7], "'nonce-")) return true;
        if (s.len > 8 and (ciEqSlice(s[0..8], "'sha256-") or ciEqSlice(s[0..8], "'sha384-") or ciEqSlice(s[0..8], "'sha512-"))) return true;
    }
    return false;
}
fn cspAllowsInlineOne(csp: *const CspInternal, directive: ?[*:0]const u8, nonce: ?[*:0]const u8, hash_alg: ?[*:0]const u8, hash_b64: ?[*:0]const u8) bool {
    const dir_name = directive orelse return false;
    if (csp.invalid) return false;
    const dir = cspSources(csp, dir_name) orelse return true;
    if (dir.source_len == 0) return false;
    const is_attr = ciEqZ(dir_name, "script-src-attr") or ciEqZ(dir_name, "style-src-attr");
    if (!is_attr) {
        if (nonce) |n| {
            if (n[0] != 0 and dirHasNonce(dir, n)) return true;
        }
    }
    if (hash_alg != null and hash_b64 != null) {
        if ((!is_attr or dirHas(dir, "'unsafe-hashes'")) and dirHasHash(dir, hash_alg.?, hash_b64.?)) return true;
    }
    if (dirHasAnyNonceOrHash(dir)) return false;
    if (dirHas(dir, "'unsafe-inline'")) {
        if (ciEqZ(dir_name, "script-src") or ciEqZ(dir_name, "script-src-elem") or ciEqZ(dir_name, "script-src-attr")) {
            if (dirHas(dir, "'strict-dynamic'")) return false;
        }
        return true;
    }
    return false;
}
fn cspAllowsUrlExOne(csp: *const CspInternal, directive: ?[*:0]const u8, url: ?[*:0]const u8, page_url: ?[*:0]const u8, nonce: ?[*:0]const u8, hash_alg: ?[*:0]const u8, hash_b64: ?[*:0]const u8, parser_inserted: bool) bool {
    const dir_name = directive orelse return false;
    if (csp.invalid) return false;
    const dir = cspSources(csp, dir_name) orelse return true;
    const is_script = ciEqZ(dir_name, "script-src") or ciEqZ(dir_name, "script-src-elem");
    if (is_script and dirHas(dir, "'strict-dynamic'")) {
        if (nonce) |n| {
            if (n[0] != 0 and dirHasNonce(dir, n)) return true;
        }
        if (hash_alg != null and hash_b64 != null and dirHasHash(dir, hash_alg.?, hash_b64.?)) return true;
        if (!parser_inserted) return true;
        return false;
    }
    if (nonce) |n| {
        if (n[0] != 0 and dirHasNonce(dir, n)) return true;
    }
    if (hash_alg != null and hash_b64 != null and dirHasHash(dir, hash_alg.?, hash_b64.?)) return true;
    return cspAllowsOne(csp, directive, url, page_url);
}
export fn if_csp_allows_inline(csp_in: ?*const abi.Csp, directive: ?[*:0]const u8, nonce: ?[*:0]const u8, hash_alg: ?[*:0]const u8, hash_b64: ?[*:0]const u8) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return false;
    var cur = cspHead(csp_in) orelse return true;
    while (true) {
        if (!cspAllowsInlineOne(cur, directive, nonce, hash_alg, hash_b64)) return false;
        cur = cur.next orelse break;
    }
    return true;
}
export fn if_csp_allows_url_ex(csp_in: ?*const abi.Csp, directive: ?[*:0]const u8, url: ?[*:0]const u8, page_url: ?[*:0]const u8, nonce: ?[*:0]const u8, hash_alg: ?[*:0]const u8, hash_b64: ?[*:0]const u8, parser_inserted: bool) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return false;
    var cur = cspHead(csp_in) orelse return true;
    while (true) {
        if (!cspAllowsUrlExOne(cur, directive, url, page_url, nonce, hash_alg, hash_b64, parser_inserted)) return false;
        cur = cur.next orelse break;
    }
    return true;
}
export fn if_csp_allows_eval(csp_in: ?*const abi.Csp) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return false;
    var cur = cspHead(csp_in) orelse return true;
    while (true) {
        if (cur.invalid) return false;
        if (cspSources(cur, "script-src")) |dir| {
            if (!dirHas(dir, "'unsafe-eval'")) return false;
        }
        cur = cur.next orelse break;
    }
    return true;
}
export fn if_csp_allows_wasm_eval(csp_in: ?*const abi.Csp) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return false;
    var cur = cspHead(csp_in) orelse return true;
    while (true) {
        if (cur.invalid) return false;
        if (cspSources(cur, "script-src")) |dir| {
            if (!dirHas(dir, "'wasm-unsafe-eval'") and !dirHas(dir, "'unsafe-eval'")) return false;
        }
        cur = cur.next orelse break;
    }
    return true;
}
export fn if_csp_has_directive(csp_in: ?*const abi.Csp, directive: ?[*:0]const u8) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return true;
    const name = directive orelse return false;
    var cur = cspHead(csp_in) orelse return false;
    while (true) {
        if (findDirective(cur, name) != null) return true;
        cur = cur.next orelse break;
    }
    return false;
}
export fn if_csp_upgrade_insecure(csp_in: ?*const abi.Csp) callconv(.c) bool {
    if (cspInvalid(csp_in)) return true;
    return if_csp_has_directive(csp_in, "upgrade-insecure-requests");
}
export fn if_csp_block_mixed_content(csp_in: ?*const abi.Csp) callconv(.c) bool {
    if (cspInvalid(csp_in)) return true;
    return if_csp_has_directive(csp_in, "block-all-mixed-content");
}
export fn if_csp_sandbox_flags(csp_in: ?*const abi.Csp) callconv(.c) c_int {
    if (cspInvalid(csp_in)) return 0;
    var cur = cspHead(csp_in) orelse return -1;
    const names = [_][*:0]const u8{ "allow-scripts", "allow-same-origin", "allow-forms", "allow-popups", "allow-modals", "allow-orientation-lock", "allow-pointer-lock", "allow-presentation", "allow-top-navigation", "allow-top-navigation-by-user-activation", "allow-downloads", "allow-popups-to-escape-sandbox" };
    var flags: c_int = -1;
    while (true) {
        if (findDirective(cur, "sandbox")) |dir| {
            var one: c_int = 0;
            var i: usize = 0;
            while (i < names.len) : (i += 1) {
                if (dirHas(dir, names[i])) one |= @as(c_int, 1) << @intCast(i);
            }
            flags = if (flags < 0) one else flags & one;
        }
        cur = cur.next orelse break;
    }
    return flags;
}
export fn if_csp_frame_ancestors_allows(csp_in: ?*const abi.Csp, ancestor_url: ?[*:0]const u8, page_url: ?[*:0]const u8) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return false;
    var cur = cspHead(csp_in) orelse return true;
    while (true) {
        if (cur.invalid) return false;
        if (findDirective(cur, "frame-ancestors") != null) {
            if (!cspAllowsOne(cur, "frame-ancestors", ancestor_url, page_url)) return false;
        }
        cur = cur.next orelse break;
    }
    return true;
}
export fn if_csp_report_endpoints(csp_in: ?*const abi.Csp, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (cspChainTooLong(csp_in)) return abi.ERR_INVALID;
    var cur = cspHead(csp_in) orelse return abi.OK;
    const names = [_][*:0]const u8{ "report-uri", "report-to" };
    while (true) {
    const csp = cur;
    if (!csp.invalid) { for (names) |name| {
        const dir = findDirective(csp, name) orelse continue;
        const sources = dir.sources orelse continue;
        var i: usize = 0;
        while (i < dir.source_len) : (i += 1) {
            const src: [*:0]const u8 = sources[i] orelse continue;
            if (o.len > 0 and !secBufAppend(o, "\n")) return abi.ERR_OOM;
            if (if_buf_appendf(o, "%s %s", name, src) != abi.OK) return abi.ERR_OOM;
        }
    } }
    cur = cur.next orelse break;
    }
    return abi.OK;
}
export fn if_csp_trusted_types_required(csp_in: ?*const abi.Csp) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return true;
    if (cspInvalid(csp_in)) return true;
    var cur = cspHead(csp_in) orelse return false;
    while (true) {
        if (cspSources(cur, "require-trusted-types-for")) |dir| {
            if (dirHas(dir, "'script'")) return true;
        }
        cur = cur.next orelse break;
    }
    return false;
}
export fn if_csp_trusted_type_policy_allowed(csp_in: ?*const abi.Csp, policy_name: ?[*:0]const u8) callconv(.c) bool {
    if (cspChainTooLong(csp_in)) return false;
    const name = policy_name orelse return false;
    if (name[0] == 0 or ciEqZ(name, "allow-duplicates") or ciEqZ(name, "'none'")) return false;
    var cur = cspHead(csp_in) orelse return true;
    while (true) {
        if (cur.invalid) return false;
        if (findDirective(cur, "trusted-types")) |dir| {
            if (!dirHas(dir, "*")) {
                if (dirHas(dir, "'none'")) return false;
                if (!dirHas(dir, name)) return false;
            }
        }
        cur = cur.next orelse break;
    }
    return true;
}
fn jsonEscapeAppendSlice(out: *abi.Buf, text: []const u8) bool {
    if (!secBufAppend(out, "\"")) return false;
    var i: usize = 0;
    while (i < text.len) {
        const start = i;
        while (i < text.len and text[i] != '"' and text[i] != '\\' and text[i] >= 0x20) i += 1;
        if (i > start and !secBufAppend(out, text[start..i])) return false;
        if (i >= text.len) break;
        const ch = text[i];
        i += 1;
        if (ch == '"' or ch == '\\') {
            if (!secBufAppend(out, "\\")) return false;
            if (if_buf_append_char(out, ch) != abi.OK) return false;
        } else if (if_buf_appendf(out, "\\u%04x", @as(c_uint, ch)) != abi.OK) return false;
    }
    return secBufAppend(out, "\"");
}
fn jsonEscapeAppend(out: *abi.Buf, s: [*:0]const u8) bool {
    const len = abi.boundedLen(s, 16 * 1024 * 1024) orelse 16 * 1024 * 1024;
    return jsonEscapeAppendSlice(out, s[0..len]);
}
fn jsonEscapeAppendCap(out: *abi.Buf, s: [*:0]const u8, cap: usize) bool {
    const len = abi.boundedLen(s, cap) orelse cap;
    return jsonEscapeAppendSlice(out, s[0..len]);
}
export fn if_csp_violation_json(directive: ?[*:0]const u8, blocked_url: ?[*:0]const u8, page_url: ?[*:0]const u8, disposition: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (!secBufAppend(o, "{\"csp-report\":{\"document-uri\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, page_url orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(o, ",\"violated-directive\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, directive orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(o, ",\"effective-directive\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, directive orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(o, ",\"blocked-uri\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, blocked_url orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(o, ",\"disposition\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, disposition orelse "enforce")) return abi.ERR_OOM;
    if (!secBufAppend(o, "}}")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_csp_hash_source(alg: ?[*:0]const u8, data: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const name = alg orelse return abi.ERR_INVALID;
    var digest: [64]u8 = undefined;
    var dlen: usize = 32;
    if (ciEqZ(name, "sha256")) {
        if (if_sha256(data, len, &digest) != abi.OK) return abi.ERR_INVALID;
    } else if (ciEqZ(name, "sha384")) {
        dlen = 48;
        if (if_sha384(data, len, &digest) != abi.OK) return abi.ERR_INVALID;
    } else if (ciEqZ(name, "sha512")) {
        dlen = 64;
        if (if_sha512(data, len, &digest) != abi.OK) return abi.ERR_INVALID;
    } else return abi.ERR_INVALID;
    const b64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    if (!secBufAppend(o, "'")) return abi.ERR_OOM;
    if (if_buf_append_str(o, name) != abi.OK) return abi.ERR_OOM;
    if (!secBufAppend(o, "-")) return abi.ERR_OOM;
    var i: usize = 0;
    while (i < dlen) : (i += 3) {
        const rem = dlen - i;
        const v: u32 = (@as(u32, digest[i]) << 16) | (if (rem > 1) @as(u32, digest[i + 1]) << 8 else 0) | (if (rem > 2) @as(u32, digest[i + 2]) else 0);
        const chars = [_]u8{ b64[(v >> 18) & 63], b64[(v >> 12) & 63], if (rem > 1) b64[(v >> 6) & 63] else '=', if (rem > 2) b64[v & 63] else '=' };
        if (!secBufAppend(o, &chars)) return abi.ERR_OOM;
    }
    if (!secBufAppend(o, "'")) return abi.ERR_OOM;
    return abi.OK;
}
fn urlSchemeOf(text: []const u8) []const u8 {
    const colon = indexOf(text, ":") orelse return "";
    if (colon == 0 or colon > 32) return "";
    return text[0..colon];
}
fn urlHostOf(text: []const u8) []const u8 {
    const sep = indexOf(text, "://") orelse return "";
    var rest = text[sep + 3 ..];
    if (indexOf(rest, "@")) |at| {
        const slash = indexOf(rest, "/") orelse rest.len;
        if (at < slash) rest = rest[at + 1 ..];
    }
    var end: usize = 0;
    if (rest.len > 0 and rest[0] == '[') {
        while (end < rest.len and rest[end] != ']') end += 1;
        if (end < rest.len) end += 1;
        return rest[0..end];
    }
    while (end < rest.len and rest[end] != '/' and rest[end] != ':' and rest[end] != '?' and rest[end] != '#') end += 1;
    return rest[0..end];
}
fn hostPotentiallyTrustworthy(host: []const u8) bool {
    var h = host;
    if (h.len > 2 and h[0] == '[' and h[h.len - 1] == ']') h = h[1 .. h.len - 1];
    if (ciEqSlice(h, "localhost")) return true;
    if (h.len > 10 and ciEqSlice(h[h.len - 10 ..], ".localhost")) return true;
    if (ciEqSlice(h, "::1")) return true;
    if (h.len >= 4 and ciEqSlice(h[0..4], "127.")) {
        var dots: usize = 0;
        for (h) |ch| {
            if (ch == '.') dots += 1;
            if (!((ch >= '0' and ch <= '9') or ch == '.')) return false;
        }
        return dots == 3;
    }
    return false;
}
export fn if_mixed_content_block(page_url: ?[*:0]const u8, resource_url: ?[*:0]const u8, upgrade: bool, out_url: ?*abi.Buf) callconv(.c) c_int {
    const page = page_url orelse return abi.ERR_INVALID;
    const res = resource_url orelse return abi.ERR_INVALID;
    const page_s = abi.sliceZ(page);
    const res_s = abi.sliceZ(res);
    const page_scheme = urlSchemeOf(page_s);
    const secure_page = ciEqSlice(page_scheme, "https") or ciEqSlice(page_scheme, "wss");
    if (!secure_page) return 0;
    const res_scheme = urlSchemeOf(res_s);
    const insecure = ciEqSlice(res_scheme, "http") or ciEqSlice(res_scheme, "ws") or ciEqSlice(res_scheme, "ftp");
    if (!insecure) return 0;
    if (hostPotentiallyTrustworthy(urlHostOf(res_s))) return 0;
    if (upgrade and (ciEqSlice(res_scheme, "http") or ciEqSlice(res_scheme, "ws"))) {
        if (out_url) |o| {
            const upgraded: []const u8 = if (ciEqSlice(res_scheme, "http")) "https" else "wss";
            if (!secBufAppend(o, upgraded)) return abi.ERR_OOM;
            if (!secBufAppend(o, res_s[res_scheme.len..])) return abi.ERR_OOM;
        }
        return 2;
    }
    return 1;
}
fn referrerStripAppend(o: *abi.Buf, page_s: []const u8) bool {
    var end = page_s.len;
    if (indexOf(page_s, "#")) |hash| end = hash;
    const sep = indexOf(page_s, "://");
    if (sep) |sidx| {
        const auth_start = sidx + 3;
        var auth_end = auth_start;
        while (auth_end < end and page_s[auth_end] != '/') auth_end += 1;
        var at: ?usize = null;
        var i = auth_start;
        while (i < auth_end) : (i += 1) {
            if (page_s[i] == '@') at = i;
        }
        if (at) |a| {
            if (!secBufAppend(o, page_s[0..auth_start])) return false;
            return secBufAppend(o, page_s[a + 1 .. end]);
        }
    }
    return secBufAppend(o, page_s[0..end]);
}
fn referrerOriginAppend(o: *abi.Buf, page_s: []const u8) bool {
    const sep = indexOf(page_s, "://") orelse return true;
    var rest = page_s[sep + 3 ..];
    var auth_end: usize = 0;
    while (auth_end < rest.len and rest[auth_end] != '/' and rest[auth_end] != '?' and rest[auth_end] != '#') auth_end += 1;
    rest = rest[0..auth_end];
    var at: ?usize = null;
    var i: usize = 0;
    while (i < rest.len) : (i += 1) {
        if (rest[i] == '@') at = i;
    }
    if (at) |a| rest = rest[a + 1 ..];
    if (rest.len == 0) return true;
    if (!secBufAppend(o, page_s[0 .. sep + 3])) return false;
    if (!secBufAppend(o, rest)) return false;
    return secBufAppend(o, "/");
}
fn referrerPolicyKnown(pol: []const u8) bool {
    const known = [_][]const u8{ "no-referrer", "no-referrer-when-downgrade", "origin", "origin-when-cross-origin", "same-origin", "strict-origin", "strict-origin-when-cross-origin", "unsafe-url" };
    for (known) |item| {
        if (ciEqSlice(pol, item)) return true;
    }
    return false;
}
export fn if_referrer_policy_apply(policy: ?[*:0]const u8, page_url: ?[*:0]const u8, target_url: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const page = page_url orelse return abi.OK;
    const target = target_url orelse return abi.OK;
    var pol: []const u8 = "strict-origin-when-cross-origin";
    if (policy) |p| {
        const text = abi.sliceZ(p);
        var pos: usize = 0;
        var found = false;
        while (pos <= text.len) {
            var end = pos;
            while (end < text.len and text[end] != ',') end += 1;
            const item = trimSlice(text[pos..end]);
            if (referrerPolicyKnown(item)) {
                pol = item;
                found = true;
            }
            if (end >= text.len) break;
            pos = end + 1;
        }
        if (text.len > 0 and !found) return abi.ERR_INVALID;
    }
    if (ciEqSlice(pol, "no-referrer")) return abi.OK;
    const page_s = abi.sliceZ(page);
    const target_s = abi.sliceZ(target);
    const page_scheme = urlSchemeOf(page_s);
    const target_scheme = urlSchemeOf(target_s);
    const page_secure = ciEqSlice(page_scheme, "https") or ciEqSlice(page_scheme, "wss");
    const target_secure = ciEqSlice(target_scheme, "https") or ciEqSlice(target_scheme, "wss");
    const downgrade = page_secure and !target_secure and target_scheme.len > 0;
    const same = if_url_same_origin(page, target);
    if (ciEqSlice(pol, "no-referrer-when-downgrade")) {
        if (downgrade) return abi.OK;
        if (!referrerStripAppend(o, page_s)) return abi.ERR_OOM;
        return abi.OK;
    }
    if (ciEqSlice(pol, "unsafe-url")) {
        if (!referrerStripAppend(o, page_s)) return abi.ERR_OOM;
        return abi.OK;
    }
    if (ciEqSlice(pol, "same-origin")) {
        if (!same) return abi.OK;
        if (!referrerStripAppend(o, page_s)) return abi.ERR_OOM;
        return abi.OK;
    }
    if ((ciEqSlice(pol, "strict-origin") or ciEqSlice(pol, "strict-origin-when-cross-origin")) and downgrade) return abi.OK;
    if (same and (ciEqSlice(pol, "origin-when-cross-origin") or ciEqSlice(pol, "strict-origin-when-cross-origin"))) {
        if (!referrerStripAppend(o, page_s)) return abi.ERR_OOM;
        return abi.OK;
    }
    if (!referrerOriginAppend(o, page_s)) return abi.ERR_OOM;
    return abi.OK;
}
fn permissionsDefaultSelf(feature: []const u8) bool {
    const self_features = [_][]const u8{
        "accelerometer", "ambient-light-sensor", "battery", "camera", "display-capture",
        "document-domain", "gamepad", "geolocation", "gyroscope", "hid", "idle-detection",
        "local-fonts", "magnetometer", "microphone", "midi", "payment", "publickey-credentials-get",
        "screen-wake-lock", "serial", "speaker-selection", "usb", "web-share", "window-management",
        "xr-spatial-tracking", "bluetooth", "clipboard-read", "clipboard-write", "compute-pressure",
        "otp-credentials", "unload", "sync-xhr", "interest-cohort", "browsing-topics",
    };
    for (self_features) |item| {
        if (ciEqSlice(feature, item)) return true;
    }
    return false;
}
fn permissionsTokenAllows(list: []const u8, origin: ?[*:0]const u8, self_origin: ?[*:0]const u8) bool {
    var pos: usize = 0;
    while (pos < list.len) {
        while (pos < list.len and (list[pos] == ' ' or list[pos] == '\t' or list[pos] == '(' or list[pos] == ')' or list[pos] == ',')) pos += 1;
        if (pos >= list.len) break;
        var token: []const u8 = "";
        if (list[pos] == '"' or list[pos] == '\'') {
            const quote = list[pos];
            pos += 1;
            const start = pos;
            while (pos < list.len and list[pos] != quote) pos += 1;
            token = list[start..pos];
            if (pos < list.len) pos += 1;
        } else {
            const start = pos;
            while (pos < list.len and list[pos] != ' ' and list[pos] != '\t' and list[pos] != ')' and list[pos] != ',') pos += 1;
            token = list[start..pos];
        }
        if (token.len == 0) continue;
        if (ciEqSlice(token, "*")) return true;
        if (ciEqSlice(token, "none") or ciEqSlice(token, "'none'")) continue;
        const org = origin orelse continue;
        if (ciEqSlice(token, "self") or ciEqSlice(token, "'self'")) {
            if (self_origin) |self_org| {
                if (ciEqZ(org, self_org)) return true;
            }
            continue;
        }
        var org_text = abi.sliceZ(org);
        var tok = token;
        if (org_text.len > 0 and org_text[org_text.len - 1] == '/') org_text = org_text[0 .. org_text.len - 1];
        if (tok.len > 0 and tok[tok.len - 1] == '/') tok = tok[0 .. tok.len - 1];
        if (ciEqSlice(tok, org_text)) return true;
    }
    return false;
}
export fn if_permissions_policy_allows(header: ?[*:0]const u8, feature: ?[*:0]const u8, origin: ?[*:0]const u8, self_origin: ?[*:0]const u8) callconv(.c) bool {
    const feat = feature orelse return false;
    const feat_text = abi.sliceZ(feat);
    const text = if (header) |h| abi.sliceZ(h) else "";
    var pos: usize = 0;
    while (pos < text.len) {
        var end = pos;
        var depth: usize = 0;
        var in_quote: u8 = 0;
        while (end < text.len) : (end += 1) {
            const ch = text[end];
            if (in_quote != 0) {
                if (ch == in_quote) in_quote = 0;
            } else if (ch == '"' or ch == '\'') {
                in_quote = ch;
            } else if (ch == '(') {
                depth += 1;
            } else if (ch == ')') {
                if (depth > 0) depth -= 1;
            } else if ((ch == ',' or ch == ';') and depth == 0) break;
        }
        const seg = trimSlice(text[pos..end]);
        pos = end + 1;
        var name_end: usize = 0;
        while (name_end < seg.len and seg[name_end] != '=' and seg[name_end] != ' ' and seg[name_end] != '\t') name_end += 1;
        const name = trimSlice(seg[0..name_end]);
        if (!ciEqSlice(name, feat_text)) continue;
        var list = trimSlice(seg[name_end..]);
        if (list.len > 0 and list[0] == '=') list = trimSlice(list[1..]);
        if (ciEqSlice(list, "()") or ciEqSlice(list, "'none'") or ciEqSlice(list, "none")) return false;
        return permissionsTokenAllows(list, origin, self_origin);
    }
    if (permissionsDefaultSelf(feat_text)) {
        const org = origin orelse return false;
        const self_org = self_origin orelse return false;
        return ciEqZ(org, self_org);
    }
    return true;
}
fn headerValueToken(value: ?[*:0]const u8) []const u8 {
    const v = value orelse return "";
    var text = abi.sliceZ(v);
    if (indexOf(text, ";")) |semi| text = text[0..semi];
    if (indexOf(text, ",")) |comma| text = text[0..comma];
    return trimSlice(text);
}
export fn if_cross_origin_isolated(coop: ?[*:0]const u8, coep: ?[*:0]const u8) callconv(.c) bool {
    if (!ciEqSlice(headerValueToken(coop), "same-origin")) return false;
    const coep_value = headerValueToken(coep);
    return ciEqSlice(coep_value, "require-corp") or ciEqSlice(coep_value, "credentialless");
}
export fn if_corp_allows(corp: ?[*:0]const u8, resource_url: ?[*:0]const u8, page_url: ?[*:0]const u8) callconv(.c) bool {
    const res = resource_url orelse return false;
    const page = page_url orelse return false;
    if (if_url_same_origin(res, page)) return true;
    const value = headerValueToken(corp);
    if (value.len == 0) return true;
    if (ciEqSlice(value, "cross-origin")) return true;
    if (ciEqSlice(value, "same-origin")) return false;
    if (ciEqSlice(value, "same-site")) return if_same_site(res, page);
    return false;
}
export fn if_coep_allows(coep: ?[*:0]const u8, corp: ?[*:0]const u8, resource_url: ?[*:0]const u8, page_url: ?[*:0]const u8, cors_mode: bool) callconv(.c) bool {
    const res = resource_url orelse return false;
    const page = page_url orelse return false;
    if (if_url_same_origin(res, page)) return true;
    const mode = headerValueToken(coep);
    if (mode.len == 0 or ciEqSlice(mode, "unsafe-none")) return true;
    if (cors_mode) return true;
    if (ciEqSlice(mode, "credentialless")) {
        const value = headerValueToken(corp);
        if (value.len == 0) return true;
        return if_corp_allows(corp, res, page);
    }
    if (ciEqSlice(mode, "require-corp")) {
        if (headerValueToken(corp).len == 0) return false;
        return if_corp_allows(corp, res, page);
    }
    return false;
}
export fn if_coop_allows(coop: ?[*:0]const u8, opener_url: ?[*:0]const u8, page_url: ?[*:0]const u8) callconv(.c) bool {
    const opener = opener_url orelse return true;
    const page = page_url orelse return false;
    if (if_url_same_origin(opener, page)) return true;
    const value = headerValueToken(coop);
    if (value.len == 0 or ciEqSlice(value, "unsafe-none")) return true;
    if (ciEqSlice(value, "same-origin-allow-popups")) return true;
    if (ciEqSlice(value, "same-origin")) return false;
    return false;
}
fn hostOfUrl(url: [*:0]const u8, arena: *abi.Arena) ?[*:0]const u8 {
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, url, &parsed) != abi.OK) return null;
    return parsed.host;
}
fn isIpHost(host: []const u8) bool {
    if (host.len == 0) return false;
    if (host[0] == '[') return host.len > 2 and host[host.len - 1] == ']' and indexOf(host, ":") != null;
    if (indexOf(host, ":") != null) {
        for (host) |ch| {
            if (!((ch >= '0' and ch <= '9') or (ch >= 'a' and ch <= 'f') or (ch >= 'A' and ch <= 'F') or ch == ':' or ch == '.')) return false;
        }
        return true;
    }
    var dots: usize = 0;
    var octet: u32 = 0;
    var digits: usize = 0;
    var i: usize = 0;
    while (i <= host.len) : (i += 1) {
        if (i == host.len or host[i] == '.') {
            if (digits == 0 or digits > 3 or octet > 255) return false;
            if (i < host.len) dots += 1;
            octet = 0;
            digits = 0;
            continue;
        }
        const ch = host[i];
        if (ch < '0' or ch > '9') return false;
        octet = octet * 10 + (ch - '0');
        digits += 1;
    }
    return dots == 3;
}
fn normalizeHost(host_in: []const u8, buf: []u8) ?[]const u8 {
    var host = trimSlice(host_in);
    if (indexOf(host, "://")) |sep| host = host[sep + 3 ..];
    if (indexOf(host, "@")) |at| {
        const slash = indexOf(host, "/") orelse host.len;
        if (at < slash) host = host[at + 1 ..];
    }
    var end: usize = 0;
    if (host.len > 0 and host[0] == '[') {
        while (end < host.len and host[end] != ']') end += 1;
        if (end >= host.len) return null;
        end += 1;
    } else {
        while (end < host.len and host[end] != '/' and host[end] != ':' and host[end] != '?' and host[end] != '#') end += 1;
    }
    host = host[0..end];
    while (host.len > 0 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    if (host.len == 0 or host.len >= buf.len) return null;
    var i: usize = 0;
    while (i < host.len) : (i += 1) {
        const ch = host[i];
        if (ch <= ' ' or ch == 0x7F) return null;
        buf[i] = lower(ch);
    }
    buf[host.len] = 0;
    return buf[0..host.len];
}
export fn if_registrable_domain(host_in: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const host_ptr = host_in orelse return abi.ERR_INVALID;
    var host_buf: [512]u8 = undefined;
    const host = normalizeHost(abi.sliceZ(host_ptr), &host_buf) orelse return abi.ERR_INVALID;
    if (isIpHost(host) or indexOf(host, ".") == null) {
        if (!secBufAppend(o, host)) return abi.ERR_OOM;
        return abi.OK;
    }
    const start_len = o.len;
    const orig = abi.sliceZ(host_ptr);
    const orig_host = if (orig.len > 0 and orig[orig.len - 1] == '.') orig[0 .. orig.len - 1] else orig;
    const rc = if (orig_host.len == host.len) if_registrable_domain_ex(host_ptr, true, o) else if_registrable_domain_ex(@ptrCast(&host_buf), true, o);
    if (rc == abi.ERR_NOT_FOUND or rc == abi.ERR_INVALID or rc == abi.ERR_PARSE) {
        o.len = start_len;
        if (o.data) |d| d[o.len] = 0;
        var last_dot: ?usize = null;
        var prev_dot: ?usize = null;
        var i: usize = 0;
        while (i < host.len) : (i += 1) {
            if (host[i] == '.') {
                prev_dot = last_dot;
                last_dot = i;
            }
        }
        const fallback = if (prev_dot) |pd| host[pd + 1 ..] else host;
        if (!secBufAppend(o, fallback)) return abi.ERR_OOM;
        return abi.OK;
    }
    if (rc == abi.OK and o.len == start_len) {
        if (!secBufAppend(o, host)) return abi.ERR_OOM;
    }
    return rc;
}
fn siteSchemeNormalized(scheme: []const u8) []const u8 {
    if (ciEqSlice(scheme, "ws")) return "http";
    if (ciEqSlice(scheme, "wss")) return "https";
    return scheme;
}
fn schemeIsOpaque(scheme: []const u8) bool {
    const opaque_schemes = [_][]const u8{ "data", "about", "javascript", "vbscript", "view-source" };
    for (opaque_schemes) |item| {
        if (ciEqSlice(scheme, item)) return true;
    }
    return false;
}
export fn if_site_key(url: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    return siteKeyInner(url, out, 0);
}
fn siteKeyInner(url: ?[*:0]const u8, out: ?*abi.Buf, depth: usize) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const url_ptr = url orelse return abi.ERR_INVALID;
    const text = abi.sliceZ(url_ptr);
    const raw_scheme = urlSchemeOf(text);
    if (ciEqSlice(raw_scheme, "blob")) {
        const inner = text[raw_scheme.len + 1 ..];
        if (depth < 8 and inner.len > 0 and urlSchemeOf(inner).len > 0) {
            const inner_z = secDupeSlice(inner) orelse return abi.ERR_OOM;
            defer c.free(inner_z);
            return siteKeyInner(inner_z, o, depth + 1);
        }
        if (!secBufAppend(o, "blob://opaque")) return abi.ERR_OOM;
        return abi.OK;
    }
    if (schemeIsOpaque(raw_scheme)) {
        var lower_buf: [40]u8 = undefined;
        var i: usize = 0;
        while (i < raw_scheme.len and i + 1 < lower_buf.len) : (i += 1) lower_buf[i] = lower(raw_scheme[i]);
        if (!secBufAppend(o, lower_buf[0..i])) return abi.ERR_OOM;
        if (!secBufAppend(o, "://opaque")) return abi.ERR_OOM;
        return abi.OK;
    }
    if (ciEqSlice(raw_scheme, "file")) {
        const host = urlHostOf(text);
        if (!secBufAppend(o, "file://")) return abi.ERR_OOM;
        if (host.len == 0 or ciEqSlice(host, "localhost")) {
            if (!secBufAppend(o, "local")) return abi.ERR_OOM;
            return abi.OK;
        }
        var host_buf: [512]u8 = undefined;
        if (host.len >= host_buf.len) return abi.ERR_INVALID;
        _ = c.memcpy(&host_buf, host.ptr, host.len);
        host_buf[host.len] = 0;
        return if_registrable_domain(@ptrCast(&host_buf), o);
    }
    const arena = if_arena_new(4096) orelse return abi.ERR_OOM;
    defer if_arena_destroy(arena);
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, url_ptr, &parsed) != abi.OK) return abi.ERR_PARSE;
    const scheme: [*:0]const u8 = parsed.scheme orelse "";
    const scheme_text = siteSchemeNormalized(abi.sliceZ(scheme));
    var lower_buf: [40]u8 = undefined;
    var i: usize = 0;
    while (i < scheme_text.len and i + 1 < lower_buf.len) : (i += 1) lower_buf[i] = lower(scheme_text[i]);
    if (!secBufAppend(o, lower_buf[0..i])) return abi.ERR_OOM;
    if (!secBufAppend(o, "://")) return abi.ERR_OOM;
    const host: [*:0]const u8 = parsed.host orelse "";
    if (host[0] == 0) {
        if (!secBufAppend(o, "opaque")) return abi.ERR_OOM;
        return abi.OK;
    }
    return if_registrable_domain(host, o);
}
export fn if_same_site(a: ?[*:0]const u8, b: ?[*:0]const u8) callconv(.c) bool {
    const a_ptr = a orelse return false;
    const b_ptr = b orelse return false;
    if (schemeIsOpaque(urlSchemeOf(abi.sliceZ(a_ptr))) or schemeIsOpaque(urlSchemeOf(abi.sliceZ(b_ptr)))) return false;
    var ka = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    var kb = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(ka.data);
    defer c.free(kb.data);
    if (if_site_key(a_ptr, &ka) != abi.OK) return false;
    if (if_site_key(b_ptr, &kb) != abi.OK) return false;
    const da = ka.data orelse return false;
    const db = kb.data orelse return false;
    return ciEqSlice(da[0..ka.len], db[0..kb.len]);
}
export fn if_is_potentially_trustworthy(url: ?[*:0]const u8) callconv(.c) bool {
    return trustworthyInner(url, 0);
}
fn trustworthyInner(url: ?[*:0]const u8, depth: usize) bool {
    const url_ptr = url orelse return false;
    const s = abi.sliceZ(url_ptr);
    const scheme = urlSchemeOf(s);
    if (ciEqSlice(scheme, "blob")) {
        const inner = s[scheme.len + 1 ..];
        if (depth >= 8 or inner.len == 0) return false;
        const inner_z = secDupeSlice(inner) orelse return false;
        defer c.free(inner_z);
        return trustworthyInner(inner_z, depth + 1);
    }
    const schemes = [_][]const u8{ "https", "wss", "file", "about", "data", "filesystem", "illca-extension", "chrome-extension", "moz-extension" };
    for (schemes) |item| {
        if (ciEqSlice(scheme, item)) return true;
    }
    return hostPotentiallyTrustworthy(urlHostOf(s));
}
const SiteEntry = extern struct {
    key: ?[*:0]u8,
    key_len: usize = 0,
    process_id: c_int,
    last_used: u64,
    ref_count: c_int,
};
const SiteIsolation = struct {
    entries: ?[*]SiteEntry = null,
    len: usize = 0,
    cap: usize = 0,
    max_processes: usize = 0,
    next_id: c_int = 0,
    clock: u64 = 0,
    last_idx: usize = 0,
    last_valid: bool = false,
    index: ?[*]i32 = null,
    index_cap: usize = 0,
    index_tomb: usize = 0,
    index_broken: bool = false,
    lock: abi.SpinLock = .{},
};
fn siteKeyHash(key: []const u8) usize {
    var hash: u64 = 1469598103934665603;
    for (key) |ch| {
        hash ^= lower(ch);
        hash *%= 1099511628211;
    }
    hash ^= hash >> 16;
    return @truncate(hash);
}
fn siteIndexDrop(iso: *SiteIsolation) void {
    c.free(iso.index);
    iso.index = null;
    iso.index_cap = 0;
    iso.index_tomb = 0;
}
fn siteIndexEnsure(iso: *SiteIsolation) bool {
    if (iso.index != null) return true;
    if (iso.index_broken) return false;
    var cap: usize = 64;
    while (cap < @max(iso.max_processes, iso.len) * 2 and cap < 8192) cap *= 2;
    const raw = c.calloc(cap, @sizeOf(i32)) orelse {
        iso.index_broken = true;
        return false;
    };
    iso.index = @ptrCast(@alignCast(raw));
    iso.index_cap = cap;
    iso.index_tomb = 0;
    if (iso.entries) |entries| {
        var i: usize = 0;
        while (i < iso.len) : (i += 1) {
            const key = entries[i].key orelse continue;
            siteIndexPutRaw(iso, key[0..entries[i].key_len], i);
        }
    }
    return true;
}
fn siteIndexPutRaw(iso: *SiteIsolation, key: []const u8, idx: usize) void {
    const index = iso.index orelse return;
    if (iso.index_cap == 0) return;
    var slot = siteKeyHash(key) & (iso.index_cap - 1);
    var first_tomb: ?usize = null;
    var probes: usize = 0;
    while (probes < iso.index_cap) : (probes += 1) {
        const cur = index[slot];
        if (cur == 0) {
            const target = first_tomb orelse slot;
            if (first_tomb != null) iso.index_tomb -|= 1;
            index[target] = @intCast(idx + 1);
            return;
        }
        if (cur == -1 and first_tomb == null) first_tomb = slot;
        if (cur > 0 and @as(usize, @intCast(cur - 1)) == idx) return;
        slot = (slot + 1) & (iso.index_cap - 1);
    }
    siteIndexDrop(iso);
    iso.index_broken = true;
}
fn siteIndexPut(iso: *SiteIsolation, idx: usize) void {
    if (iso.index != null and iso.len * 2 > iso.index_cap and iso.index_cap < 8192) siteIndexDrop(iso);
    if (!siteIndexEnsure(iso)) return;
    if (iso.index_tomb > iso.index_cap / 4) {
        siteIndexDrop(iso);
        if (!siteIndexEnsure(iso)) return;
    }
    const entries = iso.entries orelse return;
    if (idx >= iso.len) return;
    const key = entries[idx].key orelse return;
    siteIndexPutRaw(iso, key[0..entries[idx].key_len], idx);
}
fn siteIndexRemoveKey(iso: *SiteIsolation, key: []const u8) void {
    const index = iso.index orelse return;
    if (iso.index_cap == 0) return;
    const entries = iso.entries orelse return;
    var slot = siteKeyHash(key) & (iso.index_cap - 1);
    var probes: usize = 0;
    while (probes < iso.index_cap) : (probes += 1) {
        const cur = index[slot];
        if (cur == 0) return;
        if (cur > 0) {
            const idx: usize = @intCast(cur - 1);
            if (idx < iso.len) {
                if (entries[idx].key) |ek| {
                    if (entries[idx].key_len == key.len and ciEqSlice(ek[0..key.len], key)) {
                        index[slot] = -1;
                        iso.index_tomb += 1;
                        return;
                    }
                }
            }
        }
        slot = (slot + 1) & (iso.index_cap - 1);
    }
}
fn siteFind(iso: *SiteIsolation, key: []const u8) ?usize {
    const entries = iso.entries orelse return null;
    if (siteIndexEnsure(iso)) {
        if (iso.index) |index| {
            var slot = siteKeyHash(key) & (iso.index_cap - 1);
            var probes: usize = 0;
            while (probes < iso.index_cap) : (probes += 1) {
                const cur = index[slot];
                if (cur == 0) return null;
                if (cur > 0) {
                    const idx: usize = @intCast(cur - 1);
                    if (idx >= iso.len) {
                        siteIndexDrop(iso);
                        break;
                    }
                    if (entries[idx].key) |ek| {
                        if (entries[idx].key_len == key.len and ciEqSlice(ek[0..key.len], key)) return idx;
                    }
                }
                slot = (slot + 1) & (iso.index_cap - 1);
            }
            if (probes >= iso.index_cap) return null;
        }
    }
    var i: usize = 0;
    while (i < iso.len) : (i += 1) {
        const existing = entries[i].key orelse continue;
        if (entries[i].key_len == key.len and ciEqSlice(existing[0..key.len], key)) return i;
    }
    return null;
}
export fn if_site_isolation_new(max_processes: usize) callconv(.c) ?*anyopaque {
    const raw = c.calloc(1, @sizeOf(SiteIsolation)) orelse return null;
    const iso: *SiteIsolation = @ptrCast(@alignCast(raw));
    iso.max_processes = if (max_processes == 0) 32 else if (max_processes > 4096) 4096 else max_processes;
    iso.next_id = 1;
    return raw;
}
export fn if_site_isolation_destroy(iso_in: ?*anyopaque) callconv(.c) void {
    const raw = iso_in orelse return;
    const iso: *SiteIsolation = @ptrCast(@alignCast(raw));
    if (iso.entries) |entries| {
        var i: usize = 0;
        while (i < iso.len) : (i += 1) c.free(entries[i].key);
    }
    c.free(iso.entries);
    c.free(iso.index);
    c.free(raw);
}
export fn if_site_isolation_assign(iso_in: ?*anyopaque, url: ?[*:0]const u8) callconv(.c) c_int {
    const raw = iso_in orelse return -1;
    const url_ptr = url orelse return -1;
    const iso: *SiteIsolation = @ptrCast(@alignCast(raw));
    var key = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(key.data);
    if (if_site_key(url_ptr, &key) != abi.OK) return -1;
    const key_data = key.data orelse return -1;
    iso.lock.lock();
    defer iso.lock.unlock();
    return siteAssignLocked(iso, key_data[0..key.len]);
}
fn siteAssignLocked(iso: *SiteIsolation, key_slice: []const u8) c_int {
    const key_data = key_slice.ptr;
    const key = abi.Buf{ .data = @constCast(key_data), .len = key_slice.len, .cap = key_slice.len };
    if (iso.clock == ~@as(u64, 0)) {
        if (iso.entries) |entries| {
            var ci: usize = 0;
            while (ci < iso.len) : (ci += 1) entries[ci].last_used = 0;
        }
        iso.clock = 0;
    }
    iso.clock += 1;
    if (iso.entries) |entries| {
        if (iso.last_valid and iso.last_idx < iso.len) {
            const existing = entries[iso.last_idx].key;
            if (existing) |ek| {
                if (entries[iso.last_idx].key_len == key.len and ciEqSlice(ek[0..key.len], key_data[0..key.len])) {
                    entries[iso.last_idx].last_used = iso.clock;
                    if (entries[iso.last_idx].ref_count < 1000000000) entries[iso.last_idx].ref_count += 1;
                    return entries[iso.last_idx].process_id;
                }
            }
        }
        if (siteFind(iso, key_data[0..key.len])) |i| {
            entries[i].last_used = iso.clock;
            if (entries[i].ref_count < 1000000000) entries[i].ref_count += 1;
            iso.last_idx = i;
            iso.last_valid = true;
            return entries[i].process_id;
        }
    }
    if (iso.len >= iso.max_processes and iso.len > 0) {
        const entries = iso.entries orelse return -1;
        var victim: ?usize = null;
        var i: usize = 0;
        while (i < iso.len) : (i += 1) {
            if (entries[i].ref_count > 0) continue;
            if (victim == null or entries[i].last_used < entries[victim.?].last_used) victim = i;
        }
        if (victim) |v| {
            const replacement = secDupeSlice(key_data[0..key.len]) orelse return -1;
            if (entries[v].key) |old_key| siteIndexRemoveKey(iso, old_key[0..entries[v].key_len]);
            c.free(entries[v].key);
            entries[v].key = replacement;
            entries[v].key_len = key.len;
            entries[v].last_used = iso.clock;
            entries[v].ref_count = 1;
            siteIndexPut(iso, v);
            iso.last_idx = v;
            iso.last_valid = true;
            return entries[v].process_id;
        }
    }
    if (iso.len >= 4096) return -1;
    if (iso.len == iso.cap) {
        const next_cap: usize = if (iso.cap != 0) @min(iso.cap * 2, 4096) else 16;
        const mem = c.realloc(iso.entries, next_cap * @sizeOf(SiteEntry)) orelse return -1;
        iso.entries = @ptrCast(@alignCast(mem));
        iso.cap = next_cap;
    }
    const entries = iso.entries orelse return -1;
    entries[iso.len].key = secDupeSlice(key_data[0..key.len]);
    if (entries[iso.len].key == null) return -1;
    entries[iso.len].key_len = key.len;
    if (iso.next_id <= 0) {
        iso.next_id = 1;
        var used = true;
        while (used) {
            used = false;
            var pi: usize = 0;
            while (pi < iso.len) : (pi += 1) {
                if (entries[pi].process_id == iso.next_id) {
                    used = true;
                    iso.next_id += 1;
                    break;
                }
            }
        }
    }
    entries[iso.len].process_id = iso.next_id;
    iso.next_id += 1;
    if (iso.next_id <= 0) iso.next_id = 1;
    entries[iso.len].last_used = iso.clock;
    entries[iso.len].ref_count = 1;
    const pid = entries[iso.len].process_id;
    iso.last_idx = iso.len;
    iso.last_valid = true;
    iso.len += 1;
    siteIndexPut(iso, iso.len - 1);
    return pid;
}
export fn if_site_isolation_release(iso_in: ?*anyopaque, url: ?[*:0]const u8) callconv(.c) void {
    const raw = iso_in orelse return;
    const url_ptr = url orelse return;
    const iso: *SiteIsolation = @ptrCast(@alignCast(raw));
    var key = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(key.data);
    if (if_site_key(url_ptr, &key) != abi.OK) return;
    const key_data = key.data orelse return;
    iso.lock.lock();
    defer iso.lock.unlock();
    const entries = iso.entries orelse return;
    if (siteFind(iso, key_data[0..key.len])) |i| {
        if (entries[i].ref_count > 0) entries[i].ref_count -= 1;
    }
}
export fn if_site_isolation_count(iso_in: ?*const anyopaque) callconv(.c) usize {
    const raw = iso_in orelse return 0;
    const iso: *SiteIsolation = @ptrCast(@alignCast(@constCast(raw)));
    iso.lock.lock();
    defer iso.lock.unlock();
    return iso.len;
}
fn sandboxKindValid(kind: c_int) bool {
    return kind >= 0 and kind <= 4;
}
fn sandboxKindName(kind: c_int) []const u8 {
    return switch (kind) {
        1 => "gpu",
        2 => "network",
        3 => "utility",
        4 => "extension",
        else => "renderer",
    };
}
fn sandboxNetworkAllowed(kind: c_int) bool {
    return kind == 2;
}
fn sandboxFilesystemName(kind: c_int) []const u8 {
    return switch (kind) {
        2, 3 => "profile-brokered",
        1 => "device-preopened",
        else => "none",
    };
}
export fn if_sandbox_plan(platform: ?[*:0]const u8, kind: c_int, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (!sandboxKindValid(kind)) return abi.ERR_INVALID;
    const plat_in = if (platform) |p| abi.sliceZ(p) else "linux";
    const plat: []const u8 = if (ciEqSlice(plat_in, "darwin") or ciEqSlice(plat_in, "osx")) "macos" else if (ciEqSlice(plat_in, "win32") or ciEqSlice(plat_in, "win")) "windows" else if (ciEqSlice(plat_in, "linux-gnu") or ciEqSlice(plat_in, "linux-musl")) "linux" else plat_in;
    const kind_name = sandboxKindName(kind);
    const net = if (sandboxNetworkAllowed(kind)) "true" else "false";
    const fs = sandboxFilesystemName(kind);
    if (!secBufAppend(o, "{\"platform\":")) return abi.ERR_OOM;
    const plat_z = secDupeSlice(plat) orelse return abi.ERR_OOM;
    defer c.free(plat_z);
    if (!jsonEscapeAppend(o, plat_z)) return abi.ERR_OOM;
    if (if_buf_appendf(o, ",\"kind\":\"%s\",\"no_new_privs\":true,\"network\":%s,\"filesystem\":\"%s\",\"child_processes\":false,\"exec\":false,", @as([*:0]const u8, @ptrCast(kind_name.ptr)), @as([*:0]const u8, @ptrCast(net.ptr)), @as([*:0]const u8, @ptrCast(fs.ptr))) != abi.OK) return abi.ERR_OOM;
    if (ciEqSlice(plat, "linux") or ciEqSlice(plat, "android")) {
        const landlock: [*:0]const u8 = if (kind == 0 or kind == 4) "\"deny-all\"" else if (kind == 2 or kind == 3) "\"profile-dir-via-apply-with-profile-dir\"" else "\"none-device-preopened\"";
        if (if_buf_appendf(o, "\"status\":\"implemented\",\"apply\":\"if_sandbox_apply_linux\",\"seccomp\":\"curated-allowlist\",\"landlock\":%s,\"namespaces\":[\"mount\",\"ipc\",\"uts\",\"net\"],\"namespace_apply\":\"if_sandbox_unshare_namespaces-before-exec\",\"rlimits\":[\"core=0\",\"nofile<=4096\"],\"jit\":\"mmap-mprotect-allowed\",\"arch\":[\"x86_64\",\"aarch64\",\"riscv64\"]}", landlock) != abi.OK) return abi.ERR_OOM;
    } else if (ciEqSlice(plat, "macos")) {
        if (!secBufAppend(o, "\"status\":\"implemented\",\"apply\":\"if_sandbox_apply\",\"seatbelt\":\"deny-default\",\"profile\":\"if_sandbox_seatbelt_profile\",\"filesystem_scope\":\"container-and-system-readonly\",\"jit\":\"entitlement-or-interpreter\",\"note\":\"apply before loading untrusted content; profile cannot be loosened after apply\"}")) return abi.ERR_OOM;
    } else if (ciEqSlice(plat, "ios")) {
        if (!secBufAppend(o, "\"status\":\"os-enforced\",\"apply\":\"none\",\"seatbelt\":\"app-sandbox\",\"jit\":\"entitlement-or-interpreter\",\"note\":\"separate renderer processes are not available; site isolation is logical only\"}")) return abi.ERR_OOM;
    } else if (ciEqSlice(plat, "windows")) {
        const mitigations: []const u8 = if (kind == 1) "[\"child-process\",\"extension-point\"]" else "[\"dynamic-code\",\"child-process\",\"extension-point\"]";
        if (!secBufAppend(o, "\"status\":\"implemented\",\"apply\":\"if_sandbox_apply\",\"job_object\":true,\"active_process_limit\":1,\"kill_on_job_close\":true,\"integrity\":\"low-at-process-creation\",\"mitigations\":")) return abi.ERR_OOM;
        if (!secBufAppend(o, mitigations)) return abi.ERR_OOM;
        if (!secBufAppend(o, ",\"mitigation_flags\":\"if_sandbox_windows_mitigations\",\"appcontainer\":\"at-process-creation\",\"note\":\"token and AppContainer must be chosen by the broker when spawning; job and mitigations apply to the current process\"}")) return abi.ERR_OOM;
    } else if (ciEqSlice(plat, "freebsd")) {
        if (!secBufAppend(o, "\"status\":\"implemented\",\"apply\":\"if_sandbox_apply\",\"capsicum\":\"cap_enter-after-preopen\",\"note\":\"pre-open profile, device and socket descriptors before cap_enter; new opens are denied by the kernel\"}")) return abi.ERR_OOM;
    } else if (ciEqSlice(plat, "openbsd")) {
        if (!secBufAppend(o, "\"status\":\"implemented\",\"apply\":\"if_sandbox_apply\",\"pledge\":\"per-kind-promises\",\"unveil\":\"profile-readonly-or-none\",\"note\":\"unveil paths must be registered before pledge drops the unveil promise\"}")) return abi.ERR_OOM;
    } else if (ciEqSlice(plat, "netbsd")) {
        if (!secBufAppend(o, "\"status\":\"planned\",\"apply\":\"none\",\"mechanism\":\"secmodel-sandbox-and-pledge-like-restrictions\",\"note\":\"no in-process apply yet; run renderer as a separate unprivileged user with chroot\"}")) return abi.ERR_OOM;
    } else if (ciEqSlice(plat, "wasi")) {
        if (!secBufAppend(o, "\"status\":\"os-enforced\",\"apply\":\"none\",\"mechanism\":\"capability-descriptors\",\"note\":\"grant only pre-opened profile and network descriptors\"}")) return abi.ERR_OOM;
    } else {
        if (!secBufAppend(o, "\"status\":\"planned\",\"apply\":\"none\",\"mechanism\":\"separate-unprivileged-process\",\"note\":\"unknown platform; do not run untrusted content in the broker process\"}")) return abi.ERR_OOM;
    }
    return abi.OK;
}
const builtin = @import("builtin");
extern "c" fn prctl(option: c_int, arg2: usize, arg3: usize, arg4: usize, arg5: usize) c_int;
extern "c" fn syscall(num: c_long, ...) callconv(.c) c_long;
const SockFilter = extern struct { code: u16, jt: u8, jf: u8, k: u32 };
const SockFprog = extern struct { len: u16, filter: ?[*]SockFilter };
const Rlimit = extern struct { cur: u64, max: u64 };
extern "c" fn getrlimit(resource: c_int, rlim: *Rlimit) c_int;
extern "c" fn setrlimit(resource: c_int, rlim: *const Rlimit) c_int;
extern "c" fn unshare(flags: c_int) c_int;
fn sandboxApplyRlimits(kind: c_int) bool {
    var core = Rlimit{ .cur = 0, .max = 0 };
    if (setrlimit(4, &core) != 0) return false;
    if (kind == 0 or kind == 1 or kind == 4) {
        var fsize = Rlimit{ .cur = 0, .max = 0 };
        if (setrlimit(1, &fsize) != 0) return false;
    }
    var nofile = Rlimit{ .cur = 0, .max = 0 };
    if (getrlimit(7, &nofile) != 0) return false;
    if (nofile.cur > 4096) {
        nofile.cur = 4096;
        if (setrlimit(7, &nofile) != 0) return false;
    }
    return true;
}
fn sandboxLandlockDenyAll() bool {
    const sys_create: c_long = 444;
    const sys_restrict: c_long = 446;
    const version = syscall(sys_create, @as(?*anyopaque, null), @as(usize, 0), @as(c_uint, 1));
    if (version < 1) return false;
    var handled: u64 = 0x1FFF;
    if (version >= 2) handled |= 1 << 13;
    if (version >= 3) handled |= 1 << 14;
    if (version >= 4) handled |= 1 << 15;
    const ruleset_fd = syscall(sys_create, &handled, @as(usize, 8), @as(c_uint, 0));
    if (ruleset_fd < 0) return false;
    const rc = syscall(sys_restrict, @as(c_int, @intCast(ruleset_fd)), @as(c_uint, 0));
    _ = syscall(if (builtin.cpu.arch == .x86_64) @as(c_long, 3) else @as(c_long, 57), @as(c_int, @intCast(ruleset_fd)));
    return rc == 0;
}
fn sandboxLandlockDir(dir_fd: c_int, allowed: u64) c_int {
    if (comptime builtin.os.tag != .linux) return abi.ERR_UNSUPPORTED;
    if (dir_fd < 0) return abi.ERR_INVALID;
    if (prctl(38, 1, 0, 0, 0) != 0) return abi.ERR_IO;
    const version = syscall(@as(c_long, 444), @as(?*anyopaque, null), @as(usize, 0), @as(c_uint, 1));
    if (version < 1) return abi.ERR_UNSUPPORTED;
    var handled: u64 = 0x1FFF;
    if (version >= 2) handled |= 1 << 13;
    if (version >= 3) handled |= 1 << 14;
    if (version >= 4) handled |= 1 << 15;
    const ruleset_fd = syscall(@as(c_long, 444), &handled, @as(usize, 8), @as(c_uint, 0));
    if (ruleset_fd < 0) return abi.ERR_IO;
    const PathBeneath = extern struct { allowed_access: u64, parent_fd: c_int, pad: c_int };
    var rule = PathBeneath{ .allowed_access = allowed & handled, .parent_fd = dir_fd, .pad = 0 };
    const add_rc = syscall(@as(c_long, 445), @as(c_int, @intCast(ruleset_fd)), @as(c_int, 1), &rule, @as(c_uint, 0));
    if (add_rc != 0) return abi.ERR_IO;
    if (syscall(@as(c_long, 446), @as(c_int, @intCast(ruleset_fd)), @as(c_uint, 0)) != 0) return abi.ERR_IO;
    return abi.OK;
}
export fn if_sandbox_landlock_readonly_dir(dir_fd: c_int) callconv(.c) c_int {
    return sandboxLandlockDir(dir_fd, (1 << 2) | (1 << 3));
}
export fn if_sandbox_landlock_profile_dir(dir_fd: c_int) callconv(.c) c_int {
    return sandboxLandlockDir(dir_fd, (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5) | (1 << 7) | (1 << 8) | (1 << 14));
}
export fn if_sandbox_unshare_namespaces(kind: c_int) callconv(.c) c_int {
    if (!sandboxKindValid(kind)) return abi.ERR_INVALID;
    if (comptime builtin.os.tag != .linux) return abi.ERR_UNSUPPORTED;
    var flags: c_int = 0x00020000 | 0x04000000 | 0x08000000;
    if (!sandboxNetworkAllowed(kind)) flags |= 0x40000000;
    if (unshare(flags) != 0) return abi.ERR_IO;
    return abi.OK;
}
export fn if_sandbox_apply_linux(kind: c_int) callconv(.c) c_int {
    if (!sandboxKindValid(kind)) return abi.ERR_INVALID;
    if (comptime builtin.os.tag != .linux) return abi.ERR_UNSUPPORTED;
    const arch_audit: u32 = switch (builtin.cpu.arch) {
        .x86_64 => 0xC000003E,
        .aarch64 => 0xC00000B7,
        .riscv64 => 0xC00000F3,
        else => return abi.ERR_UNSUPPORTED,
    };
    if (prctl(38, 1, 0, 0, 0) != 0) return abi.ERR_IO;
    if (!sandboxApplyRlimits(kind)) return abi.ERR_IO;
    if ((kind == 0 or kind == 4) and !sandboxLandlockDenyAll()) return abi.ERR_IO;
    const base_x86_64 = [_]u32{ 0, 1, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 15, 17, 18, 19, 20, 22, 24, 25, 26, 27, 28, 32, 33, 35, 39, 56, 60, 72, 73, 74, 75, 96, 97, 98, 102, 104, 107, 108, 110, 111, 121, 124, 131, 140, 143, 145, 146, 147, 148, 149, 150, 157, 158, 186, 201, 202, 203, 204, 218, 219, 221, 222, 223, 224, 225, 226, 228, 229, 230, 231, 232, 233, 234, 262, 270, 271, 273, 274, 281, 283, 284, 286, 287, 290, 291, 292, 293, 295, 296, 302, 309, 315, 317, 318, 319, 324, 325, 329, 330, 331, 332, 334, 435, 436, 441, 444, 445, 446, 462 };
    const net_x86_64 = [_]u32{ 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 54, 55, 288, 299, 307 };
    const fs_x86_64 = [_]u32{ 2, 16, 21, 78, 79, 82, 83, 84, 85, 87, 88, 89, 90, 91, 95, 188, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198, 199, 217, 257, 258, 261, 263, 264, 265, 266, 267, 268, 269, 280, 285, 294, 326, 437, 439, 451 };
    const base_generic = [_]u32{ 17, 19, 20, 21, 22, 23, 24, 25, 29, 32, 57, 59, 62, 63, 64, 65, 66, 67, 68, 69, 70, 72, 73, 74, 79, 80, 82, 83, 85, 86, 87, 93, 94, 96, 98, 101, 107, 108, 109, 110, 111, 113, 114, 115, 120, 121, 122, 123, 124, 126, 127, 128, 131, 132, 134, 135, 139, 141, 155, 156, 163, 165, 167, 169, 172, 173, 174, 175, 176, 177, 178, 199, 214, 215, 216, 220, 222, 223, 226, 227, 228, 229, 232, 233, 261, 275, 277, 278, 279, 283, 284, 288, 289, 290, 291, 293, 435, 436, 441, 444, 445, 446, 462 };
    const net_generic = [_]u32{ 71, 198, 200, 201, 202, 203, 204, 205, 206, 207, 208, 209, 210, 211, 212, 242, 243, 269 };
    const fs_generic = [_]u32{ 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 26, 27, 28, 34, 35, 36, 37, 38, 45, 46, 47, 48, 49, 50, 52, 53, 56, 61, 78, 88, 276, 285, 437, 439, 451 };
    const is_x86 = builtin.cpu.arch == .x86_64;
    const base: []const u32 = if (is_x86) &base_x86_64 else &base_generic;
    const net_list: []const u32 = if (is_x86) &net_x86_64 else &net_generic;
    const fs_list: []const u32 = if (is_x86) &fs_x86_64 else &fs_generic;
    var filters: [512]SockFilter = undefined;
    var n: usize = 0;
    filters[n] = .{ .code = 0x20, .jt = 0, .jf = 0, .k = 4 };
    n += 1;
    filters[n] = .{ .code = 0x15, .jt = 1, .jf = 0, .k = arch_audit };
    n += 1;
    filters[n] = .{ .code = 0x06, .jt = 0, .jf = 0, .k = 0x80000000 };
    n += 1;
    filters[n] = .{ .code = 0x20, .jt = 0, .jf = 0, .k = 0 };
    n += 1;
    const lists = [_][]const u32{ base, if (sandboxNetworkAllowed(kind)) net_list else &[_]u32{}, if (kind == 1 or kind == 2 or kind == 3) fs_list else &[_]u32{} };
    for (lists) |list| {
        for (list) |nr| {
            if (kind == 1 and is_x86 and nr == 16) {} else if (kind == 1 and !is_x86 and nr == 29) {} else if ((kind == 0 or kind == 4) and is_x86 and nr == 16) continue else if ((kind == 0 or kind == 4) and !is_x86 and nr == 29) continue;
            var dup = false;
            var seen: usize = 4;
            while (seen + 1 < n) : (seen += 2) {
                if (filters[seen].k == nr) dup = true;
            }
            if (dup) continue;
            if (n + 2 >= filters.len) return abi.ERR_INVALID;
            filters[n] = .{ .code = 0x15, .jt = 0, .jf = 1, .k = nr };
            n += 1;
            filters[n] = .{ .code = 0x06, .jt = 0, .jf = 0, .k = 0x7FFF0000 };
            n += 1;
        }
    }
    filters[n] = .{ .code = 0x06, .jt = 0, .jf = 0, .k = 0x00050000 | 1 };
    n += 1;
    const prog = SockFprog{ .len = @intCast(n), .filter = &filters };
    if (syscall(@as(c_long, if (is_x86) 317 else 277), @as(c_ulong, 1), @as(c_ulong, 0), &prog) != 0) return abi.ERR_IO;
    return abi.OK;
}
export fn if_sandbox_seatbelt_profile(kind: c_int, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (!sandboxKindValid(kind)) return abi.ERR_INVALID;
    if (!secBufAppend(o, "(version 1)\n(deny default)\n(allow process-info*)\n(allow sysctl-read)\n(allow mach-lookup (global-name \"com.apple.system.logger\"))\n(allow file-read* (subpath \"/System/Library\") (subpath \"/usr/lib\") (subpath \"/usr/share\"))\n(allow file-read-metadata)\n(allow signal (target self))\n")) return abi.ERR_OOM;
    if (sandboxNetworkAllowed(kind)) {
        if (!secBufAppend(o, "(allow network-outbound)\n(allow network-inbound (local ip))\n(allow system-socket)\n")) return abi.ERR_OOM;
    } else {
        if (!secBufAppend(o, "(deny network*)\n")) return abi.ERR_OOM;
    }
    if (kind == 1) {
        if (!secBufAppend(o, "(allow iokit-open)\n(allow file-read* file-write* (subpath \"/dev\"))\n")) return abi.ERR_OOM;
    }
    if (kind == 2 or kind == 3) {
        if (!secBufAppend(o, "(allow file-read* file-write* (subpath (param \"PROFILE_DIR\")))\n")) return abi.ERR_OOM;
    }
    if (!secBufAppend(o, "(deny process-exec*)\n(deny process-fork)\n")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_sandbox_windows_mitigations(kind: c_int) callconv(.c) u64 {
    if (!sandboxKindValid(kind)) return 0;
    var flags: u64 = (1 << 0) | (1 << 1) | (1 << 2);
    if (kind == 1) flags &= ~@as(u64, 1 << 0);
    return flags;
}
extern "c" fn sandbox_init(profile: [*:0]const u8, flags: u64, errorbuf: ?*?[*:0]u8) c_int;
extern "c" fn sandbox_init_with_parameters(profile: [*:0]const u8, flags: u64, parameters: [*]const ?[*:0]const u8, errorbuf: ?*?[*:0]u8) c_int;
extern "c" fn open(path: [*:0]const u8, flags: c_int, ...) callconv(.c) c_int;
extern "c" fn sandbox_free_error(errorbuf: [*:0]u8) void;
extern "c" fn cap_enter() c_int;
extern "c" fn pledge(promises: ?[*:0]const u8, execpromises: ?[*:0]const u8) c_int;
extern "c" fn unveil(path: ?[*:0]const u8, permissions: ?[*:0]const u8) c_int;
const WinFn = *const fn () callconv(.winapi) isize;
extern "kernel32" fn LoadLibraryA(name: [*:0]const u8) ?*anyopaque;
extern "kernel32" fn GetProcAddress(module: ?*anyopaque, name: [*:0]const u8) ?WinFn;
extern "kernel32" fn GetCurrentProcess() ?*anyopaque;
fn sandboxApplyWindows(kind: c_int) c_int {
    if (comptime builtin.os.tag != .windows) return abi.ERR_UNSUPPORTED;
    const kernel32 = LoadLibraryA("kernel32.dll") orelse return abi.ERR_IO;
    const CreateJobObjectW = @as(?*const fn (?*anyopaque, ?[*:0]const u16) callconv(.winapi) ?*anyopaque, @ptrCast(GetProcAddress(kernel32, "CreateJobObjectW"))) orelse return abi.ERR_IO;
    const SetInformationJobObject = @as(?*const fn (?*anyopaque, c_int, ?*anyopaque, u32) callconv(.winapi) c_int, @ptrCast(GetProcAddress(kernel32, "SetInformationJobObject"))) orelse return abi.ERR_IO;
    const AssignProcessToJobObject = @as(?*const fn (?*anyopaque, ?*anyopaque) callconv(.winapi) c_int, @ptrCast(GetProcAddress(kernel32, "AssignProcessToJobObject"))) orelse return abi.ERR_IO;
    const SetProcessMitigationPolicy = @as(?*const fn (c_int, ?*anyopaque, usize) callconv(.winapi) c_int, @ptrCast(GetProcAddress(kernel32, "SetProcessMitigationPolicy"))) orelse return abi.ERR_IO;
    const job = CreateJobObjectW(null, null) orelse return abi.ERR_IO;
    var limits: [36]u32 = @splat(0);
    limits[0] = 0;
    limits[1] = 0;
    limits[4] = 0x00000008 | 0x00002000 | 0x00000400;
    limits[10] = 1;
    if (SetInformationJobObject(job, 9, &limits, @sizeOf(@TypeOf(limits))) == 0) return abi.ERR_IO;
    if (AssignProcessToJobObject(job, GetCurrentProcess()) == 0) return abi.ERR_IO;
    const mitigations = if_sandbox_windows_mitigations(kind);
    if (mitigations & 1 != 0) {
        var policy: u32 = 1;
        if (SetProcessMitigationPolicy(2, &policy, 4) == 0) return abi.ERR_IO;
    }
    if (mitigations & 2 != 0) {
        var policy: u32 = 1;
        if (SetProcessMitigationPolicy(13, &policy, 4) == 0) return abi.ERR_IO;
    }
    if (mitigations & 4 != 0) {
        var policy: u32 = 1;
        if (SetProcessMitigationPolicy(6, &policy, 4) == 0) return abi.ERR_IO;
    }
    return abi.OK;
}
export fn if_sandbox_apply(kind: c_int) callconv(.c) c_int {
    if (!sandboxKindValid(kind)) return abi.ERR_INVALID;
    if (comptime builtin.os.tag == .linux) return if_sandbox_apply_linux(kind);
    if (comptime builtin.os.tag == .macos) return if_sandbox_apply_with_profile_dir(kind, "/nonexistent-illca-profile");
    if (comptime builtin.os.tag == .windows) return sandboxApplyWindows(kind);
    if (comptime builtin.os.tag == .freebsd) {
        return if (cap_enter() == 0) abi.OK else abi.ERR_IO;
    }
    if (comptime builtin.os.tag == .openbsd) {
        if (kind == 2 or kind == 3) {
            if (unveil("/usr/share", "r") != 0) return abi.ERR_IO;
            if (unveil(null, null) != 0) return abi.ERR_IO;
        } else {
            if (unveil(null, null) != 0) return abi.ERR_IO;
        }
        const promises: [*:0]const u8 = switch (kind) {
            1 => "stdio rpath wpath cpath ioctl",
            2 => "stdio rpath wpath cpath inet dns sendfd recvfd",
            3 => "stdio rpath wpath cpath sendfd recvfd",
            else => "stdio sendfd recvfd",
        };
        return if (pledge(promises, null) == 0) abi.OK else abi.ERR_IO;
    }
    return abi.ERR_UNSUPPORTED;
}

export fn if_sandbox_apply_with_profile_dir(kind: c_int, profile_dir: ?[*:0]const u8) callconv(.c) c_int {
    if (!sandboxKindValid(kind)) return abi.ERR_INVALID;
    const dir = profile_dir orelse return abi.ERR_INVALID;
    if (dir[0] == 0) return abi.ERR_INVALID;
    if (comptime builtin.os.tag == .linux) {
        if (kind == 2 or kind == 3) {
            const fd = open(dir, 0x10000);
            if (fd < 0) return abi.ERR_IO;
            const rc = if_sandbox_landlock_profile_dir(fd);
            _ = syscall(@as(c_long, if (builtin.cpu.arch == .x86_64) 3 else 57), fd);
            if (rc != abi.OK) return rc;
        }
        return if_sandbox_apply_linux(kind);
    }
    if (comptime builtin.os.tag == .macos) {
        var profile = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(profile.data);
        if (if_sandbox_seatbelt_profile(kind, &profile) != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_char(&profile, 0) != abi.OK) return abi.ERR_OOM;
        const params = [_]?[*:0]const u8{ "PROFILE_DIR", dir, null };
        var errbuf: ?[*:0]u8 = null;
        const rc = sandbox_init_with_parameters(@ptrCast(profile.data.?), 0, &params, &errbuf);
        if (errbuf) |e| sandbox_free_error(e);
        return if (rc == 0) abi.OK else abi.ERR_IO;
    }
    if (comptime builtin.os.tag == .openbsd) {
        if (kind == 2 or kind == 3) {
            if (unveil(dir, "rwc") != 0) return abi.ERR_IO;
            if (unveil("/usr/share", "r") != 0) return abi.ERR_IO;
        }
        return if_sandbox_apply(kind);
    }
    return abi.ERR_UNSUPPORTED;
}

fn pbkdf2Sha256(password: []const u8, salt: []const u8, iterations: u32, out: [*]u8, out_len: usize) bool {
    var block: u32 = 1;
    var produced: usize = 0;
    while (produced < out_len) : (block += 1) {
        var msg: [512]u8 = undefined;
        if (salt.len + 4 > msg.len) return false;
        _ = c.memcpy(&msg, salt.ptr, salt.len);
        msg[salt.len] = @intCast((block >> 24) & 0xFF);
        msg[salt.len + 1] = @intCast((block >> 16) & 0xFF);
        msg[salt.len + 2] = @intCast((block >> 8) & 0xFF);
        msg[salt.len + 3] = @intCast(block & 0xFF);
        var u: [32]u8 = undefined;
        var t: [32]u8 = undefined;
        if (if_hmac(0, password.ptr, password.len, &msg, salt.len + 4, &u) != abi.OK) return false;
        _ = c.memcpy(&t, &u, 32);
        var iter: u32 = 1;
        while (iter < iterations) : (iter += 1) {
            if (if_hmac(0, password.ptr, password.len, &u, 32, &u) != abi.OK) return false;
            var j: usize = 0;
            while (j < 32) : (j += 1) t[j] ^= u[j];
        }
        const take = if (out_len - produced < 32) out_len - produced else 32;
        _ = c.memcpy(out + produced, &t, take);
        produced += take;
        if_secure_zero(&u, 32);
        if_secure_zero(&t, 32);
        if_secure_zero(&msg, msg.len);
    }
    return true;
}
const VaultEntry = extern struct {
    origin: ?[*:0]u8,
    username: ?[*:0]u8,
    password: ?[*:0]u8,
    notes: ?[*:0]u8,
    totp_secret: ?[*:0]u8,
    updated_ms: i64,
};
const Vault = extern struct {
    entries: ?[*]VaultEntry,
    len: usize,
    cap: usize,
    index: ?*abi.Hash = null,
    origin_index: ?*abi.Hash = null,
    key: [32]u8,
    unlocked: bool,
    iterations: u32,
    total_bytes: usize = 0,
    byte_budget: usize = 0,
};
fn vaultBudget(v: *const Vault) usize {
    return if (v.byte_budget != 0) v.byte_budget else 256 * 1024 * 1024;
}
fn vaultFreeEntries(v: *Vault) void {
    if (v.entries) |entries| {
        var i: usize = 0;
        while (i < v.len) : (i += 1) {
            c.free(entries[i].origin);
            c.free(entries[i].username);
            if (entries[i].password) |p| {
                if_secure_zero(p, c.strlen(p));
                c.free(p);
            }
            c.free(entries[i].notes);
            if (entries[i].totp_secret) |p| {
                if_secure_zero(p, c.strlen(p));
                c.free(p);
            }
        }
    }
    c.free(v.entries);
    v.entries = null;
    v.len = 0;
    v.cap = 0;
    v.total_bytes = 0;
    if (v.index) |idx| if_hash_destroy(idx);
    v.index = null;
    if (v.origin_index) |idx| if_hash_destroy(idx);
    v.origin_index = null;
}
fn vaultOriginKey(origin: [*:0]const u8) ?[*:0]u8 {
    var org = abi.sliceZ(origin);
    while (org.len > 1 and org[org.len - 1] == '/') org = org[0 .. org.len - 1];
    return secIndexKey(org, "", true);
}
fn vaultKey(origin: [*:0]const u8, username: [*:0]const u8) ?[*:0]u8 {
    var org = abi.sliceZ(origin);
    while (org.len > 1 and org[org.len - 1] == '/') org = org[0 .. org.len - 1];
    return secIndexKey(org, abi.sliceZ(username), true);
}
fn vaultEntryBytes(origin: [*:0]const u8, username: [*:0]const u8, password: [*:0]const u8, notes: [*:0]const u8, totp: [*:0]const u8) usize {
    var total: usize = 64;
    total = abi.satAdd(total, abi.sliceZ(origin).len);
    total = abi.satAdd(total, abi.sliceZ(username).len);
    total = abi.satAdd(total, abi.sliceZ(password).len);
    total = abi.satAdd(total, abi.sliceZ(notes).len);
    total = abi.satAdd(total, abi.sliceZ(totp).len);
    return total;
}
fn vaultStoredBytes(e: *const VaultEntry) usize {
    return vaultEntryBytes(e.origin orelse "", e.username orelse "", e.password orelse "", e.notes orelse "", e.totp_secret orelse "");
}
fn vaultIndexDrop(v: *Vault) void {
    if (v.index) |h| if_hash_destroy(h);
    v.index = null;
    if (v.origin_index) |h| if_hash_destroy(h);
    v.origin_index = null;
}
fn vaultIndexEnsure(v: *Vault) bool {
    if (v.index != null and v.origin_index != null) return true;
    if (v.index == null) v.index = if_hash_new(64) orelse return false;
    if (v.origin_index == null) {
        v.origin_index = if_hash_new(64) orelse {
            vaultIndexDrop(v);
            return false;
        };
    }
    if (v.entries) |entries| {
        var i: usize = 0;
        while (i < v.len) : (i += 1) {
            const eo = entries[i].origin orelse continue;
            const eu = entries[i].username orelse continue;
            const key = vaultKey(eo, eu) orelse {
                vaultIndexDrop(v);
                return false;
            };
            defer c.free(key);
            if (if_hash_set(v.index, key, @ptrFromInt(i + 1)) != abi.OK) {
                vaultIndexDrop(v);
                return false;
            }
            const okey = vaultOriginKey(eo) orelse {
                vaultIndexDrop(v);
                return false;
            };
            defer c.free(okey);
            if (if_hash_get(v.origin_index, okey) == null) {
                if (if_hash_set(v.origin_index, okey, @ptrFromInt(i + 1)) != abi.OK) {
                    vaultIndexDrop(v);
                    return false;
                }
            }
        }
    }
    return true;
}
fn vaultFindOrigin(v: *Vault, origin: [*:0]const u8) ?usize {
    if (vaultIndexEnsure(v)) {
        if (vaultOriginKey(origin)) |key| {
            defer c.free(key);
            if (if_hash_get(v.origin_index, key)) |value| {
                const idx = @intFromPtr(value) - 1;
                if (idx < v.len) {
                    if (v.entries) |entries| {
                        const eo = entries[idx].origin orelse return null;
                        if (originEq(eo, origin)) return idx;
                    }
                }
                vaultIndexRebuild(v);
                if (v.origin_index == null) {
                    const entries3 = v.entries orelse return null;
                    var li: usize = 0;
                    while (li < v.len) : (li += 1) {
                        const leo = entries3[li].origin orelse continue;
                        if (originEq(leo, origin)) return li;
                    }
                    return null;
                }
                if (v.origin_index != null) {
                    if (if_hash_get(v.origin_index, key)) |value2| {
                        const idx2 = @intFromPtr(value2) - 1;
                        if (idx2 < v.len) {
                            if (v.entries) |entries2| {
                                const eo2 = entries2[idx2].origin orelse return null;
                                if (originEq(eo2, origin)) return idx2;
                            }
                        }
                    }
                }
            }
            return null;
        }
    }
    const entries = v.entries orelse return null;
    var i: usize = 0;
    while (i < v.len) : (i += 1) {
        const eo = entries[i].origin orelse continue;
        if (originEq(eo, origin)) return i;
    }
    return null;
}
fn vaultFind(v: *Vault, origin: [*:0]const u8, username: [*:0]const u8) ?usize {
    if (vaultIndexEnsure(v)) {
        if (vaultKey(origin, username)) |key| {
            defer c.free(key);
            if (if_hash_get(v.index, key)) |value| {
                const idx = @intFromPtr(value) - 1;
                if (idx < v.len) {
                    if (v.entries) |entries| {
                        const eo = entries[idx].origin orelse return null;
                        const eu = entries[idx].username orelse return null;
                        if (originEq(eo, origin) and eqSlice(abi.sliceZ(eu), abi.sliceZ(username))) return idx;
                    }
                }
                vaultIndexRebuild(v);
            } else return null;
        }
    }
    const entries = v.entries orelse return null;
    var i: usize = 0;
    while (i < v.len) : (i += 1) {
        const eo = entries[i].origin orelse continue;
        const eu = entries[i].username orelse continue;
        if (originEq(eo, origin) and eqSlice(abi.sliceZ(eu), abi.sliceZ(username))) return i;
    }
    return null;
}
fn vaultIndexPut(v: *Vault, origin: [*:0]const u8, username: [*:0]const u8, idx: usize) void {
    if (!vaultIndexEnsure(v)) return;
    const key = vaultKey(origin, username) orelse {
        vaultIndexDrop(v);
        return;
    };
    defer c.free(key);
    if (if_hash_set(v.index, key, @ptrFromInt(idx + 1)) != abi.OK) {
        vaultIndexDrop(v);
        return;
    }
    const okey = vaultOriginKey(origin) orelse {
        vaultIndexDrop(v);
        return;
    };
    defer c.free(okey);
    if (if_hash_get(v.origin_index, okey) == null) {
        if (if_hash_set(v.origin_index, okey, @ptrFromInt(idx + 1)) != abi.OK) vaultIndexDrop(v);
    }
}
fn vaultIndexRebuild(v: *Vault) void {
    if (v.index) |h| if_hash_destroy(h);
    v.index = null;
    if (v.origin_index) |h| if_hash_destroy(h);
    v.origin_index = null;
    _ = vaultIndexEnsure(v);
}
fn vaultIndexAfterSwapRemove(v: *Vault, removed_origin: [*:0]const u8, removed_user: [*:0]const u8, removed_idx: usize, last_idx: usize) void {
    if (v.index == null and v.origin_index == null) return;
    const entries = v.entries orelse return;
    var ok = true;
    if (v.index) |idx| {
        if (vaultKey(removed_origin, removed_user)) |key| {
            defer c.free(key);
            _ = if_hash_remove(idx, key);
        } else ok = false;
    }
    if (removed_idx != last_idx and removed_idx < v.len) {
        const moved = &entries[removed_idx];
        if (moved.origin != null and moved.username != null) {
            if (v.index) |idx| {
                if (vaultKey(moved.origin.?, moved.username.?)) |key| {
                    defer c.free(key);
                    if (if_hash_set(idx, key, @ptrFromInt(removed_idx + 1)) != abi.OK) ok = false;
                } else ok = false;
            }
            if (v.origin_index) |oidx| {
                if (vaultOriginKey(moved.origin.?)) |okey| {
                    defer c.free(okey);
                    if (if_hash_get(oidx, okey)) |value| {
                        if (@intFromPtr(value) - 1 >= removed_idx) {
                            var first_idx: ?usize = null;
                            var k: usize = 0;
                            while (k < v.len) : (k += 1) {
                                const eo = entries[k].origin orelse continue;
                                if (originEq(eo, moved.origin.?)) {
                                    first_idx = k;
                                    break;
                                }
                            }
                            if (first_idx) |fi| {
                                if (if_hash_set(oidx, okey, @ptrFromInt(fi + 1)) != abi.OK) ok = false;
                            } else {
                                _ = if_hash_remove(oidx, okey);
                            }
                        }
                    }
                } else ok = false;
            }
        }
    }
    if (v.origin_index) |oidx| {
        if (vaultOriginKey(removed_origin)) |okey| {
            defer c.free(okey);
            if (if_hash_get(oidx, okey)) |value| {
                if (@intFromPtr(value) == removed_idx + 1) {
                    var next_idx: ?usize = null;
                    var k: usize = 0;
                    while (k < v.len) : (k += 1) {
                        const eo = entries[k].origin orelse continue;
                        if (originEq(eo, removed_origin)) {
                            next_idx = k;
                            break;
                        }
                    }
                    if (next_idx) |ni| {
                        if (if_hash_set(oidx, okey, @ptrFromInt(ni + 1)) != abi.OK) ok = false;
                    } else {
                        _ = if_hash_remove(oidx, okey);
                    }
                }
            }
        } else ok = false;
    }
    if (!ok) vaultIndexRebuild(v);
}
extern "c" fn chmod(path: [*:0]const u8, mode: c_uint) c_int;
extern "c" fn write(fd: c_int, buf: ?*const anyopaque, len: usize) isize;
extern "c" fn close(fd: c_int) c_int;
extern "c" fn fsync(fd: c_int) c_int;
fn fsyncParentDir(path: [*:0]const u8, path_len: usize) bool {
    if (comptime builtin.os.tag == .windows or builtin.os.tag == .wasi or builtin.os.tag == .uefi) return true;
    var dir_buf: [4096]u8 = undefined;
    var dir_len: usize = 0;
    var i: usize = path_len;
    while (i > 0) {
        i -= 1;
        if (path[i] == '/') {
            dir_len = if (i == 0) 1 else i;
            break;
        }
    }
    if (dir_len == 0) {
        dir_buf[0] = '.';
        dir_len = 1;
    } else {
        _ = c.memcpy(&dir_buf, path, dir_len);
    }
    dir_buf[dir_len] = 0;
    const flags: c_int = comptime switch (builtin.os.tag) {
        .linux => 65536,
        .macos, .ios, .tvos, .watchos, .visionos, .freebsd, .openbsd, .netbsd, .dragonfly => 1048576,
        else => 0,
    };
    const fd = open(@ptrCast(&dir_buf), flags, @as(c_uint, 0));
    if (fd < 0) return false;
    const ok = fsync(fd) == 0;
    _ = close(fd);
    return ok;
}
fn writeAllFd(fd: c_int, data: []const u8) bool {
    var done: usize = 0;
    while (done < data.len) {
        const r = write(fd, data.ptr + done, data.len - done);
        if (r <= 0) return false;
        done += @intCast(r);
    }
    return true;
}
fn writeFileAtomic(path: [*:0]const u8, part1: []const u8, part2: []const u8) c_int {
    const path_len = abi.boundedLen(path, 4096) orelse return abi.ERR_INVALID;
    var attempt: usize = 0;
    while (attempt < 8) : (attempt += 1) {
        var suffix: [8]u8 = undefined;
        if (if_random_bytes(&suffix, suffix.len) != abi.OK) return abi.ERR_IO;
        var tmp = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(tmp.data);
        if (!secBufAppend(&tmp, path[0..path_len])) return abi.ERR_OOM;
        if (if_buf_appendf(&tmp, ".tmp-%02x%02x%02x%02x%02x%02x%02x%02x", @as(c_uint, suffix[0]), @as(c_uint, suffix[1]), @as(c_uint, suffix[2]), @as(c_uint, suffix[3]), @as(c_uint, suffix[4]), @as(c_uint, suffix[5]), @as(c_uint, suffix[6]), @as(c_uint, suffix[7])) != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_char(&tmp, 0) != abi.OK) return abi.ERR_OOM;
        const tmp_path: [*:0]const u8 = @ptrCast(tmp.data.?);
        if (comptime builtin.os.tag == .windows or builtin.os.tag == .wasi or builtin.os.tag == .uefi) {
            const mode: [*:0]const u8 = if (comptime builtin.os.tag == .uefi) "wb" else "wbx";
            const f = c.fopen(tmp_path, mode) orelse continue;
            var ok = true;
            if (part1.len > 0 and c.fwrite(part1.ptr, 1, part1.len, f) != part1.len) ok = false;
            if (ok and part2.len > 0 and c.fwrite(part2.ptr, 1, part2.len, f) != part2.len) ok = false;
            if (ok and c.fflush(f) != 0) ok = false;
            if (c.fclose(f) != 0) ok = false;
            if (!ok) {
                _ = c.remove(tmp_path);
                return abi.ERR_IO;
            }
        } else {
            const flags: c_int = comptime switch (builtin.os.tag) {
                .linux => 1 | 64 | 128 | 131072,
                .macos, .ios, .tvos, .watchos, .visionos, .freebsd, .openbsd, .netbsd, .dragonfly => 1 | 512 | 2048 | 256,
                else => 1 | 64 | 128,
            };
            const fd = open(tmp_path, flags, @as(c_uint, 0o600));
            if (fd < 0) continue;
            var ok = writeAllFd(fd, part1) and writeAllFd(fd, part2);
            if (ok and fsync(fd) != 0) ok = false;
            if (close(fd) != 0) ok = false;
            if (!ok) {
                _ = c.remove(tmp_path);
                return abi.ERR_IO;
            }
        }
        if (c.rename(tmp_path, path) != 0) {
            _ = c.remove(tmp_path);
            return abi.ERR_IO;
        }
        if (!fsyncParentDir(path, path_len)) return abi.ERR_IO;
        return abi.OK;
    }
    return abi.ERR_IO;
}
fn originEq(a: [*:0]const u8, b: [*:0]const u8) bool {
    var x = abi.sliceZ(a);
    var y = abi.sliceZ(b);
    while (x.len > 1 and x[x.len - 1] == '/') x = x[0 .. x.len - 1];
    while (y.len > 1 and y[y.len - 1] == '/') y = y[0 .. y.len - 1];
    return ciEqSlice(x, y);
}
export fn if_vault_new() callconv(.c) ?*anyopaque {
    const raw = c.calloc(1, @sizeOf(Vault)) orelse return null;
    const v: *Vault = @ptrCast(@alignCast(raw));
    v.iterations = 210000;
    v.byte_budget = 256 * 1024 * 1024;
    return raw;
}
export fn if_vault_destroy(v_in: ?*anyopaque) callconv(.c) void {
    const raw = v_in orelse return;
    const v: *Vault = @ptrCast(@alignCast(raw));
    vaultFreeEntries(v);
    if_secure_zero(&v.key, 32);
    c.free(raw);
}
export fn if_vault_unlock_new(v_in: ?*anyopaque, master_password: ?[*:0]const u8, iterations: u32) callconv(.c) c_int {
    const raw = v_in orelse return abi.ERR_INVALID;
    const pw = master_password orelse return abi.ERR_INVALID;
    if (pw[0] == 0) return abi.ERR_INVALID;
    if (iterations > 10000000) return abi.ERR_INVALID;
    const v: *Vault = @ptrCast(@alignCast(raw));
    v.iterations = if (iterations == 0) 210000 else iterations;
    if (!pbkdf2Sha256(abi.sliceZ(pw), "illca-vault-v1", v.iterations, &v.key, 32)) return abi.ERR_INVALID;
    v.unlocked = true;
    return abi.OK;
}
export fn if_vault_lock(v_in: ?*anyopaque) callconv(.c) void {
    const raw = v_in orelse return;
    const v: *Vault = @ptrCast(@alignCast(raw));
    vaultFreeEntries(v);
    if_secure_zero(&v.key, 32);
    v.unlocked = false;
}
export fn if_vault_is_unlocked(v_in: ?*const anyopaque) callconv(.c) bool {
    const raw = v_in orelse return false;
    const v: *const Vault = @ptrCast(@alignCast(raw));
    return v.unlocked;
}
export fn if_vault_add(v_in: ?*anyopaque, origin: ?[*:0]const u8, username: ?[*:0]const u8, password: ?[*:0]const u8, notes: ?[*:0]const u8, totp_secret: ?[*:0]const u8, updated_ms: i64) callconv(.c) c_int {
    const raw = v_in orelse return abi.ERR_INVALID;
    const v: *Vault = @ptrCast(@alignCast(raw));
    if (!v.unlocked) return abi.ERR_INVALID;
    const org = origin orelse return abi.ERR_INVALID;
    const user = username orelse return abi.ERR_INVALID;
    const pass = password orelse return abi.ERR_INVALID;
    if (org[0] == 0 or user[0] == 0) return abi.ERR_INVALID;
    if (abi.boundedLen(org, 4096) == null or abi.boundedLen(user, 4096) == null or abi.boundedLen(pass, 65536) == null) return abi.ERR_INVALID;
    if (secHasControl(abi.sliceZ(org)) or secHasControl(abi.sliceZ(user))) return abi.ERR_INVALID;
    if (notes) |n| {
        if (abi.boundedLen(n, 262144) == null) return abi.ERR_INVALID;
    }
    if (totp_secret) |t| {
        if (abi.boundedLen(t, 4096) == null) return abi.ERR_INVALID;
    }
    if (vaultFind(v, org, user)) |i| {
        const entries = v.entries orelse return abi.ERR_OOM;
            if (updated_ms != 0 and entries[i].updated_ms > updated_ms) return 1;
            const old_bytes = vaultStoredBytes(&entries[i]);
            const new_bytes = vaultEntryBytes(org, user, pass, notes orelse "", totp_secret orelse "");
            if (abi.satAdd(v.total_bytes -| old_bytes, new_bytes) > vaultBudget(v)) return abi.ERR_INVALID;
            const new_pass = secDupeZ(pass) orelse return abi.ERR_OOM;
            const new_notes = secDupeZ(notes orelse "") orelse {
                secFreeZeroZ(new_pass);
                return abi.ERR_OOM;
            };
            const new_totp = secDupeZ(totp_secret orelse "") orelse {
                secFreeZeroZ(new_pass);
                c.free(new_notes);
                return abi.ERR_OOM;
            };
            if (entries[i].password) |old| {
                if_secure_zero(old, c.strlen(old));
                c.free(old);
            }
            if (entries[i].totp_secret) |old| {
                if_secure_zero(old, c.strlen(old));
                c.free(old);
            }
            c.free(entries[i].notes);
            entries[i].password = new_pass;
            entries[i].notes = new_notes;
            entries[i].totp_secret = new_totp;
            entries[i].updated_ms = updated_ms;
            v.total_bytes = abi.satAdd(v.total_bytes -| old_bytes, new_bytes);
            return abi.OK;
    }
    if (v.len >= 100000) return abi.ERR_INVALID;
    const entry_bytes = vaultEntryBytes(org, user, pass, notes orelse "", totp_secret orelse "");
    if (abi.satAdd(v.total_bytes, entry_bytes) > vaultBudget(v)) return abi.ERR_INVALID;
    if (v.len == v.cap) {
        const next_cap: usize = if (v.cap != 0) v.cap * 2 else 16;
        const mem = c.realloc(v.entries, next_cap * @sizeOf(VaultEntry)) orelse return abi.ERR_OOM;
        v.entries = @ptrCast(@alignCast(mem));
        v.cap = next_cap;
    }
    const entries = v.entries orelse return abi.ERR_OOM;
    const new_origin = secDupeZ(org);
    const new_user = secDupeZ(user);
    const new_pass = secDupeZ(pass);
    const new_notes = secDupeZ(notes orelse "");
    const new_totp = secDupeZ(totp_secret orelse "");
    if (new_origin == null or new_user == null or new_pass == null or new_notes == null or new_totp == null) {
        c.free(new_origin);
        c.free(new_user);
        secFreeZeroZ(new_pass);
        c.free(new_notes);
        secFreeZeroZ(new_totp);
        return abi.ERR_OOM;
    }
    entries[v.len] = .{ .origin = new_origin, .username = new_user, .password = new_pass, .notes = new_notes, .totp_secret = new_totp, .updated_ms = updated_ms };
    vaultIndexPut(v, org, user, v.len);
    v.total_bytes = abi.satAdd(v.total_bytes, entry_bytes);
    v.len += 1;
    return abi.OK;
}
export fn if_vault_count(v_in: ?*const anyopaque) callconv(.c) usize {
    const raw = v_in orelse return 0;
    const v: *const Vault = @ptrCast(@alignCast(raw));
    return v.len;
}
export fn if_vault_get(v_in: ?*anyopaque, origin: ?[*:0]const u8, username: ?[*:0]const u8, out_password: ?*abi.Buf) callconv(.c) c_int {
    const raw = v_in orelse return abi.ERR_INVALID;
    const o = out_password orelse return abi.ERR_INVALID;
    const org = origin orelse return abi.ERR_INVALID;
    const v: *Vault = @ptrCast(@alignCast(raw));
    if (!v.unlocked) return abi.ERR_INVALID;
    const entries = v.entries orelse return abi.ERR_NOT_FOUND;
    if (username) |user| {
        const idx = vaultFind(v, org, user) orelse return abi.ERR_NOT_FOUND;
        const pass: [*:0]const u8 = entries[idx].password orelse "";
        if (if_buf_append_str(o, pass) != abi.OK) return abi.ERR_OOM;
        return abi.OK;
    }
    const idx = vaultFindOrigin(v, org) orelse return abi.ERR_NOT_FOUND;
    const pass: [*:0]const u8 = entries[idx].password orelse "";
    if (if_buf_append_str(o, pass) != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_vault_list(v_in: ?*anyopaque, origin_filter: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const raw = v_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const v: *Vault = @ptrCast(@alignCast(raw));
    if (!v.unlocked) return abi.ERR_INVALID;
    if (!secBufAppend(o, "[")) return abi.ERR_OOM;
    var first = true;
    if (v.entries) |entries| {
        var i: usize = 0;
        while (i < v.len) : (i += 1) {
            const eo: [*:0]const u8 = entries[i].origin orelse "";
            if (origin_filter) |filter| {
                if (filter[0] != 0 and !originEq(eo, filter) and !if_same_site(eo, filter)) continue;
            }
            if (!first and !secBufAppend(o, ",")) return abi.ERR_OOM;
            first = false;
            if (!secBufAppend(o, "{\"origin\":")) return abi.ERR_OOM;
            if (!jsonEscapeAppend(o, eo)) return abi.ERR_OOM;
            if (!secBufAppend(o, ",\"username\":")) return abi.ERR_OOM;
            if (!jsonEscapeAppend(o, entries[i].username orelse "")) return abi.ERR_OOM;
            if (if_buf_appendf(o, ",\"updated_ms\":%lld}", @as(c_longlong, entries[i].updated_ms)) != abi.OK) return abi.ERR_OOM;
        }
    }
    if (!secBufAppend(o, "]")) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_vault_remove(v_in: ?*anyopaque, origin: ?[*:0]const u8, username: ?[*:0]const u8) callconv(.c) c_int {
    const raw = v_in orelse return abi.ERR_INVALID;
    const org = origin orelse return abi.ERR_INVALID;
    const user = username orelse return abi.ERR_INVALID;
    const v: *Vault = @ptrCast(@alignCast(raw));
    if (!v.unlocked) return abi.ERR_INVALID;
    const entries = v.entries orelse return abi.ERR_NOT_FOUND;
    const i = vaultFind(v, org, user) orelse return abi.ERR_NOT_FOUND;
    const removed_origin = entries[i].origin;
    const removed_user = entries[i].username;
    const removed_bytes = vaultStoredBytes(&entries[i]);
    const last = v.len - 1;
    secFreeZeroZ(entries[i].password);
    c.free(entries[i].notes);
    secFreeZeroZ(entries[i].totp_secret);
    if (i != last) {
        entries[i] = entries[last];
    }
    v.len -= 1;
    v.total_bytes -|= removed_bytes;
    vaultIndexAfterSwapRemove(v, removed_origin orelse org, removed_user orelse user, i, last);
    if (v.cap > 1024 and v.cap > v.len * 4) {
        const want: usize = @max(v.len, 256);
        if (c.realloc(v.entries, want * @sizeOf(VaultEntry))) |mem| {
            v.entries = @ptrCast(@alignCast(mem));
            v.cap = want;
        }
    }
    c.free(removed_origin);
    c.free(removed_user);
    return abi.OK;
}
fn vaultSerialize(v: *Vault, out: *abi.Buf) bool {
    if (v.entries) |entries| {
        var i: usize = 0;
        while (i < v.len) : (i += 1) {
            const fields = [_]?[*:0]u8{ entries[i].origin, entries[i].username, entries[i].password, entries[i].notes, entries[i].totp_secret };
            for (fields) |field| {
                const text: [*:0]const u8 = field orelse "";
                if (if_buf_appendf(out, "%zu:", c.strlen(text)) != abi.OK) return false;
                if (if_buf_append_str(out, text) != abi.OK) return false;
            }
            if (if_buf_appendf(out, "%lld\n", @as(c_longlong, entries[i].updated_ms)) != abi.OK) return false;
        }
    }
    return true;
}
export fn if_vault_save(v_in: ?*anyopaque, path: ?[*:0]const u8, master_password: ?[*:0]const u8) callconv(.c) c_int {
    const raw = v_in orelse return abi.ERR_INVALID;
    const path_ptr = path orelse return abi.ERR_INVALID;
    const pw = master_password orelse return abi.ERR_INVALID;
    if (pw[0] == 0) return abi.ERR_INVALID;
    const v: *Vault = @ptrCast(@alignCast(raw));
    if (!v.unlocked) return abi.ERR_INVALID;
    var plain = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer {
        if (plain.data) |d| if_secure_zero(d, plain.len);
        c.free(plain.data);
    }
    if (!vaultSerialize(v, &plain)) return abi.ERR_OOM;
    var salt: [16]u8 = undefined;
    var nonce: [12]u8 = undefined;
    if (if_random_bytes(&salt, 16) != abi.OK) return abi.ERR_IO;
    if (if_random_bytes(&nonce, 12) != abi.OK) return abi.ERR_IO;
    var key: [32]u8 = undefined;
    defer if_secure_zero(&key, 32);
    const save_iterations: u32 = if (v.iterations < 210000) 210000 else v.iterations;
    if (!pbkdf2Sha256(abi.sliceZ(pw), &salt, save_iterations, &key, 32)) return abi.ERR_INVALID;
    const ct_len = plain.len + 16;
    const ct_raw = c.malloc(ct_len + 1) orelse return abi.ERR_OOM;
    defer c.free(ct_raw);
    const ct: [*]u8 = @ptrCast(ct_raw);
    const plain_ptr: [*]const u8 = plain.data orelse @ptrCast("");
    if (if_chacha20_poly1305_seal(&key, &nonce, "illca-vault-v1", 14, plain_ptr, plain.len, ct) != abi.OK) return abi.ERR_INVALID;
    var header: [64]u8 = undefined;
    _ = c.memset(&header, 0, header.len);
    _ = c.memcpy(&header, "AMVLT001", 8);
    _ = c.memcpy(header[8..24], &salt, 16);
    _ = c.memcpy(header[24..36], &nonce, 12);
    header[36] = @intCast((save_iterations >> 24) & 0xFF);
    header[37] = @intCast((save_iterations >> 16) & 0xFF);
    header[38] = @intCast((save_iterations >> 8) & 0xFF);
    header[39] = @intCast(save_iterations & 0xFF);
    const rc = writeFileAtomic(path_ptr, header[0..40], ct[0..ct_len]);
    if (rc == abi.OK) v.iterations = save_iterations;
    return rc;
}
fn parseLenField(data: [*]const u8, len: usize, pos: *usize, out: *?[*:0]u8) bool {
    var n: usize = 0;
    var digits: usize = 0;
    while (pos.* < len and data[pos.*] >= '0' and data[pos.*] <= '9') {
        n = n * 10 + (data[pos.*] - '0');
        pos.* += 1;
        digits += 1;
        if (n > 1024 * 1024) return false;
    }
    if (digits == 0 or pos.* >= len or data[pos.*] != ':') return false;
    pos.* += 1;
    if (pos.* + n > len) return false;
    out.* = secDupeSlice(data[pos.* .. pos.* + n]);
    if (out.* == null) return false;
    pos.* += n;
    return true;
}
export fn if_vault_load(v_in: ?*anyopaque, path: ?[*:0]const u8, master_password: ?[*:0]const u8) callconv(.c) c_int {
    const raw = v_in orelse return abi.ERR_INVALID;
    const path_ptr = path orelse return abi.ERR_INVALID;
    const pw = master_password orelse return abi.ERR_INVALID;
    if (pw[0] == 0) return abi.ERR_INVALID;
    const v: *Vault = @ptrCast(@alignCast(raw));
    const f = c.fopen(path_ptr, "rb") orelse return abi.ERR_IO;
    defer _ = c.fclose(f);
    if (c.fseek(f, 0, 2) != 0) return abi.ERR_IO;
    const size_long = c.ftell(f);
    const load_limit: i64 = blk: {
        const want: usize = @min(vaultBudget(v) +| 16 * 1024 * 1024, 1024 * 1024 * 1024);
        break :blk @intCast(@max(want, 64 * 1024 * 1024));
    };
    if (size_long < 40 or size_long > load_limit) return abi.ERR_PARSE;
    if (c.fseek(f, 0, 0) != 0) return abi.ERR_IO;
    const size: usize = @intCast(size_long);
    const data_raw = c.malloc(size + 1) orelse return abi.ERR_OOM;
    defer c.free(data_raw);
    const data: [*]u8 = @ptrCast(data_raw);
    if (c.fread(data, 1, size, f) != size) return abi.ERR_IO;
    if (c.memcmp(data, "AMVLT001", 8) != 0) return abi.ERR_PARSE;
    const iterations: u32 = (@as(u32, data[36]) << 24) | (@as(u32, data[37]) << 16) | (@as(u32, data[38]) << 8) | data[39];
    if (iterations == 0 or iterations > 10000000) return abi.ERR_PARSE;
    var key: [32]u8 = undefined;
    defer if_secure_zero(&key, 32);
    if (!pbkdf2Sha256(abi.sliceZ(pw), data[8..24], iterations, &key, 32)) return abi.ERR_INVALID;
    const ct_len = size - 40;
    if (ct_len < 16) return abi.ERR_PARSE;
    const plain_raw = c.malloc(ct_len + 1) orelse return abi.ERR_OOM;
    defer {
        if_secure_zero(@ptrCast(plain_raw), ct_len);
        c.free(plain_raw);
    }
    const plain: [*]u8 = @ptrCast(plain_raw);
    if (if_chacha20_poly1305_open(&key, data[24..36].ptr, "illca-vault-v1", 14, data + 40, ct_len, plain) != abi.OK) return abi.ERR_INVALID;
    const plain_len = ct_len - 16;
    const tmp_raw = c.calloc(1, @sizeOf(Vault)) orelse return abi.ERR_OOM;
    const tmp: *Vault = @ptrCast(@alignCast(tmp_raw));
    tmp.unlocked = true;
    tmp.iterations = iterations;
    tmp.byte_budget = v.byte_budget;
    var load_ok = true;
    var pos: usize = 0;
    while (pos < plain_len) {
        var fields: [5]?[*:0]u8 = .{ null, null, null, null, null };
        var ok = true;
        var fi: usize = 0;
        while (fi < 5) : (fi += 1) {
            if (!parseLenField(plain, plain_len, &pos, &fields[fi])) ok = false;
        }
        if (!ok) {
            for (fields, 0..) |field, fi2| {
                if (fi2 == 2 or fi2 == 4) secFreeZeroZ(field) else c.free(field);
            }
            load_ok = false;
            break;
        }
        var updated: i64 = 0;
        var sign: i64 = 1;
        var digits: usize = 0;
        if (pos < plain_len and plain[pos] == '-') {
            sign = -1;
            pos += 1;
        }
        while (pos < plain_len and plain[pos] >= '0' and plain[pos] <= '9') {
            if (updated > 922337203685477580) {
                load_ok = false;
                break;
            }
            updated = updated * 10 + (plain[pos] - '0');
            pos += 1;
            digits += 1;
        }
        updated *= sign;
        if (digits == 0 or pos >= plain_len or plain[pos] != '\n') load_ok = false;
        if (pos < plain_len and plain[pos] == '\n') pos += 1;
        if (load_ok) {
            const add_rc = if_vault_add(tmp_raw, fields[0], fields[1], fields[2], fields[3], fields[4], updated);
            if (add_rc != abi.OK and add_rc != 1) load_ok = false;
        }
        for (fields, 0..) |field, fi2| {
            if (fi2 == 2 or fi2 == 4) secFreeZeroZ(field) else c.free(field);
        }
        if (!load_ok) break;
    }
    if (!load_ok) {
        vaultFreeEntries(tmp);
        c.free(tmp_raw);
        return abi.ERR_PARSE;
    }
    vaultFreeEntries(v);
    v.entries = tmp.entries;
    v.len = tmp.len;
    v.cap = tmp.cap;
    v.total_bytes = tmp.total_bytes;
    v.index = tmp.index;
    v.origin_index = tmp.origin_index;
    tmp.entries = null;
    tmp.len = 0;
    tmp.cap = 0;
    tmp.index = null;
    tmp.origin_index = null;
    c.free(tmp_raw);
    v.iterations = iterations;
    _ = c.memcpy(&v.key, &key, 32);
    v.unlocked = true;
    return abi.OK;
}
const RandPool = struct {
    buf: [512]u8 = undefined,
    pos: usize = 512,
    fn below(self: *RandPool, limit: usize) ?usize {
        if (limit == 0 or limit > 256) return null;
        const bound: usize = 256 - (256 % limit);
        var tries: usize = 0;
        while (tries < 4096) : (tries += 1) {
            if (self.pos >= self.buf.len) {
                if (if_random_bytes(&self.buf, self.buf.len) != abi.OK) return null;
                self.pos = 0;
            }
            const b = self.buf[self.pos];
            self.pos += 1;
            if (b < bound) return @as(usize, b) % limit;
        }
        return null;
    }
};
export fn if_password_generate(length: usize, include_symbols: bool, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const n = if (length == 0) 20 else if (length > 256) 256 else length;
    const charset = if (include_symbols) "abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789!@#$%^&*()-_=+[]{}" else "abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789";
    var pool = RandPool{};
    defer if_secure_zero(&pool.buf, pool.buf.len);
    var generated: [256]u8 = undefined;
    defer if_secure_zero(&generated, generated.len);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        const idx = pool.below(charset.len) orelse return abi.ERR_IO;
        generated[i] = charset[idx];
    }
    if (n >= 4) {
        const classes = [_][]const u8{ "abcdefghjkmnpqrstuvwxyz", "ABCDEFGHJKMNPQRSTUVWXYZ", "23456789", "!@#$%^&*()-_=+[]{}" };
        const class_count: usize = if (include_symbols) 4 else 3;
        var ci: usize = 0;
        while (ci < class_count) : (ci += 1) {
            var present = false;
            for (generated[0..n]) |ch| {
                if (indexOf(classes[ci], &[_]u8{ch}) != null) present = true;
            }
            if (!present) {
                const pick = pool.below(classes[ci].len) orelse return abi.ERR_IO;
                generated[ci] = classes[ci][pick];
            }
        }
        i = n;
        while (i > 1) {
            i -= 1;
            const j = pool.below(i + 1) orelse return abi.ERR_IO;
            const tmp_ch = generated[i];
            generated[i] = generated[j];
            generated[j] = tmp_ch;
        }
    }
    if (!secBufAppend(o, generated[0..n])) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_password_strength(password: ?[*:0]const u8) callconv(.c) c_int {
    const pw = password orelse return 0;
    const s = abi.sliceZ(pw);
    if (s.len == 0) return 0;
    var lower_buf: [256]u8 = undefined;
    const take = @min(s.len, lower_buf.len - 1);
    var li: usize = 0;
    while (li < take) : (li += 1) lower_buf[li] = lower(s[li]);
    const lowered = lower_buf[0..take];
    const common = [_][]const u8{ "password", "123456", "qwerty", "letmein", "admin", "welcome", "iloveyou", "monkey", "dragon", "football", "sunshine", "master", "shadow", "superman", "trustno1", "abc123", "111111", "123123", "password1", "p@ssw0rd" };
    for (common) |item| {
        if (indexOf(lowered, item) != null) return if (s.len >= 16) 1 else 0;
    }
    var classes: c_int = 0;
    var has_lower = false;
    var has_upper = false;
    var has_digit = false;
    var has_symbol = false;
    var distinct: usize = 0;
    var seen: [256]bool = @splat(false);
    for (s) |ch| {
        if (ch >= 'a' and ch <= 'z') has_lower = true;
        if (ch >= 'A' and ch <= 'Z') has_upper = true;
        if (ch >= '0' and ch <= '9') has_digit = true;
        if (!(isAlnum(ch))) has_symbol = true;
        if (!seen[ch]) {
            seen[ch] = true;
            distinct += 1;
        }
    }
    if (has_lower) classes += 1;
    if (has_upper) classes += 1;
    if (has_digit) classes += 1;
    if (has_symbol) classes += 1;
    var score: c_int = 0;
    if (s.len >= 8) score += 1;
    if (s.len >= 12) score += 1;
    if (s.len >= 16) score += 1;
    if (classes >= 3) score += 1;
    if (classes >= 4 and s.len >= 12) score += 1;
    if (distinct <= 4 and score > 1) score = 1;
    var run: usize = 1;
    var max_run: usize = 1;
    var seq: usize = 1;
    var max_seq: usize = 1;
    var i: usize = 1;
    while (i < s.len) : (i += 1) {
        if (s[i] == s[i - 1]) {
            run += 1;
            if (run > max_run) max_run = run;
        } else run = 1;
        if (s[i] == s[i - 1] + 1 or s[i] + 1 == s[i - 1]) {
            seq += 1;
            if (seq > max_seq) max_seq = seq;
        } else seq = 1;
    }
    if (max_run >= 4 and score > 0) score -= 1;
    if (max_seq >= 6 and score > 0) score -= 1;
    if (score > 4) score = 4;
    if (score < 0) score = 0;
    return score;
}
const SyncEntry = extern struct {
    collection: ?[*:0]u8,
    id: ?[*:0]u8,
    payload: ?[*:0]u8,
    device: ?[*:0]u8,
    updated_ms: i64,
    deleted: bool,
};
const SyncStore = extern struct {
    entries: ?[*]SyncEntry,
    len: usize,
    cap: usize,
    device: ?[*:0]u8,
    index: ?*abi.Hash = null,
    total_payload: usize = 0,
    byte_budget: usize = 0,
};
const sync_max_total_payload: usize = 256 * 1024 * 1024;
fn syncBudget(store: *const SyncStore) usize {
    return if (store.byte_budget != 0) store.byte_budget else sync_max_total_payload;
}
export fn if_sync_new(device_id: ?[*:0]const u8) callconv(.c) ?*anyopaque {
    const raw = c.calloc(1, @sizeOf(SyncStore)) orelse return null;
    const store: *SyncStore = @ptrCast(@alignCast(raw));
    if (device_id) |d| {
        if (abi.boundedLen(d, 4096) == null) {
            c.free(raw);
            return null;
        }
    }
    store.device = secDupeZ(device_id orelse "device");
    if (store.device == null) {
        c.free(raw);
        return null;
    }
    return raw;
}
export fn if_sync_destroy(store_in: ?*anyopaque) callconv(.c) void {
    const raw = store_in orelse return;
    const store: *SyncStore = @ptrCast(@alignCast(raw));
    if (store.entries) |entries| {
        var i: usize = 0;
        while (i < store.len) : (i += 1) {
            c.free(entries[i].collection);
            c.free(entries[i].id);
            c.free(entries[i].payload);
            c.free(entries[i].device);
        }
    }
    c.free(store.entries);
    c.free(store.device);
    if (store.index) |idx| if_hash_destroy(idx);
    c.free(raw);
}
fn syncIndexEnsure(store: *SyncStore) bool {
    if (store.index != null) return true;
    const idx = if_hash_new(64) orelse return false;
    store.index = idx;
    if (store.entries) |entries| {
        var i: usize = 0;
        while (i < store.len) : (i += 1) {
            const ec = entries[i].collection orelse continue;
            const ei = entries[i].id orelse continue;
            const key = secIndexKey(abi.sliceZ(ec), abi.sliceZ(ei), false) orelse {
                if_hash_destroy(idx);
                store.index = null;
                return false;
            };
            defer c.free(key);
            if (if_hash_set(idx, key, @ptrFromInt(i + 1)) != abi.OK) {
                if_hash_destroy(idx);
                store.index = null;
                return false;
            }
        }
    }
    return true;
}
fn syncEntryBytes(collection: [*:0]const u8, id: [*:0]const u8, payload: [*:0]const u8, device: [*:0]const u8) usize {
    var total: usize = 64;
    total = abi.satAdd(total, abi.sliceZ(collection).len);
    total = abi.satAdd(total, abi.sliceZ(id).len);
    total = abi.satAdd(total, abi.sliceZ(payload).len);
    total = abi.satAdd(total, abi.sliceZ(device).len);
    return total;
}
fn syncStoredBytes(e: *const SyncEntry) usize {
    return syncEntryBytes(e.collection orelse "", e.id orelse "", e.payload orelse "null", e.device orelse "");
}
fn syncIndexDrop(store: *SyncStore) void {
    if (store.index) |h| if_hash_destroy(h);
    store.index = null;
}
fn syncIndexPut(store: *SyncStore, collection: [*:0]const u8, id: [*:0]const u8, idx: usize) void {
    if (!syncIndexEnsure(store)) return;
    const key = secIndexKey(abi.sliceZ(collection), abi.sliceZ(id), false) orelse {
        syncIndexDrop(store);
        return;
    };
    defer c.free(key);
    if (if_hash_set(store.index, key, @ptrFromInt(idx + 1)) != abi.OK) syncIndexDrop(store);
}
fn syncFind(store: *SyncStore, collection: [*:0]const u8, id: [*:0]const u8) ?usize {
    if (syncIndexEnsure(store)) {
        if (secIndexKey(abi.sliceZ(collection), abi.sliceZ(id), false)) |key| {
            defer c.free(key);
            if (if_hash_get(store.index, key)) |value| {
                const idx = @intFromPtr(value) - 1;
                if (idx < store.len) {
                    if (store.entries) |entries| {
                        const ec = entries[idx].collection orelse return null;
                        const ei = entries[idx].id orelse return null;
                        if (eqSlice(abi.sliceZ(ec), abi.sliceZ(collection)) and eqSlice(abi.sliceZ(ei), abi.sliceZ(id))) return idx;
                    }
                }
                if (store.index) |h| if_hash_destroy(h);
                store.index = null;
                _ = syncIndexEnsure(store);
            } else return null;
        }
    }
    const entries = store.entries orelse return null;
    var i: usize = 0;
    while (i < store.len) : (i += 1) {
        const ec = entries[i].collection orelse continue;
        const ei = entries[i].id orelse continue;
        if (eqSlice(abi.sliceZ(ec), abi.sliceZ(collection)) and eqSlice(abi.sliceZ(ei), abi.sliceZ(id))) return i;
    }
    return null;
}
fn syncWins(new_updated: i64, new_device: [*:0]const u8, old_updated: i64, old_device: [*:0]const u8) bool {
    if (new_updated != old_updated) return new_updated > old_updated;
    return c.strcmp(new_device, old_device) > 0;
}
fn syncWinsFull(new_updated: i64, new_device: [*:0]const u8, new_deleted: bool, new_payload: [*:0]const u8, old_updated: i64, old_device: [*:0]const u8, old_deleted: bool, old_payload: [*:0]const u8) bool {
    if (new_updated != old_updated) return new_updated > old_updated;
    const device_cmp = c.strcmp(new_device, old_device);
    if (device_cmp != 0) return device_cmp > 0;
    if (new_deleted != old_deleted) return new_deleted;
    return c.strcmp(new_payload, old_payload) > 0;
}
export fn if_sync_put(store_in: ?*anyopaque, collection: ?[*:0]const u8, id: ?[*:0]const u8, payload_json: ?[*:0]const u8, updated_ms: i64, deleted: bool) callconv(.c) c_int {
    const raw = store_in orelse return abi.ERR_INVALID;
    const coll = collection orelse return abi.ERR_INVALID;
    const id_ptr = id orelse return abi.ERR_INVALID;
    if (coll[0] == 0 or id_ptr[0] == 0) return abi.ERR_INVALID;
    if (abi.boundedLen(coll, 256) == null or abi.boundedLen(id_ptr, 4096) == null) return abi.ERR_INVALID;
    if (secHasControl(abi.sliceZ(coll)) or secHasControl(abi.sliceZ(id_ptr))) return abi.ERR_INVALID;
    if (payload_json) |payload| {
        if (abi.boundedLen(payload, 4 * 1024 * 1024) == null) return abi.ERR_INVALID;
    }
    const store: *SyncStore = @ptrCast(@alignCast(raw));
    const device: [*:0]const u8 = store.device orelse "device";
    if (syncFind(store, coll, id_ptr)) |idx| {
        const entries = store.entries orelse return abi.ERR_OOM;
        const old_device: [*:0]const u8 = entries[idx].device orelse "";
        if (!syncWinsFull(updated_ms, device, deleted, payload_json orelse "null", entries[idx].updated_ms, old_device, entries[idx].deleted, entries[idx].payload orelse "null")) {
            if (updated_ms == entries[idx].updated_ms and c.strcmp(device, old_device) == 0 and deleted == entries[idx].deleted and c.strcmp(payload_json orelse "null", entries[idx].payload orelse "null") == 0) return abi.OK;
            return 1;
        }
        const old_bytes = syncStoredBytes(&entries[idx]);
        const new_bytes = syncEntryBytes(coll, id_ptr, payload_json orelse "null", device);
        if (abi.satAdd(store.total_payload -| old_bytes, new_bytes) > syncBudget(store)) return abi.ERR_INVALID;
        const new_payload = secDupeZ(payload_json orelse "null") orelse return abi.ERR_OOM;
        const new_device = secDupeZ(device) orelse {
            c.free(new_payload);
            return abi.ERR_OOM;
        };
        c.free(entries[idx].payload);
        entries[idx].payload = new_payload;
        store.total_payload = abi.satAdd(store.total_payload -| old_bytes, new_bytes);
        c.free(entries[idx].device);
        entries[idx].device = new_device;
        entries[idx].updated_ms = updated_ms;
        entries[idx].deleted = deleted;
        return abi.OK;
    }
    if (store.len >= 262144) return abi.ERR_INVALID;
    const entry_bytes = syncEntryBytes(coll, id_ptr, payload_json orelse "null", device);
    if (abi.satAdd(store.total_payload, entry_bytes) > syncBudget(store)) return abi.ERR_INVALID;
    if (store.len == store.cap) {
        const next_cap: usize = if (store.cap != 0) store.cap * 2 else 32;
        const mem = c.realloc(store.entries, next_cap * @sizeOf(SyncEntry)) orelse return abi.ERR_OOM;
        store.entries = @ptrCast(@alignCast(mem));
        store.cap = next_cap;
    }
    const entries = store.entries orelse return abi.ERR_OOM;
    const new_coll = secDupeZ(coll);
    const new_id = secDupeZ(id_ptr);
    const new_payload = secDupeZ(payload_json orelse "null");
    const new_device = secDupeZ(device);
    if (new_coll == null or new_id == null or new_payload == null or new_device == null) {
        c.free(new_coll);
        c.free(new_id);
        c.free(new_payload);
        c.free(new_device);
        return abi.ERR_OOM;
    }
    entries[store.len] = .{ .collection = new_coll, .id = new_id, .payload = new_payload, .device = new_device, .updated_ms = updated_ms, .deleted = deleted };
    syncIndexPut(store, coll, id_ptr, store.len);
    store.total_payload = abi.satAdd(store.total_payload, entry_bytes);
    store.len += 1;
    return abi.OK;
}
export fn if_sync_get(store_in: ?*anyopaque, collection: ?[*:0]const u8, id: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const raw = store_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const coll = collection orelse return abi.ERR_INVALID;
    const id_ptr = id orelse return abi.ERR_INVALID;
    const store: *SyncStore = @ptrCast(@alignCast(raw));
    const idx = syncFind(store, coll, id_ptr) orelse return abi.ERR_NOT_FOUND;
    const entries = store.entries orelse return abi.ERR_NOT_FOUND;
    if (entries[idx].deleted) return abi.ERR_NOT_FOUND;
    const payload: [*:0]const u8 = entries[idx].payload orelse "null";
    if (if_buf_append_str(o, payload) != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_sync_export_since(store_in: ?*anyopaque, since_ms: i64, out: ?*abi.Buf) callconv(.c) c_int {
    const raw = store_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const store: *SyncStore = @ptrCast(@alignCast(raw));
    if (store.entries) |entries| {
        var i: usize = 0;
        while (i < store.len) : (i += 1) {
            if (entries[i].updated_ms < since_ms) continue;
            if (!secBufAppend(o, "{\"collection\":")) return abi.ERR_OOM;
            if (!jsonEscapeAppend(o, entries[i].collection orelse "")) return abi.ERR_OOM;
            if (!secBufAppend(o, ",\"id\":")) return abi.ERR_OOM;
            if (!jsonEscapeAppend(o, entries[i].id orelse "")) return abi.ERR_OOM;
            if (!secBufAppend(o, ",\"payload\":")) return abi.ERR_OOM;
            if (if_buf_append_str(o, entries[i].payload orelse "null") != abi.OK) return abi.ERR_OOM;
            if (!secBufAppend(o, ",\"device\":")) return abi.ERR_OOM;
            if (!jsonEscapeAppend(o, entries[i].device orelse "")) return abi.ERR_OOM;
            if (if_buf_appendf(o, ",\"updated_ms\":%lld,\"deleted\":%s}\n", @as(c_longlong, entries[i].updated_ms), if (entries[i].deleted) @as([*:0]const u8, "true") else @as([*:0]const u8, "false")) != abi.OK) return abi.ERR_OOM;
        }
    }
    return abi.OK;
}
fn jsonFieldString(line: []const u8, field: []const u8, out: *abi.Buf) bool {
    var needle_buf: [64]u8 = undefined;
    if (field.len + 3 > needle_buf.len) return false;
    needle_buf[0] = '"';
    _ = c.memcpy(needle_buf[1..], field.ptr, field.len);
    needle_buf[field.len + 1] = '"';
    needle_buf[field.len + 2] = ':';
    const idx = indexOf(line, needle_buf[0 .. field.len + 3]) orelse return false;
    var pos = idx + field.len + 3;
    while (pos < line.len and (line[pos] == ' ' or line[pos] == '\t')) pos += 1;
    if (pos >= line.len or line[pos] != '"') return false;
    pos += 1;
    while (pos < line.len) {
        const ch = line[pos];
        pos += 1;
        if (ch == '"') return true;
        if (ch == '\\' and pos < line.len) {
            const esc = line[pos];
            pos += 1;
            if (esc == 'u' and pos + 4 <= line.len) {
                var code: u32 = 0;
                var valid = true;
                var h: usize = 0;
                while (h < 4) : (h += 1) {
                    const hc = line[pos + h];
                    const digit: u32 = if (hc >= '0' and hc <= '9') hc - '0' else if (hc >= 'a' and hc <= 'f') hc - 'a' + 10 else if (hc >= 'A' and hc <= 'F') hc - 'A' + 10 else blk: {
                        valid = false;
                        break :blk 0;
                    };
                    code = code * 16 + digit;
                }
                if (valid) {
                    pos += 4;
                    if (code >= 0xD800 and code <= 0xDBFF and pos + 6 <= line.len and line[pos] == '\\' and line[pos + 1] == 'u') {
                        var low_code: u32 = 0;
                        var low_valid = true;
                        var lh: usize = 0;
                        while (lh < 4) : (lh += 1) {
                            const hc = line[pos + 2 + lh];
                            const digit: u32 = if (hc >= '0' and hc <= '9') hc - '0' else if (hc >= 'a' and hc <= 'f') hc - 'a' + 10 else if (hc >= 'A' and hc <= 'F') hc - 'A' + 10 else blk: {
                                low_valid = false;
                                break :blk 0;
                            };
                            low_code = low_code * 16 + digit;
                        }
                        if (low_valid and low_code >= 0xDC00 and low_code <= 0xDFFF) {
                            code = 0x10000 + ((code - 0xD800) << 10) + (low_code - 0xDC00);
                            pos += 6;
                        }
                    }
                    var utf8: [4]u8 = undefined;
                    const utf8_len: usize = if (code < 0x80) 1 else if (code < 0x800) 2 else if (code < 0x10000) 3 else 4;
                    if (utf8_len == 1) {
                        utf8[0] = @intCast(code);
                    } else if (utf8_len == 2) {
                        utf8[0] = @intCast(0xC0 | (code >> 6));
                        utf8[1] = @intCast(0x80 | (code & 0x3F));
                    } else if (utf8_len == 3) {
                        utf8[0] = @intCast(0xE0 | (code >> 12));
                        utf8[1] = @intCast(0x80 | ((code >> 6) & 0x3F));
                        utf8[2] = @intCast(0x80 | (code & 0x3F));
                    } else {
                        utf8[0] = @intCast(0xF0 | (code >> 18));
                        utf8[1] = @intCast(0x80 | ((code >> 12) & 0x3F));
                        utf8[2] = @intCast(0x80 | ((code >> 6) & 0x3F));
                        utf8[3] = @intCast(0x80 | (code & 0x3F));
                    }
                    if (!secBufAppend(out, utf8[0..utf8_len])) return false;
                    continue;
                }
            }
            const decoded: u8 = switch (esc) {
                'n' => '\n',
                'r' => '\r',
                't' => '\t',
                'b' => 8,
                'f' => 12,
                else => esc,
            };
            if (if_buf_append_char(out, decoded) != abi.OK) return false;
        } else if (if_buf_append_char(out, ch) != abi.OK) return false;
    }
    return false;
}
fn jsonFieldInt(line: []const u8, field: []const u8) i64 {
    var needle_buf: [64]u8 = undefined;
    if (field.len + 3 > needle_buf.len) return 0;
    needle_buf[0] = '"';
    _ = c.memcpy(needle_buf[1..], field.ptr, field.len);
    needle_buf[field.len + 1] = '"';
    needle_buf[field.len + 2] = ':';
    const idx = indexOf(line, needle_buf[0 .. field.len + 3]) orelse return 0;
    var pos = idx + field.len + 3;
    while (pos < line.len and (line[pos] == ' ' or line[pos] == '\t')) pos += 1;
    var sign: i64 = 1;
    if (pos < line.len and line[pos] == '-') {
        sign = -1;
        pos += 1;
    }
    var value: i64 = 0;
    while (pos < line.len and line[pos] >= '0' and line[pos] <= '9') {
        value = value * 10 + (line[pos] - '0');
        pos += 1;
    }
    return value * sign;
}
fn jsonFieldRaw(line: []const u8, field: []const u8, out: *abi.Buf) bool {
    var needle_buf: [64]u8 = undefined;
    if (field.len + 3 > needle_buf.len) return false;
    needle_buf[0] = '"';
    _ = c.memcpy(needle_buf[1..], field.ptr, field.len);
    needle_buf[field.len + 1] = '"';
    needle_buf[field.len + 2] = ':';
    const idx = indexOf(line, needle_buf[0 .. field.len + 3]) orelse return false;
    var pos = idx + field.len + 3;
    while (pos < line.len and (line[pos] == ' ' or line[pos] == '\t')) pos += 1;
    const start = pos;
    var depth: i32 = 0;
    var in_string = false;
    var escaped = false;
    while (pos < line.len) {
        const ch = line[pos];
        if (in_string) {
            if (escaped) {
                escaped = false;
            } else if (ch == '\\') {
                escaped = true;
            } else if (ch == '"') in_string = false;
        } else if (ch == '"') {
            in_string = true;
        } else if (ch == '{' or ch == '[') {
            depth += 1;
        } else if (ch == '}' or ch == ']') {
            if (depth == 0) break;
            depth -= 1;
            if (depth == 0) {
                pos += 1;
                break;
            }
        } else if (ch == ',' and depth == 0) break;
        pos += 1;
    }
    return secBufAppend(out, line[start..pos]);
}
const TopFields = struct {
    collection: ?[]const u8 = null,
    id: ?[]const u8 = null,
    payload: ?[]const u8 = null,
    device: ?[]const u8 = null,
    updated_ms: ?[]const u8 = null,
    deleted: ?[]const u8 = null,
};
fn jsonSkipWs(text: []const u8, pos: *usize) void {
    while (pos.* < text.len and (text[pos.*] == ' ' or text[pos.*] == '\t' or text[pos.*] == '\r' or text[pos.*] == '\n')) pos.* += 1;
}
fn jsonScanString(text: []const u8, pos: *usize) ?[]const u8 {
    if (pos.* >= text.len or text[pos.*] != '"') return null;
    const start = pos.*;
    pos.* += 1;
    while (pos.* < text.len) {
        const ch = text[pos.*];
        pos.* += 1;
        if (ch == '\\') {
            if (pos.* < text.len) pos.* += 1;
        } else if (ch == '"') {
            return text[start..pos.*];
        }
    }
    return null;
}
fn jsonScanValue(text: []const u8, pos: *usize) ?[]const u8 {
    jsonSkipWs(text, pos);
    if (pos.* >= text.len) return null;
    const start = pos.*;
    const ch = text[pos.*];
    if (ch == '"') return jsonScanString(text, pos);
    if (ch == '{' or ch == '[') {
        var depth: usize = 0;
        while (pos.* < text.len) {
            const c2 = text[pos.*];
            if (c2 == '"') {
                if (jsonScanString(text, pos) == null) return null;
                continue;
            }
            pos.* += 1;
            if (c2 == '{' or c2 == '[') depth += 1;
            if (c2 == '}' or c2 == ']') {
                depth -= 1;
                if (depth == 0) return text[start..pos.*];
            }
        }
        return null;
    }
    while (pos.* < text.len and text[pos.*] != ',' and text[pos.*] != '}' and text[pos.*] != ' ' and text[pos.*] != '\t' and text[pos.*] != '\r' and text[pos.*] != '\n') pos.* += 1;
    if (pos.* == start) return null;
    return text[start..pos.*];
}
fn jsonDecodeStringToken(token: []const u8, out: *abi.Buf) bool {
    if (token.len < 2 or token[0] != '"' or token[token.len - 1] != '"') return false;
    var wrap = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(wrap.data);
    if (!secBufAppend(&wrap, "{\"v\":")) return false;
    if (!secBufAppend(&wrap, token)) return false;
    if (!secBufAppend(&wrap, "}")) return false;
    const text: []const u8 = if (wrap.data) |d| d[0..wrap.len] else return false;
    return jsonFieldString(text, "v", out);
}
fn jsonTopFields(line: []const u8) ?TopFields {
    var fields = TopFields{};
    var pos: usize = 0;
    jsonSkipWs(line, &pos);
    if (pos >= line.len or line[pos] != '{') return null;
    pos += 1;
    while (true) {
        jsonSkipWs(line, &pos);
        if (pos < line.len and line[pos] == '}') break;
        const key_token = jsonScanString(line, &pos) orelse return null;
        var key_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(key_buf.data);
        if (!jsonDecodeStringToken(key_token, &key_buf)) return null;
        const key: []const u8 = if (key_buf.data) |d| d[0..key_buf.len] else "";
        jsonSkipWs(line, &pos);
        if (pos >= line.len or line[pos] != ':') return null;
        pos += 1;
        const value = jsonScanValue(line, &pos) orelse return null;
        if (eqSlice(key, "collection")) fields.collection = value;
        if (eqSlice(key, "id")) fields.id = value;
        if (eqSlice(key, "payload")) fields.payload = value;
        if (eqSlice(key, "device")) fields.device = value;
        if (eqSlice(key, "updated_ms")) fields.updated_ms = value;
        if (eqSlice(key, "deleted")) fields.deleted = value;
        jsonSkipWs(line, &pos);
        if (pos < line.len and line[pos] == ',') {
            pos += 1;
            continue;
        }
        if (pos < line.len and line[pos] == '}') break;
        return null;
    }
    return fields;
}
fn parseI64Slice(text: []const u8) i64 {
    var pos: usize = 0;
    var sign: i64 = 1;
    if (pos < text.len and text[pos] == '-') {
        sign = -1;
        pos += 1;
    }
    var value: i64 = 0;
    while (pos < text.len and text[pos] >= '0' and text[pos] <= '9') {
        if (value > 922337203685477580) return if (sign < 0) -9223372036854775807 else 9223372036854775807;
        value = value * 10 + (text[pos] - '0');
        pos += 1;
    }
    return value * sign;
}
export fn if_sync_merge(store_in: ?*anyopaque, ndjson: ?[*:0]const u8, out_applied: ?*c_int) callconv(.c) c_int {
    const raw = store_in orelse return abi.ERR_INVALID;
    const text_ptr = ndjson orelse return abi.ERR_INVALID;
    const store: *SyncStore = @ptrCast(@alignCast(raw));
    const merge_limit = @min(@max(syncBudget(store) +| 16 * 1024 * 1024, 64 * 1024 * 1024), 512 * 1024 * 1024);
    const text_len = abi.boundedLen(text_ptr, merge_limit) orelse return abi.ERR_INVALID;
    const text = text_ptr[0..text_len];
    var applied: c_int = 0;
    var pos: usize = 0;
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        const line = trimSlice(text[pos..end]);
        pos = end + 1;
        if (line.len < 2) continue;
        const fields = jsonTopFields(line) orelse continue;
        const coll_token = fields.collection orelse continue;
        const id_token = fields.id orelse continue;
        const payload_raw = fields.payload orelse "null";
        var coll = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        var id_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        var device = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(coll.data);
        defer c.free(id_buf.data);
        defer c.free(device.data);
        if (!jsonDecodeStringToken(coll_token, &coll)) continue;
        if (!jsonDecodeStringToken(id_token, &id_buf)) continue;
        if (fields.device) |device_token| _ = jsonDecodeStringToken(device_token, &device);
        const updated = if (fields.updated_ms) |u| parseI64Slice(u) else 0;
        const deleted = if (fields.deleted) |d| eqSlice(trimSlice(d), "true") else false;
        const coll_z: [*:0]const u8 = if (coll.data) |d| @ptrCast(d) else "";
        const id_z: [*:0]const u8 = if (id_buf.data) |d| @ptrCast(d) else "";
        const payload_z = secDupeSlice(payload_raw) orelse continue;
        defer c.free(payload_z);
        const device_z: [*:0]const u8 = if (device.data) |d| @ptrCast(d) else "";
        if (coll.len == 0 or coll.len > 256 or id_buf.len == 0 or id_buf.len > 4096 or payload_raw.len > 4 * 1024 * 1024 or device.len > 4096) continue;
        if (secHasControl(coll_z[0..coll.len]) or secHasControl(id_z[0..id_buf.len])) continue;
        if (syncFind(store, coll_z, id_z)) |idx| {
            const entries = store.entries orelse continue;
            const old_device: [*:0]const u8 = entries[idx].device orelse "";
            if (!syncWinsFull(updated, device_z, deleted, payload_z, entries[idx].updated_ms, old_device, entries[idx].deleted, entries[idx].payload orelse "null")) continue;
            const old_bytes = syncStoredBytes(&entries[idx]);
            const new_bytes = syncEntryBytes(coll_z, id_z, payload_z, device_z);
            if (abi.satAdd(store.total_payload -| old_bytes, new_bytes) > syncBudget(store)) continue;
            const new_payload = secDupeZ(payload_z) orelse continue;
            const new_device = secDupeZ(device_z) orelse {
                c.free(new_payload);
                continue;
            };
            c.free(entries[idx].payload);
            entries[idx].payload = new_payload;
            store.total_payload = abi.satAdd(store.total_payload -| old_bytes, new_bytes);
            c.free(entries[idx].device);
            entries[idx].device = new_device;
            entries[idx].updated_ms = updated;
            entries[idx].deleted = deleted;
            applied += 1;
        } else {
            const saved_device = store.device;
            store.device = secDupeZ(device_z) orelse continue;
            const rc = if_sync_put(store_in, coll_z, id_z, payload_z, updated, deleted);
            c.free(store.device);
            store.device = saved_device;
            if (rc == abi.OK) applied += 1;
        }
    }
    if (out_applied) |o| o.* = applied;
    return abi.OK;
}
export fn if_sync_count(store_in: ?*const anyopaque) callconv(.c) usize {
    const raw = store_in orelse return 0;
    const store: *const SyncStore = @ptrCast(@alignCast(raw));
    return store.len;
}
export fn if_sync_save(store_in: ?*anyopaque, path: ?[*:0]const u8) callconv(.c) c_int {
    const path_ptr = path orelse return abi.ERR_INVALID;
    var buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(buf.data);
    if (if_sync_export_since(store_in, @as(i64, -9223372036854775807) - 1, &buf) != abi.OK) return abi.ERR_OOM;
    const data: []const u8 = if (buf.data) |d| d[0..buf.len] else "";
    return writeFileAtomic(path_ptr, data, "");
}
export fn if_sync_load(store_in: ?*anyopaque, path: ?[*:0]const u8) callconv(.c) c_int {
    const path_ptr = path orelse return abi.ERR_INVALID;
    const store_raw = store_in orelse return abi.ERR_INVALID;
    const store: *SyncStore = @ptrCast(@alignCast(store_raw));
    const f = c.fopen(path_ptr, "rb") orelse return abi.ERR_IO;
    defer _ = c.fclose(f);
    if (c.fseek(f, 0, 2) != 0) return abi.ERR_IO;
    const size_long = c.ftell(f);
    const load_limit: i64 = @intCast(@min(@max(syncBudget(store) +| 16 * 1024 * 1024, 64 * 1024 * 1024), 512 * 1024 * 1024));
    if (size_long < 0 or size_long > load_limit) return abi.ERR_IO;
    if (c.fseek(f, 0, 0) != 0) return abi.ERR_IO;
    const size: usize = @intCast(size_long);
    const raw = c.malloc(size + 1) orelse return abi.ERR_OOM;
    defer c.free(raw);
    const data: [*]u8 = @ptrCast(raw);
    if (size > 0 and c.fread(data, 1, size, f) != size) return abi.ERR_IO;
    data[size] = 0;
    return if_sync_merge(store_in, @ptrCast(data), null);
}
extern fn if_ext_capture_visible_tab(tab_id: c_int, format: ?[*:0]const u8, quality: c_int, out_data_url: ?*abi.Buf) c_int;
extern fn if_x509_verify_pem(chain_pem: ?[*]const u8, chain_len: usize, anchors_pem: ?[*]const u8, anchors_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) c_int;
const DomAttr = extern struct { name: ?[*:0]u8, value: ?[*:0]u8 };
const DomNode = extern struct {
    id: c_int,
    parent: c_int,
    node_type: c_int,
    name: ?[*:0]u8,
    value: ?[*:0]u8,
    attrs: ?[*]DomAttr,
    attr_len: usize,
    attr_cap: usize,
    removed: bool,
};
const ProfNode = extern struct {
    id: c_int,
    parent: c_int,
    name: ?[*:0]u8,
    url: ?[*:0]u8,
    line: c_int,
    column: c_int,
    hit_count: u64,
};
const HeapObject = extern struct { name: ?[*:0]u8, size: u64, count: u64 };
fn nowUs() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    _ = c.clock_gettime(1, &ts);
    return ts.sec * 1000000 + @divTrunc(ts.nsec, 1000);
}
const DevToolsHost = extern struct {
    eval_fn: ?*const fn (?*anyopaque, [*:0]const u8, *abi.Buf) callconv(.c) c_int,
    dom_fn: ?*const fn (?*anyopaque, *abi.Buf) callconv(.c) c_int,
    navigate_fn: ?*const fn (?*anyopaque, [*:0]const u8) callconv(.c) c_int,
    ud: ?*anyopaque,
};
const DevToolsHost2 = extern struct {
    reload_fn: ?*const fn (?*anyopaque, bool) callconv(.c) c_int,
    input_fn: ?*const fn (?*anyopaque, [*:0]const u8, [*:0]const u8) callconv(.c) c_int,
    gc_fn: ?*const fn (?*anyopaque) callconv(.c) c_int,
    style_fn: ?*const fn (?*anyopaque, c_int, *abi.Buf) callconv(.c) c_int,
    screenshot_fn: ?*const fn (?*anyopaque, [*:0]const u8, c_int, *abi.Buf) callconv(.c) c_int,
    ud: ?*anyopaque,
};
const StrPair = extern struct { key: ?[*:0]u8, value: ?[*:0]u8 };
const BodyEntry = extern struct { id: ?[*:0]u8, body: ?[*:0]u8, base64_encoded: bool };
const ScriptEntry = extern struct { id: c_int, url: ?[*:0]u8, source: ?[*:0]u8 };
const Breakpoint = extern struct { id: ?[*:0]u8, url: ?[*:0]u8, line: c_int, column: c_int };
const DevTools = extern struct {
    host: DevToolsHost,
    next_breakpoint: c_int,
    breakpoints: ?[*]Breakpoint,
    breakpoint_len: usize,
    breakpoint_cap: usize,
    paused: bool,
    console_log: abi.Buf,
    network_log: abi.Buf,
    events: abi.Buf,
    page_url: ?[*:0]u8,
    tab_id: c_int,
    dom_nodes: ?[*]DomNode,
    dom_len: usize,
    dom_cap: usize,
    dom_next_id: c_int,
    dom_raw_json: ?[*:0]u8,
    cookies_json: ?[*:0]u8,
    prof_nodes: ?[*]ProfNode,
    prof_len: usize,
    prof_cap: usize,
    prof_samples: ?[*]c_int,
    prof_sample_times: ?[*]i64,
    prof_sample_len: usize,
    prof_sample_cap: usize,
    prof_stack: [128]c_int,
    prof_running: bool,
    prof_start_us: i64,
    prof_interval_us: i64,
    heap_objects: ?[*]HeapObject,
    heap_len: usize,
    heap_cap: usize,
    heap_tracking: bool,
    created_us: i64,
    console_count: u64,
    network_count: u64,
    host2: DevToolsHost2,
    event_sink: ?*const fn (?*anyopaque, [*:0]const u8) callconv(.c) void,
    event_sink_ud: ?*anyopaque,
    events_flushed: usize,
    bodies: ?[*]BodyEntry,
    body_len: usize,
    body_cap: usize,
    storage: ?[*]StrPair,
    storage_len: usize,
    storage_cap: usize,
    scripts: ?[*]ScriptEntry,
    script_len: usize,
    script_cap: usize,
    next_script_id: c_int,
    input_queue: abi.Buf,
    input_queue_count: usize,
    ua_override: ?[*:0]u8,
    emulated_media: ?[*:0]u8,
    timezone_override: ?[*:0]u8,
    locale_override: ?[*:0]u8,
    inspect_mode: ?[*:0]u8,
    pause_on_exceptions: ?[*:0]u8,
    extra_headers_json: ?[*:0]u8,
    network_conditions_json: ?[*:0]u8,
    metrics_width: c_int,
    metrics_height: c_int,
    metrics_dpr: f64,
    metrics_mobile: bool,
    cpu_throttle: f64,
    geo_lat: f64,
    geo_lon: f64,
    geo_accuracy: f64,
    highlight_node: c_int,
    tracing: bool,
    coverage: bool,
    ignore_cert_errors: bool,
    cache_disabled: bool,
    fetch_enabled: bool,
    bypass_csp: bool,
    lifecycle_events: bool,
    ad_blocking: bool,
    focus_emulation: bool,
    auto_dark_mode: bool,
    document_cookie_disabled: bool,
    idle_override: bool,
    attach_debug_stack: bool,
    skip_all_pauses: bool,
    custom_object_formatter: bool,
    auto_attach: bool,
    discover_targets: bool,
    scrollbars_hidden: bool,
    touch_emulation: bool,
    hardware_concurrency: c_int,
    async_call_stack_depth: c_int,
    max_call_stack_size: c_int,
    blackbox_patterns_json: ?[*:0]u8,
    download_behavior_json: ?[*:0]u8,
    time_domain: ?[*:0]u8,
    virtual_time_policy_json: ?[*:0]u8,
    dom_child_first: ?[*]i32 = null,
    dom_child_next: ?[*]i32 = null,
    dom_child_count: ?[*]usize = null,
    dom_index_len: usize = 0,
    dom_index_dirty: bool = true,
    script_total: usize = 0,
    body_total: usize = 0,
    storage_total: usize = 0,
    prof_last_id: c_int = 0,
    event_flushing: bool = false,
    storage_index: ?[*]u32 = null,
    storage_index_cap: usize = 0,
    storage_index_broken: bool = false,
    storage_index_tomb: usize = 0,
    storage_seed: u64 = 0,
    body_index: ?[*]u32 = null,
    body_index_cap: usize = 0,
    body_index_broken: bool = false,
};
fn bufDropOldestLines(buf: *abi.Buf, keep: usize) void {
    if (buf.len <= keep) return;
    const data = buf.data orelse return;
    var start = buf.len - keep;
    while (start < buf.len and data[start] != '\n') start += 1;
    if (start < buf.len) start += 1;
    const remaining = buf.len - start;
    if (remaining > 0) _ = c.memmove(data, data + start, remaining);
    buf.len = remaining;
    data[buf.len] = 0;
}
fn capDevToolsBuffers(dt: *DevTools) void {
    if (dt.events.len > 4 * 1024 * 1024) {
        if (dt.event_sink != null) {
            flushDevToolsEvents(dt);
            if (dt.events_flushed >= dt.events.len) {
                dt.events.len = 0;
                dt.events_flushed = 0;
                if (dt.events.data) |d| d[0] = 0;
            }
        } else {
            bufDropOldestLines(&dt.events, 2 * 1024 * 1024);
            dt.events_flushed = 0;
        }
    }
    if (dt.console_log.len > 1024 * 1024) bufDropOldestLines(&dt.console_log, 512 * 1024);
    if (dt.network_log.len > 1024 * 1024) bufDropOldestLines(&dt.network_log, 512 * 1024);
}
fn flushDevToolsEvents(dt: *DevTools) void {
    if (dt.event_flushing) return;
    const sink = dt.event_sink orelse {
        if (dt.events.len > 4 * 1024 * 1024) {
            bufDropOldestLines(&dt.events, 2 * 1024 * 1024);
            dt.events_flushed = 0;
        }
        return;
    };
    if (dt.events.data == null) return;
    dt.event_flushing = true;
    defer dt.event_flushing = false;
    while (dt.events_flushed < dt.events.len) {
        const cur_data = dt.events.data orelse return;
        var end = dt.events_flushed;
        while (end < dt.events.len and cur_data[end] != '\n') end += 1;
        if (end >= dt.events.len) break;
        const line = secDupeSlice(cur_data[dt.events_flushed..end]) orelse break;
        dt.events_flushed = end + 1;
        sink(dt.event_sink_ud, line);
        c.free(line);
    }
    if (dt.events_flushed >= dt.events.len and dt.events.len > 65536) {
        dt.events.len = 0;
        dt.events_flushed = 0;
        if (dt.events.data) |d| d[0] = 0;
    }
}
export fn if_devtools_new(host: ?*const DevToolsHost) callconv(.c) ?*anyopaque {
    const raw = c.calloc(1, @sizeOf(DevTools)) orelse return null;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (host) |h| dt.host = h.*;
    dt.next_breakpoint = 1;
    dt.page_url = secDupeZ("about:blank");
    dt.tab_id = -1;
    dt.dom_next_id = 1;
    dt.prof_interval_us = 1000;
    dt.created_us = nowUs();
    dt.next_script_id = 1;
    dt.dom_index_dirty = true;
    dt.storage_seed = @bitCast(nowUs() ^ @as(i64, @intCast(@intFromPtr(dt) & 0x7fffffffffffffff)));
    dt.storage_seed *%= 0x9e3779b97f4a7c15;
    dt.storage_seed ^= dt.storage_seed >> 33;
    dt.events.limit = abi.bufLimitForContent(8 * 1024 * 1024);
    dt.console_log.limit = abi.bufLimitForContent(2 * 1024 * 1024);
    dt.network_log.limit = abi.bufLimitForContent(2 * 1024 * 1024);
    dt.input_queue.limit = abi.bufLimitForContent(4 * 1024 * 1024);
    dt.metrics_width = 1280;
    dt.metrics_height = 720;
    dt.metrics_dpr = 1;
    dt.cpu_throttle = 1;
    return raw;
}
export fn if_devtools_destroy(dt_in: ?*anyopaque) callconv(.c) void {
    const raw = dt_in orelse return;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (dt.breakpoints) |bps| {
        var i: usize = 0;
        while (i < dt.breakpoint_len) : (i += 1) {
            c.free(bps[i].id);
            c.free(bps[i].url);
        }
    }
    c.free(dt.breakpoints);
    c.free(dt.console_log.data);
    c.free(dt.network_log.data);
    c.free(dt.events.data);
    c.free(dt.page_url);
    freeDomNodes(dt);
    c.free(dt.dom_raw_json);
    c.free(dt.cookies_json);
    if (dt.prof_nodes) |nodes| {
        var i: usize = 0;
        while (i < dt.prof_len) : (i += 1) {
            c.free(nodes[i].name);
            c.free(nodes[i].url);
        }
    }
    c.free(dt.prof_nodes);
    c.free(dt.prof_samples);
    c.free(dt.prof_sample_times);
    if (dt.heap_objects) |objs| {
        var i: usize = 0;
        while (i < dt.heap_len) : (i += 1) c.free(objs[i].name);
    }
    c.free(dt.heap_objects);
    if (dt.bodies) |bodies| {
        var i: usize = 0;
        while (i < dt.body_len) : (i += 1) {
            c.free(bodies[i].id);
            c.free(bodies[i].body);
        }
    }
    c.free(dt.bodies);
    c.free(dt.body_index);
    if (dt.storage) |items| {
        var i: usize = 0;
        while (i < dt.storage_len) : (i += 1) {
            c.free(items[i].key);
            c.free(items[i].value);
        }
    }
    c.free(dt.storage);
    c.free(dt.storage_index);
    if (dt.scripts) |scripts| {
        var i: usize = 0;
        while (i < dt.script_len) : (i += 1) {
            c.free(scripts[i].url);
            c.free(scripts[i].source);
        }
    }
    c.free(dt.scripts);
    c.free(dt.input_queue.data);
    c.free(dt.ua_override);
    c.free(dt.emulated_media);
    c.free(dt.timezone_override);
    c.free(dt.locale_override);
    c.free(dt.inspect_mode);
    c.free(dt.pause_on_exceptions);
    c.free(dt.extra_headers_json);
    c.free(dt.network_conditions_json);
    c.free(dt.blackbox_patterns_json);
    c.free(dt.download_behavior_json);
    c.free(dt.time_domain);
    c.free(dt.virtual_time_policy_json);
    c.free(raw);
}
export fn if_devtools_console(dt_in: ?*anyopaque, level: ?[*:0]const u8, text: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    capDevToolsBuffers(dt);
    const log_mark = dt.console_log.len;
    const ev_mark = dt.events.len;
    const ok = secBufAppend(&dt.console_log, "{\"type\":") and
        jsonEscapeAppendCap(&dt.console_log, level orelse "log", 4096) and
        secBufAppend(&dt.console_log, ",\"text\":") and
        jsonEscapeAppendCap(&dt.console_log, text orelse "", 256 * 1024) and
        secBufAppend(&dt.console_log, "}\n") and
        secBufAppend(&dt.events, "{\"method\":\"Runtime.consoleAPICalled\",\"params\":{\"type\":") and
        jsonEscapeAppendCap(&dt.events, level orelse "log", 4096) and
        secBufAppend(&dt.events, ",\"args\":[{\"type\":\"string\",\"value\":") and
        jsonEscapeAppendCap(&dt.events, text orelse "", 256 * 1024) and
        secBufAppend(&dt.events, "}]}}\n");
    if (!ok) {
        bufRollback(&dt.console_log, log_mark);
        bufRollback(&dt.events, ev_mark);
        if (dt.events_flushed > dt.events.len) dt.events_flushed = dt.events.len;
        return abi.ERR_OOM;
    }
    dt.console_count +%= 1;
    flushDevToolsEvents(dt);
    capDevToolsBuffers(dt);
    return abi.OK;
}
export fn if_devtools_network(dt_in: ?*anyopaque, request_id: ?[*:0]const u8, url: ?[*:0]const u8, method: ?[*:0]const u8, status: c_int) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    capDevToolsBuffers(dt);
    const log_mark = dt.network_log.len;
    const ev_mark = dt.events.len;
    const ok = secBufAppend(&dt.network_log, "{\"requestId\":") and
        jsonEscapeAppendCap(&dt.network_log, request_id orelse "", 4096) and
        secBufAppend(&dt.network_log, ",\"url\":") and
        jsonEscapeAppendCap(&dt.network_log, url orelse "", 256 * 1024) and
        secBufAppend(&dt.network_log, ",\"method\":") and
        jsonEscapeAppendCap(&dt.network_log, method orelse "GET", 4096) and
        if_buf_appendf(&dt.network_log, ",\"status\":%d}\n", status) == abi.OK and
        secBufAppend(&dt.events, "{\"method\":\"Network.responseReceived\",\"params\":{\"requestId\":") and
        jsonEscapeAppendCap(&dt.events, request_id orelse "", 4096) and
        if_buf_appendf(&dt.events, ",\"response\":{\"status\":%d,\"url\":", status) == abi.OK and
        jsonEscapeAppendCap(&dt.events, url orelse "", 256 * 1024) and
        secBufAppend(&dt.events, "}}}\n");
    if (!ok) {
        bufRollback(&dt.network_log, log_mark);
        bufRollback(&dt.events, ev_mark);
        if (dt.events_flushed > dt.events.len) dt.events_flushed = dt.events.len;
        return abi.ERR_OOM;
    }
    dt.network_count +%= 1;
    flushDevToolsEvents(dt);
    capDevToolsBuffers(dt);
    return abi.OK;
}
export fn if_devtools_drain_events(dt_in: ?*anyopaque, out: ?*abi.Buf) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (dt.events.len > 0) {
        const data = dt.events.data orelse return abi.ERR_OOM;
        if (!secBufAppend(o, data[0..dt.events.len])) return abi.ERR_OOM;
    }
    dt.events.len = 0;
    dt.events_flushed = 0;
    if (dt.events.data) |d| d[0] = 0;
    return abi.OK;
}
fn freeDomNodes(dt: *DevTools) void {
    if (dt.dom_nodes) |nodes| {
        var i: usize = 0;
        while (i < dt.dom_len) : (i += 1) {
            c.free(nodes[i].name);
            c.free(nodes[i].value);
            if (nodes[i].attrs) |attrs| {
                var j: usize = 0;
                while (j < nodes[i].attr_len) : (j += 1) {
                    c.free(attrs[j].name);
                    c.free(attrs[j].value);
                }
            }
            c.free(nodes[i].attrs);
        }
    }
    c.free(dt.dom_nodes);
    c.free(dt.dom_child_first);
    c.free(dt.dom_child_next);
    c.free(dt.dom_child_count);
    dt.dom_child_first = null;
    dt.dom_child_next = null;
    dt.dom_child_count = null;
    dt.dom_index_len = 0;
    dt.dom_index_dirty = true;
    dt.dom_nodes = null;
    dt.dom_len = 0;
    dt.dom_cap = 0;
    dt.dom_next_id = 1;
}
fn domAddNode(dt: *DevTools, parent: c_int, node_type: c_int, name_in: []const u8, value_in: []const u8) ?c_int {
    if (dt.dom_len >= 262144) return null;
    const name = name_in[0..@min(name_in.len, 4096)];
    const value = value_in[0..@min(value_in.len, 1024 * 1024)];
    if (dt.dom_len == dt.dom_cap) {
        const next_cap: usize = if (dt.dom_cap != 0) dt.dom_cap * 2 else 64;
        const mem = c.realloc(dt.dom_nodes, next_cap * @sizeOf(DomNode)) orelse return null;
        dt.dom_nodes = @ptrCast(@alignCast(mem));
        dt.dom_cap = next_cap;
    }
    const nodes = dt.dom_nodes orelse return null;
    const id = dt.dom_next_id;
    dt.dom_next_id += 1;
    nodes[dt.dom_len] = .{
        .id = id,
        .parent = parent,
        .node_type = node_type,
        .name = secDupeSlice(name),
        .value = secDupeSlice(value),
        .attrs = null,
        .attr_len = 0,
        .attr_cap = 0,
        .removed = false,
    };
    if (nodes[dt.dom_len].name == null) return null;
    dt.dom_len += 1;
    dt.dom_index_dirty = true;
    return id;
}
fn domFind(dt: *DevTools, id: c_int) ?*DomNode {
    const nodes = dt.dom_nodes orelse return null;
    if (id >= 1) {
        const idx: usize = @intCast(id - 1);
        if (idx < dt.dom_len and nodes[idx].id == id and !nodes[idx].removed) return &nodes[idx];
    }
    var i: usize = 0;
    while (i < dt.dom_len) : (i += 1) {
        if (nodes[i].id == id and !nodes[i].removed) return &nodes[i];
    }
    return null;
}
fn domAttrGet(node: *const DomNode, name: []const u8) ?[]const u8 {
    const attrs = node.attrs orelse return null;
    var i: usize = 0;
    while (i < node.attr_len) : (i += 1) {
        const an = attrs[i].name orelse continue;
        if (ciEqSlice(abi.sliceZ(an), name)) return abi.sliceZ(attrs[i].value orelse "");
    }
    return null;
}
fn domAttrSet(node: *DomNode, name_in: []const u8, value_in: []const u8) bool {
    const name = name_in[0..@min(name_in.len, 4096)];
    const value = value_in[0..@min(value_in.len, 1024 * 1024)];
    if (node.attrs) |attrs| {
        var i: usize = 0;
        while (i < node.attr_len) : (i += 1) {
            const an = attrs[i].name orelse continue;
            if (ciEqSlice(abi.sliceZ(an), name)) {
                c.free(attrs[i].value);
                attrs[i].value = secDupeSlice(value);
                return attrs[i].value != null;
            }
        }
    }
    if (node.attr_len >= 1024) return false;
    if (node.attr_len == node.attr_cap) {
        const next_cap: usize = if (node.attr_cap != 0) node.attr_cap * 2 else 8;
        const mem = c.realloc(node.attrs, next_cap * @sizeOf(DomAttr)) orelse return false;
        node.attrs = @ptrCast(@alignCast(mem));
        node.attr_cap = next_cap;
    }
    const attrs = node.attrs orelse return false;
    attrs[node.attr_len].name = secDupeSlice(name);
    attrs[node.attr_len].value = secDupeSlice(value);
    if (attrs[node.attr_len].name == null) return false;
    node.attr_len += 1;
    return true;
}
fn isVoidElement(tag: []const u8) bool {
    const voids = [_][]const u8{ "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr" };
    for (voids) |v| {
        if (ciEqSlice(tag, v)) return true;
    }
    return false;
}
fn upperSlice(dst: []u8, src: []const u8) []const u8 {
    const n = @min(dst.len, src.len);
    var i: usize = 0;
    while (i < n) : (i += 1) {
        var ch = src[i];
        if (ch >= 'a' and ch <= 'z') ch -= 32;
        dst[i] = ch;
    }
    return dst[0..n];
}
fn lowerSlice(dst: []u8, src: []const u8) []const u8 {
    const n = @min(dst.len, src.len);
    var i: usize = 0;
    while (i < n) : (i += 1) dst[i] = lower(src[i]);
    return dst[0..n];
}
fn parseDomHtml(dt: *DevTools, html: []const u8) bool {
    freeDomNodes(dt);
    c.free(dt.dom_raw_json);
    dt.dom_raw_json = null;
    const root_id = domAddNode(dt, 0, 9, "#document", "") orelse return false;
    var stack: [256]c_int = undefined;
    var stack_len: usize = 0;
    stack[stack_len] = root_id;
    stack_len += 1;
    var pos: usize = 0;
    while (pos < html.len) {
        if (html[pos] != '<') {
            const start = pos;
            while (pos < html.len and html[pos] != '<') pos += 1;
            var text = html[start..pos];
            while (text.len > 0 and (text[0] == ' ' or text[0] == '\t' or text[0] == '\n' or text[0] == '\r')) text = text[1..];
            while (text.len > 0 and (text[text.len - 1] == ' ' or text[text.len - 1] == '\t' or text[text.len - 1] == '\n' or text[text.len - 1] == '\r')) text = text[0 .. text.len - 1];
            if (text.len > 0) {
                _ = domAddNode(dt, stack[stack_len - 1], 3, "#text", text) orelse return false;
            }
            continue;
        }
        if (pos + 3 < html.len and html[pos + 1] == '!' and html[pos + 2] == '-' and html[pos + 3] == '-') {
            const end = indexOf(html[pos + 4 ..], "-->") orelse html.len - pos - 4;
            const text = html[pos + 4 .. pos + 4 + end];
            _ = domAddNode(dt, stack[stack_len - 1], 8, "#comment", text) orelse return false;
            pos = @min(html.len, pos + 4 + end + 3);
            continue;
        }
        var gt = pos + 1;
        var quote: u8 = 0;
        while (gt < html.len) : (gt += 1) {
            const ch = html[gt];
            if (quote != 0) {
                if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '>') break;
        }
        if (gt >= html.len) break;
        const inside = html[pos + 1 .. gt];
        pos = gt + 1;
        if (inside.len == 0) continue;
        if (inside[0] == '!') {
            var name_end: usize = 1;
            while (name_end < inside.len and inside[name_end] != ' ' and inside[name_end] != '\t') name_end += 1;
            _ = domAddNode(dt, stack[stack_len - 1], 10, inside[1..name_end], "") orelse return false;
            continue;
        }
        if (inside[0] == '/') {
            var name_end: usize = 1;
            while (name_end < inside.len and inside[name_end] != ' ' and inside[name_end] != '\t' and inside[name_end] != '/') name_end += 1;
            const tag = inside[1..name_end];
            var k = stack_len;
            while (k > 1) {
                k -= 1;
                if (domFind(dt, stack[k])) |node| {
                    if (ciEqSlice(abi.sliceZ(node.name orelse ""), tag)) {
                        stack_len = k;
                        break;
                    }
                }
            }
            continue;
        }
        var name_end: usize = 0;
        while (name_end < inside.len and inside[name_end] != ' ' and inside[name_end] != '\t' and inside[name_end] != '\n' and inside[name_end] != '/' ) name_end += 1;
        const tag_raw = inside[0..name_end];
        if (tag_raw.len == 0) continue;
        var upper_buf: [128]u8 = undefined;
        const tag_upper = upperSlice(&upper_buf, tag_raw);
        const node_id = domAddNode(dt, stack[stack_len - 1], 1, tag_upper, "") orelse return false;
        var self_closing = false;
        var p = name_end;
        while (p < inside.len) {
            while (p < inside.len and (inside[p] == ' ' or inside[p] == '\t' or inside[p] == '\n' or inside[p] == '\r')) p += 1;
            if (p >= inside.len) break;
            if (inside[p] == '/') {
                self_closing = true;
                p += 1;
                continue;
            }
            const attr_start = p;
            while (p < inside.len and inside[p] != '=' and inside[p] != ' ' and inside[p] != '\t' and inside[p] != '/') p += 1;
            const attr_name = inside[attr_start..p];
            while (p < inside.len and (inside[p] == ' ' or inside[p] == '\t')) p += 1;
            var attr_value: []const u8 = "";
            if (p < inside.len and inside[p] == '=') {
                p += 1;
                while (p < inside.len and (inside[p] == ' ' or inside[p] == '\t')) p += 1;
                if (p < inside.len and (inside[p] == '"' or inside[p] == '\'')) {
                    const q = inside[p];
                    p += 1;
                    const v_start = p;
                    while (p < inside.len and inside[p] != q) p += 1;
                    attr_value = inside[v_start..p];
                    if (p < inside.len) p += 1;
                } else {
                    const v_start = p;
                    while (p < inside.len and inside[p] != ' ' and inside[p] != '\t' and inside[p] != '/') p += 1;
                    attr_value = inside[v_start..p];
                }
            }
            if (attr_name.len > 0) {
                if (domFind(dt, node_id)) |node| {
                    if (!domAttrSet(node, attr_name, attr_value)) return false;
                }
            }
        }
        if (!self_closing and !isVoidElement(tag_raw)) {
            if (stack_len < stack.len) {
                stack[stack_len] = node_id;
                stack_len += 1;
            }
            if (ciEqSlice(tag_raw, "script") or ciEqSlice(tag_raw, "style") or ciEqSlice(tag_raw, "textarea") or ciEqSlice(tag_raw, "title")) {
                var close_buf: [160]u8 = undefined;
                var lower_buf: [128]u8 = undefined;
                const tag_lower = lowerSlice(&lower_buf, tag_raw);
                close_buf[0] = '<';
                close_buf[1] = '/';
                _ = c.memcpy(close_buf[2..], tag_lower.ptr, tag_lower.len);
                const close_tag = close_buf[0 .. 2 + tag_lower.len];
                var search: usize = 0;
                var found: ?usize = null;
                while (search + close_tag.len <= html.len - pos) : (search += 1) {
                    if (ciEqSlice(html[pos + search .. pos + search + close_tag.len], close_tag)) {
                        found = search;
                        break;
                    }
                }
                const text_len = found orelse (html.len - pos);
                if (text_len > 0) {
                    _ = domAddNode(dt, node_id, 3, "#text", html[pos .. pos + text_len]) orelse return false;
                }
                pos += text_len;
            }
        }
    }
    return true;
}
fn refreshDom(dt: *DevTools) void {
    if (dt.host.dom_fn) |dom_fn| {
        var dom = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(dom.data);
        if (dom_fn(dt.host.ud, &dom) == abi.OK and dom.len > 0) {
            const data = dom.data orelse return;
            const text = data[0..dom.len];
            var start: usize = 0;
            while (start < text.len and (text[start] == ' ' or text[start] == '\t' or text[start] == '\n' or text[start] == '\r')) start += 1;
            if (start < text.len and text[start] == '{' and indexOf(text, "\"nodeName\"") != null) {
                c.free(dt.dom_raw_json);
                dt.dom_raw_json = secDupeSlice(text);
                freeDomNodes(dt);
                return;
            }
            if (text.len <= 16 * 1024 * 1024) _ = parseDomHtml(dt, text);
        }
    }
}
fn domEnsureChildIndex(dt: *DevTools) bool {
    if (!dt.dom_index_dirty and dt.dom_index_len == dt.dom_len and dt.dom_child_first != null) return true;
    c.free(dt.dom_child_first);
    c.free(dt.dom_child_next);
    c.free(dt.dom_child_count);
    dt.dom_child_first = null;
    dt.dom_child_next = null;
    dt.dom_child_count = null;
    const n = @max(dt.dom_len, 1);
    const first_raw = c.malloc(n * @sizeOf(i32)) orelse return false;
    const next_raw = c.malloc(n * @sizeOf(i32)) orelse {
        c.free(first_raw);
        return false;
    };
    const count_raw = c.calloc(n, @sizeOf(usize)) orelse {
        c.free(first_raw);
        c.free(next_raw);
        return false;
    };
    const first: [*]i32 = @ptrCast(@alignCast(first_raw));
    const next: [*]i32 = @ptrCast(@alignCast(next_raw));
    const count: [*]usize = @ptrCast(@alignCast(count_raw));
    for (0..dt.dom_len) |i| {
        first[i] = -1;
        next[i] = -1;
    }
    if (dt.dom_nodes) |nodes| {
        var i = dt.dom_len;
        while (i > 0) {
            i -= 1;
            if (nodes[i].removed or nodes[i].parent < 1) continue;
            const parent_idx: usize = @intCast(nodes[i].parent - 1);
            if (parent_idx >= dt.dom_len or nodes[parent_idx].id != nodes[i].parent or nodes[parent_idx].removed) continue;
            next[i] = first[parent_idx];
            first[parent_idx] = @intCast(i);
            count[parent_idx] += 1;
        }
    }
    dt.dom_child_first = first;
    dt.dom_child_next = next;
    dt.dom_child_count = count;
    dt.dom_index_len = dt.dom_len;
    dt.dom_index_dirty = false;
    return true;
}
fn domNodeIndex(dt: *DevTools, node: *const DomNode) ?usize {
    const nodes = dt.dom_nodes orelse return null;
    if (node.id >= 1) {
        const idx: usize = @intCast(node.id - 1);
        if (idx < dt.dom_len and &nodes[idx] == node) return idx;
    }
    return null;
}
fn domNodeJson(dt: *DevTools, node: *const DomNode, depth: c_int, out: *abi.Buf) bool {
    if (if_buf_appendf(out, "{\"nodeId\":%d,\"backendNodeId\":%d,\"nodeType\":%d,\"nodeName\":", node.id, node.id, node.node_type) != abi.OK) return false;
    if (!jsonEscapeAppend(out, node.name orelse "")) return false;
    if (node.node_type == 1) {
        var lower_buf: [128]u8 = undefined;
        const local = lowerSlice(&lower_buf, abi.sliceZ(node.name orelse ""));
        if (!secBufAppend(out, ",\"localName\":")) return false;
        var local_z: [129]u8 = undefined;
        _ = c.memcpy(&local_z, local.ptr, local.len);
        local_z[local.len] = 0;
        if (!jsonEscapeAppend(out, @ptrCast(&local_z))) return false;
    }
    if (!secBufAppend(out, ",\"nodeValue\":")) return false;
    if (!jsonEscapeAppend(out, node.value orelse "")) return false;
    if (node.node_type == 9) {
        if (!secBufAppend(out, ",\"documentURL\":")) return false;
        if (!jsonEscapeAppend(out, dt.page_url orelse "about:blank")) return false;
        if (!secBufAppend(out, ",\"baseURL\":")) return false;
        if (!jsonEscapeAppend(out, dt.page_url orelse "about:blank")) return false;
    }
    if (node.attr_len > 0) {
        if (!secBufAppend(out, ",\"attributes\":[")) return false;
        const attrs = node.attrs orelse return false;
        var i: usize = 0;
        while (i < node.attr_len) : (i += 1) {
            if (i > 0 and !secBufAppend(out, ",")) return false;
            if (!jsonEscapeAppend(out, attrs[i].name orelse "")) return false;
            if (!secBufAppend(out, ",")) return false;
            if (!jsonEscapeAppend(out, attrs[i].value orelse "")) return false;
        }
        if (!secBufAppend(out, "]")) return false;
    }
    if (!domEnsureChildIndex(dt)) return false;
    const node_idx = domNodeIndex(dt, node);
    const child_count: usize = if (node_idx) |idx| dt.dom_child_count.?[idx] else 0;
    if (if_buf_appendf(out, ",\"childNodeCount\":%zu", child_count) != abi.OK) return false;
    if (depth != 0 and child_count > 0) {
        if (!secBufAppend(out, ",\"children\":[")) return false;
        var first = true;
        if (dt.dom_nodes) |nodes| {
            var child = dt.dom_child_first.?[node_idx.?];
            while (child >= 0) {
                const i: usize = @intCast(child);
                if (!first and !secBufAppend(out, ",")) return false;
                first = false;
                if (!domNodeJson(dt, &nodes[i], if (depth > 0) depth - 1 else depth, out)) return false;
                child = dt.dom_child_next.?[i];
            }
        }
        if (!secBufAppend(out, "]")) return false;
    }
    return secBufAppend(out, "}");
}
fn domOuterHtml(dt: *DevTools, node: *const DomNode, out: *abi.Buf) bool {
    if (node.node_type == 3 or node.node_type == 8) {
        return secBufAppend(out, abi.sliceZ(node.value orelse ""));
    }
    if (node.node_type == 9) {
        if (!domEnsureChildIndex(dt)) return false;
        if (dt.dom_nodes) |nodes| {
            if (domNodeIndex(dt, node)) |node_idx| {
                var child = dt.dom_child_first.?[node_idx];
                while (child >= 0) {
                    const i: usize = @intCast(child);
                    if (!domOuterHtml(dt, &nodes[i], out)) return false;
                    child = dt.dom_child_next.?[i];
                }
            }
        }
        return true;
    }
    if (node.node_type != 1) return true;
    var lower_buf: [128]u8 = undefined;
    const tag = lowerSlice(&lower_buf, abi.sliceZ(node.name orelse ""));
    if (!secBufAppend(out, "<")) return false;
    if (!secBufAppend(out, tag)) return false;
    if (node.attrs) |attrs| {
        var i: usize = 0;
        while (i < node.attr_len) : (i += 1) {
            if (!secBufAppend(out, " ")) return false;
            if (!secBufAppend(out, abi.sliceZ(attrs[i].name orelse ""))) return false;
            if (!secBufAppend(out, "=\"")) return false;
            if (!secBufAppend(out, abi.sliceZ(attrs[i].value orelse ""))) return false;
            if (!secBufAppend(out, "\"")) return false;
        }
    }
    if (!secBufAppend(out, ">")) return false;
    if (isVoidElement(tag)) return true;
    if (!domEnsureChildIndex(dt)) return false;
    if (dt.dom_nodes) |nodes| {
        if (domNodeIndex(dt, node)) |node_idx| {
            var child = dt.dom_child_first.?[node_idx];
            while (child >= 0) {
                const i: usize = @intCast(child);
                if (!domOuterHtml(dt, &nodes[i], out)) return false;
                child = dt.dom_child_next.?[i];
            }
        }
    }
    if (!secBufAppend(out, "</")) return false;
    if (!secBufAppend(out, tag)) return false;
    return secBufAppend(out, ">");
}
fn selectorIdentEnd(s: []const u8, start: usize) usize {
    var i = start;
    while (i < s.len) : (i += 1) {
        const ch = s[i];
        if (!((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_' or ch >= 0x80)) break;
    }
    return i;
}
fn matchCompound(dt: *DevTools, node: *const DomNode, sel: []const u8) bool {
    if (node.node_type != 1) return false;
    var i: usize = 0;
    if (i < sel.len and sel[i] == '*') {
        i += 1;
    } else if (i < sel.len and ((sel[i] >= 'a' and sel[i] <= 'z') or (sel[i] >= 'A' and sel[i] <= 'Z'))) {
        const end = selectorIdentEnd(sel, i);
        if (!ciEqSlice(abi.sliceZ(node.name orelse ""), sel[i..end])) return false;
        i = end;
    }
    while (i < sel.len) {
        const ch = sel[i];
        if (ch == '#' or ch == '.') {
            const end = selectorIdentEnd(sel, i + 1);
            if (end == i + 1) return false;
            const want = sel[i + 1 .. end];
            if (ch == '#') {
                const id_value = domAttrGet(node, "id") orelse return false;
                if (!ciEqSlice(id_value, want)) return false;
            } else {
                const class_value = domAttrGet(node, "class") orelse return false;
                var found = false;
                var p: usize = 0;
                while (p < class_value.len) {
                    while (p < class_value.len and (class_value[p] == ' ' or class_value[p] == '\t')) p += 1;
                    const start = p;
                    while (p < class_value.len and class_value[p] != ' ' and class_value[p] != '\t') p += 1;
                    if (p > start and ciEqSlice(class_value[start..p], want)) found = true;
                }
                if (!found) return false;
            }
            i = end;
        } else if (ch == '[') {
            var end = i + 1;
            var quote: u8 = 0;
            while (end < sel.len) : (end += 1) {
                if (quote != 0) {
                    if (sel[end] == quote) quote = 0;
                } else if (sel[end] == '"' or sel[end] == '\'') quote = sel[end] else if (sel[end] == ']') break;
            }
            if (end >= sel.len) return false;
            const inside = sel[i + 1 .. end];
            var op_pos: ?usize = null;
            var op_len: usize = 1;
            var op: u8 = '=';
            var k: usize = 0;
            while (k < inside.len) : (k += 1) {
                if (inside[k] == '=') {
                    op_pos = k;
                    if (k > 0 and (inside[k - 1] == '*' or inside[k - 1] == '^' or inside[k - 1] == '$' or inside[k - 1] == '~' or inside[k - 1] == '|')) {
                        op = inside[k - 1];
                        op_pos = k - 1;
                        op_len = 2;
                    }
                    break;
                }
            }
            if (op_pos == null) {
                var name = inside;
                while (name.len > 0 and name[0] == ' ') name = name[1..];
                while (name.len > 0 and name[name.len - 1] == ' ') name = name[0 .. name.len - 1];
                if (domAttrGet(node, name) == null) return false;
            } else {
                var name = inside[0..op_pos.?];
                while (name.len > 0 and name[name.len - 1] == ' ') name = name[0 .. name.len - 1];
                var want = inside[op_pos.? + op_len ..];
                while (want.len > 0 and want[0] == ' ') want = want[1..];
                while (want.len > 0 and want[want.len - 1] == ' ') want = want[0 .. want.len - 1];
                if (want.len >= 2 and (want[0] == '"' or want[0] == '\'') and want[want.len - 1] == want[0]) want = want[1 .. want.len - 1];
                const actual = domAttrGet(node, name) orelse return false;
                const ok = switch (op) {
                    '=' => ciEqSlice(actual, want),
                    '*' => indexOf(actual, want) != null,
                    '^' => actual.len >= want.len and ciEqSlice(actual[0..want.len], want),
                    '$' => actual.len >= want.len and ciEqSlice(actual[actual.len - want.len ..], want),
                    '~' => blk: {
                        var found = false;
                        var p: usize = 0;
                        while (p < actual.len) {
                            while (p < actual.len and actual[p] == ' ') p += 1;
                            const start = p;
                            while (p < actual.len and actual[p] != ' ') p += 1;
                            if (p > start and ciEqSlice(actual[start..p], want)) found = true;
                        }
                        break :blk found;
                    },
                    '|' => ciEqSlice(actual, want) or (actual.len > want.len and ciEqSlice(actual[0..want.len], want) and actual[want.len] == '-'),
                    else => false,
                };
                if (!ok) return false;
            }
            i = end + 1;
        } else if (ch == ':') {
            const end = selectorIdentEnd(sel, i + 1);
            const pseudo = sel[i + 1 .. end];
            var arg: []const u8 = "";
            var next = end;
            if (next < sel.len and sel[next] == '(') {
                var depth: usize = 0;
                var k = next;
                while (k < sel.len) : (k += 1) {
                    if (sel[k] == '(') depth += 1;
                    if (sel[k] == ')') {
                        depth -= 1;
                        if (depth == 0) break;
                    }
                }
                if (k >= sel.len) return false;
                arg = sel[next + 1 .. k];
                next = k + 1;
            }
            if (ciEqSlice(pseudo, "root")) {
                if (!ciEqSlice(abi.sliceZ(node.name orelse ""), "HTML")) return false;
            } else if (ciEqSlice(pseudo, "empty")) {
                if (dt.dom_nodes) |nodes| {
                    var k: usize = 0;
                    while (k < dt.dom_len) : (k += 1) {
                        if (nodes[k].parent == node.id and !nodes[k].removed) return false;
                    }
                }
            } else if (ciEqSlice(pseudo, "first-child") or ciEqSlice(pseudo, "last-child") or ciEqSlice(pseudo, "nth-child") or ciEqSlice(pseudo, "first-of-type") or ciEqSlice(pseudo, "last-of-type")) {
                var index: usize = 0;
                var total: usize = 0;
                var self_index: usize = 0;
                if (dt.dom_nodes) |nodes| {
                    var k: usize = 0;
                    while (k < dt.dom_len) : (k += 1) {
                        if (nodes[k].parent != node.parent or nodes[k].removed or nodes[k].node_type != 1) continue;
                        if ((ciEqSlice(pseudo, "first-of-type") or ciEqSlice(pseudo, "last-of-type")) and !ciEqSlice(abi.sliceZ(nodes[k].name orelse ""), abi.sliceZ(node.name orelse ""))) continue;
                        index += 1;
                        total = index;
                        if (nodes[k].id == node.id) self_index = index;
                    }
                }
                if (ciEqSlice(pseudo, "first-child") or ciEqSlice(pseudo, "first-of-type")) {
                    if (self_index != 1) return false;
                } else if (ciEqSlice(pseudo, "last-child") or ciEqSlice(pseudo, "last-of-type")) {
                    if (self_index != total or total == 0) return false;
                } else {
                    var want: i64 = 0;
                    var valid = arg.len > 0;
                    for (arg) |d| {
                        if (d >= '0' and d <= '9') {
                            want = want * 10 + (d - '0');
                        } else if (d != ' ') valid = false;
                    }
                    if (ciEqSlice(arg, "odd")) {
                        if (self_index % 2 != 1) return false;
                    } else if (ciEqSlice(arg, "even")) {
                        if (self_index % 2 != 0) return false;
                    } else if (!valid or @as(i64, @intCast(self_index)) != want) return false;
                }
            } else if (ciEqSlice(pseudo, "not")) {
                if (matchCompound(dt, node, arg)) return false;
            } else if (ciEqSlice(pseudo, "checked")) {
                if (domAttrGet(node, "checked") == null) return false;
            } else if (ciEqSlice(pseudo, "disabled")) {
                if (domAttrGet(node, "disabled") == null) return false;
            } else if (ciEqSlice(pseudo, "enabled")) {
                if (domAttrGet(node, "disabled") != null) return false;
            } else return false;
            i = next;
        } else return false;
    }
    return true;
}
fn matchSelectorGroup(dt: *DevTools, node: *const DomNode, group: []const u8) bool {
    var compounds: [32][]const u8 = undefined;
    var combinators: [32]u8 = undefined;
    var count: usize = 0;
    var i: usize = 0;
    var pending: u8 = ' ';
    while (i < group.len) {
        while (i < group.len and (group[i] == ' ' or group[i] == '\t')) i += 1;
        if (i >= group.len) break;
        if (group[i] == '>' or group[i] == '+' or group[i] == '~') {
            pending = group[i];
            i += 1;
            continue;
        }
        const start = i;
        var depth: usize = 0;
        var quote: u8 = 0;
        while (i < group.len) : (i += 1) {
            const ch = group[i];
            if (quote != 0) {
                if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') quote = ch else if (ch == '[' or ch == '(') depth += 1 else if (ch == ']' or ch == ')') {
                if (depth > 0) depth -= 1;
            } else if (depth == 0 and (ch == ' ' or ch == '\t' or ch == '>' or ch == '+' or ch == '~')) break;
        }
        if (count >= compounds.len) return false;
        compounds[count] = group[start..i];
        combinators[count] = pending;
        count += 1;
        pending = ' ';
    }
    if (count == 0) return false;
    if (!matchCompound(dt, node, compounds[count - 1])) return false;
    var current: *const DomNode = node;
    var idx = count - 1;
    while (idx > 0) {
        const comb = combinators[idx];
        idx -= 1;
        const want = compounds[idx];
        if (comb == '>') {
            const parent = domFind(dt, current.parent) orelse return false;
            if (!matchCompound(dt, parent, want)) return false;
            current = parent;
        } else if (comb == '+' or comb == '~') {
            var prev: ?*const DomNode = null;
            var found = false;
            if (dt.dom_nodes) |nodes| {
                var k: usize = 0;
                while (k < dt.dom_len) : (k += 1) {
                    if (nodes[k].parent != current.parent or nodes[k].removed or nodes[k].node_type != 1) continue;
                    if (nodes[k].id == current.id) break;
                    if (matchCompound(dt, &nodes[k], want)) {
                        prev = &nodes[k];
                        found = true;
                        if (comb == '+') {
                            var m = k + 1;
                            var immediate = true;
                            while (m < dt.dom_len) : (m += 1) {
                                if (nodes[m].parent != current.parent or nodes[m].removed or nodes[m].node_type != 1) continue;
                                if (nodes[m].id != current.id) immediate = false;
                                break;
                            }
                            found = immediate;
                        }
                    } else if (comb == '+') {
                        prev = &nodes[k];
                        found = false;
                    }
                }
            }
            if (!found) return false;
            current = prev orelse return false;
        } else {
            var ancestor_id = current.parent;
            var matched: ?*const DomNode = null;
            while (ancestor_id > 0) {
                const ancestor = domFind(dt, ancestor_id) orelse break;
                if (matchCompound(dt, ancestor, want)) {
                    matched = ancestor;
                    break;
                }
                ancestor_id = ancestor.parent;
            }
            current = matched orelse return false;
        }
    }
    return true;
}
fn matchSelector(dt: *DevTools, node: *const DomNode, selector: []const u8) bool {
    var start: usize = 0;
    var i: usize = 0;
    var depth: usize = 0;
    var quote: u8 = 0;
    while (i <= selector.len) : (i += 1) {
        if (i == selector.len or (selector[i] == ',' and depth == 0 and quote == 0)) {
            var group = selector[start..i];
            while (group.len > 0 and group[0] == ' ') group = group[1..];
            while (group.len > 0 and group[group.len - 1] == ' ') group = group[0 .. group.len - 1];
            if (group.len > 0 and matchSelectorGroup(dt, node, group)) return true;
            start = i + 1;
            continue;
        }
        const ch = selector[i];
        if (quote != 0) {
            if (ch == quote) quote = 0;
        } else if (ch == '"' or ch == '\'') quote = ch else if (ch == '[' or ch == '(') depth += 1 else if (ch == ']' or ch == ')') {
            if (depth > 0) depth -= 1;
        }
    }
    return false;
}
fn isDescendant(dt: *DevTools, node: *const DomNode, ancestor_id: c_int) bool {
    if (ancestor_id <= 0) return true;
    var parent_id = node.parent;
    while (parent_id > 0) {
        if (parent_id == ancestor_id) return true;
        const parent = domFind(dt, parent_id) orelse return false;
        parent_id = parent.parent;
    }
    return node.id == ancestor_id;
}
export fn if_devtools_set_tab_id(dt_in: ?*anyopaque, tab_id: c_int) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    dt.tab_id = tab_id;
    return abi.OK;
}
export fn if_devtools_set_dom_html(dt_in: ?*anyopaque, html: ?[*:0]const u8, page_url: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    const text = html orelse return abi.ERR_INVALID;
    const html_len = abi.boundedLen(text, 16 * 1024 * 1024) orelse return abi.ERR_INVALID;
    if (page_url) |url| {
        c.free(dt.page_url);
        dt.page_url = secDupeZ(url);
    }
    if (!parseDomHtml(dt, text[0..html_len])) return abi.ERR_OOM;
    if (!secBufAppend(&dt.events, "{\"method\":\"DOM.documentUpdated\",\"params\":{}}\n")) return abi.ERR_OOM;
    flushDevToolsEvents(dt);
    return abi.OK;
}
export fn if_devtools_set_cookies(dt_in: ?*anyopaque, cookies_json: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    c.free(dt.cookies_json);
    dt.cookies_json = if (cookies_json) |text| secDupeZ(text) else null;
    return abi.OK;
}
export fn if_devtools_set_host(dt_in: ?*anyopaque, host: ?*const DevToolsHost) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (host) |h| dt.host = h.* else dt.host = .{ .eval_fn = null, .dom_fn = null, .navigate_fn = null, .ud = null };
    return abi.OK;
}
export fn if_devtools_set_host2(dt_in: ?*anyopaque, host: ?*const DevToolsHost2) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (host) |h| dt.host2 = h.* else dt.host2 = .{ .reload_fn = null, .input_fn = null, .gc_fn = null, .style_fn = null, .screenshot_fn = null, .ud = null };
    return abi.OK;
}
export fn if_devtools_set_event_sink(dt_in: ?*anyopaque, sink: ?*const fn (?*anyopaque, [*:0]const u8) callconv(.c) void, ud: ?*anyopaque) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    dt.event_sink = sink;
    dt.event_sink_ud = ud;
    flushDevToolsEvents(dt);
    return abi.OK;
}
export fn if_devtools_is_paused(dt_in: ?*const anyopaque) callconv(.c) bool {
    const raw = dt_in orelse return false;
    const dt: *const DevTools = @ptrCast(@alignCast(raw));
    return dt.paused;
}
fn bufRollback(buf: *abi.Buf, len: usize) void {
    if (len < buf.len) {
        buf.len = len;
        if (buf.data) |d| d[buf.len] = 0;
    }
}
fn devToolsEvent(dt: *DevTools, method: [*:0]const u8, params_json: []const u8) c_int {
    if (params_json.len > 1024 * 1024) return abi.ERR_INVALID;
    if (abi.boundedLen(method, 4096) == null) return abi.ERR_INVALID;
    capDevToolsBuffers(dt);
    const mark = dt.events.len;
    const ok = secBufAppend(&dt.events, "{\"method\":") and
        jsonEscapeAppend(&dt.events, method) and
        secBufAppend(&dt.events, ",\"params\":") and
        secBufAppend(&dt.events, params_json) and
        secBufAppend(&dt.events, "}\n");
    if (!ok) {
        bufRollback(&dt.events, mark);
        if (dt.events_flushed > dt.events.len) dt.events_flushed = dt.events.len;
        return abi.ERR_OOM;
    }
    flushDevToolsEvents(dt);
    capDevToolsBuffers(dt);
    return abi.OK;
}
export fn if_devtools_notify_frame_navigated(dt_in: ?*anyopaque, url: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    const url_z = url orelse "about:blank";
    const new_page_url = secDupeZ(url_z) orelse return abi.ERR_OOM;
    c.free(dt.page_url);
    dt.page_url = new_page_url;
    var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(params.data);
    if (!secBufAppend(&params, "{\"frame\":{\"id\":\"main\",\"loaderId\":\"1\",\"url\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, url_z)) return abi.ERR_OOM;
    if (!secBufAppend(&params, ",\"mimeType\":\"text/html\"}}")) return abi.ERR_OOM;
    const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
    return devToolsEvent(dt, "Page.frameNavigated", text);
}
export fn if_devtools_notify_lifecycle(dt_in: ?*anyopaque, name: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    const event_name = name orelse return abi.ERR_INVALID;
    const elapsed = @as(f64, @floatFromInt(nowUs() - dt.created_us)) / 1000000.0;
    var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(params.data);
    if (if_buf_appendf(&params, "{\"timestamp\":%f}", elapsed) != abi.OK) return abi.ERR_OOM;
    const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
    if (ciEqZ(event_name, "load")) return devToolsEvent(dt, "Page.loadEventFired", text);
    if (ciEqZ(event_name, "DOMContentLoaded")) return devToolsEvent(dt, "Page.domContentEventFired", text);
    var life = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(life.data);
    if (!secBufAppend(&life, "{\"frameId\":\"main\",\"loaderId\":\"1\",\"name\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&life, event_name)) return abi.ERR_OOM;
    if (if_buf_appendf(&life, ",\"timestamp\":%f}", elapsed) != abi.OK) return abi.ERR_OOM;
    const life_text: []const u8 = if (life.data) |d| d[0..life.len] else "{}";
    return devToolsEvent(dt, "Page.lifecycleEvent", life_text);
}
fn scriptTotalBytes(dt: *const DevTools) usize {
    var total: usize = 0;
    if (dt.scripts) |scripts| {
        var i: usize = 0;
        while (i < dt.script_len) : (i += 1) {
            if (scripts[i].url) |u| total = abi.satAdd(total, abi.boundedLen(u, 1024 * 1024) orelse 1024 * 1024);
            if (scripts[i].source) |src| total = abi.satAdd(total, abi.boundedLen(src, 8 * 1024 * 1024) orelse 8 * 1024 * 1024);
            if (total > 32 * 1024 * 1024) return total;
        }
    }
    return total;
}
export fn if_devtools_notify_script_parsed(dt_in: ?*anyopaque, url: ?[*:0]const u8, source: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (source) |src| {
        if (abi.boundedLen(src, 8 * 1024 * 1024) == null) return abi.ERR_INVALID;
    }
    if (url) |u| {
        if (abi.boundedLen(u, 1024 * 1024) == null) return abi.ERR_INVALID;
    }
    const new_script_bytes: usize = (if (url) |u| abi.boundedLen(u, 1024 * 1024) orelse 0 else 0) + (if (source) |src| abi.boundedLen(src, 8 * 1024 * 1024) orelse 0 else 0);
    if (dt.next_script_id <= 0 or dt.next_script_id == 2147483647) {
        if (dt.scripts) |scripts_old| {
            var ei: usize = 0;
            while (ei < dt.script_len) : (ei += 1) {
                c.free(scripts_old[ei].url);
                c.free(scripts_old[ei].source);
            }
        }
        dt.script_len = 0;
        dt.script_total = 0;
        dt.next_script_id = 1;
    }
    while (dt.script_len >= 512 or (dt.script_len > 0 and dt.scripts != null and dt.script_total +| new_script_bytes > 32 * 1024 * 1024)) {
        const scripts_old = dt.scripts orelse break;
        if (scripts_old[0].url) |u| dt.script_total -|= c.strlen(u);
        if (scripts_old[0].source) |src| dt.script_total -|= c.strlen(src);
        c.free(scripts_old[0].url);
        c.free(scripts_old[0].source);
        var si: usize = 0;
        while (si + 1 < dt.script_len) : (si += 1) scripts_old[si] = scripts_old[si + 1];
        dt.script_len -= 1;
    }
    if (dt.script_len == dt.script_cap) {
        const next_cap: usize = if (dt.script_cap != 0) dt.script_cap * 2 else 32;
        const mem = c.realloc(dt.scripts, next_cap * @sizeOf(ScriptEntry)) orelse return abi.ERR_OOM;
        dt.scripts = @ptrCast(@alignCast(mem));
        dt.script_cap = next_cap;
    }
    const scripts = dt.scripts orelse return abi.ERR_OOM;
    const new_url = secDupeZ(url orelse "") orelse return abi.ERR_OOM;
    const new_source: ?[*:0]u8 = if (source) |src| secDupeZ(src) else null;
    if (source != null and new_source == null) {
        c.free(new_url);
        return abi.ERR_OOM;
    }
    const script_id = dt.next_script_id;
    dt.next_script_id += 1;
    scripts[dt.script_len] = .{ .id = script_id, .url = new_url, .source = new_source };
    dt.script_total += new_script_bytes;
    dt.script_len += 1;
    var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(params.data);
    if (if_buf_appendf(&params, "{\"scriptId\":\"%d\",\"url\":", script_id) != abi.OK) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, url orelse "")) return abi.ERR_OOM;
    var end_line: usize = 0;
    var last_line_len: usize = 0;
    if (source) |src| {
        for (abi.sliceZ(src)) |ch| {
            if (ch == '\n') {
                end_line += 1;
                last_line_len = 0;
            } else last_line_len += 1;
        }
    }
    if (if_buf_appendf(&params, ",\"startLine\":0,\"startColumn\":0,\"endLine\":%zu,\"endColumn\":%zu,\"executionContextId\":1,\"hash\":\"\",\"isLiveEdit\":false,\"sourceMapURL\":\"\",\"hasSourceURL\":false,\"isModule\":false,\"length\":%zu}", end_line, last_line_len, if (source) |s| c.strlen(s) else 0) != abi.OK) return abi.ERR_OOM;
    const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
    const rc = devToolsEvent(dt, "Debugger.scriptParsed", text);
    if (rc != abi.OK) return rc;
    return script_id;
}
export fn if_devtools_notify_exception(dt_in: ?*anyopaque, description: ?[*:0]const u8, url: ?[*:0]const u8, line: c_int, column: c_int) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(params.data);
    const elapsed = @as(f64, @floatFromInt(nowUs() - dt.created_us)) / 1000000.0;
    if (if_buf_appendf(&params, "{\"timestamp\":%f,\"exceptionDetails\":{\"exceptionId\":1,\"text\":\"Uncaught\",\"lineNumber\":%d,\"columnNumber\":%d,\"url\":", elapsed, line, column) != abi.OK) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, url orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(&params, ",\"exception\":{\"type\":\"object\",\"subtype\":\"error\",\"description\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, description orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(&params, "}}}}")) return abi.ERR_OOM;
    const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
    const rc = devToolsEvent(dt, "Runtime.exceptionThrown", text);
    if (rc != abi.OK) return rc;
    if (dt.pause_on_exceptions != null and ciEqZ(dt.pause_on_exceptions, "all")) {
        dt.paused = true;
        return devToolsEvent(dt, "Debugger.paused", "{\"reason\":\"exception\",\"callFrames\":[]}");
    }
    return abi.OK;
}
export fn if_devtools_notify_log(dt_in: ?*anyopaque, source: ?[*:0]const u8, level: ?[*:0]const u8, text: ?[*:0]const u8, url: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(params.data);
    if (!secBufAppend(&params, "{\"entry\":{\"source\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, source orelse "other")) return abi.ERR_OOM;
    if (!secBufAppend(&params, ",\"level\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, level orelse "info")) return abi.ERR_OOM;
    if (!secBufAppend(&params, ",\"text\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, text orelse "")) return abi.ERR_OOM;
    if (if_buf_appendf(&params, ",\"timestamp\":%lld,\"url\":", @as(c_longlong, @divTrunc(nowUs(), 1000))) != abi.OK) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, url orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(&params, "}}")) return abi.ERR_OOM;
    const params_text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
    return devToolsEvent(dt, "Log.entryAdded", params_text);
}
export fn if_devtools_notify_network_request(dt_in: ?*anyopaque, request_id: ?[*:0]const u8, url: ?[*:0]const u8, method: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    dt.network_count += 1;
    var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(params.data);
    const elapsed = @as(f64, @floatFromInt(nowUs() - dt.created_us)) / 1000000.0;
    if (!secBufAppend(&params, "{\"requestId\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, request_id orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(&params, ",\"loaderId\":\"1\",\"documentURL\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, dt.page_url orelse "about:blank")) return abi.ERR_OOM;
    if (!secBufAppend(&params, ",\"request\":{\"url\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, url orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(&params, ",\"method\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, method orelse "GET")) return abi.ERR_OOM;
    if (if_buf_appendf(&params, ",\"headers\":{},\"mixedContentType\":\"none\",\"initialPriority\":\"High\",\"referrerPolicy\":\"strict-origin-when-cross-origin\"},\"timestamp\":%f,\"wallTime\":%f,\"initiator\":{\"type\":\"other\"},\"type\":\"Other\",\"frameId\":\"main\"}", elapsed, elapsed) != abi.OK) return abi.ERR_OOM;
    const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
    return devToolsEvent(dt, "Network.requestWillBeSent", text);
}
export fn if_devtools_notify_network_finished(dt_in: ?*anyopaque, request_id: ?[*:0]const u8, encoded_bytes: i64, failed: bool, error_text: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(params.data);
    const elapsed = @as(f64, @floatFromInt(nowUs() - dt.created_us)) / 1000000.0;
    if (!secBufAppend(&params, "{\"requestId\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(&params, request_id orelse "")) return abi.ERR_OOM;
    if (failed) {
        if (if_buf_appendf(&params, ",\"timestamp\":%f,\"type\":\"Other\",\"errorText\":", elapsed) != abi.OK) return abi.ERR_OOM;
        if (!jsonEscapeAppend(&params, error_text orelse "net::ERR_FAILED")) return abi.ERR_OOM;
        if (!secBufAppend(&params, ",\"canceled\":false}")) return abi.ERR_OOM;
        const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
        return devToolsEvent(dt, "Network.loadingFailed", text);
    }
    if (if_buf_appendf(&params, ",\"timestamp\":%f,\"encodedDataLength\":%lld}", elapsed, @as(c_longlong, encoded_bytes)) != abi.OK) return abi.ERR_OOM;
    const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
    return devToolsEvent(dt, "Network.loadingFinished", text);
}
fn bodyTotalBytes(dt: *const DevTools) usize {
    var total: usize = 0;
    if (dt.bodies) |bodies| {
        var i: usize = 0;
        while (i < dt.body_len) : (i += 1) {
            if (bodies[i].id) |id| total = abi.satAdd(total, abi.boundedLen(id, 65536) orelse 65536);
            if (bodies[i].body) |b| total = abi.satAdd(total, abi.boundedLen(b, 8 * 1024 * 1024) orelse 8 * 1024 * 1024);
        }
    }
    return total;
}
fn bodyIdHash(id: []const u8) usize {
    const h = abi.hashBytes(0x626f6479, id);
    return @intCast(h ^ (h >> 32));
}
fn bodyIndexRebuild(dt: *DevTools) void {
    var want: usize = 128;
    while (want < (dt.body_len + 1) * 2) want *= 2;
    if (dt.body_index == null or dt.body_index_cap < want) {
        const raw = c.realloc(@ptrCast(dt.body_index), want * @sizeOf(u32)) orelse {
            dt.body_index_broken = true;
            return;
        };
        dt.body_index = @ptrCast(@alignCast(raw));
        dt.body_index_cap = want;
    }
    const idx = dt.body_index orelse {
        dt.body_index_broken = true;
        return;
    };
    for (0..dt.body_index_cap) |i| idx[i] = 0;
    dt.body_index_broken = false;
    const bodies = dt.bodies orelse return;
    var i: usize = 0;
    while (i < dt.body_len) : (i += 1) {
        const id = bodies[i].id orelse continue;
        const id_len = abi.boundedLen(id, 65536) orelse continue;
        var pos = bodyIdHash(id[0..id_len]) & (dt.body_index_cap - 1);
        var probes: usize = 0;
        while (probes < dt.body_index_cap and idx[pos] != 0) : (probes += 1) {
            pos = (pos + 1) & (dt.body_index_cap - 1);
        }
        if (probes >= dt.body_index_cap) {
            dt.body_index_broken = true;
            return;
        }
        idx[pos] = @intCast(i + 1);
    }
}
fn bodyFind(dt: *DevTools, want: []const u8) ?usize {
    const bodies = dt.bodies orelse return null;
    if (!dt.body_index_broken and dt.body_index != null and dt.body_index_cap != 0) {
        const idx = dt.body_index.?;
        var pos = bodyIdHash(want) & (dt.body_index_cap - 1);
        var probes: usize = 0;
        while (probes < dt.body_index_cap) : (probes += 1) {
            const v = idx[pos];
            if (v == 0) return null;
            if (v - 1 < dt.body_len) {
                const cand = bodies[v - 1].id orelse "";
                const cand_len = abi.boundedLen(cand, 65536) orelse 0;
                if (eqSlice(cand[0..cand_len], want)) return v - 1;
            }
            pos = (pos + 1) & (dt.body_index_cap - 1);
        }
        return null;
    }
    var i: usize = 0;
    while (i < dt.body_len) : (i += 1) {
        const cand = bodies[i].id orelse "";
        const cand_len = abi.boundedLen(cand, 65536) orelse 0;
        if (eqSlice(cand[0..cand_len], want)) return i;
    }
    return null;
}
export fn if_devtools_set_network_body(dt_in: ?*anyopaque, request_id: ?[*:0]const u8, body: ?[*:0]const u8, base64_encoded: bool) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    const id_ptr = request_id orelse return abi.ERR_INVALID;
    const id_len = abi.boundedLen(id_ptr, 65536) orelse return abi.ERR_INVALID;
    const id_text = id_ptr[0..id_len];
    if (id_text.len == 0) return abi.ERR_INVALID;
    if (body) |b| {
        if (abi.boundedLen(b, 8 * 1024 * 1024) == null) return abi.ERR_INVALID;
    }
    if (dt.bodies) |bodies| {
        if (bodyFind(dt, id_text)) |found_i| {
            var i = found_i;
            {

                const new_len: usize = if (body) |b| abi.boundedLen(b, 8 * 1024 * 1024) orelse 0 else 0;
                while (dt.body_len > 1 and dt.body_total -| (if (bodies[i].body) |b| c.strlen(b) else 0) + new_len > 16 * 1024 * 1024) {
                    const victim: usize = if (i == 0) 1 else 0;
                    if (bodies[victim].id) |vid| dt.body_total -|= c.strlen(vid);
                    if (bodies[victim].body) |b| dt.body_total -|= c.strlen(b);
                    c.free(bodies[victim].id);
                    c.free(bodies[victim].body);
                    var vi = victim;
                    while (vi + 1 < dt.body_len) : (vi += 1) bodies[vi] = bodies[vi + 1];
                    dt.body_len -= 1;
                    if (victim < i) i -= 1;
                }
                const replacement = secDupeZ(body orelse "") orelse {
                    bodyIndexRebuild(dt);
                    return abi.ERR_OOM;
                };
                if (bodies[i].body) |b| dt.body_total -|= c.strlen(b);
                c.free(bodies[i].body);
                bodies[i].body = replacement;
                dt.body_total += new_len;
                bodies[i].base64_encoded = base64_encoded;
                bodyIndexRebuild(dt);
                return abi.OK;
            }
        }
    }
    const new_body_len: usize = if (body) |b| abi.boundedLen(b, 8 * 1024 * 1024) orelse 0 else 0;
    while (dt.body_len >= 64 or (dt.body_len > 0 and dt.bodies != null and dt.body_total +| id_len +| new_body_len > 16 * 1024 * 1024)) {
        const bodies = dt.bodies orelse return abi.ERR_OOM;
        if (bodies[0].id) |bid| dt.body_total -|= c.strlen(bid);
        if (bodies[0].body) |b| dt.body_total -|= c.strlen(b);
        c.free(bodies[0].id);
        c.free(bodies[0].body);
        var i: usize = 0;
        while (i + 1 < dt.body_len) : (i += 1) bodies[i] = bodies[i + 1];
        dt.body_len -= 1;
    }
    if (dt.body_len == dt.body_cap) {
        const next_cap: usize = if (dt.body_cap != 0) dt.body_cap * 2 else 16;
        const mem = c.realloc(dt.bodies, next_cap * @sizeOf(BodyEntry)) orelse {
            bodyIndexRebuild(dt);
            return abi.ERR_OOM;
        };
        dt.bodies = @ptrCast(@alignCast(mem));
        dt.body_cap = next_cap;
    }
    const bodies = dt.bodies orelse return abi.ERR_OOM;
    const new_id = secDupeSlice(id_text) orelse {
        bodyIndexRebuild(dt);
        return abi.ERR_OOM;
    };
    const new_body = secDupeZ(body orelse "") orelse {
        c.free(new_id);
        bodyIndexRebuild(dt);
        return abi.ERR_OOM;
    };
    bodies[dt.body_len] = .{ .id = new_id, .body = new_body, .base64_encoded = base64_encoded };
    dt.body_total += id_len + new_body_len;
    dt.body_len += 1;
    bodyIndexRebuild(dt);
    return abi.OK;
}

fn storageKeyHash(dt: *const DevTools, key: []const u8) u64 {
    var hash: u64 = 1469598103934665603 ^ dt.storage_seed;
    for (key) |ch| {
        hash ^= ch;
        hash *%= 1099511628211;
    }
    hash ^= hash >> 16;
    return hash;
}
fn storageIndexDrop(dt: *DevTools) void {
    c.free(dt.storage_index);
    dt.storage_index = null;
    dt.storage_index_cap = 0;
    dt.storage_index_tomb = 0;
}
fn storageIndexEnsure(dt: *DevTools) bool {
    if (dt.storage_index_broken) return false;
    var need: usize = 64;
    while (need < (dt.storage_len + 1) * 2 and need < 131072) need *= 2;
    if (dt.storage_index != null and dt.storage_index_cap >= need and dt.storage_index_tomb * 4 <= dt.storage_index_cap) return true;
    const raw = c.calloc(need, @sizeOf(u32)) orelse {
        storageIndexDrop(dt);
        dt.storage_index_broken = true;
        return false;
    };
    const fresh: [*]u32 = @ptrCast(@alignCast(raw));
    if (dt.storage) |items| {
        var i: usize = 0;
        while (i < dt.storage_len) : (i += 1) {
            const k = items[i].key orelse continue;
            var slot = storageKeyHash(dt, abi.sliceZ(k)) & (need - 1);
            while (fresh[slot] != 0) slot = (slot + 1) & (need - 1);
            fresh[slot] = @intCast(i + 1);
        }
    }
    storageIndexDrop(dt);
    dt.storage_index = fresh;
    dt.storage_index_cap = need;
    return true;
}
fn storageFind(dt: *DevTools, key: []const u8) ?usize {
    const items = dt.storage orelse return null;
    if (storageIndexEnsure(dt)) {
        if (dt.storage_index) |index| {
            var slot = storageKeyHash(dt, key) & (dt.storage_index_cap - 1);
            var probes: usize = 0;
            while (probes < dt.storage_index_cap) : (probes += 1) {
                const cur = index[slot];
                if (cur == 0) return null;
                if (cur != 0xffffffff) {
                    const idx: usize = cur - 1;
                    if (idx >= dt.storage_len) {
                        storageIndexDrop(dt);
                        dt.storage_index_broken = true;
                        break;
                    }
                    if (eqSlice(abi.sliceZ(items[idx].key orelse ""), key)) return idx;
                }
                slot = (slot + 1) & (dt.storage_index_cap - 1);
            }
            if (probes >= dt.storage_index_cap) {
                storageIndexDrop(dt);
                dt.storage_index_broken = true;
            }
        }
    }
    var i: usize = 0;
    while (i < dt.storage_len) : (i += 1) {
        if (eqSlice(abi.sliceZ(items[i].key orelse ""), key)) return i;
    }
    return null;
}
fn storageIndexPut(dt: *DevTools, idx: usize) void {
    if (!storageIndexEnsure(dt)) return;
    const index = dt.storage_index orelse return;
    const items = dt.storage orelse return;
    if (idx >= dt.storage_len) return;
    const k = items[idx].key orelse return;
    var slot = storageKeyHash(dt, abi.sliceZ(k)) & (dt.storage_index_cap - 1);
    var first_tomb: ?usize = null;
    var probes: usize = 0;
    while (probes < dt.storage_index_cap) : (probes += 1) {
        const cur = index[slot];
        if (cur == 0) {
            if (first_tomb) |tomb_slot| {
                index[tomb_slot] = @intCast(idx + 1);
                dt.storage_index_tomb = if (dt.storage_index_tomb > 0) dt.storage_index_tomb - 1 else 0;
            } else {
                index[slot] = @intCast(idx + 1);
            }
            return;
        }
        if (cur == 0xffffffff and first_tomb == null) first_tomb = slot;
        if (cur == idx + 1) return;
        slot = (slot + 1) & (dt.storage_index_cap - 1);
    }
    storageIndexDrop(dt);
    dt.storage_index_broken = true;
}
fn storageIndexRemove(dt: *DevTools, key: []const u8, idx: usize) void {
    const index = dt.storage_index orelse return;
    if (dt.storage_index_cap == 0) return;
    var slot = storageKeyHash(dt, key) & (dt.storage_index_cap - 1);
    var probes: usize = 0;
    while (probes < dt.storage_index_cap) : (probes += 1) {
        const cur = index[slot];
        if (cur == 0) return;
        if (cur == idx + 1) {
            index[slot] = 0xffffffff;
            dt.storage_index_tomb += 1;
            return;
        }
        slot = (slot + 1) & (dt.storage_index_cap - 1);
    }
}
fn storageIndexUpdate(dt: *DevTools, key: []const u8, old_idx: usize, new_idx: usize) void {
    const index = dt.storage_index orelse return;
    if (dt.storage_index_cap == 0) return;
    var slot = storageKeyHash(dt, key) & (dt.storage_index_cap - 1);
    var probes: usize = 0;
    while (probes < dt.storage_index_cap) : (probes += 1) {
        const cur = index[slot];
        if (cur == 0) return;
        if (cur == old_idx + 1) {
            index[slot] = @intCast(new_idx + 1);
            return;
        }
        slot = (slot + 1) & (dt.storage_index_cap - 1);
    }
}
fn storageSetPair(dt: *DevTools, key: []const u8, value: []const u8) bool {
    if (key.len > 65536 or value.len > 4 * 1024 * 1024) return false;
    if (storageFind(dt, key)) |i| {
        const items = dt.storage orelse return false;
        const old_len: usize = if (items[i].value) |v| c.strlen(v) else 0;
        if (dt.storage_total -| old_len + value.len > 16 * 1024 * 1024) return false;
        const replacement = secDupeSlice(value) orelse return false;
        if (items[i].value) |v| dt.storage_total -|= c.strlen(v);
        c.free(items[i].value);
        items[i].value = replacement;
        dt.storage_total += value.len;
        return true;
    }
    if (dt.storage_len >= 65536) return false;
    if (dt.storage_total + key.len + value.len > 16 * 1024 * 1024) return false;
    if (dt.storage_len == dt.storage_cap) {
        const next_cap: usize = if (dt.storage_cap != 0) dt.storage_cap * 2 else 16;
        const mem = c.realloc(dt.storage, next_cap * @sizeOf(StrPair)) orelse return false;
        dt.storage = @ptrCast(@alignCast(mem));
        dt.storage_cap = next_cap;
    }
    const items = dt.storage orelse return false;
    items[dt.storage_len] = .{ .key = secDupeSlice(key), .value = secDupeSlice(value) };
    if (items[dt.storage_len].key == null or items[dt.storage_len].value == null) {
        c.free(items[dt.storage_len].key);
        c.free(items[dt.storage_len].value);
        return false;
    }
    dt.storage_total += key.len + value.len;
    dt.storage_len += 1;
    storageIndexPut(dt, dt.storage_len - 1);
    return true;
}
export fn if_devtools_set_storage(dt_in: ?*anyopaque, storage_json: ?[*:0]const u8) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (dt.storage) |items| {
        var i: usize = 0;
        while (i < dt.storage_len) : (i += 1) {
            c.free(items[i].key);
            c.free(items[i].value);
        }
    }
    dt.storage_len = 0;
    dt.storage_total = 0;
    storageIndexDrop(dt);
    dt.storage_index_broken = false;
    const text = abi.sliceZ(storage_json orelse return abi.OK);
    if (text.len > 16 * 1024 * 1024) return abi.ERR_INVALID;
    var pos: usize = 0;
    jsonSkipWs(text, &pos);
    if (pos < text.len and text[pos] == '{') pos += 1;
    while (pos < text.len) {
        jsonSkipWs(text, &pos);
        if (pos < text.len and text[pos] == '}') break;
        if (pos < text.len and text[pos] == ',') {
            pos += 1;
            continue;
        }
        const key_token = jsonScanString(text, &pos) orelse break;
        jsonSkipWs(text, &pos);
        if (pos >= text.len or text[pos] != ':') break;
        pos += 1;
        jsonSkipWs(text, &pos);
        const value_token = jsonScanValue(text, &pos) orelse break;
        var key_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(key_buf.data);
        var value_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(value_buf.data);
        if (!jsonDecodeStringToken(key_token, &key_buf)) continue;
        const key_text: []const u8 = if (key_buf.data) |d| d[0..key_buf.len] else "";
        var value_text: []const u8 = value_token;
        if (value_token.len > 0 and value_token[0] == '"') {
            if (!jsonDecodeStringToken(value_token, &value_buf)) continue;
            value_text = if (value_buf.data) |d| d[0..value_buf.len] else "";
        }
        if (!storageSetPair(dt, key_text, value_text)) return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_devtools_check_breakpoint(dt_in: ?*anyopaque, url: ?[*:0]const u8, line: c_int, column: c_int) callconv(.c) bool {
    const raw = dt_in orelse return false;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (dt.skip_all_pauses) return false;
    const url_text = abi.sliceZ(url orelse return false);
    const bps = dt.breakpoints orelse return false;
    var i: usize = 0;
    while (i < dt.breakpoint_len) : (i += 1) {
        const bp_url = abi.sliceZ(bps[i].url orelse "");
        const url_match = bp_url.len == 0 or ciEqSlice(bp_url, url_text) or (url_text.len > bp_url.len and ciEqSlice(url_text[url_text.len - bp_url.len ..], bp_url));
        if (!url_match) continue;
        if (bps[i].line != line) continue;
        if (bps[i].column != 0 and column != 0 and bps[i].column != column) continue;
        dt.paused = true;
        var params = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(params.data);
        _ = secBufAppend(&params, "{\"reason\":\"other\",\"hitBreakpoints\":[");
        _ = jsonEscapeAppend(&params, bps[i].id orelse "");
        _ = secBufAppend(&params, "],\"callFrames\":[{\"callFrameId\":\"0\",\"functionName\":\"\",\"location\":{\"scriptId\":\"1\",\"lineNumber\":");
        _ = if_buf_appendf(&params, "%d,\"columnNumber\":%d},\"url\":", line, column);
        _ = jsonEscapeAppend(&params, url orelse "");
        _ = secBufAppend(&params, ",\"scopeChain\":[],\"this\":{\"type\":\"object\"}}]}");
        const text: []const u8 = if (params.data) |d| d[0..params.len] else "{}";
        _ = devToolsEvent(dt, "Debugger.paused", text);
        return true;
    }
    return false;
}
export fn if_devtools_state_json(dt_in: ?*anyopaque, out: ?*abi.Buf) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (if_buf_appendf(o, "{\"tabId\":%d,\"pageUrl\":", dt.tab_id) != abi.OK) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, dt.page_url orelse "about:blank")) return abi.ERR_OOM;
    if (if_buf_appendf(o, ",\"paused\":%s,\"tracing\":%s,\"coverage\":%s,\"ignoreCertificateErrors\":%s,\"cacheDisabled\":%s,\"fetchEnabled\":%s,\"inspectMode\":", if (dt.paused) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.tracing) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.coverage) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.ignore_cert_errors) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.cache_disabled) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.fetch_enabled) @as([*:0]const u8, "true") else @as([*:0]const u8, "false")) != abi.OK) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, dt.inspect_mode orelse "none")) return abi.ERR_OOM;
    if (if_buf_appendf(o, ",\"highlightNodeId\":%d,\"pauseOnExceptions\":", dt.highlight_node) != abi.OK) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, dt.pause_on_exceptions orelse "none")) return abi.ERR_OOM;
    if (!secBufAppend(o, ",\"userAgentOverride\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, dt.ua_override orelse "")) return abi.ERR_OOM;
    if (if_buf_appendf(o, ",\"deviceMetrics\":{\"width\":%d,\"height\":%d,\"deviceScaleFactor\":%f,\"mobile\":%s},\"cpuThrottlingRate\":%f,\"emulatedMedia\":", dt.metrics_width, dt.metrics_height, dt.metrics_dpr, if (dt.metrics_mobile) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), dt.cpu_throttle) != abi.OK) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, dt.emulated_media orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(o, ",\"timezoneOverride\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, dt.timezone_override orelse "")) return abi.ERR_OOM;
    if (!secBufAppend(o, ",\"localeOverride\":")) return abi.ERR_OOM;
    if (!jsonEscapeAppend(o, dt.locale_override orelse "")) return abi.ERR_OOM;
    if (if_buf_appendf(o, ",\"geolocation\":{\"latitude\":%f,\"longitude\":%f,\"accuracy\":%f},\"extraHeaders\":%s,\"networkConditions\":%s,\"consoleCount\":%llu,\"networkCount\":%llu,\"breakpointCount\":%zu,\"scriptCount\":%zu,\"queuedInputCount\":%zu,\"bypassCSP\":%s,\"lifecycleEvents\":%s,\"adBlocking\":%s,\"skipAllPauses\":%s,\"focusEmulation\":%s,\"autoDarkMode\":%s,\"documentCookieDisabled\":%s,\"scrollbarsHidden\":%s,\"touchEmulation\":%s,\"hardwareConcurrency\":%d,\"asyncCallStackDepth\":%d,\"maxCallStackSizeToCapture\":%d}", dt.geo_lat, dt.geo_lon, dt.geo_accuracy, if (dt.extra_headers_json) |h| h else @as([*:0]const u8, "{}"), if (dt.network_conditions_json) |h| h else @as([*:0]const u8, "null"), @as(c_ulonglong, dt.console_count), @as(c_ulonglong, dt.network_count), dt.breakpoint_len, dt.script_len, dt.input_queue_count, if (dt.bypass_csp) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.lifecycle_events) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.ad_blocking) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.skip_all_pauses) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.focus_emulation) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.auto_dark_mode) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.document_cookie_disabled) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.scrollbars_hidden) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), if (dt.touch_emulation) @as([*:0]const u8, "true") else @as([*:0]const u8, "false"), dt.hardware_concurrency, dt.async_call_stack_depth, dt.max_call_stack_size) != abi.OK) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_devtools_drain_input(dt_in: ?*anyopaque, out: ?*abi.Buf) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (dt.input_queue.len > 0) {
        const data = dt.input_queue.data orelse return abi.ERR_OOM;
        if (!secBufAppend(o, data[0..dt.input_queue.len])) return abi.ERR_OOM;
    }
    dt.input_queue.len = 0;
    dt.input_queue_count = 0;
    if (dt.input_queue.data) |d| d[0] = 0;
    return abi.OK;
}
fn profEnsureRoot(dt: *DevTools) bool {
    if (dt.prof_len > 0) return true;
    return profAddNode(dt, 0, "(root)", "", 0, 0) != null;
}
fn profAddNode(dt: *DevTools, parent: c_int, name: []const u8, url: []const u8, line: c_int, column: c_int) ?c_int {
    if (dt.prof_nodes) |nodes| {
        if (dt.prof_last_id > 0 and dt.prof_last_id <= @as(c_int, @intCast(dt.prof_len))) {
            const last = &nodes[@intCast(dt.prof_last_id - 1)];
            if (last.parent == parent and last.line == line and last.column == column and eqSlice(abi.sliceZ(last.name orelse ""), name) and eqSlice(abi.sliceZ(last.url orelse ""), url)) return last.id;
        }
        var i: usize = 0;
        while (i < dt.prof_len) : (i += 1) {
            if (nodes[i].parent == parent and nodes[i].line == line and nodes[i].column == column and eqSlice(abi.sliceZ(nodes[i].name orelse ""), name) and eqSlice(abi.sliceZ(nodes[i].url orelse ""), url)) { dt.prof_last_id = nodes[i].id; return nodes[i].id; }
        }
    }
    if (dt.prof_len >= 65536) return null;
    if (dt.prof_len == dt.prof_cap) {
        const next_cap: usize = if (dt.prof_cap != 0) dt.prof_cap * 2 else 64;
        const mem = c.realloc(dt.prof_nodes, next_cap * @sizeOf(ProfNode)) orelse return null;
        dt.prof_nodes = @ptrCast(@alignCast(mem));
        dt.prof_cap = next_cap;
    }
    const nodes = dt.prof_nodes orelse return null;
    const id: c_int = @intCast(dt.prof_len + 1);
    nodes[dt.prof_len] = .{
        .id = id,
        .parent = parent,
        .name = secDupeSlice(name),
        .url = secDupeSlice(url),
        .line = line,
        .column = column,
        .hit_count = 0,
    };
    if (nodes[dt.prof_len].name == null) return null;
    dt.prof_len += 1;
    dt.prof_last_id = id;
    return id;
}
export fn if_devtools_profiler_sample(dt_in: ?*anyopaque, depth: c_int, function_name: ?[*:0]const u8, url: ?[*:0]const u8, line: c_int, column: c_int) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (!dt.prof_running) return abi.ERR_INVALID;
    if (dt.prof_sample_len >= 1000000) return abi.OK;
    if (!profEnsureRoot(dt)) return abi.ERR_OOM;
    const d: usize = if (depth < 0) 0 else @min(@as(usize, @intCast(depth)), dt.prof_stack.len - 1);
    const parent: c_int = if (d == 0) 1 else if (dt.prof_stack[d - 1] > 0) dt.prof_stack[d - 1] else 1;
    const name = abi.sliceZ(function_name orelse "(anonymous)");
    const url_text = abi.sliceZ(url orelse "");
    const node_id = profAddNode(dt, parent, name, url_text, line, column) orelse return abi.ERR_OOM;
    dt.prof_stack[d] = node_id;
    var k = d + 1;
    while (k < dt.prof_stack.len) : (k += 1) dt.prof_stack[k] = 0;
    if (dt.prof_nodes) |nodes| {
        var i: usize = 0;
        while (i < dt.prof_len) : (i += 1) {
            if (nodes[i].id == node_id) nodes[i].hit_count += 1;
        }
    }
    if (dt.prof_sample_len == dt.prof_sample_cap) {
        const next_cap: usize = if (dt.prof_sample_cap != 0) dt.prof_sample_cap * 2 else 256;
        const mem = c.realloc(dt.prof_samples, next_cap * @sizeOf(c_int)) orelse return abi.ERR_OOM;
        dt.prof_samples = @ptrCast(@alignCast(mem));
        const mem2 = c.realloc(dt.prof_sample_times, next_cap * @sizeOf(i64)) orelse return abi.ERR_OOM;
        dt.prof_sample_times = @ptrCast(@alignCast(mem2));
        dt.prof_sample_cap = next_cap;
    }
    const samples = dt.prof_samples orelse return abi.ERR_OOM;
    const times = dt.prof_sample_times orelse return abi.ERR_OOM;
    samples[dt.prof_sample_len] = node_id;
    times[dt.prof_sample_len] = nowUs();
    dt.prof_sample_len += 1;
    return abi.OK;
}
export fn if_devtools_heap_object(dt_in: ?*anyopaque, name: ?[*:0]const u8, size: u64, count_delta: i64) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    const name_text = abi.sliceZ(name orelse "(object)");
    if (dt.heap_objects) |objs| {
        var i: usize = 0;
        while (i < dt.heap_len) : (i += 1) {
            if (eqSlice(abi.sliceZ(objs[i].name orelse ""), name_text)) {
                if (count_delta >= 0) {
                    objs[i].count +|= @intCast(count_delta);
                    objs[i].size +|= size;
                } else {
                    const dec: u64 = @intCast(-count_delta);
                    objs[i].count = if (objs[i].count > dec) objs[i].count - dec else 0;
                    objs[i].size = if (objs[i].size > size) objs[i].size - size else 0;
                }
                return abi.OK;
            }
        }
    }
    if (count_delta < 0) return abi.OK;
    if (dt.heap_len >= 65536) return abi.OK;
    if (dt.heap_len == dt.heap_cap) {
        const next_cap: usize = if (dt.heap_cap != 0) dt.heap_cap * 2 else 32;
        const mem = c.realloc(dt.heap_objects, next_cap * @sizeOf(HeapObject)) orelse return abi.ERR_OOM;
        dt.heap_objects = @ptrCast(@alignCast(mem));
        dt.heap_cap = next_cap;
    }
    const objs = dt.heap_objects orelse return abi.ERR_OOM;
    objs[dt.heap_len] = .{ .name = secDupeSlice(name_text), .size = size, .count = @intCast(count_delta) };
    if (objs[dt.heap_len].name == null) return abi.ERR_OOM;
    dt.heap_len += 1;
    return abi.OK;
}
fn heapTotal(dt: *const DevTools) u64 {
    var total: u64 = 0;
    if (dt.heap_objects) |objs| {
        var i: usize = 0;
        while (i < dt.heap_len) : (i += 1) total +|= objs[i].size;
    }
    return total;
}
fn profileJson(dt: *DevTools, out: *abi.Buf) bool {
    if (!profEnsureRoot(dt)) return false;
    const end_us = nowUs();
    if (!secBufAppend(out, "{\"profile\":{\"nodes\":[")) return false;
    if (dt.prof_nodes) |nodes| {
        const child_first_raw = c.malloc(@max(dt.prof_len, 1) * @sizeOf(i32)) orelse return false;
        defer c.free(child_first_raw);
        const child_next_raw = c.malloc(@max(dt.prof_len, 1) * @sizeOf(i32)) orelse return false;
        defer c.free(child_next_raw);
        const child_first: [*]i32 = @ptrCast(@alignCast(child_first_raw));
        const child_next: [*]i32 = @ptrCast(@alignCast(child_next_raw));
        for (0..dt.prof_len) |ci| {
            child_first[ci] = -1;
            child_next[ci] = -1;
        }
        var cj = dt.prof_len;
        while (cj > 0) {
            cj -= 1;
            const parent = nodes[cj].parent;
            if (parent > 0 and parent <= @as(c_int, @intCast(dt.prof_len))) {
                const pi: usize = @intCast(parent - 1);
                child_next[cj] = child_first[pi];
                child_first[pi] = @intCast(cj);
            }
        }
        var i: usize = 0;
        while (i < dt.prof_len) : (i += 1) {
            if (i > 0 and !secBufAppend(out, ",")) return false;
            if (if_buf_appendf(out, "{\"id\":%d,\"callFrame\":{\"functionName\":", nodes[i].id) != abi.OK) return false;
            if (!jsonEscapeAppend(out, nodes[i].name orelse "")) return false;
            if (!secBufAppend(out, ",\"scriptId\":\"1\",\"url\":")) return false;
            if (!jsonEscapeAppend(out, nodes[i].url orelse "")) return false;
            if (if_buf_appendf(out, ",\"lineNumber\":%d,\"columnNumber\":%d},\"hitCount\":%llu,\"children\":[", nodes[i].line, nodes[i].column, @as(c_ulonglong, nodes[i].hit_count)) != abi.OK) return false;
            var first = true;
            var child = child_first[i];
            while (child >= 0) {
                const j: usize = @intCast(child);
                if (!first and !secBufAppend(out, ",")) return false;
                first = false;
                if (if_buf_appendf(out, "%d", nodes[j].id) != abi.OK) return false;
                child = child_next[j];
            }
            if (!secBufAppend(out, "]}")) return false;
        }
    }
    if (if_buf_appendf(out, "],\"startTime\":%lld,\"endTime\":%lld,\"samples\":[", @as(c_longlong, dt.prof_start_us), @as(c_longlong, end_us)) != abi.OK) return false;
    if (dt.prof_samples) |samples| {
        var i: usize = 0;
        while (i < dt.prof_sample_len) : (i += 1) {
            if (i > 0 and !secBufAppend(out, ",")) return false;
            if (if_buf_appendf(out, "%d", samples[i]) != abi.OK) return false;
        }
    }
    if (!secBufAppend(out, "],\"timeDeltas\":[")) return false;
    if (dt.prof_sample_times) |times| {
        var prev = dt.prof_start_us;
        var i: usize = 0;
        while (i < dt.prof_sample_len) : (i += 1) {
            if (i > 0 and !secBufAppend(out, ",")) return false;
            var delta = times[i] - prev;
            if (delta < 0) delta = 0;
            prev = times[i];
            if (if_buf_appendf(out, "%lld", @as(c_longlong, delta)) != abi.OK) return false;
        }
    }
    return secBufAppend(out, "]}}");
}
fn heapSnapshotJson(dt: *DevTools, out: *abi.Buf) bool {
    var node_count: usize = 1;
    if (dt.heap_objects) |objs| {
        var i: usize = 0;
        while (i < dt.heap_len) : (i += 1) {
            node_count += @intCast(@min(objs[i].count, @as(u64, 1000000)));
            if (node_count > 1000001) node_count = 1000001;
        }
    }
    if (!secBufAppend(out, "{\"snapshot\":{\"snapshot\":{\"meta\":{\"node_fields\":[\"type\",\"name\",\"id\",\"self_size\",\"edge_count\",\"trace_node_id\"],\"node_types\":[[\"hidden\",\"array\",\"string\",\"object\",\"code\",\"closure\",\"regexp\",\"number\",\"native\",\"synthetic\",\"concatenated string\",\"sliced string\",\"symbol\",\"bigint\"],\"string\",\"number\",\"number\",\"number\",\"number\"],\"edge_fields\":[\"type\",\"name_or_index\",\"to_node\"],\"edge_types\":[[\"context\",\"element\",\"property\",\"internal\",\"hidden\",\"shortcut\",\"weak\"],\"string_or_number\",\"node\"]},")) return false;
    if (if_buf_appendf(out, "\"node_count\":%zu,\"edge_count\":%zu,\"trace_function_count\":0},\"nodes\":[", node_count, dt.heap_len) != abi.OK) return false;
    if (if_buf_appendf(out, "9,0,1,%llu,%zu,0", @as(c_ulonglong, heapTotal(dt)), dt.heap_len) != abi.OK) return false;
    var next_id: usize = 2;
    if (dt.heap_objects) |objs| {
        var i: usize = 0;
        while (i < dt.heap_len) : (i += 1) {
            const per: u64 = if (objs[i].count > 0) objs[i].size / objs[i].count else objs[i].size;
            var k: u64 = 0;
            while (k < objs[i].count and next_id <= 1000001) : (k += 1) {
                if (if_buf_appendf(out, ",3,%zu,%zu,%llu,0,0", i + 1, next_id, @as(c_ulonglong, per)) != abi.OK) return false;
                next_id += 1;
            }
        }
    }
    if (!secBufAppend(out, "],\"edges\":[")) return false;
    var node_index: usize = 1;
    if (dt.heap_objects) |objs| {
        var i: usize = 0;
        while (i < dt.heap_len) : (i += 1) {
            if (i > 0 and !secBufAppend(out, ",")) return false;
            if (if_buf_appendf(out, "2,%zu,%zu", i + 1, node_index * 6) != abi.OK) return false;
            node_index += @intCast(objs[i].count);
        }
    }
    if (!secBufAppend(out, "],\"strings\":[\"(GC roots)\"")) return false;
    if (dt.heap_objects) |objs| {
        var i: usize = 0;
        while (i < dt.heap_len) : (i += 1) {
            if (!secBufAppend(out, ",")) return false;
            if (!jsonEscapeAppend(out, objs[i].name orelse "")) return false;
        }
    }
    return secBufAppend(out, "]}}");
}
fn jsonTopFieldRaw(line: []const u8, field: []const u8) ?[]const u8 {
    var pos: usize = 0;
    jsonSkipWs(line, &pos);
    if (pos >= line.len or line[pos] != '{') return null;
    pos += 1;
    while (true) {
        jsonSkipWs(line, &pos);
        if (pos < line.len and line[pos] == '}') return null;
        const key_token = jsonScanString(line, &pos) orelse return null;
        var key_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(key_buf.data);
        if (!jsonDecodeStringToken(key_token, &key_buf)) return null;
        const key: []const u8 = if (key_buf.data) |d| d[0..key_buf.len] else "";
        jsonSkipWs(line, &pos);
        if (pos >= line.len or line[pos] != ':') return null;
        pos += 1;
        const value = jsonScanValue(line, &pos) orelse return null;
        if (eqSlice(key, field)) return value;
        jsonSkipWs(line, &pos);
        if (pos < line.len and line[pos] == ',') {
            pos += 1;
            continue;
        }
        return null;
    }
}
fn dispatchRollback(o: *abi.Buf, mark: usize) void {
    o.len = @min(mark, o.cap);
    if (o.data) |d| {
        if (o.cap > o.len) d[o.len] = 0;
    }
}
fn dispatchOom(o: *abi.Buf, mark: usize) c_int {
    dispatchRollback(o, mark);
    return abi.ERR_OOM;
}
fn dispatchError(o: *abi.Buf, mark: usize, id: i64, session_raw: ?[]const u8, code: c_int, message: [*:0]const u8) c_int {
    dispatchRollback(o, mark);
    var ok = if_buf_appendf(o, "{\"id\":%lld", @as(c_longlong, id)) == abi.OK;
    if (ok) {
        if (session_raw) |session| {
            ok = secBufAppend(o, ",\"sessionId\":") and secBufAppend(o, session);
        }
    }
    if (ok) ok = if_buf_appendf(o, ",\"error\":{\"code\":%d,\"message\":", code) == abi.OK;
    if (ok) ok = jsonEscapeAppend(o, message);
    if (ok) ok = secBufAppend(o, "}}");
    if (!ok) {
        dispatchRollback(o, mark);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
fn dispatchErrorNoId(o: *abi.Buf, mark: usize, code: c_int, message: [*:0]const u8) c_int {
    dispatchRollback(o, mark);
    var ok = if_buf_appendf(o, "{\"id\":null,\"error\":{\"code\":%d,\"message\":", code) == abi.OK;
    if (ok) ok = jsonEscapeAppend(o, message);
    if (ok) ok = secBufAppend(o, "}}");
    if (!ok) {
        dispatchRollback(o, mark);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
fn jsonFieldDouble(line: []const u8, field: []const u8) f64 {
    var needle_buf: [64]u8 = undefined;
    if (field.len + 3 > needle_buf.len) return 0;
    needle_buf[0] = '"';
    _ = c.memcpy(needle_buf[1..], field.ptr, field.len);
    needle_buf[field.len + 1] = '"';
    needle_buf[field.len + 2] = ':';
    const idx = indexOf(line, needle_buf[0 .. field.len + 3]) orelse return 0;
    var pos = idx + field.len + 3;
    while (pos < line.len and (line[pos] == ' ' or line[pos] == '\t')) pos += 1;
    var num_buf: [64]u8 = undefined;
    var n: usize = 0;
    while (pos < line.len and n + 1 < num_buf.len and ((line[pos] >= '0' and line[pos] <= '9') or line[pos] == '-' or line[pos] == '+' or line[pos] == '.' or line[pos] == 'e' or line[pos] == 'E')) : (pos += 1) {
        num_buf[n] = line[pos];
        n += 1;
    }
    num_buf[n] = 0;
    if (n == 0) return 0;
    return c.strtod(@ptrCast(&num_buf), null);
}
fn jsonBoolParam(msg: []const u8, field: []const u8) bool {
    var needle_buf: [80]u8 = undefined;
    if (field.len + 8 > needle_buf.len) return false;
    needle_buf[0] = '"';
    _ = c.memcpy(needle_buf[1..], field.ptr, field.len);
    needle_buf[field.len + 1] = '"';
    needle_buf[field.len + 2] = ':';
    const idx = indexOf(msg, needle_buf[0 .. field.len + 3]) orelse return false;
    var pos = idx + field.len + 3;
    while (pos < msg.len and (msg[pos] == ' ' or msg[pos] == '\t')) pos += 1;
    return pos + 4 <= msg.len and eqSlice(msg[pos .. pos + 4], "true");
}
fn methodHasSuffix(method: []const u8, suffix: []const u8) bool {
    return method.len > suffix.len and ciEqSlice(method[method.len - suffix.len ..], suffix);
}
fn isEnableDisableMethod(method: []const u8) bool {
    return methodHasSuffix(method, ".enable") or methodHasSuffix(method, ".disable");
}
fn isKnownEnableDisableMethod(method: []const u8) bool {
    if (!isEnableDisableMethod(method)) return false;
    const dot = indexOf(method, ".") orelse return false;
    const domain = method[0..dot];
    const known = [_][]const u8{
        "Accessibility", "Animation", "Audits", "BackgroundService", "Browser", "CSS", "CacheStorage",
        "Cast", "DOM", "DOMDebugger", "DOMSnapshot", "DOMStorage", "Debugger", "DeviceAccess",
        "Emulation", "Fetch", "HeapProfiler", "IO", "IndexedDB", "Input", "Inspector", "LayerTree",
        "Log", "Media", "Network", "Overlay", "Page", "Performance", "PerformanceTimeline",
        "Profiler", "Runtime", "Security", "ServiceWorker", "Storage", "Target", "Tracing", "WebAudio", "WebAuthn",
    };
    for (known) |item| {
        if (eqSlice(domain, item)) return true;
    }
    return false;
}
fn setOwnedString(slot: *?[*:0]u8, value: []const u8) bool {
    const dup = secDupeSlice(value) orelse return false;
    c.free(slot.*);
    slot.* = dup;
    return true;
}
fn typedRemoteObject(out: *abi.Buf, value: []const u8) bool {
    if (ciEqSlice(value, "undefined")) return secBufAppend(out, "{\"type\":\"undefined\"}");
    if (ciEqSlice(value, "null")) return secBufAppend(out, "{\"type\":\"object\",\"subtype\":\"null\",\"value\":null}");
    if (ciEqSlice(value, "true") or ciEqSlice(value, "false")) {
        if (!secBufAppend(out, "{\"type\":\"boolean\",\"value\":")) return false;
        if (!secBufAppend(out, value)) return false;
        return secBufAppend(out, "}");
    }
    if (value.len > 0) {
        var num_buf: [128]u8 = undefined;
        if (value.len < num_buf.len) {
            _ = c.memcpy(&num_buf, value.ptr, value.len);
            num_buf[value.len] = 0;
            var end: [*]u8 = undefined;
            const parsed = c.strtod(@ptrCast(&num_buf), &end);
            {
                const e = end;
                if (@intFromPtr(e) == @intFromPtr(&num_buf) + value.len) {
                    return if_buf_appendf(out, "{\"type\":\"number\",\"value\":%f,\"description\":", parsed) == abi.OK and jsonEscapeAppend(out, @ptrCast(&num_buf)) and secBufAppend(out, "}");
                }
            }
        }
    }
    if (!secBufAppend(out, "{\"type\":\"string\",\"value\":")) return false;
    const dup = secDupeSlice(value) orelse return false;
    defer c.free(dup);
    if (!jsonEscapeAppend(out, dup)) return false;
    return secBufAppend(out, "}");
}
fn queueOrForwardInput(dt: *DevTools, kind: [*:0]const u8, msg: []const u8) c_int {
    if (dt.host2.input_fn) |input_fn| {
        const dup = secDupeSlice(msg) orelse return abi.ERR_OOM;
        defer c.free(dup);
        return input_fn(dt.host2.ud, kind, dup);
    }
    if (dt.input_queue_count >= 4096 or dt.input_queue.len + msg.len > 4 * 1024 * 1024) return abi.ERR_INVALID;
    const queue_mark = dt.input_queue.len;
    var queue_ok = secBufAppend(&dt.input_queue, "{\"kind\":");
    if (queue_ok) queue_ok = jsonEscapeAppend(&dt.input_queue, kind);
    if (queue_ok) queue_ok = secBufAppend(&dt.input_queue, ",\"message\":");
    if (queue_ok) queue_ok = secBufAppend(&dt.input_queue, msg);
    if (queue_ok) queue_ok = secBufAppend(&dt.input_queue, "}\n");
    if (!queue_ok) {
        dispatchRollback(&dt.input_queue, queue_mark);
        return abi.ERR_OOM;
    }
    dt.input_queue_count += 1;
    return abi.OK;
}
export fn if_devtools_dispatch(dt_in: ?*anyopaque, message_json: ?[*:0]const u8, out: ?*abi.Buf) callconv(.c) c_int {
    const raw = dt_in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const msg_ptr = message_json orelse return abi.ERR_INVALID;
    const dt: *DevTools = @ptrCast(@alignCast(raw));
    if (o.len > o.cap or o.cap > abi.max_alloc) return abi.ERR_INVALID;
    if (o.cap != 0 and o.data == null) return abi.ERR_INVALID;
    const msg = abi.sliceZ(msg_ptr);
    const mark = o.len;
    if (msg.len > 16 * 1024 * 1024) {
        _ = dispatchErrorNoId(o, mark, -32600, "message too large");
        return abi.ERR_INVALID;
    }
    const session_raw = jsonTopFieldRaw(msg, "sessionId");
    const id_raw = jsonTopFieldRaw(msg, "id") orelse {
        _ = dispatchErrorNoId(o, mark, -32600, "invalid request: missing id");
        return abi.ERR_PARSE;
    };
    const id_text = trimSlice(id_raw);
    var id_is_int = id_text.len > 0;
    var id_pos: usize = 0;
    if (id_pos < id_text.len and id_text[id_pos] == '-') id_pos += 1;
    if (id_pos >= id_text.len) id_is_int = false;
    while (id_pos < id_text.len) : (id_pos += 1) {
        if (id_text[id_pos] < '0' or id_text[id_pos] > '9') id_is_int = false;
    }
    if (!id_is_int) {
        _ = dispatchErrorNoId(o, mark, -32600, "invalid request: id must be an integer");
        return abi.ERR_PARSE;
    }
    const id = parseI64Slice(id_text);
    var method_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(method_buf.data);
    const method_raw = jsonTopFieldRaw(msg, "method") orelse {
        _ = dispatchError(o, mark, id, session_raw, -32600, "invalid request: missing method");
        return abi.ERR_PARSE;
    };
    if (!jsonDecodeStringToken(method_raw, &method_buf)) {
        _ = dispatchError(o, mark, id, session_raw, -32600, "invalid request: method must be a string");
        return abi.ERR_PARSE;
    }
    const method: []const u8 = if (method_buf.data) |d| d[0..method_buf.len] else "";
    if (method.len == 0 or indexOf(method, ".") == null) {
        _ = dispatchError(o, mark, id, session_raw, -32600, "invalid request: malformed method");
        return abi.ERR_PARSE;
    }
    if (if_buf_appendf(o, "{\"id\":%lld", @as(c_longlong, id)) != abi.OK) return dispatchOom(o, mark);
    if (session_raw) |session| {
        if (!secBufAppend(o, ",\"sessionId\":")) return dispatchOom(o, mark);
        if (!secBufAppend(o, session)) return dispatchOom(o, mark);
    }
    if (!secBufAppend(o, ",\"result\":")) return dispatchOom(o, mark);
    if (isKnownEnableDisableMethod(method) and !ciEqSlice(method, "Fetch.enable") and !ciEqSlice(method, "Fetch.disable")) {
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Runtime.evaluate")) {
        var expr = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(expr.data);
        if (!jsonFieldString(msg, "expression", &expr)) {
            _ = dispatchError(o, mark, id, session_raw, -32602, "invalid params: expression is required");
            return abi.ERR_INVALID;
        }
        var result = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(result.data);
        var rc: c_int = abi.ERR_UNSUPPORTED;
        if (dt.host.eval_fn) |eval_fn| {
            const expr_z: [*:0]const u8 = if (expr.data) |d| @ptrCast(d) else "";
            rc = eval_fn(dt.host.ud, expr_z, &result);
        }
        if (!secBufAppend(o, "{\"result\":")) return dispatchOom(o, mark);
        const result_text: []const u8 = if (result.data) |d| d[0..result.len] else "";
        if (!typedRemoteObject(o, if (rc == abi.OK) result_text else "undefined")) return dispatchOom(o, mark);
        if (rc != abi.OK) {
            if (!secBufAppend(o, ",\"exceptionDetails\":{\"text\":\"evaluation failed\"}")) return dispatchOom(o, mark);
        }
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOM.getDocument")) {
        refreshDom(dt);
        const depth: c_int = @intCast(jsonFieldInt(msg, "depth"));
        if (!secBufAppend(o, "{\"root\":")) return dispatchOom(o, mark);
        if (dt.dom_raw_json) |raw_json| {
            if (!secBufAppend(o, abi.sliceZ(raw_json))) return dispatchOom(o, mark);
        } else if (domFind(dt, 1)) |root_node| {
            if (!domNodeJson(dt, root_node, if (depth == 0) -1 else depth, o)) return dispatchOom(o, mark);
        } else {
            if (!secBufAppend(o, "{\"nodeId\":1,\"backendNodeId\":1,\"nodeType\":9,\"nodeName\":\"#document\",\"nodeValue\":\"\",\"documentURL\":")) return dispatchOom(o, mark);
            if (!jsonEscapeAppend(o, dt.page_url orelse "about:blank")) return dispatchOom(o, mark);
            if (!secBufAppend(o, ",\"childNodeCount\":0}")) return dispatchOom(o, mark);
        }
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Page.navigate")) {
        var url_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(url_buf.data);
        if (!jsonFieldString(msg, "url", &url_buf) or url_buf.len == 0) {
            _ = dispatchError(o, mark, id, session_raw, -32602, "invalid params: url is required");
            return abi.ERR_INVALID;
        }
        const url_z: [*:0]const u8 = if (url_buf.data) |d| @ptrCast(d) else "about:blank";
        c.free(dt.page_url);
        dt.page_url = secDupeZ(url_z);
        if (dt.host.navigate_fn) |nav| _ = nav(dt.host.ud, url_z);
        if (!secBufAppend(o, "{\"frameId\":\"main\",\"loaderId\":\"1\"}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Page.reload")) {
        const ignore_cache = indexOf(msg, "\"ignoreCache\":true") != null;
        if (dt.host2.reload_fn) |reload_fn| {
            _ = reload_fn(dt.host2.ud, ignore_cache);
        } else if (dt.host.navigate_fn) |nav| {
            _ = nav(dt.host.ud, dt.page_url orelse "about:blank");
        }
        _ = if_devtools_notify_frame_navigated(dt_in, dt.page_url orelse "about:blank");
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Page.stopLoading")) {
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.setBreakpointByUrl")) {
        var url_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(url_buf.data);
        _ = jsonFieldString(msg, "url", &url_buf);
        const line_no: c_int = @intCast(jsonFieldInt(msg, "lineNumber"));
        const col_no: c_int = @intCast(jsonFieldInt(msg, "columnNumber"));
        if (dt.breakpoint_len >= 10000) return abi.ERR_INVALID;
        if (dt.breakpoint_len == dt.breakpoint_cap) {
            const next_cap: usize = if (dt.breakpoint_cap != 0) dt.breakpoint_cap * 2 else 16;
            const mem = c.realloc(dt.breakpoints, next_cap * @sizeOf(Breakpoint)) orelse return dispatchOom(o, mark);
            dt.breakpoints = @ptrCast(@alignCast(mem));
            dt.breakpoint_cap = next_cap;
        }
        const bps = dt.breakpoints orelse return dispatchOom(o, mark);
        var id_buf: [32]u8 = undefined;
        _ = c.snprintf(&id_buf, id_buf.len, "bp-%d", dt.next_breakpoint);
        dt.next_breakpoint += 1;
        bps[dt.breakpoint_len].id = secDupeZ(@ptrCast(&id_buf));
        const url_z: [*:0]const u8 = if (url_buf.data) |d| @ptrCast(d) else "";
        bps[dt.breakpoint_len].url = secDupeZ(url_z);
        bps[dt.breakpoint_len].line = line_no;
        bps[dt.breakpoint_len].column = col_no;
        const bp_id: [*:0]const u8 = bps[dt.breakpoint_len].id orelse "";
        dt.breakpoint_len += 1;
        if (!secBufAppend(o, "{\"breakpointId\":")) return dispatchOom(o, mark);
        if (!jsonEscapeAppend(o, bp_id)) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",\"locations\":[{\"lineNumber\":%d,\"columnNumber\":%d}]}", line_no, col_no) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.removeBreakpoint")) {
        var id_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(id_buf.data);
        _ = jsonFieldString(msg, "breakpointId", &id_buf);
        const want: []const u8 = if (id_buf.data) |d| d[0..id_buf.len] else "";
        if (dt.breakpoints) |bps| {
            var i: usize = 0;
            while (i < dt.breakpoint_len) : (i += 1) {
                const bid = bps[i].id orelse continue;
                if (ciEqSlice(abi.sliceZ(bid), want)) {
                    c.free(bps[i].id);
                    c.free(bps[i].url);
                    var j = i;
                    while (j + 1 < dt.breakpoint_len) : (j += 1) bps[j] = bps[j + 1];
                    dt.breakpoint_len -= 1;
                    break;
                }
            }
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.pause")) {
        dt.paused = true;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
        if (!secBufAppend(&dt.events, "{\"method\":\"Debugger.paused\",\"params\":{\"reason\":\"other\",\"callFrames\":[]}}\n")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.resume") or ciEqSlice(method, "Debugger.stepOver") or ciEqSlice(method, "Debugger.stepInto") or ciEqSlice(method, "Debugger.stepOut")) {
        dt.paused = false;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
        if (!secBufAppend(&dt.events, "{\"method\":\"Debugger.resumed\",\"params\":{}}\n")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.getCookies") or ciEqSlice(method, "Network.getAllCookies")) {
        if (!secBufAppend(o, "{\"cookies\":")) return dispatchOom(o, mark);
        if (!secBufAppend(o, if (dt.cookies_json) |text| abi.sliceZ(text) else "[]")) return dispatchOom(o, mark);
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOM.querySelector") or ciEqSlice(method, "DOM.querySelectorAll")) {
        refreshDom(dt);
        var sel = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(sel.data);
        if (!jsonFieldString(msg, "selector", &sel) or sel.len == 0) {
            _ = dispatchError(o, mark, id, session_raw, -32602, "invalid params: selector is required");
            return abi.ERR_INVALID;
        }
        const selector: []const u8 = if (sel.data) |d| d[0..sel.len] else "";
        const scope_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        const all = ciEqSlice(method, "DOM.querySelectorAll");
        if (all) {
            if (!secBufAppend(o, "{\"nodeIds\":[")) return dispatchOom(o, mark);
        } else {
            if (!secBufAppend(o, "{\"nodeId\":")) return dispatchOom(o, mark);
        }
        var found_id: c_int = 0;
        var first = true;
        if (dt.dom_nodes) |nodes| {
            var i: usize = 0;
            while (i < dt.dom_len) : (i += 1) {
                if (nodes[i].removed or nodes[i].node_type != 1) continue;
                if (scope_id > 0 and !isDescendant(dt, &nodes[i], scope_id)) continue;
                if (!matchSelector(dt, &nodes[i], selector)) continue;
                if (all) {
                    if (!first and !secBufAppend(o, ",")) return dispatchOom(o, mark);
                    first = false;
                    if (if_buf_appendf(o, "%d", nodes[i].id) != abi.OK) return dispatchOom(o, mark);
                } else {
                    found_id = nodes[i].id;
                    break;
                }
            }
        }
        if (all) {
            if (!secBufAppend(o, "]}")) return dispatchOom(o, mark);
        } else {
            if (if_buf_appendf(o, "%d}", found_id) != abi.OK) return dispatchOom(o, mark);
        }
    } else if (ciEqSlice(method, "DOM.describeNode") or ciEqSlice(method, "DOM.requestChildNodes")) {
        refreshDom(dt);
        var node_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        if (node_id == 0) node_id = @intCast(jsonFieldInt(msg, "backendNodeId"));
        const depth: c_int = @intCast(jsonFieldInt(msg, "depth"));
        const node = domFind(dt, node_id);
        if (ciEqSlice(method, "DOM.requestChildNodes")) {
            if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
            if (node) |n| {
                if (!secBufAppend(&dt.events, "{\"method\":\"DOM.setChildNodes\",\"params\":{\"parentId\":")) return dispatchOom(o, mark);
                if (if_buf_appendf(&dt.events, "%d,\"nodes\":[", n.id) != abi.OK) return dispatchOom(o, mark);
                var first = true;
                if (dt.dom_nodes) |nodes| {
                    var i: usize = 0;
                    while (i < dt.dom_len) : (i += 1) {
                        if (nodes[i].parent != n.id or nodes[i].removed) continue;
                        if (!first and !secBufAppend(&dt.events, ",")) return dispatchOom(o, mark);
                        first = false;
                        if (!domNodeJson(dt, &nodes[i], if (depth == 0) -1 else depth, &dt.events)) return dispatchOom(o, mark);
                    }
                }
                if (!secBufAppend(&dt.events, "]}}\n")) return dispatchOom(o, mark);
            }
        } else if (node) |n| {
            if (!secBufAppend(o, "{\"node\":")) return dispatchOom(o, mark);
            if (!domNodeJson(dt, n, depth, o)) return dispatchOom(o, mark);
            if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
        } else {
            _ = dispatchError(o, mark, id, session_raw, -32000, "node not found");
            return abi.ERR_NOT_FOUND;
        }
    } else if (ciEqSlice(method, "DOM.getOuterHTML")) {
        refreshDom(dt);
        var node_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        if (node_id == 0) node_id = @intCast(jsonFieldInt(msg, "backendNodeId"));
        const node = domFind(dt, node_id);
        if (node == null) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "node not found");
            return abi.ERR_NOT_FOUND;
        }
        var html = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(html.data);
        if (!domOuterHtml(dt, node.?, &html)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{\"outerHTML\":")) return dispatchOom(o, mark);
        const html_z: [*:0]const u8 = if (html.data) |d| @ptrCast(d) else "";
        if (!jsonEscapeAppend(o, html_z)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOM.setAttributeValue") or ciEqSlice(method, "DOM.removeAttribute") or ciEqSlice(method, "DOM.setNodeValue") or ciEqSlice(method, "DOM.removeNode")) {
        refreshDom(dt);
        const node_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        const node = domFind(dt, node_id);
        if (node == null) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "node not found");
            return abi.ERR_NOT_FOUND;
        }
        var name_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(name_buf.data);
        _ = jsonFieldString(msg, "name", &name_buf);
        var value_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(value_buf.data);
        _ = jsonFieldString(msg, "value", &value_buf);
        const attr_name: []const u8 = if (name_buf.data) |d| d[0..name_buf.len] else "";
        const attr_value: []const u8 = if (value_buf.data) |d| d[0..value_buf.len] else "";
        if (ciEqSlice(method, "DOM.setAttributeValue")) {
            if (!domAttrSet(node.?, attr_name, attr_value)) return dispatchOom(o, mark);
            if (!secBufAppend(&dt.events, "{\"method\":\"DOM.attributeModified\",\"params\":{\"nodeId\":")) return dispatchOom(o, mark);
            if (if_buf_appendf(&dt.events, "%d,\"name\":", node_id) != abi.OK) return dispatchOom(o, mark);
            const name_z: [*:0]const u8 = if (name_buf.data) |d| @ptrCast(d) else "";
            if (!jsonEscapeAppend(&dt.events, name_z)) return dispatchOom(o, mark);
            if (!secBufAppend(&dt.events, ",\"value\":")) return dispatchOom(o, mark);
            const value_z: [*:0]const u8 = if (value_buf.data) |d| @ptrCast(d) else "";
            if (!jsonEscapeAppend(&dt.events, value_z)) return dispatchOom(o, mark);
            if (!secBufAppend(&dt.events, "}}\n")) return dispatchOom(o, mark);
        } else if (ciEqSlice(method, "DOM.removeAttribute")) {
            if (node.?.attrs) |attrs| {
                var i: usize = 0;
                while (i < node.?.attr_len) : (i += 1) {
                    const an = attrs[i].name orelse continue;
                    if (ciEqSlice(abi.sliceZ(an), attr_name)) {
                        c.free(attrs[i].name);
                        c.free(attrs[i].value);
                        var j = i;
                        while (j + 1 < node.?.attr_len) : (j += 1) attrs[j] = attrs[j + 1];
                        node.?.attr_len -= 1;
                        break;
                    }
                }
            }
            if (!secBufAppend(&dt.events, "{\"method\":\"DOM.attributeRemoved\",\"params\":{\"nodeId\":")) return dispatchOom(o, mark);
            if (if_buf_appendf(&dt.events, "%d,\"name\":", node_id) != abi.OK) return dispatchOom(o, mark);
            const name_z: [*:0]const u8 = if (name_buf.data) |d| @ptrCast(d) else "";
            if (!jsonEscapeAppend(&dt.events, name_z)) return dispatchOom(o, mark);
            if (!secBufAppend(&dt.events, "}}\n")) return dispatchOom(o, mark);
        } else if (ciEqSlice(method, "DOM.setNodeValue")) {
            c.free(node.?.value);
            node.?.value = secDupeSlice(attr_value);
            if (!secBufAppend(&dt.events, "{\"method\":\"DOM.characterDataModified\",\"params\":{\"nodeId\":")) return dispatchOom(o, mark);
            if (if_buf_appendf(&dt.events, "%d,\"characterData\":", node_id) != abi.OK) return dispatchOom(o, mark);
            const value_z: [*:0]const u8 = if (value_buf.data) |d| @ptrCast(d) else "";
            if (!jsonEscapeAppend(&dt.events, value_z)) return dispatchOom(o, mark);
            if (!secBufAppend(&dt.events, "}}\n")) return dispatchOom(o, mark);
        } else {
            const parent_id = node.?.parent;
            node.?.removed = true;
            dt.dom_index_dirty = true;
            if (dt.dom_nodes) |nodes| {
                var i: usize = 0;
                while (i < dt.dom_len) : (i += 1) {
                    if (isDescendant(dt, &nodes[i], node_id)) {
                        nodes[i].removed = true;
                        dt.dom_index_dirty = true;
                    }
                }
            }
            if (!secBufAppend(&dt.events, "{\"method\":\"DOM.childNodeRemoved\",\"params\":{\"parentNodeId\":")) return dispatchOom(o, mark);
            if (if_buf_appendf(&dt.events, "%d,\"nodeId\":%d}\n", parent_id, node_id) != abi.OK) return dispatchOom(o, mark);
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Profiler.setSamplingInterval")) {
        const interval = jsonFieldInt(msg, "interval");
        if (interval > 0) dt.prof_interval_us = interval;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Profiler.start")) {
        if (dt.prof_nodes) |nodes| {
            var i: usize = 0;
            while (i < dt.prof_len) : (i += 1) {
                c.free(nodes[i].name);
                c.free(nodes[i].url);
            }
        }
        dt.prof_len = 0;
        dt.prof_sample_len = 0;
        _ = c.memset(&dt.prof_stack, 0, @sizeOf(@TypeOf(dt.prof_stack)));
        dt.prof_running = true;
        dt.prof_start_us = nowUs();
        if (!profEnsureRoot(dt)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Profiler.stop")) {
        dt.prof_running = false;
        if (!profileJson(dt, o)) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "HeapProfiler.startTrackingHeapObjects")) {
        dt.heap_tracking = true;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "HeapProfiler.stopTrackingHeapObjects")) {
        dt.heap_tracking = false;
        if (!heapSnapshotJson(dt, o)) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "HeapProfiler.takeHeapSnapshot")) {
        if (!heapSnapshotJson(dt, o)) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Runtime.getHeapUsage")) {
        const total = heapTotal(dt);
        if (if_buf_appendf(o, "{\"usedSize\":%llu,\"totalSize\":%llu}", @as(c_ulonglong, total), @as(c_ulonglong, total)) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Performance.getMetrics")) {
        const elapsed = @as(f64, @floatFromInt(nowUs() - dt.created_us)) / 1000000.0;
        if (!secBufAppend(o, "{\"metrics\":[")) return dispatchOom(o, mark);
        if (if_buf_appendf(o, "{\"name\":\"Timestamp\",\"value\":%f}", elapsed) != abi.OK) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",{\"name\":\"Documents\",\"value\":1}") != abi.OK) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",{\"name\":\"Nodes\",\"value\":%zu}", dt.dom_len) != abi.OK) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",{\"name\":\"Resources\",\"value\":%llu}", @as(c_ulonglong, dt.network_count)) != abi.OK) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",{\"name\":\"JSHeapUsedSize\",\"value\":%llu}", @as(c_ulonglong, heapTotal(dt))) != abi.OK) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",{\"name\":\"JSHeapTotalSize\",\"value\":%llu}", @as(c_ulonglong, heapTotal(dt))) != abi.OK) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",{\"name\":\"ProfilerSamples\",\"value\":%zu}", dt.prof_sample_len) != abi.OK) return dispatchOom(o, mark);
        if (!secBufAppend(o, "]}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Page.captureScreenshot")) {
        var fmt_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(fmt_buf.data);
        _ = jsonFieldString(msg, "format", &fmt_buf);
        const fmt: [*:0]const u8 = if (fmt_buf.len > 0) @ptrCast(fmt_buf.data.?) else "png";
        const quality: c_int = @intCast(jsonFieldInt(msg, "quality"));
        var shot = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(shot.data);
        var rc: c_int = abi.ERR_NOT_FOUND;
        if (dt.host2.screenshot_fn) |shot_fn| rc = shot_fn(dt.host2.ud, fmt, quality, &shot);
        if (rc != abi.OK and dt.tab_id > 0) rc = if_ext_capture_visible_tab(dt.tab_id, fmt, quality, &shot);
        if (rc != abi.OK or shot.len == 0) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "no captured frame for the inspected tab");
            return abi.ERR_NOT_FOUND;
        }
        const data = shot.data orelse return dispatchOom(o, mark);
        var payload = data[0..shot.len];
        if (indexOf(payload, ";base64,")) |sep| payload = payload[sep + 8 ..];
        if (!secBufAppend(o, "{\"data\":")) return dispatchOom(o, mark);
        const payload_z = secDupeSlice(payload) orelse return dispatchOom(o, mark);
        defer c.free(payload_z);
        if (!jsonEscapeAppend(o, payload_z)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.clearBrowserCookies")) {
        c.free(dt.cookies_json);
        dt.cookies_json = secDupeZ("[]");
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.setCookie")) {
        var name_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(name_buf.data);
        _ = jsonFieldString(msg, "name", &name_buf);
        var value_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(value_buf.data);
        _ = jsonFieldString(msg, "value", &value_buf);
        var domain_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(domain_buf.data);
        _ = jsonFieldString(msg, "domain", &domain_buf);
        var path_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(path_buf.data);
        _ = jsonFieldString(msg, "path", &path_buf);
        var next = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(next.data);
        const existing: []const u8 = if (dt.cookies_json) |text| abi.sliceZ(text) else "[]";
        var body = existing;
        if (body.len > 0 and body[0] == '[') body = body[1..];
        if (body.len > 0 and body[body.len - 1] == ']') body = body[0 .. body.len - 1];
        if (!secBufAppend(&next, "[")) return dispatchOom(o, mark);
        if (body.len > 0) {
            if (!secBufAppend(&next, body)) return dispatchOom(o, mark);
            if (!secBufAppend(&next, ",")) return dispatchOom(o, mark);
        }
        if (!secBufAppend(&next, "{\"name\":")) return dispatchOom(o, mark);
        const name_z: [*:0]const u8 = if (name_buf.data) |d| @ptrCast(d) else "";
        if (!jsonEscapeAppend(&next, name_z)) return dispatchOom(o, mark);
        if (!secBufAppend(&next, ",\"value\":")) return dispatchOom(o, mark);
        const value_z: [*:0]const u8 = if (value_buf.data) |d| @ptrCast(d) else "";
        if (!jsonEscapeAppend(&next, value_z)) return dispatchOom(o, mark);
        if (!secBufAppend(&next, ",\"domain\":")) return dispatchOom(o, mark);
        const domain_z: [*:0]const u8 = if (domain_buf.data) |d| @ptrCast(d) else "";
        if (!jsonEscapeAppend(&next, domain_z)) return dispatchOom(o, mark);
        if (!secBufAppend(&next, ",\"path\":")) return dispatchOom(o, mark);
        const path_z: [*:0]const u8 = if (path_buf.len > 0) @ptrCast(path_buf.data.?) else "/";
        if (!jsonEscapeAppend(&next, path_z)) return dispatchOom(o, mark);
        if (!secBufAppend(&next, "}]")) return dispatchOom(o, mark);
        c.free(dt.cookies_json);
        dt.cookies_json = secDupeSlice(if (next.data) |d| d[0..next.len] else "[]");
        if (!secBufAppend(o, "{\"success\":true}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.deleteCookies")) {
        var name_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(name_buf.data);
        _ = jsonFieldString(msg, "name", &name_buf);
        const want: []const u8 = if (name_buf.data) |d| d[0..name_buf.len] else "";
        const existing: []const u8 = if (dt.cookies_json) |text| abi.sliceZ(text) else "[]";
        var next = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(next.data);
        if (!secBufAppend(&next, "[")) return dispatchOom(o, mark);
        var first = true;
        var pos: usize = 0;
        while (pos < existing.len) {
            while (pos < existing.len and existing[pos] != '{') pos += 1;
            if (pos >= existing.len) break;
            const start = pos;
            var depth: usize = 0;
            var in_string = false;
            var escaped = false;
            while (pos < existing.len) : (pos += 1) {
                const ch = existing[pos];
                if (in_string) {
                    if (escaped) escaped = false else if (ch == '\\') escaped = true else if (ch == '"') in_string = false;
                } else if (ch == '"') in_string = true else if (ch == '{') depth += 1 else if (ch == '}') {
                    depth -= 1;
                    if (depth == 0) {
                        pos += 1;
                        break;
                    }
                }
            }
            const obj = existing[start..pos];
            var obj_name = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(obj_name.data);
            _ = jsonFieldString(obj, "name", &obj_name);
            const obj_name_text: []const u8 = if (obj_name.data) |d| d[0..obj_name.len] else "";
            if (ciEqSlice(obj_name_text, want)) continue;
            if (!first and !secBufAppend(&next, ",")) return dispatchOom(o, mark);
            first = false;
            if (!secBufAppend(&next, obj)) return dispatchOom(o, mark);
        }
        if (!secBufAppend(&next, "]")) return dispatchOom(o, mark);
        c.free(dt.cookies_json);
        dt.cookies_json = secDupeSlice(if (next.data) |d| d[0..next.len] else "[]");
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Target.getTargets")) {
        if (!secBufAppend(o, "{\"targetInfos\":[{\"targetId\":\"main\",\"type\":\"page\",\"title\":\"\",\"url\":")) return dispatchOom(o, mark);
        if (!jsonEscapeAppend(o, dt.page_url orelse "about:blank")) return dispatchOom(o, mark);
        if (!secBufAppend(o, ",\"attached\":true}]}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Browser.getVersion")) {
        if (!secBufAppend(o, "{\"protocolVersion\":\"1.3\",\"product\":\"Illca/1.0\",\"revision\":\"illca\",\"userAgent\":\"Illca/1.0\",\"jsVersion\":\"illca\"}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Page.getFrameTree") or ciEqSlice(method, "Page.getResourceTree")) {
        if (!secBufAppend(o, "{\"frameTree\":{\"frame\":{\"id\":\"main\",\"loaderId\":\"1\",\"url\":")) return dispatchOom(o, mark);
        if (!jsonEscapeAppend(o, dt.page_url orelse "about:blank")) return dispatchOom(o, mark);
        if (!secBufAppend(o, ",\"mimeType\":\"text/html\",\"securityOrigin\":\"\"},\"resources\":[]}}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Page.getLayoutMetrics")) {
        if (if_buf_appendf(o, "{\"layoutViewport\":{\"pageX\":0,\"pageY\":0,\"clientWidth\":%d,\"clientHeight\":%d},\"visualViewport\":{\"offsetX\":0,\"offsetY\":0,\"pageX\":0,\"pageY\":0,\"clientWidth\":%d,\"clientHeight\":%d,\"scale\":1,\"zoom\":1},\"contentSize\":{\"x\":0,\"y\":0,\"width\":%d,\"height\":%d},\"cssLayoutViewport\":{\"pageX\":0,\"pageY\":0,\"clientWidth\":%d,\"clientHeight\":%d},\"cssVisualViewport\":{\"offsetX\":0,\"offsetY\":0,\"pageX\":0,\"pageY\":0,\"clientWidth\":%d,\"clientHeight\":%d,\"scale\":1,\"zoom\":1},\"cssContentSize\":{\"x\":0,\"y\":0,\"width\":%d,\"height\":%d}}", dt.metrics_width, dt.metrics_height, dt.metrics_width, dt.metrics_height, dt.metrics_width, dt.metrics_height, dt.metrics_width, dt.metrics_height, dt.metrics_width, dt.metrics_height, dt.metrics_width, dt.metrics_height) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.clearBrowserCache") or ciEqSlice(method, "Network.replayXHR") or ciEqSlice(method, "Page.bringToFront") or ciEqSlice(method, "Network.setBypassServiceWorker")) {
        _ = dispatchError(o, mark, id, session_raw, -32000, "not available for the inspected tab without host wiring");
        return abi.ERR_UNSUPPORTED;
    } else if (ciEqSlice(method, "Page.setLifecycleEventsEnabled") or ciEqSlice(method, "Page.setAdBlockingEnabled") or ciEqSlice(method, "Page.setBypassCSP") or ciEqSlice(method, "Inspector.enable") or ciEqSlice(method, "Runtime.discardConsoleEntries") or ciEqSlice(method, "Log.clear") or ciEqSlice(method, "DOM.hideHighlight") or ciEqSlice(method, "Overlay.hideHighlight") or ciEqSlice(method, "Performance.setTimeDomain") or ciEqSlice(method, "Debugger.setBlackboxPatterns") or ciEqSlice(method, "Debugger.setAsyncCallStackDepth") or ciEqSlice(method, "Debugger.setSkipAllPauses") or ciEqSlice(method, "Runtime.setMaxCallStackSizeToCapture") or ciEqSlice(method, "Runtime.setCustomObjectFormatterEnabled") or ciEqSlice(method, "Target.setAutoAttach") or ciEqSlice(method, "Target.setDiscoverTargets") or ciEqSlice(method, "Browser.setDownloadBehavior") or ciEqSlice(method, "Page.setDownloadBehavior") or ciEqSlice(method, "Emulation.setFocusEmulationEnabled") or ciEqSlice(method, "Emulation.setAutoDarkModeOverride") or ciEqSlice(method, "Emulation.setDocumentCookieDisabled") or ciEqSlice(method, "Emulation.setIdleOverride") or ciEqSlice(method, "Emulation.clearIdleOverride") or ciEqSlice(method, "Network.setAttachDebugStack")) {
        if (ciEqSlice(method, "Runtime.discardConsoleEntries") or ciEqSlice(method, "Log.clear")) {
            dt.console_log.len = 0;
            if (dt.console_log.data) |d| d[0] = 0;
            dt.console_count = 0;
        }
        if (ciEqSlice(method, "Overlay.hideHighlight") or ciEqSlice(method, "DOM.hideHighlight")) dt.highlight_node = 0;
        if (ciEqSlice(method, "Page.setLifecycleEventsEnabled")) dt.lifecycle_events = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Page.setAdBlockingEnabled")) dt.ad_blocking = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Page.setBypassCSP")) dt.bypass_csp = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Emulation.setFocusEmulationEnabled")) dt.focus_emulation = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Emulation.setAutoDarkModeOverride")) dt.auto_dark_mode = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Emulation.setDocumentCookieDisabled")) dt.document_cookie_disabled = jsonBoolParam(msg, "disabled");
        if (ciEqSlice(method, "Emulation.setIdleOverride")) dt.idle_override = true;
        if (ciEqSlice(method, "Emulation.clearIdleOverride")) dt.idle_override = false;
        if (ciEqSlice(method, "Network.setAttachDebugStack")) dt.attach_debug_stack = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Debugger.setSkipAllPauses")) dt.skip_all_pauses = jsonBoolParam(msg, "skip");
        if (ciEqSlice(method, "Runtime.setCustomObjectFormatterEnabled")) dt.custom_object_formatter = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Target.setAutoAttach")) dt.auto_attach = jsonBoolParam(msg, "autoAttach");
        if (ciEqSlice(method, "Target.setDiscoverTargets")) dt.discover_targets = jsonBoolParam(msg, "discover");
        if (ciEqSlice(method, "Debugger.setAsyncCallStackDepth")) dt.async_call_stack_depth = @intCast(jsonFieldInt(msg, "maxDepth"));
        if (ciEqSlice(method, "Runtime.setMaxCallStackSizeToCapture")) dt.max_call_stack_size = @intCast(jsonFieldInt(msg, "size"));
        if (ciEqSlice(method, "Debugger.setBlackboxPatterns")) {
            var raw_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(raw_buf.data);
            if (jsonFieldRaw(msg, "patterns", &raw_buf)) {
                const text: []const u8 = if (raw_buf.data) |d| d[0..raw_buf.len] else "[]";
                if (!setOwnedString(&dt.blackbox_patterns_json, text)) return dispatchOom(o, mark);
            }
        }
        if (ciEqSlice(method, "Browser.setDownloadBehavior") or ciEqSlice(method, "Page.setDownloadBehavior")) {
            var raw_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(raw_buf.data);
            if (jsonFieldRaw(msg, "params", &raw_buf)) {
                const text: []const u8 = if (raw_buf.data) |d| d[0..raw_buf.len] else "{}";
                if (!setOwnedString(&dt.download_behavior_json, text)) return dispatchOom(o, mark);
            }
        }
        if (ciEqSlice(method, "Performance.setTimeDomain")) {
            var domain_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(domain_buf.data);
            _ = jsonFieldString(msg, "timeDomain", &domain_buf);
            const text: []const u8 = if (domain_buf.data) |d| d[0..domain_buf.len] else "";
            if (!setOwnedString(&dt.time_domain, text)) return dispatchOom(o, mark);
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Fetch.continueRequest") or ciEqSlice(method, "Fetch.failRequest") or ciEqSlice(method, "Fetch.fulfillRequest") or ciEqSlice(method, "Fetch.continueWithAuth") or ciEqSlice(method, "Fetch.continueResponse")) {
        _ = dispatchError(o, mark, id, session_raw, -32000, if (dt.fetch_enabled) "no paused request for the given requestId" else "fetch interception is not enabled");
        return abi.ERR_NOT_FOUND;
    } else if (ciEqSlice(method, "Fetch.enable")) {
        dt.fetch_enabled = true;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Fetch.disable")) {
        dt.fetch_enabled = false;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Runtime.getProperties")) {
        if (!secBufAppend(o, "{\"result\":[]}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Runtime.callFunctionOn") or ciEqSlice(method, "Debugger.evaluateOnCallFrame")) {
        var fn_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(fn_buf.data);
        if (!jsonFieldString(msg, "functionDeclaration", &fn_buf)) _ = jsonFieldString(msg, "expression", &fn_buf);
        var expr = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(expr.data);
        if (ciEqSlice(method, "Runtime.callFunctionOn")) {
            if (!secBufAppend(&expr, "(")) return dispatchOom(o, mark);
            if (fn_buf.data) |d| if (!secBufAppend(&expr, d[0..fn_buf.len])) return dispatchOom(o, mark);
            if (!secBufAppend(&expr, ")()")) return dispatchOom(o, mark);
        } else if (fn_buf.data) |d| {
            if (!secBufAppend(&expr, d[0..fn_buf.len])) return dispatchOom(o, mark);
        }
        var result = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(result.data);
        var rc: c_int = abi.ERR_UNSUPPORTED;
        if (dt.host.eval_fn) |eval_fn| {
            const expr_z: [*:0]const u8 = if (expr.data) |d| @ptrCast(d) else "";
            rc = eval_fn(dt.host.ud, expr_z, &result);
        }
        if (!secBufAppend(o, "{\"result\":")) return dispatchOom(o, mark);
        const result_text: []const u8 = if (result.data) |d| d[0..result.len] else "";
        if (!typedRemoteObject(o, if (rc == abi.OK) result_text else "undefined")) return dispatchOom(o, mark);
        if (rc != abi.OK and !secBufAppend(o, ",\"exceptionDetails\":{\"text\":\"evaluation failed\"}")) return dispatchOom(o, mark);
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.setBreakpoint")) {
        const line_no: c_int = @intCast(jsonFieldInt(msg, "lineNumber"));
        const col_no: c_int = @intCast(jsonFieldInt(msg, "columnNumber"));
        var url_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(url_buf.data);
        _ = jsonFieldString(msg, "url", &url_buf);
        if (dt.breakpoint_len >= 10000) return abi.ERR_INVALID;
        if (dt.breakpoint_len == dt.breakpoint_cap) {
            const next_cap: usize = if (dt.breakpoint_cap != 0) dt.breakpoint_cap * 2 else 16;
            const mem = c.realloc(dt.breakpoints, next_cap * @sizeOf(Breakpoint)) orelse return dispatchOom(o, mark);
            dt.breakpoints = @ptrCast(@alignCast(mem));
            dt.breakpoint_cap = next_cap;
        }
        const bps = dt.breakpoints orelse return dispatchOom(o, mark);
        var id_buf: [32]u8 = undefined;
        _ = c.snprintf(&id_buf, id_buf.len, "bp-%d", dt.next_breakpoint);
        dt.next_breakpoint += 1;
        bps[dt.breakpoint_len].id = secDupeZ(@ptrCast(&id_buf));
        const url_z: [*:0]const u8 = if (url_buf.data) |d| @ptrCast(d) else "";
        bps[dt.breakpoint_len].url = secDupeZ(url_z);
        bps[dt.breakpoint_len].line = line_no;
        bps[dt.breakpoint_len].column = col_no;
        const bp_id: [*:0]const u8 = bps[dt.breakpoint_len].id orelse "";
        dt.breakpoint_len += 1;
        if (!secBufAppend(o, "{\"breakpointId\":")) return dispatchOom(o, mark);
        if (!jsonEscapeAppend(o, bp_id)) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",\"actualLocation\":{\"scriptId\":\"1\",\"lineNumber\":%d,\"columnNumber\":%d}}", line_no, col_no) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.setPauseOnExceptions")) {
        var state_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(state_buf.data);
        _ = jsonFieldString(msg, "state", &state_buf);
        const state_text: []const u8 = if (state_buf.data) |d| d[0..state_buf.len] else "none";
        if (!setOwnedString(&dt.pause_on_exceptions, state_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.getPossibleBreakpoints")) {
        const line_no: c_int = @intCast(jsonFieldInt(msg, "lineNumber"));
        if (if_buf_appendf(o, "{\"locations\":[{\"scriptId\":\"1\",\"lineNumber\":%d,\"columnNumber\":0,\"type\":\"debuggerStatement\"}]}", line_no) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Debugger.getScriptSource")) {
        var sid_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(sid_buf.data);
        _ = jsonFieldString(msg, "scriptId", &sid_buf);
        const want_id: c_int = if (sid_buf.data) |d| @intCast(c.strtol(@ptrCast(d), null, 10)) else 0;
        var found: ?[*:0]const u8 = null;
        if (dt.scripts) |scripts| {
            var lo: usize = 0;
            var hi: usize = dt.script_len;
            while (lo < hi) {
                const mid = lo + (hi - lo) / 2;
                if (scripts[mid].id == want_id) {
                    found = scripts[mid].source;
                    break;
                } else if (scripts[mid].id < want_id) {
                    lo = mid + 1;
                } else {
                    hi = mid;
                }
            }
        }
        if (found == null) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "script source not available");
            return abi.ERR_NOT_FOUND;
        }
        if (!secBufAppend(o, "{\"scriptSource\":")) return dispatchOom(o, mark);
        if (!jsonEscapeAppend(o, found.?)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOM.getAttributes")) {
        refreshDom(dt);
        const node_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        const node = domFind(dt, node_id);
        if (node == null) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "node not found");
            return abi.ERR_NOT_FOUND;
        }
        if (!secBufAppend(o, "{\"attributes\":[")) return dispatchOom(o, mark);
        if (node.?.attrs) |attrs| {
            var i: usize = 0;
            while (i < node.?.attr_len) : (i += 1) {
                if (i > 0 and !secBufAppend(o, ",")) return dispatchOom(o, mark);
                if (!jsonEscapeAppend(o, attrs[i].name orelse "")) return dispatchOom(o, mark);
                if (!secBufAppend(o, ",")) return dispatchOom(o, mark);
                if (!jsonEscapeAppend(o, attrs[i].value orelse "")) return dispatchOom(o, mark);
            }
        }
        if (!secBufAppend(o, "]}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOM.focus") or ciEqSlice(method, "DOM.scrollIntoViewIfNeeded")) {
        refreshDom(dt);
        const node_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        if (domFind(dt, node_id) == null) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "node not found");
            return abi.ERR_NOT_FOUND;
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOM.setAttributesAsText")) {
        refreshDom(dt);
        const node_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        const node = domFind(dt, node_id);
        if (node == null) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "node not found");
            return abi.ERR_NOT_FOUND;
        }
        var text_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(text_buf.data);
        _ = jsonFieldString(msg, "text", &text_buf);
        const text: []const u8 = if (text_buf.data) |d| d[0..text_buf.len] else "";
        var pos: usize = 0;
        while (pos < text.len) {
            while (pos < text.len and (text[pos] == ' ' or text[pos] == '\t')) pos += 1;
            if (pos >= text.len) break;
            const name_start = pos;
            while (pos < text.len and text[pos] != '=' and text[pos] != ' ') pos += 1;
            const attr_name = text[name_start..pos];
            while (pos < text.len and (text[pos] == ' ' or text[pos] == '=')) pos += 1;
            var attr_value: []const u8 = "";
            if (pos < text.len and (text[pos] == '"' or text[pos] == '\'')) {
                const quote = text[pos];
                pos += 1;
                const value_start = pos;
                while (pos < text.len and text[pos] != quote) pos += 1;
                attr_value = text[value_start..pos];
                if (pos < text.len) pos += 1;
            } else {
                const value_start = pos;
                while (pos < text.len and text[pos] != ' ') pos += 1;
                attr_value = text[value_start..pos];
            }
            if (attr_name.len > 0 and !domAttrSet(node.?, attr_name, attr_value)) return dispatchOom(o, mark);
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOM.getNodeForLocation") or ciEqSlice(method, "DOM.getBoxModel") or ciEqSlice(method, "DOM.getContentQuads")) {
        _ = dispatchError(o, mark, id, session_raw, -32000, "no layout data for the inspected tab");
        return abi.ERR_NOT_FOUND;
    } else if (ciEqSlice(method, "CSS.getComputedStyleForNode")) {
        const node_id: c_int = @intCast(jsonFieldInt(msg, "nodeId"));
        var style = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(style.data);
        var rc: c_int = abi.ERR_UNSUPPORTED;
        if (dt.host2.style_fn) |style_fn| rc = style_fn(dt.host2.ud, node_id, &style);
        if (rc != abi.OK) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "computed style not available for the inspected tab");
            return abi.ERR_UNSUPPORTED;
        }
        if (!secBufAppend(o, "{\"computedStyle\":")) return dispatchOom(o, mark);
        const style_text: []const u8 = if (style.data) |d| d[0..style.len] else "[]";
        if (!secBufAppend(o, style_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.setExtraHTTPHeaders")) {
        var headers = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(headers.data);
        if (!jsonFieldRaw(msg, "headers", &headers)) {
            if (!secBufAppend(&headers, "{}")) return dispatchOom(o, mark);
        }
        const headers_text: []const u8 = if (headers.data) |d| d[0..headers.len] else "{}";
        if (headers_text.len == 0 or headers_text[0] != '{') {
            _ = dispatchError(o, mark, id, session_raw, -32602, "invalid params: headers must be an object");
            return abi.ERR_INVALID;
        }
        if (!setOwnedString(&dt.extra_headers_json, headers_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.setCacheDisabled")) {
        dt.cache_disabled = indexOf(msg, "\"cacheDisabled\":true") != null;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.emulateNetworkConditions")) {
        var cond = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(cond.data);
        if (!jsonFieldRaw(msg, "params", &cond)) {
            if (!secBufAppend(&cond, msg)) return dispatchOom(o, mark);
        }
        const cond_text: []const u8 = if (cond.data) |d| d[0..cond.len] else "null";
        if (!setOwnedString(&dt.network_conditions_json, cond_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Network.getResponseBody")) {
        var rid = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(rid.data);
        if (!jsonFieldString(msg, "requestId", &rid) or rid.len == 0) {
            _ = dispatchError(o, mark, id, session_raw, -32602, "invalid params: requestId is required");
            return abi.ERR_INVALID;
        }
        const want: []const u8 = if (rid.data) |d| d[0..rid.len] else "";
        var found: ?*BodyEntry = null;
        if (bodyFind(dt, want)) |bi| {
            if (dt.bodies) |bodies| found = &bodies[bi];
        }
        if (found == null) {
            _ = dispatchError(o, mark, id, session_raw, -32000, "no response body for the given request");
            return abi.ERR_NOT_FOUND;
        }
        if (!secBufAppend(o, "{\"body\":")) return dispatchOom(o, mark);
        if (!jsonEscapeAppend(o, found.?.body orelse "")) return dispatchOom(o, mark);
        if (if_buf_appendf(o, ",\"base64Encoded\":%s}", if (found.?.base64_encoded) @as([*:0]const u8, "true") else @as([*:0]const u8, "false")) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setDeviceMetricsOverride")) {
        dt.metrics_width = @intCast(jsonFieldInt(msg, "width"));
        dt.metrics_height = @intCast(jsonFieldInt(msg, "height"));
        const dpr = jsonFieldDouble(msg, "deviceScaleFactor");
        if (dpr > 0) dt.metrics_dpr = dpr;
        dt.metrics_mobile = indexOf(msg, "\"mobile\":true") != null;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.clearDeviceMetricsOverride")) {
        dt.metrics_width = 1280;
        dt.metrics_height = 720;
        dt.metrics_dpr = 1;
        dt.metrics_mobile = false;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setUserAgentOverride") or ciEqSlice(method, "Network.setUserAgentOverride")) {
        var ua = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(ua.data);
        _ = jsonFieldString(msg, "userAgent", &ua);
        const ua_text: []const u8 = if (ua.data) |d| d[0..ua.len] else "";
        if (!setOwnedString(&dt.ua_override, ua_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setEmulatedMedia")) {
        var media = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(media.data);
        _ = jsonFieldString(msg, "media", &media);
        const media_text: []const u8 = if (media.data) |d| d[0..media.len] else "";
        if (!setOwnedString(&dt.emulated_media, media_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setCPUThrottlingRate")) {
        const rate = jsonFieldDouble(msg, "rate");
        if (rate > 0) dt.cpu_throttle = rate;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setGeolocationOverride")) {
        dt.geo_lat = jsonFieldDouble(msg, "latitude");
        dt.geo_lon = jsonFieldDouble(msg, "longitude");
        dt.geo_accuracy = jsonFieldDouble(msg, "accuracy");
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setTimezoneOverride")) {
        var tz = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(tz.data);
        _ = jsonFieldString(msg, "timezoneId", &tz);
        const tz_text: []const u8 = if (tz.data) |d| d[0..tz.len] else "";
        if (!setOwnedString(&dt.timezone_override, tz_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setLocaleOverride")) {
        var locale = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(locale.data);
        _ = jsonFieldString(msg, "locale", &locale);
        const locale_text: []const u8 = if (locale.data) |d| d[0..locale.len] else "";
        if (!setOwnedString(&dt.locale_override, locale_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Emulation.setScrollbarsHidden") or ciEqSlice(method, "Emulation.setTouchEmulationEnabled") or ciEqSlice(method, "Emulation.setEmitTouchEventsForMouse") or ciEqSlice(method, "Emulation.setHardwareConcurrencyOverride") or ciEqSlice(method, "Emulation.setVirtualTimePolicy")) {
        if (ciEqSlice(method, "Emulation.setScrollbarsHidden")) dt.scrollbars_hidden = jsonBoolParam(msg, "hidden");
        if (ciEqSlice(method, "Emulation.setTouchEmulationEnabled") or ciEqSlice(method, "Emulation.setEmitTouchEventsForMouse")) dt.touch_emulation = jsonBoolParam(msg, "enabled");
        if (ciEqSlice(method, "Emulation.setHardwareConcurrencyOverride")) dt.hardware_concurrency = @intCast(jsonFieldInt(msg, "hardwareConcurrency"));
        if (ciEqSlice(method, "Emulation.setVirtualTimePolicy")) {
            var raw_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(raw_buf.data);
            if (jsonFieldRaw(msg, "params", &raw_buf)) {
                const text: []const u8 = if (raw_buf.data) |d| d[0..raw_buf.len] else "{}";
                if (!setOwnedString(&dt.virtual_time_policy_json, text)) return dispatchOom(o, mark);
            }
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Overlay.highlightNode") or ciEqSlice(method, "DOM.highlightNode")) {
        dt.highlight_node = @intCast(jsonFieldInt(msg, "nodeId"));
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Overlay.setInspectMode")) {
        var mode = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(mode.data);
        _ = jsonFieldString(msg, "mode", &mode);
        const mode_text: []const u8 = if (mode.data) |d| d[0..mode.len] else "none";
        if (!setOwnedString(&dt.inspect_mode, mode_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Input.dispatchMouseEvent") or ciEqSlice(method, "Input.dispatchKeyEvent") or ciEqSlice(method, "Input.dispatchTouchEvent") or ciEqSlice(method, "Input.insertText") or ciEqSlice(method, "Input.imeSetComposition") or ciEqSlice(method, "Input.synthesizePinchGesture") or ciEqSlice(method, "Input.synthesizeScrollGesture") or ciEqSlice(method, "Input.synthesizeTapGesture")) {
        const kind_z = secDupeSlice(method) orelse return dispatchOom(o, mark);
        defer c.free(kind_z);
        const input_rc = queueOrForwardInput(dt, kind_z, msg);
        if (input_rc != abi.OK) {
            _ = dispatchError(o, mark, id, session_raw, -32000, if (input_rc == abi.ERR_INVALID) "input queue full" else "input dispatch failed");
            return input_rc;
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Storage.getCookies")) {
        if (!secBufAppend(o, "{\"cookies\":")) return dispatchOom(o, mark);
        if (!secBufAppend(o, if (dt.cookies_json) |text| abi.sliceZ(text) else "[]")) return dispatchOom(o, mark);
        if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Storage.clearDataForOrigin") or ciEqSlice(method, "Network.clearBrowserCookies")) {
        c.free(dt.cookies_json);
        dt.cookies_json = secDupeZ("[]");
        if (dt.storage) |items| {
            var i: usize = 0;
            while (i < dt.storage_len) : (i += 1) {
                c.free(items[i].key);
                c.free(items[i].value);
            }
        }
        dt.storage_len = 0;
        dt.storage_total = 0;
        storageIndexDrop(dt);
        dt.storage_index_broken = false;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOMStorage.getDOMStorageItems")) {
        if (!secBufAppend(o, "{\"entries\":[")) return dispatchOom(o, mark);
        if (dt.storage) |items| {
            var i: usize = 0;
            while (i < dt.storage_len) : (i += 1) {
                if (i > 0 and !secBufAppend(o, ",")) return dispatchOom(o, mark);
                if (!secBufAppend(o, "[")) return dispatchOom(o, mark);
                if (!jsonEscapeAppend(o, items[i].key orelse "")) return dispatchOom(o, mark);
                if (!secBufAppend(o, ",")) return dispatchOom(o, mark);
                if (!jsonEscapeAppend(o, items[i].value orelse "")) return dispatchOom(o, mark);
                if (!secBufAppend(o, "]")) return dispatchOom(o, mark);
            }
        }
        if (!secBufAppend(o, "]}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOMStorage.setDOMStorageItem")) {
        var key_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(key_buf.data);
        _ = jsonFieldString(msg, "key", &key_buf);
        var value_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(value_buf.data);
        _ = jsonFieldString(msg, "value", &value_buf);
        const key_text: []const u8 = if (key_buf.data) |d| d[0..key_buf.len] else "";
        const value_text: []const u8 = if (value_buf.data) |d| d[0..value_buf.len] else "";
        if (!storageSetPair(dt, key_text, value_text)) return dispatchOom(o, mark);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "DOMStorage.removeDOMStorageItem")) {
        var key_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(key_buf.data);
        _ = jsonFieldString(msg, "key", &key_buf);
        const want: []const u8 = if (key_buf.data) |d| d[0..key_buf.len] else "";
        if (storageFind(dt, want)) |i| {
            if (dt.storage) |items| {
                const last = dt.storage_len - 1;
                if (items[i].key) |k| dt.storage_total -|= c.strlen(k);
                if (items[i].value) |v| dt.storage_total -|= c.strlen(v);
                storageIndexRemove(dt, want, i);
                c.free(items[i].key);
                c.free(items[i].value);
                if (i != last) {
                    items[i] = items[last];
                    if (items[i].key) |mk| storageIndexUpdate(dt, abi.sliceZ(mk), last, i);
                }
                dt.storage_len -= 1;
            }
        }
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Security.setIgnoreCertificateErrors")) {
        dt.ignore_cert_errors = indexOf(msg, "\"ignore\":true") != null;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Security.getSecurityState")) {
        const secure = dt.page_url != null and indexOf(abi.sliceZ(dt.page_url.?), "https:") == 0;
        if (if_buf_appendf(o, "{\"securityState\":\"%s\"}", if (secure) @as([*:0]const u8, "secure") else @as([*:0]const u8, "neutral")) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Target.getTargetInfo")) {
        if (!secBufAppend(o, "{\"targetInfo\":{\"targetId\":\"main\",\"type\":\"page\",\"title\":\"\",\"url\":")) return dispatchOom(o, mark);
        if (!jsonEscapeAppend(o, dt.page_url orelse "about:blank")) return dispatchOom(o, mark);
        if (!secBufAppend(o, ",\"attached\":true,\"canAccessOpener\":false}}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Target.attachToTarget") or ciEqSlice(method, "Target.attachToBrowserTarget")) {
        if (!secBufAppend(o, "{\"sessionId\":\"main\"}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Target.detachFromTarget") or ciEqSlice(method, "Target.closeTarget") or ciEqSlice(method, "Target.activateTarget")) {
        if (!secBufAppend(o, "{\"success\":true}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Target.createTarget")) {
        var url_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(url_buf.data);
        _ = jsonFieldString(msg, "url", &url_buf);
        const url_z: [*:0]const u8 = if (url_buf.data) |d| @ptrCast(d) else "about:blank";
        if (dt.host.navigate_fn) |nav| _ = nav(dt.host.ud, url_z);
        if (!secBufAppend(o, "{\"targetId\":\"main\"}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Browser.getWindowForTarget")) {
        if (if_buf_appendf(o, "{\"windowId\":1,\"bounds\":{\"left\":0,\"top\":0,\"width\":%d,\"height\":%d,\"windowState\":\"normal\"}}", dt.metrics_width, dt.metrics_height) != abi.OK) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Browser.setWindowBounds")) {
        const width: c_int = @intCast(jsonFieldInt(msg, "width"));
        const height: c_int = @intCast(jsonFieldInt(msg, "height"));
        if (width > 0) dt.metrics_width = width;
        if (height > 0) dt.metrics_height = height;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Browser.close")) {
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Tracing.start")) {
        dt.tracing = true;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Tracing.end")) {
        dt.tracing = false;
        if (!secBufAppend(&dt.events, "{\"method\":\"Tracing.dataCollected\",\"params\":{\"value\":[")) return dispatchOom(o, mark);
        if (dt.prof_nodes) |nodes| {
            var first = true;
            var i: usize = 0;
            while (i < dt.prof_len) : (i += 1) {
                if (nodes[i].hit_count == 0) continue;
                if (!first and !secBufAppend(&dt.events, ",")) return dispatchOom(o, mark);
                first = false;
                if (!secBufAppend(&dt.events, "{\"name\":")) return dispatchOom(o, mark);
                if (!jsonEscapeAppend(&dt.events, nodes[i].name orelse "")) return dispatchOom(o, mark);
                if (if_buf_appendf(&dt.events, ",\"cat\":\"devtools.timeline\",\"ph\":\"X\",\"ts\":%lld,\"dur\":%llu,\"pid\":1,\"tid\":1,\"args\":{\"url\":", @as(c_longlong, dt.prof_start_us), @as(c_ulonglong, nodes[i].hit_count * 1000)) != abi.OK) return dispatchOom(o, mark);
                if (!jsonEscapeAppend(&dt.events, nodes[i].url orelse "")) return dispatchOom(o, mark);
                if (!secBufAppend(&dt.events, "}}")) return dispatchOom(o, mark);
            }
        }
        if (!secBufAppend(&dt.events, "]}}\n")) return dispatchOom(o, mark);
        if (!secBufAppend(&dt.events, "{\"method\":\"Tracing.tracingComplete\",\"params\":{\"dataLossOccurred\":false}}\n")) return dispatchOom(o, mark);
        capDevToolsBuffers(dt);
        flushDevToolsEvents(dt);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Profiler.startPreciseCoverage")) {
        dt.coverage = true;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Profiler.stopPreciseCoverage")) {
        dt.coverage = false;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "Profiler.takePreciseCoverage") or ciEqSlice(method, "Profiler.getBestEffortCoverage")) {
        if (!secBufAppend(o, "{\"result\":[")) return dispatchOom(o, mark);
        if (dt.scripts) |scripts| {
            var i: usize = 0;
            while (i < dt.script_len) : (i += 1) {
                if (i > 0 and !secBufAppend(o, ",")) return dispatchOom(o, mark);
                if (if_buf_appendf(o, "{\"scriptId\":\"%d\",\"url\":", scripts[i].id) != abi.OK) return dispatchOom(o, mark);
                if (!jsonEscapeAppend(o, scripts[i].url orelse "")) return dispatchOom(o, mark);
                if (!secBufAppend(o, ",\"functions\":[]}")) return dispatchOom(o, mark);
            }
        }
        if (!secBufAppend(o, "]}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "HeapProfiler.collectGarbage")) {
        if (dt.host2.gc_fn) |gc_fn| _ = gc_fn(dt.host2.ud);
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "HeapProfiler.startSampling")) {
        dt.heap_tracking = true;
        if (!secBufAppend(o, "{}")) return dispatchOom(o, mark);
    } else if (ciEqSlice(method, "HeapProfiler.stopSampling") or ciEqSlice(method, "HeapProfiler.getSamplingProfile")) {
        dt.heap_tracking = false;
        if (!heapSnapshotJson(dt, o)) return dispatchOom(o, mark);
    } else {
        _ = dispatchError(o, mark, id, session_raw, -32601, "method not found");
        return abi.ERR_UNSUPPORTED;
    }
    if (!secBufAppend(o, "}")) return dispatchOom(o, mark);
    flushDevToolsEvents(dt);
    return abi.OK;
}
extern fn if_sha1(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
export fn if_totp_code(secret_base32: ?[*:0]const u8, unix_seconds: i64, period: u32, digits: u32, out: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    const secret_ptr = secret_base32 orelse return abi.ERR_INVALID;
    const out_ptr = out orelse return abi.ERR_INVALID;
    if (unix_seconds < 0) return abi.ERR_INVALID;
    if (period > 86400) return abi.ERR_INVALID;
    if (abi.boundedLen(secret_ptr, 4096) == null) return abi.ERR_INVALID;
    const digit_count: usize = if (digits == 0) 6 else @min(digits, 8);
    if (out_cap <= digit_count) return abi.ERR_INVALID;
    _ = c.memset(out_ptr, 0, digit_count + 1);
    var key: [128]u8 = undefined;
    defer if_secure_zero(&key, key.len);
    var key_len: usize = 0;
    var buffer: u32 = 0;
    var bits: u32 = 0;
    for (abi.sliceZ(secret_ptr)) |raw_ch| {
        if (raw_ch == ' ' or raw_ch == '-' or raw_ch == '=') continue;
        var ch = raw_ch;
        if (ch >= 'a' and ch <= 'z') ch -= 32;
        const value: u32 = if (ch >= 'A' and ch <= 'Z') ch - 'A' else if (ch >= '2' and ch <= '7') ch - '2' + 26 else return abi.ERR_PARSE;
        buffer = (buffer << 5) | value;
        bits += 5;
        if (bits >= 8) {
            bits -= 8;
            if (key_len >= key.len) return abi.ERR_INVALID;
            key[key_len] = @intCast((buffer >> @intCast(bits)) & 0xFF);
            key_len += 1;
        }
    }
    if (key_len == 0) return abi.ERR_PARSE;
    const step: u64 = if (period == 0) 30 else period;
    const counter: u64 = @intCast(@divFloor(unix_seconds, @as(i64, @intCast(step))));
    var counter_bytes: [8]u8 = undefined;
    var i: usize = 0;
    while (i < 8) : (i += 1) counter_bytes[i] = @intCast((counter >> @intCast((7 - i) * 8)) & 0xFF);
    var key_block: [64]u8 = undefined;
    defer if_secure_zero(&key_block, key_block.len);
    _ = c.memset(&key_block, 0, 64);
    if (key_len > 64) {
        var hashed: [20]u8 = undefined;
        defer if_secure_zero(&hashed, hashed.len);
        if (if_sha1(&key, key_len, &hashed) != abi.OK) return abi.ERR_INVALID;
        _ = c.memcpy(&key_block, &hashed, 20);
    } else {
        _ = c.memcpy(&key_block, &key, key_len);
    }
    var inner: [72]u8 = undefined;
    defer if_secure_zero(&inner, inner.len);
    i = 0;
    while (i < 64) : (i += 1) inner[i] = key_block[i] ^ 0x36;
    _ = c.memcpy(inner[64..].ptr, &counter_bytes, 8);
    var inner_hash: [20]u8 = undefined;
    defer if_secure_zero(&inner_hash, inner_hash.len);
    if (if_sha1(&inner, 72, &inner_hash) != abi.OK) return abi.ERR_INVALID;
    var outer: [84]u8 = undefined;
    defer if_secure_zero(&outer, outer.len);
    i = 0;
    while (i < 64) : (i += 1) outer[i] = key_block[i] ^ 0x5C;
    _ = c.memcpy(outer[64..].ptr, &inner_hash, 20);
    var mac: [20]u8 = undefined;
    defer if_secure_zero(&mac, mac.len);
    if (if_sha1(&outer, 84, &mac) != abi.OK) return abi.ERR_INVALID;
    const offset: usize = mac[19] & 0x0F;
    var code: u32 = (@as(u32, mac[offset] & 0x7F) << 24) | (@as(u32, mac[offset + 1]) << 16) | (@as(u32, mac[offset + 2]) << 8) | mac[offset + 3];
    var divisor: u32 = 1;
    i = 0;
    while (i < digit_count) : (i += 1) divisor *= 10;
    code %= divisor;
    var pos = digit_count;
    while (pos > 0) {
        pos -= 1;
        out_ptr[pos] = @intCast('0' + code % 10);
        code /= 10;
    }
    out_ptr[digit_count] = 0;
    return abi.OK;
}
extern "c" fn opendir(name: [*:0]const u8) ?*anyopaque;
extern "c" fn readdir(dir: ?*anyopaque) ?*anyopaque;
extern "c" fn closedir(dir: ?*anyopaque) c_int;
extern fn if_x509_verify(chain_der: ?[*]const u8, chain_len: usize, anchors_der: ?[*]const u8, anchors_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) c_int;
fn pemBlockValid(block: []const u8) bool {
    const begin = "-----BEGIN CERTIFICATE-----";
    const end = "-----END CERTIFICATE-----";
    if (block.len < begin.len + end.len + 16) return false;
    if (!ciEqSlice(block[0..begin.len], begin)) return false;
    if (!ciEqSlice(block[block.len - end.len ..], end)) return false;
    var payload: usize = 0;
    for (block[begin.len .. block.len - end.len]) |ch| {
        if (ch == '\n' or ch == '\r' or ch == ' ' or ch == '\t') continue;
        const ok = (ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '+' or ch == '/' or ch == '=';
        if (!ok) return false;
        payload += 1;
    }
    return payload >= 16 and payload % 4 == 0;
}
fn pemBlockHash(block: []const u8) u64 {
    var hash: u64 = 1469598103934665603;
    for (block) |ch| {
        if (ch == '\n' or ch == '\r' or ch == ' ' or ch == '\t') continue;
        hash ^= ch;
        hash *%= 1099511628211;
    }
    return hash;
}
fn pemBlockHash2(block: []const u8) u64 {
    var hash: u64 = 0xcbf29ce484222325;
    for (block) |ch| {
        if (ch == '\n' or ch == '\r' or ch == ' ' or ch == '\t') continue;
        hash ^= @as(u64, ch) + 0x9e3779b97f4a7c15 + (hash << 6) + (hash >> 2);
        hash *%= 0x100000001b3;
    }
    return hash;
}
fn appendPemBlocksDedup(text: []const u8, out: *abi.Buf, seen: *abi.Buf, out_count: *usize) bool {
    var pos: usize = 0;
    while (indexOf(text[pos..], "-----BEGIN CERTIFICATE-----")) |rel| {
        const start = pos + rel;
        const end_rel = indexOf(text[start..], "-----END CERTIFICATE-----") orelse break;
        const block_end = start + end_rel + 25;
        const block = text[start..block_end];
        pos = block_end;
        if (block.len > 2 * 1024 * 1024) continue;
        if (out.len > 32 * 1024 * 1024) break;
        if (!pemBlockValid(block)) continue;
        const hash = pemBlockHash(block);
        const hash2 = pemBlockHash2(block);
        var duplicate = false;
        if (seen.data) |hashes| {
            var i: usize = 0;
            while (i + 16 <= seen.len) : (i += 16) {
                var existing: u64 = 0;
                var existing2: u64 = 0;
                _ = c.memcpy(&existing, hashes + i, 8);
                _ = c.memcpy(&existing2, hashes + i + 8, 8);
                if (existing == hash and existing2 == hash2) duplicate = true;
            }
        }
        if (duplicate) continue;
        var pair: [16]u8 = undefined;
        _ = c.memcpy(&pair, &hash, 8);
        _ = c.memcpy(&pair[8], &hash2, 8);
        if (if_buf_append(seen, &pair, 16) != abi.OK) return false;
        if (!secBufAppend(out, block)) return false;
        if (!secBufAppend(out, "\n")) return false;
        out_count.* += 1;
        if (out_count.* >= 4096) break;
    }
    return true;
}
fn countPemBlocks(text: []const u8) usize {
    var count: usize = 0;
    var pos: usize = 0;
    while (indexOf(text[pos..], "-----BEGIN CERTIFICATE-----")) |rel| {
        const start = pos + rel;
        if (indexOf(text[start..], "-----END CERTIFICATE-----")) |end_rel| {
            if (pemBlockValid(text[start .. start + end_rel + 25])) count += 1;
            pos = start + end_rel + 25;
        } else break;
    }
    return count;
}
fn readFileInto(path: [*:0]const u8, out: *abi.Buf, max_bytes: usize) bool {
    const f = c.fopen(path, "rb") orelse return false;
    defer _ = c.fclose(f);
    var chunk: [32768]u8 = undefined;
    while (true) {
        const n = c.fread(&chunk, 1, chunk.len, f);
        if (n > 0) {
            if (out.len + n > max_bytes) return false;
            if (if_buf_append(out, &chunk, n) != abi.OK) return false;
        }
        if (n < chunk.len) break;
    }
    return true;
}
fn tryAnchorFile(path: [*:0]const u8, out: *abi.Buf, seen: *abi.Buf, out_count: *usize) bool {
    var data = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(data.data);
    if (!readFileInto(path, &data, 64 * 1024 * 1024)) return false;
    const text: []const u8 = if (data.data) |d| d[0..data.len] else "";
    const before = out_count.*;
    if (!appendPemBlocksDedup(text, out, seen, out_count)) return false;
    return out_count.* > before;
}
const WinFindData = extern struct {
    attrs: u32,
    creation_low: u32,
    creation_high: u32,
    access_low: u32,
    access_high: u32,
    write_low: u32,
    write_high: u32,
    size_high: u32,
    size_low: u32,
    reserved0: u32,
    reserved1: u32,
    file_name: [260]u8,
    alternate_name: [14]u8,
};
fn tryAnchorDirWindows(dir_path: [*:0]const u8, out: *abi.Buf, seen: *abi.Buf, out_count: *usize) bool {
    if (comptime builtin.os.tag != .windows) return false;
    const kernel32 = LoadLibraryA("kernel32.dll") orelse return false;
    const FindFirstFileA = @as(?*const fn ([*:0]const u8, *WinFindData) callconv(.winapi) ?*anyopaque, @ptrCast(GetProcAddress(kernel32, "FindFirstFileA"))) orelse return false;
    const FindNextFileA = @as(?*const fn (?*anyopaque, *WinFindData) callconv(.winapi) c_int, @ptrCast(GetProcAddress(kernel32, "FindNextFileA"))) orelse return false;
    const FindClose = @as(?*const fn (?*anyopaque) callconv(.winapi) c_int, @ptrCast(GetProcAddress(kernel32, "FindClose"))) orelse return false;
    var pattern = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(pattern.data);
    if (!secBufAppend(&pattern, abi.sliceZ(dir_path))) return false;
    if (!secBufAppend(&pattern, "\\*")) return false;
    if (if_buf_append_char(&pattern, 0) != abi.OK) return false;
    var find_data: WinFindData = undefined;
    const handle = FindFirstFileA(@ptrCast(pattern.data.?), &find_data) orelse return false;
    defer _ = FindClose(handle);
    const invalid = @as(?*anyopaque, @ptrFromInt(~@as(usize, 0)));
    if (handle == invalid) return false;
    const before = out_count.*;
    var attempted: usize = 0;
    while (true) {
        attempted += 1;
        if (attempted > 8192) break;
        const name = abi.sliceZ(@ptrCast(&find_data.file_name));
        if (name.len > 0 and !ciEqSlice(name, ".") and !ciEqSlice(name, "..") and find_data.attrs & 0x10 == 0) {
            var path = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(path.data);
            if (secBufAppend(&path, abi.sliceZ(dir_path)) and secBufAppend(&path, "\\") and secBufAppend(&path, name) and if_buf_append_char(&path, 0) == abi.OK) {
                _ = tryAnchorFile(@ptrCast(path.data.?), out, seen, out_count);
            }
        }
        if (out_count.* > 4096) break;
        if (FindNextFileA(handle, &find_data) == 0) break;
    }
    return out_count.* > before;
}
fn tryAnchorDir(dir_path: [*:0]const u8, out: *abi.Buf, seen: *abi.Buf, out_count: *usize) bool {
    if (comptime builtin.os.tag == .windows) return tryAnchorDirWindows(dir_path, out, seen, out_count);
    const dir = opendir(dir_path) orelse return false;
    defer _ = closedir(dir);
    const name_offset: usize = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 21 else 19;
    const before = out_count.*;
    var attempted: usize = 0;
    while (readdir(dir)) |entry| {
        attempted += 1;
        if (attempted > 8192) break;
        const entry_bytes: [*]const u8 = @ptrCast(entry);
        const name_ptr: [*:0]const u8 = @ptrCast(entry_bytes + name_offset);
        const name = abi.sliceZ(name_ptr);
        if (name.len == 0 or ciEqSlice(name, ".") or ciEqSlice(name, "..")) continue;
        var path = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(path.data);
        if (!secBufAppend(&path, abi.sliceZ(dir_path))) continue;
        if (!secBufAppend(&path, "/")) continue;
        if (!secBufAppend(&path, name)) continue;
        if (if_buf_append_char(&path, 0) != abi.OK) continue;
        _ = tryAnchorFile(@ptrCast(path.data.?), out, seen, out_count);
        if (out_count.* > 4096) break;
    }
    return out_count.* > before;
}
fn base64EncodeAppend(out: *abi.Buf, data: []const u8) bool {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var i: usize = 0;
    while (i < data.len) : (i += 3) {
        const remaining = data.len - i;
        const b0: u32 = data[i];
        const b1: u32 = if (remaining > 1) data[i + 1] else 0;
        const b2: u32 = if (remaining > 2) data[i + 2] else 0;
        var chars: [4]u8 = undefined;
        chars[0] = alphabet[(b0 >> 2) & 63];
        chars[1] = alphabet[((b0 << 4) | (b1 >> 4)) & 63];
        chars[2] = if (remaining > 1) alphabet[((b1 << 2) | (b2 >> 6)) & 63] else '=';
        chars[3] = if (remaining > 2) alphabet[b2 & 63] else '=';
        if (!secBufAppend(out, &chars)) return false;
    }
    return true;
}
fn derToPemAppend(out: *abi.Buf, der: []const u8) bool {
    if (!secBufAppend(out, "-----BEGIN CERTIFICATE-----\n")) return false;
    var pos: usize = 0;
    while (pos < der.len) {
        const take = @min(der.len - pos, 48);
        if (!base64EncodeAppend(out, der[pos .. pos + take])) return false;
        if (!secBufAppend(out, "\n")) return false;
        pos += take;
    }
    return secBufAppend(out, "-----END CERTIFICATE-----\n");
}
const CertContext = extern struct {
    encoding: u32,
    encoded: ?[*]const u8,
    encoded_len: u32,
    cert_info: ?*anyopaque,
    store: ?*anyopaque,
};
fn tryWindowsRootStore(out: *abi.Buf, seen: *abi.Buf, out_count: *usize) bool {
    if (comptime builtin.os.tag != .windows) return false;
    const crypt32 = LoadLibraryA("crypt32.dll") orelse return false;
    const CertOpenSystemStoreW = @as(?*const fn (?*anyopaque, [*:0]const u16) callconv(.winapi) ?*anyopaque, @ptrCast(GetProcAddress(crypt32, "CertOpenSystemStoreW"))) orelse return false;
    const CertEnumCertificatesInStore = @as(?*const fn (?*anyopaque, ?*const CertContext) callconv(.winapi) ?*const CertContext, @ptrCast(GetProcAddress(crypt32, "CertEnumCertificatesInStore"))) orelse return false;
    const CertCloseStore = @as(?*const fn (?*anyopaque, u32) callconv(.winapi) c_int, @ptrCast(GetProcAddress(crypt32, "CertCloseStore"))) orelse return false;
    const store_names = [_][*:0]const u16{ &[_:0]u16{ 'R', 'O', 'O', 'T' }, &[_:0]u16{ 'C', 'A' } };
    const before = out_count.*;
    for (store_names) |store_name| {
        const store = CertOpenSystemStoreW(null, store_name) orelse continue;
        defer _ = CertCloseStore(store, 0);
        var context: ?*const CertContext = null;
        while (true) {
            context = CertEnumCertificatesInStore(store, context);
            const cert = context orelse break;
            const encoded = cert.encoded orelse continue;
            if (cert.encoded_len == 0 or cert.encoded_len > 1024 * 1024) continue;
            var pem = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(pem.data);
            if (!derToPemAppend(&pem, encoded[0..cert.encoded_len])) continue;
            const text: []const u8 = if (pem.data) |d| d[0..pem.len] else "";
            if (!appendPemBlocksDedup(text, out, seen, out_count)) return false;
            if (out_count.* > 4096) break;
        }
    }
    return out_count.* > before;
}
var anchor_cache_lock: i32 = 0;
const AnchorBlob = struct { refs: usize, len: usize, count: usize, source_len: usize };
var anchor_cache_blob: ?*AnchorBlob = null;
fn anchorBlobData(b: *AnchorBlob) [*]u8 {
    return @ptrFromInt(@intFromPtr(b) + @sizeOf(AnchorBlob));
}
fn anchorBlobSource(b: *AnchorBlob) []const u8 {
    const data = anchorBlobData(b);
    return (data + b.len + 1)[0..b.source_len];
}
fn anchorBlobRetain(b: *AnchorBlob) void {
    _ = abi.atomicAddUsize(&b.refs, 1);
}
fn anchorBlobRelease(b: ?*AnchorBlob) void {
    const blob = b orelse return;
    if (abi.atomicSubUsize(&blob.refs, 1) == 1) c.free(@ptrCast(blob));
}
fn anchorBlobNew(pem: []const u8, count: usize, source: []const u8) ?*AnchorBlob {
    const total = abi.checkedAdd(@sizeOf(AnchorBlob), abi.satAdd(abi.satAdd(pem.len, 1), abi.satAdd(source.len, 1))) orelse return null;
    const raw = c.malloc(total) orelse return null;
    const blob: *AnchorBlob = @ptrCast(@alignCast(raw));
    blob.* = .{ .refs = 1, .len = pem.len, .count = count, .source_len = source.len };
    const data = anchorBlobData(blob);
    if (pem.len > 0) _ = c.memcpy(data, pem.ptr, pem.len);
    data[pem.len] = 0;
    if (source.len > 0) _ = c.memcpy(data + pem.len + 1, source.ptr, source.len);
    data[pem.len + 1 + source.len] = 0;
    return blob;
}
var anchor_cache_expires_us: i64 = 0;
var anchor_cache_loading: bool = false;
var anchor_cache_gen: u64 = 0;
var anchor_cache_fail_until_us: i64 = 0;
var anchor_cache_fail_rc: c_int = 0;
extern "c" fn sched_yield() c_int;
fn anchorCacheLock() void {
    var spins: usize = 0;
    while (@atomicRmw(i32, &anchor_cache_lock, .Xchg, 1, .acquire) != 0) {
        spins += 1;
        if (spins > 1024) {
            if (comptime builtin.os.tag != .windows) _ = sched_yield();
            spins = 0;
        }
    }
}
fn anchorCacheUnlock() void {
    @atomicStore(i32, &anchor_cache_lock, 0, .release);
}
export fn if_trust_anchors_cache_clear() callconv(.c) void {
    anchorCacheLock();
    const old = anchor_cache_blob;
    anchor_cache_blob = null;
    anchor_cache_expires_us = 0;
    anchor_cache_fail_until_us = 0;
    anchor_cache_fail_rc = 0;
    anchor_cache_gen +%= 1;
    anchorCacheUnlock();
    anchorBlobRelease(old);
}
fn anchorCacheFinishLoad(owned: bool) void {
    if (!owned) return;
    anchorCacheLock();
    anchor_cache_loading = false;
    anchorCacheUnlock();
}
fn loadTrustAnchorsUncached(out: *abi.Buf, out_count: *usize, out_source: ?*abi.Buf) c_int {
    var seen = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(seen.data);
    const env_files = [_][*:0]const u8{ "IF_CA_FILE", "SSL_CERT_FILE" };
    for (env_files) |env_name| {
        if (c.getenv(env_name)) |path| {
            if (path[0] == 0) continue;
            if (tryAnchorFile(path, out, &seen, out_count)) {
                if (out_source) |src| {
                    if (!secBufAppend(src, abi.sliceZ(path))) return abi.ERR_OOM;
                }
                return abi.OK;
            }
            return abi.ERR_IO;
        }
    }
    if (c.getenv("SSL_CERT_DIR")) |dir_path| {
        if (dir_path[0] != 0 and tryAnchorDir(dir_path, out, &seen, out_count)) {
            if (out_source) |src| {
                if (!secBufAppend(src, abi.sliceZ(dir_path))) return abi.ERR_OOM;
            }
            return abi.OK;
        }
    }
    if (comptime builtin.os.tag == .windows) {
        if (tryWindowsRootStore(out, &seen, out_count)) {
            if (out_source) |src| {
                if (!secBufAppend(src, "windows:ROOT+CA")) return abi.ERR_OOM;
            }
            return abi.OK;
        }
    }
    const files = [_][*:0]const u8{
        "/etc/ssl/certs/ca-certificates.crt",
        "/etc/pki/tls/certs/ca-bundle.crt",
        "/etc/ssl/cert.pem",
        "/etc/pki/tls/cert.pem",
        "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem",
        "/etc/ssl/certs/ca-bundle.crt",
        "/usr/local/etc/openssl/cert.pem",
        "/opt/homebrew/etc/openssl@3/cert.pem",
        "/usr/local/etc/openssl@3/cert.pem",
        "/system/etc/security/cacerts/ca-certificates.crt",
    };
    for (files) |path| {
        if (tryAnchorFile(path, out, &seen, out_count)) {
            if (out_source) |src| {
                if (!secBufAppend(src, abi.sliceZ(path))) return abi.ERR_OOM;
            }
            return abi.OK;
        }
    }
    const dirs = [_][*:0]const u8{
        "/system/etc/security/cacerts",
        "/apex/com.android.conscrypt/cacerts",
        "/etc/ssl/certs",
    };
    for (dirs) |dir_path| {
        if (tryAnchorDir(dir_path, out, &seen, out_count)) {
            if (out_source) |src| {
                if (!secBufAppend(src, abi.sliceZ(dir_path))) return abi.ERR_OOM;
            }
            return abi.OK;
        }
    }
    return abi.ERR_NOT_FOUND;
}
export fn if_trust_anchors_system(out_pem: ?*abi.Buf, out_count: ?*usize, out_source: ?*abi.Buf) callconv(.c) c_int {
    const out = out_pem orelse return abi.ERR_INVALID;
    if (out_count) |oc| oc.* = 0;
    const env_override = c.getenv("IF_CA_FILE") != null or c.getenv("SSL_CERT_FILE") != null or c.getenv("SSL_CERT_DIR") != null;
    var loading_owned = false;
    var loading_gen: u64 = 0;
    var load_gen_set = false;
    if (!env_override) {
        const wait_deadline = nowUs() + 10 * 1000000;
        while (true) {
        anchorCacheLock();
        if (anchor_cache_blob != null and nowUs() < anchor_cache_expires_us) {
            const blob = anchor_cache_blob.?;
            anchorBlobRetain(blob);
            anchorCacheUnlock();
            defer anchorBlobRelease(blob);
            const ok = secBufAppend(out, anchorBlobData(blob)[0..blob.len]);
            if (out_count) |oc| oc.* = blob.count;
            if (ok and out_source != null) {
                _ = secBufAppend(out_source.?, anchorBlobSource(blob));
            }
            return if (ok) abi.OK else abi.ERR_OOM;
        }
        if (!anchor_cache_loading and nowUs() < anchor_cache_fail_until_us) {
            const fail_rc = anchor_cache_fail_rc;
            anchorCacheUnlock();
            return fail_rc;
        }
        if (!anchor_cache_loading) {
            anchor_cache_loading = true;
            loading_owned = true;
            loading_gen = anchor_cache_gen;
            load_gen_set = true;
            anchorCacheUnlock();
            break;
        }
        anchorCacheUnlock();
        if (nowUs() >= wait_deadline) {
            anchorCacheLock();
            loading_gen = anchor_cache_gen;
            load_gen_set = true;
            anchorCacheUnlock();
            break;
        }
        if (comptime builtin.os.tag != .windows) _ = sched_yield();
        }
    }
    const out_start = out.len;
    var count: usize = 0;
    var source = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(source.data);
    const rc = loadTrustAnchorsUncached(out, &count, &source);
    if (rc != abi.OK) {
        if (!env_override and (rc == abi.ERR_NOT_FOUND or rc == abi.ERR_IO)) {
            anchorCacheLock();
            if (!load_gen_set or anchor_cache_gen == loading_gen) {
                anchor_cache_fail_until_us = nowUs() + 5 * 1000000;
                anchor_cache_fail_rc = rc;
            }
            if (loading_owned) anchor_cache_loading = false;
            anchorCacheUnlock();
        } else {
            anchorCacheFinishLoad(loading_owned);
        }
        return rc;
    }
    if (out_count) |oc| oc.* = count;
    if (out_source) |src| {
        const text: []const u8 = if (source.data) |d| d[0..source.len] else "";
        if (!secBufAppend(src, text)) {
            anchorCacheFinishLoad(loading_owned);
            return abi.ERR_OOM;
        }
    }
    if (!env_override and out.data != null) {
        const appended_len = out.len - out_start;
        const source_text: []const u8 = if (source.data) |d| d[0..source.len] else "";
        const new_blob: ?*AnchorBlob = if (appended_len <= 16 * 1024 * 1024) anchorBlobNew((out.data.? + out_start)[0..appended_len], count, source_text) else null;
        anchorCacheLock();
        if (load_gen_set and anchor_cache_gen != loading_gen) {
            if (loading_owned) anchor_cache_loading = false;
            anchorCacheUnlock();
            anchorBlobRelease(new_blob);
            return abi.OK;
        }
        if (!loading_owned and anchor_cache_blob != null and nowUs() < anchor_cache_expires_us) {
            anchorCacheUnlock();
            anchorBlobRelease(new_blob);
            return abi.OK;
        }
        anchor_cache_fail_until_us = 0;
        anchor_cache_fail_rc = 0;
        const old_blob = anchor_cache_blob;
        anchor_cache_blob = new_blob;
        anchor_cache_expires_us = if (new_blob != null) nowUs() + 300 * 1000000 else 0;
        if (loading_owned) anchor_cache_loading = false;
        anchorCacheUnlock();
        anchorBlobRelease(old_blob);
    } else {
        anchorCacheFinishLoad(loading_owned);
    }
    return abi.OK;
}
fn hostnameValid(hostname: ?[*:0]const u8) bool {
    return hostnameValidMode(hostname, false);
}
fn hostnameValidMode(hostname: ?[*:0]const u8, strict: bool) bool {
    const host = hostname orelse return !strict;
    var text = abi.sliceZ(host);
    if (text.len == 0 or text.len > 253) return false;
    if (text[text.len - 1] == '.') text = text[0 .. text.len - 1];
    if (text.len == 0) return false;
    if (indexOf(text, ":") != null) {
        var h = text;
        if (h.len > 2 and h[0] == '[' and h[h.len - 1] == ']') h = h[1 .. h.len - 1];
        if (!isIpHost(h)) return false;
        return indexOf(h, ":") != null;
    }
    var label_start: usize = 0;
    var i: usize = 0;
    while (i <= text.len) : (i += 1) {
        if (i == text.len or text[i] == '.') {
            const label = text[label_start..i];
            if (label.len == 0 or label.len > 63) return false;
            if (label[0] == '-' or label[label.len - 1] == '-') return false;
            label_start = i + 1;
            continue;
        }
        const ch = text[i];
        if (!(isAlnum(ch) or ch == '-' or (ch == '_' and !strict))) return false;
    }
    if (strict) {
        var last_start: usize = 0;
        for (text, 0..) |ch, idx| {
            if (ch == '.') last_start = idx + 1;
        }
        const last = text[last_start..];
        var all_digit = last.len > 0;
        for (last) |ch| {
            if (ch < '0' or ch > '9') all_digit = false;
        }
        if (all_digit) return false;
        var ls: usize = 0;
        while (ls < text.len) {
            var le = ls;
            while (le < text.len and text[le] != '.') le += 1;
            const label = text[ls..le];
            if (label.len >= 4 and lowerAsciiByte(label[0]) == 'x' and lowerAsciiByte(label[1]) == 'n' and label[2] == '-' and label[3] == '-') {
                if (label.len < 6) return false;
            }
            if (le >= text.len) break;
            ls = le + 1;
        }
    }
    return true;
}
fn lowerAsciiByte(ch: u8) u8 {
    return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch;
}
fn leafErrorIsFinal(err_text: []const u8) bool {
    return indexOf(err_text, "expired") != null or indexOf(err_text, "not yet valid") != null or indexOf(err_text, "hostname mismatch") != null or indexOf(err_text, "server authentication") != null or indexOf(err_text, "digital signature") != null or indexOf(err_text, "invalid certificate") != null or indexOf(err_text, "name constraints") != null or indexOf(err_text, "critical extension") != null or indexOf(err_text, "duplicate extension") != null or indexOf(err_text, "extended key usage") != null;
}
fn verifyWithAnchorsPem(chain_pem: [*]const u8, chain_len: usize, anchors_text: []const u8, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) c_int {
    var chunk = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(chunk.data);
    var chunk_count: usize = 0;
    var pos: usize = 0;
    var last_rc: c_int = abi.ERR_INVALID;
    var best_err: [256]u8 = @splat(0);
    while (true) {
        var block: ?[]const u8 = null;
        if (indexOf(anchors_text[pos..], "-----BEGIN CERTIFICATE-----")) |rel| {
            const start = pos + rel;
            if (indexOf(anchors_text[start..], "-----END CERTIFICATE-----")) |end_rel| {
                const block_end = start + end_rel + 25;
                block = anchors_text[start..block_end];
                pos = block_end;
            }
        }
        if (block != null and chunk_count < 32) {
            if (!secBufAppend(&chunk, block.?)) return abi.ERR_OOM;
            if (!secBufAppend(&chunk, "\n")) return abi.ERR_OOM;
            chunk_count += 1;
            continue;
        }
        if (chunk_count > 0) {
            var attempt_err: [256]u8 = @splat(0);
            const chunk_data = chunk.data orelse return abi.ERR_OOM;
            last_rc = if_x509_verify_pem(chain_pem, chain_len, chunk_data, chunk.len, hostname, now_unix, &attempt_err, attempt_err.len);
            if (last_rc == abi.OK) return abi.OK;
            const attempt_text = abi.sliceZ(@ptrCast(&attempt_err));
            if (leafErrorIsFinal(attempt_text)) {
                abi.setErr(err, errcap, @ptrCast(&attempt_err));
                return last_rc;
            }
            if (best_err[0] == 0 and attempt_text.len > 0) _ = c.memcpy(&best_err, &attempt_err, attempt_err.len);
            chunk.len = 0;
            if (chunk.data) |d| d[0] = 0;
            chunk_count = 0;
        }
        if (block == null) break;
        if (!secBufAppend(&chunk, block.?)) return abi.ERR_OOM;
        if (!secBufAppend(&chunk, "\n")) return abi.ERR_OOM;
        chunk_count = 1;
    }
    if (best_err[0] != 0) {
        abi.setErr(err, errcap, @ptrCast(&best_err));
    } else {
        abi.setErr(err, errcap, "certificate chain not trusted by any system anchor");
    }
    return last_rc;
}
export fn if_trust_verify_system(chain_pem: ?[*]const u8, chain_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return trustVerifySystem(chain_pem, chain_len, hostname, now_unix, err, errcap, false);
}
fn trustVerifySystem(chain_pem: ?[*]const u8, chain_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize, strict: bool) c_int {
    const chain = chain_pem orelse return abi.ERR_INVALID;
    if (chain_len == 0 or chain_len > 1024 * 1024) return abi.ERR_INVALID;
    if (!hostnameValidMode(hostname, strict)) {
        abi.setErr(err, errcap, "invalid hostname");
        return abi.ERR_INVALID;
    }
    if (now_unix < 0) return abi.ERR_INVALID;
    {
        var chain_der = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer c.free(chain_der.data);
        var chain_count: usize = 0;
        if (!pemToDer(chain[0..chain_len], &chain_der, &chain_count)) {
            abi.setErr(err, errcap, "invalid certificate chain encoding");
            return abi.ERR_PARSE;
        }
        const der_text: []const u8 = if (chain_der.data) |d| d[0..chain_der.len] else "";
        const pre_rc = certChainPrecheck(der_text, err, errcap);
        if (pre_rc != abi.OK) return pre_rc;
    }
    var anchors = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(anchors.data);
    var count: usize = 0;
    const load_rc = if_trust_anchors_system(&anchors, &count, null);
    if (load_rc != abi.OK) {
        abi.setErr(err, errcap, "no system trust anchors available");
        return load_rc;
    }
    const text: []const u8 = if (anchors.data) |d| d[0..anchors.len] else "";
    return verifyWithAnchorsPem(chain, chain_len, text, hostname, now_unix, err, errcap);
}
fn base64DecodeAppend(out: *abi.Buf, text: []const u8) bool {
    var buffer: u32 = 0;
    var bits: u32 = 0;
    for (text) |ch| {
        if (ch == '\n' or ch == '\r' or ch == ' ' or ch == '\t' or ch == '=') continue;
        const value: u32 = if (ch >= 'A' and ch <= 'Z') ch - 'A' else if (ch >= 'a' and ch <= 'z') ch - 'a' + 26 else if (ch >= '0' and ch <= '9') ch - '0' + 52 else if (ch == '+') 62 else if (ch == '/') 63 else return false;
        buffer = (buffer << 6) | value;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            if (if_buf_append_char(out, @intCast((buffer >> @intCast(bits)) & 0xFF)) != abi.OK) return false;
        }
    }
    return true;
}
fn pemToDer(text: []const u8, out: *abi.Buf, out_count: *usize) bool {
    var pos: usize = 0;
    while (indexOf(text[pos..], "-----BEGIN CERTIFICATE-----")) |rel| {
        const start = pos + rel + 27;
        const end_rel = indexOf(text[start..], "-----END CERTIFICATE-----") orelse return false;
        if (!base64DecodeAppend(out, text[start .. start + end_rel])) return false;
        out_count.* += 1;
        pos = start + end_rel + 25;
    }
    return out_count.* > 0;
}
fn derCertLength(data: []const u8, offset: usize) ?usize {
    if (offset + 2 > data.len or data[offset] != 0x30) return null;
    var pos = offset + 1;
    var length: usize = data[pos];
    pos += 1;
    if (length & 0x80 != 0) {
        const length_bytes = length & 0x7F;
        if (length_bytes == 0 or length_bytes > 4 or pos + length_bytes > data.len) return null;
        length = 0;
        var i: usize = 0;
        while (i < length_bytes) : (i += 1) length = (length << 8) | data[pos + i];
        pos += length_bytes;
    }
    const total = (pos - offset) + length;
    if (offset + total > data.len) return null;
    return total;
}
export fn if_trust_verify_system_der(chain_der: ?[*]const u8, chain_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return trustVerifySystemDer(chain_der, chain_len, hostname, now_unix, err, errcap, false);
}
fn trustVerifySystemDer(chain_der: ?[*]const u8, chain_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize, strict: bool) c_int {
    const chain = chain_der orelse return abi.ERR_INVALID;
    if (chain_len == 0 or chain_len > 1024 * 1024) return abi.ERR_INVALID;
    if (!hostnameValidMode(hostname, strict)) {
        abi.setErr(err, errcap, "invalid hostname");
        return abi.ERR_INVALID;
    }
    if (now_unix < 0) return abi.ERR_INVALID;
    const pre_rc = certChainPrecheck(chain[0..chain_len], err, errcap);
    if (pre_rc != abi.OK) return pre_rc;
    var anchors_pem = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(anchors_pem.data);
    var anchor_count: usize = 0;
    const load_rc = if_trust_anchors_system(&anchors_pem, &anchor_count, null);
    if (load_rc != abi.OK) {
        abi.setErr(err, errcap, "no system trust anchors available");
        return load_rc;
    }
    var anchors_der = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(anchors_der.data);
    var der_count: usize = 0;
    const pem_text: []const u8 = if (anchors_pem.data) |d| d[0..anchors_pem.len] else "";
    if (!pemToDer(pem_text, &anchors_der, &der_count)) {
        abi.setErr(err, errcap, "invalid system trust anchors");
        return abi.ERR_PARSE;
    }
    const der_data = anchors_der.data orelse return abi.ERR_OOM;
    const der_text = der_data[0..anchors_der.len];
    var offset: usize = 0;
    var last_rc: c_int = abi.ERR_INVALID;
    var best_err: [256]u8 = @splat(0);
    while (offset < der_text.len) {
        const chunk_start = offset;
        var in_chunk: usize = 0;
        while (offset < der_text.len and in_chunk < 32) {
            const cert_len = derCertLength(der_text, offset) orelse break;
            offset += cert_len;
            in_chunk += 1;
        }
        if (in_chunk == 0) break;
        var attempt_err: [256]u8 = @splat(0);
        last_rc = if_x509_verify(chain, chain_len, der_data + chunk_start, offset - chunk_start, hostname, now_unix, &attempt_err, attempt_err.len);
        if (last_rc == abi.OK) return abi.OK;
        const attempt_text = abi.sliceZ(@ptrCast(&attempt_err));
        if (leafErrorIsFinal(attempt_text)) {
            abi.setErr(err, errcap, @ptrCast(&attempt_err));
            return last_rc;
        }
        if (best_err[0] == 0 and attempt_text.len > 0) _ = c.memcpy(&best_err, &attempt_err, attempt_err.len);
    }
    if (best_err[0] != 0) {
        abi.setErr(err, errcap, @ptrCast(&best_err));
    } else {
        abi.setErr(err, errcap, "certificate chain not trusted by any system anchor");
    }
    return last_rc;
}
const DerNode = struct {
    tag: u8,
    header_len: usize,
    content_start: usize,
    content_len: usize,
    total_len: usize,
};
fn derParse(data: []const u8, offset: usize) ?DerNode {
    if (offset + 2 > data.len) return null;
    const tag = data[offset];
    if (tag & 0x1F == 0x1F) return null;
    var pos = offset + 1;
    const first_len = data[pos];
    pos += 1;
    var length: usize = 0;
    if (first_len & 0x80 == 0) {
        length = first_len;
    } else {
        const length_bytes = first_len & 0x7F;
        if (length_bytes == 0 or length_bytes > 4) return null;
        if (pos + length_bytes > data.len) return null;
        if (data[pos] == 0) return null;
        var i: usize = 0;
        while (i < length_bytes) : (i += 1) length = (length << 8) | data[pos + i];
        if (length < 128) return null;
        pos += length_bytes;
    }
    if (pos + length > data.len) return null;
    return .{ .tag = tag, .header_len = pos - offset, .content_start = pos, .content_len = length, .total_len = (pos - offset) + length };
}
fn oidEncode(dotted: []const u8, buf: []u8) ?[]const u8 {
    var arcs: [16]u32 = undefined;
    var arc_count: usize = 0;
    var pos: usize = 0;
    while (pos < dotted.len) {
        var value: u32 = 0;
        var digits: usize = 0;
        while (pos < dotted.len and dotted[pos] >= '0' and dotted[pos] <= '9') {
            value = value * 10 + (dotted[pos] - '0');
            pos += 1;
            digits += 1;
        }
        if (digits == 0 or arc_count >= arcs.len) return null;
        arcs[arc_count] = value;
        arc_count += 1;
        if (pos < dotted.len) {
            if (dotted[pos] != '.') return null;
            pos += 1;
        }
    }
    if (arc_count < 2 or arcs[0] > 2 or (arcs[0] < 2 and arcs[1] > 39)) return null;
    var out_len: usize = 0;
    if (out_len >= buf.len) return null;
    buf[out_len] = @intCast(arcs[0] * 40 + arcs[1]);
    out_len += 1;
    var i: usize = 2;
    while (i < arc_count) : (i += 1) {
        var value = arcs[i];
        var tmp: [8]u8 = undefined;
        var tmp_len: usize = 0;
        if (value == 0) {
            tmp[0] = 0;
            tmp_len = 1;
        } else {
            while (value > 0) {
                tmp[tmp_len] = @intCast(value & 0x7F);
                tmp_len += 1;
                value >>= 7;
            }
        }
        var j = tmp_len;
        while (j > 0) {
            j -= 1;
            if (out_len >= buf.len) return null;
            buf[out_len] = tmp[j] | (if (j > 0) @as(u8, 0x80) else 0);
            out_len += 1;
        }
    }
    return buf[0..out_len];
}
fn oidEq(content: []const u8, dotted: []const u8) bool {
    var buf: [64]u8 = undefined;
    const encoded = oidEncode(dotted, &buf) orelse return false;
    return eqSlice(content, encoded);
}
const ExtInfo = struct {
    oid: []const u8,
    critical: bool,
    value: []const u8,
};
const CertInfo = struct {
    der: []const u8,
    subject: []const u8,
    spki: []const u8,
    version: u32,
    exts: [64]ExtInfo,
    ext_count: usize,
};
fn certFindExt(cert: *const CertInfo, dotted: []const u8) ?*const ExtInfo {
    var i: usize = 0;
    while (i < cert.ext_count) : (i += 1) {
        if (oidEq(cert.exts[i].oid, dotted)) return &cert.exts[i];
    }
    return null;
}
fn parseCertificate(der: []const u8, cert: *CertInfo) bool {
    const outer = derParse(der, 0) orelse return false;
    if (outer.tag != 0x30 or outer.total_len != der.len) return false;
    const tbs = derParse(der, outer.content_start) orelse return false;
    if (tbs.tag != 0x30) return false;
    const tbs_end = tbs.content_start + tbs.content_len;
    var pos = tbs.content_start;
    cert.der = der;
    cert.version = 1;
    cert.ext_count = 0;
    cert.subject = "";
    cert.spki = "";
    var field_index: usize = 0;
    while (pos < tbs_end) {
        const node = derParse(der, pos) orelse return false;
        if (pos + node.total_len > tbs_end) return false;
        const content = der[node.content_start .. node.content_start + node.content_len];
        if (field_index == 0 and node.tag == 0xA0) {
            const version_node = derParse(content, 0) orelse return false;
            if (version_node.tag != 0x02 or version_node.content_len != 1) return false;
            cert.version = @as(u32, content[version_node.content_start]) + 1;
            pos += node.total_len;
            continue;
        }
        switch (field_index) {
            0 => if (node.tag != 0x02) return false,
            1 => if (node.tag != 0x30) return false,
            2 => if (node.tag != 0x30) return false,
            3 => if (node.tag != 0x30) return false,
            4 => {
                if (node.tag != 0x30) return false;
                cert.subject = der[pos .. pos + node.total_len];
            },
            5 => {
                if (node.tag != 0x30) return false;
                cert.spki = der[pos .. pos + node.total_len];
            },
            else => {
                if (node.tag == 0xA3) {
                    const ext_seq = derParse(content, 0) orelse return false;
                    if (ext_seq.tag != 0x30 or ext_seq.total_len != content.len) return false;
                    var epos = ext_seq.content_start;
                    const eend = ext_seq.content_start + ext_seq.content_len;
                    while (epos < eend) {
                        const ext_node = derParse(content, epos) orelse return false;
                        if (ext_node.tag != 0x30 or epos + ext_node.total_len > eend) return false;
                        var fpos = ext_node.content_start;
                        const fend = ext_node.content_start + ext_node.content_len;
                        const oid_node = derParse(content, fpos) orelse return false;
                        if (oid_node.tag != 0x06) return false;
                        const oid_content = content[oid_node.content_start .. oid_node.content_start + oid_node.content_len];
                        fpos += oid_node.total_len;
                        var critical = false;
                        var value_node = derParse(content, fpos) orelse return false;
                        if (value_node.tag == 0x01) {
                            if (value_node.content_len != 1) return false;
                            critical = content[value_node.content_start] != 0;
                            fpos += value_node.total_len;
                            value_node = derParse(content, fpos) orelse return false;
                        }
                        if (value_node.tag != 0x04) return false;
                        fpos += value_node.total_len;
                        if (fpos != fend) return false;
                        if (cert.ext_count >= cert.exts.len) return false;
                        cert.exts[cert.ext_count] = .{
                            .oid = oid_content,
                            .critical = critical,
                            .value = content[value_node.content_start .. value_node.content_start + value_node.content_len],
                        };
                        cert.ext_count += 1;
                        epos += ext_node.total_len;
                    }
                } else if (node.tag != 0x81 and node.tag != 0x82) {
                    return false;
                }
            },
        }
        field_index += 1;
        pos += node.total_len;
    }
    return field_index >= 6 and cert.subject.len > 0 and cert.spki.len > 0;
}
fn extKnownOid(oid: []const u8) bool {
    const known = [_][]const u8{
        "2.5.29.14", "2.5.29.15", "2.5.29.16", "2.5.29.17", "2.5.29.18", "2.5.29.19",
        "2.5.29.20", "2.5.29.21", "2.5.29.28", "2.5.29.29", "2.5.29.30", "2.5.29.31",
        "2.5.29.32", "2.5.29.33", "2.5.29.35", "2.5.29.36", "2.5.29.37", "2.5.29.46",
        "2.5.29.54", "1.3.6.1.5.5.7.1.1", "1.3.6.1.5.5.7.1.11", "1.3.6.1.5.5.7.1.24",
        "1.3.6.1.5.5.7.1.5", "2.16.840.1.113730.1.1", "1.3.6.1.4.1.11129.2.4.2",
        "1.3.6.1.4.1.11129.2.4.3", "2.5.29.9", "2.5.29.24", "1.3.6.1.5.5.7.1.3",
    };
    for (known) |item| {
        if (oidEq(oid, item)) return true;
    }
    return false;
}
const GeneralName = struct {
    tag: u8,
    value: []const u8,
    raw: []const u8,
};
fn collectGeneralNames(seq_content: []const u8, names: []GeneralName) ?usize {
    var count: usize = 0;
    var pos: usize = 0;
    while (pos < seq_content.len) {
        const node = derParse(seq_content, pos) orelse return null;
        if (count >= names.len) return null;
        names[count] = .{
            .tag = node.tag,
            .value = seq_content[node.content_start .. node.content_start + node.content_len],
            .raw = seq_content[pos .. pos + node.total_len],
        };
        count += 1;
        pos += node.total_len;
    }
    return count;
}
fn dnsNameMatchesConstraint(name: []const u8, constraint: []const u8) bool {
    if (constraint.len == 0) return true;
    const con = constraint;
    if (con[0] == '.') {
        if (name.len <= con.len) return false;
        return ciEqSlice(name[name.len - con.len ..], con);
    }
    if (ciEqSlice(name, con)) return true;
    if (name.len > con.len + 1 and name[name.len - con.len - 1] == '.') {
        return ciEqSlice(name[name.len - con.len ..], con);
    }
    return false;
}
fn emailMatchesConstraint(name: []const u8, constraint: []const u8) bool {
    if (indexOf(constraint, "@") != null) return ciEqSlice(name, constraint);
    const at = indexOf(name, "@") orelse return false;
    const host = name[at + 1 ..];
    if (constraint.len > 0 and constraint[0] == '.') return dnsNameMatchesConstraint(host, constraint);
    return ciEqSlice(host, constraint);
}
fn uriHostOf(uri: []const u8) []const u8 {
    return urlHostOf(uri);
}
fn uriMatchesConstraint(name: []const u8, constraint: []const u8) bool {
    const host = uriHostOf(name);
    if (host.len == 0) return false;
    if (constraint.len > 0 and constraint[0] == '.') return dnsNameMatchesConstraint(host, constraint);
    return ciEqSlice(host, constraint);
}
fn ipMatchesConstraint(name: []const u8, constraint: []const u8) bool {
    if (constraint.len == name.len) return eqSlice(name, constraint);
    if (constraint.len != name.len * 2) return false;
    const addr = constraint[0..name.len];
    const mask = constraint[name.len..];
    var i: usize = 0;
    while (i < name.len) : (i += 1) {
        if ((name[i] & mask[i]) != (addr[i] & mask[i])) return false;
    }
    return true;
}
fn generalNameMatches(name: GeneralName, constraint: GeneralName) bool {
    if (name.tag != constraint.tag) return false;
    return switch (name.tag) {
        0x82 => dnsNameMatchesConstraint(name.value, constraint.value),
        0x81 => emailMatchesConstraint(name.value, constraint.value),
        0x86 => uriMatchesConstraint(name.value, constraint.value),
        0x87 => ipMatchesConstraint(name.value, constraint.value),
        0xA4 => blk: {
            const subject = name.value;
            var subtree = constraint.value;
            if (subtree.len > 0 and subtree[0] == 0x30) {
                if (derParse(subtree, 0)) |name_node| {
                    subtree = subtree[name_node.content_start .. name_node.content_start + name_node.content_len];
                }
            }
            if (subtree.len == 0) break :blk true;
            if (subject.len < subtree.len) break :blk false;
            break :blk eqSlice(subject[subject.len - subtree.len ..], subtree);
        },
        else => eqSlice(name.raw, constraint.raw),
    };
}
fn nameConstraintsAllow(ca: *const CertInfo, leaf: *const CertInfo) bool {
    const ext = certFindExt(ca, "2.5.29.30") orelse return true;
    const seq = derParse(ext.value, 0) orelse return false;
    if (seq.tag != 0x30 or seq.total_len != ext.value.len) return false;
    var permitted: [64]GeneralName = undefined;
    var permitted_count: usize = 0;
    var excluded: [64]GeneralName = undefined;
    var excluded_count: usize = 0;
    var pos = seq.content_start;
    const end = seq.content_start + seq.content_len;
    while (pos < end) {
        const node = derParse(ext.value, pos) orelse return false;
        if (node.tag != 0xA0 and node.tag != 0xA1) return false;
        const subtrees = ext.value[node.content_start .. node.content_start + node.content_len];
        var spos: usize = 0;
        while (spos < subtrees.len) {
            const subtree = derParse(subtrees, spos) orelse return false;
            if (subtree.tag != 0x30) return false;
            const base = derParse(subtrees, subtree.content_start) orelse return false;
            const gn = GeneralName{
                .tag = base.tag,
                .value = subtrees[base.content_start .. base.content_start + base.content_len],
                .raw = subtrees[subtree.content_start .. subtree.content_start + base.total_len],
            };
            if (node.tag == 0xA0) {
                if (permitted_count >= permitted.len) return false;
                permitted[permitted_count] = gn;
                permitted_count += 1;
            } else {
                if (excluded_count >= excluded.len) return false;
                excluded[excluded_count] = gn;
                excluded_count += 1;
            }
            spos += subtree.total_len;
        }
        pos += node.total_len;
    }
    var names: [128]GeneralName = undefined;
    var name_count: usize = 0;
    if (certFindExt(leaf, "2.5.29.17")) |san| {
        const san_seq = derParse(san.value, 0) orelse return false;
        if (san_seq.tag != 0x30) return false;
        name_count = collectGeneralNames(san.value[san_seq.content_start .. san_seq.content_start + san_seq.content_len], &names) orelse return false;
    }
    if (name_count < names.len) {
        const subject_node = derParse(leaf.subject, 0) orelse return false;
        names[name_count] = .{
            .tag = 0xA4,
            .value = leaf.subject[subject_node.content_start .. subject_node.content_start + subject_node.content_len],
            .raw = leaf.subject,
        };
        name_count += 1;
    }
    var i: usize = 0;
    while (i < name_count) : (i += 1) {
        var j: usize = 0;
        while (j < excluded_count) : (j += 1) {
            if (generalNameMatches(names[i], excluded[j])) return false;
        }
        var has_permitted_type = false;
        var permitted_ok = false;
        j = 0;
        while (j < permitted_count) : (j += 1) {
            if (permitted[j].tag != names[i].tag) continue;
            has_permitted_type = true;
            if (generalNameMatches(names[i], permitted[j])) permitted_ok = true;
        }
        if (has_permitted_type and !permitted_ok) return false;
    }
    return true;
}
fn certChainPrecheck(chain_der: []const u8, err: ?[*]u8, errcap: usize) c_int {
    var certs: [16]CertInfo = undefined;
    var count: usize = 0;
    var offset: usize = 0;
    while (offset < chain_der.len) {
        if (count >= certs.len) {
            abi.setErr(err, errcap, "certificate chain too long");
            return abi.ERR_INVALID;
        }
        const node = derParse(chain_der, offset) orelse {
            abi.setErr(err, errcap, "invalid certificate encoding");
            return abi.ERR_PARSE;
        };
        if (!parseCertificate(chain_der[offset .. offset + node.total_len], &certs[count])) {
            abi.setErr(err, errcap, "invalid certificate");
            return abi.ERR_PARSE;
        }
        count += 1;
        offset += node.total_len;
    }
    if (count == 0) {
        abi.setErr(err, errcap, "empty certificate chain");
        return abi.ERR_INVALID;
    }
    var i: usize = 0;
    while (i < count) : (i += 1) {
        const cert = &certs[i];
        var a: usize = 0;
        while (a < cert.ext_count) : (a += 1) {
            var b = a + 1;
            while (b < cert.ext_count) : (b += 1) {
                if (eqSlice(cert.exts[a].oid, cert.exts[b].oid)) {
                    abi.setErr(err, errcap, "duplicate extension in certificate");
                    return abi.ERR_INVALID;
                }
            }
            if (cert.exts[a].critical and !extKnownOid(cert.exts[a].oid)) {
                abi.setErr(err, errcap, "unknown critical extension in certificate");
                return abi.ERR_INVALID;
            }
        }
        if (certFindExt(cert, "2.5.29.37")) |eku| {
            const seq = derParse(eku.value, 0) orelse {
                abi.setErr(err, errcap, "invalid extended key usage extension");
                return abi.ERR_PARSE;
            };
            if (seq.tag != 0x30) {
                abi.setErr(err, errcap, "invalid extended key usage extension");
                return abi.ERR_PARSE;
            }
            var eku_ok = false;
            var epos = seq.content_start;
            const eend = seq.content_start + seq.content_len;
            while (epos < eend) {
                const oid_node = derParse(eku.value, epos) orelse break;
                if (oid_node.tag != 0x06) break;
                const oid_content = eku.value[oid_node.content_start .. oid_node.content_start + oid_node.content_len];
                if (oidEq(oid_content, "1.3.6.1.5.5.7.3.1") or oidEq(oid_content, "2.5.29.37.0")) eku_ok = true;
                epos += oid_node.total_len;
            }
            if (!eku_ok) {
                abi.setErr(err, errcap, "certificate not valid for server authentication (extended key usage)");
                return abi.ERR_INVALID;
            }
        }
        if (i > 0) {
            if (certFindExt(cert, "2.5.29.19")) |bc| {
                const seq = derParse(bc.value, 0) orelse {
                    abi.setErr(err, errcap, "invalid basic constraints extension");
                    return abi.ERR_PARSE;
                };
                var is_ca = false;
                if (seq.content_len > 0) {
                    const first = derParse(bc.value, seq.content_start) orelse {
                        abi.setErr(err, errcap, "invalid basic constraints extension");
                        return abi.ERR_PARSE;
                    };
                    if (first.tag == 0x01 and first.content_len == 1 and bc.value[first.content_start] != 0) is_ca = true;
                }
                if (!is_ca) {
                    abi.setErr(err, errcap, "intermediate certificate is not a CA");
                    return abi.ERR_INVALID;
                }
            } else if (cert.version >= 3) {
                abi.setErr(err, errcap, "intermediate certificate missing basic constraints");
                return abi.ERR_INVALID;
            }
            if (certFindExt(cert, "2.5.29.15")) |ku| {
                const ku_node = derParse(ku.value, 0);
                const ku_bits: u8 = if (ku_node != null and ku_node.?.tag == 0x03 and ku_node.?.content_len >= 2) ku.value[ku_node.?.content_start + 1] else 0;
                if ((ku_bits & 0x04) == 0) {
                    abi.setErr(err, errcap, "intermediate certificate missing keyCertSign key usage");
                    return abi.ERR_INVALID;
                }
            }
        } else {
            if (certFindExt(cert, "2.5.29.15")) |ku| {
                const ku_node = derParse(ku.value, 0);
                const ku_bits: u8 = if (ku_node != null and ku_node.?.tag == 0x03 and ku_node.?.content_len >= 2) ku.value[ku_node.?.content_start + 1] else 0;
                if ((ku_bits & 0x80) == 0) {
                    abi.setErr(err, errcap, "leaf certificate missing digital signature key usage");
                    return abi.ERR_INVALID;
                }
            }
        }
    }
    i = 1;
    while (i < count) : (i += 1) {
        var j: usize = 0;
        while (j < i) : (j += 1) {
            if (!nameConstraintsAllow(&certs[i], &certs[j])) {
                abi.setErr(err, errcap, "certificate violates name constraints");
                return abi.ERR_INVALID;
            }
        }
    }
    return abi.OK;
}

fn pinTextMatches(pin_text: []const u8, pins: [*:0]const u8) bool {
    const pins_text = abi.sliceZ(pins);
    var pos: usize = 0;
    while (pos < pins_text.len) {
        while (pos < pins_text.len and (pins_text[pos] == ',' or pins_text[pos] == ';' or pins_text[pos] == ' ' or pins_text[pos] == '\t' or pins_text[pos] == '\n' or pins_text[pos] == '\r')) pos += 1;
        const start = pos;
        while (pos < pins_text.len and pins_text[pos] != ',' and pins_text[pos] != ';' and pins_text[pos] != ' ' and pins_text[pos] != '\t' and pins_text[pos] != '\n' and pins_text[pos] != '\r') pos += 1;
        if (pos <= start) continue;
        var candidate = pins_text[start..pos];
        if (candidate.len > 7 and ciEqSlice(candidate[0..7], "sha256/")) candidate = candidate[7..];
        if (candidate.len > 8 and ciEqSlice(candidate[0..8], "sha256:")) candidate = candidate[8..];
        if (candidate.len == pin_text.len and if_ct_equal(candidate.ptr, pin_text.ptr, pin_text.len)) return true;
    }
    return false;
}
export fn if_trust_cert_pin_sha256(chain_pem: ?[*]const u8, chain_len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    const chain = chain_pem orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (chain_len == 0 or chain_len > 1024 * 1024) return abi.ERR_INVALID;
    var der = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(der.data);
    var count: usize = 0;
    if (!pemToDer(chain[0..chain_len], &der, &count)) return abi.ERR_PARSE;
    const der_data = der.data orelse return abi.ERR_OOM;
    const leaf_len = derCertLength(der_data[0..der.len], 0) orelse return abi.ERR_PARSE;
    var digest: [32]u8 = undefined;
    if (if_sha256(der_data, leaf_len, &digest) != abi.OK) return abi.ERR_INVALID;
    if (!base64EncodeAppend(o, &digest)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_trust_cert_pin_check(chain_pem: ?[*]const u8, chain_len: usize, pins: ?[*:0]const u8) callconv(.c) bool {
    const pins_ptr = pins orelse return false;
    var pin = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(pin.data);
    if (if_trust_cert_pin_sha256(chain_pem, chain_len, &pin) != abi.OK) return false;
    const pin_text: []const u8 = if (pin.data) |d| d[0..pin.len] else "";
    return pinTextMatches(pin_text, pins_ptr);
}
export fn if_trust_spki_pin_sha256(chain_pem: ?[*]const u8, chain_len: usize, out: ?*abi.Buf) callconv(.c) c_int {
    const chain = chain_pem orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (chain_len == 0 or chain_len > 1024 * 1024) return abi.ERR_INVALID;
    var der = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(der.data);
    var count: usize = 0;
    if (!pemToDer(chain[0..chain_len], &der, &count)) return abi.ERR_PARSE;
    const der_data = der.data orelse return abi.ERR_OOM;
    const leaf_len = derCertLength(der_data[0..der.len], 0) orelse return abi.ERR_PARSE;
    var cert: CertInfo = undefined;
    if (!parseCertificate(der_data[0..leaf_len], &cert)) return abi.ERR_PARSE;
    var digest: [32]u8 = undefined;
    if (if_sha256(cert.spki.ptr, cert.spki.len, &digest) != abi.OK) return abi.ERR_INVALID;
    if (!base64EncodeAppend(o, &digest)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_trust_spki_pin_check(chain_pem: ?[*]const u8, chain_len: usize, pins: ?[*:0]const u8) callconv(.c) bool {
    const pins_ptr = pins orelse return false;
    var pin = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(pin.data);
    if (if_trust_spki_pin_sha256(chain_pem, chain_len, &pin) != abi.OK) return false;
    const pin_text: []const u8 = if (pin.data) |d| d[0..pin.len] else "";
    return pinTextMatches(pin_text, pins_ptr);
}
