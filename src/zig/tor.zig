const abi = @import("abi.zig");
const std = @import("std");
const crypto = @import("crypto.zig");
const builtin = @import("builtin");
const c = abi.c;

extern fn if_buf_init(b: *abi.Buf) void;
extern fn if_buf_free(b: *abi.Buf) void;
extern fn if_buf_append(b: *abi.Buf, data: ?*const anyopaque, n: usize) c_int;
extern fn if_buf_append_str(b: *abi.Buf, s: ?[*:0]const u8) c_int;
extern fn if_buf_append_char(b: *abi.Buf, ch: u8) c_int;
extern fn if_buf_appendf(b: *abi.Buf, fmt: [*:0]const u8, ...) callconv(.c) c_int;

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
extern fn if_tls_version(conn: ?*const TlsConn) c_int;
extern fn if_tls_cipher_suite(conn: ?*const TlsConn) c_int;

const AddrInfo = if (builtin.os.tag == .macos or builtin.os.tag == .ios) extern struct {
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
const Timeval = if (builtin.os.tag == .macos or builtin.os.tag == .ios) extern struct { sec: i64, usec: i32 } else extern struct { sec: i64, usec: i64 };
extern "c" fn getaddrinfo(node: ?[*:0]const u8, service: ?[*:0]const u8, hints: ?*const AddrInfo, res: *?*AddrInfo) c_int;
extern "c" fn freeaddrinfo(res: ?*AddrInfo) void;
extern "c" fn socket(domain: c_int, sock_type: c_int, protocol: c_int) c_int;
extern "c" fn connect(fd: c_int, addr: ?*const anyopaque, len: u32) c_int;
extern "c" fn setsockopt(fd: c_int, level: c_int, optname: c_int, optval: ?*const anyopaque, optlen: u32) c_int;
extern "c" fn send(fd: c_int, buf: ?*const anyopaque, len: usize, flags: c_int) isize;
extern "c" fn recv(fd: c_int, buf: ?*anyopaque, len: usize, flags: c_int) isize;
extern "c" fn close(fd: c_int) c_int;
extern "c" fn time(t: ?*i64) i64;
extern "c" fn socketpair(domain: c_int, sock_type: c_int, protocol: c_int, sv: *[2]c_int) c_int;
extern "c" fn pthread_create(thread: *usize, attr: ?*anyopaque, start: *const fn (?*anyopaque) callconv(.c) ?*anyopaque, arg: ?*anyopaque) c_int;
extern "c" fn pthread_join(thread: usize, retval: ?*?*anyopaque) c_int;
extern "c" fn pthread_detach(thread: usize) c_int;
extern "c" fn shutdown(fd: c_int, how: c_int) c_int;
extern "c" fn fcntl(fd: c_int, cmd: c_int, ...) callconv(.c) c_int;
extern "c" fn select(nfds: c_int, readfds: ?*anyopaque, writefds: ?*anyopaque, exceptfds: ?*anyopaque, timeout: ?*Timeval) c_int;
extern "c" fn getsockopt(fd: c_int, level: c_int, optname: c_int, optval: ?*anyopaque, optlen: *u32) c_int;
extern "c" fn sched_yield() c_int;
extern "c" fn getpid() c_int;
extern "c" fn fileno(stream: ?*anyopaque) c_int;
extern "c" fn fsync(fd: c_int) c_int;
extern "c" fn open(path: [*:0]const u8, flags: c_int, ...) callconv(.c) c_int;
extern "c" fn write(fd: c_int, buf: ?*const anyopaque, len: usize) isize;
extern "c" fn usleep(usec: u32) c_int;
extern "c" fn ferror(stream: ?*anyopaque) c_int;
extern "kernel32" fn MoveFileExA(existing: [*:0]const u8, new_name: [*:0]const u8, flags: u32) c_int;
extern "c" fn _commit(fd: c_int) c_int;
const Timespec = extern struct { sec: i64, nsec: i64 };
extern "c" fn clock_gettime(clk: c_int, ts: *Timespec) c_int;
fn nowMs() i64 {
    var ts: Timespec = .{ .sec = 0, .nsec = 0 };
    const clk: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 6 else 1;
    if (clock_gettime(clk, &ts) != 0) return time(null) * 1000;
    return ts.sec * 1000 + @divTrunc(ts.nsec, 1000000);
}
fn spinLockDeadline(lock: *u32, timeout_ms: i64) bool {
    const budget: i64 = if (timeout_ms < 0) 0 else timeout_ms;
    const start = nowMs();
    var spins: usize = 0;
    while (@cmpxchgWeak(u32, lock, 0, 1, .acquire, .monotonic) != null) {
        spins += 1;
        if (spins % 256 == 0) {
            _ = sched_yield();
            const elapsed = nowMs() - start;
            if (elapsed > budget) return false;
            if (spins > 65536 and budget - elapsed > 2) _ = usleep(1000);
        }
    }
    return true;
}
fn spinUnlock(lock: *u32) void {
    @atomicStore(u32, lock, 0, .release);
}
fn setSockTimeoutMs(fd: c_int, timeout_ms: c_int) void {
    var tv: Timeval = undefined;
    tv.sec = @divTrunc(@max(timeout_ms, 1), 1000);
    tv.usec = @intCast(@mod(@max(timeout_ms, 1), 1000) * 1000);
    const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
    const rcv: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1006 else 20;
    const snd: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1005 else 21;
    _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(Timeval));
    _ = setsockopt(fd, sol, snd, &tv, @sizeOf(Timeval));
}
fn connectWithDeadline(fd: c_int, addr: ?*const anyopaque, len: u32, timeout_ms: c_int) bool {
    if (fd < 0 or fd >= 1024) return connect(fd, addr, len) == 0;
    const flags = fcntl(fd, 3);
    if (flags < 0) return connect(fd, addr, len) == 0;
    const nonblock: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x0004 else 0x0800;
    if (fcntl(fd, 4, flags | nonblock) != 0) return connect(fd, addr, len) == 0;
    defer _ = fcntl(fd, 4, flags);
    if (connect(fd, addr, len) == 0) return true;
    var set: [128]u8 align(8) = @splat(0);
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios) {
        const word: *u32 = @ptrCast(@alignCast(&set[@as(usize, @intCast(@divTrunc(fd, 32))) * 4]));
        word.* |= @as(u32, 1) << @intCast(@mod(fd, 32));
    } else {
        const word: *u64 = @ptrCast(@alignCast(&set[@as(usize, @intCast(@divTrunc(fd, 64))) * 8]));
        word.* |= @as(u64, 1) << @intCast(@mod(fd, 64));
    }
    var tv: Timeval = undefined;
    tv.sec = @divTrunc(@max(timeout_ms, 1000), 1000);
    tv.usec = @intCast(@mod(@max(timeout_ms, 1000), 1000) * 1000);
    if (select(fd + 1, null, &set, null, &tv) <= 0) return false;
    var so_err: c_int = 0;
    var so_len: u32 = @sizeOf(c_int);
    const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
    const so_error: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1007 else 4;
    if (getsockopt(fd, sol, so_error, &so_err, &so_len) != 0) return false;
    return so_err == 0;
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
fn startsCi(s: []const u8, p: []const u8) bool {
    return s.len >= p.len and ciEq(s[0..p.len], p);
}
fn indexOf(s: []const u8, needle: []const u8) ?usize {
    if (s.len < needle.len) return null;
    var i: usize = 0;
    while (i + needle.len <= s.len) : (i += 1) {
        if (c.memcmp(s.ptr + i, needle.ptr, needle.len) == 0) return i;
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
fn b64Val(ch: u8) ?u8 {
    if (ch >= 'A' and ch <= 'Z') return ch - 'A';
    if (ch >= 'a' and ch <= 'z') return ch - 'a' + 26;
    if (ch >= '0' and ch <= '9') return ch - '0' + 52;
    if (ch == '+' or ch == '-') return 62;
    if (ch == '/' or ch == '_') return 63;
    return null;
}
fn base64Decode(out: *abi.Buf, s: []const u8) bool {
    var acc: u32 = 0;
    var nbits: u32 = 0;
    for (s) |ch| {
        if (ch == '=' or ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n') continue;
        const v = b64Val(ch) orelse return false;
        acc = (acc << 6) | v;
        nbits += 6;
        if (nbits >= 8) {
            nbits -= 8;
            if (if_buf_append_char(out, @truncate(acc >> @intCast(nbits))) != abi.OK) return false;
        }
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
fn base32Decode(out: *abi.Buf, s: []const u8) bool {
    var acc: u32 = 0;
    var nbits: u32 = 0;
    for (s) |ch_in| {
        const ch = lower(ch_in);
        var v: ?u8 = null;
        if (ch >= 'a' and ch <= 'z') v = ch - 'a';
        if (ch >= '2' and ch <= '7') v = ch - '2' + 26;
        if (ch == '=') continue;
        const val = v orelse return false;
        acc = (acc << 5) | val;
        nbits += 5;
        if (nbits >= 8) {
            nbits -= 8;
            if (if_buf_append_char(out, @truncate(acc >> @intCast(nbits))) != abi.OK) return false;
        }
    }
    return true;
}
const b32tab = "abcdefghijklmnopqrstuvwxyz234567";
fn base32Encode(out: *abi.Buf, s: []const u8) c_int {
    var acc: u32 = 0;
    var nbits: u32 = 0;
    for (s) |ch| {
        acc = (acc << 8) | ch;
        nbits += 8;
        while (nbits >= 5) {
            nbits -= 5;
            const rc = if_buf_append_char(out, b32tab[(acc >> @intCast(nbits)) & 31]);
            if (rc != abi.OK) return rc;
        }
    }
    if (nbits > 0) {
        return if_buf_append_char(out, b32tab[(acc << @intCast(5 - nbits)) & 31]);
    }
    return abi.OK;
}
fn hexEncode(out: *abi.Buf, s: []const u8) c_int {
    const tab = "0123456789abcdef";
    for (s) |ch| {
        var rc = if_buf_append_char(out, tab[ch >> 4]);
        if (rc == abi.OK) rc = if_buf_append_char(out, tab[ch & 15]);
        if (rc != abi.OK) return rc;
    }
    return abi.OK;
}

const Keccak = struct {
    state: [25]u64,
    fn init() Keccak {
        return .{ .state = @splat(0) };
    }
    fn permute(self: *Keccak) void {
        const rc = [_]u64{ 0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000, 0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009, 0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A, 0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003, 0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A, 0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008 };
        const rho = [_]u6{ 0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43, 25, 39, 41, 45, 15, 21, 8, 18, 2, 61, 56, 14 };
        const pi = [_]usize{ 0, 10, 20, 5, 15, 16, 1, 11, 21, 6, 7, 17, 2, 12, 22, 23, 8, 18, 3, 13, 14, 24, 9, 19, 4 };
        var round: usize = 0;
        while (round < 24) : (round += 1) {
            var cc: [5]u64 = undefined;
            var x: usize = 0;
            while (x < 5) : (x += 1) cc[x] = self.state[x] ^ self.state[x + 5] ^ self.state[x + 10] ^ self.state[x + 15] ^ self.state[x + 20];
            x = 0;
            while (x < 5) : (x += 1) {
                const d = cc[(x + 4) % 5] ^ rotl64(cc[(x + 1) % 5], 1);
                var y: usize = 0;
                while (y < 5) : (y += 1) self.state[x + 5 * y] ^= d;
            }
            var b: [25]u64 = undefined;
            var i: usize = 0;
            while (i < 25) : (i += 1) {
                b[pi[i]] = rotl64(self.state[i], rho[i]);
            }
            var y: usize = 0;
            while (y < 5) : (y += 1) {
                x = 0;
                while (x < 5) : (x += 1) {
                    self.state[x + 5 * y] = b[x + 5 * y] ^ ((~b[(x + 1) % 5 + 5 * y]) & b[(x + 2) % 5 + 5 * y]);
                }
            }
            self.state[0] ^= rc[round];
        }
    }
};
fn rotl64(v: u64, n: u6) u64 {
    if (n == 0) return v;
    return (v << n) | (v >> @intCast(64 - @as(u32, n)));
}
pub fn sha3_256(data: []const u8, out: *[32]u8) void {
    var k = Keccak.init();
    const rate: usize = 136;
    var pos: usize = 0;
    while (pos + rate <= data.len) {
        absorb(&k, data[pos .. pos + rate]);
        k.permute();
        pos += rate;
    }
    var block: [136]u8 = @splat(0);
    const rem = data.len - pos;
    if (rem > 0) _ = c.memcpy(&block, data.ptr + pos, rem);
    block[rem] ^= 0x06;
    block[rate - 1] ^= 0x80;
    absorb(&k, &block);
    k.permute();
    var i: usize = 0;
    while (i < 32) : (i += 1) {
        out[i] = @truncate(k.state[i / 8] >> @intCast((i % 8) * 8));
    }
}
fn absorb(k: *Keccak, block: []const u8) void {
    var i: usize = 0;
    while (i < block.len) : (i += 1) {
        k.state[i / 8] ^= @as(u64, block[i]) << @intCast((i % 8) * 8);
    }
}
export fn if_tor_sha3_256(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const d: []const u8 = if (len == 0) "" else (data orelse return abi.ERR_INVALID)[0..len];
    var digest: [32]u8 = undefined;
    sha3_256(d, &digest);
    _ = c.memcpy(o, &digest, 32);
    return abi.OK;
}

const Fe = [5]i128;
fn feCarry(h_in: Fe) Fe {
    var h = h_in;
    var i: usize = 0;
    while (i < 5) : (i += 1) {
        const carry = @divFloor(h[i] + (1 << 50), 1 << 51);
        const next = (i + 1) % 5;
        h[next] += if (next == 0) carry * 19 else carry;
        h[i] -= carry << 51;
    }
    return h;
}
fn feFromBytes(s: [*]const u8) Fe {
    var h: Fe = @splat(0);
    var i: usize = 0;
    while (i < 5) : (i += 1) {
        var v: u64 = 0;
        var j: usize = 0;
        while (j < 8) : (j += 1) {
            const bitpos = i * 51 + j * 8;
            const byte_at = bitpos / 8;
            if (byte_at < 32) {
                v |= @as(u64, s[byte_at]) << @intCast(j * 8);
            }
        }
        const shift: u6 = @intCast((i * 51) % 8);
        h[i] = @intCast((v >> shift) & ((1 << 51) - 1));
    }
    return feCarry(h);
}
fn feToBytes(h_in: Fe, out: [*]u8) void {
    var h = h_in;
    const p_limbs: [5]i128 = .{ (1 << 51) - 19, (1 << 51) - 1, (1 << 51) - 1, (1 << 51) - 1, (1 << 51) - 1 };
    for (0..5) |i| h[i] += 8 * p_limbs[i];
    var pass: usize = 0;
    while (pass < 8) : (pass += 1) {
        var i: usize = 0;
        while (i < 5) : (i += 1) {
            const carry = @divFloor(h[i], 1 << 51);
            const next = (i + 1) % 5;
            h[next] += if (next == 0) carry * 19 else carry;
            h[i] -= carry << 51;
        }
    }
    var acc: u128 = 0;
    var acc_bits: u32 = 0;
    var out_pos: usize = 0;
    for (0..5) |i| {
        const limb: u128 = @intCast(h[i]);
        acc |= limb << @intCast(acc_bits);
        acc_bits += 51;
        while (acc_bits >= 8 and out_pos < 32) {
            out[out_pos] = @truncate(acc);
            out_pos += 1;
            acc >>= 8;
            acc_bits -= 8;
        }
    }
    while (out_pos < 32) {
        out[out_pos] = @truncate(acc);
        out_pos += 1;
        acc >>= 8;
    }
    const p_bytes: [32]u8 = .{ 0xED, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F };
    var iter: usize = 0;
    while (iter < 16) : (iter += 1) {
        var ge = true;
        var k: usize = 32;
        while (k > 0) {
            k -= 1;
            if (out[k] < p_bytes[k]) {
                ge = false;
                break;
            }
            if (out[k] > p_bytes[k]) break;
        }
        if (!ge) break;
        var borrow: i32 = 0;
        var m: usize = 0;
        while (m < 32) : (m += 1) {
            const diff: i32 = @as(i32, out[m]) - @as(i32, p_bytes[m]) - borrow;
            if (diff < 0) {
                out[m] = @truncate(@as(u32, @bitCast(diff + 256)));
                borrow = 1;
            } else {
                out[m] = @truncate(@as(u32, @bitCast(diff)));
                borrow = 0;
            }
        }
    }
}
fn feAdd(a: Fe, b: Fe) Fe {
    var r: Fe = undefined;
    for (0..5) |i| r[i] = a[i] + b[i];
    return r;
}
fn feSub(a: Fe, b: Fe) Fe {
    var r: Fe = undefined;
    const p2: [5]i128 = .{ 2 * ((1 << 51) - 19), 2 * ((1 << 51) - 1), 2 * ((1 << 51) - 1), 2 * ((1 << 51) - 1), 2 * ((1 << 51) - 1) };
    for (0..5) |i| r[i] = a[i] - b[i] + p2[i];
    return r;
}
fn feMul(a_in: Fe, b_in: Fe) Fe {
    const a = feCarry(a_in);
    const b = feCarry(b_in);
    var s: [9]i128 = @splat(0);
    var i: usize = 0;
    while (i < 5) : (i += 1) {
        var j: usize = 0;
        while (j < 5) : (j += 1) {
            s[i + j] += a[i] * b[j];
        }
    }
    var r: Fe = undefined;
    for (0..5) |k| {
        r[k] = s[k] + if (k < 4) 19 * s[k + 5] else 0;
    }
    return feCarry(r);
}
fn feSqr(a: Fe) Fe {
    return feMul(a, a);
}
fn feNeg(a: Fe) Fe {
    return feSub(@splat(0), a);
}
fn feInv(a: Fe) Fe {
    var result: Fe = .{ 1, 0, 0, 0, 0 };
    var base = a;
    var exp_bits: [32]u8 = @splat(0xFF);
    exp_bits[0] = 0xEB;
    exp_bits[31] = 0x7F;
    var i: usize = 0;
    while (i < 255) : (i += 1) {
        const bit = (exp_bits[i / 8] >> @intCast(i % 8)) & 1;
        if (bit == 1) result = feMul(result, base);
        base = feSqr(base);
    }
    return result;
}
fn fePow(a: Fe, exp: *const [32]u8) Fe {
    var result: Fe = .{ 1, 0, 0, 0, 0 };
    var base = a;
    var i: usize = 0;
    while (i < 256) : (i += 1) {
        const bit = (exp[i / 8] >> @intCast(i % 8)) & 1;
        if (bit == 1) result = feMul(result, base);
        base = feSqr(base);
    }
    return result;
}
fn feEq(a: Fe, b: Fe) bool {
    var ab: [32]u8 = undefined;
    var bb: [32]u8 = undefined;
    feToBytes(a, &ab);
    feToBytes(b, &bb);
    return c.memcmp(&ab, &bb, 32) == 0;
}
fn feIsZero(a: Fe) bool {
    return feEq(a, @splat(0));
}
const EdPoint = struct { x: Fe, y: Fe, z: Fe, t: Fe };
fn edD() Fe {
    var bytes: [32]u8 = .{ 0xA3, 0x78, 0x59, 0x13, 0xCA, 0x4D, 0xEB, 0x75, 0xAB, 0xD8, 0x41, 0x41, 0x4D, 0x0A, 0x70, 0x00, 0x98, 0xE8, 0x79, 0x77, 0x79, 0x40, 0xC7, 0x8C, 0x73, 0xFE, 0x6F, 0x2B, 0xEE, 0x6C, 0x03, 0x52 };
    return feFromBytes(&bytes);
}
fn edI() Fe {
    var bytes: [32]u8 = .{ 0xB0, 0xA0, 0x0E, 0x4A, 0x27, 0x1B, 0xEE, 0xC4, 0x78, 0xE4, 0x2F, 0xAD, 0x06, 0x18, 0x43, 0x2F, 0xA7, 0xD7, 0xFB, 0x3D, 0x99, 0x00, 0x4D, 0x2B, 0x0B, 0xDF, 0xC1, 0x4F, 0x80, 0x24, 0x83, 0x2B };
    return feFromBytes(&bytes);
}
fn edDecode(s: [*]const u8) ?EdPoint {
    var y_bytes: [32]u8 = undefined;
    _ = c.memcpy(&y_bytes, s, 32);
    const sign = (y_bytes[31] >> 7) & 1;
    y_bytes[31] &= 0x7F;
    const y = feFromBytes(&y_bytes);
    const y2 = feSqr(y);
    const d = edD();
    const u = feSub(y2, .{ 1, 0, 0, 0, 0 });
    const v = feAdd(feMul(d, y2), .{ 1, 0, 0, 0, 0 });
    const v_inv = feInv(v);
    const xx = feMul(u, v_inv);
    var exp: [32]u8 = @splat(0xFF);
    exp[0] = 0xFE;
    exp[31] = 0x0F;
    var x = fePow(xx, &exp);
    if (!feEq(feSqr(x), xx)) {
        x = feMul(x, edI());
        if (!feEq(feSqr(x), xx)) return null;
    }
    var x_bytes: [32]u8 = undefined;
    feToBytes(x, &x_bytes);
    if ((x_bytes[0] & 1) != sign) x = feNeg(x);
    if (feIsZero(x) and sign == 1) return null;
    return .{ .x = x, .y = y, .z = .{ 1, 0, 0, 0, 0 }, .t = feMul(x, y) };
}
fn edAdd(p: EdPoint, q: EdPoint) EdPoint {
    const d = edD();
    const a = feMul(feSub(p.y, p.x), feSub(q.y, q.x));
    const b = feMul(feAdd(p.y, p.x), feAdd(q.y, q.x));
    var c2 = feMul(p.t, q.t);
    c2 = feMul(c2, d);
    for (0..5) |i| c2[i] *= 2;
    var d2 = feMul(p.z, q.z);
    for (0..5) |i| d2[i] *= 2;
    const e = feSub(b, a);
    const f = feSub(d2, c2);
    const g = feAdd(d2, c2);
    const h = feAdd(b, a);
    return .{ .x = feMul(e, f), .y = feMul(g, h), .t = feMul(e, h), .z = feMul(f, g) };
}
fn edDouble(p: EdPoint) EdPoint {
    const a = feSqr(p.x);
    const b = feSqr(p.y);
    var c2 = feSqr(p.z);
    for (0..5) |i| c2[i] *= 2;
    const d = feNeg(a);
    const xy = feAdd(p.x, p.y);
    const e = feSub(feSub(feSqr(xy), a), b);
    const g = feAdd(d, b);
    const f = feSub(g, c2);
    const h = feSub(d, b);
    return .{ .x = feMul(e, f), .y = feMul(g, h), .t = feMul(e, h), .z = feMul(f, g) };
}
fn edScalarMul(p: EdPoint, scalar: [*]const u8) EdPoint {
    var result = EdPoint{ .x = @splat(0), .y = .{ 1, 0, 0, 0, 0 }, .z = .{ 1, 0, 0, 0, 0 }, .t = @splat(0) };
    var addend = p;
    var i: usize = 0;
    while (i < 256) : (i += 1) {
        const bit = (scalar[i / 8] >> @intCast(i % 8)) & 1;
        if (bit == 1) result = edAdd(result, addend);
        addend = edDouble(addend);
    }
    return result;
}
fn edBase() EdPoint {
    var bytes: [32]u8 = @splat(0x66);
    bytes[0] = 0x58;
    return edDecode(&bytes).?;
}
fn edEncode(p: EdPoint, out: *[32]u8) void {
    const z_inv = feInv(p.z);
    const x = feMul(p.x, z_inv);
    const y = feMul(p.y, z_inv);
    feToBytes(y, out);
    var x_bytes: [32]u8 = undefined;
    feToBytes(x, &x_bytes);
    out[31] |= (x_bytes[0] & 1) << 7;
}
fn edPointEq(a: EdPoint, b: EdPoint) bool {
    var ab: [32]u8 = undefined;
    var bb: [32]u8 = undefined;
    edEncode(a, &ab);
    edEncode(b, &bb);
    return c.memcmp(&ab, &bb, 32) == 0;
}
fn scalarReduce512(input: *const [64]u8, out: *[32]u8) void {
    const l: [32]u8 = .{ 0xED, 0xD3, 0xF5, 0x5C, 0x1A, 0x63, 0x12, 0x58, 0xD6, 0x9C, 0xF7, 0xA2, 0xDE, 0xF9, 0xDE, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10 };
    var r: [64]u8 = input.*;
    var i: usize = 260;
    while (i > 0) {
        i -= 1;
        var shifted: [64]u8 = @splat(0);
        const byte_shift = i / 8;
        const bit_shift: u3 = @intCast(i % 8);
        var j: usize = 0;
        while (j < 32) : (j += 1) {
            var v: u32 = @as(u32, l[j]) << bit_shift;
            if (bit_shift > 0 and j > 0) v |= @as(u32, l[j - 1]) >> @intCast(8 - @as(u32, bit_shift));
            if (byte_shift + j < 64) shifted[byte_shift + j] = @truncate(v);
        }
        if (byte_shift + 32 < 64 and bit_shift > 0) {
            shifted[byte_shift + 32] = @truncate(@as(u32, l[31]) >> @intCast(8 - @as(u32, bit_shift)));
        }
        var ge = true;
        var k: usize = 64;
        while (k > 0) {
            k -= 1;
            if (r[k] < shifted[k]) {
                ge = false;
                break;
            }
            if (r[k] > shifted[k]) break;
        }
        if (ge) {
            var borrow: i32 = 0;
            var m: usize = 0;
            while (m < 64) : (m += 1) {
                const diff: i32 = @as(i32, r[m]) - @as(i32, shifted[m]) - borrow;
                if (diff < 0) {
                    r[m] = @truncate(@as(u32, @bitCast(diff + 256)));
                    borrow = 1;
                } else {
                    r[m] = @truncate(@as(u32, @bitCast(diff)));
                    borrow = 0;
                }
            }
        }
    }
    _ = c.memcpy(out, &r, 32);
}
pub fn ed25519Verify(pubkey: [*]const u8, msg: []const u8, sig: [*]const u8) bool {
    const a_point = edDecode(pubkey) orelse return false;
    const r_point = edDecode(sig) orelse return false;
    const s_bytes = sig + 32;
    if ((s_bytes[31] & 0xE0) != 0) return false;
    var hash_input: abi.Buf = undefined;
    if_buf_init(&hash_input);
    defer if_buf_free(&hash_input);
    _ = if_buf_append(&hash_input, sig, 32);
    _ = if_buf_append(&hash_input, pubkey, 32);
    _ = bufStr(&hash_input, msg);
    var hash: [64]u8 = undefined;
    crypto.hashOnce(crypto.HASH_SHA512, hash_input.data.?, hash_input.len, &hash);
    var k: [32]u8 = undefined;
    scalarReduce512(&hash, &k);
    const left = edScalarMul(edBase(), s_bytes);
    const right = edAdd(r_point, edScalarMul(a_point, &k));
    return edPointEq(left, right);
}
export fn if_tor_ed25519_verify(pubkey: ?[*]const u8, msg: ?[*]const u8, msg_len: usize, sig: ?[*]const u8) callconv(.c) bool {
    const pk = pubkey orelse return false;
    const sg = sig orelse return false;
    const m: []const u8 = if (msg_len == 0) "" else (msg orelse return false)[0..msg_len];
    return ed25519Verify(pk, m, sg);
}
fn ed25519Blind(pubkey: *const [32]u8, blind_factor: *const [32]u8, out: *[32]u8) bool {
    const point = edDecode(pubkey) orelse return false;
    const blinded = edScalarMul(point, blind_factor);
    edEncode(blinded, out);
    return true;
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
fn connectNumericTcp(host_s: []const u8, port: c_int, timeout_ms: c_int) ??c_int {
    if (port <= 0 or port > 65535) return @as(?c_int, null);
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
    if (fd < 0) return @as(?c_int, null);
    if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
    setSockTimeoutMs(fd, @max(timeout_ms, 1000));
    if (connectWithDeadline(fd, &addr, addr_len, @max(timeout_ms, 1000))) return fd;
    _ = close(fd);
    return @as(?c_int, null);
}

const ResolveCacheEntry = struct {
    used: bool = false,
    host: [256]u8 = @splat(0),
    host_len: usize = 0,
    addr: [28]u8 align(8) = @splat(0),
    addr_len: u32 = 0,
    family: c_int = 0,
    socktype: c_int = 1,
    protocol: c_int = 0,
    expires_ms: i64 = 0,
};
var resolve_cache: [16]ResolveCacheEntry = @splat(.{});
var resolve_cache_lock: u32 = 0;
fn resolveCacheKey(host_s: []const u8, buf: *[256]u8) ?[]const u8 {
    var h = host_s;
    if (h.len >= 2 and h[0] == '[' and h[h.len - 1] == ']') h = h[1 .. h.len - 1];
    if (indexOf(h, "%") != null) return null;
    while (h.len > 1 and h[h.len - 1] == '.') h = h[0 .. h.len - 1];
    if (h.len == 0 or h.len >= 256) return null;
    for (h, 0..) |ch, i| buf[i] = lower(ch);
    return buf[0..h.len];
}
fn resolveCacheLookup(host_s_in: []const u8, out: *ResolveCacheEntry) bool {
    var key_buf: [256]u8 = undefined;
    const host_s = resolveCacheKey(host_s_in, &key_buf) orelse return false;
    if (!spinLockDeadline(&resolve_cache_lock, 1000)) return false;
    defer spinUnlock(&resolve_cache_lock);
    const now = nowMs();
    for (&resolve_cache) |*e| {
        if (!e.used or e.host_len != host_s.len) continue;
        if (c.memcmp(&e.host, host_s.ptr, host_s.len) != 0) continue;
        if (now > e.expires_ms) {
            e.used = false;
            return false;
        }
        out.* = e.*;
        return true;
    }
    return false;
}
fn resolveCacheStore(host_s_in: []const u8, results: *AddrInfo) void {
    var key_buf: [256]u8 = undefined;
    const host_s = resolveCacheKey(host_s_in, &key_buf) orelse return;
    const addr_ptr = results.ai_addr orelse return;
    if (results.ai_addrlen == 0 or results.ai_addrlen > 28) return;
    const fam6: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) 30 else if (builtin.os.tag == .windows) 23 else 10;
    if (results.ai_family == 2) {
        if (results.ai_addrlen < 16) return;
    } else if (results.ai_family == fam6) {
        if (results.ai_addrlen < 28) return;
    } else return;
    if (!spinLockDeadline(&resolve_cache_lock, 1000)) return;
    defer spinUnlock(&resolve_cache_lock);
    var slot: ?*ResolveCacheEntry = null;
    for (&resolve_cache) |*e| {
        if (e.used and e.host_len == host_s.len and c.memcmp(&e.host, host_s.ptr, host_s.len) == 0) slot = e;
    }
    if (slot == null) {
        const now = nowMs();
        for (&resolve_cache) |*e| {
            if (!e.used or now > e.expires_ms) {
                slot = e;
                break;
            }
        }
    }
    if (slot == null) {
        slot = &resolve_cache[0];
        for (&resolve_cache) |*e| {
            if (e.expires_ms < slot.?.expires_ms) slot = e;
        }
    }
    const e = slot.?;
    e.* = .{};
    e.used = true;
    _ = c.memcpy(&e.host, host_s.ptr, host_s.len);
    e.host_len = host_s.len;
    _ = c.memcpy(&e.addr, addr_ptr, results.ai_addrlen);
    e.addr_len = results.ai_addrlen;
    e.family = results.ai_family;
    e.socktype = if (results.ai_socktype != 0) results.ai_socktype else 1;
    e.protocol = results.ai_protocol;
    e.expires_ms = nowMs() + 30000;
}
fn resolveCacheInvalidate(host_s_in: []const u8) void {
    var key_buf: [256]u8 = undefined;
    const host_s = resolveCacheKey(host_s_in, &key_buf) orelse return;
    if (!spinLockDeadline(&resolve_cache_lock, 1000)) return;
    defer spinUnlock(&resolve_cache_lock);
    for (&resolve_cache) |*e| {
        if (e.used and e.host_len == host_s.len and c.memcmp(&e.host, host_s.ptr, host_s.len) == 0) e.used = false;
    }
}
fn connectTcp(host: [*:0]const u8, port: c_int, timeout_ms: c_int) ?c_int {
    if (port <= 0 or port > 65535) return null;
    for (abi.sliceZ(host)) |ch| {
        if (ch <= ' ' or ch == 0x7F or ch == '@' or ch == '/' or ch == '\\' or ch == '#' or ch == '?') return null;
    }
    if (connectNumericTcp(abi.sliceZ(host), port, timeout_ms)) |numeric| return numeric;
    if (indexOf(abi.sliceZ(host), "%") != null) return null;
    if (looksNumericHost(abi.sliceZ(host))) return null;
    {
        var cached: ResolveCacheEntry = .{};
        if (resolveCacheLookup(abi.sliceZ(host), &cached)) {
            var addr = cached.addr;
            addr[2] = @truncate(@as(u32, @bitCast(port)) >> 8);
            addr[3] = @truncate(@as(u32, @bitCast(port)));
            const cfd = socket(cached.family, cached.socktype, cached.protocol);
            if (cfd >= 0) {
                if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(cfd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
                setSockTimeoutMs(cfd, @max(timeout_ms, 1000));
                if (connectWithDeadline(cfd, &addr, cached.addr_len, @max(timeout_ms, 1000))) return cfd;
                _ = close(cfd);
            }
            resolveCacheInvalidate(abi.sliceZ(host));
        }
    }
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
        if (fd < 0) continue;
        if (comptime builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) { var on: c_int = 1; _ = setsockopt(fd, 0xffff, 0x1022, &on, @sizeOf(c_int)); }
        var tv: Timeval = undefined;
        tv.sec = @divTrunc(@max(timeout_ms, 1000), 1000);
        tv.usec = @intCast(@mod(@max(timeout_ms, 1000), 1000) * 1000);
        const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
        const rcv: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1006 else 20;
        const snd: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1005 else 21;
        _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(Timeval));
        _ = setsockopt(fd, sol, snd, &tv, @sizeOf(Timeval));
        const budget: c_int = @intCast(@min(@max(remain, 1), @max(timeout_ms, 1000)));
        if (connectWithDeadline(fd, entry.ai_addr, @intCast(entry.ai_addrlen), budget)) {
            resolveCacheStore(abi.sliceZ(host), entry);
            return fd;
        }
        _ = close(fd);
    }
    return null;
}
fn sendAllSock(fd: c_int, data: [*]const u8, len: usize) bool {
    var done: usize = 0;
    while (done < len) {
        const flags: c_int = if (builtin.os.tag == .linux) 0x4000 else 0;
        const n = send(fd, data + done, @min(len - done, 1 << 30), flags);
        if (n <= 0) return false;
        done += @intCast(n);
    }
    return true;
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
fn percentDecodeTo(out: *abi.Buf, s: []const u8) bool {
    var i: usize = 0;
    while (i < s.len) {
        if (s[i] == '%') {
            if (i + 2 >= s.len) return false;
            const hi = hexDigitValue(s[i + 1]) orelse return false;
            const lo = hexDigitValue(s[i + 2]) orelse return false;
            if (if_buf_append_char(out, @intCast(hi * 16 + lo)) != abi.OK) return false;
            i += 3;
        } else {
            if (if_buf_append_char(out, s[i]) != abi.OK) return false;
            i += 1;
        }
    }
    return true;
}
fn hexDigitValue(ch: u8) ?usize {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn proxyUrl() ?[]const u8 {
    const names = [_][*:0]const u8{ "all_proxy", "ALL_PROXY", "https_proxy", "HTTPS_PROXY", "http_proxy", "HTTP_PROXY" };
    for (names) |name| {
        if (c.getenv(name)) |v| {
            const value = trim(abi.sliceZ(v));
            if (value.len > 0) return value;
        }
    }
    return null;
}
fn recvExactSock(fd: c_int, out: [*]u8, len: usize) bool {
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
            const d = hexDigitValue(s[i]) orelse return false;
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
fn socks5Connect(fd: c_int, host: []const u8, port: c_int, auth: ?[]const u8, resolve_remote: bool) bool {
    var user: abi.Buf = undefined;
    if_buf_init(&user);
    defer if_buf_free(&user);
    var pass: abi.Buf = undefined;
    if_buf_init(&pass);
    defer if_buf_free(&pass);
    var has_auth = false;
    if (auth) |a| {
        if (indexOf(a, ":")) |colon| {
            if (!percentDecodeTo(&user, a[0..colon])) return false;
            if (!percentDecodeTo(&pass, a[colon + 1 ..])) return false;
        } else {
            if (!percentDecodeTo(&user, a)) return false;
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
fn clearSockTimeouts(fd: c_int) void {
    var tv: Timeval = undefined;
    tv.sec = 120;
    tv.usec = 0;
    const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
    const rcv: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1006 else 20;
    const snd: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1005 else 21;
    _ = setsockopt(fd, sol, rcv, &tv, @sizeOf(Timeval));
    _ = setsockopt(fd, sol, snd, &tv, @sizeOf(Timeval));
}
fn proxyConnect(host: [*:0]const u8, port: c_int, timeout_ms: c_int) ?c_int {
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
    const phost_z = abi.dupeZN(phost.ptr, phost.len) orelse return null;
    defer c.free(phost_z);
    const fd = connectTcp(phost_z, pport, timeout_ms) orelse return null;
    if (is_socks) {
        if (!socks5Connect(fd, abi.sliceZ(host), port, auth, resolve_remote)) {
            _ = close(fd);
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
        if (if_tls_connect_fd(fd, &opts, &proxy_tls, &err_buf, err_buf.len) != abi.OK) {
            _ = close(fd);
            return null;
        }
    }
    var req: abi.Buf = undefined;
    if_buf_init(&req);
    defer if_buf_free(&req);
    const host_s = abi.sliceZ(host);
    for (host_s) |ch| {
        if (ch <= ' ' or ch == 0x7F) {
            if (proxy_tls) |tls| if_tls_close(tls) else _ = close(fd);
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
        if (!percentDecodeTo(&decoded, auth.?)) {
            if (proxy_tls) |tls| if_tls_close(tls) else _ = close(fd);
            return null;
        }
        const decoded_s: []const u8 = if (decoded.data) |d| d[0..decoded.len] else "";
        for (decoded_s) |ch| {
            if (ch < 0x20 or ch == 0x7F) {
                if (proxy_tls) |tls| if_tls_close(tls) else _ = close(fd);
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
        if (proxy_tls) |tls| if_tls_close(tls) else _ = close(fd);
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
        if (proxy_tls) |tls| if_tls_close(tls) else _ = close(fd);
        return null;
    }
    if (proxy_tls) |tls| {
        var sv: [2]c_int = .{ -1, -1 };
        if (socketpair(1, 1, 0, &sv) != 0) {
            if_tls_close(tls);
            return null;
        }
        clearSockTimeouts(fd);
        setSockTimeoutMs(sv[0], timeout_ms);
        clearSockTimeouts(sv[1]);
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
fn dialHost(host: [*:0]const u8, port: c_int, timeout_ms: c_int) ?c_int {
    if (indexOf(abi.sliceZ(host), "%") != null and proxyUrl() != null and !noProxyMatch(abi.sliceZ(host), port)) return null;
    if (if_tor_host_requires_tor(host) != 0) return null;
    if (proxyUrl() != null and !noProxyMatch(abi.sliceZ(host), port)) {
        return proxyConnect(host, port, timeout_ms);
    }
    return connectTcp(host, port, timeout_ms);
}
fn hostBytesSuspicious(h: []const u8) bool {
    var i: usize = 0;
    while (i < h.len) {
        const b0 = h[i];
        if (b0 < 0x80) {
            if (b0 == ';' or b0 == '|' or b0 == '^' or b0 == '{' or b0 == '}' or b0 == '<' or b0 == '>' or b0 == '"' or b0 == '`' or b0 == '[' or b0 == ']') return true;
            i += 1;
            continue;
        }
        var cp: u32 = 0;
        var adv: usize = 0;
        if (b0 >= 0xC2 and b0 <= 0xDF) {
            adv = 2;
            cp = b0 & 0x1F;
        } else if (b0 >= 0xE0 and b0 <= 0xEF) {
            adv = 3;
            cp = b0 & 0x0F;
        } else if (b0 >= 0xF0 and b0 <= 0xF4) {
            adv = 4;
            cp = b0 & 0x07;
        } else return true;
        if (i + adv > h.len) return true;
        var j: usize = 1;
        while (j < adv) : (j += 1) {
            const cb = h[i + j];
            if (cb & 0xC0 != 0x80) return true;
            cp = (cp << 6) | (cb & 0x3F);
        }
        if (adv == 2 and cp < 0x80) return true;
        if (adv == 3 and cp < 0x800) return true;
        if (adv == 4 and (cp < 0x10000 or cp > 0x10FFFF)) return true;
        if (cp >= 0xD800 and cp <= 0xDFFF) return true;
        if (cp >= 0x80 and cp <= 0x9F) return true;
        if (cp == 0x00A0 or cp == 0x00AD or cp == 0x034F or cp == 0x061C or cp == 0x115F or cp == 0x1160 or cp == 0x1680 or cp == 0x17B4 or cp == 0x17B5 or cp == 0x180E or cp == 0x2800 or cp == 0x3164 or cp == 0xFEFF or cp == 0xFFA0) return true;
        if (cp >= 0x2000 and cp <= 0x200A) return true;
        if (cp == 0x202F or cp == 0x205F or cp == 0x3000) return true;
        if (cp >= 0xFE00 and cp <= 0xFE0F) return true;
        if (cp == 0xE0001 or (cp >= 0xE0020 and cp <= 0xE007F)) return true;
        if (cp >= 0xE0100 and cp <= 0xE01EF) return true;
        if (cp >= 0x1BCA0 and cp <= 0x1BCA3) return true;
        if (cp >= 0x1D173 and cp <= 0x1D17A) return true;
        if (cp >= 0x200B and cp <= 0x200F) return true;
        if (cp >= 0x202A and cp <= 0x202E) return true;
        if (cp >= 0x2060 and cp <= 0x2064) return true;
        if (cp >= 0x2066 and cp <= 0x206F) return true;
        if (cp >= 0x180B and cp <= 0x180D) return true;
        if (cp == 0x2065) return true;
        if (cp >= 0xFFF0 and cp <= 0xFFFB) return true;
        if (cp >= 0x13430 and cp <= 0x1343F) return true;
        i += adv;
    }
    return false;
}
export fn if_tor_host_requires_tor(host: ?[*:0]const u8) callconv(.c) c_int {
    var h = abi.sliceZ(host);
    if (h.len == 0 or h.len > 4096) return 1;
    for (h) |ch| {
        if (ch <= ' ' or ch == 0x7F) return 1;
    }
    {
        var fi: usize = 0;
        while (fi + 3 <= h.len) : (fi += 1) {
            if (h[fi] == 0xEF and h[fi + 1] == 0xBC and (h[fi + 2] == 0x9A or h[fi + 2] == 0x8F or h[fi + 2] == 0xBC or h[fi + 2] == 0x9F or h[fi + 2] == 0x83 or h[fi + 2] == 0xBB or h[fi + 2] == 0xBD)) return 1;
        }
    }
    if (h.len >= 2 and ((h[0] == '/' and h[1] == '/') or (h[0] == '\\' and h[1] == '\\'))) {
        h = h[2..];
        if (h.len == 0) return 1;
    } else {
        var si: usize = 0;
        while (si < h.len) : (si += 1) {
            const ch = h[si];
            if (ch == ':' and si > 0 and si + 1 < h.len and (h[si + 1] == '/' or h[si + 1] == '\\')) {
                var scheme_ok = (h[0] >= 'a' and h[0] <= 'z') or (h[0] >= 'A' and h[0] <= 'Z');
                var sj: usize = 1;
                while (sj < si) : (sj += 1) {
                    const sc = h[sj];
                    if (sc == '.') return 1;
                    if (!((sc >= 'a' and sc <= 'z') or (sc >= 'A' and sc <= 'Z') or (sc >= '0' and sc <= '9') or sc == '+' or sc == '-')) scheme_ok = false;
                }
                if (scheme_ok) {
                    var rest = h[si + 1 ..];
                    while (rest.len > 0 and (rest[0] == '/' or rest[0] == '\\')) rest = rest[1..];
                    if (rest.len == 0) return 1;
                    h = rest;
                }
                break;
            }
            if (ch == '/' or ch == '\\' or ch == '?' or ch == '#' or ch == '@') break;
        }
    }
    {
        var cut = h.len;
        var pi: usize = 0;
        while (pi < h.len) : (pi += 1) {
            const ch = h[pi];
            if (ch == '/' or ch == '\\' or ch == '?' or ch == '#') {
                cut = pi;
                break;
            }
            if (pi + 3 <= h.len and h[pi] == 0xEF and h[pi + 1] == 0xBC and (h[pi + 2] == 0x8F or h[pi + 2] == 0xBC or h[pi + 2] == 0x9F or h[pi + 2] == 0x83)) {
                cut = pi;
                break;
            }
        }
        h = h[0..cut];
    }
    if (h.len == 0) return 1;
    {
        var cut_at: ?usize = null;
        var scan_i: usize = 0;
        while (scan_i < h.len) : (scan_i += 1) {
            if (h[scan_i] == '@') cut_at = scan_i + 1;
            if (scan_i + 3 <= h.len and h[scan_i] == 0xEF and h[scan_i + 1] == 0xBC and h[scan_i + 2] == 0xA0) cut_at = scan_i + 3;
            if (scan_i + 3 <= h.len and h[scan_i] == 0xEF and h[scan_i + 1] == 0xBC and h[scan_i + 2] == 0x85) return 1;
        }
        if (cut_at) |at| h = h[at..];
    }
    if (h.len > 0 and h[0] == '[') {
        const close_b = indexOf(h, "]") orelse return 1;
        const rest = h[close_b + 1 ..];
        if (rest.len > 0) {
            if (rest[0] != ':') return 1;
            for (rest[1..]) |ch| if (ch < '0' or ch > '9') return 1;
        }
        h = h[1..close_b];
    } else if (indexOf(h, ":")) |colon| {
        for (h[colon + 1 ..]) |ch| if (ch < '0' or ch > '9') return 1;
        h = h[0..colon];
    }
    {
        var cut = h.len;
        var ci: usize = 0;
        while (ci < h.len) : (ci += 1) {
            const ch = h[ci];
            if (ch == '/' or ch == '\\' or ch == '?' or ch == '#') {
                cut = ci;
                break;
            }
            if (ci + 3 <= h.len and h[ci] == 0xEF and h[ci + 1] == 0xBC and (h[ci + 2] == 0x8F or h[ci + 2] == 0xBC or h[ci + 2] == 0x9F or h[ci + 2] == 0x83 or h[ci + 2] == 0x9A or h[ci + 2] == 0x9B)) {
                cut = ci;
                break;
            }
            if (ci + 3 <= h.len and h[ci] == 0xE2 and ((h[ci + 1] == 0x81 and h[ci + 2] == 0x84) or (h[ci + 1] == 0x88 and h[ci + 2] == 0x95) or (h[ci + 1] == 0xA7 and h[ci + 2] == 0xB5))) {
                cut = ci;
                break;
            }
        }
        h = h[0..cut];
    }
    if (h.len == 0) return 1;
    if (hostBytesSuspicious(h)) return 1;
    if (onionHostMatch(h)) return 1;
    var cur: []const u8 = h;
    var owned: ?abi.Buf = null;
    defer if (owned) |*b| if_buf_free(b);
    var round: usize = 0;
    while (indexOf(cur, "%") != null) : (round += 1) {
        if (round >= 3) return 1;
        var decoded: abi.Buf = undefined;
        if_buf_init(&decoded);
        if (!percentDecodeTo(&decoded, cur)) {
            if_buf_free(&decoded);
            return 1;
        }
        if (owned) |*b| if_buf_free(b);
        owned = decoded;
        cur = if (decoded.data) |data| data[0..decoded.len] else "";
        for (cur) |ch| {
            if (ch <= ' ' or ch == 0x7F or ch == '/' or ch == '\\' or ch == '@' or ch == '?' or ch == '#') return 1;
        }
        if (hostBytesSuspicious(cur)) return 1;
        {
            var ci2: usize = 0;
            while (ci2 + 3 <= cur.len) : (ci2 += 1) {
                if (cur[ci2] == 0xEF and cur[ci2 + 1] == 0xBC and (cur[ci2 + 2] == 0xA0 or cur[ci2 + 2] == 0x85)) return 1;
            }
        }
        if (onionHostMatch(cur)) return 1;
        if (indexOf(cur, ":")) |colon| {
            if (onionHostMatch(cur[0..colon])) return 1;
        }
    }
    return 0;
}
fn onionHostMatch(host_in: []const u8) bool {
    var h = host_in;
    {
        var ci: usize = 0;
        while (ci < h.len) : (ci += 1) {
            const ch = h[ci];
            if (ch == '/' or ch == '\\' or ch == '?' or ch == '#' or ch == ':') {
                h = h[0..ci];
                break;
            }
            if (ci + 3 <= h.len and h[ci] == 0xEF and h[ci + 1] == 0xBC and (h[ci + 2] == 0x8F or h[ci + 2] == 0xBC or h[ci + 2] == 0x9F or h[ci + 2] == 0x83 or h[ci + 2] == 0x9A or h[ci + 2] == 0x9B)) {
                h = h[0..ci];
                break;
            }
            if (ci + 3 <= h.len and h[ci] == 0xE2 and ((h[ci + 1] == 0x81 and h[ci + 2] == 0x84) or (h[ci + 1] == 0x88 and h[ci + 2] == 0x95) or (h[ci + 1] == 0xA7 and h[ci + 2] == 0xB5))) {
                h = h[0..ci];
                break;
            }
        }
    }
    while (true) {
        if (h.len > 0 and h[h.len - 1] == '.') {
            h = h[0 .. h.len - 1];
        } else if (h.len >= 3 and ((h[h.len - 3] == 0xE3 and h[h.len - 2] == 0x80 and h[h.len - 1] == 0x82) or (h[h.len - 3] == 0xEF and h[h.len - 2] == 0xBC and h[h.len - 1] == 0x8E) or (h[h.len - 3] == 0xEF and h[h.len - 2] == 0xBD and h[h.len - 1] == 0xA1) or (h[h.len - 3] == 0xE2 and h[h.len - 2] == 0x80 and h[h.len - 1] == 0xA4))) {
            h = h[0 .. h.len - 3];
        } else break;
    }
    var label = h;
    var li: usize = 0;
    while (li < h.len) {
        if (h[li] == '.') {
            label = h[li + 1 ..];
            li += 1;
        } else if (li + 3 <= h.len and ((h[li] == 0xE3 and h[li + 1] == 0x80 and h[li + 2] == 0x82) or (h[li] == 0xEF and h[li + 1] == 0xBC and h[li + 2] == 0x8E) or (h[li] == 0xEF and h[li + 1] == 0xBD and h[li + 2] == 0xA1) or (h[li] == 0xE2 and h[li + 1] == 0x80 and h[li + 2] == 0xA4))) {
            label = h[li + 3 ..];
            li += 3;
        } else li += 1;
    }
    if (label.len == 0) return false;
    const want = "onion";
    var wi: usize = 0;
    var bi: usize = 0;
    while (bi < label.len) {
        if (wi >= want.len) return false;
        var ch = label[bi];
        if (ch == '0') ch = 'o';
        if (ch == '1') ch = 'i';
        if (ch >= 0x80) {
            var cp: u32 = 0;
            var adv: usize = 0;
            const b0 = label[bi];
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
            if (bi + adv > label.len) return false;
            var cj: usize = 1;
            while (cj < adv) : (cj += 1) {
                const cb = label[bi + cj];
                if (cb & 0xC0 != 0x80) return false;
                cp = (cp << 6) | (cb & 0x3F);
            }
            if (cp >= 0x24B6 and cp <= 0x24CF) {
                ch = @intCast('A' + (cp - 0x24B6));
            } else if (cp >= 0x24D0 and cp <= 0x24E9) {
                ch = @intCast('a' + (cp - 0x24D0));
            } else if (cp >= 0x249C and cp <= 0x24B5) {
                ch = @intCast('a' + (cp - 0x249C));
            } else if (cp >= 0x1D400 and cp <= 0x1D6A5) {
                const bases = [_]u32{ 0x1D400, 0x1D41A, 0x1D434, 0x1D44E, 0x1D468, 0x1D482, 0x1D5A0, 0x1D5BA, 0x1D5D4, 0x1D5EE, 0x1D608, 0x1D622, 0x1D63C, 0x1D656, 0x1D670, 0x1D68A };
                var mapped: ?u8 = null;
                for (bases, 0..) |base, bidx| {
                    if (cp >= base and cp < base + 26) {
                        mapped = @intCast((if (bidx % 2 == 0) @as(u32, 'A') else @as(u32, 'a')) + (cp - base));
                    }
                }
                ch = mapped orelse return false;
            } else ch = switch (cp) {
                0x043E, 0x041E, 0x03BF, 0x039F, 0x0585, 0x04E8, 0x04E9, 0x1D0F, 0xFF4F, 0xFF2F => 'o',
                0x043F, 0x041F, 0x0578, 0x03B7, 0x0397, 0x0572, 0x1D0E, 0xFF4E, 0xFF2E => 'n',
                0x0456, 0x0406, 0x0457, 0x0407, 0x03B9, 0x0399, 0x04BB, 0x04BA, 0x026A, 0xFF49, 0xFF29 => 'i',
                0xFF59, 0xFF39 => 'y',
                else => return false,
            };
            bi += adv;
            if (lower(ch) != want[wi]) return false;
            wi += 1;
            continue;
        }
        if (bi + 3 <= label.len and label[bi] == 0xEF and (label[bi + 1] == 0xBC or label[bi + 1] == 0xBD)) {
            const cp: u32 = if (label[bi + 1] == 0xBC) 0xFF00 + @as(u32, label[bi + 2] - 0x80) else 0xFF40 + @as(u32, label[bi + 2] - 0x80);
            if (cp < 0xFF21 or cp > 0xFF5A) return false;
            ch = @intCast(cp - 0xFF00);
            bi += 3;
        } else bi += 1;
        if (lower(ch) != want[wi]) return false;
        wi += 1;
    }
    return wi == want.len;
}
export fn if_tor_egress_allowed(kind: c_int, tor_enabled: c_int) callconv(.c) c_int {
    if (kind < 0 or kind > 3) return 0;
    if (tor_enabled == 0) return 1;
    return if (kind == 3) 1 else 0;
}
export fn if_tor_sendme_supported() callconv(.c) c_int {
    const snap = consensusParamsSnapshot();
    if (!snap.valid) return 0;
    if (snap.emit_min > 1 or snap.accept_min > 1) return 0;
    return 1;
}
fn httpGetViaDir(host: [*:0]const u8, port: c_int, path: []const u8, out_body: *abi.Buf, err: ?[*]u8, errcap: usize, deadline_ms: i64) c_int {
    const dial_remain = deadline_ms - nowMs();
    if (dial_remain <= 0) {
        abi.setErr(err, errcap, "directory fetch deadline exceeded");
        return abi.ERR_NETWORK;
    }
    const fd = dialHost(host, port, @intCast(@min(dial_remain, 20000))) orelse {
        abi.setErr(err, errcap, "directory connection failed");
        return abi.ERR_NETWORK;
    };
    defer _ = close(fd);
    var req: abi.Buf = undefined;
    if_buf_init(&req);
    defer if_buf_free(&req);
    var rc = if_buf_append_str(&req, "GET ");
    if (rc == abi.OK) rc = bufStr(&req, path);
    if (rc == abi.OK) rc = if_buf_appendf(&req, " HTTP/1.0\r\nHost: %s\r\nAccept-Encoding: identity\r\n\r\n", host);
    if (rc != abi.OK) return rc;
    if (!sendAllSock(fd, req.data.?, req.len)) return abi.ERR_NETWORK;
    var resp: abi.Buf = undefined;
    if_buf_init(&resp);
    defer if_buf_free(&resp);
    const deadline = @min(nowMs() + 60000, deadline_ms);
    setSockTimeoutMs(fd, @intCast(@min(@max(deadline - nowMs(), 1), 20000)));
    while (true) {
        if (nowMs() > deadline) return abi.ERR_NETWORK;
        var chunk: [32768]u8 = undefined;
        const n = recv(fd, &chunk, chunk.len, 0);
        if (n < 0) return abi.ERR_NETWORK;
        if (n == 0) break;
        if (resp.len + @as(usize, @intCast(n)) > 32 * 1024 * 1024) return abi.ERR_INVALID;
        rc = if_buf_append(&resp, &chunk, @intCast(n));
        if (rc != abi.OK) return rc;
    }
    const rs: []const u8 = if (resp.data) |d| d[0..resp.len] else "";
    var status: c_int = 0;
    if (rs.len >= 12 and (startsCi(rs, "HTTP/1.0 ") or startsCi(rs, "HTTP/1.1 ")) and rs[9] >= '0' and rs[9] <= '9' and rs[10] >= '0' and rs[10] <= '9' and rs[11] >= '0' and rs[11] <= '9' and (rs.len == 12 or rs[12] == ' ' or rs[12] == '\r' or rs[12] == '\n')) {
        status = @as(c_int, rs[9] - '0') * 100 + @as(c_int, rs[10] - '0') * 10 + @as(c_int, rs[11] - '0');
    }
    if (status != 200) {
        abi.setErr(err, errcap, "directory request failed");
        return abi.ERR_NETWORK;
    }
    const body_at = indexOf(rs, "\r\n\r\n") orelse return abi.ERR_PARSE;
    var content_length: i64 = -1;
    var hpos: usize = 0;
    var first_hline = true;
    while (hpos < body_at) {
        var hend = hpos;
        while (hend < body_at and rs[hend] != '\n') hend += 1;
        const raw_hline = rs[hpos..hend];
        const hline = trim(raw_hline);
        hpos = hend + 1;
        if (first_hline) {
            first_hline = false;
            continue;
        }
        if (hline.len == 0) continue;
        if (raw_hline.len > 0 and (raw_hline[0] == ' ' or raw_hline[0] == '\t')) return abi.ERR_PARSE;
        if (!validHttpHeaderLine(hline)) return abi.ERR_PARSE;
        if (startsCi(hline, "transfer-encoding:")) {
            var hv = trim(hline[18..]);
            while (hv.len > 0) {
                var tok = hv;
                if (indexOf(hv, ",")) |comma| {
                    tok = trim(hv[0..comma]);
                    hv = trim(hv[comma + 1 ..]);
                } else hv = "";
                if (tok.len > 0 and !ciEq(tok, "identity")) return abi.ERR_PARSE;
            }
        } else if (startsCi(hline, "content-length:")) {
            const hv = trim(hline[15..]);
            if (hv.len == 0 or hv.len > 12) return abi.ERR_PARSE;
            var parsed: i64 = 0;
            for (hv) |ch| {
                if (ch < '0' or ch > '9') return abi.ERR_PARSE;
                parsed = parsed * 10 + (ch - '0');
            }
            if (content_length >= 0 and content_length != parsed) return abi.ERR_PARSE;
            content_length = parsed;
        }
    }
    if (content_length >= 0 and content_length != @as(i64, @intCast(rs.len - (body_at + 4)))) return abi.ERR_PARSE;
    return bufStr(out_body, rs[body_at + 4 ..]);
}
const authorities = [_]struct { host: [*:0]const u8, port: c_int }{
    .{ .host = "131.188.40.189", .port = 80 },
    .{ .host = "193.23.244.244", .port = 80 },
    .{ .host = "45.66.35.11", .port = 80 },
    .{ .host = "91.223.231.13", .port = 443 },
    .{ .host = "217.196.147.77", .port = 80 },
    .{ .host = "199.58.81.140", .port = 80 },
    .{ .host = "204.13.164.118", .port = 80 },
    .{ .host = "216.218.219.41", .port = 80 },
    .{ .host = "128.31.0.39", .port = 9231 },
};
var preferred_authority: usize = 0;
fn dirFetch(path: []const u8, out_body: *abi.Buf, err: ?[*]u8, errcap: usize) c_int {
    var last_rc: c_int = abi.ERR_NETWORK;
    const fetch_deadline_ms = nowMs() + 120000;
    var attempt: usize = 0;
    while (attempt < authorities.len) : (attempt += 1) {
        if (nowMs() >= fetch_deadline_ms) break;
        const auth_index = (@atomicLoad(usize, &preferred_authority, .acquire) + attempt) % authorities.len;
        const auth = authorities[auth_index];
        var body: abi.Buf = undefined;
        if_buf_init(&body);
        const rc = httpGetViaDir(auth.host, auth.port, path, &body, err, errcap, fetch_deadline_ms);
        if (rc == abi.OK and body.len > 0) {
            @atomicStore(usize, &preferred_authority, auth_index, .release);
            const r = if_buf_append(out_body, body.data, body.len);
            if_buf_free(&body);
            return r;
        }
        if_buf_free(&body);
        last_rc = if (rc == abi.OK) abi.ERR_PARSE else rc;
    }
    return last_rc;
}

pub const FLAG_GUARD: u32 = 1;
pub const FLAG_EXIT: u32 = 2;
pub const FLAG_FAST: u32 = 4;
pub const FLAG_STABLE: u32 = 8;
pub const FLAG_RUNNING: u32 = 16;
pub const FLAG_VALID: u32 = 32;
pub const FLAG_HSDIR: u32 = 64;
pub const FLAG_V2DIR: u32 = 128;
pub const FLAG_BAD_EXIT: u32 = 256;

const PortRange = struct { lo: c_int, hi: c_int };
const Relay = struct {
    name: [64]u8,
    ip: [64]u8,
    orport: c_int,
    dirport: c_int,
    identity: [20]u8,
    flags: u32,
    bandwidth: i64,
    microdesc_hash: [64]u8,
    ntor_key: [32]u8,
    has_ntor: bool,
    ed25519_id: [32]u8,
    has_ed: bool,
    exit_accept: [32]PortRange,
    exit_accept_len: usize,
    exit_reject: [32]PortRange,
    exit_reject_len: usize,
    exit_reject_all: bool,
    has_exit_policy: bool,
    microdesc_lock: u32,
};
const Consensus = struct {
    relays: ?[*]Relay,
    relay_len: usize,
    relay_cap: usize,
    valid_after: i64,
    fresh_until: i64,
    valid_until: i64,
    shared_rand_current: [32]u8,
    has_shared_rand: bool,
    shared_rand_previous: [32]u8,
    has_shared_rand_previous: bool,
    fetched_at: i64,
    sig_valid_count: usize,
    sig_total: usize,
    sig_no_key: usize = 0,
    sig_bad: usize = 0,
    sig_unpinned: usize = 0,
    sig_keys: usize = 0,
    refs: i32 = 0,
    circ_window: i32 = 1000,
    sendme_emit_min: i32 = 1,
    sendme_accept_min: i32 = 0,
    params_bad: bool = false,
};
var tor_params_packed: u64 = 1000 | (@as(u64, 1) << 16);
fn publishConsensusParams(cons: *const Consensus) void {
    const expiry_min: u64 = if (cons.valid_until > 0) @intCast(@min(@divTrunc(cons.valid_until + 3 * 3600 - 1, 60), 0x7FFFFFFF)) else 0;
    const packed_v: u64 = @as(u64, @intCast(@min(@max(cons.circ_window, 0), 65535))) | (@as(u64, @intCast(@min(@max(cons.sendme_emit_min, 0), 255))) << 16) | (@as(u64, @intCast(@min(@max(cons.sendme_accept_min, 0), 255))) << 24) | (@as(u64, 1) << 32) | (expiry_min << 33);
    @atomicStore(u64, &tor_params_packed, packed_v, .release);
}
fn consensusParamsSnapshot() struct { circ_window: i32, emit_min: i32, accept_min: i32, valid: bool } {
    const packed_v = @atomicLoad(u64, &tor_params_packed, .acquire);
    const expiry_min: i64 = @intCast(packed_v >> 33);
    const now_min = @divTrunc(time(null), 60);
    return .{
        .circ_window = @intCast(packed_v & 0xFFFF),
        .emit_min = @intCast((packed_v >> 16) & 0xFF),
        .accept_min = @intCast((packed_v >> 24) & 0xFF),
        .valid = (packed_v >> 32) & 1 != 0 and expiry_min > 0 and now_min <= expiry_min,
    };
}
var cached_consensus: ?*Consensus = null;
var consensus_lock: u32 = 0;
var consensus_fetching: i32 = 0;
var consensus_sig_lock: u32 = 0;
var consensus_last_fail_ms: i64 = 0;
fn releaseConsensus(cons: *Consensus) void {
    const prev = @atomicRmw(i32, &cons.refs, .Sub, 1, .acq_rel);
    if (prev == 1) freeConsensus(cons);
}
fn freeConsensus(cons: *Consensus) void {
    c.free(cons.relays);
    c.free(cons);
}
fn parseDateTime(s: []const u8) i64 {
    var fields: [16][]const u8 = undefined;
    const n = splitFields(s, &fields);
    if (n < 2) return 0;
    const date = fields[0];
    const time_s = fields[1];
    if (date.len != 10 or time_s.len != 8) return 0;
    if (date[4] != '-' or date[7] != '-' or time_s[2] != ':' or time_s[5] != ':') return 0;
    for (date, 0..) |ch, di| {
        if (di != 4 and di != 7 and (ch < '0' or ch > '9')) return 0;
    }
    for (time_s, 0..) |ch, ti| {
        if (ti != 2 and ti != 5 and (ch < '0' or ch > '9')) return 0;
    }
    const year = parseIntSlice(date[0..4]);
    const month = parseIntSlice(date[5..7]);
    const day = parseIntSlice(date[8..10]);
    const hour = parseIntSlice(time_s[0..2]);
    const minute = parseIntSlice(time_s[3..5]);
    const second = parseIntSlice(time_s[6..8]);
    if (year < 1970 or year > 9999 or month < 1 or month > 12 or day < 1 or day > 31 or hour > 23 or minute > 59 or second > 60) return 0;
    const leap = (@mod(year, 4) == 0 and @mod(year, 100) != 0) or @mod(year, 400) == 0;
    const month_days = [_]i64{ 31, if (leap) 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    if (day > month_days[@intCast(month - 1)]) return 0;
    var y = year;
    var m = month;
    if (m <= 2) {
        y -= 1;
        m += 12;
    }
    const era = @divFloor(y, 400);
    const yoe = y - era * 400;
    const doy = @divFloor(153 * (m - 3) + 2, 5) + day - 1;
    const doe = yoe * 365 + @divFloor(yoe, 4) - @divFloor(yoe, 100) + doy;
    const days = era * 146097 + doe - 719468;
    return days * 86400 + hour * 3600 + minute * 60 + second;
}
fn parseIntSlice(s: []const u8) i64 {
    var v: i64 = 0;
    var neg = false;
    for (s) |ch| {
        if (ch == '-') {
            neg = true;
        } else if (ch >= '0' and ch <= '9') {
            if (v > 900000000000000000) {
                v = 9000000000000000000;
            } else {
                v = v * 10 + (ch - '0');
            }
        }
    }
    return if (neg) -v else v;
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
fn copyToBuf(buf: *[64]u8, s: []const u8) void {
    _ = c.memset(buf, 0, 64);
    _ = c.memcpy(buf, s.ptr, @min(s.len, 63));
}
fn parseParamValue(s: []const u8) ?i64 {
    if (s.len == 0 or s.len > 10) return null;
    var v: i64 = 0;
    for (s) |ch| {
        if (ch < '0' or ch > '9') return null;
        v = v * 10 + (ch - '0');
    }
    return v;
}
fn parseConsensus(text: []const u8) ?*Consensus {
    const cons = abi.create(Consensus) orelse return null;
    _ = c.memset(cons, 0, @sizeOf(Consensus));
    cons.circ_window = 1000;
    cons.sendme_emit_min = 1;
    cons.sendme_accept_min = 0;
    cons.fetched_at = time(null);
    var current: ?*Relay = null;
    var sendme_emit_seen = false;
    var sendme_accept_seen = false;
    var params_seen = false;
    var circwindow_seen = false;
    var pos: usize = 0;
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        const line = trim(text[pos..end]);
        pos = end + 1;
        if (line.len == 0) continue;
        if (ciEq(line, "params") or startsCi(line, "params=")) {
            if (params_seen or startsCi(line, "params=")) cons.params_bad = true;
            params_seen = true;
        } else if (startsCi(line, "params ") or startsCi(line, "params\t")) {
            if (params_seen) cons.params_bad = true;
            params_seen = true;
            var rest = line[7..];
            var field_count: usize = 0;
            while (true) {
                while (rest.len > 0 and (rest[0] == ' ' or rest[0] == '\t')) rest = rest[1..];
                if (rest.len == 0) break;
                field_count += 1;
                if (field_count > 256) {
                    cons.params_bad = true;
                    break;
                }
                var field = rest;
                var split_at: ?usize = null;
                for (rest, 0..) |ch, fi| {
                    if (ch == ' ' or ch == '\t') {
                        split_at = fi;
                        break;
                    }
                }
                if (split_at) |sp| {
                    field = rest[0..sp];
                    rest = rest[sp..];
                } else rest = "";
                const eq_at = indexOf(field, "=") orelse {
                    if (ciEq(field, "circwindow") or ciEq(field, "sendme_emit_min_version") or ciEq(field, "sendme_accept_min_version")) cons.params_bad = true;
                    continue;
                };
                const key = field[0..eq_at];
                const known = ciEq(key, "circwindow") or ciEq(key, "sendme_emit_min_version") or ciEq(key, "sendme_accept_min_version");
                const value = parseParamValue(field[eq_at + 1 ..]) orelse {
                    if (known) cons.params_bad = true;
                    continue;
                };
                if (ciEq(key, "circwindow")) {
                    if (circwindow_seen) cons.params_bad = true;
                    circwindow_seen = true;
                    if (value < 100 or value > 10000) cons.params_bad = true;
                    cons.circ_window = @intCast(@min(@max(value, 100), 10000));
                } else if (ciEq(key, "sendme_emit_min_version")) {
                    if (sendme_emit_seen) cons.params_bad = true;
                    const v: i32 = @intCast(@min(value, 255));
                    cons.sendme_emit_min = if (sendme_emit_seen) @max(cons.sendme_emit_min, v) else v;
                    sendme_emit_seen = true;
                } else if (ciEq(key, "sendme_accept_min_version")) {
                    if (sendme_accept_seen) cons.params_bad = true;
                    const v: i32 = @intCast(@min(value, 255));
                    cons.sendme_accept_min = if (sendme_accept_seen) @max(cons.sendme_accept_min, v) else v;
                    sendme_accept_seen = true;
                }
            }
        } else if (startsCi(line, "valid-after ")) {
            cons.valid_after = parseDateTime(line[12..]);
        } else if (startsCi(line, "fresh-until ")) {
            cons.fresh_until = parseDateTime(line[12..]);
        } else if (startsCi(line, "valid-until ")) {
            cons.valid_until = parseDateTime(line[12..]);
        } else if (startsCi(line, "shared-rand-current-value ")) {
            var fields: [16][]const u8 = undefined;
            const n = splitFields(line, &fields);
            if (n >= 3) {
                var decoded: abi.Buf = undefined;
                if_buf_init(&decoded);
                defer if_buf_free(&decoded);
                if (base64Decode(&decoded, fields[2]) and decoded.len >= 32) {
                    _ = c.memcpy(&cons.shared_rand_current, decoded.data.?, 32);
                    cons.has_shared_rand = true;
                }
            }
        } else if (startsCi(line, "shared-rand-previous-value ")) {
            var fields: [16][]const u8 = undefined;
            const n = splitFields(line, &fields);
            if (n >= 3) {
                var decoded: abi.Buf = undefined;
                if_buf_init(&decoded);
                defer if_buf_free(&decoded);
                if (base64Decode(&decoded, fields[2]) and decoded.len >= 32) {
                    _ = c.memcpy(&cons.shared_rand_previous, decoded.data.?, 32);
                    cons.has_shared_rand_previous = true;
                }
            }
        } else if (startsCi(line, "r ")) {
            if (cons.relay_len >= 30000) {
                freeConsensus(cons);
                return null;
            }
            if (cons.relay_len == cons.relay_cap) {
                const ncap: usize = if (cons.relay_cap == 0) 1024 else cons.relay_cap * 2;
                const mem = c.realloc(cons.relays, ncap * @sizeOf(Relay)) orelse {
                    freeConsensus(cons);
                    return null;
                };
                cons.relays = @ptrCast(@alignCast(mem));
                cons.relay_cap = ncap;
            }
            const relay = &cons.relays.?[cons.relay_len];
            _ = c.memset(relay, 0, @sizeOf(Relay));
            var fields: [16][]const u8 = undefined;
            const n = splitFields(line, &fields);
            var identity_ok = false;
            if (n >= 8) {
                copyToBuf(&relay.name, fields[1]);
                var decoded: abi.Buf = undefined;
                if_buf_init(&decoded);
                defer if_buf_free(&decoded);
                if (base64Decode(&decoded, fields[2]) and decoded.len == 20) {
                    _ = c.memcpy(&relay.identity, decoded.data.?, 20);
                    identity_ok = true;
                }
                copyToBuf(&relay.ip, fields[5]);
                const orport = parseParamValue(fields[6]);
                const dirport = parseParamValue(fields[7]);
                if (orport == null or dirport == null or orport.? < 1 or orport.? > 65535 or dirport.? < 0 or dirport.? > 65535) {
                    identity_ok = false;
                } else {
                    relay.orport = @intCast(orport.?);
                    relay.dirport = @intCast(dirport.?);
                }
            }
            if (identity_ok) {
                cons.relay_len += 1;
                current = relay;
            } else {
                current = null;
            }
        } else if (current != null and startsCi(line, "s ")) {
            var fields: [16][]const u8 = undefined;
            const n = splitFields(line, &fields);
            var i: usize = 1;
            while (i < n) : (i += 1) {
                if (eq(fields[i], "Guard")) current.?.flags |= FLAG_GUARD;
                if (eq(fields[i], "Exit")) current.?.flags |= FLAG_EXIT;
                if (eq(fields[i], "Fast")) current.?.flags |= FLAG_FAST;
                if (eq(fields[i], "Stable")) current.?.flags |= FLAG_STABLE;
                if (eq(fields[i], "Running")) current.?.flags |= FLAG_RUNNING;
                if (eq(fields[i], "Valid")) current.?.flags |= FLAG_VALID;
                if (eq(fields[i], "HSDir")) current.?.flags |= FLAG_HSDIR;
                if (eq(fields[i], "V2Dir")) current.?.flags |= FLAG_V2DIR;
                if (eq(fields[i], "BadExit")) current.?.flags |= FLAG_BAD_EXIT;
            }
        } else if (current != null and startsCi(line, "w ")) {
            if (indexOf(line, "Bandwidth=")) |at| {
                var tok = line[at + 10 ..];
                if (indexOf(tok, " ")) |sp| tok = tok[0..sp];
                if (indexOf(tok, "\t")) |sp| tok = tok[0..sp];
                current.?.bandwidth = if (parseParamValue(tok)) |bw| @min(bw, 100000000) else 0;
            }
        } else if (current != null and startsCi(line, "m ")) {
            var fields: [16][]const u8 = undefined;
            const n = splitFields(line, &fields);
            if (n >= 2) copyToBuf(&current.?.microdesc_hash, fields[1]);
        }
    }
    if (cons.relay_len == 0) {
        freeConsensus(cons);
        return null;
    }
    return cons;
}
const pinned_authorities = [_][]const u8{
    "F533C81CEF0BC0267857C99B2F471ADF249FA232",
    "2F3DF9CA0E5D36F2685A2DA67184EB8DCB8CBA8C",
    "E8A9C45EDE6D711294FADF8E7951F4DE6CA56B58",
    "ED03BB616EB2F60BEC80151114BB25CEF515B226",
    "0232AF901C31A04EE9848595AF9BB7620D4C5B2E",
    "49015F787433103580E3B66A1707A00E60F2D15B",
    "70849B868D606BAECFB6128C5E3D782029AA394F",
    "23D15D965BC35114467363C165C4F724B64B4F66",
    "E30CF7B3DFA63FBDC5FC9E46EC75C543AB6D7403",
};
fn hexDecodeFixed(s: []const u8, out: [*]u8, out_len: usize) bool {
    if (s.len != out_len * 2) return false;
    var i: usize = 0;
    while (i < out_len) : (i += 1) {
        const hi = hexDigitValue(s[i * 2]) orelse return false;
        const lo = hexDigitValue(s[i * 2 + 1]) orelse return false;
        out[i] = @intCast(hi * 16 + lo);
    }
    return true;
}
fn extractPemBlock(text: []const u8, label: []const u8, out: *abi.Buf) bool {
    var begin_buf: [96]u8 = undefined;
    const begin = std.fmt.bufPrint(&begin_buf, "-----BEGIN {s}-----", .{label}) catch return false;
    var end_buf: [96]u8 = undefined;
    const end_marker = std.fmt.bufPrint(&end_buf, "-----END {s}-----", .{label}) catch return false;
    const start = indexOf(text, begin) orelse return false;
    const content_start = start + begin.len;
    const end_rel = indexOf(text[content_start..], end_marker) orelse return false;
    return base64Decode(out, text[content_start .. content_start + end_rel]);
}
const DerNodeLite = struct { tag: u8, content: []const u8, full: []const u8 };
fn derReadLite(data: []const u8, pos: *usize) ?DerNodeLite {
    if (pos.* + 2 > data.len) return null;
    const start = pos.*;
    const tag = data[pos.*];
    pos.* += 1;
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
    const node = DerNodeLite{ .tag = tag, .content = data[pos.* .. pos.* + len], .full = data[start .. pos.* + len] };
    pos.* += len;
    return node;
}
const RsaPub = struct { n: []const u8, e: []const u8 };
fn parseRsaPubDer(der: []const u8) ?RsaPub {
    var pos: usize = 0;
    const seq = derReadLite(der, &pos) orelse return null;
    if (seq.tag != 0x30) return null;
    var inner_pos: usize = 0;
    const first = derReadLite(seq.content, &inner_pos) orelse return null;
    if (first.tag == 0x30) {
        const bits = derReadLite(seq.content, &inner_pos) orelse return null;
        if (bits.tag != 0x03 or bits.content.len < 1 or bits.content[0] != 0) return null;
        return parseRsaPubDer(bits.content[1..]);
    }
    if (first.tag != 0x02) return null;
    const second = derReadLite(seq.content, &inner_pos) orelse return null;
    if (second.tag != 0x02) return null;
    var n = first.content;
    var e = second.content;
    while (n.len > 1 and n[0] == 0) n = n[1..];
    while (e.len > 1 and e[0] == 0) e = e[1..];
    if (n.len == 0 or e.len == 0) return null;
    return .{ .n = n, .e = e };
}
fn rsaPkcs1Der(der: []const u8) []const u8 {
    var pos: usize = 0;
    const seq = derReadLite(der, &pos) orelse return der;
    if (seq.tag != 0x30) return der;
    var inner_pos: usize = 0;
    const first = derReadLite(seq.content, &inner_pos) orelse return der;
    if (first.tag != 0x30) return der;
    const bits = derReadLite(seq.content, &inner_pos) orelse return der;
    if (bits.tag != 0x03 or bits.content.len < 1 or bits.content[0] != 0) return der;
    return bits.content[1..];
}
fn verifyRsaDigestInfo(key: RsaPub, alg: i32, digest: []const u8, signature: []const u8) bool {
    const prefix: []const u8 = switch (alg) {
        0 => "\x30\x31\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x01\x05\x00\x04\x20",
        1 => "\x30\x41\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x02\x05\x00\x04\x30",
        2 => "\x30\x51\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x03\x05\x00\x04\x40",
        3 => "\x30\x21\x30\x09\x06\x05\x2b\x0e\x03\x02\x1a\x05\x00\x04\x14",
        else => return false,
    };
    const digest_len: usize = switch (alg) {
        0 => 32,
        1 => 48,
        2 => 64,
        else => 20,
    };
    if (digest.len != digest_len or signature.len != key.n.len or key.n.len > 1024 or key.n.len < digest_len + 11) return false;
    var em: [1024]u8 = undefined;
    if (!crypto.rsaPublicOp(key.n.ptr, key.n.len, key.e.ptr, key.e.len, signature.ptr, signature.len, &em)) return false;
    if (em[0] != 0 or em[1] != 1) return false;
    var sep: usize = 2;
    while (sep < key.n.len and em[sep] == 0xFF) sep += 1;
    if (sep < 10 or sep >= key.n.len or em[sep] != 0) return false;
    const tail = em[sep + 1 .. key.n.len];
    if (tail.len == digest.len) return eq(tail, digest);
    if (tail.len != prefix.len + digest.len) return false;
    if (!eq(tail[0..prefix.len], prefix)) return false;
    return eq(tail[prefix.len..], digest);
}
const AuthorityKey = struct {
    fingerprint: [20]u8,
    signing_digest: [20]u8,
    signing_key: RsaPub,
};
fn parseAuthorityKeysAt(text: []const u8, keys: *[32]AuthorityKey, bufs: *[96]abi.Buf, buf_count: *usize, now_unix: i64) usize {
    var count: usize = 0;
    var search: usize = 0;
    while (count < 32) {
        const rel = indexOf(text[search..], "dir-key-certificate-version") orelse break;
        const cert_start = search + rel;
        const next_rel = indexOf(text[cert_start + 27 ..], "dir-key-certificate-version");
        const cert_end = if (next_rel) |nr| cert_start + 27 + nr else text.len;
        const cert = text[cert_start..cert_end];
        search = cert_end;
        var fingerprint: [20]u8 = undefined;
        var have_fp = false;
        var expires: i64 = 0;
        var published: i64 = 0;
        var pos: usize = 0;
        while (pos < cert.len) {
            var end = pos;
            while (end < cert.len and cert[end] != '\n') end += 1;
            const line = trim(cert[pos..end]);
            pos = end + 1;
            if (startsCi(line, "fingerprint ")) {
                var hex_buf: [40]u8 = undefined;
                var hex_len: usize = 0;
                for (line[12..]) |ch| {
                    if (ch == ' ' or ch == '\t') continue;
                    if (hex_len >= hex_buf.len) {
                        hex_len = hex_buf.len + 1;
                        break;
                    }
                    hex_buf[hex_len] = ch;
                    hex_len += 1;
                }
                if (hex_len == hex_buf.len) have_fp = hexDecodeFixed(&hex_buf, &fingerprint, 20);
            } else if (startsCi(line, "dir-key-expires ")) {
                expires = parseDateTime(line[16..]);
            } else if (startsCi(line, "dir-key-published ")) {
                published = parseDateTime(line[18..]);
            }
        }
        if (!have_fp) continue;
        if (expires == 0 or expires <= now_unix) continue;
        if (published != 0 and published > now_unix + 86400) continue;
        if (buf_count.* + 3 > 96) break;
        const identity_buf = &bufs[buf_count.*];
        if_buf_init(identity_buf);
        buf_count.* += 1;
        const signing_buf = &bufs[buf_count.*];
        if_buf_init(signing_buf);
        buf_count.* += 1;
        const cert_sig_buf = &bufs[buf_count.*];
        if_buf_init(cert_sig_buf);
        buf_count.* += 1;
        if (!extractPemBlock(cert, "RSA PUBLIC KEY", identity_buf)) {
            if (!extractPemBlock(cert, "PUBLIC KEY", identity_buf)) continue;
        }
        const identity_der: []const u8 = if (identity_buf.data) |d| d[0..identity_buf.len] else "";
        var identity_digest: [20]u8 = undefined;
        const identity_pkcs1 = rsaPkcs1Der(identity_der);
        crypto.sha1(identity_pkcs1.ptr, identity_pkcs1.len, &identity_digest);
        if (c.memcmp(&identity_digest, &fingerprint, 20) != 0) continue;
        const identity_key = parseRsaPubDer(identity_der) orelse continue;
        const signing_at = indexOf(cert, "dir-signing-key") orelse continue;
        if (!extractPemBlock(cert[signing_at..], "RSA PUBLIC KEY", signing_buf)) {
            if (!extractPemBlock(cert[signing_at..], "PUBLIC KEY", signing_buf)) continue;
        }
        const signing_der: []const u8 = if (signing_buf.data) |d| d[0..signing_buf.len] else "";
        const signing_key = parseRsaPubDer(signing_der) orelse continue;
        const cert_line_at = indexOf(cert, "dir-key-certification") orelse continue;
        if (!extractPemBlock(cert[cert_line_at..], "SIGNATURE", cert_sig_buf)) continue;
        const cert_sig: []const u8 = if (cert_sig_buf.data) |d| d[0..cert_sig_buf.len] else "";
        var msg: abi.Buf = undefined;
        if_buf_init(&msg);
        defer if_buf_free(&msg);
        _ = bufStr(&msg, cert[0..cert_line_at]);
        _ = bufStr(&msg, "dir-key-certification\n");
        const msg_s: []const u8 = if (msg.data) |d| d[0..msg.len] else "";
        var digest1: [20]u8 = undefined;
        crypto.sha1(msg_s.ptr, msg_s.len, &digest1);
        var bound = verifyRsaDigestInfo(identity_key, 3, &digest1, cert_sig);
        if (!bound) {
            var digest256: [32]u8 = undefined;
            crypto.hashOnce(crypto.HASH_SHA256, msg_s.ptr, msg_s.len, &digest256);
            bound = verifyRsaDigestInfo(identity_key, 0, &digest256, cert_sig);
        }
        if (!bound) continue;
        var signing_digest: [20]u8 = undefined;
        const signing_pkcs1 = rsaPkcs1Der(signing_der);
        crypto.sha1(signing_pkcs1.ptr, signing_pkcs1.len, &signing_digest);
        keys[count] = .{ .fingerprint = fingerprint, .signing_digest = signing_digest, .signing_key = signing_key };
        count += 1;
    }
    return count;
}
var consensus_sig_no_key: usize = 0;
var consensus_sig_bad: usize = 0;
var consensus_sig_unpinned: usize = 0;
fn verifyConsensusSignaturesAt(text: []const u8, keys_text: []const u8, pinned: []const []const u8, out_total: *usize, out_keys: *usize, now_unix: i64, check_freshness: bool) usize {
    if (!spinLockDeadline(&consensus_sig_lock, 30000)) {
        out_total.* = 0;
        out_keys.* = 0;
        return 0;
    }
    defer spinUnlock(&consensus_sig_lock);
    return verifyConsensusSignaturesAtLocked(text, keys_text, pinned, out_total, out_keys, now_unix, check_freshness);
}
fn verifyConsensusSignaturesAtLocked(text: []const u8, keys_text: []const u8, pinned: []const []const u8, out_total: *usize, out_keys: *usize, now_unix: i64, check_freshness: bool) usize {
    out_keys.* = 0;
    if (check_freshness) {
        var valid_after: i64 = 0;
        var valid_until: i64 = 0;
        var pos0: usize = 0;
        while (pos0 < text.len) {
            var end0 = pos0;
            while (end0 < text.len and text[end0] != '\n') end0 += 1;
            const line0 = trim(text[pos0..end0]);
            pos0 = end0 + 1;
            if (startsCi(line0, "valid-after ")) valid_after = parseDateTime(line0[12..]);
            if (startsCi(line0, "valid-until ")) valid_until = parseDateTime(line0[12..]);
            if (startsCi(line0, "directory-signature")) break;
        }
        if (valid_after == 0 or valid_until == 0) {
            out_total.* = 0;
            return 0;
        }
        if (valid_after > now_unix + 3 * 3600 or now_unix > valid_until + 3 * 3600) {
            out_total.* = 0;
            return 0;
        }
    }
    out_total.* = 0;
    consensus_sig_no_key = 0;
    consensus_sig_bad = 0;
    consensus_sig_unpinned = 0;
    var keys: [32]AuthorityKey = undefined;
    var bufs: [96]abi.Buf = undefined;
    var buf_count: usize = 0;
    defer {
        var bi: usize = 0;
        while (bi < buf_count) : (bi += 1) if_buf_free(&bufs[bi]);
    }
    const key_count = parseAuthorityKeysAt(keys_text, &keys, &bufs, &buf_count, now_unix);
    out_keys.* = key_count;
    const first_sig_at = indexOf(text, "\ndirectory-signature ") orelse return 0;
    const signed_prefix_end = first_sig_at + 1;
    var valid: usize = 0;
    var counted: [32]bool = @splat(false);
    var pos: usize = signed_prefix_end;
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        const line = trim(text[pos..end]);
        const line_start = pos;
        pos = end + 1;
        if (!startsCi(line, "directory-signature")) continue;
        out_total.* += 1;
        var fields: [16][]const u8 = undefined;
        const n = splitFields(line, &fields);
        var alg: i32 = 3;
        var identity_hex: []const u8 = "";
        var signing_hex: []const u8 = "";
        if (n >= 4) {
            if (ciEq(fields[1], "sha256")) alg = 0;
            identity_hex = fields[2];
            signing_hex = fields[3];
        } else if (n == 3) {
            identity_hex = fields[1];
            signing_hex = fields[2];
        } else continue;
        var pinned_ok = false;
        for (pinned) |pin| {
            if (ciEq(pin, identity_hex)) pinned_ok = true;
        }
        if (!pinned_ok) {
            consensus_sig_unpinned += 1;
            continue;
        }
        var identity: [20]u8 = undefined;
        var signing_digest: [20]u8 = undefined;
        if (!hexDecodeFixed(identity_hex, &identity, 20)) continue;
        if (!hexDecodeFixed(signing_hex, &signing_digest, 20)) continue;
        var sig_buf: abi.Buf = undefined;
        if_buf_init(&sig_buf);
        defer if_buf_free(&sig_buf);
        if (!extractPemBlock(text[line_start..], "SIGNATURE", &sig_buf)) continue;
        const signature: []const u8 = if (sig_buf.data) |d| d[0..sig_buf.len] else "";
        var matched = false;
        var sig_ok = false;
        var ki: usize = 0;
        while (ki < key_count) : (ki += 1) {
            if (c.memcmp(&keys[ki].fingerprint, &identity, 20) != 0) continue;
            if (c.memcmp(&keys[ki].signing_digest, &signing_digest, 20) != 0) continue;
            matched = true;
            if (counted[ki]) {
                sig_ok = true;
                continue;
            }
            var msg: abi.Buf = undefined;
            if_buf_init(&msg);
            defer if_buf_free(&msg);
            _ = bufStr(&msg, text[0..signed_prefix_end]);
            _ = bufStr(&msg, "directory-signature ");
            const msg_s: []const u8 = if (msg.data) |d| d[0..msg.len] else "";
            var digest: [32]u8 = undefined;
            const digest_len: usize = if (alg == 3) blk: {
                crypto.sha1(msg_s.ptr, msg_s.len, &digest);
                break :blk 20;
            } else blk: {
                crypto.hashOnce(crypto.HASH_SHA256, msg_s.ptr, msg_s.len, &digest);
                break :blk 32;
            };
            var verified = verifyRsaDigestInfo(keys[ki].signing_key, alg, digest[0..digest_len], signature);
            if (!verified and alg == 0) {
                var msg2: abi.Buf = undefined;
                if_buf_init(&msg2);
                defer if_buf_free(&msg2);
                _ = bufStr(&msg2, text[0..signed_prefix_end]);
                _ = bufStr(&msg2, "directory-signature sha256 ");
                const msg2_s: []const u8 = if (msg2.data) |d| d[0..msg2.len] else "";
                var digest2: [32]u8 = undefined;
                crypto.hashOnce(crypto.HASH_SHA256, msg2_s.ptr, msg2_s.len, &digest2);
                verified = verifyRsaDigestInfo(keys[ki].signing_key, alg, &digest2, signature);
            }
            if (verified) {
                counted[ki] = true;
                sig_ok = true;
                valid += 1;
            }
        }
        if (!matched) {
            consensus_sig_no_key += 1;
        } else if (!sig_ok) {
            consensus_sig_bad += 1;
        }
    }
    return valid;
}
export fn if_tor_verify_consensus_text(text: ?[*]const u8, text_len: usize, keys_text: ?[*]const u8, keys_len: usize, pinned_csv: ?[*:0]const u8, out_valid: ?*usize, out_total: ?*usize) callconv(.c) c_int {
    const text_s = (text orelse return abi.ERR_INVALID)[0..text_len];
    const keys_s = (keys_text orelse return abi.ERR_INVALID)[0..keys_len];
    var pinned: [16][]const u8 = undefined;
    var pinned_count: usize = 0;
    var rest = abi.sliceZ(pinned_csv);
    while (rest.len > 0 and pinned_count < 16) {
        var entry = rest;
        if (indexOf(rest, ",")) |comma| {
            entry = rest[0..comma];
            rest = rest[comma + 1 ..];
        } else rest = "";
        entry = trim(entry);
        if (entry.len > 0) {
            pinned[pinned_count] = entry;
            pinned_count += 1;
        }
    }
    var total: usize = 0;
    var key_count: usize = 0;
    const valid = verifyConsensusSignaturesAt(text_s, keys_s, pinned[0..pinned_count], &total, &key_count, time(null), false);
    if (out_valid) |p| p.* = valid;
    if (out_total) |p| p.* = total;
    return abi.OK;
}
export fn if_tor_verify_consensus_text_at(text: ?[*]const u8, text_len: usize, keys_text: ?[*]const u8, keys_len: usize, pinned_csv: ?[*:0]const u8, now_unix: i64, out_valid: ?*usize, out_total: ?*usize) callconv(.c) c_int {
    const text_s = (text orelse return abi.ERR_INVALID)[0..text_len];
    const keys_s = (keys_text orelse return abi.ERR_INVALID)[0..keys_len];
    var pinned: [16][]const u8 = undefined;
    var pinned_count: usize = 0;
    var rest = abi.sliceZ(pinned_csv);
    while (rest.len > 0 and pinned_count < 16) {
        var entry = rest;
        if (indexOf(rest, ",")) |comma| {
            entry = rest[0..comma];
            rest = rest[comma + 1 ..];
        } else rest = "";
        entry = trim(entry);
        if (entry.len > 0) {
            pinned[pinned_count] = entry;
            pinned_count += 1;
        }
    }
    var total: usize = 0;
    var key_count: usize = 0;
    const valid = verifyConsensusSignaturesAt(text_s, keys_s, pinned[0..pinned_count], &total, &key_count, now_unix, true);
    if (out_valid) |p| p.* = valid;
    if (out_total) |p| p.* = total;
    return abi.OK;
}
fn getConsensus(err: ?[*]u8, errcap: usize) ?*Consensus {
    const now = time(null);
    var waited_ms: i64 = 0;
    while (true) {
        if (!spinLockDeadline(&consensus_lock, 5000)) {
            if (waited_ms >= 90000) {
                abi.setErr(err, errcap, "consensus lock timeout");
                return null;
            }
            _ = usleep(20000);
            waited_ms += 5020;
            continue;
        }
        if (cached_consensus) |cons| {
            const refresh_at = if (cons.fresh_until != 0) cons.fresh_until else cons.valid_until - 300;
            if (cons.valid_until != 0 and now < refresh_at) {
                _ = @atomicRmw(i32, &cons.refs, .Add, 1, .acq_rel);
                publishConsensusParams(cons);
                spinUnlock(&consensus_lock);
                return cons;
            }
        }
        if (@atomicLoad(i32, &consensus_fetching, .acquire) == 0 and waited_ms == 0 and @atomicLoad(i64, &consensus_last_fail_ms, .acquire) != 0 and nowMs() - @atomicLoad(i64, &consensus_last_fail_ms, .acquire) < 30000) {
            spinUnlock(&consensus_lock);
            abi.setErr(err, errcap, "consensus fetch recently failed");
            return null;
        }
        if (@atomicLoad(i32, &consensus_fetching, .acquire) == 0) {
            @atomicStore(i32, &consensus_fetching, 1, .release);
            var dropped: ?*Consensus = null;
            if (cached_consensus) |cons| {
                cached_consensus = null;
                if (@atomicRmw(i32, &cons.refs, .Sub, 1, .acq_rel) == 1) dropped = cons;
            }
            spinUnlock(&consensus_lock);
            if (dropped) |cons| freeConsensus(cons);
            break;
        }
        spinUnlock(&consensus_lock);
        if (waited_ms >= 90000) {
            abi.setErr(err, errcap, "consensus fetch already in progress");
            return null;
        }
        _ = usleep(20000);
        waited_ms += 20;
    }
    defer @atomicStore(i32, &consensus_fetching, 0, .release);
    @atomicStore(i64, &consensus_last_fail_ms, nowMs(), .release);
    var body: abi.Buf = undefined;
    if_buf_init(&body);
    defer if_buf_free(&body);
    const rc = dirFetch("/tor/status-vote/current/consensus-microdesc", &body, err, errcap);
    if (rc != abi.OK) return null;
    const text: []const u8 = if (body.data) |d| d[0..body.len] else "";
    const cons = parseConsensus(text) orelse {
        abi.setErr(err, errcap, "consensus parse failed");
        return null;
    };
    if (cons.valid_after != 0 and cons.valid_after > now + 3 * 3600) {
        freeConsensus(cons);
        abi.setErr(err, errcap, "consensus valid-after is in the future");
        return null;
    }
    if (cons.valid_until == 0) {
        freeConsensus(cons);
        abi.setErr(err, errcap, "consensus missing valid-until");
        return null;
    }
    if (cons.params_bad) {
        freeConsensus(cons);
        abi.setErr(err, errcap, "consensus params malformed");
        return null;
    }
    if (now > cons.valid_until + 3 * 3600) {
        freeConsensus(cons);
        abi.setErr(err, errcap, "consensus is expired");
        return null;
    }
    var keys_path: abi.Buf = undefined;
    if_buf_init(&keys_path);
    defer if_buf_free(&keys_path);
    _ = if_buf_append_str(&keys_path, "/tor/keys/fp/");
    for (pinned_authorities, 0..) |pin, pi| {
        if (pi > 0) _ = if_buf_append_char(&keys_path, '+');
        _ = bufStr(&keys_path, pin);
    }
    _ = if_buf_append_char(&keys_path, 0);
    var keys_body: abi.Buf = undefined;
    if_buf_init(&keys_body);
    defer if_buf_free(&keys_body);
    const krc = dirFetch(abi.sliceZ(@ptrCast(keys_path.data.?)), &keys_body, err, errcap);
    if (krc != abi.OK) {
        freeConsensus(cons);
        abi.setErr(err, errcap, "authority key fetch failed");
        return null;
    }
    const keys_text: []const u8 = if (keys_body.data) |d| d[0..keys_body.len] else "";
    var total: usize = 0;
    var key_count: usize = 0;
    const valid = verifyConsensusSignaturesAt(text, keys_text, &pinned_authorities, &total, &key_count, now, true);
    cons.sig_valid_count = valid;
    cons.sig_total = total;
    cons.sig_no_key = consensus_sig_no_key;
    cons.sig_bad = consensus_sig_bad;
    cons.sig_unpinned = consensus_sig_unpinned;
    cons.sig_keys = key_count;
    if (valid * 2 <= pinned_authorities.len) {
        var msg: [128]u8 = undefined;
        _ = c.snprintf(&msg, msg.len, "consensus signature verification failed valid=%zu total=%zu keys=%zu keys_bytes=%zu", valid, total, key_count, keys_body.len);
        freeConsensus(cons);
        abi.setErr(err, errcap, @ptrCast(&msg));
        return null;
    }
    if (!spinLockDeadline(&consensus_lock, 10000)) {
        freeConsensus(cons);
        abi.setErr(err, errcap, "consensus lock timeout");
        return null;
    }
    var dropped_existing: ?*Consensus = null;
    if (cached_consensus) |existing| {
        const refresh_at = if (existing.fresh_until != 0) existing.fresh_until else existing.valid_until - 300;
        if (existing.valid_until != 0 and time(null) < refresh_at) {
            _ = @atomicRmw(i32, &existing.refs, .Add, 1, .acq_rel);
            publishConsensusParams(existing);
            spinUnlock(&consensus_lock);
            freeConsensus(cons);
            return existing;
        }
        cached_consensus = null;
        if (@atomicRmw(i32, &existing.refs, .Sub, 1, .acq_rel) == 1) dropped_existing = existing;
    }
    @atomicStore(i32, &cons.refs, 2, .release);
    cached_consensus = cons;
    publishConsensusParams(cons);
    @atomicStore(i64, &consensus_last_fail_ms, 0, .release);
    spinUnlock(&consensus_lock);
    if (dropped_existing) |existing| freeConsensus(existing);
    return cons;
}
export fn if_tor_consensus_info(out_json: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const cons = getConsensus(err, errcap) orelse return abi.ERR_NETWORK;
    defer releaseConsensus(cons);
    var guards: usize = 0;
    var exits: usize = 0;
    var hsdirs: usize = 0;
    var i: usize = 0;
    while (i < cons.relay_len) : (i += 1) {
        const flags = cons.relays.?[i].flags;
        if (flags & FLAG_GUARD != 0) guards += 1;
        if (flags & FLAG_EXIT != 0) exits += 1;
        if (flags & FLAG_HSDIR != 0) hsdirs += 1;
    }
    return if_buf_appendf(out, "{\"relays\":%zu,\"guards\":%zu,\"exits\":%zu,\"hsdirs\":%zu,\"validAfter\":%lld,\"freshUntil\":%lld,\"validUntil\":%lld,\"hasSharedRand\":%s,\"signaturesValid\":%zu,\"signaturesTotal\":%zu,\"signaturesNoKey\":%zu,\"signaturesBad\":%zu,\"signaturesUnpinned\":%zu,\"authorityKeys\":%zu,\"circWindow\":%d,\"sendmeEmitMin\":%d,\"sendmeAcceptMin\":%d}", cons.relay_len, guards, exits, hsdirs, @as(c_longlong, cons.valid_after), @as(c_longlong, cons.fresh_until), @as(c_longlong, cons.valid_until), @as([*:0]const u8, if (cons.has_shared_rand) "true" else "false"), cons.sig_valid_count, cons.sig_total, cons.sig_no_key, cons.sig_bad, cons.sig_unpinned, cons.sig_keys, cons.circ_window, cons.sendme_emit_min, cons.sendme_accept_min);
}
fn microdescHashMatches(hash_b64: []const u8, text: []const u8) bool {
    var decoded: abi.Buf = undefined;
    if_buf_init(&decoded);
    defer if_buf_free(&decoded);
    if (!base64Decode(&decoded, hash_b64) or decoded.len != 32) return false;
    var digest: [32]u8 = undefined;
    crypto.hashOnce(crypto.HASH_SHA256, text.ptr, text.len, &digest);
    return c.memcmp(&digest, decoded.data.?, 32) == 0;
}
fn fetchMicrodesc(relay: *Relay, err: ?[*]u8, errcap: usize) c_int {
    if (@atomicLoad(bool, &relay.has_ntor, .acquire)) return abi.OK;
    {
        const wait_start = nowMs();
        while (@cmpxchgWeak(u32, &relay.microdesc_lock, 0, 1, .acquire, .monotonic) != null) {
            if (@atomicLoad(bool, &relay.has_ntor, .acquire)) return abi.OK;
            if (nowMs() - wait_start > 140000) {
                abi.setErr(err, errcap, "microdescriptor lock timeout");
                return abi.ERR_NETWORK;
            }
            _ = usleep(1000);
        }
    }
    defer spinUnlock(&relay.microdesc_lock);
    if (@atomicLoad(bool, &relay.has_ntor, .acquire)) return abi.OK;
    const hash = abi.sliceZ(@ptrCast(&relay.microdesc_hash));
    if (hash.len == 0) return abi.ERR_NOT_FOUND;
    var path: abi.Buf = undefined;
    if_buf_init(&path);
    defer if_buf_free(&path);
    var rc = if_buf_append_str(&path, "/tor/micro/d/");
    if (rc == abi.OK) rc = bufStr(&path, hash);
    if (rc != abi.OK) return rc;
    _ = if_buf_append_char(&path, 0);
    var body: abi.Buf = undefined;
    if_buf_init(&body);
    defer if_buf_free(&body);
    rc = dirFetch(abi.sliceZ(@ptrCast(path.data.?)), &body, err, errcap);
    if (rc != abi.OK) return rc;
    const text: []const u8 = if (body.data) |d| d[0..body.len] else "";
    if (!microdescHashMatches(hash, text)) {
        abi.setErr(err, errcap, "microdescriptor hash mismatch");
        return abi.ERR_NETWORK;
    }
    return parseMicrodesc(relay, text);
}
fn parseMicrodesc(relay: *Relay, text: []const u8) c_int {
    relay.has_ed = false;
    relay.has_exit_policy = false;
    relay.exit_accept_len = 0;
    relay.exit_reject_len = 0;
    relay.exit_reject_all = false;
    var saw_ntor = false;
    var p_lines: usize = 0;
    var pos: usize = 0;
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        const line = trim(text[pos..end]);
        pos = end + 1;
        if (startsCi(line, "ntor-onion-key ")) {
            var decoded: abi.Buf = undefined;
            if_buf_init(&decoded);
            defer if_buf_free(&decoded);
            if (!base64Decode(&decoded, trim(line[15..])) or decoded.len != 32) return abi.ERR_PARSE;
            if (saw_ntor and c.memcmp(&relay.ntor_key, decoded.data.?, 32) != 0) return abi.ERR_PARSE;
            _ = c.memcpy(&relay.ntor_key, decoded.data.?, 32);
            saw_ntor = true;
        } else if (startsCi(line, "id ed25519 ")) {
            var decoded: abi.Buf = undefined;
            if_buf_init(&decoded);
            defer if_buf_free(&decoded);
            if (!base64Decode(&decoded, trim(line[11..])) or decoded.len != 32) return abi.ERR_PARSE;
            if (relay.has_ed and c.memcmp(&relay.ed25519_id, decoded.data.?, 32) != 0) return abi.ERR_PARSE;
            _ = c.memcpy(&relay.ed25519_id, decoded.data.?, 32);
            relay.has_ed = true;
        } else if (startsCi(line, "p ")) {
            p_lines += 1;
            relay.has_exit_policy = true;
            if (p_lines > 1) {
                relay.exit_reject_all = true;
                return abi.ERR_PARSE;
            }
            var fields: [16][]const u8 = undefined;
            const n = splitFields(line, &fields);
            if (n != 3) {
                relay.exit_reject_all = true;
            } else if (eq(fields[1], "accept")) {
                if (!parsePortList(&relay.exit_accept, &relay.exit_accept_len, fields[2])) relay.exit_reject_all = true;
            } else if (eq(fields[1], "reject")) {
                if (eq(fields[2], "1-65535") or eq(fields[2], "*")) {
                    relay.exit_reject_all = true;
                } else if (!parsePortList(&relay.exit_reject, &relay.exit_reject_len, fields[2])) {
                    relay.exit_reject_all = true;
                }
            } else {
                relay.exit_reject_all = true;
            }
        }
    }
    if (saw_ntor) @atomicStore(bool, &relay.has_ntor, true, .release);
    return if (saw_ntor) abi.OK else abi.ERR_PARSE;
}
fn parsePortList(ranges: *[32]PortRange, len: *usize, list: []const u8) bool {
    if (list.len == 0) return false;
    var rest = list;
    while (rest.len > 0) {
        if (len.* >= 32) return false;
        var item = rest;
        if (indexOf(rest, ",")) |comma| {
            item = rest[0..comma];
            rest = rest[comma + 1 ..];
        } else rest = "";
        for (item) |ch| {
            if (!((ch >= '0' and ch <= '9') or ch == '-' or ch == '*')) return false;
        }
        if (eq(item, "*")) {
            ranges[len.*] = .{ .lo = 1, .hi = 65535 };
            len.* += 1;
        } else if (indexOf(item, "-")) |dash| {
            const lo64 = parseIntSlice(item[0..dash]);
            const hi64 = parseIntSlice(item[dash + 1 ..]);
            if (lo64 < 1 or hi64 > 65535 or hi64 < lo64) return false;
            const lo: c_int = @intCast(lo64);
            const hi: c_int = @intCast(hi64);
            ranges[len.*] = .{ .lo = lo, .hi = hi };
            len.* += 1;
        } else {
            const p64 = parseIntSlice(item);
            if (p64 < 1 or p64 > 65535) return false;
            const p: c_int = @intCast(p64);
            ranges[len.*] = .{ .lo = p, .hi = p };
            len.* += 1;
        }
    }
    return true;
}
fn exitAccepts(relay: *Relay, port: c_int) bool {
    if (port < 1 or port > 65535) return false;
    if (!relay.has_exit_policy) return false;
    if (relay.exit_reject_all) return false;
    var i: usize = 0;
    while (i < relay.exit_reject_len) : (i += 1) {
        if (port >= relay.exit_reject[i].lo and port <= relay.exit_reject[i].hi) return false;
    }
    if (relay.exit_accept_len == 0) return true;
    i = 0;
    while (i < relay.exit_accept_len) : (i += 1) {
        if (port >= relay.exit_accept[i].lo and port <= relay.exit_accept[i].hi) return true;
    }
    return false;
}
fn randomBelow(n: u64) ?u64 {
    if (n == 0) return null;
    var bytes: [8]u8 = undefined;
    if (!crypto.randomBytes(&bytes, 8)) return null;
    var v: u64 = 0;
    for (bytes) |b| v = (v << 8) | b;
    return v % n;
}
fn sameSlash16(a: *Relay, b: *Relay) bool {
    const a_ip = abi.sliceZ(@ptrCast(&a.ip));
    const b_ip = abi.sliceZ(@ptrCast(&b.ip));
    var a_dots: usize = 0;
    var a_end: usize = 0;
    for (a_ip, 0..) |ch, i| {
        if (ch == '.') {
            a_dots += 1;
            if (a_dots == 2) a_end = i;
        }
    }
    var b_dots: usize = 0;
    var b_end: usize = 0;
    for (b_ip, 0..) |ch, i| {
        if (ch == '.') {
            b_dots += 1;
            if (b_dots == 2) b_end = i;
        }
    }
    if (a_end == 0 or b_end == 0) return false;
    return eq(a_ip[0..a_end], b_ip[0..b_end]);
}
fn slash16Prefix(ip: []const u8) []const u8 {
    var dots: usize = 0;
    for (ip, 0..) |ch, i| {
        if (ch == '.') {
            dots += 1;
            if (dots == 2) return ip[0..i];
        }
    }
    return "";
}
fn selectRelay(cons: *Consensus, need_flags: u32, exclude: []const ?*Relay) ?*Relay {
    var ex_prefix: [16][]const u8 = @splat("");
    var ex_count: usize = 0;
    for (exclude) |ex| {
        if (ex_count >= 16) break;
        if (ex) |e| ex_prefix[ex_count] = slash16Prefix(abi.sliceZ(@ptrCast(&e.ip)));
        ex_count += 1;
    }
    var total: u64 = 0;
    var i: usize = 0;
    while (i < cons.relay_len) : (i += 1) {
        const relay = &cons.relays.?[i];
        if (relay.flags & need_flags != need_flags) continue;
        if (relay.flags & FLAG_RUNNING == 0 or relay.flags & FLAG_VALID == 0) continue;
        if (relay.orport < 1 or relay.orport > 65535) continue;
        var excluded = false;
        const relay_prefix = slash16Prefix(abi.sliceZ(@ptrCast(&relay.ip)));
        for (exclude, 0..) |ex, ex_i| {
            if (ex) |e| {
                if (e == relay or c.memcmp(&e.identity, &relay.identity, 20) == 0) excluded = true;
                if (ex_i < ex_count and ex_prefix[ex_i].len > 0 and relay_prefix.len > 0 and eq(ex_prefix[ex_i], relay_prefix)) excluded = true;
                if (ex_i >= ex_count and sameSlash16(e, relay)) excluded = true;
            }
        }
        if (excluded) continue;
        total += @intCast(@min(@max(relay.bandwidth, 1), 100000000));
    }
    if (total == 0) return null;
    var pick = randomBelow(total) orelse return null;
    i = 0;
    while (i < cons.relay_len) : (i += 1) {
        const relay = &cons.relays.?[i];
        if (relay.flags & need_flags != need_flags) continue;
        if (relay.flags & FLAG_RUNNING == 0 or relay.flags & FLAG_VALID == 0) continue;
        if (relay.orport < 1 or relay.orport > 65535) continue;
        var excluded = false;
        const relay_prefix = slash16Prefix(abi.sliceZ(@ptrCast(&relay.ip)));
        for (exclude, 0..) |ex, ex_i| {
            if (ex) |e| {
                if (e == relay or c.memcmp(&e.identity, &relay.identity, 20) == 0) excluded = true;
                if (ex_i < ex_count and ex_prefix[ex_i].len > 0 and relay_prefix.len > 0 and eq(ex_prefix[ex_i], relay_prefix)) excluded = true;
                if (ex_i >= ex_count and sameSlash16(e, relay)) excluded = true;
            }
        }
        if (excluded) continue;
        const w: u64 = @intCast(@min(@max(relay.bandwidth, 1), 100000000));
        if (pick < w) return relay;
        pick -= w;
    }
    return null;
}

const GuardEntry = struct {
    identity: [20]u8,
    since: i64,
    down_until: i64,
    fail_count: u32,
};
var guard_lock: u32 = 0;
var guard_file_lock: u32 = 0;
var guard_save_pending_text: ?[*]u8 = null;
var guard_save_pending_len: usize = 0;
var guard_save_pending_path: ?[*:0]u8 = null;
var guard_save_pending_delete: bool = false;
var guard_save_seq: u64 = 0;
var guard_save_written_seq: u64 = 0;
var guard_save_dirty: bool = false;
var guard_save_pending_flag: i32 = 0;
var pinned_guards: [3]GuardEntry = undefined;
var pinned_guard_count: usize = 0;
var guard_state_path: ?[*:0]u8 = null;
fn guardStateText(out: *abi.Buf) c_int {
    if (pinned_guard_count == 0) return abi.ERR_NOT_FOUND;
    const hexd = "0123456789abcdef";
    var body: abi.Buf = undefined;
    if_buf_init(&body);
    defer if_buf_free(&body);
    var gi: usize = 0;
    while (gi < pinned_guard_count) : (gi += 1) {
        const entry = &pinned_guards[gi];
        var hex: [41]u8 = @splat(0);
        var i: usize = 0;
        while (i < 20) : (i += 1) {
            hex[i * 2] = hexd[entry.identity[i] >> 4];
            hex[i * 2 + 1] = hexd[entry.identity[i] & 15];
        }
        const rc = if_buf_appendf(&body, "%s %lld %lld %u\n", @as([*:0]const u8, @ptrCast(&hex)), @as(c_longlong, entry.since), @as(c_longlong, entry.down_until), entry.fail_count);
        if (rc != abi.OK) return rc;
    }
    var digest: [32]u8 = undefined;
    crypto.hashOnce(crypto.HASH_SHA256, body.data.?, body.len, &digest);
    var rc = bufStr(out, body.data.?[0..body.len]);
    if (rc != abi.OK) return rc;
    var i: usize = 0;
    while (i < 32) : (i += 1) {
        var pair: [2]u8 = .{ hexd[digest[i] >> 4], hexd[digest[i] & 15] };
        rc = if_buf_append(out, &pair, 2);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_char(out, '\n');
}
fn parseGuardInt(s: []const u8) ?i64 {
    if (s.len == 0 or s.len > 19) return null;
    var v: i64 = 0;
    for (s) |ch| {
        if (ch < '0' or ch > '9') return null;
        if (v > @divTrunc(9000000000000000000 - @as(i64, ch - '0'), 10)) return null;
        v = v * 10 + (ch - '0');
    }
    return v;
}
fn guardStateParse(text: []const u8) c_int {
    if (text.len == 0 or text.len > 8192) return abi.ERR_PARSE;
    var last_nl: ?usize = null;
    var scan: usize = 0;
    while (scan < text.len) : (scan += 1) {
        if (text[scan] == '\n' and scan + 1 < text.len and trim(text[scan + 1 ..]).len > 0) last_nl = scan;
    }
    const body_end = if (last_nl) |nl| nl + 1 else return abi.ERR_PARSE;
    const checksum = trim(text[body_end..]);
    if (checksum.len != 64) return abi.ERR_PARSE;
    var expect: [32]u8 = undefined;
    crypto.hashOnce(crypto.HASH_SHA256, text.ptr, body_end, &expect);
    var given: [32]u8 = undefined;
    if (!hexDecodeFixed(checksum, &given, 32)) return abi.ERR_PARSE;
    if (c.memcmp(&expect, &given, 32) != 0) return abi.ERR_PARSE;
    const now = time(null);
    var entries: [3]GuardEntry = undefined;
    var entry_count: usize = 0;
    var saw_entry = false;
    var pos: usize = 0;
    while (pos < body_end) {
        const nl_rel = indexOf(text[pos..body_end], "\n") orelse break;
        const nl = pos + nl_rel;
        const line = trim(text[pos..nl]);
        pos = nl + 1;
        if (line.len == 0) continue;
        saw_entry = true;
        var fields: [16][]const u8 = undefined;
        const n = splitFields(line, &fields);
        if (n != 2 and n != 4) return abi.ERR_PARSE;
        var identity: [20]u8 = undefined;
        if (!hexDecodeFixed(fields[0], &identity, 20)) return abi.ERR_PARSE;
        const since = parseGuardInt(fields[1]) orelse return abi.ERR_PARSE;
        if (since <= 0 or since > now + 300) return abi.ERR_PARSE;
        var down_until: i64 = 0;
        var fail_count: u32 = 0;
        if (n == 4) {
            down_until = parseGuardInt(fields[2]) orelse return abi.ERR_PARSE;
            const fails = parseGuardInt(fields[3]) orelse return abi.ERR_PARSE;
            if (down_until < 0 or fails < 0 or fails > 1000) return abi.ERR_PARSE;
            if (down_until > now + 630) down_until = now + 630;
            fail_count = @intCast(fails);
        }
        if (now - since >= 60 * 86400) continue;
        var dup = false;
        var di: usize = 0;
        while (di < entry_count) : (di += 1) {
            if (c.memcmp(&entries[di].identity, &identity, 20) == 0) dup = true;
        }
        if (dup) continue;
        if (entry_count >= 3) return abi.ERR_PARSE;
        entries[entry_count] = .{ .identity = identity, .since = since, .down_until = down_until, .fail_count = fail_count };
        entry_count += 1;
    }
    if (entry_count == 0) {
        if (!saw_entry) return abi.ERR_INVALID;
        pinned_guard_count = 0;
        return abi.OK;
    }
    var i: usize = 0;
    while (i < entry_count) : (i += 1) pinned_guards[i] = entries[i];
    pinned_guard_count = entry_count;
    return abi.OK;
}
fn recordGuardResult(identity: *const [20]u8, ok: bool) void {
    if (!spinLockDeadline(&guard_lock, 5000)) return;
    recordGuardResultLocked(identity, ok);
    spinUnlock(&guard_lock);
    flushGuardSave();
}
fn recordGuardResultLocked(identity: *const [20]u8, ok: bool) void {
    var i: usize = 0;
    while (i < pinned_guard_count) : (i += 1) {
        if (c.memcmp(&pinned_guards[i].identity, identity, 20) != 0) continue;
        if (ok) {
            if (pinned_guards[i].fail_count == 0 and pinned_guards[i].down_until == 0) return;
            pinned_guards[i].fail_count = 0;
            pinned_guards[i].down_until = 0;
        } else {
            const now_s = time(null);
            if ((pinned_guards[i].down_until == 0 or pinned_guards[i].down_until < now_s - 21600) and pinned_guards[i].fail_count > 2) pinned_guards[i].fail_count = 2;
            if (pinned_guards[i].fail_count < 1000) pinned_guards[i].fail_count += 1;
            const shift: u5 = @intCast(@min(pinned_guards[i].fail_count - 1, 5));
            var jitter: i64 = 0;
            var jb: [1]u8 = undefined;
            if (crypto.randomBytes(&jb, 1)) jitter = jb[0] % 31;
            const backoff: i64 = @min(@as(i64, 60) << shift, 600) + jitter;
            pinned_guards[i].down_until = now_s + backoff;
        }
        guardQueueSaveLocked();
        return;
    }
}
export fn if_tor_guard_export(out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (!spinLockDeadline(&guard_lock, 5000)) return abi.ERR_IO;
    const rc = guardStateText(o);
    spinUnlock(&guard_lock);
    flushGuardSave();
    return rc;
}
export fn if_tor_guard_import(text: ?[*]const u8, len: usize) callconv(.c) c_int {
    const t = text orelse return abi.ERR_INVALID;
    if (!spinLockDeadline(&guard_lock, 5000)) return abi.ERR_IO;
    const rc = guardStateParse(t[0..len]);
    if (rc == abi.OK) guardQueueSaveLocked();
    spinUnlock(&guard_lock);
    if (rc == abi.OK) flushGuardSave();
    return rc;
}
fn guardWriteStateFile(path: [*:0]const u8, text: []const u8) c_int {
    var tmp: abi.Buf = undefined;
    if_buf_init(&tmp);
    defer if_buf_free(&tmp);
    var rand_bytes: [8]u8 = @splat(0);
    if (!crypto.randomBytes(&rand_bytes, rand_bytes.len)) return abi.ERR_IO;
    var rand_hex: [17]u8 = @splat(0);
    const hexd = "0123456789abcdef";
    for (rand_bytes, 0..) |rb, ri| {
        rand_hex[ri * 2] = hexd[rb >> 4];
        rand_hex[ri * 2 + 1] = hexd[rb & 15];
    }
    var trc = bufStr(&tmp, abi.sliceZ(path));
    if (trc == abi.OK) trc = if_buf_appendf(&tmp, ".tmp%d-%s", getpid(), @as([*:0]const u8, @ptrCast(&rand_hex)));
    if (trc == abi.OK) trc = if_buf_append_char(&tmp, 0);
    if (trc != abi.OK or tmp.data == null) return abi.ERR_OOM;
    var sync_ok = true;
    var closed: c_int = 0;
    if (comptime builtin.os.tag == .windows) {
        const fp = c.fopen(@ptrCast(tmp.data.?), "wbx") orelse return abi.ERR_IO;
        const wrote = if (text.len > 0) c.fwrite(text.ptr, 1, text.len, fp) else 0;
        sync_ok = wrote == text.len;
        if (sync_ok and c.fflush(fp) != 0) sync_ok = false;
        if (sync_ok and _commit(fileno(fp)) != 0) sync_ok = false;
        closed = c.fclose(fp);
    } else {
        const oflags: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos) 0x0001 | 0x0200 | 0x0800 else 0x0001 | 0x0040 | 0x0080;
        const file_fd = open(@ptrCast(tmp.data.?), oflags, @as(c_int, 0o600));
        if (file_fd < 0) return abi.ERR_IO;
        var done: usize = 0;
        while (done < text.len) {
            const n = write(file_fd, text.ptr + done, text.len - done);
            if (n <= 0) {
                sync_ok = false;
                break;
            }
            done += @intCast(n);
        }
        if (sync_ok and fsync(file_fd) != 0) sync_ok = false;
        closed = close(file_fd);
    }
    if (!sync_ok or closed != 0) {
        _ = c.remove(@ptrCast(tmp.data.?));
        return abi.ERR_IO;
    }
    const renamed = if (comptime builtin.os.tag == .windows) MoveFileExA(@ptrCast(tmp.data.?), path, 0x1 | 0x8) != 0 else c.rename(@ptrCast(tmp.data.?), path) == 0;
    if (!renamed) {
        _ = c.remove(@ptrCast(tmp.data.?));
        return abi.ERR_IO;
    }
    if (comptime builtin.os.tag != .windows) {
        const path_s = abi.sliceZ(path);
        var dir_s: []const u8 = ".";
        var slash_at: ?usize = null;
        for (path_s, 0..) |ch, i| if (ch == '/') {
            slash_at = i;
        };
        if (slash_at) |at| dir_s = if (at == 0) "/" else path_s[0..at];
        if (abi.dupeZN(dir_s.ptr, dir_s.len)) |dir_z| {
            defer c.free(dir_z);
            const dir_fd = open(dir_z, 0);
            if (dir_fd >= 0) {
                _ = fsync(dir_fd);
                _ = close(dir_fd);
            }
        }
    }
    return abi.OK;
}
fn guardQueueSaveLocked() void {
    const path = guard_state_path orelse {
        guard_save_dirty = false;
        @atomicStore(i32, &guard_save_pending_flag, 0, .release);
        if (guard_save_pending_text) |old| c.free(old);
        if (guard_save_pending_path) |old| c.free(old);
        guard_save_pending_text = null;
        guard_save_pending_len = 0;
        guard_save_pending_path = null;
        guard_save_pending_delete = false;
        return;
    };
    guard_save_seq +%= 1;
    if (guard_save_seq == 0) guard_save_seq = 1;
    guard_save_dirty = true;
    @atomicStore(i32, &guard_save_pending_flag, 1, .release);
    if (guard_save_pending_text) |old| c.free(old);
    if (guard_save_pending_path) |old| c.free(old);
    guard_save_pending_text = null;
    guard_save_pending_len = 0;
    guard_save_pending_path = null;
    guard_save_pending_delete = false;
    const path_copy = abi.dupeZ(path) orelse return;
    if (pinned_guard_count == 0) {
        guard_save_pending_text = null;
        guard_save_pending_len = 0;
        guard_save_pending_path = path_copy;
        guard_save_pending_delete = true;
        return;
    }
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    if (guardStateText(&text) != abi.OK or text.data == null) {
        if_buf_free(&text);
        c.free(path_copy);
        return;
    }
    guard_save_pending_text = text.data;
    guard_save_pending_len = text.len;
    guard_save_pending_path = path_copy;
    guard_save_pending_delete = false;
}
fn flushGuardSave() void {
    if (@atomicLoad(i32, &guard_save_pending_flag, .acquire) == 0) return;
    if (!spinLockDeadline(&guard_file_lock, 10000)) return;
    defer spinUnlock(&guard_file_lock);
    const flush_start_ms = nowMs();
    var rounds: usize = 0;
    while (rounds < 64) : (rounds += 1) {
        if (!flushGuardSaveOnce()) return;
        if (nowMs() - flush_start_ms > 10000) return;
    }
}
fn flushGuardSaveOnce() bool {
    if (!spinLockDeadline(&guard_lock, 5000)) return false;
    if (!guard_save_dirty or guard_save_seq == guard_save_written_seq) {
        guard_save_dirty = false;
        @atomicStore(i32, &guard_save_pending_flag, 0, .release);
        spinUnlock(&guard_lock);
        return false;
    }
    if (guard_save_pending_path == null) guardQueueSaveLocked();
    const seq = guard_save_seq;
    var text_copy: ?[*]u8 = null;
    var text_len: usize = 0;
    var path_copy: ?[*:0]u8 = null;
    const pending_delete = guard_save_pending_delete;
    if (guard_save_pending_path) |pp| path_copy = abi.dupeZ(pp);
    if (!pending_delete) {
        if (guard_save_pending_text) |pt| {
            text_copy = abi.dupeZN(pt, guard_save_pending_len);
            text_len = guard_save_pending_len;
        }
    }
    spinUnlock(&guard_lock);
    const path = path_copy orelse return false;
    defer c.free(path);
    defer if (text_copy) |tc| c.free(tc);
    if (!pending_delete and text_copy == null) return false;
    const write_rc = if (pending_delete) blk: {
        if (c.remove(path) == 0) break :blk abi.OK;
        const probe = c.fopen(path, "rb");
        if (probe == null) break :blk abi.OK;
        _ = c.fclose(probe);
        break :blk abi.ERR_IO;
    } else guardWriteStateFile(path, text_copy.?[0..text_len]);
    if (write_rc != abi.OK) return false;
    if (!spinLockDeadline(&guard_lock, 10000)) return false;
    if (seq > guard_save_written_seq) guard_save_written_seq = seq;
    const again = guard_save_seq != seq and guard_save_dirty;
    if (guard_save_seq == seq) {
        guard_save_dirty = false;
        @atomicStore(i32, &guard_save_pending_flag, 0, .release);
        if (guard_save_pending_text) |old| c.free(old);
        if (guard_save_pending_path) |old| c.free(old);
        guard_save_pending_text = null;
        guard_save_pending_len = 0;
        guard_save_pending_path = null;
        guard_save_pending_delete = false;
    }
    spinUnlock(&guard_lock);
    return again;
}
export fn if_tor_guard_save(path: ?[*:0]const u8) callconv(.c) c_int {
    const pth = path orelse return abi.ERR_INVALID;
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    if (!spinLockDeadline(&guard_file_lock, 10000)) return abi.ERR_IO;
    defer spinUnlock(&guard_file_lock);
    if (!spinLockDeadline(&guard_lock, 5000)) return abi.ERR_IO;
    const rc = guardStateText(&text);
    const seq_at_save = guard_save_seq;
    spinUnlock(&guard_lock);
    if (rc == abi.ERR_NOT_FOUND) {
        if (c.remove(pth) != 0) {
            const probe = c.fopen(pth, "rb");
            if (probe != null) {
                _ = c.fclose(probe);
                return abi.ERR_IO;
            }
        }
        if (spinLockDeadline(&guard_lock, 5000)) {
            if (guard_save_seq == seq_at_save and (guard_save_pending_path == null or eq(abi.sliceZ(guard_save_pending_path.?), abi.sliceZ(pth)))) {
                guard_save_written_seq = seq_at_save;
                guard_save_dirty = false;
                @atomicStore(i32, &guard_save_pending_flag, 0, .release);
                if (guard_save_pending_text) |old| c.free(old);
                if (guard_save_pending_path) |old| c.free(old);
                guard_save_pending_text = null;
                guard_save_pending_len = 0;
                guard_save_pending_path = null;
                guard_save_pending_delete = false;
            }
            spinUnlock(&guard_lock);
        }
        return abi.OK;
    }
    if (rc != abi.OK) return rc;
    const write_rc = guardWriteStateFile(pth, if (text.data) |d| d[0..text.len] else "");
    if (write_rc == abi.OK and spinLockDeadline(&guard_lock, 5000)) {
        if (guard_save_seq == seq_at_save and (guard_save_pending_path == null or eq(abi.sliceZ(guard_save_pending_path.?), abi.sliceZ(pth)))) {
            guard_save_written_seq = seq_at_save;
            guard_save_dirty = false;
            @atomicStore(i32, &guard_save_pending_flag, 0, .release);
            if (guard_save_pending_text) |old| c.free(old);
            if (guard_save_pending_path) |old| c.free(old);
            guard_save_pending_text = null;
            guard_save_pending_len = 0;
            guard_save_pending_path = null;
            guard_save_pending_delete = false;
        }
        spinUnlock(&guard_lock);
    }
    return write_rc;
}
export fn if_tor_guard_load(path: ?[*:0]const u8) callconv(.c) c_int {
    const pth = path orelse return abi.ERR_INVALID;
    const fp = c.fopen(pth, "rb") orelse return abi.ERR_NOT_FOUND;
    defer _ = c.fclose(fp);
    var text: abi.Buf = undefined;
    if_buf_init(&text);
    defer if_buf_free(&text);
    while (true) {
        var chunk: [1024]u8 = undefined;
        const got = c.fread(&chunk, 1, chunk.len, fp);
        if (got > 0) {
            if (text.len + got > 8192) return abi.ERR_PARSE;
            if (if_buf_append(&text, &chunk, got) != abi.OK) return abi.ERR_OOM;
        }
        if (got < chunk.len) {
            if (ferror(fp) != 0) return abi.ERR_IO;
            break;
        }
    }
    const s: []const u8 = if (text.data) |d| d[0..text.len] else "";
    if (!spinLockDeadline(&guard_lock, 5000)) return abi.ERR_IO;
    const rc = guardStateParse(s);
    if (rc == abi.OK) guardQueueSaveLocked();
    spinUnlock(&guard_lock);
    flushGuardSave();
    return rc;
}
export fn if_tor_set_guard_state_path(path: ?[*:0]const u8) callconv(.c) c_int {
    var new_path: ?[*:0]u8 = null;
    if (path) |pth| {
        new_path = abi.dupeZ(pth) orelse return abi.ERR_OOM;
    }
    if (!spinLockDeadline(&guard_lock, 5000)) {
        if (new_path) |np| c.free(np);
        return abi.ERR_IO;
    }
    const old = guard_state_path;
    guard_state_path = new_path;
    const need_load = path != null and pinned_guard_count == 0;
    if (path != null and pinned_guard_count > 0) guardQueueSaveLocked();
    if (path == null) {
        guard_save_dirty = false;
        @atomicStore(i32, &guard_save_pending_flag, 0, .release);
        if (guard_save_pending_text) |pending_text| c.free(pending_text);
        if (guard_save_pending_path) |pending_path| c.free(pending_path);
        guard_save_pending_text = null;
        guard_save_pending_len = 0;
        guard_save_pending_path = null;
        guard_save_pending_delete = false;
        guard_save_written_seq = guard_save_seq;
    }
    spinUnlock(&guard_lock);
    if (old) |o| c.free(o);
    if (need_load) _ = if_tor_guard_load(path);
    flushGuardSave();
    return abi.OK;
}
export fn if_tor_guard_info(out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    if (!spinLockDeadline(&guard_lock, 5000)) return abi.ERR_IO;
    const rc = guardInfoLocked(out);
    spinUnlock(&guard_lock);
    flushGuardSave();
    return rc;
}
fn guardInfoLocked(out: *abi.Buf) c_int {
    if (pinned_guard_count == 0) return if_buf_append_str(out, "{\"pinned\":false,\"count\":0,\"guards\":[]}");
    const hexd = "0123456789abcdef";
    var first_hex: [41]u8 = @splat(0);
    var fi: usize = 0;
    while (fi < 20) : (fi += 1) {
        first_hex[fi * 2] = hexd[pinned_guards[0].identity[fi] >> 4];
        first_hex[fi * 2 + 1] = hexd[pinned_guards[0].identity[fi] & 15];
    }
    var rc = if_buf_appendf(out, "{{\"pinned\":true,\"identity\":\"%s\",\"since\":%lld,\"persistent\":%s,\"count\":%zu,\"guards\":[", @as([*:0]const u8, @ptrCast(&first_hex)), @as(c_longlong, pinned_guards[0].since), if (guard_state_path != null) @as([*:0]const u8, "true") else "false", pinned_guard_count);
    if (rc != abi.OK) return rc;
    var gi: usize = 0;
    while (gi < pinned_guard_count) : (gi += 1) {
        var hex: [41]u8 = @splat(0);
        var i: usize = 0;
        while (i < 20) : (i += 1) {
            hex[i * 2] = hexd[pinned_guards[gi].identity[i] >> 4];
            hex[i * 2 + 1] = hexd[pinned_guards[gi].identity[i] & 15];
        }
        if (gi > 0) rc = if_buf_append_char(out, ',');
        if (rc == abi.OK) rc = if_buf_appendf(out, "{{\"identity\":\"%s\",\"since\":%lld,\"downUntil\":%lld,\"failCount\":%u}}", @as([*:0]const u8, @ptrCast(&hex)), @as(c_longlong, pinned_guards[gi].since), @as(c_longlong, pinned_guards[gi].down_until), pinned_guards[gi].fail_count);
        if (rc != abi.OK) return rc;
    }
    return if_buf_append_str(out, "]}");
}
fn selectGuard(cons: *Consensus, exclude: []const ?*Relay) ?*Relay {
    if (!spinLockDeadline(&guard_lock, 10000)) return null;
    const relay = selectGuardLocked(cons, exclude);
    spinUnlock(&guard_lock);
    flushGuardSave();
    return relay;
}
fn selectGuardLocked(cons: *Consensus, exclude: []const ?*Relay) ?*Relay {
    const now = time(null);
    var write_i: usize = 0;
    var read_i: usize = 0;
    while (read_i < pinned_guard_count) : (read_i += 1) {
        if (now - pinned_guards[read_i].since >= 60 * 86400) continue;
        pinned_guards[write_i] = pinned_guards[read_i];
        write_i += 1;
    }
    if (write_i != pinned_guard_count) {
        pinned_guard_count = write_i;
        guardQueueSaveLocked();
    }
    const need = FLAG_GUARD | FLAG_FAST | FLAG_RUNNING | FLAG_VALID;
    var pinned_found: [3]?*Relay = .{ null, null, null };
    {
        var remaining: usize = pinned_guard_count;
        var ri: usize = 0;
        while (ri < cons.relay_len and remaining > 0) : (ri += 1) {
            const relay = &cons.relays.?[ri];
            var pi: usize = 0;
            while (pi < pinned_guard_count) : (pi += 1) {
                if (pinned_found[pi] == null and c.memcmp(&relay.identity, &pinned_guards[pi].identity, 20) == 0) {
                    pinned_found[pi] = relay;
                    remaining -= 1;
                }
            }
        }
    }
    var down_candidate: ?*Relay = null;
    var down_until_min: i64 = 0;
    var excluded_only = pinned_guard_count > 0;
    var replace_slot: ?usize = null;
    var gi: usize = 0;
    while (gi < pinned_guard_count) : (gi += 1) {
        const entry = &pinned_guards[gi];
        const relay = pinned_found[gi] orelse {
            excluded_only = false;
            if (replace_slot == null or entry.since < pinned_guards[replace_slot.?].since) replace_slot = gi;
            continue;
        };
        if (relay.flags & need != need) {
            excluded_only = false;
            if (replace_slot == null or entry.since < pinned_guards[replace_slot.?].since) replace_slot = gi;
            continue;
        }
        var excluded = false;
        for (exclude) |ex| {
            if (ex) |e| {
                if (e == relay or c.memcmp(&e.identity, &relay.identity, 20) == 0 or sameSlash16(e, relay)) excluded = true;
            }
        }
        if (excluded) continue;
        excluded_only = false;
        if (entry.down_until > now) {
            if (down_candidate == null or entry.down_until < down_until_min) {
                down_candidate = relay;
                down_until_min = entry.down_until;
            }
            continue;
        }
        if (pinned_guard_count < 3) {
            if (selectRelay(cons, FLAG_GUARD | FLAG_FAST, &.{relay})) |extra| {
                var already = false;
                var pi: usize = 0;
                while (pi < pinned_guard_count) : (pi += 1) {
                    if (c.memcmp(&pinned_guards[pi].identity, &extra.identity, 20) == 0) already = true;
                }
                for (exclude) |ex| {
                    if (ex) |e| {
                        if (c.memcmp(&e.identity, &extra.identity, 20) == 0 or sameSlash16(e, extra)) already = true;
                    }
                }
                if (!already and !sameSlash16(relay, extra)) {
                    pinned_guards[pinned_guard_count] = .{ .identity = extra.identity, .since = now, .down_until = 0, .fail_count = 0 };
                    pinned_guard_count += 1;
                    guardQueueSaveLocked();
                }
            }
        }
        return relay;
    }
    if (down_candidate != null and replace_slot == null and pinned_guard_count >= 3) return null;
    if (down_candidate != null and pinned_guard_count > 0 and replace_slot == null) {
        var all_down = true;
        var di: usize = 0;
        while (di < pinned_guard_count) : (di += 1) {
            if (pinned_guards[di].down_until <= now) all_down = false;
        }
        if (all_down) return null;
    }
    const relay = selectRelay(cons, FLAG_GUARD | FLAG_FAST, exclude) orelse return null;
    if (excluded_only) return relay;
    if (pinned_guard_count < 3) {
        pinned_guards[pinned_guard_count] = .{ .identity = relay.identity, .since = now, .down_until = 0, .fail_count = 0 };
        pinned_guard_count += 1;
        guardQueueSaveLocked();
    } else if (replace_slot) |slot| {
        pinned_guards[slot] = .{ .identity = relay.identity, .since = now, .down_until = 0, .fail_count = 0 };
        guardQueueSaveLocked();
    }
    return relay;
}
const Hop = struct {
    relay: *Relay,
    df: crypto.Sha1,
    db: crypto.Sha1,
    kf: [16]u8,
    kb: [16]u8,
    kf_counter: [16]u8,
    kb_counter: [16]u8,
    window: c_int,
    send_window: i32 = 1000,
    last_data_digest: [20]u8 = @splat(0),
    has_last_data: bool = false,
    sent_data_count: u64 = 0,
    expect_digests: [128][20]u8 = @splat(@splat(0)),
    expect_head: usize = 0,
    expect_len: usize = 0,
    expect_broken: bool = false,
};
const StreamWindow = struct {
    id: u16,
    window: i32,
    send_window: i32 = 500,
    last_data_digest: [20]u8 = @splat(0),
    has_last_data: bool = false,
};
const PendingCell = struct {
    hop_index: usize,
    cmd: u8,
    stream_id: u16,
    data: abi.Buf,
};
const Circuit = struct {
    tls: ?*TlsConn,
    fd: c_int,
    circ_id: u32,
    hops: [8]Hop,
    hop_len: usize,
    rbuf: abi.Buf,
    next_stream_id: u16,
    guard: *Relay,
    keys_variant: c_int,
    stream_windows: [32]StreamWindow,
    stream_window_len: usize,
    last_read_rc: isize,
    last_read_got: usize,
    write_lock: u32 = 0,
    pump_active: i32 = 0,
    pending: [512]PendingCell = undefined,
    pending_len: usize = 0,
    circ_window_start: i32 = 1000,
    sendme_emit_min: i32 = 1,
    sendme_accept_min: i32 = 0,
};
fn findStream(circ: *Circuit, stream_id: u16) ?*StreamWindow {
    var i: usize = 0;
    while (i < circ.stream_window_len) : (i += 1) {
        if (circ.stream_windows[i].id == stream_id) return &circ.stream_windows[i];
    }
    return null;
}
fn registerStream(circ: *Circuit, stream_id: u16) bool {
    if (stream_id == 0) return false;
    if (findStream(circ, stream_id) != null) return true;
    if (circ.stream_window_len >= 32) return false;
    circ.stream_windows[circ.stream_window_len] = .{ .id = stream_id, .window = 500 };
    circ.stream_window_len += 1;
    return true;
}
fn removeStream(circ: *Circuit, stream_id: u16) void {
    var i: usize = 0;
    while (i < circ.stream_window_len) : (i += 1) {
        if (circ.stream_windows[i].id == stream_id) {
            var shift = i + 1;
            while (shift < circ.stream_window_len) : (shift += 1) circ.stream_windows[shift - 1] = circ.stream_windows[shift];
            circ.stream_window_len -= 1;
            return;
        }
    }
}
fn allocStreamId(circ: *Circuit) ?u16 {
    var tries: usize = 0;
    while (tries < 65535) : (tries += 1) {
        const candidate = circ.next_stream_id;
        circ.next_stream_id += 1;
        if (circ.next_stream_id == 0) circ.next_stream_id = 1;
        if (candidate != 0 and findStream(circ, candidate) == null) return candidate;
    }
    return null;
}
fn aesCtrCrypt(key: *const [16]u8, counter: *[16]u8, data: [*]u8, len: usize) void {
    var pos: usize = 0;
    while (pos < len) {
        var block: [16]u8 = undefined;
        _ = crypto.aesEncryptBlock(key, 16, counter, &block);
        const take = @min(16, len - pos);
        var i: usize = 0;
        while (i < take) : (i += 1) data[pos + i] ^= block[i];
        var j: usize = 16;
        while (j > 0) {
            j -= 1;
            counter[j] +%= 1;
            if (counter[j] != 0) break;
        }
        pos += take;
    }
}
fn tlsWriteAll(circ: *Circuit, data: [*]const u8, len: usize) bool {
    var done: usize = 0;
    while (done < len) {
        const n = if_tls_write(circ.tls, data + done, len - done);
        if (n <= 0) return false;
        done += @intCast(n);
    }
    return true;
}
fn circReadExact(circ: *Circuit, out: [*]u8, len: usize) bool {
    var done: usize = 0;
    circ.last_read_rc = 1;
    circ.last_read_got = 0;
    if (circ.rbuf.len > 0) {
        const take = @min(len, circ.rbuf.len);
        _ = c.memcpy(out, circ.rbuf.data.?, take);
        done += take;
        if (take < circ.rbuf.len) {
            _ = c.memmove(circ.rbuf.data.?, circ.rbuf.data.? + take, circ.rbuf.len - take);
        }
        circ.rbuf.len -= take;
        circ.last_read_got = done;
        if (done >= len) return true;
    }
    while (done < len) {
        const n = if_tls_read(circ.tls, out + done, len - done);
        circ.last_read_rc = n;
        circ.last_read_got = done;
        if (n <= 0) return false;
        done += @intCast(n);
        circ.last_read_got = done;
    }
    return true;
}
const Cell = struct {
    circ_id: u32,
    cmd: u8,
    payload: abi.Buf,
};
fn isVariableCell(cmd: u8) bool {
    return cmd == 7 or cmd == 8 or cmd == 10 or cmd == 11 or cmd == 12 or cmd >= 128;
}
fn readCell(circ: *Circuit, cell: *Cell) bool {
    var header: [5]u8 = undefined;
    if (!circReadExact(circ, &header, 5)) return false;
    cell.circ_id = (@as(u32, header[0]) << 24) | (@as(u32, header[1]) << 16) | (@as(u32, header[2]) << 8) | header[3];
    cell.cmd = header[4];
    if_buf_init(&cell.payload);
    if (isVariableCell(cell.cmd)) {
        var len_bytes: [2]u8 = undefined;
        if (!circReadExact(circ, &len_bytes, 2)) return false;
        const plen: usize = (@as(usize, len_bytes[0]) << 8) | len_bytes[1];
        if (plen > 65536) return false;
        if (plen > 0) {
            const buf = abi.allocBytes(plen) orelse return false;
            defer c.free(buf);
            if (!circReadExact(circ, buf, plen)) return false;
            if (if_buf_append(&cell.payload, buf, plen) != abi.OK) return false;
        }
    } else {
        var buf: [509]u8 = undefined;
        if (!circReadExact(circ, &buf, 509)) return false;
        if (if_buf_append(&cell.payload, &buf, 509) != abi.OK) return false;
    }
    return true;
}
fn writeCell(circ: *Circuit, circ_id: u32, cmd: u8, payload: []const u8) bool {
    var out: abi.Buf = undefined;
    if_buf_init(&out);
    defer if_buf_free(&out);
    var header: [5]u8 = .{ @truncate(circ_id >> 24), @truncate(circ_id >> 16), @truncate(circ_id >> 8), @truncate(circ_id), cmd };
    if (if_buf_append(&out, &header, 5) != abi.OK) return false;
    if (isVariableCell(cmd)) {
        var len_bytes: [2]u8 = .{ @truncate(payload.len >> 8), @truncate(payload.len) };
        if (if_buf_append(&out, &len_bytes, 2) != abi.OK) return false;
        if (bufStr(&out, payload) != abi.OK) return false;
    } else {
        if (payload.len > 509) return false;
        if (bufStr(&out, payload) != abi.OK) return false;
        var pad: usize = 509 - payload.len;
        while (pad > 0) : (pad -= 1) {
            if (if_buf_append_char(&out, 0) != abi.OK) return false;
        }
    }
    return tlsWriteAll(circ, out.data.?, out.len);
}
const TlsPeerCertProvider = *const fn (ctx: ?*anyopaque, conn: ?*TlsConn, out_der: ?*abi.Buf) callconv(.c) c_int;
var tls_peer_cert_provider: ?TlsPeerCertProvider = null;
var tls_peer_cert_ctx: ?*anyopaque = null;
var tls_bind_status: c_int = 0;
export fn if_tor_set_tls_peer_cert_provider(provider: ?TlsPeerCertProvider, ctx: ?*anyopaque) callconv(.c) void {
    tls_peer_cert_provider = provider;
    tls_peer_cert_ctx = ctx;
    if (provider == null) tls_bind_status = 0;
}
export fn if_tor_tls_bind_status() callconv(.c) c_int {
    return tls_bind_status;
}
export fn if_tor_certs_fail_stage() callconv(.c) c_int {
    return cert_fail_stage;
}
var cert_fail_stage: c_int = 0;
var cert_types_mask: c_int = 0;
var cert_fail_typ: c_int = 0;
var cert_fail_len: c_int = 0;
var cert_fail_head: c_int = 0;
const X509RsaIdentity = struct {
    key: RsaPub,
    pkcs1: []const u8,
    tbs: []const u8,
    signature: []const u8,
    sig_alg: i32,
};
fn parseX509RsaIdentity(der: []const u8) ?X509RsaIdentity {
    var pos: usize = 0;
    const cert = derReadLite(der, &pos) orelse return null;
    if (cert.tag != 0x30 or pos != der.len) return null;
    var cp: usize = 0;
    const tbs = derReadLite(cert.content, &cp) orelse return null;
    const alg_seq = derReadLite(cert.content, &cp) orelse return null;
    const sig_bits = derReadLite(cert.content, &cp) orelse return null;
    if (tbs.tag != 0x30 or alg_seq.tag != 0x30 or sig_bits.tag != 0x03) return null;
    if (sig_bits.content.len < 2 or sig_bits.content[0] != 0) return null;
    var ap: usize = 0;
    const alg_oid = derReadLite(alg_seq.content, &ap) orelse return null;
    if (alg_oid.tag != 0x06) return null;
    const sig_alg: i32 = if (eq(alg_oid.content, "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0b")) 0 else if (eq(alg_oid.content, "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0c")) 1 else if (eq(alg_oid.content, "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x0d")) 2 else if (eq(alg_oid.content, "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x05")) 3 else return null;
    var tp: usize = 0;
    while (tp < tbs.content.len) {
        const field = derReadLite(tbs.content, &tp) orelse return null;
        if (field.tag != 0x30) continue;
        var fp: usize = 0;
        const spki_alg = derReadLite(field.content, &fp) orelse continue;
        if (spki_alg.tag != 0x30) continue;
        var sp: usize = 0;
        const spki_oid = derReadLite(spki_alg.content, &sp) orelse continue;
        if (spki_oid.tag != 0x06 or !eq(spki_oid.content, "\x2a\x86\x48\x86\xf7\x0d\x01\x01\x01")) continue;
        const key_bits = derReadLite(field.content, &fp) orelse return null;
        if (key_bits.tag != 0x03 or key_bits.content.len < 2 or key_bits.content[0] != 0) return null;
        const pkcs1 = key_bits.content[1..];
        const key = parseRsaPubDer(pkcs1) orelse return null;
        return .{ .key = key, .pkcs1 = pkcs1, .tbs = tbs.full, .signature = sig_bits.content[1..], .sig_alg = sig_alg };
    }
    return null;
}
fn verifyCertsCellTls(circ: ?*Circuit, payload: []const u8, guard_ed: ?*const [32]u8, guard_rsa_id: ?*const [20]u8, tls_cert_der: []const u8) bool {
    _ = circ;
    cert_fail_stage = 1;
    cert_types_mask = 0;
    cert_fail_typ = 0;
    cert_fail_len = 0;
    cert_fail_head = 0;
    if (payload.len < 1) return false;
    const n_certs = payload[0];
    var pos: usize = 1;
    var certs: [16]struct { typ: u8, parsed: ParsedCert } = undefined;
    var cert_count: usize = 0;
    var cross_identity: ?[32]u8 = null;
    var cross_data: []const u8 = "";
    var rsa_identity: ?X509RsaIdentity = null;
    var seen_mask: u32 = 0;
    var i: usize = 0;
    while (i < n_certs) : (i += 1) {
        if (pos + 3 > payload.len) return false;
        const typ = payload[pos];
        if (typ < 31) cert_types_mask |= @as(c_int, 1) << @intCast(typ);
        const clen: usize = (@as(usize, payload[pos + 1]) << 8) | payload[pos + 2];
        pos += 3;
        if (pos + clen > payload.len) return false;
        const body = payload[pos .. pos + clen];
        if (typ < 32) {
            const bit = @as(u32, 1) << @intCast(typ);
            if (seen_mask & bit != 0) return false;
            seen_mask |= bit;
        }
        if (typ == 4 or typ == 5 or typ == 6) {
            cert_fail_stage = 2;
            cert_fail_typ = typ;
            cert_fail_len = @intCast(clen);
            cert_fail_head = if (clen >= 8) (@as(c_int, body[0]) << 24) | (@as(c_int, body[1]) << 16) | (@as(c_int, body[6]) << 8) | body[7] else -1;
            const parsed = parseEdCert(body) orelse return false;
            cert_fail_stage = 3;
            if (parsed.cert_type != typ) return false;
            if (parsed.expires_unix != 0 and parsed.expires_unix < time(null) - 86400) return false;
            if (cert_count >= 16) return false;
            certs[cert_count] = .{ .typ = typ, .parsed = parsed };
            cert_count += 1;
        } else if (typ == 7) {
            cert_fail_stage = 8;
            cert_fail_typ = typ;
            cert_fail_len = @intCast(clen);
            cert_fail_head = if (clen >= 37) (@as(c_int, body[32]) << 24) | (@as(c_int, body[33]) << 16) | (@as(c_int, body[36]) << 8) | @as(c_int, @intCast(clen - 37)) else -1;
            if (clen < 37) return false;
            const siglen: usize = body[36];
            if (siglen == 0 or 37 + siglen != clen) return false;
            const expiry_hours: i64 = (@as(i64, body[32]) << 24) | (@as(i64, body[33]) << 16) | (@as(i64, body[34]) << 8) | body[35];
            if (expiry_hours * 3600 < time(null) - 86400) return false;
            cross_identity = body[0..32].*;
            cross_data = body;
        } else if (typ == 2) {
            cert_fail_stage = 9;
            cert_fail_typ = typ;
            cert_fail_len = @intCast(clen);
            rsa_identity = parseX509RsaIdentity(body) orelse return false;
        }
        pos += clen;
    }
    var identity_key: ?[32]u8 = cross_identity;
    var signing_key: ?[32]u8 = null;
    var link_hash: ?[32]u8 = null;
    for (certs[0..cert_count]) |cert| {
        if (cert.typ == 4) {
            signing_key = cert.parsed.subject_key;
            if (identity_key == null) identity_key = cert.parsed.signer_key;
        }
        if (cert.typ == 5) link_hash = cert.parsed.subject_key;
    }
    if (cross_data.len > 0 or rsa_identity != null) {
        cert_fail_stage = 18;
        const rsa_id = rsa_identity orelse return false;
        if (cross_data.len == 0) return false;
        var fp: [20]u8 = undefined;
        crypto.sha1(rsa_id.pkcs1.ptr, rsa_id.pkcs1.len, &fp);
        if (guard_rsa_id) |expected| {
            cert_fail_stage = 19;
            if (c.memcmp(&fp, expected, 20) != 0) return false;
        }
        cert_fail_stage = 20;
        var digest: [64]u8 = undefined;
        const digest_len: usize = switch (rsa_id.sig_alg) {
            0 => 32,
            1 => 48,
            2 => 64,
            else => 20,
        };
        if (rsa_id.sig_alg == 3) {
            crypto.sha1(rsa_id.tbs.ptr, rsa_id.tbs.len, &digest);
        } else {
            const hash_alg: u8 = switch (rsa_id.sig_alg) {
                0 => crypto.HASH_SHA256,
                1 => crypto.HASH_SHA384,
                else => crypto.HASH_SHA512,
            };
            crypto.hashOnce(hash_alg, rsa_id.tbs.ptr, rsa_id.tbs.len, &digest);
        }
        if (!verifyRsaDigestInfo(rsa_id.key, rsa_id.sig_alg, digest[0..digest_len], rsa_id.signature)) return false;
        cert_fail_stage = 21;
        var h = crypto.HashCtx.init(crypto.HASH_SHA256);
        h.updateSlice("Tor TLS RSA/Ed25519 cross-certificate");
        h.updateSlice(cross_data[0..37]);
        var cross_digest: [32]u8 = undefined;
        h.final(&cross_digest);
        if (!verifyRsaDigestInfo(rsa_id.key, 0, &cross_digest, cross_data[37..])) return false;
    }
    cert_fail_stage = 4;
    if (tls_cert_der.len > 0) {
        const lh = link_hash orelse return false;
        var digest: [32]u8 = undefined;
        crypto.hashOnce(crypto.HASH_SHA256, tls_cert_der.ptr, tls_cert_der.len, &digest);
        if (c.memcmp(&digest, &lh, 32) != 0) return false;
    }
    cert_fail_stage = 5;
    if (guard_ed) |ed| {
        if (identity_key) |ik| {
            if (c.memcmp(&ik, ed, 32) != 0) return false;
        } else {
            identity_key = ed.*;
        }
    }
    cert_fail_stage = 6;
    const identity = identity_key orelse return false;
    const signing = signing_key orelse return false;
    var have_link_or_auth = false;
    for (certs[0..cert_count]) |cert| {
        const expected_signer: [32]u8 = if (cert.typ == 4) identity else signing;
        if (cert.parsed.signer_key) |sk| {
            if (c.memcmp(&sk, &expected_signer, 32) != 0) return false;
        }
        cert_fail_stage = 10 + @as(c_int, cert.typ);
        if (!ed25519Verify(&expected_signer, cert.parsed.signed_data, &cert.parsed.signature)) return false;
        if (cert.typ == 5) have_link_or_auth = true;
    }
    cert_fail_stage = if (have_link_or_auth) 0 else 7;
    return have_link_or_auth;
}
fn verifyCertsCell(circ: *Circuit, payload: []const u8, guard: *Relay) bool {
    var tls_der: abi.Buf = undefined;
    if_buf_init(&tls_der);
    defer if_buf_free(&tls_der);
    var have_tls_der = false;
    if (tls_peer_cert_provider) |provider| {
        if (provider(tls_peer_cert_ctx, circ.tls, &tls_der) != abi.OK or tls_der.len == 0) {
            tls_bind_status = 2;
            return false;
        }
        have_tls_der = true;
    }
    const der_s: []const u8 = if (have_tls_der and tls_der.data != null) tls_der.data.?[0..tls_der.len] else "";
    const ok = verifyCertsCellTls(circ, payload, if (guard.has_ed) &guard.ed25519_id else null, &guard.identity, der_s);
    tls_bind_status = if (!ok) 2 else if (have_tls_der) 1 else 0;
    return ok;
}
export fn if_tor_verify_certs_cell(payload: ?[*]const u8, payload_len: usize, identity_ed25519: ?[*]const u8, tls_cert_der: ?[*]const u8, tls_cert_len: usize, out_tls_bound: ?*bool) callconv(.c) c_int {
    return if_tor_verify_certs_cell_rsa(payload, payload_len, identity_ed25519, null, tls_cert_der, tls_cert_len, out_tls_bound);
}
export fn if_tor_verify_certs_cell_rsa(payload: ?[*]const u8, payload_len: usize, identity_ed25519: ?[*]const u8, identity_rsa_sha1: ?[*]const u8, tls_cert_der: ?[*]const u8, tls_cert_len: usize, out_tls_bound: ?*bool) callconv(.c) c_int {
    const p = payload orelse return abi.ERR_INVALID;
    var ed: [32]u8 = undefined;
    var ed_ptr: ?*const [32]u8 = null;
    if (identity_ed25519) |given| {
        _ = c.memcpy(&ed, given, 32);
        ed_ptr = &ed;
    }
    var rsa_id: [20]u8 = undefined;
    var rsa_ptr: ?*const [20]u8 = null;
    if (identity_rsa_sha1) |given| {
        _ = c.memcpy(&rsa_id, given, 20);
        rsa_ptr = &rsa_id;
    }
    const der_s: []const u8 = if (tls_cert_der) |d| d[0..tls_cert_len] else "";
    if (out_tls_bound) |o| o.* = der_s.len > 0;
    return if (verifyCertsCellTls(null, p[0..payload_len], ed_ptr, rsa_ptr, der_s)) abi.OK else abi.ERR_NETWORK;
}
const ParsedCert = struct {
    subject_key: [32]u8,
    signed_data: []const u8,
    signature: [64]u8,
    cert_type: u8 = 0,
    expires_unix: i64 = 0,
    signer_key: ?[32]u8 = null,
};
fn parseEdCert(data: []const u8) ?ParsedCert {
    if (data.len < 1 + 32 + 1 + 4 + 1 + 1 + 64) return null;
    if (data[0] != 1) return null;
    var result: ParsedCert = .{ .subject_key = data[7..39].*, .signed_data = "", .signature = @splat(0) };
    result.cert_type = data[1];
    const expiry_hours: i64 = (@as(i64, data[2]) << 24) | (@as(i64, data[3]) << 16) | (@as(i64, data[4]) << 8) | data[5];
    result.expires_unix = expiry_hours * 3600;
    var pos: usize = 39;
    if (pos >= data.len) return null;
    const n_ext = data[pos];
    pos += 1;
    var i: usize = 0;
    while (i < n_ext) : (i += 1) {
        if (pos + 4 > data.len) return null;
        const ext_len: usize = (@as(usize, data[pos]) << 8) | data[pos + 1];
        const ext_type = data[pos + 2];
        pos += 4;
        if (pos + ext_len > data.len) return null;
        if (ext_type == 4 and ext_len == 32) {
            result.signer_key = data[pos..][0..32].*;
        }
        pos += ext_len;
    }
    if (pos + 64 > data.len) return null;
    result.signed_data = data[0..pos];
    result.signature = data[pos..][0..64].*;
    return result;
}
fn negotiateVersions(payload: []const u8) c_int {
    var negotiated: c_int = 0;
    var vi: usize = 0;
    while (vi + 1 < payload.len) : (vi += 2) {
        const v: c_int = (@as(c_int, payload[vi]) << 8) | payload[vi + 1];
        if ((v == 4 or v == 5) and v > negotiated) negotiated = v;
    }
    return negotiated;
}
export fn if_tor_parse_versions_cell(data: ?[*]const u8, len: usize, out_negotiated: ?*c_int, out_consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len < 5) return abi.ERR_PARSE;
    if (d[0] != 0 or d[1] != 0 or d[2] != 7) return abi.ERR_PARSE;
    const plen: usize = (@as(usize, d[3]) << 8) | d[4];
    if (plen > 64 or plen % 2 != 0 or len < 5 + plen) return abi.ERR_PARSE;
    const negotiated = negotiateVersions(d[5 .. 5 + plen]);
    if (out_negotiated) |o| o.* = negotiated;
    if (out_consumed) |o| o.* = 5 + plen;
    return if (negotiated >= 4) abi.OK else abi.ERR_UNSUPPORTED;
}
export fn if_tor_parse_cell(data: ?[*]const u8, len: usize, out_circ_id: ?*u32, out_cmd: ?*c_int, out_payload_offset: ?*usize, out_payload_len: ?*usize, out_consumed: ?*usize) callconv(.c) c_int {
    const d = data orelse return abi.ERR_INVALID;
    if (len < 5) return abi.ERR_PARSE;
    const circ_id: u32 = (@as(u32, d[0]) << 24) | (@as(u32, d[1]) << 16) | (@as(u32, d[2]) << 8) | d[3];
    const cmd = d[4];
    if (cmd == 7) return abi.ERR_PARSE;
    var payload_offset: usize = 5;
    var payload_len: usize = 509;
    if (isVariableCell(cmd)) {
        if (len < 7) return abi.ERR_PARSE;
        payload_len = (@as(usize, d[5]) << 8) | d[6];
        payload_offset = 7;
        if (payload_len > 65536) return abi.ERR_PARSE;
    }
    if (len < payload_offset + payload_len) return abi.ERR_PARSE;
    if (out_circ_id) |o| o.* = circ_id;
    if (out_cmd) |o| o.* = cmd;
    if (out_payload_offset) |o| o.* = payload_offset;
    if (out_payload_len) |o| o.* = payload_len;
    if (out_consumed) |o| o.* = payload_offset + payload_len;
    return abi.OK;
}
fn torParseAddrField(d: [*]const u8, len: usize, pos: usize, out_type: ?*c_int, out_addr_len: ?*usize) ?usize {
    if (pos + 2 > len) return null;
    const addr_type = d[pos];
    const addr_len: usize = d[pos + 1];
    if (addr_type == 4 and addr_len != 4) return null;
    if (addr_type == 6 and addr_len != 16) return null;
    if (pos + 2 + addr_len > len) return null;
    if (out_type) |o| o.* = addr_type;
    if (out_addr_len) |o| o.* = addr_len;
    return pos + 2 + addr_len;
}
export fn if_tor_parse_netinfo(payload: ?[*]const u8, len: usize, out_timestamp: ?*u32, out_other_type: ?*c_int, out_other_len: ?*usize, out_my_count: ?*c_int) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    if (len < 4) return abi.ERR_PARSE;
    const timestamp: u32 = (@as(u32, d[0]) << 24) | (@as(u32, d[1]) << 16) | (@as(u32, d[2]) << 8) | d[3];
    var pos = torParseAddrField(d, len, 4, out_other_type, out_other_len) orelse return abi.ERR_PARSE;
    if (pos >= len) return abi.ERR_PARSE;
    const my_count: usize = d[pos];
    pos += 1;
    var i: usize = 0;
    while (i < my_count) : (i += 1) {
        pos = torParseAddrField(d, len, pos, null, null) orelse return abi.ERR_PARSE;
    }
    if (out_timestamp) |o| o.* = timestamp;
    if (out_my_count) |o| o.* = @intCast(my_count);
    return abi.OK;
}
export fn if_tor_parse_auth_challenge(payload: ?[*]const u8, len: usize, out_methods: ?[*]c_int, cap: usize, out_method_count: ?*usize) callconv(.c) c_int {
    const d = payload orelse return abi.ERR_INVALID;
    if (len < 34) return abi.ERR_PARSE;
    const count: usize = (@as(usize, d[32]) << 8) | d[33];
    if (len < 34 + count * 2) return abi.ERR_PARSE;
    if (out_methods) |o| {
        var i: usize = 0;
        while (i < @min(count, cap)) : (i += 1) {
            o[i] = (@as(c_int, d[34 + i * 2]) << 8) | d[35 + i * 2];
        }
    }
    if (out_method_count) |o| o.* = count;
    return abi.OK;
}
fn linkHandshake(circ: *Circuit, guard: *Relay, err: ?[*]u8, errcap: usize) c_int {
    var versions_payload: [4]u8 = .{ 0, 4, 0, 5 };
    var out: abi.Buf = undefined;
    if_buf_init(&out);
    defer if_buf_free(&out);
    var header: [3]u8 = .{ 0, 0, 7 };
    _ = if_buf_append(&out, &header, 3);
    var len_bytes: [2]u8 = .{ 0, 4 };
    _ = if_buf_append(&out, &len_bytes, 2);
    _ = if_buf_append(&out, &versions_payload, 4);
    if (!tlsWriteAll(circ, out.data.?, out.len)) {
        abi.setErr(err, errcap, "tor VERSIONS send failed");
        return abi.ERR_NETWORK;
    }
    var first_header: [3]u8 = undefined;
    if (!circReadExact(circ, &first_header, 3)) {
        var msg: [128]u8 = undefined;
        _ = c.snprintf(&msg, msg.len, "tor VERSIONS reply missing guard=%s:%d read_rc=%ld got=%zu tls=%d cipher=%d", @as([*:0]const u8, @ptrCast(&guard.ip)), guard.orport, @as(c_long, @intCast(circ.last_read_rc)), circ.last_read_got, if_tls_version(circ.tls), if_tls_cipher_suite(circ.tls));
        abi.setErr(err, errcap, @ptrCast(&msg));
        return abi.ERR_NETWORK;
    }
    if (first_header[0] != 0 or first_header[1] != 0 or first_header[2] != 7) {
        abi.setErr(err, errcap, "tor VERSIONS reply malformed");
        return abi.ERR_NETWORK;
    }
    var vlen_bytes: [2]u8 = undefined;
    if (!circReadExact(circ, &vlen_bytes, 2)) return abi.ERR_NETWORK;
    const vlen: usize = (@as(usize, vlen_bytes[0]) << 8) | vlen_bytes[1];
    if (vlen > 64) return abi.ERR_NETWORK;
    var vbuf: [64]u8 = undefined;
    if (vlen > 0 and !circReadExact(circ, &vbuf, vlen)) return abi.ERR_NETWORK;
    const negotiated = negotiateVersions(vbuf[0..vlen]);
    if (negotiated < 4) {
        abi.setErr(err, errcap, "tor link version too old");
        return abi.ERR_UNSUPPORTED;
    }
    var got_certs = false;
    var got_netinfo = false;
    var guard_cells: usize = 0;
    while (guard_cells < 16 and !got_netinfo) : (guard_cells += 1) {
        var cell: Cell = undefined;
        if (!readCell(circ, &cell)) {
            abi.setErr(err, errcap, "tor link handshake cell missing");
            return abi.ERR_NETWORK;
        }
        const payload: []const u8 = if (cell.payload.data) |d| d[0..cell.payload.len] else "";
        if ((cell.cmd == 8 or cell.cmd == 129 or cell.cmd == 130) and cell.circ_id != 0) {
            if_buf_free(&cell.payload);
            abi.setErr(err, errcap, "tor link cell circ_id nonzero");
            return abi.ERR_NETWORK;
        }
        if (cell.cmd == 129) {
            if (got_certs) {
                if_buf_free(&cell.payload);
                abi.setErr(err, errcap, "tor duplicate CERTS cell");
                return abi.ERR_NETWORK;
            }
            got_certs = verifyCertsCell(circ, payload, guard);
            if (!got_certs) {
                if_buf_free(&cell.payload);
                var msg: [128]u8 = undefined;
                _ = c.snprintf(&msg, msg.len, "tor relay certificate verification failed stage=%d types=%d typ=%d len=%d head=%08x has_ed=%d", cert_fail_stage, cert_types_mask, cert_fail_typ, cert_fail_len, @as(c_uint, @bitCast(cert_fail_head)), @as(c_int, if (guard.has_ed) 1 else 0));
                abi.setErr(err, errcap, @ptrCast(&msg));
                return abi.ERR_NETWORK;
            }
        } else if (cell.cmd == 8) {
            if (!got_certs) {
                if_buf_free(&cell.payload);
                abi.setErr(err, errcap, "tor NETINFO before CERTS");
                return abi.ERR_NETWORK;
            }
            got_netinfo = true;
        }
        if_buf_free(&cell.payload);
    }
    if (!got_certs) {
        abi.setErr(err, errcap, "tor CERTS missing");
        return abi.ERR_NETWORK;
    }
    if (!got_netinfo) {
        abi.setErr(err, errcap, "tor NETINFO missing");
        return abi.ERR_NETWORK;
    }
    var netinfo: abi.Buf = undefined;
    if_buf_init(&netinfo);
    defer if_buf_free(&netinfo);
    const now: u32 = @intCast(@max(time(null), 0));
    var ts: [4]u8 = .{ @truncate(now >> 24), @truncate(now >> 16), @truncate(now >> 8), @truncate(now) };
    _ = if_buf_append(&netinfo, &ts, 4);
    const ip = abi.sliceZ(@ptrCast(&guard.ip));
    var ip_bytes: [4]u8 = .{ 0, 0, 0, 0 };
    _ = parseIpv4(ip, &ip_bytes);
    var addr: [6]u8 = .{ 4, 4, ip_bytes[0], ip_bytes[1], ip_bytes[2], ip_bytes[3] };
    _ = if_buf_append(&netinfo, &addr, 6);
    _ = if_buf_append_char(&netinfo, 0);
    const netinfo_s: []const u8 = if (netinfo.data) |d| d[0..netinfo.len] else "";
    if (!writeCell(circ, 0, 8, netinfo_s)) return abi.ERR_NETWORK;
    return abi.OK;
}
fn parseIpv4(s: []const u8, out: *[4]u8) bool {
    var part: usize = 0;
    var value: u32 = 0;
    var digits: usize = 0;
    var i: usize = 0;
    while (i <= s.len) : (i += 1) {
        if (i == s.len or s[i] == '.') {
            if (digits == 0 or digits > 3 or value > 255 or part >= 4) return false;
            if (digits > 1 and s[i - digits] == '0') return false;
            out[part] = @intCast(value);
            part += 1;
            value = 0;
            digits = 0;
            if (i == s.len) break;
        } else if (s[i] >= '0' and s[i] <= '9') {
            value = value * 10 + (s[i] - '0');
            digits += 1;
        } else return false;
    }
    return part == 4;
}
const NtorResult = struct {
    keys: [92]u8,
    auth_ok: bool,
};
fn ntorClientHandshake(relay: *Relay, y_pub: *const [32]u8, auth: *const [32]u8, x_priv: *const [32]u8, x_pub: *const [32]u8, variant: c_int) ?NtorResult {
    var exp_yx: [32]u8 = undefined;
    var exp_bx: [32]u8 = undefined;
    if (!crypto.x25519(x_priv, y_pub, &exp_yx)) return null;
    if (!crypto.x25519(x_priv, &relay.ntor_key, &exp_bx)) return null;
    const protoid = "ntor-curve25519-sha256-1";
    var secret_input: abi.Buf = undefined;
    if_buf_init(&secret_input);
    defer if_buf_free(&secret_input);
    _ = if_buf_append(&secret_input, &exp_yx, 32);
    _ = if_buf_append(&secret_input, &exp_bx, 32);
    _ = if_buf_append(&secret_input, &relay.identity, 20);
    _ = if_buf_append(&secret_input, &relay.ntor_key, 32);
    _ = if_buf_append(&secret_input, x_pub, 32);
    _ = if_buf_append(&secret_input, y_pub, 32);
    _ = bufStr(&secret_input, protoid);
    var verify: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":verify").ptr, protoid.len + 7, secret_input.data.?, secret_input.len, &verify);
    var auth_input: abi.Buf = undefined;
    if_buf_init(&auth_input);
    defer if_buf_free(&auth_input);
    _ = if_buf_append(&auth_input, &verify, 32);
    _ = if_buf_append(&auth_input, &relay.identity, 20);
    _ = if_buf_append(&auth_input, &relay.ntor_key, 32);
    _ = if_buf_append(&auth_input, y_pub, 32);
    _ = if_buf_append(&auth_input, x_pub, 32);
    _ = bufStr(&auth_input, protoid);
    _ = bufStr(&auth_input, "Server");
    var expected_auth: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":mac").ptr, protoid.len + 4, auth_input.data.?, auth_input.len, &expected_auth);
    const auth_ok = c.memcmp(&expected_auth, auth, 32) == 0;
    var key_seed: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":key_extract").ptr, protoid.len + 12, secret_input.data.?, secret_input.len, &key_seed);
    var result = NtorResult{ .keys = @splat(0), .auth_ok = auth_ok };
    const m_expand = protoid ++ ":key_expand";
    _ = variant;
    _ = crypto.hkdfExpand(crypto.HASH_SHA256, &key_seed, m_expand.ptr, m_expand.len, &result.keys, 92);
    return result;
}
fn hopFromKeys(relay: *Relay, keys: *const [92]u8, window_start: i32) Hop {
    var hop: Hop = undefined;
    hop.relay = relay;
    hop.df = crypto.Sha1.init();
    hop.db = crypto.Sha1.init();
    hop.df.update(keys[0..].ptr, 20);
    hop.db.update(keys[20..].ptr, 20);
    _ = c.memcpy(&hop.kf, keys[40..].ptr, 16);
    _ = c.memcpy(&hop.kb, keys[56..].ptr, 16);
    hop.kf_counter = @splat(0);
    hop.kb_counter = @splat(0);
    hop.window = window_start;
    hop.send_window = window_start;
    hop.last_data_digest = @splat(0);
    hop.has_last_data = false;
    hop.sent_data_count = 0;
    hop.expect_digests = @splat(@splat(0));
    hop.expect_head = 0;
    hop.expect_len = 0;
    hop.expect_broken = false;
    return hop;
}
fn createCircuitToGuard(guard: *Relay, variant: c_int, err: ?[*]u8, errcap: usize) ?*Circuit {
    const params_snapshot = consensusParamsSnapshot();
    const sendme_emit_snapshot = params_snapshot.emit_min;
    const sendme_accept_snapshot = params_snapshot.accept_min;
    const circ_window_snapshot = params_snapshot.circ_window;
    if (!params_snapshot.valid) {
        abi.setErr(err, errcap, "consensus params not yet published");
        return null;
    }
    if (sendme_emit_snapshot > 1 or sendme_accept_snapshot > 1) {
        abi.setErr(err, errcap, "consensus requires unsupported SENDME version");
        return null;
    }
    const ip = abi.sliceZ(@ptrCast(&guard.ip));
    const ip_z = abi.dupeZN(ip.ptr, ip.len) orelse return null;
    defer c.free(ip_z);
    const fd = dialHost(ip_z, guard.orport, 20000) orelse {
        recordGuardResult(&guard.identity, false);
        abi.setErr(err, errcap, "tor guard connection failed");
        return null;
    };
    const opts = TlsOptions{
        .hostname = ip_z,
        .alpn = null,
        .ca_der = null,
        .ca_der_len = 0,
        .ca_pem = null,
        .ca_pem_len = 0,
        .now_unix = 0,
        .timeout_ms = 20000,
        .flags = 1 | 4 | 32 | 64 | 256 | 512 | 1024,
    };
    var tls: ?*TlsConn = null;
    const rc = if_tls_connect_fd(fd, &opts, &tls, err, errcap);
    if (rc != abi.OK) {
        recordGuardResult(&guard.identity, false);
        _ = close(fd);
        return null;
    }
    const circ = abi.create(Circuit) orelse {
        if_tls_close(tls);
        return null;
    };
    _ = c.memset(circ, 0, @sizeOf(Circuit));
    circ.tls = tls;
    circ.fd = fd;
    var id_bytes: [4]u8 = undefined;
    if (!crypto.randomBytes(&id_bytes, 4)) {
        destroyCircuit(circ);
        return null;
    }
    circ.circ_id = ((@as(u32, id_bytes[0]) << 24) | (@as(u32, id_bytes[1]) << 16) | (@as(u32, id_bytes[2]) << 8) | id_bytes[3]) | 0x80000000;
    if_buf_init(&circ.rbuf);
    circ.next_stream_id = 1;
    circ.circ_window_start = circ_window_snapshot;
    circ.sendme_emit_min = sendme_emit_snapshot;
    circ.sendme_accept_min = sendme_accept_snapshot;
    circ.guard = guard;
    circ.keys_variant = variant;
    if (linkHandshake(circ, guard, err, errcap) != abi.OK) {
        recordGuardResult(&guard.identity, false);
        destroyCircuit(circ);
        return null;
    }
    if (createHop(circ, guard, err, errcap) != abi.OK) {
        recordGuardResult(&guard.identity, false);
        destroyCircuit(circ);
        return null;
    }
    recordGuardResult(&guard.identity, true);
    return circ;
}
fn destroyCircuit(circ: *Circuit) void {
    var pi: usize = 0;
    while (pi < circ.pending_len) : (pi += 1) if_buf_free(&circ.pending[pi].data);
    circ.pending_len = 0;
    if (circ.tls) |tls| {
        _ = writeCell(circ, circ.circ_id, 4, &[_]u8{0});
        if_tls_close(tls);
    }
    if_buf_free(&circ.rbuf);
    c.free(circ);
}
fn createHop(circ: *Circuit, relay: *Relay, err: ?[*]u8, errcap: usize) c_int {
    var x_priv: [32]u8 = undefined;
    if (!crypto.randomBytes(&x_priv, 32)) return abi.ERR_IO;
    var x_pub: [32]u8 = undefined;
    if (!crypto.x25519Base(&x_priv, &x_pub)) return abi.ERR_IO;
    var payload: abi.Buf = undefined;
    if_buf_init(&payload);
    defer if_buf_free(&payload);
    var header: [4]u8 = .{ 0, 2, 0, 84 };
    _ = if_buf_append(&payload, &header, 4);
    _ = if_buf_append(&payload, &relay.identity, 20);
    _ = if_buf_append(&payload, &relay.ntor_key, 32);
    _ = if_buf_append(&payload, &x_pub, 32);
    const payload_s: []const u8 = payload.data.?[0..payload.len];
    if (!writeCell(circ, circ.circ_id, 10, payload_s)) return abi.ERR_NETWORK;
    var guard_cells: usize = 0;
    while (guard_cells < 32) : (guard_cells += 1) {
        var cell: Cell = undefined;
        if (!readCell(circ, &cell)) return abi.ERR_NETWORK;
        const cell_payload: []const u8 = if (cell.payload.data) |d| d[0..cell.payload.len] else "";
        if (cell.cmd == 11 and cell.circ_id == circ.circ_id) {
            if (cell_payload.len < 2 + 64) {
                if_buf_free(&cell.payload);
                return abi.ERR_NETWORK;
            }
            const hlen: usize = (@as(usize, cell_payload[0]) << 8) | cell_payload[1];
            if (hlen < 64 or cell_payload.len < 2 + hlen) {
                if_buf_free(&cell.payload);
                return abi.ERR_NETWORK;
            }
            const y_pub: *const [32]u8 = @ptrCast(cell_payload[2..34].ptr);
            const auth: *const [32]u8 = @ptrCast(cell_payload[34..66].ptr);
            const result = ntorClientHandshake(relay, y_pub, auth, &x_priv, &x_pub, circ.keys_variant) orelse {
                if_buf_free(&cell.payload);
                return abi.ERR_NETWORK;
            };
            if_buf_free(&cell.payload);
            if (!result.auth_ok) {
                abi.setErr(err, errcap, "ntor AUTH verification failed");
                return abi.ERR_NETWORK;
            }
            circ.hops[circ.hop_len] = hopFromKeys(relay, &result.keys, circ.circ_window_start);
            circ.hop_len += 1;
            return abi.OK;
        }
        if (cell.cmd == 4) {
            if_buf_free(&cell.payload);
            abi.setErr(err, errcap, "tor circuit destroyed by guard");
            return abi.ERR_NETWORK;
        }
        if_buf_free(&cell.payload);
    }
    return abi.ERR_NETWORK;
}
fn sendRelay(circ: *Circuit, hop_index: usize, relay_cmd: u8, stream_id: u16, data: []const u8) bool {
    if (!spinLockDeadline(&circ.write_lock, 30000)) return false;
    defer spinUnlock(&circ.write_lock);
    return sendRelayLocked(circ, hop_index, relay_cmd, stream_id, data);
}
fn sendRelayLocked(circ: *Circuit, hop_index: usize, relay_cmd: u8, stream_id: u16, data: []const u8) bool {
    if (data.len > 498) return false;
    if (hop_index >= circ.hop_len) return false;
    var payload: [509]u8 = @splat(0);
    payload[0] = relay_cmd;
    payload[1] = 0;
    payload[2] = 0;
    payload[3] = @truncate(stream_id >> 8);
    payload[4] = @truncate(stream_id);
    payload[9] = @truncate(data.len >> 8);
    payload[10] = @truncate(data.len);
    if (data.len > 0) _ = c.memcpy(payload[11..].ptr, data.ptr, data.len);
    if (relay_cmd == 2 and data.len < 498) {
        if (!crypto.randomBytes(payload[11 + data.len ..].ptr, 498 - data.len)) return false;
    }
    const hop = &circ.hops[hop_index];
    if (relay_cmd == 2 and (hop.sent_data_count + 1) % 100 == 0 and hop.expect_len >= hop.expect_digests.len) {
        hop.expect_broken = true;
        return false;
    }
    hop.df.update(&payload, 509);
    var digest: [20]u8 = undefined;
    var df_copy = hop.df;
    df_copy.final(&digest);
    if (relay_cmd == 2) {
        hop.sent_data_count += 1;
        if (hop.sent_data_count % 100 == 0) {
            if (hop.expect_len < hop.expect_digests.len) {
                hop.expect_digests[(hop.expect_head + hop.expect_len) % hop.expect_digests.len] = digest;
                hop.expect_len += 1;
            } else {
                hop.expect_broken = true;
                return false;
            }
        }
    }
    _ = c.memcpy(payload[5..].ptr, &digest, 4);
    var layer: usize = hop_index + 1;
    while (layer > 0) {
        layer -= 1;
        aesCtrCrypt(&circ.hops[layer].kf, &circ.hops[layer].kf_counter, &payload, 509);
    }
    const early = relay_cmd == 14 or relay_cmd == 34;
    return writeCell(circ, circ.circ_id, if (early) 9 else 3, &payload);
}
const RelayCell = struct {
    hop_index: usize,
    cmd: u8,
    stream_id: u16,
    data: abi.Buf,
};
fn recvRelay(circ: *Circuit, out: *RelayCell) bool {
    if (circ.pending_len > 0) {
        const cell = circ.pending[0];
        if (circ.pending_len > 1) _ = c.memmove(&circ.pending[0], &circ.pending[1], (circ.pending_len - 1) * @sizeOf(PendingCell));
        circ.pending_len -= 1;
        out.hop_index = cell.hop_index;
        out.cmd = cell.cmd;
        out.stream_id = cell.stream_id;
        out.data = cell.data;
        return true;
    }
    return recvRelayWire(circ, out);
}
fn recvRelayWire(circ: *Circuit, out: *RelayCell) bool {
    var guard_cells: usize = 0;
    while (guard_cells < 100000) : (guard_cells += 1) {
        var cell: Cell = undefined;
        if (!readCell(circ, &cell)) return false;
        if (cell.cmd == 0 or cell.cmd == 128) {
            if_buf_free(&cell.payload);
            continue;
        }
        if (cell.circ_id != circ.circ_id) {
            if_buf_free(&cell.payload);
            return false;
        }
        if (cell.cmd == 4) {
            if_buf_free(&cell.payload);
            return false;
        }
        if (cell.cmd != 3 and cell.cmd != 9) {
            if_buf_free(&cell.payload);
            continue;
        }
        if (cell.payload.len != 509) {
            if_buf_free(&cell.payload);
            return false;
        }
        var payload: [509]u8 = undefined;
        _ = c.memcpy(&payload, cell.payload.data.?, 509);
        if_buf_free(&cell.payload);
        var hop_index: usize = 0;
        var recognized = false;
        var recognized_digest: [20]u8 = @splat(0);
        while (hop_index < circ.hop_len) : (hop_index += 1) {
            aesCtrCrypt(&circ.hops[hop_index].kb, &circ.hops[hop_index].kb_counter, &payload, 509);
            if (payload[1] == 0 and payload[2] == 0) {
                var check: [509]u8 = payload;
                const expected = check[5..9].*;
                _ = c.memset(check[5..].ptr, 0, 4);
                var db_copy = circ.hops[hop_index].db;
                db_copy.update(&check, 509);
                var digest: [20]u8 = undefined;
                db_copy.final(&digest);
                if (c.memcmp(&digest, &expected, 4) == 0) {
                    circ.hops[hop_index].db.update(&check, 509);
                    recognized_digest = digest;
                    recognized = true;
                    break;
                }
            }
        }
        if (!recognized) return false;
        out.hop_index = hop_index;
        out.cmd = payload[0];
        out.stream_id = (@as(u16, payload[3]) << 8) | payload[4];
        const data_len: usize = (@as(usize, payload[9]) << 8) | payload[10];
        if (data_len > 498) return false;
        if_buf_init(&out.data);
        if (data_len > 0) {
            if (if_buf_append(&out.data, payload[11..].ptr, data_len) != abi.OK) return false;
        }
        if (out.cmd == 5) {
            const sd: []const u8 = if (out.data.data) |d| d[0..out.data.len] else "";
            if (out.stream_id == 0) {
                const version: i32 = if (sd.len == 0) 0 else sd[0];
                if (version == 0 and sd.len != 0) {
                    if_buf_free(&out.data);
                    return false;
                }
                if (version < circ.sendme_accept_min or version > 1) {
                    if_buf_free(&out.data);
                    return false;
                }
                const hop = &circ.hops[hop_index];
                if (version == 0) {
                    if (hop.expect_len > 0) {
                        hop.expect_head = (hop.expect_head + 1) % hop.expect_digests.len;
                        hop.expect_len -= 1;
                    }
                } else {
                    if (sd.len != 23) {
                        if_buf_free(&out.data);
                        return false;
                    }
                    const data_len_field: usize = (@as(usize, sd[1]) << 8) | sd[2];
                    if (data_len_field != 20) {
                        if_buf_free(&out.data);
                        return false;
                    }
                    if (hop.expect_broken or hop.expect_len == 0 or c.memcmp(&hop.expect_digests[hop.expect_head], sd[3..23].ptr, 20) != 0) {
                        if_buf_free(&out.data);
                        return false;
                    }
                    hop.expect_head = (hop.expect_head + 1) % hop.expect_digests.len;
                    hop.expect_len -= 1;
                }
                if (@atomicLoad(i32, &circ.hops[hop_index].send_window, .acquire) > circ.circ_window_start - 100) {
                    if_buf_free(&out.data);
                    return false;
                }
                _ = @atomicRmw(i32, &circ.hops[hop_index].send_window, .Add, 100, .acq_rel);
            } else {
                if (sd.len != 0) {
                    if_buf_free(&out.data);
                    return false;
                }
                const sw = findStream(circ, out.stream_id) orelse {
                    if_buf_free(&out.data);
                    return false;
                };
                if (@atomicLoad(i32, &sw.send_window, .acquire) > 450) {
                    if_buf_free(&out.data);
                    return false;
                }
                _ = @atomicRmw(i32, &sw.send_window, .Add, 50, .acq_rel);
            }
            if_buf_free(&out.data);
            continue;
        }
        if (out.cmd == 2) {
            circ.hops[hop_index].last_data_digest = recognized_digest;
            circ.hops[hop_index].has_last_data = true;
            circ.hops[hop_index].window -= 1;
            if (circ.hops[hop_index].window < 0) {
                if_buf_free(&out.data);
                return false;
            }
            if (circ.hops[hop_index].window <= @max(circ.circ_window_start - 100, 0)) {
                circ.hops[hop_index].window += 100;
                var sm: [23]u8 = @splat(0);
                sm[0] = 1;
                sm[2] = 20;
                _ = c.memcpy(sm[3..].ptr, &circ.hops[hop_index].last_data_digest, 20);
                if (!sendRelay(circ, hop_index, 5, 0, &sm)) {
                    if_buf_free(&out.data);
                    return false;
                }
            }
            if (out.stream_id != 0) {
                const sw = findStream(circ, out.stream_id) orelse {
                    if_buf_free(&out.data);
                    return false;
                };
                sw.last_data_digest = recognized_digest;
                sw.has_last_data = true;
                sw.window -= 1;
                if (sw.window < 0) {
                    if_buf_free(&out.data);
                    return false;
                }
                if (sw.window <= 450) {
                    sw.window += 50;
                    if (!sendRelay(circ, hop_index, 5, out.stream_id, "")) {
                        if_buf_free(&out.data);
                        return false;
                    }
                }
            }
        }
        if (out.cmd == 3 and out.stream_id != 0) {
            removeStream(circ, out.stream_id);
        }
        return true;
    }
    return false;
}
fn extendCircuit(circ: *Circuit, relay: *Relay, err: ?[*]u8, errcap: usize) c_int {
    var x_priv: [32]u8 = undefined;
    if (!crypto.randomBytes(&x_priv, 32)) return abi.ERR_IO;
    var x_pub: [32]u8 = undefined;
    if (!crypto.x25519Base(&x_priv, &x_pub)) return abi.ERR_IO;
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    const ip = abi.sliceZ(@ptrCast(&relay.ip));
    var ip_bytes: [4]u8 = .{ 0, 0, 0, 0 };
    const has_ipv4 = parseIpv4(ip, &ip_bytes);
    var nspec: u8 = 1;
    if (has_ipv4) nspec += 1;
    if (relay.has_ed) nspec += 1;
    _ = if_buf_append_char(&data, nspec);
    if (has_ipv4) {
        var spec: [8]u8 = .{ 0, 6, ip_bytes[0], ip_bytes[1], ip_bytes[2], ip_bytes[3], @truncate(@as(u32, @bitCast(relay.orport)) >> 8), @truncate(@as(u32, @bitCast(relay.orport))) };
        _ = if_buf_append(&data, &spec, 8);
    }
    var legacy_spec: [2]u8 = .{ 2, 20 };
    _ = if_buf_append(&data, &legacy_spec, 2);
    _ = if_buf_append(&data, &relay.identity, 20);
    if (relay.has_ed) {
        var ed_spec: [2]u8 = .{ 3, 32 };
        _ = if_buf_append(&data, &ed_spec, 2);
        _ = if_buf_append(&data, &relay.ed25519_id, 32);
    }
    var handshake_header: [4]u8 = .{ 0, 2, 0, 84 };
    _ = if_buf_append(&data, &handshake_header, 4);
    _ = if_buf_append(&data, &relay.identity, 20);
    _ = if_buf_append(&data, &relay.ntor_key, 32);
    _ = if_buf_append(&data, &x_pub, 32);
    const data_s: []const u8 = data.data.?[0..data.len];
    if (!sendRelay(circ, circ.hop_len - 1, 14, 0, data_s)) return abi.ERR_NETWORK;
    var guard_cells: usize = 0;
    while (guard_cells < 64) : (guard_cells += 1) {
        var relay_cell: RelayCell = undefined;
        if (!recvRelay(circ, &relay_cell)) {
            abi.setErr(err, errcap, "tor EXTEND2 failed");
            return abi.ERR_NETWORK;
        }
        const cell_data: []const u8 = if (relay_cell.data.data) |d| d[0..relay_cell.data.len] else "";
        if (relay_cell.cmd == 15 and relay_cell.hop_index == circ.hop_len - 1 and relay_cell.stream_id == 0) {
            if (cell_data.len < 2 + 64) {
                if_buf_free(&relay_cell.data);
                return abi.ERR_NETWORK;
            }
            const hlen: usize = (@as(usize, cell_data[0]) << 8) | cell_data[1];
            if (hlen < 64 or cell_data.len < 2 + hlen) {
                if_buf_free(&relay_cell.data);
                return abi.ERR_NETWORK;
            }
            const y_pub: *const [32]u8 = @ptrCast(cell_data[2..34].ptr);
            const auth: *const [32]u8 = @ptrCast(cell_data[34..66].ptr);
            const result = ntorClientHandshake(relay, y_pub, auth, &x_priv, &x_pub, circ.keys_variant) orelse {
                if_buf_free(&relay_cell.data);
                return abi.ERR_NETWORK;
            };
            if_buf_free(&relay_cell.data);
            if (!result.auth_ok) {
                abi.setErr(err, errcap, "ntor EXTEND2 AUTH verification failed");
                return abi.ERR_NETWORK;
            }
            circ.hops[circ.hop_len] = hopFromKeys(relay, &result.keys, circ.circ_window_start);
            circ.hop_len += 1;
            return abi.OK;
        }
        if (relay_cell.cmd == 9 and relay_cell.hop_index == circ.hop_len - 1 and relay_cell.stream_id == 0) {
            if_buf_free(&relay_cell.data);
            abi.setErr(err, errcap, "tor circuit truncated during EXTEND2");
            return abi.ERR_NETWORK;
        }
        if_buf_free(&relay_cell.data);
    }
    return abi.ERR_NETWORK;
}
fn buildCircuit(relays: []const *Relay, variant: c_int, err: ?[*]u8, errcap: usize) ?*Circuit {
    if (relays.len == 0 or relays.len > 8) return null;
    var bi: usize = 0;
    while (bi < relays.len) : (bi += 1) {
        if (relays[bi].orport < 1 or relays[bi].orport > 65535) return null;
        var bj: usize = bi + 1;
        while (bj < relays.len) : (bj += 1) {
            if (c.memcmp(&relays[bi].identity, &relays[bj].identity, 20) == 0) return null;
            if (sameSlash16(relays[bi], relays[bj])) return null;
        }
    }
    const circ = createCircuitToGuard(relays[0], variant, err, errcap) orelse return null;
    var i: usize = 1;
    while (i < relays.len) : (i += 1) {
        if (extendCircuit(circ, relays[i], err, errcap) != abi.OK) {
            destroyCircuit(circ);
            return null;
        }
    }
    return circ;
}
fn streamBegin(circ: *Circuit, host: []const u8, port: c_int, err: ?[*]u8, errcap: usize) ?u16 {
    if (host.len == 0 or host.len > 255 or port < 1 or port > 65535) {
        abi.setErr(err, errcap, "invalid Tor stream target");
        return null;
    }
    for (host) |ch| {
        if (ch <= ' ' or ch == 0x7F or ch == '/' or ch == '@') {
            abi.setErr(err, errcap, "invalid Tor stream target");
            return null;
        }
    }
    const stream_id = allocStreamId(circ) orelse return null;
    if (!registerStream(circ, stream_id)) {
        abi.setErr(err, errcap, "tor stream table full");
        return null;
    }
    var data: abi.Buf = undefined;
    if_buf_init(&data);
    defer if_buf_free(&data);
    const is_ipv6 = indexOf(host, ":") != null;
    if (is_ipv6) _ = if_buf_append_char(&data, '[');
    _ = bufStr(&data, host);
    if (is_ipv6) _ = if_buf_append_char(&data, ']');
    _ = if_buf_appendf(&data, ":%d", port);
    _ = if_buf_append_char(&data, 0);
    var flags: [4]u8 = .{ 0, 0, 0, 0 };
    _ = if_buf_append(&data, &flags, 4);
    const data_s: []const u8 = data.data.?[0..data.len];
    if (!sendRelay(circ, circ.hop_len - 1, 1, stream_id, data_s)) {
        removeStream(circ, stream_id);
        return null;
    }
    var guard_cells: usize = 0;
    while (guard_cells < 128) : (guard_cells += 1) {
        var relay_cell: RelayCell = undefined;
        if (!recvRelay(circ, &relay_cell)) {
            removeStream(circ, stream_id);
            abi.setErr(err, errcap, "tor stream BEGIN failed");
            return null;
        }
        const cmd = relay_cell.cmd;
        const sid = relay_cell.stream_id;
        const hop_ok = relay_cell.hop_index == circ.hop_len - 1;
        if_buf_free(&relay_cell.data);
        if (hop_ok and sid == stream_id and cmd == 4) return stream_id;
        if (hop_ok and sid == stream_id and cmd == 3) {
            abi.setErr(err, errcap, "tor stream BEGIN rejected by exit");
            return null;
        }
        if (hop_ok and sid == stream_id and cmd == 2) {
            removeStream(circ, stream_id);
            abi.setErr(err, errcap, "tor stream DATA before CONNECTED");
            return null;
        }
        if (cmd == 9 and relay_cell.hop_index == circ.hop_len - 1 and sid == 0) {
            removeStream(circ, stream_id);
            abi.setErr(err, errcap, "tor circuit truncated");
            return null;
        }
    }
    removeStream(circ, stream_id);
    return null;
}
fn streamSendWindowReady(circ: *Circuit, stream_id: u16) bool {
    if (circ.hop_len == 0) return false;
    if (@atomicLoad(i32, &circ.hops[circ.hop_len - 1].send_window, .acquire) <= 0) return false;
    const sw = findStream(circ, stream_id) orelse return false;
    return @atomicLoad(i32, &sw.send_window, .acquire) > 0;
}
fn streamSend(circ: *Circuit, stream_id: u16, data: []const u8) bool {
    if (findStream(circ, stream_id) == null) return false;
    var pos: usize = 0;
    while (pos < data.len) {
        var last_progress_ms = nowMs();
        var last_window_sum: i64 = -1;
        while (!streamSendWindowReady(circ, stream_id)) {
            var window_sum: i64 = 0;
            if (circ.hop_len > 0) window_sum += @atomicLoad(i32, &circ.hops[circ.hop_len - 1].send_window, .acquire);
            if (findStream(circ, stream_id)) |sw0| window_sum += @atomicLoad(i32, &sw0.send_window, .acquire);
            if (window_sum != last_window_sum) {
                last_window_sum = window_sum;
                last_progress_ms = nowMs();
            }
            if (nowMs() - last_progress_ms > 120000) return false;
            if (@atomicLoad(i32, &circ.pump_active, .acquire) > 0) {
                _ = usleep(1000);
            } else {
                var relay_cell: RelayCell = undefined;
                if (!recvRelayWire(circ, &relay_cell)) return false;
                if (circ.pending_len >= 512) {
                    if_buf_free(&relay_cell.data);
                    return false;
                }
                circ.pending[circ.pending_len] = .{ .hop_index = relay_cell.hop_index, .cmd = relay_cell.cmd, .stream_id = relay_cell.stream_id, .data = relay_cell.data };
                circ.pending_len += 1;
            }
        }
        const take = @min(498, data.len - pos);
        _ = @atomicRmw(i32, &circ.hops[circ.hop_len - 1].send_window, .Sub, 1, .acq_rel);
        if (findStream(circ, stream_id)) |sw| {
            _ = @atomicRmw(i32, &sw.send_window, .Sub, 1, .acq_rel);
        }
        if (!sendRelay(circ, circ.hop_len - 1, 2, stream_id, data[pos .. pos + take])) return false;
        pos += take;
    }
    return true;
}
fn streamRecvUntilClose(circ: *Circuit, stream_id: u16, out: *abi.Buf, max_bytes: usize) c_int {
    var guard_cells: usize = 0;
    while (guard_cells < 100000) : (guard_cells += 1) {
        var relay_cell: RelayCell = undefined;
        if (!recvRelay(circ, &relay_cell)) return abi.ERR_NETWORK;
        const cmd = relay_cell.cmd;
        const sid = relay_cell.stream_id;
        if (sid == stream_id and cmd == 2) {
            if (out.len + relay_cell.data.len > max_bytes) {
                if_buf_free(&relay_cell.data);
                return abi.ERR_INVALID;
            }
            if (relay_cell.data.len > 0) {
                const rc = if_buf_append(out, relay_cell.data.data, relay_cell.data.len);
                if (rc != abi.OK) {
                    if_buf_free(&relay_cell.data);
                    return rc;
                }
            }
        }
        if_buf_free(&relay_cell.data);
        if (sid == stream_id and cmd == 3) return abi.OK;
    }
    return abi.ERR_NETWORK;
}

export fn if_tor_onion_address_parse(address: ?[*:0]const u8, out_pubkey: ?[*]u8) callconv(.c) c_int {
    var host = abi.sliceZ(address);
    if (indexOf(host, "://")) |at| host = host[at + 3 ..];
    if (indexOf(host, "@")) |at| host = host[at + 1 ..];
    if (indexOf(host, "/")) |slash| host = host[0..slash];
    if (indexOf(host, "?")) |q| host = host[0..q];
    if (indexOf(host, "#")) |h| host = host[0..h];
    if (indexOf(host, ":")) |colon| host = host[0..colon];
    while (host.len > 0 and host[host.len - 1] == '.') host = host[0 .. host.len - 1];
    if (host.len > 6 and ciEq(host[host.len - 6 ..], ".onion")) host = host[0 .. host.len - 6];
    if (indexOf(host, ".")) |_| {
        var label_start: usize = 0;
        var li: usize = 0;
        while (li < host.len) : (li += 1) {
            if (host[li] == '.') {
                if (li == label_start) return abi.ERR_PARSE;
                label_start = li + 1;
            }
        }
        if (label_start >= host.len) return abi.ERR_PARSE;
        host = host[label_start..];
    }
    if (host.len != 56) return abi.ERR_PARSE;
    var decoded: abi.Buf = undefined;
    if_buf_init(&decoded);
    defer if_buf_free(&decoded);
    if (!base32Decode(&decoded, host)) return abi.ERR_PARSE;
    if (decoded.len != 35) return abi.ERR_PARSE;
    const bytes = decoded.data.?[0..35];
    if (bytes[34] != 3) return abi.ERR_PARSE;
    var hash_input: abi.Buf = undefined;
    if_buf_init(&hash_input);
    defer if_buf_free(&hash_input);
    _ = bufStr(&hash_input, ".onion checksum");
    _ = if_buf_append(&hash_input, bytes, 32);
    _ = if_buf_append_char(&hash_input, 3);
    var digest: [32]u8 = undefined;
    sha3_256(hash_input.data.?[0..hash_input.len], &digest);
    if (digest[0] != bytes[32] or digest[1] != bytes[33]) return abi.ERR_PARSE;
    if (out_pubkey) |o| _ = c.memcpy(o, bytes, 32);
    return abi.OK;
}
fn onionBlindedKey(pubkey: *const [32]u8, shared_random: *const [32]u8, period_num: i64, period_len_min: i64, out: *[32]u8) bool {
    var blind_input: abi.Buf = undefined;
    if_buf_init(&blind_input);
    defer if_buf_free(&blind_input);
    _ = bufStr(&blind_input, "key-blind");
    _ = if_buf_append(&blind_input, pubkey, 32);
    _ = if_buf_append(&blind_input, shared_random, 32);
    var num_bytes: [8]u8 = undefined;
    var len_bytes: [8]u8 = undefined;
    storeBe64(&num_bytes, @bitCast(period_num));
    storeBe64(&len_bytes, @bitCast(period_len_min));
    _ = if_buf_append(&blind_input, &num_bytes, 8);
    _ = if_buf_append(&blind_input, &len_bytes, 8);
    var blind_param: [32]u8 = undefined;
    sha3_256(blind_input.data.?[0..blind_input.len], &blind_param);
    var h_input: abi.Buf = undefined;
    if_buf_init(&h_input);
    defer if_buf_free(&h_input);
    _ = bufStr(&h_input, "Derive temporary signing key");
    _ = if_buf_append(&h_input, pubkey, 32);
    _ = if_buf_append(&h_input, &blind_param, 32);
    var h: [32]u8 = undefined;
    sha3_256(h_input.data.?[0..h_input.len], &h);
    h[0] &= 248;
    h[31] &= 63;
    h[31] |= 64;
    return ed25519Blind(pubkey, &h, out);
}
fn storeBe64(out: *[8]u8, v: u64) void {
    var i: usize = 0;
    while (i < 8) : (i += 1) out[i] = @truncate(v >> @intCast(56 - i * 8));
}
fn timePeriodNum(now: i64, period_len_min: i64) i64 {
    return @divFloor(now - 12 * 3600, period_len_min * 60);
}
fn hsdirIndex(blinded: *const [32]u8, replica: i64, period_len_min: i64, period_num: i64, out: *[32]u8) void {
    var input: abi.Buf = undefined;
    if_buf_init(&input);
    defer if_buf_free(&input);
    _ = bufStr(&input, "store-at-idx");
    _ = if_buf_append(&input, blinded, 32);
    var replica_bytes: [8]u8 = undefined;
    var len_bytes: [8]u8 = undefined;
    var num_bytes: [8]u8 = undefined;
    storeBe64(&replica_bytes, @bitCast(replica));
    storeBe64(&len_bytes, @bitCast(period_len_min));
    storeBe64(&num_bytes, @bitCast(period_num));
    _ = if_buf_append(&input, &replica_bytes, 8);
    _ = if_buf_append(&input, &len_bytes, 8);
    _ = if_buf_append(&input, &num_bytes, 8);
    sha3_256(input.data.?[0..input.len], out);
}
fn relayHsdirIndex(relay: *Relay, shared_random: *const [32]u8, period_num: i64, period_len_min: i64, out: *[32]u8) void {
    var input: abi.Buf = undefined;
    if_buf_init(&input);
    defer if_buf_free(&input);
    _ = bufStr(&input, "node-idx");
    _ = if_buf_append(&input, &relay.ed25519_id, 32);
    _ = if_buf_append(&input, shared_random, 32);
    var num_bytes: [8]u8 = undefined;
    var len_bytes: [8]u8 = undefined;
    storeBe64(&num_bytes, @bitCast(period_num));
    storeBe64(&len_bytes, @bitCast(period_len_min));
    _ = if_buf_append(&input, &num_bytes, 8);
    _ = if_buf_append(&input, &len_bytes, 8);
    sha3_256(input.data.?[0..input.len], out);
}
fn compareBytes(a: *const [32]u8, b: *const [32]u8) c_int {
    var i: usize = 0;
    while (i < 32) : (i += 1) {
        if (a[i] < b[i]) return -1;
        if (a[i] > b[i]) return 1;
    }
    return 0;
}
const IntroPoint = struct {
    link_specs: abi.Buf,
    auth_key: [32]u8,
    enc_key: [32]u8,
    relay: ?*Relay,
};
const OnionDesc = struct {
    blinded_key: [32]u8,
    signing_key: [32]u8,
    revision: i64,
    service_ntor_key: [32]u8,
    has_service_ntor: bool,
    intros: [16]IntroPoint,
    intro_len: usize,
};
fn freeOnionDesc(desc: *OnionDesc) void {
    var i: usize = 0;
    while (i < desc.intro_len) : (i += 1) if_buf_free(&desc.intros[i].link_specs);
}
fn descriptorDecryptLayer(blob: []const u8, secret_data: []const u8, info: []const u8, out: *abi.Buf) bool {
    if (blob.len < 16 + 32) return false;
    const salt = blob[0..16];
    const mac = blob[blob.len - 32 ..];
    const ciphertext = blob[16 .. blob.len - 32];
    var kdf_input: abi.Buf = undefined;
    if_buf_init(&kdf_input);
    defer if_buf_free(&kdf_input);
    _ = bufStr(&kdf_input, secret_data);
    _ = if_buf_append(&kdf_input, salt.ptr, 16);
    var keys: [80]u8 = undefined;
    _ = crypto.hkdf(crypto.HASH_SHA256, info.ptr, info.len, kdf_input.data.?, kdf_input.len, info.ptr, info.len, &keys, 80);
    var mac_input: abi.Buf = undefined;
    if_buf_init(&mac_input);
    defer if_buf_free(&mac_input);
    _ = if_buf_append(&mac_input, keys[64..].ptr, 16);
    var salt_len_bytes: [8]u8 = undefined;
    storeBe64(&salt_len_bytes, 16);
    _ = if_buf_append(&mac_input, &salt_len_bytes, 8);
    _ = if_buf_append(&mac_input, salt.ptr, 16);
    _ = bufStr(&mac_input, ciphertext);
    var expected_mac: [32]u8 = undefined;
    sha3_256(mac_input.data.?[0..mac_input.len], &expected_mac);
    if (c.memcmp(&expected_mac, mac.ptr, 32) != 0) return false;
    const plain = abi.allocBytes(if (ciphertext.len == 0) 1 else ciphertext.len) orelse return false;
    defer c.free(plain);
    if (ciphertext.len > 0) _ = c.memcpy(plain, ciphertext.ptr, ciphertext.len);
    var counter: [16]u8 = undefined;
    _ = c.memcpy(&counter, keys[32..].ptr, 16);
    aes256CtrCrypt(keys[0..32], &counter, plain, ciphertext.len);
    return if_buf_append(out, plain, ciphertext.len) == abi.OK;
}
fn aes256CtrCrypt(key: []const u8, counter: *[16]u8, data: [*]u8, len: usize) void {
    var pos: usize = 0;
    while (pos < len) {
        var block: [16]u8 = undefined;
        _ = crypto.aesEncryptBlock(key.ptr, 32, counter, &block);
        const take = @min(16, len - pos);
        var i: usize = 0;
        while (i < take) : (i += 1) data[pos + i] ^= block[i];
        var j: usize = 16;
        while (j > 0) {
            j -= 1;
            counter[j] +%= 1;
            if (counter[j] != 0) break;
        }
        pos += take;
    }
}
fn extractMessageBlock(text: []const u8, after: []const u8, out: *abi.Buf) bool {
    const start = indexOf(text, after) orelse return false;
    const begin = indexOf(text[start..], "-----BEGIN MESSAGE-----") orelse return false;
    const content_start = start + begin + 23;
    const end_rel = indexOf(text[content_start..], "-----END MESSAGE-----") orelse return false;
    return base64Decode(out, text[content_start .. content_start + end_rel]);
}
export fn if_tor_verify_descriptor_signature(text: ?[*]const u8, text_len: usize, signing_key: ?[*]const u8) callconv(.c) c_int {
    const t = (text orelse return abi.ERR_INVALID)[0..text_len];
    const key_given = signing_key orelse return abi.ERR_INVALID;
    var key: [32]u8 = undefined;
    _ = c.memcpy(&key, key_given, 32);
    const sig_at = indexOf(t, "\nsignature\n") orelse return abi.ERR_PARSE;
    var sig_blob: abi.Buf = undefined;
    if_buf_init(&sig_blob);
    defer if_buf_free(&sig_blob);
    const begin = indexOf(t[sig_at..], "-----BEGIN SIGNATURE-----") orelse return abi.ERR_PARSE;
    const content_start = sig_at + begin + 25;
    const end_rel = indexOf(t[content_start..], "-----END SIGNATURE-----") orelse return abi.ERR_PARSE;
    if (!base64Decode(&sig_blob, t[content_start .. content_start + end_rel]) or sig_blob.len != 64) return abi.ERR_PARSE;
    const signature: *const [64]u8 = @ptrCast(sig_blob.data.?);
    var msg: abi.Buf = undefined;
    if_buf_init(&msg);
    defer if_buf_free(&msg);
    _ = bufStr(&msg, t[0 .. sig_at + 1]);
    _ = bufStr(&msg, "signature\n");
    const msg_s: []const u8 = if (msg.data) |d| d[0..msg.len] else "";
    return if (ed25519Verify(&key, msg_s, signature)) abi.OK else abi.ERR_NETWORK;
}
fn parseDescriptor(text: []const u8, pubkey: *const [32]u8, blinded: *const [32]u8, desc: *OnionDesc, err: ?[*]u8, errcap: usize) c_int {
    _ = c.memset(desc, 0, @sizeOf(OnionDesc));
    desc.blinded_key = blinded.*;
    var revision: i64 = 0;
    if (indexOf(text, "descriptor-lifetime")) |at| {
        revision = parseIntSlice(trim(text[at + 19 .. @min(text.len, at + 40)]));
    }
    if (indexOf(text, "revision-counter")) |at| {
        var line_end = at;
        while (line_end < text.len and text[line_end] != '\n') line_end += 1;
        var fields: [16][]const u8 = undefined;
        const n = splitFields(text[at..line_end], &fields);
        if (n >= 2) revision = parseIntSlice(fields[1]);
    }
    desc.revision = revision;
    var cert_blob: abi.Buf = undefined;
    if_buf_init(&cert_blob);
    defer if_buf_free(&cert_blob);
    if (!extractMessageBlock(text, "descriptor-signing-key-cert", &cert_blob)) {
        abi.setErr(err, errcap, "onion descriptor signing key certificate missing");
        return abi.ERR_PARSE;
    }
    {
        const cert_data: []const u8 = if (cert_blob.data) |d| d[0..cert_blob.len] else "";
        const parsed = parseEdCert(cert_data) orelse {
            abi.setErr(err, errcap, "onion descriptor signing key certificate malformed");
            return abi.ERR_PARSE;
        };
        if (parsed.cert_type != 8) {
            abi.setErr(err, errcap, "onion descriptor signing key certificate has wrong type");
            return abi.ERR_PARSE;
        }
        if (parsed.expires_unix != 0 and parsed.expires_unix < time(null) - 86400) {
            abi.setErr(err, errcap, "onion descriptor signing key certificate expired");
            return abi.ERR_NETWORK;
        }
        if (parsed.signer_key) |sk| {
            if (c.memcmp(&sk, blinded, 32) != 0) {
                abi.setErr(err, errcap, "onion descriptor signing key certificate signer mismatch");
                return abi.ERR_NETWORK;
            }
        }
        desc.signing_key = parsed.subject_key;
        if (!ed25519Verify(blinded, parsed.signed_data, &parsed.signature)) {
            abi.setErr(err, errcap, "onion descriptor signing key certificate verification failed");
            return abi.ERR_NETWORK;
        }
    }
    {
        const sig_at = indexOf(text, "\nsignature\n") orelse {
            abi.setErr(err, errcap, "onion descriptor signature missing");
            return abi.ERR_PARSE;
        };
        var sig_blob: abi.Buf = undefined;
        if_buf_init(&sig_blob);
        defer if_buf_free(&sig_blob);
        const begin = indexOf(text[sig_at..], "-----BEGIN SIGNATURE-----") orelse return abi.ERR_PARSE;
        const content_start = sig_at + begin + 25;
        const end_rel = indexOf(text[content_start..], "-----END SIGNATURE-----") orelse return abi.ERR_PARSE;
        if (!base64Decode(&sig_blob, text[content_start .. content_start + end_rel]) or sig_blob.len != 64) {
            abi.setErr(err, errcap, "onion descriptor signature malformed");
            return abi.ERR_PARSE;
        }
        const signature: *const [64]u8 = @ptrCast(sig_blob.data.?);
        var msg: abi.Buf = undefined;
        if_buf_init(&msg);
        defer if_buf_free(&msg);
        _ = bufStr(&msg, text[0 .. sig_at + 1]);
        _ = bufStr(&msg, "signature\n");
        const msg_s: []const u8 = if (msg.data) |d| d[0..msg.len] else "";
        const verified = ed25519Verify(&desc.signing_key, msg_s, signature);
        if (!verified) {
            abi.setErr(err, errcap, "onion descriptor signature verification failed");
            return abi.ERR_NETWORK;
        }
    }
    var credential_input: abi.Buf = undefined;
    if_buf_init(&credential_input);
    defer if_buf_free(&credential_input);
    _ = bufStr(&credential_input, "credential");
    _ = if_buf_append(&credential_input, pubkey, 32);
    var credential: [32]u8 = undefined;
    sha3_256(credential_input.data.?[0..credential_input.len], &credential);
    var sub_input: abi.Buf = undefined;
    if_buf_init(&sub_input);
    defer if_buf_free(&sub_input);
    _ = bufStr(&sub_input, "subcredential");
    _ = if_buf_append(&sub_input, &credential, 32);
    _ = if_buf_append(&sub_input, blinded, 32);
    var subcredential: [32]u8 = undefined;
    sha3_256(sub_input.data.?[0..sub_input.len], &subcredential);
    var secret_data: abi.Buf = undefined;
    if_buf_init(&secret_data);
    defer if_buf_free(&secret_data);
    _ = if_buf_append(&secret_data, blinded, 32);
    _ = if_buf_append(&secret_data, &subcredential, 32);
    var revision_bytes: [8]u8 = undefined;
    storeBe64(&revision_bytes, @bitCast(revision));
    _ = if_buf_append(&secret_data, &revision_bytes, 8);
    const secret_s: []const u8 = secret_data.data.?[0..secret_data.len];
    var super_blob: abi.Buf = undefined;
    if_buf_init(&super_blob);
    defer if_buf_free(&super_blob);
    if (!extractMessageBlock(text, "superencrypted", &super_blob)) {
        abi.setErr(err, errcap, "onion descriptor superencrypted layer missing");
        return abi.ERR_PARSE;
    }
    var middle: abi.Buf = undefined;
    if_buf_init(&middle);
    defer if_buf_free(&middle);
    const super_s: []const u8 = if (super_blob.data) |d| d[0..super_blob.len] else "";
    if (!descriptorDecryptLayer(super_s, secret_s, "hsdir-superencrypted-data", &middle)) {
        abi.setErr(err, errcap, "onion descriptor outer layer decryption failed");
        return abi.ERR_NETWORK;
    }
    const middle_s: []const u8 = if (middle.data) |d| d[0..middle.len] else "";
    var encrypted_blob: abi.Buf = undefined;
    if_buf_init(&encrypted_blob);
    defer if_buf_free(&encrypted_blob);
    if (!extractMessageBlock(middle_s, "encrypted", &encrypted_blob)) {
        abi.setErr(err, errcap, "onion descriptor encrypted layer missing");
        return abi.ERR_PARSE;
    }
    var inner: abi.Buf = undefined;
    if_buf_init(&inner);
    defer if_buf_free(&inner);
    const encrypted_s: []const u8 = if (encrypted_blob.data) |d| d[0..encrypted_blob.len] else "";
    if (!descriptorDecryptLayer(encrypted_s, secret_s, "hsdir-encrypted-data", &inner)) {
        abi.setErr(err, errcap, "onion descriptor inner layer decryption failed");
        return abi.ERR_NETWORK;
    }
    const inner_s: []const u8 = if (inner.data) |d| d[0..inner.len] else "";
    return parseInnerDescriptor(inner_s, blinded, desc, err, errcap);
}
fn parseInnerDescriptor(text: []const u8, blinded: *const [32]u8, desc: *OnionDesc, err: ?[*]u8, errcap: usize) c_int {
    var current: ?*IntroPoint = null;
    var pos: usize = 0;
    while (pos < text.len) {
        var end = pos;
        while (end < text.len and text[end] != '\n') end += 1;
        const line = trim(text[pos..end]);
        const line_start = pos;
        pos = end + 1;
        if (startsCi(line, "onion-key ntor ")) {
            var decoded: abi.Buf = undefined;
            if_buf_init(&decoded);
            defer if_buf_free(&decoded);
            if (base64Decode(&decoded, trim(line[15..])) and decoded.len == 32) {
                _ = c.memcpy(&desc.service_ntor_key, decoded.data.?, 32);
                desc.has_service_ntor = true;
            }
        } else if (startsCi(line, "introduction-point ")) {
            if (desc.intro_len >= 16) continue;
            const intro = &desc.intros[desc.intro_len];
            _ = c.memset(intro, 0, @sizeOf(IntroPoint));
            if_buf_init(&intro.link_specs);
            _ = base64Decode(&intro.link_specs, trim(line[19..]));
            desc.intro_len += 1;
            current = intro;
        } else if (current != null and startsCi(line, "onion-key ntor ")) {
            var decoded: abi.Buf = undefined;
            if_buf_init(&decoded);
            defer if_buf_free(&decoded);
            if (base64Decode(&decoded, trim(line[15..])) and decoded.len == 32) {
                if (!desc.has_service_ntor) {
                    _ = c.memcpy(&desc.service_ntor_key, decoded.data.?, 32);
                    desc.has_service_ntor = true;
                }
            }
        } else if (current != null and startsCi(line, "auth-key")) {
            var cert_blob: abi.Buf = undefined;
            if_buf_init(&cert_blob);
            defer if_buf_free(&cert_blob);
            if (extractMessageBlock(text[line_start..], "auth-key", &cert_blob)) {
                const cert_data: []const u8 = if (cert_blob.data) |d| d[0..cert_blob.len] else "";
                if (parseEdCert(cert_data)) |parsed| {
                    if (parsed.expires_unix != 0 and parsed.expires_unix < time(null) - 86400) {
                        abi.setErr(err, errcap, "onion introduction point auth certificate expired");
                        return abi.ERR_NETWORK;
                    }
                    if (parsed.signer_key) |sk| {
                        if (c.memcmp(&sk, blinded, 32) != 0) {
                            abi.setErr(err, errcap, "onion introduction point auth certificate signer mismatch");
                            return abi.ERR_NETWORK;
                        }
                    }
                    if (!ed25519Verify(blinded, parsed.signed_data, &parsed.signature)) {
                        abi.setErr(err, errcap, "onion introduction point auth certificate verification failed");
                        return abi.ERR_NETWORK;
                    }
                    current.?.auth_key = parsed.subject_key;
                } else {
                    abi.setErr(err, errcap, "onion introduction point auth certificate malformed");
                    return abi.ERR_PARSE;
                }
            }
        } else if (current != null and startsCi(line, "enc-key ntor ")) {
            var decoded: abi.Buf = undefined;
            if_buf_init(&decoded);
            defer if_buf_free(&decoded);
            if (base64Decode(&decoded, trim(line[13..])) and decoded.len >= 32) {
                _ = c.memcpy(&current.?.enc_key, decoded.data.?, 32);
            }
        }
    }
    if (desc.intro_len == 0) {
        abi.setErr(err, errcap, "onion descriptor has no introduction points");
        return abi.ERR_PARSE;
    }
    return abi.OK;
}
fn relayFromLinkSpecs(cons: *Consensus, specs: []const u8) ?*Relay {
    var identity: ?[20]u8 = null;
    var ed_id: ?[32]u8 = null;
    var ip: [64]u8 = @splat(0);
    var orport: c_int = 0;
    if (specs.len < 1) return null;
    const nspec = specs[0];
    var pos: usize = 1;
    var i: usize = 0;
    while (i < nspec and pos + 2 <= specs.len) : (i += 1) {
        const typ = specs[pos];
        const slen: usize = specs[pos + 1];
        pos += 2;
        if (pos + slen > specs.len) break;
        const data = specs[pos .. pos + slen];
        if (typ == 0 and slen == 6) {
            _ = c.snprintf(&ip, 64, "%d.%d.%d.%d", data[0], data[1], data[2], data[3]);
            orport = (@as(c_int, data[4]) << 8) | data[5];
        } else if (typ == 2 and slen == 20) {
            identity = data[0..20].*;
        } else if (typ == 3 and slen == 32) {
            ed_id = data[0..32].*;
        }
        pos += slen;
    }
    var j: usize = 0;
    while (j < cons.relay_len) : (j += 1) {
        const relay = &cons.relays.?[j];
        if (identity) |id| {
            if (c.memcmp(&relay.identity, &id, 20) == 0) return relay;
        }
    }
    if (ip[0] != 0) {
        j = 0;
        while (j < cons.relay_len) : (j += 1) {
            const relay = &cons.relays.?[j];
            if (eq(abi.sliceZ(@ptrCast(&relay.ip)), abi.sliceZ(@ptrCast(&ip))) and relay.orport == orport) return relay;
        }
    }
    return null;
}
fn fetchDescriptorViaHsdir(cons: *Consensus, pubkey: *const [32]u8, variant: c_int, desc: *OnionDesc, err: ?[*]u8, errcap: usize) c_int {
    ensureHsdirEdIds(cons, err, errcap);
    const now = time(null);
    const period_len: i64 = 1440;
    const period_num = timePeriodNum(now, period_len);
    const srv_options = [_]struct { srv: [32]u8, has: bool, period: i64 }{
        .{ .srv = cons.shared_rand_current, .has = cons.has_shared_rand, .period = period_num },
        .{ .srv = cons.shared_rand_previous, .has = cons.has_shared_rand_previous, .period = period_num },
        .{ .srv = cons.shared_rand_current, .has = cons.has_shared_rand, .period = period_num - 1 },
        .{ .srv = cons.shared_rand_previous, .has = cons.has_shared_rand_previous, .period = period_num - 1 },
    };
    var last_rc: c_int = abi.ERR_NETWORK;
    for (srv_options) |option| {
        if (!option.has) continue;
        var blinded: [32]u8 = undefined;
        if (!onionBlindedKey(pubkey, &option.srv, option.period, period_len, &blinded)) continue;
        var replica: i64 = 1;
        while (replica <= 2) : (replica += 1) {
            var target_index: [32]u8 = undefined;
            hsdirIndex(&blinded, replica, period_len, option.period, &target_index);
            var candidates: [3]?*Relay = .{ null, null, null };
            var candidate_indexes: [3][32]u8 = undefined;
            var found: usize = 0;
            var pass: usize = 0;
            while (pass < 2 and found < 3) : (pass += 1) {
                var best: ?*Relay = null;
                var best_index: [32]u8 = undefined;
                var i: usize = 0;
                while (i < cons.relay_len) : (i += 1) {
                    const relay = &cons.relays.?[i];
                    if (relay.flags & FLAG_HSDIR == 0 or relay.flags & FLAG_RUNNING == 0 or relay.flags & FLAG_VALID == 0) continue;
                    if (!relay.has_ed) continue;
                    var already = false;
                    for (candidates[0..found]) |cand| {
                        if (cand == relay) already = true;
                    }
                    if (already) continue;
                    var idx: [32]u8 = undefined;
                    relayHsdirIndex(relay, &option.srv, option.period, period_len, &idx);
                    const cmp_target = compareBytes(&idx, &target_index);
                    if (pass == 0 and cmp_target < 0) continue;
                    if (best == null or compareBytes(&idx, &best_index) < 0) {
                        best = relay;
                        best_index = idx;
                    }
                }
                if (best) |relay| {
                    candidates[found] = relay;
                    candidate_indexes[found] = best_index;
                    found += 1;
                    if (found < 3) {
                        target_index = best_index;
                        var k: usize = 32;
                        while (k > 0) {
                            k -= 1;
                            target_index[k] +%= 1;
                            if (target_index[k] != 0) break;
                        }
                    }
                } else {
                    break;
                }
            }
            for (candidates[0..found]) |cand| {
                const hsdir = cand orelse continue;
                const rc = fetchDescriptorFromRelay(cons, hsdir, pubkey, &blinded, variant, desc, err, errcap);
                if (rc == abi.OK) return abi.OK;
                last_rc = rc;
                freeOnionDesc(desc);
                _ = c.memset(desc, 0, @sizeOf(OnionDesc));
            }
        }
    }
    return last_rc;
}
fn fetchDescriptorFromRelay(cons: *Consensus, hsdir: *Relay, pubkey: *const [32]u8, blinded: *const [32]u8, variant: c_int, desc: *OnionDesc, err: ?[*]u8, errcap: usize) c_int {
    if (fetchMicrodesc(hsdir, err, errcap) != abi.OK) return abi.ERR_NETWORK;
    const guard = selectGuard(cons, &.{hsdir}) orelse return abi.ERR_NETWORK;
    if (fetchMicrodesc(guard, err, errcap) != abi.OK) return abi.ERR_NETWORK;
    const middle = selectRelay(cons, FLAG_FAST | FLAG_STABLE, &.{ guard, hsdir }) orelse return abi.ERR_NETWORK;
    if (fetchMicrodesc(middle, err, errcap) != abi.OK) return abi.ERR_NETWORK;
    const relays = [_]*Relay{ guard, middle, hsdir };
    const circ = buildCircuit(&relays, variant, err, errcap) orelse return abi.ERR_NETWORK;
    defer destroyCircuit(circ);
    const stream_id = allocStreamId(circ) orelse return abi.ERR_NETWORK;
    if (!registerStream(circ, stream_id)) return abi.ERR_NETWORK;
    if (!sendRelay(circ, circ.hop_len - 1, 13, stream_id, "")) return abi.ERR_NETWORK;
    var connected = false;
    var guard_cells: usize = 0;
    while (guard_cells < 64 and !connected) : (guard_cells += 1) {
        var relay_cell: RelayCell = undefined;
        if (!recvRelay(circ, &relay_cell)) return abi.ERR_NETWORK;
        if (relay_cell.stream_id == stream_id and relay_cell.cmd == 4) connected = true;
        if (relay_cell.stream_id == stream_id and relay_cell.cmd == 3) {
            if_buf_free(&relay_cell.data);
            return abi.ERR_NETWORK;
        }
        if_buf_free(&relay_cell.data);
    }
    if (!connected) return abi.ERR_NETWORK;
    var blinded_b64: abi.Buf = undefined;
    if_buf_init(&blinded_b64);
    defer if_buf_free(&blinded_b64);
    _ = base64Encode(&blinded_b64, blinded);
    while (blinded_b64.len > 0 and blinded_b64.data.?[blinded_b64.len - 1] == '=') blinded_b64.len -= 1;
    var req: abi.Buf = undefined;
    if_buf_init(&req);
    defer if_buf_free(&req);
    _ = if_buf_append_str(&req, "GET /tor/hs/3/");
    if (blinded_b64.len > 0) _ = if_buf_append(&req, blinded_b64.data, blinded_b64.len);
    _ = if_buf_append_str(&req, " HTTP/1.0\r\nHost: hsdir\r\n\r\n");
    const req_s: []const u8 = req.data.?[0..req.len];
    if (!streamSend(circ, stream_id, req_s)) return abi.ERR_NETWORK;
    var resp: abi.Buf = undefined;
    if_buf_init(&resp);
    defer if_buf_free(&resp);
    const rc = streamRecvUntilClose(circ, stream_id, &resp, 1024 * 1024);
    if (rc != abi.OK and resp.len == 0) return rc;
    const resp_s: []const u8 = if (resp.data) |d| d[0..resp.len] else "";
    var status: c_int = 0;
    if (indexOf(resp_s, " ")) |sp| {
        var i = sp + 1;
        while (i < resp_s.len and resp_s[i] >= '0' and resp_s[i] <= '9') : (i += 1) status = status * 10 + (resp_s[i] - '0');
    }
    if (status != 200) {
        abi.setErr(err, errcap, "onion descriptor not found at HSDir");
        return abi.ERR_NOT_FOUND;
    }
    const body_at = indexOf(resp_s, "\r\n\r\n") orelse return abi.ERR_PARSE;
    return parseDescriptor(resp_s[body_at + 4 ..], pubkey, blinded, desc, err, errcap);
}

fn ensureHsdirEdIds(cons: *Consensus, err: ?[*]u8, errcap: usize) void {
    var batch: [64]*Relay = undefined;
    var batch_len: usize = 0;
    var i: usize = 0;
    while (i <= cons.relay_len) : (i += 1) {
        const flush = i == cons.relay_len or batch_len == 64;
        if (!flush) {
            const relay = &cons.relays.?[i];
            if (relay.flags & FLAG_HSDIR == 0 or relay.has_ed) continue;
            if (abi.sliceZ(@ptrCast(&relay.microdesc_hash)).len == 0) continue;
            batch[batch_len] = relay;
            batch_len += 1;
            if (batch_len < 64) continue;
        }
        if (batch_len == 0) continue;
        var path: abi.Buf = undefined;
        if_buf_init(&path);
        defer if_buf_free(&path);
        _ = if_buf_append_str(&path, "/tor/micro/d/");
        var j: usize = 0;
        while (j < batch_len) : (j += 1) {
            if (j > 0) _ = if_buf_append_char(&path, '-');
            _ = bufStr(&path, abi.sliceZ(@ptrCast(&batch[j].microdesc_hash)));
        }
        _ = if_buf_append_char(&path, 0);
        var body: abi.Buf = undefined;
        if_buf_init(&body);
        defer if_buf_free(&body);
        if (dirFetch(abi.sliceZ(@ptrCast(path.data.?)), &body, err, errcap) == abi.OK) {
            const text: []const u8 = if (body.data) |d| d[0..body.len] else "";
            var chunk_starts: [64]usize = undefined;
            var chunk_count: usize = 0;
            var search: usize = 0;
            while (indexOf(text[search..], "onion-key\n")) |rel| {
                const at = search + rel;
                if (at == 0 or text[at - 1] == '\n') {
                    if (chunk_count < 64) {
                        chunk_starts[chunk_count] = at;
                        chunk_count += 1;
                    }
                }
                search = at + 10;
            }
            var k: usize = 0;
            while (k < chunk_count and k < batch_len) : (k += 1) {
                const start = chunk_starts[k];
                const end = if (k + 1 < chunk_count) chunk_starts[k + 1] else text.len;
                const chunk = text[start..end];
                var matched: ?*Relay = null;
                var bi: usize = 0;
                while (bi < batch_len) : (bi += 1) {
                    if (microdescHashMatches(abi.sliceZ(@ptrCast(&batch[bi].microdesc_hash)), chunk)) {
                        matched = batch[bi];
                        break;
                    }
                }
                if (matched) |relay| _ = parseMicrodesc(relay, chunk);
            }
        }
        batch_len = 0;
    }
}
fn rendezvousCircuit(cons: *Consensus, desc: *OnionDesc, pubkey: *const [32]u8, variant: c_int, err: ?[*]u8, errcap: usize) ?*Circuit {
    var intro_idx: usize = 0;
    while (intro_idx < desc.intro_len) : (intro_idx += 1) {
        const intro = &desc.intros[intro_idx];
        const specs: []const u8 = if (intro.link_specs.data) |d| d[0..intro.link_specs.len] else "";
        const intro_relay = relayFromLinkSpecs(cons, specs) orelse continue;
        intro.relay = intro_relay;
        if (fetchMicrodesc(intro_relay, err, errcap) != abi.OK) continue;
        const guard = selectGuard(cons, &.{intro_relay}) orelse continue;
        if (fetchMicrodesc(guard, err, errcap) != abi.OK) continue;
        const middle = selectRelay(cons, FLAG_FAST | FLAG_STABLE, &.{ guard, intro_relay }) orelse continue;
        if (fetchMicrodesc(middle, err, errcap) != abi.OK) continue;
        const rend_relay = selectRelay(cons, FLAG_FAST | FLAG_STABLE, &.{ guard, middle, intro_relay }) orelse continue;
        if (fetchMicrodesc(rend_relay, err, errcap) != abi.OK) continue;
        const rend_guard = selectGuard(cons, &.{ rend_relay, intro_relay }) orelse continue;
        if (fetchMicrodesc(rend_guard, err, errcap) != abi.OK) continue;
        const rend_middle = selectRelay(cons, FLAG_FAST | FLAG_STABLE, &.{ rend_guard, rend_relay, intro_relay, guard, middle }) orelse continue;
        if (fetchMicrodesc(rend_middle, err, errcap) != abi.OK) continue;
        const rend_relays = [_]*Relay{ rend_guard, rend_middle, rend_relay };
        const rend_circ = buildCircuit(&rend_relays, variant, err, errcap) orelse continue;
        var cookie: [20]u8 = undefined;
        if (!crypto.randomBytes(&cookie, 20)) {
            destroyCircuit(rend_circ);
            continue;
        }
        if (!sendRelay(rend_circ, rend_circ.hop_len - 1, 33, 0, &cookie)) {
            destroyCircuit(rend_circ);
            continue;
        }
        var established = false;
        var guard_cells: usize = 0;
        while (guard_cells < 64 and !established) : (guard_cells += 1) {
            var relay_cell: RelayCell = undefined;
            if (!recvRelay(rend_circ, &relay_cell)) break;
            if (relay_cell.cmd == 39 and relay_cell.hop_index == rend_circ.hop_len - 1 and relay_cell.stream_id == 0) established = true;
            if_buf_free(&relay_cell.data);
        }
        if (!established) {
            destroyCircuit(rend_circ);
            abi.setErr(err, errcap, "rendezvous point establishment failed");
            continue;
        }
        const intro_relays = [_]*Relay{ guard, middle, intro_relay };
        const intro_circ = buildCircuit(&intro_relays, variant, err, errcap) orelse {
            destroyCircuit(rend_circ);
            continue;
        };
        var x_priv: [32]u8 = undefined;
        if (!crypto.randomBytes(&x_priv, 32)) {
            destroyCircuit(intro_circ);
            destroyCircuit(rend_circ);
            continue;
        }
        var x_pub: [32]u8 = undefined;
        if (!crypto.x25519Base(&x_priv, &x_pub)) {
            destroyCircuit(intro_circ);
            destroyCircuit(rend_circ);
            continue;
        }
        var rend_x_priv: [32]u8 = undefined;
        if (!crypto.randomBytes(&rend_x_priv, 32)) {
            destroyCircuit(intro_circ);
            destroyCircuit(rend_circ);
            continue;
        }
        var rend_x_pub: [32]u8 = undefined;
        if (!crypto.x25519Base(&rend_x_priv, &rend_x_pub)) {
            destroyCircuit(intro_circ);
            destroyCircuit(rend_circ);
            continue;
        }
        const introduce_ok = sendIntroduce1(intro_circ, intro, rend_relay, &cookie, &x_priv, &x_pub, &rend_x_pub, err, errcap);
        destroyCircuit(intro_circ);
        if (!introduce_ok) {
            destroyCircuit(rend_circ);
            continue;
        }
        guard_cells = 0;
        while (guard_cells < 128) : (guard_cells += 1) {
            var relay_cell: RelayCell = undefined;
            if (!recvRelay(rend_circ, &relay_cell)) break;
            const cell_data: []const u8 = if (relay_cell.data.data) |d| d[0..relay_cell.data.len] else "";
            if (relay_cell.cmd == 37 and relay_cell.hop_index == rend_circ.hop_len - 1 and relay_cell.stream_id == 0) {
                if (cell_data.len < 64) {
                    if_buf_free(&relay_cell.data);
                    break;
                }
                const y_pub: *const [32]u8 = @ptrCast(cell_data[0..32].ptr);
                const auth: *const [32]u8 = @ptrCast(cell_data[32..64].ptr);
                var fake_relay = rend_relay.*;
                fake_relay.ntor_key = desc.service_ntor_key;
                _ = c.memcpy(&fake_relay.identity, pubkey, 20);
                const result = ntorRendHandshake(pubkey, &desc.service_ntor_key, y_pub, auth, &rend_x_priv, &rend_x_pub, variant);
                if_buf_free(&relay_cell.data);
                if (result) |res| {
                    if (!res.auth_ok) {
                        abi.setErr(err, errcap, "rendezvous ntor AUTH verification failed");
                        break;
                    }
                    rend_circ.hops[rend_circ.hop_len] = hopFromKeys(rend_relay, &res.keys, rend_circ.circ_window_start);
                    rend_circ.hop_len += 1;
                    return rend_circ;
                }
                break;
            }
            if_buf_free(&relay_cell.data);
        }
        destroyCircuit(rend_circ);
    }
    return null;
}
fn ntorRendHandshake(service_pubkey: *const [32]u8, service_ntor_key: *const [32]u8, y_pub: *const [32]u8, auth: *const [32]u8, x_priv: *const [32]u8, x_pub: *const [32]u8, variant: c_int) ?NtorResult {
    var exp_yx: [32]u8 = undefined;
    var exp_bx: [32]u8 = undefined;
    if (!crypto.x25519(x_priv, y_pub, &exp_yx)) return null;
    if (!crypto.x25519(x_priv, service_ntor_key, &exp_bx)) return null;
    const protoid = "ntor-rend-1";
    var secret_input: abi.Buf = undefined;
    if_buf_init(&secret_input);
    defer if_buf_free(&secret_input);
    _ = if_buf_append(&secret_input, &exp_yx, 32);
    _ = if_buf_append(&secret_input, &exp_bx, 32);
    _ = if_buf_append(&secret_input, service_pubkey, 32);
    _ = if_buf_append(&secret_input, service_ntor_key, 32);
    _ = if_buf_append(&secret_input, x_pub, 32);
    _ = if_buf_append(&secret_input, y_pub, 32);
    _ = bufStr(&secret_input, protoid);
    var verify: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":verify").ptr, protoid.len + 7, secret_input.data.?, secret_input.len, &verify);
    var auth_input: abi.Buf = undefined;
    if_buf_init(&auth_input);
    defer if_buf_free(&auth_input);
    _ = if_buf_append(&auth_input, &verify, 32);
    _ = if_buf_append(&auth_input, service_pubkey, 32);
    _ = if_buf_append(&auth_input, service_ntor_key, 32);
    _ = if_buf_append(&auth_input, y_pub, 32);
    _ = if_buf_append(&auth_input, x_pub, 32);
    _ = bufStr(&auth_input, protoid);
    _ = bufStr(&auth_input, "Server");
    var expected_auth: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":mac").ptr, protoid.len + 4, auth_input.data.?, auth_input.len, &expected_auth);
    const auth_ok = c.memcmp(&expected_auth, auth, 32) == 0;
    var key_seed: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":key_extract").ptr, protoid.len + 12, secret_input.data.?, secret_input.len, &key_seed);
    var result = NtorResult{ .keys = @splat(0), .auth_ok = auth_ok };
    const m_expand = protoid ++ ":key_expand";
    _ = variant;
    _ = crypto.hkdfExpand(crypto.HASH_SHA256, &key_seed, m_expand.ptr, m_expand.len, &result.keys, 92);
    return result;
}
fn sendIntroduce1(circ: *Circuit, intro: *IntroPoint, rend_relay: *Relay, cookie: *const [20]u8, x_priv: *const [32]u8, x_pub: *const [32]u8, rend_x_pub: *const [32]u8, err: ?[*]u8, errcap: usize) bool {
    var plaintext: abi.Buf = undefined;
    if_buf_init(&plaintext);
    defer if_buf_free(&plaintext);
    const ip = abi.sliceZ(@ptrCast(&rend_relay.ip));
    var ip_bytes: [4]u8 = .{ 0, 0, 0, 0 };
    const has_ipv4 = parseIpv4(ip, &ip_bytes);
    var nspec: u8 = 1;
    if (has_ipv4) nspec += 1;
    if (rend_relay.has_ed) nspec += 1;
    _ = if_buf_append_char(&plaintext, nspec);
    if (has_ipv4) {
        var spec: [8]u8 = .{ 0, 6, ip_bytes[0], ip_bytes[1], ip_bytes[2], ip_bytes[3], @truncate(@as(u32, @bitCast(rend_relay.orport)) >> 8), @truncate(@as(u32, @bitCast(rend_relay.orport))) };
        _ = if_buf_append(&plaintext, &spec, 8);
    }
    var legacy_spec: [2]u8 = .{ 2, 20 };
    _ = if_buf_append(&plaintext, &legacy_spec, 2);
    _ = if_buf_append(&plaintext, &rend_relay.identity, 20);
    if (rend_relay.has_ed) {
        var ed_spec: [2]u8 = .{ 3, 32 };
        _ = if_buf_append(&plaintext, &ed_spec, 2);
        _ = if_buf_append(&plaintext, &rend_relay.ed25519_id, 32);
    }
    _ = if_buf_append(&plaintext, cookie, 20);
    var handshake_header: [4]u8 = .{ 0, 2, 0, 32 };
    _ = if_buf_append(&plaintext, &handshake_header, 4);
    _ = if_buf_append(&plaintext, rend_x_pub, 32);
    var exp_bx: [32]u8 = undefined;
    if (!crypto.x25519(x_priv, &intro.enc_key, &exp_bx)) return false;
    const protoid = "ntor-hs-1";
    var secret_input: abi.Buf = undefined;
    if_buf_init(&secret_input);
    defer if_buf_free(&secret_input);
    _ = if_buf_append(&secret_input, &exp_bx, 32);
    _ = if_buf_append(&secret_input, &intro.auth_key, 32);
    _ = if_buf_append(&secret_input, &intro.enc_key, 32);
    _ = if_buf_append(&secret_input, x_pub, 32);
    _ = bufStr(&secret_input, protoid);
    var key_seed: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":key_extract").ptr, protoid.len + 12, secret_input.data.?, secret_input.len, &key_seed);
    var keys: [64]u8 = undefined;
    const m_expand = protoid ++ ":key_expand";
    _ = crypto.hkdfExpand(crypto.HASH_SHA256, &key_seed, m_expand.ptr, m_expand.len, &keys, 64);
    const plain_s: []const u8 = plaintext.data.?[0..plaintext.len];
    const ciphertext = abi.allocBytes(plain_s.len) orelse return false;
    defer c.free(ciphertext);
    _ = c.memcpy(ciphertext, plain_s.ptr, plain_s.len);
    var counter: [16]u8 = @splat(0);
    aes256CtrCrypt(keys[0..32], &counter, ciphertext, plain_s.len);
    var header: abi.Buf = undefined;
    if_buf_init(&header);
    defer if_buf_free(&header);
    _ = if_buf_append_char(&header, 2);
    var auth_len: [2]u8 = .{ 0, 32 };
    _ = if_buf_append(&header, &auth_len, 2);
    _ = if_buf_append(&header, &intro.auth_key, 32);
    _ = if_buf_append_char(&header, 0);
    var mac_input: abi.Buf = undefined;
    if_buf_init(&mac_input);
    defer if_buf_free(&mac_input);
    _ = if_buf_append(&mac_input, keys[32..].ptr, 32);
    _ = if_buf_append(&mac_input, header.data.?, header.len);
    _ = if_buf_append(&mac_input, x_pub, 32);
    _ = if_buf_append(&mac_input, ciphertext, plain_s.len);
    var mac: [32]u8 = undefined;
    sha3_256(mac_input.data.?[0..mac_input.len], &mac);
    var payload: abi.Buf = undefined;
    if_buf_init(&payload);
    defer if_buf_free(&payload);
    _ = if_buf_append(&payload, header.data.?, header.len);
    _ = if_buf_append(&payload, x_pub, 32);
    _ = if_buf_append(&payload, ciphertext, plain_s.len);
    _ = if_buf_append(&payload, &mac, 32);
    const payload_s: []const u8 = payload.data.?[0..payload.len];
    if (!sendRelay(circ, circ.hop_len - 1, 34, 0, payload_s)) return false;
    var guard_cells: usize = 0;
    while (guard_cells < 64) : (guard_cells += 1) {
        var relay_cell: RelayCell = undefined;
        if (!recvRelay(circ, &relay_cell)) return false;
        const cell_data: []const u8 = if (relay_cell.data.data) |d| d[0..relay_cell.data.len] else "";
        if (relay_cell.cmd == 40 and relay_cell.hop_index == circ.hop_len - 1 and relay_cell.stream_id == 0) {
            const status: u16 = if (cell_data.len >= 2) (@as(u16, cell_data[0]) << 8) | cell_data[1] else 0xFFFF;
            if_buf_free(&relay_cell.data);
            if (status != 0) {
                abi.setErr(err, errcap, "INTRODUCE1 rejected by introduction point");
                return false;
            }
            return true;
        }
        if_buf_free(&relay_cell.data);
    }
    return false;
}

const ParsedUrl = struct {
    secure: bool,
    host: []const u8,
    port: c_int,
    path: []const u8,
    is_onion: bool,
    auth: []const u8 = "",
    host_is_ipv6: bool = false,
};
fn parseFetchUrl(url: []const u8, out: *ParsedUrl) bool {
    var rest = url;
    out.secure = false;
    out.auth = "";
    out.host_is_ipv6 = false;
    if (startsCi(rest, "https://")) {
        out.secure = true;
        rest = rest[8..];
    } else if (startsCi(rest, "http://")) {
        rest = rest[7..];
    } else return false;
    if (indexOf(rest, "#")) |hash| rest = rest[0..hash];
    for (rest) |ch| {
        if (ch <= ' ' or ch == 0x7F) return false;
    }
    var authority = rest;
    out.path = "/";
    if (indexOf(rest, "/")) |slash| {
        authority = rest[0..slash];
        out.path = rest[slash..];
    } else if (indexOf(rest, "?")) |q| {
        authority = rest[0..q];
        out.path = rest[q..];
    }
    if (indexOf(authority, "@")) |at| {
        var last_at = at;
        var scan = at;
        while (scan < authority.len) : (scan += 1) {
            if (authority[scan] == '@') last_at = scan;
        }
        out.auth = authority[0..last_at];
        authority = authority[last_at + 1 ..];
    }
    out.host = authority;
    out.port = if (out.secure) 443 else 80;
    if (authority.len > 0 and authority[0] == '[') {
        const close_bracket = indexOf(authority, "]") orelse return false;
        out.host = authority[1..close_bracket];
        out.host_is_ipv6 = true;
        if (close_bracket + 1 < authority.len) {
            if (authority[close_bracket + 1] != ':') return false;
            out.port = parsePort(authority[close_bracket + 2 ..]) orelse return false;
        }
    } else {
        var last_colon: ?usize = null;
        var i: usize = 0;
        while (i < authority.len) : (i += 1) if (authority[i] == ':') {
            last_colon = i;
        };
        if (last_colon) |colon| {
            out.host = authority[0..colon];
            out.port = parsePort(authority[colon + 1 ..]) orelse return false;
        }
    }
    if (out.host.len == 0) return false;
    for (out.host) |ch| {
        if (ch == '/' or ch == '?' or ch == '#' or ch == '@' or ch <= ' ') return false;
    }
    {
        var hh = out.host;
        while (hh.len > 0 and hh[hh.len - 1] == '.') hh = hh[0 .. hh.len - 1];
        out.is_onion = hh.len > 6 and ciEq(hh[hh.len - 6 ..], ".onion");
    }
    return true;
}
fn buildClearnetCircuit(cons: *Consensus, target_port: c_int, variant: c_int, err: ?[*]u8, errcap: usize) ?*Circuit {
    var attempt: usize = 0;
    var failed_guards: [8]?*Relay = @splat(null);
    var failed_len: usize = 0;
    var bad_exits: [32]?*Relay = @splat(null);
    var bad_exit_len: usize = 0;
    var bad_middles: [32]?*Relay = @splat(null);
    var bad_middle_len: usize = 0;
    while (attempt < 8) : (attempt += 1) {
        const guard = selectGuard(cons, failed_guards[0..failed_len]) orelse return null;
        if (fetchMicrodesc(guard, err, errcap) != abi.OK) {
            if (failed_len < failed_guards.len) {
                failed_guards[failed_len] = guard;
                failed_len += 1;
            }
            continue;
        }
        var exit_exclude: [33]?*Relay = @splat(null);
        exit_exclude[0] = guard;
        var ei: usize = 0;
        while (ei < bad_exit_len) : (ei += 1) exit_exclude[ei + 1] = bad_exits[ei];
        const exit = selectRelay(cons, FLAG_EXIT | FLAG_FAST, exit_exclude[0 .. bad_exit_len + 1]) orelse return null;
        if ((exit.flags & FLAG_BAD_EXIT) != 0 or fetchMicrodesc(exit, err, errcap) != abi.OK or !exitAccepts(exit, target_port)) {
            if (bad_exit_len < bad_exits.len) {
                bad_exits[bad_exit_len] = exit;
                bad_exit_len += 1;
            }
            continue;
        }
        var mid_exclude: [34]?*Relay = @splat(null);
        mid_exclude[0] = guard;
        mid_exclude[1] = exit;
        var mi: usize = 0;
        while (mi < bad_middle_len) : (mi += 1) mid_exclude[mi + 2] = bad_middles[mi];
        const middle = selectRelay(cons, FLAG_FAST | FLAG_STABLE, mid_exclude[0 .. bad_middle_len + 2]) orelse return null;
        if (fetchMicrodesc(middle, err, errcap) != abi.OK) {
            if (bad_middle_len < bad_middles.len) {
                bad_middles[bad_middle_len] = middle;
                bad_middle_len += 1;
            }
            continue;
        }
        const relays = [_]*Relay{ guard, middle, exit };
        if (buildCircuit(&relays, variant, err, errcap)) |circ| return circ;
        if (failed_len < failed_guards.len) {
            failed_guards[failed_len] = guard;
            failed_len += 1;
        }
    }
    return null;
}
const PumpCtx = struct {
    circ: *Circuit,
    stream_id: u16,
    fd: c_int,
    done: i32,
};
fn pumpToStream(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const ctx: *PumpCtx = @ptrCast(@alignCast(arg.?));
    while (@atomicLoad(i32, &ctx.done, .acquire) == 0) {
        var buf: [4096]u8 = undefined;
        const n = recv(ctx.fd, &buf, buf.len, 0);
        if (n <= 0) break;
        if (!streamSend(ctx.circ, ctx.stream_id, buf[0..@intCast(n)])) break;
    }
    return null;
}
fn pumpFromStream(arg: ?*anyopaque) callconv(.c) ?*anyopaque {
    const ctx: *PumpCtx = @ptrCast(@alignCast(arg.?));
    while (@atomicLoad(i32, &ctx.done, .acquire) == 0) {
        var relay_cell: RelayCell = undefined;
        if (!recvRelay(ctx.circ, &relay_cell)) break;
        if (relay_cell.stream_id == ctx.stream_id and relay_cell.cmd == 2 and relay_cell.data.len > 0) {
            _ = sendAllSock(ctx.fd, relay_cell.data.data.?, relay_cell.data.len);
        }
        const ended = relay_cell.stream_id == ctx.stream_id and relay_cell.cmd == 3;
        if_buf_free(&relay_cell.data);
        if (ended) break;
    }
    _ = shutdown(ctx.fd, 2);
    return null;
}
fn httpsOverStream(circ: *Circuit, stream_id: u16, host: []const u8, request: []const u8, out: *abi.Buf, err: ?[*]u8, errcap: usize) c_int {
    var sv: [2]c_int = .{ -1, -1 };
    const domain: c_int = if (builtin.os.tag == .linux) 1 else 1;
    if (socketpair(domain, 1, 0, &sv) != 0) {
        abi.setErr(err, errcap, "socketpair failed for TLS over Tor");
        return abi.ERR_IO;
    }
    var tv: Timeval = undefined;
    tv.sec = 30;
    tv.usec = 0;
    const sol: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0xffff else 1;
    const rcv: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1006 else 20;
    const snd: c_int = if (builtin.os.tag == .macos or builtin.os.tag == .ios) 0x1005 else 21;
    _ = setsockopt(sv[0], sol, rcv, &tv, @sizeOf(Timeval));
    _ = setsockopt(sv[0], sol, snd, &tv, @sizeOf(Timeval));
    _ = setsockopt(sv[1], sol, rcv, &tv, @sizeOf(Timeval));
    _ = setsockopt(sv[1], sol, snd, &tv, @sizeOf(Timeval));
    const ctx = abi.create(PumpCtx) orelse {
        _ = close(sv[0]);
        _ = close(sv[1]);
        return abi.ERR_OOM;
    };
    ctx.circ = circ;
    ctx.stream_id = stream_id;
    ctx.fd = sv[1];
    ctx.done = 0;
    _ = @atomicRmw(i32, &circ.pump_active, .Add, 1, .acq_rel);
    var thread1: usize = 0;
    var thread2: usize = 0;
    if (pthread_create(&thread1, null, pumpToStream, ctx) != 0) {
        _ = @atomicRmw(i32, &circ.pump_active, .Sub, 1, .acq_rel);
        _ = close(sv[0]);
        _ = close(sv[1]);
        c.free(ctx);
        abi.setErr(err, errcap, "pthread_create failed for TLS over Tor");
        return abi.ERR_IO;
    }
    if (pthread_create(&thread2, null, pumpFromStream, ctx) != 0) {
        @atomicStore(i32, &ctx.done, 1, .release);
        _ = shutdown(sv[1], 2);
        _ = close(sv[0]);
        _ = pthread_join(thread1, null);
        _ = close(sv[1]);
        _ = @atomicRmw(i32, &circ.pump_active, .Sub, 1, .acq_rel);
        c.free(ctx);
        abi.setErr(err, errcap, "pthread_create failed for TLS over Tor");
        return abi.ERR_IO;
    }
    const host_z = abi.dupeZN(host.ptr, host.len) orelse {
        @atomicStore(i32, &ctx.done, 1, .release);
        _ = shutdown(sv[1], 2);
        _ = close(sv[0]);
        _ = pthread_join(thread1, null);
        _ = pthread_join(thread2, null);
        _ = close(sv[1]);
        _ = @atomicRmw(i32, &circ.pump_active, .Sub, 1, .acq_rel);
        c.free(ctx);
        return abi.ERR_OOM;
    };
    defer c.free(host_z);
    const opts = TlsOptions{
        .hostname = host_z,
        .alpn = "http/1.1",
        .ca_der = null,
        .ca_der_len = 0,
        .ca_pem = null,
        .ca_pem_len = 0,
        .now_unix = 0,
        .timeout_ms = 30000,
        .flags = 0,
    };
    var tls: ?*TlsConn = null;
    var rc = if_tls_connect_fd(sv[0], &opts, &tls, err, errcap);
    if (rc == abi.OK) {
        var done: usize = 0;
        while (done < request.len) {
            const n = if_tls_write(tls, request.ptr + done, request.len - done);
            if (n <= 0) {
                rc = abi.ERR_NETWORK;
                break;
            }
            done += @intCast(n);
        }
        while (rc == abi.OK) {
            var chunk: [16384]u8 = undefined;
            const n = if_tls_read(tls, &chunk, chunk.len);
            if (n < 0) {
                if (!httpResponseComplete(out)) rc = abi.ERR_NETWORK;
                break;
            }
            if (n == 0) break;
            if (out.len + @as(usize, @intCast(n)) > 64 * 1024 * 1024) {
                rc = abi.ERR_INVALID;
                break;
            }
            rc = if_buf_append(out, &chunk, @intCast(n));
            if (httpResponseComplete(out)) break;
        }
        if_tls_close(tls);
    } else {
        _ = close(sv[0]);
    }
    @atomicStore(i32, &ctx.done, 1, .release);
    _ = shutdown(sv[1], 2);
    _ = pthread_join(thread1, null);
    _ = pthread_join(thread2, null);
    _ = close(sv[1]);
    _ = @atomicRmw(i32, &circ.pump_active, .Sub, 1, .acq_rel);
    c.free(ctx);
    return rc;
}
fn validHttpHeaderLine(line: []const u8) bool {
    const colon = indexOf(line, ":") orelse return false;
    if (colon == 0) return false;
    for (line[0..colon]) |ch| {
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '%' or ch == '&' or ch == 39 or ch == '*' or ch == '+' or ch == '-' or ch == '.' or ch == '^' or ch == '_' or ch == '`' or ch == '|' or ch == '~';
        if (!ok) return false;
    }
    for (line[colon + 1 ..]) |ch| {
        if ((ch < 0x20 and ch != '\t') or ch == 0x7F) return false;
    }
    return true;
}
fn validMediaType(v: []const u8) bool {
    const slash = indexOf(v, "/") orelse return false;
    if (slash == 0 or slash + 1 >= v.len) return false;
    if (indexOf(v[slash + 1 ..], "/") != null) return false;
    for (v, 0..) |ch, vi| {
        if (vi == slash) continue;
        const ok = (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '!' or ch == '#' or ch == '$' or ch == '&' or ch == '-' or ch == '^' or ch == '_' or ch == '.' or ch == '+' or ch == '*' or ch == 39 or ch == '`' or ch == '|' or ch == '~' or ch == '%';
        if (!ok) return false;
    }
    return true;
}
fn parseContentLengthValue(v: []const u8) ?usize {
    if (v.len == 0 or v.len > 18) return null;
    var n: usize = 0;
    for (v) |ch| {
        if (ch < '0' or ch > '9') return null;
        n = n * 10 + (ch - '0');
        if (n > 64 * 1024 * 1024) return null;
    }
    return n;
}
fn httpResponseComplete(resp: *abi.Buf) bool {
    const s: []const u8 = if (resp.data) |d| d[0..resp.len] else "";
    const header_end = indexOf(s, "\r\n\r\n") orelse return false;
    const headers = s[0..header_end];
    var declared: ?usize = null;
    var chunked = false;
    var pos: usize = 0;
    var first_line = true;
    while (pos < headers.len) {
        var end = pos;
        while (end < headers.len and headers[end] != '\n') end += 1;
        const line = trim(headers[pos..end]);
        pos = end + 1;
        if (first_line) {
            first_line = false;
            continue;
        }
        if (line.len > 0 and !validHttpHeaderLine(line)) return false;
        if (startsCi(line, "content-length:")) {
            const v = parseContentLengthValue(trim(line[15..])) orelse return false;
            if (declared != null and declared.? != v) return false;
            declared = v;
        } else if (startsCi(line, "transfer-encoding:")) {
            var rest = trim(line[18..]);
            while (rest.len > 0) {
                var tok = rest;
                if (indexOf(rest, ",")) |comma| {
                    tok = rest[0..comma];
                    rest = trim(rest[comma + 1 ..]);
                } else rest = "";
                tok = trim(tok);
                if (ciEq(tok, "chunked")) {
                    if (chunked) return false;
                    chunked = true;
                } else if (!ciEq(tok, "identity") or chunked) return false;
            }
        }
    }
    if (chunked) {
        if (declared != null) return false;
        const body = s[header_end + 4 ..];
        var pos2: usize = 0;
        while (true) {
            var line_end = pos2;
            while (line_end < body.len and body[line_end] != '\n') line_end += 1;
            if (line_end >= body.len) return false;
            var size_text = body[pos2..line_end];
            if (size_text.len > 0 and size_text[size_text.len - 1] == '\r') size_text = size_text[0 .. size_text.len - 1];
            size_text = trim(size_text);
            var digits_end: usize = 0;
            while (digits_end < size_text.len and hexDigit(size_text[digits_end]) != null) digits_end += 1;
            if (digits_end == 0 or digits_end > 16) return false;
            if (digits_end < size_text.len and size_text[digits_end] != ';') return false;
            var chunk_size: usize = 0;
            for (size_text[0..digits_end]) |ch| {
                chunk_size = chunk_size * 16 + hexDigit(ch).?;
                if (chunk_size > body.len) return false;
            }
            pos2 = line_end + 1;
            if (chunk_size == 0) {
                while (true) {
                    var tend = pos2;
                    while (tend < body.len and body[tend] != '\n') tend += 1;
                    if (tend >= body.len) return false;
                    var tline = body[pos2..tend];
                    if (tline.len > 0 and tline[tline.len - 1] == '\r') tline = tline[0 .. tline.len - 1];
                    pos2 = tend + 1;
                    if (tline.len == 0) return pos2 == body.len;
                    if (!validHttpHeaderLine(tline)) return false;
                    if (startsCi(tline, "content-length:") or startsCi(tline, "transfer-encoding:") or startsCi(tline, "trailer:")) return false;
                }
            }
            if (chunk_size > body.len - pos2) return false;
            pos2 += chunk_size;
            if (pos2 + 1 < body.len and body[pos2] == '\r' and body[pos2 + 1] == '\n') {
                pos2 += 2;
            } else if (pos2 < body.len and body[pos2] == '\n') {
                pos2 += 1;
            } else return false;
        }
    }
    if (declared) |v| return s.len - (header_end + 4) == v;
    return false;
}
threadlocal var tor_last_content_type: [256]u8 = @splat(0);
export fn if_tor_last_content_type() callconv(.c) [*:0]const u8 {
    return @ptrCast(&tor_last_content_type);
}
fn parseHttpResponse(raw: []const u8, out_status: ?*c_int, out_body: *abi.Buf, out_location: ?*abi.Buf) c_int {
    tor_last_content_type[0] = 0;
    if (out_status) |p| p.* = 0;
    const header_end = indexOf(raw, "\r\n\r\n") orelse return abi.ERR_PARSE;
    const headers = raw[0..header_end];
    var body = raw[header_end + 4 ..];
    var status: c_int = 0;
    var chunked = false;
    var declared: ?usize = null;
    var connection_close = false;
    var http11 = false;
    var seen_location = false;
    var seen_content_type = false;
    var hpos: usize = 0;
    var first_line = true;
    while (hpos < headers.len) {
        var hend = hpos;
        while (hend < headers.len and headers[hend] != '\n') hend += 1;
        var raw_line = headers[hpos..hend];
        hpos = hend + 1;
        if (raw_line.len > 0 and raw_line[raw_line.len - 1] == '\r') raw_line = raw_line[0 .. raw_line.len - 1];
        if (first_line) {
            first_line = false;
            if (raw_line.len < 12) return abi.ERR_PARSE;
            if (!startsCi(raw_line, "HTTP/1.0 ") and !startsCi(raw_line, "HTTP/1.1 ")) return abi.ERR_PARSE;
            http11 = startsCi(raw_line, "HTTP/1.1 ");
            const d = raw_line[9..12];
            for (d) |ch| if (ch < '0' or ch > '9') return abi.ERR_PARSE;
            if (raw_line.len > 12 and raw_line[12] != ' ') return abi.ERR_PARSE;
            status = @as(c_int, d[0] - '0') * 100 + @as(c_int, d[1] - '0') * 10 + @as(c_int, d[2] - '0');
            if (status < 200 or status > 599) return abi.ERR_PARSE;
            continue;
        }
        if (raw_line.len == 0) continue;
        if (raw_line[0] == ' ' or raw_line[0] == '\t') return abi.ERR_PARSE;
        if (!validHttpHeaderLine(raw_line)) return abi.ERR_PARSE;
        const hline = trim(raw_line);
        if (startsCi(hline, "location:")) {
            if (seen_location) return abi.ERR_PARSE;
            seen_location = true;
            const value = trim(hline[9..]);
            if (value.len == 0) return abi.ERR_PARSE;
            for (value) |ch| if (ch <= ' ' or ch == 0x7F) return abi.ERR_PARSE;
            if (out_location) |loc| {
                loc.len = 0;
                if (bufStr(loc, value) != abi.OK) return abi.ERR_OOM;
            }
        } else if (startsCi(hline, "content-type:")) {
            if (seen_content_type) return abi.ERR_PARSE;
            seen_content_type = true;
            var value = trim(hline[13..]);
            if (indexOf(value, ";")) |semi| value = trim(value[0..semi]);
            if (value.len == 0 or value.len >= tor_last_content_type.len) return abi.ERR_PARSE;
            if (!validMediaType(value)) return abi.ERR_PARSE;
            const take = value.len;
            @memcpy(tor_last_content_type[0..take], value[0..take]);
            tor_last_content_type[take] = 0;
        } else if (startsCi(hline, "transfer-encoding:")) {
            var rest = trim(hline[18..]);
            if (rest.len == 0) return abi.ERR_PARSE;
            while (rest.len > 0) {
                var tok = rest;
                var last = true;
                if (indexOf(rest, ",")) |comma| {
                    tok = rest[0..comma];
                    rest = trim(rest[comma + 1 ..]);
                    last = false;
                } else rest = "";
                tok = trim(tok);
                if (ciEq(tok, "identity")) {
                    if (chunked) return abi.ERR_PARSE;
                } else if (ciEq(tok, "chunked")) {
                    if (chunked or !last) return abi.ERR_PARSE;
                    chunked = true;
                } else return abi.ERR_PARSE;
            }
        } else if (startsCi(hline, "content-length:")) {
            const v = parseContentLengthValue(trim(hline[15..])) orelse return abi.ERR_PARSE;
            if (declared != null and declared.? != v) return abi.ERR_PARSE;
            declared = v;
        } else if (startsCi(hline, "connection:")) {
            var rest = trim(hline[11..]);
            if (rest.len == 0) return abi.ERR_PARSE;
            while (rest.len > 0) {
                var tok = rest;
                if (indexOf(rest, ",")) |comma| {
                    tok = rest[0..comma];
                    rest = trim(rest[comma + 1 ..]);
                } else rest = "";
                if (ciEq(trim(tok), "close")) connection_close = true;
            }
        }
    }
    if (first_line) return abi.ERR_PARSE;
    if (out_status) |p| p.* = status;
    if ((status == 204 or status == 304) and chunked) return abi.ERR_PARSE;
    if (chunked) {
        if (declared != null) return abi.ERR_PARSE;
        var pos: usize = 0;
        while (true) {
            var line_end = pos;
            while (line_end < body.len and body[line_end] != '\n') line_end += 1;
            if (line_end >= body.len) return abi.ERR_PARSE;
            var size_text = body[pos..line_end];
            if (size_text.len > 0 and size_text[size_text.len - 1] == '\r') size_text = size_text[0 .. size_text.len - 1];
            size_text = trim(size_text);
            var digits_end: usize = 0;
            while (digits_end < size_text.len and hexDigit(size_text[digits_end]) != null) digits_end += 1;
            if (digits_end == 0 or digits_end > 16) return abi.ERR_PARSE;
            if (digits_end < size_text.len and size_text[digits_end] != ';') return abi.ERR_PARSE;
            var chunk_size: usize = 0;
            for (size_text[0..digits_end]) |ch| {
                chunk_size = chunk_size * 16 + hexDigit(ch).?;
                if (chunk_size > body.len) return abi.ERR_PARSE;
            }
            pos = line_end + 1;
            if (chunk_size == 0) {
                while (true) {
                    var tend = pos;
                    while (tend < body.len and body[tend] != '\n') tend += 1;
                    if (tend >= body.len) return abi.ERR_PARSE;
                    var tline = body[pos..tend];
                    if (tline.len > 0 and tline[tline.len - 1] == '\r') tline = tline[0 .. tline.len - 1];
                    pos = tend + 1;
                    if (tline.len == 0) return if (pos == body.len) abi.OK else abi.ERR_PARSE;
                    if (tline[0] == ' ' or tline[0] == '\t') return abi.ERR_PARSE;
                    if (!validHttpHeaderLine(tline)) return abi.ERR_PARSE;
                    if (startsCi(tline, "content-length:") or startsCi(tline, "transfer-encoding:") or startsCi(tline, "trailer:")) return abi.ERR_PARSE;
                }
            }
            if (chunk_size > body.len - pos) return abi.ERR_PARSE;
            const rc = bufStr(out_body, body[pos .. pos + chunk_size]);
            if (rc != abi.OK) return rc;
            pos += chunk_size;
            if (pos + 1 < body.len and body[pos] == '\r' and body[pos + 1] == '\n') {
                pos += 2;
            } else if (pos < body.len and body[pos] == '\n') {
                pos += 1;
            } else return abi.ERR_PARSE;
        }
    }
    if (status == 204 or status == 304) {
        if (declared != null and declared.? != 0) return abi.ERR_PARSE;
        if (body.len != 0) return abi.ERR_PARSE;
        return abi.OK;
    }
    if (declared) |v| {
        if (body.len != v) return abi.ERR_PARSE;
        body = body[0..v];
    } else if (http11 and !connection_close) {
        return abi.ERR_PARSE;
    }
    return bufStr(out_body, body);
}
fn hexDigit(ch: u8) ?usize {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return null;
}
fn resolveRedirect(base: *const ParsedUrl, location: []const u8, out: *abi.Buf) bool {
    if (startsCi(location, "http://") or startsCi(location, "https://")) {
        return bufStr(out, location) == abi.OK;
    }
    const scheme: []const u8 = if (base.secure) "https://" else "http://";
    if (bufStr(out, scheme) != abi.OK) return false;
    if (location.len >= 2 and location[0] == '/' and location[1] == '/') {
        return bufStr(out, location[2..]) == abi.OK;
    }
    if (base.auth.len > 0) {
        if (bufStr(out, base.auth) != abi.OK) return false;
        if (if_buf_append_char(out, '@') != abi.OK) return false;
    }
    if (base.host_is_ipv6 and if_buf_append_char(out, '[') != abi.OK) return false;
    if (bufStr(out, base.host) != abi.OK) return false;
    if (base.host_is_ipv6 and if_buf_append_char(out, ']') != abi.OK) return false;
    if ((base.secure and base.port != 443) or (!base.secure and base.port != 80)) {
        if (if_buf_appendf(out, ":%d", base.port) != abi.OK) return false;
    }
    if (location.len > 0 and location[0] == '/') {
        return bufStr(out, location) == abi.OK;
    }
    if (location.len > 0 and location[0] == '?') {
        const path_end = indexOf(base.path, "?") orelse base.path.len;
        if (bufStr(out, base.path[0..path_end]) != abi.OK) return false;
        return bufStr(out, location) == abi.OK;
    }
    var dir_end: usize = 0;
    var i: usize = 0;
    while (i < base.path.len) : (i += 1) {
        if (base.path[i] == '?') break;
        if (base.path[i] == '/') dir_end = i + 1;
    }
    if (dir_end == 0) {
        if (if_buf_append_char(out, '/') != abi.OK) return false;
    } else {
        if (bufStr(out, base.path[0..dir_end]) != abi.OK) return false;
    }
    return bufStr(out, location) == abi.OK;
}
fn torFetchWithRedirects(cons: *Consensus, url: []const u8, out_status: ?*c_int, body_out: *abi.Buf, err: ?[*]u8, errcap: usize) c_int {
    var current: abi.Buf = undefined;
    if_buf_init(&current);
    defer if_buf_free(&current);
    if (bufStr(&current, url) != abi.OK) return abi.ERR_OOM;
    var hop: usize = 0;
    while (hop <= 5) : (hop += 1) {
        const current_s: []const u8 = if (current.data) |d| d[0..current.len] else "";
        var parsed: ParsedUrl = undefined;
        if (!parseFetchUrl(current_s, &parsed)) {
            abi.setErr(err, errcap, "invalid Tor fetch URL");
            return abi.ERR_INVALID;
        }
        var location: abi.Buf = undefined;
        if_buf_init(&location);
        defer if_buf_free(&location);
        var status: c_int = 0;
        body_out.len = 0;
        const rc = torFetchOnce(cons, &parsed, 1, &status, body_out, &location, err, errcap);
        if (out_status) |p| p.* = status;
        if (rc != abi.OK) return rc;
        const is_redirect = status == 301 or status == 302 or status == 303 or status == 307 or status == 308;
        if (!is_redirect or location.len == 0 or hop == 5) return abi.OK;
        var next: abi.Buf = undefined;
        if_buf_init(&next);
        defer if_buf_free(&next);
        const location_s: []const u8 = if (location.data) |d| d[0..location.len] else "";
        if (!resolveRedirect(&parsed, location_s, &next)) return abi.ERR_PARSE;
        current.len = 0;
        if (if_buf_append(&current, next.data, next.len) != abi.OK) return abi.ERR_OOM;
    }
    return abi.OK;
}
export fn if_tor_fetch(url: ?[*:0]const u8, out_status: ?*c_int, out_body: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const body_out = out_body orelse return abi.ERR_INVALID;
    var parsed: ParsedUrl = undefined;
    if (!parseFetchUrl(abi.sliceZ(url), &parsed)) {
        abi.setErr(err, errcap, "invalid Tor fetch URL");
        return abi.ERR_INVALID;
    }
    if (parsed.is_onion) {
        var pubkey: [32]u8 = undefined;
        const host_z = abi.dupeZN(parsed.host.ptr, parsed.host.len) orelse return abi.ERR_OOM;
        defer c.free(host_z);
        if (if_tor_onion_address_parse(host_z, &pubkey) != abi.OK) {
            abi.setErr(err, errcap, "invalid onion address");
            return abi.ERR_PARSE;
        }
    }
    const cons = getConsensus(err, errcap) orelse return abi.ERR_NETWORK;
    defer releaseConsensus(cons);
    return torFetchWithRedirects(cons, abi.sliceZ(url), out_status, body_out, err, errcap);
}
fn torFetchOnce(cons: *Consensus, parsed: *ParsedUrl, variant: c_int, out_status: ?*c_int, body_out: *abi.Buf, out_location: ?*abi.Buf, err: ?[*]u8, errcap: usize) c_int {
    var circ: ?*Circuit = null;
    var desc: OnionDesc = undefined;
    var has_desc = false;
    defer if (has_desc) freeOnionDesc(&desc);
    if (parsed.is_onion) {
        var pubkey: [32]u8 = undefined;
        const host_z = abi.dupeZN(parsed.host.ptr, parsed.host.len) orelse return abi.ERR_OOM;
        defer c.free(host_z);
        if (if_tor_onion_address_parse(host_z, &pubkey) != abi.OK) {
            abi.setErr(err, errcap, "invalid onion address");
            return abi.ERR_PARSE;
        }
        const rc = fetchDescriptorViaHsdir(cons, &pubkey, variant, &desc, err, errcap);
        if (rc != abi.OK) return rc;
        has_desc = true;
        circ = rendezvousCircuit(cons, &desc, &pubkey, variant, err, errcap);
        if (circ == null) {
            if (errcap == 0 or err == null or err.?[0] == 0) abi.setErr(err, errcap, "onion rendezvous failed");
            return abi.ERR_NETWORK;
        }
    } else {
        circ = buildClearnetCircuit(cons, parsed.port, variant, err, errcap);
        if (circ == null) return abi.ERR_NETWORK;
    }
    const circuit = circ.?;
    defer destroyCircuit(circuit);
    const stream_id = streamBegin(circuit, parsed.host, parsed.port, err, errcap) orelse return abi.ERR_NETWORK;
    var req: abi.Buf = undefined;
    if_buf_init(&req);
    defer if_buf_free(&req);
    _ = if_buf_append_str(&req, "GET ");
    _ = bufStr(&req, parsed.path);
    _ = if_buf_append_str(&req, " HTTP/1.1\r\nHost: ");
    if (parsed.host_is_ipv6) _ = if_buf_append_char(&req, '[');
    _ = bufStr(&req, parsed.host);
    if (parsed.host_is_ipv6) _ = if_buf_append_char(&req, ']');
    if ((parsed.secure and parsed.port != 443) or (!parsed.secure and parsed.port != 80)) {
        _ = if_buf_appendf(&req, ":%d", parsed.port);
    }
    _ = if_buf_append_str(&req, "\r\nUser-Agent: Illca/1.0\r\nAccept: */*\r\n");
    if (parsed.auth.len > 0) {
        var decoded: abi.Buf = undefined;
        if_buf_init(&decoded);
        defer if_buf_free(&decoded);
        if (percentDecodeTo(&decoded, parsed.auth)) {
            _ = if_buf_append_str(&req, "Authorization: Basic ");
            _ = base64Encode(&req, if (decoded.data) |d| d[0..decoded.len] else "");
            _ = if_buf_append_str(&req, "\r\n");
        }
    }
    _ = if_buf_append_str(&req, "Connection: close\r\n\r\n");
    const req_s: []const u8 = req.data.?[0..req.len];
    var raw: abi.Buf = undefined;
    if_buf_init(&raw);
    defer if_buf_free(&raw);
    var rc: c_int = abi.OK;
    if (parsed.secure) {
        rc = httpsOverStream(circuit, stream_id, parsed.host, req_s, &raw, err, errcap);
    } else {
        if (!streamSend(circuit, stream_id, req_s)) return abi.ERR_NETWORK;
        rc = streamRecvUntilClose(circuit, stream_id, &raw, 64 * 1024 * 1024);
        if (rc != abi.OK) return rc;
    }
    if (rc != abi.OK) return rc;
    const raw_s: []const u8 = if (raw.data) |d| d[0..raw.len] else "";
    return parseHttpResponse(raw_s, out_status, body_out, out_location);
}
export fn if_tor_onion_descriptor_info(address: ?[*:0]const u8, out_json: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    var pubkey: [32]u8 = undefined;
    if (if_tor_onion_address_parse(address, &pubkey) != abi.OK) return abi.ERR_PARSE;
    const cons = getConsensus(err, errcap) orelse return abi.ERR_NETWORK;
    defer releaseConsensus(cons);
    var desc: OnionDesc = undefined;
    const rc = fetchDescriptorViaHsdir(cons, &pubkey, 0, &desc, err, errcap);
    if (rc != abi.OK) return rc;
    defer freeOnionDesc(&desc);
    var r = if_buf_appendf(out, "{\"introPoints\":%zu,\"revision\":%lld,\"hasServiceNtor\":%s,\"blindedKey\":", desc.intro_len, @as(c_longlong, desc.revision), @as([*:0]const u8, if (desc.has_service_ntor) "true" else "false"));
    if (r == abi.OK) {
        var hex: abi.Buf = undefined;
        if_buf_init(&hex);
        defer if_buf_free(&hex);
        _ = hexEncode(&hex, &desc.blinded_key);
        r = escJson(out, if (hex.data) |d| d[0..hex.len] else "");
    }
    if (r == abi.OK) r = if_buf_append_char(out, '}');
    return r;
}
export fn if_tor_check(out_json: ?*abi.Buf, err: ?[*]u8, errcap: usize) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    const cons = getConsensus(err, errcap) orelse return abi.ERR_NETWORK;
    defer releaseConsensus(cons);
    var status: c_int = 0;
    var body: abi.Buf = undefined;
    if_buf_init(&body);
    defer if_buf_free(&body);
    var parsed: ParsedUrl = undefined;
    if (!parseFetchUrl("http://example.com/", &parsed)) return abi.ERR_INVALID;
    const variant: c_int = 1;
    const rc = torFetchOnce(cons, &parsed, variant, &status, &body, null, err, errcap);
    if (rc != abi.OK) return rc;
    return if_buf_appendf(out, "{\"ok\":true,\"status\":%d,\"bodyBytes\":%zu,\"keysVariant\":%d,\"relays\":%zu}", status, body.len, variant, cons.relay_len);
}

export fn if_tor_ntor_derive(identity: ?[*]const u8, ntor_key: ?[*]const u8, x_priv: ?[*]const u8, y_pub: ?[*]const u8, auth: ?[*]const u8, out_keys: ?[*]u8, out_auth_ok: ?*bool) callconv(.c) c_int {
    const id = identity orelse return abi.ERR_INVALID;
    const bkey = ntor_key orelse return abi.ERR_INVALID;
    const xp = x_priv orelse return abi.ERR_INVALID;
    const yp = y_pub orelse return abi.ERR_INVALID;
    const au = auth orelse return abi.ERR_INVALID;
    var relay: Relay = undefined;
    _ = c.memset(&relay, 0, @sizeOf(Relay));
    _ = c.memcpy(&relay.identity, id, 20);
    _ = c.memcpy(&relay.ntor_key, bkey, 32);
    var x_pub: [32]u8 = undefined;
    if (!crypto.x25519Base(xp, &x_pub)) return abi.ERR_IO;
    const result = ntorClientHandshake(&relay, @ptrCast(yp), @ptrCast(au), @ptrCast(xp), &x_pub, 1) orelse return abi.ERR_IO;
    if (out_keys) |o| _ = c.memcpy(o, &result.keys, 92);
    if (out_auth_ok) |o| o.* = result.auth_ok;
    return abi.OK;
}
fn ntorServerSide(identity: *const [20]u8, b_priv: *const [32]u8, b_pub: *const [32]u8, y_priv: *const [32]u8, y_pub: *const [32]u8, x_pub: *const [32]u8, out_auth: *[32]u8, out_keys: *[92]u8) bool {
    var exp_xy: [32]u8 = undefined;
    var exp_xb: [32]u8 = undefined;
    if (!crypto.x25519(y_priv, x_pub, &exp_xy)) return false;
    if (!crypto.x25519(b_priv, x_pub, &exp_xb)) return false;
    const protoid = "ntor-curve25519-sha256-1";
    var secret_input: abi.Buf = undefined;
    if_buf_init(&secret_input);
    defer if_buf_free(&secret_input);
    _ = if_buf_append(&secret_input, &exp_xy, 32);
    _ = if_buf_append(&secret_input, &exp_xb, 32);
    _ = if_buf_append(&secret_input, identity, 20);
    _ = if_buf_append(&secret_input, b_pub, 32);
    _ = if_buf_append(&secret_input, x_pub, 32);
    _ = if_buf_append(&secret_input, y_pub, 32);
    _ = bufStr(&secret_input, protoid);
    var verify: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":verify").ptr, protoid.len + 7, secret_input.data.?, secret_input.len, &verify);
    var auth_input: abi.Buf = undefined;
    if_buf_init(&auth_input);
    defer if_buf_free(&auth_input);
    _ = if_buf_append(&auth_input, &verify, 32);
    _ = if_buf_append(&auth_input, identity, 20);
    _ = if_buf_append(&auth_input, b_pub, 32);
    _ = if_buf_append(&auth_input, y_pub, 32);
    _ = if_buf_append(&auth_input, x_pub, 32);
    _ = bufStr(&auth_input, protoid);
    _ = bufStr(&auth_input, "Server");
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":mac").ptr, protoid.len + 4, auth_input.data.?, auth_input.len, out_auth);
    var key_seed: [32]u8 = undefined;
    crypto.hmacOnce(crypto.HASH_SHA256, (protoid ++ ":key_extract").ptr, protoid.len + 12, secret_input.data.?, secret_input.len, &key_seed);
    const m_expand = protoid ++ ":key_expand";
    return crypto.hkdfExpand(crypto.HASH_SHA256, &key_seed, m_expand.ptr, m_expand.len, out_keys, 92);
}
export fn if_tor_ntor_selftest(out_json: ?*abi.Buf) callconv(.c) c_int {
    const out = out_json orelse return abi.ERR_INVALID;
    var identity: [20]u8 = undefined;
    var b_priv: [32]u8 = undefined;
    var y_priv: [32]u8 = undefined;
    var x_priv: [32]u8 = undefined;
    var i: usize = 0;
    while (i < 20) : (i += 1) identity[i] = @truncate(0xA0 + i);
    i = 0;
    while (i < 32) : (i += 1) {
        b_priv[i] = @truncate(0x11 + i * 3);
        y_priv[i] = @truncate(0x42 + i * 5);
        x_priv[i] = @truncate(0x77 + i * 7);
    }
    var b_pub: [32]u8 = undefined;
    var y_pub: [32]u8 = undefined;
    var x_pub: [32]u8 = undefined;
    if (!crypto.x25519Base(&b_priv, &b_pub)) return abi.ERR_IO;
    if (!crypto.x25519Base(&y_priv, &y_pub)) return abi.ERR_IO;
    if (!crypto.x25519Base(&x_priv, &x_pub)) return abi.ERR_IO;
    var server_auth: [32]u8 = undefined;
    var server_keys: [92]u8 = undefined;
    if (!ntorServerSide(&identity, &b_priv, &b_pub, &y_priv, &y_pub, &x_pub, &server_auth, &server_keys)) return abi.ERR_IO;
    var client_keys: [92]u8 = undefined;
    var auth_ok = false;
    var rc = if_tor_ntor_derive(&identity, &b_pub, &x_priv, &y_pub, &server_auth, &client_keys, &auth_ok);
    if (rc != abi.OK) return rc;
    const keys_match = c.memcmp(&client_keys, &server_keys, 92) == 0;
    var bad_auth = server_auth;
    bad_auth[0] ^= 1;
    var bad_ok = true;
    rc = if_tor_ntor_derive(&identity, &b_pub, &x_priv, &y_pub, &bad_auth, &client_keys, &bad_ok);
    if (rc != abi.OK) return rc;
    if (!auth_ok or !keys_match or bad_ok) return abi.ERR_IO;
    return if_buf_appendf(out, "{\"ok\":true,\"authOk\":true,\"keysMatch\":true,\"tamperedAuthRejected\":true,\"keyBytes\":92}");
}
