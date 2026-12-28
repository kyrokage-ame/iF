const abi = @import("abi.zig");
const builtin = @import("builtin");
const c = abi.c;

extern fn if_random_bytes(out: ?[*]u8, len: usize) c_int;

extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;
extern fn if_mime_for_path(path: ?[*:0]const u8) [*:0]const u8;
extern "c" fn ferror(stream: ?*anyopaque) c_int;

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
extern fn if_tls_connect_fd(fd: c_int, opts: ?*const TlsOptions, out: ?*?*TlsConn, err: ?[*]u8, errcap: usize) c_int;
extern fn if_tls_read(conn: ?*TlsConn, buf: ?[*]u8, cap: usize) isize;
extern fn if_tls_write(conn: ?*TlsConn, buf: ?[*]const u8, len: usize) isize;
extern fn if_tls_close(conn: ?*TlsConn) void;

const AddrInfo = if (builtin.os.tag == .windows) extern struct {
    ai_flags: c_int,
    ai_family: c_int,
    ai_socktype: c_int,
    ai_protocol: c_int,
    ai_addrlen: usize,
    ai_canonname: ?[*:0]u8,
    ai_addr: ?*anyopaque,
    ai_next: ?*AddrInfo,
} else if (builtin.os.tag == .macos or builtin.os.tag == .ios) extern struct {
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
const Timeval = if (builtin.os.tag == .macos or builtin.os.tag == .ios) extern struct { sec: i64, usec: i32 } else if (builtin.os.tag == .linux and @sizeOf(usize) == 4 and builtin.abi != .musl and builtin.abi != .musleabihf) extern struct { sec: i32, usec: i32 } else extern struct { sec: i64, usec: i64 };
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
extern "c" fn getsockname(fd: Sock, addr: ?*anyopaque, len: *u32) c_int;
extern "c" fn getpeername(fd: Sock, addr: ?*anyopaque, len: *u32) c_int;
extern "c" fn bind(fd: Sock, addr: ?*const anyopaque, len: u32) c_int;
extern "c" fn listen(fd: Sock, backlog: c_int) c_int;
extern "c" fn accept(fd: Sock, addr: ?*anyopaque, len: ?*u32) Sock;
extern "c" fn socketpair(domain: c_int, sock_type: c_int, protocol: c_int, sv: *[2]c_int) c_int;
extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "c" fn shutdown(fd: c_int, how: c_int) c_int;
extern "c" fn fcntl(fd: c_int, cmd: c_int, ...) callconv(.c) c_int;
extern "c" fn select(nfds: c_int, readfds: ?*anyopaque, writefds: ?*anyopaque, exceptfds: ?*anyopaque, timeout: ?*Timeval) c_int;
extern "c" fn getsockopt(fd: Sock, level: c_int, optname: c_int, optval: ?*anyopaque, optlen: *u32) c_int;
extern "c" fn sched_yield() c_int;
extern "c" fn usleep(usec: u32) c_int;
extern "ws2_32" fn ioctlsocket(fd: usize, cmd: i64, arg: *u32) c_int;
extern "ws2_32" fn WSAGetLastError() c_int;
extern "kernel32" fn MoveFileExA(existing: [*:0]const u8, new_name: [*:0]const u8, flags: u32) c_int;
extern "c" fn _fileno(stream: ?*anyopaque) c_int;
extern "c" fn _chsize_s(fd: c_int, size: i64) c_int;
const Timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clk: c_int, ts: *Timespec) c_int;
fn nowMs() i64 {
    var ts: Timespec = .{ .sec = 0, .nsec = 0 };
    const clk: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 6 else 1;
    if (clock_gettime(clk, &ts) != 0) return 0;
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
}
fn connectWithDeadline(fd: Sock, addr: ?*const anyopaque, len: u32, timeout_ms: c_int) bool {
    if (comptime builtin.os.tag == .windows) {
        var nonblock: u32 = 1;
        if (ioctlsocket(fd, 0x8004667E, &nonblock) != 0) return connect(fd, addr, len) == 0;
        defer {
            var blocking: u32 = 0;
            _ = ioctlsocket(fd, 0x8004667E, &blocking);
        }
        if (connect(fd, addr, len) == 0) return true;
        if (WSAGetLastError() != 10035) return false;
        const WinFdSet = extern struct { count: u32, fds: [64]usize };
        var write_set = WinFdSet{ .count = 1, .fds = @splat(0) };
        write_set.fds[0] = fd;
        var except_set = WinFdSet{ .count = 1, .fds = @splat(0) };
        except_set.fds[0] = fd;
        var tv: Timeval = undefined;
        tv.sec = @divTrunc(@max(timeout_ms, 1000), 1000);
        tv.usec = @intCast(@mod(@max(timeout_ms, 1000), 1000) * 1000);
        if (select(0, null, &write_set, &except_set, &tv) <= 0) return false;
        if (except_set.count > 0) return false;
        var so_err: c_int = 0;
        var so_len: u32 = @sizeOf(c_int);
        if (getsockopt(fd, 0xffff, 0x1007, &so_err, &so_len) != 0) return false;
        return so_err == 0;
    }
    const ifd: c_int = fd;
    if (ifd < 0 or ifd >= 1024) return connect(fd, addr, len) == 0;
    const flags = fcntl(ifd, 3);
    if (flags < 0) return connect(fd, addr, len) == 0;
    const nonblock: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x0004 else 0x0800;
    if (fcntl(ifd, 4, flags | nonblock) != 0) return connect(fd, addr, len) == 0;
    defer _ = fcntl(ifd, 4, flags);
    if (connect(fd, addr, len) == 0) return true;
    var set: [128]u8 align(8) = @splat(0);
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios) {
        const word: *u32 = @ptrCast(@alignCast(&set[@as(usize, @intCast(@divTrunc(ifd, 32))) * 4]));
        word.* |= @as(u32, 1) << @intCast(@mod(ifd, 32));
    } else {
        const word: *u64 = @ptrCast(@alignCast(&set[@as(usize, @intCast(@divTrunc(ifd, 64))) * 8]));
        word.* |= @as(u64, 1) << @intCast(@mod(ifd, 64));
    }
    var tv: Timeval = undefined;
    tv.sec = @divTrunc(@max(timeout_ms, 1000), 1000);
    tv.usec = @intCast(@mod(@max(timeout_ms, 1000), 1000) * 1000);
    if (select(ifd + 1, null, &set, null, &tv) <= 0) return false;
    var so_err: c_int = 0;
    var so_len: u32 = @sizeOf(c_int);
    const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
    const so_error: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1007 else 4;
    if (getsockopt(fd, sol, so_error, &so_err, &so_len) != 0) return false;
    return so_err == 0;
}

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
    if (fd == invalid_sock) return;
    if (comptime builtin.os.tag == .windows) {
        _ = closesocket(fd);
    } else {
        _ = close(fd);
    }
}
fn ftpTorBlocked(err: ?[*]u8, errcap: usize) bool {
    const v = c.getenv("IF_TOR") orelse return false;
    const s = abi.sliceZ(v);
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and (s[a] == ' ' or s[a] == '\t')) a += 1;
    while (b > a and (s[b - 1] == ' ' or s[b - 1] == '\t' or s[b - 1] == '\r' or s[b - 1] == '\n')) b -= 1;
    const t = s[a..b];
    if (!(ciEq(t, "1") or ciEq(t, "true") or ciEq(t, "on"))) return false;
    abi.setErr(err, errcap, "tor: ftp blocked (fail-closed)");
    return true;
}
fn lower(ch: u8) u8 {
    return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch;
}
fn ciEq(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, 0..) |ch, i| if (lower(ch) != lower(b[i])) return false;
    return true;
}
fn startsCi(s: []const u8, p: []const u8) bool {
    return s.len >= p.len and ciEq(s[0..p.len], p);
}
fn indexOfCi(s: []const u8, needle: []const u8) ?usize {
    if (needle.len == 0 or needle.len > s.len) return null;
    var i: usize = 0;
    while (i + needle.len <= s.len) : (i += 1) {
        if (ciEq(s[i .. i + needle.len], needle)) return i;
    }
    return null;
}
fn indexOf(s: []const u8, needle: []const u8) ?usize {
    if (s.len < needle.len) return null;
    var i: usize = 0;
    while (i + needle.len <= s.len) : (i += 1) {
        if (c.memcmp(s.ptr + i, needle.ptr, needle.len) == 0) return i;
    }
    return null;
}
fn lastIndexOf(s: []const u8, ch: u8) ?usize {
    var i = s.len;
    while (i > 0) {
        i -= 1;
        if (s[i] == ch) return i;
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
            '<', '>', '&' => if_buf_appendf(out, "\\u%04x", @as(c_uint, ch)),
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
fn percentDecodeTo(out: *abi.Buf, s: []const u8) c_int {
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '%') {
            if (i + 2 >= s.len) return abi.ERR_PARSE;
            const hi = hexVal(s[i + 1]) orelse return abi.ERR_PARSE;
            const lo = hexVal(s[i + 2]) orelse return abi.ERR_PARSE;
            const rc = if_buf_append_char(out, (hi << 4) | lo);
            if (rc != abi.OK) return rc;
            i += 3;
            continue;
        }
        const rc = if_buf_append_char(out, s[i]);
        if (rc != abi.OK) return rc;
        i += 1;
    }
    return abi.OK;
}
fn dupeSliceZ(s: []const u8) ?[*:0]u8 {
    return abi.dupeZN(s.ptr, s.len);
}

const FtpUrl = struct {
    secure: bool,
    implicit: bool,
    host: [*:0]u8,
    port: c_int,
    user: [*:0]u8,
    pass: [*:0]u8,
    path: [*:0]u8,
    type_param: u8,
};
fn freeUrl(u: *FtpUrl) void {
    c.free(u.host);
    c.free(u.user);
    c.free(u.pass);
    c.free(u.path);
}
fn parseUrl(url: []const u8, out: *FtpUrl) c_int {
    if (url.len == 0 or url.len > 16384) return abi.ERR_INVALID;
    var rest = url;
    out.secure = false;
    out.implicit = false;
    out.type_param = 0;
    if (startsCi(rest, "ftps://")) {
        out.secure = true;
        rest = rest[7..];
    } else if (startsCi(rest, "ftp://")) {
        rest = rest[6..];
    } else return abi.ERR_INVALID;
    var authority = rest;
    var path: []const u8 = "/";
    if (indexOf(rest, "/")) |slash| {
        authority = rest[0..slash];
        path = rest[slash..];
    }
    var user: []const u8 = "anonymous";
    var pass: []const u8 = "illca@localhost";
    var hostport = authority;
    if (lastIndexOf(authority, '@')) |at| {
        const cred = authority[0..at];
        hostport = authority[at + 1 ..];
        if (indexOf(cred, ":")) |colon| {
            user = cred[0..colon];
            pass = cred[colon + 1 ..];
        } else {
            user = cred;
            pass = "";
        }
    }
    var host: []const u8 = hostport;
    var port: c_int = if (out.secure) 21 else 21;
    if (hostport.len > 0 and hostport[0] == '[') {
        const close_b = indexOf(hostport, "]") orelse return abi.ERR_PARSE;
        host = hostport[1..close_b];
        if (close_b + 1 < hostport.len) {
            if (hostport[close_b + 1] != ':') return abi.ERR_PARSE;
            port = parsePort(hostport[close_b + 2 ..]) orelse return abi.ERR_PARSE;
        }
    } else if (lastIndexOf(hostport, ':')) |colon| {
        host = hostport[0..colon];
        if (indexOf(host, ":") != null) return abi.ERR_PARSE;
        port = parsePort(hostport[colon + 1 ..]) orelse return abi.ERR_PARSE;
    }
    if (host.len == 0 or host.len > 1024 or user.len > 1024 or pass.len > 1024 or path.len > 8192) return abi.ERR_PARSE;
    for (host) |ch| {
        if (ch <= ' ' or ch == 0x7F or ch == '/' or ch == '@' or ch == '#' or ch == '%' or ch == '?' or ch == '\\') return abi.ERR_PARSE;
    }
    if (out.secure and port == 990) out.implicit = true;
    var path_only = path;
    if (indexOf(path_only, "#")) |h| path_only = path_only[0..h];
    if (indexOf(path_only, "?")) |q| path_only = path_only[0..q];
    if (path_only.len >= 7) {
        const semi = path_only.len - 7;
        if (startsCi(path_only[semi..], ";type=")) {
            const t = lower(path_only[semi + 6]);
            if (t == 'a' or t == 'i' or t == 'd') {
                out.type_param = t;
                path_only = path_only[0..semi];
            }
        }
    }
    if (user.len == 0) user = "anonymous";
    var ub: abi.Buf = undefined;
    if_buf_init(&ub);
    defer if_buf_free(&ub);
    var pb: abi.Buf = undefined;
    if_buf_init(&pb);
    defer if_buf_free(&pb);
    var pathb: abi.Buf = undefined;
    if_buf_init(&pathb);
    defer if_buf_free(&pathb);
    var rc = percentDecodeTo(&ub, user);
    if (rc == abi.OK) rc = percentDecodeTo(&pb, pass);
    if (rc == abi.OK) rc = percentDecodeTo(&pathb, path_only);
    if (rc != abi.OK) return rc;
    for ([_]*abi.Buf{ &ub, &pb, &pathb }) |b| {
        const bs: []const u8 = if (b.data) |d| d[0..b.len] else "";
        for (bs) |ch| {
            if (ch < 0x20 or ch == 0x7F) return abi.ERR_PARSE;
        }
    }
    _ = if_buf_append_char(&ub, 0);
    _ = if_buf_append_char(&pb, 0);
    _ = if_buf_append_char(&pathb, 0);
    out.host = dupeSliceZ(host) orelse return abi.ERR_OOM;
    out.port = port;
    out.user = abi.dupeZ(@ptrCast(ub.data.?)) orelse {
        c.free(out.host);
        return abi.ERR_OOM;
    };
    out.pass = abi.dupeZ(@ptrCast(pb.data.?)) orelse {
        c.free(out.host);
        c.free(out.user);
        return abi.ERR_OOM;
    };
    out.path = abi.dupeZ(@ptrCast(pathb.data.?)) orelse {
        c.free(out.host);
        c.free(out.user);
        c.free(out.pass);
        return abi.ERR_OOM;
    };
    return abi.OK;
}
fn parsePort(s: []const u8) ?c_int {
    if (s.len == 0 or s.len > 5) return null;
    var v: c_int = 0;
    for (s) |ch| {
        if (ch < '0' or ch > '9') return null;
        v = v * 10 + (ch - '0');
    }
    if (v <= 0 or v > 65535) return null;
    return v;
}
export fn if_ftp_parse_url(url: ?[*:0]const u8, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    var u: FtpUrl = undefined;
    const rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    var r = if_buf_append_str(out, "{\"scheme\":");
    if (r == abi.OK) r = escJson(out, if (u.secure) "ftps" else "ftp");
    if (r == abi.OK) r = if_buf_append_str(out, ",\"host\":");
    if (r == abi.OK) r = escJson(out, abi.sliceZ(u.host));
    if (r == abi.OK) r = if_buf_appendf(out, ",\"port\":%d,\"implicitTls\":%s,\"user\":", u.port, @as([*:0]const u8, if (u.implicit) "true" else "false"));
    if (r == abi.OK) r = escJson(out, abi.sliceZ(u.user));
    if (r == abi.OK) r = if_buf_append_str(out, ",\"path\":");
    if (r == abi.OK) r = escJson(out, abi.sliceZ(u.path));
    if (r == abi.OK) r = if_buf_append_char(out, '}');
    return r;
}

const ResolveCtx = struct {
    host: [1025]u8,
    port_text: [16]u8,
    hints: AddrInfo,
    results: ?*AddrInfo = null,
    rc: c_int = -1,
    state: i32 = 0,
};
var resolve_abandoned: i32 = 0;
var resolve_active: i32 = 0;
fn resolveThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const ctx: *ResolveCtx = @ptrCast(@alignCast(arg.?));
    ctx.rc = getaddrinfo(@ptrCast(&ctx.host), @ptrCast(&ctx.port_text), &ctx.hints, &ctx.results);
    if (@cmpxchgStrong(i32, &ctx.state, 0, 1, .acq_rel, .acquire) != null) {
        freeaddrinfo(ctx.results);
        _ = @atomicRmw(i32, &resolve_abandoned, .Sub, 1, .acq_rel);
        _ = @atomicRmw(i32, &resolve_active, .Sub, 1, .acq_rel);
        c.free(ctx);
    }
    return null;
}
fn looksNumericHost(host_s: []const u8) bool {
    const bare = if (host_s.len >= 2 and host_s[0] == '[' and host_s[host_s.len - 1] == ']') host_s[1 .. host_s.len - 1] else host_s;
    if (bare.len == 0) return false;
    if (bare.len > 2 and bare[0] == '0' and (bare[1] == 'x' or bare[1] == 'X')) return true;
    var has_dot = false;
    var has_colon = false;
    for (bare) |ch| {
        if (ch == '.') {
            has_dot = true;
        } else if (ch == ':') {
            has_colon = true;
        } else if (!((ch >= '0' and ch <= '9') or (ch >= 'a' and ch <= 'f') or (ch >= 'A' and ch <= 'F'))) return false;
    }
    if (has_colon) return true;
    if (!has_dot) {
        for (bare) |ch| if (ch < '0' or ch > '9') return false;
        return true;
    }
    for (bare) |ch| if (!((ch >= '0' and ch <= '9') or ch == '.')) return false;
    return true;
}
fn resolveWithDeadline(host: [*:0]const u8, port: c_int, timeout_ms: c_int) ?*AddrInfo {
    const host_s = abi.sliceZ(host);
    if (host_s.len == 0 or host_s.len > 1024) return null;
    if (@atomicLoad(i32, &resolve_abandoned, .acquire) >= 16) return null;
    if (@atomicRmw(i32, &resolve_active, .Add, 1, .acq_rel) >= 16) {
        _ = @atomicRmw(i32, &resolve_active, .Sub, 1, .acq_rel);
        return null;
    }
    const ctx: *ResolveCtx = @ptrCast(@alignCast(c.malloc(@sizeOf(ResolveCtx)) orelse {
        _ = @atomicRmw(i32, &resolve_active, .Sub, 1, .acq_rel);
        return null;
    }));
    _ = c.memset(ctx, 0, @sizeOf(ResolveCtx));
    _ = c.memcpy(&ctx.host, host_s.ptr, host_s.len);
    _ = c.snprintf(&ctx.port_text, ctx.port_text.len, "%d", port);
    ctx.hints.ai_family = 0;
    ctx.hints.ai_socktype = 1;
    var thread: usize = 0;
    if (pthread_create(&thread, null, resolveThread, ctx) != 0) {
        _ = @atomicRmw(i32, &resolve_active, .Sub, 1, .acq_rel);
        c.free(ctx);
        return null;
    }
    _ = pthread_detach(thread);
    const budget: i64 = @min(@max(timeout_ms, 1000), 30000);
    const deadline = nowMs() + budget;
    while (nowMs() < deadline) {
        if (@atomicLoad(i32, &ctx.state, .acquire) == 1) break;
        _ = usleep(5000);
    }
    if (@atomicLoad(i32, &ctx.state, .acquire) != 1) {
        if (@cmpxchgStrong(i32, &ctx.state, 0, 2, .acq_rel, .acquire) == null) {
            _ = @atomicRmw(i32, &resolve_abandoned, .Add, 1, .acq_rel);
            return null;
        }
    }
    const results = ctx.results;
    const rc = ctx.rc;
    _ = @atomicRmw(i32, &resolve_active, .Sub, 1, .acq_rel);
    c.free(ctx);
    if (rc != 0 or results == null) {
        freeaddrinfo(results);
        return null;
    }
    return results;
}
fn parseZoneScope(zone_in: []const u8) ?u32 {
    var zone = zone_in;
    if (zone.len > 2 and zone[0] == '2' and zone[1] == '5') {
        var rest_all_digits = true;
        for (zone[2..]) |ch| if (ch < '0' or ch > '9') {
            rest_all_digits = false;
        };
        if (!rest_all_digits) zone = zone[2..];
    }
    if (zone.len == 0 or zone.len > 64) return null;
    var all_digits = true;
    for (zone) |ch| {
        if (!((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '_' or ch == '-' or ch == '.')) return null;
        if (ch < '0' or ch > '9') all_digits = false;
    }
    if (all_digits) {
        if (zone.len > 1 and zone[0] == '0') return null;
        var v: u64 = 0;
        for (zone) |ch| v = v * 10 + (ch - '0');
        if (v == 0 or v > 1000000) return null;
        return @intCast(v);
    }
    if (comptime builtin.os.tag == .windows) return null;
    const zone_z = abi.dupeZN(zone.ptr, zone.len) orelse return null;
    defer c.free(zone_z);
    const if_nametoindex = @extern(*const fn ([*:0]const u8) callconv(.c) c_uint, .{ .name = "if_nametoindex" });
    const idx = if_nametoindex(zone_z);
    if (idx == 0) return null;
    return @intCast(idx);
}
fn splitZoneScope(bare: []const u8, addr_part: *[]const u8, scope: *u32) bool {
    addr_part.* = bare;
    scope.* = 0;
    const at = indexOf(bare, "%") orelse return true;
    if (at == 0) return false;
    scope.* = parseZoneScope(bare[at + 1 ..]) orelse return false;
    addr_part.* = bare[0..at];
    return true;
}
fn connectNumericTcp(host_s: []const u8, port: c_int, timeout_ms: c_int) ??Sock {
    if (port <= 0 or port > 65535) return @as(?Sock, null);
    var addr: [28]u8 align(8) = @splat(0);
    var addr_len: u32 = 0;
    var family: c_int = 0;
    var ip4: [4]u8 = undefined;
    var ip6: [16]u8 = undefined;
    const bare = if (host_s.len >= 2 and host_s[0] == '[' and host_s[host_s.len - 1] == ']') host_s[1 .. host_s.len - 1] else host_s;
    var addr_part: []const u8 = bare;
    var scope_id: u32 = 0;
    if (!splitZoneScope(bare, &addr_part, &scope_id)) return null;
    if (scope_id == 0 and parseIpv4(addr_part, &ip4)) {
        family = 2;
        addr_len = 16;
        _ = c.memcpy(addr[4..8].ptr, &ip4, 4);
    } else if (parseIpv6(addr_part, &ip6)) {
        family = if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) 30 else if (builtin.os.tag == .windows) 23 else 10;
        addr_len = 28;
        _ = c.memcpy(addr[8..24].ptr, &ip6, 16);
        _ = c.memcpy(addr[24..28].ptr, &scope_id, 4);
    } else return null;
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) {
        addr[0] = @intCast(addr_len);
        addr[1] = @intCast(family);
    } else {
        addr[0] = @truncate(@as(u32, @bitCast(family)));
        addr[1] = @truncate(@as(u32, @bitCast(family)) >> 8);
    }
    addr[2] = @truncate(@as(u32, @bitCast(port)) >> 8);
    addr[3] = @truncate(@as(u32, @bitCast(port)));
    const fd = socket(family, 1, 0);
    if (fd == invalid_sock) return @as(?Sock, null);
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
    setSockTimeout(fd, timeout_ms);
    if (connectWithDeadline(fd, &addr, addr_len, @max(timeout_ms, 1000))) return fd;
    closeSock(fd);
    return @as(?Sock, null);
}
fn connectTcp(host: [*:0]const u8, port: c_int, timeout_ms: c_int) ?Sock {
    if (port <= 0 or port > 65535) return null;
    for (abi.sliceZ(host)) |ch| {
        if (ch <= ' ' or ch == 0x7F or ch == '@' or ch == '/' or ch == '\\' or ch == '#' or ch == '?') return null;
    }
    if (!ensureWinsock()) return null;
    if (connectNumericTcp(abi.sliceZ(host), port, timeout_ms)) |numeric| return numeric;
    if (indexOf(abi.sliceZ(host), "%") != null) return null;
    if (looksNumericHost(abi.sliceZ(host))) return null;
    const results = resolveWithDeadline(host, port, timeout_ms) orelse return null;
    defer freeaddrinfo(results);
    var ai: ?*AddrInfo = results;
    var tried: usize = 0;
    const deadline = nowMs() + @max(timeout_ms, 1000) * 2;
    while (ai) |entry| : (ai = entry.ai_next) {
        tried += 1;
        if (tried > 8) break;
        const remain = deadline - nowMs();
        if (remain <= 0) break;
        const fd = socket(entry.ai_family, entry.ai_socktype, entry.ai_protocol);
        if (fd == invalid_sock) continue;
        if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
        if (comptime builtin.os.tag == .windows) {
            var t: u32 = @intCast(@max(timeout_ms, 1000));
            _ = setsockopt(fd, 0xffff, 0x1006, &t, @sizeOf(u32));
            _ = setsockopt(fd, 0xffff, 0x1005, &t, @sizeOf(u32));
        } else {
            var tv: Timeval = undefined;
            tv.sec = @divTrunc(@max(timeout_ms, 1000), 1000);
            tv.usec = @intCast(@mod(@max(timeout_ms, 1000), 1000) * 1000);
            const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
            const rcv: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1006 else 20;
            const snd: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1005 else 21;
            _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(Timeval));
            _ = setsockopt(fd, sol, snd, &tv, @sizeOf(Timeval));
        }
        const budget: c_int = @intCast(@min(@max(remain, 1), @max(timeout_ms, 1000)));
        if (connectWithDeadline(fd, entry.ai_addr, @intCast(entry.ai_addrlen), budget)) return fd;
        closeSock(fd);
    }
    return null;
}
fn sendAllSock(fd: Sock, data: [*]const u8, len: usize) bool {
    var done: usize = 0;
    while (done < len) {
        const flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0;
        const n = send(fd, data + done, @min(len - done, 1 << 30), flags);
        if (n <= 0) return false;
        done += @intCast(n);
    }
    return true;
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

fn noProxyCidrMatch(host_in: []const u8, entry: []const u8, port: c_int) bool {
    var host = host_in;
    if (indexOf(host, "%25")) |at| host = host[0..at] else if (indexOf(host, "%")) |at| host = host[0..at];
    var addr_text = entry;
    var rest: []const u8 = "";
    if (entry.len > 0 and entry[0] == '[') {
        const close_bracket = indexOf(entry, "]") orelse return false;
        addr_text = entry[1..close_bracket];
        const after = entry[close_bracket + 1 ..];
        if (after.len > 0) {
            if (after[0] != ':') return false;
            const ep = parsePort(after[1..]) orelse return false;
            if (ep != port) return false;
        }
        const slash = indexOf(addr_text, "/") orelse return false;
        rest = addr_text[slash + 1 ..];
        addr_text = addr_text[0..slash];
    } else {
        const slash = indexOf(entry, "/") orelse return false;
        addr_text = entry[0..slash];
        rest = entry[slash + 1 ..];
        if (indexOf(rest, ":")) |colon| {
            if (indexOf(addr_text, ":") != null) return false;
            const ep = parsePort(rest[colon + 1 ..]) orelse return false;
            if (ep != port) return false;
            rest = rest[0..colon];
        }
    }
    if (rest.len == 0 or rest.len > 3) return false;
    if (rest.len > 1 and rest[0] == '0') return false;
    var prefix: usize = 0;
    for (rest) |ch| {
        if (ch < '0' or ch > '9') return false;
        prefix = prefix * 10 + (ch - '0');
    }
    var net4: [4]u8 = undefined;
    var host4: [4]u8 = undefined;
    if (parseIpv4(addr_text, &net4)) {
        if (prefix > 32 or !parseIpv4(host, &host4)) return false;
        var i: usize = 0;
        while (i < 4) : (i += 1) {
            const bits: usize = if (prefix >= (i + 1) * 8) 8 else if (prefix <= i * 8) 0 else prefix - i * 8;
            const mask: u8 = if (bits == 0) 0 else @truncate(@as(u16, 0xFF00) >> @intCast(bits));
            if ((net4[i] & mask) != (host4[i] & mask)) return false;
        }
        return true;
    }
    var net6: [16]u8 = undefined;
    var host6: [16]u8 = undefined;
    if (!parseIpv6(addr_text, &net6) or prefix > 128 or !parseIpv6(host, &host6)) return false;
    var i: usize = 0;
    while (i < 16) : (i += 1) {
        const bits: usize = if (prefix >= (i + 1) * 8) 8 else if (prefix <= i * 8) 0 else prefix - i * 8;
        const mask: u8 = if (bits == 0) 0 else @truncate(@as(u16, 0xFF00) >> @intCast(bits));
        if ((net6[i] & mask) != (host6[i] & mask)) return false;
    }
    return true;
}
fn noProxyMatch(host_in: []const u8, port: c_int) bool {
    var host = host_in;
    if (host.len >= 2 and host[0] == '[' and host[host.len - 1] == ']') host = host[1 .. host.len - 1];
    while (host.len > 1 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    const names = [_][*:0]const u8{ "no_proxy", "NO_PROXY" };
    for (names) |name| {
        const v = c.getenv(name) orelse continue;
        var rest = abi.sliceZ(v);
        var examined: usize = 0;
        while (rest.len > 0 and examined < 1024) {
            examined += 1;
            var entry = rest;
            if (indexOf(rest, ",")) |comma| {
                entry = rest[0..comma];
                rest = rest[comma + 1 ..];
            } else rest = "";
            entry = trim(entry);
            if (entry.len == 0) continue;
            if (ciEq(entry, "*")) return true;
            if (entry.len > 512) continue;
            if (indexOf(entry, "/") != null) {
                if (noProxyCidrMatch(host, entry, port)) return true;
                continue;
            }
            var bad = false;
            for (entry) |ch| {
                if (ch <= ' ' or ch == 0x7F or ch == '/' or ch == '\\' or ch == '@' or ch == '*' or ch == '?' or ch == '#') bad = true;
            }
            if (bad) continue;
            var e = entry;
            var entry_port: c_int = -1;
            if (e.len > 0 and e[0] == '[') {
                const close_bracket = indexOf(e, "]") orelse continue;
                const after = e[close_bracket + 1 ..];
                if (after.len > 0) {
                    if (after[0] != ':') continue;
                    entry_port = parsePort(after[1..]) orelse continue;
                }
                e = e[1..close_bracket];
            } else {
                var colons: usize = 0;
                var colon_at: usize = 0;
                for (e, 0..) |ch, i| {
                    if (ch == ':') {
                        colons += 1;
                        colon_at = i;
                    }
                }
                if (colons == 1) {
                    entry_port = parsePort(e[colon_at + 1 ..]) orelse continue;
                    e = e[0..colon_at];
                }
            }
            if (entry_port >= 0 and entry_port != port) continue;
            if (e.len > 0 and e[0] == '.') e = e[1..];
            while (e.len > 1 and e[e.len - 1] == '.') e = e[0 .. e.len - 1];
            if (e.len == 0 or e[0] == '.' or indexOf(e, "..") != null) continue;
            if (ciEq(host, e)) return true;
            if (indexOf(e, ".") != null and host.len > e.len and host[host.len - e.len - 1] == '.' and ciEq(host[host.len - e.len ..], e)) return true;
        }
    }
    return false;
}
fn hexValUsize(ch: u8) ?usize {
    if (hexVal(ch)) |v| return v;
    return null;
}
fn parseIpv4(s: []const u8, out: *[4]u8) bool {
    var count: usize = 0;
    var rest = s;
    while (rest.len > 0 and count < 4) {
        var item = rest;
        if (indexOf(rest, ".")) |dot| {
            if (count == 3) return false;
            item = rest[0..dot];
            rest = rest[dot + 1 ..];
        } else rest = "";
        if (item.len == 0 or item.len > 3) return false;
        if (item.len > 1 and item[0] == '0') return false;
        var v: u32 = 0;
        for (item) |ch| {
            if (ch < '0' or ch > '9') return false;
            v = v * 10 + (ch - '0');
        }
        if (v > 255) return false;
        out[count] = @intCast(v);
        count += 1;
    }
    return count == 4;
}
fn proxyUrl() ?[]const u8 {
    const names = [_][*:0]const u8{ "ftp_proxy", "FTP_PROXY", "all_proxy", "ALL_PROXY", "https_proxy", "HTTPS_PROXY", "http_proxy", "HTTP_PROXY" };
    for (names) |name| {
        if (c.getenv(name)) |v| {
            const value = trim(abi.sliceZ(v));
            if (value.len > 0) return value;
        }
    }
    return null;
}
fn recvExactSock(fd: Sock, out: [*]u8, len: usize) bool {
    var done: usize = 0;
    while (done < len) {
        const n = recv(fd, out + done, len - done, 0);
        if (n <= 0) return false;
        done += @intCast(n);
    }
    return true;
}
fn parseIpv6(s: []const u8, out: *[16]u8) bool {
    _ = c.memset(out, 0, 16);
    var head: [8]u16 = @splat(0);
    var head_len: usize = 0;
    var tail: [8]u16 = @splat(0);
    var tail_len: usize = 0;
    var in_tail = false;
    var i: usize = 0;
    if (s.len >= 2 and s[0] == ':' and s[1] == ':') {
        in_tail = true;
        i = 2;
        if (i == s.len) return true;
    }
    while (i < s.len) {
        if (indexOf(s[i..], ".") != null) {
            var ip4: [4]u8 = undefined;
            if (!parseIpv4(s[i..], &ip4)) return false;
            const hi: u16 = (@as(u16, ip4[0]) << 8) | ip4[1];
            const lo: u16 = (@as(u16, ip4[2]) << 8) | ip4[3];
            if (in_tail) {
                if (tail_len > 6) return false;
                tail[tail_len] = hi;
                tail[tail_len + 1] = lo;
                tail_len += 2;
            } else {
                if (head_len > 6) return false;
                head[head_len] = hi;
                head[head_len + 1] = lo;
                head_len += 2;
            }
            i = s.len;
            break;
        }
        var value: u32 = 0;
        var digits: usize = 0;
        while (i < s.len and s[i] != ':') {
            const d = hexValUsize(s[i]) orelse return false;
            value = value * 16 + @as(u32, @intCast(d));
            if (value > 0xFFFF) return false;
            digits += 1;
            i += 1;
        }
        if (digits == 0 or digits > 4) return false;
        if (in_tail) {
            if (tail_len >= 8) return false;
            tail[tail_len] = @intCast(value);
            tail_len += 1;
        } else {
            if (head_len >= 8) return false;
            head[head_len] = @intCast(value);
            head_len += 1;
        }
        if (i < s.len) {
            if (i + 1 < s.len and s[i + 1] == ':') {
                if (in_tail) return false;
                in_tail = true;
                i += 2;
                if (i == s.len) break;
            } else {
                i += 1;
                if (i == s.len) return false;
            }
        }
    }
    const total = head_len + tail_len;
    if (in_tail) {
        if (total >= 8) return false;
    } else if (total != 8) return false;
    var idx: usize = 0;
    while (idx < head_len) : (idx += 1) {
        out[idx * 2] = @truncate(head[idx] >> 8);
        out[idx * 2 + 1] = @truncate(head[idx]);
    }
    var t: usize = 0;
    while (t < tail_len) : (t += 1) {
        const at = 8 - tail_len + t;
        out[at * 2] = @truncate(tail[t] >> 8);
        out[at * 2 + 1] = @truncate(tail[t]);
    }
    return true;
}
fn socks5Connect(fd: Sock, host: []const u8, port: c_int, auth: ?[]const u8, resolve_remote: bool) bool {
    var user: abi.Buf = undefined;
    if_buf_init(&user);
    defer if_buf_free(&user);
    var pass: abi.Buf = undefined;
    if_buf_init(&pass);
    defer if_buf_free(&pass);
    var has_auth = false;
    if (auth) |a| {
        if (indexOf(a, ":")) |colon| {
            if (percentDecodeTo(&user, a[0..colon]) != abi.OK) return false;
            if (percentDecodeTo(&pass, a[colon + 1 ..]) != abi.OK) return false;
        } else {
            if (percentDecodeTo(&user, a) != abi.OK) return false;
        }
        if (user.len == 0) return false;
        has_auth = true;
        if (user.len > 255 or pass.len > 255) return false;
    }
    const greeting: [4]u8 = .{ 5, if (has_auth) 2 else 1, 0, 2 };
    if (!sendAllSock(fd, &greeting, if (has_auth) 4 else 3)) return false;
    var reply: [2]u8 = undefined;
    if (!recvExactSock(fd, &reply, 2)) return false;
    if (reply[0] != 5) return false;
    if (reply[1] == 2) {
        if (!has_auth) return false;
        var auth_req: abi.Buf = undefined;
        if_buf_init(&auth_req);
        defer if_buf_free(&auth_req);
        _ = if_buf_append_char(&auth_req, 1);
        _ = if_buf_append_char(&auth_req, @truncate(user.len));
        _ = if_buf_append(&auth_req, user.data, user.len);
        _ = if_buf_append_char(&auth_req, @truncate(pass.len));
        _ = if_buf_append(&auth_req, pass.data, pass.len);
        if (!sendAllSock(fd, auth_req.data.?, auth_req.len)) return false;
        if (!recvExactSock(fd, &reply, 2)) return false;
        if (reply[0] != 1 or reply[1] != 0) return false;
    } else if (reply[1] != 0 or has_auth) return false;
    var req: abi.Buf = undefined;
    if_buf_init(&req);
    defer if_buf_free(&req);
    _ = if_buf_append_char(&req, 5);
    _ = if_buf_append_char(&req, 1);
    _ = if_buf_append_char(&req, 0);
    var ipv4: [4]u8 = undefined;
    var ipv6: [16]u8 = undefined;
    if (!resolve_remote and parseIpv4(host, &ipv4)) {
        _ = if_buf_append_char(&req, 1);
        _ = if_buf_append(&req, &ipv4, 4);
    } else if (!resolve_remote and parseIpv6(host, &ipv6)) {
        _ = if_buf_append_char(&req, 4);
        _ = if_buf_append(&req, &ipv6, 16);
    } else {
        if (host.len == 0 or host.len > 255) return false;
        _ = if_buf_append_char(&req, 3);
        _ = if_buf_append_char(&req, @truncate(host.len));
        _ = bufStr(&req, host);
    }
    var port_bytes: [2]u8 = .{ @truncate(@as(u32, @intCast(port)) >> 8), @truncate(@as(u32, @intCast(port))) };
    _ = if_buf_append(&req, &port_bytes, 2);
    if (!sendAllSock(fd, req.data.?, req.len)) return false;
    var head: [4]u8 = undefined;
    if (!recvExactSock(fd, &head, 4)) return false;
    if (head[0] != 5 or head[1] != 0 or head[2] != 0) return false;
    const addr_len: usize = switch (head[3]) {
        1 => 4,
        4 => 16,
        3 => blk: {
            var len_byte: [1]u8 = undefined;
            if (!recvExactSock(fd, &len_byte, 1)) return false;
            break :blk len_byte[0];
        },
        else => return false,
    };
    var discard: [258]u8 = undefined;
    if (!recvExactSock(fd, &discard, addr_len + 2)) return false;
    return true;
}
const ProxyPumpCtx = struct {
    tls: *TlsConn,
    proxy_fd: c_int,
    pair_fd: c_int,
    refs: i32,
};
fn proxyPumpDone(ctx: *ProxyPumpCtx) void {
    _ = shutdown(ctx.pair_fd, 2);
    _ = shutdown(ctx.proxy_fd, 2);
    const prev = @atomicRmw(i32, &ctx.refs, .Sub, 1, .acq_rel);
    if (prev == 1) {
        if_tls_close(ctx.tls);
        _ = close(ctx.pair_fd);
        c.free(ctx);
    }
}
fn proxyPumpToTls(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const ctx: *ProxyPumpCtx = @ptrCast(@alignCast(arg.?));
    var chunk: [16384]u8 = undefined;
    while (true) {
        const n = recv(ctx.pair_fd, &chunk, chunk.len, 0);
        if (n <= 0) break;
        var done: usize = 0;
        var failed = false;
        while (done < @as(usize, @intCast(n))) {
            const w = if_tls_write(ctx.tls, chunk[done..].ptr, @as(usize, @intCast(n)) - done);
            if (w <= 0) {
                failed = true;
                break;
            }
            done += @intCast(w);
        }
        if (failed) break;
    }
    proxyPumpDone(ctx);
    return null;
}
fn proxyPumpFromTls(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const ctx: *ProxyPumpCtx = @ptrCast(@alignCast(arg.?));
    var chunk: [16384]u8 = undefined;
    while (true) {
        const n = if_tls_read(ctx.tls, &chunk, chunk.len);
        if (n <= 0) break;
        if (!sendAllSock(ctx.pair_fd, &chunk, @intCast(n))) break;
    }
    proxyPumpDone(ctx);
    return null;
}
fn proxyConnect(host: [*:0]const u8, port: c_int, timeout_ms: c_int) ?Sock {
    const pu = proxyUrl() orelse return null;
    var scheme: []const u8 = "http";
    var rest = pu;
    if (indexOf(rest, "://")) |at| {
        scheme = rest[0..at];
        rest = rest[at + 3 ..];
    }
    const is_socks = ciEq(scheme, "socks5") or ciEq(scheme, "socks5h") or ciEq(scheme, "socks");
    const resolve_remote = ciEq(scheme, "socks5h");
    const is_https = ciEq(scheme, "https");
    if (is_https and comptime builtin.os.tag == .windows) return null;
    if (!is_socks and !ciEq(scheme, "http") and !is_https) return null;
    if (indexOf(rest, "/")) |slash| rest = rest[0..slash];
    var auth: ?[]const u8 = null;
    var hostport = rest;
    var last_at: ?usize = null;
    var scan: usize = 0;
    while (scan < rest.len) : (scan += 1) if (rest[scan] == '@') {
        last_at = scan;
    };
    if (last_at) |at| {
        auth = rest[0..at];
        hostport = rest[at + 1 ..];
    }
    var phost: []const u8 = hostport;
    var pport: c_int = if (is_socks) 1080 else if (is_https) 443 else 3128;
    if (hostport.len > 0 and hostport[0] == '[') {
        const close_bracket = indexOf(hostport, "]") orelse return null;
        phost = hostport[1..close_bracket];
        if (close_bracket + 1 < hostport.len) {
            if (hostport[close_bracket + 1] != ':') return null;
            pport = parsePort(hostport[close_bracket + 2 ..]) orelse return null;
        }
    } else {
        var last_colon: ?usize = null;
        scan = 0;
        while (scan < hostport.len) : (scan += 1) if (hostport[scan] == ':') {
            last_colon = scan;
        };
        if (last_colon) |colon| {
            phost = hostport[0..colon];
            pport = parsePort(hostport[colon + 1 ..]) orelse return null;
        }
    }
    if (phost.len == 0) return null;
    const phost_z = dupeSliceZ(phost) orelse return null;
    defer c.free(phost_z);
    const fd = connectTcp(phost_z, pport, timeout_ms) orelse return null;
    if (is_socks) {
        if (!socks5Connect(fd, abi.sliceZ(host), port, auth, resolve_remote)) {
            closeSock(fd);
            return null;
        }
        return fd;
    }
    var proxy_tls: ?*TlsConn = null;
    if (is_https) {
        const opts = TlsOptions{
            .hostname = phost_z,
            .alpn = null,
            .ca_der = null,
            .ca_der_len = 0,
            .ca_pem = null,
            .ca_pem_len = 0,
            .now_unix = 0,
            .timeout_ms = timeout_ms,
            .flags = 0,
        };
        var err_buf: [256]u8 = @splat(0);
        const fd_int: c_int = if (builtin.os.tag == .windows) @intCast(@as(isize, @bitCast(fd))) else fd;
        if (if_tls_connect_fd(fd_int, &opts, &proxy_tls, &err_buf, err_buf.len) != abi.OK) {
            closeSock(fd);
            return null;
        }
    }
    var req: abi.Buf = undefined;
    if_buf_init(&req);
    defer if_buf_free(&req);
    const host_s = abi.sliceZ(host);
    for (host_s) |ch| {
        if (ch <= ' ' or ch == 0x7F) {
            if (proxy_tls) |tls| if_tls_close(tls) else closeSock(fd);
            return null;
        }
    }
    const needs_brackets = indexOf(host_s, ":") != null and (host_s.len == 0 or host_s[0] != '[');
    var rc = if_buf_append_str(&req, "CONNECT ");
    if (rc == abi.OK and needs_brackets) rc = if_buf_append_char(&req, '[');
    if (rc == abi.OK) rc = bufStr(&req, host_s);
    if (rc == abi.OK and needs_brackets) rc = if_buf_append_char(&req, ']');
    if (rc == abi.OK) rc = if_buf_appendf(&req, ":%d HTTP/1.1\r\nHost: ", port);
    if (rc == abi.OK and needs_brackets) rc = if_buf_append_char(&req, '[');
    if (rc == abi.OK) rc = bufStr(&req, host_s);
    if (rc == abi.OK and needs_brackets) rc = if_buf_append_char(&req, ']');
    if (rc == abi.OK) rc = if_buf_appendf(&req, ":%d\r\n", port);
    if (rc == abi.OK and auth != null) {
        var decoded: abi.Buf = undefined;
        if_buf_init(&decoded);
        defer if_buf_free(&decoded);
        if (percentDecodeTo(&decoded, auth.?) != abi.OK) {
            if (proxy_tls) |tls| if_tls_close(tls) else closeSock(fd);
            return null;
        }
        const decoded_s: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
        for (decoded_s) |ch| {
            if (ch < 0x20 or ch == 0x7F) {
                if (proxy_tls) |tls| if_tls_close(tls) else closeSock(fd);
                return null;
            }
        }
        rc = if_buf_append_str(&req, "Proxy-Authorization: Basic ");
        if (rc == abi.OK) rc = base64Encode(&req, if (decoded.data) |d| d[0..decoded.len] else "");
        if (rc == abi.OK) rc = if_buf_append_str(&req, "\r\n");
    }
    if (rc == abi.OK) rc = if_buf_append_str(&req, "Proxy-Connection: Keep-Alive\r\n\r\n");
    var sent = false;
    if (rc == abi.OK) {
        if (proxy_tls) |tls| {
            var done: usize = 0;
            sent = true;
            while (done < req.len) {
                const n = if_tls_write(tls, req.data.? + done, req.len - done);
                if (n <= 0) {
                    sent = false;
                    break;
                }
                done += @intCast(n);
            }
        } else {
            sent = sendAllSock(fd, req.data.?, req.len);
        }
    }
    if (!sent) {
        if (proxy_tls) |tls| if_tls_close(tls) else closeSock(fd);
        return null;
    }
    var resp: abi.Buf = undefined;
    if_buf_init(&resp);
    defer if_buf_free(&resp);
    while (resp.len < 65536) {
        var ch: [1]u8 = undefined;
        const n: isize = if (proxy_tls) |tls| if_tls_read(tls, &ch, 1) else recv(fd, &ch, 1, 0);
        if (n <= 0) break;
        if (if_buf_append_char(&resp, ch[0]) != abi.OK) break;
        if (resp.len >= 4 and c.memcmp(resp.data.? + resp.len - 4, "\r\n\r\n", 4) == 0) break;
    }
    const rs: []const u8 = if (resp.data) |d| d[0..resp.len] else "";
    var status: c_int = 0;
    var resp_ok = rs.len >= 12 and (startsCi(rs, "HTTP/1.0 ") or startsCi(rs, "HTTP/1.1 ")) and indexOf(rs, "\r\n\r\n") != null;
    if (resp_ok) {
        if (indexOf(rs, " ")) |sp| {
            if (sp + 4 <= rs.len and rs[sp + 1] >= '0' and rs[sp + 1] <= '9' and rs[sp + 2] >= '0' and rs[sp + 2] <= '9' and rs[sp + 3] >= '0' and rs[sp + 3] <= '9' and (sp + 4 == rs.len or rs[sp + 4] == ' ' or rs[sp + 4] == '\r')) {
                status = @as(c_int, rs[sp + 1] - '0') * 100 + @as(c_int, rs[sp + 2] - '0') * 10 + @as(c_int, rs[sp + 3] - '0');
            } else resp_ok = false;
        } else resp_ok = false;
    }
    if (!resp_ok or status < 200 or status >= 300) {
        if (proxy_tls) |tls| if_tls_close(tls) else closeSock(fd);
        return null;
    }
    if (proxy_tls) |tls| {
        if (comptime builtin.os.tag == .windows) {
            if_tls_close(tls);
            return null;
        }
        var sv: [2]c_int = .{ -1, -1 };
        if (socketpair(1, 1, 0, &sv) != 0) {
            if_tls_close(tls);
            return null;
        }
        setSockTimeout(fd, 120000);
        setSockTimeout(sv[0], timeout_ms);
        setSockTimeout(sv[1], 120000);
        const ctx = abi.create(ProxyPumpCtx) orelse {
            _ = close(sv[0]);
            _ = close(sv[1]);
            if_tls_close(tls);
            return null;
        };
        ctx.tls = tls;
        ctx.proxy_fd = fd;
        ctx.pair_fd = sv[1];
        ctx.refs = 2;
        var thread1: usize = 0;
        var thread2: usize = 0;
        if (pthread_create(&thread1, null, proxyPumpToTls, ctx) != 0) {
            _ = close(sv[0]);
            _ = close(sv[1]);
            if_tls_close(tls);
            c.free(ctx);
            return null;
        }
        _ = pthread_detach(thread1);
        if (pthread_create(&thread2, null, proxyPumpFromTls, ctx) != 0) {
            _ = close(sv[0]);
            proxyPumpDone(ctx);
            return null;
        }
        _ = pthread_detach(thread2);
        return sv[0];
    }
    return fd;
}
fn dialHost(host: [*:0]const u8, port: c_int, timeout_ms: c_int) ?Sock {
    if (indexOf(abi.sliceZ(host), "%") != null and proxyUrl() != null and !noProxyMatch(abi.sliceZ(host), port)) return null;
    if (proxyUrl() != null and !noProxyMatch(abi.sliceZ(host), port)) {
        return proxyConnect(host, port, timeout_ms);
    }
    return connectTcp(host, port, timeout_ms);
}

const Conn = struct {
    fd: Sock,
    tls: ?*TlsConn,
    rbuf: [8192]u8,
    rpos: usize,
    rlen: usize,
    features: abi.Buf,
    host: [*:0]u8,
    secure: bool,
    prot_p: bool,
    data_tls_pre: bool,
    timeout_ms: c_int,
    broken: bool = false,
    reply_deadline_ms: i64 = 0,
    account: ?[*:0]u8 = null,
    acct_done: bool = false,
    acct_sends: u8 = 0,
    pending: i16 = -1,
    skip_lf: bool = false,
    type_unconfirmed: bool = false,
    utf8_unconfirmed: bool = false,
    reply_timeout_ms: c_int = 0,
    epsv_skip: bool = false,
    port: c_int = 21,
};
fn connReadByte(conn: *Conn) ?u8 {
    while (true) {
        if (conn.pending >= 0) {
            const ch: u8 = @intCast(conn.pending);
            conn.pending = -1;
            if (conn.skip_lf) {
                conn.skip_lf = false;
                if (ch == '\n') continue;
            }
            return ch;
        }
        if (conn.rpos >= conn.rlen) {
            if (conn.reply_deadline_ms != 0 and nowMs() > conn.reply_deadline_ms) return null;
            var n: isize = 0;
            if (conn.tls) |t| {
                n = if_tls_read(t, &conn.rbuf, conn.rbuf.len);
            } else {
                n = recv(conn.fd, &conn.rbuf, conn.rbuf.len, 0);
            }
            if (n <= 0) return null;
            conn.rpos = 0;
            conn.rlen = @intCast(n);
        }
        const ch = conn.rbuf[conn.rpos];
        conn.rpos += 1;
        if (conn.skip_lf) {
            conn.skip_lf = false;
            if (ch == '\n') continue;
        }
        return ch;
    }
}
fn connReadLine(conn: *Conn, out: *abi.Buf) bool {
    while (true) {
        if (conn.reply_deadline_ms != 0 and out.len % 64 == 0 and nowMs() > conn.reply_deadline_ms) return false;
        const ch = connReadByte(conn) orelse return out.len > 0;
        if (if_buf_append_char(out, ch) != abi.OK) return false;
        if (ch == '\n') return true;
        if (ch == '\r') {
            if (conn.pending >= 0) {
                if (conn.pending == '\n') {
                    conn.pending = -1;
                    if (if_buf_append_char(out, '\n') != abi.OK) return false;
                }
                return true;
            }
            if (conn.rpos < conn.rlen) {
                if (conn.rbuf[conn.rpos] == '\n') {
                    conn.rpos += 1;
                    if (if_buf_append_char(out, '\n') != abi.OK) return false;
                }
                return true;
            }
            conn.skip_lf = true;
            return true;
        }
        if (out.len > 65536) return false;
    }
}
fn connWrite(conn: *Conn, data: [*]const u8, len: usize) bool {
    var done: usize = 0;
    const deadline = nowMs() + @as(i64, @max(conn.timeout_ms, 1000)) * 4;
    while (done < len) {
        if (nowMs() > deadline) return false;
        var n: isize = 0;
        if (conn.tls) |t| {
            n = if_tls_write(t, data + done, len - done);
        } else {
            const flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0;
            n = send(conn.fd, data + done, @min(len - done, 1 << 30), flags);
        }
        if (n <= 0) return false;
        done += @intCast(n);
    }
    return true;
}
fn readReply(conn: *Conn, out_text: ?*abi.Buf) c_int {
    if (conn.broken) return -1;
    conn.reply_deadline_ms = nowMs() + @as(i64, if (conn.reply_timeout_ms > 0) conn.reply_timeout_ms else @max(conn.timeout_ms, 1000) * 4);
    defer conn.reply_deadline_ms = 0;
    var code: c_int = -1;
    var lines: usize = 0;
    var garbage: usize = 0;
    var total: usize = 0;
    while (true) {
        lines += 1;
        if (lines > 512 or total > 262144) { conn.broken = true; return -1; }
        var line: abi.Buf = undefined;
        if_buf_init(&line);
        defer if_buf_free(&line);
        if (!connReadLine(conn, &line)) { conn.broken = true; return -1; }
        const s: []const u8 = if (line.data) |d| d[0..line.len] else "";
        total += s.len;
        if (s.len == 0 or (s[s.len - 1] != '\n' and s[s.len - 1] != '\r')) { conn.broken = true; return -1; }
        if (out_text) |o| _ = bufStr(o, s);
        if (s.len >= 3 and s[0] >= '1' and s[0] <= '6' and s[1] >= '0' and s[1] <= '9' and s[2] >= '0' and s[2] <= '9' and (s.len == 3 or s[3] == ' ' or s[3] == '-' or s[3] == '\r' or s[3] == '\n')) {
            const this_code: c_int = @as(c_int, s[0] - '0') * 100 + @as(c_int, s[1] - '0') * 10 + @as(c_int, s[2] - '0');
            if (code < 0) code = this_code;
            if (s.len == 3 or s[3] == ' ' or s[3] == '\r' or s[3] == '\n') {
                if (this_code == code) return code;
                conn.broken = true;
                return -1;
            }
            if (this_code != code) { conn.broken = true; return -1; }
        } else if (code < 0) {
            garbage += 1;
            if (garbage > 8) { conn.broken = true; return -1; }
            continue;
        }
    }
}
fn sendCmd(conn: *Conn, cmd: []const u8, arg: ?[]const u8, out_text: ?*abi.Buf) c_int {
    if (conn.broken) return -1;
    if (arg) |a| {
        for (a) |ch| {
            if (ch == 0 or ch == '\r' or ch == '\n') return -1;
        }
    }
    var line: abi.Buf = undefined;
    if_buf_init(&line);
    defer if_buf_free(&line);
    var rc = bufStr(&line, cmd);
    if (rc == abi.OK and arg != null) {
        rc = if_buf_append_char(&line, ' ');
        if (rc == abi.OK) rc = bufStr(&line, arg.?);
    }
    if (rc == abi.OK) rc = if_buf_append_str(&line, "\r\n");
    if (rc != abi.OK) return -1;
    if (!connWrite(conn, line.data.?, line.len)) {
        conn.broken = true;
        return -1;
    }
    return readReply(conn, out_text);
}
fn sendAcctCode(conn: *Conn) c_int {
    if (conn.acct_sends >= 4) return -1;
    const account = conn.account orelse return -1;
    conn.acct_sends += 1;
    const code = sendCmd(conn, "ACCT", abi.sliceZ(account), null);
    if (code == 230 or code == 202) conn.acct_done = true;
    return code;
}
fn sendAcct(conn: *Conn) bool {
    const code = sendAcctCode(conn);
    return code == 230 or code == 202;
}
fn sendCmdAcct(conn: *Conn, cmd: []const u8, arg: ?[]const u8, out_text: ?*abi.Buf) c_int {
    var code = sendCmd(conn, cmd, arg, out_text);
    if ((code == 332 or code == 532) and !conn.acct_done) {
        if (!sendAcct(conn)) return code;
        if (out_text) |o| o.len = 0;
        code = sendCmd(conn, cmd, arg, out_text);
    }
    return code;
}
fn makeTlsOptions(conn: *Conn, ca_buf: *abi.Buf) ?TlsOptions {
    var opts = TlsOptions{
        .hostname = conn.host,
        .alpn = null,
        .ca_der = null,
        .ca_der_len = 0,
        .ca_pem = null,
        .ca_pem_len = 0,
        .now_unix = 0,
        .timeout_ms = conn.timeout_ms,
        .flags = 0,
    };
    if (c.getenv("IF_FTPS_CA_PEM_FILE")) |path| {
        if (path[0] == 0) return null;
        const fp = c.fopen(path, "rb") orelse return null;
        var read_ok = true;
        var chunk: [8192]u8 = undefined;
        while (ca_buf.len <= 1048576) {
            const n = c.fread(&chunk, 1, chunk.len, fp);
            if (n == 0) {
                if (ferror(fp) != 0) read_ok = false;
                break;
            }
            if (if_buf_append(ca_buf, &chunk, n) != abi.OK) {
                read_ok = false;
                break;
            }
        }
        _ = c.fclose(fp);
        if (!read_ok or ca_buf.len == 0 or ca_buf.len > 1048576) return null;
        opts.ca_pem = ca_buf.data;
        opts.ca_pem_len = ca_buf.len;
    }
    return opts;
}
fn startTls(conn: *Conn, err: ?[*]u8, errcap: usize) c_int {
    if (conn.tls != null) return abi.OK;
    var ca_buf: abi.Buf = undefined;
    if_buf_init(&ca_buf);
    defer if_buf_free(&ca_buf);
    const opts = makeTlsOptions(conn, &ca_buf) orelse {
        abi.setErr(err, errcap, "ftps CA file unreadable");
        return abi.ERR_IO;
    };
    var tls: ?*TlsConn = null;
    const fd_int: c_int = if (builtin.os.tag == .windows) @intCast(@as(isize, @bitCast(conn.fd))) else conn.fd;
    const rc = if_tls_connect_fd(fd_int, &opts, &tls, err, errcap);
    if (rc != abi.OK) return rc;
    conn.tls = tls;
    conn.rpos = 0;
    conn.rlen = 0;
    return abi.OK;
}
fn openControl(u: *const FtpUrl, timeout_ms: c_int, err: ?[*]u8, errcap: usize) ?*Conn {
    if (ftpTorBlocked(err, errcap)) return null;
    const fd = dialHost(u.host, u.port, timeout_ms) orelse {
        abi.setErr(err, errcap, "ftp connection failed");
        return null;
    };
    const conn = abi.create(Conn) orelse {
        closeSock(fd);
        return null;
    };
    conn.fd = fd;
    conn.tls = null;
    conn.rpos = 0;
    conn.rlen = 0;
    if_buf_init(&conn.features);
    conn.host = abi.dupeZ(u.host) orelse {
        closeSock(fd);
        c.free(conn);
        return null;
    };
    conn.broken = false;
    conn.reply_timeout_ms = 0;
    conn.epsv_skip = false;
    conn.port = u.port;
    conn.type_unconfirmed = false;
    conn.utf8_unconfirmed = false;
    conn.acct_done = false;
    conn.acct_sends = 0;
    conn.pending = -1;
    conn.skip_lf = false;
    {
        var account: []const u8 = abi.sliceZ(u.user);
        if (!ciEq(account, "anonymous")) {
            if (c.getenv("IF_FTP_ACCOUNT")) |v| {
                const env_account = abi.sliceZ(v);
                var env_ok = env_account.len > 0 and env_account.len <= 255;
                for (env_account) |ch| {
                    if (ch < 0x20 or ch == 0x7F) env_ok = false;
                }
                var host_ok = false;
                if (c.getenv("IF_FTP_ACCOUNT_HOST")) |hv| {
                    var want = trim(abi.sliceZ(hv));
                    var want_port: c_int = 0;
                    if (want.len >= 2 and want[0] == '[') {
                        if (indexOf(want, "]")) |close_at| {
                            const rest = want[close_at + 1 ..];
                            if (rest.len == 0) {
                                want = want[1..close_at];
                            } else if (rest.len > 1 and rest[0] == ':') {
                                var pv: c_int = 0;
                                var port_ok = true;
                                for (rest[1..]) |ch| {
                                    if (ch < '0' or ch > '9') port_ok = false;
                                    if (pv <= 65535) pv = pv * 10 + (ch - '0');
                                }
                                if (port_ok and pv > 0 and pv <= 65535) want_port = pv else want = "";
                                want = if (want.len > 0) want[1..close_at] else want;
                            } else want = "";
                        } else want = "";
                    } else if (indexOf(want, ":")) |colon| {
                        if (indexOf(want[colon + 1 ..], ":") == null) {
                            var pv: c_int = 0;
                            var port_ok = colon + 1 < want.len;
                            for (want[colon + 1 ..]) |ch| {
                                if (ch < '0' or ch > '9') port_ok = false;
                                if (pv <= 65535) pv = pv * 10 + (ch - '0');
                            }
                            if (port_ok and pv > 0 and pv <= 65535) {
                                want_port = pv;
                                want = want[0..colon];
                            } else want = "";
                        }
                    }
                    while (want.len > 1 and want[want.len - 1] == '.') want = want[0 .. want.len - 1];
                    var have = abi.sliceZ(u.host);
                    while (have.len > 1 and have[have.len - 1] == '.') have = have[0 .. have.len - 1];
                    host_ok = want.len > 0 and ciEq(want, have) and (want_port == 0 or want_port == u.port);
                }
                if (env_ok and host_ok) account = env_account;
            }
        }
        conn.account = abi.dupeZN(account.ptr, account.len) orelse {
            closeSock(fd);
            if_buf_free(&conn.features);
            c.free(conn.host);
            c.free(conn);
            return null;
        };
    }
    conn.secure = u.secure;
    conn.prot_p = false;
    conn.data_tls_pre = false;
    if (c.getenv("IF_FTPS_DATA_TLS")) |v| {
        if (ciEq(abi.sliceZ(v), "pre")) conn.data_tls_pre = true;
    }
    conn.timeout_ms = timeout_ms;
    if (u.implicit) {
        if (startTls(conn, err, errcap) != abi.OK) {
            closeControl(conn);
            return null;
        }
    }
    var greeting = readReply(conn, null);
    var greeting_waits: usize = 0;
    while (greeting == 120 and greeting_waits < 4) : (greeting_waits += 1) {
        greeting = readReply(conn, null);
    }
    if (greeting != 220) {
        abi.setErr(err, errcap, "ftp greeting rejected");
        closeControl(conn);
        return null;
    }
    if (u.secure and !u.implicit) {
        const auth_code = sendCmd(conn, "AUTH", "TLS", null);
        if (auth_code != 234 and auth_code != 334) {
            abi.setErr(err, errcap, "ftps AUTH TLS rejected");
            closeControl(conn);
            return null;
        }
        if (startTls(conn, err, errcap) != abi.OK) {
            closeControl(conn);
            return null;
        }
    }
    if (u.secure) {
        const pbsz = sendCmd(conn, "PBSZ", "0", null);
        if (pbsz != 200 and pbsz != 202) {
            abi.setErr(err, errcap, "ftps PBSZ rejected");
            closeControl(conn);
            return null;
        }
        const prot = sendCmd(conn, "PROT", "P", null);
        if (prot != 200) {
            abi.setErr(err, errcap, "ftps PROT P rejected");
            closeControl(conn);
            return null;
        }
        conn.prot_p = true;
    }
    var code = sendCmd(conn, "USER", abi.sliceZ(u.user), null);
    var pass_sent: usize = 0;
    var acct_sent: usize = 0;
    var login_steps: usize = 0;
    while (code != 230 and login_steps < 6) : (login_steps += 1) {
        if (code == 331 and pass_sent < 2) {
            pass_sent += 1;
            code = sendCmd(conn, "PASS", abi.sliceZ(u.pass), null);
        } else if (code == 332 and acct_sent < 2) {
            acct_sent += 1;
            const acct_code = sendAcctCode(conn);
            code = if (acct_code == 202 and pass_sent == 0) 331 else if (acct_code == 202) 230 else acct_code;
        } else break;
    }
    if (code != 230) {
        abi.setErr(err, errcap, "ftp login failed");
        closeControl(conn);
        return null;
    }
    const feat_code = sendCmd(conn, "FEAT", null, &conn.features);
    if (feat_code != 211) conn.features.len = 0;
    if (hasFeature(conn, "UTF8")) {
        const opts_code = sendCmd(conn, "OPTS", "UTF8 ON", null);
        if (opts_code != 200) conn.utf8_unconfirmed = true;
    } else {
        conn.utf8_unconfirmed = true;
    }
    const type_code = sendCmd(conn, "TYPE", if (u.type_param == 'a') "A" else "I", null);
    if (type_code == 202 and u.type_param != 'a') conn.type_unconfirmed = true;
    if (type_code != 200 and !(type_code == 202 and u.type_param != 'a')) {
        abi.setErr(err, errcap, "ftp TYPE rejected");
        closeControl(conn);
        return null;
    }
    return conn;
}
fn closeControl(conn: *Conn) void {
    if (!conn.broken) _ = sendCmd(conn, "QUIT", null, null);
    if (conn.tls) |t| {
        if_tls_close(t);
    } else {
        closeSock(conn.fd);
    }
    if_buf_free(&conn.features);
    c.free(conn.host);
    if (conn.account) |account| c.free(account);
    c.free(conn);
}
fn hasFeature(conn: *Conn, name: []const u8) bool {
    const s: []const u8 = if (conn.features.data) |d| d[0..conn.features.len] else "";
    var pos: usize = 0;
    while (pos < s.len) {
        var end = pos;
        while (end < s.len and s[end] != '\n') end += 1;
        const line = trim(s[pos..end]);
        if (startsCi(line, name) and (line.len == name.len or line[name.len] == ' ' or line[name.len] == ';' or line[name.len] == '\t')) return true;
        pos = end + 1;
    }
    return false;
}
const DataConn = struct {
    fd: Sock,
    tls: ?*TlsConn,
    listen_fd: Sock = invalid_sock,
    timeout_ms: c_int = 20000,
    control_fd: Sock = invalid_sock,
    start_ms: i64 = 0,
    last_progress_ms: i64 = 0,
    moved_bytes: i64 = 0,
};
fn transferDeadlineMs(expected_bytes: i64) i64 {
    if (expected_bytes < 0) return 2 * 3600 * 1000;
    const by_rate = @divTrunc(expected_bytes, 64) + 600000;
    return @min(@max(by_rate, 600000), 24 * 3600 * 1000);
}
fn transferExpired(dc: *DataConn, expected_bytes: i64) bool {
    const now = nowMs();
    if (dc.start_ms == 0) {
        dc.start_ms = now;
        dc.last_progress_ms = now;
    }
    if (now - dc.start_ms > transferDeadlineMs(expected_bytes)) return true;
    return dc.last_progress_ms != 0 and now - dc.last_progress_ms > 600000;
}
var ftp_active_mode: i32 = -1;
export fn if_ftp_set_active_mode(mode: c_int) callconv(.c) void {
    @atomicStore(i32, &ftp_active_mode, if (mode < 0) -1 else if (mode == 0) 0 else 1, .release);
}
export fn if_ftp_active_mode() callconv(.c) c_int {
    return @atomicLoad(i32, &ftp_active_mode, .acquire);
}
fn ftpWantActiveFirst() bool {
    const mode = @atomicLoad(i32, &ftp_active_mode, .acquire);
    if (mode >= 0) return mode == 1;
    if (c.getenv("IF_FTP_ACTIVE")) |v| return ciEq(abi.sliceZ(v), "1");
    return false;
}
fn ftpActiveAllowed() bool {
    const mode = @atomicLoad(i32, &ftp_active_mode, .acquire);
    if (mode >= 0) return mode == 1;
    if (c.getenv("IF_FTP_ACTIVE")) |v| return ciEq(abi.sliceZ(v), "1");
    return false;
}
fn setSockTimeout(fd: Sock, timeout_ms: c_int) void {
    if (comptime builtin.os.tag == .windows) {
        var t: u32 = @intCast(@max(timeout_ms, 1000));
        _ = setsockopt(fd, 0xffff, 0x1006, &t, @sizeOf(u32));
        _ = setsockopt(fd, 0xffff, 0x1005, &t, @sizeOf(u32));
    } else {
        var tv: Timeval = undefined;
        tv.sec = @divTrunc(@max(timeout_ms, 1000), 1000);
        tv.usec = @intCast(@mod(@max(timeout_ms, 1000), 1000) * 1000);
        const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
        const rcv: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1006 else 20;
        const snd: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1005 else 21;
        _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(Timeval));
        _ = setsockopt(fd, sol, snd, &tv, @sizeOf(Timeval));
    }
}
fn openDataActive(conn: *Conn, err: ?[*]u8, errcap: usize) ?DataConn {
    if (!ftpActiveAllowed()) return null;
    if (!ensureWinsock()) return null;
    var local: [128]u8 align(8) = @splat(0);
    var local_len: u32 = local.len;
    if (getsockname(conn.fd, &local, &local_len) != 0) {
        abi.setErr(err, errcap, "ftp active getsockname failed");
        return null;
    }
    const family: u16 = @as(u16, local[0]) | (@as(u16, local[1]) << 8);
    const is_v4 = family == 2;
    const is_v6 = family == 10 or family == 23 or family == 30;
    if (!is_v4 and !is_v6) {
        abi.setErr(err, errcap, "ftp active unsupported address family");
        return null;
    }
    const addr_len: u32 = if (is_v4) 16 else 28;
    const lfd = socket(@intCast(family), 1, 0);
    if (lfd == invalid_sock) return null;
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(lfd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
    var bind_addr: [128]u8 align(8) = @splat(0);
    _ = c.memcpy(&bind_addr, &local, addr_len);
    bind_addr[2] = 0;
    bind_addr[3] = 0;
    if (bind(lfd, &bind_addr, addr_len) != 0 or listen(lfd, 1) != 0) {
        closeSock(lfd);
        abi.setErr(err, errcap, "ftp active listen failed");
        return null;
    }
    var bound: [128]u8 align(8) = @splat(0);
    var bound_len: u32 = bound.len;
    if (getsockname(lfd, &bound, &bound_len) != 0) {
        closeSock(lfd);
        return null;
    }
    const port: c_int = (@as(c_int, bound[2]) << 8) | bound[3];
    var arg_buf: [256]u8 = undefined;
    var accepted = false;
    if (is_v4) {
        _ = c.snprintf(&arg_buf, arg_buf.len, "|1|%d.%d.%d.%d|%d|", local[4], local[5], local[6], local[7], port);
        const code = sendCmdAcct(conn, "EPRT", abi.sliceZ(@ptrCast(&arg_buf)), null);
        accepted = code == 200;
        if (!accepted) {
            _ = c.snprintf(&arg_buf, arg_buf.len, "%d,%d,%d,%d,%d,%d", local[4], local[5], local[6], local[7], @divTrunc(port, 256), @mod(port, 256));
            const pcode = sendCmdAcct(conn, "PORT", abi.sliceZ(@ptrCast(&arg_buf)), null);
            accepted = pcode == 200;
        }
    } else {
        var ip_buf: [128]u8 = undefined;
        var pos: usize = 0;
        var gi: usize = 0;
        while (gi < 8) : (gi += 1) {
            const g: c_uint = (@as(c_uint, local[8 + gi * 2]) << 8) | local[9 + gi * 2];
            const written = c.snprintf(ip_buf[pos..].ptr, ip_buf.len - pos, if (gi == 0) "%x" else ":%x", g);
            if (written <= 0) break;
            pos += @intCast(written);
        }
        _ = c.snprintf(&arg_buf, arg_buf.len, "|2|%s|%d|", @as([*:0]const u8, @ptrCast(&ip_buf)), port);
        const code = sendCmdAcct(conn, "EPRT", abi.sliceZ(@ptrCast(&arg_buf)), null);
        accepted = code == 200;
    }
    if (!accepted) {
        closeSock(lfd);
        abi.setErr(err, errcap, "ftp active EPRT/PORT rejected");
        return null;
    }
    setSockTimeout(lfd, conn.timeout_ms);
    return DataConn{ .fd = invalid_sock, .tls = null, .listen_fd = lfd, .timeout_ms = conn.timeout_ms, .control_fd = conn.fd };
}
fn ensureDataAccepted(dc: *DataConn) bool {
    if (dc.listen_fd == invalid_sock) return dc.fd != invalid_sock;
    var peer: [128]u8 align(8) = @splat(0);
    var peer_len: u32 = peer.len;
    const fd = accept(dc.listen_fd, &peer, &peer_len);
    closeSock(dc.listen_fd);
    dc.listen_fd = invalid_sock;
    if (fd == invalid_sock) return false;
    if (dc.control_fd != invalid_sock) {
        var ctrl: [128]u8 align(8) = @splat(0);
        var ctrl_len: u32 = ctrl.len;
        if (getpeername(dc.control_fd, &ctrl, &ctrl_len) != 0) {
            closeSock(fd);
            return false;
        }
        {
            const family: u16 = @as(u16, peer[0]) | (@as(u16, peer[1]) << 8);
            const ctrl_family: u16 = @as(u16, ctrl[0]) | (@as(u16, ctrl[1]) << 8);
            var same = family == ctrl_family;
            if (same and family == 2) {
                same = c.memcmp(peer[4..8].ptr, ctrl[4..8].ptr, 4) == 0;
            } else if (same and (family == 10 or family == 23 or family == 30)) {
                same = c.memcmp(peer[8..24].ptr, ctrl[8..24].ptr, 16) == 0;
            }
            if (!same) {
                closeSock(fd);
                return false;
            }
        }
    }
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
    setSockTimeout(fd, dc.timeout_ms);
    dc.fd = fd;
    return true;
}
fn isPrivateHost(host: []const u8) bool {
    if (ciEq(host, "localhost")) return true;
    var parts: [4]u8 = undefined;
    if (!parseIpv4(host, &parts)) return false;
    return parts[0] == 0 or parts[0] == 10 or parts[0] == 127 or
        (parts[0] == 172 and parts[1] >= 16 and parts[1] <= 31) or
        (parts[0] == 192 and parts[1] == 168) or
        (parts[0] == 169 and parts[1] == 254);
}

const EpsvCacheEntry = struct {
    used: bool = false,
    host: [256]u8 = @splat(0),
    host_len: usize = 0,
    port: c_int = 0,
    expires_ms: i64 = 0,
};
var epsv_cache: [16]EpsvCacheEntry = @splat(.{});
var epsv_cache_lock: u32 = 0;
fn epsvCacheLock() bool {
    var spins: usize = 0;
    while (@cmpxchgWeak(u32, &epsv_cache_lock, 0, 1, .acquire, .monotonic) != null) {
        spins += 1;
        if (spins > 200000) return false;
        if (spins % 1024 == 0) _ = sched_yield();
    }
    return true;
}
fn epsvCacheKey(host_in: []const u8, buf: *[256]u8) ?[]const u8 {
    var h = host_in;
    while (h.len > 1 and h[h.len - 1] == '.') h = h[0 .. h.len - 1];
    if (h.len == 0 or h.len >= 256) return null;
    for (h) |ch| if (ch == ':') return null;
    for (h, 0..) |ch, i| buf[i] = lower(ch);
    return buf[0..h.len];
}
fn epsvCacheSkip(host_in: []const u8, port: c_int) bool {
    var key_buf: [256]u8 = undefined;
    const host = epsvCacheKey(host_in, &key_buf) orelse return false;
    if (!epsvCacheLock()) return false;
    defer @atomicStore(u32, &epsv_cache_lock, 0, .release);
    const now = nowMs();
    for (&epsv_cache) |*e| {
        if (e.used and e.port == port and e.host_len == host.len and c.memcmp(&e.host, host.ptr, host.len) == 0) {
            if (now > e.expires_ms) {
                e.used = false;
                return false;
            }
            return true;
        }
    }
    return false;
}
fn epsvCacheMark(host_in: []const u8, port: c_int) void {
    var key_buf: [256]u8 = undefined;
    const host = epsvCacheKey(host_in, &key_buf) orelse return;
    if (!epsvCacheLock()) return;
    defer @atomicStore(u32, &epsv_cache_lock, 0, .release);
    var slot: ?*EpsvCacheEntry = null;
    for (&epsv_cache) |*e| {
        if (e.used and e.port == port and e.host_len == host.len and c.memcmp(&e.host, host.ptr, host.len) == 0) slot = e;
    }
    if (slot == null) {
        const now = nowMs();
        for (&epsv_cache) |*e| {
            if (!e.used or now > e.expires_ms) {
                slot = e;
                break;
            }
        }
    }
    if (slot == null) {
        slot = &epsv_cache[0];
        for (&epsv_cache) |*e| {
            if (e.expires_ms < slot.?.expires_ms) slot = e;
        }
    }
    const e = slot.?;
    e.* = .{};
    e.used = true;
    _ = c.memcpy(&e.host, host.ptr, host.len);
    e.host_len = host.len;
    e.port = port;
    e.expires_ms = nowMs() + 600000;
}
fn finalReplyLine(text: []const u8, code: c_int) []const u8 {
    var pos: usize = 0;
    var found: []const u8 = "";
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        var line = text[pos..end];
        while (line.len > 0 and (line[line.len - 1] == '\r' or line[line.len - 1] == ' ' or line[line.len - 1] == '\t')) line = line[0 .. line.len - 1];
        if (line.len >= 3 and line[0] == @as(u8, @intCast('0' + @divTrunc(code, 100))) and line[1] == @as(u8, @intCast('0' + @mod(@divTrunc(code, 10), 10))) and line[2] == @as(u8, @intCast('0' + @mod(code, 10))) and (line.len == 3 or line[3] == ' ')) found = line;
        pos = end + 1;
    }
    return found;
}
fn openDataPassive(conn: *Conn, err: ?[*]u8, errcap: usize) ?DataConn {
    var host_buf: [256]u8 = undefined;
    var data_port: c_int = 0;
    var ok = false;
    if (!conn.epsv_skip and epsvCacheSkip(abi.sliceZ(conn.host), conn.port)) conn.epsv_skip = true;
    if (!conn.epsv_skip) {
        var text: abi.Buf = undefined;
        if_buf_init(&text);
        defer if_buf_free(&text);
        conn.reply_timeout_ms = @min(@max(conn.timeout_ms, 1000), 3000);
        if (conn.tls == null) setSockTimeout(conn.fd, conn.reply_timeout_ms);
        const code = sendCmdAcct(conn, "EPSV", null, &text);
        if (conn.tls == null) setSockTimeout(conn.fd, conn.timeout_ms);
        conn.reply_timeout_ms = 0;
        if (code != 229) {
            conn.epsv_skip = true;
            if (code != 332 and code != 425 and code != 532) epsvCacheMark(abi.sliceZ(conn.host), conn.port);
        }
        if (code == 229) {
            const s: []const u8 = finalReplyLine(if (text.data) |d| d[0..text.len] else "", 229);
            var search_end = s.len;
            var candidates: usize = 0;
            var epsv_ambiguous = false;
            while (candidates < 64) : (candidates += 1) {
                const at = lastIndexOf(s[0..search_end], '(') orelse break;
                search_end = at;
                if (at + 4 >= s.len) continue;
                const delim = s[at + 1];
                if ((delim >= '0' and delim <= '9') or (delim >= 'a' and delim <= 'z') or (delim >= 'A' and delim <= 'Z')) continue;
                if (s[at + 2] != delim or s[at + 3] != delim) continue;
                var i = at + 4;
                var v: c_int = 0;
                var digits: usize = 0;
                while (i < s.len and s[i] >= '0' and s[i] <= '9') : (i += 1) {
                    v = v * 10 + (s[i] - '0');
                    digits += 1;
                    if (digits > 5) break;
                }
                if (digits >= 1 and digits <= 5 and v >= 1024 and v <= 65535 and i + 1 < s.len and s[i] == delim and s[i + 1] == ')') {
                    if (ok and data_port != v) {
                        epsv_ambiguous = true;
                        break;
                    }
                    data_port = v;
                    _ = c.snprintf(&host_buf, host_buf.len, "%s", conn.host);
                    ok = true;
                }
            }
            if (epsv_ambiguous) ok = false;
        }
    }
    if (!ok and !conn.epsv_skip) {
        conn.epsv_skip = true;
        epsvCacheMark(abi.sliceZ(conn.host), conn.port);
    }
    if (!ok) {
        var text: abi.Buf = undefined;
        if_buf_init(&text);
        defer if_buf_free(&text);
        const code = sendCmdAcct(conn, "PASV", null, &text);
        if (code != 227) {
            abi.setErr(err, errcap, "ftp passive mode rejected");
            return null;
        }
        const s: []const u8 = finalReplyLine(if (text.data) |d| d[0..text.len] else "", 227);
        var nums: [6]c_int = .{ 0, 0, 0, 0, 0, 0 };
        var parsed = false;
        var pasv_ambiguous = false;
        var search_end = s.len;
        var candidates: usize = 0;
        while (candidates < 64) : (candidates += 1) {
            var open_p = lastIndexOf(s[0..search_end], '(');
            if (open_p == null and candidates == 0) {
                if (indexOf(s, ",") != null) {
                    var scan: usize = 3;
                    while (scan < s.len) : (scan += 1) {
                        if (s[scan] >= '0' and s[scan] <= '9') {
                            open_p = scan - 1;
                            break;
                        }
                    }
                }
            }
            const open_at = open_p orelse break;
            search_end = open_at;
            var trial: [6]c_int = .{ 0, 0, 0, 0, 0, 0 };
            var count: usize = 0;
            var i = open_at + 1;
            var malformed = false;
            while (count < 6) {
                var spaces: usize = 0;
                while (i < s.len and s[i] == ' ' and spaces < 16) : (spaces += 1) i += 1;
                var v: c_int = 0;
                var digits: usize = 0;
                while (i < s.len and s[i] >= '0' and s[i] <= '9') : (i += 1) {
                    v = v * 10 + (s[i] - '0');
                    digits += 1;
                    if (digits > 3 or v > 255) malformed = true;
                }
                if (digits == 0) malformed = true;
                if (malformed) break;
                trial[count] = v;
                count += 1;
                spaces = 0;
                while (i < s.len and s[i] == ' ' and spaces < 16) : (spaces += 1) i += 1;
                if (count < 6) {
                    if (i >= s.len or s[i] != ',') {
                        malformed = true;
                        break;
                    }
                    i += 1;
                }
            }
            if (malformed or count != 6) continue;
            if (i < s.len and s[i] != ')' and s[i] != '\r' and s[i] != '\n' and s[i] != ' ' and s[i] != '.') continue;
            if (parsed) {
                var same = true;
                for (trial, 0..) |tv, ti| {
                    if (tv != nums[ti]) same = false;
                }
                if (!same) {
                    pasv_ambiguous = true;
                    break;
                }
            } else {
                nums = trial;
                parsed = true;
            }
        }
        if (pasv_ambiguous) parsed = false;
        if (!parsed) {
            abi.setErr(err, errcap, "ftp PASV reply malformed");
            return null;
        }
        data_port = nums[4] * 256 + nums[5];
        if (data_port < 1024) {
            abi.setErr(err, errcap, "ftp PASV reply malformed");
            return null;
        }
        _ = c.snprintf(&host_buf, host_buf.len, "%s", conn.host);
    }
    const fd = dialHost(@ptrCast(&host_buf), data_port, conn.timeout_ms) orelse {
        abi.setErr(err, errcap, "ftp data connection failed");
        return null;
    };
    const dc = DataConn{ .fd = fd, .tls = null, .timeout_ms = conn.timeout_ms, .control_fd = conn.fd };
    return dc;
}

fn openData(conn: *Conn, err: ?[*]u8, errcap: usize) ?DataConn {
    if (ftpWantActiveFirst()) {
        if (openDataActive(conn, err, errcap)) |dc| return dc;
        return openDataPassive(conn, err, errcap);
    }
    if (openDataPassive(conn, err, errcap)) |dc| return dc;
    return openDataActive(conn, err, errcap);
}
fn wrapDataTls(conn: *Conn, dc: *DataConn, err: ?[*]u8, errcap: usize) bool {
    if (!ensureDataAccepted(dc)) {
        abi.setErr(err, errcap, "ftp active data accept failed");
        return false;
    }
    if (!conn.secure) return true;
    if (!conn.prot_p) {
        abi.setErr(err, errcap, "ftps PROT P not in effect");
        return false;
    }
    var ca_buf: abi.Buf = undefined;
    if_buf_init(&ca_buf);
    defer if_buf_free(&ca_buf);
    const opts = makeTlsOptions(conn, &ca_buf) orelse {
        abi.setErr(err, errcap, "ftps CA file unreadable");
        return false;
    };
    var tls: ?*TlsConn = null;
    const fd_int: c_int = if (builtin.os.tag == .windows) @intCast(@as(isize, @bitCast(dc.fd))) else dc.fd;
    const rc = if_tls_connect_fd(fd_int, &opts, &tls, err, errcap);
    if (rc != abi.OK) {
        abi.setErr(err, errcap, "ftps data channel TLS failed");
        return false;
    }
    dc.tls = tls;
    return true;
}
fn beginTransfer(conn: *Conn, dc: *DataConn, cmd: []const u8, arg: ?[]const u8, err: ?[*]u8, errcap: usize) c_int {
    return beginTransferEx(conn, dc, cmd, arg, 0, err, errcap);
}
fn beginTransferEx(conn: *Conn, dc: *DataConn, cmd: []const u8, arg: ?[]const u8, rest_offset: i64, err: ?[*]u8, errcap: usize) c_int {
    if (conn.secure and !conn.prot_p) {
        abi.setErr(err, errcap, "ftps PROT P not in effect");
        return -1;
    }
    var tls_retry_done = false;
    var acct_retry_done = false;
    while (true) {
        const passive = dc.listen_fd == invalid_sock and dc.fd != invalid_sock;
        if (conn.data_tls_pre and passive and conn.secure and conn.prot_p) {
            if (!wrapDataTls(conn, dc, err, errcap)) {
                closeData(dc);
                conn.broken = true;
                return -1;
            }
            const pre_code = sendCmd(conn, cmd, arg, null);
            if (pre_code == 125 or pre_code == 150) return pre_code;
            closeData(dc);
            if ((pre_code == 332 or pre_code == 532) and !acct_retry_done) {
                acct_retry_done = true;
                if (!sendAcct(conn)) return pre_code;
                dc.* = openData(conn, err, errcap) orelse return -1;
                if (rest_offset > 0) {
                    var rest_arg: [32]u8 = undefined;
                    _ = c.snprintf(&rest_arg, rest_arg.len, "%lld", @as(c_longlong, rest_offset));
                    if (sendCmdAcct(conn, "REST", abi.sliceZ(@ptrCast(&rest_arg)), null) != 350) {
                        closeData(dc);
                        abi.setErr(err, errcap, "ftp REST rejected on ACCT retry");
                        return -1;
                    }
                }
                continue;
            }
            return -1;
        }
        const code = sendCmd(conn, cmd, arg, null);
        if (code == 332 or code == 532) {
            closeData(dc);
            if (acct_retry_done) return code;
            acct_retry_done = true;
            if (!sendAcct(conn)) return code;
            dc.* = openData(conn, err, errcap) orelse return -1;
            if (rest_offset > 0) {
                var rest_arg: [32]u8 = undefined;
                _ = c.snprintf(&rest_arg, rest_arg.len, "%lld", @as(c_longlong, rest_offset));
                if (sendCmdAcct(conn, "REST", abi.sliceZ(@ptrCast(&rest_arg)), null) != 350) {
                    closeData(dc);
                    abi.setErr(err, errcap, "ftp REST rejected on ACCT retry");
                    return -1;
                }
            }
            continue;
        }
        if (code != 125 and code != 150) {
            if (code >= 200 and code < 300) {
                closeData(dc);
                return -1;
            }
            return code;
        }
        if (wrapDataTls(conn, dc, err, errcap)) return code;
        closeData(dc);
        const final_code = readReply(conn, null);
        if (final_code < 0) return -1;
        if (!tls_retry_done and conn.secure and conn.prot_p and passive and !conn.data_tls_pre) {
            tls_retry_done = true;
            conn.data_tls_pre = true;
            dc.* = openDataPassive(conn, err, errcap) orelse return -1;
            if (rest_offset > 0) {
                var rest_arg: [32]u8 = undefined;
                _ = c.snprintf(&rest_arg, rest_arg.len, "%lld", @as(c_longlong, rest_offset));
                const rest_code = sendCmdAcct(conn, "REST", abi.sliceZ(@ptrCast(&rest_arg)), null);
                if (rest_code != 350) {
                    closeData(dc);
                    abi.setErr(err, errcap, "ftp REST rejected on FTPS retry");
                    return -1;
                }
            }
            continue;
        }
        return -1;
    }
}
fn dataRead(dc: *DataConn, buf: [*]u8, cap: usize) isize {
    if (!ensureDataAccepted(dc)) return -1;
    if (dc.start_ms == 0) dc.start_ms = nowMs();
    const n: isize = if (dc.tls) |t| if_tls_read(t, buf, cap) else recv(dc.fd, buf, cap, 0);
    if (n > 0) {
        dc.moved_bytes += n;
        dc.last_progress_ms = nowMs();
    }
    return n;
}
fn dataWrite(dc: *DataConn, buf: [*]const u8, len: usize) bool {
    if (!ensureDataAccepted(dc)) return false;
    if (dc.start_ms == 0) dc.start_ms = nowMs();
    var done: usize = 0;
    while (done < len) {
        if (transferExpired(dc, dc.moved_bytes + @as(i64, @intCast(len)))) return false;
        var n: isize = 0;
        if (dc.tls) |t| {
            n = if_tls_write(t, buf + done, len - done);
        } else {
            const flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0;
            n = send(dc.fd, buf + done, @min(len - done, 1 << 30), flags);
        }
        if (n <= 0) return false;
        done += @intCast(n);
        dc.moved_bytes += n;
        dc.last_progress_ms = nowMs();
    }
    return true;
}
fn closeData(dc: *DataConn) void {
    if (dc.listen_fd != invalid_sock) {
        closeSock(dc.listen_fd);
        dc.listen_fd = invalid_sock;
    }
    if (dc.tls) |t| {
        if_tls_close(t);
        dc.tls = null;
        dc.fd = invalid_sock;
    } else if (dc.fd != invalid_sock) {
        closeSock(dc.fd);
        dc.fd = invalid_sock;
    }
}

fn parseMlsdLine(line: []const u8, out: *abi.Buf, first: *bool) c_int {
    const semi_space = indexOf(line, "; ") orelse return abi.OK;
    const facts = line[0..semi_space];
    const name = line[semi_space + 2 ..];
    if (name.len == 0 or ciEq(name, ".") or ciEq(name, "..")) return abi.OK;
    var typ: []const u8 = "file";
    var size: i64 = -1;
    var modify: []const u8 = "";
    var perm: []const u8 = "";
    var unique: []const u8 = "";
    var mode: []const u8 = "";
    var owner: []const u8 = "";
    var group: []const u8 = "";
    var target: []const u8 = "";
    var skip = false;
    var seen_type = false;
    var seen_size = false;
    var seen_modify = false;
    var seen_create = false;
    var seen_perm = false;
    var seen_unique = false;
    var seen_mode = false;
    var seen_owner = false;
    var seen_group = false;
    var seen_target = false;
    var rest = facts;
    while (rest.len > 0) {
        var fact = rest;
        if (indexOf(rest, ";")) |semi| {
            fact = rest[0..semi];
            rest = rest[semi + 1 ..];
        } else rest = "";
        if (fact.len == 0) continue;
        if (indexOf(fact, "=")) |eq| {
            const k = fact[0..eq];
            const v = fact[eq + 1 ..];
            if (k.len == 0) return abi.ERR_PARSE;
            for (k) |kc| {
                const kok = (kc >= 'a' and kc <= 'z') or (kc >= 'A' and kc <= 'Z') or (kc >= '0' and kc <= '9') or kc == '.' or kc == '-' or kc == '_';
                if (!kok) return abi.ERR_PARSE;
            }
            for (v) |vc| {
                if (vc < 0x20 or vc == 0x7F) return abi.ERR_PARSE;
            }
            if (ciEq(k, "type")) {
                if (seen_type) return abi.ERR_PARSE;
                seen_type = true;
                if (ciEq(v, "cdir") or ciEq(v, "pdir")) skip = true;
                typ = if (ciEq(v, "dir") or ciEq(v, "cdir") or ciEq(v, "pdir")) "dir" else if (indexOfCi(v, "symlink") != null or indexOfCi(v, "slink") != null or ciEq(v, "link")) "link" else "file";
                if (indexOfCi(v, "symlink:")) |sp| {
                    if (target.len == 0) target = v[sp + 8 ..];
                } else if (indexOfCi(v, "slink:")) |sp| {
                    if (target.len == 0) target = v[sp + 6 ..];
                }
            } else if (ciEq(k, "size")) {
                if (seen_size) return abi.ERR_PARSE;
                seen_size = true;
                size = parseI64(v);
                if (size < 0) return abi.ERR_PARSE;
            } else if (ciEq(k, "modify")) {
                if (seen_modify) return abi.ERR_PARSE;
                seen_modify = true;
                modify = v;
            } else if (ciEq(k, "create")) {
                if (seen_create) return abi.ERR_PARSE;
                seen_create = true;
                if (modify.len == 0) modify = v;
            } else if (ciEq(k, "perm")) {
                if (seen_perm) return abi.ERR_PARSE;
                seen_perm = true;
                perm = v;
            } else if (ciEq(k, "unique")) {
                if (seen_unique) return abi.ERR_PARSE;
                seen_unique = true;
                unique = v;
            } else if (ciEq(k, "unix.mode")) {
                if (seen_mode) return abi.ERR_PARSE;
                seen_mode = true;
                mode = v;
            } else if (ciEq(k, "unix.owner") or ciEq(k, "owner") or ciEq(k, "unix.uid")) {
                if (seen_owner) return abi.ERR_PARSE;
                seen_owner = true;
                owner = v;
            } else if (ciEq(k, "unix.group") or ciEq(k, "group") or ciEq(k, "unix.gid")) {
                if (seen_group) return abi.ERR_PARSE;
                seen_group = true;
                group = v;
            } else if (ciEq(k, "target")) {
                if (seen_target) return abi.ERR_PARSE;
                seen_target = true;
                target = v;
            }
        } else return abi.ERR_PARSE;
    }
    if (skip) return abi.OK;
    return emitEntryEx2(out, first, name, typ, size, modify, perm, unique, mode, owner, group, target);
}
fn parseI64(s: []const u8) i64 {
    var v: i64 = 0;
    var any = false;
    for (trim(s)) |ch| {
        if (ch < '0' or ch > '9') return -1;
        const digit: i64 = ch - '0';
        if (v > @divTrunc(9223372036854775807 - digit, 10)) return -1;
        v = v * 10 + digit;
        any = true;
    }
    return if (any) v else -1;
}
fn emitEntry(out: *abi.Buf, first: *bool, name: []const u8, typ: []const u8, size: i64, modified: []const u8) c_int {
    return emitEntryEx(out, first, name, typ, size, modified, "", "", "");
}
fn emitEntryOwner(out: *abi.Buf, first: *bool, name: []const u8, typ: []const u8, size: i64, modified: []const u8, owner: []const u8, group: []const u8, target: []const u8) c_int {
    return emitEntryEx2(out, first, name, typ, size, modified, "", "", "", owner, group, target);
}
fn emitEntryEx(out: *abi.Buf, first: *bool, name: []const u8, typ: []const u8, size: i64, modified: []const u8, perm: []const u8, unique: []const u8, mode: []const u8) c_int {
    return emitEntryEx2(out, first, name, typ, size, modified, perm, unique, mode, "", "", "");
}
fn emitEntryEx2(out: *abi.Buf, first: *bool, name: []const u8, typ: []const u8, size: i64, modified: []const u8, perm: []const u8, unique: []const u8, mode: []const u8, owner: []const u8, group: []const u8, target: []const u8) c_int {
    if (name.len == 0) return abi.ERR_PARSE;
    for (name) |ch| {
        if (ch < 0x20 or ch == 0x7F) return abi.ERR_PARSE;
    }
    if (startsCi(name, "../") or startsCi(name, "..\\") or indexOf(name, "/../") != null or indexOf(name, "\\..\\") != null or (name.len >= 3 and ciEq(name[name.len - 3 ..], "/..")) or (name.len >= 3 and ciEq(name[name.len - 3 ..], "\\.."))) return abi.ERR_PARSE;
    var rc: c_int = abi.OK;
    if (!first.*) rc = if_buf_append_char(out, ',');
    first.* = false;
    if (rc == abi.OK) rc = if_buf_append_str(out, "{\"name\":");
    if (rc == abi.OK) rc = escJson(out, name);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"type\":");
    if (rc == abi.OK) rc = escJson(out, typ);
    if (rc == abi.OK) rc = if_buf_appendf(out, ",\"size\":%lld,\"modified\":", @as(c_longlong, size));
    if (rc == abi.OK) rc = escJson(out, modified);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"perm\":");
    if (rc == abi.OK) rc = escJson(out, perm);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"unique\":");
    if (rc == abi.OK) rc = escJson(out, unique);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"mode\":");
    if (rc == abi.OK) rc = escJson(out, mode);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"owner\":");
    if (rc == abi.OK) rc = escJson(out, owner);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"group\":");
    if (rc == abi.OK) rc = escJson(out, group);
    if (rc == abi.OK) rc = if_buf_append_str(out, ",\"target\":");
    if (rc == abi.OK) rc = escJson(out, target);
    if (rc == abi.OK) rc = if_buf_append_char(out, '}');
    return rc;
}
fn splitFields(line: []const u8, fields: *[16][]const u8) usize {
    var count: usize = 0;
    var i: usize = 0;
    while (i < line.len and count < 16) {
        while (i < line.len and (line[i] == ' ' or line[i] == '\t')) i += 1;
        if (i >= line.len) break;
        const start = i;
        while (i < line.len and line[i] != ' ' and line[i] != '\t') i += 1;
        fields[count] = line[start..i];
        count += 1;
    }
    return count;
}
fn fieldStart(line: []const u8, want: usize) ?usize {
    var count: usize = 0;
    var i: usize = 0;
    while (i < line.len) {
        while (i < line.len and (line[i] == ' ' or line[i] == '\t')) i += 1;
        if (i >= line.len) break;
        if (count == want) return i;
        while (i < line.len and line[i] != ' ' and line[i] != '\t') i += 1;
        count += 1;
    }
    return null;
}
fn parseUnixLine(line: []const u8, out: *abi.Buf, first: *bool) c_int {
    if (line.len < 10) return abi.OK;
    const kind_ch = line[0];
    if (kind_ch != '-' and kind_ch != 'd' and kind_ch != 'l' and kind_ch != 'b' and kind_ch != 'c' and kind_ch != 'p' and kind_ch != 's') return abi.OK;
    var fields: [16][]const u8 = undefined;
    const n = splitFields(line, &fields);
    if (n < 8) return abi.OK;
    const dev_shift: usize = if ((kind_ch == 'b' or kind_ch == 'c') and n >= 10) 1 else 0;
    const name_field: usize = if (n >= 9 + dev_shift) 8 + dev_shift else 7;
    const pos = fieldStart(line, name_field) orelse return abi.OK;
    var name = line[pos..];
    var target: []const u8 = "";
    if (kind_ch == 'l') {
        if (indexOf(name, " -> ")) |arrow| {
            target = name[arrow + 4 ..];
            name = name[0..arrow];
        }
    }
    if (ciEq(name, ".") or ciEq(name, "..")) return abi.OK;
    const typ: []const u8 = if (kind_ch == 'd') "dir" else if (kind_ch == 'l') "link" else "file";
    var mod_buf: [64]u8 = undefined;
    const date_base: usize = if (n >= 9 + dev_shift) 5 + dev_shift else 4;
    _ = c.snprintf(&mod_buf, mod_buf.len, "%.*s %.*s %.*s", @as(c_int, @intCast(fields[date_base].len)), fields[date_base].ptr, @as(c_int, @intCast(fields[date_base + 1].len)), fields[date_base + 1].ptr, @as(c_int, @intCast(fields[date_base + 2].len)), fields[date_base + 2].ptr);
    var mode_val: u32 = 0;
    if (fields[0].len >= 10) {
        var bi: usize = 0;
        while (bi < 9) : (bi += 1) {
            const ch = fields[0][1 + bi];
            const bit: u32 = if (bi % 3 == 2) 1 else if (bi % 3 == 1) 2 else 4;
            if (ch == 'r' or ch == 'w' or ch == 'x' or ch == 's' or ch == 't') mode_val |= bit << @intCast(6 - (bi / 3) * 3);
            if (ch == 's' or ch == 'S') mode_val |= if (bi < 3) @as(u32, 0o4000) else @as(u32, 0o2000);
            if (ch == 't' or ch == 'T') mode_val |= 0o1000;
        }
    }
    var mode_buf: [16]u8 = undefined;
    _ = c.snprintf(&mode_buf, mode_buf.len, "%04o", mode_val);
    const perm_str: []const u8 = if (fields[0].len >= 10) fields[0][1..10] else "";
    const size_val: i64 = if (dev_shift != 0) -1 else if (n >= 9) parseI64(fields[4]) else parseI64(fields[3]);
    const group_str: []const u8 = if (n >= 9 + dev_shift) fields[3] else "";
    return emitEntryEx2(out, first, name, typ, size_val, abi.sliceZ(@ptrCast(&mod_buf)), perm_str, "", abi.sliceZ(@ptrCast(&mode_buf)), fields[2], group_str, target);
}
fn parseDosLine(line: []const u8, out: *abi.Buf, first: *bool) c_int {
    var fields: [16][]const u8 = undefined;
    const n = splitFields(line, &fields);
    if (n < 4) return abi.OK;
    if (indexOf(fields[0], "-") == null and indexOf(fields[0], "/") == null) return abi.OK;
    const ampm_shift: usize = if ((ciEq(fields[2], "AM") or ciEq(fields[2], "PM")) and n >= 5) 1 else 0;
    const is_dir = ciEq(fields[2 + ampm_shift], "<DIR>") or ciEq(fields[2 + ampm_shift], "<JUNCTION>") or ciEq(fields[2 + ampm_shift], "<SYMLINKD>");
    const is_link = ciEq(fields[2 + ampm_shift], "<SYMLINK>");
    var size_buf: [32]u8 = undefined;
    var size_len: usize = 0;
    if (!is_dir and !is_link) {
        for (fields[2 + ampm_shift]) |ch| {
            if (ch == ',') continue;
            if (ch < '0' or ch > '9' or size_len >= size_buf.len) return abi.OK;
            size_buf[size_len] = ch;
            size_len += 1;
        }
        if (size_len == 0) return abi.OK;
    }
    const size: i64 = if (is_dir or is_link) -1 else parseI64(size_buf[0..size_len]);
    const name_pos = fieldStart(line, 3 + ampm_shift) orelse return abi.OK;
    const name = line[name_pos..];
    if (ciEq(name, ".") or ciEq(name, "..")) return abi.OK;
    var mod_buf: [64]u8 = undefined;
    if (ampm_shift != 0) {
        _ = c.snprintf(&mod_buf, mod_buf.len, "%.*s %.*s %.*s", @as(c_int, @intCast(fields[0].len)), fields[0].ptr, @as(c_int, @intCast(fields[1].len)), fields[1].ptr, @as(c_int, @intCast(fields[2].len)), fields[2].ptr);
    } else {
        _ = c.snprintf(&mod_buf, mod_buf.len, "%.*s %.*s", @as(c_int, @intCast(fields[0].len)), fields[0].ptr, @as(c_int, @intCast(fields[1].len)), fields[1].ptr);
    }
    return emitEntry(out, first, name, if (is_dir) "dir" else if (is_link) "link" else "file", size, abi.sliceZ(@ptrCast(&mod_buf)));
}
fn parseEplfLine(line: []const u8, out: *abi.Buf, first: *bool) c_int {
    if (line.len < 2 or line[0] != '+') return abi.OK;
    const tab = indexOf(line, "\t") orelse return abi.OK;
    const facts = line[1..tab];
    const name = line[tab + 1 ..];
    if (name.len == 0 or ciEq(name, ".") or ciEq(name, "..")) return abi.OK;
    var typ: []const u8 = "file";
    var size: i64 = -1;
    var modify: []const u8 = "";
    var unique: []const u8 = "";
    var owner: []const u8 = "";
    var group: []const u8 = "";
    var mode: []const u8 = "";
    var seen_eplf: u32 = 0;
    var rest = facts;
    while (rest.len > 0) {
        var fact = rest;
        if (indexOf(rest, ",")) |comma| {
            fact = rest[0..comma];
            rest = rest[comma + 1 ..];
        } else rest = "";
        if (fact.len == 0) continue;
        const fact_bit: u32 = switch (fact[0]) {
            '/' => 1,
            's' => 2,
            'm' => 4,
            'r' => 8,
            'i' => 16,
            'u' => 32,
            'g' => 64,
            'p' => 128,
            else => 0,
        };
        if (fact_bit != 0) {
            if (seen_eplf & fact_bit != 0) return abi.ERR_PARSE;
            seen_eplf |= fact_bit;
        }
        if (ciEq(fact, "/")) {
            typ = "dir";
        } else if (fact[0] == 's') {
            size = parseI64(fact[1..]);
            if (size < 0) return abi.ERR_PARSE;
        } else if (fact[0] == 'm') {
            if (parseI64(fact[1..]) < 0) return abi.ERR_PARSE;
            modify = fact[1..];
        } else if (fact[0] == 'r') {
            typ = "file";
        } else if (fact[0] == 'i') {
            unique = fact[1..];
        } else if (fact[0] == 'u') {
            owner = fact[1..];
        } else if (fact[0] == 'g') {
            group = fact[1..];
        } else if (fact[0] == 'p') {
            mode = fact[1..];
        }
    }
    return emitEntryEx2(out, first, name, typ, size, modify, "", unique, mode, owner, group, "");
}
fn parseVmsLine(line: []const u8, out: *abi.Buf, first: *bool) c_int {
    var fields: [16][]const u8 = undefined;
    const n = splitFields(line, &fields);
    if (n < 4) return abi.OK;
    const semi = indexOf(fields[0], ";") orelse return abi.OK;
    if (semi == 0 or semi + 1 >= fields[0].len) return abi.OK;
    for (fields[0][semi + 1 ..]) |ch| {
        if (ch < '0' or ch > '9') return abi.OK;
    }
    if (indexOf(fields[2], "-") == null) return abi.OK;
    const name = fields[0][0..semi];
    const is_dir = name.len > 4 and ciEq(name[name.len - 4 ..], ".DIR");
    const disp_name: []const u8 = if (is_dir) name[0 .. name.len - 4] else name;
    if (disp_name.len == 0 or ciEq(disp_name, ".") or ciEq(disp_name, "..")) return abi.OK;
    const blocks = parseI64(fields[1]);
    const size: i64 = if (is_dir or blocks < 0 or blocks > 18014398509481983) -1 else blocks * 512;
    var mod_buf: [64]u8 = undefined;
    _ = c.snprintf(&mod_buf, mod_buf.len, "%.*s %.*s", @as(c_int, @intCast(fields[2].len)), fields[2].ptr, @as(c_int, @intCast(fields[3].len)), fields[3].ptr);
    var owner: []const u8 = "";
    if (n >= 5 and fields[4].len >= 2 and fields[4][0] == '[' and fields[4][fields[4].len - 1] == ']') owner = fields[4][1 .. fields[4].len - 1];
    return emitEntryEx2(out, first, disp_name, if (is_dir) "dir" else "file", size, abi.sliceZ(@ptrCast(&mod_buf)), "", "", "", owner, "", "");
}
export fn if_ftp_parse_listing(text: ?[*]const u8, len: usize, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const start_len = out.len;
    const rc = parseListingInner(text, len, out);
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
fn parseListingInner(text: ?[*]const u8, len: usize, out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    if (len > 64 * 1024 * 1024) return abi.ERR_INVALID;
    if (len == 0) return if_buf_append_str(out, "[]");
    const src = (text orelse return abi.ERR_INVALID)[0..len];
    const out_start_len = out.len;
    var rc = if_buf_append_char(out, '[');
    if (rc != abi.OK) return rc;
    var first = true;
    var pos: usize = 0;
    var entry_lines: usize = 0;
    var parsed_lines: usize = 0;
    var unparsed_lines: usize = 0;
    while (pos < src.len) {
        entry_lines += 1;
        if (entry_lines > 1000000) return abi.ERR_INVALID;
        var end = pos;
        while (end < src.len and src[end] != '\n') end += 1;
        const line = trim(src[pos..end]);
        pos = end + 1;
        if (line.len == 0) continue;
        if (startsCi(line, "total ")) continue;
        const out_len_before = out.len;
        if (line[0] == '+') {
            rc = parseEplfLine(line, out, &first);
        } else if (indexOf(line, "; ") != null and indexOf(line, "=") != null and line[0] != '-' and line[0] != 'd' and line[0] != 'l') {
            rc = parseMlsdLine(line, out, &first);
        } else if (line.len >= 10 and (line[0] == '-' or line[0] == 'd' or line[0] == 'l' or line[0] == 'b' or line[0] == 'c' or line[0] == 'p' or line[0] == 's') and (line[1] == 'r' or line[1] == '-' or line[1] == 'w' or line[1] == 'x')) {
            rc = parseUnixLine(line, out, &first);
        } else {
            const first_before = first;
            rc = parseDosLine(line, out, &first);
            if (rc == abi.OK and first == first_before) rc = parseVmsLine(line, out, &first);
        }
        if (rc != abi.OK) return rc;
        if (out.len - out_start_len > 64 * 1024 * 1024) return abi.ERR_INVALID;
        if (out.len == out_len_before) {
            const dot_entry = ciEq(line, ".") or ciEq(line, "..") or
                (line.len >= 2 and ciEq(line[line.len - 2 ..], " .")) or
                (line.len >= 3 and ciEq(line[line.len - 3 ..], " ..")) or
                (line.len >= 2 and ciEq(line[line.len - 2 ..], "\t.")) or
                (line.len >= 3 and ciEq(line[line.len - 3 ..], "\t..")) or
                indexOfCi(line, "type=cdir") != null or indexOfCi(line, "type=pdir") != null;
            if (!dot_entry) unparsed_lines += 1;
        } else {
            parsed_lines += 1;
        }
    }
    if (first and unparsed_lines > 0) return abi.ERR_PARSE;
    if (unparsed_lines > 4) return abi.ERR_PARSE;
    return if_buf_append_char(out, ']');
}

fn parseSizeToken(s: []const u8) i64 {
    const t = trim(s);
    if (t.len == 0 or t.len > 19) return -1;
    var v: i64 = 0;
    for (t) |ch| {
        if (ch < '0' or ch > '9') return -1;
        if (v > 900000000000000000) return -1;
        v = v * 10 + (ch - '0');
    }
    return v;
}
fn sizeOnConn(conn: *Conn, path: []const u8) i64 {
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    var size_value: i64 = -1;
    const code = sendCmdAcct(conn, "SIZE", path, &text);
    if (code == 213) {
        const t: []const u8 = if (text.data) |d| d[0..text.len] else "";
        var found: i64 = -1;
        var conflict = false;
        var pos: usize = 0;
        while (pos < t.len) {
            var end = pos;
            while (end < t.len and t[end] != '\n') end += 1;
            var line = t[pos..end];
            while (line.len > 0 and (line[line.len - 1] == '\r' or line[line.len - 1] == ' ' or line[line.len - 1] == '\t')) line = line[0 .. line.len - 1];
            pos = end + 1;
            if (line.len >= 5 and line[0] == '2' and line[1] == '1' and line[2] == '3' and line[3] == ' ') {
                var rest = trim(line[4..]);
                if (indexOf(rest, " ")) |sp| rest = rest[0..sp];
                const parsed = parseSizeToken(rest);
                if (parsed >= 0) {
                    if (found >= 0 and found != parsed) conflict = true;
                    found = parsed;
                }
            }
        }
        if (conflict) return -1;
        if (found >= 0) {
            if (conn.features.len > 0 and !hasFeature(conn, "MLST")) return found;
            size_value = found;
        }
    }
    text.len = 0;
    const mlst_code = sendCmdAcct(conn, "MLST", path, &text);
    if (mlst_code != 250 and conn.features.len > 0 and hasFeature(conn, "MLST")) return -1;
    if (mlst_code == 550 and size_value >= 0) return -1;
    if (mlst_code == 250) {
        const ms: []const u8 = if (text.data) |d| d[0..text.len] else "";
        var found: i64 = -1;
        var conflict = false;
        var pos: usize = 0;
        while (pos < ms.len) {
            var end = pos;
            while (end < ms.len and ms[end] != '\n') end += 1;
            const raw_line = ms[pos..end];
            pos = end + 1;
            if (raw_line.len == 0 or (raw_line[0] != ' ' and raw_line[0] != '\t')) continue;
            var facts = trim(raw_line);
            if (indexOf(facts, "; ")) |facts_end| facts = facts[0..facts_end];
            var search: usize = 0;
            while (search < facts.len) {
                const rel = indexOfCi(facts[search..], "size=") orelse break;
                const at = search + rel;
                if (at == 0 or facts[at - 1] == ';' or facts[at - 1] == ' ') {
                    var token = facts[at + 5 ..];
                    var token_end: usize = 0;
                    while (token_end < token.len and token[token_end] != ';' and token[token_end] != ' ' and token[token_end] != '\r' and token[token_end] != '\n') token_end += 1;
                    token = token[0..token_end];
                    const size = parseSizeToken(token);
                    if (size < 0) {
                        if (size_value < 0) return -1;
                        conflict = true;
                        search = at + 5;
                        continue;
                    }
                    if (found >= 0 and found != size) conflict = true;
                    found = size;
                }
                search = at + 5;
            }
        }
        if (found >= 0 and !conflict) {
            if (size_value >= 0 and size_value != found) return -1;
            return found;
        }
        if (conflict and size_value >= 0) return -1;
        if (found < 0) return -1;
    }
    return size_value;
}
fn listingBytesPlausible(raw: []const u8) bool {
    var i: usize = 0;
    while (i < raw.len) {
        const b0 = raw[i];
        if (b0 < 0x80) {
            if ((b0 < 0x20 and b0 != '\t' and b0 != '\r' and b0 != '\n') or b0 == 0x7F) return false;
            i += 1;
            continue;
        }
        var adv: usize = 0;
        var cp: u32 = 0;
        if (b0 >= 0xC2 and b0 <= 0xDF) {
            adv = 2;
            cp = b0 & 0x1F;
        } else if (b0 >= 0xE0 and b0 <= 0xEF) {
            adv = 3;
            cp = b0 & 0x0F;
        } else if (b0 >= 0xF0 and b0 <= 0xF4) {
            adv = 4;
            cp = b0 & 0x07;
        } else return false;
        if (i + adv > raw.len) return false;
        var j: usize = 1;
        while (j < adv) : (j += 1) {
            const cb = raw[i + j];
            if (cb & 0xC0 != 0x80) return false;
            cp = (cp << 6) | (cb & 0x3F);
        }
        if (adv == 3 and cp < 0x800) return false;
        if (adv == 4 and (cp < 0x10000 or cp > 0x10FFFF)) return false;
        if (cp >= 0xD800 and cp <= 0xDFFF) return false;
        if (cp >= 0x80 and cp <= 0x9F) return false;
        if ((cp >= 0x202A and cp <= 0x202E) or (cp >= 0x2066 and cp <= 0x2069) or cp == 0xFEFF) return false;
        if (cp == 0xFFFD or (cp >= 0xFDD0 and cp <= 0xFDEF) or (cp & 0xFFFE) == 0xFFFE) return false;
        if (cp == 0x061C or cp == 0x180E or cp == 0x200B or cp == 0x200E or cp == 0x200F or cp == 0x2028 or cp == 0x2029 or cp == 0x2060 or (cp >= 0x206A and cp <= 0x206F)) return false;
        i += adv;
    }
    return true;
}
fn transferList(conn: *Conn, path: []const u8, out_raw: *abi.Buf, err: ?[*]u8, errcap: usize) c_int {
    const cmds_all = [_][]const u8{ "MLSD", "LIST" };
    const cmds: []const []const u8 = if (conn.features.len == 0 or hasFeature(conn, "MLST")) &cmds_all else cmds_all[1..];
    var attempt: usize = 0;
    var dc: DataConn = undefined;
    var code: c_int = -1;
    while (attempt < cmds.len) : (attempt += 1) {
        dc = openData(conn, err, errcap) orelse return abi.ERR_NETWORK;
        code = beginTransfer(conn, &dc, cmds[attempt], path, err, errcap);
        if (code == 125 or code == 150) break;
        closeData(&dc);
        if (attempt + 1 < cmds.len and (hasFeature(conn, "MLST") or (code != 500 and code != 502 and code != 504))) {
            abi.setErr(err, errcap, "ftp listing rejected");
            return abi.ERR_NETWORK;
        }
        if (attempt + 1 >= cmds.len) {
            abi.setErr(err, errcap, "ftp listing rejected");
            return abi.ERR_NETWORK;
        }
    }
    var rc: c_int = abi.OK;
    while (true) {
        if (transferExpired(&dc, 64 * 1024 * 1024)) {
            abi.setErr(err, errcap, "ftp listing transfer deadline exceeded");
            rc = abi.ERR_NETWORK;
            break;
        }
        var chunk: [16384]u8 = undefined;
        const n = dataRead(&dc, &chunk, chunk.len);
        if (n < 0) {
            rc = abi.ERR_NETWORK;
            break;
        }
        if (n == 0) break;
        if (out_raw.len + @as(usize, @intCast(n)) > 64 * 1024 * 1024) {
            rc = abi.ERR_INVALID;
            break;
        }
        rc = if_buf_append(out_raw, &chunk, @intCast(n));
        if (rc != abi.OK) break;
    }
    closeData(&dc);
    const done = readReply(conn, null);
    if (rc == abi.OK and (done < 200 or done >= 300 or done == 202)) rc = abi.ERR_NETWORK;
    if (rc == abi.OK and (conn.type_unconfirmed or conn.utf8_unconfirmed)) {
        const raw_s: []const u8 = if (out_raw.data) |d| d[0..out_raw.len] else "";
        if (!listingBytesPlausible(raw_s)) {
            abi.setErr(err, errcap, "ftp TYPE I/UTF8 unconfirmed and listing bytes are not valid text");
            rc = abi.ERR_NETWORK;
        }
    }
    return rc;
}
fn transferRetr(conn: *Conn, path: []const u8, rest_offset: i64, sink_file: ?*anyopaque, out_body: ?*abi.Buf, err: ?[*]u8, errcap: usize) c_int {
    return transferRetrEx(conn, path, rest_offset, -1, null, sink_file, out_body, err, errcap);
}
fn transferRetrEx(conn: *Conn, path: []const u8, rest_offset: i64, expected_bytes: i64, received_out: ?*i64, sink_file: ?*anyopaque, out_body: ?*abi.Buf, err: ?[*]u8, errcap: usize) c_int {
    if (received_out) |p| p.* = 0;
    var dc = openData(conn, err, errcap) orelse return abi.ERR_NETWORK;
    if (rest_offset > 0) {
        var arg: [32]u8 = undefined;
        _ = c.snprintf(&arg, arg.len, "%lld", @as(c_longlong, rest_offset));
        const rest_code = sendCmdAcct(conn, "REST", abi.sliceZ(@ptrCast(&arg)), null);
        if (rest_code != 350) {
            closeData(&dc);
            abi.setErr(err, errcap, "ftp REST rejected");
            return abi.ERR_NETWORK;
        }
    }
    const code = beginTransferEx(conn, &dc, "RETR", path, rest_offset, err, errcap);
    if (code != 125 and code != 150) {
        closeData(&dc);
        abi.setErr(err, errcap, "ftp RETR rejected");
        return if (code == 550) abi.ERR_NOT_FOUND else abi.ERR_NETWORK;
    }
    var rc: c_int = abi.OK;
    var received: i64 = 0;
    while (true) {
        if (transferExpired(&dc, expected_bytes)) {
            abi.setErr(err, errcap, "ftp transfer deadline exceeded");
            rc = abi.ERR_NETWORK;
            break;
        }
        var chunk: [32768]u8 = undefined;
        const n = dataRead(&dc, &chunk, chunk.len);
        if (n < 0) {
            rc = abi.ERR_NETWORK;
            break;
        }
        if (n == 0) break;
        received += n;
        if (expected_bytes >= 0 and received > expected_bytes) {
            rc = abi.ERR_NETWORK;
            abi.setErr(err, errcap, "ftp transfer sent more bytes than expected (REST ignored?)");
            break;
        }
        if (sink_file) |fp| {
            if (c.fwrite(&chunk, 1, @intCast(n), fp) != @as(usize, @intCast(n))) {
                rc = abi.ERR_IO;
                break;
            }
        } else if (out_body) |body| {
            if (body.len + @as(usize, @intCast(n)) > 512 * 1024 * 1024) {
                rc = abi.ERR_INVALID;
                break;
            }
            rc = if_buf_append(body, &chunk, @intCast(n));
            if (rc != abi.OK) break;
        }
    }
    closeData(&dc);
    const done = readReply(conn, null);
    if (received_out) |p| p.* = received;
    if (rc == abi.OK and (done < 200 or done >= 300 or done == 202)) rc = abi.ERR_NETWORK;
    if (rc == abi.OK and expected_bytes >= 0 and received != expected_bytes) {
        abi.setErr(err, errcap, "ftp transfer byte count mismatch");
        rc = abi.ERR_NETWORK;
    }
    return rc;
}
fn escHtml(out: *abi.Buf, s: []const u8) c_int {
    for (s) |ch| {
        const rc = switch (ch) {
            '&' => if_buf_append_str(out, "&amp;"),
            '<' => if_buf_append_str(out, "&lt;"),
            '>' => if_buf_append_str(out, "&gt;"),
            '"' => if_buf_append_str(out, "&quot;"),
            '\'' => if_buf_append_str(out, "&#39;"),
            else => if_buf_append_char(out, ch),
        };
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}
fn listingHtml(u: *const FtpUrl, raw: []const u8, out: *abi.Buf) c_int {
    const start_len = out.len;
    var json: abi.Buf = undefined;
    if_buf_init(&json);
    defer if_buf_free(&json);
    var rc = if_ftp_parse_listing(raw.ptr, raw.len, &json);
    if (rc != abi.OK) {
        out.len = start_len;
        return rc;
    }
    rc = if_buf_append_str(out, "<!doctype html><html><head><meta charset=\"utf-8\"><title>Index of ");
    if (rc == abi.OK) rc = if_buf_appendf(out, "%s://", @as([*:0]const u8, if (u.secure) "ftps" else "ftp"));
    if (rc == abi.OK) rc = escHtml(out, abi.sliceZ(u.host));
    if (rc == abi.OK) rc = if_buf_appendf(out, ":%d", u.port);
    if (rc == abi.OK) rc = escHtml(out, abi.sliceZ(u.path));
    if (rc == abi.OK) rc = if_buf_append_str(out, "</title></head><body><h1>Index of ");
    if (rc == abi.OK) rc = escHtml(out, abi.sliceZ(u.path));
    if (rc == abi.OK) rc = if_buf_append_str(out, "</h1><ul id=\"listing\"></ul><script>var entries=");
    if (rc == abi.OK and json.len > 0) rc = if_buf_append(out, json.data, json.len);
    if (rc == abi.OK) rc = if_buf_append_str(out, ";var base=location.href;if(!base.endsWith('/'))base+='/';var ul=document.getElementById('listing');entries.forEach(function(e){var li=document.createElement('li');var a=document.createElement('a');a.href=base+encodeURIComponent(e.name)+(e.type==='dir'?'/':'');a.textContent=e.name+(e.type==='dir'?'/':'');li.appendChild(a);if(e.size>=0)li.appendChild(document.createTextNode(' '+e.size));ul.appendChild(li);});</script></body></html>");
    if (rc != abi.OK) out.len = start_len;
    return rc;
}
export fn if_ftp_fetch(url: ?[*:0]const u8, mime_out: ?*abi.Buf, body_out: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    if (ftpTorBlocked(err, errcap)) return abi.ERR_UNSUPPORTED;
    const body = body_out orelse return abi.ERR_INVALID;
    var u: FtpUrl = undefined;
    var rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    const conn = openControl(&u, 20000, err, errcap) orelse return abi.ERR_NETWORK;
    defer closeControl(conn);
    const path = abi.sliceZ(u.path);
    const want_dir = path.len == 0 or path[path.len - 1] == '/' or u.type_param == 'd';
    if (!want_dir) {
        rc = transferRetr(conn, path, 0, null, body, err, errcap);
        if (rc == abi.OK and conn.type_unconfirmed and u.type_param != 'a') {
            const final_size = sizeOnConn(conn, path);
            if (final_size < 0 or final_size != @as(i64, @intCast(body.len))) {
                body.len = 0;
                abi.setErr(err, errcap, "ftp TYPE I unconfirmed and final size unknown or mismatched");
                return abi.ERR_NETWORK;
            }
        }
        if (rc == abi.OK) {
            if (mime_out) |m| _ = if_buf_append_str(m, if_mime_for_path(u.path));
            return abi.OK;
        }
        if (rc != abi.ERR_NOT_FOUND) return rc;
        body.len = 0;
    }
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    rc = transferList(conn, path, &raw, err, errcap);
    if (rc != abi.OK) return rc;
    if (mime_out) |m| _ = if_buf_append_str(m, "text/html;charset=utf-8");
    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
    return listingHtml(&u, raw_s, body);
}
export fn if_ftp_list(url: ?[*:0]const u8, out_json: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    if (ftpTorBlocked(err, errcap)) return abi.ERR_UNSUPPORTED;
    const out = out_json orelse return abi.ERR_INVALID;
    var u: FtpUrl = undefined;
    var rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    const conn = openControl(&u, 20000, err, errcap) orelse return abi.ERR_NETWORK;
    defer closeControl(conn);
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    rc = transferList(conn, abi.sliceZ(u.path), &raw, err, errcap);
    if (rc != abi.OK) return rc;
    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
    return if_ftp_parse_listing(raw_s.ptr, raw_s.len, out);
}
fn truncateFileTo(path: [*:0]const u8, size: i64) void {
    if (comptime builtin.os.tag == .windows) {
        const fp = c.fopen(path, "r+b") orelse return;
        _ = _chsize_s(_fileno(fp), size);
        _ = c.fclose(fp);
        return;
    }
    _ = truncate(path, size);
}
extern "c" fn truncate(path: [*:0]const u8, length: i64) c_int;
export fn if_ftp_download(url: ?[*:0]const u8, dest_path: ?[*:0]const u8, resume_flag: bool, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    if (ftpTorBlocked(err, errcap)) return abi.ERR_UNSUPPORTED;
    const dest = dest_path orelse return abi.ERR_INVALID;
    var u: FtpUrl = undefined;
    var rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    var offset: i64 = 0;
    if (resume_flag) {
        const existing = c.fopen(dest, "rb");
        if (existing) |fp| {
            _ = c.fseek(fp, 0, 2);
            offset = c.ftell(fp);
            _ = c.fclose(fp);
            if (offset < 0) offset = 0;
        }
    }
    const conn = openControl(&u, 20000, err, errcap) orelse return abi.ERR_NETWORK;
    defer closeControl(conn);
    var remote_size: i64 = -1;
    if (u.type_param == 'a') offset = 0;
    if (offset > 0) {
        remote_size = sizeOnConn(conn, abi.sliceZ(u.path));
        if (remote_size >= 0 and offset == remote_size and !conn.type_unconfirmed) return abi.OK;
        if (conn.type_unconfirmed) offset = 0;
        if (remote_size >= 0 and offset > remote_size) offset = 0;
        if (remote_size < 0) offset = 0;
    }
    if (offset > 0) {
        const fp = c.fopen(dest, "ab") orelse {
            abi.setErr(err, errcap, "cannot open download destination");
            return abi.ERR_IO;
        };
        const expected: i64 = if (remote_size >= 0 and u.type_param != 'a') remote_size - offset else -1;
        var received: i64 = 0;
        rc = transferRetrEx(conn, abi.sliceZ(u.path), offset, expected, &received, fp, null, err, errcap);
        if (c.fclose(fp) != 0 and rc == abi.OK) {
            abi.setErr(err, errcap, "cannot flush download destination");
            rc = abi.ERR_IO;
        }
        if (rc != abi.OK and expected >= 0 and received > expected) {
            truncateFileTo(dest, offset);
        }
        if (rc == abi.OK and u.type_param != 'a') {
            const final_size = sizeOnConn(conn, abi.sliceZ(u.path));
            if (final_size >= 0 and final_size != offset + received) {
                truncateFileTo(dest, offset);
                abi.setErr(err, errcap, "ftp download resume final size mismatch");
                return abi.ERR_NETWORK;
            }
            if (final_size < 0 and conn.type_unconfirmed) {
                truncateFileTo(dest, offset);
                abi.setErr(err, errcap, "ftp TYPE I unconfirmed and final size unknown");
                return abi.ERR_NETWORK;
            }
        }
        return rc;
    }
    var part: abi.Buf = undefined;
    if_buf_init(&part);
    defer if_buf_free(&part);
    var rand_bytes: [8]u8 = @splat(0);
    if (if_random_bytes(&rand_bytes, rand_bytes.len) != abi.OK) {
        abi.setErr(err, errcap, "cannot create download temporary name");
        return abi.ERR_IO;
    }
    var rand_hex: [17]u8 = @splat(0);
    const hexd = "0123456789abcdef";
    for (rand_bytes, 0..) |rb, ri| {
        rand_hex[ri * 2] = hexd[rb >> 4];
        rand_hex[ri * 2 + 1] = hexd[rb & 15];
    }
    rc = bufStr(&part, abi.sliceZ(dest));
    if (rc == abi.OK) rc = if_buf_appendf(&part, ".part-%s", @as([*:0]const u8, @ptrCast(&rand_hex)));
    if (rc == abi.OK) rc = if_buf_append_char(&part, 0);
    if (rc != abi.OK) return rc;
    const part_z: [*:0]const u8 = @ptrCast(part.data.?);
    const fp = c.fopen(part_z, "wbx") orelse {
        abi.setErr(err, errcap, "cannot open download destination");
        return abi.ERR_IO;
    };
    const fresh_size = sizeOnConn(conn, abi.sliceZ(u.path));
    var fresh_received: i64 = 0;
    rc = transferRetrEx(conn, abi.sliceZ(u.path), 0, if (u.type_param == 'a') -1 else fresh_size, &fresh_received, fp, null, err, errcap);
    if (c.fclose(fp) != 0 and rc == abi.OK) {
        abi.setErr(err, errcap, "cannot flush download destination");
        rc = abi.ERR_IO;
    }
    if (rc == abi.OK and fresh_size < 0 and u.type_param != 'a') {
        const final_size = sizeOnConn(conn, abi.sliceZ(u.path));
        if (final_size < 0 and conn.type_unconfirmed) {
            abi.setErr(err, errcap, "ftp TYPE I unconfirmed and final size unknown");
            rc = abi.ERR_NETWORK;
        }
        if (final_size >= 0 and final_size != fresh_received) {
            abi.setErr(err, errcap, "ftp download final size mismatch");
            rc = abi.ERR_NETWORK;
        }
    }
    if (rc != abi.OK) {
        _ = c.remove(part_z);
        return rc;
    }
    const moved = if (comptime builtin.os.tag == .windows) MoveFileExA(part_z, dest, 0x1 | 0x8) != 0 else c.rename(part_z, dest) == 0;
    if (!moved) {
        _ = c.remove(part_z);
        abi.setErr(err, errcap, "cannot move download into place");
        return abi.ERR_IO;
    }
    return abi.OK;
}
fn uploadImpl(url: ?[*:0]const u8, data: ?[*]const u8, len: usize, append_flag: bool, resume_flag: bool, err: ?[*]u8, errcap: usize) c_int {
    if (ftpTorBlocked(err, errcap)) return abi.ERR_UNSUPPORTED;
    if (len > 0 and data == null) return abi.ERR_INVALID;
    var u: FtpUrl = undefined;
    const rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    const conn = openControl(&u, 20000, err, errcap) orelse return abi.ERR_NETWORK;
    defer closeControl(conn);
    const resume_effective = resume_flag and u.type_param != 'a' and !conn.type_unconfirmed;
    var start: usize = 0;
    if (resume_effective) {
        const remote_size = sizeOnConn(conn, abi.sliceZ(u.path));
        if (remote_size < 0) {
            abi.setErr(err, errcap, "ftp upload resume size unknown");
            return abi.ERR_NETWORK;
        }
        if (remote_size > @as(i64, @intCast(len))) {
            abi.setErr(err, errcap, "ftp upload resume remote larger than local");
            return abi.ERR_INVALID;
        }
        start = @intCast(remote_size);
        if (start == len) return abi.OK;
    }
    var before_size: i64 = -1;
    if (append_flag and !resume_effective) before_size = sizeOnConn(conn, abi.sliceZ(u.path));
    var dc = openData(conn, err, errcap) orelse return abi.ERR_NETWORK;
    if (resume_effective and start > 0) {
        var arg: [32]u8 = undefined;
        _ = c.snprintf(&arg, arg.len, "%zu", start);
        const rest_code = sendCmdAcct(conn, "REST", abi.sliceZ(@ptrCast(&arg)), null);
        if (rest_code != 350) {
            closeData(&dc);
            abi.setErr(err, errcap, "ftp upload REST rejected");
            return abi.ERR_NETWORK;
        }
    }
    const code = beginTransferEx(conn, &dc, if (append_flag) "APPE" else "STOR", abi.sliceZ(u.path), if (resume_effective) @as(i64, @intCast(start)) else 0, err, errcap);
    if (code != 125 and code != 150) {
        closeData(&dc);
        abi.setErr(err, errcap, if (append_flag) "ftp APPE rejected" else "ftp STOR rejected");
        return abi.ERR_NETWORK;
    }
    var ok = true;
    if (len > start) ok = dataWrite(&dc, data.? + start, len - start);
    closeData(&dc);
    const done = readReply(conn, null);
    if (!ok or done < 200 or done >= 300 or done == 202) {
        abi.setErr(err, errcap, "ftp upload failed");
        return abi.ERR_NETWORK;
    }
    if (resume_effective) {
        const final_size = sizeOnConn(conn, abi.sliceZ(u.path));
        if (final_size >= 0 and final_size != @as(i64, @intCast(len))) {
            abi.setErr(err, errcap, "ftp upload resume final size mismatch");
            return abi.ERR_NETWORK;
        }
        if (final_size < 0) {
            abi.setErr(err, errcap, "ftp upload resume final size unknown");
            return abi.ERR_NETWORK;
        }
    } else if (u.type_param != 'a') {
        const final_size = sizeOnConn(conn, abi.sliceZ(u.path));
        const expected_final: i64 = if (append_flag) (if (before_size >= 0) before_size + @as(i64, @intCast(len)) else -1) else @as(i64, @intCast(len));
        if (final_size >= 0 and expected_final >= 0 and final_size != expected_final) {
            abi.setErr(err, errcap, "ftp upload final size mismatch");
            return abi.ERR_NETWORK;
        }
        if (conn.type_unconfirmed and (final_size < 0 or expected_final < 0)) {
            abi.setErr(err, errcap, "ftp TYPE I unconfirmed and final size unknown");
            return abi.ERR_NETWORK;
        }
    }
    return abi.OK;
}
export fn if_ftp_size(url: ?[*:0]const u8, out_size: ?*i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    if (ftpTorBlocked(err, errcap)) return abi.ERR_UNSUPPORTED;
    var u: FtpUrl = undefined;
    const rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    const conn = openControl(&u, 20000, err, errcap) orelse return abi.ERR_NETWORK;
    defer closeControl(conn);
    const size = sizeOnConn(conn, abi.sliceZ(u.path));
    if (size < 0) {
        abi.setErr(err, errcap, "ftp SIZE rejected");
        return abi.ERR_NOT_FOUND;
    }
    if (out_size) |o| o.* = size;
    return abi.OK;
}
export fn if_ftp_upload(url: ?[*:0]const u8, data: ?[*]const u8, len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return uploadImpl(url, data, len, false, false, err, errcap);
}
export fn if_ftp_append(url: ?[*:0]const u8, data: ?[*]const u8, len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return uploadImpl(url, data, len, true, false, err, errcap);
}
export fn if_ftp_upload_resume(url: ?[*:0]const u8, data: ?[*]const u8, len: usize, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return uploadImpl(url, data, len, false, true, err, errcap);
}
fn simplePathCmd(url: ?[*:0]const u8, cmd: []const u8, err: ?[*]u8, errcap: usize) c_int {
    if (ftpTorBlocked(err, errcap)) return abi.ERR_UNSUPPORTED;
    var u: FtpUrl = undefined;
    const rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    const path = abi.sliceZ(u.path);
    if (path.len == 0 or (path.len == 1 and path[0] == '/')) {
        abi.setErr(err, errcap, "ftp path required");
        return abi.ERR_INVALID;
    }
    const conn = openControl(&u, 20000, err, errcap) orelse return abi.ERR_NETWORK;
    defer closeControl(conn);
    const code = sendCmdAcct(conn, cmd, path, null);
    if (code == 200 or code == 250 or code == 257) return abi.OK;
    if (code == 550) {
        abi.setErr(err, errcap, "ftp path not found or not permitted");
        return abi.ERR_NOT_FOUND;
    }
    abi.setErr(err, errcap, "ftp command rejected");
    return abi.ERR_NETWORK;
}
export fn if_ftp_mkdir(url: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return simplePathCmd(url, "MKD", err, errcap);
}
export fn if_ftp_rmdir(url: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return simplePathCmd(url, "RMD", err, errcap);
}
export fn if_ftp_delete_file(url: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    return simplePathCmd(url, "DELE", err, errcap);
}
export fn if_ftp_rename(url: ?[*:0]const u8, new_path: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    if (ftpTorBlocked(err, errcap)) return abi.ERR_UNSUPPORTED;
    const dest = abi.sliceZ(new_path);
    if (dest.len == 0) return abi.ERR_INVALID;
    for (dest) |ch| {
        if (ch == 0 or ch == '\r' or ch == '\n') return abi.ERR_INVALID;
    }
    var u: FtpUrl = undefined;
    const rc = parseUrl(abi.sliceZ(url), &u);
    if (rc != abi.OK) return rc;
    defer freeUrl(&u);
    const path = abi.sliceZ(u.path);
    if (path.len == 0 or (path.len == 1 and path[0] == '/')) return abi.ERR_INVALID;
    const conn = openControl(&u, 20000, err, errcap) orelse return abi.ERR_NETWORK;
    defer closeControl(conn);
    var rnfr = sendCmdAcct(conn, "RNFR", path, null);
    if (rnfr < 300 or rnfr >= 400) {
        abi.setErr(err, errcap, "ftp RNFR rejected");
        return if (rnfr == 550) abi.ERR_NOT_FOUND else abi.ERR_NETWORK;
    }
    var rnto = sendCmd(conn, "RNTO", dest, null);
    if (rnto == 332 or rnto == 532) {
        if (sendAcct(conn)) {
            rnfr = sendCmd(conn, "RNFR", path, null);
            if (rnfr >= 300 and rnfr < 400) rnto = sendCmd(conn, "RNTO", dest, null);
        }
    }
    if (rnto == 200 or rnto == 250) return abi.OK;
    abi.setErr(err, errcap, "ftp RNTO rejected");
    return if (rnto == 550) abi.ERR_NOT_FOUND else abi.ERR_NETWORK;
}
