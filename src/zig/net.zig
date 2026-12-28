const abi = @import("abi.zig");
const http2 = @import("http2.zig");
const compress = @import("compress.zig");

comptime {
    _ = compress;
}
const builtin = @import("builtin");
const c = abi.c;

const os_tag = builtin.os.tag;
const os_is_apple = os_tag == .macos or os_tag == .ios or os_tag == .tvos or os_tag == .watchos or os_tag == .visionos;
const os_is_bsd = os_tag == .freebsd or os_tag == .netbsd or os_tag == .openbsd or os_tag == .dragonfly;
const os_is_linux = os_tag == .linux;
const os_sock_known = os_tag == .windows or os_is_apple or os_is_bsd or os_is_linux or os_tag == .illumos;
const sock_nonblock: c_int = if (os_is_apple or os_is_bsd) 0x0004 else if (os_tag == .illumos) 0x0080 else 0o4000;
const sock_einprogress: c_int = if (os_tag == .windows) 10035 else if (os_is_apple or os_is_bsd) 36 else if (os_tag == .illumos) 150 else 115;
const sol_socket_c: c_int = if (os_is_linux) 1 else 0xffff;
const so_error_c: c_int = if (os_is_linux) 4 else 0x1007;
const so_rcvtimeo_c: c_int = if (os_is_linux) 20 else 0x1006;
const so_sndtimeo_c: c_int = if (os_is_linux) 21 else 0x1005;
const af_inet6_c: c_int = switch (os_tag) {
    .windows => 23,
    .macos, .ios, .tvos, .watchos, .visionos => 30,
    .freebsd, .dragonfly => 28,
    .netbsd, .openbsd => 24,
    .illumos => 26,
    else => 10,
};
comptime {
    if (os_is_linux and (sock_nonblock != 2048 or sock_einprogress != 115 or sol_socket_c != 1 or af_inet6_c != 10)) @compileError("socket constants");
    if (os_is_apple and (sock_nonblock != 4 or sock_einprogress != 36 or af_inet6_c != 30)) @compileError("socket constants");
    if (os_tag == .windows and sock_einprogress != 10035) @compileError("socket constants");
}

extern fn if_mobile_user_agent() [*:0]const u8;
extern fn if_arena_new(block_size: usize) ?*abi.Arena;
extern fn if_arena_destroy(a: ?*abi.Arena) void;
extern fn if_arena_alloc(a: ?*abi.Arena, size: usize, alignment: usize) ?*anyopaque;
extern fn if_arena_strndup(a: ?*abi.Arena, s: [*]const u8, n: usize) ?[*:0]u8;
extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;
extern fn if_buf_cstr(b: *abi.Buf) ?[*:0]const u8;
extern fn if_url_parse(arena: ?*abi.Arena, input: ?[*:0]const u8, out: *abi.Url) c_int;
extern fn if_url_resolve(arena: ?*abi.Arena, base: ?[*:0]const u8, rel: ?[*:0]const u8, out: *?[*:0]u8) c_int;

const ERR_TLS: c_int = -10;
const ERR_CERT: c_int = -11;
const TLS_FLAG_DISABLE_GREASE_ECH: u32 = 32;
const TLS_FLAG_DISABLE_CERT_COMPRESSION: u32 = 256;
const TLS_FLAG_DISABLE_MLKEM_SHARE: u32 = 1024;
const ERR_ECH_RETRY: c_int = -13;
const TlsConn = opaque {};
const TlsOptions = extern struct {
    hostname: ?[*:0]const u8,
    alpn: ?[*:0]const u8,
    ca_der: ?[*]const u8,
    ca_der_len: usize,
    ca_pem: ?[*]const u8,
    ca_pem_len: usize,
    now_unix: i64,
    timeout_ms: c_int,
    flags: u32,
};
extern fn if_tls_connect(host: ?[*:0]const u8, port: c_int, opts: ?*const TlsOptions, out: ?*?*TlsConn, err: ?[*]u8, errcap: usize) c_int;
extern fn if_tls_connect_fd(fd: c_int, opts: ?*const TlsOptions, out: ?*?*TlsConn, err: ?[*]u8, errcap: usize) c_int;
extern fn if_tls_read(conn: ?*TlsConn, buf: ?[*]u8, cap: usize) isize;
extern fn if_tls_write(conn: ?*TlsConn, buf: ?[*]const u8, len: usize) isize;
extern fn if_tls_close(conn: ?*TlsConn) void;
extern fn if_tls_alpn(conn: ?*const TlsConn) ?[*:0]const u8;
extern fn if_tls_fd(conn: ?*const TlsConn) c_int;
extern fn if_tls_set_recv_timeout(conn: ?*TlsConn, timeout_ms: c_int) void;
extern fn if_tls_set_ech_config(hostname: ?[*:0]const u8, config_list: ?[*]const u8, config_list_len: usize) c_int;
extern fn if_gzip_decompress(data: ?[*]const u8, len: usize, out_data: ?*?*u8, out_len: ?*usize) c_int;
extern fn if_zlib_decompress(data: ?[*]const u8, len: usize, out_data: ?*?*u8, out_len: ?*usize) c_int;
extern fn if_deflate_decompress(data: ?[*]const u8, len: usize, out_data: ?*?*u8, out_len: ?*usize) c_int;
extern fn if_sha256(data: ?[*]const u8, len: usize, out: ?[*]u8) c_int;
extern fn if_is_public_suffix(host: ?[*:0]const u8, include_private: bool) bool;
extern fn if_psl_same_registrable_domain(a: ?[*:0]const u8, b: ?[*:0]const u8, include_private: bool) bool;
extern fn if_registrable_domain_ex(host: ?[*:0]const u8, include_private: bool, out: ?*abi.Buf) c_int;
extern fn if_tor_last_content_type() [*:0]const u8;
extern fn if_tor_fetch(url: ?[*:0]const u8, out_status: ?*c_int, out_body: ?*abi.Buf, err: ?[*]u8, errcap: usize) c_int;
extern fn if_ftp_fetch(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf, err: ?[*]u8, errcap: usize) c_int;
extern fn if_data_url_parse(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf) c_int;
extern fn if_blob_resolve(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf) c_int;
extern fn if_file_url_read(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf) c_int;
extern fn if_about_page(url: ?[*:0]const u8, out_html: ?*abi.Buf) c_int;
extern fn if_view_source_wrap(source_url: ?[*:0]const u8, source: ?[*]const u8, len: usize, out_html: ?*abi.Buf) c_int;
extern fn if_h3_request_udp(connect_host: ?[*:0]const u8, connect_port: u16, origin_host: ?[*:0]const u8, origin_port: u16, method: ?[*:0]const u8, path: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, opts: ?*const TlsOptions, timeout_ms: c_int, out_status: ?*c_int, out_body: ?*?[*]u8, out_body_len: ?*usize, out_headers: ?*?[*]http2.Net2OwnedHeader, out_header_count: ?*usize) c_int;
const H3StreamHeadersFn = *const fn (?*anyopaque, u64, ?[*]const http2.Net2OwnedHeader, usize) callconv(.c) c_int;
const H3StreamDataFn = *const fn (?*anyopaque, u64, [*]const u8, usize) callconv(.c) c_int;
extern fn if_h3_request_udp_stream(connect_host: ?[*:0]const u8, connect_port: u16, origin_host: ?[*:0]const u8, origin_port: u16, method: ?[*:0]const u8, path: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, opts: ?*const TlsOptions, timeout_ms: c_int, on_headers: ?H3StreamHeadersFn, on_data: ?H3StreamDataFn, ctx: ?*anyopaque, out_status: ?*c_int) c_int;
const CompressionDictionary = struct {
    hash: [32]u8 = @splat(0),
    data: ?[*]u8 = null,
    len: usize = 0,
    active: bool = false,
    origin: ?[*:0]u8 = null,
    match_pattern: ?[*:0]u8 = null,
    match_dest: ?[*:0]u8 = null,
    dict_id: ?[*:0]u8 = null,
    expires_at: i64 = 0,
    allow_stale: bool = false,
    last_used: u64 = 0,
    refs: i32 = 1,
};

var net_state_lock: u32 = 0;
var net_state_owner: usize = 0;
threadlocal var net_state_depth: usize = 0;
fn netThreadId() usize {
    if (builtin.os.tag == .windows) {
        const get_id = @extern(*const fn () callconv(.winapi) u32, .{ .name = "GetCurrentThreadId" });
        return get_id();
    }
    const pthread_self = @extern(*const fn () callconv(.c) usize, .{ .name = "pthread_self" });
    return pthread_self();
}
threadlocal var spin_yield_count: u32 = 0;
fn spinYield() void {
    spin_yield_count += 1;
    if (spin_yield_count >= 256) {
        spin_yield_count = 0;
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 50000 };
        _ = nanosleep(&ts, null);
        return;
    }
    if (comptime builtin.os.tag == .windows) {
        _ = SwitchToThread();
    } else {
        _ = sched_yield();
    }
}
fn netStateLock() void {
    const me = netThreadId();
    if (@atomicLoad(usize, &net_state_owner, .acquire) == me) {
        net_state_depth += 1;
        return;
    }
    net_state_depth = 0;
    while (@atomicRmw(u32, &net_state_lock, .Xchg, 1, .acquire) != 0) { spinYield(); }
    @atomicStore(usize, &net_state_owner, me, .release);
    net_state_depth = 1;
}
fn netStateUnlock() void {
    if (net_state_depth == 0) return;
    net_state_depth -= 1;
    if (net_state_depth == 0) {
        @atomicStore(usize, &net_state_owner, 0, .release);
        @atomicStore(u32, &net_state_lock, 0, .release);
    }
}
var compression_dictionaries: [16]?*CompressionDictionary = @splat(null);
var compression_dictionary_clock: u64 = 0;
threadlocal var request_destination_buf: [64]u8 = blk: { var b: [64]u8 = @splat(0); b[0] = 'd'; b[1] = 'o'; b[2] = 'c'; b[3] = 'u'; b[4] = 'm'; b[5] = 'e'; b[6] = 'n'; b[7] = 't'; break :blk b; };
threadlocal var request_destination_len: usize = 8;
export fn if_http_set_request_destination(destination: ?[*:0]const u8) callconv(.c) c_int {
    const value = destination orelse {
        request_destination_len = 0;
        request_destination_buf[0] = 0;
        return abi.OK;
    };
    const text = abi.sliceZ(value);
    if (text.len >= request_destination_buf.len) return abi.ERR_INVALID;
    for (text) |ch| {
        if (!((ch >= 'a' and ch <= 'z') or ch == '-')) return abi.ERR_INVALID;
    }
    _ = c.memcpy(&request_destination_buf, text.ptr, text.len);
    request_destination_buf[text.len] = 0;
    request_destination_len = text.len;
    return abi.OK;
}
fn releaseCompressionDictionary(entry: *CompressionDictionary) void {
    if (@atomicRmw(i32, &entry.refs, .Sub, 1, .acq_rel) != 1) return;
    c.free(entry.data);
    c.free(entry.origin);
    c.free(entry.match_pattern);
    c.free(entry.match_dest);
    c.free(entry.dict_id);
    c.free(entry);
}
fn registerCompressionDictionary(data: [*]const u8, len: usize, origin: ?[*:0]const u8, match_pattern: ?[*:0]const u8, match_dest: ?[*:0]const u8, dict_id: ?[*:0]const u8, expires_at: i64, allow_stale: bool, hash_out: ?[*]u8) c_int {
    if (len == 0 or len > 64 * 1024 * 1024) return abi.ERR_INVALID;
    var hash: [32]u8 = undefined;
    if (if_sha256(data, len, &hash) != abi.OK) return abi.ERR_PARSE;
    if (hash_out) |hp| _ = c.memcpy(hp, &hash, 32);
    const entry_mem = c.malloc(@sizeOf(CompressionDictionary)) orelse return abi.ERR_OOM;
    const entry: *CompressionDictionary = @ptrCast(@alignCast(entry_mem));
    entry.* = .{ .hash = hash, .len = len, .active = true, .expires_at = expires_at, .allow_stale = allow_stale };
    entry.data = abi.allocBytes(len) orelse {
        c.free(entry);
        return abi.ERR_OOM;
    };
    _ = c.memcpy(entry.data.?, data, len);
    entry.origin = if (origin) |v| abi.dupeZ(v) else null;
    entry.match_pattern = if (match_pattern) |v| abi.dupeZ(v) else null;
    entry.match_dest = if (match_dest) |v| abi.dupeZ(v) else null;
    entry.dict_id = if (dict_id) |v| abi.dupeZ(v) else null;
    if ((origin != null and entry.origin == null) or (match_pattern != null and entry.match_pattern == null) or (match_dest != null and entry.match_dest == null) or (dict_id != null and entry.dict_id == null)) {
        releaseCompressionDictionary(entry);
        return abi.ERR_OOM;
    }
    var displaced: [16]?*CompressionDictionary = @splat(null);
    var displaced_count: usize = 0;
    netStateLock();
    compression_dictionary_clock += 1;
    entry.last_used = compression_dictionary_clock;
    var slot: ?usize = null;
    for (0..compression_dictionaries.len) |i| {
        const other = compression_dictionaries[i] orelse {
            if (slot == null) slot = i;
            continue;
        };
        if (c.memcmp(&other.hash, &hash, 32) == 0) {
            const same_origin = (other.origin == null and origin == null) or (other.origin != null and origin != null and c.strcmp(other.origin.?, origin.?) == 0);
            const same_match = (other.match_pattern == null and match_pattern == null) or (other.match_pattern != null and match_pattern != null and c.strcmp(other.match_pattern.?, match_pattern.?) == 0);
            if (same_origin and same_match) {
                slot = i;
                break;
            }
        }
    }
    if (slot == null) {
        var oldest: usize = 0;
        for (0..compression_dictionaries.len) |i| {
            if (compression_dictionaries[i].?.last_used < compression_dictionaries[oldest].?.last_used) oldest = i;
        }
        slot = oldest;
    }
    const target = slot.?;
    if (compression_dictionaries[target]) |old| {
        displaced[displaced_count] = old;
        displaced_count += 1;
        compression_dictionaries[target] = null;
    }
    var dict_total: usize = 0;
    for (0..compression_dictionaries.len) |i| {
        if (compression_dictionaries[i]) |other| dict_total += other.len;
    }
    while (dict_total + len > 64 * 1024 * 1024) {
        var victim: ?usize = null;
        for (0..compression_dictionaries.len) |i| {
            const other = compression_dictionaries[i] orelse continue;
            if (victim == null or other.last_used < compression_dictionaries[victim.?].?.last_used) victim = i;
        }
        const vi = victim orelse break;
        dict_total -= @min(dict_total, compression_dictionaries[vi].?.len);
        displaced[displaced_count] = compression_dictionaries[vi];
        displaced_count += 1;
        compression_dictionaries[vi] = null;
    }
    compression_dictionaries[target] = entry;
    netStateUnlock();
    for (0..displaced_count) |i| releaseCompressionDictionary(displaced[i].?);
    return abi.OK;
}
export fn if_http_register_compression_dictionary(data: ?[*]const u8, len: usize, hash_out: ?[*]u8) callconv(.c) c_int {
    const bytes = data orelse return abi.ERR_INVALID;
    return registerCompressionDictionary(bytes, len, null, null, null, null, 0, false, hash_out);
}
export fn if_http_clear_compression_dictionaries() callconv(.c) void {
    var displaced: [16]?*CompressionDictionary = @splat(null);
    netStateLock();
    for (0..compression_dictionaries.len) |i| {
        displaced[i] = compression_dictionaries[i];
        compression_dictionaries[i] = null;
    }
    netStateUnlock();
    for (0..displaced.len) |i| {
        if (displaced[i]) |entry| releaseCompressionDictionary(entry);
    }
}
export fn if_http_compression_dictionary_count() callconv(.c) usize {
    netStateLock();
    defer netStateUnlock();
    var count: usize = 0;
    for (0..compression_dictionaries.len) |i| {
        if (compression_dictionaries[i] != null) count += 1;
    }
    return count;
}
fn copyCompressionDictionary(hash: [*]const u8, out_data: *?[*]u8, out_len: *usize) bool {
    out_data.* = null;
    out_len.* = 0;
    var found: ?*CompressionDictionary = null;
    netStateLock();
    for (0..compression_dictionaries.len) |i| {
        const entry = compression_dictionaries[i] orelse continue;
        if (c.memcmp(&entry.hash, hash, 32) == 0) {
            _ = @atomicRmw(i32, &entry.refs, .Add, 1, .acq_rel);
            found = entry;
            break;
        }
    }
    netStateUnlock();
    const entry = found orelse return false;
    defer releaseCompressionDictionary(entry);
    const copy = abi.allocBytes(if (entry.len == 0) 1 else entry.len) orelse return false;
    if (entry.len > 0) _ = c.memcpy(copy, entry.data.?, entry.len);
    out_data.* = copy;
    out_len.* = entry.len;
    return true;
}
pub const DictionaryAdvertisement = struct {
    active: bool = false,
    available_buf: [64]u8 = @splat(0),
    id_buf: [2100]u8 = @splat(0),
    has_id: bool = false,
};
fn base64Encode32(hash: *const [32]u8, out: [*]u8) void {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var pos: usize = 0;
    var i: usize = 0;
    while (i < 30) : (i += 3) {
        const v: u32 = (@as(u32, hash[i]) << 16) | (@as(u32, hash[i + 1]) << 8) | hash[i + 2];
        out[pos] = alphabet[(v >> 18) & 63];
        out[pos + 1] = alphabet[(v >> 12) & 63];
        out[pos + 2] = alphabet[(v >> 6) & 63];
        out[pos + 3] = alphabet[v & 63];
        pos += 4;
    }
    const v: u32 = (@as(u32, hash[30]) << 16) | (@as(u32, hash[31]) << 8);
    out[pos] = alphabet[(v >> 18) & 63];
    out[pos + 1] = alphabet[(v >> 12) & 63];
    out[pos + 2] = alphabet[(v >> 6) & 63];
    out[pos + 3] = '=';
}
fn urlOriginAndPath(url: [*:0]const u8, origin_buf: [*]u8, origin_cap: usize, path_buf: [*]u8, path_cap: usize) bool {
    const text = abi.sliceZ(url);
    var scheme_end: ?usize = null;
    if (text.len > 3) {
        for (0..text.len - 2) |i| {
            if (text[i] == ':' and text[i + 1] == '/' and text[i + 2] == '/') {
                scheme_end = i;
                break;
            }
        }
    }
    const se = scheme_end orelse return false;
    if (!ciEqSlice(text[0..se], "https")) return false;
    const authority_start = se + 3;
    var authority_end = authority_start;
    while (authority_end < text.len and text[authority_end] != '/' and text[authority_end] != '?' and text[authority_end] != '#') authority_end += 1;
    if (authority_end == authority_start) return false;
    var host_start = authority_start;
    for (authority_start..authority_end) |i| {
        if (text[i] == '@') host_start = i + 1;
    }
    const origin_len = 8 + (authority_end - host_start);
    if (origin_len + 1 > origin_cap) return false;
    _ = c.memcpy(origin_buf, "https://", 8);
    for (host_start..authority_end, 0..) |i, j| {
        var ch = text[i];
        if (ch >= 'A' and ch <= 'Z') ch += 32;
        origin_buf[8 + j] = ch;
    }
    origin_buf[origin_len] = 0;
    if (origin_len > 12 and c.memcmp(origin_buf + origin_len - 4, ":443", 4) == 0) origin_buf[origin_len - 4] = 0;
    const path_start = authority_end;
    var path_end = text.len;
    if (path_start >= text.len or text[path_start] != '/') {
        if (path_cap < 2) return false;
        path_buf[0] = '/';
        path_buf[1] = 0;
        return true;
    }
    for (path_start..text.len) |i| {
        if (text[i] == '?' or text[i] == '#') {
            path_end = i;
            break;
        }
    }
    if (path_end - path_start + 1 > path_cap) return false;
    _ = c.memcpy(path_buf, text[path_start..path_end].ptr, path_end - path_start);
    path_buf[path_end - path_start] = 0;
    return true;
}
const PatternToken = struct {
    kind: u8 = 0,
    ch: u8 = 0,
};
fn dictionaryPatternMatches(pattern: []const u8, path: []const u8) bool {
    if (pattern.len == 0 or pattern.len > 1024 or path.len > 4096) return false;
    var tokens: [512]PatternToken = @splat(.{});
    var ntok: usize = 0;
    var i: usize = 0;
    while (i < pattern.len) {
        if (ntok >= tokens.len) return false;
        const ch = pattern[i];
        if (ch == '(') return false;
        if (ch == '\\') {
            i += 1;
            if (i >= pattern.len) return false;
            tokens[ntok] = .{ .kind = 0, .ch = pattern[i] };
            ntok += 1;
            i += 1;
        } else if (ch == '*') {
            tokens[ntok] = .{ .kind = 1 };
            ntok += 1;
            i += 1;
        } else if (ch == ':') {
            i += 1;
            const name_start = i;
            while (i < pattern.len and ((pattern[i] >= 'a' and pattern[i] <= 'z') or (pattern[i] >= 'A' and pattern[i] <= 'Z') or (pattern[i] >= '0' and pattern[i] <= '9') or pattern[i] == '_')) i += 1;
            if (i == name_start) return false;
            var kind: u8 = 2;
            if (i < pattern.len and (pattern[i] == '?' or pattern[i] == '*' or pattern[i] == '+')) {
                kind = if (pattern[i] == '?') 3 else if (pattern[i] == '*') 4 else 5;
                i += 1;
            }
            tokens[ntok] = .{ .kind = kind };
            ntok += 1;
        } else if (ch == '{') {
            i += 1;
            const group_start = i;
            while (i < pattern.len and pattern[i] != '}') i += 1;
            if (i >= pattern.len) return false;
            const group = pattern[group_start..i];
            i += 1;
            var modifier: u8 = 0;
            if (i < pattern.len and (pattern[i] == '?' or pattern[i] == '*' or pattern[i] == '+')) {
                modifier = pattern[i];
                i += 1;
            }
            if (modifier == 0) {
                for (group) |gch| {
                    if (ntok >= tokens.len or gch == ':' or gch == '*' or gch == '(') return false;
                    tokens[ntok] = .{ .kind = 0, .ch = gch };
                    ntok += 1;
                }
            } else {
                if (group.len != 1) return false;
                tokens[ntok] = .{ .kind = if (modifier == '?') 6 else if (modifier == '*') 7 else 8, .ch = group[0] };
                ntok += 1;
            }
        } else if (ch == '?' or ch == '+') {
            if (ntok == 0 or tokens[ntok - 1].kind != 0) return false;
            tokens[ntok - 1].kind = if (ch == '?') 6 else 8;
            i += 1;
        } else {
            tokens[ntok] = .{ .kind = 0, .ch = ch };
            ntok += 1;
            i += 1;
            if (i < pattern.len and pattern[i] == '*') {
                tokens[ntok - 1].kind = 7;
                i += 1;
            }
        }
    }
    const cols = path.len + 1;
    const cells = (ntok + 1) * cols;
    const raw = c.calloc(cells, 1) orelse return false;
    const dp: [*]u8 = @ptrCast(raw);
    defer c.free(dp);
    dp[ntok * cols + path.len] = 1;
    var ti = ntok;
    while (ti > 0) {
        ti -= 1;
        var pi = path.len + 1;
        while (pi > 0) {
            pi -= 1;
            const token = tokens[ti];
            var ok = false;
            if (token.kind == 0) {
                ok = pi < path.len and path[pi] == token.ch and dp[(ti + 1) * cols + pi + 1] != 0;
            } else if (token.kind == 1 or token.kind == 4) {
                ok = dp[(ti + 1) * cols + pi] != 0 or (pi < path.len and dp[ti * cols + pi + 1] != 0);
            } else if (token.kind == 2) {
                ok = pi < path.len and path[pi] != '/' and (dp[(ti + 1) * cols + pi + 1] != 0 or dp[ti * cols + pi + 1] != 0);
            } else if (token.kind == 3) {
                ok = dp[(ti + 1) * cols + pi] != 0 or (pi < path.len and path[pi] != '/' and (dp[(ti + 1) * cols + pi + 1] != 0 or dp[ti * cols + pi + 1] != 0));
            } else if (token.kind == 5) {
                ok = pi < path.len and (dp[(ti + 1) * cols + pi + 1] != 0 or dp[ti * cols + pi + 1] != 0);
            } else if (token.kind == 6) {
                ok = dp[(ti + 1) * cols + pi] != 0 or (pi < path.len and path[pi] == token.ch and dp[(ti + 1) * cols + pi + 1] != 0);
            } else if (token.kind == 7) {
                ok = dp[(ti + 1) * cols + pi] != 0 or (pi < path.len and path[pi] == token.ch and dp[ti * cols + pi + 1] != 0);
            } else if (token.kind == 8) {
                ok = pi < path.len and path[pi] == token.ch and (dp[(ti + 1) * cols + pi + 1] != 0 or dp[ti * cols + pi + 1] != 0);
            }
            dp[ti * cols + pi] = if (ok) 1 else 0;
        }
    }
    return dp[0] != 0;
}
pub fn selectCompressionDictionary(url: [*:0]const u8, out: *DictionaryAdvertisement) bool {
    netStateLock();
    defer netStateUnlock();
    out.* = .{};
    var origin_buf: [512]u8 = undefined;
    var path_buf: [4096]u8 = undefined;
    if (!urlOriginAndPath(url, &origin_buf, origin_buf.len, &path_buf, path_buf.len)) return false;
    const origin: [*:0]const u8 = @ptrCast(&origin_buf);
    const path = abi.sliceZ(@as([*:0]const u8, @ptrCast(&path_buf)));
    const destination = request_destination_buf[0..request_destination_len];
    const now = nowUnixNet();
    var best: ?*CompressionDictionary = null;
    var best_pattern_len: usize = 0;
    for (0..compression_dictionaries.len) |i| {
        const entry = compression_dictionaries[i] orelse continue;
        if (!entry.active or entry.origin == null or entry.match_pattern == null) continue;
        if (c.strcmp(entry.origin.?, origin) != 0) continue;
        if (entry.expires_at <= now and !entry.allow_stale) continue;
        if (entry.match_dest) |dest_list| {
            const dest_text = abi.sliceZ(dest_list);
            if (dest_text.len > 0) {
                var found = false;
                var start: usize = 0;
                while (start <= dest_text.len) {
                    var end = start;
                    while (end < dest_text.len and dest_text[end] != ' ') end += 1;
                    if (ciEqSlice(dest_text[start..end], destination)) found = true;
                    if (end >= dest_text.len) break;
                    start = end + 1;
                }
                if (!found) continue;
            }
        }
        const pattern = abi.sliceZ(entry.match_pattern.?);
        if (!dictionaryPatternMatches(pattern, path)) continue;
        if (best == null or pattern.len > best_pattern_len or (pattern.len == best_pattern_len and entry.last_used > best.?.last_used)) {
            best = entry;
            best_pattern_len = pattern.len;
        }
    }
    const entry = best orelse return false;
    compression_dictionary_clock += 1;
    entry.last_used = compression_dictionary_clock;
    out.available_buf[0] = ':';
    base64Encode32(&entry.hash, out.available_buf[1..].ptr);
    out.available_buf[45] = ':';
    out.available_buf[46] = 0;
    if (entry.dict_id) |id| {
        const id_text = abi.sliceZ(id);
        if (id_text.len > 0 and id_text.len <= 1024) {
            var pos: usize = 0;
            out.id_buf[pos] = '"';
            pos += 1;
            for (id_text) |ch| {
                if (ch == '"' or ch == '\\') {
                    out.id_buf[pos] = '\\';
                    pos += 1;
                }
                out.id_buf[pos] = ch;
                pos += 1;
            }
            out.id_buf[pos] = '"';
            pos += 1;
            out.id_buf[pos] = 0;
            out.has_id = true;
        }
    }
    out.active = true;
    return true;
}
fn parseStructuredString(text: []const u8, out: [*]u8, cap: usize) ?usize {
    const value = trimSlice(text);
    if (value.len < 2 or value[0] != '"' or value[value.len - 1] != '"') return null;
    var pos: usize = 0;
    var i: usize = 1;
    while (i + 1 < value.len) : (i += 1) {
        var ch = value[i];
        if (ch == '\\') {
            i += 1;
            if (i + 1 >= value.len) return null;
            ch = value[i];
            if (ch != '"' and ch != '\\') return null;
        } else if (ch == '"') {
            return null;
        }
        if (ch < 0x20 or ch == 0x7f) return null;
        if (pos + 1 >= cap) return null;
        out[pos] = ch;
        pos += 1;
    }
    out[pos] = 0;
    return pos;
}
pub fn maybeStoreCompressionDictionary(url: [*:0]const u8, resp: *const abi.HttpResponse) void {
    if (resp.status != 200 or resp.body.len == 0 or resp.body.data == null) return;
    const header = if_http_header(resp, "use-as-dictionary") orelse return;
    if (if_http_header(resp, "cache-control")) |cc| {
        if (cacheControlValue(cc, "no-store") != null or cacheControlValue(cc, "private") != null) return;
    }
    var origin_buf: [512]u8 = undefined;
    var path_buf: [4096]u8 = undefined;
    if (!urlOriginAndPath(url, &origin_buf, origin_buf.len, &path_buf, path_buf.len)) return;
    var match_buf: [1025]u8 = undefined;
    var match_len: ?usize = null;
    var id_buf: [1025]u8 = undefined;
    var id_len: usize = 0;
    var dest_buf: [512]u8 = undefined;
    var dest_len: usize = 0;
    dest_buf[0] = 0;
    const text = abi.sliceZ(header);
    var start: usize = 0;
    while (start < text.len) {
        var end = start;
        var in_quote = false;
        var escaped = false;
        var paren_depth: usize = 0;
        while (end < text.len) : (end += 1) {
            const ch = text[end];
            if (escaped) {
                escaped = false;
            } else if (in_quote and ch == '\\') {
                escaped = true;
            } else if (ch == '"') {
                in_quote = !in_quote;
            } else if (!in_quote and ch == '(') {
                paren_depth += 1;
            } else if (!in_quote and ch == ')' and paren_depth > 0) {
                paren_depth -= 1;
            } else if (!in_quote and paren_depth == 0 and ch == ',') {
                break;
            }
        }
        const member = trimSlice(text[start..end]);
        start = if (end < text.len) end + 1 else text.len;
        if (member.len == 0) continue;
        var eq: ?usize = null;
        var member_in_quote = false;
        var member_escaped = false;
        for (member, 0..) |ch, idx| {
            if (member_escaped) {
                member_escaped = false;
            } else if (member_in_quote and ch == '\\') {
                member_escaped = true;
            } else if (ch == '"') {
                member_in_quote = !member_in_quote;
            } else if (!member_in_quote and ch == '=') {
                eq = idx;
                break;
            }
        }
        const eq_pos = eq orelse continue;
        const name = trimSlice(member[0..eq_pos]);
        const value = trimSlice(member[eq_pos + 1 ..]);
        if (ciEqSlice(name, "match")) {
            match_len = parseStructuredString(value, &match_buf, match_buf.len);
            if (match_len == null) return;
        } else if (ciEqSlice(name, "id")) {
            id_len = parseStructuredString(value, &id_buf, id_buf.len) orelse return;
        } else if (ciEqSlice(name, "type")) {
            if (!ciEqSlice(value, "raw")) return;
        } else if (ciEqSlice(name, "match-dest")) {
            if (value.len < 2 or value[0] != '(' or value[value.len - 1] != ')') return;
            const inner = trimSlice(value[1 .. value.len - 1]);
            if (inner.len + 1 > dest_buf.len) return;
            _ = c.memcpy(&dest_buf, inner.ptr, inner.len);
            dest_buf[inner.len] = 0;
            dest_len = inner.len;
            for (inner) |ch| {
                if (!((ch >= 'a' and ch <= 'z') or ch == '-' or ch == ' ' or ch == '\t')) return;
            }
        }
    }
    const mlen = match_len orelse return;
    if (mlen == 0) return;
    var pattern: []const u8 = match_buf[0..mlen];
    if (pattern.len > 8 and ciEqSlice(pattern[0..8], "https://")) {
        var pattern_origin: [512]u8 = undefined;
        var pattern_path: [4096]u8 = undefined;
        match_buf[mlen] = 0;
        if (!urlOriginAndPath(@ptrCast(&match_buf), &pattern_origin, pattern_origin.len, &pattern_path, pattern_path.len)) return;
        if (c.strcmp(@as([*:0]const u8, @ptrCast(&pattern_origin)), @as([*:0]const u8, @ptrCast(&origin_buf))) != 0) return;
        const plen = c.strlen(@as([*:0]const u8, @ptrCast(&pattern_path)));
        _ = c.memcpy(&match_buf, &pattern_path, plen + 1);
        pattern = match_buf[0..plen];
    }
    if (pattern.len == 0 or pattern[0] != '/') return;
    for (pattern) |ch| {
        if (ch == '(') return;
    }
    match_buf[pattern.len] = 0;
    const now = nowUnixNet();
    var expires_at: i64 = 0;
    var allow_stale = false;
    if (if_http_header(resp, "cache-control")) |cc| {
        if (cacheControlValue(cc, "stale-while-revalidate") != null or cacheControlValue(cc, "stale-if-error") != null) allow_stale = true;
        if (cacheControlValue(cc, "max-age")) |max_age| {
            if (max_age >= 0) expires_at = now + max_age;
        }
    }
    if (expires_at == 0) {
        if (if_http_header(resp, "expires")) |expires| {
            expires_at = parseHttpDate(expires);
        }
    }
    if (expires_at == 0) {
        if (if_http_header(resp, "last-modified")) |lm| {
            const modified = parseHttpDate(lm);
            if (modified > 0 and now > modified) expires_at = now + @min(@divTrunc(now - modified, 10), 86400);
        }
    }
    _ = registerCompressionDictionary(resp.body.data.?, resp.body.len, @ptrCast(&origin_buf), @ptrCast(&match_buf), if (dest_len > 0) @ptrCast(&dest_buf) else null, if (id_len > 0) @ptrCast(&id_buf) else null, expires_at, allow_stale, null);
}

var ca_file_override: ?[*:0]u8 = null;

export fn if_http_set_ca_file(path: ?[*:0]const u8) callconv(.c) c_int {
    while (@atomicRmw(u32, &ca_cache_lock, .Xchg, 1, .acquire) != 0) spinYield();
    defer @atomicStore(u32, &ca_cache_lock, 0, .release);
    if (path) |p| {
        if (p[0] == 0) return abi.ERR_INVALID;
        const copy = abi.dupeZ(p) orelse return abi.ERR_OOM;
        c.free(ca_file_override);
        ca_file_override = copy;
        return abi.OK;
    }
    c.free(ca_file_override);
    ca_file_override = null;
    return abi.OK;
}

export fn if_http_ca_file() callconv(.c) ?[*:0]const u8 {
    return ca_file_override;
}

const AddrInfo = if (builtin.os.tag == .windows) extern struct {
    ai_flags: c_int,
    ai_family: c_int,
    ai_socktype: c_int,
    ai_protocol: c_int,
    ai_addrlen: usize,
    ai_canonname: ?[*:0]u8,
    ai_addr: ?*anyopaque,
    ai_next: ?*AddrInfo,
} else if (os_is_apple or os_is_bsd or os_tag == .illumos) extern struct {
    ai_flags: c_int,
    ai_family: c_int,
    ai_socktype: c_int,
    ai_protocol: c_int,
    ai_addrlen: u32,
    ai_canonname: ?[*:0]u8,
    ai_addr: ?*anyopaque,
    ai_next: ?*AddrInfo,
} else extern struct {
    ai_flags: c_int,
    ai_family: c_int,
    ai_socktype: c_int,
    ai_protocol: c_int,
    ai_addrlen: u32,
    ai_addr: ?*anyopaque,
    ai_canonname: ?[*:0]u8,
    ai_next: ?*AddrInfo,
};

const Timeval = if (os_is_apple) extern struct {
    sec: i64,
    usec: i32,
} else if (builtin.os.tag == .linux and @sizeOf(usize) == 4 and builtin.abi != .musl and builtin.abi != .musleabihf) extern struct {
    sec: i32,
    usec: i32,
} else extern struct {
    sec: i64,
    usec: i64,
};

const Sock = if (builtin.os.tag == .windows) usize else c_int;
const invalid_sock: Sock = if (builtin.os.tag == .windows) @bitCast(@as(isize, -1)) else -1;
extern "c" fn getaddrinfo(node: ?[*:0]const u8, service: ?[*:0]const u8, hints: ?*const AddrInfo, res: *?*AddrInfo) c_int;
extern "c" fn freeaddrinfo(res: ?*AddrInfo) void;
extern "c" fn socket(domain: c_int, sock_type: c_int, protocol: c_int) Sock;
extern "c" fn connect(fd: Sock, addr: ?*const anyopaque, len: u32) c_int;
extern "c" fn setsockopt(fd: Sock, level: c_int, optname: c_int, optval: ?*const anyopaque, optlen: u32) c_int;
extern "c" fn send(fd: Sock, buf: ?*const anyopaque, len: usize, flags: c_int) isize;
extern "c" fn recv(fd: Sock, buf: ?*anyopaque, len: usize, flags: c_int) isize;
extern "c" fn close(fd: c_int) c_int;
extern "ws2_32" fn closesocket(fd: usize) c_int;
extern "ws2_32" fn WSAStartup(version: u16, data: ?*anyopaque) c_int;
extern "ws2_32" fn WSAGetLastError() c_int;
extern "c" fn __errno_location() *c_int;
extern "c" fn __errno() *c_int;
extern "c" fn __error() *c_int;
extern "c" fn ___errno() *c_int;
extern "c" fn fcntl(fd: c_int, cmd: c_int, ...) callconv(.c) c_int;
extern "c" fn getsockopt(fd: Sock, level: c_int, optname: c_int, optval: ?*anyopaque, optlen: *u32) c_int;
const PollFd = extern struct { fd: Sock, events: i16, revents: i16 };
extern "c" fn poll(fds: *PollFd, nfds: usize, timeout: c_int) c_int;
extern "ws2_32" fn WSAPoll(fds: *PollFd, nfds: u32, timeout: c_int) c_int;
extern "ws2_32" fn ioctlsocket(fd: usize, cmd: i64, arg: *u32) c_int;

var winsock_state: i32 = 0;
fn ensureWinsock() bool {
    if (comptime builtin.os.tag != .windows) return true;
    if (@atomicLoad(i32, &winsock_state, .acquire) == 1) return true;
    var data: [512]u8 align(8) = undefined;
    if (WSAStartup(0x0202, &data) != 0) return false;
    @atomicStore(i32, &winsock_state, 1, .release);
    return true;
}
fn closeSock(fd: Sock) void {
    if (comptime builtin.os.tag == .windows) {
        _ = closesocket(fd);
    } else {
        _ = close(fd);
    }
}
fn errnoValue() c_int {
    if (builtin.os.tag == .windows) return WSAGetLastError();
    if (builtin.abi == .android or builtin.abi == .androideabi) return __errno().*;
    if (os_is_apple or os_is_bsd) return __error().*;
    if (os_tag == .illumos) return ___errno().*;
    return __errno_location().*;
}
fn isInterrupted() bool {
    const e = errnoValue();
    return e == 4 or e == 10004;
}
fn isRecvTimeoutNet() bool {
    const e = errnoValue();
    if (builtin.os.tag == .windows) return e == 10060 or e == 10035;
    if (os_is_apple or os_is_bsd) return e == 35;
    if (os_tag == .illumos) return e == 11 or e == 35;
    return e == 11;
}

fn lower(ch: u8) u8 {
    if (ch >= 'A' and ch <= 'Z') return ch + 32;
    return ch;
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

fn setErr(err: ?[*]u8, cap: usize, msg: [*:0]const u8) void {
    abi.setErr(err, cap, msg);
}

fn setErrPath(err: ?[*]u8, cap: usize, fmt: [*:0]const u8, path: [*:0]const u8) void {
    const e = err orelse return;
    if (cap == 0) return;
    _ = c.snprintf(e, cap, fmt, path);
}

const CaBundle = struct {
    data: [*]u8,
    len: usize,
    starts: [*]usize,
    ends: [*]usize,
    count: usize,
    refs: i32 = 1,
};
var ca_cache: ?*CaBundle = null;
var ca_cache_lock: u32 = 0;
var ca_cache_path: [1024]u8 = @splat(0);

fn freeCaBundle(bundle: *CaBundle) void {
    if (@atomicRmw(i32, &bundle.refs, .Sub, 1, .acq_rel) != 1) return;
    c.free(bundle.data);
    c.free(bundle.starts);
    c.free(bundle.ends);
    c.free(bundle);
}
fn retainCaBundle(bundle: *CaBundle) *CaBundle {
    _ = @atomicRmw(i32, &bundle.refs, .Add, 1, .acq_rel);
    return bundle;
}

fn readWholeFile(path: [*:0]const u8, out_data: *?[*]u8, out_len: *usize) bool {
    out_data.* = null;
    out_len.* = 0;
    const fp = c.fopen(path, "rb") orelse return false;
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    while (true) {
        var chunk: [16384]u8 = undefined;
        const n = c.fread(&chunk, 1, chunk.len, fp);
        if (n > 0) {
            if (buf.len + n > 32 * 1024 * 1024) {
                if_buf_free(&buf);
                _ = c.fclose(fp);
                return false;
            }
            if (if_buf_append(&buf, &chunk, n) != abi.OK) {
                if_buf_free(&buf);
                _ = c.fclose(fp);
                return false;
            }
        }
        if (n < chunk.len) break;
    }
    _ = c.fclose(fp);
    if (buf.data == null) {
        const empty = abi.allocBytes(1) orelse return false;
        empty[0] = 0;
        out_data.* = empty;
        out_len.* = 0;
        return true;
    }
    out_data.* = buf.data;
    out_len.* = buf.len;
    return true;
}

fn findSub(data: [*]const u8, len: usize, from: usize, needle: [*:0]const u8) ?usize {
    const nlen = c.strlen(needle);
    if (nlen == 0 or len < nlen or from > len - nlen) return null;
    var i = from;
    while (i <= len - nlen) : (i += 1) {
        if (c.memcmp(data + i, needle, nlen) == 0) return i;
    }
    return null;
}

fn scanCertBlocks(data: [*]const u8, len: usize, out_starts: *?[*]usize, out_ends: *?[*]usize, out_count: *usize) bool {
    out_starts.* = null;
    out_ends.* = null;
    out_count.* = 0;
    var count: usize = 0;
    var pos: usize = 0;
    while (findSub(data, len, pos, "-----BEGIN CERTIFICATE-----")) |begin| {
        const endmark = findSub(data, len, begin, "-----END CERTIFICATE-----") orelse return false;
        count += 1;
        pos = endmark + 25;
    }
    if (count == 0) return true;
    const starts_mem = c.malloc(count * @sizeOf(usize)) orelse return false;
    const ends_mem = c.malloc(count * @sizeOf(usize)) orelse {
        c.free(starts_mem);
        return false;
    };
    const starts: [*]usize = @ptrCast(@alignCast(starts_mem));
    const ends: [*]usize = @ptrCast(@alignCast(ends_mem));
    var index: usize = 0;
    pos = 0;
    while (findSub(data, len, pos, "-----BEGIN CERTIFICATE-----")) |begin| {
        const endmark = findSub(data, len, begin, "-----END CERTIFICATE-----") orelse {
            c.free(starts);
            c.free(ends);
            return false;
        };
        starts[index] = begin;
        ends[index] = endmark + 25;
        index += 1;
        pos = endmark + 25;
    }
    out_starts.* = starts;
    out_ends.* = ends;
    out_count.* = count;
    return true;
}

fn loadCaBundleFrom(path: [*:0]const u8, out: *?*CaBundle) c_int {
    out.* = null;
    var data: ?[*]u8 = null;
    var len: usize = 0;
    if (!readWholeFile(path, &data, &len)) return abi.ERR_IO;
    const bytes = data orelse return abi.ERR_OOM;
    var starts: ?[*]usize = null;
    var ends: ?[*]usize = null;
    var count: usize = 0;
    if (!scanCertBlocks(bytes, len, &starts, &ends, &count)) {
        c.free(bytes);
        return abi.ERR_OOM;
    }
    if (count == 0) {
        c.free(bytes);
        c.free(starts);
        c.free(ends);
        return ERR_CERT;
    }
    const bundle_mem = c.malloc(@sizeOf(CaBundle)) orelse {
        c.free(bytes);
        c.free(starts);
        c.free(ends);
        return abi.ERR_OOM;
    };
    const bundle: *CaBundle = @ptrCast(@alignCast(bundle_mem));
    bundle.* = .{ .data = bytes, .len = len, .starts = starts.?, .ends = ends.?, .count = count, .refs = 1 };
    out.* = bundle;
    return abi.OK;
}

fn caCacheLock() void {
    while (@atomicRmw(u32, &ca_cache_lock, .Xchg, 1, .acquire) != 0) { spinYield(); }
}
fn caCacheUnlock() void {
    @atomicStore(u32, &ca_cache_lock, 0, .release);
}
fn loadCaBundle(out: *?*CaBundle, err: ?[*]u8, errcap: usize) c_int {
    out.* = null;
    var explicit_copy: ?[*:0]u8 = null;
    defer c.free(explicit_copy);
    caCacheLock();
    var explicit: ?[*:0]const u8 = ca_file_override;
    if (explicit == null) {
        if (c.getenv("IF_CA_FILE")) |env_path| {
            if (env_path[0] != 0) explicit = env_path;
        }
    }
    if (explicit) |path| {
        if (ca_cache) |cached| {
            if (c.strcmp(@ptrCast(&ca_cache_path), path) == 0) {
                out.* = retainCaBundle(cached);
                caCacheUnlock();
                return abi.OK;
            }
        }
        explicit_copy = abi.dupeZ(path);
        caCacheUnlock();
        const path_copy = explicit_copy orelse return abi.ERR_OOM;
        const rc = loadCaBundleFrom(path_copy, out);
        if (rc == abi.OK) {
            caCacheLock();
            if (ca_cache != null and c.strcmp(@ptrCast(&ca_cache_path), path_copy) == 0) {
                const cached = retainCaBundle(ca_cache.?);
                caCacheUnlock();
                freeCaBundle(out.*.?);
                out.* = cached;
            } else if (c.strlen(path_copy) < ca_cache_path.len) {
                if (ca_cache) |old| freeCaBundle(old);
                ca_cache = retainCaBundle(out.*.?);
                _ = c.snprintf(&ca_cache_path, ca_cache_path.len, "%s", path_copy);
                caCacheUnlock();
            } else {
                caCacheUnlock();
            }
            return abi.OK;
        }
        if (rc == abi.ERR_IO) {
            setErrPath(err, errcap, "cannot read CA file '%s'", path_copy);
        } else if (rc == ERR_CERT) {
            setErrPath(err, errcap, "no certificates found in CA file '%s'", path_copy);
        } else if (rc != abi.OK) {
            setErr(err, errcap, "out of memory");
        }
        return rc;
    }
    if (ca_cache) |cached| {
        out.* = retainCaBundle(cached);
        caCacheUnlock();
        return abi.OK;
    }
    caCacheUnlock();
    const candidates = [_][*:0]const u8{
        "/etc/ssl/certs/ca-certificates.crt",
        "/etc/pki/tls/certs/ca-bundle.crt",
        "/etc/ssl/cert.pem",
        "/etc/pki/tls/cert.pem",
        "/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem",
        "/etc/ssl/certs/ca-bundle.crt",
        "/usr/local/etc/openssl/cert.pem",
        "/opt/homebrew/etc/openssl@3/cert.pem",
        "/usr/local/etc/openssl@3/cert.pem",
    };
    for (candidates) |path| {
        if (loadCaBundleFrom(path, out) == abi.OK) {
            caCacheLock();
            if (ca_cache) |cached| {
                const retained = retainCaBundle(cached);
                caCacheUnlock();
                freeCaBundle(out.*.?);
                out.* = retained;
            } else if (c.strlen(path) < ca_cache_path.len) {
                ca_cache = retainCaBundle(out.*.?);
                _ = c.snprintf(&ca_cache_path, ca_cache_path.len, "%s", path);
                caCacheUnlock();
            } else {
                caCacheUnlock();
            }
            return abi.OK;
        }
    }
    setErr(err, errcap, "no CA bundle found: set IF_CA_FILE or call if_http_set_ca_file");
    return ERR_CERT;
}

const Proxy = struct {
    host: [*:0]u8,
    port: c_int,
    auth: ?[*:0]u8,
};

fn freeProxy(proxy: *Proxy) void {
    c.free(proxy.host);
    c.free(proxy.auth);
}

fn trimSlice(s: []const u8) []const u8 {
    var start: usize = 0;
    var end: usize = s.len;
    while (start < end and (s[start] == ' ' or s[start] == '\t' or s[start] == '\r' or s[start] == '\n')) start += 1;
    while (end > start and (s[end - 1] == ' ' or s[end - 1] == '\t' or s[end - 1] == '\r' or s[end - 1] == '\n')) end -= 1;
    return s[start..end];
}

fn envValue(names: []const [*:0]const u8) ?[]const u8 {
    for (names) |name| {
        if (c.getenv(name)) |value| {
            const trimmed = trimSlice(abi.sliceZ(value));
            if (trimmed.len > 0) return trimmed;
            return null;
        }
    }
    return null;
}

fn parseIpv4(s: []const u8, out: *[4]u8) bool {
    var part: usize = 0;
    var value: u32 = 0;
    var digits: usize = 0;
    var i: usize = 0;
    while (i <= s.len) : (i += 1) {
        if (i == s.len or s[i] == '.') {
            if (digits == 0 or value > 255 or part >= 4) return false;
            out[part] = @intCast(value);
            part += 1;
            value = 0;
            digits = 0;
            if (i == s.len) break;
        } else if (s[i] >= '0' and s[i] <= '9') {
            value = value * 10 + (s[i] - '0');
            digits += 1;
            if (digits > 3) return false;
        } else {
            return false;
        }
    }
    return part == 4;
}

fn noProxyEntryMatches(entry_in: []const u8, host_in: []const u8, port: c_int) bool {
    var entry = trimSlice(entry_in);
    if (entry.len == 0) return false;
    if (entry.len == 1 and entry[0] == '*') return true;
    if (findSub(entry.ptr, entry.len, 0, "://")) |at| entry = entry[at + 3 ..];
    if (findSub(entry.ptr, entry.len, 0, "/")) |at| {
        var probe_ip: [4]u8 = undefined;
        var suffix_digits = at + 1 < entry.len;
        var probe: usize = at + 1;
        while (probe < entry.len) : (probe += 1) {
            if (entry[probe] < '0' or entry[probe] > '9') suffix_digits = false;
        }
        if (!(suffix_digits and parseIpv4(entry[0..at], &probe_ip))) entry = entry[0..at];
    }
    entry = trimSlice(entry);
    if (entry.len == 0) return false;
    var entry_port: c_int = 0;
    if (entry[0] == '[') {
        var close_at: ?usize = null;
        var i: usize = 1;
        while (i < entry.len) : (i += 1) {
            if (entry[i] == ']') close_at = i;
        }
        const at = close_at orelse return false;
        if (at + 1 < entry.len and entry[at + 1] == ':') {
            var j = at + 2;
            var value: c_int = 0;
            var any = false;
            while (j < entry.len and entry[j] >= '0' and entry[j] <= '9') : (j += 1) {
                value = value * 10 + (entry[j] - '0');
                any = true;
            }
            if (!any or j != entry.len) return false;
            entry_port = value;
        } else if (at + 1 != entry.len) {
            return false;
        }
        entry = entry[1..at];
    } else {
        var colons: usize = 0;
        var last_colon: usize = 0;
        var i: usize = 0;
        while (i < entry.len) : (i += 1) {
            if (entry[i] == ':') {
                colons += 1;
                last_colon = i;
            }
        }
        if (colons == 1) {
            var j = last_colon + 1;
            var value: c_int = 0;
            var any = false;
            while (j < entry.len and entry[j] >= '0' and entry[j] <= '9') : (j += 1) {
                value = value * 10 + (entry[j] - '0');
                any = true;
            }
            if (any and j == entry.len) {
                entry_port = value;
                entry = entry[0..last_colon];
            }
        }
    }
    if (entry_port != 0 and entry_port != port) return false;
    var host = host_in;
    if (host.len > 2 and host[0] == '[' and host[host.len - 1] == ']') host = host[1 .. host.len - 1];
    if (findSub(entry.ptr, entry.len, 0, "/")) |slash| {
        var host_ip: [4]u8 = undefined;
        var net_ip: [4]u8 = undefined;
        if (!parseIpv4(host, &host_ip)) return false;
        if (!parseIpv4(entry[0..slash], &net_ip)) return false;
        var bits: u32 = 0;
        var any = false;
        var j = slash + 1;
        while (j < entry.len and entry[j] >= '0' and entry[j] <= '9') : (j += 1) {
            bits = bits * 10 + (entry[j] - '0');
            any = true;
        }
        if (!any or j != entry.len or bits > 32) return false;
        var k: usize = 0;
        while (k < 4) : (k += 1) {
            const take: u32 = if (bits >= (k + 1) * 8) 8 else if (bits > k * 8) bits - @as(u32, @intCast(k * 8)) else 0;
            const mask: u8 = if (take == 0) 0 else if (take >= 8) 0xff else @intCast((@as(u16, 0xff00) >> @intCast(take)) & 0xff);
            if ((host_ip[k] & mask) != (net_ip[k] & mask)) return false;
        }
        return true;
    }
    if (entry.len > 0 and entry[0] == '.') entry = entry[1..];
    if (entry.len == 0 or host.len < entry.len) return false;
    if (ciEqSlice(host, entry)) return true;
    if (host.len > entry.len and host[host.len - entry.len - 1] == '.') {
        return ciEqSlice(host[host.len - entry.len ..], entry);
    }
    return false;
}

fn noProxyMatches(host: [*:0]const u8, port: c_int) bool {
    const value = envValue(&.{ "no_proxy", "NO_PROXY" }) orelse return false;
    const host_slice = abi.sliceZ(host);
    var start: usize = 0;
    var i: usize = 0;
    while (i <= value.len) : (i += 1) {
        if (i == value.len or value[i] == ',' or value[i] == ' ' or value[i] == '\t') {
            if (i > start and noProxyEntryMatches(value[start..i], host_slice, port)) return true;
            start = i + 1;
        }
    }
    return false;
}

fn hexDigit(ch: u8) ?u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}

fn dupePercentDecoded(s: []const u8) ?[*:0]u8 {
    const mem = c.malloc(s.len + 1) orelse return null;
    const out: [*]u8 = @ptrCast(mem);
    var read: usize = 0;
    var written: usize = 0;
    while (read < s.len) {
        if (s[read] == '%' and read + 2 < s.len) {
            const hi = hexDigit(s[read + 1]);
            const lo = hexDigit(s[read + 2]);
            if (hi != null and lo != null) {
                out[written] = hi.? * 16 + lo.?;
                written += 1;
                read += 3;
                continue;
            }
        }
        out[written] = s[read];
        written += 1;
        read += 1;
    }
    out[written] = 0;
    return @ptrCast(out);
}

fn dupeSliceZ(s: []const u8) ?[*:0]u8 {
    const mem = c.malloc(s.len + 1) orelse return null;
    const out: [*]u8 = @ptrCast(mem);
    if (s.len > 0) _ = c.memcpy(out, s.ptr, s.len);
    out[s.len] = 0;
    return @ptrCast(out);
}

fn base64Encode(data: [*]const u8, len: usize) ?[*:0]u8 {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const out_len = ((len + 2) / 3) * 4;
    const mem = c.malloc(out_len + 1) orelse return null;
    const out: [*]u8 = @ptrCast(mem);
    var i: usize = 0;
    var o: usize = 0;
    while (i < len) {
        const remain = len - i;
        const b0: u32 = data[i];
        const b1: u32 = if (remain > 1) data[i + 1] else 0;
        const b2: u32 = if (remain > 2) data[i + 2] else 0;
        const triple = (b0 << 16) | (b1 << 8) | b2;
        out[o] = alphabet[(triple >> 18) & 63];
        out[o + 1] = alphabet[(triple >> 12) & 63];
        out[o + 2] = if (remain > 1) alphabet[(triple >> 6) & 63] else '=';
        out[o + 3] = if (remain > 2) alphabet[triple & 63] else '=';
        o += 4;
        i += 3;
    }
    out[out_len] = 0;
    return @ptrCast(out);
}

fn parseProxyValue(value_in: []const u8, out: *Proxy) c_int {
    var value = trimSlice(value_in);
    if (value.len == 0) return abi.ERR_INVALID;
    if (findSub(value.ptr, value.len, 0, "://")) |at| {
        const scheme = value[0..at];
        if (!ciEqSlice(scheme, "http")) return abi.ERR_UNSUPPORTED;
        value = value[at + 3 ..];
    }
    var authority_end = value.len;
    var i: usize = 0;
    while (i < value.len) : (i += 1) {
        if (value[i] == '/' or value[i] == '?' or value[i] == '#') {
            authority_end = i;
            break;
        }
    }
    const authority = value[0..authority_end];
    if (authority.len == 0) return abi.ERR_INVALID;
    var hostport = authority;
    var auth: ?[*:0]u8 = null;
    var at_pos: ?usize = null;
    i = 0;
    while (i < authority.len) : (i += 1) {
        if (authority[i] == '@') at_pos = i;
    }
    if (at_pos) |at| {
        const userinfo = authority[0..at];
        hostport = authority[at + 1 ..];
        var colon: ?usize = null;
        i = 0;
        while (i < userinfo.len) : (i += 1) {
            if (userinfo[i] == ':') {
                colon = i;
                break;
            }
        }
        const user_raw = if (colon) |at_colon| userinfo[0..at_colon] else userinfo;
        const pass_raw = if (colon) |at_colon| userinfo[at_colon + 1 ..] else "";
        const user = dupePercentDecoded(user_raw) orelse return abi.ERR_OOM;
        defer c.free(user);
        const pass = dupePercentDecoded(pass_raw) orelse return abi.ERR_OOM;
        defer c.free(pass);
        var plain: abi.Buf = undefined;
        if_buf_init(&plain);
        defer if_buf_free(&plain);
        if (if_buf_append_str(&plain, user) != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_char(&plain, ':') != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_str(&plain, pass) != abi.OK) return abi.ERR_OOM;
        const plain_text: [*:0]const u8 = if_buf_cstr(&plain) orelse "";
        const encoded = base64Encode(plain_text, plain.len) orelse return abi.ERR_OOM;
        defer c.free(encoded);
        var header: abi.Buf = undefined;
        if_buf_init(&header);
        defer if_buf_free(&header);
        if (if_buf_append_str(&header, "Basic ") != abi.OK) return abi.ERR_OOM;
        if (if_buf_append_str(&header, encoded) != abi.OK) return abi.ERR_OOM;
        const header_text: [*:0]const u8 = if_buf_cstr(&header) orelse "";
        auth = dupeSliceZ(abi.sliceZ(header_text)) orelse return abi.ERR_OOM;
    }
    var host_slice: []const u8 = undefined;
    var port: c_int = 8080;
    if (hostport.len > 0 and hostport[0] == '[') {
        var close_at: ?usize = null;
        i = 1;
        while (i < hostport.len) : (i += 1) {
            if (hostport[i] == ']') close_at = i;
        }
        const at = close_at orelse {
            c.free(auth);
            return abi.ERR_INVALID;
        };
        host_slice = hostport[1..at];
        if (at + 1 < hostport.len) {
            if (hostport[at + 1] != ':') {
                c.free(auth);
                return abi.ERR_INVALID;
            }
            const port_slice = hostport[at + 2 ..];
            if (port_slice.len == 0) {
                c.free(auth);
                return abi.ERR_INVALID;
            }
            var value_port: c_int = 0;
            for (port_slice) |ch| {
                if (ch < '0' or ch > '9') {
                    c.free(auth);
                    return abi.ERR_INVALID;
                }
                value_port = value_port * 10 + (ch - '0');
                if (value_port > 65535) {
                    c.free(auth);
                    return abi.ERR_INVALID;
                }
            }
            port = value_port;
        }
    } else {
        var colon: ?usize = null;
        i = 0;
        while (i < hostport.len) : (i += 1) {
            if (hostport[i] == ':') colon = i;
        }
        if (colon) |at| {
            host_slice = hostport[0..at];
            const port_slice = hostport[at + 1 ..];
            if (port_slice.len == 0) {
                c.free(auth);
                return abi.ERR_INVALID;
            }
            var value_port: c_int = 0;
            for (port_slice) |ch| {
                if (ch < '0' or ch > '9') {
                    c.free(auth);
                    return abi.ERR_INVALID;
                }
                value_port = value_port * 10 + (ch - '0');
                if (value_port > 65535) {
                    c.free(auth);
                    return abi.ERR_INVALID;
                }
            }
            port = value_port;
        } else {
            host_slice = hostport;
        }
    }
    if (host_slice.len == 0 or port <= 0) {
        c.free(auth);
        return abi.ERR_INVALID;
    }
    const host = dupeSliceZ(host_slice) orelse {
        c.free(auth);
        return abi.ERR_OOM;
    };
    out.host = host;
    out.port = port;
    out.auth = auth;
    return abi.OK;
}

fn resolveProxy(is_https: bool, host: [*:0]const u8, port: c_int, out: *?Proxy, err: ?[*]u8, errcap: usize) c_int {
    out.* = null;
    if (noProxyMatches(host, port)) return abi.OK;
    const value = if (is_https)
        envValue(&.{ "https_proxy", "HTTPS_PROXY", "http_proxy", "HTTP_PROXY" })
    else
        envValue(&.{ "http_proxy", "HTTP_PROXY" });
    const text = value orelse return abi.OK;
    var proxy: Proxy = undefined;
    const rc = parseProxyValue(text, &proxy);
    if (rc == abi.ERR_UNSUPPORTED) {
        setErr(err, errcap, "unsupported proxy scheme in environment (only http proxies are supported)");
        return rc;
    }
    if (rc != abi.OK) {
        setErr(err, errcap, "invalid proxy configuration in environment");
        return rc;
    }
    out.* = proxy;
    return abi.OK;
}

export fn if_proxy_no_proxy_match(host: ?[*:0]const u8, port: c_int) callconv(.c) bool {
    const h = host orelse return false;
    if (h[0] == 0) return false;
    return noProxyMatches(h, if (port > 0) port else 80);
}

export fn if_proxy_resolve(url: ?[*:0]const u8, host_out: ?[*]u8, host_cap: usize, port_out: ?*c_int, has_auth_out: ?*bool) callconv(.c) c_int {
    const url_ptr = url orelse return abi.ERR_INVALID;
    if (port_out) |p| p.* = 0;
    if (has_auth_out) |a| a.* = false;
    if (host_out) |h| {
        if (host_cap > 0) h[0] = 0;
    }
    const arena = if_arena_new(4096) orelse return abi.ERR_OOM;
    defer if_arena_destroy(arena);
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, url_ptr, &parsed) != abi.OK or parsed.scheme == null or parsed.host == null) return abi.ERR_INVALID;
    const is_https = ciEqZ(parsed.scheme, "https");
    if (!is_https and !ciEqZ(parsed.scheme, "http")) return abi.ERR_UNSUPPORTED;
    const host = parsed.host orelse return abi.ERR_INVALID;
    const port: c_int = if (parsed.port > 0) parsed.port else if (is_https) 443 else 80;
    var proxy: ?Proxy = null;
    const rc = resolveProxy(is_https, host, port, &proxy, null, 0);
    if (rc != abi.OK) return rc;
    if (proxy) |*p| {
        defer freeProxy(p);
        if (host_out) |h| {
            if (host_cap == 0 or c.strlen(p.host) >= host_cap) return abi.ERR_INVALID;
            _ = c.snprintf(h, host_cap, "%s", p.host);
        }
        if (port_out) |port_ptr| port_ptr.* = p.port;
        if (has_auth_out) |a| a.* = p.auth != null;
        return 1;
    }
    return 0;
}

const DnsEntry = struct {
    host: [256]u8 = @splat(0),
    host_len: usize = 0,
    port: c_int = 0,
    family: c_int = 0,
    socktype: c_int = 0,
    protocol: c_int = 0,
    addrlen: u32 = 0,
    addr: [128]u8 align(8) = @splat(0),
    expires: i64 = 0,
    used: u64 = 0,
};
var dns_cache: [256]DnsEntry = @splat(.{});
var dns_lock: u32 = 0;
var dns_seq: u64 = 0;
fn dnsLock() void { while (@atomicRmw(u32, &dns_lock, .Xchg, 1, .acquire) != 0) { spinYield(); } }
fn dnsUnlock() void { @atomicStore(u32, &dns_lock, 0, .release); }
fn dnsLookup(host: [*:0]const u8, port: c_int, out: *DnsEntry) bool {
    const hlen = c.strlen(host);
    if (hlen == 0 or hlen >= 256) return false;
    dnsLock();
    defer dnsUnlock();
    const now = nowUnixNet();
    for (&dns_cache) |*e| {
        if (e.host_len == hlen and e.port == port and e.expires > now and c.strncasecmp(@ptrCast(&e.host), host, hlen) == 0) {
            dns_seq += 1;
            e.used = dns_seq;
            out.* = e.*;
            return true;
        }
    }
    return false;
}
fn dnsStore(host: [*:0]const u8, port: c_int, ai: *AddrInfo, ttl_sec: u32) void {
    const hlen = c.strlen(host);
    if (ttl_sec == 0) return;
    if (hlen == 0 or hlen >= 256 or ai.ai_addr == null or ai.ai_addrlen == 0 or ai.ai_addrlen > 128) return;
    dnsLock();
    defer dnsUnlock();
    var slot: *DnsEntry = &dns_cache[0];
    var oldest: u64 = ~@as(u64, 0);
    for (&dns_cache) |*e| {
        if (e.host_len == hlen and e.port == port and c.strncasecmp(@ptrCast(&e.host), host, hlen) == 0) { slot = e; break; }
        if (e.used < oldest) { oldest = e.used; slot = e; }
    }
    slot.* = .{};
    _ = c.memcpy(&slot.host, host, hlen);
    slot.host_len = hlen;
    slot.port = port;
    slot.family = ai.ai_family;
    slot.socktype = ai.ai_socktype;
    slot.protocol = ai.ai_protocol;
    slot.addrlen = @intCast(ai.ai_addrlen);
    _ = c.memcpy(&slot.addr, ai.ai_addr.?, ai.ai_addrlen);
    slot.expires = nowUnixNet() + @as(i64, @intCast(@min(ttl_sec, 3600)));
    dns_seq += 1;
    slot.used = dns_seq;
}
fn dnsEvict(host: [*:0]const u8, port: c_int) void {
    const hlen = c.strlen(host);
    dnsLock();
    defer dnsUnlock();
    for (&dns_cache) |*e| {
        if (e.host_len == hlen and e.port == port and c.strncasecmp(@ptrCast(&e.host), host, hlen) == 0) e.* = .{};
    }
}
fn connectWithTimeout(fd: Sock, addr: ?*const anyopaque, addrlen: u32, timeout_ms: i64) bool {
    if (timeout_ms <= 0) return false;
    const is_win = comptime builtin.os.tag == .windows;
    var saved_flags: c_int = 0;
    if (comptime !os_sock_known) return false;
    if (is_win) {
        var on: u32 = 1;
        if (ioctlsocket(fd, -2147195266, &on) != 0) return connect(fd, addr, addrlen) == 0;
    } else {
        saved_flags = fcntl(fd, 3);
        if (saved_flags < 0) return connect(fd, addr, addrlen) == 0;
        const nonblock: c_int = sock_nonblock;
        if (fcntl(fd, 4, saved_flags | nonblock) < 0) return connect(fd, addr, addrlen) == 0;
    }
    const restore = struct {
        fn run(f: Sock, flags: c_int) void {
            if (comptime builtin.os.tag == .windows) {
                var off: u32 = 0;
                _ = ioctlsocket(f, -2147195266, &off);
            } else {
                _ = fcntl(f, 4, flags);
            }
        }
    }.run;
    if (connect(fd, addr, addrlen) == 0) {
        restore(fd, saved_flags);
        return true;
    }
    const e = errnoValue();
    const in_progress = e == sock_einprogress;
    if (!in_progress) {
        restore(fd, saved_flags);
        return false;
    }
    var pfd = PollFd{ .fd = fd, .events = 4, .revents = 0 };
    const poll_deadline = nowMonoMsNet() + timeout_ms;
    var prc: c_int = 0;
    while (true) {
        const remain = poll_deadline - nowMonoMsNet();
        if (remain <= 0) break;
        pfd.revents = 0;
        if (fetchCancelled()) break;
        prc = if (is_win) WSAPoll(&pfd, 1, @intCast(@min(remain, 250))) else poll(&pfd, 1, @intCast(@min(remain, 250)));
        if (prc > 0) break;
        if (prc < 0 and errnoValue() != 4) break;
    }
    if (prc <= 0 or (pfd.revents & 0x18) != 0 and (pfd.revents & 4) == 0) {
        restore(fd, saved_flags);
        return false;
    }
    var so_err: c_int = 0;
    var so_len: u32 = @sizeOf(c_int);
    const sol: c_int = sol_socket_c;
    const so_error: c_int = so_error_c;
    if (getsockopt(fd, sol, so_error, &so_err, &so_len) != 0 or so_err != 0) {
        restore(fd, saved_flags);
        return false;
    }
    restore(fd, saved_flags);
    return true;
}

fn sockSetNonblock(fd: Sock, saved: *c_int) bool {
    if (comptime !os_sock_known) return false;
    if (comptime builtin.os.tag == .windows) {
        var on: u32 = 1;
        return ioctlsocket(fd, -2147195266, &on) == 0;
    }
    const flags = fcntl(fd, 3);
    if (flags < 0) return false;
    saved.* = flags;
    const nonblock: c_int = sock_nonblock;
    return fcntl(fd, 4, flags | nonblock) >= 0;
}
fn sockRestoreBlocking(fd: Sock, saved: c_int) void {
    if (comptime builtin.os.tag == .windows) {
        var off: u32 = 0;
        _ = ioctlsocket(fd, -2147195266, &off);
    } else {
        _ = fcntl(fd, 4, saved);
    }
}
fn sockConnectInProgress() bool {
    return errnoValue() == sock_einprogress;
}
fn sockConnectError(fd: Sock) bool {
    var so_err: c_int = 0;
    var so_len: u32 = @sizeOf(c_int);
    return getsockopt(fd, sol_socket_c, so_error_c, &so_err, &so_len) != 0 or so_err != 0;
}
fn sockSetRecvTimeoutMs(fd: Sock, timeout_ms: u32) void {
    if (comptime builtin.os.tag == .windows) {
        var v: u32 = timeout_ms;
        _ = setsockopt(fd, 0xffff, 0x1006, &v, @sizeOf(u32));
    } else {
        var tv: Timeval = .{ .sec = @intCast(timeout_ms / 1000), .usec = @intCast((timeout_ms % 1000) * 1000) };
        _ = setsockopt(fd, sol_socket_c, so_rcvtimeo_c, &tv, @sizeOf(Timeval));
    }
}
fn sockSetTimeouts15(fd: Sock) void {
    if (comptime builtin.os.tag == .windows) {
        var timeout_ms: u32 = 15000;
        _ = setsockopt(fd, 0xffff, 0x1006, &timeout_ms, @sizeOf(u32));
        _ = setsockopt(fd, 0xffff, 0x1005, &timeout_ms, @sizeOf(u32));
    } else {
        var tv: Timeval = .{ .sec = 15, .usec = 0 };
        const sol_socket: c_int = sol_socket_c;
        const rcvtimeo: c_int = so_rcvtimeo_c;
        const sndtimeo: c_int = so_sndtimeo_c;
        _ = setsockopt(fd, sol_socket, rcvtimeo, &tv, @sizeOf(Timeval));
        _ = setsockopt(fd, sol_socket, sndtimeo, &tv, @sizeOf(Timeval));
    }
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) {
        var on: c_int = 1;
        _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int));
    }
}
const DnsJob = struct {
    host: [*:0]u8,
    port_text: [16]u8 = @splat(0),
    hints: AddrInfo = undefined,
    results: ?*AddrInfo = null,
    rc: c_int = -1,
    state: u32 = 0,
};
var dns_running: i32 = 0;
fn dnsJobRun(job: *DnsJob) void {
    job.rc = getaddrinfo(job.host, @ptrCast(&job.port_text), &job.hints, &job.results);
    const abandoned = @atomicRmw(u32, &job.state, .Xchg, 1, .acq_rel) == 2;
    _ = @atomicRmw(i32, &dns_running, .Sub, 1, .acq_rel);
    if (abandoned) {
        freeaddrinfo(job.results);
        c.free(job.host);
        c.free(job);
    }
}
fn dnsJobThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    dnsJobRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn dnsJobThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    dnsJobRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}
fn resolveSystemWithDeadline(host: [*:0]const u8, port: c_int, timeout_ms: i64) ?*AddrInfo {
    if (timeout_ms <= 0) return null;
    const slot_deadline = nowMonoMsNet() + timeout_ms;
    while (true) {
        if (@atomicRmw(i32, &dns_running, .Add, 1, .acq_rel) < 4) break;
        _ = @atomicRmw(i32, &dns_running, .Sub, 1, .acq_rel);
        if (nowMonoMsNet() >= slot_deadline or fetchCancelled()) return null;
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 5000000 };
        _ = nanosleep(&ts, null);
    }
    if (nowMonoMsNet() >= slot_deadline or fetchCancelled()) {
        _ = @atomicRmw(i32, &dns_running, .Sub, 1, .acq_rel);
        return null;
    }
    const job_mem = c.malloc(@sizeOf(DnsJob)) orelse {
        _ = @atomicRmw(i32, &dns_running, .Sub, 1, .acq_rel);
        return null;
    };
    const job: *DnsJob = @ptrCast(@alignCast(job_mem));
    job.* = .{ .host = abi.dupeZ(host) orelse {
        c.free(job);
        _ = @atomicRmw(i32, &dns_running, .Sub, 1, .acq_rel);
        return null;
    } };
    _ = c.snprintf(&job.port_text, job.port_text.len, "%d", port);
    _ = c.memset(&job.hints, 0, @sizeOf(AddrInfo));
    job.hints.ai_family = 0;
    job.hints.ai_socktype = 1;
    var spawned = false;
    var spawn_attempt: usize = 0;
    while (spawn_attempt < 2 and !spawned) : (spawn_attempt += 1) {
        if (spawn_attempt > 0) {
            if (nowMonoMsNet() + 10 >= slot_deadline) break;
            var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 10000000 };
            _ = nanosleep(&ts, null);
        }
        if (comptime builtin.os.tag == .windows) {
            if (CreateThread(null, 0, dnsJobThreadWin, job, 0, null)) |handle| {
                _ = CloseHandle(handle);
                spawned = true;
            }
        } else {
            var thread: usize = 0;
            if (pthread_create(&thread, null, dnsJobThread, job) == 0) {
                _ = pthread_detach(thread);
                spawned = true;
            }
        }
    }
    if (!spawned) {
        _ = @atomicRmw(i32, &dns_running, .Sub, 1, .acq_rel);
        c.free(job.host);
        c.free(job);
        return null;
    }
    const deadline = slot_deadline;
    while (nowMonoMsNet() < deadline and !fetchCancelled()) {
        if (@atomicLoad(u32, &job.state, .acquire) == 1) {
            const results = job.results;
            const rc = job.rc;
            c.free(job.host);
            c.free(job);
            return if (rc == 0) results else null;
        }
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 2000000 };
        _ = nanosleep(&ts, null);
    }
    if (@atomicRmw(u32, &job.state, .Xchg, 2, .acq_rel) == 1) {
        const results = job.results;
        const rc = job.rc;
        c.free(job.host);
        c.free(job);
        return if (rc == 0) results else null;
    }
    return null;
}

extern "c" fn fgets(buf: [*]u8, size: c_int, stream: *anyopaque) ?[*]u8;
extern "c" fn sendto(fd: Sock, data: [*]const u8, len: usize, flags: c_int, addr: *const anyopaque, addr_len: u32) isize;
extern "c" fn recvfrom(fd: Sock, data: [*]u8, len: usize, flags: c_int, addr: ?*anyopaque, addr_len: ?*u32) isize;
const DnsAddr = struct { is_v6: bool = false, bytes: [16]u8 = @splat(0) };
var dns_id_counter: u32 = 0;
threadlocal var in_doh_resolve: bool = false;
fn dnsNextId() u16 {
    const n = @atomicRmw(u32, &dns_id_counter, .Add, 0x9e37, .acq_rel);
    return @truncate(n ^ @as(u32, @truncate(@as(u64, @bitCast(nowMonoMsNet())))));
}
fn dnsValidHost(host: []const u8) bool {
    if (host.len == 0 or host.len > 253) return false;
    var label_len: usize = 0;
    for (host) |ch| {
        if (ch == '.') {
            if (label_len == 0 or label_len > 63) return false;
            label_len = 0;
        } else if ((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_') {
            label_len += 1;
        } else return false;
    }
    return label_len > 0 and label_len <= 63;
}
fn dnsBuildQuery(host: []const u8, qtype: u16, id: u16, out: [*]u8, cap: usize) usize {
    var name = host;
    if (name.len > 0 and name[name.len - 1] == '.') name = name[0 .. name.len - 1];
    if (!dnsValidHost(name)) return 0;
    const need = 12 + name.len + 2 + 4 + 11;
    if (need > cap) return 0;
    out[0] = @truncate(id >> 8);
    out[1] = @truncate(id);
    out[2] = 0x01;
    out[3] = 0x00;
    out[4] = 0;
    out[5] = 1;
    out[6] = 0;
    out[7] = 0;
    out[8] = 0;
    out[9] = 0;
    out[10] = 0;
    out[11] = 1;
    var pos: usize = 12;
    var start: usize = 0;
    while (start < name.len) {
        var end = start;
        while (end < name.len and name[end] != '.') end += 1;
        out[pos] = @intCast(end - start);
        pos += 1;
        _ = c.memcpy(out + pos, name[start..end].ptr, end - start);
        pos += end - start;
        start = end + 1;
    }
    out[pos] = 0;
    pos += 1;
    out[pos] = @truncate(qtype >> 8);
    out[pos + 1] = @truncate(qtype);
    out[pos + 2] = 0;
    out[pos + 3] = 1;
    pos += 4;
    out[pos] = 0;
    out[pos + 1] = 0;
    out[pos + 2] = 41;
    out[pos + 3] = 0x04;
    out[pos + 4] = 0xd0;
    out[pos + 5] = 0;
    out[pos + 6] = 0;
    out[pos + 7] = 0;
    out[pos + 8] = 0x80;
    out[pos + 9] = 0;
    out[pos + 10] = 0;
    pos += 11;
    return pos;
}
fn dnsSkipName(msg: [*]const u8, len: usize, pos_in: usize) ?usize {
    var pos = pos_in;
    var jumps: usize = 0;
    while (true) {
        if (pos >= len) return null;
        const label_len = msg[pos];
        if (label_len == 0) return pos + 1;
        if (label_len & 0xc0 == 0xc0) {
            if (pos + 2 > len) return null;
            const target = (@as(usize, label_len & 0x3f) << 8) | msg[pos + 1];
            if (target >= len) return null;
            jumps += 1;
            if (jumps > 16) return null;
            return pos + 2;
        }
        if (label_len & 0xc0 != 0) return null;
        pos += 1 + label_len;
        if (pos > len) return null;
    }
}
fn dnsReadName(msg: [*]const u8, len: usize, pos_in: usize, out: [*]u8, cap: usize) ?usize {
    var pos = pos_in;
    var out_len: usize = 0;
    var jumps: usize = 0;
    while (true) {
        if (pos >= len) return null;
        const label_len = msg[pos];
        if (label_len == 0) break;
        if (label_len & 0xc0 == 0xc0) {
            if (pos + 2 > len) return null;
            pos = (@as(usize, label_len & 0x3f) << 8) | msg[pos + 1];
            jumps += 1;
            if (jumps > 16) return null;
            continue;
        }
        if (label_len & 0xc0 != 0) return null;
        if (pos + 1 + label_len > len) return null;
        if (out_len > 0) {
            if (out_len + 1 >= cap) return null;
            out[out_len] = '.';
            out_len += 1;
        }
        if (out_len + label_len >= cap) return null;
        _ = c.memcpy(out + out_len, msg + pos + 1, label_len);
        out_len += label_len;
        pos += 1 + label_len;
    }
    if (out_len >= cap) return null;
    out[out_len] = 0;
    return out_len;
}
fn ciContainsZ(haystack: [*:0]const u8, needle: []const u8) bool {
    const text = abi.sliceZ(haystack);
    if (needle.len == 0 or text.len < needle.len) return needle.len == 0;
    for (0..text.len - needle.len + 1) |i| {
        if (ciEqSlice(text[i .. i + needle.len], needle)) return true;
    }
    return false;
}
const DnsMeta = struct {
    ttl: ?u32 = null,
    ad: bool = false,
    truncated: bool = false,
    rcode: u8 = 0,
    negative_ttl: ?u32 = null,
    svcb_priority: u16 = 0,
    svcb_port: u16 = 0,
    svcb_target: [256]u8 = @splat(0),
    svcb_alpn: [128]u8 = @splat(0),
    svcb_has_ech: bool = false,
    svcb_ech: [2048]u8 = @splat(0),
    svcb_ech_len: usize = 0,
    svcb_seen: bool = false,
    svcb_ipv4hint: [16][4]u8 = @splat(@splat(0)),
    svcb_ipv4hint_count: usize = 0,
    svcb_ipv6hint: [8][16]u8 = @splat(@splat(0)),
    svcb_ipv6hint_count: usize = 0,
    svcb_alt_seen: bool = false,
    svcb_alt_priority: u16 = 0,
    svcb_alt_port: u16 = 0,
    svcb_alt_target: [256]u8 = @splat(0),
    svcb_alt_alpn: [128]u8 = @splat(0),
    svcb_alias: [256]u8 = @splat(0),
    svcb_alias_seen: bool = false,
};
fn dnsParseAnswers(msg: [*]const u8, len: usize, expect_id: ?u16, expect_host: []const u8, expect_qtype: u16, addrs: *[32]DnsAddr, addr_count: *usize, cname_out: [*]u8, cname_cap: usize, meta: *DnsMeta) bool {
    if (len < 12) return false;
    const id = (@as(u16, msg[0]) << 8) | msg[1];
    if (expect_id) |eid| {
        if (id != eid) return false;
    }
    if (msg[2] & 0x80 == 0) return false;
    if ((msg[2] >> 3) & 0x0f != 0) return false;
    meta.rcode = msg[3] & 0x0f;
    if (meta.rcode != 0 and meta.rcode != 3) return false;
    meta.ad = msg[3] & 0x20 != 0;
    if (msg[2] & 0x02 != 0) {
        meta.truncated = true;
        return false;
    }
    if (c.getenv("IF_DNSSEC_REQUIRE")) |v| {
        if (ciEqSlice(trimSlice(abi.sliceZ(v)), "1") and !meta.ad) return false;
    }
    const qd = (@as(usize, msg[4]) << 8) | msg[5];
    const an = (@as(usize, msg[6]) << 8) | msg[7];
    if (qd != 1 or an > 256) return false;
    var pos: usize = 12;
    var qname: [256]u8 = undefined;
    const qname_len = dnsReadName(msg, len, pos, &qname, qname.len) orelse return false;
    var expect = expect_host;
    if (expect.len > 0 and expect[expect.len - 1] == '.') expect = expect[0 .. expect.len - 1];
    if (!ciEqSlice(qname[0..qname_len], expect)) return false;
    pos = dnsSkipName(msg, len, pos) orelse return false;
    if (pos + 4 > len) return false;
    const qtype = (@as(u16, msg[pos]) << 8) | msg[pos + 1];
    const qclass = (@as(u16, msg[pos + 2]) << 8) | msg[pos + 3];
    if (qtype != expect_qtype or qclass != 1) return false;
    pos += 4;
    var owner_expect: [256]u8 = @splat(0);
    if (expect.len >= owner_expect.len) return false;
    _ = c.memcpy(&owner_expect, expect.ptr, expect.len);
    var ai: usize = 0;
    while (ai < an) : (ai += 1) {
        var owner: [256]u8 = undefined;
        const owner_len = dnsReadName(msg, len, pos, &owner, owner.len) orelse return false;
        pos = dnsSkipName(msg, len, pos) orelse return false;
        if (pos + 10 > len) return false;
        const rtype = (@as(u16, msg[pos]) << 8) | msg[pos + 1];
        const rclass = (@as(u16, msg[pos + 2]) << 8) | msg[pos + 3];
        const ttl = (@as(u32, msg[pos + 4]) << 24) | (@as(u32, msg[pos + 5]) << 16) | (@as(u32, msg[pos + 6]) << 8) | msg[pos + 7];
        const rdlen = (@as(usize, msg[pos + 8]) << 8) | msg[pos + 9];
        pos += 10;
        if (pos + rdlen > len) return false;
        const owner_ok = ciEqSlice(owner[0..owner_len], abi.sliceZ(@as([*:0]const u8, @ptrCast(&owner_expect))));
        if (rclass == 1 and owner_ok and rtype == 1 and expect_qtype == 1 and rdlen == 4 and addr_count.* < addrs.len) {
            var entry = DnsAddr{};
            _ = c.memcpy(&entry.bytes, msg + pos, 4);
            addrs[addr_count.*] = entry;
            addr_count.* += 1;
            if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
        } else if (rclass == 1 and owner_ok and rtype == 28 and expect_qtype == 28 and rdlen == 16 and addr_count.* < addrs.len) {
            var entry = DnsAddr{ .is_v6 = true };
            _ = c.memcpy(&entry.bytes, msg + pos, 16);
            addrs[addr_count.*] = entry;
            addr_count.* += 1;
            if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
        } else if (rclass == 1 and owner_ok and rtype == 5) {
            var target: [256]u8 = @splat(0);
            if (dnsReadName(msg, len, pos, &target, target.len) != null) {
                if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
                if (cname_cap > 0 and cname_out[0] == 0 and c.strlen(@as([*:0]const u8, @ptrCast(&target))) < cname_cap) {
                    _ = c.snprintf(cname_out, cname_cap, "%s", @as([*:0]const u8, @ptrCast(&target)));
                }
                owner_expect = target;
            }
        }
        if (rclass == 1 and owner_ok and rtype == 65 and expect_qtype == 65 and rdlen >= 3) {
            const cand_priority = (@as(u16, msg[pos]) << 8) | msg[pos + 1];
            const rend = pos + rdlen;
            var tp = pos + 2;
            var target: [256]u8 = @splat(0);
            var target_len: usize = 0;
            var target_ok = true;
            while (true) {
                if (tp >= rend) {
                    target_ok = false;
                    break;
                }
                const label_len = msg[tp];
                if (label_len == 0) {
                    tp += 1;
                    break;
                }
                if (label_len > 63 or tp + 1 + label_len > rend) {
                    target_ok = false;
                    break;
                }
                if (target_len > 0) {
                    if (target_len + 1 >= target.len) {
                        target_ok = false;
                        break;
                    }
                    target[target_len] = '.';
                    target_len += 1;
                }
                if (target_len + label_len >= target.len) {
                    target_ok = false;
                    break;
                }
                for (msg[tp + 1 .. tp + 1 + label_len]) |ch| {
                    if (!((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-' or ch == '_')) target_ok = false;
                }
                if (!target_ok) break;
                _ = c.memcpy(target[target_len..].ptr, msg + tp + 1, label_len);
                target_len += label_len;
                tp += 1 + label_len;
            }
            if (target_ok and target_len == 0 and cand_priority == 0) target_ok = false;
            if (target_ok and target_len == 0 and cand_priority != 0) {
                _ = c.memcpy(&target, expect.ptr, @min(expect.len, target.len - 1));
                target_len = @min(expect.len, target.len - 1);
            }
            var cand_alpn: [128]u8 = @splat(0);
            var cand_port: u16 = 0;
            var cand_ech = false;
            var cand_no_default_alpn = false;
            var cand_ech_bytes: [2048]u8 = @splat(0);
            var cand_ech_len: usize = 0;
            var cand_ipv4hint: [16][4]u8 = @splat(@splat(0));
            var cand_ipv4hint_count: usize = 0;
            var cand_ipv6hint: [8][16]u8 = @splat(@splat(0));
            var cand_ipv6hint_count: usize = 0;
            var mandatory_mask: u16 = 0;
            var present_mask: u16 = 0;
            var params_ok = target_ok;
            if (cand_priority == 0 and tp != rend) params_ok = false;
            var pp = tp;
            var last_key: i64 = -1;
            while (params_ok and pp < rend) {
                if (pp + 4 > rend) {
                    params_ok = false;
                    break;
                }
                const key = (@as(usize, msg[pp]) << 8) | msg[pp + 1];
                const vlen = (@as(usize, msg[pp + 2]) << 8) | msg[pp + 3];
                pp += 4;
                if (pp + vlen > rend or @as(i64, @intCast(key)) <= last_key) {
                    params_ok = false;
                    break;
                }
                last_key = @intCast(key);
                if (key >= 1 and key <= 7) present_mask |= @as(u16, 1) << @intCast(key);
                if (key == 0) {
                    if (vlen == 0 or vlen % 2 != 0) {
                        params_ok = false;
                    } else {
                        var mp = pp;
                        var last_mandatory: i64 = -1;
                        while (mp < pp + vlen) : (mp += 2) {
                            const mk = (@as(usize, msg[mp]) << 8) | msg[mp + 1];
                            if (@as(i64, @intCast(mk)) <= last_mandatory or mk == 0 or mk > 7) params_ok = false;
                            if (mk >= 1 and mk <= 7) mandatory_mask |= @as(u16, 1) << @intCast(mk);
                            last_mandatory = @intCast(mk);
                        }
                    }
                } else if (key == 1) {
                    var ap = pp;
                    var out_len: usize = 0;
                    if (vlen == 0) params_ok = false;
                    while (params_ok and ap < pp + vlen) {
                        const id_len = msg[ap];
                        ap += 1;
                        if (id_len == 0 or ap + id_len > pp + vlen) {
                            params_ok = false;
                            break;
                        }
                        for (msg[ap .. ap + id_len]) |ch| {
                            if (ch <= 0x20 or ch == 0x7f or ch == ',') params_ok = false;
                        }
                        if (!params_ok) break;
                        const need = id_len + @as(usize, if (out_len > 0) 1 else 0);
                        if (out_len + need >= cand_alpn.len) {
                            params_ok = false;
                            break;
                        }
                        if (out_len > 0) {
                            cand_alpn[out_len] = ',';
                            out_len += 1;
                        }
                        _ = c.memcpy(cand_alpn[out_len..].ptr, msg + ap, id_len);
                        out_len += id_len;
                        ap += id_len;
                    }
                    cand_alpn[out_len] = 0;
                } else if (key == 2) {
                    if (vlen != 0) params_ok = false;
                    cand_no_default_alpn = true;
                } else if (key == 3) {
                    if (vlen != 2) {
                        params_ok = false;
                    } else {
                        cand_port = (@as(u16, msg[pp]) << 8) | msg[pp + 1];
                        if (cand_port == 0) params_ok = false;
                    }
                } else if (key == 4) {
                    if (vlen == 0 or vlen % 4 != 0) {
                        params_ok = false;
                    } else {
                        var hp = pp;
                        while (hp + 4 <= pp + vlen and cand_ipv4hint_count < cand_ipv4hint.len) : (hp += 4) {
                            _ = c.memcpy(&cand_ipv4hint[cand_ipv4hint_count], msg + hp, 4);
                            cand_ipv4hint_count += 1;
                        }
                    }
                } else if (key == 5) {
                    if (vlen < 6 or vlen > cand_ech_bytes.len) {
                        params_ok = false;
                    } else if (((@as(usize, msg[pp]) << 8) | msg[pp + 1]) != vlen - 2) {
                        params_ok = false;
                    } else if (blk: {
                        var ep: usize = 2;
                        var configs: usize = 0;
                        var framing_ok = true;
                        while (ep < vlen) {
                            if (ep + 4 > vlen) {
                                framing_ok = false;
                                break;
                            }
                            const cfg_version = (@as(usize, msg[pp + ep]) << 8) | msg[pp + ep + 1];
                            if (cfg_version != 0xfe0d) framing_ok = false;
                            const cfg_len = (@as(usize, msg[pp + ep + 2]) << 8) | msg[pp + ep + 3];
                            ep += 4 + cfg_len;
                            configs += 1;
                            if (ep > vlen) framing_ok = false;
                        }
                        break :blk !framing_ok or ep != vlen or configs == 0;
                    }) {
                        params_ok = false;
                    } else {
                        cand_ech = true;
                        _ = c.memcpy(&cand_ech_bytes, msg + pp, vlen);
                        cand_ech_len = vlen;
                    }
                } else if (key == 6) {
                    if (vlen == 0 or vlen % 16 != 0) {
                        params_ok = false;
                    } else {
                        var hp = pp;
                        while (hp + 16 <= pp + vlen and cand_ipv6hint_count < cand_ipv6hint.len) : (hp += 16) {
                            _ = c.memcpy(&cand_ipv6hint[cand_ipv6hint_count], msg + hp, 16);
                            cand_ipv6hint_count += 1;
                        }
                    }
                } else if (key == 7) {
                    if (vlen == 0) params_ok = false;
                }
                pp += vlen;
            }
            if (mandatory_mask & ~present_mask != 0) params_ok = false;
            if (mandatory_mask & ((@as(u16, 1) << 2) | (@as(u16, 1) << 7)) != 0) params_ok = false;
            if (cand_no_default_alpn and cand_alpn[0] == 0) params_ok = false;
            if (params_ok and pp == rend and cand_priority == 0) {
                if (!meta.svcb_alias_seen and target_len > 0) {
                    meta.svcb_alias = target;
                    meta.svcb_alias_seen = true;
                    if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
                }
            } else if (params_ok and pp == rend and cand_priority > 0 and (!meta.svcb_seen or cand_priority < meta.svcb_priority)) {
                if (meta.svcb_seen and (!meta.svcb_alt_seen or meta.svcb_priority < meta.svcb_alt_priority)) {
                    meta.svcb_alt_seen = true;
                    meta.svcb_alt_priority = meta.svcb_priority;
                    meta.svcb_alt_port = meta.svcb_port;
                    meta.svcb_alt_target = meta.svcb_target;
                    meta.svcb_alt_alpn = meta.svcb_alpn;
                }
                meta.svcb_seen = true;
                meta.svcb_priority = cand_priority;
                meta.svcb_target = target;
                meta.svcb_alpn = cand_alpn;
                meta.svcb_port = cand_port;
                meta.svcb_has_ech = cand_ech and cand_ech_len > 0;
                meta.svcb_ech = cand_ech_bytes;
                meta.svcb_ech_len = cand_ech_len;
                meta.svcb_ipv4hint = cand_ipv4hint;
                meta.svcb_ipv4hint_count = cand_ipv4hint_count;
                meta.svcb_ipv6hint = cand_ipv6hint;
                meta.svcb_ipv6hint_count = cand_ipv6hint_count;
                if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
            } else if (params_ok and pp == rend and cand_priority > 0 and meta.svcb_seen and cand_priority >= meta.svcb_priority and (!meta.svcb_alt_seen or cand_priority < meta.svcb_alt_priority) and !ciEqSlice(target[0..target_len], abi.sliceZ(@as([*:0]const u8, @ptrCast(&meta.svcb_target))))) {
                meta.svcb_alt_seen = true;
                meta.svcb_alt_priority = cand_priority;
                meta.svcb_alt_port = cand_port;
                meta.svcb_alt_target = target;
                meta.svcb_alt_alpn = cand_alpn;
            }
        }
        pos += rdlen;
    }
    if (meta.rcode == 3 or addr_count.* == 0) {
        const ns = (@as(usize, msg[8]) << 8) | msg[9];
        var ai2: usize = 0;
        while (ai2 < ns and ai2 < 64) : (ai2 += 1) {
            var soa_owner: [256]u8 = undefined;
            const soa_owner_len = dnsReadName(msg, len, pos, &soa_owner, soa_owner.len) orelse break;
            pos = dnsSkipName(msg, len, pos) orelse break;
            if (pos + 10 > len) break;
            const rtype = (@as(u16, msg[pos]) << 8) | msg[pos + 1];
            const soa_rclass = (@as(u16, msg[pos + 2]) << 8) | msg[pos + 3];
            const soa_owner_text = soa_owner[0..soa_owner_len];
            const soa_owner_ok = ciEqSlice(soa_owner_text, expect) or (expect.len > soa_owner_text.len + 1 and expect[expect.len - soa_owner_text.len - 1] == '.' and ciEqSlice(expect[expect.len - soa_owner_text.len ..], soa_owner_text));
            const ttl = (@as(u32, msg[pos + 4]) << 24) | (@as(u32, msg[pos + 5]) << 16) | (@as(u32, msg[pos + 6]) << 8) | msg[pos + 7];
            const rdlen = (@as(usize, msg[pos + 8]) << 8) | msg[pos + 9];
            pos += 10;
            if (pos + rdlen > len) break;
            if (rtype == 6 and soa_rclass == 1 and soa_owner_ok) {
                var rp = dnsSkipName(msg, len, pos) orelse break;
                rp = dnsSkipName(msg, len, rp) orelse break;
                if (rp + 20 <= pos + rdlen) {
                    const minimum = (@as(u32, msg[rp + 16]) << 24) | (@as(u32, msg[rp + 17]) << 16) | (@as(u32, msg[rp + 18]) << 8) | msg[rp + 19];
                    meta.negative_ttl = @min(@min(ttl, minimum), 300);
                }
            }
            pos += rdlen;
        }
    }
    return true;
}
fn parseIpv6Text(text: []const u8, out: *[16]u8) bool {
    out.* = @splat(0);
    var groups: [8]u16 = @splat(0);
    var group_count: usize = 0;
    var double_at: ?usize = null;
    var i: usize = 0;
    if (text.len >= 2 and text[0] == ':' and text[1] == ':') {
        double_at = 0;
        i = 2;
        if (i == text.len) return true;
    }
    while (i < text.len) {
        if (group_count >= 8) return false;
        var value: u32 = 0;
        var digits: usize = 0;
        while (i < text.len and text[i] != ':' and text[i] != '.') : (i += 1) {
            const ch = text[i];
            var v: u32 = 0;
            if (ch >= '0' and ch <= '9') {
                v = ch - '0';
            } else if (ch >= 'a' and ch <= 'f') {
                v = ch - 'a' + 10;
            } else if (ch >= 'A' and ch <= 'F') {
                v = ch - 'A' + 10;
            } else return false;
            value = value * 16 + v;
            digits += 1;
            if (digits > 4 or value > 0xffff) return false;
        }
        if (digits == 0) return false;
        if (i < text.len and text[i] == '.') {
            var v4: [4]u8 = undefined;
            var start = i;
            while (start > 0 and text[start - 1] != ':') start -= 1;
            if (!parseIpv4(text[start..], &v4)) return false;
            if (group_count > 6) return false;
            groups[group_count] = (@as(u16, v4[0]) << 8) | v4[1];
            groups[group_count + 1] = (@as(u16, v4[2]) << 8) | v4[3];
            group_count += 2;
            i = text.len;
            break;
        }
        groups[group_count] = @intCast(value);
        group_count += 1;
        if (i < text.len) {
            if (text[i] != ':') return false;
            if (i + 1 < text.len and text[i + 1] == ':') {
                if (double_at != null) return false;
                double_at = group_count;
                i += 2;
                if (i == text.len) break;
            } else {
                i += 1;
                if (i == text.len) return false;
            }
        }
    }
    if (double_at) |at| {
        if (group_count >= 8) return false;
        var final_groups: [8]u16 = @splat(0);
        for (0..at) |gi| final_groups[gi] = groups[gi];
        const tail = group_count - at;
        for (0..tail) |gi| final_groups[8 - tail + gi] = groups[at + gi];
        groups = final_groups;
    } else if (group_count != 8) return false;
    for (0..8) |gi| {
        out[gi * 2] = @truncate(groups[gi] >> 8);
        out[gi * 2 + 1] = @truncate(groups[gi]);
    }
    return true;
}
fn dnsSockaddr(addr: *const DnsAddr, port: c_int, out: *[28]u8) u32 {
    out.* = @splat(0);
    const is_apple = comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos;
    const family: u16 = if (addr.is_v6) (if (builtin.os.tag == .windows) 23 else if (is_apple) 30 else 10) else 2;
    const addr_len: u32 = if (addr.is_v6) 28 else 16;
    if (is_apple) {
        out[0] = @intCast(addr_len);
        out[1] = @truncate(family);
    } else {
        out[0] = @truncate(family);
        out[1] = @truncate(family >> 8);
    }
    out[2] = @truncate(@as(u32, @intCast(port)) >> 8);
    out[3] = @truncate(@as(u32, @intCast(port)));
    if (addr.is_v6) {
        _ = c.memcpy(out[8..].ptr, &addr.bytes, 16);
    } else {
        _ = c.memcpy(out[4..].ptr, &addr.bytes, 4);
    }
    return addr_len;
}
fn dnsParseServer(text_in: []const u8, out: *DnsAddr, port_out: *c_int) bool {
    var text = trimSlice(text_in);
    port_out.* = 53;
    if (text.len > 0 and text[0] == '[') {
        const close_at = findSub(text.ptr, text.len, 0, "]") orelse return false;
        var v6: [16]u8 = undefined;
        if (!parseIpv6Text(text[1..close_at], &v6)) return false;
        out.* = .{ .is_v6 = true, .bytes = v6 };
        if (close_at + 1 < text.len) {
            if (text[close_at + 1] != ':') return false;
            const p = c.strtol(@ptrCast(text[close_at + 2 ..].ptr), null, 10);
            if (p <= 0 or p > 65535) return false;
            port_out.* = @intCast(p);
        }
        return true;
    }
    if (findSub(text.ptr, text.len, 0, ":")) |colon| {
        var v6: [16]u8 = undefined;
        if (parseIpv6Text(text, &v6)) {
            out.* = .{ .is_v6 = true, .bytes = v6 };
            return true;
        }
        const p = c.strtol(@ptrCast(text[colon + 1 ..].ptr), null, 10);
        if (p <= 0 or p > 65535) return false;
        port_out.* = @intCast(p);
        text = text[0..colon];
    }
    var v4: [4]u8 = undefined;
    if (!parseIpv4(text, &v4)) return false;
    out.* = .{};
    _ = c.memcpy(&out.bytes, &v4, 4);
    return true;
}

fn dnsRecvExact(fd: Sock, buf: [*]u8, len: usize, deadline: i64) bool {
    var got: usize = 0;
    while (got < len) {
        const left = deadline - nowMonoMsNet();
        if (left <= 0 or fetchCancelled()) return false;
        var pfd = PollFd{ .fd = fd, .events = 1, .revents = 0 };
        const prc = if (comptime builtin.os.tag == .windows) WSAPoll(&pfd, 1, @intCast(@min(left, 250))) else poll(&pfd, 1, @intCast(@min(left, 250)));
        if (prc < 0 and isInterrupted()) continue;
        if (prc == 0) continue;
        if (prc < 0) return false;
        const n = recv(fd, buf + got, len - got, 0);
        if (n < 0 and isInterrupted()) continue;
        if (n <= 0) return false;
        got += @intCast(n);
    }
    return true;
}
fn dnsMergeSvcb(meta: *DnsMeta, parse_meta: *const DnsMeta) void {
    if (parse_meta.svcb_alias_seen and !meta.svcb_alias_seen) {
        meta.svcb_alias = parse_meta.svcb_alias;
        meta.svcb_alias_seen = true;
    }
    if (!parse_meta.svcb_seen) return;
    if (meta.svcb_seen and parse_meta.svcb_priority > meta.svcb_priority) {
        if ((!meta.svcb_alt_seen or parse_meta.svcb_priority < meta.svcb_alt_priority) and !ciEqSlice(abi.sliceZ(@as([*:0]const u8, @ptrCast(&parse_meta.svcb_target))), abi.sliceZ(@as([*:0]const u8, @ptrCast(&meta.svcb_target))))) {
            meta.svcb_alt_seen = true;
            meta.svcb_alt_priority = parse_meta.svcb_priority;
            meta.svcb_alt_port = parse_meta.svcb_port;
            meta.svcb_alt_target = parse_meta.svcb_target;
            meta.svcb_alt_alpn = parse_meta.svcb_alpn;
        }
        return;
    }
    if (meta.svcb_seen and parse_meta.svcb_priority == meta.svcb_priority) {
        if ((!meta.svcb_alt_seen or parse_meta.svcb_priority < meta.svcb_alt_priority) and !ciEqSlice(abi.sliceZ(@as([*:0]const u8, @ptrCast(&parse_meta.svcb_target))), abi.sliceZ(@as([*:0]const u8, @ptrCast(&meta.svcb_target))))) {
            meta.svcb_alt_seen = true;
            meta.svcb_alt_priority = parse_meta.svcb_priority;
            meta.svcb_alt_port = parse_meta.svcb_port;
            meta.svcb_alt_target = parse_meta.svcb_target;
            meta.svcb_alt_alpn = parse_meta.svcb_alpn;
        }
        return;
    }
    if (meta.svcb_seen and (!meta.svcb_alt_seen or meta.svcb_priority < meta.svcb_alt_priority)) {
        meta.svcb_alt_seen = true;
        meta.svcb_alt_priority = meta.svcb_priority;
        meta.svcb_alt_port = meta.svcb_port;
        meta.svcb_alt_target = meta.svcb_target;
        meta.svcb_alt_alpn = meta.svcb_alpn;
    }
    meta.svcb_seen = true;
    meta.svcb_priority = parse_meta.svcb_priority;
    meta.svcb_port = parse_meta.svcb_port;
    meta.svcb_target = parse_meta.svcb_target;
    meta.svcb_alpn = parse_meta.svcb_alpn;
    meta.svcb_has_ech = parse_meta.svcb_has_ech and parse_meta.svcb_ech_len > 0;
    meta.svcb_ech = parse_meta.svcb_ech;
    meta.svcb_ech_len = parse_meta.svcb_ech_len;
    meta.svcb_ipv4hint = parse_meta.svcb_ipv4hint;
    meta.svcb_ipv4hint_count = parse_meta.svcb_ipv4hint_count;
    meta.svcb_ipv6hint = parse_meta.svcb_ipv6hint;
    meta.svcb_ipv6hint_count = parse_meta.svcb_ipv6hint_count;
    if (parse_meta.svcb_alt_seen and (!meta.svcb_alt_seen or parse_meta.svcb_alt_priority < meta.svcb_alt_priority)) {
        meta.svcb_alt_seen = true;
        meta.svcb_alt_priority = parse_meta.svcb_alt_priority;
        meta.svcb_alt_port = parse_meta.svcb_alt_port;
        meta.svcb_alt_target = parse_meta.svcb_alt_target;
        meta.svcb_alt_alpn = parse_meta.svcb_alt_alpn;
    }
}
fn dnsQueryTcp(server: *const DnsAddr, server_port: c_int, host: []const u8, qtype: u16, deadline: i64, addrs: *[32]DnsAddr, addr_count: *usize, cname_out: [*]u8, cname_cap: usize, meta: *DnsMeta) bool {
    const family: c_int = if (server.is_v6) af_inet6_c else 2;
    const fd = socket(family, 1, 6);
    if (fd == invalid_sock) return false;
    defer closeSock(fd);
    sockSetTimeouts15(fd);
    var server_sa: [28]u8 = undefined;
    const server_len = dnsSockaddr(server, server_port, &server_sa);
    if (!connectWithTimeout(fd, &server_sa, server_len, @max(deadline - nowMonoMsNet(), 1))) return false;
    const id = dnsNextId();
    var query: [512]u8 = undefined;
    const qlen = dnsBuildQuery(host, qtype, id, &query, query.len);
    if (qlen == 0) return false;
    var framed: [514]u8 = undefined;
    framed[0] = @truncate(qlen >> 8);
    framed[1] = @truncate(qlen);
    _ = c.memcpy(framed[2..].ptr, &query, qlen);
    if (sendAll(fd, &framed, qlen + 2) != abi.OK) return false;
    var len_buf: [2]u8 = undefined;
    if (!dnsRecvExact(fd, &len_buf, 2, deadline)) return false;
    const msg_len: usize = (@as(usize, len_buf[0]) << 8) | len_buf[1];
    if (msg_len < 12 or msg_len > 65535) return false;
    const raw = abi.allocBytes(msg_len) orelse return false;
    defer c.free(raw);
    if (!dnsRecvExact(fd, raw, msg_len, deadline)) return false;
    var parse_meta = DnsMeta{};
    if (!dnsParseAnswers(raw, msg_len, id, host, qtype, addrs, addr_count, cname_out, cname_cap, &parse_meta)) return false;
    if (parse_meta.ttl) |ttl| {
        if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
    }
    if (parse_meta.ad) meta.ad = true;
    if (parse_meta.rcode == 3) meta.rcode = 3;
    if (parse_meta.negative_ttl) |nt| meta.negative_ttl = nt;
    dnsMergeSvcb(meta, &parse_meta);
    meta.truncated = false;
    return true;
}
fn dnsQueryUdpQ(server: *const DnsAddr, server_port: c_int, host: []const u8, single_qtype: u16, deadline: i64, addrs: *[32]DnsAddr, addr_count: *usize, cname_out: [*]u8, cname_cap: usize, meta: *DnsMeta) bool {
    const family: c_int = if (server.is_v6) (if (builtin.os.tag == .windows) 23 else if (builtin.os.tag == .macos or builtin.os.tag == .ios) 30 else 10) else 2;
    const fd = socket(family, 2, 17);
    if (fd == invalid_sock) return false;
    defer closeSock(fd);
    var server_sa: [28]u8 = undefined;
    const server_len = dnsSockaddr(server, server_port, &server_sa);
    const qtypes = [2]u16{ if (single_qtype != 0) single_qtype else 28, 1 };
    const qcount: usize = if (single_qtype != 0) 1 else 2;
    var ids: [2]u16 = undefined;
    var sent: [2]bool = @splat(false);
    for (0..qcount) |qi| {
        ids[qi] = dnsNextId();
        var query: [512]u8 = undefined;
        const qlen = dnsBuildQuery(host, qtypes[qi], ids[qi], &query, query.len);
        if (qlen == 0) return false;
        if (sendto(fd, &query, qlen, 0, &server_sa, server_len) > 0) sent[qi] = true;
    }
    var answered: [2]bool = @splat(false);
    while (nowMonoMsNet() < deadline and !fetchCancelled() and meta.rcode != 3 and !(answered[0] and (qcount == 1 or answered[1]))) {
        var pfd = PollFd{ .fd = fd, .events = 1, .revents = 0 };
        const left = deadline - nowMonoMsNet();
        if (left <= 0) break;
        const prc = if (comptime builtin.os.tag == .windows) WSAPoll(&pfd, 1, @intCast(@min(left, 250))) else poll(&pfd, 1, @intCast(@min(left, 250)));
        if (prc < 0 and isInterrupted()) continue;
        if (prc == 0) continue;
        if (prc < 0) break;
        var msg: [4096]u8 = undefined;
        var src: [28]u8 = @splat(0);
        var src_len: u32 = src.len;
        const n = recvfrom(fd, &msg, msg.len, 0, &src, &src_len);
        if (n <= 0) continue;
        if (src_len != server_len) continue;
        const addr_off: usize = if (server.is_v6) 8 else 4;
        const addr_len_cmp: usize = if (server.is_v6) 16 else 4;
        if (src[2] != server_sa[2] or src[3] != server_sa[3]) continue;
        if (c.memcmp(src[addr_off..].ptr, server_sa[addr_off..].ptr, addr_len_cmp) != 0) continue;
        for (0..qcount) |qi| {
            if (answered[qi] or !sent[qi]) continue;
            var cname_tmp: [256]u8 = @splat(0);
            var parse_meta = DnsMeta{};
            if (dnsParseAnswers(&msg, @intCast(n), ids[qi], host, qtypes[qi], addrs, addr_count, &cname_tmp, cname_tmp.len, &parse_meta)) {
                answered[qi] = true;
                if (parse_meta.ttl) |ttl| {
                    if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
                }
                if (parse_meta.ad) meta.ad = true;
                if (parse_meta.rcode == 3) meta.rcode = 3;
                if (parse_meta.negative_ttl) |nt| meta.negative_ttl = nt;
                dnsMergeSvcb(meta, &parse_meta);
                if (cname_tmp[0] != 0 and cname_cap > 0 and cname_out[0] == 0 and c.strlen(@as([*:0]const u8, @ptrCast(&cname_tmp))) < cname_cap) {
                    _ = c.snprintf(cname_out, cname_cap, "%s", @as([*:0]const u8, @ptrCast(&cname_tmp)));
                }
            } else if (parse_meta.truncated) {
                answered[qi] = true;
                var tcp_cname: [256]u8 = @splat(0);
                if (dnsQueryTcp(server, server_port, host, qtypes[qi], deadline, addrs, addr_count, &tcp_cname, tcp_cname.len, meta)) {
                    if (tcp_cname[0] != 0 and cname_cap > 0 and cname_out[0] == 0 and c.strlen(@as([*:0]const u8, @ptrCast(&tcp_cname))) < cname_cap) {
                        _ = c.snprintf(cname_out, cname_cap, "%s", @as([*:0]const u8, @ptrCast(&tcp_cname)));
                    }
                }
            }
        }
    }
    return addr_count.* > 0 or cname_out[0] != 0 or meta.svcb_seen or meta.svcb_alias_seen;
}
fn dnsQueryUdp(server: *const DnsAddr, server_port: c_int, host: []const u8, deadline: i64, addrs: *[32]DnsAddr, addr_count: *usize, cname_out: [*]u8, cname_cap: usize, meta: *DnsMeta) bool {
    return dnsQueryUdpQ(server, server_port, host, 0, deadline, addrs, addr_count, cname_out, cname_cap, meta);
}
fn dnsQueryDohQ(doh_url: [*:0]const u8, host: []const u8, single_qtype: u16, deadline: i64, addrs: *[32]DnsAddr, addr_count: *usize, cname_out: [*]u8, cname_cap: usize, meta: *DnsMeta) bool {
    if (in_doh_resolve) return false;
    in_doh_resolve = true;
    defer in_doh_resolve = false;
    const qtypes = [2]u16{ if (single_qtype != 0) single_qtype else 28, 1 };
    const qcount: usize = if (single_qtype != 0) 1 else 2;
    for (0..qcount) |qi| {
        if (nowMonoMsNet() >= deadline) break;
        var query: [512]u8 = undefined;
        const qlen = dnsBuildQuery(host, qtypes[qi], 0, &query, query.len);
        if (qlen == 0) return false;
        const b64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
        var encoded: [700]u8 = undefined;
        var enc_len: usize = 0;
        var i: usize = 0;
        while (i < qlen) : (i += 3) {
            const remain = qlen - i;
            const b0: u32 = query[i];
            const b1: u32 = if (remain > 1) query[i + 1] else 0;
            const b2: u32 = if (remain > 2) query[i + 2] else 0;
            const triple = (b0 << 16) | (b1 << 8) | b2;
            encoded[enc_len] = b64[@intCast((triple >> 18) & 63)];
            enc_len += 1;
            encoded[enc_len] = b64[@intCast((triple >> 12) & 63)];
            enc_len += 1;
            if (remain > 1) {
                encoded[enc_len] = b64[@intCast((triple >> 6) & 63)];
                enc_len += 1;
            }
            if (remain > 2) {
                encoded[enc_len] = b64[@intCast(triple & 63)];
                enc_len += 1;
            }
        }
        encoded[enc_len] = 0;
        var url_buf: abi.Buf = undefined;
        if_buf_init(&url_buf);
        defer if_buf_free(&url_buf);
        _ = if_buf_append_str(&url_buf, doh_url);
        _ = if_buf_append_str(&url_buf, if (findSub(doh_url, c.strlen(doh_url), 0, "?") != null) "&dns=" else "?dns=");
        _ = if_buf_append_str(&url_buf, @as([*:0]const u8, @ptrCast(&encoded)));
        const url_text: [*:0]const u8 = if_buf_cstr(&url_buf) orelse return false;
        var resp: abi.HttpResponse = undefined;
        _ = c.memset(&resp, 0, @sizeOf(abi.HttpResponse));
        var err: [128]u8 = undefined;
        err[0] = 0;
        const saved_deadline = fetch_deadline_ms;
        const query_deadline = if (qi == 0 and qcount > 1) nowMonoMsNet() + @max(@as(i64, 1), @divTrunc(deadline - nowMonoMsNet(), 2)) else deadline;
        if (fetch_deadline_ms == 0 or fetch_deadline_ms > query_deadline) fetch_deadline_ms = query_deadline;
        const rc = if_http_request(url_text, "GET", "Accept: application/dns-message\r\n", null, 0, 3, &resp, &err, err.len);
        fetch_deadline_ms = saved_deadline;
        const content_type = if_http_header(&resp, "content-type");
        const content_type_ok = content_type == null or ciContainsZ(content_type.?, "application/dns-message");
        if (rc == abi.OK and resp.status == 200 and content_type_ok and resp.body.data != null and resp.body.len <= 65536) {
            var cname_tmp: [256]u8 = @splat(0);
            var parse_meta = DnsMeta{};
            if (dnsParseAnswers(resp.body.data.?, resp.body.len, null, host, qtypes[qi], addrs, addr_count, &cname_tmp, cname_tmp.len, &parse_meta)) {
                if (parse_meta.ttl) |ttl| {
                    if (meta.ttl == null or ttl < meta.ttl.?) meta.ttl = ttl;
                }
                if (parse_meta.ad) meta.ad = true;
                if (parse_meta.rcode == 3) meta.rcode = 3;
                if (parse_meta.negative_ttl) |nt| meta.negative_ttl = nt;
                dnsMergeSvcb(meta, &parse_meta);
                if (cname_tmp[0] != 0 and cname_cap > 0 and cname_out[0] == 0 and c.strlen(@as([*:0]const u8, @ptrCast(&cname_tmp))) < cname_cap) {
                    _ = c.snprintf(cname_out, cname_cap, "%s", @as([*:0]const u8, @ptrCast(&cname_tmp)));
                }
            }
        }
        if_http_response_free(&resp);
        if (meta.rcode == 3) break;
    }
    return addr_count.* > 0 or cname_out[0] != 0 or meta.svcb_seen or meta.svcb_alias_seen;
}
fn dnsQueryDoh(doh_url: [*:0]const u8, host: []const u8, deadline: i64, addrs: *[32]DnsAddr, addr_count: *usize, cname_out: [*]u8, cname_cap: usize, meta: *DnsMeta) bool {
    return dnsQueryDohQ(doh_url, host, 0, deadline, addrs, addr_count, cname_out, cname_cap, meta);
}
threadlocal var svcb_ech_capture: [2048]u8 = @splat(0);
threadlocal var svcb_ech_capture_len: usize = 0;
threadlocal var svcb_hint_capture: [216]u8 = @splat(0);
threadlocal var svcb_hint_capture_len: usize = 0;
threadlocal var svcb_alt_capture: [256]u8 = @splat(0);
threadlocal var svcb_alt_alpn_capture: [128]u8 = @splat(0);
threadlocal var svcb_alt_port_capture: c_int = 0;
threadlocal var svcb_alt_priority_capture: c_int = 0;
threadlocal var svcb_alias_depth: usize = 0;
threadlocal var svcb_ech_wiring: bool = false;
const SvcbWireInfo = struct {
    found: bool = false,
    target: [256]u8 = @splat(0),
    alpn: [128]u8 = @splat(0),
    svc_port: c_int = 0,
    ech: [2048]u8 = @splat(0),
    ech_len: usize = 0,
    hints: [216]u8 = @splat(0),
    hints_len: usize = 0,
    alt_target: [256]u8 = @splat(0),
    alt_alpn: [128]u8 = @splat(0),
    alt_port: c_int = 0,
};
const SvcbEchCacheEntry = struct { host: [256]u8 = @splat(0), host_len: usize = 0, expires: i64 = 0, used: u64 = 0, info: SvcbWireInfo = .{} };
var svcb_ech_cache: [64]SvcbEchCacheEntry = @splat(.{});
var svcb_ech_cache_lock: u32 = 0;
var svcb_ech_cache_seq: u64 = 0;
fn svcbEchWire(host: [*:0]const u8, out_info: *SvcbWireInfo) void {
    out_info.* = .{};
    if (svcb_ech_wiring or in_doh_resolve) return;
    const host_slice = abi.sliceZ(host);
    if (host_slice.len == 0 or host_slice.len >= 256) return;
    const now = nowUnixNet();
    while (@atomicRmw(u32, &svcb_ech_cache_lock, .Xchg, 1, .acquire) != 0) spinYield();
    var fresh = false;
    for (&svcb_ech_cache) |*e| {
        if (e.host_len == host_slice.len and e.expires > now and ciEqSlice(e.host[0..e.host_len], host_slice)) {
            svcb_ech_cache_seq +|= 1;
            e.used = svcb_ech_cache_seq;
            out_info.* = e.info;
            fresh = true;
            break;
        }
    }
    @atomicStore(u32, &svcb_ech_cache_lock, 0, .release);
    if (fresh) {
        if (out_info.ech_len > 0) _ = if_tls_set_ech_config(host, &out_info.ech, out_info.ech_len);
        return;
    }
    svcb_ech_wiring = true;
    defer svcb_ech_wiring = false;
    var target: [256]u8 = @splat(0);
    var alpn: [128]u8 = @splat(0);
    var ech_bytes: [2048]u8 = @splat(0);
    var ech_len: usize = 0;
    var svc_port: c_int = 0;
    var priority: c_int = 0;
    const found = if_http_svcb_lookup_ech(host, &target, target.len, &alpn, alpn.len, &svc_port, &priority, &ech_bytes, ech_bytes.len, &ech_len);
    var info = SvcbWireInfo{};
    if (found) {
        info.found = true;
        info.target = target;
        info.alpn = alpn;
        info.svc_port = svc_port;
        if (ech_len > 0 and ech_len <= ech_bytes.len) {
            info.ech = ech_bytes;
            info.ech_len = ech_len;
            _ = if_tls_set_ech_config(host, &ech_bytes, ech_len);
        }
        var hints_len: usize = 0;
        if (if_http_svcb_hints(&info.hints, info.hints.len, &hints_len)) info.hints_len = hints_len;
        _ = if_http_svcb_alt(&info.alt_target, info.alt_target.len, &info.alt_alpn, info.alt_alpn.len, &info.alt_port, null);
    }
    out_info.* = info;
    while (@atomicRmw(u32, &svcb_ech_cache_lock, .Xchg, 1, .acquire) != 0) spinYield();
    defer @atomicStore(u32, &svcb_ech_cache_lock, 0, .release);
    var slot: *SvcbEchCacheEntry = &svcb_ech_cache[0];
    var oldest: u64 = ~@as(u64, 0);
    for (&svcb_ech_cache) |*e| {
        if (e.host_len == host_slice.len and ciEqSlice(e.host[0..e.host_len], host_slice)) {
            slot = e;
            break;
        }
        if (e.used < oldest) {
            oldest = e.used;
            slot = e;
        }
    }
    slot.* = .{};
    _ = c.memcpy(&slot.host, host_slice.ptr, host_slice.len);
    slot.host_len = host_slice.len;
    slot.expires = nowUnixNet() + if (found) @as(i64, 300) else @as(i64, 60);
    slot.info = info;
    svcb_ech_cache_seq +|= 1;
    slot.used = svcb_ech_cache_seq;
}
fn svcbAlpnAllowsTcp(alpn_in: []const u8) bool {
    var alpn = alpn_in;
    if (alpn.len > 0 and alpn[alpn.len - 1] == 0) alpn = alpn[0 .. alpn.len - 1];
    var end: usize = 0;
    while (end < alpn.len and alpn[end] != 0) end += 1;
    alpn = alpn[0..end];
    if (alpn.len == 0) return true;
    var start: usize = 0;
    while (start <= alpn.len) {
        var stop = start;
        while (stop < alpn.len and alpn[stop] != ',') stop += 1;
        const token = trimSlice(alpn[start..stop]);
        if (ciEqSlice(token, "h2") or ciEqSlice(token, "http/1.1")) return true;
        if (stop >= alpn.len) break;
        start = stop + 1;
    }
    return false;
}
fn svcbHintConnect(info: *const SvcbWireInfo, port: c_int) Sock {
    if (!ensureWinsock()) return invalid_sock;
    var pos: usize = 0;
    var tried: usize = 0;
    const hint_deadline = nowMonoMsNet() + 2500;
    while (pos < info.hints_len and tried < 4) {
        const family = info.hints[pos];
        const addr_len: usize = if (family == 4) 4 else if (family == 6) 16 else 0;
        if (addr_len == 0 or pos + 1 + addr_len > info.hints_len) break;
        var addr = DnsAddr{ .is_v6 = family == 6 };
        _ = c.memcpy(&addr.bytes, info.hints[pos + 1 ..].ptr, addr_len);
        pos += 1 + addr_len;
        tried += 1;
        if (fetchDeadlineExpired()) break;
        var sa: [28]u8 = undefined;
        const sa_len = dnsSockaddr(&addr, port, &sa);
        const sock_family: c_int = if (addr.is_v6) (if (builtin.os.tag == .windows) 23 else if (os_is_apple) 30 else 10) else 2;
        const fd = socket(sock_family, 1, 6);
        if (fd == invalid_sock) continue;
        sockSetTimeouts15(fd);
        if (connectWithTimeout(fd, &sa, sa_len, @min(fetchDeadlineRemainingMs(2500), hint_deadline - nowMonoMsNet()))) return fd;
        closeSock(fd);
    }
    return invalid_sock;
}
fn tlsConnectOnFd(fd: Sock, opts: *const TlsOptions, out: *?*TlsConn, err: ?[*]u8, errcap: usize) c_int {
    const fd_int: c_int = if (builtin.os.tag == .windows) @bitCast(@as(u32, @truncate(fd))) else fd;
    return if_tls_connect_fd(fd_int, opts, out, err, errcap);
}
fn connectTlsAttempt(host: [*:0]const u8, port: c_int, opts: *const TlsOptions, out: *?*TlsConn, err: ?[*]u8, errcap: usize, info: *const SvcbWireInfo) c_int {
    var last_rc: c_int = abi.ERR_NETWORK;
    var ech_retry = false;
    if (info.found and svcbAlpnAllowsTcp(&info.alpn)) {
        const svc_port = if (info.svc_port > 0) info.svc_port else port;
        if (info.hints_len > 0) {
            const fd = svcbHintConnect(info, svc_port);
            if (fd != invalid_sock) {
                const rc = tlsConnectOnFd(fd, opts, out, err, errcap);
                if (rc == abi.OK or rc == ERR_CERT) return rc;
                last_rc = rc;
                ech_retry = rc == ERR_ECH_RETRY;
            }
        }
        const target = abi.sliceZ(@as([*:0]const u8, @ptrCast(&info.target)));
        if (!ech_retry and !fetchDeadlineExpired() and target.len > 0 and !ciEqSlice(target, ".") and !ciEqSlice(target, abi.sliceZ(host))) {
            var fd: Sock = invalid_sock;
            var tcp_err: [256]u8 = @splat(0);
            if (connectTcp(@ptrCast(&info.target), svc_port, &fd, &tcp_err, tcp_err.len) == abi.OK) {
                const rc = tlsConnectOnFd(fd, opts, out, err, errcap);
                if (rc == abi.OK or rc == ERR_CERT) return rc;
                last_rc = rc;
                ech_retry = rc == ERR_ECH_RETRY;
            }
        }
    }
    if (fetchDeadlineExpired()) return last_rc;
    const direct_rc = if_tls_connect(host, port, opts, out, err, errcap);
    if (direct_rc == abi.OK or direct_rc == ERR_CERT) return direct_rc;
    last_rc = direct_rc;
    if (info.found) {
        const alt = abi.sliceZ(@as([*:0]const u8, @ptrCast(&info.alt_target)));
        if (alt.len > 0 and !ciEqSlice(alt, ".") and !ciEqSlice(alt, abi.sliceZ(host)) and svcbAlpnAllowsTcp(&info.alt_alpn) and !fetchDeadlineExpired()) {
            const alt_port = if (info.alt_port > 0) info.alt_port else port;
            var fd: Sock = invalid_sock;
            var tcp_err: [256]u8 = @splat(0);
            if (connectTcp(@ptrCast(&info.alt_target), alt_port, &fd, &tcp_err, tcp_err.len) == abi.OK) {
                const rc = tlsConnectOnFd(fd, opts, out, err, errcap);
                if (rc == abi.OK or rc == ERR_CERT) return rc;
                if (rc == ERR_ECH_RETRY) return if_tls_connect(host, port, opts, out, err, errcap);
                last_rc = rc;
            }
        }
    }
    return last_rc;
}
threadlocal var svcb_alias_deadline_ms: i64 = 0;
export fn if_http_svcb_hints(out: ?[*]u8, cap: usize, out_len: ?*usize) callconv(.c) bool {
    if (out_len) |p| p.* = svcb_hint_capture_len;
    if (svcb_hint_capture_len == 0) return false;
    const buf = out orelse return false;
    if (cap < svcb_hint_capture_len) return false;
    _ = c.memcpy(buf, &svcb_hint_capture, svcb_hint_capture_len);
    return true;
}
export fn if_http_svcb_alt(target_out: ?[*]u8, target_cap: usize, alpn_out: ?[*]u8, alpn_cap: usize, port_out: ?*c_int, priority_out: ?*c_int) callconv(.c) bool {
    if (svcb_alt_capture[0] == 0) return false;
    if (target_out != null and (target_cap == 0 or c.strlen(@ptrCast(&svcb_alt_capture)) >= target_cap)) return false;
    if (alpn_out != null and (alpn_cap == 0 or c.strlen(@ptrCast(&svcb_alt_alpn_capture)) >= alpn_cap)) return false;
    if (target_out) |out| _ = c.snprintf(out, target_cap, "%s", @as([*:0]const u8, @ptrCast(&svcb_alt_capture)));
    if (alpn_out) |out| _ = c.snprintf(out, alpn_cap, "%s", @as([*:0]const u8, @ptrCast(&svcb_alt_alpn_capture)));
    if (port_out) |out| out.* = svcb_alt_port_capture;
    if (priority_out) |out| out.* = svcb_alt_priority_capture;
    return true;
}
export fn if_http_svcb_lookup(host: ?[*:0]const u8, target_out: ?[*]u8, target_cap: usize, alpn_out: ?[*]u8, alpn_cap: usize, port_out: ?*c_int, priority_out: ?*c_int, ech_out: ?*bool) callconv(.c) bool {
    if (torEnvEnabled()) return false;
    if (svcb_alias_depth == 0) {
        svcb_hint_capture_len = 0;
        svcb_alt_capture = @splat(0);
        svcb_alt_alpn_capture = @splat(0);
        svcb_alias_deadline_ms = nowMonoMsNet() + 4000;
    }
    svcb_ech_capture_len = 0;
    const host_z = host orelse return false;
    const host_slice = abi.sliceZ(host_z);
    if (host_slice.len == 0 or host_slice.len >= 256) return false;
    var check_v4: [4]u8 = undefined;
    var check_v6: [16]u8 = undefined;
    if (parseIpv4(host_slice, &check_v4) or parseIpv6Text(host_slice, &check_v6)) return false;
    if (host_slice.len >= 6 and (ciEqSlice(host_slice[host_slice.len - 6 ..], ".local") or ciEqSlice(host_slice[host_slice.len - 6 ..], ".onion"))) return false;
    var deadline = nowMonoMsNet() + 2000;
    if (fetch_deadline_ms != 0 and fetch_deadline_ms < deadline) deadline = fetch_deadline_ms;
    if (deadline <= nowMonoMsNet()) return false;
    var meta = DnsMeta{};
    var addrs: [32]DnsAddr = @splat(.{});
    var addr_count: usize = 0;
    var cname: [256]u8 = @splat(0);
    var got = false;
    const doh_only = if (c.getenv("IF_DOH_URL")) |v| v[0] != 0 else false;
    const udp_configured = c.getenv("IF_DNS_SERVER") != null or (if (c.getenv("IF_OWN_DNS")) |v| ciEqSlice(trimSlice(abi.sliceZ(v)), "1") else false);
    const udp_allowed = !doh_only or udp_configured;
    var servers: [3]DnsAddr = @splat(.{});
    var server_ports: [3]c_int = @splat(53);
    var server_count: usize = 0;
    if (udp_allowed and udp_configured) {
        if (c.getenv("IF_DNS_SERVER")) |server_text| {
            if (dnsParseServer(abi.sliceZ(server_text), &servers[0], &server_ports[0])) server_count = 1;
        } else if (c.fopen("/etc/resolv.conf", "r")) |fp| {
            var line: [512]u8 = undefined;
            while (fgets(&line, @intCast(line.len), fp) != null and server_count < 3) {
                const text = trimSlice(abi.sliceZ(@as([*:0]const u8, @ptrCast(&line))));
                if (text.len > 11 and ciEqSlice(text[0..10], "nameserver") and (text[10] == ' ' or text[10] == '\t')) {
                    if (dnsParseServer(trimSlice(text[10..]), &servers[server_count], &server_ports[server_count])) server_count += 1;
                }
            }
            _ = c.fclose(fp);
        }
    }
    if (c.getenv("IF_DOH_URL")) |doh_url| {
        if (doh_url[0] != 0) {
            const remaining = deadline - nowMonoMsNet();
            const doh_deadline = if (server_count > 0) nowMonoMsNet() + @min(@as(i64, 1000), @max(@as(i64, 1), @divTrunc(remaining, 2))) else deadline;
            got = dnsQueryDohQ(doh_url, host_slice, 65, doh_deadline, &addrs, &addr_count, &cname, cname.len, &meta);
        }
    }
    if (!got and meta.rcode != 3 and server_count > 0) {
        for (0..server_count) |si| {
            if (nowMonoMsNet() >= deadline or meta.rcode == 3) break;
            const remaining_servers: i64 = @intCast(server_count - si);
            const sub_deadline = nowMonoMsNet() + @max(@as(i64, 1), @divTrunc(deadline - nowMonoMsNet(), remaining_servers));
            if (dnsQueryUdpQ(&servers[si], server_ports[si], host_slice, 65, sub_deadline, &addrs, &addr_count, &cname, cname.len, &meta)) {
                got = true;
                break;
            }
        }
    }
    if (!meta.svcb_seen) {
        if (meta.svcb_alias_seen and svcb_alias_depth < 4 and nowMonoMsNet() < svcb_alias_deadline_ms and !ciEqSlice(abi.sliceZ(@as([*:0]const u8, @ptrCast(&meta.svcb_alias))), host_slice)) {
            var alias_buf: [256]u8 = meta.svcb_alias;
            svcb_alias_depth += 1;
            defer svcb_alias_depth -= 1;
            return if_http_svcb_lookup(@ptrCast(&alias_buf), target_out, target_cap, alpn_out, alpn_cap, port_out, priority_out, ech_out);
        }
        return false;
    }
    if (target_out != null and (target_cap == 0 or c.strlen(@ptrCast(&meta.svcb_target)) >= target_cap)) return false;
    if (alpn_out != null and (alpn_cap == 0 or c.strlen(@ptrCast(&meta.svcb_alpn)) >= alpn_cap)) return false;
    if (target_out) |out| {
        _ = c.snprintf(out, target_cap, "%s", @as([*:0]const u8, @ptrCast(&meta.svcb_target)));
    }
    if (alpn_out) |out| {
        _ = c.snprintf(out, alpn_cap, "%s", @as([*:0]const u8, @ptrCast(&meta.svcb_alpn)));
    }
    if (port_out) |out| out.* = meta.svcb_port;
    if (priority_out) |out| out.* = meta.svcb_priority;
    if (ech_out) |out| out.* = meta.svcb_has_ech and meta.svcb_ech_len > 0;
    if (meta.svcb_ech_len > 0) {
        _ = c.memcpy(&svcb_ech_capture, &meta.svcb_ech, meta.svcb_ech_len);
        svcb_ech_capture_len = meta.svcb_ech_len;
    }
    svcb_hint_capture_len = 0;
    for (0..meta.svcb_ipv4hint_count) |hi| {
        if (svcb_hint_capture_len + 5 > svcb_hint_capture.len) break;
        svcb_hint_capture[svcb_hint_capture_len] = 4;
        _ = c.memcpy(svcb_hint_capture[svcb_hint_capture_len + 1 ..].ptr, &meta.svcb_ipv4hint[hi], 4);
        svcb_hint_capture_len += 5;
    }
    for (0..meta.svcb_ipv6hint_count) |hi| {
        if (svcb_hint_capture_len + 17 > svcb_hint_capture.len) break;
        svcb_hint_capture[svcb_hint_capture_len] = 6;
        _ = c.memcpy(svcb_hint_capture[svcb_hint_capture_len + 1 ..].ptr, &meta.svcb_ipv6hint[hi], 16);
        svcb_hint_capture_len += 17;
    }
    if (meta.svcb_alt_seen) {
        svcb_alt_capture = meta.svcb_alt_target;
        svcb_alt_alpn_capture = meta.svcb_alt_alpn;
        svcb_alt_port_capture = meta.svcb_alt_port;
        svcb_alt_priority_capture = meta.svcb_alt_priority;
    }
    return true;
}
export fn if_http_svcb_lookup_ech(host: ?[*:0]const u8, target_out: ?[*]u8, target_cap: usize, alpn_out: ?[*]u8, alpn_cap: usize, port_out: ?*c_int, priority_out: ?*c_int, ech_bytes_out: ?[*]u8, ech_cap: usize, ech_len_out: ?*usize) callconv(.c) bool {
    if (ech_len_out) |out| out.* = 0;
    var has_ech = false;
    if (!if_http_svcb_lookup(host, target_out, target_cap, alpn_out, alpn_cap, port_out, priority_out, &has_ech)) return false;
    if (ech_len_out) |out| out.* = svcb_ech_capture_len;
    if (svcb_ech_capture_len > 0) {
        const out = ech_bytes_out orelse return false;
        if (ech_cap < svcb_ech_capture_len) return false;
        _ = c.memcpy(out, &svcb_ech_capture, svcb_ech_capture_len);
    }
    return true;
}
const DnsNegative = struct { host: [256]u8 = @splat(0), host_len: usize = 0, expires: i64 = 0, used: u64 = 0 };
var dns_negative: [128]DnsNegative = @splat(.{});
fn dnsNegativeHit(host_in: []const u8) bool {
    var host = host_in;
    if (host.len > 0 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    if (host.len == 0 or host.len >= 256) return false;
    dnsLock();
    defer dnsUnlock();
    const now = nowUnixNet();
    for (&dns_negative) |*e| {
        if (e.host_len == host.len and e.expires > now and ciEqSlice(e.host[0..e.host_len], host)) return true;
    }
    return false;
}
fn dnsNegativeStore(host_in: []const u8, ttl_sec: u32) void {
    var host = host_in;
    if (host.len > 0 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    if (host.len == 0 or host.len >= 256 or ttl_sec == 0) return;
    dnsLock();
    defer dnsUnlock();
    var slot: *DnsNegative = &dns_negative[0];
    var oldest: u64 = ~@as(u64, 0);
    for (&dns_negative) |*e| {
        if (e.host_len == host.len and ciEqSlice(e.host[0..e.host_len], host)) {
            slot = e;
            break;
        }
        if (e.used < oldest) {
            oldest = e.used;
            slot = e;
        }
    }
    slot.* = .{};
    _ = c.memcpy(&slot.host, host.ptr, host.len);
    slot.host_len = host.len;
    slot.expires = nowUnixNet() + @as(i64, @intCast(@min(ttl_sec, 300)));
    dns_seq += 1;
    slot.used = dns_seq;
}
fn dnsResolveOwn(host: [*:0]const u8, port: c_int, timeout_ms: i64, meta: *DnsMeta) ?*AddrInfo {
    const host_slice = abi.sliceZ(host);
    var check_v4: [4]u8 = undefined;
    var check_v6: [16]u8 = undefined;
    if (parseIpv4(host_slice, &check_v4) or parseIpv6Text(host_slice, &check_v6)) return null;
    if (host_slice.len >= 6 and ciEqSlice(host_slice[host_slice.len - 6 ..], ".local")) return null;
    if (host_slice.len >= 6 and ciEqSlice(host_slice[host_slice.len - 6 ..], ".onion")) return null;
    if (dnsNegativeHit(host_slice)) {
        meta.rcode = 3;
        return null;
    }
    const deadline = nowMonoMsNet() + timeout_ms;
    var addrs: [32]DnsAddr = @splat(.{});
    var addr_count: usize = 0;
    var current: [256]u8 = @splat(0);
    if (host_slice.len >= current.len) return null;
    _ = c.memcpy(&current, host_slice.ptr, host_slice.len);
    var depth: usize = 0;
    while (depth < 4) : (depth += 1) {
        const current_slice = abi.sliceZ(@as([*:0]const u8, @ptrCast(&current)));
        var cname: [256]u8 = @splat(0);
        var got = false;
        const doh_only = if (c.getenv("IF_DOH_URL")) |v| v[0] != 0 else false;
        const udp_allowed = !doh_only or c.getenv("IF_DNS_SERVER") != null or (if (c.getenv("IF_OWN_DNS")) |v| ciEqSlice(trimSlice(abi.sliceZ(v)), "1") else false);
        var servers: [3]DnsAddr = @splat(.{});
        var server_ports: [3]c_int = @splat(53);
        var server_count: usize = 0;
        if (udp_allowed) {
            if (c.getenv("IF_DNS_SERVER")) |server_text| {
                if (dnsParseServer(abi.sliceZ(server_text), &servers[0], &server_ports[0])) server_count = 1;
            } else if (c.fopen("/etc/resolv.conf", "r")) |fp| {
                var line: [512]u8 = undefined;
                while (fgets(&line, @intCast(line.len), fp) != null and server_count < 3) {
                    const text = trimSlice(abi.sliceZ(@as([*:0]const u8, @ptrCast(&line))));
                    if (text.len > 11 and ciEqSlice(text[0..10], "nameserver") and (text[10] == ' ' or text[10] == '\t')) {
                        if (dnsParseServer(trimSlice(text[10..]), &servers[server_count], &server_ports[server_count])) server_count += 1;
                    }
                }
                _ = c.fclose(fp);
            }
        }
        if (c.getenv("IF_DOH_URL")) |doh_url| {
            if (doh_url[0] != 0) {
                const remaining = deadline - nowMonoMsNet();
                const doh_deadline = if (server_count > 0) nowMonoMsNet() + @max(@as(i64, 1), @divTrunc(remaining, 2)) else deadline;
                got = dnsQueryDoh(doh_url, current_slice, doh_deadline, &addrs, &addr_count, &cname, cname.len, meta);
            }
        }
        if (!got and meta.rcode != 3 and udp_allowed) {
            for (0..server_count) |si| {
                if (nowMonoMsNet() >= deadline or meta.rcode == 3) break;
                const remaining_servers: i64 = @intCast(server_count - si);
                const sub_deadline = nowMonoMsNet() + @max(@as(i64, 1), @divTrunc(deadline - nowMonoMsNet(), remaining_servers));
                if (dnsQueryUdp(&servers[si], server_ports[si], current_slice, sub_deadline, &addrs, &addr_count, &cname, cname.len, meta)) {
                    got = true;
                    break;
                }
            }
        }
        if (addr_count > 0) break;
        if (!got or cname[0] == 0) {
            if (meta.negative_ttl) |nt| {
                if (meta.rcode == 3) dnsNegativeStore(host_slice, nt);
            }
            return null;
        }
        if (ciEqZ(@ptrCast(&cname), @ptrCast(&current))) return null;
        current = cname;
    }
    if (addr_count == 0) return null;
    var head: ?*AddrInfo = null;
    var tail: ?*AddrInfo = null;
    for (0..addr_count) |ai| {
        const node_mem = c.malloc(@sizeOf(AddrInfo)) orelse {
            if (head) |h| freeOwnAddrList(h);
            return null;
        };
        const node: *AddrInfo = @ptrCast(@alignCast(node_mem));
        _ = c.memset(node, 0, @sizeOf(AddrInfo));
        const sa_mem = c.malloc(28) orelse {
            c.free(node);
            if (head) |h| freeOwnAddrList(h);
            return null;
        };
        const sa: [*]u8 = @ptrCast(sa_mem);
        var sa_buf: [28]u8 = undefined;
        const sa_len = dnsSockaddr(&addrs[ai], port, &sa_buf);
        _ = c.memcpy(sa, &sa_buf, 28);
        node.ai_family = if (addrs[ai].is_v6) (if (builtin.os.tag == .windows) 23 else if (builtin.os.tag == .macos or builtin.os.tag == .ios) 30 else 10) else 2;
        node.ai_socktype = 1;
        node.ai_protocol = 6;
        node.ai_addrlen = @intCast(sa_len);
        node.ai_addr = sa;
        node.ai_canonname = null;
        node.ai_next = null;
        if (tail) |t| {
            t.ai_next = node;
        } else {
            head = node;
        }
        tail = node;
    }
    return head;
}
fn freeOwnAddrList(list: *AddrInfo) void {
    var node: ?*AddrInfo = list;
    while (node) |entry| {
        const next = entry.ai_next;
        c.free(entry.ai_addr);
        c.free(entry);
        node = next;
    }
}
fn resolveWithDeadline(host: [*:0]const u8, port: c_int, timeout_ms: i64, own_out: *bool, ttl_out: *u32) ?*AddrInfo {
    own_out.* = false;
    ttl_out.* = 60;
    if (timeout_ms <= 0 or fetchCancelled()) return null;
    const total_deadline = nowMonoMsNet() + timeout_ms;
    const doh_set = if (c.getenv("IF_DOH_URL")) |v| v[0] != 0 else false;
    const own_set = if (c.getenv("IF_DNS_SERVER")) |v| v[0] != 0 else false;
    const own_enabled = if (c.getenv("IF_OWN_DNS")) |v| ciEqSlice(trimSlice(abi.sliceZ(v)), "1") else false;
    const doh_strict = doh_set and (if (c.getenv("IF_DOH_STRICT")) |v| ciEqSlice(trimSlice(abi.sliceZ(v)), "1") else false);
    if ((doh_set or own_set or own_enabled) and !in_doh_resolve) {
        var meta = DnsMeta{};
        const own_budget = if (doh_strict) timeout_ms else @max(@as(i64, 1), @divTrunc(timeout_ms * 3, 5));
        if (dnsResolveOwn(host, port, own_budget, &meta)) |results| {
            own_out.* = true;
            if (meta.ttl) |ttl| ttl_out.* = ttl;
            return results;
        }
        if (doh_strict) return null;
    }
    const system_budget = total_deadline - nowMonoMsNet();
    if (system_budget > 0) {
        if (resolveSystemWithDeadline(host, port, system_budget)) |results| return results;
    }
    const fallback_enabled = if (c.getenv("IF_OWN_DNS_FALLBACK")) |v| ciEqSlice(trimSlice(abi.sliceZ(v)), "1") else false;
    const fallback_budget = total_deadline - nowMonoMsNet();
    if (fallback_enabled and !in_doh_resolve and fallback_budget > 0) {
        var meta = DnsMeta{};
        if (dnsResolveOwn(host, port, fallback_budget, &meta)) |results| {
            own_out.* = true;
            if (meta.ttl) |ttl| ttl_out.* = ttl;
            return results;
        }
    }
    return null;
}
fn connectTcp(host: [*:0]const u8, port: c_int, out_fd: *Sock, err: ?[*]u8, errcap: usize) c_int {
    out_fd.* = invalid_sock;
    if (ensureWinsock()) {
        var cached: DnsEntry = .{};
        if (dnsLookup(host, port, &cached)) {
            const fd0 = socket(cached.family, cached.socktype, cached.protocol);
            if (fd0 != invalid_sock) {
                sockSetTimeouts15(fd0);
                if (connectWithTimeout(fd0, &cached.addr, cached.addrlen, fetchDeadlineRemainingMs(5000))) {
                    out_fd.* = fd0;
                    return abi.OK;
                }
                closeSock(fd0);
                dnsEvict(host, port);
            }
        }
    }
    if (!ensureWinsock()) {
        setErr(err, errcap, "host name resolution failed");
        return abi.ERR_NETWORK;
    }
    var own_results = false;
    var resolve_ttl: u32 = 60;
    const results = resolveWithDeadline(host, port, fetchDeadlineRemainingMs(5000), &own_results, &resolve_ttl) orelse {
        setErr(err, errcap, "host name resolution failed");
        return abi.ERR_NETWORK;
    };
    defer {
        if (own_results) freeOwnAddrList(results) else freeaddrinfo(results);
    }
    var entries: [32]*AddrInfo = undefined;
    var entry_count: usize = 0;
    var ai: ?*AddrInfo = results;
    while (ai) |entry| : (ai = entry.ai_next) {
        if (entry_count >= entries.len) break;
        if (entry.ai_addr == null) continue;
        var dup = false;
        for (entries[0..entry_count]) |prev| {
            if (prev.ai_family == entry.ai_family and prev.ai_addrlen == entry.ai_addrlen and c.memcmp(prev.ai_addr.?, entry.ai_addr.?, @intCast(entry.ai_addrlen)) == 0) dup = true;
        }
        if (!dup) {
            entries[entry_count] = entry;
            entry_count += 1;
        }
    }
    var ordered: [32]*AddrInfo = undefined;
    var ordered_count: usize = 0;
    var used_entry: [32]bool = @splat(false);
    while (ordered_count < entry_count) {
        var pick: ?usize = null;
        for (0..entry_count) |i| {
            if (used_entry[i]) continue;
            if (ordered_count > 0 and entries[i].ai_family == ordered[ordered_count - 1].ai_family) continue;
            pick = i;
            break;
        }
        if (pick == null) {
            for (0..entry_count) |i| {
                if (!used_entry[i]) {
                    pick = i;
                    break;
                }
            }
        }
        const at = pick.?;
        used_entry[at] = true;
        ordered[ordered_count] = entries[at];
        ordered_count += 1;
    }
    const Pending = struct { fd: Sock = invalid_sock, saved: c_int = 0, entry: ?*AddrInfo = null, started: i64 = 0 };
    var pending: [8]Pending = @splat(.{});
    var pending_count: usize = 0;
    var next_entry: usize = 0;
    var last_start: i64 = 0;
    var winner: Sock = invalid_sock;
    var winner_entry: ?*AddrInfo = null;
    const connect_deadline = nowMonoMsNet() + 10000;
    while (winner == invalid_sock) {
        const now = nowMonoMsNet();
        if (now >= connect_deadline or fetchDeadlineExpired()) break;
        if (next_entry < ordered_count and pending_count < pending.len and (pending_count == 0 or now - last_start >= 250)) {
            const entry = ordered[next_entry];
            next_entry += 1;
            last_start = now;
            const fd = socket(entry.ai_family, entry.ai_socktype, entry.ai_protocol);
            if (fd == invalid_sock) {
                last_start = 0;
                continue;
            }
            sockSetTimeouts15(fd);
            var saved: c_int = 0;
            if (!sockSetNonblock(fd, &saved)) {
                if (connectWithTimeout(fd, entry.ai_addr, @intCast(entry.ai_addrlen), @min(connect_deadline - now, fetchDeadlineRemainingMs(5000)))) {
                    winner = fd;
                    winner_entry = entry;
                } else {
                    closeSock(fd);
                    last_start = 0;
                }
                continue;
            }
            if (connect(fd, entry.ai_addr, @intCast(entry.ai_addrlen)) == 0) {
                sockRestoreBlocking(fd, saved);
                winner = fd;
                winner_entry = entry;
                continue;
            }
            if (!sockConnectInProgress()) {
                closeSock(fd);
                last_start = 0;
                continue;
            }
            pending[pending_count] = .{ .fd = fd, .saved = saved, .entry = entry, .started = now };
            pending_count += 1;
            continue;
        }
        if (pending_count == 0) {
            if (next_entry >= ordered_count) break;
            continue;
        }
        var pfds: [8]PollFd = undefined;
        for (0..pending_count) |i| pfds[i] = .{ .fd = pending[i].fd, .events = 4, .revents = 0 };
        var wait_ms: i64 = 250;
        if (next_entry < ordered_count) wait_ms = @min(wait_ms, @max(@as(i64, 1), 250 - (now - last_start)));
        wait_ms = @min(wait_ms, @max(@as(i64, 1), connect_deadline - now));
        wait_ms = @min(wait_ms, @max(@as(i64, 1), fetchDeadlineRemainingMs(250)));
        for (0..pending_count) |pi| wait_ms = @min(wait_ms, @max(@as(i64, 1), 5000 - (now - pending[pi].started)));
        const polled_count = pending_count;
        const prc = if (comptime builtin.os.tag == .windows) WSAPoll(&pfds[0], @intCast(polled_count), @intCast(wait_ms)) else poll(&pfds[0], polled_count, @intCast(wait_ms));
        const after = nowMonoMsNet();
        var i: usize = polled_count;
        while (i > 0) {
            i -= 1;
            const ready = prc > 0 and pfds[i].revents != 0;
            const expired = after - pending[i].started >= 5000;
            if (ready and !sockConnectError(pending[i].fd)) {
                sockRestoreBlocking(pending[i].fd, pending[i].saved);
                winner = pending[i].fd;
                winner_entry = pending[i].entry;
                pending[i].fd = invalid_sock;
                break;
            }
            if (ready or expired) {
                closeSock(pending[i].fd);
                pending_count -= 1;
                pending[i] = pending[pending_count];
                pending[pending_count] = .{};
                last_start = 0;
            }
        }
    }
    for (0..pending_count) |i| {
        if (pending[i].fd != invalid_sock) closeSock(pending[i].fd);
    }
    if (winner == invalid_sock) {
        setErr(err, errcap, "connection failed");
        return abi.ERR_NETWORK;
    }
    if (winner_entry) |entry| dnsStore(host, port, entry, resolve_ttl);
    out_fd.* = winner;
    return abi.OK;
}

fn proxyConnectTunnelOnce(proxy: *const Proxy, host: [*:0]const u8, port: c_int, out_fd: *Sock, err: ?[*]u8, errcap: usize) c_int {
    out_fd.* = invalid_sock;
    var fd: Sock = invalid_sock;
    const connect_rc = connectTcp(proxy.host, proxy.port, &fd, err, errcap);
    if (connect_rc != abi.OK) {
        setErr(err, errcap, "failed to connect to proxy");
        return connect_rc;
    }
    if (comptime builtin.os.tag != .windows) {
        var tv: Timeval = .{ .sec = 15, .usec = 0 };
        const sol_socket: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
        const rcvtimeo: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1006 else 20;
        _ = setsockopt(fd, sol_socket, rcvtimeo, &tv, @sizeOf(Timeval));
    }
    var request: abi.Buf = undefined;
    if_buf_init(&request);
    defer if_buf_free(&request);
    _ = if_buf_appendf(&request, "CONNECT %s:%d HTTP/1.1\r\nHost: %s:%d\r\n", host, port, host, port);
    if (proxy.auth) |auth| _ = if_buf_appendf(&request, "Proxy-Authorization: %s\r\n", auth);
    _ = if_buf_append_str(&request, "Proxy-Connection: close\r\n\r\n");
    const request_text: [*:0]const u8 = if_buf_cstr(&request) orelse "";
    if (sendAll(fd, request_text, request.len) != abi.OK) {
        closeSock(fd);
        setErr(err, errcap, "failed to send proxy CONNECT request");
        return abi.ERR_NETWORK;
    }
    var response: abi.Buf = undefined;
    if_buf_init(&response);
    defer if_buf_free(&response);
    const proxy_deadline = nowMonoMsNet() + @min(@as(i64, 15000), fetchDeadlineRemainingMs(15000));
    while (response.len < 16384) {
        if (fetchDeadlineExpired() or nowMonoMsNet() >= proxy_deadline) {
            closeSock(fd);
            setErr(err, errcap, "proxy CONNECT timed out");
            return abi.ERR_NETWORK;
        }
        var ch: [1]u8 = undefined;
        const n = recv(fd, &ch, 1, 0);
        if (n < 0) {
            if (isInterrupted()) continue;
            const e = errnoValue();
            closeSock(fd);
            if (err) |ep| {
                if (errcap > 0) _ = c.snprintf(ep, errcap, "failed to receive proxy CONNECT response (errno=%d)", e);
            }
            return abi.ERR_NETWORK;
        }
        if (n == 0) break;
        if (if_buf_append_char(&response, ch[0]) != abi.OK) {
            closeSock(fd);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        }
        if (response.data) |data| {
            if (response.len >= 4 and c.memcmp(data + response.len - 4, "\r\n\r\n", 4) == 0) break;
            if (response.len >= 2 and c.memcmp(data + response.len - 2, "\n\n", 2) == 0) break;
        }
    }
    const response_text: [*:0]const u8 = if_buf_cstr(&response) orelse "";
    var status: c_int = 0;
    var any_digit = false;
    var i: usize = 0;
    const response_slice = abi.sliceZ(response_text);
    while (i < response_slice.len and response_slice[i] != ' ') i += 1;
    while (i < response_slice.len and response_slice[i] == ' ') i += 1;
    while (i < response_slice.len and response_slice[i] >= '0' and response_slice[i] <= '9') : (i += 1) {
        status = status * 10 + (response_slice[i] - '0');
        any_digit = true;
    }
    if (!any_digit or status < 200 or status >= 300) {
        closeSock(fd);
        if (any_digit) {
            const e = err orelse return abi.ERR_NETWORK;
            if (errcap > 0) _ = c.snprintf(e, errcap, "proxy CONNECT failed with status %d", status);
        } else {
            setErr(err, errcap, "proxy CONNECT failed: invalid proxy response");
        }
        return abi.ERR_NETWORK;
    }
    out_fd.* = fd;
    return abi.OK;
}

extern "c" fn nanosleep(req: *const abi.c.Timespec, rem: ?*abi.c.Timespec) c_int;
fn proxyConnectTunnel(proxy: *const Proxy, host: [*:0]const u8, port: c_int, out_fd: *Sock, err: ?[*]u8, errcap: usize) c_int {
    var attempt: usize = 0;
    while (true) : (attempt += 1) {
        const rc = proxyConnectTunnelOnce(proxy, host, port, out_fd, err, errcap);
        if (rc == abi.OK) return rc;
        if (attempt >= 2) return rc;
        const msg: []const u8 = if (err) |e| abi.sliceZ(@ptrCast(e)) else "";
        const transient = (findSub(msg.ptr, msg.len, 0, "failed to receive proxy CONNECT response") != null) or findSub(msg.ptr, msg.len, 0, "failed to connect to proxy") != null or findSub(msg.ptr, msg.len, 0, "invalid proxy response") != null or findSub(msg.ptr, msg.len, 0, "status 502") != null or findSub(msg.ptr, msg.len, 0, "status 503") != null or findSub(msg.ptr, msg.len, 0, "status 504") != null;
        if (!transient) return rc;
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 300_000_000 * @as(i64, @intCast(attempt + 1)) };
        _ = nanosleep(&ts, null);
    }
}

const Cookie = struct {
    name: [*:0]u8,
    value: [*:0]u8,
    domain: [*:0]u8,
    path: [*:0]u8,
    host_only: bool,
    secure: bool,
    expires_at: i64 = 0,
    samesite: u8 = 0,
    samesite_explicit: bool = false,
    partitioned: bool = false,
    partition_key: ?[*:0]u8 = null,
    created_at: i64 = 0,
    container_id: u32 = 0,
    tor_on: bool = false,
    private_flag: bool = false,
};
const CookieContext = struct {
    top_host: ?[*:0]const u8 = null,
    top_https: bool = true,
    is_top_level: bool = true,
    method: [*:0]const u8 = "GET",
};
var cookie_ctx_top_host: ?[*:0]u8 = null;
var cookie_ctx_top_https: bool = true;
var cookie_ctx_is_top_level: bool = true;
var cookie_ctx_set: bool = false;
var cookie_ctx_lock: u32 = 0;
fn cookieCtxLock() void {
    while (@atomicRmw(u32, &cookie_ctx_lock, .Xchg, 1, .acquire) != 0) spinYield();
}
fn cookieCtxUnlock() void {
    @atomicStore(u32, &cookie_ctx_lock, 0, .release);
}
export fn if_http_set_cookie_context(top_host: ?[*:0]const u8, top_https: bool, is_top_level: bool) callconv(.c) void {
    const copy = if (top_host) |h| abi.dupeZ(h) else null;
    cookieCtxLock();
    c.free(cookie_ctx_top_host);
    cookie_ctx_top_host = copy;
    cookie_ctx_top_https = top_https;
    cookie_ctx_is_top_level = is_top_level;
    cookie_ctx_set = top_host != null;
    cookieCtxUnlock();
}
export fn if_http_clear_cookie_context() callconv(.c) void {
    cookieCtxLock();
    c.free(cookie_ctx_top_host);
    cookie_ctx_top_host = null;
    cookie_ctx_set = false;
    cookieCtxUnlock();
}
fn cookieCtxSnapshot(top_host_buf: *[512]u8, is_https: bool) CookieContext {
    cookieCtxLock();
    defer cookieCtxUnlock();
    var top_host: ?[*:0]const u8 = null;
    if (cookie_ctx_set) {
        if (cookie_ctx_top_host) |h| {
            const n = @min(c.strlen(h), top_host_buf.len - 1);
            _ = c.memcpy(top_host_buf, h, n);
            top_host_buf[n] = 0;
            top_host = @ptrCast(top_host_buf);
        }
    }
    return .{
        .top_host = top_host,
        .top_https = if (cookie_ctx_set) cookie_ctx_top_https else is_https,
        .is_top_level = if (cookie_ctx_set) cookie_ctx_is_top_level else true,
        .method = "GET",
    };
}
fn cookieSiteKey(host: [*:0]const u8, out: [*]u8, cap: usize) bool {
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    if (if_registrable_domain_ex(host, false, &buf) == abi.OK and buf.len > 0 and buf.len < cap) {
        const text: [*]const u8 = buf.data.?;
        _ = c.memcpy(out, text, buf.len);
        out[buf.len] = 0;
        return true;
    }
    const len = c.strlen(host);
    if (len >= cap) return false;
    _ = c.memcpy(out, host, len + 1);
    return true;
}
fn cookieSameSite(top_host: [*:0]const u8, top_https: bool, host: [*:0]const u8, is_https: bool) bool {
    if (top_https != is_https) return false;
    if (ciEqZ(top_host, host)) return true;
    return if_psl_same_registrable_domain(top_host, host, false);
}

var cookie_jar: ?[*]Cookie = null;
var cookie_count: usize = 0;
var cookie_cap: usize = 0;

fn cookieDomainMatches(cookie: *const Cookie, host: []const u8) bool {
    const domain = abi.sliceZ(cookie.domain);
    if (ciEqSlice(host, domain)) return true;
    if (cookie.host_only) return false;
    if (host.len > domain.len and host[host.len - domain.len - 1] == '.') {
        return ciEqSlice(host[host.len - domain.len ..], domain);
    }
    return false;
}

fn freeCookie(cookie: *Cookie) void {
    c.free(cookie.name);
    c.free(cookie.value);
    c.free(cookie.domain);
    c.free(cookie.path);
    c.free(cookie.partition_key);
}

fn removeCookieAt(index: usize) void {
    const jar = cookie_jar orelse return;
    freeCookie(&jar[index]);
    var i = index;
    while (i + 1 < cookie_count) : (i += 1) jar[i] = jar[i + 1];
    cookie_count -= 1;
}

export fn if_http_clear_cookies() callconv(.c) void {
    netStateLock();
    defer netStateUnlock();
    var i: usize = 0;
    while (i < cookie_count) : (i += 1) {
        if (cookie_jar) |jar| freeCookie(&jar[i]);
    }
    c.free(cookie_jar);
    cookie_jar = null;
    cookie_count = 0;
    cookie_cap = 0;
}

export fn if_http_cookie_count() callconv(.c) usize {
    netStateLock();
    defer netStateUnlock();
    return cookie_count;
}
export fn if_net_clear_partition_cookies(container_id: u32, private_flag: c_int) callconv(.c) usize {
    netStateLock();
    defer netStateUnlock();
    var removed: usize = 0;
    var i: usize = 0;
    while (i < cookie_count) {
        const jar = cookie_jar orelse break;
        if (jar[i].container_id == container_id and jar[i].private_flag == (private_flag != 0)) {
            removeCookieAt(i);
            removed += 1;
        } else {
            i += 1;
        }
    }
    return removed;
}

fn cookieTrustworthy(host: []const u8, is_https: bool) bool {
    if (is_https) return true;
    if (ciEqSlice(host, "localhost")) return true;
    if (host.len > 10 and ciEqSlice(host[host.len - 10 ..], ".localhost")) return true;
    var v4: [4]u8 = undefined;
    if (parseIpv4(host, &v4)) return v4[0] == 127;
    return ciEqSlice(host, "::1");
}
fn cookieNameHasPrefix(name: []const u8, prefix: []const u8) bool {
    return name.len > prefix.len and ciEqSlice(name[0..prefix.len], prefix);
}
fn storeCookieCtx(host: [*:0]const u8, is_https: bool, request_path: [*:0]const u8, header_value: [*:0]const u8, top_host_in: ?[*:0]const u8) void {
    netStateLock();
    defer netStateUnlock();
    const text = abi.sliceZ(header_value);
    if (text.len > 8192) return;
    var first_end: usize = 0;
    while (first_end < text.len and text[first_end] != ';') first_end += 1;
    const pair = trimSlice(text[0..first_end]);
    var eq: ?usize = null;
    var i: usize = 0;
    while (i < pair.len) : (i += 1) {
        if (pair[i] == '=') {
            eq = i;
            break;
        }
    }
    const eq_at = eq orelse return;
    const name_slice = trimSlice(pair[0..eq_at]);
    const value_slice = trimSlice(pair[eq_at + 1 ..]);
    if (name_slice.len == 0 or name_slice.len > 256 or value_slice.len > 4096) return;
    for (name_slice) |ch| {
        if (ch <= 0x20 or ch >= 0x7f or ch == '(' or ch == ')' or ch == '<' or ch == '>' or ch == '@' or ch == ',' or ch == ';' or ch == ':' or ch == '\\' or ch == '"' or ch == '/' or ch == '[' or ch == ']' or ch == '?' or ch == '=' or ch == '{' or ch == '}') return;
    }
    for (value_slice) |ch| {
        if (ch < 0x20 or ch == 0x7f or ch == ';') return;
    }
    var host_slice: []const u8 = abi.sliceZ(host);
    if (host_slice.len > 1 and host_slice[host_slice.len - 1] == '.') host_slice = host_slice[0 .. host_slice.len - 1];
    if (host_slice.len > 2 and host_slice[0] == '[' and host_slice[host_slice.len - 1] == ']') {
        host_slice = host_slice[1 .. host_slice.len - 1];
    }
    const trustworthy = cookieTrustworthy(host_slice, is_https);
    var domain_slice: []const u8 = host_slice;
    var path_slice: []const u8 = "/";
    const req_path = abi.sliceZ(request_path);
    if (req_path.len > 1 and req_path[0] == '/') {
        var last_slash: usize = 0;
        for (0..req_path.len) |j| {
            if (req_path[j] == '/') last_slash = j;
        }
        if (last_slash > 0) path_slice = req_path[0..last_slash];
    }
    var host_only = true;
    var domain_attr = false;
    var secure = false;
    var remove = false;
    var expires_at: i64 = 0;
    var max_age_seen = false;
    var samesite: u8 = 0;
    var samesite_explicit = false;
    var partitioned = false;
    var pos = first_end;
    while (pos < text.len) {
        var seg_end = pos + 1;
        while (seg_end < text.len and text[seg_end] != ';') seg_end += 1;
        const segment = trimSlice(text[pos + 1 .. seg_end]);
        var seg_eq: ?usize = null;
        i = 0;
        while (i < segment.len) : (i += 1) {
            if (segment[i] == '=') {
                seg_eq = i;
                break;
            }
        }
        const attr_name = trimSlice(if (seg_eq) |at| segment[0..at] else segment);
        const attr_value = if (seg_eq) |at| trimSlice(segment[at + 1 ..]) else "";
        if (ciEqSlice(attr_name, "domain") and attr_value.len > 0) {
            var domain_value = attr_value;
            if (domain_value[0] == '.') domain_value = domain_value[1..];
            if (domain_value.len > 1 and domain_value[domain_value.len - 1] == '.') domain_value = domain_value[0 .. domain_value.len - 1];
            if (domain_value.len == 0 or domain_value.len > 253) return;
            const host_matches = ciEqSlice(host_slice, domain_value) or (host_slice.len > domain_value.len and host_slice[host_slice.len - domain_value.len - 1] == '.' and ciEqSlice(host_slice[host_slice.len - domain_value.len ..], domain_value));
            if (!host_matches) return;
            var domain_buf: [256]u8 = undefined;
            _ = c.memcpy(&domain_buf, domain_value.ptr, domain_value.len);
            domain_buf[domain_value.len] = 0;
            if (!ciEqSlice(host_slice, domain_value) and if_is_public_suffix(@ptrCast(&domain_buf), false)) return;
            domain_slice = domain_value;
            host_only = false;
            domain_attr = true;
        } else if (ciEqSlice(attr_name, "path") and attr_value.len > 0 and attr_value.len <= 1024 and attr_value[0] == '/') {
            var path_ok = true;
            for (attr_value) |ch| {
                if (ch < 0x20 or ch == 0x7f or ch == ';') path_ok = false;
            }
            if (path_ok) path_slice = attr_value;
        } else if (ciEqSlice(attr_name, "secure")) {
            secure = true;
        } else if (ciEqSlice(attr_name, "partitioned")) {
            partitioned = true;
        } else if (ciEqSlice(attr_name, "samesite")) {
            samesite_explicit = true;
            if (ciEqSlice(attr_value, "strict")) {
                samesite = 1;
            } else if (ciEqSlice(attr_value, "lax")) {
                samesite = 0;
            } else if (ciEqSlice(attr_value, "none")) {
                samesite = 2;
            }
        } else if (ciEqSlice(attr_name, "expires") and !max_age_seen and attr_value.len > 0 and attr_value.len < 128) {
            var date_buf: [128]u8 = undefined;
            _ = c.memcpy(&date_buf, attr_value.ptr, attr_value.len);
            date_buf[attr_value.len] = 0;
            const parsed_date = parseHttpDate(@ptrCast(&date_buf));
            if (parsed_date > 0) {
                expires_at = parsed_date;
                if (expires_at <= nowUnixNet()) remove = true;
            }
        } else if (ciEqSlice(attr_name, "max-age")) {
            var negative = false;
            var digits_value: i64 = 0;
            var any_digit = false;
            var valid = attr_value.len > 0;
            for (attr_value) |ch| {
                if (ch == '-' and !any_digit and !negative) {
                    negative = true;
                } else if (ch >= '0' and ch <= '9') {
                    digits_value = digits_value * 10 + (ch - '0');
                    if (digits_value > 34560000) digits_value = 34560000;
                    any_digit = true;
                } else {
                    valid = false;
                    break;
                }
            }
            if (valid and any_digit) {
                max_age_seen = true;
                if (negative or digits_value <= 0) {
                    remove = true;
                } else {
                    expires_at = nowUnixNet() + digits_value;
                    remove = false;
                }
            }
        }
        pos = seg_end;
    }
    if (secure and !trustworthy) return;
    if (samesite == 2 and !secure) return;
    if (partitioned and (!secure or samesite != 2)) return;
    if (cookieNameHasPrefix(name_slice, "__secure-") and (!secure or !trustworthy)) return;
    if (cookieNameHasPrefix(name_slice, "__host-") and (!secure or !trustworthy or domain_attr or !ciEqSlice(path_slice, "/"))) return;
    if (!trustworthy) {
        var j: usize = 0;
        while (j < cookie_count) : (j += 1) {
            const jar = cookie_jar orelse break;
            if (jar[j].secure and partitionMatches(jar[j].container_id, jar[j].tor_on, jar[j].private_flag) and ciEqSlice(abi.sliceZ(jar[j].name), name_slice) and ciEqSlice(abi.sliceZ(jar[j].domain), domain_slice) and ciEqSlice(abi.sliceZ(jar[j].path), path_slice)) return;
        }
    }
    var partition_key_buf: [256]u8 = undefined;
    var partition_key_slice: ?[]const u8 = null;
    if (partitioned) {
        var ctx_host_buf: [512]u8 = undefined;
        const ctx_snap = cookieCtxSnapshot(&ctx_host_buf, true);
        const top_host: [*:0]const u8 = top_host_in orelse ctx_snap.top_host orelse host;
        if (!cookieSiteKey(top_host, &partition_key_buf, partition_key_buf.len)) return;
        partition_key_slice = abi.sliceZ(@ptrCast(&partition_key_buf));
    }
    i = 0;
    while (i < cookie_count) {
        const jar = cookie_jar orelse break;
        const same_partition = blk: {
            if (jar[i].partitioned != partitioned) break :blk false;
            if (!partitioned) break :blk true;
            const existing = jar[i].partition_key orelse break :blk false;
            break :blk ciEqSlice(abi.sliceZ(existing), partition_key_slice.?);
        };
        if (partitionMatches(jar[i].container_id, jar[i].tor_on, jar[i].private_flag) and ciEqSlice(abi.sliceZ(jar[i].name), name_slice) and ciEqSlice(abi.sliceZ(jar[i].domain), domain_slice) and ciEqSlice(abi.sliceZ(jar[i].path), path_slice) and same_partition) {
            removeCookieAt(i);
        } else {
            i += 1;
        }
    }
    if (remove) return;
    var same_domain: usize = 0;
    var oldest_same: ?usize = null;
    var di: usize = 0;
    while (di < cookie_count) : (di += 1) {
        const jar = cookie_jar orelse break;
        if (ciEqSlice(abi.sliceZ(jar[di].domain), domain_slice)) {
            same_domain += 1;
            if (oldest_same == null) oldest_same = di;
        }
    }
    if (same_domain >= 50) {
        if (oldest_same) |at| removeCookieAt(at);
    }
    if (cookie_count >= 256) removeCookieAt(0);
    if (cookie_count == cookie_cap) {
        const next_cap: usize = if (cookie_cap != 0) cookie_cap * 2 else 16;
        const grown = c.realloc(cookie_jar, next_cap * @sizeOf(Cookie)) orelse return;
        cookie_jar = @ptrCast(@alignCast(grown));
        cookie_cap = next_cap;
    }
    const name = dupeSliceZ(name_slice) orelse return;
    const value = dupeSliceZ(value_slice) orelse {
        c.free(name);
        return;
    };
    const domain = dupeSliceZ(domain_slice) orelse {
        c.free(name);
        c.free(value);
        return;
    };
    const path = dupeSliceZ(path_slice) orelse {
        c.free(name);
        c.free(value);
        c.free(domain);
        return;
    };
    var partition_key: ?[*:0]u8 = null;
    if (partition_key_slice) |key_slice| {
        partition_key = dupeSliceZ(key_slice) orelse {
            c.free(name);
            c.free(value);
            c.free(domain);
            c.free(path);
            return;
        };
    }
    const jar = cookie_jar orelse return;
    jar[cookie_count] = .{
        .name = name,
        .value = value,
        .domain = domain,
        .path = path,
        .host_only = host_only,
        .secure = secure,
        .expires_at = expires_at,
        .samesite = samesite,
        .samesite_explicit = samesite_explicit,
        .partitioned = partitioned,
        .partition_key = partition_key,
        .created_at = nowUnixNet(),
        .container_id = partition_container_id,
        .tor_on = torEnvEnabled(),
        .private_flag = partition_private,
    };
    cookie_count += 1;
}

fn storeResponseCookies(host: [*:0]const u8, is_https: bool, request_path: [*:0]const u8, resp: *const abi.HttpResponse) void {
    const headers = resp.headers orelse return;
    var i: usize = 0;
    while (i < resp.header_len) : (i += 1) {
        if (headers[i].name) |name| {
            if (ciEqZ(name, "set-cookie")) {
                if (headers[i].value) |value| storeCookieCtx(host, is_https, request_path, value, null);
            }
        }
    }
}
export fn if_http_store_cookie(host: ?[*:0]const u8, is_https: bool, request_path: ?[*:0]const u8, header_value: ?[*:0]const u8) callconv(.c) void {
    const h = host orelse return;
    const v = header_value orelse return;
    storeCookieCtx(h, is_https, request_path orelse "/", v, null);
}
export fn if_http_store_cookie_ctx(host: ?[*:0]const u8, is_https: bool, request_path: ?[*:0]const u8, header_value: ?[*:0]const u8, top_host: ?[*:0]const u8) callconv(.c) void {
    const h = host orelse return;
    const v = header_value orelse return;
    storeCookieCtx(h, is_https, request_path orelse "/", v, top_host);
}

fn appendCookieHeaderCtx(request: *abi.Buf, host: [*:0]const u8, path: [*:0]const u8, is_https: bool, ctx: CookieContext) void {
    netStateLock();
    defer netStateUnlock();
    const jar = cookie_jar orelse return;
    var host_slice = abi.sliceZ(host);
    if (host_slice.len > 2 and host_slice[0] == '[' and host_slice[host_slice.len - 1] == ']') {
        host_slice = host_slice[1 .. host_slice.len - 1];
    }
    const trustworthy = cookieTrustworthy(host_slice, is_https);
    const path_slice = abi.sliceZ(path);
    const now = nowUnixNet();
    const top_host: [*:0]const u8 = ctx.top_host orelse host;
    const same_site = cookieSameSite(top_host, ctx.top_https, host, is_https);
    const method_safe = ciEqZ(ctx.method, "GET") or ciEqZ(ctx.method, "HEAD") or ciEqZ(ctx.method, "OPTIONS") or ciEqZ(ctx.method, "TRACE");
    var top_site_key: [256]u8 = undefined;
    const have_top_site_key = cookieSiteKey(top_host, &top_site_key, top_site_key.len);
    var matches: [256]usize = undefined;
    var match_count: usize = 0;
    var i: usize = 0;
    while (i < cookie_count) : (i += 1) {
        const cookie = &jar[i];
        if (!partitionMatches(cookie.container_id, cookie.tor_on, cookie.private_flag)) continue;
        if (cookie.expires_at != 0 and cookie.expires_at <= now) continue;
        if (cookie.secure and !trustworthy) continue;
        if (!same_site) {
            if (cookie.samesite == 1) continue;
            if (cookie.samesite == 0) {
                const lax_top_safe = ctx.is_top_level and method_safe;
                const lax_allow_unsafe = ctx.is_top_level and !cookie.samesite_explicit and ciEqZ(ctx.method, "POST") and cookie.created_at != 0 and now - cookie.created_at < 120;
                if (!lax_top_safe and !lax_allow_unsafe) continue;
            }
        }
        if (cookie.partitioned) {
            const key = cookie.partition_key orelse continue;
            if (!have_top_site_key or !ciEqZ(key, @ptrCast(&top_site_key))) continue;
        }
        if (!cookieDomainMatches(cookie, host_slice)) continue;
        const cookie_path = abi.sliceZ(cookie.path);
        if (path_slice.len < cookie_path.len) continue;
        if (c.memcmp(path_slice.ptr, cookie_path.ptr, cookie_path.len) != 0) continue;
        if (path_slice.len > cookie_path.len and cookie_path[cookie_path.len - 1] != '/' and path_slice[cookie_path.len] != '/') continue;
        if (match_count < matches.len) {
            matches[match_count] = i;
            match_count += 1;
        }
    }
    var a: usize = 1;
    while (a < match_count) : (a += 1) {
        const key = matches[a];
        const key_len = c.strlen(jar[key].path);
        var b = a;
        while (b > 0) {
            const prev_len = c.strlen(jar[matches[b - 1]].path);
            if (prev_len > key_len) break;
            if (prev_len == key_len and jar[matches[b - 1]].created_at <= jar[key].created_at) break;
            matches[b] = matches[b - 1];
            b -= 1;
        }
        matches[b] = key;
    }
    var started = false;
    var cookie_bytes: usize = 0;
    for (0..match_count) |m| {
        const cookie = &jar[matches[m]];
        const pair_len = c.strlen(cookie.name) + 1 + c.strlen(cookie.value) + 2;
        if (cookie_bytes + pair_len > 16384) continue;
        cookie_bytes += pair_len;
        if (!started) {
            _ = if_buf_append_str(request, "Cookie: ");
            started = true;
        } else {
            _ = if_buf_append_str(request, "; ");
        }
        _ = if_buf_append_str(request, cookie.name);
        _ = if_buf_append_char(request, '=');
        _ = if_buf_append_str(request, cookie.value);
    }
    if (started) _ = if_buf_append_str(request, "\r\n");
}

fn appendCookieHeader(request: *abi.Buf, host: [*:0]const u8, path: [*:0]const u8, is_https: bool, method: [*:0]const u8) void {
    var top_host_buf: [512]u8 = undefined;
    var ctx = cookieCtxSnapshot(&top_host_buf, is_https);
    ctx.method = method;
    appendCookieHeaderCtx(request, host, path, is_https, ctx);
}
export fn if_http_cookie_header(host: ?[*:0]const u8, path: ?[*:0]const u8, is_https: bool, top_host: ?[*:0]const u8, top_https: bool, is_top_level: bool, method: ?[*:0]const u8, out: ?[*]u8, out_cap: usize) callconv(.c) c_int {
    const h = host orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (out_cap == 0) return abi.ERR_INVALID;
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    appendCookieHeaderCtx(&buf, h, path orelse "/", is_https, .{
        .top_host = top_host,
        .top_https = top_https,
        .is_top_level = is_top_level,
        .method = method orelse "GET",
    });
    if (buf.len == 0) {
        o[0] = 0;
        return 0;
    }
    const text: [*]const u8 = buf.data.?;
    const value_len = buf.len - 10;
    if (value_len + 1 > out_cap) return abi.ERR_INVALID;
    _ = c.memcpy(o, text + 8, value_len);
    o[value_len] = 0;
    return @intCast(value_len);
}

fn connectTls(host: [*:0]const u8, port: c_int, proxy: ?*const Proxy, out: *?*TlsConn, err: ?[*]u8, errcap: usize) c_int {
    return connectTlsAlpn(host, port, proxy, out, err, errcap, "h2,http/1.1");
}
fn alpnTextForMode(mode: u8) [*:0]const u8 {
    return switch (mode) {
        1 => "http/1.1",
        2 => "h2",
        else => "h2,http/1.1",
    };
}
fn connectTlsAlpn(host: [*:0]const u8, port: c_int, proxy: ?*const Proxy, out: *?*TlsConn, err: ?[*]u8, errcap: usize, alpn_text: [*:0]const u8) c_int {
    out.* = null;
    var svcb_info = SvcbWireInfo{};
    if (proxy == null) svcbEchWire(host, &svcb_info);
    var bundle_opt: ?*CaBundle = null;
    const load_rc = loadCaBundle(&bundle_opt, err, errcap);
    const bundle = bundle_opt orelse return load_rc;
    if (load_rc != abi.OK) return load_rc;
    defer freeCaBundle(bundle);
    const stack_cap = bundle.count + 16;
    const lo_mem = c.malloc(stack_cap * @sizeOf(usize)) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    defer c.free(lo_mem);
    const hi_mem = c.malloc(stack_cap * @sizeOf(usize)) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    defer c.free(hi_mem);
    const lo_stack: [*]usize = @ptrCast(@alignCast(lo_mem));
    const hi_stack: [*]usize = @ptrCast(@alignCast(hi_mem));
    var sp: usize = 0;
    var chunk_end = bundle.count;
    while (chunk_end > 0) {
        const chunk_start = if (chunk_end > 16384) chunk_end - 16384 else 0;
        lo_stack[sp] = chunk_start;
        hi_stack[sp] = chunk_end;
        sp += 1;
        chunk_end = chunk_start;
    }
    var saw_chain_failure = false;
    var plain_hello = false;
    while (sp > 0) {
        if (fetchDeadlineExpired()) {
            setErr(err, errcap, "TLS connection timed out");
            return abi.ERR_NETWORK;
        }
        sp -= 1;
        const lo = lo_stack[sp];
        const hi = hi_stack[sp];
        const opts = TlsOptions{
            .hostname = host,
            .alpn = alpn_text,
            .ca_der = null,
            .ca_der_len = 0,
            .ca_pem = bundle.data + bundle.starts[lo],
            .ca_pem_len = bundle.ends[hi - 1] - bundle.starts[lo],
            .now_unix = 0,
            .timeout_ms = @intCast(@max(fetchDeadlineRemainingMs(15000), 1)),
            .flags = if (plain_hello) TLS_FLAG_DISABLE_GREASE_ECH | TLS_FLAG_DISABLE_CERT_COMPRESSION | TLS_FLAG_DISABLE_MLKEM_SHARE else 0,
        };
        var conn: ?*TlsConn = null;
        var attempt_err: [512]u8 = undefined;
        attempt_err[0] = 0;
        var rc: c_int = abi.OK;
        if (proxy) |proxy_ptr| {
            var tunnel_fd: Sock = invalid_sock;
            const tunnel_rc = proxyConnectTunnel(proxy_ptr, host, port, &tunnel_fd, err, errcap);
            if (tunnel_rc != abi.OK) return tunnel_rc;
            const fd_int: c_int = if (builtin.os.tag == .windows) @bitCast(@as(u32, @truncate(tunnel_fd))) else tunnel_fd;
            rc = if_tls_connect_fd(fd_int, &opts, &conn, &attempt_err, attempt_err.len);
        } else {
            rc = connectTlsAttempt(host, port, &opts, &conn, &attempt_err, attempt_err.len, &svcb_info);
        }
        if (rc == abi.OK) {
            out.* = conn;
            return abi.OK;
        }
        const attempt_text: [*:0]const u8 = @ptrCast(&attempt_err);
        if (rc == ERR_CERT and c.strcmp(attempt_text, "certificate chain verification failed") == 0) {
            saw_chain_failure = true;
            continue;
        }
        if (rc == ERR_CERT and c.strcmp(attempt_text, "no valid trust anchor supplied") == 0) {
            if (hi - lo > 1 and sp + 2 <= stack_cap) {
                const mid = lo + (hi - lo) / 2;
                lo_stack[sp] = mid;
                hi_stack[sp] = hi;
                sp += 1;
                lo_stack[sp] = lo;
                hi_stack[sp] = mid;
                sp += 1;
            }
            continue;
        }
        if (rc == ERR_TLS and !plain_hello and proxy == null and !fetchDeadlineExpired()) {
            plain_hello = true;
            lo_stack[sp] = lo;
            hi_stack[sp] = hi;
            sp += 1;
            continue;
        }
        if (attempt_text[0] != 0) {
            setErr(err, errcap, attempt_text);
        } else {
            setErr(err, errcap, "TLS connection failed");
        }
        return rc;
    }
    if (saw_chain_failure) {
        setErr(err, errcap, "certificate chain verification failed: no trust anchor in the CA bundle verified the server certificate");
    } else {
        setErr(err, errcap, "certificate verification failed: no usable trust anchor in the CA bundle");
    }
    return ERR_CERT;
}

fn isHttpTokenChar(ch: u8) bool {
    if ((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9')) return true;
    return switch (ch) {
        '!', '#', '$', '%', '&', '\'', '*', '+', '-', '.', '^', '_', '`', '|', '~' => true,
        else => false,
    };
}
fn validTrailerLine(line: []const u8) bool {
    var colon: usize = 0;
    while (colon < line.len and line[colon] != ':') colon += 1;
    if (colon == 0 or colon >= line.len) return false;
    for (line[0..colon]) |ch| {
        if (!isHttpTokenChar(ch)) return false;
    }
    for (line[colon + 1 ..]) |ch| {
        if ((ch < 0x20 and ch != '\t') or ch == 0x7f) return false;
    }
    return true;
}
const ResponseTracker = struct {
    header_end: ?usize = null,
    scan_from: usize = 0,
    status: usize = 0,
    content_length: ?usize = null,
    chunked: bool = false,
    both_framing: bool = false,
    complete: bool = false,
    reusable: bool = false,
    invalid: bool = false,
    interim_end: ?usize = null,
    chunk_pos: usize = 0,
    chunk_remaining: ?usize = null,
    in_trailers: bool = false,
    trailer_bytes: usize = 0,
    fn update(self: *ResponseTracker, data: [*]const u8, len: usize, is_head: bool) void {
        if (self.complete or self.invalid) return;
        if (self.header_end == null) {
            var i = self.scan_from;
            var found: ?usize = null;
            while (i + 2 <= len) : (i += 1) {
                if (i + 4 <= len and data[i] == '\r' and data[i + 1] == '\n' and data[i + 2] == '\r' and data[i + 3] == '\n') {
                    found = i + 4;
                    break;
                }
                if (data[i] == '\n' and data[i + 1] == '\n') {
                    found = i + 2;
                    break;
                }
            }
            if (found == null) {
                self.scan_from = if (len >= 3) len - 3 else 0;
                if (len > 262144) self.invalid = true;
                return;
            }
            const body = found.?;
            var status: usize = 0;
            var pos: usize = 0;
            while (pos < body and data[pos] != ' ') pos += 1;
            while (pos < body and data[pos] == ' ') pos += 1;
            var digits: usize = 0;
            while (pos < body and data[pos] >= '0' and data[pos] <= '9') : (pos += 1) {
                status = status * 10 + (data[pos] - '0');
                digits += 1;
            }
            if (digits != 3) {
                self.invalid = true;
                return;
            }
            self.status = status;
            if (status >= 100 and status < 200 and status != 101) {
                self.interim_end = body;
                return;
            }
            self.header_end = body;
            self.chunk_pos = body;
            var line = findSub(data, len, 0, "\n") orelse body;
            line += 1;
            while (line < body) {
                var line_end = line;
                while (line_end < len and data[line_end] != '\n') line_end += 1;
                var n = line_end - line;
                if (n > 0 and data[line + n - 1] == '\r') n -= 1;
                if (n == 0) break;
                var colon: usize = 0;
                while (colon < n and data[line + colon] != ':') colon += 1;
                if (colon < n) {
                    const name = data[line .. line + colon];
                    var value_start = line + colon + 1;
                    const value_end = line + n;
                    while (value_start < value_end and (data[value_start] == ' ' or data[value_start] == '\t')) value_start += 1;
                    if (ciEqSlice(name, "content-length")) {
                        var value: usize = 0;
                        var any_digit = false;
                        var valid = true;
                        var j = value_start;
                        var seen_space = false;
                        while (j < value_end) : (j += 1) {
                            const ch = data[j];
                            if (ch == ' ' or ch == '\t') {
                                seen_space = true;
                                continue;
                            }
                            if (seen_space) {
                                valid = false;
                                break;
                            }
                            if (ch < '0' or ch > '9') {
                                valid = false;
                                break;
                            }
                            if (value > (64 * 1024 * 1024) / 10) {
                                valid = false;
                                break;
                            }
                            value = value * 10 + (ch - '0');
                            any_digit = true;
                        }
                        if (!valid or !any_digit) {
                            self.invalid = true;
                            return;
                        }
                        if (self.content_length != null and self.content_length.? != value) {
                            self.invalid = true;
                            return;
                        }
                        self.content_length = value;
                    } else if (ciEqSlice(name, "transfer-encoding")) {
                        const value = data[value_start..value_end];
                        var j: usize = 0;
                        while (j < value.len) {
                            while (j < value.len and (value[j] == ',' or value[j] == ' ' or value[j] == '\t')) j += 1;
                            const tok_start = j;
                            while (j < value.len and value[j] != ',' and value[j] != ' ' and value[j] != '\t' and value[j] != ';') j += 1;
                            if (j > tok_start and ciEqSlice(value[tok_start..j], "chunked")) self.chunked = true;
                            while (j < value.len and value[j] != ',') j += 1;
                        }
                    }
                }
                line = line_end + 1;
            }
            if (self.chunked and self.content_length != null) self.both_framing = true;
            if (is_head or status == 204 or status == 304 or status == 101) {
                self.complete = true;
                self.reusable = len == body and status != 101 and !self.both_framing;
                return;
            }
        }
        const body = self.header_end.?;
        if (self.chunked) {
            while (true) {
                if (self.in_trailers) {
                    var line_end = self.chunk_pos;
                    while (line_end < len and data[line_end] != '\n') line_end += 1;
                    if (line_end >= len) return;
                    var n = line_end - self.chunk_pos;
                    if (n > 0 and data[self.chunk_pos + n - 1] == '\r') n -= 1;
                    self.trailer_bytes += line_end - self.chunk_pos + 1;
                    if (self.trailer_bytes > 65536) {
                        self.invalid = true;
                        return;
                    }
                    if (n > 0 and !validTrailerLine(data[self.chunk_pos .. self.chunk_pos + n])) {
                        self.invalid = true;
                        return;
                    }
                    self.chunk_pos = line_end + 1;
                    if (n == 0) {
                        self.complete = true;
                        self.reusable = self.chunk_pos == len and !self.both_framing;
                        return;
                    }
                    continue;
                }
                if (self.chunk_remaining) |remaining| {
                    if (remaining > 0) {
                        const avail = len - self.chunk_pos;
                        if (avail < remaining) {
                            self.chunk_pos = len;
                            self.chunk_remaining = remaining - avail;
                            return;
                        }
                        self.chunk_pos += remaining;
                        self.chunk_remaining = 0;
                    }
                    if (len - self.chunk_pos < 2) {
                        if (len - self.chunk_pos == 1 and data[self.chunk_pos] == '\n') {
                            self.chunk_pos += 1;
                            self.chunk_remaining = null;
                            continue;
                        }
                        return;
                    }
                    if (data[self.chunk_pos] == '\r' and data[self.chunk_pos + 1] == '\n') {
                        self.chunk_pos += 2;
                    } else if (data[self.chunk_pos] == '\n') {
                        self.chunk_pos += 1;
                    } else {
                        self.invalid = true;
                        return;
                    }
                    self.chunk_remaining = null;
                    continue;
                }
                var line_end = self.chunk_pos;
                while (line_end < len and data[line_end] != '\n') line_end += 1;
                if (line_end >= len) {
                    if (len - self.chunk_pos > 8192) self.invalid = true;
                    return;
                }
                var chunk_size: usize = 0;
                var any_digit = false;
                var j = self.chunk_pos;
                while (j < line_end) : (j += 1) {
                    const ch = data[j];
                    var v: usize = 0;
                    if (ch >= '0' and ch <= '9') {
                        v = ch - '0';
                    } else if (ch >= 'a' and ch <= 'f') {
                        v = ch - 'a' + 10;
                    } else if (ch >= 'A' and ch <= 'F') {
                        v = ch - 'A' + 10;
                    } else break;
                    if (chunk_size > (64 * 1024 * 1024) / 16) {
                        self.invalid = true;
                        return;
                    }
                    chunk_size = chunk_size * 16 + v;
                    any_digit = true;
                }
                if (!any_digit) {
                    self.invalid = true;
                    return;
                }
                while (j < line_end and (data[j] == ' ' or data[j] == '\t')) j += 1;
                if (j < line_end and data[j] != '\r') {
                    if (data[j] != ';') {
                        self.invalid = true;
                        return;
                    }
                    while (j < line_end) : (j += 1) {
                        if ((data[j] < 0x20 and data[j] != '\t') or data[j] == 0x7f) {
                            self.invalid = true;
                            return;
                        }
                    }
                }
                self.chunk_pos = line_end + 1;
                if (chunk_size == 0) {
                    self.in_trailers = true;
                } else {
                    self.chunk_remaining = chunk_size;
                }
            }
        }
        if (self.content_length) |needed| {
            if (len - body >= needed) {
                self.complete = true;
                self.reusable = len - body == needed;
            }
            return;
        }
    }
};

fn responseReset(r: *abi.HttpResponse) void {
    if (r.arena) |arena| if_arena_destroy(arena);
    if_buf_free(&r.body);
    c.free(r.final_url);
    _ = c.memset(r, 0, @sizeOf(abi.HttpResponse));
    if_buf_init(&r.body);
}

export fn if_http_response_free(r: ?*abi.HttpResponse) callconv(.c) void {
    const resp = r orelse return;
    if (resp.arena) |arena| if_arena_destroy(arena);
    if_buf_free(&resp.body);
    c.free(resp.final_url);
    _ = c.memset(resp, 0, @sizeOf(abi.HttpResponse));
}

export fn if_http_header(r: ?*const abi.HttpResponse, name: ?[*:0]const u8) callconv(.c) ?[*:0]const u8 {
    const resp = r orelse return null;
    const wanted = name orelse return null;
    const headers = resp.headers orelse return null;
    var i: usize = 0;
    while (i < resp.header_len) : (i += 1) {
        if (headers[i].name) |header_name| {
            if (ciEqZ(header_name, wanted)) return headers[i].value;
        }
    }
    return null;
}

fn indexOfByteSlice(s: []const u8, ch: u8) ?usize {
    for (s, 0..) |b, i| if (b == ch) return i;
    return null;
}
fn decodeChunked(out: *abi.Buf, data: [*]const u8, len: usize, err: ?[*]u8, errcap: usize) c_int {
    var pos: usize = 0;
    while (true) {
        if (pos >= len) {
            if (out.len > 0) return abi.OK;
            setErr(err, errcap, "truncated chunked body");
            return abi.ERR_PARSE;
        }
        var line_end = pos;
        while (line_end < len and data[line_end] != '\n') line_end += 1;
        if (line_end >= len) {
            setErr(err, errcap, "truncated chunk header");
            return abi.ERR_PARSE;
        }
        if (line_end - pos > 8192) {
            setErr(err, errcap, "chunk header too large");
            return abi.ERR_PARSE;
        }
        var line_stop = line_end;
        if (line_stop > pos and data[line_stop - 1] == '\r') line_stop -= 1;
        var i = pos;
        while (i < line_stop and (data[i] == ' ' or data[i] == '\t')) i += 1;
        var chunk_size: usize = 0;
        var any_digit = false;
        while (i < line_stop) : (i += 1) {
            const ch = data[i];
            var v: usize = 0;
            if (ch >= '0' and ch <= '9') {
                v = ch - '0';
            } else if (ch >= 'a' and ch <= 'f') {
                v = ch - 'a' + 10;
            } else if (ch >= 'A' and ch <= 'F') {
                v = ch - 'A' + 10;
            } else break;
            if (chunk_size > (128 * 1024 * 1024 - 15) / 16) {
                setErr(err, errcap, "chunk too large");
                return abi.ERR_PARSE;
            }
            chunk_size = chunk_size * 16 + v;
            any_digit = true;
        }
        if (!any_digit) {
            setErr(err, errcap, "invalid chunk size");
            return abi.ERR_PARSE;
        }
        while (i < line_stop and (data[i] == ' ' or data[i] == '\t')) i += 1;
        if (i < line_stop) {
            if (data[i] != ';') {
                setErr(err, errcap, "invalid chunk extension");
                return abi.ERR_PARSE;
            }
            while (i < line_stop) : (i += 1) {
                if ((data[i] < 0x20 and data[i] != '\t') or data[i] == 0x7f) {
                    setErr(err, errcap, "invalid chunk extension");
                    return abi.ERR_PARSE;
                }
            }
        }
        pos = line_end + 1;
        if (chunk_size == 0) {
            var trailer_bytes: usize = 0;
            while (pos < len) {
                var tend = pos;
                while (tend < len and data[tend] != '\n') tend += 1;
                if (tend >= len) {
                    setErr(err, errcap, "truncated chunk trailer");
                    return abi.ERR_PARSE;
                }
                trailer_bytes += tend - pos + 1;
                if (trailer_bytes > 65536) {
                    setErr(err, errcap, "chunk trailer too large");
                    return abi.ERR_PARSE;
                }
                var tstop = tend;
                if (tstop > pos and data[tstop - 1] == '\r') tstop -= 1;
                if (tstop == pos) return abi.OK;
                if (!validTrailerLine(data[pos..tstop])) {
                    setErr(err, errcap, "malformed chunk trailer");
                    return abi.ERR_PARSE;
                }
                pos = tend + 1;
            }
            setErr(err, errcap, "truncated chunk trailer");
            return abi.ERR_PARSE;
        }
        if (chunk_size > len - pos) {
            setErr(err, errcap, "truncated chunk data");
            return abi.ERR_PARSE;
        }
        if (if_buf_append(out, data + pos, chunk_size) != abi.OK) {
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        }
        pos += chunk_size;
        if (pos + 1 < len and data[pos] == '\r' and data[pos + 1] == '\n') {
            pos += 2;
        } else if (pos < len and data[pos] == '\n') {
            pos += 1;
        } else {
            setErr(err, errcap, "missing chunk terminator");
            return abi.ERR_PARSE;
        }
    }
}
fn headerContainsToken(value: [*:0]const u8, token: []const u8) bool {
    const slice = abi.sliceZ(value);
    if (slice.len < token.len) return false;
    var i: usize = 0;
    while (i + token.len <= slice.len) : (i += 1) {
        if (ciEqSlice(slice[i .. i + token.len], token)) {
            const before_ok = i == 0 or slice[i - 1] == ',' or slice[i - 1] == ' ' or slice[i - 1] == '\t' or slice[i - 1] == ';';
            const after = i + token.len;
            const after_ok = after == slice.len or slice[after] == ',' or slice[after] == ' ' or slice[after] == '\t' or slice[after] == ';';
            if (before_ok and after_ok) return true;
        }
    }
    return false;
}

fn headersTextHasName(text: [*:0]const u8, name: []const u8) bool {
    var pos: usize = 0;
    while (text[pos] != 0) {
        const line_start = pos;
        while (text[pos] != 0 and text[pos] != '\n') pos += 1;
        var line_end = pos;
        if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
        if (text[pos] == '\n') pos += 1;
        var colon = line_start;
        while (colon < line_end and text[colon] != ':') colon += 1;
        if (colon >= line_end) continue;
        var name_end = colon;
        while (name_end > line_start and (text[name_end - 1] == ' ' or text[name_end - 1] == '\t')) name_end -= 1;
        if (ciEqSlice(abi.sliceZ(text)[line_start..name_end], name)) return true;
    }
    return false;
}
fn decodeOneEncoding(token: []const u8, data: [*]const u8, len: usize, out: *?[*]u8, out_len: *usize) c_int {
    out.* = null;
    out_len.* = 0;
    if (ciEqSlice(token, "gzip") or ciEqSlice(token, "x-gzip")) {
        return if_gzip_decompress(data, len, @ptrCast(out), out_len);
    }
    if (ciEqSlice(token, "deflate")) {
        var rc = if_zlib_decompress(data, len, @ptrCast(out), out_len);
        if (rc != abi.OK) {
            c.free(out.*);
            out.* = null;
            out_len.* = 0;
            rc = if_deflate_decompress(data, len, @ptrCast(out), out_len);
        }
        return rc;
    }
    if (ciEqSlice(token, "br")) {
        return compress.if_brotli_decompress(data, len, @ptrCast(out), out_len);
    }
    if (ciEqSlice(token, "zstd")) {
        return compress.if_zstd_decompress(data, len, @ptrCast(out), out_len);
    }
    if (ciEqSlice(token, "dcb")) {
        if (len < 36 or data[0] != 0xff or data[1] != 'D' or data[2] != 'C' or data[3] != 'B') return abi.ERR_PARSE;
        var dict_data: ?[*]u8 = null;
        var dict_len: usize = 0;
        if (!copyCompressionDictionary(data + 4, &dict_data, &dict_len)) return abi.ERR_NOT_FOUND;
        defer c.free(dict_data);
        return compress.if_brotli_decompress_with_dictionary(data + 36, len - 36, dict_data, dict_len, @ptrCast(out), out_len);
    }
    if (ciEqSlice(token, "dcz")) {
        if (len < 40 or data[0] != 0x5e or data[1] != 0x2a or data[2] != 0x4d or data[3] != 0x18 or data[4] != 0x20 or data[5] != 0 or data[6] != 0 or data[7] != 0) return abi.ERR_PARSE;
        var dict_data: ?[*]u8 = null;
        var dict_len: usize = 0;
        if (!copyCompressionDictionary(data + 8, &dict_data, &dict_len)) return abi.ERR_NOT_FOUND;
        defer c.free(dict_data);
        return compress.if_zstd_decompress_with_dictionary(data + 40, len - 40, dict_data, dict_len, @ptrCast(out), out_len);
    }
    if (ciEqSlice(token, "identity")) {
        const copy = abi.allocBytes(len) orelse return abi.ERR_OOM;
        if (len > 0) _ = c.memcpy(copy, data, len);
        out.* = copy;
        out_len.* = len;
        return abi.OK;
    }
    return abi.ERR_UNSUPPORTED;
}
pub fn decodeContentEncoding(resp: *abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int {
    if (resp.body.len == 0) return abi.OK;
    var combined: [1024]u8 = undefined;
    var combined_len: usize = 0;
    var seen_encoding = false;
    if (resp.headers) |hs| {
        for (0..resp.header_len) |hi| {
            const hname = hs[hi].name orelse continue;
            if (!ciEqZ(hname, "content-encoding")) continue;
            const hvalue = hs[hi].value orelse continue;
            const slice = abi.sliceZ(hvalue);
            const extra = slice.len + @as(usize, if (seen_encoding) 1 else 0);
            if (extra > combined.len - combined_len) {
                setErr(err, errcap, "content encoding header too large");
                return abi.ERR_PARSE;
            }
            if (seen_encoding) {
                combined[combined_len] = ',';
                combined_len += 1;
            }
            if (slice.len > 0) _ = c.memcpy(combined[combined_len..].ptr, slice.ptr, slice.len);
            combined_len += slice.len;
            seen_encoding = true;
        }
    }
    if (!seen_encoding) return abi.OK;
    const text = combined[0..combined_len];
    var tokens: [8][]const u8 = undefined;
    var token_count: usize = 0;
    var start: usize = 0;
    while (start <= text.len) {
        var end = start;
        while (end < text.len and text[end] != ',') end += 1;
        const token = trimSlice(text[start..end]);
        if (token.len > 0) {
            if (token_count >= 8) {
                setErr(err, errcap, "too many content encodings");
                return abi.ERR_PARSE;
            }
            tokens[token_count] = token;
            token_count += 1;
        }
        if (end >= text.len) break;
        start = end + 1;
    }
    if (token_count == 0) return abi.OK;
    var current: ?[*]u8 = null;
    var current_len: usize = 0;
    var index = token_count;
    while (index > 0) {
        index -= 1;
        const input: [*]const u8 = if (current) |ptr| ptr else if (resp.body.data) |d| d else "";
        const input_len = if (current != null) current_len else resp.body.len;
        if (input_len > 128 * 1024 * 1024) {
            c.free(current);
            setErr(err, errcap, "compressed response body too large");
            return abi.ERR_NETWORK;
        }
        var decoded: ?[*]u8 = null;
        var decoded_len: usize = 0;
        const rc = decodeOneEncoding(tokens[index], input, input_len, &decoded, &decoded_len);
        c.free(current);
        current = null;
        if (rc == abi.ERR_UNSUPPORTED) {
            setErr(err, errcap, "unsupported content encoding in response");
            return abi.ERR_UNSUPPORTED;
        }
        if (rc != abi.OK or decoded == null) {
            c.free(decoded);
            setErr(err, errcap, "failed to decode compressed response body");
            return abi.ERR_PARSE;
        }
        if (decoded_len > 128 * 1024 * 1024) {
            c.free(decoded);
            setErr(err, errcap, "decoded response body too large");
            return abi.ERR_NETWORK;
        }
        current = decoded;
        current_len = decoded_len;
    }
    if (resp.headers) |hs| {
        for (0..resp.header_len) |hi| {
            const name = hs[hi].name orelse continue;
            if (ciEqZ(name, "content-encoding") or ciEqZ(name, "content-length")) {
                hs[hi].name = null;
                hs[hi].value = null;
            }
        }
    }
    if_buf_free(&resp.body);
    if_buf_init(&resp.body);
    if (current_len > 0 and if_buf_append(&resp.body, current.?, current_len) != abi.OK) {
        c.free(current);
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    }
    c.free(current);
    return abi.OK;
}

export fn if_http_parse_response(r: ?*abi.HttpResponse, data_in: ?[*]const u8, len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const resp = r orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    const data = data_in orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    responseReset(resp);
    resp.arena = if_arena_new(4096);
    if (resp.arena == null) {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    }
    var pos: usize = 0;
    while (pos < len and (data[pos] == '\r' or data[pos] == '\n')) pos += 1;
    var line_end = pos;
    while (line_end < len and data[line_end] != '\n') line_end += 1;
    if (line_end >= len) {
        setErr(err, errcap, "missing status line terminator");
        return abi.ERR_PARSE;
    }
    {
        var n = line_end - pos;
        if (n > 0 and data[pos + n - 1] == '\r') n -= 1;
        if (n < 12 or c.memcmp(data + pos, "HTTP/1.", 7) != 0 or (data[pos + 7] != '0' and data[pos + 7] != '1') or data[pos + 8] != ' ') {
            setErr(err, errcap, "not an HTTP response");
            return abi.ERR_PARSE;
        }
        var status: c_int = 0;
        for (0..3) |di| {
            const ch = data[pos + 9 + di];
            if (ch < '0' or ch > '9') {
                setErr(err, errcap, "invalid HTTP status code");
                return abi.ERR_PARSE;
            }
            status = status * 10 + @as(c_int, ch - '0');
        }
        if (status < 100 or (n > 12 and data[pos + 12] != ' ' and data[pos + 12] != '\t')) {
            setErr(err, errcap, "invalid HTTP status code");
            return abi.ERR_PARSE;
        }
        for (12..n) |ci| {
            if ((data[pos + ci] < 0x20 and data[pos + ci] != '\t') or data[pos + ci] == 0x7f) {
                setErr(err, errcap, "invalid HTTP status line");
                return abi.ERR_PARSE;
            }
        }
        resp.status = status;
    }
    pos = line_end + 1;
    var header_cap: usize = 0;
    while (true) {
        if (pos >= len) {
            setErr(err, errcap, "truncated HTTP headers");
            return abi.ERR_PARSE;
        }
        line_end = pos;
        while (line_end < len and data[line_end] != '\n') line_end += 1;
        if (line_end >= len and pos < len) {
            const n = len - pos;
            if (n == 0 or (n == 1 and data[pos] == '\r')) {
                pos = len;
                break;
            }
            setErr(err, errcap, "truncated HTTP header line");
            return abi.ERR_PARSE;
        }
        var n = line_end - pos;
        if (n > 0 and data[pos + n - 1] == '\r') n -= 1;
        if (n == 0) {
            pos = line_end + 1;
            break;
        }
        var colon: usize = 0;
        while (colon < n and data[pos + colon] != ':') colon += 1;
        if (colon >= n) {
            setErr(err, errcap, "malformed HTTP header line");
            return abi.ERR_PARSE;
        }
        const name_start = pos;
        var name_end = pos + colon;
        while (name_end > name_start and (data[name_end - 1] == ' ' or data[name_end - 1] == '\t')) name_end -= 1;
        var value_start = pos + colon + 1;
        var value_end = pos + n;
        while (value_start < value_end and (data[value_start] == ' ' or data[value_start] == '\t')) value_start += 1;
        while (value_end > value_start and (data[value_end - 1] == ' ' or data[value_end - 1] == '\t')) value_end -= 1;
        if (colon == 0 or name_end != pos + colon) {
            setErr(err, errcap, "malformed HTTP header name");
            return abi.ERR_PARSE;
        }
        for (name_start..name_end) |ni| {
            const ch = data[ni];
            const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == 39 or ch == '*' or ch == '+' or ch == '-' or ch == '.' or ch == '^' or ch == '_' or ch == '`' or ch == '|' or ch == '~';
            if (!ok) {
                setErr(err, errcap, "malformed HTTP header name");
                return abi.ERR_PARSE;
            }
        }
        for (value_start..value_end) |vi| {
            if ((data[vi] < 0x20 and data[vi] != '\t') or data[vi] == 0x7f) {
                setErr(err, errcap, "malformed HTTP header value");
                return abi.ERR_PARSE;
            }
        }
        if (resp.header_len >= 1024) {
            setErr(err, errcap, "too many HTTP headers");
            return abi.ERR_PARSE;
        }
        if (resp.header_len == header_cap) {
            const next_cap: usize = if (header_cap != 0) header_cap * 2 else 16;
            const mem = if_arena_alloc(resp.arena, next_cap * @sizeOf(abi.HttpHeader), @alignOf(abi.HttpHeader)) orelse {
                setErr(err, errcap, "out of memory");
                return abi.ERR_OOM;
            };
            const next: [*]abi.HttpHeader = @ptrCast(@alignCast(mem));
            if (resp.headers) |old| _ = c.memcpy(@ptrCast(next), @ptrCast(old), resp.header_len * @sizeOf(abi.HttpHeader));
            resp.headers = next;
            header_cap = next_cap;
        }
        const headers = resp.headers orelse return abi.ERR_OOM;
        headers[resp.header_len].name = if_arena_strndup(resp.arena, data + name_start, name_end - name_start);
        headers[resp.header_len].value = if_arena_strndup(resp.arena, data + value_start, value_end - value_start);
        if (headers[resp.header_len].name == null or headers[resp.header_len].value == null) {
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        }
        resp.header_len += 1;
        pos = line_end + 1;
    }
    const body_data = data + pos;
    var body_len = len - pos;
    if (resp.status == 101 or resp.status == 204 or resp.status == 304 or (resp.status >= 100 and resp.status < 200)) {
        return abi.OK;
    }
    var chunked = false;
    var te_other = false;
    if (resp.headers) |hs| {
        for (0..resp.header_len) |hi| {
            const hname = hs[hi].name orelse continue;
            if (!ciEqZ(hname, "transfer-encoding")) continue;
            const hvalue = hs[hi].value orelse continue;
            const slice = abi.sliceZ(hvalue);
            var tstart: usize = 0;
            while (tstart <= slice.len) {
                var tend = tstart;
                while (tend < slice.len and slice[tend] != ',') tend += 1;
                var token = trimSlice(slice[tstart..tend]);
                if (indexOfByteSlice(token, ';')) |semi| token = trimSlice(token[0..semi]);
                if (token.len > 0) {
                    if (chunked) {
                        setErr(err, errcap, "chunked transfer encoding not last");
                        return abi.ERR_PARSE;
                    }
                    if (ciEqSlice(token, "chunked")) {
                        chunked = true;
                    } else if (!ciEqSlice(token, "identity")) {
                        te_other = true;
                    }
                }
                if (tend >= slice.len) break;
                tstart = tend + 1;
            }
        }
    }
    if (te_other) {
        setErr(err, errcap, "unsupported transfer encoding");
        return abi.ERR_UNSUPPORTED;
    }
    if (chunked) {
        const chunk_rc = decodeChunked(&resp.body, body_data, body_len, err, errcap);
        if (chunk_rc != abi.OK) return chunk_rc;
        return decodeContentEncoding(resp, err, errcap);
    }
    var cl_value: ?u64 = null;
    if (resp.headers) |hs| {
        for (0..resp.header_len) |hi| {
            const hname = hs[hi].name orelse continue;
            if (!ciEqZ(hname, "content-length")) continue;
            const hvalue = hs[hi].value orelse {
                setErr(err, errcap, "invalid Content-Length");
                return abi.ERR_PARSE;
            };
            const slice = trimSlice(abi.sliceZ(hvalue));
            if (slice.len == 0) {
                setErr(err, errcap, "invalid Content-Length");
                return abi.ERR_PARSE;
            }
            var v: u64 = 0;
            for (slice) |ch| {
                if (ch < '0' or ch > '9') {
                    setErr(err, errcap, "invalid Content-Length");
                    return abi.ERR_PARSE;
                }
                if (v > (18446744073709551615 - 9) / 10) {
                    setErr(err, errcap, "invalid Content-Length");
                    return abi.ERR_PARSE;
                }
                v = v * 10 + (ch - '0');
            }
            if (cl_value) |prev| {
                if (prev != v) {
                    setErr(err, errcap, "conflicting Content-Length");
                    return abi.ERR_PARSE;
                }
            } else cl_value = v;
        }
    }
    if (cl_value) |v| {
        if (v < body_len) body_len = @intCast(v);
    }
    if (body_len > 0 and if_buf_append(&resp.body, body_data, body_len) != abi.OK) {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    }
    return decodeContentEncoding(resp, err, errcap);
}

fn sendAll(fd: Sock, data: [*]const u8, len: usize) c_int {
    var sent: usize = 0;
    var timeouts: usize = 0;
    while (sent < len) {
        if (fetchDeadlineExpired()) return abi.ERR_NETWORK;
        const flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0;
        const n = send(fd, data + sent, @min(len - sent, 1 << 30), flags);
        if (n < 0) {
            if (isInterrupted()) continue;
            if (isRecvTimeoutNet()) {
                timeouts += 1;
                if (timeouts > 120) return abi.ERR_NETWORK;
                continue;
            }
            return abi.ERR_NETWORK;
        }
        if (n == 0) return abi.ERR_NETWORK;
        timeouts = 0;
        sent += @intCast(n);
    }
    return abi.OK;
}

fn sendAllTls(conn: ?*TlsConn, data: [*]const u8, len: usize) c_int {
    var sent: usize = 0;
    while (sent < len) {
        if (fetchDeadlineExpired()) return ERR_TLS;
        const n = if_tls_write(conn, data + sent, len - sent);
        if (n <= 0) return ERR_TLS;
        sent += @intCast(n);
    }
    return abi.OK;
}

fn closeTransport(fd: Sock, tls_conn: ?*TlsConn) void {
    if (tls_conn) |conn| {
        if_tls_close(conn);
    } else if (fd != invalid_sock) {
        closeSock(fd);
    }
}


fn nowUnixNet() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (c.clock_gettime(0, &ts) == 0) return ts.sec;
    return 0;
}
fn nowMonoMsNet() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (c.clock_gettime(1, &ts) == 0) return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
    return 0;
}
threadlocal var batch_deadline_ms: i64 = 0;
threadlocal var batch_start_ms: i64 = 0;
threadlocal var batch_budget_ms: i64 = 0;
threadlocal var fetch_deadline_ms: i64 = 0;
threadlocal var fetch_deadline_start_ms: i64 = 0;
threadlocal var fetch_progress_bytes: u64 = 0;
threadlocal var fetch_deadline_stream: bool = false;
threadlocal var fetch_cancel_flag: ?*i32 = null;
export fn if_http_set_cancel_flag(flag: ?*i32) callconv(.c) void {
    fetch_cancel_flag = flag;
}
export fn if_http_get_cancel_flag() callconv(.c) ?*i32 {
    return fetch_cancel_flag;
}
fn fetchCancelled() bool {
    const flag = fetch_cancel_flag orelse return false;
    return @atomicLoad(i32, flag, .acquire) != 0;
}
export fn if_http_cancel_requested() callconv(.c) bool {
    return fetchCancelled();
}
const CancelSockEntry = struct { flag: ?*i32 = null, owner: usize = 0, fds: [4]Sock = @splat(invalid_sock), depth: usize = 0, overflow: usize = 0, active: bool = false };
var cancel_sock_entries: [128]CancelSockEntry = @splat(.{});
var cancel_sock_lock: u32 = 0;
var cancel_arm_dropped: u64 = 0;
threadlocal var cancel_arm_stack: [16]?*i32 = @splat(null);
threadlocal var cancel_arm_depth: usize = 0;
threadlocal var cancel_arm_overflow: usize = 0;
fn cancelArmPush(flag: ?*i32) void {
    if (cancel_arm_depth < cancel_arm_stack.len) {
        cancel_arm_stack[cancel_arm_depth] = flag;
        cancel_arm_depth += 1;
    } else {
        cancel_arm_overflow += 1;
    }
}
fn cancelArmPop() ?*i32 {
    if (cancel_arm_overflow > 0) {
        cancel_arm_overflow -= 1;
        return fetch_cancel_flag;
    }
    if (cancel_arm_depth == 0) return fetch_cancel_flag;
    cancel_arm_depth -= 1;
    const flag = cancel_arm_stack[cancel_arm_depth];
    cancel_arm_stack[cancel_arm_depth] = null;
    return flag;
}
fn cancelSockLock() void {
    while (@atomicRmw(u32, &cancel_sock_lock, .Xchg, 1, .acquire) != 0) spinYield();
}
fn cancelSockUnlock() void {
    @atomicStore(u32, &cancel_sock_lock, 0, .release);
}
fn cancelSockArm(is_https: bool, fd: Sock, tls_conn: ?*TlsConn) void {
    const flag = fetch_cancel_flag orelse {
        cancelArmPush(null);
        return;
    };
    var sock = fd;
    if (is_https) {
        const fd_int = if_tls_fd(tls_conn);
        if (fd_int < 0) {
            cancelArmPush(null);
            return;
        }
        sock = if (builtin.os.tag == .windows) @intCast(@as(u32, @bitCast(fd_int))) else fd_int;
    }
    if (sock == invalid_sock) {
        cancelArmPush(null);
        return;
    }
    cancelArmPush(flag);
    const me = netThreadId();
    cancelSockLock();
    defer cancelSockUnlock();
    var empty: ?usize = null;
    for (&cancel_sock_entries, 0..) |*e, ei| {
        if (e.active and e.flag == flag and e.owner == me) {
            if (e.depth < e.fds.len) {
                e.fds[e.depth] = sock;
                e.depth += 1;
            } else {
                e.overflow += 1;
            }
            return;
        }
        if (!e.active and empty == null) empty = ei;
    }
    if (empty) |ei| {
        cancel_sock_entries[ei] = .{ .flag = flag, .owner = me, .active = true };
        cancel_sock_entries[ei].fds[0] = sock;
        cancel_sock_entries[ei].depth = 1;
    } else {
        _ = @atomicRmw(u64, &cancel_arm_dropped, .Add, 1, .acq_rel);
    }
}
fn cancelSockDisarm() void {
    const flag = cancelArmPop() orelse return;
    const me = netThreadId();
    cancelSockLock();
    defer cancelSockUnlock();
    for (&cancel_sock_entries) |*e| {
        if (e.active and e.flag == flag and e.owner == me) {
            if (e.overflow > 0) {
                e.overflow -= 1;
            } else if (e.depth > 0) {
                e.depth -= 1;
                e.fds[e.depth] = invalid_sock;
            }
            if (e.depth == 0 and e.overflow == 0) e.active = false;
        }
    }
}
export fn if_http_cancel_shutdown(flag: ?*i32) callconv(.c) c_int {
    const f = flag orelse return 0;
    cancelSockLock();
    defer cancelSockUnlock();
    var count: c_int = 0;
    for (&cancel_sock_entries) |*e| {
        if (e.active and e.flag == f) {
            for (0..e.depth) |di| {
                if (e.fds[di] != invalid_sock) {
                    _ = shutdown(e.fds[di], 2);
                    count += 1;
                }
            }
        }
    }
    return count;
}
fn batchExpired() bool {
    if (fetchCancelled()) return true;
    return batch_deadline_ms != 0 and nowMonoMsNet() >= batch_deadline_ms;
}
threadlocal var fetch_deadline_hard: bool = false;
export fn if_http_thread_deadline_ms() callconv(.c) i64 {
    return if (fetch_deadline_hard) fetch_deadline_ms else 0;
}
export fn if_http_set_thread_deadline_ms(deadline_mono_ms: i64) callconv(.c) i64 {
    const prev: i64 = if (fetch_deadline_hard) fetch_deadline_ms else 0;
    defer fetch_deadline_hard = deadline_mono_ms > 0;
    fetch_deadline_ms = if (deadline_mono_ms > 0) deadline_mono_ms else 0;
    fetch_deadline_start_ms = if (deadline_mono_ms > 0) nowMonoMsNet() else 0;
    fetch_progress_bytes = 0;
    return prev;
}
fn fetchDeadlineExpired() bool {
    if (fetchCancelled()) return true;
    if (batchExpired()) return true;
    return fetch_deadline_ms != 0 and nowMonoMsNet() >= fetch_deadline_ms;
}
fn fetchDeadlineRemainingMs(cap_ms: i64) i64 {
    var deadline = fetch_deadline_ms;
    if (batch_deadline_ms != 0 and (deadline == 0 or batch_deadline_ms < deadline)) deadline = batch_deadline_ms;
    if (deadline == 0) return cap_ms;
    const left = deadline - nowMonoMsNet();
    if (left < 0) return 0;
    return @min(left, cap_ms);
}
fn fetchDeadlineBegin() i64 {
    const prev = fetch_deadline_ms;
    const now = nowMonoMsNet();
    var deadline = now + 30000;
    if (batch_deadline_ms != 0 and batch_deadline_ms < deadline) deadline = batch_deadline_ms;
    if (prev != 0 and prev < deadline) deadline = prev;
    if (prev == 0) {
        fetch_deadline_start_ms = now;
        fetch_progress_bytes = 0;
    }
    fetch_deadline_ms = deadline;
    return prev;
}
fn fetchDeadlineProgress(bytes: usize) void {
    if (fetch_deadline_ms == 0 or batch_deadline_ms != 0 or fetch_deadline_hard) return;
    if (fetch_deadline_stream) {
        fetch_progress_bytes += bytes;
        if (fetch_progress_bytes < 8192) return;
        fetch_progress_bytes = 0;
        const extended = nowMonoMsNet() + 60000;
        if (extended > fetch_deadline_ms) fetch_deadline_ms = extended;
        return;
    }
    fetch_progress_bytes += bytes;
    const now = nowMonoMsNet();
    if (fetch_deadline_ms - now > 10000) return;
    const elapsed = now - fetch_deadline_start_ms;
    if (elapsed <= 0) return;
    const rate = fetch_progress_bytes * 1000 / @as(u64, @intCast(elapsed));
    if (rate < 32768) return;
    const hard_cap = fetch_deadline_start_ms + 120000;
    const extended = @min(now + 15000, hard_cap);
    if (extended > fetch_deadline_ms) fetch_deadline_ms = extended;
}


const SharedH2 = struct {
    client: *http2.Client,
    tls_conn: ?*TlsConn = null,
    refs: u32 = 1,
    dead: u32 = 0,
    pooled: u32 = 0,
    write_lock: u32 = 0,
    write_waiters: u32 = 0,
    last_active_sec: i64 = 0,
};
const PoolEntry = struct {
    host: [256]u8 = @splat(0),
    port: c_int = 0,
    shared: ?*SharedH2 = null,
    used_sec: i64 = 0,
    proxy_hash: u64 = 0,
};
var h2_pool: [8]PoolEntry = @splat(.{});
var h2_pool_lock: u32 = 0;
fn h2PoolLock() void {
    while (@atomicRmw(u32, &h2_pool_lock, .Xchg, 1, .acquire) != 0) { spinYield(); }
}
fn h2PoolUnlock() void {
    @atomicStore(u32, &h2_pool_lock, 0, .release);
}
fn h2ProxyHash(proxy: ?*const Proxy) u64 {
    const px = proxy orelse return 0;
    var h: u64 = 1469598103934665603;
    for (abi.sliceZ(px.host)) |ch| { h ^= ch; h *%= 1099511628211; }
    h ^= @intCast(@as(u32, @bitCast(px.port)));
    h *%= 1099511628211;
    if (px.auth) |auth| for (abi.sliceZ(auth)) |ch| { h ^= ch; h *%= 1099511628211; };
    return h;
}
extern "c" fn shutdown(fd: Sock, how: c_int) c_int;
fn h2SharedMarkDead(shared: *SharedH2) void {
    if (@atomicRmw(u32, &shared.dead, .Xchg, 1, .acq_rel) != 0) return;
    if (shared.tls_conn) |conn| {
        const fd_int = if_tls_fd(conn);
        if (fd_int >= 0) {
            const fd: Sock = if (builtin.os.tag == .windows) @intCast(@as(u32, @bitCast(fd_int))) else fd_int;
            _ = shutdown(fd, 2);
        }
    }
}
fn h2SharedRetain(shared: *SharedH2) *SharedH2 {
    _ = @atomicRmw(u32, &shared.refs, .Add, 1, .acq_rel);
    return shared;
}
fn h2SharedRelease(shared: ?*SharedH2) void {
    const sh = shared orelse return;
    const before = @atomicRmw(u32, &sh.refs, .Sub, 1, .acq_rel);
    if (before == 1) {
        http2.clientDestroy(sh.client);
        closeTransport(invalid_sock, sh.tls_conn);
        c.free(sh);
        return;
    }
    @atomicStore(i64, &sh.last_active_sec, nowUnixNet(), .release);
    if (before == 2 and @atomicLoad(u32, &sh.pooled, .acquire) == 0) h2SharedMarkDead(sh);
    if (@atomicLoad(u32, &sh.pooled, .acquire) != 0) {
        h2PoolLock();
        for (&h2_pool) |*e| {
            if (e.shared == sh) e.used_sec = nowUnixNet();
        }
        h2PoolUnlock();
        h2PoolSweep();
    }
}
fn h2WriteLock(shared: *SharedH2) void {
    if (@atomicRmw(u32, &shared.write_lock, .Xchg, 1, .acquire) == 0) return;
    _ = @atomicRmw(u32, &shared.write_waiters, .Add, 1, .acq_rel);
    while (@atomicRmw(u32, &shared.write_lock, .Xchg, 1, .acquire) != 0) {
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 100000 };
        _ = nanosleep(&ts, null);
    }
    _ = @atomicRmw(u32, &shared.write_waiters, .Sub, 1, .acq_rel);
}
const H2FlushResult = enum { ok, dead, deferred };
fn h2WriteLockDeadline(shared: *SharedH2, try_only: bool) bool {
    _ = @atomicRmw(u32, &shared.write_waiters, .Add, 1, .acq_rel);
    defer _ = @atomicRmw(u32, &shared.write_waiters, .Sub, 1, .acq_rel);
    while (@atomicRmw(u32, &shared.write_lock, .Xchg, 1, .acquire) != 0) {
        if (try_only or fetchDeadlineExpired()) return false;
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 100000 };
        _ = nanosleep(&ts, null);
    }
    return true;
}
fn h2SharedFlushEx(shared: *SharedH2, try_only: bool) H2FlushResult {
    if (!h2WriteLockDeadline(shared, try_only)) return .deferred;
    var write_locked = true;
    defer if (write_locked) @atomicStore(u32, &shared.write_lock, 0, .release);
    var cycles: usize = 0;
    while (true) {
        cycles += 1;
        var out_data: ?[*]u8 = null;
        var out_len: usize = 0;
        var out_cap: usize = 0;
        http2.clientLock(shared.client);
        http2.clientDetachOutput(shared.client, &out_data, &out_len, &out_cap);
        http2.clientUnlock(shared.client);
        if (out_len == 0) {
            if (out_data) |buf| {
                http2.clientLock(shared.client);
                http2.clientRestoreOutputBuffer(shared.client, buf, out_cap);
                http2.clientUnlock(shared.client);
            }
            return .ok;
        }
        const saved_deadline = fetch_deadline_ms;
        const saved_batch = batch_deadline_ms;
        const saved_cancel = fetch_cancel_flag;
        fetch_deadline_ms = 0;
        batch_deadline_ms = 0;
        fetch_cancel_flag = null;
        const rc = sendAllTls(shared.tls_conn, out_data.?, out_len);
        fetch_deadline_ms = saved_deadline;
        batch_deadline_ms = saved_batch;
        fetch_cancel_flag = saved_cancel;
        if (rc != abi.OK) {
            c.free(out_data);
            h2SharedMarkDead(shared);
            return .dead;
        }
        http2.clientLock(shared.client);
        http2.clientRestoreOutputBuffer(shared.client, out_data, out_cap);
        http2.clientFlushAllPending(shared.client);
        const more = shared.client.out_len > 0;
        http2.clientUnlock(shared.client);
        if (!more) return .ok;
        if (cycles >= 64 or fetchDeadlineExpired()) return .deferred;
        if (@atomicLoad(u32, &shared.write_waiters, .acquire) > 0) {
            @atomicStore(u32, &shared.write_lock, 0, .release);
            write_locked = false;
            var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 100000 };
            _ = nanosleep(&ts, null);
            if (!h2WriteLockDeadline(shared, try_only)) return .deferred;
            write_locked = true;
        }
    }
}
fn h2SharedFlush(shared: *SharedH2) bool {
    return h2SharedFlushEx(shared, false) != .dead;
}
fn h2SharedTryIdleReclaim(shared: *SharedH2) bool {
    if (nowUnixNet() - @atomicLoad(i64, &shared.last_active_sec, .acquire) <= 60) return false;
    h2PoolLock();
    if (@atomicLoad(u32, &shared.pooled, .acquire) == 0 or @atomicLoad(u32, &shared.refs, .acquire) != 2) {
        h2PoolUnlock();
        return false;
    }
    http2.clientLock(shared.client);
    const active = http2.clientActiveStreams(shared.client);
    const pending_out = shared.client.out_len;
    const pending_body = shared.client.pending_body_total;
    const pending_ctl = http2.clientHasPendingControl(shared.client);
    http2.clientUnlock(shared.client);
    if (active != 0 or pending_out != 0 or pending_body != 0 or pending_ctl) {
        _ = h2SharedFlushEx(shared, true);
        h2PoolUnlock();
        return false;
    }
    var removed = false;
    for (&h2_pool) |*e| {
        if (e.shared == shared) {
            e.* = .{};
            removed = true;
        }
    }
    if (removed) @atomicStore(u32, &shared.pooled, 0, .release);
    h2PoolUnlock();
    if (!removed) return false;
    h2SharedRelease(shared);
    return true;
}
fn h2SharedReaderRun(shared: *SharedH2) void {
    var chunk: [32768]u8 = undefined;
    var cur_timeout_ms: c_int = 250;
    while (@atomicLoad(u32, &shared.dead, .acquire) == 0) {
        http2.clientLock(shared.client);
        const busy = http2.clientActiveStreams(shared.client) != 0 or shared.client.out_len > 0 or shared.client.pending_body_total > 0 or http2.clientHasPendingControl(shared.client);
        http2.clientUnlock(shared.client);
        const want_timeout_ms: c_int = if (busy) 250 else 1000;
        if (want_timeout_ms != cur_timeout_ms) {
            if_tls_set_recv_timeout(shared.tls_conn, want_timeout_ms);
            cur_timeout_ms = want_timeout_ms;
        }
        const n = if_tls_read(shared.tls_conn, &chunk, chunk.len);
        if (n == -2) {
            http2.clientLock(shared.client);
            const pending = shared.client.out_len > 0 or shared.client.pending_body_total > 0 or http2.clientHasPendingControl(shared.client);
            http2.clientUnlock(shared.client);
            if (pending) _ = h2SharedFlushEx(shared, true);
            if (h2SharedTryIdleReclaim(shared)) break;
            continue;
        }
        if (n <= 0) break;
        @atomicStore(i64, &shared.last_active_sec, nowUnixNet(), .release);
        http2.clientLock(shared.client);
        const rc = http2.clientFeed(shared.client, &chunk, @intCast(n));
        http2.clientUnlock(shared.client);
        var flushed = true;
        if (rc == abi.OK) flushed = h2SharedFlush(shared);
        if (rc != abi.OK or !flushed) break;
    }
    @atomicStore(u32, &shared.dead, 1, .release);
    http2.clientLock(shared.client);
    http2.clientFailAllStreams(shared.client, 7);
    http2.clientUnlock(shared.client);
    h2SharedRelease(shared);
}
fn h2SharedReaderThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    h2SharedReaderRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn h2SharedReaderThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    h2SharedReaderRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}
fn h2SharedCreate(client: *http2.Client, tls_conn: ?*TlsConn) ?*SharedH2 {
    const mem = c.malloc(@sizeOf(SharedH2)) orelse return null;
    const shared: *SharedH2 = @ptrCast(@alignCast(mem));
    shared.* = .{ .client = client, .tls_conn = tls_conn, .last_active_sec = nowUnixNet() };
    if_tls_set_recv_timeout(tls_conn, 250);
    _ = h2SharedRetain(shared);
    var spawned = false;
    if (comptime builtin.os.tag == .windows) {
        if (CreateThread(null, 0, h2SharedReaderThreadWin, shared, 0, null)) |handle| {
            _ = CloseHandle(handle);
            spawned = true;
        }
    } else {
        var thread: usize = 0;
        if (pthread_create(&thread, null, h2SharedReaderThread, shared) == 0) {
            _ = pthread_detach(thread);
            spawned = true;
        }
    }
    if (!spawned) {
        h2SharedRelease(shared);
        c.free(shared);
        return null;
    }
    return shared;
}
threadlocal var h2_pool_sweeping: bool = false;
fn h2PoolSweep() void {
    if (h2_pool_sweeping) return;
    h2_pool_sweeping = true;
    defer h2_pool_sweeping = false;
    var evicted: [8]?*SharedH2 = @splat(null);
    var evicted_count: usize = 0;
    h2PoolLock();
    for (&h2_pool) |*e| {
        const shared = e.shared orelse continue;
        http2.clientLock(shared.client);
        const active = http2.clientActiveStreams(shared.client);
        const goaway = shared.client.goaway_received;
        const pending_out = shared.client.out_len;
        const pending_body = shared.client.pending_body_total;
        const pending_ctl = http2.clientHasPendingControl(shared.client);
        http2.clientUnlock(shared.client);
        const dead = @atomicLoad(u32, &shared.dead, .acquire) != 0;
        if (dead or goaway or (active == 0 and pending_out == 0 and pending_body == 0 and !pending_ctl and nowUnixNet() - e.used_sec > 60)) {
            @atomicStore(u32, &shared.pooled, 0, .release);
            e.* = .{};
            evicted[evicted_count] = shared;
            evicted_count += 1;
        }
    }
    h2PoolUnlock();
    for (0..evicted_count) |i| h2SharedRelease(evicted[i]);
}
fn h2SharedPoolPut(host: [*:0]const u8, port: c_int, proxy_hash: u64, shared: *SharedH2) void {
    if (c.strlen(host) >= 256 or @atomicLoad(u32, &shared.dead, .acquire) != 0) return;
    http2.clientLock(shared.client);
    const goaway = shared.client.goaway_received;
    http2.clientUnlock(shared.client);
    if (goaway) return;
    h2PoolLock();
    for (&h2_pool) |*e| {
        if (e.shared == shared) {
            h2PoolUnlock();
            return;
        }
    }
    var slot: ?*PoolEntry = null;
    var evictable: ?*PoolEntry = null;
    var same_host: usize = 0;
    for (&h2_pool) |*e| {
        if (e.shared != null and e.port == port and e.proxy_hash == proxy_hash and c.strcasecmp(@ptrCast(&e.host), host) == 0) same_host += 1;
        if (e.shared == null and slot == null) slot = e;
        if (e.shared) |old| {
            http2.clientLock(old.client);
            const old_active = http2.clientActiveStreams(old.client);
            const old_goaway = old.client.goaway_received;
            const old_pending = old.client.out_len + old.client.pending_body_total;
            const old_ctl = http2.clientHasPendingControl(old.client);
            http2.clientUnlock(old.client);
            const old_dead = @atomicLoad(u32, &old.dead, .acquire) != 0;
            if (old_dead or old_goaway or (old_active == 0 and old_pending == 0 and !old_ctl and nowUnixNet() - e.used_sec > 60)) {
                if (evictable == null or e.used_sec < evictable.?.used_sec) evictable = e;
            }
        }
    }
    if (same_host >= 4) {
        h2PoolUnlock();
        return;
    }
    const target = slot orelse evictable orelse {
        h2PoolUnlock();
        return;
    };
    const evict = target.shared;
    if (evict) |old| @atomicStore(u32, &old.pooled, 0, .release);
    _ = h2SharedRetain(shared);
    @atomicStore(u32, &shared.pooled, 1, .release);
    target.* = .{ .port = port, .shared = shared, .used_sec = nowUnixNet(), .proxy_hash = proxy_hash };
    @memcpy(target.host[0..c.strlen(host)], host[0..c.strlen(host)]);
    h2PoolUnlock();
    if (evict) |old| h2SharedRelease(old);
}
fn h2SharedAcquire(host: [*:0]const u8, port: c_int, proxy_hash: u64) ?*SharedH2 {
    h2PoolSweep();
    var best: ?*SharedH2 = null;
    var best_entry: ?*PoolEntry = null;
    var best_active: u32 = 0xffffffff;
    h2PoolLock();
    for (&h2_pool) |*e| {
        const shared = e.shared orelse continue;
        if (e.port != port or e.proxy_hash != proxy_hash or c.strcasecmp(@ptrCast(&e.host), host) != 0) continue;
        http2.clientLock(shared.client);
        const active = http2.clientActiveStreams(shared.client);
        const goaway = shared.client.goaway_received;
        const peer_cap: u32 = @min(shared.client.peer_max_concurrent, 16);
        http2.clientUnlock(shared.client);
        const dead = @atomicLoad(u32, &shared.dead, .acquire) != 0;
        if (dead or goaway) continue;
        if (active < peer_cap and active < best_active) {
            best = shared;
            best_entry = e;
            best_active = active;
        }
    }
    if (best) |shared| {
        _ = h2SharedRetain(shared);
        @atomicStore(i64, &shared.last_active_sec, nowUnixNet(), .release);
        if (best_entry) |e| e.used_sec = nowUnixNet();
    }
    h2PoolUnlock();
    return best;
}


const H1Entry = struct {
    host: [256]u8 = @splat(0),
    port: c_int = 0,
    fd: Sock = invalid_sock,
    tls_conn: ?*TlsConn = null,
    used_sec: i64 = 0,
    proxy_hash: u64 = 0,
    is_https: bool = false,
};
var h1_pool: [32]H1Entry = @splat(.{});
fn h1PoolTake(host: [*:0]const u8, port: c_int, proxy_hash: u64, is_https: bool) ?H1Entry {
    var expired: [32]H1Entry = @splat(.{});
    var expired_count: usize = 0;
    var result: ?H1Entry = null;
    h2PoolLock();
    for (&h1_pool) |*e| {
        if (e.tls_conn == null and e.fd == invalid_sock) continue;
        if (nowUnixNet() - e.used_sec > 50) {
            expired[expired_count] = e.*;
            expired_count += 1;
            e.* = .{};
            continue;
        }
        if (result == null and e.port == port and e.proxy_hash == proxy_hash and e.is_https == is_https and c.strcasecmp(@ptrCast(&e.host), host) == 0) {
            result = e.*;
            e.* = .{};
        }
    }
    h2PoolUnlock();
    for (0..expired_count) |i| closeTransport(expired[i].fd, expired[i].tls_conn);
    return result;
}
fn h1PoolPut(host: [*:0]const u8, port: c_int, proxy_hash: u64, is_https: bool, fd: Sock, tls_conn: ?*TlsConn) void {
    if (c.strlen(host) >= 256) {
        closeTransport(fd, tls_conn);
        return;
    }
    var expired: [32]H1Entry = @splat(.{});
    var expired_count: usize = 0;
    h2PoolLock();
    var same_host: usize = 0;
    for (&h1_pool) |*e| {
        if (e.tls_conn == null and e.fd == invalid_sock) continue;
        if (nowUnixNet() - e.used_sec > 50) {
            expired[expired_count] = e.*;
            expired_count += 1;
            e.* = .{};
            continue;
        }
        if (e.port == port and e.proxy_hash == proxy_hash and e.is_https == is_https and c.strcasecmp(@ptrCast(&e.host), host) == 0) same_host += 1;
    }
    if (same_host >= 6) {
        h2PoolUnlock();
        for (0..expired_count) |i| closeTransport(expired[i].fd, expired[i].tls_conn);
        closeTransport(fd, tls_conn);
        return;
    }
    var slot: ?*H1Entry = null;
    var oldest: *H1Entry = &h1_pool[0];
    for (&h1_pool) |*e| {
        if (e.tls_conn == null and e.fd == invalid_sock and slot == null) slot = e;
        if (e.used_sec < oldest.used_sec) oldest = e;
    }
    const target = slot orelse oldest;
    const evict = target.*;
    target.* = .{ .port = port, .fd = fd, .tls_conn = tls_conn, .used_sec = nowUnixNet(), .proxy_hash = proxy_hash, .is_https = is_https };
    @memcpy(target.host[0..c.strlen(host)], host[0..c.strlen(host)]);
    h2PoolUnlock();
    for (0..expired_count) |i| closeTransport(expired[i].fd, expired[i].tls_conn);
    if (evict.tls_conn != null or evict.fd != invalid_sock) closeTransport(evict.fd, evict.tls_conn);
}
fn headerHasConnectionClose(data: [*]const u8, len: usize) bool {
    const end = findSub(data, len, 0, "\r\n\r\n") orelse len;
    var i: usize = 0;
    while (i + 10 < end) : (i += 1) {
        if (ciEqSlice(data[i .. i + 10], "connection")) {
            var j = i + 10;
            while (j < end and data[j] != '\n') : (j += 1) {
                if (j + 5 <= end and ciEqSlice(data[j .. j + 5], "close")) return true;
            }
        }
    }
    return false;
}

fn fillResponseFromParts(out: *abi.HttpResponse, status: c_int, headers: ?[*]const http2.Net2OwnedHeader, header_count: usize, body: ?[*]const u8, body_len: usize, err: ?[*]u8, errcap: usize) c_int {
    responseReset(out);
    out.arena = if_arena_new(4096);
    if (out.arena == null) {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    }
    out.status = status;
    var kept: usize = 0;
    if (headers) |hs| {
        for (0..header_count) |i| {
            const name = hs[i].name orelse continue;
            if (name[0] == ':') continue;
            kept += 1;
        }
    }
    if (kept > 0) {
        const raw = if_arena_alloc(out.arena, kept * @sizeOf(abi.HttpHeader), @alignOf(abi.HttpHeader)) orelse return abi.ERR_OOM;
        out.headers = @ptrCast(@alignCast(raw));
        var idx: usize = 0;
        for (0..header_count) |i| {
            const name = headers.?[i].name orelse continue;
            if (name[0] == ':') continue;
            const value = headers.?[i].value orelse "";
            out.headers.?[idx].name = if_arena_strndup(out.arena, name, c.strlen(name));
            out.headers.?[idx].value = if_arena_strndup(out.arena, value, c.strlen(value));
            if (out.headers.?[idx].name == null or out.headers.?[idx].value == null) return abi.ERR_OOM;
            idx += 1;
        }
        out.header_len = kept;
    }
    if (body_len > 0) {
        if (if_buf_append(&out.body, body.?, body_len) != abi.OK) return abi.ERR_OOM;
    }
    return decodeContentEncoding(out, err, errcap);
}

fn uaIsMobile() bool {
    const ua = if_mobile_user_agent();
    var i: usize = 0;
    while (ua[i] != 0) : (i += 1) {
        if (ua[i] == 'M' and ua[i + 1] == 'o' and ua[i + 2] == 'b' and ua[i + 3] == 'i' and ua[i + 4] == 'l' and ua[i + 5] == 'e') return true;
    }
    return false;
}
fn appendClientHints(buf: *abi.Buf, custom: ?[*:0]const u8) void {
    if (custom != null and headersTextHasName(custom.?, "sec-ch-ua")) return;
    _ = if_buf_append_str(buf, "sec-ch-ua: \"Not)A;Brand\";v=\"8\", \"Chromium\";v=\"138\", \"Google Chrome\";v=\"138\"\r\n");
    _ = if_buf_append_str(buf, if (uaIsMobile()) "sec-ch-ua-mobile: ?1\r\nsec-ch-ua-platform: \"Android\"\r\n" else "sec-ch-ua-mobile: ?0\r\nsec-ch-ua-platform: \"Linux\"\r\n");
}
threadlocal var page_origin_buf: [1024]u8 = @splat(0);
export fn if_http_set_page_origin(url: ?[*:0]const u8) callconv(.c) void {
    page_origin_buf = @splat(0);
    const u = url orelse return;
    const n = c.strlen(u);
    if (n >= page_origin_buf.len) return;
    _ = c.memcpy(&page_origin_buf, u, n);
    page_origin_buf[n] = 0;
}
fn headerValueInto(custom: ?[*:0]const u8, name: [*:0]const u8, out: [*]u8, cap: usize) bool {
    const text = custom orelse return false;
    const nlen = c.strlen(name);
    var pos: usize = 0;
    while (text[pos] != 0) {
        const line_start = pos;
        while (text[pos] != 0 and text[pos] != '\n') pos += 1;
        var line_end = pos;
        if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
        if (text[pos] == '\n') pos += 1;
        if (line_end - line_start <= nlen + 1) continue;
        if (!ciEqSlice(text[line_start .. line_start + nlen], name[0..nlen])) continue;
        if (text[line_start + nlen] != ':') continue;
        var vstart = line_start + nlen + 1;
        while (vstart < line_end and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
        const vlen = @min(line_end - vstart, cap - 1);
        _ = c.memcpy(out, text + vstart, vlen);
        out[vlen] = 0;
        return vlen > 0;
    }
    return false;
}
const OriginParts = struct { https: bool = false, host_start: usize = 0, host_len: usize = 0, port: c_int = 0, valid: bool = false };
fn originParts(url: [*]const u8, len: usize) OriginParts {
    var out = OriginParts{};
    var i: usize = 0;
    if (len > 8 and ciEqSlice(url[0..8], "https://")) { out.https = true; i = 8; } else if (len > 7 and ciEqSlice(url[0..7], "http://")) { i = 7; } else return out;
    var end = i;
    while (end < len and url[end] != '/' and url[end] != '?' and url[end] != '#') end += 1;
    var host_start = i;
    var j = i;
    while (j < end) : (j += 1) { if (url[j] == '@') host_start = j + 1; }
    var host_end = end;
    out.port = if (out.https) 443 else 80;
    if (host_start < end and url[host_start] == '[') {
        var k = host_start;
        while (k < end and url[k] != ']') k += 1;
        if (k < end) {
            host_end = k + 1;
            if (k + 1 < end and url[k + 1] == ':') {
                var p: c_int = 0;
                var m = k + 2;
                while (m < end and url[m] >= '0' and url[m] <= '9') : (m += 1) p = p * 10 + (url[m] - '0');
                if (p > 0) out.port = p;
            }
        }
    } else {
        var k = host_start;
        while (k < end and url[k] != ':') k += 1;
        host_end = k;
        if (k < end) {
            var p: c_int = 0;
            var m = k + 1;
            while (m < end and url[m] >= '0' and url[m] <= '9') : (m += 1) p = p * 10 + (url[m] - '0');
            if (p > 0) out.port = p;
        }
    }
    if (host_end <= host_start) return out;
    out.host_start = host_start;
    out.host_len = host_end - host_start;
    out.valid = true;
    return out;
}
fn registrableLen(host: [*]const u8, len: usize) usize {
    var labels: usize = 1;
    var i: usize = 0;
    while (i < len) : (i += 1) { if (host[i] == '.') labels += 1; }
    if (labels <= 2) return len;
    const second_level = [_][]const u8{ "co.jp", "ne.jp", "or.jp", "ac.jp", "go.jp", "co.uk", "org.uk", "com.au", "net.au", "co.nz", "com.br", "com.cn", "com.tw", "co.kr", "co.in" };
    var want: usize = 2;
    for (second_level) |suf| {
        if (len > suf.len + 1 and host[len - suf.len - 1] == '.' and ciEqSlice(host[len - suf.len .. len], suf)) want = 3;
    }
    var seen: usize = 0;
    var k = len;
    while (k > 0) {
        k -= 1;
        if (host[k] == '.') {
            seen += 1;
            if (seen == want) return len - k - 1;
        }
    }
    return len;
}
fn secFetchSite(custom: ?[*:0]const u8, host: [*:0]const u8, port: c_int, is_https: bool, document: bool) [*:0]const u8 {
    var ref_buf: [1024]u8 = @splat(0);
    var have = headerValueInto(custom, "origin", &ref_buf, ref_buf.len);
    if (!have) have = headerValueInto(custom, "referer", &ref_buf, ref_buf.len);
    if (!have) {
        const n = c.strlen(@ptrCast(&page_origin_buf));
        if (n > 0 and n < ref_buf.len) { _ = c.memcpy(&ref_buf, &page_origin_buf, n + 1); have = true; }
    }
    if (!have) return if (document) "none" else "cross-site";
    const ref_len = c.strlen(@ptrCast(&ref_buf));
    const parts = originParts(&ref_buf, ref_len);
    if (!parts.valid) return if (document) "none" else "cross-site";
    const host_len = c.strlen(host);
    const ref_host: [*]const u8 = @ptrCast(&ref_buf[parts.host_start]);
    if (parts.host_len == host_len and ciEqSlice(ref_host[0..parts.host_len], host[0..host_len])) {
        const want_port: c_int = if (port > 0) port else if (is_https) 443 else 80;
        if (parts.https == is_https and parts.port == want_port) return "same-origin";
        return "same-site";
    }
    const rlen = registrableLen(ref_host, parts.host_len);
    const tlen = registrableLen(host, host_len);
    if (rlen == tlen and rlen > 0 and ciEqSlice(ref_host[parts.host_len - rlen .. parts.host_len], host[host_len - tlen .. host_len])) return "same-site";
    return "cross-site";
}
fn appendSecFetch(buf: *abi.Buf, custom: ?[*:0]const u8, document: bool, host: [*:0]const u8, port: c_int, is_https: bool) void {
    if (custom != null and headersTextHasName(custom.?, "sec-fetch-dest")) return;
    const site = secFetchSite(custom, host, port, is_https, document);
    if (document) {
        _ = if_buf_appendf(buf, "Sec-Fetch-Dest: document\r\nSec-Fetch-Mode: navigate\r\nSec-Fetch-Site: %s\r\nSec-Fetch-User: ?1\r\nUpgrade-Insecure-Requests: 1\r\n", site);
    } else {
        _ = if_buf_appendf(buf, "Sec-Fetch-Dest: empty\r\nSec-Fetch-Mode: cors\r\nSec-Fetch-Site: %s\r\n", site);
    }
}
const RequestOpts = struct {
    method: [*:0]const u8 = "GET",
    headers_text: ?[*:0]const u8 = null,
    body: ?[*]const u8 = null,
    body_len: usize = 0,
    urgency: u8 = 255,
    incremental: bool = true,
    omit_cookies: bool = false,
    require_https: bool = false,
    alpn_mode: u8 = 0,
};

fn validRequestOpts(opts: *const RequestOpts) bool {
    const m = opts.method;
    if (m[0] == 0) return false;
    var i: usize = 0;
    while (m[i] != 0) : (i += 1) {
        const ch = m[i];
        if (!((ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or ch == '-')) return false;
    }
    if (opts.body_len > 0 and opts.body == null) return false;
    const text = opts.headers_text orelse return true;
    var pos: usize = 0;
    while (text[pos] != 0) {
        const line_start = pos;
        while (text[pos] != 0 and text[pos] != '\n') : (pos += 1) {
            const ch = text[pos];
            if ((ch < 0x20 and ch != '\t' and ch != '\r') or ch == 0x7f) return false;
        }
        var line_end = pos;
        if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
        if (line_end > line_start) {
            var colon: ?usize = null;
            var j = line_start;
            while (j < line_end) : (j += 1) {
                if (text[j] == ':') {
                    colon = j;
                    break;
                }
                const ch = text[j];
                if (!((ch >= 'A' and ch <= 'Z') or (ch >= 'a' and ch <= 'z') or (ch >= '0' and ch <= '9') or ch == '-')) return false;
            }
            const cpos = colon orelse return false;
            if (cpos == line_start) return false;
            const name = text[line_start..cpos];
            if (ciEqSlice(name, "host") or ciEqSlice(name, "content-length") or ciEqSlice(name, "connection") or ciEqSlice(name, "transfer-encoding")) return false;
        }
        if (text[pos] == '\n') pos += 1;
    }
    return true;
}


threadlocal var req_ctx_urgency: u8 = 255;
threadlocal var req_ctx_incremental: bool = true;
threadlocal var req_ctx_cache_mode: u8 = 0;
threadlocal var req_ctx_has_authorization: bool = false;
threadlocal var req_ctx_special_gate_block: bool = false;
threadlocal var partition_container_id: u32 = 0;
threadlocal var partition_private: bool = false;
threadlocal var req_ctx_cache_headers: ?[*:0]const u8 = null;
export fn if_net_set_partition(container_id: u32, private_flag: c_int) callconv(.c) void {
    partition_container_id = container_id;
    partition_private = private_flag != 0;
}
export fn if_net_partition_container() callconv(.c) u32 {
    return partition_container_id;
}
export fn if_net_partition_private() callconv(.c) c_int {
    return if (partition_private) 1 else 0;
}
fn partitionMatches(container_id: u32, tor_on: bool, private_flag: bool) bool {
    return container_id == partition_container_id and tor_on == torEnvEnabled() and private_flag == partition_private;
}
export fn if_http_set_request_priority(urgency: c_int, incremental: bool) callconv(.c) void {
    req_ctx_urgency = if (urgency >= 0 and urgency <= 7) @intCast(urgency) else 255;
    req_ctx_incremental = incremental;
}
const known_destinations = [_][]const u8{ "", "document", "empty", "image", "script", "style", "font", "audio", "video", "track", "worker", "sharedworker", "serviceworker", "embed", "object", "iframe", "frame", "manifest", "xslt", "json", "fetch" };
fn destinationUrgency() u8 {
    const dest = request_destination_buf[0..request_destination_len];
    if (ciEqSlice(dest, "document") or ciEqSlice(dest, "iframe") or ciEqSlice(dest, "frame")) return 0;
    if (ciEqSlice(dest, "script") or ciEqSlice(dest, "style") or ciEqSlice(dest, "font") or ciEqSlice(dest, "worker") or ciEqSlice(dest, "serviceworker")) return 1;
    if (ciEqSlice(dest, "manifest") or ciEqSlice(dest, "xslt") or ciEqSlice(dest, "json") or ciEqSlice(dest, "fetch") or ciEqSlice(dest, "empty")) return 3;
    if (ciEqSlice(dest, "image") or ciEqSlice(dest, "track")) return 4;
    if (ciEqSlice(dest, "audio") or ciEqSlice(dest, "video")) return 5;
    if (ciEqSlice(dest, "embed") or ciEqSlice(dest, "object")) return 6;
    return 255;
}
fn reqCtxOpts(method: [*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize) RequestOpts {
    const urgency: u8 = if (req_ctx_urgency <= 7) req_ctx_urgency else destinationUrgency();
    return .{ .method = method, .headers_text = headers_text, .body = body, .body_len = body_len, .urgency = urgency, .incremental = req_ctx_incremental };
}
const PreloadHint = struct { hash: u64 = 0, origin_hash: u64 = 0, urgency: u8 = 3, incremental: bool = true, active: bool = false, used_sec: i64 = 0, seq: u64 = 0 };
var preload_hint_seq: u64 = 0;
fn preloadOriginHash() u64 {
    const n = c.strlen(@ptrCast(&page_origin_buf));
    if (n == 0) return 0;
    var h: u64 = 1469598103934665603;
    for (page_origin_buf[0..n]) |ch| {
        h ^= lower(ch);
        h *%= 1099511628211;
    }
    return if (h == 0) 1 else h;
}
var preload_hints: [256]PreloadHint = @splat(.{});
var preload_hint_lock: u32 = 0;
fn preloadHintHash(url: []const u8) u64 {
    var h: u64 = 1469598103934665603;
    for (url) |ch| {
        h ^= ch;
        h *%= 1099511628211;
    }
    return if (h == 0) 1 else h;
}
export fn if_http_preload_hint(url: ?[*:0]const u8, urgency: c_int, incremental: bool) callconv(.c) void {
    const u = url orelse return;
    const text = abi.sliceZ(u);
    if (text.len == 0 or text.len > 8192) return;
    const hash = preloadHintHash(text);
    const origin_hash = preloadOriginHash();
    while (@atomicRmw(u32, &preload_hint_lock, .Xchg, 1, .acquire) != 0) spinYield();
    defer @atomicStore(u32, &preload_hint_lock, 0, .release);
    var slot: ?usize = null;
    var oldest: usize = 0;
    for (&preload_hints, 0..) |*e, ei| {
        if (e.active and e.hash == hash and e.origin_hash == origin_hash) { slot = ei; break; }
        if (!e.active and slot == null) slot = ei;
        if (e.seq < preload_hints[oldest].seq) oldest = ei;
    }
    const ti = slot orelse oldest;
    preload_hint_seq +|= 1;
    preload_hints[ti] = .{ .hash = hash, .origin_hash = origin_hash, .urgency = if (urgency >= 0 and urgency <= 7) @intCast(urgency) else 3, .incremental = incremental, .active = true, .used_sec = nowUnixNet(), .seq = preload_hint_seq };
}

fn preloadScanAttr(tag: []const u8, name: []const u8, out: *[2048]u8) ?[]const u8 {
    var i: usize = 0;
    while (i < tag.len) {
        while (i < tag.len and (tag[i] == ' ' or tag[i] == '\t' or tag[i] == '\n' or tag[i] == '\r' or tag[i] == '/')) i += 1;
        if (i >= tag.len) break;
        const name_start = i;
        while (i < tag.len and tag[i] != '=' and tag[i] != ' ' and tag[i] != '\t' and tag[i] != '\n' and tag[i] != '\r' and tag[i] != '/' and tag[i] != '>') i += 1;
        const attr_name = tag[name_start..i];
        while (i < tag.len and (tag[i] == ' ' or tag[i] == '\t' or tag[i] == '\n' or tag[i] == '\r')) i += 1;
        var value: []const u8 = "";
        if (i < tag.len and tag[i] == '=') {
            i += 1;
            while (i < tag.len and (tag[i] == ' ' or tag[i] == '\t' or tag[i] == '\n' or tag[i] == '\r')) i += 1;
            if (i < tag.len and (tag[i] == '"' or tag[i] == '\'')) {
                const quote = tag[i];
                i += 1;
                const vstart = i;
                while (i < tag.len and tag[i] != quote) i += 1;
                value = tag[vstart..i];
                if (i < tag.len) i += 1;
            } else {
                const vstart = i;
                while (i < tag.len and tag[i] != ' ' and tag[i] != '\t' and tag[i] != '\n' and tag[i] != '\r' and tag[i] != '>') i += 1;
                value = tag[vstart..i];
            }
        }
        if (ciEqSlice(attr_name, name)) {
            if (value.len == 0 or value.len >= out.len) return null;
            _ = c.memcpy(out, value.ptr, value.len);
            out[value.len] = 0;
            return out[0..value.len];
        }
    }
    return null;
}
fn preloadRelHas(rel: []const u8, token: []const u8) bool {
    var i: usize = 0;
    while (i < rel.len) {
        while (i < rel.len and (rel[i] == ' ' or rel[i] == '\t' or rel[i] == '\n' or rel[i] == '\r')) i += 1;
        const start = i;
        while (i < rel.len and rel[i] != ' ' and rel[i] != '\t' and rel[i] != '\n' and rel[i] != '\r') i += 1;
        if (i > start and ciEqSlice(rel[start..i], token)) return true;
    }
    return false;
}
fn preloadDecodeEntities(src: []const u8, out: *[2048]u8) ?[]const u8 {
    var w: usize = 0;
    var i: usize = 0;
    while (i < src.len) {
        const ch = src[i];
        if (ch == '\t' or ch == '\n' or ch == '\r') {
            i += 1;
            continue;
        }
        if (ch <= 0x1f or ch == 0x7f) return null;
        if (ch == '&') {
            const rest = src[i..];
            const entities = [_]struct { text: []const u8, ch: u8 }{
                .{ .text = "&amp;", .ch = '&' },
                .{ .text = "&lt;", .ch = '<' },
                .{ .text = "&gt;", .ch = '>' },
                .{ .text = "&quot;", .ch = '"' },
                .{ .text = "&apos;", .ch = '\'' },
            };
            var decoded: ?u8 = null;
            var consumed: usize = 0;
            for (entities) |e| {
                if (rest.len >= e.text.len and ciEqSlice(rest[0..e.text.len], e.text)) {
                    decoded = e.ch;
                    consumed = e.text.len;
                    break;
                }
            }
            if (decoded == null and rest.len >= 4 and rest[1] == '#') {
                var j: usize = 2;
                var value: usize = 0;
                var digits: usize = 0;
                const hex = j < rest.len and (rest[j] == 'x' or rest[j] == 'X');
                if (hex) j += 1;
                while (j < rest.len and rest[j] != ';' and digits < 6) : (j += 1) {
                    const d = rest[j];
                    const dv: ?usize = if (d >= '0' and d <= '9') d - '0' else if (hex and d >= 'a' and d <= 'f') d - 'a' + 10 else if (hex and d >= 'A' and d <= 'F') d - 'A' + 10 else null;
                    if (dv == null) break;
                    value = value * (if (hex) @as(usize, 16) else 10) + dv.?;
                    digits += 1;
                }
                if (digits > 0 and j < rest.len and rest[j] == ';' and value > 0x20 and value < 0x7f) {
                    decoded = @intCast(value);
                    consumed = j + 1;
                }
            }
            if (decoded) |dch| {
                if (w >= out.len) return null;
                out[w] = dch;
                w += 1;
                i += consumed;
                continue;
            }
        }
        if (w >= out.len) return null;
        out[w] = ch;
        w += 1;
        i += 1;
    }
    var lo: usize = 0;
    while (lo < w and out[lo] == ' ') lo += 1;
    var hi = w;
    while (hi > lo and out[hi - 1] == ' ') hi -= 1;
    if (hi <= lo) return null;
    if (lo > 0) _ = c.memmove(out, out[lo..].ptr, hi - lo);
    return out[0 .. hi - lo];
}
fn preloadNormalizeDotSegments(url: []u8) usize {
    var path_start: usize = 0;
    var i: usize = 0;
    while (i + 2 < url.len) : (i += 1) {
        if (url[i] == ':' and url[i + 1] == '/' and url[i + 2] == '/') {
            var j = i + 3;
            while (j < url.len and url[j] != '/' and url[j] != '?' and url[j] != '#') j += 1;
            path_start = j;
            break;
        }
    }
    var path_end = url.len;
    var k = path_start;
    while (k < url.len) : (k += 1) {
        if (url[k] == '?' or url[k] == '#') {
            path_end = k;
            break;
        }
    }
    if (path_start >= path_end or url[path_start] != '/') return url.len;
    var seg_count: usize = 0;
    for (url[path_start..path_end]) |ch| {
        if (ch == '/') seg_count += 1;
    }
    var stack_buf: [512]usize = undefined;
    var stack_heap: ?[*]usize = null;
    defer c.free(stack_heap);
    var stack: []usize = stack_buf[0..];
    if (seg_count > stack_buf.len) {
        if (seg_count > 65536) return url.len;
        const mem = c.malloc(seg_count * @sizeOf(usize)) orelse return url.len;
        stack_heap = @ptrCast(@alignCast(mem));
        stack = stack_heap.?[0..seg_count];
    }
    var depth: usize = 0;
    var w = path_start;
    var r = path_start;
    var trailing_slash = false;
    while (r < path_end) {
        const seg_start = r + 1;
        var seg_end = seg_start;
        while (seg_end < path_end and url[seg_end] != '/') seg_end += 1;
        const seg = url[seg_start..seg_end];
        const seg_dot = ciEqSlice(seg, ".") or ciEqSlice(seg, "%2e");
        const seg_dotdot = ciEqSlice(seg, "..") or ciEqSlice(seg, ".%2e") or ciEqSlice(seg, "%2e.") or ciEqSlice(seg, "%2e%2e");
        if (seg_dot) {
            trailing_slash = true;
        } else if (seg_dotdot) {
            if (depth > 0) {
                depth -= 1;
                w = stack[depth];
            }
            trailing_slash = true;
        } else {
            if (depth >= stack.len) return url.len;
            stack[depth] = w;
            depth += 1;
            if (w != r) _ = c.memmove(url[w..].ptr, url[r..].ptr, seg_end - r);
            w += seg_end - r;
            trailing_slash = false;
        }
        r = seg_end;
    }
    if (trailing_slash and (w == path_start or url[w - 1] != '/')) {
        url[w] = '/';
        w += 1;
    }
    if (w == path_start) {
        url[w] = '/';
        w += 1;
    }
    const rest_len = url.len - path_end;
    if (rest_len > 0 and w != path_end) _ = c.memmove(url[w..].ptr, url[path_end..].ptr, rest_len);
    return w + rest_len;
}
fn preloadResolve(base: []const u8, href_in: []const u8, out: *[4096]u8) ?usize {
    var href = href_in;
    for (href, 0..) |ch, hi| {
        if (ch == '#') {
            href = href[0..hi];
            break;
        }
    }
    if (href.len == 0) return null;
    var scheme_len: usize = 0;
    if ((href[0] >= 'a' and href[0] <= 'z') or (href[0] >= 'A' and href[0] <= 'Z')) {
        var si: usize = 1;
        while (si < href.len and ((href[si] >= 'a' and href[si] <= 'z') or (href[si] >= 'A' and href[si] <= 'Z') or (href[si] >= '0' and href[si] <= '9') or href[si] == '+' or href[si] == '-' or href[si] == '.')) si += 1;
        if (si < href.len and href[si] == ':') scheme_len = si;
    }
    if (scheme_len > 0) {
        if (!ciEqSlice(href[0..scheme_len], "http") and !ciEqSlice(href[0..scheme_len], "https")) return null;
        if (href.len >= out.len) return null;
        _ = c.memcpy(out, href.ptr, href.len);
        return preloadNormalizeDotSegments(out[0..href.len]);
    }
    if (base.len == 0) return null;
    var scheme_end: ?usize = null;
    var bi: usize = 0;
    while (bi + 2 < base.len) : (bi += 1) {
        if (base[bi] == ':' and base[bi + 1] == '/' and base[bi + 2] == '/') {
            scheme_end = bi;
            break;
        }
    }
    const se = scheme_end orelse return null;
    var origin_end = base.len;
    var oi = se + 3;
    while (oi < base.len) : (oi += 1) {
        if (base[oi] == '/' or base[oi] == '?' or base[oi] == '#') {
            origin_end = oi;
            break;
        }
    }
    var url_len: usize = 0;
    if (href.len >= 2 and href[0] == '/' and href[1] == '/') {
        if (se + 1 + href.len >= out.len) return null;
        _ = c.memcpy(out, base.ptr, se + 1);
        _ = c.memcpy(out[se + 1 ..].ptr, href.ptr, href.len);
        url_len = se + 1 + href.len;
    } else if (href[0] == '/') {
        if (origin_end + href.len >= out.len) return null;
        _ = c.memcpy(out, base.ptr, origin_end);
        _ = c.memcpy(out[origin_end..].ptr, href.ptr, href.len);
        url_len = origin_end + href.len;
    } else if (href[0] == '?') {
        var path_end = base.len;
        var pi = origin_end;
        while (pi < base.len) : (pi += 1) {
            if (base[pi] == '?' or base[pi] == '#') {
                path_end = pi;
                break;
            }
        }
        if (path_end + href.len >= out.len) return null;
        _ = c.memcpy(out, base.ptr, path_end);
        _ = c.memcpy(out[path_end..].ptr, href.ptr, href.len);
        url_len = path_end + href.len;
    } else {
        var base_path_end = base.len;
        var qi = origin_end;
        while (qi < base.len) : (qi += 1) {
            if (base[qi] == '?' or base[qi] == '#') {
                base_path_end = qi;
                break;
            }
        }
        var dir_end = origin_end;
        var di = base_path_end;
        while (di > origin_end) {
            di -= 1;
            if (base[di] == '/') {
                dir_end = di + 1;
                break;
            }
        }
        if (dir_end == origin_end) {
            if (origin_end + 1 + href.len >= out.len) return null;
            _ = c.memcpy(out, base.ptr, origin_end);
            out[origin_end] = '/';
            _ = c.memcpy(out[origin_end + 1 ..].ptr, href.ptr, href.len);
            url_len = origin_end + 1 + href.len;
        } else {
            if (dir_end + href.len >= out.len) return null;
            _ = c.memcpy(out, base.ptr, dir_end);
            _ = c.memcpy(out[dir_end..].ptr, href.ptr, href.len);
            url_len = dir_end + href.len;
        }
    }
    return preloadNormalizeDotSegments(out[0..url_len]);
}
var preload_viewport_width: i32 = 0;
var preload_viewport_dpr_milli: i32 = 1000;
export fn if_http_set_viewport(width_px: c_int, dpr_milli: c_int) callconv(.c) void {
    @atomicStore(i32, &preload_viewport_width, if (width_px > 0) @min(width_px, 100000) else 0, .release);
    @atomicStore(i32, &preload_viewport_dpr_milli, if (dpr_milli > 0) @min(dpr_milli, 10000) else 1000, .release);
}
fn preloadViewportWidth() f64 {
    const w = @atomicLoad(i32, &preload_viewport_width, .acquire);
    return if (w > 0) @floatFromInt(w) else 1024;
}
fn preloadParseNumber(text: []const u8, pos: *usize) ?f64 {
    var i = pos.*;
    var value: f64 = 0;
    var any = false;
    while (i < text.len and text[i] >= '0' and text[i] <= '9') : (i += 1) {
        value = value * 10 + @as(f64, @floatFromInt(text[i] - '0'));
        any = true;
        if (value > 10000000) return null;
    }
    if (i < text.len and text[i] == '.') {
        i += 1;
        var scale: f64 = 0.1;
        while (i < text.len and text[i] >= '0' and text[i] <= '9') : (i += 1) {
            value += @as(f64, @floatFromInt(text[i] - '0')) * scale;
            scale /= 10;
            any = true;
        }
    }
    if (!any) return null;
    pos.* = i;
    return value;
}
fn preloadSizesLength(text_in: []const u8, viewport: f64) ?f64 {
    const text = trimSlice(text_in);
    var pos: usize = 0;
    const value = preloadParseNumber(text, &pos) orelse return null;
    const unit = trimSlice(text[pos..]);
    if (ciEqSlice(unit, "px") or unit.len == 0) return value;
    if (ciEqSlice(unit, "vw") or ciEqSlice(unit, "%")) return viewport * value / 100;
    if (ciEqSlice(unit, "em") or ciEqSlice(unit, "rem")) return value * 16;
    return null;
}
fn preloadSizesEval(sizes: []const u8, viewport: f64) ?f64 {
    var start: usize = 0;
    var depth: usize = 0;
    var i: usize = 0;
    while (i <= sizes.len) : (i += 1) {
        if (i < sizes.len and sizes[i] == '(') depth += 1;
        if (i < sizes.len and sizes[i] == ')' and depth > 0) depth -= 1;
        if (i != sizes.len and !(sizes[i] == ',' and depth == 0)) continue;
        const item = trimSlice(sizes[start..i]);
        start = i + 1;
        if (item.len == 0) continue;
        if (item[0] != '(') return preloadSizesLength(item, viewport);
        var matched = true;
        var rest = item;
        while (rest.len > 0 and rest[0] == '(') {
            var close_found: ?usize = null;
            var d: usize = 0;
            for (rest, 0..) |ch, ci| {
                if (ch == '(') d += 1;
                if (ch == ')') {
                    d -= 1;
                    if (d == 0) {
                        close_found = ci;
                        break;
                    }
                }
            }
            const close_at = close_found orelse return null;
            const cond = trimSlice(rest[1..close_at]);
            var colon: ?usize = null;
            for (cond, 0..) |ch, ci| {
                if (ch == ':') {
                    colon = ci;
                    break;
                }
            }
            const colon_at = colon orelse return null;
            const feature = trimSlice(cond[0..colon_at]);
            const limit = preloadSizesLength(cond[colon_at + 1 ..], viewport) orelse return null;
            if (ciEqSlice(feature, "max-width")) {
                if (viewport > limit) matched = false;
            } else if (ciEqSlice(feature, "min-width")) {
                if (viewport < limit) matched = false;
            } else {
                return null;
            }
            rest = trimSlice(rest[close_at + 1 ..]);
            if (rest.len >= 3 and ciEqSlice(rest[0..3], "and")) {
                rest = trimSlice(rest[3..]);
            } else {
                break;
            }
        }
        if (matched) return preloadSizesLength(rest, viewport);
    }
    return null;
}
export fn if_http_preload_scan(html: ?[*]const u8, html_len: usize, base_url: ?[*:0]const u8) callconv(.c) c_int {
    const data = html orelse return 0;
    const base = if (base_url) |b| abi.sliceZ(b) else "";
    const scan_len = @min(html_len, 1048576);
    var eff_base_buf: [4096]u8 = undefined;
    var eff_base_len: usize = 0;
    if (base.len > 0 and base.len < eff_base_buf.len) {
        _ = c.memcpy(&eff_base_buf, base.ptr, base.len);
        eff_base_len = base.len;
    }
    var base_seen = false;
    {
        var bp: usize = 0;
        while (bp + 5 < scan_len) {
            if (data[bp] == '<' and bp + 4 <= scan_len and ciEqSlice(data[bp + 1 .. bp + 4], "!--")) {
                var cend = bp + 4;
                var found = false;
                while (cend + 3 <= scan_len) : (cend += 1) {
                    if (data[cend] == '-' and data[cend + 1] == '-' and data[cend + 2] == '>') {
                        found = true;
                        break;
                    }
                }
                if (!found) break;
                bp = cend + 3;
                continue;
            }
            if (!(data[bp] == '<' and ciEqSlice(data[bp + 1 .. bp + 5], "base"))) {
                bp += 1;
                continue;
            }
            const after_b = data[bp + 5];
            if (!(after_b == ' ' or after_b == '\t' or after_b == '\n' or after_b == '\r' or after_b == '/' or after_b == '>')) {
                bp += 1;
                continue;
            }
            var bend = bp + 5;
            var bquote: u8 = 0;
            while (bend < scan_len and bend - bp < 8192) {
                const ch = data[bend];
                if (bquote != 0) {
                    if (ch == bquote) bquote = 0;
                } else if (ch == '"' or ch == '\'') {
                    bquote = ch;
                } else if (ch == '>') break;
                bend += 1;
            }
            if (bend >= scan_len or data[bend] != '>') break;
            const btag = data[bp + 5 .. bend];
            bp = bend + 1;
            var bhref_buf: [2048]u8 = undefined;
            var bdec_buf: [2048]u8 = undefined;
            const raw_href = preloadScanAttr(btag, "href", &bhref_buf) orelse continue;
            const decoded = preloadDecodeEntities(raw_href, &bdec_buf) orelse continue;
            var resolved_buf: [4096]u8 = undefined;
            const resolved_len = preloadResolve(eff_base_buf[0..eff_base_len], decoded, &resolved_buf) orelse continue;
            _ = c.memcpy(&eff_base_buf, &resolved_buf, resolved_len);
            eff_base_len = resolved_len;
            base_seen = true;
            break;
        }
    }
    var added: c_int = 0;
    var pos: usize = 0;
    while (pos + 5 < scan_len and added < 128) {
        if (data[pos] == '<' and pos + 4 <= scan_len and ciEqSlice(data[pos + 1 .. pos + 4], "!--")) {
            var cend = pos + 4;
            var found = false;
            while (cend + 3 <= scan_len) : (cend += 1) {
                if (data[cend] == '-' and data[cend + 1] == '-' and data[cend + 2] == '>') {
                    found = true;
                    break;
                }
            }
            if (!found) break;
            pos = cend + 3;
            continue;
        }
        const is_link = data[pos] == '<' and ciEqSlice(data[pos + 1 .. pos + 5], "link");
        const is_base = data[pos] == '<' and ciEqSlice(data[pos + 1 .. pos + 5], "base");
        if (!is_link and !is_base) {
            pos += 1;
            continue;
        }
        const after = data[pos + 5];
        if (!(after == ' ' or after == '\t' or after == '\n' or after == '\r' or after == '/' or after == '>')) {
            pos += 1;
            continue;
        }
        var end = pos + 5;
        var quote: u8 = 0;
        while (end < scan_len and end - pos < 8192) {
            const ch = data[end];
            if (quote != 0) {
                if (ch == quote) quote = 0;
            } else if (ch == '"' or ch == '\'') {
                quote = ch;
            } else if (ch == '>') break;
            end += 1;
        }
        if (end >= scan_len) break;
        if (data[end] != '>') {
            pos += 1;
            continue;
        }
        const tag = data[pos + 5 .. end];
        pos = end + 1;
        var href_buf: [2048]u8 = undefined;
        var dec_buf: [2048]u8 = undefined;
        if (is_base) {
            if (base_seen) continue;
            const raw_href = preloadScanAttr(tag, "href", &href_buf) orelse continue;
            const decoded = preloadDecodeEntities(raw_href, &dec_buf) orelse continue;
            var resolved_buf: [4096]u8 = undefined;
            const resolved_len = preloadResolve(eff_base_buf[0..eff_base_len], decoded, &resolved_buf) orelse continue;
            _ = c.memcpy(&eff_base_buf, &resolved_buf, resolved_len);
            eff_base_len = resolved_len;
            base_seen = true;
            continue;
        }
        var rel_buf: [2048]u8 = undefined;
        var as_buf: [2048]u8 = undefined;
        var prio_buf: [2048]u8 = undefined;
        const rel = preloadScanAttr(tag, "rel", &rel_buf) orelse continue;
        const is_preload = preloadRelHas(rel, "preload") or preloadRelHas(rel, "modulepreload");
        const is_preconnect = preloadRelHas(rel, "preconnect");
        const is_dns_prefetch = preloadRelHas(rel, "dns-prefetch");
        if (!is_preload and !is_preconnect and !is_dns_prefetch) continue;
        if (is_preconnect or is_dns_prefetch) {
            const raw_href2 = preloadScanAttr(tag, "href", &href_buf) orelse continue;
            const href2 = preloadDecodeEntities(raw_href2, &dec_buf) orelse continue;
            var origin_buf: [4096]u8 = undefined;
            const origin_len = preloadResolve(eff_base_buf[0..eff_base_len], href2, &origin_buf) orelse continue;
            var cut = origin_len;
            var oi: usize = 0;
            while (oi + 2 < origin_len) : (oi += 1) {
                if (origin_buf[oi] == ':' and origin_buf[oi + 1] == '/' and origin_buf[oi + 2] == '/') {
                    var oj = oi + 3;
                    while (oj < origin_len and origin_buf[oj] != '/' and origin_buf[oj] != '?' and origin_buf[oj] != '#') oj += 1;
                    cut = oj;
                    break;
                }
            }
            if (cut + 2 >= origin_buf.len) continue;
            origin_buf[cut] = '/';
            origin_buf[cut + 1] = 0;
            if_http_preload_hint(@ptrCast(&origin_buf), if (is_preconnect) 1 else 3, false);
            preloadWarmupRecord(origin_buf[0 .. cut + 1], if (is_preconnect) 1 else 2);
            added += 1;
            if (!is_preload) continue;
        }
        {
            var srcset_buf: [2048]u8 = undefined;
            if (preloadScanAttr(tag, "imagesrcset", &srcset_buf)) |srcset| {
                var urgency2: c_int = 4;
                var prio2_buf: [2048]u8 = undefined;
                if (preloadScanAttr(tag, "fetchpriority", &prio2_buf)) |prio2| {
                    if (ciEqSlice(prio2, "high")) urgency2 = 1 else if (ciEqSlice(prio2, "low")) urgency2 = 6;
                }
                const Cand = struct { url: []const u8 = "", kind: u8 = 0, value: f64 = 0 };
                var cands: [16]Cand = @splat(.{});
                var cand_count: usize = 0;
                var sp: usize = 0;
                while (sp < srcset.len and cand_count < cands.len) {
                    while (sp < srcset.len and (srcset[sp] == ' ' or srcset[sp] == '\t' or srcset[sp] == ',' or srcset[sp] == '\n' or srcset[sp] == '\r')) sp += 1;
                    if (sp >= srcset.len) break;
                    const ustart = sp;
                    while (sp < srcset.len and srcset[sp] != ' ' and srcset[sp] != '\t' and srcset[sp] != '\n' and srcset[sp] != '\r') sp += 1;
                    var uend = sp;
                    var trailing_comma = false;
                    while (uend > ustart and srcset[uend - 1] == ',') {
                        uend -= 1;
                        trailing_comma = true;
                    }
                    const cand_url = srcset[ustart..uend];
                    var kind: u8 = 0;
                    var value: f64 = 0;
                    if (!trailing_comma) {
                        while (sp < srcset.len and (srcset[sp] == ' ' or srcset[sp] == '\t')) sp += 1;
                        const dstart = sp;
                        while (sp < srcset.len and srcset[sp] != ',') sp += 1;
                        const desc = trimSlice(srcset[dstart..sp]);
                        if (desc.len >= 2) {
                            var dpos: usize = 0;
                            if (preloadParseNumber(desc, &dpos)) |num| {
                                const unit = trimSlice(desc[dpos..]);
                                if (ciEqSlice(unit, "w")) {
                                    kind = 1;
                                    value = num;
                                } else if (ciEqSlice(unit, "x")) {
                                    kind = 2;
                                    value = num;
                                }
                            }
                        }
                    }
                    if (sp < srcset.len and srcset[sp] == ',') sp += 1;
                    if (cand_url.len == 0 or cand_url[0] == '#' or ciEqSlice(cand_url[0..@min(cand_url.len, 5)], "data:") or ciEqSlice(cand_url[0..@min(cand_url.len, 5)], "blob:")) continue;
                    cands[cand_count] = .{ .url = cand_url, .kind = kind, .value = value };
                    cand_count += 1;
                }
                if (cand_count > 0) {
                    const viewport = preloadViewportWidth();
                    const dpr = @as(f64, @floatFromInt(@atomicLoad(i32, &preload_viewport_dpr_milli, .acquire))) / 1000;
                    var sizes_buf: [2048]u8 = undefined;
                    var source_px = viewport;
                    if (preloadScanAttr(tag, "imagesizes", &sizes_buf)) |sizes| {
                        if (preloadSizesEval(sizes, viewport)) |evaluated| {
                            if (evaluated > 0) source_px = evaluated;
                        }
                    }
                    var has_w = false;
                    var has_x = false;
                    for (cands[0..cand_count]) |cand| {
                        if (cand.kind == 1) has_w = true;
                        if (cand.kind == 2) has_x = true;
                    }
                    var pick: ?usize = null;
                    if (has_w and !has_x) {
                        const need = source_px * dpr;
                        var best: f64 = 0;
                        for (cands[0..cand_count], 0..) |cand, ci| {
                            if (cand.kind != 1) continue;
                            if (cand.value >= need and (pick == null or cand.value < best)) {
                                pick = ci;
                                best = cand.value;
                            }
                        }
                        if (pick == null) {
                            for (cands[0..cand_count], 0..) |cand, ci| {
                                if (cand.kind != 1) continue;
                                if (pick == null or cand.value > best) {
                                    pick = ci;
                                    best = cand.value;
                                }
                            }
                        }
                    } else if (has_x and !has_w) {
                        var best: f64 = 0;
                        for (cands[0..cand_count], 0..) |cand, ci| {
                            if (cand.kind != 2) continue;
                            if (cand.value >= dpr and (pick == null or cand.value < best)) {
                                pick = ci;
                                best = cand.value;
                            }
                        }
                        if (pick == null) {
                            for (cands[0..cand_count], 0..) |cand, ci| {
                                if (cand.kind != 2) continue;
                                if (pick == null or cand.value > best) {
                                    pick = ci;
                                    best = cand.value;
                                }
                            }
                        }
                    }
                    var hinted: usize = 0;
                    if (pick) |pick_at| {
                        var cand_dec_buf: [2048]u8 = undefined;
                        if (preloadDecodeEntities(cands[pick_at].url, &cand_dec_buf)) |cand_href| {
                            var cand_url_buf: [4096]u8 = undefined;
                            if (preloadResolve(eff_base_buf[0..eff_base_len], cand_href, &cand_url_buf)) |cand_url_len| {
                                cand_url_buf[cand_url_len] = 0;
                                if (added < 128) {
                                    if_http_preload_hint(@ptrCast(&cand_url_buf), urgency2, true);
                                    added += 1;
                                    hinted += 1;
                                }
                            }
                        }
                    } else {
                        for (cands[0..cand_count]) |cand| {
                            if (hinted >= 8 or added >= 128) break;
                            var cand_dec_buf: [2048]u8 = undefined;
                            const cand_href = preloadDecodeEntities(cand.url, &cand_dec_buf) orelse continue;
                            var cand_url_buf: [4096]u8 = undefined;
                            const cand_url_len = preloadResolve(eff_base_buf[0..eff_base_len], cand_href, &cand_url_buf) orelse continue;
                            cand_url_buf[cand_url_len] = 0;
                            if_http_preload_hint(@ptrCast(&cand_url_buf), urgency2, true);
                            added += 1;
                            hinted += 1;
                        }
                    }
                    if (hinted > 0) continue;
                }
            }
        }
        const raw_href = preloadScanAttr(tag, "href", &href_buf) orelse continue;
        const href = preloadDecodeEntities(raw_href, &dec_buf) orelse continue;
        if (href.len == 0 or href[0] == '#' or ciEqSlice(href[0..@min(href.len, 5)], "data:") or ciEqSlice(href[0..@min(href.len, 5)], "blob:")) continue;
        var urgency: c_int = 2;
        if (preloadScanAttr(tag, "as", &as_buf)) |as_val| {
            if (ciEqSlice(as_val, "style") or ciEqSlice(as_val, "script") or ciEqSlice(as_val, "font")) urgency = 1 else if (ciEqSlice(as_val, "image")) urgency = 4 else if (ciEqSlice(as_val, "audio") or ciEqSlice(as_val, "video")) urgency = 5;
        }
        if (preloadRelHas(rel, "modulepreload")) urgency = 1;
        if (preloadScanAttr(tag, "fetchpriority", &prio_buf)) |prio| {
            if (ciEqSlice(prio, "high")) urgency = 1 else if (ciEqSlice(prio, "low")) urgency = 6;
        }
        var url_buf: [4096]u8 = undefined;
        const url_len = preloadResolve(eff_base_buf[0..eff_base_len], href, &url_buf) orelse continue;
        url_buf[url_len] = 0;
        if_http_preload_hint(@ptrCast(&url_buf), urgency, true);
        added += 1;
    }
    return added;
}
const PreloadWarmup = struct { url: [512]u8 = @splat(0), len: usize = 0, kind: u8 = 0, active: bool = false, used_sec: i64 = 0, seq: u64 = 0, origin_hash: u64 = 0 };
var preload_warmups: [32]PreloadWarmup = @splat(.{});
fn preloadWarmupRecord(url: []const u8, kind: u8) void {
    if (url.len == 0 or url.len >= 512) return;
    const origin_hash = preloadOriginHash();
    while (@atomicRmw(u32, &preload_hint_lock, .Xchg, 1, .acquire) != 0) spinYield();
    defer @atomicStore(u32, &preload_hint_lock, 0, .release);
    var slot: ?usize = null;
    var oldest: usize = 0;
    for (&preload_warmups, 0..) |*e, ei| {
        if (e.active and e.origin_hash == origin_hash and ciEqSlice(e.url[0..e.len], url)) {
            slot = ei;
            break;
        }
        if (!e.active and slot == null) slot = ei;
        if (e.seq < preload_warmups[oldest].seq) oldest = ei;
    }
    const ti = slot orelse oldest;
    const keep_kind = if (preload_warmups[ti].active and preload_warmups[ti].origin_hash == origin_hash and ciEqSlice(preload_warmups[ti].url[0..preload_warmups[ti].len], url)) @min(preload_warmups[ti].kind, kind) else kind;
    preload_hint_seq +|= 1;
    preload_warmups[ti] = .{ .len = url.len, .kind = keep_kind, .active = true, .used_sec = nowUnixNet(), .seq = preload_hint_seq, .origin_hash = origin_hash };
    _ = c.memcpy(&preload_warmups[ti].url, url.ptr, url.len);
    preload_warmups[ti].url[url.len] = 0;
}
fn preloadWarmupLive(e: *PreloadWarmup, now: i64) bool {
    if (!e.active) return false;
    if (now - e.used_sec > 120) {
        e.active = false;
        return false;
    }
    return true;
}
fn preloadWarmupTakeOldest(url_out: [*]u8, url_cap: usize, kind_out: *u8) bool {
    while (@atomicRmw(u32, &preload_hint_lock, .Xchg, 1, .acquire) != 0) spinYield();
    defer @atomicStore(u32, &preload_hint_lock, 0, .release);
    const now = nowUnixNet();
    var best: ?usize = null;
    for (&preload_warmups, 0..) |*e, ei| {
        if (!preloadWarmupLive(e, now)) continue;
        if (best == null or e.seq < preload_warmups[best.?].seq) best = ei;
    }
    const bi = best orelse return false;
    const e = &preload_warmups[bi];
    if (e.len + 1 > url_cap) return false;
    _ = c.memcpy(url_out, &e.url, e.len);
    url_out[e.len] = 0;
    kind_out.* = e.kind;
    e.active = false;
    return true;
}
fn parsePortNet(text: []const u8) ?c_int {
    if (text.len == 0 or text.len > 5) return null;
    var value: c_int = 0;
    for (text) |ch| {
        if (ch < '0' or ch > '9') return null;
        value = value * 10 + (ch - '0');
    }
    if (value <= 0 or value > 65535) return null;
    return value;
}
fn preloadWarmupOne(url: []const u8, kind: u8) bool {
    if (torEnvEnabled()) return false;
    var is_https = false;
    var rest: []const u8 = undefined;
    if (url.len > 8 and ciEqSlice(url[0..8], "https://")) {
        is_https = true;
        rest = url[8..];
    } else if (url.len > 7 and ciEqSlice(url[0..7], "http://")) {
        rest = url[7..];
    } else {
        return false;
    }
    var auth_end: usize = 0;
    while (auth_end < rest.len and rest[auth_end] != '/' and rest[auth_end] != '?' and rest[auth_end] != '#') auth_end += 1;
    const authority = rest[0..auth_end];
    if (authority.len == 0 or authority.len >= 256) return false;
    var host_buf: [256]u8 = @splat(0);
    var port: c_int = if (is_https) 443 else 80;
    if (authority[0] == '[') {
        var close_at: ?usize = null;
        for (authority, 0..) |ch, i| {
            if (ch == ']') close_at = i;
        }
        const ci = close_at orelse return false;
        if (ci <= 1) return false;
        _ = c.memcpy(&host_buf, authority.ptr + 1, ci - 1);
        if (ci + 1 < authority.len) {
            if (authority[ci + 1] != ':') return false;
            port = parsePortNet(authority[ci + 2 ..]) orelse return false;
        }
    } else {
        var colon: ?usize = null;
        for (authority, 0..) |ch, i| {
            if (ch == ':') colon = i;
        }
        const host_part = if (colon) |ci| authority[0..ci] else authority;
        if (host_part.len == 0) return false;
        _ = c.memcpy(&host_buf, host_part.ptr, host_part.len);
        if (colon) |ci| port = parsePortNet(authority[ci + 1 ..]) orelse return false;
    }
    for (abi.sliceZ(@as([*:0]const u8, @ptrCast(&host_buf)))) |ch| {
        if (ch <= 0x20 or ch == 0x7f or ch == '@') return false;
    }
    const host_z: [*:0]const u8 = @ptrCast(&host_buf);
    var proxy: ?Proxy = null;
    var perr: [128]u8 = undefined;
    perr[0] = 0;
    if (resolveProxy(is_https, host_z, port, &proxy, &perr, perr.len) != abi.OK) return false;
    if (proxy) |*pv| {
        freeProxy(pv);
        return false;
    }
    if (kind == 2) {
        var own = false;
        var ttl: u32 = 60;
        const results = resolveWithDeadline(host_z, port, 3000, &own, &ttl) orelse return false;
        defer {
            if (own) freeOwnAddrList(results) else freeaddrinfo(results);
        }
        var ai: ?*AddrInfo = results;
        while (ai) |entry| : (ai = entry.ai_next) {
            if (entry.ai_addr != null) {
                dnsStore(host_z, port, entry, ttl);
                return true;
            }
        }
        return false;
    }
    if (kind != 1) return false;
    var err_buf: [256]u8 = undefined;
    err_buf[0] = 0;
    if (is_https) {
        var tls_conn: ?*TlsConn = null;
        if (connectTls(host_z, port, null, &tls_conn, &err_buf, err_buf.len) != abi.OK) return false;
        h1PoolPut(host_z, port, 0, true, invalid_sock, tls_conn);
        return true;
    }
    var fd: Sock = invalid_sock;
    if (connectTcp(host_z, port, &fd, &err_buf, err_buf.len) != abi.OK) return false;
    h1PoolPut(host_z, port, 0, false, fd, null);
    return true;
}
export fn if_http_preload_warmup_run(max_count: usize) callconv(.c) usize {
    const limit = @min(max_count, 8);
    const started = nowMonoMsNet();
    var warmed: usize = 0;
    var attempted: usize = 0;
    while (attempted < limit) {
        if (nowMonoMsNet() - started > 10000) break;
        if (fetchDeadlineExpired()) break;
        var url_buf: [512]u8 = undefined;
        var kind: u8 = 0;
        if (!preloadWarmupTakeOldest(&url_buf, url_buf.len, &kind)) break;
        attempted += 1;
        if (preloadWarmupOne(abi.sliceZ(@as([*:0]const u8, @ptrCast(&url_buf))), kind)) warmed += 1;
    }
    return warmed;
}
export fn if_http_preload_hint_clear() callconv(.c) void {
    while (@atomicRmw(u32, &preload_hint_lock, .Xchg, 1, .acquire) != 0) spinYield();
    defer @atomicStore(u32, &preload_hint_lock, 0, .release);
    for (&preload_hints) |*e| e.active = false;
    for (&preload_warmups) |*e| e.active = false;
}
const PreloadHintHit = struct { urgency: u8, incremental: bool };
fn preloadHintLookup(url: [*:0]const u8) ?PreloadHintHit {
    const hash = preloadHintHash(abi.sliceZ(url));
    while (@atomicRmw(u32, &preload_hint_lock, .Xchg, 1, .acquire) != 0) spinYield();
    defer @atomicStore(u32, &preload_hint_lock, 0, .release);
    const now = nowUnixNet();
    const origin_hash = preloadOriginHash();
    var fallback: ?PreloadHintHit = null;
    for (&preload_hints) |*e| {
        if (!e.active or e.hash != hash) continue;
        if (now - e.used_sec > 120) {
            e.active = false;
            continue;
        }
        preload_hint_seq +|= 1;
        e.seq = preload_hint_seq;
        if (origin_hash != 0 and e.origin_hash == origin_hash) return .{ .urgency = e.urgency, .incremental = e.incremental };
        if (e.origin_hash == 0 or origin_hash == 0) {
            if (fallback == null) fallback = .{ .urgency = e.urgency, .incremental = e.incremental };
        }
    }
    return fallback;
}
fn preloadHintUrgency(url: [*:0]const u8) ?u8 {
    const hit = preloadHintLookup(url) orelse return null;
    return hit.urgency;
}
fn reqCtxApplyHeaders(headers_text: ?[*:0]const u8) void {
    req_ctx_has_authorization = false;
    const text = headers_text orelse return;
    if (headersTextHasName(text, "authorization")) req_ctx_has_authorization = true;
    var cc_buf: [512]u8 = undefined;
    if (headerValueInto(text, "cache-control", &cc_buf, cc_buf.len)) {
        if (headerContainsToken(@ptrCast(&cc_buf), "no-store")) {
            req_ctx_cache_mode = 2;
        } else if (headerContainsToken(@ptrCast(&cc_buf), "no-cache") and req_ctx_cache_mode == 0) {
            req_ctx_cache_mode = 1;
        }
    }
}
fn sameOriginUrl(a: [*:0]const u8, b: [*:0]const u8) bool {
    const pa = originParts(a, c.strlen(a));
    const pb = originParts(b, c.strlen(b));
    if (!pa.valid or !pb.valid) return false;
    if (pa.https != pb.https or pa.port != pb.port or pa.host_len != pb.host_len) return false;
    return ciEqSlice(a[pa.host_start .. pa.host_start + pa.host_len], b[pb.host_start .. pb.host_start + pb.host_len]);
}
fn filterHeadersText(text: [*:0]const u8, strip_sensitive: bool, strip_content: bool) ?[*:0]u8 {
    var buf: abi.Buf = undefined;
    if_buf_init(&buf);
    defer if_buf_free(&buf);
    var pos: usize = 0;
    while (text[pos] != 0) {
        const line_start = pos;
        while (text[pos] != 0 and text[pos] != '\n') pos += 1;
        var line_end = pos;
        if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
        if (text[pos] == '\n') pos += 1;
        if (line_end <= line_start) continue;
        var colon = line_start;
        while (colon < line_end and text[colon] != ':') colon += 1;
        if (colon >= line_end) continue;
        const name = text[line_start..colon];
        if (strip_sensitive and (ciEqSlice(name, "authorization") or ciEqSlice(name, "cookie") or ciEqSlice(name, "proxy-authorization"))) continue;
        if (strip_content and (ciEqSlice(name, "content-type") or ciEqSlice(name, "content-encoding") or ciEqSlice(name, "content-language") or ciEqSlice(name, "content-location"))) continue;
        if (if_buf_append(&buf, text + line_start, line_end - line_start) != abi.OK) return null;
        if (if_buf_append_str(&buf, "\r\n") != abi.OK) return null;
    }
    if (if_buf_append_char(&buf, 0) != abi.OK) return null;
    return abi.dupeZ(@ptrCast(buf.data.?));
}
fn redirectStripHeaders(current: [*:0]const u8, next: [*:0]const u8, method_converted: bool, headers_text: ?[*:0]const u8, owned: *?[*:0]u8) ?[*:0]const u8 {
    const text = headers_text orelse return null;
    const strip_sensitive = !sameOriginUrl(current, next);
    if (!strip_sensitive and !method_converted) return text;
    const filtered = filterHeadersText(text, strip_sensitive, method_converted) orelse return text;
    c.free(owned.*);
    owned.* = filtered;
    reqCtxApplyHeaders(filtered);
    return filtered;
}
fn cacheStoreAllowed(resp: *const abi.HttpResponse) bool {
    if (req_ctx_cache_mode == 2) return false;
    if (!req_ctx_has_authorization) return true;
    if (if_http_header(resp, "s-maxage") != null) return true;
    const cc = if_http_header(resp, "cache-control") orelse return false;
    return headerContainsToken(cc, "public") or headerContainsToken(cc, "must-revalidate") or headerContainsToken(cc, "s-maxage");
}
fn fetchHttp2(is_https: bool, fd: Sock, tls_conn: ?*TlsConn, host: [*:0]const u8, port: c_int, default_port: c_int, path: [*:0]const u8, query: ?[*:0]const u8, url: [*:0]const u8, cond_etag: ?[*:0]const u8, cond_lm: ?[*:0]const u8, req: *const RequestOpts, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int {
    const client = http2.clientCreate(64 * 1024 * 1024) orelse return abi.ERR_OOM;
    defer http2.clientDestroy(client);
    return fetchHttp2Client(client, is_https, fd, tls_conn, host, port, default_port, path, query, url, cond_etag, cond_lm, req, out, err, errcap, null);
}
fn fetchHttp2Client(client: *http2.Client, is_https: bool, fd: Sock, tls_conn: ?*TlsConn, host: [*:0]const u8, port: c_int, default_port: c_int, path: [*:0]const u8, query: ?[*:0]const u8, url: [*:0]const u8, cond_etag: ?[*:0]const u8, cond_lm: ?[*:0]const u8, req: *const RequestOpts, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize, shared: ?*SharedH2) c_int {
    var authority_buf: [512]u8 = undefined;
    var authority: [*:0]const u8 = host;
    if (port != default_port) {
        if (c.strlen(host) + 7 >= authority_buf.len) return abi.ERR_INVALID;
        _ = c.snprintf(&authority_buf, authority_buf.len, "%s:%d", host, port);
        authority = @ptrCast(&authority_buf);
    }
    var path_buf: abi.Buf = undefined;
    if_buf_init(&path_buf);
    defer if_buf_free(&path_buf);
    _ = if_buf_append_str(&path_buf, path);
    if (query) |q| {
        if (q[0] != 0) {
            _ = if_buf_append_char(&path_buf, '?');
            _ = if_buf_append_str(&path_buf, q);
        }
    }
    const full_path: [*:0]const u8 = if_buf_cstr(&path_buf) orelse "/";
    var cookie_buf: abi.Buf = undefined;
    if_buf_init(&cookie_buf);
    defer if_buf_free(&cookie_buf);
    if (!req.omit_cookies) appendCookieHeader(&cookie_buf, host, path, is_https, req.method);
    var cookie_value: ?[*:0]const u8 = null;
    if (cookie_buf.len > 10) {
        const text: [*]u8 = cookie_buf.data.?;
        text[cookie_buf.len - 2] = 0;
        cookie_value = @ptrCast(text + 8);
    }
    var dictionary_ad = DictionaryAdvertisement{};
    const use_dictionary = is_https and (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept-encoding") and !headersTextHasName(req.headers_text.?, "available-dictionary")) and selectCompressionDictionary(url, &dictionary_ad);
    var headers: [48]http2.Net2Header = undefined;
    var extra_storage: [32][2][512]u8 = undefined;
    var count: usize = 0;
    headers[count] = .{ .name = ":method", .value = req.method, .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":scheme", .value = if (is_https) "https" else "http", .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":authority", .value = authority, .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":path", .value = full_path, .never_index = false };
    count += 1;
    headers[count] = .{ .name = "user-agent", .value = if_mobile_user_agent(), .never_index = false };
    count += 1;
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "sec-ch-ua")) {
        headers[count] = .{ .name = "sec-ch-ua", .value = "\"Not)A;Brand\";v=\"8\", \"Chromium\";v=\"138\", \"Google Chrome\";v=\"138\"", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-ch-ua-mobile", .value = if (uaIsMobile()) "?1" else "?0", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-ch-ua-platform", .value = if (uaIsMobile()) "\"Android\"" else "\"Linux\"", .never_index = false };
        count += 1;
    }
    if ((req.headers_text == null or !headersTextHasName(req.headers_text.?, "sec-fetch-dest")) and count + 5 < headers.len) {
        headers[count] = .{ .name = "sec-fetch-dest", .value = "document", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-fetch-mode", .value = "navigate", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-fetch-site", .value = secFetchSite(req.headers_text, host, port, is_https, true), .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-fetch-user", .value = "?1", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "upgrade-insecure-requests", .value = "1", .never_index = false };
        count += 1;
    }
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept")) {
        headers[count] = .{ .name = "accept", .value = "text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8", .never_index = false };
        count += 1;
    }
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept-language")) {
        headers[count] = .{ .name = "accept-language", .value = "ja,en-US;q=0.9,en;q=0.8", .never_index = false };
        count += 1;
    }
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept-encoding")) {
        headers[count] = .{ .name = "accept-encoding", .value = if (use_dictionary) "gzip, deflate, br, zstd, dcb, dcz" else "gzip, deflate, br, zstd", .never_index = false };
        count += 1;
    }
    if (use_dictionary) {
        headers[count] = .{ .name = "available-dictionary", .value = @ptrCast(&dictionary_ad.available_buf), .never_index = true };
        count += 1;
        if (dictionary_ad.has_id) {
            headers[count] = .{ .name = "dictionary-id", .value = @ptrCast(&dictionary_ad.id_buf), .never_index = true };
            count += 1;
        }
    }
    if (cookie_value) |value| {
        headers[count] = .{ .name = "cookie", .value = value, .never_index = true };
        count += 1;
    }
    if ((req.headers_text == null or !headersTextHasName(req.headers_text.?, "priority")) and count < headers.len) {
        headers[count] = .{ .name = "priority", .value = priorityValueFor(if (req.urgency <= 7) req.urgency else batchUrgency(url), req.incremental), .never_index = false };
        count += 1;
    }
    if (cond_etag) |value| {
        headers[count] = .{ .name = "if-none-match", .value = value, .never_index = false };
        count += 1;
    }
    if (cond_lm) |value| {
        headers[count] = .{ .name = "if-modified-since", .value = value, .never_index = false };
        count += 1;
    }
    if (req.headers_text) |text| {
        var pos: usize = 0;
        var extra: usize = 0;
        while (text[pos] != 0) {
            if (extra >= 32 or count >= headers.len) {
                setErr(err, errcap, "too many request headers");
                return abi.ERR_INVALID;
            }
            const line_start = pos;
            while (text[pos] != 0 and text[pos] != '\n') pos += 1;
            var line_end = pos;
            if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
            if (text[pos] == '\n') pos += 1;
            if (line_end <= line_start) continue;
            var colon: usize = line_start;
            while (colon < line_end and text[colon] != ':') colon += 1;
            if (colon >= line_end) continue;
            var vstart = colon + 1;
            while (vstart < line_end and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
            if (colon - line_start > 511 or line_end - vstart > 511) {
                setErr(err, errcap, "request header too large");
                return abi.ERR_INVALID;
            }
            const nlen = colon - line_start;
            const vlen = line_end - vstart;
            var k: usize = 0;
            while (k < nlen) : (k += 1) {
                var ch = text[line_start + k];
                if (ch >= 'A' and ch <= 'Z') ch += 32;
                extra_storage[extra][0][k] = ch;
            }
            extra_storage[extra][0][nlen] = 0;
            _ = c.memcpy(&extra_storage[extra][1], text + vstart, vlen);
            extra_storage[extra][1][vlen] = 0;
            headers[count] = .{ .name = @ptrCast(&extra_storage[extra][0]), .value = @ptrCast(&extra_storage[extra][1]), .never_index = false };
            count += 1;
            extra += 1;
        }
    }
    const stall_deadline_ms: i64 = if ((ciEqZ(req.method, "GET") or ciEqZ(req.method, "HEAD")) and req.body_len == 0) nowMonoMsNet() + 3500 else 0;
    if (shared) |sh| {
        http2.clientLock(client);
        const shared_stream_id = http2.clientRequest(client, &headers, count, req.body, req.body_len);
        if (shared_stream_id == 0) {
            http2.clientUnlock(client);
            setErr(err, errcap, "failed to build HTTP/2 request");
            return abi.ERR_NETWORK;
        }
        http2.clientUnlock(client);
        const flushed = h2SharedFlush(sh);
        if (!flushed) {
            setErr(err, errcap, "failed to send HTTP/2 request");
            return abi.ERR_NETWORK;
        }
        var seen_body: usize = 0;
        var wait_ticks: usize = 0;
        while (true) {
            wait_ticks += 1;
            if (wait_ticks % 100 == 0) _ = h2SharedFlush(sh);
            if (fetchDeadlineExpired()) {
                http2.clientLock(client);
                http2.clientCancelStream(client, shared_stream_id);
                http2.clientReleaseStream(client, shared_stream_id);
                http2.clientUnlock(client);
                _ = h2SharedFlush(sh);
                setErr(err, errcap, "HTTP/2 response timed out");
                return abi.ERR_NETWORK;
            }
            http2.clientLock(client);
            const stream = http2.clientStream(client, shared_stream_id);
            if (stream == null) {
                http2.clientUnlock(client);
                return abi.ERR_NETWORK;
            }
            if (stream.?.body_len > seen_body) {
                fetchDeadlineProgress(stream.?.body_len - seen_body);
                seen_body = stream.?.body_len;
            }
            if (stall_deadline_ms != 0 and !stream.?.ended and stream.?.status == 0 and stream.?.body_len == 0 and nowMonoMsNet() >= stall_deadline_ms and !fetchCancelled() and !batchExpired()) {
                http2.clientCancelStream(client, shared_stream_id);
                http2.clientReleaseStream(client, shared_stream_id);
                http2.clientUnlock(client);
                _ = h2SharedFlush(sh);
                setErr(err, errcap, "HTTP/2 response stalled before headers");
                return abi.ERR_NETWORK;
            }
            if (stream.?.ended) {
                if (stream.?.reset_error >= 0 or stream.?.status == 0) {
                    http2.clientReleaseStream(client, shared_stream_id);
                    http2.clientUnlock(client);
                    setErr(err, errcap, "HTTP/2 stream was reset by the server");
                    return abi.ERR_NETWORK;
                }
                const detached = http2.clientDetachStream(client, shared_stream_id) orelse {
                    http2.clientUnlock(client);
                    return abi.ERR_NETWORK;
                };
                http2.clientUnlock(client);
                const rc = fillResponseFromParts(out, detached.status, detached.headers, detached.header_len, detached.body, detached.body_len, err, errcap);
                freeOwnedHeadersNet(detached.headers, detached.header_len);
                c.free(detached.body);
                if (rc == abi.OK) {
                    if (!req.omit_cookies) storeResponseCookies(host, is_https, path, out);
                    observeSecurityHeaders(is_https, host, port, out);
                    c.free(out.final_url);
                    out.final_url = abi.dupeZ(url);
                    if (out.final_url == null) return abi.ERR_OOM;
                    maybeStoreCompressionDictionary(url, out);
                }
                return rc;
            }
            http2.clientUnlock(client);
            var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 1000000 };
            _ = nanosleep(&ts, null);
        }
    }
    const stream_id = http2.clientRequest(client, &headers, count, req.body, req.body_len);
    if (stream_id == 0) {
        setErr(err, errcap, "failed to build HTTP/2 request");
        return abi.ERR_NETWORK;
    }
    while (true) {
        if (fetchDeadlineExpired()) {
            setErr(err, errcap, "HTTP/2 response timed out");
            return abi.ERR_NETWORK;
        }
        const stream_before = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
        if (stream_before.ended) break;
        if (stall_deadline_ms != 0 and stream_before.status == 0 and stream_before.body_len == 0 and nowMonoMsNet() >= stall_deadline_ms and !fetchCancelled() and !batchExpired()) {
            setErr(err, errcap, "HTTP/2 response stalled before headers");
            return abi.ERR_NETWORK;
        }
        http2.clientFlushAllPending(client);
        var out_data: ?[*]const u8 = null;
        var out_len: usize = 0;
        http2.clientOutput(client, &out_data, &out_len);
        if (out_len > 0) {
            const send_rc = if (is_https) sendAllTls(tls_conn, out_data.?, out_len) else sendAll(fd, out_data.?, out_len);
            if (send_rc != abi.OK) {
                const stream_now = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
                if (stream_now.ended) break;
                setErr(err, errcap, "failed to send HTTP/2 request");
                return send_rc;
            }
            http2.clientClearOutput(client);
        }
        const stream = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
        if (stream.ended) break;
        if (stream.reset_error >= 0) {
            setErr(err, errcap, "HTTP/2 stream was reset by the server");
            return abi.ERR_NETWORK;
        }
        var chunk: [16384]u8 = undefined;
        const upload_pending = stream.pending_pos < stream.pending_len;
        var recv_timeout_ms: c_int = if (upload_pending or fetch_cancel_flag != null) 250 else 15000;
        if (stall_deadline_ms != 0 and stream.status == 0 and stream.body_len == 0) {
            const left_ms = stall_deadline_ms - nowMonoMsNet();
            if (left_ms < recv_timeout_ms) recv_timeout_ms = @intCast(@max(left_ms, 1));
        }
        if (is_https) {
            if_tls_set_recv_timeout(tls_conn, recv_timeout_ms);
        } else {
            sockSetRecvTimeoutMs(fd, @intCast(recv_timeout_ms));
        }
        cancelSockArm(is_https, fd, tls_conn);
        const n = if (is_https) if_tls_read(tls_conn, &chunk, chunk.len) else recv(fd, &chunk, chunk.len, 0);
        cancelSockDisarm();
        if (n == -2 and is_https) continue;
        if (n < 0) {
            if (!is_https and (isInterrupted() or isRecvTimeoutNet())) continue;
            setErr(err, errcap, "failed to receive HTTP/2 response");
            return if (is_https) ERR_TLS else abi.ERR_NETWORK;
        }
        if (n == 0) {
            const stream_now = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
            if (stream_now.ended) break;
            setErr(err, errcap, "HTTP/2 connection closed before the response completed");
            return abi.ERR_NETWORK;
        }
        fetchDeadlineProgress(@intCast(n));
        if (http2.clientFeed(client, &chunk, @intCast(n)) != abi.OK) {
            setErr(err, errcap, "invalid HTTP/2 response");
            return abi.ERR_PARSE;
        }
    }
    const stream = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
    if (stream.status == 0) {
        setErr(err, errcap, "HTTP/2 response had no status");
        return abi.ERR_PARSE;
    }
    const rc = fillResponseFromParts(out, stream.status, stream.headers, stream.header_len, stream.body, stream.body_len, err, errcap);
    http2.clientReleaseStream(client, stream_id);
    if (rc == abi.OK) {
        if (!req.omit_cookies) storeResponseCookies(host, is_https, path, out);
        observeSecurityHeaders(is_https, host, port, out);
        c.free(out.final_url);
        out.final_url = abi.dupeZ(url);
        if (out.final_url == null) return abi.ERR_OOM;
        maybeStoreCompressionDictionary(url, out);
    }
    return rc;
}
const BatchItem = struct {
    idx: usize = 0,
    path_buf: abi.Buf = .{ .data = null, .len = 0, .cap = 0 },
    cookie_buf: abi.Buf = .{ .data = null, .len = 0, .cap = 0 },
    stream_id: u32 = 0,
    done: bool = false,
};

fn batchParse(url: [*:0]const u8, arena: *abi.Arena, host_out: *[*:0]const u8, port_out: *c_int, path_out: *[*:0]const u8, query_out: *?[*:0]const u8) bool {
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, url, &parsed) != abi.OK) return false;
    const scheme = parsed.scheme orelse return false;
    if (!ciEqZ(scheme, "https")) return false;
    const host = parsed.host orelse return false;
    if (host[0] == 0) return false;
    host_out.* = host;
    port_out.* = if (parsed.port > 0) parsed.port else 443;
    path_out.* = if (parsed.path) |p| (if (p[0] != 0) p else "/") else "/";
    query_out.* = parsed.query;
    return true;
}

fn batchUrgency(url: [*:0]const u8) u8 {
    const text = abi.sliceZ(url);
    var end = text.len;
    for (text, 0..) |ch, i| {
        if (ch == '?' or ch == '#') { end = i; break; }
    }
    const path = text[0..end];
    const exts = [_]struct { ext: []const u8, u: u8 }{
        .{ .ext = ".css", .u = 1 }, .{ .ext = ".js", .u = 1 }, .{ .ext = ".mjs", .u = 1 },
        .{ .ext = ".woff2", .u = 1 }, .{ .ext = ".woff", .u = 1 }, .{ .ext = ".ttf", .u = 1 },
        .{ .ext = ".html", .u = 2 }, .{ .ext = ".json", .u = 2 }, .{ .ext = ".wasm", .u = 2 },
        .{ .ext = ".png", .u = 4 }, .{ .ext = ".jpg", .u = 4 }, .{ .ext = ".jpeg", .u = 4 },
        .{ .ext = ".gif", .u = 4 }, .{ .ext = ".webp", .u = 4 }, .{ .ext = ".avif", .u = 4 },
        .{ .ext = ".svg", .u = 4 }, .{ .ext = ".ico", .u = 4 },
        .{ .ext = ".mp4", .u = 5 }, .{ .ext = ".webm", .u = 5 }, .{ .ext = ".mp3", .u = 5 },
        .{ .ext = ".ogg", .u = 5 }, .{ .ext = ".wav", .u = 5 },
    };
    for (exts) |e| {
        if (path.len >= e.ext.len and ciEqSlice(path[path.len - e.ext.len ..], e.ext)) return e.u;
    }
    return 3;
}
fn batchEffectiveUrgency(url: [*:0]const u8, urgencies: ?[*]const u8, idx: usize) u8 {
    const raw = if (urgencies != null and urgencies.?[idx] <= 7) urgencies.?[idx] else (preloadHintUrgency(url) orelse batchUrgency(url));
    const aged = batch_budget_ms > 0 and nowMonoMsNet() - batch_start_ms > @divTrunc(batch_budget_ms, 2);
    return if (aged and raw >= 6) 3 else raw;
}
fn batchEffectiveIncremental(url: [*:0]const u8, incrementals: ?[*]const bool, idx: usize) bool {
    if (incrementals) |inc| return inc[idx];
    const hit = preloadHintLookup(url) orelse return true;
    return hit.incremental;
}
fn batchPriorityValue(urgency: u8) [*:0]const u8 {
    return switch (urgency) {
        0 => "u=0",
        1 => "u=1",
        2 => "u=2",
        4 => "u=4, i",
        5 => "u=5, i",
        6 => "u=6, i",
        7 => "u=7, i",
        else => "u=3, i",
    };
}
fn priorityValueFor(urgency: u8, incremental: bool) [*:0]const u8 {
    if (!incremental) {
        return switch (urgency) {
            0 => "u=0",
            1 => "u=1",
            2 => "u=2",
            4 => "u=4",
            5 => "u=5",
            6 => "u=6",
            7 => "u=7",
            else => "u=3",
        };
    }
    return batchPriorityValue(urgency);
}
fn appendPriorityHeaderText(buf: *abi.Buf, req: *const RequestOpts, url: [*:0]const u8) void {
    if (req.headers_text != null and headersTextHasName(req.headers_text.?, "priority")) return;
    _ = if_buf_appendf(buf, "Priority: %s\r\n", priorityValueFor(if (req.urgency <= 7) req.urgency else batchUrgency(url), req.incremental));
}
const IfFetchItem = extern struct {
    url: ?[*:0]const u8,
    urgency: u8,
    incremental: bool,
};
export fn if_http_get_batch(urls: [*]const ?[*:0]const u8, count: usize, outs: [*]*abi.HttpResponse, rcs: [*]c_int) callconv(.c) void {
    if (count == 0) return;
    if (count > 4096) {
        for (0..count) |i| {
            if (rcs[i] == 999) rcs[i] = abi.ERR_INVALID;
        }
        return;
    }
    batchCore(urls, count, outs, rcs, null, null);
}
fn batchFallbackGet(url: [*:0]const u8, idx: usize, outs: [*]*abi.HttpResponse, urgencies: ?[*]const u8, incrementals: ?[*]const bool) c_int {
    const saved_urgency = req_ctx_urgency;
    const saved_incremental = req_ctx_incremental;
    if (urgencies != null and urgencies.?[idx] <= 7) req_ctx_urgency = urgencies.?[idx];
    if (incrementals) |inc| req_ctx_incremental = inc[idx];
    defer {
        req_ctx_urgency = saved_urgency;
        req_ctx_incremental = saved_incremental;
    }
    var err: [256]u8 = undefined;
    err[0] = 0;
    return if_http_get(url, 5, outs[idx], &err, err.len);
}
fn copyResponseDirect(dst: *abi.HttpResponse, src: *const abi.HttpResponse) c_int {
    responseReset(dst);
    dst.arena = if_arena_new(4096);
    if (dst.arena == null) return abi.ERR_OOM;
    dst.status = src.status;
    if (src.header_len > 0) {
        const raw = if_arena_alloc(dst.arena, src.header_len * @sizeOf(abi.HttpHeader), @alignOf(abi.HttpHeader)) orelse return abi.ERR_OOM;
        dst.headers = @ptrCast(@alignCast(raw));
        for (0..src.header_len) |i| {
            const name = src.headers.?[i].name orelse "";
            const value = src.headers.?[i].value orelse "";
            dst.headers.?[i].name = if_arena_strndup(dst.arena, name, c.strlen(name));
            dst.headers.?[i].value = if_arena_strndup(dst.arena, value, c.strlen(value));
            if (dst.headers.?[i].name == null or dst.headers.?[i].value == null) return abi.ERR_OOM;
        }
        dst.header_len = src.header_len;
    }
    if (src.body.len > 0) {
        if (if_buf_append(&dst.body, src.body.data.?, src.body.len) != abi.OK) return abi.ERR_OOM;
    }
    return abi.OK;
}
const BatchParsed = struct {
    host: [256]u8 = @splat(0),
    port: c_int = 443,
    ok: bool = false,
};
threadlocal var batch_deferred_count: usize = 0;
threadlocal var batch_deferred_idx: [256]usize = @splat(0);
threadlocal var batch_deferred_urgency: [256]u8 = @splat(0);
threadlocal var batch_deferred_depth: [256]u8 = @splat(0);
threadlocal var batch_deferred_listed: usize = 0;
threadlocal var batch_depth: usize = 0;
threadlocal var batch_deferred_generation: u64 = 0;
threadlocal var batch_expired_by_urgency: [8]usize = @splat(0);
threadlocal var batch_cancelled_by_urgency: [8]usize = @splat(0);
fn batchNoteDeferred(urls: [*]const ?[*:0]const u8, urgencies: ?[*]const u8, idx: usize) void {
    const url = urls[idx] orelse return;
    const raw: u8 = if (urgencies != null and urgencies.?[idx] <= 7) urgencies.?[idx] else (preloadHintUrgency(url) orelse batchUrgency(url));
    if (fetchCancelled()) {
        batch_cancelled_by_urgency[raw] += 1;
        return;
    }
    batch_expired_by_urgency[raw] += 1;
    if (raw >= 6) {
        batch_deferred_count += 1;
        if (batch_deferred_listed < batch_deferred_idx.len) {
            batch_deferred_idx[batch_deferred_listed] = idx;
            batch_deferred_urgency[batch_deferred_listed] = raw;
            batch_deferred_depth[batch_deferred_listed] = @intCast(@min(batch_depth, 255));
            batch_deferred_listed += 1;
        }
    }
}
fn batchCore(urls: [*]const ?[*:0]const u8, count: usize, outs: [*]*abi.HttpResponse, rcs: [*]c_int, urgencies: ?[*]const u8, incrementals: ?[*]const bool) void {
    for (0..count) |bi| {
        if (rcs[bi] != 999) continue;
        const bu = urls[bi] orelse continue;
        if (torRouteWanted(bu)) rcs[bi] = batchFallbackGet(bu, bi, outs, urgencies, incrementals);
    }
    if (c.getenv("IF_TIMING") != null) _ = c.fprintf(@extern(*?*anyopaque, .{ .name = "stderr" }).*, "batch enter %zu\n", count);
    const saved_batch_deadline = batch_deadline_ms;
    const saved_batch_start = batch_start_ms;
    const saved_batch_budget = batch_budget_ms;
    const saved_batch_auth = req_ctx_has_authorization;
    req_ctx_has_authorization = false;
    batch_start_ms = nowMonoMsNet();
    batch_budget_ms = 12000;
    if (c.getenv("IF_BATCH_DEADLINE_MS")) |v| {
        const ms: i64 = @intCast(c.strtol(v, null, 10));
        if (ms > 0) batch_budget_ms = @min(ms, 60000);
    }
    batch_deadline_ms = batch_start_ms + batch_budget_ms;
    if (saved_batch_deadline != 0 and saved_batch_deadline < batch_deadline_ms) batch_deadline_ms = saved_batch_deadline;
    if (saved_batch_deadline == 0) {
        batch_deferred_count = 0;
        batch_deferred_listed = 0;
        batch_expired_by_urgency = @splat(0);
        batch_cancelled_by_urgency = @splat(0);
        batch_deferred_generation += 1;
    }
    batch_depth += 1;
    defer {
        batch_depth -= 1;
        batch_deadline_ms = saved_batch_deadline;
        batch_start_ms = saved_batch_start;
        batch_budget_ms = saved_batch_budget;
        req_ctx_has_authorization = saved_batch_auth;
    }
    var parsed_list: ?[*]BatchParsed = null;
    if (count > 0) {
        if (c.calloc(count, @sizeOf(BatchParsed))) |mem| {
            parsed_list = @ptrCast(@alignCast(mem));
            const arena = if_arena_new(8192);
            if (arena) |ar| {
                for (0..count) |pi| {
                    const url_pi = urls[pi] orelse continue;
                    var host_pi: [*:0]const u8 = "";
                    var port_pi: c_int = 443;
                    var path_pi: [*:0]const u8 = "/";
                    var query_pi: ?[*:0]const u8 = null;
                    if (batchParse(url_pi, ar, &host_pi, &port_pi, &path_pi, &query_pi) and c.strlen(host_pi) < 256) {
                        _ = c.memcpy(&parsed_list.?[pi].host, host_pi, c.strlen(host_pi) + 1);
                        parsed_list.?[pi].port = port_pi;
                        parsed_list.?[pi].ok = true;
                    }
                }
                if_arena_destroy(ar);
            }
        }
    }
    defer c.free(parsed_list);
    var next_same: ?[*]i64 = null;
    if (parsed_list) |pl| {
        if (c.malloc(count * @sizeOf(i64))) |mem| {
            next_same = @ptrCast(@alignCast(mem));
            for (0..count) |ni| next_same.?[ni] = -1;
            if (c.calloc(8192, @sizeOf(i64))) |tmem| {
                const table: [*]i64 = @ptrCast(@alignCast(tmem));
                for (0..8192) |ti| table[ti] = -1;
                var ri = count;
                while (ri > 0) {
                    ri -= 1;
                    if (!pl[ri].ok) continue;
                    var hash: u64 = 1469598103934665603;
                    for (abi.sliceZ(@as([*:0]const u8, @ptrCast(&pl[ri].host)))) |ch| {
                        hash ^= if (ch >= 'A' and ch <= 'Z') ch + 32 else ch;
                        hash *%= 1099511628211;
                    }
                    hash ^= @intCast(@as(u32, @bitCast(pl[ri].port)));
                    var slot: usize = @intCast(hash & 8191);
                    while (table[slot] >= 0) {
                        const oj: usize = @intCast(table[slot]);
                        if (pl[oj].port == pl[ri].port and c.strcasecmp(@ptrCast(&pl[oj].host), @ptrCast(&pl[ri].host)) == 0) break;
                        slot = (slot + 1) & 8191;
                    }
                    next_same.?[ri] = table[slot];
                    table[slot] = @intCast(ri);
                }
                c.free(tmem);
            } else {
                c.free(next_same);
                next_same = null;
            }
        }
    }
    defer c.free(next_same);
    var dup_of: ?[*]i64 = null;
    if (count > 0) {
        if (c.malloc(count * @sizeOf(i64))) |mem| {
            dup_of = @ptrCast(@alignCast(mem));
            for (0..count) |di| dup_of.?[di] = -1;
            const keys_mem = c.calloc(count, @sizeOf(?[*:0]u8));
            const table_mem = c.calloc(8192, @sizeOf(i64));
            if (keys_mem != null and table_mem != null) {
                const keys: [*]?[*:0]u8 = @ptrCast(@alignCast(keys_mem.?));
                const table: [*]i64 = @ptrCast(@alignCast(table_mem.?));
                for (0..8192) |ti| table[ti] = -1;
                defer {
                    for (0..count) |di| c.free(keys[di]);
                    c.free(keys_mem);
                    c.free(table_mem);
                }
                for (0..count) |di| {
                    if (rcs[di] != 999) continue;
                    const url_di = urls[di] orelse continue;
                    var err: [128]u8 = undefined;
                    err[0] = 0;
                    if (cacheFreshFill(url_di, outs[di], &err, err.len) == abi.OK) {
                        rcs[di] = abi.OK;
                        continue;
                    }
                    keys[di] = cacheKeyAlloc(url_di);
                    if (keys[di]) |key_di| {
                        var slot: usize = @intCast(cacheKeyHash(key_di) & 8191);
                        while (table[slot] >= 0) {
                            const dj: usize = @intCast(table[slot]);
                            if (keys[dj] != null and c.strcmp(key_di, keys[dj].?) == 0) {
                                dup_of.?[di] = @intCast(dj);
                                break;
                            }
                            slot = (slot + 1) & 8191;
                        }
                        if (dup_of.?[di] < 0) table[slot] = @intCast(di);
                    }
                }
            } else {
                c.free(keys_mem);
                c.free(table_mem);
            }
        }
    }
    defer c.free(dup_of);
    var batch_head: ?[*]usize = null;
    defer c.free(batch_head);
    var batch_order: ?[*]usize = null;
    defer c.free(batch_order);
    if (count > 0) {
        if (c.malloc(count * @sizeOf(usize))) |mem| {
            batch_order = @ptrCast(@alignCast(mem));
            for (0..count) |oi| batch_order.?[oi] = oi;
            if (next_same) |ns| {
                if (c.malloc(count * @sizeOf(usize))) |hmem| {
                    batch_head = @ptrCast(@alignCast(hmem));
                    for (0..count) |hi| batch_head.?[hi] = hi;
                    for (0..count) |hi| {
                        if (ns[hi] >= 0) batch_head.?[@intCast(ns[hi])] = batch_head.?[hi];
                    }
                    if (c.malloc(count * @sizeOf(u8))) |bmem| {
                        const bucket: [*]u8 = @ptrCast(bmem);
                        defer c.free(bmem);
                        for (0..count) |bi| bucket[bi] = 7;
                        for (0..count) |bi| {
                            if (batch_head.?[bi] != bi) continue;
                            var best: u8 = 7;
                            var cj: i64 = @intCast(bi);
                            while (cj >= 0) {
                                const cu: usize = @intCast(cj);
                                cj = ns[cu];
                                if (rcs[cu] != 999) continue;
                                if (dup_of != null and dup_of.?[cu] >= 0) continue;
                                if (urls[cu]) |u| {
                                    const urg = batchEffectiveUrgency(u, urgencies, cu);
                                    if (urg < best) best = urg;
                                }
                            }
                            cj = @intCast(bi);
                            while (cj >= 0) {
                                const cu: usize = @intCast(cj);
                                cj = ns[cu];
                                bucket[cu] = best;
                            }
                        }
                        var counts: [8]usize = @splat(0);
                        for (0..count) |bi| counts[bucket[bi]] += 1;
                        var offsets: [8]usize = @splat(0);
                        var running: usize = 0;
                        for (0..8) |bi| {
                            offsets[bi] = running;
                            running += counts[bi];
                        }
                        if (c.malloc(count * @sizeOf(usize))) |smem| {
                            const sorted: [*]usize = @ptrCast(@alignCast(smem));
                            for (0..count) |bi| {
                                sorted[offsets[bucket[bi]]] = bi;
                                offsets[bucket[bi]] += 1;
                            }
                            _ = c.memcpy(batch_order.?, sorted, count * @sizeOf(usize));
                            c.free(smem);
                        }
                    }
                }
            }
        }
    }
    var order_idx: usize = 0;
    var batch_aged_resorted = false;
    while (order_idx < count) : (order_idx += 1) {
        if (!batch_aged_resorted and batch_order != null and order_idx < count and batch_budget_ms > 0 and nowMonoMsNet() - batch_start_ms > @divTrunc(batch_budget_ms, 2)) {
            batch_aged_resorted = true;
            const remaining = count - order_idx;
            if (remaining > 1) {
                if (c.malloc(count)) |bmem| {
                    const bucket: [*]u8 = @ptrCast(bmem);
                    defer c.free(bmem);
                    for (0..count) |bi| bucket[bi] = 7;
                    if (next_same != null and batch_head != null) {
                        const ns = next_same.?;
                        for (0..count) |hi| {
                            if (batch_head.?[hi] != hi) continue;
                            var best: u8 = 7;
                            var cj: i64 = @intCast(hi);
                            while (cj >= 0) {
                                const cu: usize = @intCast(cj);
                                cj = ns[cu];
                                if (rcs[cu] != 999) continue;
                                if (dup_of != null and dup_of.?[cu] >= 0) continue;
                                if (urls[cu]) |u| {
                                    const urg = batchEffectiveUrgency(u, urgencies, cu);
                                    if (urg < best) best = urg;
                                }
                            }
                            cj = @intCast(hi);
                            while (cj >= 0) {
                                const cu: usize = @intCast(cj);
                                cj = ns[cu];
                                bucket[cu] = best;
                            }
                        }
                    } else {
                        for (0..count) |bi| {
                            if (rcs[bi] == 999 and urls[bi] != null and !(dup_of != null and dup_of.?[bi] >= 0)) {
                                bucket[bi] = batchEffectiveUrgency(urls[bi].?, urgencies, bi);
                            }
                        }
                    }
                    if (c.malloc(remaining * @sizeOf(usize))) |smem| {
                        const sorted: [*]usize = @ptrCast(@alignCast(smem));
                        defer c.free(smem);
                        var counts: [8]usize = @splat(0);
                        for (order_idx..count) |oi| counts[bucket[batch_order.?[oi]]] += 1;
                        var offsets: [8]usize = @splat(0);
                        var running: usize = 0;
                        for (0..8) |bi| {
                            offsets[bi] = running;
                            running += counts[bi];
                        }
                        for (order_idx..count) |oi| {
                            const idx = batch_order.?[oi];
                            sorted[offsets[bucket[idx]]] = idx;
                            offsets[bucket[idx]] += 1;
                        }
                        _ = c.memcpy(batch_order.? + order_idx, sorted, remaining * @sizeOf(usize));
                    }
                }
            }
        }
        const i: usize = if (batch_order) |bo| bo[order_idx] else order_idx;
        if (rcs[i] != 999) continue;
        if (dup_of != null and dup_of.?[i] >= 0) continue;
        if (batchExpired()) {
            batchNoteDeferred(urls, urgencies, i);
            rcs[i] = abi.ERR_NETWORK;
            continue;
        }
        const url_i = urls[i] orelse {
            rcs[i] = abi.ERR_INVALID;
            continue;
        };
        const arena = if_arena_new(8192) orelse {
            rcs[i] = abi.ERR_OOM;
            continue;
        };
        defer if_arena_destroy(arena);
        var host_i: [*:0]const u8 = "";
        var port_i: c_int = 443;
        var path_i: [*:0]const u8 = "/";
        var query_i: ?[*:0]const u8 = null;
        if (!batchParse(url_i, arena, &host_i, &port_i, &path_i, &query_i)) {
            var err: [256]u8 = undefined;
            err[0] = 0;
            rcs[i] = batchFallbackGet(url_i, i, outs, urgencies, incrementals);
            continue;
        }
        var group: [48]usize = @splat(0);
        var group_len: usize = 0;
        if (next_same) |ns| {
            var j: i64 = @intCast(if (batch_head) |bh| bh[i] else i);
            while (j >= 0 and group_len < group.len) {
                const ju: usize = @intCast(j);
                j = ns[ju];
                if (rcs[ju] != 999) continue;
                if (dup_of != null and dup_of.?[ju] >= 0) continue;
                if (urls[ju] == null) continue;
                group[group_len] = ju;
                group_len += 1;
            }
        }
        var j: usize = i;
        while (next_same == null and j < count and group_len < group.len) : (j += 1) {
            if (rcs[j] != 999) continue;
            if (dup_of != null and dup_of.?[j] >= 0) continue;
            if (urls[j] == null) continue;
            if (parsed_list) |pl| {
                if (!pl[j].ok) continue;
                if (pl[j].port != port_i or c.strcasecmp(@ptrCast(&pl[j].host), host_i) != 0) continue;
            } else {
                var host_j: [*:0]const u8 = "";
                var port_j: c_int = 443;
                var path_j: [*:0]const u8 = "/";
                var query_j: ?[*:0]const u8 = null;
                if (!batchParse(urls[j].?, arena, &host_j, &port_j, &path_j, &query_j)) continue;
                if (port_j != port_i or c.strcasecmp(host_j, host_i) != 0) continue;
            }
            group[group_len] = j;
            group_len += 1;
        }
        if (group_len < 2) {
            var err: [256]u8 = undefined;
            err[0] = 0;
            rcs[i] = batchFallbackGet(url_i, i, outs, urgencies, incrementals);
            continue;
        }
        var proxy: ?Proxy = null;
        var perr: [256]u8 = undefined;
        perr[0] = 0;
        if (resolveProxy(true, host_i, port_i, &proxy, &perr, perr.len) != abi.OK) {
            var err: [256]u8 = undefined;
            err[0] = 0;
            rcs[i] = batchFallbackGet(url_i, i, outs, urgencies, incrementals);
            continue;
        }
        defer if (proxy) |*pp| freeProxy(pp);
        var shared = h2SharedAcquire(host_i, port_i, h2ProxyHash(if (proxy) |*pv| pv else null));
        var batch_slot: ?HostSlotToken = null;
        defer if (batch_slot) |tok| hostSlotRelease(tok);
        if (shared == null) {
            batch_slot = hostSlotAcquire(host_i, port_i, true) orelse {
                rcs[i] = abi.ERR_NETWORK;
                continue;
            };
            var tls_conn: ?*TlsConn = null;
            var terr: [256]u8 = undefined;
            terr[0] = 0;
            const proxy_ptr: ?*const Proxy = if (proxy) |*proxy_value| proxy_value else null;
            if (connectTls(host_i, port_i, proxy_ptr, &tls_conn, &terr, terr.len) != abi.OK) {
                if (findSub(@ptrCast(&terr), c.strlen(@ptrCast(&terr)), 0, "certificate") != null) {
                    for (0..group_len) |gi| rcs[group[gi]] = ERR_CERT;
                    continue;
                }
                if (batch_slot) |tok| hostSlotRelease(tok);
                batch_slot = null;
                var err: [256]u8 = undefined;
                err[0] = 0;
                rcs[i] = batchFallbackGet(url_i, i, outs, urgencies, incrementals);
                continue;
            }
            const alpn = if_tls_alpn(tls_conn);
            if (c.getenv("IF_TIMING") != null) _ = c.fprintf(@extern(*?*anyopaque, .{ .name = "stderr" }).*, "batch group %zu host %s alpn %s\n", group_len, host_i, alpn orelse "(null)");
            if (alpn == null or c.strcmp(alpn.?, "h2") != 0) {
                closeTransport(invalid_sock, tls_conn);
                if (batch_slot) |tok| hostSlotRelease(tok);
                batch_slot = null;
                var err: [256]u8 = undefined;
                err[0] = 0;
                rcs[i] = batchFallbackGet(url_i, i, outs, urgencies, incrementals);
                continue;
            }
            const new_client = http2.clientCreate(64 * 1024 * 1024) orelse {
                closeTransport(invalid_sock, tls_conn);
                rcs[i] = abi.ERR_OOM;
                continue;
            };
            shared = h2SharedCreate(new_client, tls_conn) orelse {
                http2.clientDestroy(new_client);
                closeTransport(invalid_sock, tls_conn);
                if (batch_slot) |tok| hostSlotRelease(tok);
                batch_slot = null;
                var err: [256]u8 = undefined;
                err[0] = 0;
                rcs[i] = batchFallbackGet(url_i, i, outs, urgencies, incrementals);
                continue;
            };
            h2SharedPoolPut(host_i, port_i, h2ProxyHash(if (proxy) |*pv| pv else null), shared.?);
        }
        const client = shared.?.client;
        defer h2SharedRelease(shared);
        var authority_buf: [512]u8 = undefined;
        var authority: [*:0]const u8 = host_i;
        if (port_i != 443 and c.strlen(host_i) + 7 < authority_buf.len) {
            _ = c.snprintf(&authority_buf, authority_buf.len, "%s:%d", host_i, port_i);
            authority = @ptrCast(&authority_buf);
        }
        {
            var si: usize = 1;
            while (si < group_len) : (si += 1) {
                const key = group[si];
                const key_u_raw = if (urgencies != null and urgencies.?[key] <= 7) urgencies.?[key] else batchUrgency(urls[key].?);
                const aged = batch_budget_ms > 0 and nowMonoMsNet() - batch_start_ms > @divTrunc(batch_budget_ms, 2);
                const key_u: u8 = if (aged and key_u_raw >= 6) 3 else key_u_raw;
                var sj = si;
                while (sj > 0 and blk: {
                    const prev_raw = if (urgencies != null and urgencies.?[group[sj - 1]] <= 7) urgencies.?[group[sj - 1]] else batchUrgency(urls[group[sj - 1]].?);
                    break :blk (if (aged and prev_raw >= 6) @as(u8, 3) else prev_raw) > key_u;
                }) : (sj -= 1) {
                    group[sj] = group[sj - 1];
                }
                group[sj] = key;
            }
        }
        var wave_start: usize = 0;
        while (wave_start < group_len) {
            {
                var si = wave_start + 1;
                while (si < group_len) : (si += 1) {
                    const key = group[si];
                    const key_u = batchEffectiveUrgency(urls[key].?, urgencies, key);
                    var sj = si;
                    while (sj > wave_start and batchEffectiveUrgency(urls[group[sj - 1]].?, urgencies, group[sj - 1]) > key_u) : (sj -= 1) {
                        group[sj] = group[sj - 1];
                    }
                    group[sj] = key;
                }
            }
            var peer_cap: usize = 0;
            while (!batchExpired()) {
                http2.clientLock(client);
                const peer_max = client.peer_max_concurrent;
                const active_now = http2.clientActiveStreams(client);
                http2.clientUnlock(client);
                const peer_cap_full: usize = @min(@as(usize, peer_max), 16);
                if (peer_cap_full > active_now) {
                    peer_cap = peer_cap_full - active_now;
                    break;
                }
                var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 2000000 };
                _ = nanosleep(&ts, null);
            }
            if (peer_cap == 0) {
                for (wave_start..group_len) |gi| {
                    const idx = group[gi];
                    if (rcs[idx] == 999) {
                        batchNoteDeferred(urls, urgencies, idx);
                        rcs[idx] = abi.ERR_NETWORK;
                    }
                }
                break;
            }
            const wave_len = @min(group_len - wave_start, peer_cap);
            var items: [16]BatchItem = @splat(.{});
            var wave_headers: [16][24]http2.Net2Header = undefined;
            var wave_hc: [16]usize = @splat(0);
            for (0..wave_len) |wi| {
                const idx = group[wave_start + wi];
                items[wi].idx = idx;
                if_buf_init(&items[wi].path_buf);
                if_buf_init(&items[wi].cookie_buf);
                var host_j: [*:0]const u8 = "";
                var port_j: c_int = 443;
                var path_j: [*:0]const u8 = "/";
                var query_j: ?[*:0]const u8 = null;
                _ = batchParse(urls[idx].?, arena, &host_j, &port_j, &path_j, &query_j);
                _ = if_buf_append_str(&items[wi].path_buf, path_j);
                if (query_j) |q| {
                    if (q[0] != 0) {
                        _ = if_buf_append_char(&items[wi].path_buf, '?');
                        _ = if_buf_append_str(&items[wi].path_buf, q);
                    }
                }
                appendCookieHeader(&items[wi].cookie_buf, host_i, path_j, true, "GET");
                var cookie_value: ?[*:0]const u8 = null;
                if (items[wi].cookie_buf.len > 10) {
                    const text: [*]u8 = items[wi].cookie_buf.data.?;
                    text[items[wi].cookie_buf.len - 2] = 0;
                    cookie_value = @ptrCast(text + 8);
                }
                const headers: *[24]http2.Net2Header = &wave_headers[wi];
                var hc: usize = 0;
                headers[hc] = .{ .name = ":method", .value = "GET", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = ":scheme", .value = "https", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = ":authority", .value = authority, .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = ":path", .value = if_buf_cstr(&items[wi].path_buf) orelse "/", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "user-agent", .value = if_mobile_user_agent(), .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "sec-ch-ua", .value = "\"Not)A;Brand\";v=\"8\", \"Chromium\";v=\"138\", \"Google Chrome\";v=\"138\"", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "sec-ch-ua-mobile", .value = if (uaIsMobile()) "?1" else "?0", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "sec-ch-ua-platform", .value = if (uaIsMobile()) "\"Android\"" else "\"Linux\"", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "sec-fetch-dest", .value = "empty", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "sec-fetch-mode", .value = "cors", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "sec-fetch-site", .value = secFetchSite(null, host_i, port_i, true, false), .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "accept", .value = "*/*", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "accept-language", .value = "ja,en-US;q=0.9,en;q=0.8", .never_index = false };
                hc += 1;
                headers[hc] = .{ .name = "accept-encoding", .value = "gzip, deflate, br, zstd", .never_index = false };
                hc += 1;
                if (cookie_value) |value| {
                    headers[hc] = .{ .name = "cookie", .value = value, .never_index = true };
                    hc += 1;
                }
                headers[hc] = .{ .name = "priority", .value = priorityValueFor(batchEffectiveUrgency(urls[idx].?, urgencies, idx), batchEffectiveIncremental(urls[idx].?, incrementals, idx)), .never_index = false };
                hc += 1;
                wave_hc[wi] = hc;
            }
            {
                http2.clientLock(client);
                var any_request = false;
                for (0..wave_len) |wi| {
                    items[wi].stream_id = http2.clientRequest(client, &wave_headers[wi], wave_hc[wi], null, 0);
                    if (items[wi].stream_id != 0) {
                        any_request = true;
                    } else {
                        items[wi].done = true;
                    }
                }
                http2.clientUnlock(client);
                if (any_request) _ = h2SharedFlush(shared.?);
            }
            var wave_ticks: usize = 0;
            while (!batchExpired()) {
                wave_ticks += 1;
                if (wave_ticks % 100 == 0) _ = h2SharedFlush(shared.?);
                var all_done = true;
                http2.clientLock(client);
                for (0..wave_len) |wi| {
                    if (items[wi].done) continue;
                    const st = http2.clientStream(client, items[wi].stream_id) orelse {
                        items[wi].done = true;
                        continue;
                    };
                    if (st.ended or st.reset_error >= 0) {
                        items[wi].done = true;
                    } else {
                        all_done = false;
                    }
                }
                http2.clientUnlock(client);
                if (all_done) break;
                var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 1000000 };
                _ = nanosleep(&ts, null);
            }
            for (0..wave_len) |wi| {
                const idx = items[wi].idx;
                const url = urls[idx].?;
                var filled = false;
                if (items[wi].stream_id != 0) {
                    http2.clientLock(client);
                    const st = http2.clientStream(client, items[wi].stream_id);
                    const usable = st != null and st.?.ended and st.?.status != 0 and st.?.reset_error < 0;
                    const detached = if (usable) http2.clientDetachStream(client, items[wi].stream_id) else null;
                    if (!usable) {
                        http2.clientCancelStream(client, items[wi].stream_id);
                        http2.clientReleaseStream(client, items[wi].stream_id);
                    }
                    http2.clientUnlock(client);
                    if (!usable) _ = h2SharedFlush(shared.?);
                    if (detached) |det| {
                        var err: [256]u8 = undefined;
                        err[0] = 0;
                        const rc = fillResponseFromParts(outs[idx], det.status, det.headers, det.header_len, det.body, det.body_len, &err, err.len);
                        freeOwnedHeadersNet(det.headers, det.header_len);
                        c.free(det.body);
                        if (rc == abi.OK) {
                            const is_redirect = outs[idx].status == 301 or outs[idx].status == 302 or outs[idx].status == 303 or outs[idx].status == 307 or outs[idx].status == 308;
                            if (is_redirect and if_http_header(outs[idx], "location") != null) {
                                responseReset(outs[idx]);
                            } else {
                                var host_j: [*:0]const u8 = "";
                                var port_j: c_int = 443;
                                var path_j: [*:0]const u8 = "/";
                                var query_j: ?[*:0]const u8 = null;
                                _ = batchParse(url, arena, &host_j, &port_j, &path_j, &query_j);
                                storeResponseCookies(host_i, true, path_j, outs[idx]);
                                observeSecurityHeaders(true, host_i, port_i, outs[idx]);
                                c.free(outs[idx].final_url);
                                outs[idx].final_url = abi.dupeZ(url);
                                cacheStore(url, outs[idx]);
                                rcs[idx] = abi.OK;
                                filled = true;
                            }
                        }
                    }
                }
                if (!filled) {
                    if (batchExpired()) {
                        batchNoteDeferred(urls, urgencies, idx);
                        rcs[idx] = abi.ERR_NETWORK;
                    } else {
                        rcs[idx] = batchFallbackGet(url, idx, outs, urgencies, incrementals);
                    }
                }
                if_buf_free(&items[wi].path_buf);
                if_buf_free(&items[wi].cookie_buf);
            }
            wave_start += wave_len;
        }
    }
    if (dup_of) |dups| {
        for (0..count) |di| {
            if (rcs[di] != 999 or dups[di] < 0) continue;
            const orig: usize = @intCast(dups[di]);
            const url_di = urls[di] orelse {
                rcs[di] = abi.ERR_INVALID;
                continue;
            };
            if (rcs[orig] == abi.OK) {
                var err: [128]u8 = undefined;
                err[0] = 0;
                const src = outs[orig];
                const rc = copyResponseDirect(outs[di], src);
                if (rc == abi.OK) {
                    c.free(outs[di].final_url);
                    outs[di].final_url = abi.dupeZ(url_di);
                    rcs[di] = if (outs[di].final_url != null) abi.OK else abi.ERR_OOM;
                    continue;
                }
            }
            if (batchExpired()) {
                batchNoteDeferred(urls, urgencies, di);
                rcs[di] = abi.ERR_NETWORK;
            } else {
                var err: [128]u8 = undefined;
                err[0] = 0;
                rcs[di] = batchFallbackGet(url_di, di, outs, urgencies, incrementals);
            }
        }
    }
}
const CacheEntry = struct {
    url: ?[*:0]u8 = null,
    status: c_int = 0,
    headers: ?[*]http2.Net2OwnedHeader = null,
    header_len: usize = 0,
    body: ?[*]u8 = null,
    body_len: usize = 0,
    stored_at: i64 = 0,
    fresh_until: i64 = 0,
    stale_while_revalidate_until: i64 = 0,
    stale_if_error_until: i64 = 0,
    must_revalidate: bool = false,
    no_cache: bool = false,
    accounted: usize = 0,
    revalidating: bool = false,
    last_used: u64 = 0,
    refs: i32 = 1,
};
var cache_entries: [128]?*CacheEntry = @splat(null);
var cache_clock: u64 = 0;
var cache_total_bytes: usize = 0;
var cache_max_bytes: usize = 8 * 1024 * 1024;
var cache_lock: i32 = 0;
fn cacheLock() void {
    while (@atomicRmw(i32, &cache_lock, .Xchg, 1, .acquire) != 0) { spinYield(); }
}
var cache_deferred: [512]?*CacheEntry = @splat(null);
var cache_deferred_count: usize = 0;
var cache_deferred_flush: i32 = 0;
fn cacheUnlock() void {
    @atomicStore(i32, &cache_lock, 0, .release);
    if (@atomicRmw(i32, &cache_deferred_flush, .Xchg, 1, .acquire) != 0) return;
    while (true) {
        cacheLock();
        if (cache_deferred_count == 0) {
            @atomicStore(i32, &cache_deferred_flush, 0, .release);
            @atomicStore(i32, &cache_lock, 0, .release);
            return;
        }
        var batch: [512]?*CacheEntry = @splat(null);
        const n = cache_deferred_count;
        for (0..n) |di| batch[di] = cache_deferred[di];
        cache_deferred_count = 0;
        @atomicStore(i32, &cache_lock, 0, .release);
        for (0..n) |di| {
            if (batch[di]) |entry| cacheRelease(entry);
        }
    }
}
fn cacheEntryBytes(entry: *const CacheEntry) usize {
    if (entry.accounted > 0) return entry.accounted;
    return entry.body_len + 1024;
}
fn cacheRetain(entry: *CacheEntry) *CacheEntry {
    _ = @atomicRmw(i32, &entry.refs, .Add, 1, .acq_rel);
    return entry;
}
fn cacheRelease(entry: *CacheEntry) void {
    if (@atomicRmw(i32, &entry.refs, .Sub, 1, .acq_rel) != 1) return;
    c.free(entry.url);
    if (entry.headers) |headers| {
        for (0..entry.header_len) |i| {
            c.free(headers[i].name);
            c.free(headers[i].value);
        }
        c.free(headers);
    }
    c.free(entry.body);
    c.free(entry);
}
fn cacheRemoveAtLocked(index: usize) void {
    const entry = cache_entries[index] orelse return;
    cache_total_bytes -= @min(cache_total_bytes, cacheEntryBytes(entry));
    cache_entries[index] = null;
    if (cache_deferred_count < cache_deferred.len) {
        cache_deferred[cache_deferred_count] = entry;
        cache_deferred_count += 1;
    } else {
        cacheRelease(entry);
    }
}
fn cacheLookupRetain(key: [*:0]const u8) ?*CacheEntry {
    cacheLock();
    defer cacheUnlock();
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        const entry_url = entry.url orelse continue;
        if (c.strcmp(entry_url, key) == 0) {
            cache_clock += 1;
            entry.last_used = cache_clock;
            return cacheRetain(entry);
        }
    }
    return null;
}
export fn if_http_cache_clear() callconv(.c) void {
    cacheLock();
    defer cacheUnlock();
    for (0..128) |i| cacheRemoveAtLocked(i);
    cache_total_bytes = 0;
}
export fn if_http_cache_count() callconv(.c) usize {
    cacheLock();
    defer cacheUnlock();
    var count: usize = 0;
    for (0..128) |i| {
        if (cache_entries[i] != null) count += 1;
    }
    return count;
}
export fn if_http_cache_set_max_bytes(max_bytes: usize) callconv(.c) void {
    cacheLock();
    defer cacheUnlock();
    cache_max_bytes = @min(max_bytes, 64 * 1024 * 1024);
    while (cache_total_bytes > cache_max_bytes) {
        var oldest: ?usize = null;
        for (0..128) |i| {
            const entry = cache_entries[i] orelse continue;
            if (oldest == null or entry.last_used < cache_entries[oldest.?].?.last_used) oldest = i;
        }
        const index = oldest orelse break;
        cacheRemoveAtLocked(index);
    }
}
fn parseHttpDate(value: [*:0]const u8) i64 {
    const months = [12][]const u8{ "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
    const text = abi.sliceZ(value);
    var numbers: [6]i64 = @splat(0);
    var number_count: usize = 0;
    var month: i64 = 0;
    var i: usize = 0;
    while (i < text.len) {
        if (text[i] >= '0' and text[i] <= '9') {
            var v: i64 = 0;
            var digits: usize = 0;
            while (i < text.len and text[i] >= '0' and text[i] <= '9') {
                if (v < 100000000) v = v * 10 + (text[i] - '0');
                digits += 1;
                i += 1;
            }
            if (digits > 9) return 0;
            if (number_count < 6) {
                numbers[number_count] = v;
                number_count += 1;
            }
            continue;
        }
        if (i + 3 <= text.len) {
            for (0..12) |m| {
                if (ciEqSlice(text[i .. i + 3], months[m])) month = @intCast(m + 1);
            }
        }
        i += 1;
    }
    if (number_count < 5 or month == 0) return 0;
    var day = numbers[0];
    var year = numbers[1];
    var hour = numbers[2];
    var minute = numbers[3];
    var second = numbers[4];
    if (numbers[4] >= 1970 and numbers[1] <= 23 and numbers[0] <= 31) {
        // asctime: Sun Nov  6 08:49:37 1994
        day = numbers[0];
        hour = numbers[1];
        minute = numbers[2];
        second = numbers[3];
        year = numbers[4];
    } else if (year < 100) {
        year = numbers[0];
        day = numbers[1];
    }
    if (year < 100) year += if (year < 70) 2000 else 1900;
    if (day < 1 or day > 31 or year < 1970 or year > 9999) return 0;
    if (hour > 23 or minute > 59 or second > 60) return 0;
    const dim = [12]i64{ 31, if (@mod(year, 4) == 0 and (@mod(year, 100) != 0 or @mod(year, 400) == 0)) 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    if (day > dim[@intCast(month - 1)]) return 0;
    var y = year;
    var m = month;
    if (m <= 2) {
        y -= 1;
        m += 12;
    }
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const doy = @divTrunc(153 * (m - 3) + 2, 5) + day - 1;
    const doe = yoe * 365 + @divTrunc(yoe, 4) - @divTrunc(yoe, 100) + doy;
    const days = era * 146097 + doe - 719468;
    return days * 86400 + hour * 3600 + minute * 60 + second;
}
fn cacheControlValue(value: [*:0]const u8, directive: []const u8) ?i64 {
    const text = abi.sliceZ(value);
    var start: usize = 0;
    while (start <= text.len) {
        var end = start;
        while (end < text.len and text[end] != ',') end += 1;
        const part = trimSlice(text[start..end]);
        var eq: usize = 0;
        while (eq < part.len and part[eq] != '=') eq += 1;
        const name = trimSlice(part[0..eq]);
        if (ciEqSlice(name, directive)) {
            if (eq >= part.len) return -1;
            var raw = trimSlice(part[eq + 1 ..]);
            if (raw.len >= 2 and raw[0] == '"' and raw[raw.len - 1] == '"') raw = raw[1 .. raw.len - 1];
            var v: i64 = 0;
            var any = false;
            for (raw) |ch| {
                if (ch < '0' or ch > '9') break;
                if (v < 315576000) v = @min(v * 10 + (ch - '0'), 315576000);
                any = true;
            }
            return if (any) v else -1;
        }
        if (end >= text.len) break;
        start = end + 1;
    }
    return null;
}
fn cacheFreshness(resp: *const abi.HttpResponse, now: i64, fresh_until: *i64, must_revalidate: *bool, no_cache_out: *bool, stale_while_revalidate_until: *i64, stale_if_error_until: *i64) bool {
    must_revalidate.* = false;
    no_cache_out.* = false;
    stale_while_revalidate_until.* = 0;
    stale_if_error_until.* = 0;
    var stale_while_revalidate: i64 = 0;
    var stale_if_error: i64 = 0;
    var no_cache = false;
    if (resp.status != 200 and resp.status != 304) return false;
    var lifetime: i64 = -1;
    if (resp.headers) |hs| {
        for (0..resp.header_len) |hi| {
            const hname = hs[hi].name orelse continue;
            const hvalue = hs[hi].value orelse continue;
            if (ciEqZ(hname, "set-cookie")) return false;
            if (ciEqZ(hname, "vary")) {
                const vary_text = abi.sliceZ(hvalue);
                var vary_start: usize = 0;
                while (vary_start <= vary_text.len) {
                    var vary_end = vary_start;
                    while (vary_end < vary_text.len and vary_text[vary_end] != ',') vary_end += 1;
                    const vary_token = trimSlice(vary_text[vary_start..vary_end]);
                    if (vary_token.len > 0 and !ciEqSlice(vary_token, "accept-encoding") and !ciEqSlice(vary_token, "available-dictionary") and !ciEqSlice(vary_token, "dictionary-id")) return false;
                    if (vary_end >= vary_text.len) break;
                    vary_start = vary_end + 1;
                }
            } else if (ciEqZ(hname, "cache-control")) {
                if (cacheControlValue(hvalue, "no-store") != null) return false;
                if (cacheControlValue(hvalue, "private") != null) return false;
                if (cacheControlValue(hvalue, "no-cache") != null) {
                    no_cache_out.* = true;
                    no_cache = true;
                }
                if (cacheControlValue(hvalue, "must-revalidate") != null) must_revalidate.* = true;
                if (cacheControlValue(hvalue, "stale-while-revalidate")) |value| {
                    if (value >= 0) stale_while_revalidate = @max(stale_while_revalidate, @min(value, 604800));
                }
                if (cacheControlValue(hvalue, "stale-if-error")) |value| {
                    if (value >= 0) stale_if_error = @max(stale_if_error, @min(value, 604800));
                }
                if (cacheControlValue(hvalue, "max-age")) |max_age| {
                    if (max_age >= 0) lifetime = if (lifetime < 0) max_age else @min(lifetime, max_age);
                }
            }
        }
    }
    const date_value = if (if_http_header(resp, "date")) |d| parseHttpDate(d) else 0;
    const base_time = if (date_value > 0) date_value else now;
    if (lifetime < 0) {
        if (if_http_header(resp, "expires")) |expires| {
            const expires_at = parseHttpDate(expires);
            if (expires_at > 0) lifetime = expires_at - base_time;
        }
    }
    if (lifetime < 0) {
        if (if_http_header(resp, "last-modified")) |lm| {
            const modified = parseHttpDate(lm);
            if (modified > 0 and base_time > modified) {
                lifetime = @min(@divTrunc(base_time - modified, 10), 86400);
            }
        }
    }
    if (lifetime < 0) {
        if (if_http_header(resp, "etag") == null and if_http_header(resp, "last-modified") == null) return false;
        lifetime = 0;
    }
    var age: i64 = 0;
    if (if_http_header(resp, "age")) |age_value| {
        const text = trimSlice(abi.sliceZ(age_value));
        for (text) |ch| {
            if (ch < '0' or ch > '9') break;
            if (age < 315576000) age = @min(age * 10 + (ch - '0'), 315576000);
        }
    }
    if (date_value > 0 and now > date_value) age = @max(age, now - date_value);
    if (lifetime > 315576000) lifetime = 315576000;
    const expires_at = now + lifetime - age;
    fresh_until.* = @max(now, expires_at);
    if (!no_cache and stale_while_revalidate > 0) stale_while_revalidate_until.* = expires_at + stale_while_revalidate;
    if (stale_if_error > 0) stale_if_error_until.* = expires_at + stale_if_error;
    return true;
}

fn cacheKeyAlloc(url: [*:0]const u8) ?[*:0]u8 {
    const base = cacheKeyAllocUrl(url) orelse return null;
    defer c.free(base);
    var prefix: [64]u8 = undefined;
    const pn = c.snprintf(&prefix, prefix.len, "ifp:c=%u;t=%d;p=%d\x1f", @as(c_uint, partition_container_id), @as(c_int, if (torEnvEnabled()) 1 else 0), @as(c_int, if (partition_private) 1 else 0));
    if (pn <= 0) return null;
    const plen: usize = @intCast(pn);
    const blen = c.strlen(base);
    const raw = abi.allocBytes(plen + blen + 1) orelse return null;
    _ = c.memcpy(raw, &prefix, plen);
    _ = c.memcpy(raw + plen, base, blen + 1);
    return @ptrCast(raw);
}
export fn if_net_clear_partition_cache(container_id: u32) callconv(.c) usize {
    var prefix: [40]u8 = undefined;
    const pn = c.snprintf(&prefix, prefix.len, "ifp:c=%u;", @as(c_uint, container_id));
    if (pn <= 0) return 0;
    const plen: usize = @intCast(pn);
    cacheLock();
    defer cacheUnlock();
    var removed: usize = 0;
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        const entry_url = entry.url orelse continue;
        if (c.strlen(entry_url) >= plen and c.memcmp(entry_url, &prefix, plen) == 0) {
            cacheRemoveAtLocked(i);
            removed += 1;
        }
    }
    return removed;
}
fn cacheKeyAllocUrl(url: [*:0]const u8) ?[*:0]u8 {
    const text = abi.sliceZ(url);
    if (text.len == 0 or text.len > 65536) return abi.dupeZ(url);
    var end = text.len;
    for (0..text.len) |i| {
        if (text[i] == '#') {
            end = i;
            break;
        }
    }
    const body = text[0..end];
    const scheme_end = findSub(body.ptr, body.len, 0, "://") orelse return abi.dupeZN(body.ptr, body.len);
    const scheme = body[0..scheme_end];
    var rest = body[scheme_end + 3 ..];
    var auth_end: usize = 0;
    while (auth_end < rest.len and rest[auth_end] != '/' and rest[auth_end] != '?') auth_end += 1;
    var authority = rest[0..auth_end];
    const tail = rest[auth_end..];
    if (findSub(authority.ptr, authority.len, 0, "@")) |at| {
        var last_at = at;
        var scan = at + 1;
        while (scan < authority.len) {
            if (authority[scan] == '@') last_at = scan;
            scan += 1;
        }
        authority = authority[last_at + 1 ..];
    }
    var host = authority;
    var port_text: []const u8 = "";
    if (authority.len > 0 and authority[0] == '[') {
        var close_at: ?usize = null;
        for (0..authority.len) |i| {
            if (authority[i] == ']') close_at = i;
        }
        if (close_at) |ca| {
            host = authority[0 .. ca + 1];
            if (ca + 1 < authority.len and authority[ca + 1] == ':') port_text = authority[ca + 2 ..];
        }
    } else {
        var colon: ?usize = null;
        for (0..authority.len) |i| {
            if (authority[i] == ':') colon = i;
        }
        if (colon) |ca| {
            host = authority[0..ca];
            port_text = authority[ca + 1 ..];
        }
    }
    if (host.len > 1 and host[host.len - 1] == '.' and host[host.len - 2] != ']') host = host[0 .. host.len - 1];
    var port_value: i64 = -1;
    if (port_text.len > 0) {
        var v: i64 = 0;
        var ok = true;
        for (port_text) |ch| {
            if (ch < '0' or ch > '9') ok = false;
            if (ok) v = v * 10 + (ch - '0');
            if (v > 65535) ok = false;
        }
        if (ok) port_value = v;
    }
    const default_port: i64 = if (ciEqSlice(scheme, "http") or ciEqSlice(scheme, "ws")) 80 else if (ciEqSlice(scheme, "https") or ciEqSlice(scheme, "wss")) 443 else if (ciEqSlice(scheme, "ftp")) 21 else -1;
    const keep_port = port_text.len > 0 and !(port_value >= 0 and port_value == default_port);
    var path = tail;
    var query: []const u8 = "";
    var has_query = false;
    for (0..tail.len) |i| {
        if (tail[i] == '?') {
            path = tail[0..i];
            query = tail[i + 1 ..];
            has_query = true;
            break;
        }
    }
    if (path.len == 0) path = "/";
    const cap = scheme.len + host.len + port_text.len + path.len + query.len + 32;
    const raw = abi.allocBytes(cap) orelse return null;
    var out_len: usize = 0;
    for (scheme) |ch| {
        raw[out_len] = lower(ch);
        out_len += 1;
    }
    for ("://") |ch| {
        raw[out_len] = ch;
        out_len += 1;
    }
    for (host) |ch| {
        raw[out_len] = lower(ch);
        out_len += 1;
    }
    if (keep_port and port_value < 0) {
        raw[out_len] = ':';
        out_len += 1;
        _ = c.memcpy(raw + out_len, port_text.ptr, port_text.len);
        out_len += port_text.len;
    } else if (keep_port) {
        raw[out_len] = ':';
        out_len += 1;
        var digits: [8]u8 = undefined;
        var dn: usize = 0;
        var v = port_value;
        if (v == 0) {
            digits[0] = '0';
            dn = 1;
        }
        while (v > 0) {
            digits[dn] = @intCast('0' + @mod(v, 10));
            dn += 1;
            v = @divTrunc(v, 10);
        }
        while (dn > 0) {
            dn -= 1;
            raw[out_len] = digits[dn];
            out_len += 1;
        }
    }
    const hex = "0123456789ABCDEF";
    var seg_cap: usize = 1;
    for (path) |ch| {
        if (ch == '/') seg_cap += 1;
    }
    var segments_buf: [512][]const u8 = undefined;
    var segments_heap: ?[*][]const u8 = null;
    defer c.free(@ptrCast(segments_heap));
    var segments: [][]const u8 = segments_buf[0..];
    if (seg_cap > segments_buf.len) {
        const mem = c.malloc(seg_cap * @sizeOf([]const u8)) orelse {
            c.free(raw);
            return null;
        };
        segments_heap = @ptrCast(@alignCast(mem));
        segments = segments_heap.?[0..seg_cap];
    }
    var seg_count: usize = 0;
    var trailing_slash = path.len > 1 and path[path.len - 1] == '/';
    var ppos: usize = 0;
    while (ppos <= path.len) {
        var pend = ppos;
        while (pend < path.len and path[pend] != '/') pend += 1;
        const seg = path[ppos..pend];
        const seg_dot = ciEqSlice(seg, ".") or ciEqSlice(seg, "%2e");
        const seg_dotdot = ciEqSlice(seg, "..") or ciEqSlice(seg, ".%2e") or ciEqSlice(seg, "%2e.") or ciEqSlice(seg, "%2e%2e");
        if (seg_dotdot) {
            if (seg_count > 0) seg_count -= 1;
            trailing_slash = true;
        } else if (seg.len > 0 and !seg_dot) {
            segments[seg_count] = seg;
            seg_count += 1;
        } else if (seg_dot) {
            trailing_slash = true;
        }
        if (pend >= path.len) break;
        ppos = pend + 1;
    }
    if (seg_count == 0) {
        raw[out_len] = '/';
        out_len += 1;
    }
    for (0..seg_count) |si| {
        raw[out_len] = '/';
        out_len += 1;
        const seg = segments[si];
        var i: usize = 0;
        while (i < seg.len) {
            if (seg[i] == '%' and i + 2 < seg.len) {
                const hi_opt = hexDigit(seg[i + 1]);
                const lo_opt = hexDigit(seg[i + 2]);
                if (hi_opt != null and lo_opt != null) {
                    const hi = hi_opt.?;
                    const lo = lo_opt.?;
                    const decoded: u8 = hi * 16 + lo;
                    const unreserved = (decoded >= 'A' and decoded <= 'Z') or (decoded >= 'a' and decoded <= 'z') or (decoded >= '0' and decoded <= '9') or decoded == '-' or decoded == '.' or decoded == '_' or decoded == '~';
                    if (unreserved) {
                        raw[out_len] = decoded;
                        out_len += 1;
                    } else {
                        raw[out_len] = '%';
                        raw[out_len + 1] = hex[hi];
                        raw[out_len + 2] = hex[lo];
                        out_len += 3;
                    }
                    i += 3;
                    continue;
                }
            }
            raw[out_len] = seg[i];
            out_len += 1;
            i += 1;
        }
    }
    if (trailing_slash and seg_count > 0) {
        raw[out_len] = '/';
        out_len += 1;
    }
    if (has_query and query.len > 0) {
        raw[out_len] = '?';
        out_len += 1;
        var qi: usize = 0;
        while (qi < query.len) {
            if (query[qi] == '%' and qi + 2 < query.len) {
                const hi_opt = hexDigit(query[qi + 1]);
                const lo_opt = hexDigit(query[qi + 2]);
                if (hi_opt != null and lo_opt != null) {
                    const hi = hi_opt.?;
                    const lo = lo_opt.?;
                    const decoded: u8 = hi * 16 + lo;
                    const unreserved = (decoded >= 'A' and decoded <= 'Z') or (decoded >= 'a' and decoded <= 'z') or (decoded >= '0' and decoded <= '9') or decoded == '-' or decoded == '.' or decoded == '_' or decoded == '~';
                    if (unreserved) {
                        raw[out_len] = decoded;
                        out_len += 1;
                    } else {
                        raw[out_len] = '%';
                        raw[out_len + 1] = hex[hi];
                        raw[out_len + 2] = hex[lo];
                        out_len += 3;
                    }
                    qi += 3;
                    continue;
                }
            }
            raw[out_len] = query[qi];
            out_len += 1;
            qi += 1;
        }
    }
    raw[out_len] = 0;
    return @ptrCast(raw);
}
fn cacheKeyHash(key: [*:0]const u8) u64 {
    var h: u64 = 1469598103934665603;
    for (abi.sliceZ(key)) |ch| {
        h ^= ch;
        h *%= 1099511628211;
    }
    if (h == 0) h = 1;
    return h;
}
fn cacheBuildEntry(key: [*:0]const u8, resp: *const abi.HttpResponse, header_bytes: usize, now: i64, fresh_until: i64, must_revalidate: bool, no_cache: bool, swr_until: i64, sie_until: i64) ?*CacheEntry {
    const mem = c.malloc(@sizeOf(CacheEntry)) orelse return null;
    const entry: *CacheEntry = @ptrCast(@alignCast(mem));
    entry.* = .{ .refs = 1 };
    entry.url = abi.dupeZ(key) orelse {
        c.free(entry);
        return null;
    };
    entry.status = resp.status;
    entry.stored_at = now;
    entry.fresh_until = fresh_until;
    entry.stale_while_revalidate_until = swr_until;
    entry.stale_if_error_until = sie_until;
    entry.must_revalidate = must_revalidate;
    entry.no_cache = no_cache;
    if (resp.header_len > 0) {
        const raw = c.calloc(resp.header_len, @sizeOf(http2.Net2OwnedHeader)) orelse {
            cacheRelease(entry);
            return null;
        };
        entry.headers = @ptrCast(@alignCast(raw));
        const headers = resp.headers.?;
        var kept: usize = 0;
        for (0..resp.header_len) |i| {
            const name = headers[i].name orelse continue;
            if (ciEqZ(name, "content-encoding") or ciEqZ(name, "content-length") or ciEqZ(name, "transfer-encoding")) continue;
            entry.headers.?[kept].name = abi.dupeZ(name) orelse {
                entry.header_len = kept + 1;
                cacheRelease(entry);
                return null;
            };
            entry.headers.?[kept].value = if (headers[i].value) |value| abi.dupeZ(value) orelse {
                entry.header_len = kept + 1;
                cacheRelease(entry);
                return null;
            } else null;
            kept += 1;
            entry.header_len = kept;
        }
    }
    if (resp.body.len > 0) {
        entry.body = abi.allocBytes(resp.body.len) orelse {
            cacheRelease(entry);
            return null;
        };
        _ = c.memcpy(entry.body.?, resp.body.data.?, resp.body.len);
        entry.body_len = resp.body.len;
    }
    entry.accounted = resp.body.len + header_bytes + 1024;
    return entry;
}
fn cacheInsertBuilt(entry: *CacheEntry) void {
    cacheLock();
    defer cacheUnlock();
    if (cache_max_bytes == 0 or entry.accounted > cache_max_bytes) {
        cacheRelease(entry);
        return;
    }
    var slot: ?usize = null;
    for (0..128) |i| {
        const existing = cache_entries[i] orelse continue;
        if (existing.url != null and c.strcmp(existing.url.?, entry.url.?) == 0) {
            slot = i;
            break;
        }
    }
    if (slot == null) {
        for (0..128) |i| {
            if (cache_entries[i] == null) {
                slot = i;
                break;
            }
        }
    }
    if (slot == null) {
        var oldest: usize = 0;
        for (0..128) |i| {
            if (cache_entries[i].?.last_used < cache_entries[oldest].?.last_used) oldest = i;
        }
        slot = oldest;
    }
    const index = slot.?;
    if (cache_entries[index]) |old| {
        entry.revalidating = old.revalidating;
        cacheRemoveAtLocked(index);
    }
    while (cache_total_bytes + entry.accounted > cache_max_bytes) {
        var oldest: ?usize = null;
        for (0..128) |i| {
            const existing = cache_entries[i] orelse continue;
            if (existing.revalidating) continue;
            if (oldest == null or existing.last_used < cache_entries[oldest.?].?.last_used) oldest = i;
        }
        if (oldest == null) {
            for (0..128) |i| {
                const existing = cache_entries[i] orelse continue;
                if (oldest == null or existing.last_used < cache_entries[oldest.?].?.last_used) oldest = i;
            }
        }
        const evict = oldest orelse break;
        cacheRemoveAtLocked(evict);
        if (cache_entries[index] != null and evict != index) continue;
    }
    if (cache_entries[index] != null) {
        cacheRelease(entry);
        return;
    }
    cache_clock += 1;
    entry.last_used = cache_clock;
    cache_entries[index] = entry;
    cache_total_bytes += entry.accounted;
}
fn cacheStore(url: [*:0]const u8, resp: *const abi.HttpResponse) void {
    if (partition_private) return;
    if (resp.status != 200) return;
    if (!cacheStoreAllowed(resp)) return;
    cacheLock();
    const max_bytes = cache_max_bytes;
    cacheUnlock();
    if (max_bytes == 0) return;
    const key = cacheKeyAlloc(url) orelse return;
    defer c.free(key);
    if (resp.header_len > 256) return;
    var header_bytes: usize = 0;
    if (resp.headers) |hs| {
        for (0..resp.header_len) |i| {
            if (hs[i].name) |n| header_bytes += c.strlen(n) + 32;
            if (hs[i].value) |v| header_bytes += c.strlen(v);
            if (header_bytes > 65536) return;
        }
    }
    const now = nowUnixNet();
    var fresh_until: i64 = 0;
    var must_revalidate = false;
    var no_cache = false;
    var stale_while_revalidate_until: i64 = 0;
    var stale_if_error_until: i64 = 0;
    if (!cacheFreshness(resp, now, &fresh_until, &must_revalidate, &no_cache, &stale_while_revalidate_until, &stale_if_error_until)) return;
    if (resp.body.len + header_bytes + 1024 > max_bytes) return;
    const entry = cacheBuildEntry(key, resp, header_bytes, now, fresh_until, must_revalidate, no_cache, stale_while_revalidate_until, stale_if_error_until) orelse return;
    cacheInsertBuilt(entry);
}
fn cacheFillEntry(entry: *CacheEntry, url: [*:0]const u8, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int {
    const status = entry.status;
    const header_len = entry.header_len;
    var headers_copy: ?[*]http2.Net2OwnedHeader = null;
    if (header_len > 0) {
        const raw = c.calloc(header_len, @sizeOf(http2.Net2OwnedHeader)) orelse return abi.ERR_OOM;
        headers_copy = @ptrCast(@alignCast(raw));
        for (0..header_len) |i| {
            headers_copy.?[i].name = if (entry.headers.?[i].name) |name| abi.dupeZ(name) orelse {
                for (0..header_len) |j| {
                    c.free(headers_copy.?[j].name);
                    c.free(headers_copy.?[j].value);
                }
                c.free(headers_copy);
                return abi.ERR_OOM;
            } else null;
            headers_copy.?[i].value = if (entry.headers.?[i].value) |value| abi.dupeZ(value) orelse {
                for (0..header_len) |j| {
                    c.free(headers_copy.?[j].name);
                    c.free(headers_copy.?[j].value);
                }
                c.free(headers_copy);
                return abi.ERR_OOM;
            } else null;
        }
    }
    var body_copy: ?[*]u8 = null;
    const body_len = entry.body_len;
    if (body_len > 0) {
        body_copy = abi.allocBytes(body_len) orelse {
            if (headers_copy) |headers| {
                for (0..header_len) |i| {
                    c.free(headers[i].name);
                    c.free(headers[i].value);
                }
                c.free(headers);
            }
            return abi.ERR_OOM;
        };
        _ = c.memcpy(body_copy.?, entry.body.?, body_len);
    }
    defer {
        if (headers_copy) |headers| {
            for (0..header_len) |i| {
                c.free(headers[i].name);
                c.free(headers[i].value);
            }
            c.free(headers);
        }
        c.free(body_copy);
    }
    const rc = fillResponseFromParts(out, status, headers_copy, header_len, body_copy, body_len, err, errcap);
    if (rc == abi.OK) {
        c.free(out.final_url);
        out.final_url = abi.dupeZ(url);
        if (out.final_url == null) return abi.ERR_OOM;
    }
    return rc;
}
fn cacheFill(url: [*:0]const u8, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int {
    const key = cacheKeyAlloc(url) orelse return abi.ERR_OOM;
    defer c.free(key);
    const entry = cacheLookupRetain(key) orelse return abi.ERR_INVALID;
    defer cacheRelease(entry);
    return cacheFillEntry(entry, url, out, err, errcap);
}
fn cacheFreshFill(url: [*:0]const u8, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int {
    if (req_ctx_cache_mode != 0 or partition_private) return abi.ERR_INVALID;
    const key = cacheKeyAlloc(url) orelse return abi.ERR_OOM;
    defer c.free(key);
    cacheLock();
    var found: ?*CacheEntry = null;
    const now = nowUnixNet();
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        const entry_url = entry.url orelse continue;
        if (c.strcmp(entry_url, key) == 0) {
            if (!entry.no_cache and now < entry.fresh_until) {
                cache_clock += 1;
                entry.last_used = cache_clock;
                found = cacheRetain(entry);
            }
            break;
        }
    }
    cacheUnlock();
    const entry = found orelse return abi.ERR_INVALID;
    defer cacheRelease(entry);
    return cacheFillEntry(entry, url, out, err, errcap);
}

const HstsEntry = struct {
    host: ?[*:0]u8 = null,
    expires_at: i64 = 0,
    include_subdomains: bool = false,
};
var hsts_entries: [256]HstsEntry = @splat(.{});
fn hstsHostIsIp(host: []const u8) bool {
    var v4: [4]u8 = undefined;
    if (parseIpv4(host, &v4)) return true;
    return host.len > 0 and host[0] == '[';
}
fn hstsStore(host: [*:0]const u8, header_value: [*:0]const u8) void {
    netStateLock();
    defer netStateUnlock();
    const host_text = abi.sliceZ(host);
    if (host_text.len == 0 or host_text.len > 253 or hstsHostIsIp(host_text)) return;
    var max_age: ?i64 = null;
    var include_subdomains = false;
    const value = abi.sliceZ(header_value);
    var start: usize = 0;
    while (start <= value.len) {
        var end = start;
        while (end < value.len and value[end] != ';') end += 1;
        const directive = trimSlice(value[start..end]);
        if (ciEqSlice(directive, "includesubdomains")) {
            include_subdomains = true;
        } else if (directive.len > 8 and ciEqSlice(directive[0..8], "max-age=")) {
            const num = trimSlice(directive[8..]);
            if (num.len == 0) return;
            var parsed: i64 = 0;
            for (num) |ch| {
                if (ch < '0' or ch > '9') return;
                parsed = parsed * 10 + (ch - '0');
                if (parsed > 63072000) parsed = 63072000;
            }
            max_age = parsed;
        }
        if (end >= value.len) break;
        start = end + 1;
    }
    const age = max_age orelse return;
    var slot: ?usize = null;
    var oldest: usize = 0;
    var oldest_expiry: i64 = 0;
    for (0..hsts_entries.len) |i| {
        const entry = &hsts_entries[i];
        if (entry.host) |entry_host| {
            if (ciEqZ(entry_host, host)) {
                slot = i;
                break;
            }
            if (slot == null and (oldest_expiry == 0 or entry.expires_at < oldest_expiry)) {
                oldest = i;
                oldest_expiry = entry.expires_at;
            }
        } else if (slot == null) {
            slot = i;
        }
    }
    const index = slot orelse oldest;
    const entry = &hsts_entries[index];
    c.free(entry.host);
    entry.* = .{};
    if (age == 0) return;
    entry.host = abi.dupeZ(host) orelse return;
    entry.expires_at = nowUnixNet() + age;
    entry.include_subdomains = include_subdomains;
}
fn hstsMatches(host: [*:0]const u8) bool {
    netStateLock();
    defer netStateUnlock();
    const host_text = abi.sliceZ(host);
    if (host_text.len == 0 or hstsHostIsIp(host_text)) return false;
    const now = nowUnixNet();
    for (0..hsts_entries.len) |i| {
        const entry = &hsts_entries[i];
        const entry_host = entry.host orelse continue;
        if (entry.expires_at <= now) continue;
        const entry_text = abi.sliceZ(entry_host);
        if (ciEqSlice(host_text, entry_text)) return true;
        if (entry.include_subdomains and host_text.len > entry_text.len + 1 and host_text[host_text.len - entry_text.len - 1] == '.') {
            if (ciEqSlice(host_text[host_text.len - entry_text.len ..], entry_text)) return true;
        }
    }
    return false;
}
export fn if_http_hsts_observe(is_https: bool, host: ?[*:0]const u8, header_value: ?[*:0]const u8) callconv(.c) void {
    if (!is_https) return;
    const h = host orelse return;
    const v = header_value orelse return;
    hstsStore(h, v);
}
export fn if_http_hsts_check(host: ?[*:0]const u8) callconv(.c) bool {
    const h = host orelse return false;
    return hstsMatches(h);
}
export fn if_http_hsts_clear() callconv(.c) void {
    for (0..hsts_entries.len) |i| {
        c.free(hsts_entries[i].host);
        hsts_entries[i] = .{};
    }
}
export fn if_http_hsts_count() callconv(.c) usize {
    var count: usize = 0;
    const now = nowUnixNet();
    for (0..hsts_entries.len) |i| {
        if (hsts_entries[i].host != null and hsts_entries[i].expires_at > now) count += 1;
    }
    return count;
}
fn hstsUpgradeUrl(url: [*:0]const u8) ?[*:0]u8 {
    const text = abi.sliceZ(url);
    if (text.len < 8 or !ciEqSlice(text[0..7], "http://")) return null;
    const rest = text[7..];
    var authority_end: usize = 0;
    while (authority_end < rest.len and rest[authority_end] != '/' and rest[authority_end] != '?' and rest[authority_end] != '#') authority_end += 1;
    const authority = rest[0..authority_end];
    var host_start: usize = 0;
    for (0..authority.len) |i| {
        if (authority[i] == '@') host_start = i + 1;
    }
    const hostport = authority[host_start..];
    var host_end = hostport.len;
    var port_text: []const u8 = "";
    if (hostport.len > 0 and hostport[0] == '[') {
        var close_pos: ?usize = null;
        for (0..hostport.len) |i| {
            if (hostport[i] == ']') close_pos = i;
        }
        const close_index = close_pos orelse return null;
        host_end = close_index + 1;
        if (hostport.len > host_end and hostport[host_end] == ':') port_text = hostport[host_end + 1 ..];
    } else {
        for (0..hostport.len) |i| {
            if (hostport[i] == ':') {
                host_end = i;
                port_text = hostport[i + 1 ..];
                break;
            }
        }
    }
    const host = hostport[0..host_end];
    if (host.len == 0 or host.len > 253) return null;
    var host_buf: [256]u8 = undefined;
    _ = c.memcpy(&host_buf, host.ptr, host.len);
    host_buf[host.len] = 0;
    if (!hstsMatches(@ptrCast(&host_buf))) return null;
    const drop_port = port_text.len == 0 or ciEqSlice(port_text, "80");
    var out = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&out);
    _ = if_buf_append_str(&out, "https://");
    _ = if_buf_append(&out, authority.ptr, host_start + host_end);
    if (!drop_port) {
        _ = if_buf_append_char(&out, ':');
        _ = if_buf_append(&out, port_text.ptr, port_text.len);
    }
    if (authority_end < rest.len) _ = if_buf_append(&out, rest[authority_end..].ptr, rest.len - authority_end);
    const result: ?[*:0]u8 = if (if_buf_cstr(&out)) |s| abi.dupeZ(s) else null;
    if_buf_free(&out);
    return result;
}
const AltSvcEntry = struct {
    origin_host: ?[*:0]u8 = null,
    origin_port: c_int = 0,
    alt_host: ?[*:0]u8 = null,
    alt_port: c_int = 0,
    expires_at: i64 = 0,
};
var alt_svc_entries: [128]AltSvcEntry = @splat(.{});
const H3Origin = struct { host: [256]u8 = @splat(0), host_len: usize = 0, port: c_int = 0, state: u8 = 0, until: i64 = 0, fails: u8 = 0 };
var h3_origins: [64]H3Origin = @splat(.{});
const h3_mode_skip: u8 = 0;
const h3_mode_probe: u8 = 1;
const h3_mode_use: u8 = 2;
fn h3OriginFindLocked(host: [*:0]const u8, port: c_int) ?*H3Origin {
    const hl = c.strlen(host);
    for (&h3_origins) |*o| {
        if (o.state != 0 and o.port == port and o.host_len == hl and ciEqSlice(o.host[0..o.host_len], host[0..hl])) return o;
    }
    return null;
}
fn h3OriginMode(host: [*:0]const u8, port: c_int) u8 {
    const hl = c.strlen(host);
    if (hl == 0 or hl >= 256) return h3_mode_skip;
    netStateLock();
    defer netStateUnlock();
    const now = nowUnixNet();
    if (h3OriginFindLocked(host, port)) |o| {
        if (o.state == 2) return h3_mode_use;
        if (o.state == 1) return h3_mode_skip;
        if (now < o.until) return h3_mode_skip;
        o.state = 1;
        return h3_mode_probe;
    }
    var slot: ?*H3Origin = null;
    for (&h3_origins) |*o| {
        if (o.state == 0) {
            slot = o;
            break;
        }
    }
    if (slot == null) {
        for (&h3_origins) |*o| {
            if (o.state == 3 and (slot == null or o.until < slot.?.until)) slot = o;
        }
    }
    const o = slot orelse return h3_mode_skip;
    o.* = .{ .host_len = hl, .port = port, .state = 1 };
    _ = c.memcpy(&o.host, host, hl);
    return h3_mode_probe;
}
fn h3OriginResult(host: [*:0]const u8, port: c_int, ok: bool) void {
    netStateLock();
    defer netStateUnlock();
    const o = h3OriginFindLocked(host, port) orelse return;
    if (ok) {
        o.state = 2;
        o.fails = 0;
        return;
    }
    o.state = 3;
    if (o.fails < 6) o.fails += 1;
    o.until = nowUnixNet() + (@as(i64, 300) << @intCast(o.fails - 1));
}
fn h3TimeoutMs() c_int {
    return @intCast(@max(fetchDeadlineRemainingMs(10000), 1));
}
const H3ProbeJob = struct {
    alt_host: [256]u8 = @splat(0),
    alt_port: c_int = 0,
    host: [256]u8 = @splat(0),
    port: c_int = 0,
    connect_host: [256]u8 = @splat(0),
    path: ?[*:0]u8 = null,
};
const h3_probe_timeout_ms: c_int = 3000;
fn h3ProbeRun(job: *H3ProbeJob) void {
    defer {
        c.free(job.path);
        c.free(job);
    }
    const host: [*:0]const u8 = @ptrCast(&job.host);
    var ok = false;
    defer h3OriginResult(host, job.port, ok);
    var bundle_opt: ?*CaBundle = null;
    if (loadCaBundle(&bundle_opt, null, 0) != abi.OK) return;
    const bundle = bundle_opt.?;
    defer freeCaBundle(bundle);
    var headers_buf: abi.Buf = undefined;
    if_buf_init(&headers_buf);
    defer if_buf_free(&headers_buf);
    _ = if_buf_append_str(&headers_buf, "User-Agent: ");
    _ = if_buf_append_str(&headers_buf, if_mobile_user_agent());
    _ = if_buf_append_str(&headers_buf, "\r\n");
    const opts = TlsOptions{
        .hostname = @ptrCast(&job.connect_host),
        .alpn = "h3",
        .ca_der = null,
        .ca_der_len = 0,
        .ca_pem = bundle.data,
        .ca_pem_len = bundle.len,
        .now_unix = 0,
        .timeout_ms = h3_probe_timeout_ms,
        .flags = 0,
    };
    var status: c_int = 0;
    var body: ?[*]u8 = null;
    var body_len: usize = 0;
    var headers: ?[*]http2.Net2OwnedHeader = null;
    var header_count: usize = 0;
    const rc = if_h3_request_udp(@ptrCast(&job.alt_host), @intCast(job.alt_port), host, @intCast(job.port), "HEAD", job.path orelse "/", if_buf_cstr(&headers_buf) orelse "", null, 0, &opts, h3_probe_timeout_ms, &status, &body, &body_len, &headers, &header_count);
    freeOwnedHeadersNet(headers, header_count);
    c.free(body);
    ok = rc == abi.OK and status != 0;
    if (!ok) altSvcClearOrigin(host, job.port);
}
fn h3ProbeThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    h3ProbeRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn h3ProbeThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    h3ProbeRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}
fn h3ProbeStart(alt_host: [*:0]const u8, alt_port: c_int, host: [*:0]const u8, port: c_int, connect_host: [*:0]const u8, path: [*:0]const u8) void {
    const ah = c.strlen(alt_host);
    const hl = c.strlen(host);
    const ch = c.strlen(connect_host);
    const mem = c.calloc(1, @sizeOf(H3ProbeJob));
    if (ah >= 256 or hl >= 256 or ch >= 256 or mem == null) {
        c.free(mem);
        h3OriginResult(host, port, false);
        return;
    }
    const job: *H3ProbeJob = @ptrCast(@alignCast(mem.?));
    job.* = .{ .alt_port = alt_port, .port = port, .path = abi.dupeZ(path) };
    _ = c.memcpy(&job.alt_host, alt_host, ah);
    _ = c.memcpy(&job.host, host, hl);
    _ = c.memcpy(&job.connect_host, connect_host, ch);
    var spawned = false;
    if (comptime builtin.os.tag == .windows) {
        if (CreateThread(null, 0, h3ProbeThreadWin, job, 0, null)) |handle| {
            _ = CloseHandle(handle);
            spawned = true;
        }
    } else {
        var thread: usize = 0;
        if (pthread_create(&thread, null, h3ProbeThread, job) == 0) {
            _ = pthread_detach(thread);
            spawned = true;
        }
    }
    if (!spawned) {
        c.free(job.path);
        c.free(job);
        h3OriginResult(host, port, false);
    }
}
fn altSvcClearOrigin(host: [*:0]const u8, port: c_int) void {
    netStateLock();
    defer netStateUnlock();
    for (0..alt_svc_entries.len) |i| {
        const entry = &alt_svc_entries[i];
        const origin = entry.origin_host orelse continue;
        if (entry.origin_port == port and ciEqZ(origin, host)) {
            c.free(entry.origin_host);
            c.free(entry.alt_host);
            entry.* = .{};
        }
    }
}
fn altSvcStore(host: [*:0]const u8, port: c_int, header_value: [*:0]const u8) void {
    netStateLock();
    defer netStateUnlock();
    const value = abi.sliceZ(header_value);
    if (ciEqSlice(trimSlice(value), "clear")) {
        altSvcClearOrigin(host, port);
        return;
    }
    var start: usize = 0;
    while (start < value.len) {
        var end = start;
        var in_quotes = false;
        while (end < value.len) : (end += 1) {
            if (value[end] == '"') in_quotes = !in_quotes;
            if (value[end] == ',' and !in_quotes) break;
        }
        const item = trimSlice(value[start..end]);
        start = if (end < value.len) end + 1 else value.len;
        if (item.len == 0) continue;
        var semi: usize = 0;
        while (semi < item.len and item[semi] != ';') semi += 1;
        const pair = trimSlice(item[0..semi]);
        var eq: ?usize = null;
        for (0..pair.len) |i| {
            if (pair[i] == '=') {
                eq = i;
                break;
            }
        }
        const eq_index = eq orelse continue;
        const protocol = trimSlice(pair[0..eq_index]);
        if (!ciEqSlice(protocol, "h3")) continue;
        var authority = trimSlice(pair[eq_index + 1 ..]);
        if (authority.len >= 2 and authority[0] == '"' and authority[authority.len - 1] == '"') {
            authority = authority[1 .. authority.len - 1];
        }
        var colon: ?usize = null;
        for (0..authority.len) |i| {
            if (authority[i] == ':') colon = i;
        }
        const colon_index = colon orelse continue;
        const alt_host_text = authority[0..colon_index];
        const alt_port_text = authority[colon_index + 1 ..];
        if (alt_port_text.len == 0 or alt_port_text.len > 5) continue;
        var alt_port: c_int = 0;
        var port_ok = true;
        for (alt_port_text) |ch| {
            if (ch < '0' or ch > '9') port_ok = false;
            alt_port = alt_port * 10 + (ch - '0');
        }
        if (!port_ok or alt_port <= 0 or alt_port > 65535) continue;
        var max_age: i64 = 86400;
        var param_start = semi;
        while (param_start < item.len) {
            var param_end = param_start + 1;
            while (param_end < item.len and item[param_end] != ';') param_end += 1;
            const param = trimSlice(item[param_start + 1 .. param_end]);
            if (param.len > 3 and ciEqSlice(param[0..3], "ma=")) {
                var parsed: i64 = 0;
                var ok = param.len > 3;
                for (param[3..]) |ch| {
                    if (ch < '0' or ch > '9') ok = false;
                    parsed = parsed * 10 + (ch - '0');
                    if (parsed > 604800) parsed = 604800;
                }
                if (ok) max_age = parsed;
            }
            param_start = param_end;
        }
        altSvcClearOrigin(host, port);
        if (max_age == 0) continue;
        var slot: ?usize = null;
        var oldest: usize = 0;
        var oldest_expiry: i64 = 0;
        for (0..alt_svc_entries.len) |i| {
            const entry = &alt_svc_entries[i];
            if (entry.origin_host == null) {
                slot = i;
                break;
            }
            if (oldest_expiry == 0 or entry.expires_at < oldest_expiry) {
                oldest = i;
                oldest_expiry = entry.expires_at;
            }
        }
        const entry = &alt_svc_entries[slot orelse oldest];
        c.free(entry.origin_host);
        c.free(entry.alt_host);
        entry.* = .{};
        entry.origin_host = abi.dupeZ(host) orelse continue;
        if (alt_host_text.len > 0) {
            var alt_buf: [256]u8 = undefined;
            if (alt_host_text.len > 253) {
                c.free(entry.origin_host);
                entry.* = .{};
                continue;
            }
            _ = c.memcpy(&alt_buf, alt_host_text.ptr, alt_host_text.len);
            alt_buf[alt_host_text.len] = 0;
            entry.alt_host = abi.dupeZ(@ptrCast(&alt_buf));
            if (entry.alt_host == null) {
                c.free(entry.origin_host);
                entry.* = .{};
                continue;
            }
        }
        entry.origin_port = port;
        entry.alt_port = alt_port;
        entry.expires_at = nowUnixNet() + max_age;
    }
}
export fn if_http_alt_svc_observe(is_https: bool, host: ?[*:0]const u8, port: c_int, header_value: ?[*:0]const u8) callconv(.c) void {
    if (!is_https) return;
    const h = host orelse return;
    const v = header_value orelse return;
    altSvcStore(h, port, v);
}
export fn if_http_alt_svc_lookup(host: ?[*:0]const u8, port: c_int, alt_host_buf: ?[*]u8, alt_host_cap: usize, alt_port_out: ?*c_int) callconv(.c) bool {
    const h = host orelse return false;
    const now = nowUnixNet();
    for (0..alt_svc_entries.len) |i| {
        const entry = &alt_svc_entries[i];
        const origin = entry.origin_host orelse continue;
        if (entry.origin_port != port or entry.expires_at <= now or !ciEqZ(origin, h)) continue;
        const alt_host: [*:0]const u8 = if (entry.alt_host) |ah| ah else h;
        if (alt_host_buf) |buf| {
            if (alt_host_cap == 0) return false;
            const alt_len = c.strlen(alt_host);
            if (alt_len + 1 > alt_host_cap) return false;
            _ = c.memcpy(buf, alt_host, alt_len + 1);
        }
        if (alt_port_out) |p| p.* = entry.alt_port;
        return true;
    }
    return false;
}
export fn if_http_alt_svc_clear() callconv(.c) void {
    for (0..alt_svc_entries.len) |i| {
        c.free(alt_svc_entries[i].origin_host);
        c.free(alt_svc_entries[i].alt_host);
        alt_svc_entries[i] = .{};
    }
}
fn observeSecurityHeaders(is_https: bool, host: [*:0]const u8, port: c_int, resp: *const abi.HttpResponse) void {
    netStateLock();
    defer netStateUnlock();
    if (!is_https) return;
    if (if_http_header(resp, "strict-transport-security")) |value| hstsStore(host, value);
    if (if_http_header(resp, "alt-svc")) |value| altSvcStore(host, port, value);
}

fn freeOwnedHeadersNet(headers: ?[*]http2.Net2OwnedHeader, count: usize) void {
    if (headers) |hs| {
        for (0..count) |i| {
            c.free(hs[i].name);
            c.free(hs[i].value);
        }
        c.free(hs);
    }
}
export fn if_http_alt_svc_should_try(is_https: bool, has_proxy: bool, method: ?[*:0]const u8, body_len: usize) callconv(.c) bool {
    _ = body_len;
    if (!is_https or has_proxy) return false;
    const m = method orelse return false;
    return ciEqZ(m, "GET") or ciEqZ(m, "HEAD") or ciEqZ(m, "PUT") or ciEqZ(m, "DELETE") or ciEqZ(m, "OPTIONS") or ciEqZ(m, "TRACE");
}
fn tryAltSvcH3(url: [*:0]const u8, host: [*:0]const u8, connect_host: [*:0]const u8, port: c_int, path: [*:0]const u8, query: ?[*:0]const u8, cond_etag: ?[*:0]const u8, cond_lm: ?[*:0]const u8, req: *const RequestOpts, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) ?c_int {
    if (!if_http_alt_svc_should_try(true, false, req.method, req.body_len)) return null;
    if (envValue(&.{"IF_DISABLE_H3"})) |value| {
        if (ciEqSlice(value, "1")) return null;
    }
    var alt_host_buf: [256]u8 = undefined;
    var alt_port: c_int = 0;
    if (!if_http_alt_svc_lookup(host, port, &alt_host_buf, alt_host_buf.len, &alt_port)) return null;
    if (alt_port <= 0 or alt_port > 65535 or port <= 0 or port > 65535) return null;
    const alt_host: [*:0]const u8 = @ptrCast(&alt_host_buf);
    const h3_mode = h3OriginMode(host, port);
    if (h3_mode == h3_mode_skip) return null;
    if (h3_mode == h3_mode_probe) {
        h3ProbeStart(alt_host, alt_port, host, port, connect_host, path);
        return null;
    }
    var h3_ok = false;
    defer h3OriginResult(host, port, h3_ok);
    var bundle_opt: ?*CaBundle = null;
    if (loadCaBundle(&bundle_opt, err, errcap) != abi.OK) return null;
    const bundle = bundle_opt.?;
    defer freeCaBundle(bundle);
    if (bundle.count > 16384) return null;
    var path_buf: abi.Buf = undefined;
    if_buf_init(&path_buf);
    defer if_buf_free(&path_buf);
    _ = if_buf_append_str(&path_buf, path);
    if (query) |q| {
        if (q[0] != 0) {
            _ = if_buf_append_char(&path_buf, '?');
            _ = if_buf_append_str(&path_buf, q);
        }
    }
    const full_path: [*:0]const u8 = if_buf_cstr(&path_buf) orelse return abi.ERR_OOM;
    var headers_buf: abi.Buf = undefined;
    if_buf_init(&headers_buf);
    defer if_buf_free(&headers_buf);
    const custom = req.headers_text;
    if (custom == null or !headersTextHasName(custom.?, "accept")) {
        _ = if_buf_append_str(&headers_buf, "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8\r\n");
    }
    if (custom == null or !headersTextHasName(custom.?, "accept-language")) {
        _ = if_buf_append_str(&headers_buf, "Accept-Language: ja,en-US;q=0.9,en;q=0.8\r\n");
    }
    if (custom == null or !headersTextHasName(custom.?, "user-agent")) {
        _ = if_buf_append_str(&headers_buf, "User-Agent: ");
        _ = if_buf_append_str(&headers_buf, if_mobile_user_agent());
        _ = if_buf_append_str(&headers_buf, "\r\n");
    }
    appendClientHints(&headers_buf, custom);
    appendSecFetch(&headers_buf, custom, true, host, port, true);
    if (!req.omit_cookies) appendCookieHeader(&headers_buf, host, path, true, req.method);
    appendPriorityHeaderText(&headers_buf, req, url);
    if (cond_etag) |value| {
        _ = if_buf_append_str(&headers_buf, "If-None-Match: ");
        _ = if_buf_append_str(&headers_buf, value);
        _ = if_buf_append_str(&headers_buf, "\r\n");
    }
    if (cond_lm) |value| {
        _ = if_buf_append_str(&headers_buf, "If-Modified-Since: ");
        _ = if_buf_append_str(&headers_buf, value);
        _ = if_buf_append_str(&headers_buf, "\r\n");
    }
    if (custom) |text| {
        _ = if_buf_append_str(&headers_buf, text);
        if (headers_buf.len == 0 or headers_buf.data.?[headers_buf.len - 1] != '\n') {
            _ = if_buf_append_str(&headers_buf, "\r\n");
        }
    }
    const headers_text: [*:0]const u8 = if_buf_cstr(&headers_buf) orelse "";
    const opts = TlsOptions{
        .hostname = connect_host,
        .alpn = "h3",
        .ca_der = null,
        .ca_der_len = 0,
        .ca_pem = bundle.data,
        .ca_pem_len = bundle.len,
        .now_unix = 0,
        .timeout_ms = h3TimeoutMs(),
        .flags = 0,
    };
    var status: c_int = 0;
    var body: ?[*]u8 = null;
    var body_len: usize = 0;
    var headers: ?[*]http2.Net2OwnedHeader = null;
    var header_count: usize = 0;
    const rc = if_h3_request_udp(alt_host, @intCast(alt_port), host, @intCast(port), req.method, full_path, headers_text, req.body, req.body_len, &opts, h3TimeoutMs(), &status, &body, &body_len, &headers, &header_count);
    if (rc != abi.OK or status == 0) {
        freeOwnedHeadersNet(headers, header_count);
        c.free(body);
        altSvcClearOrigin(host, port);
        return null;
    }
    h3_ok = true;
    if (headers) |hs| {
        for (0..header_count) |i| {
            const name = hs[i].name orelse continue;
            if (ciEqZ(name, "content-encoding") or ciEqZ(name, "content-length") or ciEqZ(name, "transfer-encoding")) {
                c.free(hs[i].name);
                hs[i].name = null;
            }
        }
    }
    const fill_rc = fillResponseFromParts(out, status, headers, header_count, body, body_len, err, errcap);
    freeOwnedHeadersNet(headers, header_count);
    c.free(body);
    if (fill_rc != abi.OK) return fill_rc;
    if (!req.omit_cookies) storeResponseCookies(host, true, path, out);
    observeSecurityHeaders(true, host, port, out);
    c.free(out.final_url);
    out.final_url = abi.dupeZ(url);
    if (out.final_url == null) return abi.ERR_OOM;
    return abi.OK;
}

fn cacheCloneEntry(src: *CacheEntry) ?*CacheEntry {
    const mem = c.malloc(@sizeOf(CacheEntry)) orelse return null;
    const entry: *CacheEntry = @ptrCast(@alignCast(mem));
    entry.* = src.*;
    entry.refs = 1;
    entry.url = null;
    entry.headers = null;
    entry.body = null;
    entry.url = abi.dupeZ(src.url.?) orelse {
        c.free(entry);
        return null;
    };
    if (src.header_len > 0) {
        const raw = c.calloc(src.header_len, @sizeOf(http2.Net2OwnedHeader)) orelse {
            cacheRelease(entry);
            return null;
        };
        entry.headers = @ptrCast(@alignCast(raw));
        entry.header_len = 0;
        for (0..src.header_len) |i| {
            entry.headers.?[i].name = if (src.headers.?[i].name) |name| abi.dupeZ(name) orelse {
                entry.header_len = i + 1;
                cacheRelease(entry);
                return null;
            } else null;
            entry.headers.?[i].value = if (src.headers.?[i].value) |value| abi.dupeZ(value) orelse {
                entry.header_len = i + 1;
                cacheRelease(entry);
                return null;
            } else null;
            entry.header_len = i + 1;
        }
    }
    if (src.body_len > 0) {
        entry.body = abi.allocBytes(src.body_len) orelse {
            cacheRelease(entry);
            return null;
        };
        _ = c.memcpy(entry.body.?, src.body.?, src.body_len);
    }
    return entry;
}
fn cacheMerge304(url: [*:0]const u8, resp: *const abi.HttpResponse, now: i64) void {
    var fresh_until: i64 = 0;
    var must_revalidate = false;
    var no_cache = false;
    var swr_until: i64 = 0;
    var sie_until: i64 = 0;
    const have_freshness = cacheFreshness(resp, now, &fresh_until, &must_revalidate, &no_cache, &swr_until, &sie_until);
    const has_cc = if_http_header(resp, "cache-control") != null or if_http_header(resp, "expires") != null;
    const key = cacheKeyAlloc(url) orelse return;
    defer c.free(key);
    const src = cacheLookupRetain(key) orelse return;
    defer cacheRelease(src);
    const entry = cacheCloneEntry(src) orelse return;
    if (have_freshness and has_cc) {
        entry.fresh_until = fresh_until;
        entry.stale_while_revalidate_until = swr_until;
        entry.stale_if_error_until = sie_until;
        entry.must_revalidate = must_revalidate;
        entry.no_cache = no_cache;
    } else if (!entry.no_cache and !entry.must_revalidate) {
        entry.fresh_until = @max(entry.fresh_until, now + 60);
    }
    entry.stored_at = now;
    entry.revalidating = false;
    if (resp.headers) |hs| {
        for (0..resp.header_len) |hi| {
            const name = hs[hi].name orelse continue;
            const value = hs[hi].value orelse continue;
            if (ciEqZ(name, "content-length") or ciEqZ(name, "content-encoding") or ciEqZ(name, "transfer-encoding") or ciEqZ(name, "set-cookie") or ciEqZ(name, "connection")) continue;
            var replaced = false;
            if (entry.headers) |ehs| {
                for (0..entry.header_len) |ei| {
                    const ename = ehs[ei].name orelse continue;
                    if (c.strcasecmp(ename, name) == 0) {
                        if (abi.dupeZ(value)) |copy| {
                            c.free(ehs[ei].value);
                            ehs[ei].value = copy;
                        }
                        replaced = true;
                        break;
                    }
                }
            }
            if (!replaced and entry.header_len < 256) {
                const raw = c.realloc(entry.headers, (entry.header_len + 1) * @sizeOf(http2.Net2OwnedHeader)) orelse break;
                entry.headers = @ptrCast(@alignCast(raw));
                const name_copy = abi.dupeZ(name) orelse break;
                const value_copy = abi.dupeZ(value) orelse {
                    c.free(name_copy);
                    break;
                };
                entry.headers.?[entry.header_len].name = name_copy;
                entry.headers.?[entry.header_len].value = value_copy;
                entry.header_len += 1;
            }
        }
    }
    var header_bytes: usize = 0;
    if (entry.headers) |hs| {
        for (0..entry.header_len) |i| {
            if (hs[i].name) |n| header_bytes += c.strlen(n) + 32;
            if (hs[i].value) |v| header_bytes += c.strlen(v);
        }
    }
    entry.accounted = entry.body_len + header_bytes + 1024;
    cacheLock();
    defer cacheUnlock();
    for (0..128) |i| {
        if (cache_entries[i] == src) {
            cache_total_bytes -= @min(cache_total_bytes, cacheEntryBytes(src));
            cache_entries[i] = entry;
            cache_total_bytes += entry.accounted;
            cacheRelease(src);
            return;
        }
    }
    cacheRelease(entry);
}
const CacheRevalidateJob = struct {
    url: [*:0]u8,
    etag: ?[*:0]u8,
    last_modified: ?[*:0]u8,
    entry: ?*CacheEntry = null,
    container_id: u32 = 0,
    private_flag: bool = false,
};
extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "c" fn pthread_join(thread: usize, retval: ?*?*anyopaque) c_int;
extern "c" fn sched_yield() c_int;
extern "kernel32" fn WaitForSingleObject(handle: ?*anyopaque, ms: u32) u32;
extern "kernel32" fn SwitchToThread() c_int;
extern "kernel32" fn CreateThread(attr: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, thread_id: ?*u32) ?*anyopaque;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
fn cacheRevalidateRun(job: *CacheRevalidateJob) void {
    req_ctx_urgency = 7;
    req_ctx_incremental = true;
    req_ctx_cache_mode = 0;
    req_ctx_has_authorization = false;
    req_ctx_special_gate_block = true;
    req_ctx_cache_headers = null;
    partition_container_id = job.container_id;
    partition_private = job.private_flag;
    var resp: abi.HttpResponse = undefined;
    _ = c.memset(&resp, 0, @sizeOf(abi.HttpResponse));
    if_buf_init(&resp.body);
    var err_buf: [256]u8 = undefined;
    err_buf[0] = 0;
    const rc = fetchOnce(job.url, &resp, &err_buf, err_buf.len, job.etag, job.last_modified, &RequestOpts{});
    if (rc == abi.OK) {
        if (resp.status == 304) {
            cacheMerge304(job.url, &resp, nowUnixNet());
        } else {
            cacheStore(job.url, &resp);
        }
    }
    if_http_response_free(&resp);
    const clear_key = cacheKeyAlloc(job.url);
    cacheLock();
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        if (entry == job.entry) entry.revalidating = false;
        if (clear_key != null and entry.url != null and c.strcmp(entry.url.?, clear_key.?) == 0) entry.revalidating = false;
    }
    cacheUnlock();
    c.free(clear_key);
    if (job.entry) |entry| cacheRelease(entry);
    c.free(job.url);
    c.free(job.etag);
    c.free(job.last_modified);
    c.free(job);
}
fn cacheRevalidateThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const job: *CacheRevalidateJob = @ptrCast(@alignCast(arg.?));
    cacheRevalidateRun(job);
    return null;
}
fn cacheRevalidateThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    const job: *CacheRevalidateJob = @ptrCast(@alignCast(arg.?));
    cacheRevalidateRun(job);
    return 0;
}
fn urlHostSlice(url: []const u8) []const u8 {
    var rest = url;
    if (findSub(rest.ptr, rest.len, 0, "://")) |at| rest = rest[at + 3 ..];
    var end: usize = 0;
    while (end < rest.len and rest[end] != '/' and rest[end] != '?' and rest[end] != '#') end += 1;
    return rest[0..end];
}
fn spawnCacheRevalidation(url: [*:0]const u8, etag: ?[*:0]const u8, last_modified: ?[*:0]const u8) void {
    const key = cacheKeyAlloc(url) orelse return;
    defer c.free(key);
    cacheLock();
    var running: usize = 0;
    var running_same_host: usize = 0;
    const url_host = urlHostSlice(abi.sliceZ(url));
    for (0..128) |i| {
        const existing = cache_entries[i] orelse continue;
        if (existing.revalidating) {
            running += 1;
            if (existing.url != null and ciEqSlice(urlHostSlice(abi.sliceZ(existing.url.?)), url_host)) running_same_host += 1;
        }
    }
    if (running >= 4 or running_same_host >= 2) {
        cacheUnlock();
        return;
    }
    var found_entry: ?*CacheEntry = null;
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        const entry_url = entry.url orelse continue;
        if (c.strcmp(entry_url, key) != 0) continue;
        if (entry.revalidating) {
            cacheUnlock();
            return;
        }
        entry.revalidating = true;
        found_entry = cacheRetain(entry);
        break;
    }
    cacheUnlock();
    const job_entry = found_entry orelse return;
    const job_mem = c.malloc(@sizeOf(CacheRevalidateJob)) orelse {
        cacheLock();
        for (0..128) |i| {
            const entry = cache_entries[i] orelse continue;
            if (entry == job_entry) entry.revalidating = false;
        }
        cacheUnlock();
        cacheRelease(job_entry);
        return;
    };
    const job: *CacheRevalidateJob = @ptrCast(@alignCast(job_mem));
    job.url = abi.dupeZ(url) orelse {
        c.free(job);
        cacheLock();
        for (0..128) |i| {
            const entry = cache_entries[i] orelse continue;
            if (entry == job_entry) entry.revalidating = false;
        }
        cacheUnlock();
        cacheRelease(job_entry);
        return;
    };
    job.etag = if (etag) |value| abi.dupeZ(value) else null;
    job.last_modified = if (last_modified) |value| abi.dupeZ(value) else null;
    job.entry = job_entry;
    job.container_id = partition_container_id;
    job.private_flag = partition_private;
    if (builtin.os.tag == .windows) {
        const handle = CreateThread(null, 0, cacheRevalidateThreadWin, job, 0, null);
        if (handle) |h| {
            _ = CloseHandle(h);
            return;
        }
    } else {
        var thread: usize = 0;
        if (pthread_create(&thread, null, cacheRevalidateThread, job) == 0) {
            _ = pthread_detach(thread);
            return;
        }
    }
    cacheLock();
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        if (entry == job_entry) entry.revalidating = false;
    }
    cacheUnlock();
    cacheRelease(job_entry);
    c.free(job.url);
    c.free(job.etag);
    c.free(job.last_modified);
    c.free(job);
}
export fn if_http_cache_revalidating_count() callconv(.c) usize {
    cacheLock();
    defer cacheUnlock();
    var count: usize = 0;
    for (0..128) |i| {
        if (cache_entries[i] != null and cache_entries[i].?.revalidating) count += 1;
    }
    return count;
}

fn fetchWithCacheInner(url: [*:0]const u8, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int {
    const now = nowUnixNet();
    var etag_copy: ?[*:0]u8 = null;
    var lm_copy: ?[*:0]u8 = null;
    defer c.free(etag_copy);
    defer c.free(lm_copy);
    var have_entry = false;
    var fresh = false;
    var stale_while_revalidate_until: i64 = 0;
    var stale_if_error_until: i64 = 0;
    var entry_must_revalidate = false;
    var entry_no_cache = false;
    const scan_key = cacheKeyAlloc(url);
    defer c.free(scan_key);
    cacheLock();
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        const entry_url = entry.url orelse continue;
        if (scan_key == null or c.strcmp(entry_url, scan_key.?) != 0) continue;
        have_entry = true;
        entry_must_revalidate = entry.must_revalidate;
        entry_no_cache = entry.no_cache;
        fresh = !entry.no_cache and now < entry.fresh_until;
        stale_while_revalidate_until = entry.stale_while_revalidate_until;
        stale_if_error_until = entry.stale_if_error_until;
        if (entry.headers) |headers| {
            for (0..entry.header_len) |j| {
                const name = headers[j].name orelse continue;
                const value = headers[j].value orelse continue;
                if (ciEqZ(name, "etag")) etag_copy = abi.dupeZ(value);
                if (ciEqZ(name, "last-modified")) lm_copy = abi.dupeZ(value);
            }
        }
        break;
    }
    cacheUnlock();
    if (req_ctx_cache_mode != 0 or partition_private) fresh = false;
    if (req_ctx_cache_mode == 2 or partition_private) {
        have_entry = false;
        c.free(etag_copy);
        etag_copy = null;
        c.free(lm_copy);
        lm_copy = null;
    }
    if (have_entry and fresh) {
        const fill_rc = cacheFill(url, out, err, errcap);
        if (fill_rc == abi.OK) maybeStoreCompressionDictionary(url, out);
        return fill_rc;
    }
    if (have_entry and req_ctx_cache_mode == 0 and !entry_must_revalidate and !entry_no_cache and stale_while_revalidate_until > now) {
        const fill_rc = cacheFill(url, out, err, errcap);
        if (fill_rc == abi.OK) {
            maybeStoreCompressionDictionary(url, out);
            spawnCacheRevalidation(url, etag_copy, lm_copy);
            return abi.OK;
        }
    }
    const get_opts = reqCtxOpts("GET", req_ctx_cache_headers, null, 0);
    const rc = fetchOnce(url, out, err, errcap, etag_copy, lm_copy, &get_opts);
    if (rc != abi.OK) {
        if (have_entry and stale_if_error_until > now) {
            const fill_rc = cacheFill(url, out, err, errcap);
            if (fill_rc == abi.OK) {
                maybeStoreCompressionDictionary(url, out);
                return abi.OK;
            }
        }
        return rc;
    }
    if (have_entry and stale_if_error_until > now and (out.status == 500 or out.status == 502 or out.status == 503 or out.status == 504)) {
        var stale: abi.HttpResponse = undefined;
        _ = c.memset(&stale, 0, @sizeOf(abi.HttpResponse));
        if_buf_init(&stale.body);
        if (cacheFill(url, &stale, err, errcap) == abi.OK) {
            responseReset(out);
            out.* = stale;
            maybeStoreCompressionDictionary(url, out);
            return abi.OK;
        }
        if_http_response_free(&stale);
    }
    if (out.status == 304 and have_entry) {
        var merged: abi.HttpResponse = undefined;
        _ = c.memset(&merged, 0, @sizeOf(abi.HttpResponse));
        if_buf_init(&merged.body);
        cacheMerge304(url, out, now);
        if (cacheFill(url, &merged, err, errcap) == abi.OK) {
            responseReset(out);
            out.* = merged;
            return abi.OK;
        }
        if_http_response_free(&merged);
        return abi.ERR_PARSE;
    }
    if (req_ctx_cache_mode != 2) cacheStore(url, out);
    return abi.OK;
}


const CoalesceShared = struct { refs: u32, resp: abi.HttpResponse };
const CoalesceSlot = struct { hash: u64 = 0, key: ?[*:0]u8 = null, active: bool = false, waiters: u32 = 0, generation: u64 = 0, leader_urgency: u8 = 7, min_waiter_urgency: u8 = 7, shared: ?*CoalesceShared = null };
fn responseCloneInto(src: *const abi.HttpResponse, out: *abi.HttpResponse) c_int {
    responseReset(out);
    out.arena = if_arena_new(4096) orelse return abi.ERR_OOM;
    out.status = src.status;
    if (src.headers) |hs| {
        if (src.header_len > 0) {
            const raw = if_arena_alloc(out.arena, src.header_len * @sizeOf(abi.HttpHeader), @alignOf(abi.HttpHeader)) orelse return abi.ERR_OOM;
            const dst: [*]abi.HttpHeader = @ptrCast(@alignCast(raw));
            for (0..src.header_len) |i| {
                const name = hs[i].name orelse "";
                const value = hs[i].value orelse "";
                dst[i].name = if_arena_strndup(out.arena, name, c.strlen(name)) orelse return abi.ERR_OOM;
                dst[i].value = if_arena_strndup(out.arena, value, c.strlen(value)) orelse return abi.ERR_OOM;
            }
            out.headers = dst;
            out.header_len = src.header_len;
        }
    }
    if (src.body.len > 0) {
        if (if_buf_append(&out.body, src.body.data.?, src.body.len) != abi.OK) return abi.ERR_OOM;
    }
    if (src.final_url) |u| out.final_url = abi.dupeZ(u) orelse return abi.ERR_OOM;
    return abi.OK;
}
fn coalesceSharedRelease(sh: *CoalesceShared) void {
    if_http_response_free(&sh.resp);
    c.free(sh);
}
fn coalesceSharedDropLocked(e: *CoalesceSlot) ?*CoalesceShared {
    const sh = e.shared orelse return null;
    if (sh.refs > 0) sh.refs -= 1;
    if (sh.refs > 0) return null;
    e.shared = null;
    return sh;
}
var coalesce_slots: [128]CoalesceSlot = @splat(.{});
threadlocal var coalesce_leader_slot: i32 = -1;
fn coalesceLeaderMinUrgency() u8 {
    const idx = coalesce_leader_slot;
    if (idx < 0 or idx >= coalesce_slots.len) return 7;
    return @atomicLoad(u8, &coalesce_slots[@intCast(idx)].min_waiter_urgency, .acquire);
}
var coalesce_lock: u32 = 0;
var coalesce_shared_hits: u64 = 0;
export fn if_http_coalesce_shared_hits() callconv(.c) u64 {
    return @atomicLoad(u64, &coalesce_shared_hits, .monotonic);
}
fn coalesceLock() void {
    while (@atomicRmw(u32, &coalesce_lock, .Xchg, 1, .acquire) != 0) spinYield();
}
fn coalesceUnlock() void {
    @atomicStore(u32, &coalesce_lock, 0, .release);
}
fn fetchWithCache(url: [*:0]const u8, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) c_int {
    if (req_ctx_cache_mode != 0 or req_ctx_has_authorization or partition_private) return fetchWithCacheInner(url, out, err, errcap);
    const key = cacheKeyAlloc(url) orelse return fetchWithCacheInner(url, out, err, errcap);
    defer c.free(key);
    const hash = cacheKeyHash(key);
    const coalesce_wait_deadline = nowMonoMsNet() + 30000;
    var round: usize = 0;
    while (round < 3) : (round += 1) {
        coalesceLock();
        var slot: ?*CoalesceSlot = null;
        var empty: ?*CoalesceSlot = null;
        var empty_idx: i32 = -1;
        for (&coalesce_slots, 0..) |*e, ei| {
            if (e.active and e.hash == hash and e.key != null and c.strcmp(e.key.?, key) == 0) {
                slot = e;
                break;
            }
            if (!e.active and e.shared == null and empty == null) {
                empty = e;
                empty_idx = @intCast(ei);
            }
        }
        if (slot == null) {
            if (empty) |e| {
                const key_copy = abi.dupeZ(key) orelse {
                    coalesceUnlock();
                    return fetchWithCacheInner(url, out, err, errcap);
                };
                e.hash = hash;
                e.key = key_copy;
                e.active = true;
                e.waiters = 0;
                e.leader_urgency = if (req_ctx_urgency <= 7) req_ctx_urgency else 3;
                e.min_waiter_urgency = 7;
                e.generation += 1;
                coalesceUnlock();
                const saved_leader_slot = coalesce_leader_slot;
                coalesce_leader_slot = empty_idx;
                const rc = fetchWithCacheInner(url, out, err, errcap);
                coalesce_leader_slot = saved_leader_slot;
                var shared: ?*CoalesceShared = null;
                coalesceLock();
                const pending_waiters = e.waiters;
                coalesceUnlock();
                if (pending_waiters > 0 and rc == abi.OK and out.body.len <= 32 * 1024 * 1024) {
                    if (c.malloc(@sizeOf(CoalesceShared))) |raw| {
                        const sh: *CoalesceShared = @ptrCast(@alignCast(raw));
                        sh.* = .{ .refs = 0, .resp = undefined };
                        _ = c.memset(&sh.resp, 0, @sizeOf(abi.HttpResponse));
                        if_buf_init(&sh.resp.body);
                        if (responseCloneInto(out, &sh.resp) == abi.OK) {
                            shared = sh;
                        } else {
                            coalesceSharedRelease(sh);
                        }
                    }
                }
                coalesceLock();
                e.active = false;
                e.hash = 0;
                c.free(e.key);
                e.key = null;
                if (shared) |sh| {
                    if (e.waiters > 0) {
                        sh.refs = e.waiters;
                        e.shared = sh;
                        shared = null;
                    }
                }
                coalesceUnlock();
                if (shared) |sh| coalesceSharedRelease(sh);
                return rc;
            }
            coalesceUnlock();
            return fetchWithCacheInner(url, out, err, errcap);
        }
        slot.?.waiters += 1;
        const my_urgency: u8 = if (req_ctx_urgency <= 7) req_ctx_urgency else 3;
        if (my_urgency < slot.?.min_waiter_urgency) @atomicStore(u8, &slot.?.min_waiter_urgency, my_urgency, .release);
        const leader_urgency = slot.?.leader_urgency;
        const wait_generation = slot.?.generation;
        coalesceUnlock();
        const wait_start = nowMonoMsNet();
        const wait_deadline = coalesce_wait_deadline;
        var leader_done = false;
        while (nowMonoMsNet() < wait_deadline and !fetchDeadlineExpired() and !fetchCancelled()) {
            if (my_urgency + 2 < leader_urgency and nowMonoMsNet() - wait_start > 250) break;
            coalesceLock();
            const still = slot.?.active and slot.?.generation == wait_generation;
            coalesceUnlock();
            if (!still) {
                leader_done = true;
                break;
            }
            var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 5000000 };
            _ = nanosleep(&ts, null);
        }
        coalesceLock();
        var take: ?*CoalesceShared = null;
        if (slot.?.generation == wait_generation) {
            if (slot.?.active) {
                if (slot.?.waiters > 0) slot.?.waiters -= 1;
            } else if (slot.?.shared) |sh| {
                take = sh;
            }
        }
        coalesceUnlock();
        if (take) |sh| {
            const rc = responseCloneInto(&sh.resp, out);
            coalesceLock();
            const release = coalesceSharedDropLocked(slot.?);
            coalesceUnlock();
            if (release) |r| coalesceSharedRelease(r);
            if (rc == abi.OK) {
                coalesce_shared_hits +%= 1;
                return rc;
            }
            responseReset(out);
        }
        if (!leader_done) break;
    }
    if (fetchCancelled()) {
        setErr(err, errcap, "fetch canceled");
        return abi.ERR_NETWORK;
    }
    return fetchWithCacheInner(url, out, err, errcap);
}

const HostSlot = struct { host: [256]u8 = @splat(0), host_len: usize = 0, port: c_int = 0, is_https: bool = false, count: u32 = 0 };
var host_slots: [256]HostSlot = @splat(.{});
var host_slot_lock: u32 = 0;
var host_slot_overflow: u32 = 0;
const HostSlotToken = struct { index: i32 = -2 };
const HostWaiter = struct { active: bool = false, host: [256]u8 = @splat(0), host_len: usize = 0, port: c_int = 0, is_https: bool = false, urgency: u8 = 3, since_ms: i64 = 0, seq: u64 = 0 };
var host_waiters: [128]HostWaiter = @splat(.{});
var host_waiter_seq: u64 = 0;
fn hostWaiterEffective(w: *const HostWaiter, now_ms: i64) u8 {
    const waited = now_ms - w.since_ms;
    var boost: i64 = 0;
    if (waited > 0) boost = @divTrunc(waited, 2000);
    const floor: u8 = if (w.urgency > 3) 3 else 0;
    if (boost >= w.urgency) return floor;
    const aged = w.urgency - @as(u8, @intCast(boost));
    return @max(aged, floor);
}
fn hostWaiterBlockedLocked(self_idx: ?usize, host: []const u8, port: c_int, is_https: bool, urgency: u8, since_ms: i64, my_seq: u64) bool {
    const now_ms = nowMonoMsNet();
    var mine = HostWaiter{ .urgency = urgency, .since_ms = since_ms, .seq = my_seq };
    const my_eff = hostWaiterEffective(&mine, now_ms);
    for (&host_waiters, 0..) |*w, wi| {
        if (!w.active) continue;
        if (self_idx != null and wi == self_idx.?) continue;
        if (w.port != port or w.is_https != is_https or w.host_len != host.len) continue;
        if (!ciEqSlice(w.host[0..w.host_len], host)) continue;
        const eff = hostWaiterEffective(w, now_ms);
        if (eff < my_eff) return true;
        if (eff == my_eff and (w.since_ms < since_ms or (w.since_ms == since_ms and w.seq < my_seq))) return true;
    }
    return false;
}
fn hostSlotMatches(e: *const HostSlot, host: []const u8, port: c_int, is_https: bool) bool {
    return e.count > 0 and e.port == port and e.is_https == is_https and e.host_len == host.len and ciEqSlice(e.host[0..e.host_len], host);
}
fn hostSlotAcquire(host_z: [*:0]const u8, port: c_int, is_https: bool) ?HostSlotToken {
    const host = abi.sliceZ(host_z);
    if (host.len == 0 or host.len >= 256) return null;
    var urgency: u8 = if (req_ctx_urgency <= 7) req_ctx_urgency else 3;
    const since_ms = nowMonoMsNet();
    var waiter_idx: ?usize = null;
    var my_seq: u64 = 0;
    var registered = false;
    while (true) {
        const leader_min = coalesceLeaderMinUrgency();
        if (leader_min < urgency) urgency = leader_min;
        while (@atomicRmw(u32, &host_slot_lock, .Xchg, 1, .acquire) != 0) spinYield();
        if (!registered) {
            my_seq = host_waiter_seq;
            host_waiter_seq += 1;
            for (&host_waiters, 0..) |*w, wi| {
                if (!w.active) {
                    w.* = .{ .active = true, .host_len = host.len, .port = port, .is_https = is_https, .urgency = urgency, .since_ms = since_ms, .seq = my_seq };
                    _ = c.memcpy(&w.host, host.ptr, host.len);
                    waiter_idx = wi;
                    break;
                }
            }
            registered = true;
        } else if (waiter_idx) |wi| {
            if (urgency < host_waiters[wi].urgency) host_waiters[wi].urgency = urgency;
        }
        var slot: ?usize = null;
        var empty: ?usize = null;
        for (&host_slots, 0..) |*e, ei| {
            if (hostSlotMatches(e, host, port, is_https)) { slot = ei; break; }
            if (e.count == 0 and empty == null) empty = ei;
        }
        const blocked = hostWaiterBlockedLocked(waiter_idx, host, port, is_https, urgency, since_ms, my_seq);
        const target = slot orelse empty;
        if (!blocked) {
            if (target) |ti| {
                const t = &host_slots[ti];
                if (t.count < 6) {
                    if (t.count == 0) {
                        _ = c.memcpy(&t.host, host.ptr, host.len);
                        t.host[host.len] = 0;
                        t.host_len = host.len;
                        t.port = port;
                        t.is_https = is_https;
                    }
                    t.count += 1;
                    if (waiter_idx) |wi| host_waiters[wi].active = false;
                    @atomicStore(u32, &host_slot_lock, 0, .release);
                    return .{ .index = @intCast(ti) };
                }
            } else if (host_slot_overflow < 6) {
                host_slot_overflow += 1;
                if (waiter_idx) |wi| host_waiters[wi].active = false;
                @atomicStore(u32, &host_slot_lock, 0, .release);
                return .{ .index = -1 };
            }
        }
        @atomicStore(u32, &host_slot_lock, 0, .release);
        if (fetchDeadlineExpired() or nowMonoMsNet() - since_ms > 30000) {
            while (@atomicRmw(u32, &host_slot_lock, .Xchg, 1, .acquire) != 0) spinYield();
            if (waiter_idx) |wi| host_waiters[wi].active = false;
            @atomicStore(u32, &host_slot_lock, 0, .release);
            return null;
        }
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 5000000 };
        _ = nanosleep(&ts, null);
    }
}
fn hostSlotRelease(token: HostSlotToken) void {
    while (@atomicRmw(u32, &host_slot_lock, .Xchg, 1, .acquire) != 0) spinYield();
    if (token.index == -1) {
        if (host_slot_overflow > 0) host_slot_overflow -= 1;
    } else if (token.index >= 0 and token.index < 256) {
        const e = &host_slots[@intCast(token.index)];
        if (e.count > 0) {
            e.count -= 1;
            if (e.count == 0) e.host_len = 0;
        }
    }
    @atomicStore(u32, &host_slot_lock, 0, .release);
}
fn fetchOnce(url: [*:0]const u8, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize, cond_etag: ?[*:0]const u8, cond_lm: ?[*:0]const u8, req: *const RequestOpts) c_int {
    if (torRouteWanted(url)) {
        setErr(err, errcap, "tor: direct connection blocked (fail-closed)");
        return abi.ERR_UNSUPPORTED;
    }
    const prev_deadline = fetchDeadlineBegin();
    defer fetch_deadline_ms = prev_deadline;
    const arena = if_arena_new(4096) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    const parse_rc = if_url_parse(arena, url, &parsed);
    if (parse_rc != abi.OK or parsed.scheme == null) {
        if_arena_destroy(arena);
        setErr(err, errcap, "invalid URL");
        return abi.ERR_INVALID;
    }
    const is_https = ciEqZ(parsed.scheme, "https");
    if (!is_https and !ciEqZ(parsed.scheme, "http")) {
        if_arena_destroy(arena);
        setErr(err, errcap, "only http and https URLs are supported");
        return abi.ERR_UNSUPPORTED;
    }
    const host = parsed.host orelse {
        if_arena_destroy(arena);
        setErr(err, errcap, "URL has no host");
        return abi.ERR_INVALID;
    };
    if (host[0] == 0) {
        if_arena_destroy(arena);
        setErr(err, errcap, "URL has no host");
        return abi.ERR_INVALID;
    }
    const default_port: c_int = if (is_https) 443 else 80;
    const port: c_int = if (parsed.port > 0) parsed.port else default_port;
    for (abi.sliceZ(host)) |ch| {
        if (ch <= 0x20 or ch == 0x7f) {
            if_arena_destroy(arena);
            setErr(err, errcap, "invalid host");
            return abi.ERR_INVALID;
        }
    }
    if (parsed.path) |pp| {
        for (abi.sliceZ(pp)) |ch| {
            if (ch <= 0x20 or ch == 0x7f) {
                if_arena_destroy(arena);
                setErr(err, errcap, "invalid path");
                return abi.ERR_INVALID;
            }
        }
    }
    if (parsed.query) |qq| {
        for (abi.sliceZ(qq)) |ch| {
            if (ch <= 0x20 or ch == 0x7f) {
                if_arena_destroy(arena);
                setErr(err, errcap, "invalid query");
                return abi.ERR_INVALID;
            }
        }
    }
    var slot_token: ?HostSlotToken = null;
    defer {
        if (slot_token) |tok| hostSlotRelease(tok);
    }
    var connect_host: [*:0]const u8 = host;
    const host_len = c.strlen(host);
    if (host_len > 2 and host[0] == '[' and host[host_len - 1] == ']') {
        connect_host = if_arena_strndup(arena, host + 1, host_len - 2) orelse {
            if_arena_destroy(arena);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
    }
    var proxy: ?Proxy = null;
    const proxy_rc = resolveProxy(is_https, connect_host, port, &proxy, err, errcap);
    if (proxy_rc != abi.OK) {
        if_arena_destroy(arena);
        return proxy_rc;
    }
    defer {
        if (proxy) |*proxy_ptr| freeProxy(proxy_ptr);
    }
    var effective_alpn_mode: u8 = req.alpn_mode;
    if (is_https and effective_alpn_mode != 1) {
        if (h2SharedAcquire(connect_host, port, h2ProxyHash(if (proxy) |*pv| pv else null))) |shared| {
            var ppath: [*:0]const u8 = "/";
            if (parsed.path) |pp| {
                if (pp[0] != 0) ppath = pp;
            }
            const prc = fetchHttp2Client(shared.client, true, invalid_sock, shared.tls_conn, host, port, default_port, ppath, parsed.query, url, cond_etag, cond_lm, req, out, err, errcap, shared);
            h2SharedRelease(shared);
            if (prc == abi.OK) {
                if_arena_destroy(arena);
                return prc;
            }
            if (!ciEqZ(req.method, "GET") and !ciEqZ(req.method, "HEAD")) {
                if_arena_destroy(arena);
                return prc;
            }
            if (fetchDeadlineExpired()) {
                if_arena_destroy(arena);
                return prc;
            }
            if (req.body_len == 0 and out.status == 0) effective_alpn_mode = 1;
            responseReset(out);
        }
    }
    slot_token = hostSlotAcquire(host, port, is_https) orelse {
        if_arena_destroy(arena);
        setErr(err, errcap, "timed out waiting for a connection slot for this host");
        return abi.ERR_NETWORK;
    };
    if (is_https and proxy == null and effective_alpn_mode == 0) {
        var alt_path: [*:0]const u8 = "/";
        if (parsed.path) |p| {
            if (p[0] != 0) alt_path = p;
        }
        if (tryAltSvcH3(url, host, connect_host, port, alt_path, parsed.query, cond_etag, cond_lm, req, out, err, errcap)) |alt_rc| {
            if_arena_destroy(arena);
            return alt_rc;
        }
    }
    var fd: Sock = invalid_sock;
    var tls_conn: ?*TlsConn = null;
    var pooled_h1 = false;
    if ((ciEqZ(req.method, "GET") or ciEqZ(req.method, "HEAD")) and (is_https or proxy == null) and effective_alpn_mode != 2) {
        if (h1PoolTake(connect_host, port, h2ProxyHash(if (proxy) |*pv| pv else null), is_https)) |taken| {
            fd = taken.fd;
            tls_conn = taken.tls_conn;
            pooled_h1 = true;
        }
    }
    if (pooled_h1) {} else if (is_https) {
        const proxy_ptr: ?*const Proxy = if (proxy) |*proxy_value| proxy_value else null;
        const tls_rc = connectTlsAlpn(connect_host, port, proxy_ptr, &tls_conn, err, errcap, alpnTextForMode(effective_alpn_mode));
        if (tls_rc != abi.OK) {
            if_arena_destroy(arena);
            return tls_rc;
        }
    } else {
        const tcp_host: [*:0]const u8 = if (proxy) |proxy_value| proxy_value.host else connect_host;
        const tcp_port: c_int = if (proxy) |proxy_value| proxy_value.port else port;
        const tcp_rc = connectTcp(tcp_host, tcp_port, &fd, err, errcap);
        if (tcp_rc != abi.OK) {
            if (proxy != null) setErr(err, errcap, "failed to connect to proxy");
            if_arena_destroy(arena);
            return tcp_rc;
        }
    }
    var path: [*:0]const u8 = "/";
    if (parsed.path) |p| {
        if (p[0] != 0) path = p;
    }
    const alpn_selected = if (is_https) if_tls_alpn(tls_conn) else null;
    if (is_https and c.getenv("IF_TIMING") != null) _ = c.fprintf(@extern(*?*anyopaque, .{ .name = "stderr" }).*, "fetch host %s alpn %s\n", host, alpn_selected orelse "(null)");
    const use_h2 = if (is_https) (alpn_selected != null and c.strcmp(alpn_selected.?, "h2") == 0) else (proxy == null and envValue(&.{"IF_H2C"}) != null and ciEqSlice(envValue(&.{"IF_H2C"}).?, "1"));
    if (use_h2) {
        var h2_rc: c_int = abi.ERR_NETWORK;
        var h2_done = false;
        if (is_https) {
            if (http2.clientCreate(64 * 1024 * 1024)) |client| {
                if (h2SharedCreate(client, tls_conn)) |shared| {
                    h2SharedPoolPut(connect_host, port, h2ProxyHash(if (proxy) |*pv| pv else null), shared);
                    h2_rc = fetchHttp2Client(client, is_https, fd, tls_conn, host, port, default_port, path, parsed.query, url, cond_etag, cond_lm, req, out, err, errcap, shared);
                    h2SharedRelease(shared);
                    h2_done = true;
                } else {
                    h2_rc = fetchHttp2Client(client, is_https, fd, tls_conn, host, port, default_port, path, parsed.query, url, cond_etag, cond_lm, req, out, err, errcap, null);
                    http2.clientDestroy(client);
                    closeTransport(fd, tls_conn);
                    h2_done = true;
                }
            }
        }
        if (!h2_done) {
            h2_rc = fetchHttp2(is_https, fd, tls_conn, host, port, default_port, path, parsed.query, url, cond_etag, cond_lm, req, out, err, errcap);
            closeTransport(fd, tls_conn);
        }
        if (h2_rc != abi.OK and is_https and effective_alpn_mode == 0 and req.body_len == 0 and (ciEqZ(req.method, "GET") or ciEqZ(req.method, "HEAD")) and out.status == 0 and h2_rc != abi.ERR_OOM and h2_rc != abi.ERR_INVALID and !fetchCancelled() and !batchExpired() and !fetchDeadlineExpired() and fetchDeadlineRemainingMs(60000) > 1500) {
            responseReset(out);
            var fallback_opts = req.*;
            fallback_opts.alpn_mode = 1;
            if (slot_token) |tok| {
                hostSlotRelease(tok);
                slot_token = null;
            }
            if_arena_destroy(arena);
            return fetchOnce(url, out, err, errcap, cond_etag, cond_lm, &fallback_opts);
        }
        if_arena_destroy(arena);
        return h2_rc;
    }
    var dictionary_ad = DictionaryAdvertisement{};
    const use_dictionary = is_https and (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept-encoding") and !headersTextHasName(req.headers_text.?, "available-dictionary")) and selectCompressionDictionary(url, &dictionary_ad);
    var request: abi.Buf = undefined;
    if_buf_init(&request);
    defer if_buf_free(&request);
    if (!is_https and proxy != null) {
        _ = if_buf_appendf(&request, "%s http://%s", req.method, host);
        if (port != default_port) _ = if_buf_appendf(&request, ":%d", port);
        _ = if_buf_append_str(&request, path);
    } else {
        _ = if_buf_appendf(&request, "%s %s", req.method, path);
    }
    if (parsed.query) |query| {
        if (query[0] != 0) {
            _ = if_buf_append_char(&request, '?');
            _ = if_buf_append_str(&request, query);
        }
    }
    _ = if_buf_append_str(&request, " HTTP/1.1\r\nHost: ");
    _ = if_buf_append_str(&request, host);
    if (port != default_port) _ = if_buf_appendf(&request, ":%d", port);
    _ = if_buf_append_str(&request, "\r\nUser-Agent: ");
    _ = if_buf_append_str(&request, if_mobile_user_agent());
    _ = if_buf_append_str(&request, "\r\n");
    appendClientHints(&request, req.headers_text);
    appendSecFetch(&request, req.headers_text, true, host, port, is_https);
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept")) _ = if_buf_append_str(&request, "Accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8\r\n");
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept-language")) _ = if_buf_append_str(&request, "Accept-Language: ja,en-US;q=0.9,en;q=0.8\r\n");
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept-encoding")) _ = if_buf_append_str(&request, if (use_dictionary) "Accept-Encoding: gzip, deflate, br, zstd, dcb, dcz\r\n" else "Accept-Encoding: gzip, deflate, br, zstd\r\n");
    if (use_dictionary) {
        _ = if_buf_appendf(&request, "Available-Dictionary: %s\r\n", @as([*:0]const u8, @ptrCast(&dictionary_ad.available_buf)));
        if (dictionary_ad.has_id) _ = if_buf_appendf(&request, "Dictionary-ID: %s\r\n", @as([*:0]const u8, @ptrCast(&dictionary_ad.id_buf)));
    }
    if (!is_https) {
        if (proxy) |proxy_value| {
            if (proxy_value.auth) |auth| _ = if_buf_appendf(&request, "Proxy-Authorization: %s\r\n", auth);
            _ = if_buf_append_str(&request, "Proxy-Connection: close\r\n");
        }
    }
    if (!req.omit_cookies) appendCookieHeader(&request, host, path, is_https, req.method);
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "priority")) {
        _ = if_buf_appendf(&request, "Priority: %s\r\n", priorityValueFor(if (req.urgency <= 7) req.urgency else batchUrgency(url), req.incremental));
    }
    if (cond_etag) |etag| _ = if_buf_appendf(&request, "If-None-Match: %s\r\n", etag);
    if (cond_lm) |lm| _ = if_buf_appendf(&request, "If-Modified-Since: %s\r\n", lm);
    if (req.headers_text) |text| {
        var pos: usize = 0;
        while (text[pos] != 0) {
            const line_start = pos;
            while (text[pos] != 0 and text[pos] != '\n') pos += 1;
            var line_end = pos;
            if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
            if (text[pos] == '\n') pos += 1;
            if (line_end <= line_start) continue;
            _ = if_buf_append(&request, text + line_start, line_end - line_start);
            _ = if_buf_append_str(&request, "\r\n");
        }
    }
    if (req.body_len > 0 or ciEqZ(req.method, "POST") or ciEqZ(req.method, "PUT") or ciEqZ(req.method, "PATCH")) {
        _ = if_buf_appendf(&request, "Content-Length: %zu\r\n", req.body_len);
    }
    _ = if_buf_append_str(&request, if (!is_https and proxy != null) "Connection: close\r\n\r\n" else "Connection: keep-alive\r\n\r\n");
    const request_text: [*:0]const u8 = if_buf_cstr(&request) orelse "";
    var send_rc = if (is_https) sendAllTls(tls_conn, request_text, request.len) else sendAll(fd, request_text, request.len);
    if (send_rc != abi.OK and pooled_h1) {
        closeTransport(fd, tls_conn);
        fd = invalid_sock;
        tls_conn = null;
        pooled_h1 = false;
        var reconnect_rc: c_int = abi.OK;
        if (is_https) {
            const proxy_ptr2: ?*const Proxy = if (proxy) |*proxy_value| proxy_value else null;
            reconnect_rc = connectTlsAlpn(connect_host, port, proxy_ptr2, &tls_conn, err, errcap, alpnTextForMode(effective_alpn_mode));
        } else {
            reconnect_rc = connectTcp(connect_host, port, &fd, err, errcap);
        }
        if (reconnect_rc == abi.OK) {
            send_rc = if (is_https) sendAllTls(tls_conn, request_text, request.len) else sendAll(fd, request_text, request.len);
        } else {
            send_rc = reconnect_rc;
        }
    }
    if (send_rc == abi.OK and req.body_len > 0) {
        send_rc = if (is_https) sendAllTls(tls_conn, req.body.?, req.body_len) else sendAll(fd, req.body.?, req.body_len);
    }
    if (send_rc != abi.OK) {
        closeTransport(fd, tls_conn);
        if_arena_destroy(arena);
        setErr(err, errcap, "failed to send request");
        return send_rc;
    }
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    var resp_complete = false;
    var tracker = ResponseTracker{};
    var empty_retried = false;
    var pooled_first_byte_deadline: i64 = if (pooled_h1 and (ciEqZ(req.method, "GET") or ciEqZ(req.method, "HEAD"))) nowMonoMsNet() + 3000 else 0;
    while (true) {
        if (fetchDeadlineExpired()) {
            if (c.getenv("IF_TIMING") != null) _ = c.fprintf(@extern(*?*anyopaque, .{ .name = "stderr" }).*, "fetch timeout raw=%zu complete=%d chunked=%d\n", raw.len, @as(c_int, @intFromBool(tracker.complete)), @as(c_int, @intFromBool(tracker.chunked)));
            if (tracker.header_end != null and raw.len > tracker.header_end.? + 1024) break;
            if_buf_free(&raw);
            closeTransport(fd, tls_conn);
            if_arena_destroy(arena);
            setErr(err, errcap, "response timed out");
            return abi.ERR_NETWORK;
        }
        if (pooled_h1 and !empty_retried and raw.len == 0 and pooled_first_byte_deadline != 0 and nowMonoMsNet() >= pooled_first_byte_deadline and !fetchCancelled() and !batchExpired()) {
            empty_retried = true;
            pooled_h1 = false;
            pooled_first_byte_deadline = 0;
            closeTransport(fd, tls_conn);
            fd = invalid_sock;
            tls_conn = null;
            var reconnect_rc: c_int = abi.OK;
            if (is_https) {
                const proxy_ptr4: ?*const Proxy = if (proxy) |*proxy_value| proxy_value else null;
                reconnect_rc = connectTlsAlpn(connect_host, port, proxy_ptr4, &tls_conn, err, errcap, alpnTextForMode(effective_alpn_mode));
            } else {
                reconnect_rc = connectTcp(connect_host, port, &fd, err, errcap);
            }
            if (reconnect_rc == abi.OK) {
                var resend_rc = if (is_https) sendAllTls(tls_conn, request_text, request.len) else sendAll(fd, request_text, request.len);
                if (resend_rc == abi.OK and req.body_len > 0) {
                    resend_rc = if (is_https) sendAllTls(tls_conn, req.body.?, req.body_len) else sendAll(fd, req.body.?, req.body_len);
                }
                if (resend_rc == abi.OK) continue;
            }
            if_buf_free(&raw);
            closeTransport(fd, tls_conn);
            if_arena_destroy(arena);
            setErr(err, errcap, "failed to receive response");
            return abi.ERR_NETWORK;
        }
        var chunk: [16384]u8 = undefined;
        if (fetch_cancel_flag != null or fetch_deadline_hard or (pooled_first_byte_deadline != 0 and raw.len == 0)) {
            if (is_https) {
                if_tls_set_recv_timeout(tls_conn, 250);
            } else {
                sockSetRecvTimeoutMs(fd, 250);
            }
        }
        cancelSockArm(is_https, fd, tls_conn);
        const n = if (is_https) if_tls_read(tls_conn, &chunk, chunk.len) else recv(fd, &chunk, chunk.len, 0);
        cancelSockDisarm();
        if ((n <= 0) and n != -2 and (n == 0 or is_https or !isRecvTimeoutNet()) and !empty_retried and raw.len == 0 and req.body_len == 0 and (ciEqZ(req.method, "GET") or ciEqZ(req.method, "HEAD")) and !fetchCancelled() and !batchExpired() and !fetchDeadlineExpired()) {
            empty_retried = true;
            pooled_h1 = false;
            var backoff_ts: abi.c.Timespec = .{ .sec = 0, .nsec = 200000000 };
            _ = nanosleep(&backoff_ts, null);
            closeTransport(fd, tls_conn);
            fd = invalid_sock;
            tls_conn = null;
            var reconnect_rc: c_int = abi.OK;
            if (is_https) {
                const proxy_ptr3: ?*const Proxy = if (proxy) |*proxy_value| proxy_value else null;
                reconnect_rc = connectTlsAlpn(connect_host, port, proxy_ptr3, &tls_conn, err, errcap, alpnTextForMode(effective_alpn_mode));
            } else {
                reconnect_rc = connectTcp(connect_host, port, &fd, err, errcap);
            }
            if (reconnect_rc == abi.OK) {
                var resend_rc = if (is_https) sendAllTls(tls_conn, request_text, request.len) else sendAll(fd, request_text, request.len);
                if (resend_rc == abi.OK and req.body_len > 0) {
                    resend_rc = if (is_https) sendAllTls(tls_conn, req.body.?, req.body_len) else sendAll(fd, req.body.?, req.body_len);
                }
                if (resend_rc == abi.OK) continue;
            }
            if_buf_free(&raw);
            closeTransport(fd, tls_conn);
            if_arena_destroy(arena);
            setErr(err, errcap, "failed to receive response");
            return abi.ERR_NETWORK;
        }
        if (n == -2 and is_https) continue;
        if (n < 0) {
            if (!is_https and (isInterrupted() or isRecvTimeoutNet())) continue;
            if (tracker.complete) { resp_complete = true; break; }
            if_buf_free(&raw);
            closeTransport(fd, tls_conn);
            if_arena_destroy(arena);
            setErr(err, errcap, "failed to receive response");
            return if (is_https) ERR_TLS else abi.ERR_NETWORK;
        }
        if (n == 0) break;
        const got: usize = @intCast(n);
        fetchDeadlineProgress(got);
        if (raw.len + got > 64 * 1024 * 1024) {
            if_buf_free(&raw);
            closeTransport(fd, tls_conn);
            if_arena_destroy(arena);
            setErr(err, errcap, "response too large");
            return abi.ERR_NETWORK;
        }
        if (if_buf_append(&raw, &chunk, got) != abi.OK) {
            if_buf_free(&raw);
            closeTransport(fd, tls_conn);
            if_arena_destroy(arena);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        }
        if (raw.data) |raw_ptr| {
            tracker.update(raw_ptr, raw.len, ciEqZ(req.method, "HEAD"));
            if (tracker.interim_end) |interim| {
                const remaining = raw.len - interim;
                if (remaining > 0) _ = c.memmove(raw.data.?, raw.data.? + interim, remaining);
                raw.len = remaining;
                tracker = .{};
                if (raw.len > 0) tracker.update(raw.data.?, raw.len, ciEqZ(req.method, "HEAD"));
            }
            if (tracker.invalid) {
                if_buf_free(&raw);
                closeTransport(fd, tls_conn);
                if_arena_destroy(arena);
                setErr(err, errcap, "invalid HTTP response framing");
                return abi.ERR_PARSE;
            }
            if (tracker.complete) { resp_complete = true; break; }
        }
    }
    if (resp_complete and tracker.reusable and raw.data != null and !headerHasConnectionClose(raw.data.?, raw.len) and (is_https or proxy == null)) {
        h1PoolPut(connect_host, port, h2ProxyHash(if (proxy) |*pv| pv else null), is_https, fd, tls_conn);
    } else {
        closeTransport(fd, tls_conn);
    }
    if (raw.len == 0) {
        if_buf_free(&raw);
        if_arena_destroy(arena);
        setErr(err, errcap, "empty response: server closed the connection without sending a response");
        return abi.ERR_NETWORK;
    }
    const raw_data: [*]const u8 = if (raw.data) |d| d else "";
    const rc = if_http_parse_response(out, raw_data, raw.len, err, errcap);
    if_buf_free(&raw);
    if (rc == abi.OK) {
        if (!req.omit_cookies) storeResponseCookies(host, is_https, path, out);
        observeSecurityHeaders(is_https, host, port, out);
        c.free(out.final_url);
        out.final_url = abi.dupeZ(url);
        if (out.final_url == null) {
            if_arena_destroy(arena);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        }
        maybeStoreCompressionDictionary(url, out);
    }
    if_arena_destroy(arena);
    return rc;
}

fn schemeOf(url: [*:0]const u8) []const u8 {
    const text = abi.sliceZ(url);
    var i: usize = 0;
    while (i < text.len) : (i += 1) {
        const ch = text[i];
        if (ch == ':') return text[0..i];
        if (!((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '+' or ch == '-' or ch == '.')) return "";
    }
    return "";
}
fn specialResponseStatus(url: [*:0]const u8, status: c_int, mime: []const u8, body: *abi.Buf, out: *abi.HttpResponse) c_int {
    const arena = if_arena_new(4096) orelse return abi.ERR_OOM;
    const headers_raw = if_arena_alloc(arena, @sizeOf(abi.HttpHeader), @alignOf(abi.HttpHeader)) orelse {
        if_arena_destroy(arena);
        return abi.ERR_OOM;
    };
    const headers: [*]abi.HttpHeader = @ptrCast(@alignCast(headers_raw));
    headers[0].name = if_arena_strndup(arena, "content-type", 12);
    headers[0].value = if_arena_strndup(arena, mime.ptr, mime.len);
    if (headers[0].name == null or headers[0].value == null) {
        if_arena_destroy(arena);
        return abi.ERR_OOM;
    }
    out.status = status;
    out.headers = headers;
    out.header_len = 1;
    out.body = body.*;
    body.data = null;
    body.len = 0;
    body.cap = 0;
    out.final_url = abi.dupeZ(url);
    out.arena = arena;
    return abi.OK;
}
fn torEnvEnabled() bool {
    if (envValue(&.{"IF_TOR"})) |value| {
        if (ciEqSlice(value, "1") or ciEqSlice(value, "true") or ciEqSlice(value, "on")) return true;
    }
    return false;
}
fn torRouteWanted(url: [*:0]const u8) bool {
    if (torEnvEnabled()) return true;
    const text = abi.sliceZ(url);
    var sep: ?usize = null;
    if (text.len >= 3) {
        var i: usize = 0;
        while (i + 2 < text.len) : (i += 1) {
            if (text[i] == ':' and text[i + 1] == '/' and text[i + 2] == '/') {
                sep = i;
                break;
            }
        }
    }
    const sep_at = sep orelse return false;
    var authority = text[sep_at + 3 ..];
    var end: usize = authority.len;
    for (authority, 0..) |ch, i| {
        if (ch == '/' or ch == '?' or ch == '#') {
            end = i;
            break;
        }
    }
    authority = authority[0..end];
    var scan: usize = authority.len;
    while (scan > 0) {
        scan -= 1;
        if (authority[scan] == '@') {
            authority = authority[scan + 1 ..];
            break;
        }
    }
    if (authority.len > 0 and authority[0] == '[') return false;
    scan = authority.len;
    while (scan > 0) {
        scan -= 1;
        if (authority[scan] == ':') {
            authority = authority[0..scan];
            break;
        }
    }
    if (authority.len > 0 and authority[authority.len - 1] == '.') authority = authority[0 .. authority.len - 1];
    return authority.len > 6 and ciEqSlice(authority[authority.len - 6 ..], ".onion");
}
fn fetchSpecialScheme(url: [*:0]const u8, out: *abi.HttpResponse, err: ?[*]u8, errcap: usize) ?c_int {
    const scheme = schemeOf(url);
    if (scheme.len == 0) return null;
    var status: c_int = 200;
    if (ciEqSlice(scheme, "http") or ciEqSlice(scheme, "https")) {
        if (!torRouteWanted(url)) return null;
        var tbody: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
        if_buf_init(&tbody);
        defer if_buf_free(&tbody);
        const trc = if_tor_fetch(url, &status, &tbody, err, errcap);
        if (trc != abi.OK) return trc;
        if (status == 0) status = 200;
        const tmime = abi.sliceZ(if_tor_last_content_type());
        return specialResponseStatus(url, status, if (tmime.len > 0) tmime else "text/html; charset=utf-8", &tbody, out);
    }
    if (torEnvEnabled() and (ciEqSlice(scheme, "ftp") or ciEqSlice(scheme, "ftps") or ciEqSlice(scheme, "file"))) {
        setErr(err, errcap, "tor: scheme blocked (fail-closed)");
        return abi.ERR_UNSUPPORTED;
    }
    var mime: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    var body: abi.Buf = .{ .data = null, .len = 0, .cap = 0 };
    if_buf_init(&mime);
    if_buf_init(&body);
    defer if_buf_free(&mime);
    defer if_buf_free(&body);
    var rc: c_int = abi.ERR_UNSUPPORTED;
    var mime_text: []const u8 = "application/octet-stream";
    if (ciEqSlice(scheme, "ftp") or ciEqSlice(scheme, "ftps")) {
        rc = if_ftp_fetch(url, &mime, &body, err, errcap);
    } else if (ciEqSlice(scheme, "data")) {
        rc = if_data_url_parse(url, &mime, &body);
    } else if (ciEqSlice(scheme, "blob")) {
        rc = if_blob_resolve(url, &mime, &body);
    } else if (ciEqSlice(scheme, "file")) {
        if (req_ctx_special_gate_block) {
            setErr(err, errcap, "file scheme blocked for page-initiated request");
            return abi.ERR_INVALID;
        }
        rc = if_file_url_read(url, &mime, &body);
    } else if (ciEqSlice(scheme, "about")) {
        rc = if_about_page(url, &body);
        mime_text = "text/html; charset=utf-8";
    } else if (ciEqSlice(scheme, "view-source")) {
        if (req_ctx_special_gate_block) {
            setErr(err, errcap, "view-source scheme blocked for page-initiated request");
            return abi.ERR_INVALID;
        }
        const inner = abi.sliceZ(url)[scheme.len + 1 ..];
        const inner_z = abi.dupeZN(inner.ptr, inner.len) orelse return abi.ERR_OOM;
        defer c.free(inner_z);
        var inner_resp: abi.HttpResponse = .{ .status = 0, .headers = null, .header_len = 0, .body = .{ .data = null, .len = 0, .cap = 0 }, .final_url = null, .arena = null };
        const irc = if_http_get(inner_z, 5, &inner_resp, err, errcap);
        if (irc != abi.OK) {
            if_http_response_free(&inner_resp);
            return irc;
        }
        rc = if_view_source_wrap(inner_z, inner_resp.body.data, inner_resp.body.len, &body);
        if_http_response_free(&inner_resp);
        mime_text = "text/html; charset=utf-8";
    } else {
        setErr(err, errcap, "unsupported scheme");
        return abi.ERR_UNSUPPORTED;
    }
    if (rc != abi.OK) {
        if (err != null and errcap > 0 and err.?[0] == 0) setErr(err, errcap, "scheme fetch failed");
        return rc;
    }
    if (mime.len > 0 and mime.data != null) mime_text = mime.data.?[0..mime.len];
    return specialResponseStatus(url, status, mime_text, &body, out);
}

export fn if_http_get(url: ?[*:0]const u8, max_redirects_in: c_int, out: ?*abi.HttpResponse, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const url_ptr = url orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    const out_ptr = out orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    const prev_deadline = fetchDeadlineBegin();
    defer fetch_deadline_ms = prev_deadline;
    if (fetchSpecialScheme(url_ptr, out_ptr, err, errcap)) |src| return src;
    var max_redirects = max_redirects_in;
    if (max_redirects < 0) max_redirects = 0;
    if (max_redirects > 20) max_redirects = 20;
    var current: [*:0]u8 = abi.dupeZ(url_ptr) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    var followed: c_int = 0;
    while (true) {
        if (hstsUpgradeUrl(current)) |upgraded| {
            c.free(current);
            current = upgraded;
        }
        if (torRouteWanted(current)) {
            const trc = fetchSpecialScheme(current, out_ptr, err, errcap);
            c.free(current);
            if (trc) |rc2| return rc2;
            setErr(err, errcap, "tor: direct connection blocked (fail-closed)");
            return abi.ERR_UNSUPPORTED;
        }
        var rc = fetchWithCache(current, out_ptr, err, errcap);
        if ((rc == abi.ERR_NETWORK or rc == abi.ERR_PARSE or rc == ERR_TLS) and !fetchCancelled()) {
            if (fetchDeadlineExpired() and batch_deadline_ms == 0 and !fetch_deadline_hard) fetch_deadline_ms = nowMonoMsNet() + 15000;
            responseReset(out_ptr);
            var retry_opts = reqCtxOpts("GET", "Accept-Encoding: gzip\r\n", null, 0);
            rc = fetchOnce(current, out_ptr, err, errcap, null, null, &retry_opts);
            if (rc != abi.OK) {
                c.free(current);
                return rc;
            }
        }
        const is_redirect = out_ptr.status == 301 or out_ptr.status == 302 or out_ptr.status == 303 or out_ptr.status == 307 or out_ptr.status == 308;
        const location = if_http_header(out_ptr, "location");
        const loc = location orelse {
            c.free(current);
            return abi.OK;
        };
        if (!is_redirect or loc[0] == 0 or followed >= max_redirects) {
            c.free(current);
            return abi.OK;
        }
        const arena = if_arena_new(4096) orelse {
            c.free(current);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
        var next: ?[*:0]u8 = null;
        const resolve_rc = if_url_resolve(arena, current, loc, &next);
        if (resolve_rc != abi.OK or next == null) {
            if_arena_destroy(arena);
            c.free(current);
            setErr(err, errcap, "failed to resolve redirect Location");
            return abi.ERR_PARSE;
        }
        const next_copy = abi.dupeZ(next orelse "");
        if_arena_destroy(arena);
        const next_ptr = next_copy orelse {
            c.free(current);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
        c.free(current);
        current = next_ptr;
        followed += 1;
    }
}

fn headersCacheable(text: ?[*:0]const u8) bool {
    const t = text orelse return true;
    const s = abi.sliceZ(t);
    var pos: usize = 0;
    while (pos < s.len) {
        var end = pos;
        while (end < s.len and s[end] != '\n') end += 1;
        var line = s[pos..end];
        if (line.len > 0 and line[line.len - 1] == '\r') line = line[0 .. line.len - 1];
        pos = end + 1;
        if (line.len == 0) continue;
        var colon: ?usize = null;
        for (line, 0..) |ch, i| {
            if (ch == ':') {
                colon = i;
                break;
            }
        }
        const ci = colon orelse return false;
        var name = line[0..ci];
        while (name.len > 0 and (name[name.len - 1] == ' ' or name[name.len - 1] == '\t')) name = name[0 .. name.len - 1];
        const allowed = ciEqSlice(name, "accept") or ciEqSlice(name, "accept-language") or ciEqSlice(name, "accept-encoding") or ciEqSlice(name, "upgrade-insecure-requests") or ciEqSlice(name, "user-agent") or ciEqSlice(name, "priority") or ciEqSlice(name, "cache-control") or ciEqSlice(name, "pragma") or ciEqSlice(name, "sec-fetch-dest") or ciEqSlice(name, "sec-fetch-mode") or ciEqSlice(name, "sec-fetch-site") or ciEqSlice(name, "sec-fetch-user") or ciEqSlice(name, "sec-ch-ua") or ciEqSlice(name, "sec-ch-ua-mobile") or ciEqSlice(name, "sec-ch-ua-platform");
        if (!allowed) return false;
    }
    return true;
}
pub const IF_HTTP_FLAG_OMIT_COOKIES: u32 = 1;
pub const IF_HTTP_FLAG_REQUIRE_HTTPS: u32 = 2;
export fn if_http_request(url: ?[*:0]const u8, method: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, max_redirects_in: c_int, out: ?*abi.HttpResponse, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return if_http_request_ex(url, method, headers_text, body, body_len, max_redirects_in, out, err, errcap, 0);
}
export fn if_http_request_ex(url: ?[*:0]const u8, method: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, max_redirects_in: c_int, out: ?*abi.HttpResponse, err: ?[*]u8, errcap: usize, flags: u32) callconv(.c) c_int {
    const url_ptr = url orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    const out_ptr = out orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    var opts = reqCtxOpts(method orelse "GET", headers_text, body, body_len);
    opts.omit_cookies = flags & IF_HTTP_FLAG_OMIT_COOKIES != 0;
    opts.require_https = flags & IF_HTTP_FLAG_REQUIRE_HTTPS != 0;
    if (!validRequestOpts(&opts)) {
        setErr(err, errcap, "invalid method or headers");
        return abi.ERR_INVALID;
    }
    const saved_auth = req_ctx_has_authorization;
    const saved_cache_mode = req_ctx_cache_mode;
    reqCtxApplyHeaders(headers_text);
    defer {
        req_ctx_has_authorization = saved_auth;
        req_ctx_cache_mode = saved_cache_mode;
    }
    if (flags == 0 and ciEqZ(opts.method, "GET") and opts.body_len == 0 and headersCacheable(opts.headers_text)) {
        const saved_cache_headers = req_ctx_cache_headers;
        req_ctx_cache_headers = opts.headers_text;
        defer req_ctx_cache_headers = saved_cache_headers;
        return if_http_get(url_ptr, max_redirects_in, out_ptr, err, errcap);
    }
    if (torRouteWanted(url_ptr)) {
        setErr(err, errcap, "tor: non-GET or custom-header request blocked (fail-closed)");
        return abi.ERR_UNSUPPORTED;
    }
    const prev_deadline = fetchDeadlineBegin();
    defer fetch_deadline_ms = prev_deadline;
    var owned_headers: ?[*:0]u8 = null;
    defer c.free(owned_headers);
    var max_redirects = max_redirects_in;
    if (max_redirects < 0) max_redirects = 0;
    if (max_redirects > 20) max_redirects = 20;
    var current: [*:0]u8 = abi.dupeZ(url_ptr) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    var followed: c_int = 0;
    while (true) {
        if (hstsUpgradeUrl(current)) |upgraded| {
            c.free(current);
            current = upgraded;
        }
        if (opts.require_https and c.strncasecmp(current, "https://", 8) != 0) {
            c.free(current);
            setErr(err, errcap, "https required");
            return abi.ERR_INVALID;
        }
        if (torRouteWanted(current)) {
            c.free(current);
            setErr(err, errcap, "tor: direct connection blocked (fail-closed)");
            return abi.ERR_UNSUPPORTED;
        }
        var rc = fetchOnce(current, out_ptr, err, errcap, null, null, &opts);
        if ((rc == abi.ERR_NETWORK or rc == abi.ERR_PARSE or rc == ERR_TLS) and !fetchCancelled() and (ciEqZ(opts.method, "GET") or ciEqZ(opts.method, "HEAD")) and opts.body_len == 0) {
            if (fetchDeadlineExpired() and batch_deadline_ms == 0 and !fetch_deadline_hard) fetch_deadline_ms = nowMonoMsNet() + 15000;
            responseReset(out_ptr);
            const retry_opts = opts;
            rc = fetchOnce(current, out_ptr, err, errcap, null, null, &retry_opts);
        }
        if (rc != abi.OK) {
            c.free(current);
            return rc;
        }
        const is_redirect = out_ptr.status == 301 or out_ptr.status == 302 or out_ptr.status == 303 or out_ptr.status == 307 or out_ptr.status == 308;
        const location = if_http_header(out_ptr, "location");
        const loc = location orelse {
            c.free(current);
            return abi.OK;
        };
        if (!is_redirect or loc[0] == 0 or followed >= max_redirects) {
            c.free(current);
            return abi.OK;
        }
        const method_converted = out_ptr.status == 303 or ((out_ptr.status == 301 or out_ptr.status == 302) and ciEqZ(opts.method, "POST"));
        if (method_converted) {
            opts.method = "GET";
            opts.body = null;
            opts.body_len = 0;
        }
        const arena = if_arena_new(4096) orelse {
            c.free(current);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
        var next: ?[*:0]u8 = null;
        const resolve_rc = if_url_resolve(arena, current, loc, &next);
        if (resolve_rc != abi.OK or next == null) {
            if_arena_destroy(arena);
            c.free(current);
            setErr(err, errcap, "failed to resolve redirect Location");
            return abi.ERR_PARSE;
        }
        const next_copy = abi.dupeZ(next orelse "");
        if_arena_destroy(arena);
        const next_ptr = next_copy orelse {
            c.free(current);
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
        opts.headers_text = redirectStripHeaders(current, next_ptr, method_converted, opts.headers_text, &owned_headers);
        c.free(current);
        current = next_ptr;
        followed += 1;
        responseReset(out_ptr);
    }
}

fn parseU64Text(s: []const u8, pos: *usize) ?u64 {
    var v: u64 = 0;
    var any = false;
    while (pos.* < s.len and s[pos.*] >= '0' and s[pos.*] <= '9') {
        const digit: u64 = s[pos.*] - '0';
        if (v > (18446744073709551615 - digit) / 10) return null;
        v = v * 10 + digit;
        any = true;
        pos.* += 1;
    }
    return if (any) v else null;
}
export fn if_http_range_header(start: u64, end_exclusive: i64, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const buf = out orelse return abi.ERR_INVALID;
    if (end_exclusive >= 0 and @as(u64, @intCast(end_exclusive)) <= start) return abi.ERR_INVALID;
    var tmp: [96]u8 = undefined;
    const n = if (end_exclusive < 0)
        c.snprintf(&tmp, tmp.len, "Range: bytes=%llu-\r\n", @as(c_ulonglong, start))
    else
        c.snprintf(&tmp, tmp.len, "Range: bytes=%llu-%llu\r\n", @as(c_ulonglong, start), @as(c_ulonglong, @as(u64, @intCast(end_exclusive)) - 1));
    if (n < 0) return abi.ERR_INVALID;
    const need: usize = @intCast(n);
    if (out_len) |v| v.* = need;
    if (out_cap <= need) return abi.ERR_INVALID;
    _ = c.memcpy(buf, &tmp, need + 1);
    return abi.OK;
}
export fn if_http_parse_content_range(value: ?[*:0]const u8, start_out: ?*u64, end_exclusive_out: ?*u64, total_out: ?*i64) callconv(.c) c_int {
    const v = value orelse return abi.ERR_INVALID;
    const s = v[0..c.strlen(v)];
    var pos: usize = 0;
    while (pos < s.len and (s[pos] == ' ' or s[pos] == '\t')) pos += 1;
    if (pos + 5 > s.len or !ciEqSlice(s[pos .. pos + 5], "bytes")) return abi.ERR_PARSE;
    pos += 5;
    while (pos < s.len and (s[pos] == ' ' or s[pos] == '\t')) pos += 1;
    var start: u64 = 0;
    var end_exclusive: u64 = 0;
    var have_range = false;
    if (pos < s.len and s[pos] == '*') {
        pos += 1;
    } else {
        start = parseU64Text(s, &pos) orelse return abi.ERR_PARSE;
        if (pos >= s.len or s[pos] != '-') return abi.ERR_PARSE;
        pos += 1;
        const last = parseU64Text(s, &pos) orelse return abi.ERR_PARSE;
        if (last < start or last == 18446744073709551615) return abi.ERR_PARSE;
        end_exclusive = last + 1;
        have_range = true;
    }
    if (pos >= s.len or s[pos] != '/') return abi.ERR_PARSE;
    pos += 1;
    var total: i64 = -1;
    if (pos < s.len and s[pos] == '*') {
        pos += 1;
    } else {
        const t = parseU64Text(s, &pos) orelse return abi.ERR_PARSE;
        if (t > 9223372036854775807) return abi.ERR_PARSE;
        total = @intCast(t);
        if (have_range and end_exclusive > t) return abi.ERR_PARSE;
    }
    while (pos < s.len and (s[pos] == ' ' or s[pos] == '\t')) pos += 1;
    if (pos != s.len) return abi.ERR_PARSE;
    if (start_out) |o| o.* = start;
    if (end_exclusive_out) |o| o.* = end_exclusive;
    if (total_out) |o| o.* = total;
    return if (have_range) abi.OK else abi.ERR_NOT_FOUND;
}
export fn if_http_get_range(url: ?[*:0]const u8, start: u64, end_exclusive: i64, max_redirects: c_int, out: ?*abi.HttpResponse, total_out: ?*i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out_ptr = out orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    var header: [96]u8 = undefined;
    var header_len: usize = 0;
    const hrc = if_http_range_header(start, end_exclusive, &header, header.len, &header_len);
    if (hrc != abi.OK) {
        setErr(err, errcap, "invalid range");
        return hrc;
    }
    if (total_out) |v| v.* = -1;
    const rc = if_http_request(url, "GET", @ptrCast(&header), null, 0, max_redirects, out_ptr, err, errcap);
    if (rc != abi.OK) return rc;
    if (out_ptr.status == 416) {
        if (if_http_header(out_ptr, "content-range")) |cr| {
            var s0: u64 = 0;
            var e0: u64 = 0;
            var total: i64 = -1;
            _ = if_http_parse_content_range(cr, &s0, &e0, &total);
            if (total_out) |v| v.* = total;
        }
        if_http_response_free(out_ptr);
        setErr(err, errcap, "range not satisfiable");
        return abi.ERR_NOT_FOUND;
    }
    if (out_ptr.status != 206) {
        const status = out_ptr.status;
        if_http_response_free(out_ptr);
        setErr(err, errcap, if (status == 200) "server ignored Range" else "unexpected status for range request");
        return abi.ERR_UNSUPPORTED;
    }
    const cr = if_http_header(out_ptr, "content-range") orelse {
        if_http_response_free(out_ptr);
        setErr(err, errcap, "missing Content-Range");
        return abi.ERR_PARSE;
    };
    var got_start: u64 = 0;
    var got_end: u64 = 0;
    var total: i64 = -1;
    if (if_http_parse_content_range(cr, &got_start, &got_end, &total) != abi.OK or got_start != start or got_end - got_start != out_ptr.body.len or (end_exclusive >= 0 and got_end > @as(u64, @intCast(end_exclusive)))) {
        if_http_response_free(out_ptr);
        setErr(err, errcap, "Content-Range mismatch");
        return abi.ERR_PARSE;
    }
    if (if_http_header(out_ptr, "content-length")) |cl| {
        const cl_text = abi.sliceZ(cl);
        var cl_val: u64 = 0;
        var cl_ok = cl_text.len > 0;
        for (cl_text) |ch| {
            if (ch < '0' or ch > '9') { cl_ok = false; break; }
            if (cl_val > 1844674407370955161) { cl_ok = false; break; }
            cl_val = cl_val * 10 + (ch - '0');
        }
        if (!cl_ok or cl_val != got_end - got_start) {
            if_http_response_free(out_ptr);
            setErr(err, errcap, "Content-Range length mismatch");
            return abi.ERR_PARSE;
        }
    }
    if (total_out) |v| v.* = total;
    return abi.OK;
}

pub const StreamConfig = extern struct {
    max_header_bytes: usize = 0,
    max_body_bytes: u64 = 0,
    max_chunk_bytes: usize = 0,
    recv_bytes: usize = 0,
    max_buffered_bytes: usize = 0,
    flags: u32 = 0,
    reserved: u32 = 0,
};
pub const STREAM_DECODE_CONTENT: u32 = 1;
pub const STREAM_NO_BODY: u32 = 2;
pub const STREAM_ALLOW_BUFFERED_ENCODING: u32 = 4;
pub const StreamHeadersFn = *const fn (?*anyopaque, c_int, [*:0]const u8, usize) callconv(.c) c_int;
pub const StreamDataFn = *const fn (?*anyopaque, [*]const u8, usize) callconv(.c) c_int;

const StreamCfg = struct {
    max_header: usize = 65536,
    max_body: u64 = 0,
    max_chunk: usize = 16384,
    recv_bytes: usize = 16384,
    max_buffered: usize = 64 * 1024 * 1024,
    flags: u32 = 0,
};
fn normalizeStreamConfig(in: ?*const StreamConfig) StreamCfg {
    var cfg = StreamCfg{};
    const src = in orelse return cfg;
    if (src.max_header_bytes > 0) cfg.max_header = @min(src.max_header_bytes, 16 * 1024 * 1024);
    cfg.max_body = src.max_body_bytes;
    if (src.max_chunk_bytes > 0) cfg.max_chunk = @min(src.max_chunk_bytes, 1024 * 1024);
    if (src.recv_bytes > 0) cfg.recv_bytes = @min(src.recv_bytes, 1024 * 1024);
    if (src.max_buffered_bytes > 0) cfg.max_buffered = src.max_buffered_bytes;
    cfg.flags = src.flags;
    return cfg;
}

const crc32_table: [256]u32 = blk: {
    @setEvalBranchQuota(100000);
    var table: [256]u32 = undefined;
    for (0..256) |i| {
        var crc: u32 = @intCast(i);
        for (0..8) |_| {
            crc = if (crc & 1 != 0) 0xedb88320 ^ (crc >> 1) else crc >> 1;
        }
        table[i] = crc;
    }
    break :blk table;
};

const Huff = struct {
    counts: [16]u16 = @splat(0),
    symbols: [320]u16 = @splat(0),
    total: usize = 0,
    fn build(self: *Huff, lengths: [*]const u8, n: usize) bool {
        self.counts = @splat(0);
        self.total = 0;
        for (0..n) |i| {
            if (lengths[i] > 15) return false;
            if (lengths[i] > 0) {
                self.counts[lengths[i]] += 1;
                self.total += 1;
            }
        }
        if (self.total == 0) return true;
        var left: i32 = 1;
        for (1..16) |len| {
            left <<= 1;
            left -= self.counts[len];
            if (left < 0) return false;
        }
        if (left > 0 and self.total != 1) return false;
        var offsets: [16]usize = @splat(0);
        for (1..15) |len| offsets[len + 1] = offsets[len] + self.counts[len];
        for (0..n) |i| {
            if (lengths[i] > 0) {
                self.symbols[offsets[lengths[i]]] = @intCast(i);
                offsets[lengths[i]] += 1;
            }
        }
        return true;
    }
};

const inflate_len_base = [29]u16{ 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 };
const inflate_len_extra = [29]u5{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
const inflate_dist_base = [30]u16{ 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
const inflate_dist_extra = [30]u5{ 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 };
const inflate_cl_order = [19]u8{ 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };

const DecoderKind = enum { identity, gzip, zlib, deflate_auto, brotli, zstd, dcb, dcz };
const InflateState = enum {
    gz_head,
    zl_head,
    deflate_detect,
    block_head,
    stored_head,
    stored_copy,
    dyn_head,
    dyn_cl,
    dyn_lengths,
    dyn_repeat,
    data_lit,
    data_len_extra,
    data_dist,
    data_dist_extra,
    data_copy,
    gz_trailer,
    zl_trailer,
    done,
};

const BodyDecoder = struct {
    kind: DecoderKind = .identity,
    cfg: StreamCfg = .{},
    on_data: ?StreamDataFn = null,
    ctx: ?*anyopaque = null,
    token_buf: [16]u8 = @splat(0),
    token_len: usize = 0,
    in_buf: ?[*]u8 = null,
    in_len: usize = 0,
    in_cap: usize = 0,
    in_pos: usize = 0,
    prefix: [2]u8 = @splat(0),
    prefix_len: usize = 0,
    prefix_pos: usize = 0,
    out_buf: ?[*]u8 = null,
    out_len: usize = 0,
    out_paused: bool = false,
    total_in: u64 = 0,
    total_out: u64 = 0,
    eof: bool = false,
    finished: bool = false,
    err_code: c_int = 0,
    state: InflateState = .done,
    bitbuf: u64 = 0,
    bitcnt: u32 = 0,
    bfinal: bool = false,
    gz_step: usize = 0,
    gz_flags: u8 = 0,
    gz_extra: usize = 0,
    gz_members: usize = 0,
    member_out: u64 = 0,
    crc: u32 = 0xffffffff,
    adler_a: u32 = 1,
    adler_b: u32 = 0,
    trailer: [8]u8 = @splat(0),
    trailer_len: usize = 0,
    detect: [2]u8 = @splat(0),
    detect_len: usize = 0,
    stored_remaining: usize = 0,
    stored_head_buf: [4]u8 = @splat(0),
    stored_head_len: usize = 0,
    hlit: usize = 0,
    hdist: usize = 0,
    hclen: usize = 0,
    cl_lengths: [19]u8 = @splat(0),
    cl_idx: usize = 0,
    lengths: [320]u8 = @splat(0),
    lengths_idx: usize = 0,
    repeat_sym: u16 = 0,
    lit_tree: Huff = .{},
    dist_tree: Huff = .{},
    cl_tree: Huff = .{},
    h_code: i32 = 0,
    h_first: i32 = 0,
    h_index: i32 = 0,
    h_len: usize = 1,
    len_sym: u16 = 0,
    copy_length: usize = 0,
    copy_dist: usize = 0,
    copy_remaining: usize = 0,
    history: [32768]u8 = @splat(0),
    hist_pos: usize = 0,
    next: ?*BodyDecoder = null,
    is_final: bool = true,
    dict_header: [40]u8 = @splat(0),
    dict_header_len: usize = 0,
    dict_header_need: usize = 0,
    dict_copy: ?[*]u8 = null,
    dict_copy_len: usize = 0,
    worker_started: bool = false,
    worker_thread: usize = 0,
    worker_handle: ?*anyopaque = null,
    q_lock: i32 = 0,
    q_in: ?[*]u8 = null,
    q_in_len: usize = 0,
    q_out: ?[*]u8 = null,
    q_out_len: usize = 0,
    q_cap: usize = 0,
    q_eof: bool = false,
    q_abort: bool = false,
    q_done: bool = false,
    q_waiting: bool = false,
    q_result: compress.StreamResult = .invalid,

    fn deinit(self: *BodyDecoder) void {
        if (self.worker_started) {
            self.qLock();
            self.q_abort = true;
            self.qUnlock();
            if (builtin.os.tag == .windows) {
                if (self.worker_handle) |handle| {
                    _ = WaitForSingleObject(handle, 0xffffffff);
                    _ = CloseHandle(handle);
                }
            } else {
                var retval: ?*anyopaque = null;
                _ = pthread_join(self.worker_thread, &retval);
            }
            self.worker_started = false;
        }
        c.free(self.in_buf);
        c.free(self.out_buf);
        c.free(self.dict_copy);
        c.free(self.q_in);
        c.free(self.q_out);
        self.in_buf = null;
        self.out_buf = null;
        self.dict_copy = null;
        self.q_in = null;
        self.q_out = null;
        if (self.next) |next_stage| {
            next_stage.deinit();
            c.free(next_stage);
            self.next = null;
        }
    }
    fn finalStage(self: *const BodyDecoder) *const BodyDecoder {
        var stage = self;
        while (stage.next) |next_stage| stage = next_stage;
        return stage;
    }
    fn fail(self: *BodyDecoder, code: c_int) c_int {
        self.err_code = code;
        return code;
    }
    fn configureStage(self: *BodyDecoder, token: []const u8) c_int {
        if (token.len >= self.token_buf.len) return abi.ERR_UNSUPPORTED;
        _ = c.memcpy(&self.token_buf, token.ptr, token.len);
        self.token_len = token.len;
        if (ciEqSlice(token, "gzip") or ciEqSlice(token, "x-gzip")) {
            self.kind = .gzip;
            self.state = .gz_head;
        } else if (ciEqSlice(token, "deflate")) {
            self.kind = .deflate_auto;
            self.state = .deflate_detect;
        } else if (ciEqSlice(token, "br")) {
            self.kind = .brotli;
        } else if (ciEqSlice(token, "zstd")) {
            self.kind = .zstd;
        } else if (ciEqSlice(token, "dcb")) {
            self.kind = .dcb;
            self.dict_header_need = 36;
        } else if (ciEqSlice(token, "dcz")) {
            self.kind = .dcz;
            self.dict_header_need = 40;
        } else {
            return abi.ERR_UNSUPPORTED;
        }
        return abi.OK;
    }
    fn setup(self: *BodyDecoder, encoding: ?[]const u8, cfg: StreamCfg, on_data: ?StreamDataFn, ctx: ?*anyopaque) c_int {
        self.cfg = cfg;
        self.on_data = on_data;
        self.ctx = ctx;
        self.out_buf = abi.allocBytes(cfg.max_chunk) orelse return abi.ERR_OOM;
        const text = encoding orelse return abi.OK;
        if (cfg.flags & STREAM_DECODE_CONTENT == 0) return abi.OK;
        var tokens: [8][]const u8 = undefined;
        var token_count: usize = 0;
        var start: usize = 0;
        while (start <= text.len) {
            var end = start;
            while (end < text.len and text[end] != ',') end += 1;
            const token = trimSlice(text[start..end]);
            if (token.len > 0 and !ciEqSlice(token, "identity")) {
                if (token_count >= 8) return abi.ERR_PARSE;
                tokens[token_count] = token;
                token_count += 1;
            }
            if (end >= text.len) break;
            start = end + 1;
        }
        if (token_count == 0) return abi.OK;
        for (tokens[0..token_count]) |token| {
            const known = ciEqSlice(token, "gzip") or ciEqSlice(token, "x-gzip") or ciEqSlice(token, "deflate") or ciEqSlice(token, "br") or ciEqSlice(token, "zstd") or ciEqSlice(token, "dcb") or ciEqSlice(token, "dcz");
            if (!known) return abi.ERR_UNSUPPORTED;
        }
        var stage = self;
        var index = token_count;
        while (index > 0) {
            index -= 1;
            if (stage != self) {
                stage.cfg = cfg;
                stage.on_data = on_data;
                stage.ctx = ctx;
                stage.out_buf = abi.allocBytes(cfg.max_chunk) orelse return abi.ERR_OOM;
            }
            stage.is_final = index == 0;
            const rc = stage.configureStage(tokens[index]);
            if (rc != abi.OK) return rc;
            if (index > 0) {
                const next_stage = abi.create(BodyDecoder) orelse return abi.ERR_OOM;
                next_stage.* = .{};
                stage.next = next_stage;
                stage = next_stage;
            }
        }
        return abi.OK;
    }
    fn flushOut(self: *BodyDecoder) c_int {
        if (self.out_len == 0) {
            if (self.next) |next_stage| {
                if (next_stage.out_paused) {
                    var used: usize = 0;
                    const rc = next_stage.feed(self.out_buf.?, 0, &used);
                    if (rc < 0) return self.fail(rc);
                    if (rc == 1) {
                        self.out_paused = true;
                        return 1;
                    }
                }
            }
            self.out_paused = false;
            return abi.OK;
        }
        while (self.out_len > 0) {
            if (self.next) |next_stage| {
                var used: usize = 0;
                const rc = next_stage.feed(self.out_buf.?, self.out_len, &used);
                if (used > 0) {
                    const remaining = self.out_len - used;
                    if (remaining > 0) _ = c.memmove(self.out_buf.?, self.out_buf.? + used, remaining);
                    self.out_len = remaining;
                }
                if (rc < 0) return self.fail(rc);
                if (rc == 1 or used == 0) {
                    self.out_paused = true;
                    return 1;
                }
                continue;
            }
            const cb = self.on_data orelse {
                self.out_len = 0;
                break;
            };
            const rc = cb(self.ctx, self.out_buf.?, self.out_len);
            if (rc == 0) {
                self.out_len = 0;
                break;
            }
            if (rc > 0) {
                self.out_paused = true;
                return 1;
            }
            return self.fail(rc);
        }
        self.out_paused = false;
        return abi.OK;
    }
    fn emitByte(self: *BodyDecoder, byte: u8) c_int {
        if (self.is_final and self.cfg.max_body > 0 and self.total_out >= self.cfg.max_body) return self.fail(abi.ERR_NETWORK);
        self.history[self.hist_pos] = byte;
        self.hist_pos = (self.hist_pos + 1) & 32767;
        self.crc = crc32_table[(self.crc ^ byte) & 0xff] ^ (self.crc >> 8);
        self.adler_a = (self.adler_a + byte) % 65521;
        self.adler_b = (self.adler_b + self.adler_a) % 65521;
        self.total_out += 1;
        self.member_out += 1;
        self.out_buf.?[self.out_len] = byte;
        self.out_len += 1;
        if (self.out_len >= self.cfg.max_chunk) return self.flushOut();
        return abi.OK;
    }
    fn appendInput(self: *BodyDecoder, data: [*]const u8, len: usize) bool {
        if (self.in_pos > 0) {
            const remaining = self.in_len - self.in_pos;
            if (remaining > 0) _ = c.memmove(self.in_buf.?, self.in_buf.? + self.in_pos, remaining);
            self.in_len = remaining;
            self.in_pos = 0;
        }
        if (self.in_len + len > self.in_cap) {
            var ncap: usize = if (self.in_cap == 0) 4096 else self.in_cap;
            while (ncap < self.in_len + len) ncap *= 2;
            const raw = c.realloc(self.in_buf, ncap) orelse return false;
            self.in_buf = @ptrCast(raw);
            self.in_cap = ncap;
        }
        if (len > 0) _ = c.memcpy(self.in_buf.? + self.in_len, data, len);
        self.in_len += len;
        self.total_in += len;
        return true;
    }
    fn refill(self: *BodyDecoder) void {
        while (self.bitcnt <= 56) {
            if (self.prefix_pos < self.prefix_len) {
                self.bitbuf |= @as(u64, self.prefix[self.prefix_pos]) << @intCast(self.bitcnt);
                self.prefix_pos += 1;
                self.bitcnt += 8;
            } else if (self.in_pos < self.in_len) {
                self.bitbuf |= @as(u64, self.in_buf.?[self.in_pos]) << @intCast(self.bitcnt);
                self.in_pos += 1;
                self.bitcnt += 8;
            } else break;
        }
    }
    fn needBits(self: *BodyDecoder, n: u32) bool {
        if (n == 0) return true;
        self.refill();
        return self.bitcnt >= n;
    }
    fn readBits(self: *BodyDecoder, n: u32) u32 {
        if (n == 0) return 0;
        const mask: u64 = (@as(u64, 1) << @intCast(n)) - 1;
        const v: u32 = @truncate(self.bitbuf & mask);
        self.bitbuf >>= @intCast(n);
        self.bitcnt -= n;
        return v;
    }
    fn alignByte(self: *BodyDecoder) void {
        const drop = self.bitcnt % 8;
        if (drop > 0) _ = self.readBits(drop);
    }
    fn readByteAligned(self: *BodyDecoder) ?u8 {
        self.alignByte();
        if (self.bitcnt >= 8) return @truncate(self.readBits(8));
        if (self.prefix_pos < self.prefix_len) {
            const b = self.prefix[self.prefix_pos];
            self.prefix_pos += 1;
            return b;
        }
        if (self.in_pos < self.in_len) {
            const b = self.in_buf.?[self.in_pos];
            self.in_pos += 1;
            return b;
        }
        return null;
    }
    fn hasInput(self: *BodyDecoder) bool {
        return self.bitcnt > 0 or self.prefix_pos < self.prefix_len or self.in_pos < self.in_len;
    }
    fn resetHuff(self: *BodyDecoder) void {
        self.h_code = 0;
        self.h_first = 0;
        self.h_index = 0;
        self.h_len = 1;
    }
    fn decodeStep(self: *BodyDecoder, tree: *const Huff) struct { status: c_int, sym: u16 } {
        if (tree.total == 0) return .{ .status = abi.ERR_PARSE, .sym = 0 };
        while (self.h_len < 16) {
            if (!self.needBits(1)) return .{ .status = 1, .sym = 0 };
            const bit: i32 = @intCast(self.readBits(1));
            self.h_code = (self.h_code << 1) | bit;
            const count: i32 = tree.counts[self.h_len];
            if (self.h_code - self.h_first < count) {
                const sym = tree.symbols[@intCast(self.h_index + (self.h_code - self.h_first))];
                self.resetHuff();
                return .{ .status = 0, .sym = sym };
            }
            self.h_index += count;
            self.h_first = (self.h_first + count) << 1;
            self.h_len += 1;
        }
        return .{ .status = abi.ERR_PARSE, .sym = 0 };
    }
    fn buildFixed(self: *BodyDecoder) bool {
        var lit_lengths: [288]u8 = undefined;
        for (0..288) |i| lit_lengths[i] = if (i < 144) 8 else if (i < 256) 9 else if (i < 280) 7 else 8;
        var dist_lengths: [32]u8 = @splat(5);
        return self.lit_tree.build(&lit_lengths, 288) and self.dist_tree.build(&dist_lengths, 32);
    }
    fn blockDone(self: *BodyDecoder) void {
        if (!self.bfinal) {
            self.state = .block_head;
            return;
        }
        self.alignByte();
        self.trailer_len = 0;
        self.state = switch (self.kind) {
            .gzip => .gz_trailer,
            .zlib => .zl_trailer,
            else => .done,
        };
        if (self.state == .done) self.finished = true;
    }
    fn gzNextOptional(self: *BodyDecoder) void {
        if (self.gz_flags & 4 != 0) {
            self.gz_flags &= ~@as(u8, 4);
            self.gz_step = 100;
            return;
        }
        if (self.gz_flags & 8 != 0) {
            self.gz_flags &= ~@as(u8, 8);
            self.gz_step = 200;
            return;
        }
        if (self.gz_flags & 16 != 0) {
            self.gz_flags &= ~@as(u8, 16);
            self.gz_step = 300;
            return;
        }
        if (self.gz_flags & 2 != 0) {
            self.gz_flags &= ~@as(u8, 2);
            self.gz_step = 400;
            return;
        }
        self.crc = 0xffffffff;
        self.member_out = 0;
        self.state = .block_head;
    }
    fn runInflate(self: *BodyDecoder) c_int {
        while (true) {
            if (self.out_paused) {
                const rc = self.flushOut();
                if (rc != abi.OK) return rc;
            }
            switch (self.state) {
                .done => {
                    self.finished = true;
                    return self.flushOut();
                },
                .gz_head => {
                    const b = self.readByteAligned() orelse return 1;
                    if (self.gz_step < 10) {
                        switch (self.gz_step) {
                            0 => if (b != 0x1f) return self.fail(abi.ERR_PARSE),
                            1 => if (b != 0x8b) return self.fail(abi.ERR_PARSE),
                            2 => if (b != 8) return self.fail(abi.ERR_PARSE),
                            3 => {
                                if (b & 0xe0 != 0) return self.fail(abi.ERR_PARSE);
                                self.gz_flags = b;
                            },
                            else => {},
                        }
                        self.gz_step += 1;
                        if (self.gz_step == 10) self.gzNextOptional();
                        continue;
                    }
                    switch (self.gz_step) {
                        100 => {
                            self.gz_extra = b;
                            self.gz_step = 101;
                        },
                        101 => {
                            self.gz_extra |= @as(usize, b) << 8;
                            self.gz_step = 102;
                            if (self.gz_extra == 0) self.gzNextOptional();
                        },
                        102 => {
                            self.gz_extra -= 1;
                            if (self.gz_extra == 0) self.gzNextOptional();
                        },
                        200, 300 => {
                            if (b == 0) self.gzNextOptional();
                        },
                        400 => self.gz_step = 401,
                        401 => self.gzNextOptional(),
                        else => return self.fail(abi.ERR_PARSE),
                    }
                },
                .zl_head => {
                    const b = self.readByteAligned() orelse return 1;
                    if (self.detect_len == 0) {
                        if (b & 0x0f != 8 or b >> 4 > 7) return self.fail(abi.ERR_PARSE);
                        self.detect[0] = b;
                        self.detect_len = 1;
                    } else {
                        if ((@as(u32, self.detect[0]) << 8 | b) % 31 != 0) return self.fail(abi.ERR_PARSE);
                        if (b & 0x20 != 0) return self.fail(abi.ERR_UNSUPPORTED);
                        self.adler_a = 1;
                        self.adler_b = 0;
                        self.member_out = 0;
                        self.state = .block_head;
                    }
                },
                .deflate_detect => {
                    const b = self.readByteAligned() orelse return 1;
                    self.detect[self.detect_len] = b;
                    self.detect_len += 1;
                    if (self.detect_len == 2) {
                        if (self.detect[0] & 0x0f == 8 and (@as(u32, self.detect[0]) << 8 | self.detect[1]) % 31 == 0) {
                            if (self.detect[1] & 0x20 != 0) return self.fail(abi.ERR_UNSUPPORTED);
                            self.kind = .zlib;
                            self.adler_a = 1;
                            self.adler_b = 0;
                            self.member_out = 0;
                            self.state = .block_head;
                        } else {
                            self.prefix = self.detect;
                            self.prefix_len = 2;
                            self.prefix_pos = 0;
                            self.state = .block_head;
                        }
                    }
                },
                .block_head => {
                    if (!self.needBits(3)) return 1;
                    self.bfinal = self.readBits(1) == 1;
                    const btype = self.readBits(2);
                    if (btype == 0) {
                        self.alignByte();
                        self.stored_head_len = 0;
                        self.state = .stored_head;
                    } else if (btype == 1) {
                        if (!self.buildFixed()) return self.fail(abi.ERR_PARSE);
                        self.resetHuff();
                        self.state = .data_lit;
                    } else if (btype == 2) {
                        self.state = .dyn_head;
                    } else return self.fail(abi.ERR_PARSE);
                },
                .stored_head => {
                    while (self.stored_head_len < 4) {
                        const b = self.readByteAligned() orelse return 1;
                        self.stored_head_buf[self.stored_head_len] = b;
                        self.stored_head_len += 1;
                    }
                    const len: usize = @as(usize, self.stored_head_buf[0]) | (@as(usize, self.stored_head_buf[1]) << 8);
                    const nlen: usize = @as(usize, self.stored_head_buf[2]) | (@as(usize, self.stored_head_buf[3]) << 8);
                    if (len ^ nlen != 0xffff) return self.fail(abi.ERR_PARSE);
                    self.stored_remaining = len;
                    self.state = .stored_copy;
                },
                .stored_copy => {
                    while (self.stored_remaining > 0) {
                        const b = self.readByteAligned() orelse return 1;
                        self.stored_remaining -= 1;
                        const rc = self.emitByte(b);
                        if (rc < 0) return rc;
                        if (rc == 1) return 1;
                    }
                    self.blockDone();
                },
                .dyn_head => {
                    if (!self.needBits(14)) return 1;
                    self.hlit = self.readBits(5) + 257;
                    self.hdist = self.readBits(5) + 1;
                    self.hclen = self.readBits(4) + 4;
                    if (self.hlit > 288 or self.hdist > 32) return self.fail(abi.ERR_PARSE);
                    self.cl_lengths = @splat(0);
                    self.cl_idx = 0;
                    self.state = .dyn_cl;
                },
                .dyn_cl => {
                    while (self.cl_idx < self.hclen) {
                        if (!self.needBits(3)) return 1;
                        self.cl_lengths[inflate_cl_order[self.cl_idx]] = @truncate(self.readBits(3));
                        self.cl_idx += 1;
                    }
                    if (!self.cl_tree.build(&self.cl_lengths, 19) or self.cl_tree.total == 0) return self.fail(abi.ERR_PARSE);
                    self.lengths = @splat(0);
                    self.lengths_idx = 0;
                    self.resetHuff();
                    self.state = .dyn_lengths;
                },
                .dyn_lengths => {
                    if (self.lengths_idx >= self.hlit + self.hdist) {
                        if (!self.lit_tree.build(&self.lengths, self.hlit) or self.lit_tree.total == 0) return self.fail(abi.ERR_PARSE);
                        if (!self.dist_tree.build(self.lengths[self.hlit..].ptr, self.hdist)) return self.fail(abi.ERR_PARSE);
                        if (self.lengths[256] == 0) return self.fail(abi.ERR_PARSE);
                        self.resetHuff();
                        self.state = .data_lit;
                        continue;
                    }
                    const step = self.decodeStep(&self.cl_tree);
                    if (step.status == 1) return 1;
                    if (step.status < 0) return self.fail(step.status);
                    if (step.sym < 16) {
                        self.lengths[self.lengths_idx] = @truncate(step.sym);
                        self.lengths_idx += 1;
                    } else if (step.sym <= 18) {
                        self.repeat_sym = step.sym;
                        self.state = .dyn_repeat;
                    } else return self.fail(abi.ERR_PARSE);
                },
                .dyn_repeat => {
                    const extra_bits: u32 = if (self.repeat_sym == 16) 2 else if (self.repeat_sym == 17) 3 else 7;
                    if (!self.needBits(extra_bits)) return 1;
                    const extra = self.readBits(extra_bits);
                    const count: usize = if (self.repeat_sym == 16) 3 + extra else if (self.repeat_sym == 17) 3 + extra else 11 + extra;
                    if (self.lengths_idx + count > self.hlit + self.hdist) return self.fail(abi.ERR_PARSE);
                    var fill: u8 = 0;
                    if (self.repeat_sym == 16) {
                        if (self.lengths_idx == 0) return self.fail(abi.ERR_PARSE);
                        fill = self.lengths[self.lengths_idx - 1];
                    }
                    for (0..count) |_| {
                        self.lengths[self.lengths_idx] = fill;
                        self.lengths_idx += 1;
                    }
                    self.resetHuff();
                    self.state = .dyn_lengths;
                },
                .data_lit => {
                    const step = self.decodeStep(&self.lit_tree);
                    if (step.status == 1) return 1;
                    if (step.status < 0) return self.fail(step.status);
                    if (step.sym < 256) {
                        const rc = self.emitByte(@truncate(step.sym));
                        if (rc < 0) return rc;
                        if (rc == 1) return 1;
                    } else if (step.sym == 256) {
                        self.blockDone();
                    } else if (step.sym <= 285) {
                        self.len_sym = step.sym;
                        self.state = .data_len_extra;
                    } else return self.fail(abi.ERR_PARSE);
                },
                .data_len_extra => {
                    const idx = self.len_sym - 257;
                    const extra_bits: u32 = inflate_len_extra[idx];
                    if (!self.needBits(extra_bits)) return 1;
                    self.copy_length = inflate_len_base[idx] + self.readBits(extra_bits);
                    self.resetHuff();
                    self.state = .data_dist;
                },
                .data_dist => {
                    const step = self.decodeStep(&self.dist_tree);
                    if (step.status == 1) return 1;
                    if (step.status < 0) return self.fail(step.status);
                    if (step.sym >= 30) return self.fail(abi.ERR_PARSE);
                    self.len_sym = step.sym;
                    self.state = .data_dist_extra;
                },
                .data_dist_extra => {
                    const extra_bits: u32 = inflate_dist_extra[self.len_sym];
                    if (!self.needBits(extra_bits)) return 1;
                    self.copy_dist = inflate_dist_base[self.len_sym] + self.readBits(extra_bits);
                    const window_avail: u64 = if (self.kind == .gzip or self.kind == .zlib) self.member_out else self.total_out;
                    if (self.copy_dist > 32768 or self.copy_dist > window_avail) return self.fail(abi.ERR_PARSE);
                    self.copy_remaining = self.copy_length;
                    self.resetHuff();
                    self.state = .data_copy;
                },
                .data_copy => {
                    while (self.copy_remaining > 0) {
                        const at = (self.hist_pos + 32768 - self.copy_dist) & 32767;
                        const b = self.history[at];
                        self.copy_remaining -= 1;
                        const rc = self.emitByte(b);
                        if (rc < 0) return rc;
                        if (rc == 1) return 1;
                    }
                    self.state = .data_lit;
                },
                .gz_trailer => {
                    while (self.trailer_len < 8) {
                        const b = self.readByteAligned() orelse return 1;
                        self.trailer[self.trailer_len] = b;
                        self.trailer_len += 1;
                    }
                    const want_crc: u32 = @as(u32, self.trailer[0]) | (@as(u32, self.trailer[1]) << 8) | (@as(u32, self.trailer[2]) << 16) | (@as(u32, self.trailer[3]) << 24);
                    const want_size: u32 = @as(u32, self.trailer[4]) | (@as(u32, self.trailer[5]) << 8) | (@as(u32, self.trailer[6]) << 16) | (@as(u32, self.trailer[7]) << 24);
                    if (want_crc != (self.crc ^ 0xffffffff)) return self.fail(abi.ERR_PARSE);
                    if (want_size != @as(u32, @truncate(self.member_out))) return self.fail(abi.ERR_PARSE);
                    self.gz_members += 1;
                    self.gz_step = 0;
                    self.gz_flags = 0;
                    self.state = .gz_head;
                    if (!self.hasInput()) {
                        if (self.eof) {
                            self.finished = true;
                            self.state = .done;
                            return self.flushOut();
                        }
                        return 1;
                    }
                },
                .zl_trailer => {
                    while (self.trailer_len < 4) {
                        const b = self.readByteAligned() orelse return 1;
                        self.trailer[self.trailer_len] = b;
                        self.trailer_len += 1;
                    }
                    const want: u32 = (@as(u32, self.trailer[0]) << 24) | (@as(u32, self.trailer[1]) << 16) | (@as(u32, self.trailer[2]) << 8) | self.trailer[3];
                    const got: u32 = (self.adler_b << 16) | self.adler_a;
                    if (want != got) return self.fail(abi.ERR_PARSE);
                    self.finished = true;
                    self.state = .done;
                    return self.flushOut();
                },
            }
        }
    }
    fn qLock(self: *BodyDecoder) void {
        while (@atomicRmw(i32, &self.q_lock, .Xchg, 1, .acquire) != 0) { spinYield(); }
    }
    fn qUnlock(self: *BodyDecoder) void {
        @atomicStore(i32, &self.q_lock, 0, .release);
    }
    fn yieldCpu() void {
        if (builtin.os.tag == .windows) {
            _ = SwitchToThread();
        } else {
            _ = sched_yield();
        }
    }
    fn workerSourceRead(ctx: ?*anyopaque, dst: [*]u8, cap: usize) isize {
        const self: *BodyDecoder = @ptrCast(@alignCast(ctx.?));
        while (true) {
            self.qLock();
            if (self.q_in_len > 0) {
                const take = @min(cap, self.q_in_len);
                _ = c.memcpy(dst, self.q_in.?, take);
                const remaining = self.q_in_len - take;
                if (remaining > 0) _ = c.memmove(self.q_in.?, self.q_in.? + take, remaining);
                self.q_in_len = remaining;
                self.q_waiting = false;
                self.qUnlock();
                return @intCast(take);
            }
            if (self.q_abort) {
                self.q_waiting = false;
                self.qUnlock();
                return -1;
            }
            if (self.q_eof) {
                self.q_waiting = false;
                self.qUnlock();
                return 0;
            }
            self.q_waiting = true;
            self.qUnlock();
            yieldCpu();
        }
    }
    fn workerSinkWrite(ctx: ?*anyopaque, data: [*]const u8, len: usize) bool {
        const self: *BodyDecoder = @ptrCast(@alignCast(ctx.?));
        var off: usize = 0;
        while (off < len) {
            self.qLock();
            if (self.q_abort) {
                self.qUnlock();
                return false;
            }
            const space = self.q_cap - self.q_out_len;
            if (space > 0) {
                const take = @min(space, len - off);
                _ = c.memcpy(self.q_out.? + self.q_out_len, data + off, take);
                self.q_out_len += take;
                off += take;
                self.qUnlock();
                continue;
            }
            self.qUnlock();
            yieldCpu();
        }
        return true;
    }
    fn workerRun(self: *BodyDecoder) void {
        var sink = compress.OutSink{ .ctx = self, .write = workerSinkWrite, .chunk = self.cfg.max_chunk };
        const limit: usize = if (self.is_final and self.cfg.max_body > 0 and self.cfg.max_body < compress.max_output) @intCast(self.cfg.max_body) else compress.max_output;
        const window_cap: usize = if (self.kind == .brotli or self.kind == .dcb) 16 * 1024 * 1024 - 16 else 8 * 1024 * 1024;
        const max_window = @min(window_cap, @max(self.cfg.max_buffered, 16384));
        const result = switch (self.kind) {
            .brotli, .dcb => compress.brotliStreamDecode(self, workerSourceRead, &sink, self.dict_copy, self.dict_copy_len, max_window, limit),
            else => compress.zstdStreamDecode(self, workerSourceRead, &sink, self.dict_copy, self.dict_copy_len, max_window, limit),
        };
        self.qLock();
        self.q_result = result;
        self.q_done = true;
        self.q_waiting = false;
        self.qUnlock();
    }
    fn workerMain(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
        const self: *BodyDecoder = @ptrCast(@alignCast(arg.?));
        self.workerRun();
        return null;
    }
    fn workerMainWin(arg: ?*anyopaque) callconv(.winapi) u32 {
        const self: *BodyDecoder = @ptrCast(@alignCast(arg.?));
        self.workerRun();
        return 0;
    }
    fn startWorker(self: *BodyDecoder) c_int {
        if (self.worker_started) return abi.OK;
        if (self.kind == .dcb) {
            if (self.dict_header[0] != 0xff or self.dict_header[1] != 'D' or self.dict_header[2] != 'C' or self.dict_header[3] != 'B') return abi.ERR_PARSE;
            if (!copyCompressionDictionary(self.dict_header[4..].ptr, &self.dict_copy, &self.dict_copy_len)) return abi.ERR_NOT_FOUND;
        } else if (self.kind == .dcz) {
            if (self.dict_header[0] != 0x5e or self.dict_header[1] != 0x2a or self.dict_header[2] != 0x4d or self.dict_header[3] != 0x18 or self.dict_header[4] != 0x20 or self.dict_header[5] != 0 or self.dict_header[6] != 0 or self.dict_header[7] != 0) return abi.ERR_PARSE;
            if (!copyCompressionDictionary(self.dict_header[8..].ptr, &self.dict_copy, &self.dict_copy_len)) return abi.ERR_NOT_FOUND;
        }
        self.q_cap = @max(4096, @min(self.cfg.max_buffered, 262144));
        self.q_in = abi.allocBytes(self.q_cap) orelse return abi.ERR_OOM;
        self.q_out = abi.allocBytes(self.q_cap) orelse return abi.ERR_OOM;
        if (builtin.os.tag == .windows) {
            const handle = CreateThread(null, 0, workerMainWin, self, 0, null) orelse return abi.ERR_OOM;
            self.worker_handle = handle;
        } else {
            var thread: usize = 0;
            if (pthread_create(&thread, null, workerMain, self) != 0) return abi.ERR_OOM;
            self.worker_thread = thread;
        }
        self.worker_started = true;
        return abi.OK;
    }
    fn drainQueue(self: *BodyDecoder) c_int {
        while (true) {
            self.qLock();
            if (self.q_out_len == 0) {
                self.qUnlock();
                if (self.next) |next_stage| {
                    if (next_stage.out_paused) {
                        var used: usize = 0;
                        const rc = next_stage.feed(self.out_buf.?, 0, &used);
                        if (rc < 0) return self.fail(rc);
                        if (rc == 1) {
                            self.out_paused = true;
                            return 1;
                        }
                    }
                }
                self.out_paused = false;
                return abi.OK;
            }
            const take = @min(self.q_out_len, self.cfg.max_chunk);
            _ = c.memcpy(self.out_buf.?, self.q_out.?, take);
            self.qUnlock();
            var accepted: usize = 0;
            if (self.next) |next_stage| {
                var used: usize = 0;
                const rc = next_stage.feed(self.out_buf.?, take, &used);
                accepted = used;
                self.qLock();
                const remaining = self.q_out_len - accepted;
                if (remaining > 0) _ = c.memmove(self.q_out.?, self.q_out.? + accepted, remaining);
                self.q_out_len = remaining;
                self.qUnlock();
                if (rc < 0) return self.fail(rc);
                if (rc == 1 or accepted == 0) {
                    self.out_paused = true;
                    return 1;
                }
                continue;
            }
            if (self.is_final and self.cfg.max_body > 0 and self.total_out + take > self.cfg.max_body) return self.fail(abi.ERR_NETWORK);
            if (self.on_data) |cb| {
                const rc = cb(self.ctx, self.out_buf.?, take);
                if (rc > 0) {
                    self.out_paused = true;
                    return 1;
                }
                if (rc < 0) return self.fail(rc);
            }
            accepted = take;
            self.total_out += take;
            self.qLock();
            const remaining = self.q_out_len - accepted;
            if (remaining > 0) _ = c.memmove(self.q_out.?, self.q_out.? + accepted, remaining);
            self.q_out_len = remaining;
            self.qUnlock();
        }
    }
    fn mapWorkerResult(self: *BodyDecoder) c_int {
        return switch (self.q_result) {
            .ok => abi.OK,
            .invalid => abi.ERR_PARSE,
            .unsupported => abi.ERR_UNSUPPORTED,
            .oom => abi.ERR_OOM,
            .limit => abi.ERR_NETWORK,
            .aborted => if (self.err_code < 0) self.err_code else abi.ERR_NETWORK,
        };
    }
    fn feedWorker(self: *BodyDecoder, data: [*]const u8, len: usize, consumed: *usize) c_int {
        consumed.* = 0;
        var offset: usize = 0;
        if (self.dict_header_need > 0 and self.dict_header_len < self.dict_header_need) {
            const take = @min(len, self.dict_header_need - self.dict_header_len);
            if (take > 0) _ = c.memcpy(&self.dict_header[self.dict_header_len], data, take);
            self.dict_header_len += take;
            self.total_in += take;
            offset += take;
            if (self.dict_header_len < self.dict_header_need) {
                consumed.* = offset;
                return abi.OK;
            }
        }
        if (!self.worker_started) {
            const rc = self.startWorker();
            if (rc != abi.OK) {
                consumed.* = offset;
                return self.fail(rc);
            }
        }
        while (true) {
            if (offset < len) {
                self.qLock();
                if (self.q_done) {
                    self.qUnlock();
                    consumed.* = offset;
                    return self.fail(abi.ERR_PARSE);
                }
                const space = self.q_cap - self.q_in_len;
                if (space > 0) {
                    const take = @min(space, len - offset);
                    _ = c.memcpy(self.q_in.? + self.q_in_len, data + offset, take);
                    self.q_in_len += take;
                    offset += take;
                    self.total_in += take;
                }
                self.qUnlock();
            }
            const drc = self.drainQueue();
            if (drc != abi.OK) {
                consumed.* = offset;
                return drc;
            }
            self.qLock();
            const done = self.q_done;
            const waiting = self.q_waiting;
            const in_len = self.q_in_len;
            const out_len = self.q_out_len;
            const result = self.q_result;
            self.qUnlock();
            if (done) {
                consumed.* = offset;
                if (result != .ok) return self.fail(self.mapWorkerResult());
                if (in_len > 0 or offset < len) return self.fail(abi.ERR_PARSE);
                return abi.OK;
            }
            if (offset >= len and out_len == 0 and waiting) {
                consumed.* = offset;
                return abi.OK;
            }
            yieldCpu();
        }
    }
    fn finishWorker(self: *BodyDecoder) c_int {
        if (self.dict_header_need > 0 and self.dict_header_len < self.dict_header_need) return self.fail(abi.ERR_PARSE);
        if (!self.worker_started) {
            const rc = self.startWorker();
            if (rc != abi.OK) return self.fail(rc);
        }
        self.qLock();
        self.q_eof = true;
        self.qUnlock();
        while (true) {
            const drc = self.drainQueue();
            if (drc != abi.OK) return drc;
            self.qLock();
            const done = self.q_done;
            const out_len = self.q_out_len;
            const in_len = self.q_in_len;
            self.qUnlock();
            if (done and out_len == 0) {
                const rc = self.mapWorkerResult();
                if (rc == abi.OK and in_len > 0) return self.fail(abi.ERR_PARSE);
                if (rc != abi.OK) return self.fail(rc);
                self.finished = true;
                return abi.OK;
            }
            yieldCpu();
        }
    }
    fn isWorkerKind(self: *const BodyDecoder) bool {
        return self.kind == .brotli or self.kind == .zstd or self.kind == .dcb or self.kind == .dcz;
    }
    fn feed(self: *BodyDecoder, data: [*]const u8, len: usize, consumed: *usize) c_int {
        consumed.* = 0;
        if (self.err_code < 0) return self.err_code;
        if (self.kind == .identity) {
            if (self.next) |next_stage| {
                const rc = next_stage.feed(data, len, consumed);
                self.total_in += consumed.*;
                self.total_out += consumed.*;
                if (rc == 1) self.out_paused = true;
                if (rc == abi.OK) self.out_paused = false;
                return rc;
            }
            var pos: usize = 0;
            while (pos < len) {
                const take = @min(len - pos, self.cfg.max_chunk);
                if (self.is_final and self.cfg.max_body > 0 and self.total_out + take > self.cfg.max_body) return self.fail(abi.ERR_NETWORK);
                if (self.on_data) |cb| {
                    const rc = cb(self.ctx, data + pos, take);
                    if (rc > 0) {
                        consumed.* = pos;
                        self.out_paused = true;
                        return 1;
                    }
                    if (rc < 0) {
                        consumed.* = pos;
                        return self.fail(rc);
                    }
                }
                self.total_in += take;
                self.total_out += take;
                pos += take;
            }
            consumed.* = pos;
            self.out_paused = false;
            return abi.OK;
        }
        if (self.isWorkerKind()) return self.feedWorker(data, len, consumed);
        if (self.out_paused) {
            const rc = self.flushOut();
            if (rc != abi.OK) return rc;
        }
        if (len > 0 and !self.appendInput(data, len)) return self.fail(abi.ERR_OOM);
        consumed.* = len;
        const rc = self.runInflate();
        if (rc < 0) return rc;
        return abi.OK;
    }
    fn finishSelf(self: *BodyDecoder) c_int {
        if (self.err_code < 0) return self.err_code;
        self.eof = true;
        if (self.kind == .identity) {
            self.finished = true;
            return abi.OK;
        }
        if (self.isWorkerKind()) return self.finishWorker();
        if (self.out_paused) {
            const rc = self.flushOut();
            if (rc != abi.OK) return rc;
        }
        if (self.finished) return self.flushOut();
        if (self.kind == .gzip and self.state == .gz_head and self.gz_step == 0 and self.gz_members > 0 and !self.hasInput()) {
            self.finished = true;
            self.state = .done;
            return self.flushOut();
        }
        if (self.state == .deflate_detect and self.detect_len == 1) {
            self.prefix[0] = self.detect[0];
            self.prefix_len = 1;
            self.prefix_pos = 0;
            self.state = .block_head;
        }
        const rc = self.runInflate();
        if (rc < 0) return rc;
        if (self.finished) return abi.OK;
        if (rc == 1 and self.out_paused) return 1;
        return self.fail(abi.ERR_PARSE);
    }
    fn finish(self: *BodyDecoder) c_int {
        const rc = self.finishSelf();
        if (rc != abi.OK) return rc;
        if (self.next) |next_stage| return next_stage.finish();
        return abi.OK;
    }
};

const StreamParserState = enum { headers, body_length, chunk_size, chunk_data, chunk_crlf, trailers, body_close, finishing, done, failed };
const StreamParser = struct {
    cfg: StreamCfg = .{},
    on_headers: ?StreamHeadersFn = null,
    on_data: ?StreamDataFn = null,
    ctx: ?*anyopaque = null,
    state: StreamParserState = .headers,
    status: c_int = 0,
    header_buf: ?[*]u8 = null,
    header_len: usize = 0,
    header_cap: usize = 0,
    header_scan: usize = 0,
    interim_count: usize = 0,
    body_remaining: u64 = 0,
    chunk_remaining: u64 = 0,
    line_buf: [256]u8 = @splat(0),
    line_len: usize = 0,
    crlf_step: usize = 0,
    trailer_bytes: usize = 0,
    raw_body_bytes: u64 = 0,
    discard_body: bool = false,
    decoder: BodyDecoder = .{},
    decoder_ready: bool = false,
    err_code: c_int = 0,

    fn deinit(self: *StreamParser) void {
        c.free(self.header_buf);
        self.decoder.deinit();
    }
    fn fail(self: *StreamParser, code: c_int) c_int {
        self.err_code = code;
        self.state = .failed;
        return code;
    }
    fn appendHeader(self: *StreamParser, data: [*]const u8, len: usize) bool {
        if (self.header_len + len > self.cfg.max_header) return false;
        if (self.header_len + len + 1 > self.header_cap) {
            var ncap: usize = if (self.header_cap == 0) 4096 else self.header_cap;
            while (ncap < self.header_len + len + 1) ncap *= 2;
            const raw = c.realloc(self.header_buf, ncap) orelse return false;
            self.header_buf = @ptrCast(raw);
            self.header_cap = ncap;
        }
        if (len > 0) _ = c.memcpy(self.header_buf.? + self.header_len, data, len);
        self.header_len += len;
        self.header_buf.?[self.header_len] = 0;
        return true;
    }
    const HeaderTerm = struct { at: usize, len: usize };
    fn headerTerminator(self: *StreamParser) ?HeaderTerm {
        if (self.header_len == 0) return null;
        const data = self.header_buf.?;
        var i = self.header_scan;
        while (i < self.header_len) : (i += 1) {
            if (i + 4 <= self.header_len and data[i] == '\r' and data[i + 1] == '\n' and data[i + 2] == '\r' and data[i + 3] == '\n') {
                return .{ .at = i, .len = 4 };
            }
            if (i + 2 <= self.header_len and data[i] == '\n' and data[i + 1] == '\n') {
                return .{ .at = i, .len = 2 };
            }
        }
        self.header_scan = if (self.header_len > 3) self.header_len - 3 else 0;
        return null;
    }
    fn completeBody(self: *StreamParser) c_int {
        if (self.discard_body or !self.decoder_ready) {
            self.state = .done;
            return abi.OK;
        }
        self.state = .finishing;
        const rc = self.decoder.finish();
        if (rc == abi.OK) {
            self.state = .done;
            return abi.OK;
        }
        if (rc == 1) return 1;
        return self.fail(rc);
    }
    fn deliverBody(self: *StreamParser, data: [*]const u8, len: usize, consumed: *usize) c_int {
        consumed.* = 0;
        if (len == 0) return abi.OK;
        self.raw_body_bytes += len;
        if (self.discard_body) {
            consumed.* = len;
            return abi.OK;
        }
        var used: usize = 0;
        const rc = self.decoder.feed(data, len, &used);
        consumed.* = used;
        if (used < len) self.raw_body_bytes -= len - used;
        if (rc < 0) return self.fail(rc);
        return rc;
    }
    fn parseHeaders(self: *StreamParser, block_len: usize) c_int {
        const data = self.header_buf.?;
        var line_end: usize = 0;
        while (line_end < block_len and data[line_end] != '\n') line_end += 1;
        var status_end = line_end;
        if (status_end > 0 and data[status_end - 1] == '\r') status_end -= 1;
        if (status_end < 12 or !ciEqSlice(data[0..5], "HTTP/")) return self.fail(abi.ERR_PARSE);
        var pos: usize = 5;
        while (pos < status_end and data[pos] != ' ') pos += 1;
        while (pos < status_end and data[pos] == ' ') pos += 1;
        var status: c_int = 0;
        var digits: usize = 0;
        while (pos < status_end and data[pos] >= '0' and data[pos] <= '9') : (pos += 1) {
            status = status * 10 + (data[pos] - '0');
            digits += 1;
        }
        if (digits != 3 or status < 100 or status > 999) return self.fail(abi.ERR_PARSE);
        if (status >= 100 and status < 200 and status != 101) {
            self.interim_count += 1;
            if (self.interim_count > 16) return self.fail(abi.ERR_PARSE);
            self.header_len = 0;
            self.header_scan = 0;
            if (self.header_buf) |buf| buf[0] = 0;
            self.state = .headers;
            return 2;
        }
        self.status = status;
        var content_length: ?u64 = null;
        var chunked = false;
        var transfer_encoding = false;
        var encoding_buf: [128]u8 = @splat(0);
        var encoding_len: usize = 0;
        var line = if (line_end < block_len) line_end + 1 else block_len;
        while (line < block_len) {
            var end = line;
            while (end < block_len and data[end] != '\n') end += 1;
            var n = end - line;
            if (n > 0 and data[line + n - 1] == '\r') n -= 1;
            if (n == 0) break;
            var colon: usize = 0;
            while (colon < n and data[line + colon] != ':') colon += 1;
            if (colon == 0 or colon >= n) return self.fail(abi.ERR_PARSE);
            const name = data[line .. line + colon];
            var vstart = line + colon + 1;
            const vend = line + n;
            while (vstart < vend and (data[vstart] == ' ' or data[vstart] == '\t')) vstart += 1;
            var vend_trim = vend;
            while (vend_trim > vstart and (data[vend_trim - 1] == ' ' or data[vend_trim - 1] == '\t')) vend_trim -= 1;
            const value = data[vstart..vend_trim];
            if (ciEqSlice(name, "content-length")) {
                if (value.len == 0) return self.fail(abi.ERR_PARSE);
                var v: u64 = 0;
                for (value) |ch| {
                    if (ch < '0' or ch > '9') return self.fail(abi.ERR_PARSE);
                    if (v > (18446744073709551615 - 9) / 10) return self.fail(abi.ERR_PARSE);
                    v = v * 10 + (ch - '0');
                }
                if (content_length) |prev| {
                    if (prev != v) return self.fail(abi.ERR_PARSE);
                } else content_length = v;
            } else if (ciEqSlice(name, "transfer-encoding")) {
                transfer_encoding = true;
                var tstart: usize = 0;
                while (tstart <= value.len) {
                    var tend = tstart;
                    while (tend < value.len and value[tend] != ',') tend += 1;
                    const token = trimSlice(value[tstart..tend]);
                    if (ciEqSlice(token, "chunked")) {
                        chunked = true;
                    } else if (token.len > 0 and chunked) {
                        return self.fail(abi.ERR_UNSUPPORTED);
                    }
                    if (tend >= value.len) break;
                    tstart = tend + 1;
                }
            } else if (ciEqSlice(name, "content-encoding")) {
                if (encoding_len > 0) {
                    if (encoding_len + 1 >= encoding_buf.len) return self.fail(abi.ERR_PARSE);
                    encoding_buf[encoding_len] = ',';
                    encoding_len += 1;
                }
                if (encoding_len + value.len >= encoding_buf.len) return self.fail(abi.ERR_PARSE);
                _ = c.memcpy(encoding_buf[encoding_len..].ptr, value.ptr, value.len);
                encoding_len += value.len;
            }
            line = if (end < block_len) end + 1 else block_len;
        }
        var headers_rc: c_int = 0;
        if (self.on_headers) |cb| {
            headers_rc = cb(self.ctx, status, @ptrCast(data), block_len);
            if (headers_rc < 0) return self.fail(headers_rc);
        }
        self.discard_body = headers_rc == 2;
        const no_body = status == 101 or status == 204 or status == 304 or (self.cfg.flags & STREAM_NO_BODY != 0);
        if (!self.discard_body and !no_body) {
            const encoding: ?[]const u8 = if (encoding_len > 0) encoding_buf[0..encoding_len] else null;
            const rc = self.decoder.setup(encoding, self.cfg, self.on_data, self.ctx);
            if (rc != abi.OK) return self.fail(rc);
            self.decoder_ready = true;
        }
        if (no_body) {
            self.state = .done;
        } else if (chunked) {
            self.state = .chunk_size;
            self.line_len = 0;
        } else if (transfer_encoding) {
            return self.fail(abi.ERR_UNSUPPORTED);
        } else if (content_length) |cl| {
            self.body_remaining = cl;
            self.state = .body_length;
            if (cl == 0) {
                const rc = self.completeBody();
                if (rc < 0) return rc;
            }
        } else {
            self.state = .body_close;
        }
        if (headers_rc == 1) return 1;
        return abi.OK;
    }
    fn feed(self: *StreamParser, data: [*]const u8, len: usize, consumed: *usize) c_int {
        consumed.* = 0;
        if (self.state == .failed) return self.err_code;
        if (self.state == .done) return abi.OK;
        if (self.state == .finishing) {
            const rc = self.completeBody();
            if (rc != abi.OK) return rc;
            if (len == 0) return abi.OK;
        }
        if (self.decoder_ready and !self.discard_body and self.decoder.out_paused) {
            var used: usize = 0;
            const rc = self.decoder.feed(data, 0, &used);
            if (rc < 0) return self.fail(rc);
            if (self.decoder.out_paused) return 1;
        }
        var pos: usize = 0;
        while (pos < len) {
            switch (self.state) {
                .headers => {
                    const before = self.header_len;
                    var take: usize = 0;
                    var found: ?HeaderTerm = null;
                    while (pos + take < len) {
                        take += 1;
                        if (!self.appendHeader(data + pos + take - 1, 1)) return self.fail(abi.ERR_NETWORK);
                        if (self.headerTerminator()) |term| {
                            found = term;
                            break;
                        }
                    }
                    pos += take;
                    consumed.* = pos;
                    if (found) |term| {
                        const block_len = term.at + term.len;
                        const extra = self.header_len - block_len;
                        _ = extra;
                        _ = before;
                        const rc = self.parseHeaders(block_len);
                        if (rc == 2) continue;
                        if (rc == 1) return 1;
                        if (rc < 0) return rc;
                        if (self.state == .done or self.state == .finishing) {
                            if (self.state == .finishing) {
                                const frc = self.completeBody();
                                if (frc != abi.OK) return frc;
                            }
                            return abi.OK;
                        }
                    } else {
                        return abi.OK;
                    }
                },
                .body_length => {
                    if (self.body_remaining == 0) {
                        const rc = self.completeBody();
                        if (rc != abi.OK) return rc;
                        return abi.OK;
                    }
                    const take64 = @min(self.body_remaining, @as(u64, @intCast(len - pos)));
                    const take: usize = @intCast(take64);
                    var used: usize = 0;
                    const rc = self.deliverBody(data + pos, take, &used);
                    pos += used;
                    consumed.* = pos;
                    self.body_remaining -= used;
                    if (rc < 0) return rc;
                    if (used < take) return 1;
                    if (self.body_remaining == 0) {
                        const frc = self.completeBody();
                        if (frc != abi.OK) return frc;
                        return abi.OK;
                    }
                    if (rc == 1) return 1;
                },
                .body_close => {
                    var used: usize = 0;
                    const rc = self.deliverBody(data + pos, len - pos, &used);
                    pos += used;
                    consumed.* = pos;
                    if (rc < 0) return rc;
                    if (used < len - (pos - used)) return 1;
                    return rc;
                },
                .chunk_size => {
                    const ch = data[pos];
                    pos += 1;
                    consumed.* = pos;
                    if (ch == '\n') {
                        var n = self.line_len;
                        if (n > 0 and self.line_buf[n - 1] == '\r') n -= 1;
                        var size: u64 = 0;
                        var digits: usize = 0;
                        var i: usize = 0;
                        while (i < n and (self.line_buf[i] == ' ' or self.line_buf[i] == '\t')) i += 1;
                        while (i < n) : (i += 1) {
                            const d = self.line_buf[i];
                            var v: u64 = 0;
                            if (d >= '0' and d <= '9') {
                                v = d - '0';
                            } else if (d >= 'a' and d <= 'f') {
                                v = d - 'a' + 10;
                            } else if (d >= 'A' and d <= 'F') {
                                v = d - 'A' + 10;
                            } else break;
                            if (size > (18446744073709551615 - 15) / 16) return self.fail(abi.ERR_PARSE);
                            size = size * 16 + v;
                            digits += 1;
                        }
                        if (digits == 0) return self.fail(abi.ERR_PARSE);
                        while (i < n and (self.line_buf[i] == ' ' or self.line_buf[i] == '\t')) i += 1;
                        if (i < n and self.line_buf[i] != ';') return self.fail(abi.ERR_PARSE);
                        self.line_len = 0;
                        if (size == 0) {
                            self.state = .trailers;
                            self.trailer_bytes = 0;
                        } else {
                            self.chunk_remaining = size;
                            self.state = .chunk_data;
                        }
                    } else {
                        if (self.line_len >= self.line_buf.len) return self.fail(abi.ERR_PARSE);
                        self.line_buf[self.line_len] = ch;
                        self.line_len += 1;
                    }
                },
                .chunk_data => {
                    const take64 = @min(self.chunk_remaining, @as(u64, @intCast(len - pos)));
                    const take: usize = @intCast(take64);
                    var used: usize = 0;
                    const rc = self.deliverBody(data + pos, take, &used);
                    pos += used;
                    consumed.* = pos;
                    self.chunk_remaining -= used;
                    if (rc < 0) return rc;
                    if (used < take) return 1;
                    if (self.chunk_remaining == 0) {
                        self.state = .chunk_crlf;
                        self.crlf_step = 0;
                    }
                    if (rc == 1) return 1;
                },
                .chunk_crlf => {
                    const ch = data[pos];
                    if (self.crlf_step == 0) {
                        if (ch == '\r') {
                            self.crlf_step = 1;
                            pos += 1;
                            consumed.* = pos;
                        } else if (ch == '\n') {
                            pos += 1;
                            consumed.* = pos;
                            self.state = .chunk_size;
                            self.line_len = 0;
                        } else return self.fail(abi.ERR_PARSE);
                    } else {
                        if (ch != '\n') return self.fail(abi.ERR_PARSE);
                        pos += 1;
                        consumed.* = pos;
                        self.state = .chunk_size;
                        self.line_len = 0;
                    }
                },
                .trailers => {
                    const ch = data[pos];
                    pos += 1;
                    consumed.* = pos;
                    self.trailer_bytes += 1;
                    if (self.trailer_bytes > self.cfg.max_header) return self.fail(abi.ERR_NETWORK);
                    if (ch == '\n') {
                        var n = self.line_len;
                        if (n > 0 and self.line_buf[n - 1] == '\r') n -= 1;
                        self.line_len = 0;
                        if (n == 0) {
                            const rc = self.completeBody();
                            if (rc != abi.OK) return rc;
                            return abi.OK;
                        }
                        if (!validTrailerLine(self.line_buf[0..n])) return self.fail(abi.ERR_PARSE);
                    } else {
                        if (self.line_len >= self.line_buf.len) {
                            return self.fail(abi.ERR_PARSE);
                        } else {
                            self.line_buf[self.line_len] = ch;
                            self.line_len += 1;
                        }
                    }
                },
                .finishing => {
                    const rc = self.completeBody();
                    if (rc != abi.OK) return rc;
                    return abi.OK;
                },
                .done => return abi.OK,
                .failed => return self.err_code,
            }
        }
        consumed.* = pos;
        return abi.OK;
    }
    fn finish(self: *StreamParser) c_int {
        switch (self.state) {
            .done => return abi.OK,
            .failed => return self.err_code,
            .body_close => return self.completeBody(),
            .finishing => return self.completeBody(),
            else => return self.fail(abi.ERR_PARSE),
        }
    }
};

export fn if_http_stream_parser_create(config: ?*const StreamConfig, on_headers: ?StreamHeadersFn, on_data: ?StreamDataFn, ctx: ?*anyopaque) callconv(.c) ?*StreamParser {
    const parser = abi.create(StreamParser) orelse return null;
    parser.* = .{};
    parser.cfg = normalizeStreamConfig(config);
    parser.on_headers = on_headers;
    parser.on_data = on_data;
    parser.ctx = ctx;
    return parser;
}
export fn if_http_stream_parser_destroy(parser: ?*StreamParser) callconv(.c) void {
    const p = parser orelse return;
    p.deinit();
    c.free(p);
}
export fn if_http_stream_parser_feed(parser: ?*StreamParser, data: ?[*]const u8, len: usize, consumed: ?*usize) callconv(.c) c_int {
    const p = parser orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var used: usize = 0;
    const rc = p.feed(if (data) |d| d else "", len, &used);
    if (consumed) |out| out.* = used;
    return rc;
}
export fn if_http_stream_parser_finish(parser: ?*StreamParser) callconv(.c) c_int {
    const p = parser orelse return abi.ERR_INVALID;
    return p.finish();
}
export fn if_http_stream_parser_state(parser: ?*const StreamParser, status_out: ?*c_int, raw_body_out: ?*u64, decoded_out: ?*u64) callconv(.c) c_int {
    const p = parser orelse return -1;
    if (status_out) |out| out.* = p.status;
    if (raw_body_out) |out| out.* = p.raw_body_bytes;
    if (decoded_out) |out| out.* = p.decoder.finalStage().total_out;
    return switch (p.state) {
        .headers => 0,
        .body_length, .chunk_size, .chunk_data, .chunk_crlf, .trailers, .body_close, .finishing => 1,
        .done => 2,
        .failed => 3,
    };
}

fn streamHeaderValue(text: [*]const u8, len: usize, name: []const u8, out: [*]u8, cap: usize) ?usize {
    var line: usize = 0;
    var first = true;
    while (line < len) {
        var end = line;
        while (end < len and text[end] != '\n') end += 1;
        var n = end - line;
        if (n > 0 and text[line + n - 1] == '\r') n -= 1;
        if (!first and n > 0) {
            var colon: usize = 0;
            while (colon < n and text[line + colon] != ':') colon += 1;
            if (colon < n and ciEqSlice(text[line .. line + colon], name)) {
                var vstart = line + colon + 1;
                var vend = line + n;
                while (vstart < vend and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
                while (vend > vstart and (text[vend - 1] == ' ' or text[vend - 1] == '\t')) vend -= 1;
                const vlen = vend - vstart;
                if (vlen + 1 > cap) return null;
                if (vlen > 0) _ = c.memcpy(out, text + vstart, vlen);
                out[vlen] = 0;
                return vlen;
            }
        }
        first = false;
        if (end >= len) break;
        line = end + 1;
    }
    return null;
}

const StreamSink = struct {
    cfg: StreamCfg = .{},
    on_headers: ?StreamHeadersFn = null,
    on_data: ?StreamDataFn = null,
    ctx: ?*anyopaque = null,
    status: c_int = 0,
    headers_seen: bool = false,
    redirects_left: c_int = 0,
    location: ?[*:0]u8 = null,
    host: [*:0]const u8 = "",
    path: [*:0]const u8 = "/",
    port: c_int = 80,
    is_https: bool = false,
    validate_range: bool = false,
    range_start: u64 = 0,
    range_end: i64 = -1,
    range_total: i64 = -1,
    range_expected_len: ?u64 = null,
    raw_body_bytes: u64 = 0,
    decoder: BodyDecoder = .{},
    decoder_ready: bool = false,
    discard_body: bool = false,
    content_length: ?u64 = null,
    url: [*:0]const u8 = "",
    headers_copy: ?[*]u8 = null,
    headers_copy_len: usize = 0,
    tee: ?[*]u8 = null,
    tee_len: usize = 0,
    tee_cap: usize = 0,
    tee_overflow: bool = false,
    cacheable: bool = false,

    fn deinit(self: *StreamSink) void {
        c.free(self.location);
        c.free(self.headers_copy);
        c.free(self.tee);
        self.decoder.deinit();
    }
    fn resetTee(self: *StreamSink) void {
        c.free(self.headers_copy);
        self.headers_copy = null;
        self.headers_copy_len = 0;
        self.tee_len = 0;
        self.tee_overflow = false;
    }
    fn teeAppend(self: *StreamSink, data: [*]const u8, len: usize) void {
        if (!self.cacheable or self.tee_overflow) return;
        const limit = @min(8 * 1024 * 1024, self.cfg.max_buffered);
        if (len > limit or self.tee_len > limit - len) {
            self.tee_overflow = true;
            return;
        }
        if (self.tee_len + len > self.tee_cap) {
            var ncap: usize = if (self.tee_cap == 0) 65536 else self.tee_cap;
            while (ncap < self.tee_len + len) ncap *= 2;
            const raw = c.realloc(self.tee, ncap) orelse {
                self.tee_overflow = true;
                return;
            };
            self.tee = @ptrCast(raw);
            self.tee_cap = ncap;
        }
        if (len > 0) _ = c.memcpy(self.tee.? + self.tee_len, data, len);
        self.tee_len += len;
    }
    fn observeHeaders(self: *StreamSink, text: [*]const u8, len: usize) void {
        var line: usize = 0;
        var first = true;
        while (line < len) {
            var end = line;
            while (end < len and text[end] != '\n') end += 1;
            var n = end - line;
            if (n > 0 and text[line + n - 1] == '\r') n -= 1;
            if (!first and n > 0) {
                var colon: usize = 0;
                while (colon < n and text[line + colon] != ':') colon += 1;
                if (colon < n) {
                    const name = text[line .. line + colon];
                    var vstart = line + colon + 1;
                    var vend = line + n;
                    while (vstart < vend and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
                    while (vend > vstart and (text[vend - 1] == ' ' or text[vend - 1] == '\t')) vend -= 1;
                    const value = abi.dupeZN(text + vstart, vend - vstart);
                    if (value) |v| {
                        if (ciEqSlice(name, "set-cookie")) {
                            storeCookieCtx(self.host, self.is_https, self.path, v, null);
                        } else if (ciEqSlice(name, "strict-transport-security") and self.is_https) {
                            hstsStore(self.host, v);
                        } else if (ciEqSlice(name, "alt-svc") and self.is_https) {
                            altSvcStore(self.host, self.port, v);
                        }
                        c.free(v);
                    }
                }
            }
            first = false;
            if (end >= len) break;
            line = end + 1;
        }
    }
    fn handleHeaders(self: *StreamSink, status: c_int, text: [*:0]const u8, len: usize) c_int {
        if (self.headers_seen) return abi.OK;
        self.headers_seen = true;
        self.status = status;
        self.observeHeaders(text, len);
        const is_redirect = status == 301 or status == 302 or status == 303 or status == 307 or status == 308;
        if (is_redirect and self.redirects_left > 0) {
            var loc_buf: [8192]u8 = undefined;
            if (streamHeaderValue(text, len, "location", &loc_buf, loc_buf.len)) |loc_len| {
                if (loc_len > 0) {
                    self.location = abi.dupeZN(&loc_buf, loc_len) orelse return abi.ERR_OOM;
                    self.discard_body = true;
                    return 2;
                }
            }
        }
        if (self.validate_range) {
            var cr_buf: [256]u8 = undefined;
            const cr_len = streamHeaderValue(text, len, "content-range", &cr_buf, cr_buf.len);
            if (status == 416) {
                if (cr_len != null) {
                    var s0: u64 = 0;
                    var e0: u64 = 0;
                    var total: i64 = -1;
                    _ = if_http_parse_content_range(@ptrCast(&cr_buf), &s0, &e0, &total);
                    self.range_total = total;
                }
                return abi.ERR_NOT_FOUND;
            }
            if (status != 206) return abi.ERR_UNSUPPORTED;
            if (cr_len == null) return abi.ERR_PARSE;
            var got_start: u64 = 0;
            var got_end: u64 = 0;
            var total: i64 = -1;
            if (if_http_parse_content_range(@ptrCast(&cr_buf), &got_start, &got_end, &total) != abi.OK) return abi.ERR_PARSE;
            if (got_start != self.range_start) return abi.ERR_PARSE;
            if (self.range_end >= 0 and got_end > @as(u64, @intCast(self.range_end))) return abi.ERR_PARSE;
            self.range_total = total;
            self.range_expected_len = got_end - got_start;
        }
        if (self.cacheable and !self.discard_body) {
            self.resetTee();
            self.headers_copy = abi.allocBytes(len + 1) orelse return abi.ERR_OOM;
            if (len > 0) _ = c.memcpy(self.headers_copy.?, text, len);
            self.headers_copy.?[len] = 0;
            self.headers_copy_len = len;
        }
        var cl_buf: [64]u8 = undefined;
        if (streamHeaderValue(text, len, "content-length", &cl_buf, cl_buf.len)) |cl_len| {
            var v: u64 = 0;
            var ok = cl_len > 0;
            for (cl_buf[0..cl_len]) |ch| {
                if (ch < '0' or ch > '9') {
                    ok = false;
                    break;
                }
                v = v * 10 + (ch - '0');
            }
            if (ok) self.content_length = v;
        }
        if (self.on_headers) |cb| {
            const rc = cb(self.ctx, status, text, len);
            if (rc == 2) self.discard_body = true;
            return rc;
        }
        return abi.OK;
    }
};

fn streamSinkHeaders(ctx: ?*anyopaque, status: c_int, text: [*:0]const u8, len: usize) callconv(.c) c_int {
    const sink: *StreamSink = @ptrCast(@alignCast(ctx.?));
    return sink.handleHeaders(status, text, len);
}
fn streamSinkData(ctx: ?*anyopaque, data: [*]const u8, len: usize) callconv(.c) c_int {
    const sink: *StreamSink = @ptrCast(@alignCast(ctx.?));
    sink.teeAppend(data, len);
    if (sink.on_data) |cb| return cb(sink.ctx, data, len);
    return abi.OK;
}
fn cacheStoreStream(url: [*:0]const u8, status: c_int, text: [*]const u8, text_len: usize, body: ?[*]const u8, body_len: usize) void {
    var resp: abi.HttpResponse = undefined;
    _ = c.memset(&resp, 0, @sizeOf(abi.HttpResponse));
    if_buf_init(&resp.body);
    defer if_http_response_free(&resp);
    resp.status = status;
    var count: usize = 0;
    var line: usize = 0;
    var first = true;
    while (line < text_len) {
        var end = line;
        while (end < text_len and text[end] != '\n') end += 1;
        var n = end - line;
        if (n > 0 and text[line + n - 1] == '\r') n -= 1;
        if (!first and n > 0) {
            var colon: usize = 0;
            while (colon < n and text[line + colon] != ':') colon += 1;
            if (colon < n) count += 1;
        }
        first = false;
        if (end >= text_len) break;
        line = end + 1;
    }
    if (count > 0) {
        const raw = c.calloc(count, @sizeOf(http2.Net2OwnedHeader)) orelse return;
        resp.headers = @ptrCast(@alignCast(raw));
        resp.header_len = count;
        var idx: usize = 0;
        line = 0;
        first = true;
        while (line < text_len and idx < count) {
            var end = line;
            while (end < text_len and text[end] != '\n') end += 1;
            var n = end - line;
            if (n > 0 and text[line + n - 1] == '\r') n -= 1;
            if (!first and n > 0) {
                var colon: usize = 0;
                while (colon < n and text[line + colon] != ':') colon += 1;
                if (colon < n) {
                    var vstart = line + colon + 1;
                    var vend = line + n;
                    while (vstart < vend and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
                    while (vend > vstart and (text[vend - 1] == ' ' or text[vend - 1] == '\t')) vend -= 1;
                    resp.headers.?[idx].name = abi.dupeZN(text + line, colon);
                    resp.headers.?[idx].value = abi.dupeZN(text + vstart, vend - vstart);
                    idx += 1;
                }
            }
            first = false;
            if (end >= text_len) break;
            line = end + 1;
        }
    }
    if (body_len > 0) {
        if (if_buf_append(&resp.body, body.?, body_len) != abi.OK) return;
    }
    maybeStoreCompressionDictionary(url, &resp);
    cacheStore(url, &resp);
}
fn streamServeFreshCache(url: [*:0]const u8, sink: *StreamSink, err: ?[*]u8, errcap: usize) ?c_int {
    const now = nowUnixNet();
    var fresh = false;
    const key = cacheKeyAlloc(url) orelse return null;
    defer c.free(key);
    cacheLock();
    for (0..128) |i| {
        const entry = cache_entries[i] orelse continue;
        const entry_url = entry.url orelse continue;
        if (c.strcmp(entry_url, key) != 0) continue;
        fresh = !entry.no_cache and now < entry.fresh_until;
        break;
    }
    cacheUnlock();
    if (!fresh) return null;
    var resp: abi.HttpResponse = undefined;
    _ = c.memset(&resp, 0, @sizeOf(abi.HttpResponse));
    if_buf_init(&resp.body);
    defer if_http_response_free(&resp);
    if (cacheFill(url, &resp, err, errcap) != abi.OK) return null;
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    _ = if_buf_appendf(&text, "HTTP/1.1 %d\r\n", resp.status);
    for (0..resp.header_len) |i| {
        const name = resp.headers.?[i].name orelse continue;
        const value = resp.headers.?[i].value orelse continue;
        if (ciEqZ(name, "content-encoding") or ciEqZ(name, "content-length") or ciEqZ(name, "transfer-encoding")) continue;
        _ = if_buf_append_str(&text, name);
        _ = if_buf_append_str(&text, ": ");
        _ = if_buf_append_str(&text, value);
        _ = if_buf_append_str(&text, "\r\n");
    }
    _ = if_buf_appendf(&text, "Content-Length: %zu\r\n\r\n", resp.body.len);
    sink.status = resp.status;
    sink.headers_seen = true;
    sink.observeHeaders(text.data.?, text.len);
    if (sink.on_headers) |cb| {
        const rc = cb(sink.ctx, resp.status, if_buf_cstr(&text) orelse "", text.len);
        if (rc == 2) return abi.OK;
        if (rc < 0) return rc;
        if (rc == 1) return 1;
    }
    var off: usize = 0;
    while (off < resp.body.len) {
        const take = @min(resp.body.len - off, sink.cfg.max_chunk);
        if (sink.cfg.max_body > 0 and off + take > sink.cfg.max_body) return abi.ERR_NETWORK;
        if (sink.on_data) |cb| {
            const rc = cb(sink.ctx, resp.body.data.? + off, take);
            if (rc != 0) return rc;
        }
        off += take;
    }
    sink.raw_body_bytes = resp.body.len;
    return abi.OK;
}
fn streamH2Headers(ctx: ?*anyopaque, stream_id: u32, status: c_int, headers: ?[*]const http2.Net2OwnedHeader, count: usize) callconv(.c) c_int {
    _ = stream_id;
    const sink: *StreamSink = @ptrCast(@alignCast(ctx.?));
    if (sink.headers_seen) return abi.OK;
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    _ = if_buf_appendf(&text, "HTTP/2 %d\r\n", status);
    var encoding_buf: [128]u8 = @splat(0);
    var encoding_len: usize = 0;
    if (headers) |hs| {
        for (0..count) |i| {
            const name = hs[i].name orelse continue;
            const value = hs[i].value orelse continue;
            if (name[0] == ':') continue;
            _ = if_buf_append_str(&text, name);
            _ = if_buf_append_str(&text, ": ");
            _ = if_buf_append_str(&text, value);
            _ = if_buf_append_str(&text, "\r\n");
            if (ciEqZ(name, "content-encoding")) {
                const vlen = c.strlen(value);
                if (encoding_len > 0 and encoding_len + 1 < encoding_buf.len) {
                    encoding_buf[encoding_len] = ',';
                    encoding_len += 1;
                }
                if (encoding_len + vlen < encoding_buf.len) {
                    _ = c.memcpy(encoding_buf[encoding_len..].ptr, value, vlen);
                    encoding_len += vlen;
                }
            }
        }
    }
    _ = if_buf_append_str(&text, "\r\n");
    const text_ptr: [*:0]const u8 = if_buf_cstr(&text) orelse return abi.ERR_OOM;
    const rc = sink.handleHeaders(status, text_ptr, text.len);
    if (rc != abi.OK) return rc;
    if (!sink.discard_body and status != 204 and status != 304 and (sink.cfg.flags & STREAM_NO_BODY == 0)) {
        const encoding: ?[]const u8 = if (encoding_len > 0) encoding_buf[0..encoding_len] else null;
        const drc = sink.decoder.setup(encoding, sink.cfg, streamSinkData, sink);
        if (drc != abi.OK) return drc;
        sink.decoder_ready = true;
    }
    return abi.OK;
}
fn streamH2Data(ctx: ?*anyopaque, stream_id: u32, data: [*]const u8, len: usize) callconv(.c) c_int {
    _ = stream_id;
    const sink: *StreamSink = @ptrCast(@alignCast(ctx.?));
    sink.raw_body_bytes += len;
    if (sink.discard_body or !sink.decoder_ready) return abi.OK;
    var used: usize = 0;
    const rc = sink.decoder.feed(data, len, &used);
    if (rc < 0) return rc;
    if (used < len) return 1;
    return abi.OK;
}

fn fetchHttp2Stream(is_https: bool, fd: Sock, tls_conn: ?*TlsConn, host: [*:0]const u8, port: c_int, default_port: c_int, path: [*:0]const u8, query: ?[*:0]const u8, req: *const RequestOpts, sink: *StreamSink, err: ?[*]u8, errcap: usize) c_int {
    const max_body64: u64 = if (sink.cfg.max_body > 0) @min(sink.cfg.max_body *| 2 +| 1048576, 1 << 62) else 1 << 62;
    const max_body: usize = @intCast(max_body64);
    const client = http2.clientCreate(max_body) orelse return abi.ERR_OOM;
    defer http2.clientDestroy(client);
    client.on_headers = streamH2Headers;
    client.on_data = streamH2Data;
    client.cb_ctx = sink;
    var authority_buf: [512]u8 = undefined;
    var authority: [*:0]const u8 = host;
    if (port != default_port) {
        if (c.strlen(host) + 7 >= authority_buf.len) return abi.ERR_INVALID;
        _ = c.snprintf(&authority_buf, authority_buf.len, "%s:%d", host, port);
        authority = @ptrCast(&authority_buf);
    }
    var path_buf: abi.Buf = undefined;
    if_buf_init(&path_buf);
    defer if_buf_free(&path_buf);
    _ = if_buf_append_str(&path_buf, path);
    if (query) |q| {
        if (q[0] != 0) {
            _ = if_buf_append_char(&path_buf, '?');
            _ = if_buf_append_str(&path_buf, q);
        }
    }
    const full_path: [*:0]const u8 = if_buf_cstr(&path_buf) orelse "/";
    var cookie_buf: abi.Buf = undefined;
    if_buf_init(&cookie_buf);
    defer if_buf_free(&cookie_buf);
    if (!req.omit_cookies) appendCookieHeader(&cookie_buf, host, path, is_https, req.method);
    var cookie_value: ?[*:0]const u8 = null;
    if (cookie_buf.len > 10) {
        const text: [*]u8 = cookie_buf.data.?;
        text[cookie_buf.len - 2] = 0;
        cookie_value = @ptrCast(text + 8);
    }
    const user_has_ae = req.headers_text != null and headersTextHasName(req.headers_text.?, "accept-encoding");
    var dictionary_ad = DictionaryAdvertisement{};
    const use_dictionary = is_https and sink.cfg.flags & STREAM_DECODE_CONTENT != 0 and !user_has_ae and (req.headers_text == null or !headersTextHasName(req.headers_text.?, "available-dictionary")) and selectCompressionDictionary(sink.url, &dictionary_ad);
    var headers: [48]http2.Net2Header = undefined;
    var extra_storage: [32][2][512]u8 = undefined;
    var count: usize = 0;
    headers[count] = .{ .name = ":method", .value = req.method, .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":scheme", .value = if (is_https) "https" else "http", .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":authority", .value = authority, .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":path", .value = full_path, .never_index = false };
    count += 1;
    headers[count] = .{ .name = "user-agent", .value = if_mobile_user_agent(), .never_index = false };
    count += 1;
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "sec-ch-ua")) {
        headers[count] = .{ .name = "sec-ch-ua", .value = "\"Not)A;Brand\";v=\"8\", \"Chromium\";v=\"138\", \"Google Chrome\";v=\"138\"", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-ch-ua-mobile", .value = if (uaIsMobile()) "?1" else "?0", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-ch-ua-platform", .value = if (uaIsMobile()) "\"Android\"" else "\"Linux\"", .never_index = false };
        count += 1;
    }
    if ((req.headers_text == null or !headersTextHasName(req.headers_text.?, "sec-fetch-dest")) and count + 5 < headers.len) {
        headers[count] = .{ .name = "sec-fetch-dest", .value = "empty", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-fetch-mode", .value = "cors", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-fetch-site", .value = secFetchSite(req.headers_text, host, port, is_https, false), .never_index = false };
        count += 1;
    }
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept")) {
        headers[count] = .{ .name = "accept", .value = "*/*", .never_index = false };
        count += 1;
    }
    if (!user_has_ae) {
        headers[count] = .{ .name = "accept-encoding", .value = if (sink.cfg.flags & STREAM_DECODE_CONTENT != 0) (if (use_dictionary) "gzip, deflate, br, zstd, dcb, dcz" else "gzip, deflate, br, zstd") else "identity", .never_index = false };
        count += 1;
        if (use_dictionary) {
            headers[count] = .{ .name = "available-dictionary", .value = @ptrCast(&dictionary_ad.available_buf), .never_index = true };
            count += 1;
            if (dictionary_ad.has_id) {
                headers[count] = .{ .name = "dictionary-id", .value = @ptrCast(&dictionary_ad.id_buf), .never_index = true };
                count += 1;
            }
        }
    }
    if (cookie_value) |value| {
        headers[count] = .{ .name = "cookie", .value = value, .never_index = true };
        count += 1;
    }
    if ((req.headers_text == null or !headersTextHasName(req.headers_text.?, "priority")) and count < headers.len) {
        headers[count] = .{ .name = "priority", .value = priorityValueFor(if (req.urgency <= 7) req.urgency else batchUrgency(sink.url), req.incremental), .never_index = false };
        count += 1;
    }
    if (req.headers_text) |text| {
        var pos: usize = 0;
        var extra: usize = 0;
        while (text[pos] != 0) {
            if (extra >= 32 or count >= headers.len) {
                setErr(err, errcap, "too many request headers");
                return abi.ERR_INVALID;
            }
            const line_start = pos;
            while (text[pos] != 0 and text[pos] != '\n') pos += 1;
            var line_end = pos;
            if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
            if (text[pos] == '\n') pos += 1;
            if (line_end <= line_start) continue;
            var colon: usize = line_start;
            while (colon < line_end and text[colon] != ':') colon += 1;
            if (colon >= line_end) continue;
            var vstart = colon + 1;
            while (vstart < line_end and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
            if (colon - line_start > 511 or line_end - vstart > 511) {
                setErr(err, errcap, "request header too large");
                return abi.ERR_INVALID;
            }
            const nlen = colon - line_start;
            const vlen = line_end - vstart;
            var k: usize = 0;
            while (k < nlen) : (k += 1) {
                var ch = text[line_start + k];
                if (ch >= 'A' and ch <= 'Z') ch += 32;
                extra_storage[extra][0][k] = ch;
            }
            extra_storage[extra][0][nlen] = 0;
            _ = c.memcpy(&extra_storage[extra][1], text + vstart, vlen);
            extra_storage[extra][1][vlen] = 0;
            headers[count] = .{ .name = @ptrCast(&extra_storage[extra][0]), .value = @ptrCast(&extra_storage[extra][1]), .never_index = false };
            count += 1;
            extra += 1;
        }
    }
    const stream_id = http2.clientRequest(client, &headers, count, req.body, req.body_len);
    if (stream_id == 0) {
        setErr(err, errcap, "failed to build HTTP/2 request");
        return abi.ERR_NETWORK;
    }
    const recv_buf = abi.allocBytes(sink.cfg.recv_bytes) orelse return abi.ERR_OOM;
    defer c.free(recv_buf);
    while (true) {
        if (fetchDeadlineExpired()) {
            setErr(err, errcap, "HTTP/2 response timed out");
            return abi.ERR_NETWORK;
        }
        const stream_before = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
        if (stream_before.ended) break;
        http2.clientFlushAllPending(client);
        var out_data: ?[*]const u8 = null;
        var out_len: usize = 0;
        http2.clientOutput(client, &out_data, &out_len);
        if (out_len > 0) {
            const send_rc = if (is_https) sendAllTls(tls_conn, out_data.?, out_len) else sendAll(fd, out_data.?, out_len);
            if (send_rc != abi.OK) {
                const stream_now = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
                if (stream_now.ended) break;
                setErr(err, errcap, "failed to send HTTP/2 request");
                return send_rc;
            }
            http2.clientClearOutput(client);
        }
        const stream = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
        if (stream.ended) break;
        if (stream.reset_error >= 0) {
            setErr(err, errcap, "HTTP/2 stream was reset by the server");
            return abi.ERR_NETWORK;
        }
        if (fetch_cancel_flag != null) {
            if (is_https) {
                if_tls_set_recv_timeout(tls_conn, 250);
            } else {
                sockSetRecvTimeoutMs(fd, 250);
            }
        }
        cancelSockArm(is_https, fd, tls_conn);
        const n = if (is_https) if_tls_read(tls_conn, recv_buf, sink.cfg.recv_bytes) else recv(fd, recv_buf, sink.cfg.recv_bytes, 0);
        cancelSockDisarm();
        if (n == -2 and is_https) continue;
        if (n < 0) {
            if (!is_https and (isInterrupted() or isRecvTimeoutNet())) continue;
            setErr(err, errcap, "failed to receive HTTP/2 response");
            return if (is_https) ERR_TLS else abi.ERR_NETWORK;
        }
        if (n == 0) {
            const stream_now = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
            if (stream_now.ended) break;
            setErr(err, errcap, "HTTP/2 connection closed before the response completed");
            return abi.ERR_NETWORK;
        }
        const feed_rc = http2.clientFeed(client, recv_buf, @intCast(n));
        if (feed_rc != abi.OK) {
            if (client.cb_error != 0) return client.cb_error;
            setErr(err, errcap, "invalid HTTP/2 response");
            return abi.ERR_PARSE;
        }
    }
    const stream = http2.clientStream(client, stream_id) orelse return abi.ERR_NETWORK;
    if (stream.cb_error != 0) return stream.cb_error;
    if (stream.status == 0 or !sink.headers_seen) {
        setErr(err, errcap, "HTTP/2 response had no status");
        return abi.ERR_PARSE;
    }
    if (sink.content_length) |cl| {
        if (sink.raw_body_bytes != cl and !sink.discard_body) {
            setErr(err, errcap, "HTTP/2 body length mismatch");
            return abi.ERR_PARSE;
        }
    }
    if (sink.decoder_ready and !sink.discard_body) {
        const rc = sink.decoder.finish();
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}

fn streamH3Headers(ctx: ?*anyopaque, stream_id: u64, headers: ?[*]const http2.Net2OwnedHeader, count: usize) callconv(.c) c_int {
    _ = stream_id;
    const sink: *StreamSink = @ptrCast(@alignCast(ctx.?));
    if (sink.headers_seen) return abi.OK;
    var status: c_int = 0;
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    var encoding_buf: [128]u8 = @splat(0);
    var encoding_len: usize = 0;
    if (headers) |hs| {
        for (0..count) |i| {
            const name = hs[i].name orelse continue;
            const value = hs[i].value orelse continue;
            if (ciEqZ(name, ":status")) {
                status = @intCast(c.strtol(value, null, 10));
                continue;
            }
            if (name[0] == ':') continue;
            if (text.len == 0) _ = if_buf_appendf(&text, "HTTP/3 %d\r\n", status);
            _ = if_buf_append_str(&text, name);
            _ = if_buf_append_str(&text, ": ");
            _ = if_buf_append_str(&text, value);
            _ = if_buf_append_str(&text, "\r\n");
            if (ciEqZ(name, "content-encoding")) {
                const vlen = c.strlen(value);
                if (encoding_len > 0 and encoding_len + 1 < encoding_buf.len) {
                    encoding_buf[encoding_len] = ',';
                    encoding_len += 1;
                }
                if (encoding_len + vlen < encoding_buf.len) {
                    _ = c.memcpy(encoding_buf[encoding_len..].ptr, value, vlen);
                    encoding_len += vlen;
                }
            }
        }
    }
    if (status == 0) return abi.ERR_PARSE;
    if (text.len == 0) _ = if_buf_appendf(&text, "HTTP/3 %d\r\n", status);
    _ = if_buf_append_str(&text, "\r\n");
    const text_ptr: [*:0]const u8 = if_buf_cstr(&text) orelse return abi.ERR_OOM;
    const rc = sink.handleHeaders(status, text_ptr, text.len);
    if (rc != abi.OK) return rc;
    if (!sink.discard_body and status != 204 and status != 304 and (sink.cfg.flags & STREAM_NO_BODY == 0)) {
        const encoding: ?[]const u8 = if (encoding_len > 0) encoding_buf[0..encoding_len] else null;
        const drc = sink.decoder.setup(encoding, sink.cfg, streamSinkData, sink);
        if (drc != abi.OK) return drc;
        sink.decoder_ready = true;
    }
    return abi.OK;
}
fn streamH3Data(ctx: ?*anyopaque, stream_id: u64, data: [*]const u8, len: usize) callconv(.c) c_int {
    _ = stream_id;
    const sink: *StreamSink = @ptrCast(@alignCast(ctx.?));
    sink.raw_body_bytes += len;
    if (sink.discard_body or !sink.decoder_ready) return abi.OK;
    var used: usize = 0;
    const rc = sink.decoder.feed(data, len, &used);
    if (rc < 0) return rc;
    if (used < len) return 1;
    return abi.OK;
}
fn tryAltSvcH3Stream(url: [*:0]const u8, host: [*:0]const u8, connect_host: [*:0]const u8, port: c_int, path: [*:0]const u8, query: ?[*:0]const u8, req: *const RequestOpts, sink: *StreamSink, err: ?[*]u8, errcap: usize) ?c_int {
    if (!if_http_alt_svc_should_try(true, false, req.method, req.body_len)) return null;
    if (envValue(&.{"IF_DISABLE_H3"})) |value| {
        if (ciEqSlice(value, "1")) return null;
    }
    var alt_host_buf: [256]u8 = undefined;
    var alt_port: c_int = 0;
    if (!if_http_alt_svc_lookup(host, port, &alt_host_buf, alt_host_buf.len, &alt_port)) return null;
    if (alt_port <= 0 or alt_port > 65535 or port <= 0 or port > 65535) return null;
    const alt_host: [*:0]const u8 = @ptrCast(&alt_host_buf);
    const h3_mode = h3OriginMode(host, port);
    if (h3_mode == h3_mode_skip) return null;
    if (h3_mode == h3_mode_probe) {
        h3ProbeStart(alt_host, alt_port, host, port, connect_host, path);
        return null;
    }
    var h3_ok = false;
    defer h3OriginResult(host, port, h3_ok);
    var bundle_opt: ?*CaBundle = null;
    if (loadCaBundle(&bundle_opt, err, errcap) != abi.OK) return null;
    const bundle = bundle_opt.?;
    defer freeCaBundle(bundle);
    if (bundle.count > 16384) return null;
    var path_buf: abi.Buf = undefined;
    if_buf_init(&path_buf);
    defer if_buf_free(&path_buf);
    _ = if_buf_append_str(&path_buf, path);
    if (query) |q| {
        if (q[0] != 0) {
            _ = if_buf_append_char(&path_buf, '?');
            _ = if_buf_append_str(&path_buf, q);
        }
    }
    const full_path: [*:0]const u8 = if_buf_cstr(&path_buf) orelse return abi.ERR_OOM;
    var headers_buf: abi.Buf = undefined;
    if_buf_init(&headers_buf);
    defer if_buf_free(&headers_buf);
    const custom = req.headers_text;
    if (custom == null or !headersTextHasName(custom.?, "accept")) {
        _ = if_buf_append_str(&headers_buf, "Accept: */*\r\n");
    }
    if (custom == null or !headersTextHasName(custom.?, "user-agent")) {
        _ = if_buf_append_str(&headers_buf, "User-Agent: ");
        _ = if_buf_append_str(&headers_buf, if_mobile_user_agent());
        _ = if_buf_append_str(&headers_buf, "\r\n");
    }
    appendClientHints(&headers_buf, custom);
    appendSecFetch(&headers_buf, custom, false, host, port, true);
    if (sink.cfg.flags & STREAM_DECODE_CONTENT == 0 and (custom == null or !headersTextHasName(custom.?, "accept-encoding"))) {
        _ = if_buf_append_str(&headers_buf, "Accept-Encoding: identity\r\n");
    }
    if (!req.omit_cookies) appendCookieHeader(&headers_buf, host, path, true, req.method);
    appendPriorityHeaderText(&headers_buf, req, url);
    if (custom) |text| {
        _ = if_buf_append_str(&headers_buf, text);
        if (headers_buf.len == 0 or headers_buf.data.?[headers_buf.len - 1] != '\n') {
            _ = if_buf_append_str(&headers_buf, "\r\n");
        }
    }
    const headers_text: [*:0]const u8 = if_buf_cstr(&headers_buf) orelse "";
    sink.url = url;
    sink.host = host;
    sink.path = path;
    sink.port = port;
    sink.is_https = true;
    const opts = TlsOptions{
        .hostname = connect_host,
        .alpn = "h3",
        .ca_der = null,
        .ca_der_len = 0,
        .ca_pem = bundle.data,
        .ca_pem_len = bundle.len,
        .now_unix = 0,
        .timeout_ms = h3TimeoutMs(),
        .flags = 0,
    };
    var status: c_int = 0;
    const rc = if_h3_request_udp_stream(alt_host, @intCast(alt_port), host, @intCast(port), req.method, full_path, headers_text, req.body, req.body_len, &opts, h3TimeoutMs(), streamH3Headers, streamH3Data, sink, &status);
    h3_ok = sink.headers_seen and status != 0;
    if (rc != abi.OK or status == 0 or !sink.headers_seen) {
        if (!sink.headers_seen and rc != 1) {
            altSvcClearOrigin(host, port);
            sink.status = 0;
            sink.decoder.deinit();
            sink.decoder = .{};
            sink.decoder_ready = false;
            sink.raw_body_bytes = 0;
            sink.resetTee();
            return null;
        }
        if (rc == abi.OK) return abi.ERR_PARSE;
        return rc;
    }
    if (sink.content_length) |cl| {
        if (sink.raw_body_bytes != cl and !sink.discard_body) {
            setErr(err, errcap, "HTTP/3 body length mismatch");
            return abi.ERR_PARSE;
        }
    }
    if (sink.decoder_ready and !sink.discard_body) {
        const drc = sink.decoder.finish();
        if (drc != abi.OK) return drc;
    }
    return abi.OK;
}

const SharedStreamEvent = struct {
    next: ?*SharedStreamEvent = null,
    kind: u8 = 0,
    status: c_int = 0,
    headers: ?[*]http2.Net2OwnedHeader = null,
    header_count: usize = 0,
    data: ?[*]u8 = null,
    data_len: usize = 0,
};
const SharedStreamQueue = struct {
    lock_word: i32 = 0,
    head: ?*SharedStreamEvent = null,
    tail: ?*SharedStreamEvent = null,
    bytes: usize = 0,
    events: usize = 0,
    fn lock(self: *SharedStreamQueue) void {
        while (@atomicRmw(i32, &self.lock_word, .Xchg, 1, .acquire) != 0) { spinYield(); }
    }
    fn unlock(self: *SharedStreamQueue) void {
        @atomicStore(i32, &self.lock_word, 0, .release);
    }
    fn push(self: *SharedStreamQueue, ev: *SharedStreamEvent) bool {
        self.lock();
        defer self.unlock();
        if (self.events >= 1024 or ev.data_len > 2 * 1024 * 1024 or self.bytes > 2 * 1024 * 1024 - ev.data_len) return false;
        ev.next = null;
        if (self.tail) |tail| {
            tail.next = ev;
        } else {
            self.head = ev;
        }
        self.tail = ev;
        self.bytes += ev.data_len;
        self.events += 1;
        return true;
    }
    fn pop(self: *SharedStreamQueue) ?*SharedStreamEvent {
        self.lock();
        defer self.unlock();
        const ev = self.head orelse return null;
        self.head = ev.next;
        if (self.head == null) self.tail = null;
        self.bytes -= @min(self.bytes, ev.data_len);
        self.events -= 1;
        ev.next = null;
        return ev;
    }
    fn deinit(self: *SharedStreamQueue) void {
        while (self.pop()) |ev| freeSharedStreamEvent(ev);
    }
};
fn freeSharedStreamEvent(ev: *SharedStreamEvent) void {
    freeOwnedHeadersNet(ev.headers, ev.header_count);
    c.free(ev.data);
    c.free(ev);
}
fn sharedStreamQueueHeaders(ctx: ?*anyopaque, stream_id: u32, status: c_int, headers: ?[*]const http2.Net2OwnedHeader, count: usize) callconv(.c) c_int {
    _ = stream_id;
    const queue: *SharedStreamQueue = @ptrCast(@alignCast(ctx.?));
    const raw = c.calloc(1, @sizeOf(SharedStreamEvent)) orelse return abi.ERR_OOM;
    const ev: *SharedStreamEvent = @ptrCast(@alignCast(raw));
    ev.kind = 1;
    ev.status = status;
    if (count > 0) {
        const hraw = c.calloc(count, @sizeOf(http2.Net2OwnedHeader)) orelse {
            c.free(ev);
            return abi.ERR_OOM;
        };
        ev.headers = @ptrCast(@alignCast(hraw));
        ev.header_count = count;
        if (headers) |hs| {
            for (0..count) |i| {
                if (hs[i].name) |name| ev.headers.?[i].name = abi.dupeZ(name);
                if (hs[i].value) |value| ev.headers.?[i].value = abi.dupeZ(value);
                if ((hs[i].name != null and ev.headers.?[i].name == null) or (hs[i].value != null and ev.headers.?[i].value == null)) {
                    freeSharedStreamEvent(ev);
                    return abi.ERR_OOM;
                }
            }
        }
    }
    if (!queue.push(ev)) {
        freeSharedStreamEvent(ev);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
fn sharedStreamQueueData(ctx: ?*anyopaque, stream_id: u32, data: [*]const u8, len: usize) callconv(.c) c_int {
    _ = stream_id;
    const queue: *SharedStreamQueue = @ptrCast(@alignCast(ctx.?));
    const raw = c.calloc(1, @sizeOf(SharedStreamEvent)) orelse return abi.ERR_OOM;
    const ev: *SharedStreamEvent = @ptrCast(@alignCast(raw));
    ev.kind = 2;
    ev.data_len = len;
    if (len > 0) {
        ev.data = abi.allocBytes(len) orelse {
            c.free(ev);
            return abi.ERR_OOM;
        };
        _ = c.memcpy(ev.data.?, data, len);
    }
    if (!queue.push(ev)) {
        freeSharedStreamEvent(ev);
        return abi.ERR_OOM;
    }
    return abi.OK;
}
fn streamSinkResetForRetry(sink: *StreamSink) void {
    sink.status = 0;
    sink.headers_seen = false;
    sink.discard_body = false;
    sink.decoder.deinit();
    sink.decoder = .{};
    sink.decoder_ready = false;
    sink.raw_body_bytes = 0;
    sink.content_length = null;
    c.free(sink.location);
    sink.location = null;
    sink.range_total = -1;
    sink.range_expected_len = null;
    sink.resetTee();
}
fn fetchHttp2StreamShared(sh: *SharedH2, host: [*:0]const u8, port: c_int, default_port: c_int, path: [*:0]const u8, query: ?[*:0]const u8, req: *const RequestOpts, sink: *StreamSink, err: ?[*]u8, errcap: usize) c_int {
    const client = sh.client;
    var authority_buf: [512]u8 = undefined;
    var authority: [*:0]const u8 = host;
    if (port != default_port) {
        if (c.strlen(host) + 7 >= authority_buf.len) return abi.ERR_INVALID;
        _ = c.snprintf(&authority_buf, authority_buf.len, "%s:%d", host, port);
        authority = @ptrCast(&authority_buf);
    }
    var path_buf: abi.Buf = undefined;
    if_buf_init(&path_buf);
    defer if_buf_free(&path_buf);
    _ = if_buf_append_str(&path_buf, path);
    if (query) |q| {
        if (q[0] != 0) {
            _ = if_buf_append_char(&path_buf, '?');
            _ = if_buf_append_str(&path_buf, q);
        }
    }
    const full_path: [*:0]const u8 = if_buf_cstr(&path_buf) orelse "/";
    var cookie_buf: abi.Buf = undefined;
    if_buf_init(&cookie_buf);
    defer if_buf_free(&cookie_buf);
    if (!req.omit_cookies) appendCookieHeader(&cookie_buf, host, path, true, req.method);
    var cookie_value: ?[*:0]const u8 = null;
    if (cookie_buf.len > 10) {
        const text: [*]u8 = cookie_buf.data.?;
        text[cookie_buf.len - 2] = 0;
        cookie_value = @ptrCast(text + 8);
    }
    const user_has_ae = req.headers_text != null and headersTextHasName(req.headers_text.?, "accept-encoding");
    var dictionary_ad = DictionaryAdvertisement{};
    const use_dictionary = sink.cfg.flags & STREAM_DECODE_CONTENT != 0 and !user_has_ae and (req.headers_text == null or !headersTextHasName(req.headers_text.?, "available-dictionary")) and selectCompressionDictionary(sink.url, &dictionary_ad);
    var headers: [48]http2.Net2Header = undefined;
    var extra_storage: [32][2][512]u8 = undefined;
    var count: usize = 0;
    headers[count] = .{ .name = ":method", .value = req.method, .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":scheme", .value = "https", .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":authority", .value = authority, .never_index = false };
    count += 1;
    headers[count] = .{ .name = ":path", .value = full_path, .never_index = false };
    count += 1;
    headers[count] = .{ .name = "user-agent", .value = if_mobile_user_agent(), .never_index = false };
    count += 1;
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "sec-ch-ua")) {
        headers[count] = .{ .name = "sec-ch-ua", .value = "\"Not)A;Brand\";v=\"8\", \"Chromium\";v=\"138\", \"Google Chrome\";v=\"138\"", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-ch-ua-mobile", .value = if (uaIsMobile()) "?1" else "?0", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-ch-ua-platform", .value = if (uaIsMobile()) "\"Android\"" else "\"Linux\"", .never_index = false };
        count += 1;
    }
    if ((req.headers_text == null or !headersTextHasName(req.headers_text.?, "sec-fetch-dest")) and count + 5 < headers.len) {
        headers[count] = .{ .name = "sec-fetch-dest", .value = "empty", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-fetch-mode", .value = "cors", .never_index = false };
        count += 1;
        headers[count] = .{ .name = "sec-fetch-site", .value = secFetchSite(req.headers_text, host, port, true, false), .never_index = false };
        count += 1;
    }
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept")) {
        headers[count] = .{ .name = "accept", .value = "*/*", .never_index = false };
        count += 1;
    }
    if (!user_has_ae) {
        headers[count] = .{ .name = "accept-encoding", .value = if (sink.cfg.flags & STREAM_DECODE_CONTENT != 0) (if (use_dictionary) "gzip, deflate, br, zstd, dcb, dcz" else "gzip, deflate, br, zstd") else "identity", .never_index = false };
        count += 1;
        if (use_dictionary) {
            headers[count] = .{ .name = "available-dictionary", .value = @ptrCast(&dictionary_ad.available_buf), .never_index = true };
            count += 1;
            if (dictionary_ad.has_id) {
                headers[count] = .{ .name = "dictionary-id", .value = @ptrCast(&dictionary_ad.id_buf), .never_index = true };
                count += 1;
            }
        }
    }
    if (cookie_value) |value| {
        headers[count] = .{ .name = "cookie", .value = value, .never_index = true };
        count += 1;
    }
    if ((req.headers_text == null or !headersTextHasName(req.headers_text.?, "priority")) and count < headers.len) {
        headers[count] = .{ .name = "priority", .value = priorityValueFor(if (req.urgency <= 7) req.urgency else batchUrgency(sink.url), req.incremental), .never_index = false };
        count += 1;
    }
    if (req.headers_text) |text| {
        var pos: usize = 0;
        var extra: usize = 0;
        while (text[pos] != 0) {
            if (extra >= 32 or count >= headers.len) {
                setErr(err, errcap, "too many request headers");
                return abi.ERR_INVALID;
            }
            const line_start = pos;
            while (text[pos] != 0 and text[pos] != '\n') pos += 1;
            var line_end = pos;
            if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
            if (text[pos] == '\n') pos += 1;
            if (line_end <= line_start) continue;
            var colon: usize = line_start;
            while (colon < line_end and text[colon] != ':') colon += 1;
            if (colon >= line_end) continue;
            var vstart = colon + 1;
            while (vstart < line_end and (text[vstart] == ' ' or text[vstart] == '\t')) vstart += 1;
            if (colon - line_start > 511 or line_end - vstart > 511) {
                setErr(err, errcap, "request header too large");
                return abi.ERR_INVALID;
            }
            const nlen = colon - line_start;
            const vlen = line_end - vstart;
            var k: usize = 0;
            while (k < nlen) : (k += 1) {
                var ch = text[line_start + k];
                if (ch >= 'A' and ch <= 'Z') ch += 32;
                extra_storage[extra][0][k] = ch;
            }
            extra_storage[extra][0][nlen] = 0;
            _ = c.memcpy(&extra_storage[extra][1], text + vstart, vlen);
            extra_storage[extra][1][vlen] = 0;
            headers[count] = .{ .name = @ptrCast(&extra_storage[extra][0]), .value = @ptrCast(&extra_storage[extra][1]), .never_index = false };
            count += 1;
            extra += 1;
        }
    }
    var queue = SharedStreamQueue{};
    defer queue.deinit();
    var stream_id: u32 = 0;
    while (true) {
        if (fetchDeadlineExpired()) {
            setErr(err, errcap, "HTTP/2 response timed out");
            return abi.ERR_NETWORK;
        }
        http2.clientLock(client);
        const active = http2.clientActiveStreams(client);
        const cap = @min(client.peer_max_concurrent, 32);
        if (active < cap) {
            stream_id = http2.clientRequestEx(client, &headers, count, req.body, req.body_len, sharedStreamQueueHeaders, sharedStreamQueueData, &queue, true);
            http2.clientUnlock(client);
            if (stream_id != 0) _ = h2SharedFlush(sh);
            break;
        }
        http2.clientUnlock(client);
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 2000000 };
        _ = nanosleep(&ts, null);
    }
    if (stream_id == 0) {
        setErr(err, errcap, "failed to build HTTP/2 request");
        return abi.ERR_NETWORK;
    }
    var final_rc: c_int = abi.OK;
    var finished = false;
    while (!finished) {
        if (fetchDeadlineExpired()) {
            final_rc = abi.ERR_NETWORK;
            setErr(err, errcap, "HTTP/2 response timed out");
            break;
        }
        if (queue.pop()) |ev| {
            const ev_kind = ev.kind;
            const ev_len = ev.data_len;
            var rc: c_int = abi.OK;
            if (ev_kind == 1) {
                rc = streamH2Headers(sink, stream_id, ev.status, ev.headers, ev.header_count);
            } else if (ev_kind == 2) {
                fetchDeadlineProgress(ev_len);
                rc = streamH2Data(sink, stream_id, ev.data orelse @ptrFromInt(0x1000), ev_len);
            }
            freeSharedStreamEvent(ev);
            if (rc == 2 and sink.discard_body) {
                finished = true;
                final_rc = abi.OK;
                break;
            }
            if (rc != abi.OK) {
                final_rc = rc;
                break;
            }
            if (ev_kind == 2 and ev_len > 0) {
                http2.clientLock(client);
                if (http2.clientStream(client, stream_id)) |st| {
                    if (!st.ended) {
                        http2.clientStreamWindowUpdate(client, stream_id, @intCast(@min(ev_len, 0x7fffffff)));
                    }
                }
                http2.clientUnlock(client);
                _ = h2SharedFlush(sh);
            }
            continue;
        }
        http2.clientLock(client);
        const st = http2.clientStream(client, stream_id);
        if (st == null) {
            http2.clientUnlock(client);
            final_rc = abi.ERR_NETWORK;
            break;
        }
        const ended = st.?.ended;
        const reset_error = st.?.reset_error;
        const cb_error = st.?.cb_error;
        http2.clientUnlock(client);
        if (cb_error != 0) {
            final_rc = cb_error;
            break;
        }
        if (reset_error >= 0) {
            setErr(err, errcap, "HTTP/2 stream was reset by the server");
            final_rc = abi.ERR_NETWORK;
            break;
        }
        if (ended) break;
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 1000000 };
        _ = nanosleep(&ts, null);
    }
    http2.clientLock(client);
    const need_cancel = (!finished and final_rc != abi.OK) or finished;
    if (need_cancel) http2.clientCancelStream(client, stream_id);
    http2.clientReleaseStream(client, stream_id);
    http2.clientUnlock(client);
    if (need_cancel) _ = h2SharedFlush(sh);
    if (final_rc != abi.OK) return final_rc;
    if (sink.discard_body) return abi.OK;
    if (sink.status == 0 or !sink.headers_seen) {
        setErr(err, errcap, "HTTP/2 response had no status");
        return abi.ERR_PARSE;
    }
    if (sink.content_length) |cl| {
        if (sink.raw_body_bytes != cl) {
            setErr(err, errcap, "HTTP/2 body length mismatch");
            return abi.ERR_PARSE;
        }
    }
    if (sink.decoder_ready) {
        const rc = sink.decoder.finish();
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}

fn fetchStreamOnce(url: [*:0]const u8, req: *const RequestOpts, sink: *StreamSink, err: ?[*]u8, errcap: usize) c_int {
    const arena = if_arena_new(4096) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    defer if_arena_destroy(arena);
    var parsed: abi.Url = undefined;
    _ = c.memset(&parsed, 0, @sizeOf(abi.Url));
    if (if_url_parse(arena, url, &parsed) != abi.OK or parsed.scheme == null) {
        setErr(err, errcap, "invalid URL");
        return abi.ERR_INVALID;
    }
    const is_https = ciEqZ(parsed.scheme, "https");
    if (!is_https and !ciEqZ(parsed.scheme, "http")) {
        if (req_ctx_special_gate_block and (ciEqZ(parsed.scheme, "file") or ciEqZ(parsed.scheme, "view-source"))) {
            setErr(err, errcap, "special scheme blocked for page-initiated request");
            return abi.ERR_INVALID;
        }
        setErr(err, errcap, "only http and https URLs are supported");
        return abi.ERR_UNSUPPORTED;
    }
    const host = parsed.host orelse {
        setErr(err, errcap, "URL has no host");
        return abi.ERR_INVALID;
    };
    if (host[0] == 0) {
        setErr(err, errcap, "URL has no host");
        return abi.ERR_INVALID;
    }
    const default_port: c_int = if (is_https) 443 else 80;
    const port: c_int = if (parsed.port > 0) parsed.port else default_port;
    var connect_host: [*:0]const u8 = host;
    const host_len = c.strlen(host);
    if (host_len > 2 and host[0] == '[' and host[host_len - 1] == ']') {
        connect_host = if_arena_strndup(arena, host + 1, host_len - 2) orelse {
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
    }
    var proxy: ?Proxy = null;
    const proxy_rc = resolveProxy(is_https, connect_host, port, &proxy, err, errcap);
    if (proxy_rc != abi.OK) return proxy_rc;
    defer {
        if (proxy) |*proxy_ptr| freeProxy(proxy_ptr);
    }
    var early_path: [*:0]const u8 = "/";
    if (parsed.path) |p| {
        if (p[0] != 0) early_path = p;
    }
    sink.url = url;
    sink.host = host;
    sink.path = early_path;
    sink.port = port;
    sink.is_https = is_https;
    if (is_https) {
        if (h2SharedAcquire(connect_host, port, h2ProxyHash(if (proxy) |*pv| pv else null))) |shared| {
            const shared_rc = fetchHttp2StreamShared(shared, host, port, default_port, early_path, parsed.query, req, sink, err, errcap);
            h2SharedRelease(shared);
            if (shared_rc == abi.OK) return shared_rc;
            if (sink.headers_seen or (!ciEqZ(req.method, "GET") and !ciEqZ(req.method, "HEAD")) or fetchDeadlineExpired()) return shared_rc;
            streamSinkResetForRetry(sink);
        }
    }
    const stream_slot = hostSlotAcquire(host, port, is_https) orelse {
        setErr(err, errcap, "timed out waiting for a connection slot for this host");
        return abi.ERR_NETWORK;
    };
    defer hostSlotRelease(stream_slot);
    if (is_https and proxy == null) {
        if (tryAltSvcH3Stream(url, host, connect_host, port, early_path, parsed.query, req, sink, err, errcap)) |alt_rc| {
            return alt_rc;
        }
    }
    var fd: Sock = invalid_sock;
    var tls_conn: ?*TlsConn = null;
    if (is_https) {
        const proxy_ptr: ?*const Proxy = if (proxy) |*proxy_value| proxy_value else null;
        const tls_rc = connectTls(connect_host, port, proxy_ptr, &tls_conn, err, errcap);
        if (tls_rc != abi.OK) return tls_rc;
    } else {
        const tcp_host: [*:0]const u8 = if (proxy) |proxy_value| proxy_value.host else connect_host;
        const tcp_port: c_int = if (proxy) |proxy_value| proxy_value.port else port;
        const tcp_rc = connectTcp(tcp_host, tcp_port, &fd, err, errcap);
        if (tcp_rc != abi.OK) {
            if (proxy != null) setErr(err, errcap, "failed to connect to proxy");
            return tcp_rc;
        }
    }
    var transport_owned = true;
    defer {
        if (transport_owned) closeTransport(fd, tls_conn);
    }
    const path = early_path;
    const alpn_selected = if (is_https) if_tls_alpn(tls_conn) else null;
    const use_h2 = if (is_https) (alpn_selected != null and c.strcmp(alpn_selected.?, "h2") == 0) else (proxy == null and envValue(&.{"IF_H2C"}) != null and ciEqSlice(envValue(&.{"IF_H2C"}).?, "1"));
    if (use_h2) {
        if (is_https) {
            if (http2.clientCreate(64 * 1024 * 1024)) |client| {
                if (h2SharedCreate(client, tls_conn)) |shared| {
                    transport_owned = false;
                    h2SharedPoolPut(connect_host, port, h2ProxyHash(if (proxy) |*pv| pv else null), shared);
                    const shared_rc = fetchHttp2StreamShared(shared, host, port, default_port, path, parsed.query, req, sink, err, errcap);
                    h2SharedRelease(shared);
                    return shared_rc;
                }
                http2.clientDestroy(client);
            }
        }
        return fetchHttp2Stream(is_https, fd, tls_conn, host, port, default_port, path, parsed.query, req, sink, err, errcap);
    }
    var request: abi.Buf = undefined;
    if_buf_init(&request);
    defer if_buf_free(&request);
    if (!is_https and proxy != null) {
        _ = if_buf_appendf(&request, "%s http://%s", req.method, host);
        if (port != default_port) _ = if_buf_appendf(&request, ":%d", port);
        _ = if_buf_append_str(&request, path);
    } else {
        _ = if_buf_appendf(&request, "%s %s", req.method, path);
    }
    if (parsed.query) |query| {
        if (query[0] != 0) {
            _ = if_buf_append_char(&request, '?');
            _ = if_buf_append_str(&request, query);
        }
    }
    _ = if_buf_append_str(&request, " HTTP/1.1\r\nHost: ");
    _ = if_buf_append_str(&request, host);
    if (port != default_port) _ = if_buf_appendf(&request, ":%d", port);
    _ = if_buf_append_str(&request, "\r\nUser-Agent: ");
    _ = if_buf_append_str(&request, if_mobile_user_agent());
    _ = if_buf_append_str(&request, "\r\n");
    appendClientHints(&request, req.headers_text);
    appendSecFetch(&request, req.headers_text, false, host, port, is_https);
    if (req.headers_text == null or !headersTextHasName(req.headers_text.?, "accept")) {
        _ = if_buf_append_str(&request, "Accept: */*\r\n");
    }
    const user_has_ae = req.headers_text != null and headersTextHasName(req.headers_text.?, "accept-encoding");
    var dictionary_ad = DictionaryAdvertisement{};
    const use_dictionary = is_https and sink.cfg.flags & STREAM_DECODE_CONTENT != 0 and !user_has_ae and (req.headers_text == null or !headersTextHasName(req.headers_text.?, "available-dictionary")) and selectCompressionDictionary(url, &dictionary_ad);
    if (!user_has_ae) {
        _ = if_buf_append_str(&request, if (sink.cfg.flags & STREAM_DECODE_CONTENT != 0) (if (use_dictionary) "Accept-Encoding: gzip, deflate, br, zstd, dcb, dcz\r\n" else "Accept-Encoding: gzip, deflate, br, zstd\r\n") else "Accept-Encoding: identity\r\n");
        if (use_dictionary) {
            _ = if_buf_appendf(&request, "Available-Dictionary: %s\r\n", @as([*:0]const u8, @ptrCast(&dictionary_ad.available_buf)));
            if (dictionary_ad.has_id) _ = if_buf_appendf(&request, "Dictionary-ID: %s\r\n", @as([*:0]const u8, @ptrCast(&dictionary_ad.id_buf)));
        }
    }
    if (!is_https) {
        if (proxy) |proxy_value| {
            if (proxy_value.auth) |auth| _ = if_buf_appendf(&request, "Proxy-Authorization: %s\r\n", auth);
            _ = if_buf_append_str(&request, "Proxy-Connection: close\r\n");
        }
    }
    appendPriorityHeaderText(&request, req, url);
    if (!req.omit_cookies) appendCookieHeader(&request, host, path, is_https, req.method);
    if (req.headers_text) |text| {
        var pos: usize = 0;
        while (text[pos] != 0) {
            const line_start = pos;
            while (text[pos] != 0 and text[pos] != '\n') pos += 1;
            var line_end = pos;
            if (line_end > line_start and text[line_end - 1] == '\r') line_end -= 1;
            if (text[pos] == '\n') pos += 1;
            if (line_end <= line_start) continue;
            _ = if_buf_append(&request, text + line_start, line_end - line_start);
            _ = if_buf_append_str(&request, "\r\n");
        }
    }
    if (req.body_len > 0 or ciEqZ(req.method, "POST") or ciEqZ(req.method, "PUT") or ciEqZ(req.method, "PATCH")) {
        _ = if_buf_appendf(&request, "Content-Length: %zu\r\n", req.body_len);
    }
    _ = if_buf_append_str(&request, "Connection: close\r\n\r\n");
    const request_text: [*:0]const u8 = if_buf_cstr(&request) orelse "";
    var send_rc = if (is_https) sendAllTls(tls_conn, request_text, request.len) else sendAll(fd, request_text, request.len);
    if (send_rc == abi.OK and req.body_len > 0) {
        send_rc = if (is_https) sendAllTls(tls_conn, req.body.?, req.body_len) else sendAll(fd, req.body.?, req.body_len);
    }
    if (send_rc != abi.OK) {
        setErr(err, errcap, "failed to send request");
        return send_rc;
    }
    var parser = StreamParser{};
    parser.cfg = sink.cfg;
    if (ciEqZ(req.method, "HEAD")) parser.cfg.flags |= STREAM_NO_BODY;
    parser.on_headers = streamSinkHeaders;
    parser.on_data = streamSinkData;
    parser.ctx = sink;
    defer parser.deinit();
    const recv_buf = abi.allocBytes(sink.cfg.recv_bytes) orelse return abi.ERR_OOM;
    defer c.free(recv_buf);
    const stream_start = nowMonoMsNet();
    var last_progress = stream_start;
    while (parser.state != .done) {
        if (fetchDeadlineExpired()) {
            setErr(err, errcap, "streamed response timed out");
            return abi.ERR_NETWORK;
        }
        if (!sink.headers_seen and nowMonoMsNet() - stream_start > 30000) {
            setErr(err, errcap, "streamed response headers timed out");
            return abi.ERR_NETWORK;
        }
        if (nowMonoMsNet() - last_progress > 60000) {
            setErr(err, errcap, "streamed response stalled");
            return abi.ERR_NETWORK;
        }
        if (fetch_cancel_flag != null) {
            if (is_https) {
                if_tls_set_recv_timeout(tls_conn, 250);
            } else {
                sockSetRecvTimeoutMs(fd, 250);
            }
        }
        cancelSockArm(is_https, fd, tls_conn);
        const n = if (is_https) if_tls_read(tls_conn, recv_buf, sink.cfg.recv_bytes) else recv(fd, recv_buf, sink.cfg.recv_bytes, 0);
        cancelSockDisarm();
        if (n == -2 and is_https) continue;
        if (n < 0) {
            if (!is_https and (isInterrupted() or isRecvTimeoutNet())) continue;
            setErr(err, errcap, "failed to receive response");
            return if (is_https) ERR_TLS else abi.ERR_NETWORK;
        }
        if (n == 0) break;
        last_progress = nowMonoMsNet();
        var offset: usize = 0;
        const total: usize = @intCast(n);
        while (offset < total and parser.state != .done) {
            var used: usize = 0;
            const rc = parser.feed(recv_buf + offset, total - offset, &used);
            offset += used;
            if (rc < 0) {
                if (rc == abi.ERR_UNSUPPORTED) setErr(err, errcap, "unsupported content encoding in streamed response");
                return rc;
            }
            if (rc == 1) return 1;
            if (used == 0) break;
        }
    }
    if (parser.state != .done) {
        const rc = parser.finish();
        if (rc != abi.OK) {
            if (rc == 1) return 1;
            setErr(err, errcap, "truncated streamed response");
            return rc;
        }
    }
    sink.raw_body_bytes = parser.raw_body_bytes;
    if (!sink.headers_seen) {
        setErr(err, errcap, "response had no headers");
        return abi.ERR_PARSE;
    }
    return abi.OK;
}

fn streamRequestRun(url: [*:0]const u8, req_in: *const RequestOpts, max_redirects_in: c_int, config: ?*const StreamConfig, on_headers: ?StreamHeadersFn, on_data: ?StreamDataFn, ctx: ?*anyopaque, status_out: ?*c_int, sink: *StreamSink, err: ?[*]u8, errcap: usize) c_int {
    _ = config;
    _ = on_headers;
    _ = on_data;
    _ = ctx;
    var req = req_in.*;
    if (req.urgency > 7) {
        req.urgency = req_ctx_urgency;
        req.incremental = req_ctx_incremental;
    }
    const saved_auth = req_ctx_has_authorization;
    const saved_cache_mode = req_ctx_cache_mode;
    reqCtxApplyHeaders(req.headers_text);
    defer {
        req_ctx_has_authorization = saved_auth;
        req_ctx_cache_mode = saved_cache_mode;
    }
    const prev_deadline = fetchDeadlineBegin();
    defer fetch_deadline_ms = prev_deadline;
    const saved_stream_deadline = fetch_deadline_stream;
    fetch_deadline_stream = true;
    defer fetch_deadline_stream = saved_stream_deadline;
    var owned_headers: ?[*:0]u8 = null;
    defer c.free(owned_headers);
    var max_redirects = max_redirects_in;
    if (max_redirects < 0) max_redirects = 0;
    if (max_redirects > 20) max_redirects = 20;
    var current: [*:0]u8 = abi.dupeZ(url) orelse {
        setErr(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    defer c.free(current);
    var followed: c_int = 0;
    while (true) {
        if (hstsUpgradeUrl(current)) |upgraded| {
            c.free(current);
            current = upgraded;
        }
        sink.status = 0;
        sink.headers_seen = false;
        sink.discard_body = false;
        sink.decoder_ready = false;
        sink.decoder.deinit();
        sink.decoder = .{};
        sink.raw_body_bytes = 0;
        sink.content_length = null;
        if (torRouteWanted(current)) {
            setErr(err, errcap, "tor: streaming direct connection blocked (fail-closed)");
            return abi.ERR_UNSUPPORTED;
        }
        sink.cacheable = ciEqZ(req.method, "GET") and req.body_len == 0 and !sink.validate_range and sink.cfg.flags & STREAM_DECODE_CONTENT != 0 and req_ctx_cache_mode == 0 and !req_ctx_has_authorization and !partition_private;
        sink.resetTee();
        sink.redirects_left = max_redirects - followed;
        if (sink.cacheable and req.headers_text == null) {
            if (streamServeFreshCache(current, sink, err, errcap)) |cached_rc| {
                if (status_out) |out| out.* = sink.status;
                return cached_rc;
            }
        }
        const rc = fetchStreamOnce(current, &req, sink, err, errcap);
        if (status_out) |out| out.* = sink.status;
        if (rc != abi.OK) return rc;
        if (sink.location != null and followed >= max_redirects) return abi.OK;
        const location = sink.location orelse {
            if (sink.cacheable and sink.status == 200 and !sink.tee_overflow and sink.headers_copy != null) {
                cacheStoreStream(current, sink.status, sink.headers_copy.?, sink.headers_copy_len, sink.tee, sink.tee_len);
            }
            return abi.OK;
        };
        const arena = if_arena_new(4096) orelse {
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
        var next: ?[*:0]u8 = null;
        const resolve_rc = if_url_resolve(arena, current, location, &next);
        if (resolve_rc != abi.OK or next == null) {
            if_arena_destroy(arena);
            setErr(err, errcap, "failed to resolve redirect Location");
            return abi.ERR_PARSE;
        }
        const next_copy = abi.dupeZ(next.?);
        if_arena_destroy(arena);
        const next_ptr = next_copy orelse {
            setErr(err, errcap, "out of memory");
            return abi.ERR_OOM;
        };
        c.free(sink.location);
        sink.location = null;
        const method_converted = sink.status == 303 or ((sink.status == 301 or sink.status == 302) and ciEqZ(req.method, "POST"));
        req.headers_text = redirectStripHeaders(current, next_ptr, method_converted, req.headers_text, &owned_headers);
        c.free(current);
        current = next_ptr;
        if (method_converted) {
            req.method = "GET";
            req.body = null;
            req.body_len = 0;
        }
        followed += 1;
    }
}

export fn if_http_stream_request(url: ?[*:0]const u8, method: ?[*:0]const u8, headers_text: ?[*:0]const u8, body: ?[*]const u8, body_len: usize, max_redirects: c_int, config: ?*const StreamConfig, on_headers: ?StreamHeadersFn, on_data: ?StreamDataFn, ctx: ?*anyopaque, status_out: ?*c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const url_ptr = url orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    const req = RequestOpts{ .method = method orelse "GET", .headers_text = headers_text, .body = body, .body_len = body_len };
    if (!validRequestOpts(&req)) {
        setErr(err, errcap, "invalid method or headers");
        return abi.ERR_INVALID;
    }
    var sink = StreamSink{};
    sink.cfg = normalizeStreamConfig(config);
    sink.on_headers = on_headers;
    sink.on_data = on_data;
    sink.ctx = ctx;
    defer sink.deinit();
    return streamRequestRun(url_ptr, &req, max_redirects, config, on_headers, on_data, ctx, status_out, &sink, err, errcap);
}

export fn if_http_stream_get_range(url: ?[*:0]const u8, start: u64, end_exclusive: i64, max_redirects: c_int, config: ?*const StreamConfig, on_headers: ?StreamHeadersFn, on_data: ?StreamDataFn, ctx: ?*anyopaque, total_out: ?*i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const url_ptr = url orelse {
        setErr(err, errcap, "invalid argument");
        return abi.ERR_INVALID;
    };
    var header: [96]u8 = undefined;
    var header_len: usize = 0;
    const hrc = if_http_range_header(start, end_exclusive, &header, header.len, &header_len);
    if (hrc != abi.OK) {
        setErr(err, errcap, "invalid range");
        return hrc;
    }
    if (total_out) |v| v.* = -1;
    const req = RequestOpts{ .method = "GET", .headers_text = @ptrCast(&header) };
    var sink = StreamSink{};
    sink.cfg = normalizeStreamConfig(config);
    sink.on_headers = on_headers;
    sink.on_data = on_data;
    sink.ctx = ctx;
    sink.validate_range = true;
    sink.range_start = start;
    sink.range_end = end_exclusive;
    defer sink.deinit();
    var status: c_int = 0;
    const rc = streamRequestRun(url_ptr, &req, max_redirects, config, on_headers, on_data, ctx, &status, &sink, err, errcap);
    if (total_out) |v| v.* = sink.range_total;
    if (rc == abi.ERR_NOT_FOUND) setErr(err, errcap, "range not satisfiable");
    if (rc == abi.ERR_UNSUPPORTED) setErr(err, errcap, "server ignored Range");
    if (rc != abi.OK) return rc;
    if (sink.range_expected_len) |expected| {
        if (sink.raw_body_bytes != expected) {
            setErr(err, errcap, "Content-Range length mismatch");
            return abi.ERR_PARSE;
        }
    }
    return abi.OK;
}
