const abi = @import("abi.zig");
const builtin = @import("builtin");
const crypto = @import("crypto.zig");
const compress = @import("compress.zig");
extern fn if_zlib_decompress(data: ?[*]const u8, len: usize, out_data: ?*?[*]u8, out_len: ?*usize) c_int;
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
comptime {
    if (os_is_linux and (sock_nonblock != 2048 or sock_einprogress != 115 or sol_socket_c != 1)) @compileError("socket constants");
    if (os_is_apple and (sock_nonblock != 4 or sock_einprogress != 36 or sol_socket_c != 0xffff)) @compileError("socket constants");
    if (os_tag == .windows and sock_einprogress != 10035) @compileError("socket constants");
}

pub const ERR_TLS: c_int = -10;
pub const ERR_CERT: c_int = -11;
pub const ERR_ALERT: c_int = -12;
pub const ERR_ECH_RETRY: c_int = -13;
pub const FLAG_INSECURE_SKIP_VERIFY: u32 = 1;
pub const FLAG_REQUIRE_OCSP_STAPLE: u32 = 2;
pub const FLAG_DISABLE_RESUMPTION: u32 = 4;
pub const FLAG_DISABLE_TLS12: u32 = 8;
pub const FLAG_DISABLE_TLS13: u32 = 16;
pub const FLAG_DISABLE_GREASE_ECH: u32 = 32;
pub const FLAG_DISABLE_EARLY_DATA: u32 = 64;
pub const FLAG_DISABLE_MIGRATION: u32 = 128;
pub const FLAG_DISABLE_CERT_COMPRESSION: u32 = 256;
pub const FLAG_DISABLE_MLKEM: u32 = 512;
pub const FLAG_DISABLE_MLKEM_SHARE: u32 = 1024;
pub const GROUP_X25519_MLKEM768: u16 = 0x11ec;
var grease_ech_enabled: u32 = 1;
export fn if_tls_set_grease_ech_enabled(enabled: bool) callconv(.c) void {
    @atomicStore(u32, &grease_ech_enabled, if (enabled) 1 else 0, .release);
}
export fn if_tls_grease_ech_enabled() callconv(.c) bool {
    return @atomicLoad(u32, &grease_ech_enabled, .acquire) != 0;
}

pub const TlsOptions = extern struct {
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
extern "c" fn shutdown(fd: Sock, how: c_int) c_int;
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
extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "kernel32" fn CreateThread(attr: ?*anyopaque, stack_size: usize, start: *const fn (?*anyopaque) callconv(.winapi) u32, arg: ?*anyopaque, flags: u32, thread_id: ?*u32) ?*anyopaque;
extern "kernel32" fn CloseHandle(handle: ?*anyopaque) c_int;
extern "c" fn nanosleep(req: *const c.Timespec, rem: ?*c.Timespec) c_int;
extern "c" fn sched_yield() c_int;
fn tlsNowMonoMs() i64 {
    var ts: c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (c.clock_gettime(1, &ts) == 0) return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
    return 0;
}
fn tlsConnectWithTimeout(fd: Sock, addr: ?*const anyopaque, addrlen: u32, timeout_ms: i64) bool {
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
    const poll_deadline = tlsNowMonoMs() + timeout_ms;
    var prc: c_int = 0;
    while (true) {
        const remain = poll_deadline - tlsNowMonoMs();
        if (remain <= 0) break;
        pfd.revents = 0;
        prc = if (is_win) WSAPoll(&pfd, 1, @intCast(@min(remain, 60000))) else poll(&pfd, 1, @intCast(@min(remain, 60000)));
        if (prc >= 0 or errnoValue() != 4) break;
    }
    if (prc <= 0) {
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

fn tlsSockSetNonblock(fd: Sock, saved: *c_int) bool {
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
fn tlsSockRestoreBlocking(fd: Sock, saved: c_int) void {
    if (comptime builtin.os.tag == .windows) {
        var off: u32 = 0;
        _ = ioctlsocket(fd, -2147195266, &off);
    } else {
        _ = fcntl(fd, 4, saved);
    }
}
fn tlsConnectHappy(results: *AddrInfo, timeout_ms: c_int) Sock {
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
    const Pending = struct { fd: Sock = invalid_sock, saved: c_int = 0, started: i64 = 0 };
    var pending: [8]Pending = @splat(.{});
    var pending_count: usize = 0;
    var next_entry: usize = 0;
    var last_start: i64 = 0;
    var winner: Sock = invalid_sock;
    const connect_deadline = tlsNowMonoMs() + 10000;
    while (winner == invalid_sock) {
        const now = tlsNowMonoMs();
        if (now >= connect_deadline) break;
        if (next_entry < ordered_count and pending_count < pending.len and (pending_count == 0 or now - last_start >= 250)) {
            const entry = ordered[next_entry];
            next_entry += 1;
            last_start = now;
            const fd = socket(entry.ai_family, entry.ai_socktype, entry.ai_protocol);
            if (fd == invalid_sock) {
                last_start = 0;
                continue;
            }
            if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
            setSocketTimeout(fd, if (timeout_ms > 0) timeout_ms else 15000);
            var saved: c_int = 0;
            if (!tlsSockSetNonblock(fd, &saved)) {
                if (tlsConnectWithTimeout(fd, entry.ai_addr, @intCast(entry.ai_addrlen), @min(connect_deadline - now, 5000))) {
                    winner = fd;
                } else {
                    closeSock(fd);
                    last_start = 0;
                }
                continue;
            }
            if (connect(fd, entry.ai_addr, @intCast(entry.ai_addrlen)) == 0) {
                tlsSockRestoreBlocking(fd, saved);
                winner = fd;
                continue;
            }
            const e = errnoValue();
            const in_progress = e == sock_einprogress;
            if (!in_progress) {
                closeSock(fd);
                last_start = 0;
                continue;
            }
            pending[pending_count] = .{ .fd = fd, .saved = saved, .started = now };
            pending_count += 1;
            continue;
        }
        if (pending_count == 0) break;
        var pfds: [8]PollFd = undefined;
        for (0..pending_count) |i| pfds[i] = .{ .fd = pending[i].fd, .events = 4, .revents = 0 };
        var wait_ms: i64 = 250;
        if (next_entry < ordered_count) wait_ms = @min(wait_ms, @max(@as(i64, 1), 250 - (now - last_start)));
        wait_ms = @min(wait_ms, @max(@as(i64, 1), connect_deadline - now));
        for (0..pending_count) |i| wait_ms = @min(wait_ms, @max(@as(i64, 1), 5000 - (now - pending[i].started)));
        const polled_count = pending_count;
        const prc = if (comptime builtin.os.tag == .windows) WSAPoll(&pfds[0], @intCast(polled_count), @intCast(wait_ms)) else poll(&pfds[0], polled_count, @intCast(wait_ms));
        const after = tlsNowMonoMs();
        var i: usize = polled_count;
        while (i > 0) {
            i -= 1;
            const ready = prc > 0 and pfds[i].revents != 0;
            const expired = after - pending[i].started >= 5000;
            if (ready) {
                var so_err: c_int = 0;
                var so_len: u32 = @sizeOf(c_int);
                const sol: c_int = sol_socket_c;
                const so_error: c_int = so_error_c;
                if (getsockopt(pending[i].fd, sol, so_error, &so_err, &so_len) == 0 and so_err == 0) {
                    tlsSockRestoreBlocking(pending[i].fd, pending[i].saved);
                    winner = pending[i].fd;
                    pending[i].fd = invalid_sock;
                    break;
                }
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
    return winner;
}
const TlsDnsJob = struct {
    host: [*:0]u8,
    service: [16]u8 = @splat(0),
    hints: AddrInfo = undefined,
    results: ?*AddrInfo = null,
    rc: c_int = -1,
    state: u32 = 0,
};
var tls_dns_running: i32 = 0;
fn tlsDnsJobRun(job: *TlsDnsJob) void {
    job.rc = getaddrinfo(job.host, @ptrCast(&job.service), &job.hints, &job.results);
    const abandoned = @atomicRmw(u32, &job.state, .Xchg, 1, .acq_rel) == 2;
    _ = @atomicRmw(i32, &tls_dns_running, .Sub, 1, .acq_rel);
    if (abandoned) {
        freeaddrinfo(job.results);
        c.free(job.host);
        c.free(job);
    }
}
fn tlsDnsJobThread(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    tlsDnsJobRun(@ptrCast(@alignCast(arg.?)));
    return null;
}
fn tlsDnsJobThreadWin(arg: ?*anyopaque) callconv(.winapi) u32 {
    tlsDnsJobRun(@ptrCast(@alignCast(arg.?)));
    return 0;
}
fn tlsResolveWithDeadline(host: [*:0]const u8, port: c_int, timeout_ms: i64) ?*AddrInfo {
    if (timeout_ms <= 0) return null;
    const slot_deadline = tlsNowMonoMs() + timeout_ms;
    while (true) {
        if (@atomicRmw(i32, &tls_dns_running, .Add, 1, .acq_rel) < 4) break;
        _ = @atomicRmw(i32, &tls_dns_running, .Sub, 1, .acq_rel);
        if (tlsNowMonoMs() >= slot_deadline) return null;
        var ts: c.Timespec = .{ .sec = 0, .nsec = 5000000 };
        _ = nanosleep(&ts, null);
    }
    const remain_ms = slot_deadline - tlsNowMonoMs();
    if (remain_ms <= 0) {
        _ = @atomicRmw(i32, &tls_dns_running, .Sub, 1, .acq_rel);
        return null;
    }
    const job_mem = c.malloc(@sizeOf(TlsDnsJob)) orelse {
        _ = @atomicRmw(i32, &tls_dns_running, .Sub, 1, .acq_rel);
        return null;
    };
    const job: *TlsDnsJob = @ptrCast(@alignCast(job_mem));
    job.* = .{ .host = abi.dupeZ(host) orelse {
        c.free(job);
        _ = @atomicRmw(i32, &tls_dns_running, .Sub, 1, .acq_rel);
        return null;
    } };
    _ = c.snprintf(&job.service, job.service.len, "%d", port);
    _ = c.memset(&job.hints, 0, @sizeOf(AddrInfo));
    job.hints.ai_socktype = 1;
    var spawned = false;
    var spawn_attempt: usize = 0;
    while (spawn_attempt < 2 and !spawned) : (spawn_attempt += 1) {
        if (spawn_attempt > 0) {
            if (tlsNowMonoMs() + 10 >= slot_deadline) break;
            var ts: c.Timespec = .{ .sec = 0, .nsec = 10000000 };
            _ = nanosleep(&ts, null);
        }
        if (comptime builtin.os.tag == .windows) {
            if (CreateThread(null, 0, tlsDnsJobThreadWin, job, 0, null)) |handle| {
                _ = CloseHandle(handle);
                spawned = true;
            }
        } else {
            var thread: usize = 0;
            if (pthread_create(&thread, null, tlsDnsJobThread, job) == 0) {
                _ = pthread_detach(thread);
                spawned = true;
            }
        }
    }
    if (!spawned) {
        _ = @atomicRmw(i32, &tls_dns_running, .Sub, 1, .acq_rel);
        c.free(job.host);
        c.free(job);
        return null;
    }
    const deadline = slot_deadline;
    while (tlsNowMonoMs() < deadline) {
        if (@atomicLoad(u32, &job.state, .acquire) == 1) {
            const results = job.results;
            const rc = job.rc;
            c.free(job.host);
            c.free(job);
            return if (rc == 0) results else null;
        }
        var ts: c.Timespec = .{ .sec = 0, .nsec = 2000000 };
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
fn setErrMsg(err: ?[*]u8, cap: usize, msg: [*:0]const u8) void {
    abi.setErr(err, cap, msg);
}
fn growBuf(ptr: *?[*]u8, cap: *usize, need: usize) bool {
    if (cap.* >= need) return true;
    var newcap: usize = if (cap.* == 0) 4096 else cap.*;
    while (newcap < need) {
        if (newcap > 16 * 1024 * 1024) return false;
        newcap *= 2;
    }
    const np = c.realloc(ptr.*, newcap) orelse return false;
    ptr.* = @ptrCast(np);
    cap.* = newcap;
    return true;
}
fn appendBuf(ptr: *?[*]u8, len: *usize, cap: *usize, data: [*]const u8, n: usize) bool {
    if (n > 32 * 1024 * 1024 or len.* > 32 * 1024 * 1024 - n) return false;
    if (!growBuf(ptr, cap, len.* + n)) return false;
    _ = c.memcpy(ptr.*.? + len.*, data, n);
    len.* += n;
    return true;
}
fn compactBuf(ptr: *?[*]u8, len: usize, cap: *usize) void {
    if (cap.* <= 65536) return;
    if (len == 0) {
        c.free(ptr.*);
        ptr.* = null;
        cap.* = 0;
        return;
    }
    if (len > cap.* / 4) return;
    var newcap: usize = 4096;
    while (newcap < len) newcap *= 2;
    if (newcap >= cap.*) return;
    const np = c.realloc(ptr.*, newcap) orelse return;
    ptr.* = @ptrCast(np);
    cap.* = newcap;
}
fn nowUnix() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (c.clock_gettime(0, &ts) == 0) return ts.sec;
    return 0;
}
fn nowMonoMs() i64 {
    var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (c.clock_gettime(1, &ts) == 0) return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
    return 0;
}

const Der = struct {
    tag: u8,
    content: [*]const u8,
    len: usize,
    raw: [*]const u8,
    total: usize,
};
fn derParse(data: [*]const u8, len: usize, out: *Der) bool {
    if (len < 2) return false;
    const tag = data[0];
    if (tag & 0x1f == 0x1f) return false;
    var pos: usize = 1;
    const first = data[pos];
    pos += 1;
    var clen: usize = 0;
    if (first & 0x80 == 0) {
        clen = first;
    } else {
        const count = first & 0x7f;
        if (count == 0 or count > 4 or pos + count > len) return false;
        if (data[pos] == 0) return false;
        for (0..count) |i| clen = (clen << 8) | data[pos + i];
        pos += count;
        if (clen < 128) return false;
    }
    if (pos + clen > len) return false;
    out.* = .{ .tag = tag, .content = data + pos, .len = clen, .raw = data, .total = pos + clen };
    return true;
}
fn derChildren(data: [*]const u8, len: usize, items: [*]Der, max: usize) ?usize {
    var pos: usize = 0;
    var count: usize = 0;
    while (pos < len) {
        if (count >= max) return null;
        if (!derParse(data + pos, len - pos, &items[count])) return null;
        pos += items[count].total;
        count += 1;
    }
    if (pos != len) return null;
    return count;
}
fn oidEq(content: [*]const u8, len: usize, expected: []const u8) bool {
    if (len != expected.len) return false;
    return c.memcmp(content, expected.ptr, len) == 0;
}
const oid_rsa = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x01";
const oid_rsa_sha256 = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0b";
const oid_rsa_sha384 = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0c";
const oid_rsa_sha512 = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0d";
const oid_rsa_pss = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0a";
const oid_mgf1 = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x08";
const oid_ec_key = "\x2a\x86\x48\xce\x3d\x02\x01";
const oid_p256 = "\x2a\x86\x48\xce\x3d\x03\x01\x07";
const oid_p384 = "\x2b\x81\x04\x00\x22";
const oid_p521 = "\x2b\x81\x04\x00\x23";
const oid_ecdsa_sha256 = "\x2a\x86\x48\xce\x3d\x04\x03\x02";
const oid_ecdsa_sha384 = "\x2a\x86\x48\xce\x3d\x04\x03\x03";
const oid_ecdsa_sha512 = "\x2a\x86\x48\xce\x3d\x04\x03\x04";
const oid_hash_sha256 = "\x60\x86\x48\x01\x65\x03\x04\x02\x01";
const oid_hash_sha384 = "\x60\x86\x48\x01\x65\x03\x04\x02\x02";
const oid_hash_sha512 = "\x60\x86\x48\x01\x65\x03\x04\x02\x03";
const oid_san = "\x55\x1d\x11";
const oid_bc = "\x55\x1d\x13";
const oid_ku = "\x55\x1d\x0f";
const oid_eku = "\x55\x1d\x25";
const oid_nc = "\x55\x1d\x1e";
const oid_ski = "\x55\x1d\x0e";
const oid_aki = "\x55\x1d\x23";
const oid_aia = "\x2b\x06\x01\x05\x05\x07\x01\x01";
const oid_crldp = "\x55\x1d\x1f";
const oid_cert_policies = "\x55\x1d\x20";
const oid_sct = "\x2b\x06\x01\x04\x01\xd6\x79\x02\x04\x03";
const oid_ocsp_nocheck = "\x2b\x06\x01\x05\x05\x07\x30\x01\x05";
const oid_cn = "\x55\x04\x03";
const oid_server_auth = "\x2b\x06\x01\x05\x05\x07\x03\x01";
const oid_any_eku = "\x55\x1d\x25\x00";
const oid_ocsp_signing = "\x2b\x06\x01\x05\x05\x07\x03\x09";
const oid_ocsp_basic = "\x2b\x06\x01\x05\x05\x07\x30\x01\x01";
const oid_hash_sha1 = "\x2b\x0e\x03\x02\x1a";
const oid_rsa_sha1 = "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x05";
const oid_ecdsa_sha1 = "\x2a\x86\x48\xce\x3d\x04\x01";
const oid_ed25519 = "\x2b\x65\x70";

fn daysFromCivil(y_in: i64, m: i64, d: i64) i64 {
    var y = y_in;
    if (m <= 2) y -= 1;
    const era: i64 = if (y >= 0) @divTrunc(y, 400) else @divTrunc(y - 399, 400);
    const yoe: i64 = y - era * 400;
    const mp: i64 = if (m > 2) m - 3 else m + 9;
    const doy: i64 = @divTrunc(153 * mp + 2, 5) + d - 1;
    const doe: i64 = yoe * 365 + @divTrunc(yoe, 4) - @divTrunc(yoe, 100) + doy;
    return era * 146097 + doe - 719468;
}
fn parseDigits(data: [*]const u8, len: usize, pos: *usize, count: usize, out: *i64) bool {
    if (pos.* + count > len) return false;
    var v: i64 = 0;
    for (0..count) |i| {
        const ch = data[pos.* + i];
        if (ch < '0' or ch > '9') return false;
        v = v * 10 + (ch - '0');
    }
    pos.* += count;
    out.* = v;
    return true;
}
fn parseCertTime(tag: u8, data: [*]const u8, len: usize, out: *i64) bool {
    var pos: usize = 0;
    var year: i64 = 0;
    if (tag == 0x17) {
        if (!parseDigits(data, len, &pos, 2, &year)) return false;
        year += if (year < 50) 2000 else 1900;
    } else if (tag == 0x18) {
        if (!parseDigits(data, len, &pos, 4, &year)) return false;
    } else {
        return false;
    }
    var month: i64 = 0;
    var day: i64 = 0;
    var hour: i64 = 0;
    var minute: i64 = 0;
    var second: i64 = 0;
    if (!parseDigits(data, len, &pos, 2, &month)) return false;
    if (!parseDigits(data, len, &pos, 2, &day)) return false;
    if (!parseDigits(data, len, &pos, 2, &hour)) return false;
    if (!parseDigits(data, len, &pos, 2, &minute)) return false;
    if (pos + 2 <= len and data[pos] >= '0' and data[pos] <= '9') {
        if (!parseDigits(data, len, &pos, 2, &second)) return false;
    }
    if (pos < len and data[pos] == '.') {
        pos += 1;
        while (pos < len and data[pos] >= '0' and data[pos] <= '9') pos += 1;
    }
    if (month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 60) return false;
    var offset: i64 = 0;
    if (pos < len and data[pos] == 'Z') {
        pos += 1;
    } else if (pos < len and (data[pos] == '+' or data[pos] == '-')) {
        const sign: i64 = if (data[pos] == '+') 1 else -1;
        pos += 1;
        var oh: i64 = 0;
        var om: i64 = 0;
        if (!parseDigits(data, len, &pos, 2, &oh)) return false;
        if (!parseDigits(data, len, &pos, 2, &om)) return false;
        offset = sign * (oh * 3600 + om * 60);
    } else {
        return false;
    }
    if (pos != len) return false;
    out.* = daysFromCivil(year, month, day) * 86400 + hour * 3600 + minute * 60 + second - offset;
    return true;
}

const MAX_ANCHORS: usize = 16384;
const Cert = struct {
    raw: [*]const u8,
    raw_len: usize,
    tbs: [*]const u8,
    tbs_len: usize,
    sig_alg: [*]const u8,
    sig_alg_len: usize,
    sig_params: ?[*]const u8,
    sig_params_len: usize,
    sig: [*]const u8,
    sig_len: usize,
    issuer: [*]const u8,
    issuer_len: usize,
    subject: [*]const u8,
    subject_len: usize,
    not_before: i64,
    not_after: i64,
    key_kind: u8,
    rsa_n: [*]const u8,
    rsa_n_len: usize,
    rsa_e: [*]const u8,
    rsa_e_len: usize,
    ec_curve: u8,
    ec_point: [*]const u8,
    ec_point_len: usize,
    has_bc: bool,
    is_ca: bool,
    path_len: i32,
    has_ku: bool,
    ku_byte0: u8,
    ku_byte1: u8,
    has_eku: bool,
    eku_server: bool,
    eku_ocsp: bool,
    serial: [*]const u8,
    serial_len: usize,
    spki_key: [*]const u8,
    spki_key_len: usize,
    has_san: bool,
    san: [*]const u8,
    san_len: usize,
    cn: ?[*]const u8,
    cn_len: usize,
    has_nc: bool,
    nc_permitted: [*]const u8,
    nc_permitted_len: usize,
    nc_excluded: [*]const u8,
    nc_excluded_len: usize,
};
fn parseNameCn(name: Der, cert: *Cert) void {
    var rdns: [32]Der = undefined;
    const count = derChildren(name.content, name.len, &rdns, 32) orelse return;
    for (0..count) |i| {
        if (rdns[i].tag != 0x31) continue;
        var atvs: [8]Der = undefined;
        const acount = derChildren(rdns[i].content, rdns[i].len, &atvs, 8) orelse continue;
        for (0..acount) |j| {
            if (atvs[j].tag != 0x30) continue;
            var pair: [2]Der = undefined;
            const pcount = derChildren(atvs[j].content, atvs[j].len, &pair, 2) orelse continue;
            if (pcount != 2 or pair[0].tag != 0x06) continue;
            if (oidEq(pair[0].content, pair[0].len, oid_cn)) {
                cert.cn = pair[1].content;
                cert.cn_len = pair[1].len;
            }
        }
    }
}
fn parseExtensions(ext_seq: Der, cert: *Cert) bool {
    var exts: [64]Der = undefined;
    const count = derChildren(ext_seq.content, ext_seq.len, &exts, 64) orelse return false;
    for (0..count) |i| {
        var self_parts: [3]Der = undefined;
        const self_count = derChildren(exts[i].content, exts[i].len, &self_parts, 3) orelse return false;
        if (self_count < 2 or self_parts[0].tag != 0x06) return false;
        for (0..i) |j| {
            var prev_parts: [3]Der = undefined;
            const prev_count = derChildren(exts[j].content, exts[j].len, &prev_parts, 3) orelse return false;
            if (prev_count >= 1 and prev_parts[0].len == self_parts[0].len and c.memcmp(prev_parts[0].content, self_parts[0].content, self_parts[0].len) == 0) return false;
        }
        if (self_count == 3 and self_parts[1].tag == 0x01 and self_parts[1].len == 1 and self_parts[1].content[0] != 0) {
            const oid = self_parts[0];
            const known = oidEq(oid.content, oid.len, oid_san) or oidEq(oid.content, oid.len, oid_bc) or oidEq(oid.content, oid.len, oid_ku) or oidEq(oid.content, oid.len, oid_eku) or oidEq(oid.content, oid.len, oid_nc) or oidEq(oid.content, oid.len, oid_ski) or oidEq(oid.content, oid.len, oid_aki) or oidEq(oid.content, oid.len, oid_aia) or oidEq(oid.content, oid.len, oid_crldp) or oidEq(oid.content, oid.len, oid_cert_policies) or oidEq(oid.content, oid.len, oid_sct) or oidEq(oid.content, oid.len, oid_ocsp_nocheck);
            if (!known) return false;
        }
    }
    for (0..count) |i| {
        if (exts[i].tag != 0x30) return false;
        var parts: [3]Der = undefined;
        const pcount = derChildren(exts[i].content, exts[i].len, &parts, 3) orelse return false;
        if (pcount < 2 or pcount > 3 or parts[0].tag != 0x06) return false;
        const value = parts[pcount - 1];
        if (value.tag != 0x04) return false;
        var inner: Der = undefined;
        if (oidEq(parts[0].content, parts[0].len, oid_san)) {
            if (!derParse(value.content, value.len, &inner) or inner.tag != 0x30 or inner.total != value.len) return false;
            cert.has_san = true;
            cert.san = inner.content;
            cert.san_len = inner.len;
        } else if (oidEq(parts[0].content, parts[0].len, oid_bc)) {
            if (!derParse(value.content, value.len, &inner) or inner.tag != 0x30 or inner.total != value.len) return false;
            cert.has_bc = true;
            cert.is_ca = false;
            cert.path_len = -1;
            var bc_parts: [2]Der = undefined;
            const bcount = derChildren(inner.content, inner.len, &bc_parts, 2) orelse return false;
            for (0..bcount) |j| {
                if (bc_parts[j].tag == 0x01) {
                    if (bc_parts[j].len != 1) return false;
                    cert.is_ca = bc_parts[j].content[0] != 0;
                } else if (bc_parts[j].tag == 0x02) {
                    if (bc_parts[j].len == 0 or bc_parts[j].len > 4) return false;
                    if (bc_parts[j].content[0] & 0x80 != 0) return false;
                    var v: i32 = 0;
                    for (0..bc_parts[j].len) |k| v = (v << 8) | bc_parts[j].content[k];
                    cert.path_len = v;
                } else {
                    return false;
                }
            }
        } else if (oidEq(parts[0].content, parts[0].len, oid_ku)) {
            if (!derParse(value.content, value.len, &inner) or inner.tag != 0x03 or inner.total != value.len) return false;
            if (inner.len < 2) return false;
            cert.has_ku = true;
            cert.ku_byte0 = inner.content[1];
            cert.ku_byte1 = if (inner.len > 2) inner.content[2] else 0;
        } else if (oidEq(parts[0].content, parts[0].len, oid_eku)) {
            if (!derParse(value.content, value.len, &inner) or inner.tag != 0x30 or inner.total != value.len) return false;
            cert.has_eku = true;
            var oids: [32]Der = undefined;
            const ocount = derChildren(inner.content, inner.len, &oids, 32) orelse return false;
            for (0..ocount) |j| {
                if (oids[j].tag != 0x06) return false;
                if (oidEq(oids[j].content, oids[j].len, oid_server_auth) or oidEq(oids[j].content, oids[j].len, oid_any_eku)) {
                    cert.eku_server = true;
                }
                if (oidEq(oids[j].content, oids[j].len, oid_ocsp_signing)) {
                    cert.eku_ocsp = true;
                }
            }
        } else if (oidEq(parts[0].content, parts[0].len, oid_nc)) {
            if (!derParse(value.content, value.len, &inner) or inner.tag != 0x30 or inner.total != value.len) return false;
            var nc_parts: [2]Der = undefined;
            const nc_count = derChildren(inner.content, inner.len, &nc_parts, 2) orelse return false;
            if (nc_count == 0) return false;
            cert.has_nc = true;
            for (0..nc_count) |j| {
                if (nc_parts[j].tag == 0xa0) {
                    cert.nc_permitted = nc_parts[j].content;
                    cert.nc_permitted_len = nc_parts[j].len;
                } else if (nc_parts[j].tag == 0xa1) {
                    cert.nc_excluded = nc_parts[j].content;
                    cert.nc_excluded_len = nc_parts[j].len;
                } else {
                    return false;
                }
            }
        }
    }
    return true;
}
fn parseCert(data: [*]const u8, len: usize, cert: *Cert) bool {
    var outer: Der = undefined;
    if (!derParse(data, len, &outer) or outer.tag != 0x30 or outer.total != len) return false;
    var top: [3]Der = undefined;
    const top_count = derChildren(outer.content, outer.len, &top, 3) orelse return false;
    if (top_count != 3 or top[0].tag != 0x30 or top[1].tag != 0x30 or top[2].tag != 0x03) return false;
    if (top[2].len < 1 or top[2].content[0] != 0) return false;
    var alg_parts: [2]Der = undefined;
    const alg_count = derChildren(top[1].content, top[1].len, &alg_parts, 2) orelse return false;
    if (alg_count < 1 or alg_parts[0].tag != 0x06) return false;
    cert.* = .{
        .raw = data,
        .raw_len = len,
        .tbs = top[0].raw,
        .tbs_len = top[0].total,
        .sig_alg = alg_parts[0].content,
        .sig_alg_len = alg_parts[0].len,
        .sig_params = if (alg_count > 1) alg_parts[1].raw else null,
        .sig_params_len = if (alg_count > 1) alg_parts[1].total else 0,
        .sig = top[2].content + 1,
        .sig_len = top[2].len - 1,
        .issuer = data,
        .issuer_len = 0,
        .subject = data,
        .subject_len = 0,
        .not_before = 0,
        .not_after = 0,
        .key_kind = 0,
        .rsa_n = data,
        .rsa_n_len = 0,
        .rsa_e = data,
        .rsa_e_len = 0,
        .ec_curve = 0,
        .ec_point = data,
        .ec_point_len = 0,
        .has_bc = false,
        .is_ca = false,
        .path_len = -1,
        .has_ku = false,
        .ku_byte0 = 0,
        .ku_byte1 = 0,
        .has_eku = false,
        .eku_server = false,
        .eku_ocsp = false,
        .serial = data,
        .serial_len = 0,
        .spki_key = data,
        .spki_key_len = 0,
        .has_san = false,
        .san = data,
        .san_len = 0,
        .cn = null,
        .cn_len = 0,
        .has_nc = false,
        .nc_permitted = data,
        .nc_permitted_len = 0,
        .nc_excluded = data,
        .nc_excluded_len = 0,
    };
    var fields: [16]Der = undefined;
    const fcount = derChildren(top[0].content, top[0].len, &fields, 16) orelse return false;
    var idx: usize = 0;
    if (fcount > 0 and fields[0].tag == 0xa0) idx = 1;
    if (fcount < idx + 6) return false;
    if (fields[idx].tag != 0x02) return false;
    cert.serial = fields[idx].content;
    cert.serial_len = fields[idx].len;
    idx += 1;
    if (fields[idx].tag != 0x30) return false;
    var tbs_alg: [2]Der = undefined;
    const tbs_alg_count = derChildren(fields[idx].content, fields[idx].len, &tbs_alg, 2) orelse return false;
    if (tbs_alg_count < 1 or tbs_alg[0].tag != 0x06) return false;
    if (tbs_alg[0].len != cert.sig_alg_len or c.memcmp(tbs_alg[0].content, cert.sig_alg, cert.sig_alg_len) != 0) return false;
    idx += 1;
    if (fields[idx].tag != 0x30) return false;
    cert.issuer = fields[idx].raw;
    cert.issuer_len = fields[idx].total;
    idx += 1;
    if (fields[idx].tag != 0x30) return false;
    var validity: [2]Der = undefined;
    const vcount = derChildren(fields[idx].content, fields[idx].len, &validity, 2) orelse return false;
    if (vcount != 2) return false;
    if (!parseCertTime(validity[0].tag, validity[0].content, validity[0].len, &cert.not_before)) return false;
    if (!parseCertTime(validity[1].tag, validity[1].content, validity[1].len, &cert.not_after)) return false;
    idx += 1;
    if (fields[idx].tag != 0x30) return false;
    cert.subject = fields[idx].raw;
    cert.subject_len = fields[idx].total;
    parseNameCn(fields[idx], cert);
    idx += 1;
    if (fields[idx].tag != 0x30) return false;
    var spki: [2]Der = undefined;
    const spki_count = derChildren(fields[idx].content, fields[idx].len, &spki, 2) orelse return false;
    if (spki_count != 2 or spki[0].tag != 0x30 or spki[1].tag != 0x03) return false;
    if (spki[1].len < 1 or spki[1].content[0] != 0) return false;
    var spki_alg: [2]Der = undefined;
    const spki_alg_count = derChildren(spki[0].content, spki[0].len, &spki_alg, 2) orelse return false;
    if (spki_alg_count < 1 or spki_alg[0].tag != 0x06) return false;
    const key_bytes = spki[1].content + 1;
    const key_len = spki[1].len - 1;
    cert.spki_key = key_bytes;
    cert.spki_key_len = key_len;
    if (oidEq(spki_alg[0].content, spki_alg[0].len, oid_rsa)) {
        var rsa_seq: Der = undefined;
        if (!derParse(key_bytes, key_len, &rsa_seq) or rsa_seq.tag != 0x30 or rsa_seq.total != key_len) return false;
        var rsa_parts: [2]Der = undefined;
        const rcount = derChildren(rsa_seq.content, rsa_seq.len, &rsa_parts, 2) orelse return false;
        if (rcount != 2 or rsa_parts[0].tag != 0x02 or rsa_parts[1].tag != 0x02) return false;
        cert.key_kind = 1;
        cert.rsa_n = rsa_parts[0].content;
        cert.rsa_n_len = rsa_parts[0].len;
        while (cert.rsa_n_len > 1 and cert.rsa_n[0] == 0) {
            cert.rsa_n += 1;
            cert.rsa_n_len -= 1;
        }
        cert.rsa_e = rsa_parts[1].content;
        cert.rsa_e_len = rsa_parts[1].len;
        while (cert.rsa_e_len > 1 and cert.rsa_e[0] == 0) {
            cert.rsa_e += 1;
            cert.rsa_e_len -= 1;
        }
        if (cert.rsa_n_len < 256 or cert.rsa_n_len > 1024) return false;
        if (cert.rsa_e_len == 0 or cert.rsa_e_len > 8) return false;
        if (cert.rsa_e_len == 1 and cert.rsa_e[0] < 3) return false;
        if (cert.rsa_e[cert.rsa_e_len - 1] & 1 == 0) return false;
    } else if (oidEq(spki_alg[0].content, spki_alg[0].len, oid_ec_key)) {
        if (spki_alg_count != 2 or spki_alg[1].tag != 0x06) return false;
        cert.key_kind = 2;
        if (oidEq(spki_alg[1].content, spki_alg[1].len, oid_p256)) {
            cert.ec_curve = crypto.CURVE_P256;
        } else if (oidEq(spki_alg[1].content, spki_alg[1].len, oid_p384)) {
            cert.ec_curve = crypto.CURVE_P384;
        } else if (oidEq(spki_alg[1].content, spki_alg[1].len, oid_p521)) {
            cert.ec_curve = crypto.CURVE_P521;
        } else {
            return false;
        }
        cert.ec_point = key_bytes;
        cert.ec_point_len = key_len;
        const curve = crypto.getCurve(cert.ec_curve) orelse return false;
        var px: crypto.Big = undefined;
        var py: crypto.Big = undefined;
        if (!crypto.ecParsePoint(&curve, key_bytes, key_len, &px, &py)) return false;
    } else if (oidEq(spki_alg[0].content, spki_alg[0].len, oid_ed25519)) {
        if (spki_alg_count != 1 or key_len != 32) return false;
        cert.key_kind = 3;
        cert.ec_point = key_bytes;
        cert.ec_point_len = key_len;
    } else {
        return false;
    }
    idx += 1;
    while (idx < fcount) : (idx += 1) {
        if (fields[idx].tag == 0xa3) {
            var ext_wrap: [1]Der = undefined;
            const ecount = derChildren(fields[idx].content, fields[idx].len, &ext_wrap, 1) orelse return false;
            if (ecount != 1 or ext_wrap[0].tag != 0x30) return false;
            if (!parseExtensions(ext_wrap[0], cert)) return false;
        } else if (fields[idx].tag != 0x81 and fields[idx].tag != 0x82) {
            return false;
        }
    }
    return true;
}

fn hashAlgFromOid(content: [*]const u8, len: usize) ?u8 {
    if (oidEq(content, len, oid_hash_sha256)) return crypto.HASH_SHA256;
    if (oidEq(content, len, oid_hash_sha384)) return crypto.HASH_SHA384;
    if (oidEq(content, len, oid_hash_sha512)) return crypto.HASH_SHA512;
    return null;
}
fn verifyCertSignature(issuer: *const Cert, subject: *const Cert) bool {
    var digest: [64]u8 = undefined;
    const params_absent = subject.sig_params == null;
    const params_null = if (subject.sig_params) |pp| subject.sig_params_len == 2 and pp[0] == 0x05 and pp[1] == 0 else false;
    if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_rsa_sha256) or oidEq(subject.sig_alg, subject.sig_alg_len, oid_rsa_sha384) or oidEq(subject.sig_alg, subject.sig_alg_len, oid_rsa_sha512)) {
        if (issuer.key_kind != 1) return false;
        if (!params_absent and !params_null) return false;
        const alg: u8 = if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_rsa_sha256)) crypto.HASH_SHA256 else if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_rsa_sha384)) crypto.HASH_SHA384 else crypto.HASH_SHA512;
        crypto.hashOnce(alg, subject.tbs, subject.tbs_len, &digest);
        return crypto.rsaPkcs1Verify(alg, issuer.rsa_n, issuer.rsa_n_len, issuer.rsa_e, issuer.rsa_e_len, &digest, crypto.hashLen(alg), subject.sig, subject.sig_len);
    }
    if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_ecdsa_sha256) or oidEq(subject.sig_alg, subject.sig_alg_len, oid_ecdsa_sha384) or oidEq(subject.sig_alg, subject.sig_alg_len, oid_ecdsa_sha512)) {
        if (issuer.key_kind != 2) return false;
        if (!params_absent) return false;
        const alg: u8 = if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_ecdsa_sha256)) crypto.HASH_SHA256 else if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_ecdsa_sha384)) crypto.HASH_SHA384 else crypto.HASH_SHA512;
        crypto.hashOnce(alg, subject.tbs, subject.tbs_len, &digest);
        return crypto.ecdsaVerifyDer(issuer.ec_curve, issuer.ec_point, issuer.ec_point_len, &digest, crypto.hashLen(alg), subject.sig, subject.sig_len);
    }
    if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_ed25519)) {
        if (issuer.key_kind != 3 or subject.sig_len != 64 or !params_absent) return false;
        return crypto.ed25519Verify(issuer.ec_point, subject.tbs, subject.tbs_len, subject.sig);
    }
    if (oidEq(subject.sig_alg, subject.sig_alg_len, oid_rsa_pss)) {
        if (issuer.key_kind != 1) return false;
        var alg: u8 = crypto.HASH_SHA256;
        var mgf_alg: u8 = crypto.HASH_SHA256;
        var salt_len: i32 = 32;
        var have_params = false;
        if (subject.sig_params) |params| {
            var seq: Der = undefined;
            if (!derParse(params, subject.sig_params_len, &seq) or seq.tag != 0x30) return false;
            var parts: [4]Der = undefined;
            const count = derChildren(seq.content, seq.len, &parts, 4) orelse return false;
            have_params = true;
            alg = 255;
            mgf_alg = 255;
            salt_len = -1;
            for (0..count) |i| {
                if (parts[i].tag < 0xa0 or parts[i].tag > 0xa3) return false;
                var inner: [1]Der = undefined;
                const icount = derChildren(parts[i].content, parts[i].len, &inner, 1) orelse return false;
                if (icount != 1) return false;
                if (parts[i].tag == 0xa0) {
                    if (inner[0].tag != 0x30) return false;
                    var alg_parts: [2]Der = undefined;
                    const acount = derChildren(inner[0].content, inner[0].len, &alg_parts, 2) orelse return false;
                    if (acount < 1 or alg_parts[0].tag != 0x06) return false;
                    alg = hashAlgFromOid(alg_parts[0].content, alg_parts[0].len) orelse return false;
                } else if (parts[i].tag == 0xa1) {
                    if (inner[0].tag != 0x30) return false;
                    var mgf_parts: [2]Der = undefined;
                    const mcount = derChildren(inner[0].content, inner[0].len, &mgf_parts, 2) orelse return false;
                    if (mcount != 2 or mgf_parts[0].tag != 0x06 or !oidEq(mgf_parts[0].content, mgf_parts[0].len, oid_mgf1)) return false;
                    if (mgf_parts[1].tag != 0x30) return false;
                    var hash_parts: [2]Der = undefined;
                    const hcount = derChildren(mgf_parts[1].content, mgf_parts[1].len, &hash_parts, 2) orelse return false;
                    if (hcount < 1 or hash_parts[0].tag != 0x06) return false;
                    mgf_alg = hashAlgFromOid(hash_parts[0].content, hash_parts[0].len) orelse return false;
                } else if (parts[i].tag == 0xa2) {
                    if (inner[0].tag != 0x02 or inner[0].len == 0 or inner[0].len > 4) return false;
                    if (inner[0].content[0] & 0x80 != 0) return false;
                    var v: i32 = 0;
                    for (0..inner[0].len) |k| v = (v << 8) | inner[0].content[k];
                    salt_len = v;
                } else if (parts[i].tag == 0xa3) {
                    if (inner[0].tag != 0x02 or inner[0].len != 1 or inner[0].content[0] != 1) return false;
                }
            }
        }
        if (!have_params) return false;
        if (alg > 2 or mgf_alg > 2 or salt_len < 0) return false;
        crypto.hashOnce(alg, subject.tbs, subject.tbs_len, &digest);
        return crypto.rsaPssVerify(alg, mgf_alg, salt_len, issuer.rsa_n, issuer.rsa_n_len, issuer.rsa_e, issuer.rsa_e_len, &digest, crypto.hashLen(alg), subject.sig, subject.sig_len);
    }
    return false;
}
fn lowerByte(ch: u8) u8 {
    if (ch >= 'A' and ch <= 'Z') return ch + 32;
    return ch;
}
fn ciEqual(a: [*]const u8, alen: usize, b: [*]const u8, blen: usize) bool {
    if (alen != blen) return false;
    for (0..alen) |i| {
        if (lowerByte(a[i]) != lowerByte(b[i])) return false;
    }
    return true;
}
pub fn hostnameMatches(pattern_in: [*]const u8, pattern_len_in: usize, hostname_in: [*]const u8, hostname_len_in: usize) bool {
    const pattern = pattern_in;
    var pattern_len = pattern_len_in;
    const hostname = hostname_in;
    var hostname_len = hostname_len_in;
    if (pattern_len > 1 and pattern[pattern_len - 1] == '.') pattern_len -= 1;
    if (hostname_len > 1 and hostname[hostname_len - 1] == '.') hostname_len -= 1;
    if (pattern_len == 0 or hostname_len == 0 or pattern_len > 253 or hostname_len > 253) return false;
    for (0..hostname_len) |i| {
        const ch = hostname[i];
        if (ch <= 0x20 or ch >= 0x7f) return false;
        if (ch == '.' and (i == 0 or i + 1 >= hostname_len or hostname[i + 1] == '.')) return false;
    }
    if (pattern_len >= 2 and pattern[0] == '*' and pattern[1] == '.') {
        var suffix_has_dot = false;
        for (2..pattern_len) |i| {
            if (pattern[i] == '.') suffix_has_dot = true;
        }
        if (!suffix_has_dot) return false;
    }
    if (pattern_len >= 2 and pattern[0] == '*' and pattern[1] == '.') {
        const suffix = pattern + 1;
        const suffix_len = pattern_len - 1;
        if (hostname_len <= suffix_len) return false;
        const left_len = hostname_len - suffix_len;
        for (0..left_len) |i| {
            if (hostname[i] == '.') return false;
        }
        if (left_len == 0) return false;
        return ciEqual(hostname + left_len, suffix_len, suffix, suffix_len);
    }
    for (0..pattern_len) |i| {
        if (pattern[i] == '*') return false;
    }
    return ciEqual(pattern, pattern_len, hostname, hostname_len);
}
fn parseIpv4(data: [*]const u8, len: usize, out: *[4]u8) bool {
    var pos: usize = 0;
    for (0..4) |part| {
        if (pos >= len or data[pos] < '0' or data[pos] > '9') return false;
        var v: u32 = 0;
        var digits: usize = 0;
        while (pos < len and data[pos] >= '0' and data[pos] <= '9') {
            v = v * 10 + (data[pos] - '0');
            if (v > 255) return false;
            pos += 1;
            digits += 1;
            if (digits > 3) return false;
        }
        out[part] = @intCast(v);
        if (part < 3) {
            if (pos >= len or data[pos] != '.') return false;
            pos += 1;
        }
    }
    return pos == len;
}
fn hexDigitVal(ch: u8) ?u16 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn parseIpv6(data: [*]const u8, len: usize, out: *[16]u8) bool {
    for (0..16) |i| out[i] = 0;
    var groups: [8]u16 = @splat(0);
    var count: usize = 0;
    var double_at: ?usize = null;
    var pos: usize = 0;
    if (len >= 2 and data[0] == ':' and data[1] == ':') {
        double_at = 0;
        pos = 2;
        if (pos == len) return true;
    } else if (len > 0 and data[0] == ':') {
        return false;
    }
    while (pos < len) {
        if (count >= 8) return false;
        var v: u16 = 0;
        var digits: usize = 0;
        while (pos < len) {
            const hv = hexDigitVal(data[pos]) orelse break;
            v = (v << 4) | hv;
            pos += 1;
            digits += 1;
            if (digits > 4) return false;
        }
        if (digits == 0) return false;
        if (pos < len and data[pos] == '.') {
            if (count > 6) return false;
            var start = pos;
            while (start > 0 and data[start - 1] != ':') start -= 1;
            var v4: [4]u8 = undefined;
            if (!parseIpv4(data + start, len - start, &v4)) return false;
            groups[count] = (@as(u16, v4[0]) << 8) | v4[1];
            groups[count + 1] = (@as(u16, v4[2]) << 8) | v4[3];
            count += 2;
            pos = len;
            break;
        }
        groups[count] = v;
        count += 1;
        if (pos == len) break;
        if (data[pos] != ':') return false;
        if (pos + 1 < len and data[pos + 1] == ':') {
            if (double_at != null) return false;
            double_at = count;
            pos += 2;
            if (pos == len) break;
        } else {
            pos += 1;
            if (pos == len) return false;
        }
    }
    if (double_at) |dpos| {
        if (count >= 8) return false;
        var expanded: [8]u16 = @splat(0);
        for (0..dpos) |i| expanded[i] = groups[i];
        const tail = count - dpos;
        for (0..tail) |i| expanded[8 - tail + i] = groups[dpos + i];
        groups = expanded;
    } else {
        if (count != 8) return false;
    }
    for (0..8) |i| {
        out[i * 2] = @truncate(groups[i] >> 8);
        out[i * 2 + 1] = @truncate(groups[i]);
    }
    return true;
}
fn isIpLiteral(hostname: [*]const u8, len: usize) bool {
    var v4: [4]u8 = undefined;
    if (parseIpv4(hostname, len, &v4)) return true;
    var v6: [16]u8 = undefined;
    return parseIpv6(hostname, len, &v6);
}
fn verifyHostname(cert: *const Cert, hostname: [*]const u8, hostname_len_in: usize) bool {
    var hostname_len = hostname_len_in;
    if (hostname_len > 1 and hostname[hostname_len - 1] == '.') hostname_len -= 1;
    var v4: [4]u8 = undefined;
    var v6: [16]u8 = undefined;
    const is_v4 = parseIpv4(hostname, hostname_len, &v4);
    const is_v6 = if (is_v4) false else parseIpv6(hostname, hostname_len, &v6);
    if (cert.has_san) {
        var pos: usize = 0;
        while (pos < cert.san_len) {
            var name: Der = undefined;
            if (!derParse(cert.san + pos, cert.san_len - pos, &name)) return false;
            pos += name.total;
            if (is_v4 or is_v6) {
                if (name.tag != 0x87) continue;
                if (is_v4 and name.len == 4 and c.memcmp(name.content, &v4, 4) == 0) return true;
                if (is_v6 and name.len == 16 and c.memcmp(name.content, &v6, 16) == 0) return true;
            } else {
                if (name.tag != 0x82) continue;
                if (hostnameMatches(name.content, name.len, hostname, hostname_len)) return true;
            }
        }
        return false;
    }
    return false;
}
fn certTimeValid(cert: *const Cert, now: i64) bool {
    return now >= cert.not_before and now <= cert.not_after;
}
const ChainCtx = struct {
    chain: [*]Cert,
    chain_len: usize,
    anchors: [*]Cert,
    anchor_len: usize,
    now: i64,
};
fn nameEq(a: *const Cert, issuer_name: [*]const u8, issuer_len: usize) bool {
    return a.subject_len == issuer_len and c.memcmp(a.subject, issuer_name, issuer_len) == 0;
}
fn issuerUsable(cert: *const Cert, is_anchor: bool, intermediates_below: usize, now: i64) bool {
    if (!certTimeValid(cert, now)) return false;
    if (is_anchor) {
        if (cert.has_bc and !cert.is_ca) return false;
    } else {
        if (!cert.has_bc or !cert.is_ca) return false;
    }
    if (cert.has_ku and (cert.ku_byte0 & 0x04) == 0) return false;
    if (cert.has_eku and !cert.eku_server) return false;
    if (cert.path_len >= 0 and intermediates_below > @as(usize, @intCast(cert.path_len))) return false;
    return true;
}

fn dnsConstraintMatches(constraint: [*]const u8, constraint_len: usize, host: [*]const u8, host_len: usize) bool {
    if (constraint_len == 0) return true;
    if (ciEqual(constraint, constraint_len, host, host_len)) return true;
    if (host_len > constraint_len + 1 and host[host_len - constraint_len - 1] == '.') {
        return ciEqual(constraint, constraint_len, host + host_len - constraint_len, constraint_len);
    }
    return false;
}
fn ipConstraintMatches(constraint: [*]const u8, constraint_len: usize, ip: [*]const u8, ip_len: usize) bool {
    if (constraint_len == ip_len) return c.memcmp(constraint, ip, ip_len) == 0;
    if (constraint_len == ip_len * 2) {
        for (0..ip_len) |i| {
            if (ip[i] & constraint[ip_len + i] != constraint[i] & constraint[ip_len + i]) return false;
        }
        return true;
    }
    return false;
}
fn emailConstraintMatches(constraint: [*]const u8, constraint_len: usize, email: [*]const u8, email_len: usize) bool {
    var at: ?usize = null;
    for (0..constraint_len) |i| {
        if (constraint[i] == '@') at = i;
    }
    if (at != null) return ciEqual(constraint, constraint_len, email, email_len);
    var email_at: ?usize = null;
    for (0..email_len) |i| {
        if (email[i] == '@') email_at = i;
    }
    const host_start = (email_at orelse return false) + 1;
    const host = email + host_start;
    const host_len = email_len - host_start;
    if (constraint_len > 0 and constraint[0] == '.') {
        return host_len > constraint_len and ciEqual(constraint, constraint_len, host + host_len - constraint_len, constraint_len);
    }
    return ciEqual(constraint, constraint_len, host, host_len);
}
fn uriConstraintMatches(constraint: [*]const u8, constraint_len: usize, uri: [*]const u8, uri_len: usize) bool {
    var host_start: usize = 0;
    var i: usize = 0;
    while (i + 2 < uri_len) : (i += 1) {
        if (uri[i] == ':' and uri[i + 1] == '/' and uri[i + 2] == '/') {
            host_start = i + 3;
            break;
        }
    }
    var host_end = host_start;
    while (host_end < uri_len and uri[host_end] != '/' and uri[host_end] != ':' and uri[host_end] != '?' and uri[host_end] != '#') host_end += 1;
    var user_at: ?usize = null;
    var j = host_start;
    while (j < host_end) : (j += 1) {
        if (uri[j] == '@') user_at = j;
    }
    if (user_at) |at| host_start = at + 1;
    const host = uri + host_start;
    const host_len = host_end - host_start;
    if (constraint_len > 0 and constraint[0] == '.') {
        return host_len > constraint_len and ciEqual(constraint, constraint_len, host + host_len - constraint_len, constraint_len);
    }
    return ciEqual(constraint, constraint_len, host, host_len);
}
fn generalNameMatchesConstraint(base: Der, name_tag: u8, name: [*]const u8, name_len: usize, subject: *const Cert) bool {
    if (base.tag != name_tag) return false;
    return switch (name_tag) {
        0x81 => emailConstraintMatches(base.content, base.len, name, name_len),
        0x82 => dnsConstraintMatches(base.content, base.len, name, name_len),
        0x86 => uriConstraintMatches(base.content, base.len, name, name_len),
        0x87 => ipConstraintMatches(base.content, base.len, name, name_len),
        0xa4 => blk: {
            var inner: [1]Der = undefined;
            const count = derChildren(base.content, base.len, &inner, 1) orelse break :blk false;
            if (count != 1 or inner[0].tag != 0x30) break :blk false;
            var subject_der: Der = undefined;
            if (!derParse(subject.subject, subject.subject_len, &subject_der)) break :blk false;
            if (inner[0].len > subject_der.len) break :blk false;
            break :blk c.memcmp(inner[0].content, subject_der.content, inner[0].len) == 0;
        },
        else => c.memcmp(base.content, name, @min(base.len, name_len)) == 0 and base.len == name_len,
    };
}
fn subtreeBase(subtree: Der) ?Der {
    if (subtree.tag != 0x30) return null;
    var parts: [3]Der = undefined;
    const count = derChildren(subtree.content, subtree.len, &parts, 3) orelse return null;
    if (count == 0) return null;
    for (1..count) |i| {
        if (parts[i].tag == 0x81) return null;
        if (parts[i].tag != 0x80) return null;
    }
    return parts[0];
}
fn checkNameConstraints(issuer: *const Cert, subject: *const Cert) bool {
    if (!issuer.has_nc) return true;
    var names: [512]Der = undefined;
    var name_count: usize = 0;
    if (subject.has_san) {
        name_count = derChildren(subject.san, subject.san_len, &names, 512) orelse return false;
    }
    const lists = [_]struct { data: [*]const u8, len: usize, permitted: bool }{
        .{ .data = issuer.nc_permitted, .len = issuer.nc_permitted_len, .permitted = true },
        .{ .data = issuer.nc_excluded, .len = issuer.nc_excluded_len, .permitted = false },
    };
    for (lists) |list| {
        if (list.len == 0) continue;
        var subtrees: [512]Der = undefined;
        const subtree_count = derChildren(list.data, list.len, &subtrees, 512) orelse return false;
        if (list.permitted) {
            for (0..name_count) |ni| {
                var type_present = false;
                var matched = false;
                for (0..subtree_count) |si| {
                    const base = subtreeBase(subtrees[si]) orelse return false;
                    if (base.tag != names[ni].tag) continue;
                    type_present = true;
                    if (generalNameMatchesConstraint(base, names[ni].tag, names[ni].content, names[ni].len, subject)) matched = true;
                }
                if (type_present and !matched) return false;
            }
            if (name_count == 0) {
                if (subject.cn) |cn| {
                    var type_present = false;
                    var matched = false;
                    for (0..subtree_count) |si| {
                        const base = subtreeBase(subtrees[si]) orelse return false;
                        if (base.tag != 0x82) continue;
                        type_present = true;
                        if (dnsConstraintMatches(base.content, base.len, cn, subject.cn_len)) matched = true;
                    }
                    if (type_present and !matched) return false;
                }
            }
            var dir_present = false;
            var dir_matched = false;
            for (0..subtree_count) |si| {
                const base = subtreeBase(subtrees[si]) orelse return false;
                if (base.tag != 0xa4) continue;
                dir_present = true;
                if (generalNameMatchesConstraint(base, 0xa4, subject.subject, subject.subject_len, subject)) dir_matched = true;
            }
            if (dir_present and !dir_matched) return false;
        } else {
            for (0..name_count) |ni| {
                for (0..subtree_count) |si| {
                    const base = subtreeBase(subtrees[si]) orelse return false;
                    if (generalNameMatchesConstraint(base, names[ni].tag, names[ni].content, names[ni].len, subject)) return false;
                }
            }
            if (name_count == 0) {
                if (subject.cn) |cn| {
                    for (0..subtree_count) |si| {
                        const base = subtreeBase(subtrees[si]) orelse return false;
                        if (base.tag == 0x82 and dnsConstraintMatches(base.content, base.len, cn, subject.cn_len)) return false;
                    }
                }
            }
            for (0..subtree_count) |si| {
                const base = subtreeBase(subtrees[si]) orelse return false;
                if (base.tag == 0xa4 and generalNameMatchesConstraint(base, 0xa4, subject.subject, subject.subject_len, subject)) return false;
            }
        }
    }
    return true;
}
fn checkPathConstraints(anchor: *const Cert, path: [*]const *const Cert, path_len: usize, leaf: *const Cert) bool {
    if (!checkNameConstraints(anchor, leaf)) return false;
    for (0..path_len) |i| {
        if (!checkNameConstraints(anchor, path[i])) return false;
    }
    for (0..path_len) |k| {
        if (!checkNameConstraints(path[k], leaf)) return false;
        for (0..k) |i| {
            if (!checkNameConstraints(path[k], path[i])) return false;
        }
    }
    return true;
}
fn chainBuild(ctx: *ChainCtx, current: *const Cert, intermediates_below: usize, visited: u32, depth: usize, path: [*]*const Cert, path_len: usize) bool {
    if (depth > 10) return false;
    for (0..ctx.anchor_len) |i| {
        const anchor = &ctx.anchors[i];
        if (!nameEq(anchor, current.issuer, current.issuer_len)) continue;
        if (!issuerUsable(anchor, true, intermediates_below, ctx.now)) continue;
        if (verifyCertSignature(anchor, current) and checkPathConstraints(anchor, path, path_len, &ctx.chain[0])) return true;
    }
    for (1..ctx.chain_len) |i| {
        if (visited & (@as(u32, 1) << @intCast(i)) != 0) continue;
        const issuer = &ctx.chain[i];
        if (!nameEq(issuer, current.issuer, current.issuer_len)) continue;
        if (!issuerUsable(issuer, false, intermediates_below, ctx.now)) continue;
        if (!verifyCertSignature(issuer, current)) continue;
        path[path_len] = issuer;
        if (chainBuild(ctx, issuer, intermediates_below + 1, visited | (@as(u32, 1) << @intCast(i)), depth + 1, path, path_len + 1)) return true;
    }
    return false;
}
pub fn verifyChainCerts(chain: [*]Cert, chain_len: usize, anchors: [*]Cert, anchor_len: usize, hostname: ?[*]const u8, hostname_len: usize, now: i64, err: ?[*]u8, errcap: usize) c_int {
    if (chain_len == 0 or anchor_len == 0 or chain_len > 16) {
        setErrMsg(err, errcap, "no certificate chain or trust anchor");
        return ERR_CERT;
    }
    const leaf = &chain[0];
    if (!certTimeValid(leaf, now)) {
        setErrMsg(err, errcap, if (now < leaf.not_before) "certificate is not yet valid" else "certificate has expired");
        return ERR_CERT;
    }
    if (leaf.has_eku and !leaf.eku_server) {
        setErrMsg(err, errcap, "certificate is not valid for server authentication");
        return ERR_CERT;
    }
    if (leaf.has_ku and (leaf.ku_byte0 & 0x80) == 0) {
        setErrMsg(err, errcap, "certificate key usage does not allow digital signature");
        return ERR_CERT;
    }
    if (hostname) |host| {
        if (hostname_len == 0 or !verifyHostname(leaf, host, hostname_len)) {
            setErrMsg(err, errcap, "certificate hostname mismatch");
            return ERR_CERT;
        }
    }
    for (0..anchor_len) |i| {
        if (anchors[i].raw_len == leaf.raw_len and c.memcmp(anchors[i].raw, leaf.raw, leaf.raw_len) == 0) return abi.OK;
    }
    var ctx = ChainCtx{ .chain = chain, .chain_len = chain_len, .anchors = anchors, .anchor_len = anchor_len, .now = now };
    var path: [16]*const Cert = undefined;
    if (!chainBuild(&ctx, leaf, 0, 1, 0, &path, 0)) {
        setErrMsg(err, errcap, "certificate chain verification failed");
        return ERR_CERT;
    }
    return abi.OK;
}
fn countDerList(data: [*]const u8, len: usize, max: usize) ?usize {
    var pos: usize = 0;
    var count: usize = 0;
    while (pos < len) {
        if (count >= max) return null;
        var der: Der = undefined;
        if (!derParse(data + pos, len - pos, &der)) return null;
        pos += der.total;
        count += 1;
    }
    if (count == 0) return null;
    return count;
}
fn allocAnchors(data: [*]const u8, len: usize, certs: *?[*]Cert, count: *usize) bool {
    const n = countDerList(data, len, MAX_ANCHORS) orelse return false;
    const raw = c.malloc(n * @sizeOf(Cert)) orelse return false;
    const parsed: [*]Cert = @ptrCast(@alignCast(raw));
    count.* = parseDerList(data, len, parsed, n) orelse {
        c.free(raw);
        return false;
    };
    certs.* = parsed;
    return true;
}
fn parseDerList(data: [*]const u8, len: usize, certs: [*]Cert, max: usize) ?usize {
    var pos: usize = 0;
    var count: usize = 0;
    while (pos < len) {
        if (count >= max) return null;
        var der: Der = undefined;
        if (!derParse(data + pos, len - pos, &der)) return null;
        if (!parseCert(data + pos, der.total, &certs[count])) return null;
        pos += der.total;
        count += 1;
    }
    if (count == 0) return null;
    return count;
}
fn base64Val(ch: u8) ?u8 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '+') return 62;
    if (ch == '/') return 63;
    return null;
}
fn pemDecodeAll(data: [*]const u8, len: usize, out_ptr: *?[*]u8, out_len: *usize, out_cap: *usize) bool {
    const begin = "-----BEGIN CERTIFICATE-----";
    const endmark = "-----END CERTIFICATE-----";
    var pos: usize = 0;
    var found: usize = 0;
    while (pos < len) {
        var start: ?usize = null;
        var i = pos;
        while (i + begin.len <= len) : (i += 1) {
            if (c.memcmp(data + i, begin.ptr, begin.len) == 0) {
                start = i + begin.len;
                break;
            }
        }
        const body_start = start orelse break;
        var body_end: ?usize = null;
        i = body_start;
        while (i + endmark.len <= len) : (i += 1) {
            if (c.memcmp(data + i, endmark.ptr, endmark.len) == 0) {
                body_end = i;
                break;
            }
        }
        const bend = body_end orelse return false;
        var acc: u32 = 0;
        var accbits: u32 = 0;
        var j = body_start;
        while (j < bend) : (j += 1) {
            const ch = data[j];
            if (ch == '\n' or ch == '\r' or ch == ' ' or ch == '\t') continue;
            if (ch == '=') break;
            const v = base64Val(ch) orelse return false;
            acc = (acc << 6) | v;
            accbits += 6;
            if (accbits >= 8) {
                accbits -= 8;
                const byte: u8 = @truncate(acc >> @intCast(accbits));
                if (!appendBuf(out_ptr, out_len, out_cap, @ptrCast(&byte), 1)) return false;
            }
        }
        found += 1;
        pos = bend + endmark.len;
    }
    return found > 0;
}

pub const Conn = struct {
    fd: Sock,
    suite: u16,
    hash_alg: u8,
    aead_kind: u8,
    key_len: usize,
    send_key: [32]u8,
    send_iv: [16]u8,
    send_seq: u64,
    have_send_keys: bool,
    recv_key: [32]u8,
    recv_iv: [16]u8,
    recv_seq: u64,
    have_recv_keys: bool,
    client_app_secret: [64]u8,
    server_app_secret: [64]u8,
    transcript: ?[*]u8,
    transcript_len: usize,
    transcript_cap: usize,
    hs_stream: ?[*]u8,
    hs_len: usize,
    hs_cap: usize,
    app_buf: ?[*]u8,
    app_pos: usize,
    app_len: usize,
    app_cap: usize,
    alpn: [64]u8,
    alpn_len: usize,
    peer_name: [256]u8,
    peer_name_len: usize,
    eof: bool,
    close_sent: bool,
    handshake_done: bool,
    version: u16,
    record_version: u16,
    resumed: bool,
    ocsp_status: c_int,
    hostname_buf: [256]u8,
    hostname_len: usize,
    resumption_secret: [64]u8,
    have_resumption_secret: bool,
    master_secret12: [48]u8,
    have_master12: bool,
    session_id12: [32]u8,
    session_id12_len: usize,
    client_random: [32]u8,
    server_random: [32]u8,
    send_mac_key: [48]u8,
    recv_mac_key: [48]u8,
    mac_key_len: usize,
    mac_hash_alg: u8,
    cipher_is_cbc: bool,
    explicit_iv: bool,
    expect_ccs: bool,
    encrypt_then_mac: bool,
    ech_state: u8 = 0,
    ech_grease: bool = false,
    early_data_accepted: bool = false,
    ech_retry_configs: ?[*]u8 = null,
    ech_retry_configs_len: usize = 0,
    quic_peer_tp: ?[*]u8 = null,
    quic_peer_tp_len: usize = 0,
    is_server: bool = false,
    handshake_deadline_ms: i64 = 0,
    rx_header: [5]u8 = @splat(0),
    rx_header_len: usize = 0,
    rx_payload: ?[*]u8 = null,
    rx_payload_cap: usize = 0,
    rx_payload_len: usize = 0,
    rx_payload_want: usize = 0,
    rx_header_done: bool = false,
    rx_broken: bool = false,
    key_updates: u32 = 0,
    tickets_received: u32 = 0,
};
fn suiteParams(suite: u16, hash_alg: *u8, aead_kind: *u8, key_len: *usize) bool {
    switch (suite) {
        0x1301 => {
            hash_alg.* = crypto.HASH_SHA256;
            aead_kind.* = crypto.AEAD_AES128_GCM;
            key_len.* = 16;
        },
        0x1302 => {
            hash_alg.* = crypto.HASH_SHA384;
            aead_kind.* = crypto.AEAD_AES256_GCM;
            key_len.* = 32;
        },
        0x1303 => {
            hash_alg.* = crypto.HASH_SHA256;
            aead_kind.* = crypto.AEAD_CHACHA20_POLY1305;
            key_len.* = 32;
        },
        else => return false,
    }
    return true;
}
fn writeAll(fd: Sock, data: [*]const u8, len: usize) bool {
    var done: usize = 0;
    var timeouts: usize = 0;
    const flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0;
    while (done < len) {
        const r = send(fd, data + done, @min(len - done, 1 << 30), flags);
        if (r > 0) {
            done += @intCast(r);
            timeouts = 0;
        } else if (r < 0 and isInterrupted()) {
            continue;
        } else if (r < 0 and isRecvTimeout() and timeouts < 3) {
            timeouts += 1;
            continue;
        } else {
            return false;
        }
    }
    return true;
}
fn readExact(fd: Sock, data: [*]u8, len: usize) c_int {
    return readExactDeadline(fd, data, len, 0);
}
fn readExactDeadline(fd: Sock, data: [*]u8, len: usize, deadline_ms: i64) c_int {
    var done: usize = 0;
    while (done < len) {
        if (deadline_ms != 0) {
            const left = deadline_ms - nowMonoMs();
            if (left <= 0) return -1;
            setSocketTimeout(fd, @intCast(@min(left, 15000)));
        }
        const r = recv(fd, data + done, @min(len - done, 1 << 30), 0);
        if (r > 0) {
            done += @intCast(r);
        } else if (r == 0) {
            return if (done == 0) 0 else -1;
        } else if (isInterrupted()) {
            continue;
        } else {
            return -1;
        }
    }
    return 1;
}
fn isRecvTimeout() bool {
    const e = errnoValue();
    if (builtin.os.tag == .windows) return e == 10060 or e == 10035;
    if (os_is_apple or os_is_bsd) return e == 35;
    if (os_tag == .illumos) return e == 11 or e == 35;
    return e == 11;
}
fn fillExact(conn: *Conn, data: [*]u8, len: usize, have: *usize) c_int {
    while (have.* < len) {
        if (conn.handshake_deadline_ms != 0) {
            const left = conn.handshake_deadline_ms - nowMonoMs();
            if (left <= 0) return -1;
            setSocketTimeout(conn.fd, @intCast(@min(left, 15000)));
        }
        const r = recv(conn.fd, data + have.*, @min(len - have.*, 1 << 30), 0);
        if (r > 0) {
            have.* += @intCast(r);
        } else if (r == 0) {
            return if (have.* == 0) 0 else -1;
        } else if (isInterrupted()) {
            continue;
        } else if (isRecvTimeout() and conn.handshake_deadline_ms == 0) {
            return -2;
        } else if (isRecvTimeout() and nowMonoMs() < conn.handshake_deadline_ms) {
            continue;
        } else {
            return -1;
        }
    }
    return 1;
}
fn recordNonce(iv: [*]const u8, seq: u64, out: *[12]u8) void {
    _ = c.memcpy(out, iv, 12);
    var i: usize = 0;
    while (i < 8) : (i += 1) {
        out[11 - i] ^= @truncate(seq >> @intCast(i * 8));
    }
}
pub fn recordSeal(kind: u8, key: [*]const u8, iv: [*]const u8, seq: u64, content_type: u8, plain: [*]const u8, len: usize, out: [*]u8) usize {
    var iv_arr: [12]u8 = undefined;
    _ = c.memcpy(&iv_arr, iv, 12);
    var nonce: [12]u8 = undefined;
    recordNonce(&iv_arr, seq, &nonce);
    const inner_len = len + 1;
    const total = 5 + inner_len + 16;
    out[0] = 23;
    out[1] = 0x03;
    out[2] = 0x03;
    out[3] = @truncate((inner_len + 16) >> 8);
    out[4] = @truncate(inner_len + 16);
    var inner: [16385]u8 = undefined;
    if (len > 0) _ = c.memcpy(&inner, plain, len);
    inner[len] = content_type;
    _ = crypto.aeadSeal(kind, key, &nonce, out, 5, &inner, inner_len, out + 5);
    crypto.secureZero(&inner, inner_len);
    return total;
}
pub fn recordOpen(kind: u8, key: [*]const u8, iv: [*]const u8, seq: u64, record: [*]const u8, record_len: usize, out: [*]u8, out_type: *u8) ?usize {
    if (record_len < 5 + 16 + 1) return null;
    if (record[0] != 23) return null;
    const payload_len = (@as(usize, record[3]) << 8) | record[4];
    if (payload_len + 5 != record_len) return null;
    if (payload_len > 16384 + 256) return null;
    var iv_arr: [12]u8 = undefined;
    _ = c.memcpy(&iv_arr, iv, 12);
    var nonce: [12]u8 = undefined;
    recordNonce(&iv_arr, seq, &nonce);
    var inner: [18944]u8 = undefined;
    if (!crypto.aeadOpen(kind, key, &nonce, record, 5, record + 5, payload_len, &inner)) return null;
    var inner_len = payload_len - 16;
    while (inner_len > 0 and inner[inner_len - 1] == 0) inner_len -= 1;
    if (inner_len == 0) return null;
    out_type.* = inner[inner_len - 1];
    const plain_len = inner_len - 1;
    if (plain_len > 0) _ = c.memcpy(out, &inner, plain_len);
    crypto.secureZero(&inner, payload_len - 16);
    return plain_len;
}
fn sendPlainRecord(conn: *Conn, content_type: u8, data: [*]const u8, len: usize) bool {
    if (conn.rx_broken) return false;
    var header: [5]u8 = .{ content_type, @truncate(conn.record_version >> 8), @truncate(conn.record_version), @truncate(len >> 8), @truncate(len) };
    if (!writeAll(conn.fd, &header, 5) or (len > 0 and !writeAll(conn.fd, data, len))) {
        conn.rx_broken = true;
        conn.eof = true;
        return false;
    }
    return true;
}
fn sendProtectedRecord(conn: *Conn, content_type: u8, data: [*]const u8, len: usize) bool {
    if (conn.rx_broken) return false;
    if (conn.version != 0 and conn.version < 0x0304) return sendProtectedRecord12(conn, content_type, data, len);
    var done: usize = 0;
    while (done < len or (len == 0 and done == 0)) {
        const chunk = @min(len - done, 16384);
        var record: [5 + 16384 + 1 + 16]u8 = undefined;
        const total = recordSeal(conn.aead_kind, &conn.send_key, &conn.send_iv, conn.send_seq, content_type, data + done, chunk, &record);
        conn.send_seq += 1;
        if (!writeAll(conn.fd, &record, total)) {
            conn.rx_broken = true;
            conn.eof = true;
            return false;
        }
        done += chunk;
        if (len == 0) break;
    }
    return true;
}
fn sendAlert(conn: *Conn, description: u8) void {
    const alert = [2]u8{ 2, description };
    if (conn.have_send_keys) {
        _ = sendProtectedRecord(conn, 21, &alert, 2);
    } else {
        _ = sendPlainRecord(conn, 21, &alert, 2);
    }
}
const RecordResult = struct {
    kind: u8,
    len: usize,
};
fn recvRecord(conn: *Conn, out: [*]u8, out_cap: usize) ?RecordResult {
    if (conn.rx_broken) return null;
    if (!conn.rx_header_done) {
        const hr = fillExact(conn, &conn.rx_header, 5, &conn.rx_header_len);
        if (hr == -2) return .{ .kind = 255, .len = 0 };
        if (hr == 0) {
            conn.eof = true;
            return .{ .kind = 0, .len = 0 };
        }
        if (hr < 0) {
            conn.rx_broken = true;
            return null;
        }
        const payload_len = (@as(usize, conn.rx_header[3]) << 8) | conn.rx_header[4];
        if (payload_len > 16384 + 2048 or conn.rx_header[1] != 0x03 or conn.rx_header[2] > 0x04) {
            conn.rx_broken = true;
            return null;
        }
        conn.rx_payload_want = payload_len;
        conn.rx_payload_len = 0;
        conn.rx_header_done = true;
        if (payload_len > 0 and !growBuf(&conn.rx_payload, &conn.rx_payload_cap, payload_len)) {
            conn.rx_broken = true;
            return null;
        }
    }
    const content_type = conn.rx_header[0];
    const payload_len = conn.rx_payload_want;
    if (payload_len > 0) {
        const pr = fillExact(conn, conn.rx_payload.?, payload_len, &conn.rx_payload_len);
        if (pr == -2) return .{ .kind = 255, .len = 0 };
        if (pr != 1) {
            conn.rx_broken = true;
            return null;
        }
    }
    const header = conn.rx_header;
    conn.rx_header_len = 0;
    conn.rx_payload_len = 0;
    conn.rx_payload_want = 0;
    conn.rx_header_done = false;
    const payload: [*]u8 = if (conn.rx_payload) |pl| pl else @ptrCast(@constCast(""));
    if (content_type == 20) {
        if (payload_len != 1 or payload[0] != 1) {
            conn.rx_broken = true;
            return null;
        }
        if (conn.expect_ccs) {
            conn.expect_ccs = false;
            conn.have_recv_keys = true;
            conn.recv_seq = 0;
        }
        return .{ .kind = 20, .len = 0 };
    }
    if (conn.have_recv_keys and conn.version != 0 and conn.version < 0x0304) {
        const result = recvProtectedRecord12(conn, content_type, &header, payload, payload_len, out, out_cap);
        if (result == null) conn.rx_broken = true;
        return result;
    }
    if (conn.have_recv_keys) {
        if (content_type != 23 or payload_len > out_cap + 17) {
            conn.rx_broken = true;
            return null;
        }
        var full: [5 + 18944]u8 = undefined;
        _ = c.memcpy(&full, &header, 5);
        if (payload_len > 0) _ = c.memcpy(full[5..].ptr, payload, payload_len);
        var inner_type: u8 = 0;
        const plain_len = recordOpen(conn.aead_kind, &conn.recv_key, &conn.recv_iv, conn.recv_seq, &full, 5 + payload_len, out, &inner_type) orelse {
            conn.rx_broken = true;
            return null;
        };
        conn.recv_seq += 1;
        if (plain_len > out_cap) {
            conn.rx_broken = true;
            return null;
        }
        return .{ .kind = inner_type, .len = plain_len };
    }
    if (payload_len > out_cap) {
        conn.rx_broken = true;
        return null;
    }
    if (payload_len > 0) _ = c.memcpy(out, payload, payload_len);
    return .{ .kind = content_type, .len = payload_len };
}
fn transcriptAppend(conn: *Conn, data: [*]const u8, len: usize) bool {
    if (conn.transcript_len + len > 1024 * 1024) return false;
    return appendBuf(&conn.transcript, &conn.transcript_len, &conn.transcript_cap, data, len);
}
fn transcriptHash(conn: *Conn, out: [*]u8) void {
    var ctx = crypto.HashCtx.init(conn.hash_alg);
    if (conn.transcript_len > 0) ctx.update(conn.transcript.?, conn.transcript_len);
    ctx.final(out);
}
fn deriveTrafficKeys(conn: *Conn, secret: [*]const u8, key_out: [*]u8, iv_out: [*]u8) bool {
    if (!crypto.hkdfExpandLabel(conn.hash_alg, secret, "key", @ptrCast(&[_]u8{0}), 0, key_out, conn.key_len)) return false;
    if (!crypto.hkdfExpandLabel(conn.hash_alg, secret, "iv", @ptrCast(&[_]u8{0}), 0, iv_out, 12)) return false;
    return true;
}
fn finishedVerifyData(alg: u8, traffic_secret: [*]const u8, transcript_hash: [*]const u8, out: [*]u8) bool {
    var finished_key: [64]u8 = undefined;
    const hlen = crypto.hashLen(alg);
    if (!crypto.hkdfExpandLabel(alg, traffic_secret, "finished", @ptrCast(&[_]u8{0}), 0, &finished_key, hlen)) return false;
    crypto.hmacOnce(alg, &finished_key, hlen, transcript_hash, hlen, out);
    crypto.secureZero(&finished_key, 64);
    return true;
}
const KeyExchange = struct {
    group: u16 = 0,
    priv: [2432]u8 = @splat(0),
    priv_len: usize = 0,
    pubkey: [1216]u8 = @splat(0),
    pubkey_len: usize = 0,
};
fn generateKeyExchange(group: u16, kx: *KeyExchange) bool {
    kx.group = group;
    if (group == GROUP_X25519_MLKEM768) {
        kx.priv_len = 2432;
        kx.pubkey_len = 1216;
        if (!crypto.mlkem768Keygen(&kx.pubkey, &kx.priv)) return false;
        if (!crypto.randomBytes(kx.priv[2400..].ptr, 32)) return false;
        return crypto.x25519Base(kx.priv[2400..].ptr, kx.pubkey[1184..].ptr);
    }
    if (group == 0x001d) {
        kx.priv_len = 32;
        kx.pubkey_len = 32;
        if (!crypto.randomBytes(&kx.priv, 32)) return false;
        return crypto.x25519Base(&kx.priv, &kx.pubkey);
    }
    if (group == 0x001e) {
        kx.priv_len = 56;
        kx.pubkey_len = 56;
        if (!crypto.randomBytes(&kx.priv, 56)) return false;
        return crypto.x448Base(&kx.priv, &kx.pubkey);
    }
    const curve_id: u8 = switch (group) {
        0x0017 => crypto.CURVE_P256,
        0x0018 => crypto.CURVE_P384,
        0x0019 => crypto.CURVE_P521,
        else => return false,
    };
    const curve = crypto.getCurve(curve_id) orelse return false;
    kx.priv_len = curve.size;
    kx.pubkey_len = 1 + 2 * curve.size;
    return crypto.ecGenerate(curve_id, &kx.priv, &kx.pubkey);
}
fn computeSharedSecret(kx: *const KeyExchange, peer: [*]const u8, peer_len: usize, out: [*]u8, out_len: *usize) bool {
    if (kx.group == GROUP_X25519_MLKEM768) {
        if (peer_len != 1120) return false;
        out_len.* = 64;
        if (!crypto.mlkem768Decaps(&kx.priv, peer, out)) return false;
        return crypto.x25519(kx.priv[2400..].ptr, peer + 1088, out + 32);
    }
    if (kx.group == 0x001d) {
        if (peer_len != 32) return false;
        out_len.* = 32;
        return crypto.x25519(&kx.priv, peer, out);
    }
    if (kx.group == 0x001e) {
        if (peer_len != 56) return false;
        out_len.* = 56;
        return crypto.x448(&kx.priv, peer, out);
    }
    const curve_id: u8 = switch (kx.group) {
        0x0017 => crypto.CURVE_P256,
        0x0018 => crypto.CURVE_P384,
        0x0019 => crypto.CURVE_P521,
        else => return false,
    };
    const curve = crypto.getCurve(curve_id) orelse return false;
    out_len.* = curve.size;
    return crypto.ecdh(curve_id, &kx.priv, kx.priv_len, peer, peer_len, out);
}
fn serverHybridExchange(peer: [*]const u8, peer_len: usize, kx: *KeyExchange, shared: [*]u8, shared_len: *usize) bool {
    if (peer_len != 1216) return false;
    kx.group = GROUP_X25519_MLKEM768;
    kx.priv_len = 32;
    kx.pubkey_len = 1120;
    if (!crypto.mlkem768Encaps(peer, &kx.pubkey, shared)) return false;
    if (!crypto.randomBytes(&kx.priv, 32)) return false;
    if (!crypto.x25519Base(&kx.priv, kx.pubkey[1088..].ptr)) return false;
    shared_len.* = 64;
    return crypto.x25519(&kx.priv, peer + 1184, shared + 32);
}
fn putU16(buf: [*]u8, pos: *usize, v: u16) void {
    buf[pos.*] = @truncate(v >> 8);
    buf[pos.* + 1] = @truncate(v);
    pos.* += 2;
}
fn putBytes(buf: [*]u8, pos: *usize, data: [*]const u8, len: usize) void {
    if (len > 0) _ = c.memcpy(buf + pos.*, data, len);
    pos.* += len;
}
fn getU16(data: [*]const u8, pos: usize) u16 {
    return (@as(u16, data[pos]) << 8) | data[pos + 1];
}
const ChOptions = struct {
    hostname: ?[*]const u8,
    hostname_len: usize,
    alpn: ?[*]const u8,
    alpn_len: usize,
    kx: *const KeyExchange,
    kx2: ?*const KeyExchange = null,
    offer_mlkem: bool = true,
    cookie: ?[*]const u8,
    cookie_len: usize,
    session_id: [*]const u8,
    session_id_len: usize,
    offer_tls13: bool,
    offer_tls12: bool,
    psk_ticket: ?[*]const u8,
    psk_ticket_len: usize,
    psk_age: u32,
    psk_binder_len: usize,
    psk_hash_alg: u8,
    session_ticket12: ?[*]const u8,
    session_ticket12_len: usize,
    binder_offset: *usize,
    ech_inner: bool = false,
    ech_config_id: u8 = 0,
    ech_kdf_id: u16 = 0,
    ech_aead_id: u16 = 0,
    ech_enc: ?[*]const u8 = null,
    ech_payload_len: usize = 0,
    ech_payload_offset: ?*usize = null,
    ech_enc_len: usize = 0,
    quic_tp: ?[*]const u8 = null,
    quic_tp_len: usize = 0,
    early_data: bool = false,
    cert_compression: bool = true,
};
fn greaseEchSetup(opts: *ChOptions, enc: *[32]u8) bool {
    var sk: [32]u8 = undefined;
    defer crypto.secureZero(&sk, 32);
    if (!crypto.randomBytes(&sk, 32) or !crypto.x25519Base(&sk, enc)) return false;
    var rnd: [4]u8 = undefined;
    if (!crypto.randomBytes(&rnd, 4)) return false;
    opts.ech_config_id = rnd[0];
    opts.ech_kdf_id = 0x0001;
    opts.ech_aead_id = if (rnd[1] & 1 == 0) 0x0001 else 0x0003;
    opts.ech_enc = enc;
    opts.ech_enc_len = 32;
    opts.ech_payload_len = 144 + (@as(usize, rnd[2]) % 5) * 32 + (rnd[3] & 31);
    return true;
}
fn greaseEchFill(opts: *const ChOptions, ch: [*]u8, ch_len: usize, payload_offset: usize) bool {
    if (payload_offset == 0 or payload_offset + opts.ech_payload_len > ch_len) return false;
    return crypto.randomBytes(ch + payload_offset, opts.ech_payload_len);
}
fn alpnListContains(alpn: ?[*]const u8, alpn_len: usize, name: [*]const u8, name_len: usize) bool {
    const list = alpn orelse return false;
    var start: usize = 0;
    while (start <= alpn_len) {
        var end = start;
        while (end < alpn_len and list[end] != ',') end += 1;
        if (end - start == name_len and c.memcmp(list + start, name, name_len) == 0) return true;
        if (end >= alpn_len) break;
        start = end + 1;
    }
    return false;
}
fn buildClientHello(opts: *const ChOptions, random: *const [32]u8, out: [*]u8, out_len: *usize) bool {
    if (opts.session_id_len > 32) return false;
    if (opts.hostname_len > 253) return false;
    if (opts.hostname == null and opts.hostname_len > 0) return false;
    if (opts.alpn == null and opts.alpn_len > 0) return false;
    if (opts.cookie == null and opts.cookie_len > 0) return false;
    if (opts.psk_ticket == null and (opts.psk_ticket_len > 0 or opts.psk_binder_len > 0)) return false;
    if (opts.offer_tls12 and opts.session_ticket12 == null and opts.session_ticket12_len > 0) return false;
    if (opts.quic_tp == null and opts.quic_tp_len > 0) return false;
    if (!opts.ech_inner and opts.ech_enc == null and (opts.ech_enc_len > 0 or opts.ech_payload_len > 0)) return false;
    if (opts.kx.pubkey_len > 1216) return false;
    if (opts.kx2) |kx2| {
        if (kx2.pubkey_len > 1216) return false;
    }
    if (opts.offer_tls12 and opts.session_ticket12_len > 65535) return false;
    if (opts.quic_tp != null and opts.quic_tp_len > 65535) return false;
    if (opts.cookie != null and opts.cookie_len > 65533) return false;
    if (opts.offer_tls13 and 6 +| opts.kx.pubkey_len +| (if (opts.kx2) |kx2| 4 +| kx2.pubkey_len else 0) > 65535) return false;
    if (!opts.ech_inner and opts.ech_enc != null and 10 +| opts.ech_enc_len +| opts.ech_payload_len > 65535) return false;
    if (opts.psk_ticket != null and opts.offer_tls13 and 11 +| opts.psk_ticket_len +| opts.psk_binder_len > 65535) return false;
    const suites_est_len: usize = (if (opts.offer_tls13) @as(usize, 6) else 0) + (if (opts.offer_tls12) @as(usize, 40) else 0);
    if (suites_est_len == 0) return false;
    var estimate: usize = 45 + opts.session_id_len + suites_est_len;
    estimate += 9;
    estimate += if (opts.offer_mlkem) @as(usize, 18) else 16;
    estimate += 6 + 32 + 32;
    if (opts.offer_tls13 and opts.cert_compression) estimate += 11;
    estimate += 4 + 4;
    estimate += if (opts.offer_tls13 and opts.offer_tls12) @as(usize, 13) else if (opts.offer_tls13) 7 else 11;
    estimate += 6 + 5;
    if (opts.hostname != null and opts.hostname_len > 0 and !isIpLiteral(opts.hostname.?, opts.hostname_len)) estimate += 9 + opts.hostname_len;
    if (opts.alpn != null and opts.alpn_len > 0) {
        const list = opts.alpn.?;
        var encoded_len: usize = 0;
        var start: usize = 0;
        var valid = true;
        while (start <= opts.alpn_len) {
            var end = start;
            while (end < opts.alpn_len and list[end] != ',') end += 1;
            if (end == start or end - start > 255) valid = false;
            encoded_len +|= 1 + (end - start);
            if (end >= opts.alpn_len) break;
            start = end + 1;
        }
        if (valid and encoded_len <= 65533) estimate +|= 6 + encoded_len;
    }
    if (opts.offer_tls12) estimate +|= 4 +| opts.session_ticket12_len;
    if (opts.quic_tp != null) estimate +|= 4 +| opts.quic_tp_len;
    if (opts.cookie != null and opts.cookie_len > 0) estimate +|= 6 +| opts.cookie_len;
    if (opts.offer_tls13) {
        estimate +|= 10 +| opts.kx.pubkey_len;
        if (opts.kx2) |kx2| estimate +|= 4 +| kx2.pubkey_len;
    }
    if (opts.early_data and opts.offer_tls13) estimate += 4;
    if (opts.ech_inner) {
        estimate += 5;
    } else if (opts.ech_enc != null) {
        estimate +|= 14 +| opts.ech_enc_len +| opts.ech_payload_len;
    }
    if (opts.psk_ticket != null and opts.offer_tls13) estimate +|= 15 +| opts.psk_ticket_len +| opts.psk_binder_len;
    if (estimate > 16384) return false;
    var pos: usize = 0;
    out[pos] = 1;
    pos += 1;
    const len_pos = pos;
    pos += 3;
    putU16(out, &pos, 0x0303);
    putBytes(out, &pos, random, 32);
    out[pos] = @truncate(opts.session_id_len);
    pos += 1;
    putBytes(out, &pos, opts.session_id, opts.session_id_len);
    const suites_pos = pos;
    pos += 2;
    const suites_start = pos;
    if (opts.offer_tls13) {
        putU16(out, &pos, 0x1301);
        putU16(out, &pos, 0x1303);
        putU16(out, &pos, 0x1302);
    }
    if (opts.offer_tls12) {
        const suites12 = [20]u16{ 0xc02b, 0xc02f, 0xcca9, 0xcca8, 0xc02c, 0xc030, 0x009c, 0x009d, 0xc023, 0xc027, 0xc024, 0xc028, 0xc009, 0xc013, 0xc00a, 0xc014, 0x003c, 0x003d, 0x002f, 0x0035 };
        for (suites12) |suite| putU16(out, &pos, suite);
    }
    const suites_len = pos - suites_start;
    if (suites_len == 0) return false;
    out[suites_pos] = @truncate(suites_len >> 8);
    out[suites_pos + 1] = @truncate(suites_len);
    out[pos] = 1;
    pos += 1;
    out[pos] = 0;
    pos += 1;
    const ext_len_pos = pos;
    pos += 2;
    const ext_start = pos;
    if (opts.hostname != null and opts.hostname_len > 0 and opts.hostname_len <= 253 and !isIpLiteral(opts.hostname.?, opts.hostname_len)) {
        putU16(out, &pos, 0);
        putU16(out, &pos, @intCast(5 + opts.hostname_len));
        putU16(out, &pos, @intCast(3 + opts.hostname_len));
        out[pos] = 0;
        pos += 1;
        putU16(out, &pos, @intCast(opts.hostname_len));
        putBytes(out, &pos, opts.hostname.?, opts.hostname_len);
    }
    putU16(out, &pos, 5);
    putU16(out, &pos, 5);
    out[pos] = 1;
    pos += 1;
    putU16(out, &pos, 0);
    putU16(out, &pos, 0);
    putU16(out, &pos, 10);
    if (opts.offer_mlkem) {
        putU16(out, &pos, 14);
        putU16(out, &pos, 12);
        putU16(out, &pos, GROUP_X25519_MLKEM768);
    } else {
        putU16(out, &pos, 12);
        putU16(out, &pos, 10);
    }
    putU16(out, &pos, 0x001d);
    putU16(out, &pos, 0x0017);
    putU16(out, &pos, 0x0018);
    putU16(out, &pos, 0x0019);
    putU16(out, &pos, 0x001e);
    putU16(out, &pos, 11);
    putU16(out, &pos, 2);
    out[pos] = 1;
    pos += 1;
    out[pos] = 0;
    pos += 1;
    putU16(out, &pos, 13);
    const sig_algs = [13]u16{ 0x0403, 0x0807, 0x0503, 0x0603, 0x0804, 0x0805, 0x0806, 0x0401, 0x0501, 0x0601, 0x0203, 0x0201, 0x0301 };
    putU16(out, &pos, @intCast(2 + sig_algs.len * 2));
    putU16(out, &pos, @intCast(sig_algs.len * 2));
    for (sig_algs) |alg| putU16(out, &pos, alg);
    putU16(out, &pos, 50);
    putU16(out, &pos, @intCast(2 + sig_algs.len * 2));
    putU16(out, &pos, @intCast(sig_algs.len * 2));
    for (sig_algs) |alg| putU16(out, &pos, alg);
    if (opts.offer_tls13 and opts.cert_compression) {
        putU16(out, &pos, 27);
        putU16(out, &pos, 7);
        out[pos] = 6;
        pos += 1;
        putU16(out, &pos, 2);
        putU16(out, &pos, 3);
        putU16(out, &pos, 1);
    }
    if (opts.alpn != null and opts.alpn_len > 0) {
        const list = opts.alpn.?;
        var encoded_len: usize = 0;
        var start: usize = 0;
        var valid = true;
        while (start <= opts.alpn_len) {
            var end = start;
            while (end < opts.alpn_len and list[end] != ',') end += 1;
            if (end == start or end - start > 255) valid = false;
            encoded_len += 1 + (end - start);
            if (end >= opts.alpn_len) break;
            start = end + 1;
        }
        if (valid and encoded_len <= 65533) {
            putU16(out, &pos, 16);
            putU16(out, &pos, @intCast(2 + encoded_len));
            putU16(out, &pos, @intCast(encoded_len));
            start = 0;
            while (start <= opts.alpn_len) {
                var end = start;
                while (end < opts.alpn_len and list[end] != ',') end += 1;
                out[pos] = @truncate(end - start);
                pos += 1;
                putBytes(out, &pos, list + start, end - start);
                if (end >= opts.alpn_len) break;
                start = end + 1;
            }
        }
    }
    putU16(out, &pos, 22);
    putU16(out, &pos, 0);
    putU16(out, &pos, 23);
    putU16(out, &pos, 0);
    if (opts.offer_tls12) {
        putU16(out, &pos, 35);
        putU16(out, &pos, @intCast(opts.session_ticket12_len));
        if (opts.session_ticket12_len > 0) putBytes(out, &pos, opts.session_ticket12.?, opts.session_ticket12_len);
    }
    putU16(out, &pos, 43);
    if (opts.offer_tls13 and opts.offer_tls12) {
        putU16(out, &pos, 9);
        out[pos] = 8;
        pos += 1;
        putU16(out, &pos, 0x0304);
        putU16(out, &pos, 0x0303);
        putU16(out, &pos, 0x0302);
        putU16(out, &pos, 0x0301);
    } else if (opts.offer_tls13) {
        putU16(out, &pos, 3);
        out[pos] = 2;
        pos += 1;
        putU16(out, &pos, 0x0304);
    } else {
        putU16(out, &pos, 7);
        out[pos] = 6;
        pos += 1;
        putU16(out, &pos, 0x0303);
        putU16(out, &pos, 0x0302);
        putU16(out, &pos, 0x0301);
    }
    putU16(out, &pos, 45);
    putU16(out, &pos, 2);
    out[pos] = 1;
    pos += 1;
    out[pos] = 1;
    pos += 1;
    putU16(out, &pos, 65281);
    putU16(out, &pos, 1);
    out[pos] = 0;
    pos += 1;
    if (opts.quic_tp != null) {
        putU16(out, &pos, 57);
        putU16(out, &pos, @intCast(opts.quic_tp_len));
        if (opts.quic_tp_len > 0) putBytes(out, &pos, opts.quic_tp.?, opts.quic_tp_len);
    }
    if (opts.cookie != null and opts.cookie_len > 0) {
        putU16(out, &pos, 44);
        putU16(out, &pos, @intCast(2 + opts.cookie_len));
        putU16(out, &pos, @intCast(opts.cookie_len));
        putBytes(out, &pos, opts.cookie.?, opts.cookie_len);
    }
    if (opts.offer_tls13) {
        const kx2_len: usize = if (opts.kx2) |kx2| 4 + kx2.pubkey_len else 0;
        putU16(out, &pos, 51);
        putU16(out, &pos, @intCast(2 + 4 + opts.kx.pubkey_len + kx2_len));
        putU16(out, &pos, @intCast(4 + opts.kx.pubkey_len + kx2_len));
        putU16(out, &pos, opts.kx.group);
        putU16(out, &pos, @intCast(opts.kx.pubkey_len));
        putBytes(out, &pos, &opts.kx.pubkey, opts.kx.pubkey_len);
        if (opts.kx2) |kx2| {
            putU16(out, &pos, kx2.group);
            putU16(out, &pos, @intCast(kx2.pubkey_len));
            putBytes(out, &pos, &kx2.pubkey, kx2.pubkey_len);
        }
    }
    if (opts.early_data and opts.offer_tls13) {
        putU16(out, &pos, 42);
        putU16(out, &pos, 0);
    }
    if (opts.ech_inner) {
        putU16(out, &pos, 65037);
        putU16(out, &pos, 1);
        out[pos] = 1;
        pos += 1;
    } else if (opts.ech_enc != null) {
        putU16(out, &pos, 65037);
        putU16(out, &pos, @intCast(1 + 2 + 2 + 1 + 2 + opts.ech_enc_len + 2 + opts.ech_payload_len));
        out[pos] = 0;
        pos += 1;
        putU16(out, &pos, opts.ech_kdf_id);
        putU16(out, &pos, opts.ech_aead_id);
        out[pos] = opts.ech_config_id;
        pos += 1;
        putU16(out, &pos, @intCast(opts.ech_enc_len));
        if (opts.ech_enc_len > 0) putBytes(out, &pos, opts.ech_enc.?, opts.ech_enc_len);
        putU16(out, &pos, @intCast(opts.ech_payload_len));
        if (opts.ech_payload_offset) |off| off.* = pos;
        for (0..opts.ech_payload_len) |i| out[pos + i] = 0;
        pos += opts.ech_payload_len;
    }
    opts.binder_offset.* = 0;
    if (opts.psk_ticket != null and opts.offer_tls13) {
        putU16(out, &pos, 41);
        const ext_data_len = 2 + 2 + opts.psk_ticket_len + 4 + 2 + 1 + opts.psk_binder_len;
        putU16(out, &pos, @intCast(ext_data_len));
        putU16(out, &pos, @intCast(2 + opts.psk_ticket_len + 4));
        putU16(out, &pos, @intCast(opts.psk_ticket_len));
        putBytes(out, &pos, opts.psk_ticket.?, opts.psk_ticket_len);
        out[pos] = @truncate(opts.psk_age >> 24);
        out[pos + 1] = @truncate(opts.psk_age >> 16);
        out[pos + 2] = @truncate(opts.psk_age >> 8);
        out[pos + 3] = @truncate(opts.psk_age);
        pos += 4;
        putU16(out, &pos, @intCast(1 + opts.psk_binder_len));
        out[pos] = @truncate(opts.psk_binder_len);
        pos += 1;
        opts.binder_offset.* = pos;
        for (0..opts.psk_binder_len) |i| out[pos + i] = 0;
        pos += opts.psk_binder_len;
    }
    const ext_len = pos - ext_start;
    out[ext_len_pos] = @truncate(ext_len >> 8);
    out[ext_len_pos + 1] = @truncate(ext_len);
    const body_len = pos - 4;
    out[len_pos] = @truncate(body_len >> 16);
    out[len_pos + 1] = @truncate(body_len >> 8);
    out[len_pos + 2] = @truncate(body_len);
    out_len.* = pos;
    return pos <= 16384;
}
const ServerHelloInfo = struct {
    suite: u16,
    group: u16,
    peer_key: [1120]u8,
    peer_key_len: usize,
    is_hrr: bool,
    cookie: [1024]u8,
    cookie_len: usize,
    has_cookie: bool,
    selected_psk: bool,
    server_random: [32]u8,
    ech_hrr_signal: [8]u8,
    ech_hrr_signal_offset: usize,
    has_ech_hrr_signal: bool,
};
fn parseServerHello(data: [*]const u8, len: usize, session_id: [*]const u8, session_id_len: usize, info: *ServerHelloInfo) bool {
    if (len < 4 + 2 + 32 + 1 + 2 + 1 + 2) return false;
    if (data[0] != 2) return false;
    const body_len = (@as(usize, data[1]) << 16) | (@as(usize, data[2]) << 8) | data[3];
    if (body_len + 4 != len) return false;
    var pos: usize = 4;
    if (getU16(data, pos) != 0x0303) return false;
    pos += 2;
    const hrr_random = "\xcf\x21\xad\x74\xe5\x9a\x61\x11\xbe\x1d\x8c\x02\x1e\x65\xb8\x91\xc2\xa2\x11\x16\x7a\xbb\x8c\x5e\x07\x9e\x09\xe2\xc8\xa8\x33\x9c";
    info.is_hrr = c.memcmp(data + pos, hrr_random.ptr, 32) == 0;
    _ = c.memcpy(&info.server_random, data + pos, 32);
    pos += 32;
    const sid_len = data[pos];
    pos += 1;
    if (pos + sid_len + 2 + 1 + 2 > len) return false;
    if (sid_len != session_id_len or (sid_len > 0 and c.memcmp(data + pos, session_id, sid_len) != 0)) return false;
    pos += sid_len;
    info.suite = getU16(data, pos);
    pos += 2;
    var hash_alg: u8 = 0;
    var aead_kind: u8 = 0;
    var key_len: usize = 0;
    if (!suiteParams(info.suite, &hash_alg, &aead_kind, &key_len)) return false;
    if (data[pos] != 0) return false;
    pos += 1;
    const ext_len = getU16(data, pos);
    pos += 2;
    if (pos + ext_len != len) return false;
    const ext_end = pos + ext_len;
    var seen_versions = false;
    var seen_key_share = false;
    info.group = 0;
    info.peer_key_len = 0;
    info.cookie_len = 0;
    info.has_cookie = false;
    info.selected_psk = false;
    info.has_ech_hrr_signal = false;
    info.ech_hrr_signal_offset = 0;
    while (pos + 4 <= ext_end) {
        const ext_type = getU16(data, pos);
        const ext_data_len = getU16(data, pos + 2);
        pos += 4;
        if (pos + ext_data_len > ext_end) return false;
        const ext = data + pos;
        if (ext_type == 43) {
            if (seen_versions or ext_data_len != 2 or getU16(ext, 0) != 0x0304) return false;
            seen_versions = true;
        } else if (ext_type == 51) {
            if (seen_key_share) return false;
            seen_key_share = true;
            if (info.is_hrr) {
                if (ext_data_len != 2) return false;
                info.group = getU16(ext, 0);
            } else {
                if (ext_data_len < 4) return false;
                info.group = getU16(ext, 0);
                const klen = getU16(ext, 2);
                if (4 + klen != ext_data_len or klen > 1120) return false;
                _ = c.memcpy(&info.peer_key, ext + 4, klen);
                info.peer_key_len = klen;
            }
        } else if (ext_type == 44) {
            if (!info.is_hrr or ext_data_len < 2) return false;
            const clen = getU16(ext, 0);
            if (2 + clen != ext_data_len or clen > 1024) return false;
            _ = c.memcpy(&info.cookie, ext + 2, clen);
            info.cookie_len = clen;
            info.has_cookie = true;
        } else if (ext_type == 41) {
            if (info.is_hrr or ext_data_len != 2 or getU16(ext, 0) != 0) return false;
            info.selected_psk = true;
        } else if (ext_type == 65037) {
            if (!info.is_hrr or ext_data_len != 8 or info.has_ech_hrr_signal) return false;
            _ = c.memcpy(&info.ech_hrr_signal, ext, 8);
            info.ech_hrr_signal_offset = pos;
            info.has_ech_hrr_signal = true;
        } else if (ext_type == 10 or ext_type == 13 or ext_type == 16 or ext_type == 0 or ext_type == 45) {
            return false;
        }
        pos += ext_data_len;
    }
    if (pos != ext_end) return false;
    if (!seen_versions or !seen_key_share) return false;
    if (info.group != GROUP_X25519_MLKEM768 and info.group != 0x001d and info.group != 0x0017 and info.group != 0x0018 and info.group != 0x0019 and info.group != 0x001e) return false;
    return true;
}
fn readHandshakeMessage(conn: *Conn, out_ptr: *?[*]u8, out_len: *usize, out_cap: *usize) bool {
    var idle_records: usize = 0;
    while (true) {
        if (conn.hs_len >= 4) {
            const msg_len = (@as(usize, conn.hs_stream.?[1]) << 16) | (@as(usize, conn.hs_stream.?[2]) << 8) | conn.hs_stream.?[3];
            if (msg_len > 512 * 1024) return false;
            if (conn.hs_len >= 4 + msg_len) {
                const total = 4 + msg_len;
                if (!growBuf(out_ptr, out_cap, total)) return false;
                _ = c.memcpy(out_ptr.*.?, conn.hs_stream.?, total);
                out_len.* = total;
                const remaining = conn.hs_len - total;
                if (remaining > 0) _ = c.memmove(conn.hs_stream.?, conn.hs_stream.? + total, remaining);
                conn.hs_len = remaining;
                return true;
            }
        }
        var plain: [18944]u8 = undefined;
        const result = recvRecord(conn, &plain, 18944) orelse return false;
        if (result.kind == 255) {
            if (conn.handshake_deadline_ms == 0) return false;
            if (nowMonoMs() >= conn.handshake_deadline_ms) return false;
            continue;
        }
        if (result.kind == 20 or (result.kind == 22 and result.len == 0)) {
            idle_records += 1;
            if (idle_records > 1024) return false;
            continue;
        }
        if (result.kind == 0) return false;
        if (result.kind == 21) {
            if (result.len >= 2 and plain[1] == 0) conn.eof = true;
            return false;
        }
        if (result.kind != 22) return false;
        if (!appendBuf(&conn.hs_stream, &conn.hs_len, &conn.hs_cap, &plain, result.len)) return false;
        if (conn.hs_len > 1024 * 1024) return false;
    }
}
fn parseEncryptedExtensions(conn: *Conn, data: [*]const u8, len: usize, offered_alpn: ?[*]const u8, offered_alpn_len: usize) bool {
    if (len < 6 or data[0] != 8) return false;
    const ext_len = getU16(data, 4);
    if (6 + ext_len != len) return false;
    var pos: usize = 6;
    const end = len;
    while (pos + 4 <= end) {
        const ext_type = getU16(data, pos);
        const ext_data_len = getU16(data, pos + 2);
        pos += 4;
        if (pos + ext_data_len > end) return false;
        const ext = data + pos;
        if (ext_type == 16) {
            if (ext_data_len < 3) return false;
            const list_len = getU16(ext, 0);
            if (2 + list_len != ext_data_len or list_len < 1) return false;
            const name_len = ext[2];
            if (3 + name_len != ext_data_len or name_len > 63) return false;
            if (!alpnListContains(offered_alpn, offered_alpn_len, ext + 3, name_len)) return false;
            _ = c.memcpy(&conn.alpn, ext + 3, name_len);
            conn.alpn[name_len] = 0;
            conn.alpn_len = name_len;
        } else if (ext_type == 0) {
            if (ext_data_len != 0) return false;
        } else if (ext_type == 10) {
            if (ext_data_len < 4 or ext_data_len % 2 != 0) return false;
            if (getU16(ext, 0) != ext_data_len - 2) return false;
        } else if (ext_type == 5) {
            if (ext_data_len != 0) return false;
        } else if (ext_type == 42) {
            if (ext_data_len != 0) return false;
            conn.early_data_accepted = true;
        } else if (ext_type == 65037) {
            if (conn.ech_grease) {
                pos += ext_data_len;
                continue;
            }
            if (conn.ech_state == 1) return false;
            if (ext_data_len < 2 or getU16(ext, 0) + 2 != ext_data_len) return false;
            c.free(conn.ech_retry_configs);
            conn.ech_retry_configs = abi.allocBytes(ext_data_len) orelse return false;
            _ = c.memcpy(conn.ech_retry_configs.?, ext, ext_data_len);
            conn.ech_retry_configs_len = ext_data_len;
        } else if (ext_type == 57) {
            c.free(conn.quic_peer_tp);
            conn.quic_peer_tp = abi.allocBytes(@max(ext_data_len, 1)) orelse return false;
            if (ext_data_len > 0) _ = c.memcpy(conn.quic_peer_tp.?, ext, ext_data_len);
            conn.quic_peer_tp_len = ext_data_len;
        } else if (ext_type == 13 or ext_type == 43 or ext_type == 51 or ext_type == 45 or ext_type == 44) {
            return false;
        }
        pos += ext_data_len;
    }
    return pos == end;
}
fn verifyCertificateVerify(leaf: *const Cert, data: [*]const u8, len: usize, transcript_hash: [*]const u8, hash_alg: u8) bool {
    if (len < 4 + 2 + 2 or data[0] != 15) return false;
    const scheme = getU16(data, 4);
    const sig_len = getU16(data, 6);
    if (8 + sig_len != len) return false;
    const sig = data + 8;
    var sig_hash_alg: u8 = 0;
    var context: []const u8 = "TLS 1.3, server CertificateVerify";
    _ = &context;
    switch (scheme) {
        0x0403 => sig_hash_alg = crypto.HASH_SHA256,
        0x0503 => sig_hash_alg = crypto.HASH_SHA384,
        0x0603 => sig_hash_alg = crypto.HASH_SHA512,
        0x0804 => sig_hash_alg = crypto.HASH_SHA256,
        0x0805 => sig_hash_alg = crypto.HASH_SHA384,
        0x0806 => sig_hash_alg = crypto.HASH_SHA512,
        0x0807 => sig_hash_alg = crypto.HASH_SHA512,
        else => return false,
    }
    var input: [64 + 33 + 1 + 64]u8 = undefined;
    for (0..64) |i| input[i] = ' ';
    _ = c.memcpy(input[64..].ptr, context.ptr, context.len);
    var pos = 64 + context.len;
    input[pos] = 0;
    pos += 1;
    const th_len = crypto.hashLen(hash_alg);
    _ = c.memcpy(input[pos..].ptr, transcript_hash, th_len);
    pos += th_len;
    var digest: [64]u8 = undefined;
    crypto.hashOnce(sig_hash_alg, &input, pos, &digest);
    const dlen = crypto.hashLen(sig_hash_alg);
    switch (scheme) {
        0x0403 => {
            if (leaf.key_kind != 2 or leaf.ec_curve != crypto.CURVE_P256) return false;
            return crypto.ecdsaVerifyDer(leaf.ec_curve, leaf.ec_point, leaf.ec_point_len, &digest, dlen, sig, sig_len);
        },
        0x0503 => {
            if (leaf.key_kind != 2 or leaf.ec_curve != crypto.CURVE_P384) return false;
            return crypto.ecdsaVerifyDer(leaf.ec_curve, leaf.ec_point, leaf.ec_point_len, &digest, dlen, sig, sig_len);
        },
        0x0603 => {
            if (leaf.key_kind != 2 or leaf.ec_curve != crypto.CURVE_P521) return false;
            return crypto.ecdsaVerifyDer(leaf.ec_curve, leaf.ec_point, leaf.ec_point_len, &digest, dlen, sig, sig_len);
        },
        0x0804, 0x0805, 0x0806 => {
            if (leaf.key_kind != 1) return false;
            return crypto.rsaPssVerify(sig_hash_alg, sig_hash_alg, @intCast(dlen), leaf.rsa_n, leaf.rsa_n_len, leaf.rsa_e, leaf.rsa_e_len, &digest, dlen, sig, sig_len);
        },
        0x0807 => {
            if (leaf.key_kind != 3 or sig_len != 64) return false;
            return crypto.ed25519Verify(leaf.ec_point, &input, pos, sig);
        },
        else => return false,
    }
}

fn loadSystemAnchors(buf: *?[*]u8, len: *usize, cap: *usize) bool {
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
    var explicit: ?[*:0]const u8 = null;
    if (c.getenv("IF_CA_FILE")) |env_path| {
        if (env_path[0] != 0) explicit = env_path;
    }
    var index: usize = 0;
    while (index <= candidates.len) : (index += 1) {
        const path: [*:0]const u8 = if (explicit) |p| blk: {
            if (index > 0) return false;
            break :blk p;
        } else blk: {
            if (index >= candidates.len) return false;
            break :blk candidates[index];
        };
        const fp = c.fopen(path, "rb") orelse continue;
        var data: ?[*]u8 = null;
        var data_len: usize = 0;
        var data_cap: usize = 0;
        var ok = true;
        while (true) {
            var chunk: [16384]u8 = undefined;
            const n = c.fread(&chunk, 1, chunk.len, fp);
            if (n > 0) {
                if (data_len + n > 32 * 1024 * 1024 or !appendBuf(&data, &data_len, &data_cap, &chunk, n)) {
                    ok = false;
                    break;
                }
            }
            if (n < chunk.len) break;
        }
        _ = c.fclose(fp);
        if (!ok or data_len == 0) {
            c.free(data);
            continue;
        }
        const decoded = pemDecodeAll(data.?, data_len, buf, len, cap);
        c.free(data);
        if (decoded and len.* > 0) return true;
        len.* = 0;
    }
    return false;
}
fn loadAnchorsOwned(opts: ?*const TlsOptions, buf: *?[*]u8, len: *usize, cap: *usize, owned: *?[*]Cert, certs: *?[*]Cert, count: *usize) bool {
    if (!loadAnchors(opts, buf, len, cap, owned, count)) return false;
    certs.* = owned.*;
    return true;
}
fn loadAnchors(opts: ?*const TlsOptions, buf: *?[*]u8, len: *usize, cap: *usize, certs: *?[*]Cert, count: *usize) bool {
    count.* = 0;
    certs.* = null;
    if (opts) |o| {
        if (o.ca_der != null and o.ca_der_len > 0) {
            if (!appendBuf(buf, len, cap, o.ca_der.?, o.ca_der_len)) return false;
        }
        if (o.ca_pem != null and o.ca_pem_len > 0) {
            if (!pemDecodeAll(o.ca_pem.?, o.ca_pem_len, buf, len, cap)) return false;
        }
    }
    if (len.* == 0 and !loadSystemAnchors(buf, len, cap)) return false;
    if (len.* == 0) return false;
    return allocAnchors(buf.*.?, len.*, certs, count);
}
const AnchorCacheEntry = struct { key: u64 = 0, src_len: usize = 0, buf: ?[*]u8 = null, certs: ?[*]Cert = null, count: usize = 0 };
var anchor_cache: [4]AnchorCacheEntry = @splat(.{});
var anchor_cache_len: usize = 0;
var anchor_cache_lock: u32 = 0;
var anchor_cache_hits: u64 = 0;
var anchor_cache_parses: u64 = 0;
fn anchorCacheLock() void {
    while (@atomicRmw(u32, &anchor_cache_lock, .Xchg, 1, .acquire) != 0) {
        var ts: c.Timespec = .{ .sec = 0, .nsec = 20000 };
        _ = nanosleep(&ts, null);
    }
}
fn anchorCacheUnlock() void {
    @atomicStore(u32, &anchor_cache_lock, 0, .release);
}
fn anchorKeyMix(h: u64, data: ?[*]const u8, len: usize) u64 {
    var x = h ^ (len *% 0x9e3779b97f4a7c15);
    x *%= 1099511628211;
    const d = data orelse return x;
    for (0..len) |i| x = (x ^ d[i]) *% 1099511628211;
    return x;
}
fn anchorsCacheKey(opts: ?*const TlsOptions, src_len: *usize) u64 {
    var key: u64 = 1469598103934665603;
    src_len.* = 0;
    if (opts) |o| {
        if (o.ca_der != null and o.ca_der_len > 0) {
            key = anchorKeyMix(key, o.ca_der, o.ca_der_len);
            src_len.* += o.ca_der_len;
        }
        if (o.ca_pem != null and o.ca_pem_len > 0) {
            key = anchorKeyMix(key ^ 0x5bd1e995, o.ca_pem, o.ca_pem_len);
            src_len.* += o.ca_pem_len;
        }
    }
    if (src_len.* == 0) {
        key = anchorKeyMix(key ^ 0x27d4eb2f165667c5, if (c.getenv("IF_CA_FILE")) |p| @ptrCast(p) else null, if (c.getenv("IF_CA_FILE")) |p| c.strlen(p) else 0);
    }
    return key;
}
fn loadAnchorsShared(opts: ?*const TlsOptions, certs: *?[*]Cert, count: *usize) bool {
    var src_len: usize = 0;
    const key = anchorsCacheKey(opts, &src_len);
    anchorCacheLock();
    for (anchor_cache[0..anchor_cache_len]) |e| {
        if (e.key == key and e.src_len == src_len) {
            certs.* = e.certs;
            count.* = e.count;
            anchor_cache_hits += 1;
            anchorCacheUnlock();
            return true;
        }
    }
    anchorCacheUnlock();
    var buf: ?[*]u8 = null;
    var len: usize = 0;
    var cap: usize = 0;
    var parsed: ?[*]Cert = null;
    var parsed_count: usize = 0;
    if (!loadAnchors(opts, &buf, &len, &cap, &parsed, &parsed_count)) {
        c.free(buf);
        c.free(parsed);
        return false;
    }
    anchorCacheLock();
    defer anchorCacheUnlock();
    anchor_cache_parses += 1;
    for (anchor_cache[0..anchor_cache_len]) |e| {
        if (e.key == key and e.src_len == src_len) {
            c.free(buf);
            c.free(parsed);
            certs.* = e.certs;
            count.* = e.count;
            return true;
        }
    }
    if (anchor_cache_len >= anchor_cache.len) {
        c.free(buf);
        c.free(parsed);
        return false;
    }
    anchor_cache[anchor_cache_len] = .{ .key = key, .src_len = src_len, .buf = buf, .certs = parsed, .count = parsed_count };
    anchor_cache_len += 1;
    certs.* = parsed;
    count.* = parsed_count;
    return true;
}
export fn if_tls_anchor_cache_stats(out_hits: ?*u64, out_parses: ?*u64) callconv(.c) void {
    anchorCacheLock();
    defer anchorCacheUnlock();
    if (out_hits) |p| p.* = anchor_cache_hits;
    if (out_parses) |p| p.* = anchor_cache_parses;
}
fn copyPeerName(conn: *Conn, leaf: *const Cert) void {
    conn.peer_name_len = 0;
    conn.peer_name[0] = 0;
    if (leaf.has_san) {
        var pos: usize = 0;
        while (pos < leaf.san_len) {
            var name: Der = undefined;
            if (!derParse(leaf.san + pos, leaf.san_len - pos, &name)) break;
            pos += name.total;
            if (name.tag == 0x82 and name.len > 0 and name.len < 256) {
                _ = c.memcpy(&conn.peer_name, name.content, name.len);
                conn.peer_name[name.len] = 0;
                conn.peer_name_len = name.len;
                return;
            }
        }
    }
    if (leaf.cn) |cn| {
        if (leaf.cn_len < 256) {
            _ = c.memcpy(&conn.peer_name, cn, leaf.cn_len);
            conn.peer_name[leaf.cn_len] = 0;
            conn.peer_name_len = leaf.cn_len;
        }
    }
}
const HandshakeState = struct {
    early_secret: [64]u8,
    client_hs_secret: [64]u8,
    server_hs_secret: [64]u8,
    handshake_secret: [64]u8,
    master_secret: [64]u8,
};

fn hkdfExtract(alg: u8, salt: ?[*]const u8, salt_len: usize, ikm: [*]const u8, ikm_len: usize, out: [*]u8) bool {
    var zeros: [64]u8 = @splat(0);
    crypto.hkdfExtract(alg, if (salt) |sp| sp else &zeros, if (salt != null) salt_len else crypto.hashLen(alg), ikm, ikm_len, out);
    return true;
}
fn deriveSecret(alg: u8, secret: [*]const u8, label: []const u8, transcript_hash: [*]const u8, out: [*]u8) bool {
    return crypto.deriveSecret(alg, secret, label, transcript_hash, out);
}
fn deriveHandshakeSecrets(conn: *Conn, state: *HandshakeState, shared: [*]const u8, shared_len: usize) bool {
    var empty_hash: [64]u8 = undefined;
    crypto.hashOnce(conn.hash_alg, @ptrCast(&[_]u8{0}), 0, &empty_hash);
    var derived: [64]u8 = undefined;
    if (!deriveSecret(conn.hash_alg, &state.early_secret, "derived", &empty_hash, &derived)) return false;
    if (!hkdfExtract(conn.hash_alg, &derived, crypto.hashLen(conn.hash_alg), shared, shared_len, &state.handshake_secret)) return false;
    var th: [64]u8 = undefined;
    transcriptHash(conn, &th);
    if (!deriveSecret(conn.hash_alg, &state.handshake_secret, "c hs traffic", &th, &state.client_hs_secret)) return false;
    if (!deriveSecret(conn.hash_alg, &state.handshake_secret, "s hs traffic", &th, &state.server_hs_secret)) return false;
    return true;
}
fn deriveMasterSecret(conn: *Conn, state: *HandshakeState) bool {
    var empty_hash: [64]u8 = undefined;
    crypto.hashOnce(conn.hash_alg, @ptrCast(&[_]u8{0}), 0, &empty_hash);
    var derived: [64]u8 = undefined;
    if (!deriveSecret(conn.hash_alg, &state.handshake_secret, "derived", &empty_hash, &derived)) return false;
    var zeros: [64]u8 = @splat(0);
    return hkdfExtract(conn.hash_alg, &derived, crypto.hashLen(conn.hash_alg), &zeros, crypto.hashLen(conn.hash_alg), &state.master_secret);
}
fn deriveApplicationSecrets(conn: *Conn, state: *HandshakeState, th: [*]const u8) bool {
    if (!deriveSecret(conn.hash_alg, &state.master_secret, "c ap traffic", th, &conn.client_app_secret)) return false;
    if (!deriveSecret(conn.hash_alg, &state.master_secret, "s ap traffic", th, &conn.server_app_secret)) return false;
    return true;
}
fn verifySchemeSignature(leaf: *const Cert, scheme: u16, sig: [*]const u8, sig_len: usize, data: [*]const u8, data_len: usize) bool {
    var digest: [64]u8 = undefined;
    switch (scheme) {
        0x0403, 0x0503, 0x0603 => {
            const alg: u8 = if (scheme == 0x0403) crypto.HASH_SHA256 else if (scheme == 0x0503) crypto.HASH_SHA384 else crypto.HASH_SHA512;
            if (leaf.key_kind != 2) return false;
            crypto.hashOnce(alg, data, data_len, &digest);
            return crypto.ecdsaVerifyDer(leaf.ec_curve, leaf.ec_point, leaf.ec_point_len, &digest, crypto.hashLen(alg), sig, sig_len);
        },
        0x0203 => {
            if (leaf.key_kind != 2) return false;
            crypto.sha1(data, data_len, &digest);
            return crypto.ecdsaVerifyDer(leaf.ec_curve, leaf.ec_point, leaf.ec_point_len, &digest, 20, sig, sig_len);
        },
        0x0804, 0x0805, 0x0806 => {
            const alg: u8 = if (scheme == 0x0804) crypto.HASH_SHA256 else if (scheme == 0x0805) crypto.HASH_SHA384 else crypto.HASH_SHA512;
            if (leaf.key_kind != 1) return false;
            crypto.hashOnce(alg, data, data_len, &digest);
            return crypto.rsaPssVerify(alg, alg, @intCast(crypto.hashLen(alg)), leaf.rsa_n, leaf.rsa_n_len, leaf.rsa_e, leaf.rsa_e_len, &digest, crypto.hashLen(alg), sig, sig_len);
        },
        0x0401, 0x0501, 0x0601 => {
            const alg: u8 = if (scheme == 0x0401) crypto.HASH_SHA256 else if (scheme == 0x0501) crypto.HASH_SHA384 else crypto.HASH_SHA512;
            if (leaf.key_kind != 1) return false;
            crypto.hashOnce(alg, data, data_len, &digest);
            return crypto.rsaPkcs1Verify(alg, leaf.rsa_n, leaf.rsa_n_len, leaf.rsa_e, leaf.rsa_e_len, &digest, crypto.hashLen(alg), sig, sig_len);
        },
        0x0807 => {
            if (leaf.key_kind != 3 or sig_len != 64) return false;
            return crypto.ed25519Verify(leaf.ec_point, data, data_len, sig);
        },
        0x0201 => {
            if (leaf.key_kind != 1) return false;
            crypto.sha1(data, data_len, &digest);
            return rsaPkcs1VerifyDigestInfo(leaf, &digest, 20, sig, sig_len, 1);
        },
        else => return false,
    }
}
fn serverHelloSelectedVersion(data: [*]const u8, len: usize) u16 {
    if (len < 4 + 2 + 32 + 1 + 2 + 1) return 0;
    var pos: usize = 4;
    const legacy = getU16(data, pos);
    pos += 2 + 32;
    const sid_len = data[pos];
    pos += 1 + sid_len + 2 + 1;
    if (pos + 2 > len) return legacy;
    const ext_len = getU16(data, pos);
    pos += 2;
    const ext_end = @min(len, pos + ext_len);
    while (pos + 4 <= ext_end) {
        const ext_type = getU16(data, pos);
        const ext_data_len = getU16(data, pos + 2);
        pos += 4;
        if (pos + ext_data_len > ext_end) break;
        if (ext_type == 43 and ext_data_len == 2) return getU16(data + pos, 0);
        pos += ext_data_len;
    }
    return legacy;
}
fn findIssuer(chain: [*]Cert, chain_len: usize, anchors: [*]Cert, anchor_len: usize, leaf: *const Cert) ?*const Cert {
    if (chain_len > 1) return &chain[1];
    for (0..anchor_len) |i| {
        if (anchors[i].subject_len == leaf.issuer_len and c.memcmp(anchors[i].subject, leaf.issuer, leaf.issuer_len) == 0) return &anchors[i];
    }
    return null;
}
fn checkOcspStaple(conn: *Conn, ocsp: ?[*]const u8, ocsp_len: usize, leaf: *const Cert, chain: [*]Cert, chain_len: usize, anchors: [*]Cert, anchor_len: usize, now: i64, insecure: bool, flags: u32, err: ?[*]u8, errcap: usize) c_int {
    if (insecure) return abi.OK;
    if (ocsp == null or ocsp_len == 0) {
        if (flags & FLAG_REQUIRE_OCSP_STAPLE != 0) {
            setErrMsg(err, errcap, "server did not staple an OCSP response");
            return ERR_CERT;
        }
        return abi.OK;
    }
    const issuer = findIssuer(chain, chain_len, anchors, anchor_len, leaf) orelse {
        setErrMsg(err, errcap, "OCSP staple present but issuer certificate unavailable");
        return ERR_CERT;
    };
    var status: c_int = -1;
    if (!verifyOcspResponse(ocsp.?, ocsp_len, leaf, issuer, chain, chain_len, anchors, anchor_len, now, &status)) {
        setErrMsg(err, errcap, "OCSP staple verification failed");
        return ERR_CERT;
    }
    conn.ocsp_status = status;
    if (status != 0) {
        setErrMsg(err, errcap, "certificate is revoked or OCSP status is not good");
        return ERR_CERT;
    }
    return abi.OK;
}
fn expandCompressedCertificate(data: [*]const u8, len: usize, out: *?[*]u8, out_len: *usize) bool {
    out.* = null;
    out_len.* = 0;
    if (len < 4 or data[0] != 25) return false;
    const body_len = (@as(usize, data[1]) << 16) | (@as(usize, data[2]) << 8) | data[3];
    if (body_len + 4 != len or body_len < 2 + 3 + 3) return false;
    const body = data + 4;
    const algorithm = getU16(body, 0);
    const uncompressed_len = (@as(usize, body[2]) << 16) | (@as(usize, body[3]) << 8) | body[4];
    const compressed_len = (@as(usize, body[5]) << 16) | (@as(usize, body[6]) << 8) | body[7];
    if (8 + compressed_len != body_len) return false;
    if (uncompressed_len == 0 or uncompressed_len > 1024 * 1024) return false;
    if (compressed_len >= uncompressed_len) return false;
    const expanded = abi.allocBytes(uncompressed_len + 4) orelse return false;
    var ok = false;
    if (algorithm == 2) {
        ok = compress.if_brotli_decompress_into(body + 8, compressed_len, expanded + 4, uncompressed_len) == @as(c_int, @intCast(uncompressed_len));
    } else if (algorithm == 3) {
        ok = compress.if_zstd_decompress_into(body + 8, compressed_len, expanded + 4, uncompressed_len) == @as(c_int, @intCast(uncompressed_len));
    } else if (algorithm == 1) {
        var raw: ?[*]u8 = null;
        var raw_len: usize = 0;
        if (if_zlib_decompress(body + 8, compressed_len, &raw, &raw_len) == 0 and raw_len == uncompressed_len) {
            _ = c.memcpy(expanded + 4, raw.?, raw_len);
            ok = true;
        }
        c.free(raw);
    }
    if (!ok) {
        c.free(expanded);
        return false;
    }
    if (uncompressed_len >= 4 and expanded[4] == 11) {
        const inner_len = (@as(usize, expanded[5]) << 16) | (@as(usize, expanded[6]) << 8) | expanded[7];
        if (inner_len + 4 == uncompressed_len) {
            _ = c.memmove(expanded, expanded + 4, uncompressed_len);
            out.* = expanded;
            out_len.* = uncompressed_len;
            return true;
        }
    }
    expanded[0] = 11;
    expanded[1] = @truncate(uncompressed_len >> 16);
    expanded[2] = @truncate(uncompressed_len >> 8);
    expanded[3] = @truncate(uncompressed_len);
    out.* = expanded;
    out_len.* = uncompressed_len + 4;
    return true;
}
fn parseCertificateMessage(data: [*]const u8, len: usize, is_tls13: bool, chain: [*]Cert, chain_cap: usize, chain_len: *usize, ocsp_out: *?[*]const u8, ocsp_len_out: *usize) bool {
    chain_len.* = 0;
    ocsp_out.* = null;
    ocsp_len_out.* = 0;
    if (len < 4 or data[0] != 11) return false;
    const body_len = (@as(usize, data[1]) << 16) | (@as(usize, data[2]) << 8) | data[3];
    if (body_len + 4 != len) return false;
    var pos: usize = 4;
    if (is_tls13) {
        if (pos >= len or data[pos] != 0) return false;
        pos += 1;
    }
    if (pos + 3 > len) return false;
    const list_len = (@as(usize, data[pos]) << 16) | (@as(usize, data[pos + 1]) << 8) | data[pos + 2];
    pos += 3;
    if (pos + list_len != len) return false;
    while (pos < len) {
        if (chain_len.* >= chain_cap or pos + 3 > len) return false;
        const cert_len = (@as(usize, data[pos]) << 16) | (@as(usize, data[pos + 1]) << 8) | data[pos + 2];
        pos += 3;
        if (pos + cert_len > len) return false;
        if (!parseCert(data + pos, cert_len, &chain[chain_len.*])) return false;
        const entry_index = chain_len.*;
        chain_len.* += 1;
        pos += cert_len;
        if (is_tls13) {
            if (pos + 2 > len) return false;
            const ext_len = getU16(data, pos);
            pos += 2;
            if (pos + ext_len > len) return false;
            const ext_end = pos + ext_len;
            while (pos + 4 <= ext_end) {
                const ext_type = getU16(data, pos);
                const ext_data_len = getU16(data, pos + 2);
                pos += 4;
                if (pos + ext_data_len > ext_end) return false;
                if (ext_type == 5 and entry_index == 0) {
                    const ext = data + pos;
                    if (ext_data_len < 4 or ext[0] != 1) return false;
                    const ocsp_len = (@as(usize, ext[1]) << 16) | (@as(usize, ext[2]) << 8) | ext[3];
                    if (4 + ocsp_len != ext_data_len) return false;
                    ocsp_out.* = ext + 4;
                    ocsp_len_out.* = ocsp_len;
                }
                pos += ext_data_len;
            }
            if (pos != ext_end) return false;
        }
    }
    return chain_len.* > 0 and pos == len;
}
fn handshakeHash12(conn: *Conn, params: *const Suite12, out: [*]u8, out_len: *usize) void {
    if (conn.version >= 0x0303) {
        var ctx = crypto.HashCtx.init(params.hash_alg);
        if (conn.transcript_len > 0) ctx.update(conn.transcript.?, conn.transcript_len);
        ctx.final(out);
        out_len.* = crypto.hashLen(params.hash_alg);
        return;
    }
    var md5_ctx = crypto.Md5.init();
    var sha1_ctx = crypto.Sha1.init();
    if (conn.transcript_len > 0) {
        md5_ctx.update(conn.transcript.?, conn.transcript_len);
        sha1_ctx.update(conn.transcript.?, conn.transcript_len);
    }
    md5_ctx.final(out);
    sha1_ctx.final(out + 16);
    out_len.* = 36;
}
fn deriveKeys12(conn: *Conn, params: *const Suite12, master: [*]const u8) void {
    var seed: [64]u8 = undefined;
    _ = c.memcpy(&seed, &conn.server_random, 32);
    _ = c.memcpy(seed[32..].ptr, &conn.client_random, 32);
    const mac_len = if (params.is_cbc) params.mac_len else 0;
    const needed = 2 * mac_len + 2 * params.key_len + 2 * params.iv_len;
    var block: [256]u8 = undefined;
    tls12Prf(conn.version, params.hash_alg, master, 48, "key expansion", &seed, 64, &block, needed);
    var pos: usize = 0;
    conn.mac_key_len = mac_len;
    conn.mac_hash_alg = params.mac_alg;
    if (mac_len > 0) {
        _ = c.memcpy(&conn.send_mac_key, block[pos..].ptr, mac_len);
        pos += mac_len;
        _ = c.memcpy(&conn.recv_mac_key, block[pos..].ptr, mac_len);
        pos += mac_len;
    }
    _ = c.memcpy(&conn.send_key, block[pos..].ptr, params.key_len);
    pos += params.key_len;
    _ = c.memcpy(&conn.recv_key, block[pos..].ptr, params.key_len);
    pos += params.key_len;
    _ = c.memset(&conn.send_iv, 0, 16);
    _ = c.memset(&conn.recv_iv, 0, 16);
    _ = c.memcpy(&conn.send_iv, block[pos..].ptr, params.iv_len);
    pos += params.iv_len;
    _ = c.memcpy(&conn.recv_iv, block[pos..].ptr, params.iv_len);
    pos += params.iv_len;
    conn.key_len = params.key_len;
    conn.aead_kind = params.aead_kind;
    conn.hash_alg = params.hash_alg;
    conn.cipher_is_cbc = params.is_cbc;
    conn.explicit_iv = params.is_cbc and conn.version >= 0x0302;
    crypto.secureZero(&block, 256);
}
fn verifySkeSignature(leaf: *const Cert, version: u16, scheme: u16, sig: [*]const u8, sig_len: usize, data: [*]const u8, data_len: usize) bool {
    if (version >= 0x0303) {
        return verifySchemeSignature(leaf, scheme, sig, sig_len, data, data_len);
    }
    var digest: [36]u8 = undefined;
    var md5_ctx = crypto.Md5.init();
    var sha1_ctx = crypto.Sha1.init();
    md5_ctx.update(data, data_len);
    sha1_ctx.update(data, data_len);
    md5_ctx.final(&digest);
    sha1_ctx.final(digest[16..].ptr);
    if (leaf.key_kind == 1) {
        if (sig_len != leaf.rsa_n_len) return false;
        var em: [1024]u8 = undefined;
        if (!crypto.rsaPublicOp(leaf.rsa_n, leaf.rsa_n_len, leaf.rsa_e, leaf.rsa_e_len, sig, sig_len, &em)) return false;
        if (leaf.rsa_n_len < 36 + 11) return false;
        var expected: [1024]u8 = undefined;
        expected[0] = 0;
        expected[1] = 1;
        const pslen = leaf.rsa_n_len - 36 - 3;
        for (0..pslen) |i| expected[2 + i] = 0xff;
        expected[2 + pslen] = 0;
        _ = c.memcpy(expected[3 + pslen ..].ptr, &digest, 36);
        return crypto.ctEqual(&em, &expected, leaf.rsa_n_len);
    }
    if (leaf.key_kind == 2) {
        return crypto.ecdsaVerifyDer(leaf.ec_curve, leaf.ec_point, leaf.ec_point_len, &digest, 36, sig, sig_len);
    }
    return false;
}
fn readServerFinished12(conn: *Conn, params: *const Suite12, master: [*]const u8, err: ?[*]u8, errcap: usize) c_int {
    var msg: ?[*]u8 = null;
    var msg_len: usize = 0;
    var msg_cap: usize = 0;
    defer c.free(msg);
    while (true) {
        if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap)) {
            var detail: [256]u8 = undefined;
            _ = c.snprintf(&detail, detail.len, "failed reading TLS 1.2 server Finished hs_len=%zu expect_ccs=%d have_recv=%d eof=%d version=0x%04x suite=0x%04x", conn.hs_len, @as(c_int, @intFromBool(conn.expect_ccs)), @as(c_int, @intFromBool(conn.have_recv_keys)), @as(c_int, @intFromBool(conn.eof)), conn.version, conn.suite);
            setErrMsg(err, errcap, @ptrCast(&detail));
            return ERR_TLS;
        }
        if (msg_len >= 4 and msg.?[0] == 4) {
            if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
            const body_len = (@as(usize, msg.?[1]) << 16) | (@as(usize, msg.?[2]) << 8) | msg.?[3];
            if (body_len + 4 != msg_len or body_len < 4) return ERR_TLS;
            const lifetime = (@as(u32, msg.?[4]) << 24) | (@as(u32, msg.?[5]) << 16) | (@as(u32, msg.?[6]) << 8) | msg.?[7];
            _ = lifetime;
            const ticket_len = if (body_len >= 6) getU16(msg.?, 8) else 0;
            if (6 + ticket_len != body_len) return ERR_TLS;
            _ = c.memcpy(&conn.master_secret12, master, 48);
            conn.have_master12 = true;
            session12Store(conn, msg.? + 10, ticket_len);
            continue;
        }
        break;
    }
    if (msg_len != 16 or msg.?[0] != 20) {
        setErrMsg(err, errcap, "unexpected TLS 1.2 server message instead of Finished");
        return ERR_TLS;
    }
    var hash: [64]u8 = undefined;
    var hash_len: usize = 0;
    handshakeHash12(conn, params, &hash, &hash_len);
    var expected: [12]u8 = undefined;
    tls12Prf(conn.version, params.hash_alg, master, 48, "server finished", &hash, hash_len, &expected, 12);
    if (!crypto.ctEqual(&expected, msg.? + 4, 12)) {
        setErrMsg(err, errcap, "TLS 1.2 server Finished verification failed");
        return ERR_TLS;
    }
    if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
    return abi.OK;
}
fn sendClientFinished12(conn: *Conn, params: *const Suite12, master: [*]const u8) bool {
    var hash: [64]u8 = undefined;
    var hash_len: usize = 0;
    handshakeHash12(conn, params, &hash, &hash_len);
    var finished: [16]u8 = undefined;
    finished[0] = 20;
    finished[1] = 0;
    finished[2] = 0;
    finished[3] = 12;
    tls12Prf(conn.version, params.hash_alg, master, 48, "client finished", &hash, hash_len, finished[4..].ptr, 12);
    if (!sendProtectedRecord(conn, 22, &finished, 16)) return false;
    return transcriptAppend(conn, &finished, 16);
}
fn doHandshake12(conn: *Conn, sh_msg: [*]const u8, sh_len: usize, hostname: ?[*]const u8, hostname_len: usize, alpn: ?[*]const u8, alpn_len: usize, anchors: [*]Cert, anchor_len: usize, now: i64, insecure: bool, flags: u32, offer_tls13: bool, saved: ?*Session12, ch_sid: [*]const u8, ch_sid_len: usize, kx: *KeyExchange, err: ?[*]u8, errcap: usize) c_int {
    if (sh_len < 4 + 2 + 32 + 1 + 2 + 1) return ERR_TLS;
    var pos: usize = 4;
    const version = getU16(sh_msg, pos);
    pos += 2;
    if (version != 0x0303 and version != 0x0302 and version != 0x0301) return ERR_TLS;
    _ = c.memcpy(&conn.server_random, sh_msg + pos, 32);
    if (offer_tls13) {
        const sentinel = sh_msg + pos + 24;
        const downgrade12 = c.memcmp(sentinel, "DOWNGRD\x01", 8) == 0;
        const downgrade11 = c.memcmp(sentinel, "DOWNGRD\x00", 8) == 0;
        if ((version == 0x0303 and downgrade12) or (version < 0x0303 and downgrade11)) {
            setErrMsg(err, errcap, "TLS downgrade attempt detected");
            return ERR_TLS;
        }
    }
    pos += 32;
    const sid_len = sh_msg[pos];
    pos += 1;
    if (sid_len > 32 or pos + sid_len + 3 > sh_len) return ERR_TLS;
    _ = c.memset(&conn.session_id12, 0, 32);
    if (sid_len > 0) _ = c.memcpy(&conn.session_id12, sh_msg + pos, sid_len);
    conn.session_id12_len = sid_len;
    pos += sid_len;
    const suite = getU16(sh_msg, pos);
    pos += 2;
    const params = suite12Params(suite) orelse {
        setErrMsg(err, errcap, "server selected an unsupported TLS 1.2 cipher suite");
        return ERR_TLS;
    };
    if (sh_msg[pos] != 0) return ERR_TLS;
    pos += 1;
    var server_alpn: [64]u8 = undefined;
    var server_alpn_len: usize = 0;
    var have_alpn = false;
    var ems = false;
    var ticket_expected = false;
    if (pos < sh_len) {
        if (pos + 2 > sh_len) return ERR_TLS;
        const ext_len = getU16(sh_msg, pos);
        pos += 2;
        if (pos + ext_len != sh_len) return ERR_TLS;
        const ext_end = pos + ext_len;
        while (pos + 4 <= ext_end) {
            const ext_type = getU16(sh_msg, pos);
            const ext_data_len = getU16(sh_msg, pos + 2);
            pos += 4;
            if (pos + ext_data_len > ext_end) return ERR_TLS;
            const ext = sh_msg + pos;
            switch (ext_type) {
                0 => return ERR_TLS,
                5 => {
                    if (ext_data_len != 0) return ERR_TLS;
                },
                11 => {
                    if (ext_data_len < 1) return ERR_TLS;
                },
                16 => {
                    if (ext_data_len < 4) return ERR_TLS;
                    const list_len = getU16(ext, 0);
                    if (2 + list_len != ext_data_len) return ERR_TLS;
                    const name_len = ext[2];
                    if (3 + name_len != ext_data_len or name_len == 0 or name_len > 63) return ERR_TLS;
                    if (!alpnListContains(alpn, alpn_len, ext + 3, name_len)) return ERR_TLS;
                    _ = c.memcpy(&server_alpn, ext + 3, name_len);
                    server_alpn_len = name_len;
                    have_alpn = true;
                },
                22 => {
                    if (ext_data_len != 0 or !params.is_cbc) return ERR_TLS;
                    conn.encrypt_then_mac = true;
                },
                23 => {
                    if (ext_data_len != 0) return ERR_TLS;
                    ems = true;
                },
                35 => {
                    if (ext_data_len != 0) return ERR_TLS;
                    ticket_expected = true;
                },
                43 => return ERR_TLS,
                65281 => {
                    if (ext_data_len != 1 or ext[0] != 0) return ERR_TLS;
                },
                else => {},
            }
            pos += ext_data_len;
        }
        if (pos != ext_end) return ERR_TLS;
    }
    conn.version = version;
    conn.record_version = version;
    conn.suite = suite;
    if (have_alpn) {
        _ = c.memcpy(&conn.alpn, &server_alpn, server_alpn_len);
        conn.alpn_len = server_alpn_len;
    }
    if (!transcriptAppend(conn, sh_msg, sh_len)) return abi.ERR_OOM;
    var resumed = false;
    if (saved != null and saved.?.suite == suite and saved.?.version == version) {
        if (sid_len > 0 and sid_len == ch_sid_len and c.memcmp(&conn.session_id12, ch_sid, sid_len) == 0 and (saved.?.ticket_len > 0 or saved.?.session_id_len == sid_len)) {
            resumed = true;
        }
    }
    if (resumed) {
        const master = saved.?.master;
        _ = c.memcpy(&conn.master_secret12, &master, 48);
        conn.have_master12 = true;
        conn.resumed = true;
        if (saved.?.alpn_len > 0 and conn.alpn_len == 0) {
            _ = c.memcpy(&conn.alpn, &saved.?.alpn, saved.?.alpn_len);
            conn.alpn_len = saved.?.alpn_len;
        }
        deriveKeys12(conn, &params, &master);
        conn.expect_ccs = true;
        const rc = readServerFinished12(conn, &params, &master, err, errcap);
        if (rc != abi.OK) return rc;
        if (!sendPlainRecord(conn, 20, @ptrCast(&[_]u8{1}), 1)) return abi.ERR_NETWORK;
        conn.have_send_keys = true;
        conn.send_seq = 0;
        if (!sendClientFinished12(conn, &params, &master)) return abi.ERR_NETWORK;
        if (sid_len > 0) session12Store(conn, null, 0);
        conn.handshake_done = true;
        return abi.OK;
    }
    var chain: [16]Cert = undefined;
    var chain_len: usize = 0;
    var ocsp: ?[*]const u8 = null;
    var ocsp_len: usize = 0;
    var ocsp_buf: ?[*]u8 = null;
    defer c.free(ocsp_buf);
    var cert_copy: ?[*]u8 = null;
    defer c.free(cert_copy);
    var have_cert = false;
    var have_ske = false;
    var cert_requested = false;
    var ske_group: u16 = 0;
    var ske_point: [133]u8 = undefined;
    var ske_point_len: usize = 0;
    var msg: ?[*]u8 = null;
    var msg_len: usize = 0;
    var msg_cap: usize = 0;
    defer c.free(msg);
    while (true) {
        if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap)) {
            setErrMsg(err, errcap, "failed reading TLS 1.2 server flight");
            return ERR_TLS;
        }
        if (msg_len < 4) return ERR_TLS;
        const msg_type = msg.?[0];
        if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
        if (msg_type == 11) {
            if (have_cert) return ERR_TLS;
            cert_copy = abi.allocBytes(msg_len) orelse return abi.ERR_OOM;
            _ = c.memcpy(cert_copy.?, msg.?, msg_len);
            if (!parseCertificateMessage(cert_copy.?, msg_len, false, &chain, 16, &chain_len, &ocsp, &ocsp_len)) return ERR_CERT;
            have_cert = true;
        } else if (msg_type == 22) {
            const body_len = (@as(usize, msg.?[1]) << 16) | (@as(usize, msg.?[2]) << 8) | msg.?[3];
            if (body_len + 4 != msg_len or body_len < 4 or msg.?[4] != 1) return ERR_TLS;
            const ocsp_response_len = (@as(usize, msg.?[5]) << 16) | (@as(usize, msg.?[6]) << 8) | msg.?[7];
            if (4 + ocsp_response_len != body_len) return ERR_TLS;
            c.free(ocsp_buf);
            ocsp_buf = abi.allocBytes(ocsp_response_len);
            if (ocsp_buf == null) return abi.ERR_OOM;
            _ = c.memcpy(ocsp_buf.?, msg.? + 8, ocsp_response_len);
            ocsp = ocsp_buf;
            ocsp_len = ocsp_response_len;
        } else if (msg_type == 12) {
            if (params.kex == 2 or have_ske or !have_cert) return ERR_TLS;
            const body_len = (@as(usize, msg.?[1]) << 16) | (@as(usize, msg.?[2]) << 8) | msg.?[3];
            if (body_len + 4 != msg_len or body_len < 4) return ERR_TLS;
            const body = msg.? + 4;
            if (body[0] != 3) return ERR_TLS;
            ske_group = getU16(body, 1);
            const point_len = body[3];
            if (4 + point_len > body_len or point_len > 133) return ERR_TLS;
            _ = c.memcpy(&ske_point, body + 4, point_len);
            ske_point_len = point_len;
            var sig_pos = 4 + point_len;
            var scheme: u16 = 0;
            if (version >= 0x0303) {
                if (sig_pos + 4 > body_len) return ERR_TLS;
                scheme = getU16(body, sig_pos);
                sig_pos += 2;
            }
            if (sig_pos + 2 > body_len) return ERR_TLS;
            const sig_len = getU16(body, sig_pos);
            sig_pos += 2;
            if (sig_pos + sig_len != body_len) return ERR_TLS;
            var signed: [64 + 4 + 133]u8 = undefined;
            _ = c.memcpy(&signed, &conn.client_random, 32);
            _ = c.memcpy(signed[32..].ptr, &conn.server_random, 32);
            _ = c.memcpy(signed[64..].ptr, body, 4 + point_len);
            if (!insecure and !verifySkeSignature(&chain[0], version, scheme, body + sig_pos, sig_len, &signed, 64 + 4 + point_len)) {
                setErrMsg(err, errcap, "TLS 1.2 ServerKeyExchange signature verification failed");
                return ERR_CERT;
            }
            have_ske = true;
        } else if (msg_type == 13) {
            cert_requested = true;
        } else if (msg_type == 14) {
            break;
        } else {
            setErrMsg(err, errcap, "unexpected TLS 1.2 handshake message");
            return ERR_TLS;
        }
    }
    if (!have_cert) return ERR_CERT;
    if (params.kex != 2 and !have_ske) return ERR_TLS;
    if (params.kex == 0 and chain[0].key_kind != 1) return ERR_CERT;
    if (params.kex == 1 and chain[0].key_kind != 2) return ERR_CERT;
    if (params.kex == 2 and chain[0].key_kind != 1) return ERR_CERT;
    if (!insecure) {
        if (verifyChainCerts(&chain, chain_len, anchors, anchor_len, hostname, hostname_len, now, err, errcap) != abi.OK) return ERR_CERT;
        const ocsp_rc = checkOcspStaple(conn, ocsp, ocsp_len, &chain[0], &chain, chain_len, anchors, anchor_len, now, insecure, flags, err, errcap);
        if (ocsp_rc != abi.OK) return ocsp_rc;
    }
    if (hostname != null and hostname_len > 0 and hostname_len <= 253) {
        _ = c.memcpy(&conn.peer_name, hostname.?, hostname_len);
        conn.peer_name_len = hostname_len;
    }
    if (cert_requested) {
        const empty_cert = [7]u8{ 11, 0, 0, 3, 0, 0, 0 };
        if (!transcriptAppend(conn, &empty_cert, 7)) return abi.ERR_OOM;
        if (!sendPlainRecord(conn, 22, &empty_cert, 7)) return abi.ERR_NETWORK;
    }
    var pre_master: [256]u8 = undefined;
    var pre_master_len: usize = 0;
    var cke: [4 + 2 + 1024]u8 = undefined;
    var cke_len: usize = 0;
    if (params.kex == 2) {
        var plain: [48]u8 = undefined;
        plain[0] = 0x03;
        plain[1] = 0x03;
        if (!crypto.randomBytes(plain[2..].ptr, 46)) return ERR_TLS;
        _ = c.memcpy(&pre_master, &plain, 48);
        pre_master_len = 48;
        var encrypted: [1024]u8 = undefined;
        if (!crypto.rsaPkcs1Encrypt(chain[0].rsa_n, chain[0].rsa_n_len, chain[0].rsa_e, chain[0].rsa_e_len, &plain, 48, &encrypted)) return ERR_TLS;
        cke[0] = 16;
        cke[1] = @truncate((2 + chain[0].rsa_n_len) >> 16);
        cke[2] = @truncate((2 + chain[0].rsa_n_len) >> 8);
        cke[3] = @truncate(2 + chain[0].rsa_n_len);
        cke[4] = @truncate(chain[0].rsa_n_len >> 8);
        cke[5] = @truncate(chain[0].rsa_n_len);
        _ = c.memcpy(cke[6..].ptr, &encrypted, chain[0].rsa_n_len);
        cke_len = 6 + chain[0].rsa_n_len;
        crypto.secureZero(&plain, 48);
    } else {
        var client_kx: KeyExchange = undefined;
        const use_existing = ske_group == kx.group;
        if (!use_existing and !generateKeyExchange(ske_group, &client_kx)) return ERR_TLS;
        const active_kx = if (use_existing) kx else &client_kx;
        if (!computeSharedSecret(active_kx, &ske_point, ske_point_len, &pre_master, &pre_master_len)) return ERR_TLS;
        cke[0] = 16;
        cke[1] = @truncate((1 + active_kx.pubkey_len) >> 16);
        cke[2] = @truncate((1 + active_kx.pubkey_len) >> 8);
        cke[3] = @truncate(1 + active_kx.pubkey_len);
        cke[4] = @truncate(active_kx.pubkey_len);
        _ = c.memcpy(cke[5..].ptr, &active_kx.pubkey, active_kx.pubkey_len);
        cke_len = 5 + active_kx.pubkey_len;
    }
    if (!transcriptAppend(conn, &cke, cke_len)) return abi.ERR_OOM;
    if (!sendPlainRecord(conn, 22, &cke, cke_len)) return abi.ERR_NETWORK;
    var master: [48]u8 = undefined;
    if (ems) {
        var session_hash: [64]u8 = undefined;
        var session_hash_len: usize = 0;
        handshakeHash12(conn, &params, &session_hash, &session_hash_len);
        tls12Prf(version, params.hash_alg, &pre_master, pre_master_len, "extended master secret", &session_hash, session_hash_len, &master, 48);
    } else {
        var seed: [64]u8 = undefined;
        _ = c.memcpy(&seed, &conn.client_random, 32);
        _ = c.memcpy(seed[32..].ptr, &conn.server_random, 32);
        tls12Prf(version, params.hash_alg, &pre_master, pre_master_len, "master secret", &seed, 64, &master, 48);
    }
    crypto.secureZero(&pre_master, 256);
    _ = c.memcpy(&conn.master_secret12, &master, 48);
    conn.have_master12 = true;
    deriveKeys12(conn, &params, &master);
    if (!sendPlainRecord(conn, 20, @ptrCast(&[_]u8{1}), 1)) return abi.ERR_NETWORK;
    conn.have_send_keys = true;
    conn.send_seq = 0;
    if (!sendClientFinished12(conn, &params, &master)) return abi.ERR_NETWORK;
    conn.expect_ccs = true;
    const rc = readServerFinished12(conn, &params, &master, err, errcap);
    if (rc != abi.OK) return rc;
    if (sid_len > 0 or ticket_expected) session12Store(conn, null, 0);
    conn.handshake_done = true;
    return abi.OK;
}
fn fillPskBinder(ticket: *const Ticket13, prefix: ?[*]const u8, prefix_len: usize, ch: [*]u8, binder_offset: usize) bool {
    if (binder_offset < 3) return false;
    var early: [64]u8 = undefined;
    if (!hkdfExtract(ticket.hash_alg, null, 0, &ticket.psk, ticket.psk_len, &early)) return false;
    var binder_key: [64]u8 = undefined;
    var empty_hash: [64]u8 = undefined;
    crypto.hashOnce(ticket.hash_alg, @ptrCast(&[_]u8{0}), 0, &empty_hash);
    if (!deriveSecret(ticket.hash_alg, &early, "res binder", &empty_hash, &binder_key)) return false;
    var ctx = crypto.HashCtx.init(ticket.hash_alg);
    if (prefix_len > 0) ctx.update(prefix.?, prefix_len);
    ctx.update(ch, binder_offset - 3);
    var truncated_hash: [64]u8 = undefined;
    ctx.final(&truncated_hash);
    var binder: [64]u8 = undefined;
    if (!finishedVerifyData(ticket.hash_alg, &binder_key, &truncated_hash, &binder)) return false;
    _ = c.memcpy(ch + binder_offset, &binder, crypto.hashLen(ticket.hash_alg));
    crypto.secureZero(&early, 64);
    crypto.secureZero(&binder_key, 64);
    return true;
}
fn echSealOuter(base_opts: *const ChOptions, config: *const EchConfig, sk_e: *const [32]u8, enc: *const [32]u8, enc_len: usize, seq: u64, outer_random: *const [32]u8, encoded_inner: [*]const u8, encoded_len: usize, hostname_len: usize, out: [*]u8, out_len: *usize, payload_offset_out: ?*usize) bool {
    if (encoded_len < 4 or encoded_len > 16384) return false;
    var pad_len: usize = 0;
    if (config.maximum_name_length > hostname_len) pad_len = config.maximum_name_length - hostname_len;
    const body_len = encoded_len - 4;
    const padded_body = ((body_len + pad_len + 31) / 32) * 32;
    pad_len = padded_body - body_len;
    const payload_len = padded_body + 16;
    var outer_opts = base_opts.*;
    outer_opts.hostname = &config.public_name;
    outer_opts.hostname_len = config.public_name_len;
    outer_opts.ech_inner = false;
    outer_opts.early_data = false;
    outer_opts.ech_config_id = config.config_id;
    outer_opts.ech_kdf_id = config.kdf_id;
    outer_opts.ech_aead_id = config.aead_id;
    outer_opts.ech_enc = enc;
    outer_opts.ech_enc_len = enc_len;
    outer_opts.ech_payload_len = payload_len;
    var payload_offset: usize = 0;
    outer_opts.ech_payload_offset = &payload_offset;
    var grease_ticket: ?[*]u8 = null;
    defer c.free(grease_ticket);
    var grease_binder_offset: usize = 0;
    if (base_opts.psk_ticket != null) {
        grease_ticket = abi.allocBytes(@max(base_opts.psk_ticket_len, 1)) orelse return false;
        if (!crypto.randomBytes(grease_ticket.?, base_opts.psk_ticket_len)) return false;
        outer_opts.psk_ticket = grease_ticket;
        var age_bytes: [4]u8 = undefined;
        if (!crypto.randomBytes(&age_bytes, 4)) return false;
        outer_opts.psk_age = (@as(u32, age_bytes[0]) << 24) | (@as(u32, age_bytes[1]) << 16) | (@as(u32, age_bytes[2]) << 8) | age_bytes[3];
        outer_opts.binder_offset = &grease_binder_offset;
    }
    if (!buildClientHello(&outer_opts, outer_random, out, out_len)) return false;
    if (payload_offset == 0 or payload_offset + payload_len > out_len.*) return false;
    if (payload_offset_out) |po| po.* = payload_offset;
    if (grease_ticket != null) {
        if (grease_binder_offset == 0 or grease_binder_offset + base_opts.psk_binder_len > out_len.*) return false;
        if (!crypto.randomBytes(out + grease_binder_offset, base_opts.psk_binder_len)) return false;
    }
    var plain: [16384]u8 = undefined;
    if (padded_body > plain.len) return false;
    _ = c.memcpy(&plain, encoded_inner + 4, body_len);
    for (0..pad_len) |i| plain[body_len + i] = 0;
    var info: [8 + 1024]u8 = undefined;
    var info_len: usize = 0;
    if (config.raw_len > 1024) return false;
    echHpkeInfo(config, &info, &info_len);
    var aad_buf: [16384]u8 = undefined;
    _ = c.memcpy(&aad_buf, out + 4, out_len.* - 4);
    var enc_check: [32]u8 = undefined;
    const ok = crypto.hpkeSealBaseWithKeySeq(config.aead_id, &config.public_key, sk_e, seq, &info, info_len, &aad_buf, out_len.* - 4, &plain, padded_body, &enc_check, out + payload_offset);
    crypto.secureZero(&plain, padded_body);
    return ok;
}
fn doHandshake(conn: *Conn, hostname: ?[*]const u8, hostname_len: usize, alpn: ?[*]const u8, alpn_len: usize, anchors: [*]Cert, anchor_len: usize, now: i64, insecure: bool, flags: u32, err: ?[*]u8, errcap: usize) c_int {
    const offer_tls13 = flags & FLAG_DISABLE_TLS13 == 0;
    const offer_tls12 = flags & FLAG_DISABLE_TLS12 == 0;
    if (!offer_tls13 and !offer_tls12) { setErrMsg(err, errcap, "TLS 1.2 and TLS 1.3 are both disabled"); return ERR_TLS; }
    var random: [32]u8 = undefined;
    var session_id: [32]u8 = undefined;
    if (!crypto.randomBytes(&random, 32) or !crypto.randomBytes(&session_id, 32)) {
        setErrMsg(err, errcap, "random generation failed");
        return ERR_TLS;
    }
    _ = c.memcpy(&conn.client_random, &random, 32);
    var ticket: Ticket13 = .{};
    var have_ticket = false;
    if (offer_tls13 and flags & FLAG_DISABLE_RESUMPTION == 0 and hostname != null and hostname_len > 0) {
        have_ticket = ticket13TakeFor(hostname.?, hostname_len, alpn, alpn_len, false, &ticket);
    }
    defer c.free(ticket.ticket);
    defer c.free(ticket.quic_tp);
    var saved12: Session12 = .{};
    var have_saved12 = false;
    if (offer_tls12 and flags & FLAG_DISABLE_RESUMPTION == 0 and hostname != null and hostname_len > 0) {
        have_saved12 = session12Lookup(hostname.?, hostname_len, &saved12);
    }
    defer c.free(saved12.ticket);
    var ch_session_id: [32]u8 = session_id;
    var ch_session_id_len: usize = 32;
    if (have_saved12 and saved12.session_id_len > 0) {
        _ = c.memset(&ch_session_id, 0, 32);
        _ = c.memcpy(&ch_session_id, &saved12.session_id, saved12.session_id_len);
        ch_session_id_len = saved12.session_id_len;
    }
    var kx: KeyExchange = undefined;
    var kx2: KeyExchange = undefined;
    const offer_mlkem = offer_tls13 and flags & FLAG_DISABLE_MLKEM == 0;
    const send_mlkem_share = offer_mlkem and flags & FLAG_DISABLE_MLKEM_SHARE == 0;
    if (send_mlkem_share) {
        if (!generateKeyExchange(GROUP_X25519_MLKEM768, &kx)) { setErrMsg(err, errcap, "MLKEM key share generation failed"); return ERR_TLS; }
        if (!generateKeyExchange(0x001d, &kx2)) { setErrMsg(err, errcap, "X25519 key share generation failed"); return ERR_TLS; }
    } else {
        if (!generateKeyExchange(0x001d, &kx)) { setErrMsg(err, errcap, "X25519 key share generation failed"); return ERR_TLS; }
        kx2 = .{};
    }
    var ch_buf: [16384]u8 = undefined;
    var ch_len: usize = 0;
    var binder_offset: usize = 0;
    var psk_age: u32 = 0;
    if (have_ticket) {
        const age_ms: i64 = @max(0, (nowUnix() - ticket.received_at) * 1000);
        psk_age = @as(u32, @truncate(@as(u64, @intCast(age_ms)))) +% ticket.age_add;
    }
    var opts = ChOptions{
        .hostname = hostname,
        .hostname_len = hostname_len,
        .alpn = alpn,
        .alpn_len = alpn_len,
        .kx = &kx,
        .kx2 = if (send_mlkem_share) &kx2 else null,
        .offer_mlkem = offer_mlkem,
        .cookie = null,
        .cookie_len = 0,
        .session_id = &ch_session_id,
        .session_id_len = ch_session_id_len,
        .offer_tls13 = offer_tls13,
        .offer_tls12 = offer_tls12,
        .psk_ticket = if (have_ticket) ticket.ticket else null,
        .psk_ticket_len = if (have_ticket) ticket.ticket_len else 0,
        .psk_age = psk_age,
        .psk_binder_len = if (have_ticket) crypto.hashLen(ticket.hash_alg) else 0,
        .psk_hash_alg = if (have_ticket) ticket.hash_alg else crypto.HASH_SHA256,
        .session_ticket12 = if (have_saved12) saved12.ticket else null,
        .session_ticket12_len = if (have_saved12) saved12.ticket_len else 0,
        .binder_offset = &binder_offset,
        .cert_compression = flags & FLAG_DISABLE_CERT_COMPRESSION == 0,
    };
    var ech_config: EchConfig = .{};
    defer c.free(ech_config.raw);
    var have_ech = false;
    var ech_accepted = false;
    var ech_rejected = false;
    var inner_ch: [16384]u8 = undefined;
    var inner_ch_len: usize = 0;
    var outer_ch: [16384]u8 = undefined;
    var outer_ch_len: usize = 0;
    var ech_sk_e: [32]u8 = @splat(0);
    defer crypto.secureZero(&ech_sk_e, 32);
    var ech_enc: [32]u8 = @splat(0);
    var ech_outer_random: [32]u8 = @splat(0);
    var verify_hostname: ?[*]const u8 = hostname;
    var verify_hostname_len: usize = hostname_len;
    var ech_payload_offset1: usize = 0;
    var ech_payload_len1: usize = 0;
    var ech_grease = false;
    var grease_enc: [32]u8 = @splat(0);
    var grease_payload_offset: usize = 0;
    if (offer_tls13 and hostname != null and hostname_len > 0) {
        have_ech = echConfigLookup(hostname.?, hostname_len, &ech_config);
    }
    if (have_ech) {
        opts.offer_tls12 = false;
        opts.session_ticket12 = null;
        opts.session_ticket12_len = 0;
        var inner_binder_offset: usize = 0;
        var inner_opts = opts;
        inner_opts.ech_inner = true;
        inner_opts.binder_offset = &inner_binder_offset;
        if (!buildClientHello(&inner_opts, &random, &inner_ch, &inner_ch_len)) { setErrMsg(err, errcap, "inner build"); return ERR_TLS; }
        var encoded_ch: [16384]u8 = undefined;
        var encoded_ch_len: usize = 0;
        var encoded_binder_offset: usize = 0;
        var encoded_opts = inner_opts;
        encoded_opts.session_id_len = 0;
        encoded_opts.binder_offset = &encoded_binder_offset;
        if (!buildClientHello(&encoded_opts, &random, &encoded_ch, &encoded_ch_len)) { setErrMsg(err, errcap, "encoded build"); return ERR_TLS; }
        if (have_ticket) {
            if (!fillPskBinder(&ticket, null, 0, &inner_ch, inner_binder_offset)) { setErrMsg(err, errcap, "binder"); return ERR_TLS; }
            _ = c.memcpy(encoded_ch[encoded_binder_offset..].ptr, inner_ch[inner_binder_offset..].ptr, crypto.hashLen(ticket.hash_alg));
        }
        if (!crypto.randomBytes(&ech_sk_e, 32) or !crypto.x25519Base(&ech_sk_e, &ech_enc)) { setErrMsg(err, errcap, "ECH key generation failed"); return ERR_TLS; }
        if (!crypto.randomBytes(&ech_outer_random, 32)) { setErrMsg(err, errcap, "ECH outer random generation failed"); return ERR_TLS; }
        if (!echSealOuter(&opts, &ech_config, &ech_sk_e, &ech_enc, 32, 0, &ech_outer_random, &encoded_ch, encoded_ch_len, hostname_len, &ch_buf, &ch_len, &ech_payload_offset1)) { setErrMsg(err, errcap, "seal outer"); return ERR_TLS; }
        ech_payload_len1 = ch_len - ech_payload_offset1;
        _ = c.memcpy(&outer_ch, &ch_buf, ch_len);
        outer_ch_len = ch_len;
    } else {
        if (offer_tls13 and @atomicLoad(u32, &grease_ech_enabled, .acquire) != 0 and c.getenv("IF_NO_ECH_GREASE") == null and flags & FLAG_DISABLE_GREASE_ECH == 0 and hostname != null and hostname_len > 0 and !isIpLiteral(hostname.?, hostname_len)) {
            if (greaseEchSetup(&opts, &grease_enc)) {
                opts.ech_payload_offset = &grease_payload_offset;
                ech_grease = true;
                conn.ech_grease = true;
                conn.ech_state = 3;
            }
        }
        if (!buildClientHello(&opts, &random, &ch_buf, &ch_len)) { setErrMsg(err, errcap, "failed building ClientHello"); return ERR_TLS; }
        if (ech_grease and !greaseEchFill(&opts, &ch_buf, ch_len, grease_payload_offset)) { setErrMsg(err, errcap, "failed building ECH GREASE extension"); return ERR_TLS; }
        if (have_ticket and !fillPskBinder(&ticket, null, 0, &ch_buf, binder_offset)) { setErrMsg(err, errcap, "failed computing PSK binder"); return ERR_TLS; }
    }
    conn.transcript_len = 0;
    if (have_ech) {
        if (!transcriptAppend(conn, &inner_ch, inner_ch_len)) return abi.ERR_OOM;
    } else if (!transcriptAppend(conn, &ch_buf, ch_len)) return abi.ERR_OOM;
    if (!sendPlainRecord(conn, 22, &ch_buf, ch_len)) {
        setErrMsg(err, errcap, "failed sending ClientHello");
        return abi.ERR_NETWORK;
    }
    var msg: ?[*]u8 = null;
    var msg_len: usize = 0;
    var msg_cap: usize = 0;
    defer c.free(msg);
    if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap)) {
        setErrMsg(err, errcap, "failed reading ServerHello");
        return ERR_TLS;
    }
    if (msg_len < 4 or msg.?[0] != 2) {
        setErrMsg(err, errcap, "server did not send ServerHello");
        return ERR_TLS;
    }
    const selected_version = serverHelloSelectedVersion(msg.?, msg_len);
    if (selected_version != 0x0304) {
        if (have_ech) {
            ech_rejected = true;
            conn.ech_state = 2;
            conn.transcript_len = 0;
            if (!transcriptAppend(conn, &outer_ch, outer_ch_len)) return abi.ERR_OOM;
            const rc12 = doHandshake12(conn, msg.?, msg_len, &ech_config.public_name, ech_config.public_name_len, alpn, alpn_len, anchors, anchor_len, now, insecure, flags, offer_tls13, null, &ch_session_id, ch_session_id_len, if (send_mlkem_share) &kx2 else &kx, err, errcap);
            if (rc12 != abi.OK) return rc12;
            sendAlert(conn, 121);
            echConfigRemove(hostname.?, hostname_len);
            setErrMsg(err, errcap, "ECH rejected, retrying without ECH");
            return ERR_ECH_RETRY;
        }
        if (!offer_tls12) {
            setErrMsg(err, errcap, "server selected TLS 1.2 or below but it is disabled");
            return ERR_TLS;
        }
        return doHandshake12(conn, msg.?, msg_len, hostname, hostname_len, alpn, alpn_len, anchors, anchor_len, now, insecure, flags, offer_tls13, if (have_saved12) &saved12 else null, &ch_session_id, ch_session_id_len, if (send_mlkem_share) &kx2 else &kx, err, errcap);
    }
    if (!offer_tls13) { setErrMsg(err, errcap, "server selected TLS 1.3 but it is disabled"); return ERR_TLS; }
    var sh_info: ServerHelloInfo = undefined;
    if (!parseServerHello(msg.?, msg_len, &ch_session_id, ch_session_id_len, &sh_info)) {
        setErrMsg(err, errcap, "invalid ServerHello");
        return ERR_TLS;
    }
    if (have_ech) {
        var ech_hash_alg: u8 = 0;
        var ech_aead_kind: u8 = 0;
        var ech_key_len: usize = 0;
        if (!suiteParams(sh_info.suite, &ech_hash_alg, &ech_aead_kind, &ech_key_len)) { setErrMsg(err, errcap, "server selected an unsupported cipher suite (ECH)"); return ERR_TLS; }
        var signal: [8]u8 = undefined;
        if (sh_info.is_hrr) {
            if (sh_info.has_ech_hrr_signal and echAcceptanceSignal(ech_hash_alg, &random, &inner_ch, inner_ch_len, msg.?, msg_len, sh_info.ech_hrr_signal_offset, true, &signal) and crypto.ctEqual(&signal, &sh_info.ech_hrr_signal, 8)) {
                ech_accepted = true;
            } else {
                ech_rejected = true;
            }
        } else {
            if (!echAcceptanceSignal(ech_hash_alg, &random, &inner_ch, inner_ch_len, msg.?, msg_len, 30, false, &signal)) { setErrMsg(err, errcap, "failed computing ECH acceptance signal"); return ERR_TLS; }
            if (crypto.ctEqual(&signal, sh_info.server_random[24..].ptr, 8)) {
                ech_accepted = true;
            } else {
                ech_rejected = true;
            }
        }
        if (ech_accepted) {
            conn.ech_state = 1;
        } else {
            conn.ech_state = 2;
            verify_hostname = &ech_config.public_name;
            verify_hostname_len = ech_config.public_name_len;
            conn.transcript_len = 0;
            if (!transcriptAppend(conn, &outer_ch, outer_ch_len)) return abi.ERR_OOM;
        }
    }
    var state: HandshakeState = undefined;
    _ = c.memset(@ptrCast(&state), 0, @sizeOf(HandshakeState));
    if (sh_info.is_hrr) {
        if (sh_info.selected_psk) { setErrMsg(err, errcap, "server selected a PSK in HelloRetryRequest"); return ERR_TLS; }
        conn.suite = sh_info.suite;
        if (!suiteParams(sh_info.suite, &conn.hash_alg, &conn.aead_kind, &conn.key_len)) { setErrMsg(err, errcap, "server selected an unsupported cipher suite in HelloRetryRequest"); return ERR_TLS; }
        const requested_group = sh_info.group;
        if (!generateKeyExchange(requested_group, &kx)) { setErrMsg(err, errcap, "key share generation failed for HelloRetryRequest group"); return ERR_TLS; }
        var hash_buf: [64]u8 = undefined;
        transcriptHash(conn, &hash_buf);
        const hlen = crypto.hashLen(conn.hash_alg);
        var synthetic: [4 + 64]u8 = undefined;
        synthetic[0] = 254;
        synthetic[1] = 0;
        synthetic[2] = 0;
        synthetic[3] = @truncate(hlen);
        _ = c.memcpy(synthetic[4..].ptr, &hash_buf, hlen);
        conn.transcript_len = 0;
        if (!transcriptAppend(conn, &synthetic, 4 + hlen)) return abi.ERR_OOM;
        if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
        opts.kx = &kx;
        opts.kx2 = null;
        opts.cookie = if (sh_info.has_cookie) &sh_info.cookie else null;
        opts.cookie_len = if (sh_info.has_cookie) sh_info.cookie_len else 0;
        if (ech_accepted) {
            var inner2: [16384]u8 = undefined;
            var inner2_len: usize = 0;
            var inner2_binder_offset: usize = 0;
            var inner2_opts = opts;
            inner2_opts.ech_inner = true;
            inner2_opts.binder_offset = &inner2_binder_offset;
            if (!buildClientHello(&inner2_opts, &random, &inner2, &inner2_len)) { setErrMsg(err, errcap, "failed building inner ClientHello after HelloRetryRequest"); return ERR_TLS; }
            var encoded2: [16384]u8 = undefined;
            var encoded2_len: usize = 0;
            var encoded2_binder_offset: usize = 0;
            var encoded2_opts = inner2_opts;
            encoded2_opts.session_id_len = 0;
            encoded2_opts.binder_offset = &encoded2_binder_offset;
            if (!buildClientHello(&encoded2_opts, &random, &encoded2, &encoded2_len)) { setErrMsg(err, errcap, "failed building encoded inner ClientHello after HelloRetryRequest"); return ERR_TLS; }
            if (have_ticket) {
                if (!fillPskBinder(&ticket, conn.transcript.?, conn.transcript_len, &inner2, inner2_binder_offset)) { setErrMsg(err, errcap, "failed computing PSK binder after HelloRetryRequest (ECH)"); return ERR_TLS; }
                _ = c.memcpy(encoded2[encoded2_binder_offset..].ptr, inner2[inner2_binder_offset..].ptr, crypto.hashLen(ticket.hash_alg));
            }
            if (!echSealOuter(&opts, &ech_config, &ech_sk_e, &ech_enc, 0, 1, &ech_outer_random, &encoded2, encoded2_len, hostname_len, &ch_buf, &ch_len, null)) { setErrMsg(err, errcap, "failed sealing ECH outer ClientHello after HelloRetryRequest"); return ERR_TLS; }
            if (!transcriptAppend(conn, &inner2, inner2_len)) return abi.ERR_OOM;
        } else if (ech_rejected) {
            var outer2_opts = opts;
            outer2_opts.hostname = &ech_config.public_name;
            outer2_opts.hostname_len = ech_config.public_name_len;
            outer2_opts.ech_config_id = ech_config.config_id;
            outer2_opts.ech_kdf_id = ech_config.kdf_id;
            outer2_opts.ech_aead_id = ech_config.aead_id;
            outer2_opts.ech_enc = &ech_enc;
            outer2_opts.ech_enc_len = 32;
            outer2_opts.ech_payload_len = ech_payload_len1;
            var payload2_offset: usize = 0;
            outer2_opts.ech_payload_offset = &payload2_offset;
            var grease2_ticket: ?[*]u8 = null;
            defer c.free(grease2_ticket);
            var grease2_binder_offset: usize = 0;
            if (have_ticket) {
                grease2_ticket = abi.allocBytes(@max(opts.psk_ticket_len, 1)) orelse return abi.ERR_OOM;
                if (!crypto.randomBytes(grease2_ticket.?, opts.psk_ticket_len)) { setErrMsg(err, errcap, "ECH GREASE ticket random generation failed after HelloRetryRequest"); return ERR_TLS; }
                outer2_opts.psk_ticket = grease2_ticket;
                outer2_opts.binder_offset = &grease2_binder_offset;
            }
            if (!buildClientHello(&outer2_opts, &ech_outer_random, &ch_buf, &ch_len)) { setErrMsg(err, errcap, "failed building outer ClientHello after HelloRetryRequest"); return ERR_TLS; }
            if (payload2_offset == 0 or payload2_offset + ech_payload_len1 > ch_len) { setErrMsg(err, errcap, "invalid ECH GREASE payload offset after HelloRetryRequest"); return ERR_TLS; }
            _ = c.memcpy(ch_buf[payload2_offset..].ptr, outer_ch[ech_payload_offset1..].ptr, ech_payload_len1);
            if (have_ticket and !crypto.randomBytes(ch_buf[grease2_binder_offset..].ptr, opts.psk_binder_len)) { setErrMsg(err, errcap, "ECH GREASE binder random generation failed after HelloRetryRequest"); return ERR_TLS; }
            if (!transcriptAppend(conn, &ch_buf, ch_len)) return abi.ERR_OOM;
        } else {
            if (ech_grease) {
                opts.ech_enc_len = 0;
                opts.ech_payload_offset = &grease_payload_offset;
            }
            if (!buildClientHello(&opts, &random, &ch_buf, &ch_len)) { setErrMsg(err, errcap, "failed building ClientHello after HelloRetryRequest"); return ERR_TLS; }
            if (ech_grease and !greaseEchFill(&opts, &ch_buf, ch_len, grease_payload_offset)) { setErrMsg(err, errcap, "failed building ECH GREASE extension after HelloRetryRequest"); return ERR_TLS; }
            if (have_ticket and !fillPskBinder(&ticket, conn.transcript.?, conn.transcript_len, &ch_buf, binder_offset)) { setErrMsg(err, errcap, "failed computing PSK binder after HelloRetryRequest"); return ERR_TLS; }
            if (!transcriptAppend(conn, &ch_buf, ch_len)) return abi.ERR_OOM;
        }
        if (!sendPlainRecord(conn, 22, &ch_buf, ch_len)) return abi.ERR_NETWORK;
        if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap)) {
            setErrMsg(err, errcap, "failed reading ServerHello after HelloRetryRequest");
            return ERR_TLS;
        }
        if (!parseServerHello(msg.?, msg_len, &ch_session_id, ch_session_id_len, &sh_info) or sh_info.is_hrr or sh_info.suite != conn.suite or sh_info.group != requested_group) {
            setErrMsg(err, errcap, "invalid ServerHello after HelloRetryRequest");
            return ERR_TLS;
        }
        if (ech_accepted) {
            var signal: [8]u8 = undefined;
            if (!echAcceptanceSignal(conn.hash_alg, &random, conn.transcript.?, conn.transcript_len, msg.?, msg_len, 30, false, &signal)) { setErrMsg(err, errcap, "failed computing ECH acceptance signal after HelloRetryRequest"); return ERR_TLS; }
            if (!crypto.ctEqual(&signal, sh_info.server_random[24..].ptr, 8)) {
                setErrMsg(err, errcap, "ECH acceptance signal mismatch after HelloRetryRequest");
                return ERR_TLS;
            }
        }
    }
    conn.version = 0x0304;
    conn.record_version = 0x0303;
    conn.suite = sh_info.suite;
    if (!suiteParams(sh_info.suite, &conn.hash_alg, &conn.aead_kind, &conn.key_len)) { setErrMsg(err, errcap, "server selected an unsupported cipher suite"); return ERR_TLS; }
    _ = c.memcpy(&conn.server_random, &sh_info.server_random, 32);
    const psk_accepted = sh_info.selected_psk;
    if (psk_accepted and !have_ticket) { setErrMsg(err, errcap, "server accepted a PSK that was not offered"); return ERR_TLS; }
    if (psk_accepted and ech_rejected) { setErrMsg(err, errcap, "server accepted a PSK with rejected ECH"); return ERR_TLS; }
    if (psk_accepted and ticket.hash_alg != conn.hash_alg) { setErrMsg(err, errcap, "accepted PSK hash does not match cipher suite"); return ERR_TLS; }
    conn.resumed = psk_accepted;
    if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
    var shared: [256]u8 = undefined;
    var shared_len: usize = 0;
    const selected_kx: *const KeyExchange = if (sh_info.group == kx.group) &kx else if (send_mlkem_share and sh_info.group == kx2.group) &kx2 else {
        setErrMsg(err, errcap, "server selected a group without a key share");
        return ERR_TLS;
    };
    if (!computeSharedSecret(selected_kx, &sh_info.peer_key, sh_info.peer_key_len, &shared, &shared_len)) {
        setErrMsg(err, errcap, "key exchange failed");
        return ERR_TLS;
    }
    if (psk_accepted) {
        if (!hkdfExtract(conn.hash_alg, null, 0, &ticket.psk, ticket.psk_len, &state.early_secret)) { setErrMsg(err, errcap, "failed deriving early secret from PSK"); return ERR_TLS; }
    } else {
        var zeros: [64]u8 = @splat(0);
        if (!hkdfExtract(conn.hash_alg, null, 0, &zeros, crypto.hashLen(conn.hash_alg), &state.early_secret)) { setErrMsg(err, errcap, "failed deriving early secret"); return ERR_TLS; }
    }
    if (!deriveHandshakeSecrets(conn, &state, &shared, shared_len)) { setErrMsg(err, errcap, "failed deriving handshake secrets"); return ERR_TLS; }
    crypto.secureZero(&shared, 256);
    if (!deriveTrafficKeys(conn, &state.server_hs_secret, &conn.recv_key, &conn.recv_iv)) { setErrMsg(err, errcap, "failed deriving server handshake traffic keys"); return ERR_TLS; }
    if (!deriveTrafficKeys(conn, &state.client_hs_secret, &conn.send_key, &conn.send_iv)) { setErrMsg(err, errcap, "failed deriving client handshake traffic keys"); return ERR_TLS; }
    conn.have_recv_keys = true;
    conn.have_send_keys = true;
    conn.recv_seq = 0;
    conn.send_seq = 0;
    if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap) or msg_len < 4 or msg.?[0] != 8) {
        setErrMsg(err, errcap, "failed reading EncryptedExtensions");
        return ERR_TLS;
    }
    if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
    if (!parseEncryptedExtensions(conn, msg.?, msg_len, alpn, alpn_len)) {
        setErrMsg(err, errcap, "invalid EncryptedExtensions or ALPN mismatch");
        return ERR_TLS;
    }
    if (psk_accepted) {
        if (conn.alpn_len == 0 and ticket.alpn_len > 0) {
            _ = c.memcpy(&conn.alpn, &ticket.alpn, ticket.alpn_len);
            conn.alpn_len = ticket.alpn_len;
        }
        if (hostname != null and hostname_len > 0 and hostname_len <= 253) {
            _ = c.memcpy(&conn.peer_name, hostname.?, hostname_len);
            conn.peer_name_len = hostname_len;
        }
    } else {
        if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap)) {
            setErrMsg(err, errcap, "failed reading certificate flight");
            return ERR_TLS;
        }
        if (msg_len >= 4 and msg.?[0] == 13) {
            if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
            if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap)) { setErrMsg(err, errcap, "failed reading certificate flight after CertificateRequest"); return ERR_TLS; }
        }
        if (msg_len < 4 or (msg.?[0] != 11 and msg.?[0] != 25)) {
            setErrMsg(err, errcap, "server did not send Certificate");
            return ERR_TLS;
        }
        if (msg.?[0] == 25 and flags & FLAG_DISABLE_CERT_COMPRESSION != 0) { setErrMsg(err, errcap, "server sent a compressed certificate that was not offered"); return ERR_TLS; }
        if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
        var cert_copy: ?[*]u8 = null;
        var cert_copy_len: usize = msg_len;
        if (msg.?[0] == 25) {
            if (!expandCompressedCertificate(msg.?, msg_len, &cert_copy, &cert_copy_len)) {
                setErrMsg(err, errcap, "failed decompressing certificate chain");
                return ERR_CERT;
            }
        } else {
            cert_copy = abi.allocBytes(msg_len) orelse return abi.ERR_OOM;
            _ = c.memcpy(cert_copy.?, msg.?, msg_len);
        }
        defer c.free(cert_copy);
        var chain: [16]Cert = undefined;
        var chain_len: usize = 0;
        var ocsp: ?[*]const u8 = null;
        var ocsp_len: usize = 0;
        if (!parseCertificateMessage(cert_copy.?, cert_copy_len, true, &chain, 16, &chain_len, &ocsp, &ocsp_len)) {
            setErrMsg(err, errcap, "failed parsing certificate chain");
            return ERR_CERT;
        }
        if (!insecure) {
            if (verifyChainCerts(&chain, chain_len, anchors, anchor_len, verify_hostname, verify_hostname_len, now, err, errcap) != abi.OK) return ERR_CERT;
            const ocsp_rc = checkOcspStaple(conn, ocsp, ocsp_len, &chain[0], &chain, chain_len, anchors, anchor_len, now, insecure, flags, err, errcap);
            if (ocsp_rc != abi.OK) return ocsp_rc;
        }
        if (hostname != null and hostname_len > 0 and hostname_len <= 253) {
            _ = c.memcpy(&conn.peer_name, hostname.?, hostname_len);
            conn.peer_name_len = hostname_len;
        }
        var leaf = chain[0];
        if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap) or msg_len < 4 or msg.?[0] != 15) {
            setErrMsg(err, errcap, "server did not send CertificateVerify");
            return ERR_TLS;
        }
        if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
        const cv_body_len = (@as(usize, msg.?[1]) << 16) | (@as(usize, msg.?[2]) << 8) | msg.?[3];
        if (cv_body_len + 4 != msg_len or cv_body_len < 4) { setErrMsg(err, errcap, "invalid CertificateVerify length"); return ERR_TLS; }
        if (!insecure) {
            var th: [64]u8 = undefined;
            var ctx = crypto.HashCtx.init(conn.hash_alg);
            if (conn.transcript_len > msg_len) ctx.update(conn.transcript.?, conn.transcript_len - msg_len);
            ctx.final(&th);
            if (!verifyCertificateVerify(&leaf, msg.?, msg_len, &th, conn.hash_alg)) {
                setErrMsg(err, errcap, "CertificateVerify signature verification failed");
                return ERR_CERT;
            }
        }
    }
    if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap) or msg_len != 4 + crypto.hashLen(conn.hash_alg) or msg.?[0] != 20) {
        setErrMsg(err, errcap, "server did not send Finished");
        return ERR_TLS;
    }
    {
        var th: [64]u8 = undefined;
        transcriptHash(conn, &th);
        var expected: [64]u8 = undefined;
        if (!finishedVerifyData(conn.hash_alg, &state.server_hs_secret, &th, &expected)) { setErrMsg(err, errcap, "failed computing server Finished verify data"); return ERR_TLS; }
        if (!crypto.ctEqual(&expected, msg.? + 4, crypto.hashLen(conn.hash_alg))) {
            setErrMsg(err, errcap, "server Finished verification failed");
            return ERR_TLS;
        }
    }
    if (!transcriptAppend(conn, msg.?, msg_len)) return abi.ERR_OOM;
    if (!deriveMasterSecret(conn, &state)) { setErrMsg(err, errcap, "failed deriving master secret"); return ERR_TLS; }
    {
        var th: [64]u8 = undefined;
        transcriptHash(conn, &th);
        if (!deriveApplicationSecrets(conn, &state, &th)) { setErrMsg(err, errcap, "failed deriving application traffic secrets"); return ERR_TLS; }
        if (!deriveSecret(conn.hash_alg, &state.master_secret, "res master", &th, &conn.resumption_secret)) { setErrMsg(err, errcap, "failed deriving resumption master secret"); return ERR_TLS; }
        conn.have_resumption_secret = true;
    }
    {
        var th: [64]u8 = undefined;
        transcriptHash(conn, &th);
        var finished: [4 + 64]u8 = undefined;
        finished[0] = 20;
        finished[1] = 0;
        finished[2] = 0;
        finished[3] = @truncate(crypto.hashLen(conn.hash_alg));
        if (!finishedVerifyData(conn.hash_alg, &state.client_hs_secret, &th, finished[4..].ptr)) { setErrMsg(err, errcap, "failed computing client Finished verify data"); return ERR_TLS; }
        if (!sendProtectedRecord(conn, 22, &finished, 4 + crypto.hashLen(conn.hash_alg))) return abi.ERR_NETWORK;
        if (!transcriptAppend(conn, &finished, 4 + crypto.hashLen(conn.hash_alg))) return abi.ERR_OOM;
        var rth: [64]u8 = undefined;
        transcriptHash(conn, &rth);
        if (!deriveSecret(conn.hash_alg, &state.master_secret, "res master", &rth, &conn.resumption_secret)) { setErrMsg(err, errcap, "failed deriving resumption master secret after client Finished"); return ERR_TLS; }
        conn.have_resumption_secret = true;
    }
    if (!deriveTrafficKeys(conn, &conn.client_app_secret, &conn.send_key, &conn.send_iv)) { setErrMsg(err, errcap, "failed deriving client application traffic keys"); return ERR_TLS; }
    if (!deriveTrafficKeys(conn, &conn.server_app_secret, &conn.recv_key, &conn.recv_iv)) { setErrMsg(err, errcap, "failed deriving server application traffic keys"); return ERR_TLS; }
    conn.send_seq = 0;
    conn.recv_seq = 0;
    conn.handshake_done = true;
    if (ech_rejected) {
        sendAlert(conn, 121);
        if (conn.ech_retry_configs != null and conn.ech_retry_configs_len > 0) {
            if (!echConfigReplace(hostname.?, hostname_len, conn.ech_retry_configs.?, conn.ech_retry_configs_len)) {
                echConfigRemove(hostname.?, hostname_len);
            }
        } else {
            echConfigRemove(hostname.?, hostname_len);
        }
        setErrMsg(err, errcap, "ECH rejected, retrying with updated configuration");
        return ERR_ECH_RETRY;
    }
    return abi.OK;
}
const ERR_CRYPTO_ALERT: c_int = -9;
fn freeConn(conn: *Conn) void {
    c.free(conn.ech_retry_configs);
    c.free(conn.quic_peer_tp);
    c.free(conn.transcript);
    c.free(conn.hs_stream);
    c.free(conn.app_buf);
    c.free(conn.rx_payload);
    crypto.secureZero(@ptrCast(conn), @sizeOf(Conn));
    c.free(conn);
}
fn connectCommon(fd: Sock, hostname: ?[*]const u8, hostname_len: usize, opts: ?*const TlsOptions, out: *?*Conn, err: ?[*]u8, errcap: usize) c_int {
    out.* = null;
    const conn = abi.create(Conn) orelse {
        closeSock(fd);
        setErrMsg(err, errcap, "out of memory");
        return abi.ERR_OOM;
    };
    conn.fd = fd;
    conn.eof = false;
    conn.version = 0x0304;
    conn.record_version = 0x0303;
    conn.ocsp_status = -1;
    if (hostname_len > 255) {
        setErrMsg(err, errcap, "hostname too long");
        closeSock(fd);
        freeConn(conn);
        return abi.ERR_INVALID;
    }
    if (hostname) |h| {
        for (h[0..hostname_len]) |ch| {
            if (ch <= 0x20 or ch == 0x7f or ch == '/' or ch == '?' or ch == '#' or ch == '@' or ch == '[' or ch == ']' or ch == '\\') {
                setErrMsg(err, errcap, "invalid hostname");
                closeSock(fd);
                freeConn(conn);
                return abi.ERR_INVALID;
            }
        }
    }
    if (hostname) |h| {
        _ = c.memcpy(&conn.hostname_buf, h, hostname_len);
        conn.hostname_buf[hostname_len] = 0;
        conn.hostname_len = hostname_len;
    }
    var alpn: ?[*]const u8 = "http/1.1";
    var alpn_len: usize = 8;
    var insecure = false;
    var now = nowUnix();
    if (opts) |o| {
        if (o.alpn) |a| {
            alpn_len = c.strlen(a);
            alpn = if (alpn_len == 0) null else a;
            if (alpn_len > 1024) {
                setErrMsg(err, errcap, "alpn too long");
                closeSock(fd);
                freeConn(conn);
                return abi.ERR_INVALID;
            }
            var astart: usize = 0;
            while (astart < alpn_len) {
                var aend = astart;
                while (aend < alpn_len and a[aend] != ',') aend += 1;
                if (aend == astart or aend - astart > 255) {
                    setErrMsg(err, errcap, "invalid alpn");
                    closeSock(fd);
                    freeConn(conn);
                    return abi.ERR_INVALID;
                }
                for (a[astart..aend]) |ch| {
                    if (ch <= 0x20 or ch == 0x7f) {
                        setErrMsg(err, errcap, "invalid alpn");
                        closeSock(fd);
                        freeConn(conn);
                        return abi.ERR_INVALID;
                    }
                }
                astart = aend + 1;
                if (astart == alpn_len) {
                    setErrMsg(err, errcap, "invalid alpn");
                    closeSock(fd);
                    freeConn(conn);
                    return abi.ERR_INVALID;
                }
            }
        }
        insecure = (o.flags & FLAG_INSECURE_SKIP_VERIFY) != 0;
        if (o.now_unix != 0) now = o.now_unix;
    }
    var anchor_buf: ?[*]u8 = null;
    var anchor_buf_len: usize = 0;
    var anchor_buf_cap: usize = 0;
    var owned_anchors: ?[*]Cert = null;
    var anchors: ?[*]Cert = null;
    var anchor_len: usize = 0;
    defer c.free(anchor_buf);
    defer c.free(owned_anchors);
    if (!insecure) {
        if (hostname == null or hostname_len == 0) {
            setErrMsg(err, errcap, "hostname is required for certificate verification");
            closeSock(fd);
            freeConn(conn);
            return ERR_CERT;
        }
        if (!loadAnchorsShared(opts, &anchors, &anchor_len) and !loadAnchorsOwned(opts, &anchor_buf, &anchor_buf_len, &anchor_buf_cap, &owned_anchors, &anchors, &anchor_len)) {
            setErrMsg(err, errcap, "no valid trust anchor supplied");
            closeSock(fd);
            freeConn(conn);
            return ERR_CERT;
        }
    }
    const hs_timeout: i64 = if (opts) |o| (if (o.timeout_ms > 0) o.timeout_ms else 15000) else 15000;
    conn.handshake_deadline_ms = nowMonoMs() + hs_timeout;
    const rc = doHandshake(conn, hostname, hostname_len, alpn, alpn_len, anchors orelse @ptrCast(@constCast(&[_]Cert{})), anchor_len, now, insecure, if (opts) |o| o.flags else 0, err, errcap);
    conn.handshake_deadline_ms = 0;
    setSocketTimeout(fd, @intCast(hs_timeout));
    if (rc != abi.OK) {
        _ = shutdown(fd, 2);
        closeSock(fd);
        freeConn(conn);
        return rc;
    }
    out.* = conn;
    return abi.OK;
}
fn setSocketTimeout(fd: Sock, timeout_ms: c_int) void {
    if (timeout_ms <= 0) return;
    if (comptime builtin.os.tag == .windows) {
        var ms: u32 = @intCast(timeout_ms);
        _ = setsockopt(fd, 0xffff, 0x1006, &ms, @sizeOf(u32));
        _ = setsockopt(fd, 0xffff, 0x1005, &ms, @sizeOf(u32));
        return;
    }
    const sol_socket: c_int = sol_socket_c;
    const rcvtimeo: c_int = so_rcvtimeo_c;
    const sndtimeo: c_int = so_sndtimeo_c;
    var tv: Timeval = undefined;
    tv.sec = @divTrunc(timeout_ms, 1000);
    if (comptime os_is_apple) {
        tv.usec = @intCast(@mod(timeout_ms, 1000) * 1000);
    } else {
        tv.usec = @mod(timeout_ms, 1000) * 1000;
    }
    _ = setsockopt(fd, sol_socket, rcvtimeo, &tv, @sizeOf(Timeval));
    _ = setsockopt(fd, sol_socket, sndtimeo, &tv, @sizeOf(Timeval));
}
export fn if_tls_fd(conn_in: ?*const Conn) callconv(.c) c_int {
    const conn = conn_in orelse return -1;
    if (comptime builtin.os.tag == .windows) return @bitCast(@as(u32, @truncate(conn.fd)));
    return conn.fd;
}
export fn if_tls_set_recv_timeout(conn_in: ?*Conn, timeout_ms: c_int) callconv(.c) void {
    const conn = conn_in orelse return;
    if (timeout_ms <= 0) return;
    if (comptime builtin.os.tag == .windows) {
        var ms: u32 = @intCast(timeout_ms);
        _ = setsockopt(conn.fd, 0xffff, 0x1006, &ms, @sizeOf(u32));
        return;
    }
    const sol_socket: c_int = sol_socket_c;
    const rcvtimeo: c_int = so_rcvtimeo_c;
    var tv: Timeval = undefined;
    tv.sec = @divTrunc(timeout_ms, 1000);
    if (comptime os_is_apple) {
        tv.usec = @intCast(@mod(timeout_ms, 1000) * 1000);
    } else {
        tv.usec = @mod(timeout_ms, 1000) * 1000;
    }
    _ = setsockopt(conn.fd, sol_socket, rcvtimeo, &tv, @sizeOf(Timeval));
}
export fn if_tls_connect(host: ?[*:0]const u8, port: c_int, opts: ?*const TlsOptions, out: ?*?*Conn, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out_ptr = out orelse return abi.ERR_INVALID;
    out_ptr.* = null;
    const host_z = host orelse return abi.ERR_INVALID;
    if (port <= 0 or port > 65535) return abi.ERR_INVALID;
    var attempt: usize = 0;
    while (attempt < 2) : (attempt += 1) {
    const dns_budget: i64 = if (opts != null and opts.?.timeout_ms > 0) @min(@as(i64, opts.?.timeout_ms), 5000) else 5000;
    const result: ?*AddrInfo = if (ensureWinsock()) tlsResolveWithDeadline(host_z, port, dns_budget) else null;
    if (result == null) {
        setErrMsg(err, errcap, "name resolution failed");
        return abi.ERR_NETWORK;
    }
    const timeout_ms: c_int = if (opts) |o| o.timeout_ms else 0;
    const fd = tlsConnectHappy(result.?, timeout_ms);
    freeaddrinfo(result);
    if (fd == invalid_sock) {
        setErrMsg(err, errcap, "connection failed");
        return abi.ERR_NETWORK;
    }
    var hostname: ?[*]const u8 = host_z;
    var hostname_len = c.strlen(host_z);
    if (opts) |o| {
        if (o.hostname) |h| {
            hostname = h;
            hostname_len = c.strlen(h);
        }
    }
    const rc = connectCommon(fd, hostname, hostname_len, opts, out_ptr, err, errcap);
    if (rc == ERR_ECH_RETRY and attempt == 0) continue;
    return rc;
    }
    return ERR_ECH_RETRY;
}
export fn if_tls_connect_fd(fd: c_int, opts: ?*const TlsOptions, out: ?*?*Conn, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out_ptr = out orelse return abi.ERR_INVALID;
    out_ptr.* = null;
    if (fd < 0) return abi.ERR_INVALID;
    if (!ensureWinsock()) return abi.ERR_NETWORK;
    const sock: Sock = @intCast(@as(u32, @bitCast(fd)));
    if (opts) |o| setSocketTimeout(sock, o.timeout_ms);
    var hostname: ?[*]const u8 = null;
    var hostname_len: usize = 0;
    if (opts) |o| {
        if (o.hostname) |h| {
            hostname = h;
            hostname_len = c.strlen(h);
        }
    }
    return connectCommon(sock, hostname, hostname_len, opts, out_ptr, err, errcap);
}
fn updateTrafficSecret(conn: *Conn, is_client: bool) bool {
    const hlen = crypto.hashLen(conn.hash_alg);
    var new_secret: [64]u8 = undefined;
    const old = if (is_client) &conn.client_app_secret else &conn.server_app_secret;
    if (!crypto.hkdfExpandLabel(conn.hash_alg, old, "traffic upd", @ptrCast(&[_]u8{0}), 0, &new_secret, hlen)) return false;
    if (is_client) {
        conn.client_app_secret = new_secret;
        if (!deriveTrafficKeys(conn, &conn.client_app_secret, &conn.send_key, &conn.send_iv)) return false;
        conn.send_seq = 0;
    } else {
        conn.server_app_secret = new_secret;
        if (!deriveTrafficKeys(conn, &conn.server_app_secret, &conn.recv_key, &conn.recv_iv)) return false;
        conn.recv_seq = 0;
    }
    return true;
}
fn processPostHandshake(conn: *Conn) bool {
    var pos: usize = 0;
    defer {
        if (pos > 0) {
            const remaining = conn.hs_len - pos;
            if (remaining > 0) _ = c.memmove(conn.hs_stream.?, conn.hs_stream.? + pos, remaining);
            conn.hs_len = remaining;
            compactBuf(&conn.hs_stream, conn.hs_len, &conn.hs_cap);
        }
    }
    while (conn.hs_len - pos >= 4) {
        const msg_len = (@as(usize, conn.hs_stream.?[pos + 1]) << 16) | (@as(usize, conn.hs_stream.?[pos + 2]) << 8) | conn.hs_stream.?[pos + 3];
        if (msg_len > 512 * 1024) return false;
        if (conn.hs_len - pos < 4 + msg_len) return true;
        const msg_type = conn.hs_stream.?[pos];
        var requested: u8 = 0;
        if (msg_type == 24) {
            if (conn.version != 0x0304 or msg_len != 1) return false;
            conn.key_updates += 1;
            if (conn.key_updates > 8192) return false;
            requested = conn.hs_stream.?[pos + 4];
            if (requested > 1) return false;
        } else if (msg_type == 4) {
            const body = conn.hs_stream.? + pos + 4;
            if (conn.version == 0x0304) {
                if (msg_len < 4 + 4 + 1 + 2 + 2) return false;
                const lifetime = (@as(u32, body[0]) << 24) | (@as(u32, body[1]) << 16) | (@as(u32, body[2]) << 8) | body[3];
                const age_add = (@as(u32, body[4]) << 24) | (@as(u32, body[5]) << 16) | (@as(u32, body[6]) << 8) | body[7];
                const nonce_len = body[8];
                var npos: usize = 9 + nonce_len;
                if (npos + 2 > msg_len) return false;
                const ticket_len = getU16(body, npos);
                npos += 2;
                if (npos + ticket_len + 2 > msg_len) return false;
                const ext_len = getU16(body, npos + ticket_len);
                if (npos + ticket_len + 2 + ext_len != msg_len) return false;
                if (ticket_len == 0) return false;
                var max_early: u32 = 0;
                var seen_early = false;
                var epos = npos + ticket_len + 2;
                const eend = epos + ext_len;
                while (epos + 4 <= eend) {
                    const etype = getU16(body, epos);
                    const elen = getU16(body, epos + 2);
                    epos += 4;
                    if (epos + elen > eend) return false;
                    if (etype == 42) {
                        if (seen_early) return false;
                        seen_early = true;
                        if (elen != 4) return false;
                        max_early = (@as(u32, body[epos]) << 24) | (@as(u32, body[epos + 1]) << 16) | (@as(u32, body[epos + 2]) << 8) | body[epos + 3];
                    }
                    epos += elen;
                }
                if (epos != eend) return false;
                if (lifetime > 0 and lifetime <= 604800 and conn.tickets_received < 32) {
                    conn.tickets_received += 1;
                    ticket13Store(conn, body + npos, ticket_len, lifetime, age_add, body + 9, nonce_len, max_early);
                }
            } else {
                if (msg_len < 6) return false;
                const ticket_len = getU16(body, 4);
                if (6 + ticket_len != msg_len) return false;
                session12Store(conn, body + 6, ticket_len);
            }
        } else {
            return false;
        }
        pos += 4 + msg_len;
        if (msg_type == 24) {
            if (!updateTrafficSecret(conn, false)) return false;
            if (requested == 1) {
                const ku = [5]u8{ 24, 0, 0, 1, 0 };
                if (!sendProtectedRecord(conn, 22, &ku, 5)) return false;
                if (!updateTrafficSecret(conn, true)) return false;
            }
        }
    }
    return true;
}
var tls_read_retry_count: u64 = 0;
var tls_read_retry_timeout_count: u64 = 0;
var tls_read_retry_idle_count: u64 = 0;
fn tlsReadRetryTimeout() isize {
    _ = @atomicRmw(u64, &tls_read_retry_count, .Add, 1, .acq_rel);
    _ = @atomicRmw(u64, &tls_read_retry_timeout_count, .Add, 1, .acq_rel);
    return -2;
}
fn tlsReadRetryIdle() isize {
    _ = @atomicRmw(u64, &tls_read_retry_count, .Add, 1, .acq_rel);
    _ = @atomicRmw(u64, &tls_read_retry_idle_count, .Add, 1, .acq_rel);
    return -2;
}
export fn if_tls_read(conn_in: ?*Conn, buf: ?[*]u8, cap: usize) callconv(.c) isize {
    const conn = conn_in orelse return -1;
    const out = buf orelse return -1;
    if (cap == 0) return -1;
    var idle_records: usize = 0;
    while (true) {
        if (conn.app_len > conn.app_pos) {
            const available = conn.app_len - conn.app_pos;
            const take = @min(available, cap);
            _ = c.memcpy(out, conn.app_buf.? + conn.app_pos, take);
            conn.app_pos += take;
            if (conn.app_pos == conn.app_len) {
                conn.app_pos = 0;
                conn.app_len = 0;
                compactBuf(&conn.app_buf, 0, &conn.app_cap);
            }
            return @intCast(take);
        }
        if (conn.eof) return 0;
        var plain: [18944]u8 = undefined;
        const result = recvRecord(conn, &plain, 18944) orelse return -1;
        if (result.kind == 255) return tlsReadRetryTimeout();
        if (result.kind == 0) return 0;
        if (result.kind == 20) {
            idle_records += 1;
            if (idle_records >= 64) return tlsReadRetryIdle();
            continue;
        }
        if (result.kind == 21) {
            conn.eof = true;
            if (result.len >= 2 and plain[1] == 0) return 0;
            conn.rx_broken = true;
            return -1;
        }
        if (result.kind == 22) {
            if (result.len > 1048576 or conn.hs_len > 1048576 - result.len or !appendBuf(&conn.hs_stream, &conn.hs_len, &conn.hs_cap, &plain, result.len) or !processPostHandshake(conn)) {
                conn.rx_broken = true;
                conn.eof = true;
                return -1;
            }
            idle_records += 1;
            if (idle_records >= 64) return tlsReadRetryIdle();
            continue;
        }
        if (result.kind != 23) {
            conn.rx_broken = true;
            conn.eof = true;
            return -1;
        }
        if (result.len == 0) {
            idle_records += 1;
            if (idle_records >= 64) return tlsReadRetryIdle();
            continue;
        }
        if (!growBuf(&conn.app_buf, &conn.app_cap, result.len)) {
            conn.rx_broken = true;
            conn.eof = true;
            return -1;
        }
        _ = c.memcpy(conn.app_buf.?, &plain, result.len);
        conn.app_pos = 0;
        conn.app_len = result.len;
    }
}
export fn if_tls_write(conn_in: ?*Conn, buf: ?[*]const u8, len: usize) callconv(.c) isize {
    const conn = conn_in orelse return -1;
    if (len == 0) return 0;
    const data = buf orelse return -1;
    if (!conn.handshake_done or conn.close_sent or conn.rx_broken) return -1;
    if (len > 1073741824) return -1;
    if (!sendProtectedRecord(conn, 23, data, len)) return -1;
    return @intCast(len);
}
export fn if_tls_close(conn_in: ?*Conn) callconv(.c) void {
    const conn = conn_in orelse return;
    if (conn.handshake_done and !conn.close_sent) {
        const alert = [2]u8{ 1, 0 };
        _ = sendProtectedRecord(conn, 21, &alert, 2);
        conn.close_sent = true;
    }
    _ = shutdown(conn.fd, 2);
    closeSock(conn.fd);
    freeConn(conn);
}
export fn if_tls_free(conn_in: ?*Conn) callconv(.c) void {
    const conn = conn_in orelse return;
    closeSock(conn.fd);
    freeConn(conn);
}
export fn if_tls_cipher_suite(conn_in: ?*const Conn) callconv(.c) c_int {
    const conn = conn_in orelse return 0;
    return conn.suite;
}
export fn if_tls_version(conn_in: ?*const Conn) callconv(.c) c_int {
    const conn = conn_in orelse return 0;
    return conn.version;
}
export fn if_tls_session_resumed(conn_in: ?*const Conn) callconv(.c) bool {
    const conn = conn_in orelse return false;
    return conn.resumed;
}
export fn if_tls_ocsp_status(conn_in: ?*const Conn) callconv(.c) c_int {
    const conn = conn_in orelse return -1;
    return conn.ocsp_status;
}
export fn if_tls_alpn(conn_in: ?*const Conn) callconv(.c) ?[*:0]const u8 {
    const conn = conn_in orelse return null;
    if (conn.alpn_len == 0) return null;
    return @ptrCast(&conn.alpn);
}
export fn if_tls_peer_name(conn_in: ?*const Conn) callconv(.c) ?[*:0]const u8 {
    const conn = conn_in orelse return null;
    if (conn.peer_name_len == 0) return null;
    return @ptrCast(&conn.peer_name);
}
export fn if_x509_verify(chain_der: ?[*]const u8, chain_len: usize, anchors_der: ?[*]const u8, anchors_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const chain_data = chain_der orelse return abi.ERR_INVALID;
    const anchor_data = anchors_der orelse return abi.ERR_INVALID;
    var chain: [16]Cert = undefined;
    var anchors_opt: ?[*]Cert = null;
    var anchor_count: usize = 0;
    if (!allocAnchors(anchor_data, anchors_len, &anchors_opt, &anchor_count)) {
        setErrMsg(err, errcap, "invalid trust anchor encoding");
        return ERR_CERT;
    }
    const anchors = anchors_opt.?;
    defer c.free(anchors);
    const chain_count = parseDerList(chain_data, chain_len, &chain, 16) orelse {
        setErrMsg(err, errcap, "invalid certificate chain encoding");
        return ERR_CERT;
    };
    const now = if (now_unix != 0) now_unix else nowUnix();
    if (hostname) |h| {
        return verifyChainCerts(&chain, chain_count, anchors, anchor_count, h, c.strlen(h), now, err, errcap);
    }
    return verifyChainCerts(&chain, chain_count, anchors, anchor_count, null, 0, now, err, errcap);
}
export fn if_x509_verify_pem(chain_pem: ?[*]const u8, chain_len: usize, anchors_pem: ?[*]const u8, anchors_len: usize, hostname: ?[*:0]const u8, now_unix: i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const chain_data = chain_pem orelse return abi.ERR_INVALID;
    const anchor_data = anchors_pem orelse return abi.ERR_INVALID;
    var chain_buf: ?[*]u8 = null;
    var chain_buf_len: usize = 0;
    var chain_buf_cap: usize = 0;
    var anchor_buf: ?[*]u8 = null;
    var anchor_buf_len: usize = 0;
    var anchor_buf_cap: usize = 0;
    defer c.free(chain_buf);
    defer c.free(anchor_buf);
    if (!pemDecodeAll(chain_data, chain_len, &chain_buf, &chain_buf_len, &chain_buf_cap)) {
        setErrMsg(err, errcap, "invalid certificate PEM");
        return ERR_CERT;
    }
    if (!pemDecodeAll(anchor_data, anchors_len, &anchor_buf, &anchor_buf_len, &anchor_buf_cap)) {
        setErrMsg(err, errcap, "invalid trust anchor PEM");
        return ERR_CERT;
    }
    return if_x509_verify(chain_buf.?, chain_buf_len, anchor_buf.?, anchor_buf_len, hostname, now_unix, err, errcap);
}
export fn if_x509_hostname_matches(pattern: ?[*:0]const u8, hostname: ?[*:0]const u8) callconv(.c) bool {
    const p = pattern orelse return false;
    const h = hostname orelse return false;
    return hostnameMatches(p, c.strlen(p), h, c.strlen(h));
}
export fn if_tls_record_seal(kind: c_int, key: ?[*]const u8, iv: ?[*]const u8, seq: u64, content_type: c_int, plain: ?[*]const u8, len: usize, out: ?[*]u8, out_len: ?*usize) callconv(.c) c_int {
    if (kind < 0 or kind > 2 or content_type < 0 or content_type > 255 or len > 16384) return abi.ERR_INVALID;
    const k = key orelse return abi.ERR_INVALID;
    const v = iv orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const p: [*]const u8 = if (len == 0) @ptrCast(&[_]u8{0}) else (plain orelse return abi.ERR_INVALID);
    const total = recordSeal(@intCast(kind), k, v, seq, @intCast(content_type), p, len, o);
    if (out_len) |ol| ol.* = total;
    return abi.OK;
}
export fn if_tls_record_open(kind: c_int, key: ?[*]const u8, iv: ?[*]const u8, seq: u64, record: ?[*]const u8, record_len: usize, out: ?[*]u8, out_len: ?*usize, out_type: ?*c_int) callconv(.c) c_int {
    if (kind < 0 or kind > 2) return abi.ERR_INVALID;
    const k = key orelse return abi.ERR_INVALID;
    const v = iv orelse return abi.ERR_INVALID;
    const r = record orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var inner_type: u8 = 0;
    const plain_len = recordOpen(@intCast(kind), k, v, seq, r, record_len, o, &inner_type) orelse return ERR_TLS;
    if (out_len) |ol| ol.* = plain_len;
    if (out_type) |ot| ot.* = inner_type;
    return abi.OK;
}
export fn if_tls_expand_label(alg: c_int, secret: ?[*]const u8, label: ?[*:0]const u8, context: ?[*]const u8, context_len: usize, out: ?[*]u8, out_len: usize) callconv(.c) c_int {
    if (alg < 0 or alg > 2) return abi.ERR_INVALID;
    const s = secret orelse return abi.ERR_INVALID;
    const l = label orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const ctx_data: [*]const u8 = if (context_len == 0) @ptrCast(&[_]u8{0}) else (context orelse return abi.ERR_INVALID);
    const label_slice = l[0..c.strlen(l)];
    if (!crypto.hkdfExpandLabel(@intCast(alg), s, label_slice, ctx_data, context_len, o, out_len)) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_tls_derive_secret(alg: c_int, secret: ?[*]const u8, label: ?[*:0]const u8, transcript_hash: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    if (alg < 0 or alg > 2) return abi.ERR_INVALID;
    const s = secret orelse return abi.ERR_INVALID;
    const l = label orelse return abi.ERR_INVALID;
    const th = transcript_hash orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const label_slice = l[0..c.strlen(l)];
    if (!crypto.deriveSecret(@intCast(alg), s, label_slice, th, o)) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_tls_finished_verify_data(alg: c_int, traffic_secret: ?[*]const u8, transcript_hash: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    if (alg < 0 or alg > 2) return abi.ERR_INVALID;
    const s = traffic_secret orelse return abi.ERR_INVALID;
    const th = transcript_hash orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!finishedVerifyData(@intCast(alg), s, th, o)) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_tls_traffic_keys(alg: c_int, kind: c_int, traffic_secret: ?[*]const u8, key_out: ?[*]u8, iv_out: ?[*]u8) callconv(.c) c_int {
    if (alg < 0 or alg > 2 or kind < 0 or kind > 2) return abi.ERR_INVALID;
    const s = traffic_secret orelse return abi.ERR_INVALID;
    const k = key_out orelse return abi.ERR_INVALID;
    const v = iv_out orelse return abi.ERR_INVALID;
    var fake = Conn{
        .fd = invalid_sock,
        .suite = 0,
        .hash_alg = @intCast(alg),
        .aead_kind = @intCast(kind),
        .key_len = crypto.aeadKeyLen(@intCast(kind)),
        .send_key = @splat(0),
        .send_iv = @splat(0),
        .send_seq = 0,
        .have_send_keys = false,
        .recv_key = @splat(0),
        .recv_iv = @splat(0),
        .recv_seq = 0,
        .have_recv_keys = false,
        .client_app_secret = @splat(0),
        .server_app_secret = @splat(0),
        .transcript = null,
        .transcript_len = 0,
        .transcript_cap = 0,
        .hs_stream = null,
        .hs_len = 0,
        .hs_cap = 0,
        .app_buf = null,
        .app_pos = 0,
        .app_len = 0,
        .app_cap = 0,
        .alpn = @splat(0),
        .alpn_len = 0,
        .peer_name = @splat(0),
        .peer_name_len = 0,
        .eof = false,
        .close_sent = false,
        .handshake_done = false,
        .version = 0x0304,
        .record_version = 0x0303,
        .resumed = false,
        .ocsp_status = -1,
        .hostname_buf = @splat(0),
        .hostname_len = 0,
        .resumption_secret = @splat(0),
        .have_resumption_secret = false,
        .master_secret12 = @splat(0),
        .have_master12 = false,
        .session_id12 = @splat(0),
        .session_id12_len = 0,
        .client_random = @splat(0),
        .server_random = @splat(0),
        .send_mac_key = @splat(0),
        .recv_mac_key = @splat(0),
        .mac_key_len = 0,
        .mac_hash_alg = 0,
        .cipher_is_cbc = false,
        .explicit_iv = false,
        .expect_ccs = false,
        .encrypt_then_mac = false,
    };
    if (!deriveTrafficKeys(&fake, s, k, v)) return abi.ERR_INVALID;
    return abi.OK;
}

const Suite12 = struct {
    hash_alg: u8,
    aead_kind: u8,
    key_len: usize,
    mac_alg: u8,
    mac_len: usize,
    iv_len: usize,
    is_cbc: bool,
    kex: u8,
};
fn suite12Params(suite: u16) ?Suite12 {
    return switch (suite) {
        0xc02b => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = crypto.AEAD_AES128_GCM, .key_len = 16, .mac_alg = 0, .mac_len = 0, .iv_len = 4, .is_cbc = false, .kex = 1 },
        0xc02f => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = crypto.AEAD_AES128_GCM, .key_len = 16, .mac_alg = 0, .mac_len = 0, .iv_len = 4, .is_cbc = false, .kex = 0 },
        0xc02c => .{ .hash_alg = crypto.HASH_SHA384, .aead_kind = crypto.AEAD_AES256_GCM, .key_len = 32, .mac_alg = 0, .mac_len = 0, .iv_len = 4, .is_cbc = false, .kex = 1 },
        0xc030 => .{ .hash_alg = crypto.HASH_SHA384, .aead_kind = crypto.AEAD_AES256_GCM, .key_len = 32, .mac_alg = 0, .mac_len = 0, .iv_len = 4, .is_cbc = false, .kex = 0 },
        0xcca9 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = crypto.AEAD_CHACHA20_POLY1305, .key_len = 32, .mac_alg = 0, .mac_len = 0, .iv_len = 12, .is_cbc = false, .kex = 1 },
        0xcca8 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = crypto.AEAD_CHACHA20_POLY1305, .key_len = 32, .mac_alg = 0, .mac_len = 0, .iv_len = 12, .is_cbc = false, .kex = 0 },
        0x009c => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = crypto.AEAD_AES128_GCM, .key_len = 16, .mac_alg = 0, .mac_len = 0, .iv_len = 4, .is_cbc = false, .kex = 2 },
        0x009d => .{ .hash_alg = crypto.HASH_SHA384, .aead_kind = crypto.AEAD_AES256_GCM, .key_len = 32, .mac_alg = 0, .mac_len = 0, .iv_len = 4, .is_cbc = false, .kex = 2 },
        0xc009 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 16, .mac_alg = 3, .mac_len = 20, .iv_len = 16, .is_cbc = true, .kex = 1 },
        0xc00a => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 32, .mac_alg = 3, .mac_len = 20, .iv_len = 16, .is_cbc = true, .kex = 1 },
        0xc013 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 16, .mac_alg = 3, .mac_len = 20, .iv_len = 16, .is_cbc = true, .kex = 0 },
        0xc014 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 32, .mac_alg = 3, .mac_len = 20, .iv_len = 16, .is_cbc = true, .kex = 0 },
        0xc023 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 16, .mac_alg = 0, .mac_len = 32, .iv_len = 16, .is_cbc = true, .kex = 1 },
        0xc024 => .{ .hash_alg = crypto.HASH_SHA384, .aead_kind = 0, .key_len = 32, .mac_alg = 1, .mac_len = 48, .iv_len = 16, .is_cbc = true, .kex = 1 },
        0xc027 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 16, .mac_alg = 0, .mac_len = 32, .iv_len = 16, .is_cbc = true, .kex = 0 },
        0xc028 => .{ .hash_alg = crypto.HASH_SHA384, .aead_kind = 0, .key_len = 32, .mac_alg = 1, .mac_len = 48, .iv_len = 16, .is_cbc = true, .kex = 0 },
        0x002f => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 16, .mac_alg = 3, .mac_len = 20, .iv_len = 16, .is_cbc = true, .kex = 2 },
        0x0035 => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 32, .mac_alg = 3, .mac_len = 20, .iv_len = 16, .is_cbc = true, .kex = 2 },
        0x003c => .{ .hash_alg = crypto.HASH_SHA256, .aead_kind = 0, .key_len = 16, .mac_alg = 0, .mac_len = 32, .iv_len = 16, .is_cbc = true, .kex = 2 },
        0x003d => .{ .hash_alg = crypto.HASH_SHA384, .aead_kind = 0, .key_len = 32, .mac_alg = 1, .mac_len = 48, .iv_len = 16, .is_cbc = true, .kex = 2 },
        else => null,
    };
}
fn pHash(hash_alg: u8, secret: [*]const u8, secret_len: usize, seed: [*]const u8, seed_len: usize, out: [*]u8, out_len: usize) void {
    var a: [64]u8 = undefined;
    crypto.hmacOnce(hash_alg, secret, secret_len, seed, seed_len, &a);
    const hlen = crypto.hashLen(hash_alg);
    var done: usize = 0;
    while (done < out_len) {
        var ctx = crypto.HmacCtx.init(hash_alg, secret, secret_len);
        ctx.update(&a, hlen);
        ctx.update(seed, seed_len);
        var block: [64]u8 = undefined;
        ctx.final(&block);
        const take = @min(hlen, out_len - done);
        _ = c.memcpy(out + done, &block, take);
        done += take;
        crypto.hmacOnce(hash_alg, secret, secret_len, &a, hlen, &a);
    }
    crypto.secureZero(&a, 64);
}
fn tls12Prf(version: u16, hash_alg: u8, secret: [*]const u8, secret_len: usize, label: []const u8, seed: [*]const u8, seed_len: usize, out: [*]u8, out_len: usize) void {
    var label_seed: [512]u8 = undefined;
    _ = c.memcpy(&label_seed, label.ptr, label.len);
    if (seed_len > 0) _ = c.memcpy(label_seed[label.len..].ptr, seed, seed_len);
    const total = label.len + seed_len;
    if (version >= 0x0303) {
        pHash(hash_alg, secret, secret_len, &label_seed, total, out, out_len);
        return;
    }
    const half = (secret_len + 1) / 2;
    var md5_out: [512]u8 = undefined;
    var sha1_out: [512]u8 = undefined;
    var a: [20]u8 = undefined;
    crypto.hmacSha1(secret + secret_len - half, half, &label_seed, total, &a);
    var done: usize = 0;
    while (done < out_len) {
        var buf: [20 + 512]u8 = undefined;
        _ = c.memcpy(&buf, &a, 20);
        _ = c.memcpy(buf[20..].ptr, &label_seed, total);
        var block: [20]u8 = undefined;
        crypto.hmacSha1(secret + secret_len - half, half, &buf, 20 + total, &block);
        const take = @min(@as(usize, 20), out_len - done);
        _ = c.memcpy(sha1_out[done..].ptr, &block, take);
        done += take;
        crypto.hmacSha1(secret + secret_len - half, half, &a, 20, &a);
    }
    var a16: [16]u8 = undefined;
    hmacMd5(secret, half, &label_seed, total, &a16);
    done = 0;
    while (done < out_len) {
        var buf: [16 + 512]u8 = undefined;
        _ = c.memcpy(&buf, &a16, 16);
        _ = c.memcpy(buf[16..].ptr, &label_seed, total);
        var block: [16]u8 = undefined;
        hmacMd5(secret, half, &buf, 16 + total, &block);
        const take = @min(@as(usize, 16), out_len - done);
        _ = c.memcpy(md5_out[done..].ptr, &block, take);
        done += take;
        hmacMd5(secret, half, &a16, 16, &a16);
    }
    for (0..out_len) |i| out[i] = md5_out[i] ^ sha1_out[i];
    crypto.secureZero(&md5_out, 512);
    crypto.secureZero(&sha1_out, 512);
}
fn hmacMd5(key: [*]const u8, keylen: usize, data: [*]const u8, datalen: usize, out: [*]u8) void {
    var kblock: [64]u8 = @splat(0);
    if (keylen > 64) {
        crypto.md5(key, keylen, &kblock);
    } else if (keylen > 0) {
        _ = c.memcpy(&kblock, key, keylen);
    }
    var pad: [64]u8 = undefined;
    for (0..64) |i| pad[i] = kblock[i] ^ 0x36;
    var inner = crypto.Md5.init();
    inner.update(&pad, 64);
    inner.update(data, datalen);
    var tmp: [16]u8 = undefined;
    inner.final(&tmp);
    for (0..64) |i| pad[i] = kblock[i] ^ 0x5c;
    var outer = crypto.Md5.init();
    outer.update(&pad, 64);
    outer.update(&tmp, 16);
    outer.final(out);
    crypto.secureZero(&kblock, 64);
}
fn recordMac(conn: *Conn, is_send: bool, seq: u64, content_type: u8, plain: [*]const u8, plain_len: usize, out: [*]u8) void {
    var header: [13]u8 = undefined;
    crypto.store64be(&header, seq);
    header[8] = content_type;
    header[9] = @truncate(conn.version >> 8);
    header[10] = @truncate(conn.version);
    header[11] = @truncate(plain_len >> 8);
    header[12] = @truncate(plain_len);
    const key: [*]const u8 = if (is_send) &conn.send_mac_key else &conn.recv_mac_key;
    if (conn.mac_hash_alg == 3) {
        var buf: [13 + 16384]u8 = undefined;
        _ = c.memcpy(&buf, &header, 13);
        if (plain_len > 0) _ = c.memcpy(buf[13..].ptr, plain, plain_len);
        crypto.hmacSha1(key, conn.mac_key_len, &buf, 13 + plain_len, out);
        return;
    }
    var ctx = crypto.HmacCtx.init(conn.mac_hash_alg, key, conn.mac_key_len);
    ctx.update(&header, 13);
    if (plain_len > 0) ctx.update(plain, plain_len);
    ctx.final(out);
}
fn sendProtectedRecord12(conn: *Conn, content_type: u8, data: [*]const u8, len: usize) bool {
    var done: usize = 0;
    while (done < len or (len == 0 and done == 0)) {
        const chunk = @min(len - done, 16384);
        var record: [5 + 8 + 16384 + 64 + 16]u8 = undefined;
        var payload_len: usize = 0;
        if (conn.cipher_is_cbc) {
            var mac: [48]u8 = undefined;
            const mac_inside: usize = if (conn.encrypt_then_mac) 0 else conn.mac_key_len;
            if (!conn.encrypt_then_mac) recordMac(conn, true, conn.send_seq, content_type, data + done, chunk, &mac);
            const pad_len = 16 - ((chunk + mac_inside + 1) % 16);
            const plain_total = chunk + mac_inside + pad_len + 1;
            var plain: [16384 + 64 + 16]u8 = undefined;
            if (chunk > 0) _ = c.memcpy(&plain, data + done, chunk);
            if (!conn.encrypt_then_mac) _ = c.memcpy(plain[chunk..].ptr, &mac, conn.mac_key_len);
            for (0..pad_len + 1) |i| plain[chunk + mac_inside + i] = @truncate(pad_len);
            var iv: [16]u8 = undefined;
            var offset: usize = 5;
            if (conn.explicit_iv) {
                if (!crypto.randomBytes(&iv, 16)) return false;
                _ = c.memcpy(record[5..].ptr, &iv, 16);
                offset += 16;
                payload_len += 16;
            } else {
                _ = c.memcpy(&iv, &conn.send_iv, 16);
            }
            if (!crypto.aesCbcEncrypt(&conn.send_key, conn.key_len, &iv, &plain, record[offset..].ptr, plain_total)) return false;
            if (!conn.explicit_iv) _ = c.memcpy(&conn.send_iv, record[offset + plain_total - 16 ..].ptr, 16);
            payload_len += plain_total;
            if (conn.encrypt_then_mac) {
                recordMac(conn, true, conn.send_seq, content_type, record[5..].ptr, payload_len, &mac);
                _ = c.memcpy(record[5 + payload_len ..].ptr, &mac, conn.mac_key_len);
                payload_len += conn.mac_key_len;
            }
            crypto.secureZero(&plain, plain_total);
        } else if (conn.aead_kind == crypto.AEAD_CHACHA20_POLY1305) {
            var nonce: [12]u8 = undefined;
            recordNonce(&conn.send_iv, conn.send_seq, &nonce);
            var aad: [13]u8 = undefined;
            crypto.store64be(&aad, conn.send_seq);
            aad[8] = content_type;
            aad[9] = @truncate(conn.version >> 8);
            aad[10] = @truncate(conn.version);
            aad[11] = @truncate(chunk >> 8);
            aad[12] = @truncate(chunk);
            if (!crypto.aeadSeal(conn.aead_kind, &conn.send_key, &nonce, &aad, 13, data + done, chunk, record[5..].ptr)) return false;
            payload_len = chunk + 16;
        } else {
            crypto.store64be(record[5..].ptr, conn.send_seq);
            var nonce: [12]u8 = undefined;
            _ = c.memcpy(&nonce, &conn.send_iv, 4);
            _ = c.memcpy(nonce[4..].ptr, record[5..].ptr, 8);
            var aad: [13]u8 = undefined;
            crypto.store64be(&aad, conn.send_seq);
            aad[8] = content_type;
            aad[9] = @truncate(conn.version >> 8);
            aad[10] = @truncate(conn.version);
            aad[11] = @truncate(chunk >> 8);
            aad[12] = @truncate(chunk);
            if (!crypto.aeadSeal(conn.aead_kind, &conn.send_key, &nonce, &aad, 13, data + done, chunk, record[13..].ptr)) return false;
            payload_len = 8 + chunk + 16;
        }
        record[0] = content_type;
        record[1] = @truncate(conn.version >> 8);
        record[2] = @truncate(conn.version);
        record[3] = @truncate(payload_len >> 8);
        record[4] = @truncate(payload_len);
        conn.send_seq += 1;
        if (!writeAll(conn.fd, &record, 5 + payload_len)) {
            conn.rx_broken = true;
            conn.eof = true;
            return false;
        }
        done += chunk;
        if (len == 0) break;
    }
    return true;
}
fn recvProtectedRecord12(conn: *Conn, content_type: u8, header: *const [5]u8, payload: [*]const u8, payload_len: usize, out: [*]u8, out_cap: usize) ?RecordResult {
    _ = header;
    if (content_type != 20 and content_type != 21 and content_type != 22 and content_type != 23) return null;
    if (conn.cipher_is_cbc) {
        var offset: usize = 0;
        var iv: [16]u8 = undefined;
        if (conn.explicit_iv) {
            if (payload_len < 16 + 16) return null;
            _ = c.memcpy(&iv, payload, 16);
            offset = 16;
        } else {
            _ = c.memcpy(&iv, &conn.recv_iv, 16);
        }
        var ct_len = payload_len - offset;
        if (conn.encrypt_then_mac) {
            if (payload_len < conn.mac_key_len + 16) return null;
            var etm_mac: [48]u8 = undefined;
            recordMac(conn, false, conn.recv_seq, content_type, payload, payload_len - conn.mac_key_len, &etm_mac);
            if (!crypto.ctEqual(&etm_mac, payload + payload_len - conn.mac_key_len, conn.mac_key_len)) return null;
            ct_len = payload_len - conn.mac_key_len - offset;
        }
        if (ct_len == 0 or ct_len % 16 != 0 or ct_len > 16384 + 2048) return null;
        var plain: [16384 + 2048]u8 = undefined;
        if (!crypto.aesCbcDecrypt(&conn.recv_key, conn.key_len, &iv, payload + offset, &plain, ct_len)) return null;
        if (!conn.explicit_iv) _ = c.memcpy(&conn.recv_iv, payload + offset + ct_len - 16, 16);
        const pad_len: usize = plain[ct_len - 1];
        const mac_inside: usize = if (conn.encrypt_then_mac) 0 else conn.mac_key_len;
        if (pad_len + 1 + mac_inside > ct_len) return null;
        var pad_ok = true;
        for (0..pad_len + 1) |i| {
            if (plain[ct_len - 1 - i] != @as(u8, @truncate(pad_len))) pad_ok = false;
        }
        const plain_len = ct_len - pad_len - 1 - mac_inside;
        var mac: [48]u8 = undefined;
        var mac_ok = true;
        if (!conn.encrypt_then_mac) {
            recordMac(conn, false, conn.recv_seq, content_type, &plain, plain_len, &mac);
            mac_ok = crypto.ctEqual(&mac, plain[plain_len..].ptr, conn.mac_key_len);
        }
        if (!pad_ok or !mac_ok) return null;
        if (plain_len > out_cap) return null;
        if (plain_len > 0) _ = c.memcpy(out, &plain, plain_len);
        conn.recv_seq += 1;
        return .{ .kind = content_type, .len = plain_len };
    }
    if (conn.aead_kind == crypto.AEAD_CHACHA20_POLY1305) {
        if (payload_len < 16) return null;
        const plain_len = payload_len - 16;
        if (plain_len > out_cap) return null;
        var nonce: [12]u8 = undefined;
        recordNonce(&conn.recv_iv, conn.recv_seq, &nonce);
        var aad: [13]u8 = undefined;
        crypto.store64be(&aad, conn.recv_seq);
        aad[8] = content_type;
        aad[9] = @truncate(conn.version >> 8);
        aad[10] = @truncate(conn.version);
        aad[11] = @truncate(plain_len >> 8);
        aad[12] = @truncate(plain_len);
        if (!crypto.aeadOpen(conn.aead_kind, &conn.recv_key, &nonce, &aad, 13, payload, payload_len, out)) return null;
        conn.recv_seq += 1;
        return .{ .kind = content_type, .len = plain_len };
    }
    if (payload_len < 8 + 16) return null;
    const plain_len = payload_len - 8 - 16;
    if (plain_len > out_cap) return null;
    var nonce: [12]u8 = undefined;
    _ = c.memcpy(&nonce, &conn.recv_iv, 4);
    _ = c.memcpy(nonce[4..].ptr, payload, 8);
    var aad: [13]u8 = undefined;
    crypto.store64be(&aad, conn.recv_seq);
    aad[8] = content_type;
    aad[9] = @truncate(conn.version >> 8);
    aad[10] = @truncate(conn.version);
    aad[11] = @truncate(plain_len >> 8);
    aad[12] = @truncate(plain_len);
    if (!crypto.aeadOpen(conn.aead_kind, &conn.recv_key, &nonce, &aad, 13, payload + 8, payload_len - 8, out)) return null;
    conn.recv_seq += 1;
    return .{ .kind = content_type, .len = plain_len };
}

var session_lock: i32 = 0;
fn sessionLock() void {
    var spins: u32 = 0;
    while (@atomicRmw(i32, &session_lock, .Xchg, 1, .acquire) != 0) {
        spins += 1;
        if (spins >= 64) {
            spins = 0;
            var ts: c.Timespec = .{ .sec = 0, .nsec = 50000 };
            _ = nanosleep(&ts, null);
        } else if (comptime builtin.os.tag != .windows) {
            _ = sched_yield();
        }
    }
}
fn sessionUnlock() void {
    @atomicStore(i32, &session_lock, 0, .release);
}
const Ticket13 = struct {
    host: [256]u8 = @splat(0),
    host_len: usize = 0,
    alpn: [64]u8 = @splat(0),
    alpn_len: usize = 0,
    ticket: ?[*]u8 = null,
    ticket_len: usize = 0,
    psk: [64]u8 = @splat(0),
    psk_len: usize = 0,
    hash_alg: u8 = 0,
    suite: u16 = 0,
    received_at: i64 = 0,
    lifetime: u32 = 0,
    age_add: u32 = 0,
    max_early_data: u32 = 0,
    quic_tp: ?[*]u8 = null,
    quic_tp_len: usize = 0,
    is_quic: bool = false,
    active: bool = false,
};
var tickets13: [32]Ticket13 = @splat(.{});
fn sessionHostEq(a: [*]const u8, a_len_in: usize, b: [*]const u8, b_len_in: usize) bool {
    var a_len = a_len_in;
    var b_len = b_len_in;
    if (a_len > 1 and a[a_len - 1] == '.') a_len -= 1;
    if (b_len > 1 and b[b_len - 1] == '.') b_len -= 1;
    return ciEqual(a, a_len, b, b_len);
}
fn ticket13Free(entry: *Ticket13) void {
    c.free(entry.ticket);
    c.free(entry.quic_tp);
    entry.* = .{};
}
fn ticket13StoreRaw(hostname: [*]const u8, hostname_len: usize, alpn: [*]const u8, alpn_len: usize, suite: u16, hash_alg: u8, resumption_secret: [*]const u8, ticket: [*]const u8, ticket_len: usize, lifetime: u32, age_add: u32, nonce: [*]const u8, nonce_len: usize, max_early_data: u32, quic_tp: ?[*]const u8, quic_tp_len: usize, is_quic: bool) void {
    if (hostname_len == 0 or hostname_len > 255 or ticket_len == 0 or ticket_len > 65536 or alpn_len >= 64 or quic_tp_len > 65536) return;
    const hlen = crypto.hashLen(hash_alg);
    var psk: [64]u8 = undefined;
    if (!crypto.hkdfExpandLabel(hash_alg, resumption_secret, "resumption", nonce, nonce_len, &psk, hlen)) return;
    sessionLock();
    defer sessionUnlock();
    var slot: ?*Ticket13 = null;
    var same_host: usize = 0;
    var oldest_same: ?*Ticket13 = null;
    for (0..32) |i| {
        if (tickets13[i].active and sessionHostEq(&tickets13[i].host, tickets13[i].host_len, hostname, hostname_len)) {
            same_host += 1;
            if (oldest_same == null or tickets13[i].received_at < oldest_same.?.received_at) oldest_same = &tickets13[i];
        }
    }
    if (same_host >= 4) slot = oldest_same;
    if (slot == null) {
        for (0..32) |i| {
            if (!tickets13[i].active) {
                slot = &tickets13[i];
                break;
            }
        }
    }
    if (slot == null) {
        slot = &tickets13[0];
        for (0..32) |i| {
            if (tickets13[i].received_at < slot.?.received_at) slot = &tickets13[i];
        }
    }
    const entry = slot.?;
    const copy = abi.allocBytes(ticket_len) orelse return;
    _ = c.memcpy(copy, ticket, ticket_len);
    var tp_copy: ?[*]u8 = null;
    if (quic_tp_len > 0 and quic_tp != null) {
        tp_copy = abi.allocBytes(quic_tp_len) orelse {
            c.free(copy);
            return;
        };
        _ = c.memcpy(tp_copy.?, quic_tp.?, quic_tp_len);
    }
    ticket13Free(entry);
    _ = c.memcpy(&entry.host, hostname, hostname_len);
    entry.host_len = hostname_len;
    if (alpn_len > 0 and alpn_len < 64) {
        _ = c.memcpy(&entry.alpn, alpn, alpn_len);
        entry.alpn_len = alpn_len;
    }
    entry.ticket = copy;
    entry.ticket_len = ticket_len;
    _ = c.memcpy(&entry.psk, &psk, hlen);
    entry.psk_len = hlen;
    entry.hash_alg = hash_alg;
    entry.suite = suite;
    entry.received_at = nowUnix();
    entry.lifetime = @min(lifetime, 604800);
    entry.age_add = age_add;
    entry.max_early_data = max_early_data;
    entry.quic_tp = tp_copy;
    entry.quic_tp_len = quic_tp_len;
    entry.is_quic = is_quic;
    entry.active = true;
    crypto.secureZero(&psk, 64);
}
fn ticket13Store(conn: *Conn, ticket: [*]const u8, ticket_len: usize, lifetime: u32, age_add: u32, nonce: [*]const u8, nonce_len: usize, max_early_data: u32) void {
    if (!conn.have_resumption_secret) return;
    ticket13StoreRaw(&conn.hostname_buf, conn.hostname_len, &conn.alpn, conn.alpn_len, conn.suite, conn.hash_alg, &conn.resumption_secret, ticket, ticket_len, lifetime, age_add, nonce, nonce_len, max_early_data, null, 0, false);
}
fn ticket13Take(hostname: [*]const u8, hostname_len: usize, out: *Ticket13) bool {
    return ticket13TakeFor(hostname, hostname_len, null, 0, false, out);
}
fn ticket13TakeFor(hostname: [*]const u8, hostname_len: usize, alpn: ?[*]const u8, alpn_len: usize, is_quic: bool, out: *Ticket13) bool {
    sessionLock();
    defer sessionUnlock();
    const now = nowUnix();
    for (0..32) |i| {
        const entry = &tickets13[i];
        if (!entry.active) continue;
        if (!sessionHostEq(&entry.host, entry.host_len, hostname, hostname_len)) continue;
        if (entry.is_quic != is_quic) continue;
        if (entry.alpn_len > 0 and alpn_len > 0 and !alpnListContains(alpn, alpn_len, &entry.alpn, entry.alpn_len)) continue;
        if (entry.lifetime == 0 or (now >= entry.received_at and now - entry.received_at > entry.lifetime)) {
            ticket13Free(entry);
            continue;
        }
        out.* = entry.*;
        entry.* = .{};
        return true;
    }
    return false;
}
export fn if_tls_clear_session_cache() callconv(.c) void {
    sessionLock();
    defer sessionUnlock();
    for (0..32) |i| {
        ticket13Free(&tickets13[i]);
        c.free(sessions12[i].ticket);
        sessions12[i] = .{};
    }
}
export fn if_tls_session_cache_count() callconv(.c) usize {
    sessionLock();
    defer sessionUnlock();
    var count: usize = 0;
    for (0..32) |i| {
        if (tickets13[i].active) count += 1;
        if (sessions12[i].active) count += 1;
    }
    return count;
}
const Session12 = struct {
    host: [256]u8 = @splat(0),
    host_len: usize = 0,
    alpn: [64]u8 = @splat(0),
    alpn_len: usize = 0,
    session_id: [32]u8 = @splat(0),
    session_id_len: usize = 0,
    ticket: ?[*]u8 = null,
    ticket_len: usize = 0,
    master: [48]u8 = @splat(0),
    suite: u16 = 0,
    version: u16 = 0,
    received_at: i64 = 0,
    active: bool = false,
};
var sessions12: [32]Session12 = @splat(.{});
fn session12Store(conn: *Conn, ticket: ?[*]const u8, ticket_len: usize) void {
    if (!conn.have_master12 or conn.hostname_len == 0 or conn.hostname_len > 255 or conn.alpn_len >= 64 or conn.session_id12_len > 32) return;
    if (conn.session_id12_len == 0 and ticket_len == 0) return;
    sessionLock();
    defer sessionUnlock();
    var slot: ?*Session12 = null;
    for (0..32) |i| {
        if (sessions12[i].active and sessionHostEq(&sessions12[i].host, sessions12[i].host_len, &conn.hostname_buf, conn.hostname_len)) {
            slot = &sessions12[i];
            break;
        }
    }
    if (slot == null) {
        for (0..32) |i| {
            if (!sessions12[i].active) {
                slot = &sessions12[i];
                break;
            }
        }
    }
    if (slot == null) {
        slot = &sessions12[0];
        for (0..32) |i| {
            if (sessions12[i].received_at < slot.?.received_at) slot = &sessions12[i];
        }
    }
    const entry = slot.?;
    var ticket_copy: ?[*]u8 = null;
    if (ticket_len > 0) {
        ticket_copy = abi.allocBytes(ticket_len);
        if (ticket_copy == null) return;
        _ = c.memcpy(ticket_copy.?, ticket.?, ticket_len);
    } else if (entry.active and sessionHostEq(&entry.host, entry.host_len, &conn.hostname_buf, conn.hostname_len)) {
        ticket_copy = entry.ticket;
        entry.ticket = null;
    }
    const keep_ticket_len = if (ticket_len > 0) ticket_len else if (ticket_copy != null) entry.ticket_len else 0;
    c.free(entry.ticket);
    entry.* = .{};
    _ = c.memcpy(&entry.host, &conn.hostname_buf, conn.hostname_len);
    entry.host_len = conn.hostname_len;
    _ = c.memcpy(&entry.alpn, &conn.alpn, conn.alpn_len);
    entry.alpn_len = conn.alpn_len;
    _ = c.memcpy(&entry.session_id, &conn.session_id12, conn.session_id12_len);
    entry.session_id_len = conn.session_id12_len;
    entry.ticket = ticket_copy;
    entry.ticket_len = keep_ticket_len;
    _ = c.memcpy(&entry.master, &conn.master_secret12, 48);
    entry.suite = conn.suite;
    entry.version = conn.version;
    entry.received_at = nowUnix();
    entry.active = true;
}
fn session12Lookup(hostname: [*]const u8, hostname_len: usize, out: *Session12) bool {
    sessionLock();
    defer sessionUnlock();
    const now = nowUnix();
    for (0..32) |i| {
        const entry = &sessions12[i];
        if (!entry.active) continue;
        if (!sessionHostEq(&entry.host, entry.host_len, hostname, hostname_len)) continue;
        if (now >= entry.received_at and now - entry.received_at > 86400) {
            c.free(entry.ticket);
            entry.* = .{};
            continue;
        }
        out.* = entry.*;
        out.ticket = null;
        if (entry.ticket_len > 0) {
            const copy = abi.allocBytes(entry.ticket_len) orelse return false;
            _ = c.memcpy(copy, entry.ticket.?, entry.ticket_len);
            out.ticket = copy;
        }
        return true;
    }
    return false;
}
fn verifySignatureWithCert(signer: *const Cert, sig_alg: [*]const u8, sig_alg_len: usize, sig_params: ?[*]const u8, sig_params_len: usize, sig: [*]const u8, sig_len: usize, data: [*]const u8, data_len: usize) bool {
    var fake = signer.*;
    fake.sig_alg = sig_alg;
    fake.sig_alg_len = sig_alg_len;
    fake.sig_params = sig_params;
    fake.sig_params_len = sig_params_len;
    fake.sig = sig;
    fake.sig_len = sig_len;
    fake.tbs = data;
    fake.tbs_len = data_len;
    if (oidEq(sig_alg, sig_alg_len, oid_rsa_sha1)) {
        if (signer.key_kind != 1) return false;
        var digest: [20]u8 = undefined;
        crypto.sha1(data, data_len, &digest);
        return rsaPkcs1VerifyDigestInfo(signer, &digest, 20, sig, sig_len, 1);
    }
    if (oidEq(sig_alg, sig_alg_len, oid_ecdsa_sha1)) {
        if (signer.key_kind != 2) return false;
        var digest: [20]u8 = undefined;
        crypto.sha1(data, data_len, &digest);
        return crypto.ecdsaVerifyDer(signer.ec_curve, signer.ec_point, signer.ec_point_len, &digest, 20, sig, sig_len);
    }
    return verifyCertSignature(signer, &fake);
}
fn rsaPkcs1VerifyDigestInfo(signer: *const Cert, digest: [*]const u8, digest_len: usize, sig: [*]const u8, sig_len: usize, hash_id: u8) bool {
    if (sig_len != signer.rsa_n_len) return false;
    var em: [1024]u8 = undefined;
    if (!crypto.rsaPublicOp(signer.rsa_n, signer.rsa_n_len, signer.rsa_e, signer.rsa_e_len, sig, sig_len, &em)) return false;
    const prefix = "\x30\x21\x30\x09\x06\x05\x2b\x0e\x03\x02\x1a\x05\x00\x04\x10";
    _ = hash_id;
    const tlen = prefix.len + digest_len;
    if (signer.rsa_n_len < tlen + 11) return false;
    var expected: [1024]u8 = undefined;
    expected[0] = 0;
    expected[1] = 1;
    const pslen = signer.rsa_n_len - tlen - 3;
    for (0..pslen) |i| expected[2 + i] = 0xff;
    expected[2 + pslen] = 0;
    _ = c.memcpy(expected[3 + pslen ..].ptr, prefix.ptr, prefix.len);
    _ = c.memcpy(expected[3 + pslen + prefix.len ..].ptr, digest, digest_len);
    return crypto.ctEqual(&em, &expected, signer.rsa_n_len);
}
fn ocspHash(alg_oid: [*]const u8, alg_oid_len: usize, data: [*]const u8, data_len: usize, out: [*]u8, out_len: *usize) bool {
    if (oidEq(alg_oid, alg_oid_len, oid_hash_sha1)) {
        crypto.sha1(data, data_len, out);
        out_len.* = 20;
        return true;
    }
    const alg = hashAlgFromOid(alg_oid, alg_oid_len) orelse return false;
    crypto.hashOnce(alg, data, data_len, out);
    out_len.* = crypto.hashLen(alg);
    return true;
}
fn verifyOcspResponse(ocsp: [*]const u8, ocsp_len: usize, leaf: *const Cert, issuer: *const Cert, chain: [*]Cert, chain_len: usize, anchors: [*]Cert, anchor_len: usize, now: i64, out_status: *c_int) bool {
    out_status.* = -1;
    var outer: Der = undefined;
    if (!derParse(ocsp, ocsp_len, &outer) or outer.tag != 0x30 or outer.total != ocsp_len) return false;
    var top: [2]Der = undefined;
    const top_count = derChildren(outer.content, outer.len, &top, 2) orelse return false;
    if (top_count < 1 or top[0].tag != 0x0a or top[0].len != 1 or top[0].content[0] != 0) return false;
    if (top_count != 2 or top[1].tag != 0xa0) return false;
    var response_bytes_wrap: [1]Der = undefined;
    if ((derChildren(top[1].content, top[1].len, &response_bytes_wrap, 1) orelse return false) != 1) return false;
    const response_bytes = response_bytes_wrap[0];
    if (response_bytes.tag != 0x30) return false;
    var rb_parts: [2]Der = undefined;
    if ((derChildren(response_bytes.content, response_bytes.len, &rb_parts, 2) orelse return false) != 2) return false;
    if (rb_parts[0].tag != 0x06 or !oidEq(rb_parts[0].content, rb_parts[0].len, oid_ocsp_basic)) return false;
    if (rb_parts[1].tag != 0x04) return false;
    var basic: Der = undefined;
    if (!derParse(rb_parts[1].content, rb_parts[1].len, &basic) or basic.tag != 0x30 or basic.total != rb_parts[1].len) return false;
    var basic_parts: [4]Der = undefined;
    const basic_count = derChildren(basic.content, basic.len, &basic_parts, 4) orelse return false;
    if (basic_count < 3 or basic_parts[0].tag != 0x30 or basic_parts[1].tag != 0x30 or basic_parts[2].tag != 0x03) return false;
    if (basic_parts[2].len < 1 or basic_parts[2].content[0] != 0) return false;
    const tbs = basic_parts[0];
    var alg_parts: [2]Der = undefined;
    const alg_count = derChildren(basic_parts[1].content, basic_parts[1].len, &alg_parts, 2) orelse return false;
    if (alg_count < 1 or alg_parts[0].tag != 0x06) return false;
    var tbs_parts: [5]Der = undefined;
    const tbs_count = derChildren(tbs.content, tbs.len, &tbs_parts, 5) orelse return false;
    var idx: usize = 0;
    if (idx < tbs_count and tbs_parts[idx].tag == 0xa0) idx += 1;
    if (idx + 2 >= tbs_count) return false;
    const responder_id = tbs_parts[idx];
    idx += 1;
    if (tbs_parts[idx].tag != 0x18) return false;
    var produced_at: i64 = 0;
    if (!parseCertTime(0x18, tbs_parts[idx].content, tbs_parts[idx].len, &produced_at)) return false;
    if (produced_at > now + 86400) return false;
    idx += 1;
    if (tbs_parts[idx].tag != 0x30) return false;
    const responses = tbs_parts[idx];
    var embedded: [8]Cert = undefined;
    var embedded_len: usize = 0;
    if (basic_count == 4 and basic_parts[3].tag == 0xa0) {
        var certs_wrap: [1]Der = undefined;
        if ((derChildren(basic_parts[3].content, basic_parts[3].len, &certs_wrap, 1) orelse return false) != 1) return false;
        var cert_ders: [8]Der = undefined;
        const cert_count = derChildren(certs_wrap[0].content, certs_wrap[0].len, &cert_ders, 8) orelse return false;
        for (0..cert_count) |i| {
            if (parseCert(cert_ders[i].raw, cert_ders[i].total, &embedded[embedded_len])) embedded_len += 1;
        }
    }
    var signer: ?*const Cert = null;
    var signer_is_issuer = false;
    if (responder_id.tag == 0xa1) {
        var name_wrap: [1]Der = undefined;
        if ((derChildren(responder_id.content, responder_id.len, &name_wrap, 1) orelse return false) != 1) return false;
        const name = name_wrap[0];
        if (name.len == issuer.subject_len - 4 or (name.total == issuer.subject_len and c.memcmp(name.raw, issuer.subject, name.total) == 0)) {
            signer = issuer;
            signer_is_issuer = true;
        } else {
            for (0..embedded_len) |i| {
                if (embedded[i].subject_len == name.total and c.memcmp(embedded[i].subject, name.raw, name.total) == 0) signer = &embedded[i];
            }
            if (signer == null) {
                for (0..chain_len) |i| {
                    if (chain[i].subject_len == name.total and c.memcmp(chain[i].subject, name.raw, name.total) == 0) signer = &chain[i];
                }
            }
            if (signer == null) {
                for (0..anchor_len) |i| {
                    if (anchors[i].subject_len == name.total and c.memcmp(anchors[i].subject, name.raw, name.total) == 0) signer = &anchors[i];
                }
            }
        }
    } else if (responder_id.tag == 0xa2) {
        var hash_wrap: [1]Der = undefined;
        if ((derChildren(responder_id.content, responder_id.len, &hash_wrap, 1) orelse return false) != 1) return false;
        const key_hash = hash_wrap[0];
        if (key_hash.tag != 0x04) return false;
        var digest: [20]u8 = undefined;
        crypto.sha1(issuer.spki_key, issuer.spki_key_len, &digest);
        if (key_hash.len == 20 and c.memcmp(key_hash.content, &digest, 20) == 0) {
            signer = issuer;
            signer_is_issuer = true;
        } else {
            for (0..embedded_len) |i| {
                crypto.sha1(embedded[i].spki_key, embedded[i].spki_key_len, &digest);
                if (key_hash.len == 20 and c.memcmp(key_hash.content, &digest, 20) == 0) signer = &embedded[i];
            }
            if (signer == null) {
                for (0..chain_len) |i| {
                    crypto.sha1(chain[i].spki_key, chain[i].spki_key_len, &digest);
                    if (key_hash.len == 20 and c.memcmp(key_hash.content, &digest, 20) == 0) signer = &chain[i];
                }
            }
        }
    } else {
        return false;
    }
    const signer_cert = signer orelse return false;
    if (!signer_is_issuer) {
        if (!certTimeValid(signer_cert, now)) return false;
        if (signer_cert.issuer_len != issuer.subject_len or c.memcmp(signer_cert.issuer, issuer.subject, issuer.subject_len) != 0) return false;
        if (!verifyCertSignature(issuer, signer_cert)) return false;
        if (signer_cert.has_eku and !signer_cert.eku_ocsp) return false;
        if (!signer_cert.eku_ocsp) return false;
    }
    if (!verifySignatureWithCert(signer_cert, alg_parts[0].content, alg_parts[0].len, if (alg_count > 1) alg_parts[1].raw else null, if (alg_count > 1) alg_parts[1].total else 0, basic_parts[2].content + 1, basic_parts[2].len - 1, tbs.raw, tbs.total)) return false;
    var singles: [16]Der = undefined;
    const single_count = derChildren(responses.content, responses.len, &singles, 16) orelse return false;
    for (0..single_count) |i| {
        if (singles[i].tag != 0x30) continue;
        var parts: [5]Der = undefined;
        const part_count = derChildren(singles[i].content, singles[i].len, &parts, 5) orelse continue;
        if (part_count < 3 or parts[0].tag != 0x30) continue;
        var cert_id: [4]Der = undefined;
        if ((derChildren(parts[0].content, parts[0].len, &cert_id, 4) orelse continue) != 4) continue;
        if (cert_id[0].tag != 0x30 or cert_id[1].tag != 0x04 or cert_id[2].tag != 0x04 or cert_id[3].tag != 0x02) continue;
        var hash_alg_parts: [2]Der = undefined;
        const hash_alg_count = derChildren(cert_id[0].content, cert_id[0].len, &hash_alg_parts, 2) orelse continue;
        if (hash_alg_count < 1 or hash_alg_parts[0].tag != 0x06) continue;
        var name_hash: [64]u8 = undefined;
        var name_hash_len: usize = 0;
        var key_hash: [64]u8 = undefined;
        var key_hash_len: usize = 0;
        if (!ocspHash(hash_alg_parts[0].content, hash_alg_parts[0].len, issuer.subject, issuer.subject_len, &name_hash, &name_hash_len)) continue;
        if (!ocspHash(hash_alg_parts[0].content, hash_alg_parts[0].len, issuer.spki_key, issuer.spki_key_len, &key_hash, &key_hash_len)) continue;
        if (cert_id[1].len != name_hash_len or c.memcmp(cert_id[1].content, &name_hash, name_hash_len) != 0) continue;
        if (cert_id[2].len != key_hash_len or c.memcmp(cert_id[2].content, &key_hash, key_hash_len) != 0) continue;
        var serial_a = cert_id[3].content;
        var serial_a_len = cert_id[3].len;
        while (serial_a_len > 1 and serial_a[0] == 0) {
            serial_a += 1;
            serial_a_len -= 1;
        }
        var serial_b = leaf.serial;
        var serial_b_len = leaf.serial_len;
        while (serial_b_len > 1 and serial_b[0] == 0) {
            serial_b += 1;
            serial_b_len -= 1;
        }
        if (serial_a_len != serial_b_len or c.memcmp(serial_a, serial_b, serial_a_len) != 0) continue;
        const status_tag = parts[1].tag;
        if (parts[2].tag != 0x18) return false;
        var this_update: i64 = 0;
        if (!parseCertTime(0x18, parts[2].content, parts[2].len, &this_update)) return false;
        if (this_update > now + 300) return false;
        var next_update: i64 = 0;
        var have_next = false;
        for (3..part_count) |j| {
            if (parts[j].tag == 0xa0) {
                var wrap: [1]Der = undefined;
                if ((derChildren(parts[j].content, parts[j].len, &wrap, 1) orelse return false) != 1) return false;
                if (wrap[0].tag != 0x18) return false;
                if (!parseCertTime(0x18, wrap[0].content, wrap[0].len, &next_update)) return false;
                have_next = true;
            }
        }
        if (have_next) {
            if (next_update <= now) return false;
        } else if (now - this_update > 7 * 86400) {
            return false;
        }
        if (status_tag == 0x80 or status_tag == 0xa0) {
            out_status.* = 0;
            return true;
        }
        if (status_tag == 0xa1) {
            out_status.* = 1;
            return true;
        }
        if (status_tag == 0xa2) {
            out_status.* = 2;
            return true;
        }
        return false;
    }
    return false;
}
export fn if_ocsp_verify(ocsp: ?[*]const u8, ocsp_len: usize, leaf_der: ?[*]const u8, leaf_len: usize, issuer_der: ?[*]const u8, issuer_len: usize, now_unix: i64, out_status: ?*c_int) callconv(.c) c_int {
    const o = ocsp orelse return abi.ERR_INVALID;
    const leaf_data = leaf_der orelse return abi.ERR_INVALID;
    const issuer_data = issuer_der orelse return abi.ERR_INVALID;
    var leaf: Cert = undefined;
    var issuer: Cert = undefined;
    if (!parseCert(leaf_data, leaf_len, &leaf)) return ERR_CERT;
    if (!parseCert(issuer_data, issuer_len, &issuer)) return ERR_CERT;
    var chain: [1]Cert = .{leaf};
    var anchors: [1]Cert = .{issuer};
    var status: c_int = -1;
    const now = if (now_unix != 0) now_unix else nowUnix();
    if (!verifyOcspResponse(o, ocsp_len, &leaf, &issuer, &chain, 1, &anchors, 1, now, &status)) return ERR_CERT;
    if (out_status) |p| p.* = status;
    return if (status == 0) abi.OK else ERR_CERT;
}

const EchConfig = struct {
    config_id: u8 = 0,
    kem_id: u16 = 0,
    public_key: [32]u8 = @splat(0),
    kdf_id: u16 = 0,
    aead_id: u16 = 0,
    maximum_name_length: u8 = 0,
    public_name: [256]u8 = @splat(0),
    public_name_len: usize = 0,
    raw: ?[*]u8 = null,
    raw_len: usize = 0,
    host: [256]u8 = @splat(0),
    host_len: usize = 0,
    active: bool = false,
    stored_at: i64 = 0,
};
var ech_configs: [16]EchConfig = @splat(.{});
fn parseEchConfigList(data: [*]const u8, len: usize, out: *EchConfig) bool {
    if (len < 2 or len > 65537) return false;
    const list_len = getU16(data, 0);
    if (2 + list_len != len) return false;
    {
        var scan: usize = 2;
        while (scan < len) {
            if (scan + 4 > len) return false;
            const scan_len = getU16(data, scan + 2);
            scan += 4;
            if (scan + scan_len > len) return false;
            scan += scan_len;
        }
        if (scan != len) return false;
    }
    var pos: usize = 2;
    while (pos + 4 <= len) {
        const version = getU16(data, pos);
        const config_len = getU16(data, pos + 2);
        pos += 4;
        if (pos + config_len > len) return false;
        const config_start = pos;
        if (version == 0xfe0d) {
            if (config_len < 1 + 2 + 2 + 2 + 1 + 1 + 2) return false;
            var p = pos;
            out.config_id = data[p];
            p += 1;
            out.kem_id = getU16(data, p);
            p += 2;
            if (out.kem_id != 0x0020) { pos = config_start + config_len; continue; }
            const pk_len = getU16(data, p);
            p += 2;
            if (pk_len != 32 or p + pk_len > config_start + config_len) return false;
            _ = c.memcpy(&out.public_key, data + p, 32);
            p += pk_len;
            if (p + 2 > config_start + config_len) return false;
            const suites_len = getU16(data, p);
            p += 2;
            if (suites_len == 0 or suites_len % 4 != 0 or p + suites_len > config_start + config_len) return false;
            var found = false;
            var sp = p;
            while (sp + 4 <= p + suites_len) {
                const kdf_id = getU16(data, sp);
                const aead_id = getU16(data, sp + 2);
                if (kdf_id == 0x0001 and (aead_id == 0x0001 or aead_id == 0x0003)) {
                    out.kdf_id = kdf_id;
                    out.aead_id = aead_id;
                    found = true;
                    break;
                }
                sp += 4;
            }
            if (!found) { pos = config_start + config_len; continue; }
            p += suites_len;
            if (p + 1 > config_start + config_len) return false;
            out.maximum_name_length = data[p];
            p += 1;
            if (p + 1 > config_start + config_len) return false;
            const name_len = data[p];
            p += 1;
            if (name_len == 0 or name_len > 253 or p + name_len + 2 > config_start + config_len) return false;
            {
                var label_len: usize = 0;
                var ni: usize = 0;
                while (ni < name_len) : (ni += 1) {
                    const ch = data[p + ni];
                    if (ch == '.') {
                        if (label_len == 0 or label_len > 63) return false;
                        if (data[p + ni - 1] == '-') return false;
                        label_len = 0;
                    } else if ((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '-') {
                        if (label_len == 0 and ch == '-') return false;
                        label_len += 1;
                    } else return false;
                }
                if (label_len == 0 or label_len > 63) return false;
                if (data[p + name_len - 1] == '-') return false;
            }
            _ = c.memcpy(&out.public_name, data + p, name_len);
            out.public_name[name_len] = 0;
            out.public_name_len = name_len;
            p += name_len;
            const ext_len = getU16(data, p);
            p += 2;
            if (p + ext_len != config_start + config_len) return false;
            const raw_len = 4 + config_len;
            const copy = abi.allocBytes(raw_len) orelse return false;
            _ = c.memcpy(copy, data + config_start - 4, raw_len);
            c.free(out.raw);
            out.raw = copy;
            out.raw_len = raw_len;
            return true;
        }
        pos += config_len;
    }
    return false;
}
fn echHostEq(stored: [*]const u8, stored_len_in: usize, hostname: [*]const u8, hostname_len_in: usize) bool {
    var stored_len = stored_len_in;
    var hostname_len = hostname_len_in;
    if (stored_len > 0 and stored[stored_len - 1] == '.') stored_len -= 1;
    if (hostname_len > 0 and hostname[hostname_len - 1] == '.') hostname_len -= 1;
    if (stored_len != hostname_len) return false;
    var i: usize = 0;
    while (i < stored_len) : (i += 1) {
        var a = stored[i];
        var b = hostname[i];
        if (a >= 'A' and a <= 'Z') a += 32;
        if (b >= 'A' and b <= 'Z') b += 32;
        if (a != b) return false;
    }
    return true;
}
fn echConfigLookup(hostname: [*]const u8, hostname_len: usize, out: *EchConfig) bool {
    sessionLock();
    defer sessionUnlock();
    for (0..16) |i| {
        const entry = &ech_configs[i];
        if (!entry.active) continue;
        if (!echHostEq(&entry.host, entry.host_len, hostname, hostname_len)) continue;
        out.* = entry.*;
        out.raw = null;
        if (entry.raw_len > 0) {
            const copy = abi.allocBytes(entry.raw_len) orelse return false;
            _ = c.memcpy(copy, entry.raw.?, entry.raw_len);
            out.raw = copy;
        }
        return true;
    }
    return false;
}
fn echAcceptanceSignal(hash_alg: u8, inner_random: [*]const u8, prefix: [*]const u8, prefix_len: usize, msg: [*]const u8, msg_len: usize, zero_offset: usize, is_hrr: bool, out: [*]u8) bool {
    if (zero_offset + 8 > msg_len) return false;
    var ctx = crypto.HashCtx.init(hash_alg);
    if (prefix_len > 0) ctx.update(prefix, prefix_len);
    ctx.update(msg, zero_offset);
    const zeros = [8]u8{ 0, 0, 0, 0, 0, 0, 0, 0 };
    ctx.update(&zeros, 8);
    if (msg_len > zero_offset + 8) ctx.update(msg + zero_offset + 8, msg_len - zero_offset - 8);
    var transcript_hash: [64]u8 = undefined;
    ctx.final(&transcript_hash);
    var secret: [64]u8 = undefined;
    if (!hkdfExtract(hash_alg, null, 0, inner_random, 32, &secret)) return false;
    const label: []const u8 = if (is_hrr) "hrr ech accept confirmation" else "ech accept confirmation";
    return crypto.hkdfExpandLabel(hash_alg, &secret, label, &transcript_hash, crypto.hashLen(hash_alg), out, 8);
}
fn echConfigRemove(hostname: [*]const u8, hostname_len: usize) void {
    sessionLock();
    defer sessionUnlock();
    for (0..16) |i| {
        if (ech_configs[i].active and echHostEq(&ech_configs[i].host, ech_configs[i].host_len, hostname, hostname_len)) {
            c.free(ech_configs[i].raw);
            ech_configs[i] = .{};
        }
    }
}
fn echConfigReplace(hostname: [*]const u8, hostname_len: usize, config_list: [*]const u8, config_list_len: usize) bool {
    var parsed: EchConfig = .{};
    if (!parseEchConfigList(config_list, config_list_len, &parsed)) return false;
    sessionLock();
    defer sessionUnlock();
    var slot: ?*EchConfig = null;
    for (0..16) |i| {
        if (ech_configs[i].active and echHostEq(&ech_configs[i].host, ech_configs[i].host_len, hostname, hostname_len)) {
            slot = &ech_configs[i];
            break;
        }
    }
    if (slot == null) {
        for (0..16) |i| {
            if (!ech_configs[i].active) {
                slot = &ech_configs[i];
                break;
            }
        }
    }
    if (slot == null) {
        slot = &ech_configs[0];
        for (0..16) |i| {
            if (ech_configs[i].stored_at < slot.?.stored_at) slot = &ech_configs[i];
        }
    }
    const entry = slot.?;
    c.free(entry.raw);
    entry.* = parsed;
    _ = c.memcpy(&entry.host, hostname, hostname_len);
    entry.host[hostname_len] = 0;
    entry.host_len = hostname_len;
    entry.active = true;
    entry.stored_at = nowUnix();
    return true;
}

export fn if_tls_set_ech_config(hostname: ?[*:0]const u8, config_list: ?[*]const u8, config_list_len: usize) callconv(.c) c_int {
    const host = hostname orelse return abi.ERR_INVALID;
    const data = config_list orelse return abi.ERR_INVALID;
    const host_len = c.strlen(host);
    if (host_len == 0 or host_len > 255) return abi.ERR_INVALID;
    var parsed: EchConfig = .{};
    if (!parseEchConfigList(data, config_list_len, &parsed)) return abi.ERR_INVALID;
    sessionLock();
    defer sessionUnlock();
    var slot: ?*EchConfig = null;
    for (0..16) |i| {
        if (ech_configs[i].active and echHostEq(&ech_configs[i].host, ech_configs[i].host_len, host, host_len)) {
            slot = &ech_configs[i];
            break;
        }
    }
    if (slot == null) {
        for (0..16) |i| {
            if (!ech_configs[i].active) {
                slot = &ech_configs[i];
                break;
            }
        }
    }
    if (slot == null) {
        slot = &ech_configs[0];
        for (0..16) |i| {
            if (ech_configs[i].stored_at < slot.?.stored_at) slot = &ech_configs[i];
        }
    }
    const entry = slot.?;
    c.free(entry.raw);
    entry.* = parsed;
    _ = c.memcpy(&entry.host, host, host_len);
    entry.host[host_len] = 0;
    entry.host_len = host_len;
    entry.active = true;
    entry.stored_at = nowUnix();
    return abi.OK;
}
export fn if_tls_clear_ech_configs() callconv(.c) void {
    sessionLock();
    defer sessionUnlock();
    for (0..16) |i| {
        c.free(ech_configs[i].raw);
        ech_configs[i] = .{};
    }
}
export fn if_ech_config_info(config_list: ?[*]const u8, config_list_len: usize, out_public_name: ?[*]u8, cap: usize, out_config_id: ?*u8, out_aead_id: ?*u16) callconv(.c) c_int {
    const data = config_list orelse return abi.ERR_INVALID;
    var parsed: EchConfig = .{};
    defer c.free(parsed.raw);
    if (!parseEchConfigList(data, config_list_len, &parsed)) return abi.ERR_INVALID;
    if (out_public_name) |p| {
        if (cap <= parsed.public_name_len) return abi.ERR_INVALID;
        _ = c.memcpy(p, &parsed.public_name, parsed.public_name_len + 1);
    }
    if (out_config_id) |p| p.* = parsed.config_id;
    if (out_aead_id) |p| p.* = parsed.aead_id;
    return abi.OK;
}
fn echHpkeInfo(config: *const EchConfig, out: [*]u8, out_len: *usize) void {
    const prefix = "tls ech";
    _ = c.memcpy(out, prefix.ptr, prefix.len);
    out[prefix.len] = 0;
    _ = c.memcpy(out + prefix.len + 1, config.raw.?, config.raw_len);
    out_len.* = prefix.len + 1 + config.raw_len;
}
export fn if_ech_seal_payload(config_list: ?[*]const u8, config_list_len: usize, inner: ?[*]const u8, inner_len: usize, aad: ?[*]const u8, aad_len: usize, out_enc: ?[*]u8, out_payload: ?[*]u8, out_payload_cap: usize, out_payload_len: ?*usize) callconv(.c) c_int {
    const data = config_list orelse return abi.ERR_INVALID;
    const inner_data = inner orelse return abi.ERR_INVALID;
    const enc_out = out_enc orelse return abi.ERR_INVALID;
    const payload_out = out_payload orelse return abi.ERR_INVALID;
    var config: EchConfig = .{};
    defer c.free(config.raw);
    if (!parseEchConfigList(data, config_list_len, &config)) return abi.ERR_INVALID;
    var info: [8 + 1024]u8 = undefined;
    var info_len: usize = 0;
    if (config.raw_len > 1024) return abi.ERR_INVALID;
    echHpkeInfo(&config, &info, &info_len);
    if (inner_len > out_payload_cap or out_payload_cap - inner_len < 16) return abi.ERR_INVALID;
    var empty: u8 = 0;
    if (!crypto.hpkeSealBase(config.aead_id, &config.public_key, &info, info_len, if (aad) |a| a else @ptrCast(&empty), aad_len, inner_data, inner_len, enc_out, payload_out)) return abi.ERR_INVALID;
    const payload_len = inner_len + 16;
    if (out_payload_len) |p| p.* = payload_len;
    return abi.OK;
}
export fn if_ech_open_payload(config_list: ?[*]const u8, config_list_len: usize, private_key: ?[*]const u8, enc: ?[*]const u8, payload: ?[*]const u8, payload_len: usize, aad: ?[*]const u8, aad_len: usize, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const data = config_list orelse return abi.ERR_INVALID;
    const priv = private_key orelse return abi.ERR_INVALID;
    const enc_data = enc orelse return abi.ERR_INVALID;
    const payload_data = payload orelse return abi.ERR_INVALID;
    const out_data = out orelse return abi.ERR_INVALID;
    var config: EchConfig = .{};
    defer c.free(config.raw);
    if (!parseEchConfigList(data, config_list_len, &config)) return abi.ERR_INVALID;
    var info: [8 + 1024]u8 = undefined;
    var info_len: usize = 0;
    if (config.raw_len > 1024) return abi.ERR_INVALID;
    echHpkeInfo(&config, &info, &info_len);
    if (payload_len < 16 or out_cap < payload_len - 16) return abi.ERR_INVALID;
    var empty: u8 = 0;
    if (!crypto.hpkeOpenBase(config.aead_id, priv, enc_data, &info, info_len, if (aad) |a| a else @ptrCast(&empty), aad_len, payload_data, payload_len, out_data)) return ERR_TLS;
    const plain_len = payload_len - 16;
    if (out_len) |p| p.* = plain_len;
    return abi.OK;
}

const ClientHelloInfo = struct {
    random: [32]u8 = @splat(0),
    session_id: [32]u8 = @splat(0),
    session_id_len: usize = 0,
    suites: [32]u16 = @splat(0),
    suite_count: usize = 0,
    sni: [256]u8 = @splat(0),
    sni_len: usize = 0,
    alpn_list: [512]u8 = @splat(0),
    alpn_list_len: usize = 0,
    offers_tls13: bool = false,
    groups: [16]u16 = @splat(0),
    group_count: usize = 0,
    key_groups: [4]u16 = @splat(0),
    key_data: [4][1216]u8 = @splat(@splat(0)),
    key_lens: [4]usize = @splat(0),
    key_count: usize = 0,
    sig_algs: [32]u16 = @splat(0),
    sig_alg_count: usize = 0,
    cookie_len: usize = 0,
    quic_tp: [2048]u8 = @splat(0),
    quic_tp_len: usize = 0,
    has_quic_tp: bool = false,
    psk_identity: [512]u8 = @splat(0),
    psk_identity_len: usize = 0,
    psk_age: u32 = 0,
    psk_binder_offset: usize = 0,
    psk_binder_len: usize = 0,
    has_psk: bool = false,
    ech_type: u8 = 255,
    ech_config_id: u8 = 0,
    ech_kdf_id: u16 = 0,
    ech_aead_id: u16 = 0,
    ech_enc: [32]u8 = @splat(0),
    ech_enc_len: usize = 0,
    ech_payload_offset: usize = 0,
    ech_payload_len: usize = 0,
    has_ech: bool = false,
    has_early_data: bool = false,
    cert_comp_algs: [8]u16 = @splat(0),
    cert_comp_count: usize = 0,
};
fn parseClientHello(data: [*]const u8, len: usize, info: *ClientHelloInfo) bool {
    info.* = .{};
    if (len < 4 + 2 + 32 + 1 + 2 + 1 + 2 or data[0] != 1) return false;
    const body_len = (@as(usize, data[1]) << 16) | (@as(usize, data[2]) << 8) | data[3];
    if (body_len + 4 != len) return false;
    var pos: usize = 4;
    if (getU16(data, pos) != 0x0303) return false;
    pos += 2;
    _ = c.memcpy(&info.random, data + pos, 32);
    pos += 32;
    info.session_id_len = data[pos];
    pos += 1;
    if (info.session_id_len > 32 or pos + info.session_id_len + 2 > len) return false;
    if (info.session_id_len > 0) _ = c.memcpy(&info.session_id, data + pos, info.session_id_len);
    pos += info.session_id_len;
    const suites_len = getU16(data, pos);
    pos += 2;
    if (suites_len % 2 != 0 or pos + suites_len + 1 > len) return false;
    for (0..suites_len / 2) |i| {
        if (info.suite_count < 32) {
            info.suites[info.suite_count] = getU16(data, pos + i * 2);
            info.suite_count += 1;
        }
    }
    pos += suites_len;
    const comp_len = data[pos];
    pos += 1;
    if (pos + comp_len + 2 > len) return false;
    pos += comp_len;
    const ext_len = getU16(data, pos);
    pos += 2;
    if (pos + ext_len != len) return false;
    const ext_end = len;
    while (pos + 4 <= ext_end) {
        const ext_type = getU16(data, pos);
        const ext_data_len = getU16(data, pos + 2);
        pos += 4;
        if (pos + ext_data_len > ext_end) return false;
        const ext = data + pos;
        switch (ext_type) {
            0 => {
                if (ext_data_len < 5) return false;
                const list_len = getU16(ext, 0);
                if (2 + list_len != ext_data_len or ext[2] != 0) return false;
                const name_len = getU16(ext, 3);
                if (5 + name_len != ext_data_len or name_len > 255) return false;
                _ = c.memcpy(&info.sni, ext + 5, name_len);
                info.sni[name_len] = 0;
                info.sni_len = name_len;
            },
            10 => {
                if (ext_data_len < 2) return false;
                const list_len = getU16(ext, 0);
                if (2 + list_len != ext_data_len or list_len % 2 != 0) return false;
                for (0..list_len / 2) |i| {
                    if (info.group_count < 16) {
                        info.groups[info.group_count] = getU16(ext, 2 + i * 2);
                        info.group_count += 1;
                    }
                }
            },
            13 => {
                if (ext_data_len < 2) return false;
                const list_len = getU16(ext, 0);
                if (2 + list_len != ext_data_len or list_len % 2 != 0) return false;
                for (0..list_len / 2) |i| {
                    if (info.sig_alg_count < 32) {
                        info.sig_algs[info.sig_alg_count] = getU16(ext, 2 + i * 2);
                        info.sig_alg_count += 1;
                    }
                }
            },
            16 => {
                if (ext_data_len < 2 or ext_data_len > 512) return false;
                const list_len = getU16(ext, 0);
                if (2 + list_len != ext_data_len) return false;
                _ = c.memcpy(&info.alpn_list, ext + 2, list_len);
                info.alpn_list_len = list_len;
            },
            43 => {
                if (ext_data_len < 1) return false;
                const list_len = ext[0];
                if (1 + list_len != ext_data_len or list_len % 2 != 0) return false;
                for (0..list_len / 2) |i| {
                    if (getU16(ext, 1 + i * 2) == 0x0304) info.offers_tls13 = true;
                }
            },
            44 => {
                if (ext_data_len < 2) return false;
                const clen = getU16(ext, 0);
                if (2 + clen != ext_data_len) return false;
                info.cookie_len = clen;
            },
            51 => {
                if (ext_data_len < 2) return false;
                const list_len = getU16(ext, 0);
                if (2 + list_len != ext_data_len) return false;
                var kp: usize = 2;
                while (kp + 4 <= ext_data_len) {
                    const group = getU16(ext, kp);
                    const klen = getU16(ext, kp + 2);
                    kp += 4;
                    if (kp + klen > ext_data_len or klen > 1216) return false;
                    if (info.key_count < 4) {
                        info.key_groups[info.key_count] = group;
                        info.key_lens[info.key_count] = klen;
                        if (klen > 0) _ = c.memcpy(&info.key_data[info.key_count], ext + kp, klen);
                        info.key_count += 1;
                    }
                    kp += klen;
                }
                if (kp != ext_data_len) return false;
            },
            57 => {
                if (ext_data_len > 2048) return false;
                if (ext_data_len > 0) _ = c.memcpy(&info.quic_tp, ext, ext_data_len);
                info.quic_tp_len = ext_data_len;
                info.has_quic_tp = true;
            },
            41 => {
                if (pos + ext_data_len != ext_end) return false;
                if (ext_data_len < 2) return false;
                const ids_len = getU16(ext, 0);
                if (2 + ids_len + 2 > ext_data_len) return false;
                var ip: usize = 2;
                const ids_end = 2 + ids_len;
                var first = true;
                while (ip + 2 <= ids_end) {
                    const id_len = getU16(ext, ip);
                    ip += 2;
                    if (ip + id_len + 4 > ids_end) return false;
                    if (first) {
                        if (id_len > 512) return false;
                        _ = c.memcpy(&info.psk_identity, ext + ip, id_len);
                        info.psk_identity_len = id_len;
                        info.psk_age = (@as(u32, ext[ip + id_len]) << 24) | (@as(u32, ext[ip + id_len + 1]) << 16) | (@as(u32, ext[ip + id_len + 2]) << 8) | ext[ip + id_len + 3];
                        first = false;
                    }
                    ip += id_len + 4;
                }
                if (ip != ids_end) return false;
                const binders_len = getU16(ext, ids_end);
                if (ids_end + 2 + binders_len != ext_data_len or binders_len < 1) return false;
                const binder_len = ext[ids_end + 2];
                if (1 + binder_len > binders_len) return false;
                info.psk_binder_offset = pos + ids_end + 3;
                info.psk_binder_len = binder_len;
                info.has_psk = true;
            },
            42 => {
                if (ext_data_len != 0) return false;
                info.has_early_data = true;
            },
            27 => {
                if (ext_data_len < 1) return false;
                const list_len = ext[0];
                if (1 + list_len != ext_data_len or list_len % 2 != 0 or list_len == 0) return false;
                for (0..list_len / 2) |i| {
                    if (info.cert_comp_count < 8) {
                        info.cert_comp_algs[info.cert_comp_count] = getU16(ext, 1 + i * 2);
                        info.cert_comp_count += 1;
                    }
                }
            },
            65037 => {
                if (ext_data_len < 1) return false;
                info.has_ech = true;
                info.ech_type = ext[0];
                if (info.ech_type == 0) {
                    if (ext_data_len < 1 + 2 + 2 + 1 + 2 + 2) return false;
                    info.ech_kdf_id = getU16(ext, 1);
                    info.ech_aead_id = getU16(ext, 3);
                    info.ech_config_id = ext[5];
                    const enc_len = getU16(ext, 6);
                    if (8 + enc_len + 2 > ext_data_len or enc_len > 32) return false;
                    info.ech_enc_len = enc_len;
                    if (enc_len > 0) _ = c.memcpy(&info.ech_enc, ext + 8, enc_len);
                    const payload_len = getU16(ext, 8 + enc_len);
                    if (8 + enc_len + 2 + payload_len != ext_data_len) return false;
                    info.ech_payload_offset = pos + 8 + enc_len + 2;
                    info.ech_payload_len = payload_len;
                } else if (info.ech_type == 1) {
                    if (ext_data_len != 1) return false;
                } else return false;
            },
            else => {},
        }
        pos += ext_data_len;
    }
    return pos == ext_end;
}
fn infoOffersSuite(info: *const ClientHelloInfo, suite: u16) bool {
    for (0..info.suite_count) |i| if (info.suites[i] == suite) return true;
    return false;
}
fn infoKeyShare(info: *const ClientHelloInfo, group: u16) ?usize {
    for (0..info.key_count) |i| if (info.key_groups[i] == group) return i;
    return null;
}
fn infoOffersGroup(info: *const ClientHelloInfo, group: u16) bool {
    for (0..info.group_count) |i| if (info.groups[i] == group) return true;
    return false;
}
fn selectAlpn(server_list: [*]const u8, server_len: usize, client_list: [*]const u8, client_len: usize, out: [*]u8, out_len: *usize) bool {
    var cp: usize = 0;
    while (cp < client_len) {
        const clen = client_list[cp];
        cp += 1;
        if (cp + clen > client_len) return false;
        if (server_len == 0) {
            _ = c.memcpy(out, client_list + cp, clen);
            out[clen] = 0;
            out_len.* = clen;
            return true;
        }
        var sp: usize = 0;
        while (sp <= server_len) {
            var send_end = sp;
            while (send_end < server_len and server_list[send_end] != ',') send_end += 1;
            if (send_end - sp == clen and c.memcmp(server_list + sp, client_list + cp, clen) == 0) {
                _ = c.memcpy(out, client_list + cp, clen);
                out[clen] = 0;
                out_len.* = clen;
                return true;
            }
            if (send_end >= server_len) break;
            sp = send_end + 1;
        }
        cp += clen;
    }
    return false;
}
const ServerTicket = struct {
    identity: [32]u8 = @splat(0),
    psk: [64]u8 = @splat(0),
    psk_len: usize = 0,
    hash_alg: u8 = 0,
    age_add: u32 = 0,
    expires_at: i64 = 0,
    sni: [256]u8 = @splat(0),
    sni_len: usize = 0,
    alpn: [64]u8 = @splat(0),
    alpn_len: usize = 0,
    max_early_data: u32 = 0,
    server_tp: [2048]u8 = @splat(0),
    server_tp_len: usize = 0,
    active: bool = false,
};
fn tpVarintAt(data: [*]const u8, len: usize, pos: *usize, out: *u64) bool {
    if (pos.* >= len) return false;
    const first = data[pos.*];
    const n: usize = @as(usize, 1) << @intCast(first >> 6);
    if (pos.* + n > len) return false;
    var v: u64 = first & 0x3f;
    for (1..n) |i| v = (v << 8) | data[pos.* + i];
    pos.* += n;
    out.* = v;
    return true;
}
fn tpRelevantValue(data: [*]const u8, len: usize, want_id: u64, out: *u64) bool {
    var pos: usize = 0;
    while (pos < len) {
        var id: u64 = 0;
        var vlen: u64 = 0;
        if (!tpVarintAt(data, len, &pos, &id)) return false;
        if (!tpVarintAt(data, len, &pos, &vlen)) return false;
        if (vlen > len - pos) return false;
        if (id == want_id) {
            var vpos = pos;
            var v: u64 = 0;
            if (!tpVarintAt(data, pos + @as(usize, @intCast(vlen)), &vpos, &v)) return false;
            if (vpos != pos + @as(usize, @intCast(vlen))) return false;
            out.* = v;
            return true;
        }
        pos += @intCast(vlen);
    }
    out.* = 0;
    return true;
}
fn quicTpEarlyCompatible(old_tp: [*]const u8, old_len: usize, new_tp: [*]const u8, new_len: usize) bool {
    if (old_len == 0 or new_len == 0) return false;
    const ids = [_]u64{ 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x20 };
    for (ids) |id| {
        var old_v: u64 = 0;
        var new_v: u64 = 0;
        if (!tpRelevantValue(old_tp, old_len, id, &old_v)) return false;
        if (!tpRelevantValue(new_tp, new_len, id, &new_v)) return false;
        if (new_v < old_v) return false;
    }
    return true;
}
var server_tickets: [16]ServerTicket = @splat(.{});
fn serverTicketStore(identity: *const [32]u8, psk: [*]const u8, psk_len: usize, hash_alg: u8, age_add: u32, sni: [*]const u8, sni_len: usize, alpn: [*]const u8, alpn_len: usize, max_early_data: u32, server_tp: ?[*]const u8, server_tp_len: usize) void {
    sessionLock();
    defer sessionUnlock();
    var slot: usize = 0;
    var found = false;
    for (0..16) |i| {
        if (!server_tickets[i].active or server_tickets[i].expires_at <= nowUnix()) {
            slot = i;
            found = true;
            break;
        }
    }
    if (!found) {
        slot = 0;
        for (0..16) |i| if (server_tickets[i].expires_at < server_tickets[slot].expires_at) {
            slot = i;
        };
    }
    server_tickets[slot] = .{};
    _ = c.memcpy(&server_tickets[slot].identity, identity, 32);
    _ = c.memcpy(&server_tickets[slot].psk, psk, psk_len);
    server_tickets[slot].psk_len = psk_len;
    server_tickets[slot].hash_alg = hash_alg;
    server_tickets[slot].age_add = age_add;
    server_tickets[slot].expires_at = nowUnix() + 86400;
    if (sni_len > 0 and sni_len < 256) {
        _ = c.memcpy(&server_tickets[slot].sni, sni, sni_len);
        server_tickets[slot].sni_len = sni_len;
    }
    if (alpn_len > 0 and alpn_len < 64) {
        _ = c.memcpy(&server_tickets[slot].alpn, alpn, alpn_len);
        server_tickets[slot].alpn_len = alpn_len;
    }
    server_tickets[slot].max_early_data = max_early_data;
    if (server_tp != null and server_tp_len > 0 and server_tp_len <= 2048) {
        _ = c.memcpy(&server_tickets[slot].server_tp, server_tp.?, server_tp_len);
        server_tickets[slot].server_tp_len = server_tp_len;
    }
    server_tickets[slot].active = true;
}
fn serverTicketLookup(identity: [*]const u8, identity_len: usize, out: *ServerTicket) bool {
    if (identity_len != 32) return false;
    sessionLock();
    defer sessionUnlock();
    for (0..16) |i| {
        if (server_tickets[i].active and server_tickets[i].expires_at > nowUnix() and crypto.ctEqual(&server_tickets[i].identity, identity, 32)) {
            out.* = server_tickets[i];
            return true;
        }
    }
    return false;
}
pub const TlsServerCore = struct {
    cert_der: ?[*]u8 = null,
    cert_len: usize = 0,
    priv: [32]u8 = @splat(0),
    alpn: [256]u8 = @splat(0),
    alpn_len: usize = 0,
    tp: ?[*]u8 = null,
    tp_len: usize = 0,
    has_tp: bool = false,
    ech_config: EchConfig = .{},
    ech_priv: [32]u8 = @splat(0),
    have_ech: bool = false,
    reject_ech: bool = false,
    force_hrr: bool = false,
    force_hrr_mlkem: bool = false,
    retry_configs: ?[*]u8 = null,
    retry_configs_len: usize = 0,
    state: u8 = 0,
    suite: u16 = 0,
    hash_alg: u8 = 0,
    aead_kind: u8 = 0,
    key_len: usize = 0,
    transcript: [32768]u8 = undefined,
    transcript_len: usize = 0,
    initial_out: [16384]u8 = undefined,
    initial_out_len: usize = 0,
    handshake_out: [32768]u8 = undefined,
    handshake_out_len: usize = 0,
    app_out: [4096]u8 = undefined,
    app_out_len: usize = 0,
    client_hs_secret: [64]u8 = @splat(0),
    server_hs_secret: [64]u8 = @splat(0),
    client_app_secret: [64]u8 = @splat(0),
    server_app_secret: [64]u8 = @splat(0),
    master_secret: [64]u8 = @splat(0),
    resumption_secret: [64]u8 = @splat(0),
    peer_tp: [2048]u8 = @splat(0),
    peer_tp_len: usize = 0,
    peer_sni: [256]u8 = @splat(0),
    peer_sni_len: usize = 0,
    selected_alpn: [64]u8 = @splat(0),
    selected_alpn_len: usize = 0,
    ech_accepted: bool = false,
    ech_rejected: bool = false,
    ech_enc: [32]u8 = @splat(0),
    inner_random: [32]u8 = @splat(0),
    psk_selected: bool = false,
    early_data_accepted: bool = false,
    early_data_offered: bool = false,
    client_early_secret: [64]u8 = @splat(0),
    done: bool = false,
    fn transcriptAppend(self: *TlsServerCore, data: [*]const u8, len: usize) bool {
        if (self.transcript_len + len > self.transcript.len) return false;
        _ = c.memcpy(self.transcript[self.transcript_len..].ptr, data, len);
        self.transcript_len += len;
        return true;
    }
    fn transcriptHash(self: *const TlsServerCore, out: [*]u8) void {
        var ctx = crypto.HashCtx.init(self.hash_alg);
        if (self.transcript_len > 0) ctx.update(&self.transcript, self.transcript_len);
        ctx.final(out);
    }
};
pub fn tlsServerCoreNew(cert_der: [*]const u8, cert_len: usize, priv: [*]const u8, alpn: ?[*]const u8, alpn_len: usize, tp: ?[*]const u8, tp_len: usize, ech_config_list: ?[*]const u8, ech_config_list_len: usize, ech_priv: ?[*]const u8, retry_configs: ?[*]const u8, retry_configs_len: usize, flags: u32) ?*TlsServerCore {
    const core = abi.create(TlsServerCore) orelse return null;
    core.cert_der = abi.allocBytes(cert_len) orelse {
        c.free(core);
        return null;
    };
    _ = c.memcpy(core.cert_der.?, cert_der, cert_len);
    core.cert_len = cert_len;
    _ = c.memcpy(&core.priv, priv, 32);
    if (alpn != null and alpn_len > 0 and alpn_len < 256) {
        _ = c.memcpy(&core.alpn, alpn.?, alpn_len);
        core.alpn_len = alpn_len;
    }
    if (tp != null) {
        core.tp = abi.allocBytes(@max(tp_len, 1)) orelse {
            tlsServerCoreDestroy(core);
            return null;
        };
        if (tp_len > 0) _ = c.memcpy(core.tp.?, tp.?, tp_len);
        core.tp_len = tp_len;
        core.has_tp = true;
    }
    if (ech_config_list != null and ech_priv != null) {
        if (!parseEchConfigList(ech_config_list.?, ech_config_list_len, &core.ech_config)) {
            tlsServerCoreDestroy(core);
            return null;
        }
        _ = c.memcpy(&core.ech_priv, ech_priv.?, 32);
        core.have_ech = true;
    }
    if (retry_configs != null and retry_configs_len > 0) {
        core.retry_configs = abi.allocBytes(retry_configs_len) orelse {
            tlsServerCoreDestroy(core);
            return null;
        };
        _ = c.memcpy(core.retry_configs.?, retry_configs.?, retry_configs_len);
        core.retry_configs_len = retry_configs_len;
    }
    core.force_hrr = (flags & 1) != 0;
    core.reject_ech = (flags & 2) != 0;
    core.force_hrr_mlkem = (flags & 4) != 0;
    return core;
}
pub fn tlsServerCoreDestroy(core: ?*TlsServerCore) void {
    const s = core orelse return;
    c.free(s.cert_der);
    c.free(s.tp);
    c.free(s.retry_configs);
    c.free(s.ech_config.raw);
    crypto.secureZero(@ptrCast(s), @sizeOf(TlsServerCore));
    c.free(s);
}
fn buildServerHello(suite: u16, random: *const [32]u8, session_id: [*]const u8, session_id_len: usize, group: u16, key: ?[*]const u8, key_len: usize, is_hrr: bool, ech_signal: ?*const [8]u8, psk_selected: bool, out: [*]u8, out_len: *usize) bool {
    var pos: usize = 0;
    out[pos] = 2;
    pos += 1;
    const len_pos = pos;
    pos += 3;
    putU16(out, &pos, 0x0303);
    if (is_hrr) {
        const hrr_random = "\xcf\x21\xad\x74\xe5\x9a\x61\x11\xbe\x1d\x8c\x02\x1e\x65\xb8\x91\xc2\xa2\x11\x16\x7a\xbb\x8c\x5e\x07\x9e\x09\xe2\xc8\xa8\x33\x9c";
        putBytes(out, &pos, hrr_random.ptr, 32);
    } else {
        putBytes(out, &pos, random, 32);
    }
    out[pos] = @truncate(session_id_len);
    pos += 1;
    putBytes(out, &pos, session_id, session_id_len);
    putU16(out, &pos, suite);
    out[pos] = 0;
    pos += 1;
    const ext_len_pos = pos;
    pos += 2;
    const ext_start = pos;
    putU16(out, &pos, 43);
    putU16(out, &pos, 2);
    putU16(out, &pos, 0x0304);
    putU16(out, &pos, 51);
    if (is_hrr) {
        putU16(out, &pos, 2);
        putU16(out, &pos, group);
    } else {
        putU16(out, &pos, @intCast(4 + key_len));
        putU16(out, &pos, group);
        putU16(out, &pos, @intCast(key_len));
        putBytes(out, &pos, key.?, key_len);
    }
    if (psk_selected) {
        putU16(out, &pos, 41);
        putU16(out, &pos, 2);
        putU16(out, &pos, 0);
    }
    if (ech_signal) |sig| {
        putU16(out, &pos, 65037);
        putU16(out, &pos, 8);
        putBytes(out, &pos, sig, 8);
    }
    const ext_len = pos - ext_start;
    out[ext_len_pos] = @truncate(ext_len >> 8);
    out[ext_len_pos + 1] = @truncate(ext_len);
    const body_len = pos - 4;
    out[len_pos] = @truncate(body_len >> 16);
    out[len_pos + 1] = @truncate(body_len >> 8);
    out[len_pos + 2] = @truncate(body_len);
    out_len.* = pos;
    return true;
}
fn echDecryptInner(core: *TlsServerCore, outer: [*]const u8, outer_len: usize, outer_info: *const ClientHelloInfo, seq: u64, eff: [*]u8, eff_len: *usize) bool {
    if (!core.have_ech or core.reject_ech) return false;
    if (outer_info.ech_config_id != core.ech_config.config_id) return false;
    if (outer_info.ech_kdf_id != core.ech_config.kdf_id or outer_info.ech_aead_id != core.ech_config.aead_id) return false;
    const enc: [*]const u8 = if (seq == 0) &outer_info.ech_enc else &core.ech_enc;
    if (seq == 0 and outer_info.ech_enc_len != 32) return false;
    if (seq > 0 and outer_info.ech_enc_len != 0) return false;
    var info: [8 + 1024]u8 = undefined;
    var info_len: usize = 0;
    if (core.ech_config.raw_len > 1024) return false;
    echHpkeInfo(&core.ech_config, &info, &info_len);
    var aad: [16384]u8 = undefined;
    if (outer_len - 4 > aad.len) return false;
    _ = c.memcpy(&aad, outer + 4, outer_len - 4);
    for (0..outer_info.ech_payload_len) |i| aad[outer_info.ech_payload_offset - 4 + i] = 0;
    var plain: [16384]u8 = undefined;
    if (outer_info.ech_payload_len < 16 or outer_info.ech_payload_len - 16 > plain.len) return false;
    const plain_len = outer_info.ech_payload_len - 16;
    if (!crypto.hpkeOpenBaseSeq(core.ech_config.aead_id, &core.ech_priv, enc, seq, &info, info_len, &aad, outer_len - 4, outer + outer_info.ech_payload_offset, outer_info.ech_payload_len, &plain)) return false;
    if (plain_len < 2 + 32 + 1 + 2 + 1 + 2) return false;
    if (plain[34] != 0) return false;
    var scan: usize = 35;
    if (scan + 2 > plain_len) return false;
    const suites_len = getU16(&plain, scan);
    scan += 2 + suites_len;
    if (scan + 1 > plain_len) return false;
    const comp_len = plain[scan];
    scan += 1 + comp_len;
    if (scan + 2 > plain_len) return false;
    const ext_len = getU16(&plain, scan);
    scan += 2 + ext_len;
    if (scan > plain_len) return false;
    for (scan..plain_len) |i| if (plain[i] != 0) return false;
    const body_len = scan;
    var pos: usize = 0;
    eff[pos] = 1;
    pos += 1;
    const total_body = body_len + outer_info.session_id_len;
    eff[pos] = @truncate(total_body >> 16);
    eff[pos + 1] = @truncate(total_body >> 8);
    eff[pos + 2] = @truncate(total_body);
    pos += 3;
    _ = c.memcpy(eff + pos, &plain, 34);
    pos += 34;
    eff[pos] = @truncate(outer_info.session_id_len);
    pos += 1;
    if (outer_info.session_id_len > 0) _ = c.memcpy(eff + pos, &outer_info.session_id, outer_info.session_id_len);
    pos += outer_info.session_id_len;
    _ = c.memcpy(eff + pos, plain[35..].ptr, body_len - 35);
    pos += body_len - 35;
    eff_len.* = pos;
    crypto.secureZero(&plain, plain_len);
    return true;
}
pub fn tlsServerCoreFeedInitial(core: *TlsServerCore, data: [*]const u8, len: usize) bool {
    core.initial_out_len = 0;
    core.handshake_out_len = 0;
    if (core.state > 1) return false;
    const is_second = core.state == 1;
    var outer_info: ClientHelloInfo = undefined;
    if (!parseClientHello(data, len, &outer_info)) return false;
    var eff_buf: [16384]u8 = undefined;
    var eff_len: usize = 0;
    var info: ClientHelloInfo = undefined;
    var decrypted = false;
    if (outer_info.has_ech and outer_info.ech_type == 0) {
        if (echDecryptInner(core, data, len, &outer_info, if (is_second) 1 else 0, &eff_buf, &eff_len)) {
            if (!parseClientHello(&eff_buf, eff_len, &info)) return false;
            if (!info.has_ech or info.ech_type != 1) return false;
            decrypted = true;
            if (!is_second) {
                core.ech_accepted = true;
                core.ech_rejected = false;
                _ = c.memcpy(&core.ech_enc, &outer_info.ech_enc, 32);
                _ = c.memcpy(&core.inner_random, &info.random, 32);
            } else if (!core.ech_accepted) return false;
        }
    }
    if (!decrypted) {
        if (is_second and core.ech_accepted) return false;
        _ = c.memcpy(&eff_buf, data, len);
        eff_len = len;
        info = outer_info;
        if (outer_info.has_ech and outer_info.ech_type == 0 and !is_second and core.have_ech and outer_info.ech_config_id == core.ech_config.config_id and outer_info.ech_kdf_id == core.ech_config.kdf_id and outer_info.ech_aead_id == core.ech_config.aead_id) {
            core.ech_rejected = true;
            core.ech_accepted = false;
        }
    }
    if (!info.offers_tls13) return false;
    if (info.sni_len > 0) {
        _ = c.memcpy(&core.peer_sni, &info.sni, info.sni_len);
        core.peer_sni[info.sni_len] = 0;
        core.peer_sni_len = info.sni_len;
    }
    if (info.has_quic_tp) {
        _ = c.memcpy(&core.peer_tp, &info.quic_tp, info.quic_tp_len);
        core.peer_tp_len = info.quic_tp_len;
    }
    var suite: u16 = 0;
    var ticket: ServerTicket = .{};
    var psk_selected = false;
    if (info.has_psk and serverTicketLookup(&info.psk_identity, info.psk_identity_len, &ticket)) {
        const candidate: u16 = if (ticket.hash_alg == crypto.HASH_SHA384) 0x1302 else 0x1301;
        if (infoOffersSuite(&info, candidate) and info.psk_binder_len == crypto.hashLen(ticket.hash_alg)) {
            var early: [64]u8 = undefined;
            if (!hkdfExtract(ticket.hash_alg, null, 0, &ticket.psk, ticket.psk_len, &early)) return false;
            var binder_key: [64]u8 = undefined;
            var empty_hash: [64]u8 = undefined;
            crypto.hashOnce(ticket.hash_alg, @ptrCast(&[_]u8{0}), 0, &empty_hash);
            if (!deriveSecret(ticket.hash_alg, &early, "res binder", &empty_hash, &binder_key)) return false;
            var ctx = crypto.HashCtx.init(ticket.hash_alg);
            if (is_second) ctx.update(&core.transcript, core.transcript_len);
            ctx.update(&eff_buf, info.psk_binder_offset - 3);
            var th: [64]u8 = undefined;
            ctx.final(&th);
            var expected: [64]u8 = undefined;
            if (!finishedVerifyData(ticket.hash_alg, &binder_key, &th, &expected)) return false;
            if (crypto.ctEqual(&expected, eff_buf[info.psk_binder_offset..].ptr, info.psk_binder_len)) {
                var context_ok = true;
                if (ticket.sni_len > 0 and (info.sni_len != ticket.sni_len or c.memcmp(&info.sni, &ticket.sni, ticket.sni_len) != 0)) context_ok = false;
                if (ticket.alpn_len > 0) {
                    var alpn_ok = false;
                    var ap: usize = 0;
                    while (ap < info.alpn_list_len) {
                        const alen = info.alpn_list[ap];
                        ap += 1;
                        if (ap + alen > info.alpn_list_len) break;
                        if (alen == ticket.alpn_len and c.memcmp(info.alpn_list[ap..].ptr, &ticket.alpn, alen) == 0) alpn_ok = true;
                        ap += alen;
                    }
                    if (!alpn_ok) context_ok = false;
                }
                const ticket_age_ms = info.psk_age -% ticket.age_add;
                if (ticket_age_ms > 604800000) context_ok = false;
                if (context_ok) {
                    psk_selected = true;
                    suite = candidate;
                }
            }
        }
    }
    if (suite == 0) {
        if (infoOffersSuite(&info, 0x1301)) {
            suite = 0x1301;
        } else if (infoOffersSuite(&info, 0x1303)) {
            suite = 0x1303;
        } else if (infoOffersSuite(&info, 0x1302)) {
            suite = 0x1302;
        } else return false;
    }
    core.suite = suite;
    if (!suiteParams(suite, &core.hash_alg, &core.aead_kind, &core.key_len)) return false;
    core.psk_selected = psk_selected;
    core.early_data_offered = info.has_early_data;
    core.early_data_accepted = false;
    if (!is_second and psk_selected and info.has_early_data and ticket.max_early_data > 0 and core.has_tp and core.tp != null) {
        if (quicTpEarlyCompatible(&ticket.server_tp, ticket.server_tp_len, core.tp.?, core.tp_len)) {
            core.early_data_accepted = true;
        }
    }
    if (!is_second) core.transcript_len = 0;
    if (!core.transcriptAppend(&eff_buf, eff_len)) return false;
    const want_hrr_mlkem = core.force_hrr_mlkem and !is_second and infoKeyShare(&info, GROUP_X25519_MLKEM768) == null and infoOffersGroup(&info, GROUP_X25519_MLKEM768);
    const want_group: u16 = if (core.force_hrr and !is_second) 0x0017 else if (want_hrr_mlkem) GROUP_X25519_MLKEM768 else if (infoKeyShare(&info, GROUP_X25519_MLKEM768) != null) GROUP_X25519_MLKEM768 else if (infoKeyShare(&info, 0x001d) != null) 0x001d else if (infoKeyShare(&info, 0x0017) != null) 0x0017 else if (infoKeyShare(&info, 0x0018) != null) 0x0018 else if (infoKeyShare(&info, 0x0019) != null) 0x0019 else if (infoKeyShare(&info, 0x001e) != null) 0x001e else 0;
    if (want_group == 0) return false;
    if (core.early_data_accepted) {
        var early_secret: [64]u8 = undefined;
        if (!hkdfExtract(core.hash_alg, null, 0, &ticket.psk, ticket.psk_len, &early_secret)) return false;
        var ch_hash: [64]u8 = undefined;
        core.transcriptHash(&ch_hash);
        if (!deriveSecret(core.hash_alg, &early_secret, "c e traffic", &ch_hash, &core.client_early_secret)) return false;
        crypto.secureZero(&early_secret, 64);
    }
    if ((core.force_hrr or want_hrr_mlkem) and !is_second) {
        if (!infoOffersGroup(&info, want_group)) return false;
        var hrr: [1024]u8 = undefined;
        var hrr_len: usize = 0;
        var signal: [8]u8 = @splat(0);
        var signal_ptr: ?*const [8]u8 = null;
        if (core.ech_accepted) signal_ptr = &signal;
        var zero_random: [32]u8 = @splat(0);
        if (!buildServerHello(suite, &zero_random, &info.session_id, info.session_id_len, want_group, null, 0, true, signal_ptr, false, &hrr, &hrr_len)) return false;
        if (core.ech_accepted) {
            var ext_offset: usize = 0;
            var pos: usize = 4 + 2 + 32 + 1 + info.session_id_len + 2 + 1 + 2;
            const ext_end = hrr_len;
            while (pos + 4 <= ext_end) {
                const ext_type = getU16(&hrr, pos);
                const ext_data_len = getU16(&hrr, pos + 2);
                if (ext_type == 65037) ext_offset = pos + 4;
                pos += 4 + ext_data_len;
            }
            if (ext_offset == 0) return false;
            if (!echAcceptanceSignal(core.hash_alg, &core.inner_random, &eff_buf, eff_len, &hrr, hrr_len, ext_offset, true, &signal)) return false;
            _ = c.memcpy(hrr[ext_offset..].ptr, &signal, 8);
        }
        var hash_buf: [64]u8 = undefined;
        core.transcriptHash(&hash_buf);
        const hlen = crypto.hashLen(core.hash_alg);
        core.transcript_len = 0;
        var synthetic: [4 + 64]u8 = undefined;
        synthetic[0] = 254;
        synthetic[1] = 0;
        synthetic[2] = 0;
        synthetic[3] = @truncate(hlen);
        _ = c.memcpy(synthetic[4..].ptr, &hash_buf, hlen);
        if (!core.transcriptAppend(&synthetic, 4 + hlen)) return false;
        if (!core.transcriptAppend(&hrr, hrr_len)) return false;
        _ = c.memcpy(&core.initial_out, &hrr, hrr_len);
        core.initial_out_len = hrr_len;
        core.state = 1;
        return true;
    }
    const key_index = infoKeyShare(&info, want_group) orelse return false;
    var kx: KeyExchange = undefined;
    var shared: [256]u8 = undefined;
    var shared_len: usize = 0;
    if (want_group == GROUP_X25519_MLKEM768) {
        if (!serverHybridExchange(&info.key_data[key_index], info.key_lens[key_index], &kx, &shared, &shared_len)) return false;
    } else {
        if (!generateKeyExchange(want_group, &kx)) return false;
        if (!computeSharedSecret(&kx, &info.key_data[key_index], info.key_lens[key_index], &shared, &shared_len)) return false;
    }
    var server_random: [32]u8 = undefined;
    if (!crypto.randomBytes(&server_random, 32)) return false;
    if (core.ech_accepted) {
        for (24..32) |i| server_random[i] = 0;
    }
    var sh: [2048]u8 = undefined;
    var sh_len: usize = 0;
    if (!buildServerHello(suite, &server_random, &info.session_id, info.session_id_len, want_group, &kx.pubkey, kx.pubkey_len, false, null, psk_selected, &sh, &sh_len)) return false;
    if (core.ech_accepted) {
        var signal: [8]u8 = undefined;
        if (!echAcceptanceSignal(core.hash_alg, &core.inner_random, &core.transcript, core.transcript_len, &sh, sh_len, 30, false, &signal)) return false;
        _ = c.memcpy(sh[30..].ptr, &signal, 8);
    }
    if (!core.transcriptAppend(&sh, sh_len)) return false;
    _ = c.memcpy(&core.initial_out, &sh, sh_len);
    core.initial_out_len = sh_len;
    var early: [64]u8 = undefined;
    if (psk_selected) {
        if (!hkdfExtract(core.hash_alg, null, 0, &ticket.psk, ticket.psk_len, &early)) return false;
    } else {
        var zeros: [64]u8 = @splat(0);
        if (!hkdfExtract(core.hash_alg, null, 0, &zeros, crypto.hashLen(core.hash_alg), &early)) return false;
    }
    var empty_hash: [64]u8 = undefined;
    crypto.hashOnce(core.hash_alg, @ptrCast(&[_]u8{0}), 0, &empty_hash);
    var derived: [64]u8 = undefined;
    if (!deriveSecret(core.hash_alg, &early, "derived", &empty_hash, &derived)) return false;
    var handshake_secret: [64]u8 = undefined;
    if (!hkdfExtract(core.hash_alg, &derived, crypto.hashLen(core.hash_alg), &shared, shared_len, &handshake_secret)) return false;
    crypto.secureZero(&shared, 256);
    var th: [64]u8 = undefined;
    core.transcriptHash(&th);
    if (!deriveSecret(core.hash_alg, &handshake_secret, "c hs traffic", &th, &core.client_hs_secret)) return false;
    if (!deriveSecret(core.hash_alg, &handshake_secret, "s hs traffic", &th, &core.server_hs_secret)) return false;
    if (!deriveSecret(core.hash_alg, &handshake_secret, "derived", &empty_hash, &derived)) return false;
    var zeros2: [64]u8 = @splat(0);
    if (!hkdfExtract(core.hash_alg, &derived, crypto.hashLen(core.hash_alg), &zeros2, crypto.hashLen(core.hash_alg), &core.master_secret)) return false;
    var flight: [32768]u8 = undefined;
    var fpos: usize = 0;
    {
        const msg_start = fpos;
        flight[fpos] = 8;
        fpos += 4;
        const ext_len_pos = fpos;
        fpos += 2;
        const ext_start = fpos;
        if (info.sni_len > 0) {
            putU16(&flight, &fpos, 0);
            putU16(&flight, &fpos, 0);
        }
        if (info.alpn_list_len > 0) {
            var selected: [64]u8 = undefined;
            var selected_len: usize = 0;
            if (!selectAlpn(&core.alpn, core.alpn_len, &info.alpn_list, info.alpn_list_len, &selected, &selected_len)) return false;
            _ = c.memcpy(&core.selected_alpn, &selected, selected_len + 1);
            core.selected_alpn_len = selected_len;
            putU16(&flight, &fpos, 16);
            putU16(&flight, &fpos, @intCast(3 + selected_len));
            putU16(&flight, &fpos, @intCast(1 + selected_len));
            flight[fpos] = @truncate(selected_len);
            fpos += 1;
            putBytes(&flight, &fpos, &selected, selected_len);
        }
        if (core.early_data_accepted) {
            putU16(&flight, &fpos, 42);
            putU16(&flight, &fpos, 0);
        }
        if (core.has_tp) {
            putU16(&flight, &fpos, 57);
            putU16(&flight, &fpos, @intCast(core.tp_len));
            if (core.tp_len > 0) putBytes(&flight, &fpos, core.tp.?, core.tp_len);
        }
        if (core.ech_rejected and core.retry_configs != null and core.retry_configs_len > 0) {
            putU16(&flight, &fpos, 65037);
            putU16(&flight, &fpos, @intCast(core.retry_configs_len));
            putBytes(&flight, &fpos, core.retry_configs.?, core.retry_configs_len);
        }
        const ext_len = fpos - ext_start;
        flight[ext_len_pos] = @truncate(ext_len >> 8);
        flight[ext_len_pos + 1] = @truncate(ext_len);
        const body_len = fpos - msg_start - 4;
        flight[msg_start + 1] = @truncate(body_len >> 16);
        flight[msg_start + 2] = @truncate(body_len >> 8);
        flight[msg_start + 3] = @truncate(body_len);
        if (!core.transcriptAppend(flight[msg_start..].ptr, fpos - msg_start)) return false;
    }
    if (!psk_selected) {
        const msg_start = fpos;
        var cert_body: [32768]u8 = undefined;
        var cbpos: usize = 0;
        cert_body[cbpos] = 0;
        cbpos += 1;
        const list_len = 3 + core.cert_len + 2;
        cert_body[cbpos] = @truncate(list_len >> 16);
        cert_body[cbpos + 1] = @truncate(list_len >> 8);
        cert_body[cbpos + 2] = @truncate(list_len);
        cbpos += 3;
        cert_body[cbpos] = @truncate(core.cert_len >> 16);
        cert_body[cbpos + 1] = @truncate(core.cert_len >> 8);
        cert_body[cbpos + 2] = @truncate(core.cert_len);
        cbpos += 3;
        if (cbpos + core.cert_len + 2 > cert_body.len) return false;
        _ = c.memcpy(cert_body[cbpos..].ptr, core.cert_der.?, core.cert_len);
        cbpos += core.cert_len;
        putU16(&cert_body, &cbpos, 0);
        var compressed: ?[*]u8 = null;
        var compressed_len: usize = 0;
        var compressed_alg: u16 = 0;
        defer c.free(compressed);
        for (0..info.cert_comp_count) |i| {
            const alg = info.cert_comp_algs[i];
            var candidate: ?[*]u8 = null;
            var candidate_len: usize = 0;
            const rc = switch (alg) {
                1 => compress.if_compress_zlib(&cert_body, cbpos, &candidate, &candidate_len),
                2 => compress.if_compress_brotli(&cert_body, cbpos, &candidate, &candidate_len),
                3 => compress.if_compress_zstd(&cert_body, cbpos, &candidate, &candidate_len),
                else => -1,
            };
            if (rc != 0) {
                c.free(candidate);
                continue;
            }
            if (compressed == null or candidate_len < compressed_len) {
                c.free(compressed);
                compressed = candidate;
                compressed_len = candidate_len;
                compressed_alg = alg;
            } else {
                c.free(candidate);
            }
        }
        const use_compressed = compressed != null and compressed_len + 8 < cbpos;
        if (use_compressed) {
            if (fpos + 4 + 8 + compressed_len > flight.len) return false;
            flight[fpos] = 25;
            fpos += 4;
            putU16(&flight, &fpos, compressed_alg);
            flight[fpos] = @truncate(cbpos >> 16);
            flight[fpos + 1] = @truncate(cbpos >> 8);
            flight[fpos + 2] = @truncate(cbpos);
            fpos += 3;
            flight[fpos] = @truncate(compressed_len >> 16);
            flight[fpos + 1] = @truncate(compressed_len >> 8);
            flight[fpos + 2] = @truncate(compressed_len);
            fpos += 3;
            _ = c.memcpy(flight[fpos..].ptr, compressed.?, compressed_len);
            fpos += compressed_len;
        } else {
            if (fpos + 4 + cbpos > flight.len) return false;
            flight[fpos] = 11;
            fpos += 4;
            _ = c.memcpy(flight[fpos..].ptr, &cert_body, cbpos);
            fpos += cbpos;
        }
        const body_len = fpos - msg_start - 4;
        flight[msg_start + 1] = @truncate(body_len >> 16);
        flight[msg_start + 2] = @truncate(body_len >> 8);
        flight[msg_start + 3] = @truncate(body_len);
        if (!core.transcriptAppend(flight[msg_start..].ptr, fpos - msg_start)) return false;
        const cv_start = fpos;
        flight[fpos] = 15;
        fpos += 4;
        var server_cert: Cert = undefined;
        const server_is_ed25519 = parseCert(core.cert_der.?, core.cert_len, &server_cert) and server_cert.key_kind == 3;
        putU16(&flight, &fpos, if (server_is_ed25519) @as(u16, 0x0807) else @as(u16, 0x0403));
        const sig_len_pos = fpos;
        fpos += 2;
        var th2: [64]u8 = undefined;
        core.transcriptHash(&th2);
        var input: [64 + 33 + 1 + 64]u8 = undefined;
        for (0..64) |i| input[i] = ' ';
        const context = "TLS 1.3, server CertificateVerify";
        _ = c.memcpy(input[64..].ptr, context.ptr, context.len);
        var ipos = 64 + context.len;
        input[ipos] = 0;
        ipos += 1;
        _ = c.memcpy(input[ipos..].ptr, &th2, crypto.hashLen(core.hash_alg));
        ipos += crypto.hashLen(core.hash_alg);
        var digest: [32]u8 = undefined;
        crypto.hashOnce(crypto.HASH_SHA256, &input, ipos, &digest);
        var sig_len: usize = 0;
        if (server_is_ed25519) {
            crypto.ed25519Sign(&core.priv, &input, ipos, flight[fpos..].ptr, null);
            sig_len = 64;
        } else if (!crypto.ecdsaSignDer(crypto.CURVE_P256, &core.priv, 32, &digest, 32, flight[fpos..].ptr, 128, &sig_len)) return false;
        fpos += sig_len;
        flight[sig_len_pos] = @truncate(sig_len >> 8);
        flight[sig_len_pos + 1] = @truncate(sig_len);
        const cv_body = fpos - cv_start - 4;
        flight[cv_start + 1] = @truncate(cv_body >> 16);
        flight[cv_start + 2] = @truncate(cv_body >> 8);
        flight[cv_start + 3] = @truncate(cv_body);
        if (!core.transcriptAppend(flight[cv_start..].ptr, fpos - cv_start)) return false;
    }
    {
        const msg_start = fpos;
        flight[fpos] = 20;
        fpos += 4;
        var th3: [64]u8 = undefined;
        core.transcriptHash(&th3);
        if (!finishedVerifyData(core.hash_alg, &core.server_hs_secret, &th3, flight[fpos..].ptr)) return false;
        fpos += crypto.hashLen(core.hash_alg);
        const body_len = fpos - msg_start - 4;
        flight[msg_start + 1] = @truncate(body_len >> 16);
        flight[msg_start + 2] = @truncate(body_len >> 8);
        flight[msg_start + 3] = @truncate(body_len);
        if (!core.transcriptAppend(flight[msg_start..].ptr, fpos - msg_start)) return false;
    }
    var th4: [64]u8 = undefined;
    core.transcriptHash(&th4);
    if (!deriveSecret(core.hash_alg, &core.master_secret, "c ap traffic", &th4, &core.client_app_secret)) return false;
    if (!deriveSecret(core.hash_alg, &core.master_secret, "s ap traffic", &th4, &core.server_app_secret)) return false;
    _ = c.memcpy(&core.handshake_out, &flight, fpos);
    core.handshake_out_len = fpos;
    core.state = 2;
    return true;
}
pub fn tlsServerCoreFeedHandshake(core: *TlsServerCore, data: [*]const u8, len: usize) bool {
    core.app_out_len = 0;
    if (core.state != 2) return false;
    const hlen = crypto.hashLen(core.hash_alg);
    if (len != 4 + hlen or data[0] != 20) return false;
    var th: [64]u8 = undefined;
    core.transcriptHash(&th);
    var expected: [64]u8 = undefined;
    if (!finishedVerifyData(core.hash_alg, &core.client_hs_secret, &th, &expected)) return false;
    if (!crypto.ctEqual(&expected, data + 4, hlen)) return false;
    if (!core.transcriptAppend(data, len)) return false;
    var th2: [64]u8 = undefined;
    core.transcriptHash(&th2);
    if (!deriveSecret(core.hash_alg, &core.master_secret, "res master", &th2, &core.resumption_secret)) return false;
    core.state = 3;
    core.done = true;
    var pos: usize = 0;
    for (0..2) |_| {
        var identity: [32]u8 = undefined;
        var nonce: [8]u8 = undefined;
        var age_bytes: [4]u8 = undefined;
        if (!crypto.randomBytes(&identity, 32) or !crypto.randomBytes(&nonce, 8) or !crypto.randomBytes(&age_bytes, 4)) break;
        const age_add = (@as(u32, age_bytes[0]) << 24) | (@as(u32, age_bytes[1]) << 16) | (@as(u32, age_bytes[2]) << 8) | age_bytes[3];
        var psk: [64]u8 = undefined;
        if (!crypto.hkdfExpandLabel(core.hash_alg, &core.resumption_secret, "resumption", &nonce, 8, &psk, hlen)) break;
        const max_early: u32 = if (core.has_tp) 0xffffffff else 0;
        serverTicketStore(&identity, &psk, hlen, core.hash_alg, age_add, &core.peer_sni, core.peer_sni_len, &core.selected_alpn, core.selected_alpn_len, max_early, core.tp, core.tp_len);
        const msg_start = pos;
        core.app_out[pos] = 4;
        pos += 4;
        const body_start = pos;
        const lifetime: u32 = 86400;
        core.app_out[pos] = @truncate(lifetime >> 24);
        core.app_out[pos + 1] = @truncate(lifetime >> 16);
        core.app_out[pos + 2] = @truncate(lifetime >> 8);
        core.app_out[pos + 3] = @truncate(lifetime);
        pos += 4;
        core.app_out[pos] = @truncate(age_add >> 24);
        core.app_out[pos + 1] = @truncate(age_add >> 16);
        core.app_out[pos + 2] = @truncate(age_add >> 8);
        core.app_out[pos + 3] = @truncate(age_add);
        pos += 4;
        core.app_out[pos] = 8;
        pos += 1;
        _ = c.memcpy(core.app_out[pos..].ptr, &nonce, 8);
        pos += 8;
        putU16(&core.app_out, &pos, 32);
        _ = c.memcpy(core.app_out[pos..].ptr, &identity, 32);
        pos += 32;
        if (core.has_tp) {
            putU16(&core.app_out, &pos, 8);
            putU16(&core.app_out, &pos, 42);
            putU16(&core.app_out, &pos, 4);
            core.app_out[pos] = 0xff;
            core.app_out[pos + 1] = 0xff;
            core.app_out[pos + 2] = 0xff;
            core.app_out[pos + 3] = 0xff;
            pos += 4;
        } else {
            putU16(&core.app_out, &pos, 0);
        }
        const body_len = pos - body_start;
        core.app_out[msg_start + 1] = @truncate(body_len >> 16);
        core.app_out[msg_start + 2] = @truncate(body_len >> 8);
        core.app_out[msg_start + 3] = @truncate(body_len);
        crypto.secureZero(&psk, 64);
    }
    core.app_out_len = pos;
    return true;
}

pub const QuicTlsClient = struct {
    hostname: [256]u8 = @splat(0),
    hostname_len: usize = 0,
    alpn: [256]u8 = @splat(0),
    alpn_len: usize = 0,
    tp: ?[*]u8 = null,
    tp_len: usize = 0,
    anchors: ?[*]Cert = null,
    anchor_len: usize = 0,
    anchor_buf: ?[*]u8 = null,
    insecure: bool = false,
    now: i64 = 0,
    kx: KeyExchange = undefined,
    kx2: KeyExchange = .{},
    random: [32]u8 = @splat(0),
    transcript: [32768]u8 = undefined,
    transcript_len: usize = 0,
    initial_out: [16384]u8 = undefined,
    initial_out_len: usize = 0,
    handshake_out: [4096]u8 = undefined,
    handshake_out_len: usize = 0,
    suite: u16 = 0,
    hash_alg: u8 = 0,
    aead_kind: u8 = 0,
    key_len: usize = 0,
    client_hs_secret: [64]u8 = @splat(0),
    server_hs_secret: [64]u8 = @splat(0),
    client_app_secret: [64]u8 = @splat(0),
    server_app_secret: [64]u8 = @splat(0),
    master_secret: [64]u8 = @splat(0),
    peer_tp: [2048]u8 = @splat(0),
    peer_tp_len: usize = 0,
    has_peer_tp: bool = false,
    selected_alpn: [64]u8 = @splat(0),
    selected_alpn_len: usize = 0,
    state: u8 = 0,
    done: bool = false,
    flags: u32 = 0,
    ticket: Ticket13 = .{},
    have_ticket: bool = false,
    resumed: bool = false,
    early_data_state: u8 = 0,
    client_early_secret: [64]u8 = @splat(0),
    resumption_secret: [64]u8 = @splat(0),
    have_resumption_secret: bool = false,
    ech_state: u8 = 0,
    ech_config: EchConfig = .{},
    have_ech: bool = false,
    ech_sk_e: [32]u8 = @splat(0),
    ech_enc: [32]u8 = @splat(0),
    ech_outer_random: [32]u8 = @splat(0),
    inner_ch: [16384]u8 = undefined,
    inner_ch_len: usize = 0,
    outer_ch: [16384]u8 = undefined,
    outer_ch_len: usize = 0,
    ech_payload_offset: usize = 0,
    ech_payload_len: usize = 0,
    grease_enc: [32]u8 = @splat(0),
    fn transcriptAppend(self: *QuicTlsClient, data: [*]const u8, len: usize) bool {
        if (self.transcript_len + len > self.transcript.len) return false;
        _ = c.memcpy(self.transcript[self.transcript_len..].ptr, data, len);
        self.transcript_len += len;
        return true;
    }
    fn transcriptHash(self: *const QuicTlsClient, out: [*]u8) void {
        var ctx = crypto.HashCtx.init(self.hash_alg);
        if (self.transcript_len > 0) ctx.update(&self.transcript, self.transcript_len);
        ctx.final(out);
    }
};
pub fn quicTlsClientNew(hostname: [*]const u8, hostname_len: usize, alpn: [*]const u8, alpn_len: usize, tp: [*]const u8, tp_len: usize, opts: ?*const TlsOptions) ?*QuicTlsClient {
    if (hostname_len == 0 or hostname_len > 255 or alpn_len == 0 or alpn_len > 255) return null;
    const client = abi.create(QuicTlsClient) orelse return null;
    _ = c.memcpy(&client.hostname, hostname, hostname_len);
    client.hostname_len = hostname_len;
    _ = c.memcpy(&client.alpn, alpn, alpn_len);
    client.alpn_len = alpn_len;
    client.tp = abi.allocBytes(@max(tp_len, 1)) orelse {
        quicTlsClientDestroy(client);
        return null;
    };
    if (tp_len > 0) _ = c.memcpy(client.tp.?, tp, tp_len);
    client.tp_len = tp_len;
    client.now = nowUnix();
    if (opts) |o| {
        client.insecure = (o.flags & FLAG_INSECURE_SKIP_VERIFY) != 0;
        if (o.now_unix != 0) client.now = o.now_unix;
    }
    if (!client.insecure) {
        var buf_len: usize = 0;
        var buf_cap: usize = 0;
        if (!loadAnchors(opts, &client.anchor_buf, &buf_len, &buf_cap, &client.anchors, &client.anchor_len)) {
            quicTlsClientDestroy(client);
            return null;
        }
    }
    if (!crypto.randomBytes(&client.random, 32)) {
        quicTlsClientDestroy(client);
        return null;
    }
    if (opts) |o| client.flags = o.flags;
    if (client.flags & FLAG_DISABLE_MLKEM == 0 and client.flags & FLAG_DISABLE_MLKEM_SHARE == 0) {
        if (!generateKeyExchange(GROUP_X25519_MLKEM768, &client.kx) or !generateKeyExchange(0x001d, &client.kx2)) {
            quicTlsClientDestroy(client);
            return null;
        }
    } else if (!generateKeyExchange(0x001d, &client.kx)) {
        quicTlsClientDestroy(client);
        return null;
    }
    if (client.flags & FLAG_DISABLE_RESUMPTION == 0) {
        client.have_ticket = ticket13TakeFor(hostname, hostname_len, alpn, alpn_len, true, &client.ticket);
    }
    const offer_early = client.have_ticket and client.ticket.max_early_data > 0 and client.flags & FLAG_DISABLE_EARLY_DATA == 0;
    if (offer_early) client.early_data_state = 1;
    var psk_age: u32 = 0;
    if (client.have_ticket) {
        const age_ms: i64 = @max(0, (nowUnix() - client.ticket.received_at) * 1000);
        psk_age = @as(u32, @truncate(@as(u64, @intCast(age_ms)))) +% client.ticket.age_add;
    }
    var binder_offset: usize = 0;
    var empty_sid: [1]u8 = .{0};
    var ch_opts = ChOptions{
        .hostname = &client.hostname,
        .hostname_len = hostname_len,
        .alpn = &client.alpn,
        .alpn_len = alpn_len,
        .kx = &client.kx,
        .kx2 = if (client.kx2.group != 0) &client.kx2 else null,
        .offer_mlkem = client.flags & FLAG_DISABLE_MLKEM == 0,
        .cookie = null,
        .cookie_len = 0,
        .session_id = &empty_sid,
        .session_id_len = 0,
        .offer_tls13 = true,
        .offer_tls12 = false,
        .psk_ticket = if (client.have_ticket) client.ticket.ticket else null,
        .psk_ticket_len = if (client.have_ticket) client.ticket.ticket_len else 0,
        .psk_age = psk_age,
        .psk_binder_len = if (client.have_ticket) crypto.hashLen(client.ticket.hash_alg) else 0,
        .psk_hash_alg = if (client.have_ticket) client.ticket.hash_alg else crypto.HASH_SHA256,
        .session_ticket12 = null,
        .session_ticket12_len = 0,
        .binder_offset = &binder_offset,
        .quic_tp = client.tp,
        .quic_tp_len = tp_len,
        .early_data = offer_early,
        .cert_compression = client.flags & FLAG_DISABLE_CERT_COMPRESSION == 0,
    };
    client.have_ech = echConfigLookup(hostname, hostname_len, &client.ech_config);
    if (client.have_ech) {
        client.ech_state = 4;
        var inner_binder_offset: usize = 0;
        var inner_opts = ch_opts;
        inner_opts.ech_inner = true;
        inner_opts.binder_offset = &inner_binder_offset;
        if (!buildClientHello(&inner_opts, &client.random, &client.inner_ch, &client.inner_ch_len)) {
            quicTlsClientDestroy(client);
            return null;
        }
        if (client.have_ticket and !fillPskBinder(&client.ticket, null, 0, &client.inner_ch, inner_binder_offset)) {
            quicTlsClientDestroy(client);
            return null;
        }
        if (!crypto.randomBytes(&client.ech_sk_e, 32) or !crypto.x25519Base(&client.ech_sk_e, &client.ech_enc) or !crypto.randomBytes(&client.ech_outer_random, 32)) {
            quicTlsClientDestroy(client);
            return null;
        }
        var payload_offset: usize = 0;
        if (!echSealOuter(&ch_opts, &client.ech_config, &client.ech_sk_e, &client.ech_enc, 32, 0, &client.ech_outer_random, &client.inner_ch, client.inner_ch_len, hostname_len, &client.initial_out, &client.initial_out_len, &payload_offset)) {
            quicTlsClientDestroy(client);
            return null;
        }
        client.ech_payload_offset = payload_offset;
        client.ech_payload_len = client.initial_out_len - payload_offset;
        _ = c.memcpy(&client.outer_ch, &client.initial_out, client.initial_out_len);
        client.outer_ch_len = client.initial_out_len;
        if (!client.transcriptAppend(&client.inner_ch, client.inner_ch_len)) {
            quicTlsClientDestroy(client);
            return null;
        }
    } else {
        var grease_payload_offset: usize = 0;
        if (@atomicLoad(u32, &grease_ech_enabled, .acquire) != 0 and client.flags & FLAG_DISABLE_GREASE_ECH == 0 and !isIpLiteral(hostname, hostname_len)) {
            if (greaseEchSetup(&ch_opts, &client.grease_enc)) {
                ch_opts.ech_payload_offset = &grease_payload_offset;
                client.ech_state = 3;
            }
        }
        if (!buildClientHello(&ch_opts, &client.random, &client.initial_out, &client.initial_out_len)) {
            quicTlsClientDestroy(client);
            return null;
        }
        if (client.ech_state == 3 and !greaseEchFill(&ch_opts, &client.initial_out, client.initial_out_len, grease_payload_offset)) {
            quicTlsClientDestroy(client);
            return null;
        }
        if (client.have_ticket and !fillPskBinder(&client.ticket, null, 0, &client.initial_out, binder_offset)) {
            quicTlsClientDestroy(client);
            return null;
        }
        _ = c.memcpy(&client.inner_ch, &client.initial_out, client.initial_out_len);
        client.inner_ch_len = client.initial_out_len;
        if (!client.transcriptAppend(&client.initial_out, client.initial_out_len)) {
            quicTlsClientDestroy(client);
            return null;
        }
    }
    if (offer_early) {
        var early_secret: [64]u8 = undefined;
        if (!hkdfExtract(client.ticket.hash_alg, null, 0, &client.ticket.psk, client.ticket.psk_len, &early_secret)) {
            quicTlsClientDestroy(client);
            return null;
        }
        var ch_hash: [64]u8 = undefined;
        var ctx = crypto.HashCtx.init(client.ticket.hash_alg);
        ctx.update(&client.inner_ch, client.inner_ch_len);
        ctx.final(&ch_hash);
        if (!deriveSecret(client.ticket.hash_alg, &early_secret, "c e traffic", &ch_hash, &client.client_early_secret)) {
            quicTlsClientDestroy(client);
            return null;
        }
        crypto.secureZero(&early_secret, 64);
    }
    client.state = 0;
    return client;
}
pub fn quicTlsClientDestroy(client: ?*QuicTlsClient) void {
    const s = client orelse return;
    c.free(s.tp);
    c.free(s.anchor_buf);
    c.free(s.anchors);
    c.free(s.ticket.ticket);
    c.free(s.ticket.quic_tp);
    c.free(s.ech_config.raw);
    crypto.secureZero(@ptrCast(s), @sizeOf(QuicTlsClient));
    c.free(s);
}
pub fn quicTlsClientFeedInitial(client: *QuicTlsClient, data: [*]const u8, len: usize) bool {
    if (client.state > 1) return false;
    var empty_sid: [1]u8 = .{0};
    var info: ServerHelloInfo = undefined;
    if (!parseServerHello(data, len, &empty_sid, 0, &info)) return false;
    if (info.is_hrr) {
        if (client.state != 0) return false;
        client.suite = info.suite;
        if (!suiteParams(info.suite, &client.hash_alg, &client.aead_kind, &client.key_len)) return false;
        var ech_accepted = false;
        var ech_rejected = false;
        if (client.have_ech) {
            var signal: [8]u8 = undefined;
            if (info.has_ech_hrr_signal and echAcceptanceSignal(client.hash_alg, &client.random, &client.inner_ch, client.inner_ch_len, data, len, info.ech_hrr_signal_offset, true, &signal) and crypto.ctEqual(&signal, &info.ech_hrr_signal, 8)) {
                ech_accepted = true;
                client.ech_state = 1;
            } else {
                ech_rejected = true;
                client.ech_state = 2;
                if (client.early_data_state == 1) client.early_data_state = 3;
                client.transcript_len = 0;
                if (!client.transcriptAppend(&client.outer_ch, client.outer_ch_len)) return false;
            }
        } else if (client.early_data_state == 1) {
            client.early_data_state = 3;
        }
        if (!generateKeyExchange(info.group, &client.kx)) return false;
        client.kx2 = .{};
        var hash_buf: [64]u8 = undefined;
        client.transcriptHash(&hash_buf);
        const hlen = crypto.hashLen(client.hash_alg);
        var synthetic: [4 + 64]u8 = undefined;
        synthetic[0] = 254;
        synthetic[1] = 0;
        synthetic[2] = 0;
        synthetic[3] = @truncate(hlen);
        _ = c.memcpy(synthetic[4..].ptr, &hash_buf, hlen);
        client.transcript_len = 0;
        if (!client.transcriptAppend(&synthetic, 4 + hlen)) return false;
        if (!client.transcriptAppend(data, len)) return false;
        var psk_age: u32 = 0;
        if (client.have_ticket) {
            const age_ms: i64 = @max(0, (nowUnix() - client.ticket.received_at) * 1000);
            psk_age = @as(u32, @truncate(@as(u64, @intCast(age_ms)))) +% client.ticket.age_add;
        }
        var binder_offset: usize = 0;
        var ch_opts = ChOptions{
            .hostname = &client.hostname,
            .hostname_len = client.hostname_len,
            .alpn = &client.alpn,
            .alpn_len = client.alpn_len,
            .kx = &client.kx,
            .offer_mlkem = client.flags & FLAG_DISABLE_MLKEM == 0,
            .cookie = if (info.has_cookie) &info.cookie else null,
            .cookie_len = if (info.has_cookie) info.cookie_len else 0,
            .session_id = &empty_sid,
            .session_id_len = 0,
            .offer_tls13 = true,
            .offer_tls12 = false,
            .psk_ticket = if (client.have_ticket and !ech_rejected) client.ticket.ticket else null,
            .psk_ticket_len = if (client.have_ticket and !ech_rejected) client.ticket.ticket_len else 0,
            .psk_age = psk_age,
            .psk_binder_len = if (client.have_ticket and !ech_rejected) crypto.hashLen(client.ticket.hash_alg) else 0,
            .psk_hash_alg = if (client.have_ticket) client.ticket.hash_alg else crypto.HASH_SHA256,
            .session_ticket12 = null,
            .session_ticket12_len = 0,
            .binder_offset = &binder_offset,
            .quic_tp = client.tp,
            .quic_tp_len = client.tp_len,
            .early_data = false,
            .cert_compression = client.flags & FLAG_DISABLE_CERT_COMPRESSION == 0,
        };
        if (ech_accepted) {
            var inner2: [16384]u8 = undefined;
            var inner2_len: usize = 0;
            var inner2_binder: usize = 0;
            var inner2_opts = ch_opts;
            inner2_opts.ech_inner = true;
            inner2_opts.binder_offset = &inner2_binder;
            if (!buildClientHello(&inner2_opts, &client.random, &inner2, &inner2_len)) return false;
            if (client.have_ticket and !fillPskBinder(&client.ticket, &client.transcript, client.transcript_len, &inner2, inner2_binder)) return false;
            if (!echSealOuter(&ch_opts, &client.ech_config, &client.ech_sk_e, &client.ech_enc, 0, 1, &client.ech_outer_random, &inner2, inner2_len, client.hostname_len, &client.initial_out, &client.initial_out_len, null)) return false;
            if (!client.transcriptAppend(&inner2, inner2_len)) return false;
        } else if (ech_rejected) {
            var outer2_opts = ch_opts;
            outer2_opts.hostname = &client.ech_config.public_name;
            outer2_opts.hostname_len = client.ech_config.public_name_len;
            outer2_opts.ech_config_id = client.ech_config.config_id;
            outer2_opts.ech_kdf_id = client.ech_config.kdf_id;
            outer2_opts.ech_aead_id = client.ech_config.aead_id;
            outer2_opts.ech_enc = &client.ech_enc;
            outer2_opts.ech_enc_len = 32;
            outer2_opts.ech_payload_len = client.ech_payload_len;
            var payload2_offset: usize = 0;
            outer2_opts.ech_payload_offset = &payload2_offset;
            if (!buildClientHello(&outer2_opts, &client.ech_outer_random, &client.initial_out, &client.initial_out_len)) return false;
            if (payload2_offset == 0 or payload2_offset + client.ech_payload_len > client.initial_out_len) return false;
            _ = c.memcpy(client.initial_out[payload2_offset..].ptr, client.outer_ch[client.ech_payload_offset..].ptr, client.ech_payload_len);
            if (!client.transcriptAppend(&client.initial_out, client.initial_out_len)) return false;
        } else {
            var grease_payload_offset: usize = 0;
            if (client.ech_state == 3) {
                ch_opts.ech_config_id = 0;
                var rnd: [1]u8 = undefined;
                if (!crypto.randomBytes(&rnd, 1)) return false;
                ch_opts.ech_config_id = rnd[0];
                ch_opts.ech_kdf_id = 0x0001;
                ch_opts.ech_aead_id = 0x0001;
                ch_opts.ech_enc = &client.grease_enc;
                ch_opts.ech_enc_len = 0;
                ch_opts.ech_payload_len = 176;
                ch_opts.ech_payload_offset = &grease_payload_offset;
            }
            if (!buildClientHello(&ch_opts, &client.random, &client.initial_out, &client.initial_out_len)) return false;
            if (client.ech_state == 3 and !greaseEchFill(&ch_opts, &client.initial_out, client.initial_out_len, grease_payload_offset)) return false;
            if (client.have_ticket and !fillPskBinder(&client.ticket, &client.transcript, client.transcript_len, &client.initial_out, binder_offset)) return false;
            if (!client.transcriptAppend(&client.initial_out, client.initial_out_len)) return false;
        }
        client.state = 1;
        return true;
    }
    client.suite = info.suite;
    if (!suiteParams(info.suite, &client.hash_alg, &client.aead_kind, &client.key_len)) return false;
    if (info.group != client.kx.group and info.group != client.kx2.group) return false;
    if (client.have_ech and client.ech_state == 4) {
        var signal: [8]u8 = undefined;
        if (!echAcceptanceSignal(client.hash_alg, &client.random, &client.inner_ch, client.inner_ch_len, data, len, 30, false, &signal)) return false;
        if (crypto.ctEqual(&signal, info.server_random[24..].ptr, 8)) {
            client.ech_state = 1;
        } else {
            client.ech_state = 2;
            if (client.early_data_state == 1) client.early_data_state = 3;
            client.transcript_len = 0;
            if (!client.transcriptAppend(&client.outer_ch, client.outer_ch_len)) return false;
        }
    } else if (client.have_ech and client.ech_state == 1) {
        var signal: [8]u8 = undefined;
        if (!echAcceptanceSignal(client.hash_alg, &client.random, &client.transcript, client.transcript_len, data, len, 30, false, &signal)) return false;
        if (!crypto.ctEqual(&signal, info.server_random[24..].ptr, 8)) return false;
    }
    if (info.selected_psk) {
        if (!client.have_ticket) return false;
        if (client.ech_state == 2) return false;
        if (client.ticket.hash_alg != client.hash_alg) return false;
        client.resumed = true;
    } else if (client.early_data_state == 1) {
        client.early_data_state = 3;
    }
    if (!client.transcriptAppend(data, len)) return false;
    var shared: [256]u8 = undefined;
    var shared_len: usize = 0;
    if (!computeSharedSecret(if (info.group == client.kx.group) &client.kx else &client.kx2, &info.peer_key, info.peer_key_len, &shared, &shared_len)) return false;
    var early: [64]u8 = undefined;
    var zeros: [64]u8 = @splat(0);
    if (client.resumed) {
        if (!hkdfExtract(client.hash_alg, null, 0, &client.ticket.psk, client.ticket.psk_len, &early)) return false;
    } else {
        if (!hkdfExtract(client.hash_alg, null, 0, &zeros, crypto.hashLen(client.hash_alg), &early)) return false;
    }
    var empty_hash: [64]u8 = undefined;
    crypto.hashOnce(client.hash_alg, @ptrCast(&[_]u8{0}), 0, &empty_hash);
    var derived: [64]u8 = undefined;
    if (!deriveSecret(client.hash_alg, &early, "derived", &empty_hash, &derived)) return false;
    var handshake_secret: [64]u8 = undefined;
    if (!hkdfExtract(client.hash_alg, &derived, crypto.hashLen(client.hash_alg), &shared, shared_len, &handshake_secret)) return false;
    crypto.secureZero(&shared, 256);
    var th: [64]u8 = undefined;
    client.transcriptHash(&th);
    if (!deriveSecret(client.hash_alg, &handshake_secret, "c hs traffic", &th, &client.client_hs_secret)) return false;
    if (!deriveSecret(client.hash_alg, &handshake_secret, "s hs traffic", &th, &client.server_hs_secret)) return false;
    if (!deriveSecret(client.hash_alg, &handshake_secret, "derived", &empty_hash, &derived)) return false;
    if (!hkdfExtract(client.hash_alg, &derived, crypto.hashLen(client.hash_alg), &zeros, crypto.hashLen(client.hash_alg), &client.master_secret)) return false;
    client.initial_out_len = 0;
    client.state = 2;
    return true;
}
pub fn quicTlsClientFeedHandshake(client: *QuicTlsClient, data: [*]const u8, len: usize) bool {
    if (client.state != 2) return false;
    client.handshake_out_len = 0;
    var pos: usize = 0;
    var expanded_cert: ?[*]u8 = null;
    defer c.free(expanded_cert);
    var saw_ee = false;
    var saw_cert = false;
    var saw_cv = false;
    var leaf: Cert = undefined;
    while (pos < len) {
        if (pos + 4 > len) return false;
        const msg_type = data[pos];
        const body_len = (@as(usize, data[pos + 1]) << 16) | (@as(usize, data[pos + 2]) << 8) | data[pos + 3];
        if (pos + 4 + body_len > len) return false;
        const msg = data + pos;
        const msg_len = 4 + body_len;
        if (msg_type == 8) {
            if (saw_ee) return false;
            saw_ee = true;
            if (!client.transcriptAppend(msg, msg_len)) return false;
            var dummy = Conn{ .fd = invalid_sock, .suite = client.suite, .hash_alg = client.hash_alg, .aead_kind = client.aead_kind, .key_len = client.key_len, .send_key = @splat(0), .send_iv = @splat(0), .send_seq = 0, .have_send_keys = false, .recv_key = @splat(0), .recv_iv = @splat(0), .recv_seq = 0, .have_recv_keys = false, .client_app_secret = @splat(0), .server_app_secret = @splat(0), .transcript = null, .transcript_len = 0, .transcript_cap = 0, .hs_stream = null, .hs_len = 0, .hs_cap = 0, .app_buf = null, .app_pos = 0, .app_len = 0, .app_cap = 0, .alpn = @splat(0), .alpn_len = 0, .peer_name = @splat(0), .peer_name_len = 0, .eof = false, .close_sent = false, .handshake_done = false, .version = 0x0304, .record_version = 0x0303, .resumed = false, .ocsp_status = -1, .hostname_buf = @splat(0), .hostname_len = 0, .resumption_secret = @splat(0), .have_resumption_secret = false, .master_secret12 = @splat(0), .have_master12 = false, .session_id12 = @splat(0), .session_id12_len = 0, .client_random = @splat(0), .server_random = @splat(0), .send_mac_key = @splat(0), .recv_mac_key = @splat(0), .mac_key_len = 0, .mac_hash_alg = 0, .cipher_is_cbc = false, .explicit_iv = false, .expect_ccs = false, .encrypt_then_mac = false };
            defer c.free(dummy.ech_retry_configs);
            defer c.free(dummy.quic_peer_tp);
            dummy.ech_grease = client.ech_state == 3;
            dummy.ech_state = if (client.ech_state == 1) 1 else 0;
            if (!parseEncryptedExtensions(&dummy, msg, msg_len, &client.alpn, client.alpn_len)) return false;
            if (client.early_data_state == 1) {
                client.early_data_state = if (dummy.early_data_accepted and client.resumed) 2 else 3;
            }
            if (client.ech_state == 2 and dummy.ech_retry_configs != null and dummy.ech_retry_configs_len > 0) {
                _ = echConfigReplace(&client.hostname, client.hostname_len, dummy.ech_retry_configs.?, dummy.ech_retry_configs_len);
            }
            if (dummy.alpn_len == 0) {
                if (!client.resumed or client.ticket.alpn_len == 0) return false;
                _ = c.memcpy(&dummy.alpn, &client.ticket.alpn, client.ticket.alpn_len);
                dummy.alpn_len = client.ticket.alpn_len;
            }
            _ = c.memcpy(&client.selected_alpn, &dummy.alpn, dummy.alpn_len + 1);
            client.selected_alpn_len = dummy.alpn_len;
            if (dummy.quic_peer_tp == null) return false;
            if (dummy.quic_peer_tp_len > 2048) return false;
            if (dummy.quic_peer_tp_len > 0) _ = c.memcpy(&client.peer_tp, dummy.quic_peer_tp.?, dummy.quic_peer_tp_len);
            client.peer_tp_len = dummy.quic_peer_tp_len;
            client.has_peer_tp = true;
        } else if (msg_type == 11 or msg_type == 25) {
            if (client.resumed) return false;
            if (!saw_ee or saw_cert) return false;
            if (msg_type == 25 and client.flags & FLAG_DISABLE_CERT_COMPRESSION != 0) return false;
            saw_cert = true;
            if (!client.transcriptAppend(msg, msg_len)) return false;
            var cert_msg: [*]const u8 = msg;
            var cert_msg_len: usize = msg_len;
            if (msg_type == 25) {
                if (!expandCompressedCertificate(msg, msg_len, &expanded_cert, &cert_msg_len)) return false;
                cert_msg = expanded_cert.?;
            }
            var chain: [16]Cert = undefined;
            var chain_len: usize = 0;
            var ocsp: ?[*]const u8 = null;
            var ocsp_len: usize = 0;
            if (!parseCertificateMessage(cert_msg, cert_msg_len, true, &chain, 16, &chain_len, &ocsp, &ocsp_len)) return false;
            leaf = chain[0];
            if (!client.insecure) {
                var err_buf: [128]u8 = undefined;
                if (verifyChainCerts(&chain, chain_len, client.anchors orelse return false, client.anchor_len, &client.hostname, client.hostname_len, client.now, &err_buf, err_buf.len) != abi.OK) return false;
            }
        } else if (msg_type == 15) {
            if (!saw_cert or saw_cv) return false;
            saw_cv = true;
            if (!client.insecure) {
                var th: [64]u8 = undefined;
                client.transcriptHash(&th);
                if (!verifyCertificateVerify(&leaf, msg, msg_len, &th, client.hash_alg)) return false;
            }
            if (!client.transcriptAppend(msg, msg_len)) return false;
        } else if (msg_type == 20) {
            if (!saw_ee) return false;
            if (!client.resumed and (!saw_cert or !saw_cv)) return false;
            if (msg_len != 4 + crypto.hashLen(client.hash_alg)) return false;
            var th: [64]u8 = undefined;
            client.transcriptHash(&th);
            var expected: [64]u8 = undefined;
            if (!finishedVerifyData(client.hash_alg, &client.server_hs_secret, &th, &expected)) return false;
            if (!crypto.ctEqual(&expected, msg + 4, crypto.hashLen(client.hash_alg))) return false;
            if (!client.transcriptAppend(msg, msg_len)) return false;
            var th2: [64]u8 = undefined;
            client.transcriptHash(&th2);
            if (!deriveSecret(client.hash_alg, &client.master_secret, "c ap traffic", &th2, &client.client_app_secret)) return false;
            if (!deriveSecret(client.hash_alg, &client.master_secret, "s ap traffic", &th2, &client.server_app_secret)) return false;
            client.handshake_out[0] = 20;
            client.handshake_out[1] = 0;
            client.handshake_out[2] = 0;
            client.handshake_out[3] = @truncate(crypto.hashLen(client.hash_alg));
            var th3: [64]u8 = undefined;
            client.transcriptHash(&th3);
            if (!finishedVerifyData(client.hash_alg, &client.client_hs_secret, &th3, client.handshake_out[4..].ptr)) return false;
            client.handshake_out_len = 4 + crypto.hashLen(client.hash_alg);
            if (!client.transcriptAppend(&client.handshake_out, client.handshake_out_len)) return false;
            var rth: [64]u8 = undefined;
            client.transcriptHash(&rth);
            if (!deriveSecret(client.hash_alg, &client.master_secret, "res master", &rth, &client.resumption_secret)) return false;
            client.have_resumption_secret = true;
            client.state = 3;
            client.done = true;
        } else return false;
        pos += msg_len;
    }
    return client.done;
}
pub fn quicTlsClientStoreTicket(client: *QuicTlsClient, data: [*]const u8, len: usize) bool {
    if (!client.have_resumption_secret or len < 4 or data[0] != 4) return false;
    const body_len = (@as(usize, data[1]) << 16) | (@as(usize, data[2]) << 8) | data[3];
    if (body_len + 4 != len or body_len < 4 + 4 + 1 + 2 + 2) return false;
    const body = data + 4;
    const lifetime = (@as(u32, body[0]) << 24) | (@as(u32, body[1]) << 16) | (@as(u32, body[2]) << 8) | body[3];
    const age_add = (@as(u32, body[4]) << 24) | (@as(u32, body[5]) << 16) | (@as(u32, body[6]) << 8) | body[7];
    const nonce_len = body[8];
    var npos: usize = 9 + nonce_len;
    if (npos + 2 > body_len) return false;
    const ticket_len = getU16(body, npos);
    npos += 2;
    if (npos + ticket_len + 2 > body_len) return false;
    const ext_len = getU16(body, npos + ticket_len);
    if (npos + ticket_len + 2 + ext_len != body_len) return false;
    var max_early: u32 = 0;
    var epos = npos + ticket_len + 2;
    const eend = epos + ext_len;
    while (epos + 4 <= eend) {
        const etype = getU16(body, epos);
        const elen = getU16(body, epos + 2);
        epos += 4;
        if (epos + elen > eend) return false;
        if (etype == 42) {
            if (elen != 4) return false;
            max_early = (@as(u32, body[epos]) << 24) | (@as(u32, body[epos + 1]) << 16) | (@as(u32, body[epos + 2]) << 8) | body[epos + 3];
        }
        epos += elen;
    }
    if (lifetime == 0 or lifetime > 604800) return false;
    ticket13StoreRaw(&client.hostname, client.hostname_len, &client.selected_alpn, client.selected_alpn_len, client.suite, client.hash_alg, &client.resumption_secret, body + npos, ticket_len, lifetime, age_add, body + 9, nonce_len, max_early, &client.peer_tp, client.peer_tp_len, true);
    return true;
}
export fn if_tls_server_accept_fd(fd: c_int, cert_der: ?[*]const u8, cert_len: usize, priv: ?[*]const u8, alpn: ?[*:0]const u8, ech_config_list: ?[*]const u8, ech_config_list_len: usize, ech_priv: ?[*]const u8, retry_configs: ?[*]const u8, retry_configs_len: usize, flags: u32, out: ?*?*Conn, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out_ptr = out orelse return abi.ERR_INVALID;
    out_ptr.* = null;
    const cert = cert_der orelse return abi.ERR_INVALID;
    const priv_key = priv orelse return abi.ERR_INVALID;
    if (fd < 0 or cert_len == 0) return abi.ERR_INVALID;
    const core = tlsServerCoreNew(cert, cert_len, priv_key, if (alpn) |a| a else null, if (alpn) |a| c.strlen(a) else 0, null, 0, ech_config_list, ech_config_list_len, ech_priv, retry_configs, retry_configs_len, flags) orelse return abi.ERR_OOM;
    defer tlsServerCoreDestroy(core);
    const conn = abi.create(Conn) orelse return abi.ERR_OOM;
    conn.fd = @intCast(@as(u32, @bitCast(fd)));
    conn.version = 0x0304;
    conn.record_version = 0x0303;
    conn.ocsp_status = -1;
    conn.is_server = true;
    conn.handshake_deadline_ms = nowMonoMs() + 15000;
    setSocketTimeout(conn.fd, 15000);
    var plain: [18944]u8 = undefined;
    var result = recvRecord(conn, &plain, plain.len) orelse {
        freeConn(conn);
        setErrMsg(err, errcap, "failed reading ClientHello");
        return ERR_TLS;
    };
    if (result.kind != 22) {
        freeConn(conn);
        return ERR_TLS;
    }
    if (!tlsServerCoreFeedInitial(core, &plain, result.len)) {
        freeConn(conn);
        setErrMsg(err, errcap, "invalid ClientHello");
        return ERR_TLS;
    }
    if (!sendPlainRecord(conn, 22, &core.initial_out, core.initial_out_len)) {
        freeConn(conn);
        return abi.ERR_NETWORK;
    }
    if (core.state == 1) {
        result = recvRecord(conn, &plain, plain.len) orelse {
            freeConn(conn);
            return ERR_TLS;
        };
        if (result.kind == 20) {
            result = recvRecord(conn, &plain, plain.len) orelse {
                freeConn(conn);
                return ERR_TLS;
            };
        }
        if (result.kind != 22 or !tlsServerCoreFeedInitial(core, &plain, result.len)) {
            freeConn(conn);
            setErrMsg(err, errcap, "invalid second ClientHello");
            return ERR_TLS;
        }
        if (!sendPlainRecord(conn, 22, &core.initial_out, core.initial_out_len)) {
            freeConn(conn);
            return abi.ERR_NETWORK;
        }
    }
    conn.suite = core.suite;
    conn.hash_alg = core.hash_alg;
    conn.aead_kind = core.aead_kind;
    conn.key_len = core.key_len;
    conn.ech_state = if (core.ech_accepted) 1 else if (core.ech_rejected) 2 else 0;
    if (core.selected_alpn_len > 0) {
        _ = c.memcpy(&conn.alpn, &core.selected_alpn, core.selected_alpn_len + 1);
        conn.alpn_len = core.selected_alpn_len;
    }
    if (core.peer_sni_len > 0) {
        _ = c.memcpy(&conn.peer_name, &core.peer_sni, core.peer_sni_len + 1);
        conn.peer_name_len = core.peer_sni_len;
        _ = c.memcpy(&conn.hostname_buf, &core.peer_sni, core.peer_sni_len + 1);
        conn.hostname_len = core.peer_sni_len;
    }
    const ccs = [1]u8{1};
    _ = sendPlainRecord(conn, 20, &ccs, 1);
    if (!deriveTrafficKeys(conn, &core.server_hs_secret, &conn.send_key, &conn.send_iv)) {
        freeConn(conn);
        return ERR_TLS;
    }
    conn.have_send_keys = true;
    conn.send_seq = 0;
    if (!sendProtectedRecord(conn, 22, &core.handshake_out, core.handshake_out_len)) {
        freeConn(conn);
        return abi.ERR_NETWORK;
    }
    if (!deriveTrafficKeys(conn, &core.client_hs_secret, &conn.recv_key, &conn.recv_iv)) {
        freeConn(conn);
        return ERR_TLS;
    }
    conn.have_recv_keys = true;
    conn.recv_seq = 0;
    var msg: ?[*]u8 = null;
    var msg_len: usize = 0;
    var msg_cap: usize = 0;
    defer c.free(msg);
    if (!readHandshakeMessage(conn, &msg, &msg_len, &msg_cap)) {
        freeConn(conn);
        setErrMsg(err, errcap, "failed reading client Finished");
        return ERR_TLS;
    }
    if (!tlsServerCoreFeedHandshake(core, msg.?, msg_len)) {
        freeConn(conn);
        setErrMsg(err, errcap, "client Finished verification failed");
        return ERR_TLS;
    }
    _ = c.memcpy(&conn.client_app_secret, &core.client_app_secret, 64);
    _ = c.memcpy(&conn.server_app_secret, &core.server_app_secret, 64);
    _ = c.memcpy(&conn.resumption_secret, &core.resumption_secret, 64);
    conn.have_resumption_secret = true;
    if (!deriveTrafficKeys(conn, &core.server_app_secret, &conn.send_key, &conn.send_iv)) {
        freeConn(conn);
        return ERR_TLS;
    }
    conn.send_seq = 0;
    if (!deriveTrafficKeys(conn, &core.client_app_secret, &conn.recv_key, &conn.recv_iv)) {
        freeConn(conn);
        return ERR_TLS;
    }
    conn.recv_seq = 0;
    conn.handshake_done = true;
    conn.handshake_deadline_ms = 0;
    setSocketTimeout(conn.fd, 15000);
    if (core.app_out_len > 0) {
        _ = sendProtectedRecord(conn, 22, &core.app_out, core.app_out_len);
    }
    out_ptr.* = conn;
    return abi.OK;
}
export fn if_tls_ech_accepted(conn_in: ?*const Conn) callconv(.c) c_int {
    const conn = conn_in orelse return -1;
    return conn.ech_state;
}
