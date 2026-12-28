const abi = @import("abi.zig");
const builtin = @import("builtin");
const c = abi.c;

pub const ERR_CRYPTO: c_int = -9;
pub const HASH_SHA256: u8 = 0;
pub const HASH_SHA384: u8 = 1;
pub const HASH_SHA512: u8 = 2;
pub const AEAD_AES128_GCM: u8 = 0;
pub const AEAD_AES256_GCM: u8 = 1;
pub const AEAD_CHACHA20_POLY1305: u8 = 2;
pub const CURVE_P256: u8 = 0;
pub const CURVE_P384: u8 = 1;
pub const CURVE_P521: u8 = 2;

pub fn hashLen(alg: u8) usize {
    return switch (alg) {
        HASH_SHA256 => 32,
        HASH_SHA384 => 48,
        HASH_SHA512 => 64,
        else => 0,
    };
}
pub fn hashBlockLen(alg: u8) usize {
    return switch (alg) {
        HASH_SHA256 => 64,
        HASH_SHA384, HASH_SHA512 => 128,
        else => 0,
    };
}
pub const max_aead_len: usize = 256 * 1024 * 1024;
pub const max_pbkdf2_iterations: u32 = 10000000;
pub const max_pbkdf2_out: usize = 16 * 1024 * 1024;
pub fn aeadKeyLen(kind: u8) usize {
    return switch (kind) {
        AEAD_AES128_GCM => 16,
        AEAD_AES256_GCM => 32,
        AEAD_CHACHA20_POLY1305 => 32,
        else => 0,
    };
}

pub fn secureZero(p: [*]u8, n: usize) void {
    abi.secureZero(p, n);
}
pub fn ctEqual(a: [*]const u8, b: [*]const u8, n: usize) bool {
    return abi.ctEqual(a, b, n);
}
pub fn ctSelect(cond: bool, a: u64, b: u64) u64 {
    const mask: u64 = if (cond) ~@as(u64, 0) else 0;
    return (a & mask) | (b & ~mask);
}

extern "c" fn getrandom(buf: ?*anyopaque, len: usize, flags: c_uint) isize;
extern "c" fn arc4random_buf(buf: ?*anyopaque, len: usize) void;
extern "c" fn open(path: [*:0]const u8, flags: c_int, ...) callconv(.c) c_int;
extern "c" fn read(fd: c_int, buf: ?*anyopaque, len: usize) isize;
extern "c" fn close(fd: c_int) c_int;
extern "c" fn BCryptGenRandom(alg: ?*anyopaque, buf: ?*anyopaque, len: c_ulong, flags: c_ulong) c_long;
extern "c" fn __errno_location() *c_int;
fn errnoValue() c_int {
    if (comptime builtin.os.tag != .linux) return 0;
    return __errno_location().*;
}

extern "wasi_snapshot_preview1" fn random_get(buf: [*]u8, len: usize) c_int;
pub const UefiRngFn = *const fn ([*]u8, usize) callconv(.c) bool;
var uefi_rng_addr: usize = 0;
extern "c" fn getauxval(kind: c_ulong) c_ulong;
fn cpuRngBytes(out: [*]u8, n: usize) bool {
    if (comptime builtin.cpu.arch == .aarch64) {
        if (comptime builtin.os.tag == .uefi) {
            const isar = asm volatile ("mrs %[v], id_aa64isar0_el1"
                : [v] "=r" (-> u64));
            if ((isar >> 60) & 0xf == 0) return false;
        } else if (comptime builtin.os.tag == .linux) {
            if ((getauxval(16) & (@as(c_ulong, 1) << 27)) == 0) return false;
        } else return false;
        var done: usize = 0;
        while (done < n) {
            var value: u64 = 0;
            var ok: u8 = 0;
            var attempt: usize = 0;
            while (attempt < 64) : (attempt += 1) {
                ok = 0;
                value = asm volatile (".inst 0xd53b2400; cset w1, ne; strb w1, [%[okptr]]"
                    : [v] "={x0}" (-> u64),
                    : [okptr] "r" (&ok),
                    : .{ .cc = true, .x1 = true, .memory = true });
                if (ok != 0) break;
            }
            if (ok == 0) return false;
            const take = @min(n - done, 8);
            for (0..take) |i| out[done + i] = @truncate(value >> @intCast(i * 8));
            done += take;
        }
        return true;
    }
    if (comptime builtin.cpu.arch != .x86_64) return false;
    const leaf1 = asm volatile ("cpuid"
        : [ecx] "={ecx}" (-> u32),
        : [leaf] "{eax}" (@as(u32, 1)),
          [sub] "{ecx}" (@as(u32, 0)),
        : .{ .eax = true, .ebx = true, .edx = true });
    const leaf7_ebx = asm volatile ("cpuid"
        : [ebx] "={ebx}" (-> u32),
        : [leaf] "{eax}" (@as(u32, 7)),
          [sub] "{ecx}" (@as(u32, 0)),
        : .{ .eax = true, .ecx = true, .edx = true });
    const has_rdrand = (leaf1 >> 30) & 1 != 0;
    const has_rdseed = (leaf7_ebx >> 18) & 1 != 0;
    if (!has_rdrand and !has_rdseed) return false;
    var done: usize = 0;
    while (done < n) {
        var value: u64 = 0;
        var ok: u8 = 0;
        var attempt: usize = 0;
        while (attempt < 64) : (attempt += 1) {
            ok = 0;
            value = if (has_rdseed) asm volatile ("rdseed %%rax; setc (%[okptr])"
                : [v] "={rax}" (-> u64),
                : [okptr] "r" (&ok),
                : .{ .cc = true, .memory = true }) else asm volatile ("rdrand %%rax; setc (%[okptr])"
                : [v] "={rax}" (-> u64),
                : [okptr] "r" (&ok),
                : .{ .cc = true, .memory = true });
            if (ok != 0) break;
            asm volatile ("pause" ::: .{ .memory = true });
        }
        if (ok == 0) return false;
        const take = @min(n - done, 8);
        for (0..take) |i| out[done + i] = @truncate(value >> @intCast(i * 8));
        done += take;
    }
    return true;
}
pub fn randomBytes(out: [*]u8, n: usize) bool {
    if (randomBytesInner(out, n)) return true;
    if (n > 0) secureZero(out, n);
    return false;
}
fn randomBytesInner(out: [*]u8, n: usize) bool {
    if (n == 0) return true;
    if (builtin.os.tag == .wasi) {
        return random_get(out, n) == 0;
    }
    if (builtin.os.tag == .uefi) {
        const addr = abi.atomicLoadUsize(&uefi_rng_addr);
        if (addr != 0) {
            const f: UefiRngFn = @ptrFromInt(addr);
            if (f(out, n)) return true;
        }
        return cpuRngBytes(out, n);
    }
    if (builtin.os.tag == .windows) {
        var done: usize = 0;
        while (done < n) {
            const chunk: usize = @min(n - done, 1 << 30);
            if (BCryptGenRandom(null, out + done, @intCast(chunk), 0x00000002) != 0) return false;
            done += chunk;
        }
        return true;
    }
    if (builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .freebsd or builtin.os.tag == .openbsd or builtin.os.tag == .netbsd or builtin.os.tag == .dragonfly or builtin.abi == .android or builtin.abi == .androideabi) {
        arc4random_buf(out, n);
        return true;
    }
    if (builtin.os.tag == .linux) {
        var done: usize = 0;
        var retries: usize = 0;
        while (done < n) {
            const chunk: usize = @min(n - done, 1 << 30);
            const r = getrandom(out + done, chunk, 0);
            if (r > 0 and r <= @as(isize, @intCast(chunk))) {
                done += @intCast(r);
                retries = 0;
            } else if (r < 0 and errnoValue() == 4 and retries < 64) {
                retries += 1;
                continue;
            } else {
                break;
            }
        }
        if (done == n) return true;
    }
    const fd = open("/dev/urandom", 0);
    if (fd < 0) return false;
    var done: usize = 0;
    var ok = true;
    var retries: usize = 0;
    while (done < n) {
        const chunk: usize = @min(n - done, 1 << 30);
        const r = read(fd, out + done, chunk);
        if (r < 0 and errnoValue() == 4 and retries < 64) {
            retries += 1;
            continue;
        }
        if (r <= 0 or r > @as(isize, @intCast(chunk))) {
            ok = false;
            break;
        }
        retries = 0;
        done += @intCast(r);
    }
    _ = close(fd);
    return ok and done == n;
}

fn rotr32(x: u32, n: u5) u32 {
    return (x >> n) | (x << (0 -% n));
}
fn rotr64(x: u64, n: u6) u64 {
    return (x >> n) | (x << (0 -% n));
}
pub fn load32be(p: [*]const u8) u32 {
    return (@as(u32, p[0]) << 24) | (@as(u32, p[1]) << 16) | (@as(u32, p[2]) << 8) | @as(u32, p[3]);
}
pub fn load64be(p: [*]const u8) u64 {
    return (@as(u64, load32be(p)) << 32) | @as(u64, load32be(p + 4));
}
pub fn load32le(p: [*]const u8) u32 {
    return @as(u32, p[0]) | (@as(u32, p[1]) << 8) | (@as(u32, p[2]) << 16) | (@as(u32, p[3]) << 24);
}
pub fn load64le(p: [*]const u8) u64 {
    return @as(u64, load32le(p)) | (@as(u64, load32le(p + 4)) << 32);
}
pub fn store32be(p: [*]u8, v: u32) void {
    p[0] = @truncate(v >> 24);
    p[1] = @truncate(v >> 16);
    p[2] = @truncate(v >> 8);
    p[3] = @truncate(v);
}
pub fn store64be(p: [*]u8, v: u64) void {
    store32be(p, @truncate(v >> 32));
    store32be(p + 4, @truncate(v));
}
pub fn store32le(p: [*]u8, v: u32) void {
    p[0] = @truncate(v);
    p[1] = @truncate(v >> 8);
    p[2] = @truncate(v >> 16);
    p[3] = @truncate(v >> 24);
}
pub fn store64le(p: [*]u8, v: u64) void {
    store32le(p, @truncate(v));
    store32le(p + 4, @truncate(v >> 32));
}

const k256 = [64]u32{
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
};
pub const Sha256 = struct {
    h: [8]u32,
    buf: [64]u8,
    buflen: usize,
    total: u64,
    pub fn init() Sha256 {
        return .{ .h = .{ 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }, .buf = @splat(0), .buflen = 0, .total = 0 };
    }
    fn compress(self: *Sha256, block: [*]const u8) void {
        var w: [64]u32 = undefined;
        for (0..16) |i| w[i] = load32be(block + i * 4);
        for (16..64) |i| {
            const s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3);
            const s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16] +% s0 +% w[i - 7] +% s1;
        }
        var a = self.h[0];
        var b = self.h[1];
        var cc = self.h[2];
        var d = self.h[3];
        var e = self.h[4];
        var f = self.h[5];
        var g = self.h[6];
        var hh = self.h[7];
        for (0..64) |i| {
            const s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25);
            const ch = (e & f) ^ (~e & g);
            const t1 = hh +% s1 +% ch +% k256[i] +% w[i];
            const s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22);
            const maj = (a & b) ^ (a & cc) ^ (b & cc);
            const t2 = s0 +% maj;
            hh = g;
            g = f;
            f = e;
            e = d +% t1;
            d = cc;
            cc = b;
            b = a;
            a = t1 +% t2;
        }
        self.h[0] +%= a;
        self.h[1] +%= b;
        self.h[2] +%= cc;
        self.h[3] +%= d;
        self.h[4] +%= e;
        self.h[5] +%= f;
        self.h[6] +%= g;
        self.h[7] +%= hh;
    }
    pub fn update(self: *Sha256, data: [*]const u8, len: usize) void {
        var p = data;
        var n = len;
        self.total +%= @intCast(len);
        if (self.buflen > 0) {
            const take = @min(64 - self.buflen, n);
            _ = c.memcpy(&self.buf[self.buflen], p, take);
            self.buflen += take;
            p += take;
            n -= take;
            if (self.buflen == 64) {
                self.compress(&self.buf);
                self.buflen = 0;
            }
        }
        while (n >= 64) {
            self.compress(p);
            p += 64;
            n -= 64;
        }
        if (n > 0) {
            _ = c.memcpy(&self.buf, p, n);
            self.buflen = n;
        }
    }
    pub fn final(self: *Sha256, out: [*]u8) void {
        const bits = self.total *% 8;
        var pad: [72]u8 = @splat(0);
        pad[0] = 0x80;
        const rem = self.total % 64;
        const padlen: usize = @intCast(if (rem < 56) 56 - rem else 120 - rem);
        self.update(&pad, padlen);
        var lenbuf: [8]u8 = undefined;
        store64be(&lenbuf, bits);
        self.update(&lenbuf, 8);
        for (0..8) |i| store32be(out + i * 4, self.h[i]);
    }
};

const k512 = [80]u64{
    0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc, 0x3956c25bf348b538,
    0x59f111f1b605d019, 0x923f82a4af194f9b, 0xab1c5ed5da6d8118, 0xd807aa98a3030242, 0x12835b0145706fbe,
    0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2, 0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235,
    0xc19bf174cf692694, 0xe49b69c19ef14ad2, 0xefbe4786384f25e3, 0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65,
    0x2de92c6f592b0275, 0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5, 0x983e5152ee66dfab,
    0xa831c66d2db43210, 0xb00327c898fb213f, 0xbf597fc7beef0ee4, 0xc6e00bf33da88fc2, 0xd5a79147930aa725,
    0x06ca6351e003826f, 0x142929670a0e6e70, 0x27b70a8546d22ffc, 0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed,
    0x53380d139d95b3df, 0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6, 0x92722c851482353b,
    0xa2bfe8a14cf10364, 0xa81a664bbc423001, 0xc24b8b70d0f89791, 0xc76c51a30654be30, 0xd192e819d6ef5218,
    0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8, 0x19a4c116b8d2d0c8, 0x1e376c085141ab53,
    0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8, 0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb, 0x5b9cca4f7763e373,
    0x682e6ff3d6b2b8a3, 0x748f82ee5defb2fc, 0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec,
    0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915, 0xc67178f2e372532b, 0xca273eceea26619c,
    0xd186b8c721c0c207, 0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178, 0x06f067aa72176fba, 0x0a637dc5a2c898a6,
    0x113f9804bef90dae, 0x1b710b35131c471b, 0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc,
    0x431d67c49c100d4c, 0x4cc5d4becb3e42b6, 0x597f299cfc657e2a, 0x5fcb6fab3ad6faec, 0x6c44198c4a475817,
};
pub const Sha512 = struct {
    h: [8]u64,
    buf: [128]u8,
    buflen: usize,
    total: u64,
    outlen: usize,
    pub fn init512() Sha512 {
        return .{ .h = .{ 0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1, 0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179 }, .buf = @splat(0), .buflen = 0, .total = 0, .outlen = 64 };
    }
    pub fn init384() Sha512 {
        return .{ .h = .{ 0xcbbb9d5dc1059ed8, 0x629a292a367cd507, 0x9159015a3070dd17, 0x152fecd8f70e5939, 0x67332667ffc00b31, 0x8eb44a8768581511, 0xdb0c2e0d64f98fa7, 0x47b5481dbefa4fa4 }, .buf = @splat(0), .buflen = 0, .total = 0, .outlen = 48 };
    }
    fn compress(self: *Sha512, block: [*]const u8) void {
        var w: [80]u64 = undefined;
        for (0..16) |i| w[i] = load64be(block + i * 8);
        for (16..80) |i| {
            const s0 = rotr64(w[i - 15], 1) ^ rotr64(w[i - 15], 8) ^ (w[i - 15] >> 7);
            const s1 = rotr64(w[i - 2], 19) ^ rotr64(w[i - 2], 61) ^ (w[i - 2] >> 6);
            w[i] = w[i - 16] +% s0 +% w[i - 7] +% s1;
        }
        var a = self.h[0];
        var b = self.h[1];
        var cc = self.h[2];
        var d = self.h[3];
        var e = self.h[4];
        var f = self.h[5];
        var g = self.h[6];
        var hh = self.h[7];
        for (0..80) |i| {
            const s1 = rotr64(e, 14) ^ rotr64(e, 18) ^ rotr64(e, 41);
            const ch = (e & f) ^ (~e & g);
            const t1 = hh +% s1 +% ch +% k512[i] +% w[i];
            const s0 = rotr64(a, 28) ^ rotr64(a, 34) ^ rotr64(a, 39);
            const maj = (a & b) ^ (a & cc) ^ (b & cc);
            const t2 = s0 +% maj;
            hh = g;
            g = f;
            f = e;
            e = d +% t1;
            d = cc;
            cc = b;
            b = a;
            a = t1 +% t2;
        }
        self.h[0] +%= a;
        self.h[1] +%= b;
        self.h[2] +%= cc;
        self.h[3] +%= d;
        self.h[4] +%= e;
        self.h[5] +%= f;
        self.h[6] +%= g;
        self.h[7] +%= hh;
    }
    pub fn update(self: *Sha512, data: [*]const u8, len: usize) void {
        var p = data;
        var n = len;
        self.total +%= @intCast(len);
        if (self.buflen > 0) {
            const take = @min(128 - self.buflen, n);
            _ = c.memcpy(&self.buf[self.buflen], p, take);
            self.buflen += take;
            p += take;
            n -= take;
            if (self.buflen == 128) {
                self.compress(&self.buf);
                self.buflen = 0;
            }
        }
        while (n >= 128) {
            self.compress(p);
            p += 128;
            n -= 128;
        }
        if (n > 0) {
            _ = c.memcpy(&self.buf, p, n);
            self.buflen = n;
        }
    }
    pub fn final(self: *Sha512, out: [*]u8) void {
        const bits_lo = self.total *% 8;
        const bits_hi = self.total >> 61;
        var pad: [136]u8 = @splat(0);
        pad[0] = 0x80;
        const rem = self.total % 128;
        const padlen: usize = @intCast(if (rem < 112) 112 - rem else 240 - rem);
        self.update(&pad, padlen);
        var lenbuf: [16]u8 = undefined;
        store64be(&lenbuf, bits_hi);
        store64be((lenbuf[8..].ptr), bits_lo);
        self.update(&lenbuf, 16);
        var full: [64]u8 = undefined;
        for (0..8) |i| store64be((full[i * 8..].ptr), self.h[i]);
        _ = c.memcpy(out, &full, self.outlen);
    }
};

pub const HashCtx = struct {
    alg: u8,
    s256: Sha256,
    s512: Sha512,
    pub fn init(alg: u8) HashCtx {
        return .{
            .alg = alg,
            .s256 = Sha256.init(),
            .s512 = if (alg == HASH_SHA384) Sha512.init384() else Sha512.init512(),
        };
    }
    pub fn update(self: *HashCtx, data: [*]const u8, len: usize) void {
        if (len == 0) return;
        if (self.alg == HASH_SHA256) {
            self.s256.update(data, len);
        } else if (self.alg == HASH_SHA384 or self.alg == HASH_SHA512) {
            self.s512.update(data, len);
        }
    }
    pub fn updateSlice(self: *HashCtx, data: []const u8) void {
        if (data.len == 0) return;
        self.update(data.ptr, data.len);
    }
    pub fn final(self: *HashCtx, out: [*]u8) void {
        if (self.alg == HASH_SHA256) {
            self.s256.final(out);
        } else if (self.alg == HASH_SHA384 or self.alg == HASH_SHA512) {
            self.s512.final(out);
        } else {
            secureZero(out, 64);
        }
    }
    pub fn digest(self: HashCtx, out: [*]u8) void {
        var copy = self;
        copy.final(out);
    }
};
pub fn hashOnce(alg: u8, data: [*]const u8, len: usize, out: [*]u8) void {
    var ctx = HashCtx.init(alg);
    ctx.update(data, len);
    ctx.final(out);
}
pub fn hashEmpty(alg: u8, out: [*]u8) void {
    var ctx = HashCtx.init(alg);
    ctx.final(out);
}

pub const HmacCtx = struct {
    inner: HashCtx,
    outer: HashCtx,
    alg: u8,
    pub fn init(alg: u8, key: [*]const u8, keylen: usize) HmacCtx {
        const blen = hashBlockLen(alg);
        var kblock: [128]u8 = @splat(0);
        if (keylen > blen) {
            hashOnce(alg, key, keylen, &kblock);
        } else if (keylen > 0) {
            _ = c.memcpy(&kblock, key, keylen);
        }
        var ipad: [128]u8 = undefined;
        var opad: [128]u8 = undefined;
        for (0..blen) |i| {
            ipad[i] = kblock[i] ^ 0x36;
            opad[i] = kblock[i] ^ 0x5c;
        }
        var inner = HashCtx.init(alg);
        var outer = HashCtx.init(alg);
        inner.update(&ipad, blen);
        outer.update(&opad, blen);
        secureZero(&kblock, 128);
        secureZero(&ipad, 128);
        secureZero(&opad, 128);
        return .{ .inner = inner, .outer = outer, .alg = alg };
    }
    pub fn update(self: *HmacCtx, data: [*]const u8, len: usize) void {
        self.inner.update(data, len);
    }
    pub fn final(self: *HmacCtx, out: [*]u8) void {
        var tmp: [64]u8 = undefined;
        self.inner.final(&tmp);
        self.outer.update(&tmp, hashLen(self.alg));
        self.outer.final(out);
        secureZero(&tmp, 64);
        secureZero(@ptrCast(self), @sizeOf(HmacCtx));
    }
};
pub fn hmacOnce(alg: u8, key: [*]const u8, keylen: usize, data: [*]const u8, datalen: usize, out: [*]u8) void {
    var ctx = HmacCtx.init(alg, key, keylen);
    ctx.update(data, datalen);
    ctx.final(out);
}
pub fn hkdfExtract(alg: u8, salt: [*]const u8, saltlen: usize, ikm: [*]const u8, ikmlen: usize, out: [*]u8) void {
    var zeros: [64]u8 = @splat(0);
    if (saltlen == 0) {
        hmacOnce(alg, &zeros, hashLen(alg), ikm, ikmlen, out);
    } else {
        hmacOnce(alg, salt, saltlen, ikm, ikmlen, out);
    }
}
pub fn hkdfExpand(alg: u8, prk: [*]const u8, info: [*]const u8, infolen: usize, out: [*]u8, outlen: usize) bool {
    const hlen = hashLen(alg);
    if (hlen == 0 or outlen > 255 * hlen) {
        secureZero(out, @min(outlen, 255 * 64));
        return false;
    }
    var t: [64]u8 = undefined;
    var tlen: usize = 0;
    var done: usize = 0;
    var counter: u8 = 1;
    while (done < outlen) {
        var ctx = HmacCtx.init(alg, prk, hlen);
        if (tlen > 0) ctx.update(&t, tlen);
        if (infolen > 0) ctx.update(info, infolen);
        ctx.update(@ptrCast(&counter), 1);
        ctx.final(&t);
        tlen = hlen;
        const take = @min(hlen, outlen - done);
        _ = c.memcpy(out + done, &t, take);
        done += take;
        counter +%= 1;
    }
    secureZero(&t, 64);
    return true;
}
pub fn hkdf(alg: u8, salt: [*]const u8, saltlen: usize, ikm: [*]const u8, ikmlen: usize, info: [*]const u8, infolen: usize, out: [*]u8, outlen: usize) bool {
    if (hashLen(alg) == 0) {
        secureZero(out, @min(outlen, 255 * 64));
        return false;
    }
    var prk: [64]u8 = undefined;
    hkdfExtract(alg, salt, saltlen, ikm, ikmlen, &prk);
    const ok = hkdfExpand(alg, &prk, info, infolen, out, outlen);
    secureZero(&prk, 64);
    return ok;
}
pub fn hkdfExpandLabel(alg: u8, secret: [*]const u8, label: []const u8, context: [*]const u8, contextlen: usize, out: [*]u8, outlen: usize) bool {
    var info: [4 + 6 + 255 + 1 + 255]u8 = undefined;
    const prefix = "tls13 ";
    const labellen = prefix.len + label.len;
    if (labellen > 255 or contextlen > 255 or outlen > 0xffff) {
        secureZero(out, @min(outlen, 255 * 64));
        return false;
    }
    info[0] = @truncate(outlen >> 8);
    info[1] = @truncate(outlen);
    info[2] = @truncate(labellen);
    _ = c.memcpy((info[3..].ptr), prefix.ptr, prefix.len);
    _ = c.memcpy((info[3 + prefix.len..].ptr), label.ptr, label.len);
    var pos = 3 + labellen;
    info[pos] = @truncate(contextlen);
    pos += 1;
    if (contextlen > 0) _ = c.memcpy((info[pos..].ptr), context, contextlen);
    pos += contextlen;
    return hkdfExpand(alg, secret, &info, pos, out, outlen);
}
pub fn deriveSecret(alg: u8, secret: [*]const u8, label: []const u8, transcript_hash: [*]const u8, out: [*]u8) bool {
    return hkdfExpandLabel(alg, secret, label, transcript_hash, hashLen(alg), out, hashLen(alg));
}

fn rotl32v(x: @Vector(4, u32), comptime n: u5) @Vector(4, u32) {
    const s: @Vector(4, u5) = @splat(n);
    const r: @Vector(4, u5) = @splat(0 -% n);
    return (x << s) | (x >> r);
}
fn quarterRoundV(st: *[16]@Vector(4, u32), a: usize, b: usize, cc: usize, d: usize) void {
    st[a] +%= st[b];
    st[d] = rotl32v(st[d] ^ st[a], 16);
    st[cc] +%= st[d];
    st[b] = rotl32v(st[b] ^ st[cc], 12);
    st[a] +%= st[b];
    st[d] = rotl32v(st[d] ^ st[a], 8);
    st[cc] +%= st[d];
    st[b] = rotl32v(st[b] ^ st[cc], 7);
}
pub fn chacha20Block(key: [*]const u8, nonce: [*]const u8, counter: u32, out: [*]u8) void {
    var st: [16]u32 = undefined;
    st[0] = 0x61707865;
    st[1] = 0x3320646e;
    st[2] = 0x79622d32;
    st[3] = 0x6b206574;
    for (0..8) |i| st[4 + i] = load32le(key + i * 4);
    st[12] = counter;
    for (0..3) |i| st[13 + i] = load32le(nonce + i * 4);
    var w = st;
    for (0..10) |_| {
        const idx = [8][4]usize{ .{ 0, 4, 8, 12 }, .{ 1, 5, 9, 13 }, .{ 2, 6, 10, 14 }, .{ 3, 7, 11, 15 }, .{ 0, 5, 10, 15 }, .{ 1, 6, 11, 12 }, .{ 2, 7, 8, 13 }, .{ 3, 4, 9, 14 } };
        for (idx) |q| {
            w[q[0]] +%= w[q[1]];
            w[q[3]] = (w[q[3]] ^ w[q[0]]) << 16 | (w[q[3]] ^ w[q[0]]) >> 16;
            w[q[2]] +%= w[q[3]];
            w[q[1]] = (w[q[1]] ^ w[q[2]]) << 12 | (w[q[1]] ^ w[q[2]]) >> 20;
            w[q[0]] +%= w[q[1]];
            w[q[3]] = (w[q[3]] ^ w[q[0]]) << 8 | (w[q[3]] ^ w[q[0]]) >> 24;
            w[q[2]] +%= w[q[3]];
            w[q[1]] = (w[q[1]] ^ w[q[2]]) << 7 | (w[q[1]] ^ w[q[2]]) >> 25;
        }
    }
    for (0..16) |i| store32le(out + i * 4, w[i] +% st[i]);
}
pub fn chacha20Xor(key: [*]const u8, nonce: [*]const u8, counter_start: u32, input: [*]const u8, out: [*]u8, len: usize) void {
    var done: usize = 0;
    var counter = counter_start;
    while (len - done >= 256) {
        var st: [16]@Vector(4, u32) = undefined;
        st[0] = @splat(0x61707865);
        st[1] = @splat(0x3320646e);
        st[2] = @splat(0x79622d32);
        st[3] = @splat(0x6b206574);
        for (0..8) |i| st[4 + i] = @splat(load32le(key + i * 4));
        st[12] = .{ counter, counter +% 1, counter +% 2, counter +% 3 };
        for (0..3) |i| st[13 + i] = @splat(load32le(nonce + i * 4));
        var w = st;
        for (0..10) |_| {
            quarterRoundV(&w, 0, 4, 8, 12);
            quarterRoundV(&w, 1, 5, 9, 13);
            quarterRoundV(&w, 2, 6, 10, 14);
            quarterRoundV(&w, 3, 7, 11, 15);
            quarterRoundV(&w, 0, 5, 10, 15);
            quarterRoundV(&w, 1, 6, 11, 12);
            quarterRoundV(&w, 2, 7, 8, 13);
            quarterRoundV(&w, 3, 4, 9, 14);
        }
        for (0..16) |i| {
            const ks = w[i] +% st[i];
            inline for (0..4) |lane| {
                const off = done + lane * 64 + i * 4;
                store32le(out + off, load32le(input + off) ^ ks[lane]);
            }
        }
        done += 256;
        counter +%= 4;
    }
    while (done < len) {
        var block: [64]u8 = undefined;
        chacha20Block(key, nonce, counter, &block);
        const take = @min(64, len - done);
        for (0..take) |i| out[done + i] = input[done + i] ^ block[i];
        secureZero(&block, 64);
        done += take;
        counter +%= 1;
    }
}

const Poly1305 = struct {
    r: [5]u64,
    h: [5]u64,
    pad: [16]u8,
    buf: [16]u8,
    buflen: usize,
    fn init(key: [*]const u8) Poly1305 {
        var t: [16]u8 = undefined;
        _ = c.memcpy(&t, key, 16);
        t[3] &= 15;
        t[7] &= 15;
        t[11] &= 15;
        t[15] &= 15;
        t[4] &= 252;
        t[8] &= 252;
        t[12] &= 252;
        var self = Poly1305{ .r = @splat(0), .h = @splat(0), .pad = undefined, .buf = @splat(0), .buflen = 0 };
        const t0 = load64le(&t);
        const t1 = load64le((t[8..].ptr));
        self.r[0] = t0 & 0x3ffffff;
        self.r[1] = ((t0 >> 26) | (t1 << 38)) & 0x3ffff03;
        self.r[2] = ((t0 >> 52) | (t1 << 12)) & 0x3ffc0ff;
        self.r[3] = (t1 >> 14) & 0x3f03fff;
        self.r[4] = (t1 >> 40) & 0x00fffff;
        _ = c.memcpy(&self.pad, key + 16, 16);
        return self;
    }
    fn block(self: *Poly1305, data: [*]const u8, len: usize, final_block: bool) void {
        var tmp: [17]u8 = @splat(0);
        _ = c.memcpy(&tmp, data, len);
        tmp[len] = 1;
        const t0 = load64le(&tmp);
        const t1 = load64le((tmp[8..].ptr));
        const hibit: u64 = if (final_block) 0 else (@as(u64, 1) << 24);
        self.h[0] += t0 & 0x3ffffff;
        self.h[1] += ((t0 >> 26) | (t1 << 38)) & 0x3ffffff;
        self.h[2] += ((t0 >> 52) | (t1 << 12)) & 0x3ffffff;
        self.h[3] += (t1 >> 14) & 0x3ffffff;
        self.h[4] += ((t1 >> 40) & 0x3ffffff) | hibit;
        const r = self.r;
        const s1 = r[1] * 5;
        const s2 = r[2] * 5;
        const s3 = r[3] * 5;
        const s4 = r[4] * 5;
        const h = self.h;
        var d: [5]u64 = undefined;
        d[0] = h[0] * r[0] + h[1] * s4 + h[2] * s3 + h[3] * s2 + h[4] * s1;
        d[1] = h[0] * r[1] + h[1] * r[0] + h[2] * s4 + h[3] * s3 + h[4] * s2;
        d[2] = h[0] * r[2] + h[1] * r[1] + h[2] * r[0] + h[3] * s4 + h[4] * s3;
        d[3] = h[0] * r[3] + h[1] * r[2] + h[2] * r[1] + h[3] * r[0] + h[4] * s4;
        d[4] = h[0] * r[4] + h[1] * r[3] + h[2] * r[2] + h[3] * r[1] + h[4] * r[0];
        var carry: u64 = d[0] >> 26;
        self.h[0] = d[0] & 0x3ffffff;
        d[1] += carry;
        carry = d[1] >> 26;
        self.h[1] = d[1] & 0x3ffffff;
        d[2] += carry;
        carry = d[2] >> 26;
        self.h[2] = d[2] & 0x3ffffff;
        d[3] += carry;
        carry = d[3] >> 26;
        self.h[3] = d[3] & 0x3ffffff;
        d[4] += carry;
        carry = d[4] >> 26;
        self.h[4] = d[4] & 0x3ffffff;
        self.h[0] += carry * 5;
        carry = self.h[0] >> 26;
        self.h[0] &= 0x3ffffff;
        self.h[1] += carry;
    }
    fn update(self: *Poly1305, data: [*]const u8, len: usize) void {
        var p = data;
        var n = len;
        if (self.buflen > 0) {
            const take = @min(16 - self.buflen, n);
            _ = c.memcpy(&self.buf[self.buflen], p, take);
            self.buflen += take;
            p += take;
            n -= take;
            if (self.buflen == 16) {
                self.block(&self.buf, 16, false);
                self.buflen = 0;
            }
        }
        while (n >= 16) {
            self.block(p, 16, false);
            p += 16;
            n -= 16;
        }
        if (n > 0) {
            _ = c.memcpy(&self.buf, p, n);
            self.buflen = n;
        }
    }
    fn final(self: *Poly1305, out: [*]u8) void {
        if (self.buflen > 0) {
            self.block(&self.buf, self.buflen, true);
            self.buflen = 0;
        }
        var h = self.h;
        var carry: u64 = h[1] >> 26;
        h[1] &= 0x3ffffff;
        h[2] += carry;
        carry = h[2] >> 26;
        h[2] &= 0x3ffffff;
        h[3] += carry;
        carry = h[3] >> 26;
        h[3] &= 0x3ffffff;
        h[4] += carry;
        carry = h[4] >> 26;
        h[4] &= 0x3ffffff;
        h[0] += carry * 5;
        carry = h[0] >> 26;
        h[0] &= 0x3ffffff;
        h[1] += carry;
        var g: [5]u64 = undefined;
        g[0] = h[0] + 5;
        carry = g[0] >> 26;
        g[0] &= 0x3ffffff;
        g[1] = h[1] + carry;
        carry = g[1] >> 26;
        g[1] &= 0x3ffffff;
        g[2] = h[2] + carry;
        carry = g[2] >> 26;
        g[2] &= 0x3ffffff;
        g[3] = h[3] + carry;
        carry = g[3] >> 26;
        g[3] &= 0x3ffffff;
        g[4] = h[4] +% carry -% (@as(u64, 1) << 26);
        const not_negative = (g[4] >> 63) ^ 1;
        const mask = 0 -% not_negative;
        const nmask = ~mask;
        for (0..5) |i| h[i] = (h[i] & nmask) | (g[i] & mask);
        const f0 = h[0] | (h[1] << 26);
        const f1 = (h[1] >> 6) | (h[2] << 20);
        const f2 = (h[2] >> 12) | (h[3] << 14);
        const f3 = (h[3] >> 18) | (h[4] << 8);
        const pad0 = load64le(&self.pad);
        const pad1 = load64le((self.pad[8..].ptr));
        const lo = (f0 | (f1 << 32)) +% pad0;
        const carry2: u64 = if (lo < pad0) 1 else 0;
        const hi = (f2 | (f3 << 32)) +% pad1 +% carry2;
        store64le(out, lo);
        store64le(out + 8, hi);
    }
};
pub fn poly1305Mac(key: [*]const u8, data: [*]const u8, len: usize, out: [*]u8) void {
    var ctx = Poly1305.init(key);
    ctx.update(data, len);
    ctx.final(out);
}
fn poly1305AeadTag(key: [*]const u8, aad: [*]const u8, aadlen: usize, ct: [*]const u8, ctlen: usize, out: [*]u8) void {
    var ctx = Poly1305.init(key);
    ctx.update(aad, aadlen);
    const aadpad = (16 - (aadlen % 16)) % 16;
    const zeros: [16]u8 = @splat(0);
    if (aadpad > 0) ctx.update(&zeros, aadpad);
    ctx.update(ct, ctlen);
    const ctpad = (16 - (ctlen % 16)) % 16;
    if (ctpad > 0) ctx.update(&zeros, ctpad);
    var lens: [16]u8 = undefined;
    store64le(&lens, @intCast(aadlen));
    store64le((lens[8..].ptr), @intCast(ctlen));
    ctx.update(&lens, 16);
    ctx.final(out);
}
pub fn chachaPolySeal(key: [*]const u8, nonce: [*]const u8, aad: [*]const u8, aadlen: usize, plain: [*]const u8, len: usize, out: [*]u8) void {
    if (len > max_aead_len or aadlen > max_aead_len) {
        secureZero(out, @min(len, max_aead_len) + 16);
        return;
    }
    var block0: [64]u8 = undefined;
    chacha20Block(key, nonce, 0, &block0);
    chacha20Xor(key, nonce, 1, plain, out, len);
    poly1305AeadTag(&block0, aad, aadlen, out, len, out + len);
    secureZero(&block0, 64);
}
pub fn chachaPolyOpen(key: [*]const u8, nonce: [*]const u8, aad: [*]const u8, aadlen: usize, ct: [*]const u8, len: usize, out: [*]u8) bool {
    if (len < 16 or len > max_aead_len + 16 or aadlen > max_aead_len) {
        if (len >= 16) secureZero(out, @min(len - 16, max_aead_len));
        return false;
    }
    const ctlen = len - 16;
    var block0: [64]u8 = undefined;
    chacha20Block(key, nonce, 0, &block0);
    var tag: [16]u8 = undefined;
    poly1305AeadTag(&block0, aad, aadlen, ct, ctlen, &tag);
    const ok = ctEqual(&tag, ct + ctlen, 16);
    secureZero(&block0, 64);
    secureZero(&tag, 16);
    if (!ok) {
        secureZero(out, ctlen);
        return false;
    }
    chacha20Xor(key, nonce, 1, ct, out, ctlen);
    return true;
}

fn gfMul8(a: u8, b: u8) u8 {
    var r: u8 = 0;
    var x = a;
    var y = b;
    for (0..8) |_| {
        const mask: u8 = 0 -% (y & 1);
        r ^= x & mask;
        const hi_mask: u8 = 0 -% (x >> 7);
        x = (x << 1) ^ (0x1b & hi_mask);
        y >>= 1;
    }
    return r;
}
fn gfInv8(a: u8) u8 {
    var r: u8 = 1;
    var i: u32 = 8;
    while (i > 0) {
        i -= 1;
        r = gfMul8(r, r);
        const cand = gfMul8(r, a);
        const bit: u8 = @intCast((@as(u16, 254) >> @intCast(i)) & 1);
        const mask: u8 = 0 -% bit;
        r = (cand & mask) | (r & ~mask);
    }
    return r;
}
fn aesSboxCt(x: u8) u8 {
    const inv = gfInv8(x);
    var s = inv;
    s ^= (inv << 1) | (inv >> 7);
    s ^= (inv << 2) | (inv >> 6);
    s ^= (inv << 3) | (inv >> 5);
    s ^= (inv << 4) | (inv >> 4);
    s ^= 0x63;
    return s;
}
fn aesInvSboxCt(y: u8) u8 {
    const x = ((y << 1) | (y >> 7)) ^ ((y << 3) | (y >> 5)) ^ ((y << 6) | (y >> 2)) ^ 0x05;
    return gfInv8(x);
}
const Vec16 = @Vector(16, u8);
const Vec2x64 = @Vector(2, u64);
var hw_crypto_state: u8 = 0;
const hw_aes_bit: u8 = 2;
const hw_clmul_bit: u8 = 4;
fn hwCpuid1Ecx() u32 {
    var a: u32 = undefined;
    var b: u32 = undefined;
    var cx: u32 = undefined;
    var d: u32 = undefined;
    asm volatile ("cpuid"
        : [a] "={eax}" (a),
          [b] "={ebx}" (b),
          [cx] "={ecx}" (cx),
          [d] "={edx}" (d),
        : [leaf] "{eax}" (@as(u32, 1)),
          [sub] "{ecx}" (@as(u32, 0)),
    );
    return cx;
}
fn hwCrypto() u8 {
    const cached = @atomicLoad(u8, &hw_crypto_state, .acquire);
    if (cached != 0) return cached;
    var state: u8 = 1;
    if (comptime builtin.cpu.arch == .x86_64) {
        const soft = if (c.getenv("IF_CRYPTO_SOFT")) |v| v[0] == '1' else false;
        if (!soft) {
            const ecx = hwCpuid1Ecx();
            if ((ecx >> 25) & 1 != 0) state |= hw_aes_bit;
            if ((ecx >> 1) & 1 != 0) state |= hw_clmul_bit;
        }
    }
    @atomicStore(u8, &hw_crypto_state, state, .release);
    return state;
}
inline fn hwAesEnc(st: Vec16, k: Vec16) Vec16 {
    return asm ("aesenc %[k], %[st]"
        : [ret] "=x" (-> Vec16),
        : [st] "0" (st),
          [k] "x" (k),
    );
}
inline fn hwAesEncLast(st: Vec16, k: Vec16) Vec16 {
    return asm ("aesenclast %[k], %[st]"
        : [ret] "=x" (-> Vec16),
        : [st] "0" (st),
          [k] "x" (k),
    );
}
inline fn hwClmul(a: u64, b: u64) u128 {
    const r = asm ("pclmulqdq $0, %[b], %[a]"
        : [ret] "=x" (-> Vec2x64),
        : [a] "0" (Vec2x64{ a, 0 }),
          [b] "x" (Vec2x64{ b, 0 }),
    );
    return @as(u128, r[0]) | (@as(u128, r[1]) << 64);
}
fn gfMul128Hw(a: u128, h: u128) u128 {
    const a_lo: u64 = @truncate(a);
    const a_hi: u64 = @truncate(a >> 64);
    const h_lo: u64 = @truncate(h);
    const h_hi: u64 = @truncate(h >> 64);
    const lo = hwClmul(a_lo, h_lo);
    const hi = hwClmul(a_hi, h_hi);
    const mid = hwClmul(a_lo, h_hi) ^ hwClmul(a_hi, h_lo);
    const c_low = lo ^ (mid << 64);
    const c_high = hi ^ (mid >> 64);
    const ov: u128 = (c_high >> 127) ^ (c_high >> 126) ^ (c_high >> 121);
    const folded = c_high ^ (c_high << 1) ^ (c_high << 2) ^ (c_high << 7);
    return c_low ^ folded ^ ov ^ (ov << 1) ^ (ov << 2) ^ (ov << 7);
}
const AesKey = struct {
    rk: [240]u8,
    rounds: usize,
    fn init(key: [*]const u8, keylen: usize) ?AesKey {
        if (keylen != 16 and keylen != 24 and keylen != 32) return null;
        var self = AesKey{ .rk = @splat(0), .rounds = keylen / 4 + 6 };
        _ = c.memcpy(&self.rk, key, keylen);
        const nk = keylen / 4;
        const total_words = 4 * (self.rounds + 1);
        var rcon: u8 = 1;
        var i = nk;
        while (i < total_words) : (i += 1) {
            var t0 = self.rk[(i - 1) * 4];
            var t1 = self.rk[(i - 1) * 4 + 1];
            var t2 = self.rk[(i - 1) * 4 + 2];
            var t3 = self.rk[(i - 1) * 4 + 3];
            if (i % nk == 0) {
                const tmp = t0;
                t0 = aesSboxCt(t1) ^ rcon;
                t1 = aesSboxCt(t2);
                t2 = aesSboxCt(t3);
                t3 = aesSboxCt(tmp);
                rcon = gfMul8(rcon, 2);
            } else if (nk > 6 and i % nk == 4) {
                t0 = aesSboxCt(t0);
                t1 = aesSboxCt(t1);
                t2 = aesSboxCt(t2);
                t3 = aesSboxCt(t3);
            }
            self.rk[i * 4] = self.rk[(i - nk) * 4] ^ t0;
            self.rk[i * 4 + 1] = self.rk[(i - nk) * 4 + 1] ^ t1;
            self.rk[i * 4 + 2] = self.rk[(i - nk) * 4 + 2] ^ t2;
            self.rk[i * 4 + 3] = self.rk[(i - nk) * 4 + 3] ^ t3;
        }
        return self;
    }
    fn encryptBlock(self: *const AesKey, input: [*]const u8, out: [*]u8) void {
        if (comptime builtin.cpu.arch == .x86_64) {
            if (hwCrypto() & hw_aes_bit != 0) {
                var st: Vec16 = input[0..16].*;
                st ^= @as(Vec16, self.rk[0..16].*);
                var round: usize = 1;
                while (round < self.rounds) : (round += 1) {
                    st = hwAesEnc(st, self.rk[round * 16 ..][0..16].*);
                }
                st = hwAesEncLast(st, self.rk[self.rounds * 16 ..][0..16].*);
                out[0..16].* = st;
                return;
            }
        }
        var state: [16]u8 = undefined;
        for (0..16) |i| state[i] = input[i] ^ self.rk[i];
        var round: usize = 1;
        while (round < self.rounds) : (round += 1) {
            var t: [16]u8 = undefined;
            for (0..4) |r| {
                for (0..4) |col| {
                    t[r + 4 * col] = aesSboxCt(state[r + 4 * ((col + r) % 4)]);
                }
            }
            for (0..4) |col| {
                const a0 = t[4 * col];
                const a1 = t[4 * col + 1];
                const a2 = t[4 * col + 2];
                const a3 = t[4 * col + 3];
                state[4 * col] = gfMul8(a0, 2) ^ gfMul8(a1, 3) ^ a2 ^ a3;
                state[4 * col + 1] = a0 ^ gfMul8(a1, 2) ^ gfMul8(a2, 3) ^ a3;
                state[4 * col + 2] = a0 ^ a1 ^ gfMul8(a2, 2) ^ gfMul8(a3, 3);
                state[4 * col + 3] = gfMul8(a0, 3) ^ a1 ^ a2 ^ gfMul8(a3, 2);
            }
            for (0..16) |i| state[i] ^= self.rk[round * 16 + i];
        }
        var t: [16]u8 = undefined;
        for (0..4) |r| {
            for (0..4) |col| {
                t[r + 4 * col] = aesSboxCt(state[r + 4 * ((col + r) % 4)]);
            }
        }
        for (0..16) |i| out[i] = t[i] ^ self.rk[self.rounds * 16 + i];
        secureZero(&state, state.len);
        secureZero(&t, t.len);
    }
};
pub fn aesEncryptBlock(key: [*]const u8, keylen: usize, input: [*]const u8, out: [*]u8) bool {
    var k = AesKey.init(key, keylen) orelse {
        secureZero(out, 16);
        return false;
    };
    defer secureZero(@ptrCast(&k), @sizeOf(AesKey));
    k.encryptBlock(input, out);
    return true;
}
fn ghashShift1(v_in: u128) u128 {
    const r: u128 = @as(u128, 0xe1) << 120;
    const mask: u128 = 0 -% (v_in & 1);
    return (v_in >> 1) ^ (r & mask);
}
const GHash = struct {
    table: [16]u128,
    red: [16]u128,
    y: [16]u8,
    h_std: u128 = 0,
    hw: bool = false,
    fn init(h: *const [16]u8) GHash {
        var self = GHash{ .table = @splat(0), .red = @splat(0), .y = @splat(0) };
        const hv: u128 = (@as(u128, load64be(h)) << 64) | load64be(h[8..].ptr);
        if (comptime builtin.cpu.arch == .x86_64) {
            if (hwCrypto() & hw_clmul_bit != 0) {
                self.hw = true;
                self.h_std = @bitReverse(hv);
                return self;
            }
        }
        var hx: [4]u128 = undefined;
        hx[0] = hv;
        hx[1] = ghashShift1(hx[0]);
        hx[2] = ghashShift1(hx[1]);
        hx[3] = ghashShift1(hx[2]);
        for (0..16) |n| {
            var v: u128 = 0;
            if (n & 8 != 0) v ^= hx[0];
            if (n & 4 != 0) v ^= hx[1];
            if (n & 2 != 0) v ^= hx[2];
            if (n & 1 != 0) v ^= hx[3];
            self.table[n] = v;
        }
        for (0..16) |n| {
            var v: u128 = @intCast(n);
            for (0..4) |_| v = ghashShift1(v);
            self.red[n] = v;
        }
        return self;
    }
    fn select128(table: *const [16]u128, idx: usize) u128 {
        var v: u128 = 0;
        for (0..16) |i| {
            const mask: u128 = 0 -% @as(u128, @intFromBool(i == idx));
            v |= table[i] & mask;
        }
        return v;
    }
    fn updateBlock(self: *GHash, block: [*]const u8) void {
        for (0..16) |i| self.y[i] ^= block[i];
        var xv: u128 = (@as(u128, load64be(&self.y)) << 64) | load64be(self.y[8..].ptr);
        if (comptime builtin.cpu.arch == .x86_64) {
            if (self.hw) {
                const r = @bitReverse(gfMul128Hw(@bitReverse(xv), self.h_std));
                store64be(&self.y, @truncate(r >> 64));
                store64be(self.y[8..].ptr, @truncate(r));
                return;
            }
        }
        var acc: u128 = 0;
        for (0..32) |_| {
            const nibble: usize = @intCast(xv & 0xf);
            xv >>= 4;
            acc = (acc >> 4) ^ select128(&self.red, @intCast(acc & 0xf)) ^ select128(&self.table, nibble);
        }
        store64be(&self.y, @truncate(acc >> 64));
        store64be(self.y[8..].ptr, @truncate(acc));
    }
    fn update(self: *GHash, data: [*]const u8, len: usize) void {
        var done: usize = 0;
        while (done + 16 <= len) {
            self.updateBlock(data + done);
            done += 16;
        }
        if (done < len) {
            var block: [16]u8 = @splat(0);
            _ = c.memcpy(&block, data + done, len - done);
            self.updateBlock(&block);
        }
    }
};
fn aesGcmCrypt(k: *const AesKey, nonce: [*]const u8, input: [*]const u8, out: [*]u8, len: usize) void {
    var counter: [16]u8 = @splat(0);
    _ = c.memcpy(&counter, nonce, 12);
    var ctr: u32 = 2;
    var done: usize = 0;
    while (done < len) {
        store32be((counter[12..].ptr), ctr);
        var ks: [16]u8 = undefined;
        k.encryptBlock(&counter, &ks);
        const take = @min(16, len - done);
        for (0..take) |i| out[done + i] = input[done + i] ^ ks[i];
        done += take;
        ctr +%= 1;
    }
}
fn aesGcmTag(k: *const AesKey, nonce: [*]const u8, aad: [*]const u8, aadlen: usize, ct: [*]const u8, ctlen: usize, out: [*]u8) void {
    var h: [16]u8 = undefined;
    const zeros: [16]u8 = @splat(0);
    k.encryptBlock(&zeros, &h);
    var gh = GHash.init(&h);
    gh.update(aad, aadlen);
    gh.update(ct, ctlen);
    var lens: [16]u8 = undefined;
    store64be(&lens, @as(u64, @intCast(aadlen)) * 8);
    store64be((lens[8..].ptr), @as(u64, @intCast(ctlen)) * 8);
    gh.updateBlock(&lens);
    var j0: [16]u8 = @splat(0);
    _ = c.memcpy(&j0, nonce, 12);
    store32be((j0[12..].ptr), 1);
    var s: [16]u8 = undefined;
    k.encryptBlock(&j0, &s);
    for (0..16) |i| out[i] = gh.y[i] ^ s[i];
}
pub fn aesGcmSeal(key: [*]const u8, keylen: usize, nonce: [*]const u8, aad: [*]const u8, aadlen: usize, plain: [*]const u8, len: usize, out: [*]u8) bool {
    if (len > max_aead_len or aadlen > max_aead_len) {
        secureZero(out, @min(len, max_aead_len) + 16);
        return false;
    }
    var k = AesKey.init(key, keylen) orelse {
        secureZero(out, len + 16);
        return false;
    };
    defer secureZero(@ptrCast(&k), @sizeOf(AesKey));
    aesGcmCrypt(&k, nonce, plain, out, len);
    aesGcmTag(&k, nonce, aad, aadlen, out, len, out + len);
    return true;
}
pub fn aesGcmOpen(key: [*]const u8, keylen: usize, nonce: [*]const u8, aad: [*]const u8, aadlen: usize, ct: [*]const u8, len: usize, out: [*]u8) bool {
    if (len < 16 or len > max_aead_len + 16 or aadlen > max_aead_len) {
        if (len >= 16) secureZero(out, @min(len - 16, max_aead_len));
        return false;
    }
    var k = AesKey.init(key, keylen) orelse {
        secureZero(out, len - 16);
        return false;
    };
    defer secureZero(@ptrCast(&k), @sizeOf(AesKey));
    const ctlen = len - 16;
    var tag: [16]u8 = undefined;
    aesGcmTag(&k, nonce, aad, aadlen, ct, ctlen, &tag);
    const tag_ok = ctEqual(&tag, ct + ctlen, 16);
    secureZero(&tag, 16);
    if (!tag_ok) {
        secureZero(out, ctlen);
        return false;
    }
    aesGcmCrypt(&k, nonce, ct, out, ctlen);
    return true;
}
pub fn aeadSeal(kind: u8, key: [*]const u8, nonce: [*]const u8, aad: [*]const u8, aadlen: usize, plain: [*]const u8, len: usize, out: [*]u8) bool {
    return switch (kind) {
        AEAD_AES128_GCM => aesGcmSeal(key, 16, nonce, aad, aadlen, plain, len, out),
        AEAD_AES256_GCM => aesGcmSeal(key, 32, nonce, aad, aadlen, plain, len, out),
        AEAD_CHACHA20_POLY1305 => blk: {
            if (len > max_aead_len or aadlen > max_aead_len) {
                secureZero(out, @min(len, max_aead_len) + 16);
                break :blk false;
            }
            chachaPolySeal(key, nonce, aad, aadlen, plain, len, out);
            break :blk true;
        },
        else => blk: {
            secureZero(out, @min(len, max_aead_len) + 16);
            break :blk false;
        },
    };
}
pub fn aeadOpen(kind: u8, key: [*]const u8, nonce: [*]const u8, aad: [*]const u8, aadlen: usize, ct: [*]const u8, len: usize, out: [*]u8) bool {
    return switch (kind) {
        AEAD_AES128_GCM => aesGcmOpen(key, 16, nonce, aad, aadlen, ct, len, out),
        AEAD_AES256_GCM => aesGcmOpen(key, 32, nonce, aad, aadlen, ct, len, out),
        AEAD_CHACHA20_POLY1305 => chachaPolyOpen(key, nonce, aad, aadlen, ct, len, out),
        else => blk: {
            if (len >= 16) secureZero(out, @min(len - 16, max_aead_len));
            break :blk false;
        },
    };
}

pub const MAX_LIMBS: usize = 128;
pub const Big = struct {
    l: [MAX_LIMBS]u64,
    n: usize,
    pub fn zero() Big {
        return .{ .l = @splat(0), .n = 1 };
    }
    pub fn one() Big {
        var r = Big.zero();
        r.l[0] = 1;
        return r;
    }
    pub fn fromU64(v: u64) Big {
        var r = Big.zero();
        r.l[0] = v;
        return r;
    }
    pub fn limbCount(self: *const Big) usize {
        return @min(@max(self.n, 1), MAX_LIMBS);
    }
    pub fn trimmed(self: Big) Big {
        var r = self;
        r.n = r.limbCount();
        while (r.n > 1 and r.l[r.n - 1] == 0) r.n -= 1;
        return r;
    }
    pub fn isZero(self: *const Big) bool {
        for (0..self.limbCount()) |i| {
            if (self.l[i] != 0) return false;
        }
        return true;
    }
    pub fn cmp(a: *const Big, b: *const Big) i32 {
        var i = @max(a.limbCount(), b.limbCount());
        while (i > 0) {
            i -= 1;
            const av = if (i < a.limbCount()) a.l[i] else 0;
            const bv = if (i < b.limbCount()) b.l[i] else 0;
            if (av < bv) return -1;
            if (av > bv) return 1;
        }
        return 0;
    }
    pub fn bitLen(self: *const Big) usize {
        const t = self.trimmed();
        if (t.isZero()) return 0;
        var top = t.l[t.n - 1];
        var bits: usize = (t.n - 1) * 64;
        while (top != 0) {
            bits += 1;
            top >>= 1;
        }
        return bits;
    }
    pub fn getBit(self: *const Big, i: usize) u64 {
        const limb = i / 64;
        if (limb >= self.limbCount()) return 0;
        return (self.l[limb] >> @intCast(i % 64)) & 1;
    }
    pub fn fromBytes(data: [*]const u8, len: usize) ?Big {
        if (len > MAX_LIMBS * 8) return null;
        var r = Big.zero();
        r.n = @max(1, (len + 7) / 8);
        for (0..len) |i| {
            const byte = data[len - 1 - i];
            r.l[i / 8] |= @as(u64, byte) << @intCast((i % 8) * 8);
        }
        return r.trimmed();
    }
    pub fn fromHex(s: []const u8) Big {
        if (s.len > MAX_LIMBS * 16) return Big.zero();
        var r = Big.zero();
        r.n = @max(1, ((s.len + 1) / 2 + 7) / 8);
        var idx: usize = 0;
        var i = s.len;
        while (i >= 2) {
            i -= 2;
            const hi = hexVal(s[i]);
            const lo = hexVal(s[i + 1]);
            const byte: u64 = (hi << 4) | lo;
            r.l[idx / 8] |= byte << @intCast((idx % 8) * 8);
            idx += 1;
        }
        if (i == 1) {
            const byte: u64 = hexVal(s[0]);
            r.l[idx / 8] |= byte << @intCast((idx % 8) * 8);
        }
        return r.trimmed();
    }
    fn hexVal(ch: u8) u64 {
        if (ch >= '0' and ch <= '9') return ch - '0';
        if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
        if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
        return 0;
    }
    pub fn toBytes(self: *const Big, out: [*]u8, len: usize) bool {
        if (len > MAX_LIMBS * 8) return false;
        if (self.bitLen() > len * 8) return false;
        for (0..len) |i| {
            const from_end = len - 1 - i;
            out[i] = if (from_end / 8 < self.limbCount()) @truncate(self.l[from_end / 8] >> @intCast((from_end % 8) * 8)) else 0;
        }
        return true;
    }
    pub fn subRaw(a: *const Big, b: *const Big) Big {
        var r = Big.zero();
        r.n = @max(a.limbCount(), b.limbCount());
        var borrow: u64 = 0;
        for (0..r.n) |i| {
            const av = if (i < a.limbCount()) a.l[i] else 0;
            const bv = if (i < b.limbCount()) b.l[i] else 0;
            const t1 = av -% borrow;
            const b1: u64 = if (t1 > av) 1 else 0;
            const t2 = t1 -% bv;
            const b2: u64 = if (t2 > t1) 1 else 0;
            r.l[i] = t2;
            borrow = b1 | b2;
        }
        return r.trimmed();
    }
    pub fn geMask(a: *const Big, b: *const Big, nlimbs_in: usize) u64 {
        const nlimbs = @min(nlimbs_in, MAX_LIMBS);
        var borrow: u64 = 0;
        for (0..nlimbs) |i| {
            const av: u128 = if (i < a.limbCount()) a.l[i] else 0;
            const bv: u128 = if (i < b.limbCount()) b.l[i] else 0;
            const diff = av -% bv -% borrow;
            borrow = @intCast((diff >> 64) & 1);
        }
        return 0 -% (1 - borrow);
    }
    pub fn eqMask(a: *const Big, b: *const Big, nlimbs_in: usize) u64 {
        const nlimbs = @min(nlimbs_in, MAX_LIMBS);
        var diff: u64 = 0;
        for (0..nlimbs) |i| {
            const av: u64 = if (i < a.limbCount()) a.l[i] else 0;
            const bv: u64 = if (i < b.limbCount()) b.l[i] else 0;
            diff |= av ^ bv;
        }
        const nonzero: u64 = (diff | (0 -% diff)) >> 63;
        return 0 -% (1 - nonzero);
    }
    pub fn zeroMask(a: *const Big, nlimbs_in: usize) u64 {
        const nlimbs = @min(nlimbs_in, MAX_LIMBS);
        var acc: u64 = 0;
        for (0..nlimbs) |i| acc |= if (i < a.limbCount()) a.l[i] else 0;
        const nonzero: u64 = (acc | (0 -% acc)) >> 63;
        return 0 -% (1 - nonzero);
    }
    pub fn select(mask: u64, x: *const Big, y: *const Big, nlimbs_in: usize) Big {
        const nlimbs = @min(nlimbs_in, MAX_LIMBS);
        var r = Big.zero();
        r.n = nlimbs;
        for (0..nlimbs) |i| {
            const xv: u64 = if (i < x.limbCount()) x.l[i] else 0;
            const yv: u64 = if (i < y.limbCount()) y.l[i] else 0;
            r.l[i] = (xv & mask) | (yv & ~mask);
        }
        return r;
    }
    pub fn mulU64(a: *const Big, v: u64) Big {
        var r = Big.zero();
        r.n = @min(MAX_LIMBS, a.limbCount() + 1);
        var carry: u128 = 0;
        for (0..r.n) |i| {
            const av: u128 = if (i < a.limbCount()) a.l[i] else 0;
            const prod = av * @as(u128, v) + carry;
            r.l[i] = @truncate(prod);
            carry = prod >> 64;
        }
        return r.trimmed();
    }
    pub fn addRaw(a: *const Big, b: *const Big) Big {
        var r = Big.zero();
        r.n = @min(MAX_LIMBS, @max(a.limbCount(), b.limbCount()) + 1);
        var carry: u128 = 0;
        for (0..r.n) |i| {
            const av: u128 = if (i < a.limbCount()) a.l[i] else 0;
            const bv: u128 = if (i < b.limbCount()) b.l[i] else 0;
            const sum = av + bv + carry;
            r.l[i] = @truncate(sum);
            carry = sum >> 64;
        }
        return r.trimmed();
    }
};

pub const MontCtx = struct {
    m: Big,
    r2: Big,
    mprime: u64,
    n: usize,
    pub fn init(modulus: Big) ?MontCtx {
        const m = modulus.trimmed();
        if (m.isZero() or (m.l[0] & 1) == 0) return null;
        if (m.n == 1 and m.l[0] == 1) return null;
        if (m.n > MAX_LIMBS) return null;
        var inv: u64 = 1;
        for (0..6) |_| {
            inv = inv *% (2 -% m.l[0] *% inv);
        }
        var ctx = MontCtx{ .m = m, .r2 = Big.one(), .mprime = 0 -% inv, .n = m.n };
        var x = Big.one();
        const doublings = 2 * 64 * m.n;
        for (0..doublings) |_| {
            x = ctx.addMod(&x, &x);
        }
        ctx.r2 = x;
        return ctx;
    }
    pub fn limbs(self: *const MontCtx) usize {
        return @min(@max(self.n, 1), MAX_LIMBS);
    }
    pub fn addMod(self: *const MontCtx, a: *const Big, b: *const Big) Big {
        const n = self.limbs();
        var r = Big.zero();
        r.n = n;
        var carry: u128 = 0;
        for (0..n) |i| {
            const sum: u128 = @as(u128, if (i < a.limbCount()) a.l[i] else 0) + @as(u128, if (i < b.limbCount()) b.l[i] else 0) + carry;
            r.l[i] = @truncate(sum);
            carry = sum >> 64;
        }
        var sub = Big.subRaw(&r, &self.m);
        sub.n = n;
        const mask = Big.geMask(&r, &self.m, n) | (0 -% @as(u64, @intFromBool(carry != 0)));
        return Big.select(mask, &sub, &r, n);
    }
    pub fn subMod(self: *const MontCtx, a: *const Big, b: *const Big) Big {
        const n = self.limbs();
        var diff = Big.subRaw(a, b);
        diff.n = n;
        var wrapped = Big.addRaw(&diff, &self.m);
        wrapped.n = n;
        const mask = Big.geMask(a, b, n);
        return Big.select(mask, &diff, &wrapped, n);
    }
    pub fn negMod(self: *const MontCtx, a: *const Big) Big {
        const n = self.limbs();
        var diff = Big.subRaw(&self.m, a);
        diff.n = n;
        var zero = Big.zero();
        zero.n = n;
        var any: u64 = 0;
        for (0..n) |i| any |= if (i < a.limbCount()) a.l[i] else 0;
        const mask: u64 = 0 -% @as(u64, @intFromBool(any == 0));
        return Big.select(mask, &zero, &diff, n);
    }
    pub fn montMul(self: *const MontCtx, a: *const Big, b: *const Big) Big {
        const n = self.limbs();
        var t: [2 * MAX_LIMBS + 2]u64 = @splat(0);
        for (0..n) |i| {
            var carry: u128 = 0;
            for (0..n) |j| {
                const sum: u128 = @as(u128, t[i + j]) + @as(u128, if (j < a.limbCount()) a.l[j] else 0) * @as(u128, if (i < b.limbCount()) b.l[i] else 0) + carry;
                t[i + j] = @truncate(sum);
                carry = sum >> 64;
            }
            var k = i + n;
            while (k < 2 * n + 2) : (k += 1) {
                const sum: u128 = @as(u128, t[k]) + carry;
                t[k] = @truncate(sum);
                carry = sum >> 64;
            }
        }
        for (0..n) |i| {
            const mm = t[i] *% self.mprime;
            var carry: u128 = 0;
            for (0..n) |j| {
                const sum: u128 = @as(u128, t[i + j]) + @as(u128, mm) * @as(u128, if (j < self.m.limbCount()) self.m.l[j] else 0) + carry;
                t[i + j] = @truncate(sum);
                carry = sum >> 64;
            }
            var k = i + n;
            while (k < 2 * n + 2) : (k += 1) {
                const sum: u128 = @as(u128, t[k]) + carry;
                t[k] = @truncate(sum);
                carry = sum >> 64;
            }
        }
        var r = Big.zero();
        r.n = n;
        for (0..n) |i| r.l[i] = t[n + i];
        const extra = t[2 * n] != 0 or t[2 * n + 1] != 0;
        var sub = Big.subRaw(&r, &self.m);
        sub.n = n;
        const mask = Big.geMask(&r, &self.m, n) | (0 -% @as(u64, @intFromBool(extra)));
        return Big.select(mask, &sub, &r, n);
    }
    pub fn toMont(self: *const MontCtx, a: *const Big) Big {
        var x = Big.zero();
        const take = @min(a.limbCount(), self.limbs());
        for (0..take) |i| x.l[i] = a.l[i];
        x.n = self.limbs();
        return self.montMul(&x, &self.r2);
    }
    pub fn fromMont(self: *const MontCtx, a: *const Big) Big {
        const one = Big.one();
        return self.montMul(a, &one);
    }
    pub fn mul(self: *const MontCtx, a: *const Big, b: *const Big) Big {
        return self.montMul(a, b);
    }
    pub fn sqr(self: *const MontCtx, a: *const Big) Big {
        return self.montMul(a, a);
    }
    pub fn powMontBits(self: *const MontCtx, base_mont: *const Big, exp: *const Big, bits_in: usize) Big {
        var result = self.toMont(&Big.one());
        var i = @min(bits_in, MAX_LIMBS * 64);
        while (i > 0) {
            i -= 1;
            result = self.sqr(&result);
            const cand = self.mul(&result, base_mont);
            const mask: u64 = 0 -% exp.getBit(i);
            result = Big.select(mask, &cand, &result, self.limbs());
        }
        return result;
    }
    pub fn powMont(self: *const MontCtx, base_mont: *const Big, exp: *const Big) Big {
        return self.powMontBits(base_mont, exp, exp.bitLen());
    }
    pub fn powPlain(self: *const MontCtx, base: *const Big, exp: *const Big) Big {
        const bm = self.toMont(base);
        const rm = self.powMont(&bm, exp);
        return self.fromMont(&rm);
    }
    pub fn invPrime(self: *const MontCtx, a_mont: *const Big) Big {
        var exp = Big.subRaw(&self.m, &Big.fromU64(2));
        exp.n = self.limbs();
        return self.powMontBits(a_mont, &exp, self.limbs() * 64);
    }
};

const Fe = [5]u64;
const fe_mask: u64 = (1 << 51) - 1;
fn feCarry(h_in: [5]i128) Fe {
    var h = h_in;
    for (0..3) |_| {
        for (0..5) |i| {
            const carry = h[i] >> 51;
            h[i] -= carry << 51;
            if (i < 4) {
                h[i + 1] += carry;
            } else {
                h[0] += carry * 19;
            }
        }
    }
    var out: Fe = undefined;
    for (0..5) |i| out[i] = @intCast(h[i]);
    return out;
}
fn feFromBytes(s: [*]const u8) Fe {
    const t0 = load64le(s);
    const t1 = load64le(s + 8);
    const t2 = load64le(s + 16);
    const t3 = load64le(s + 24);
    return .{
        t0 & fe_mask,
        ((t0 >> 51) | (t1 << 13)) & fe_mask,
        ((t1 >> 38) | (t2 << 26)) & fe_mask,
        ((t2 >> 25) | (t3 << 39)) & fe_mask,
        (t3 >> 12) & fe_mask,
    };
}
fn feToBytes(h_in: Fe, out: [*]u8) void {
    var h = feCarry(.{ @intCast(h_in[0]), @intCast(h_in[1]), @intCast(h_in[2]), @intCast(h_in[3]), @intCast(h_in[4]) });
    const p: Fe = .{ fe_mask - 18, fe_mask, fe_mask, fe_mask, fe_mask };
    var diff: [5]i128 = undefined;
    for (0..5) |i| diff[i] = @as(i128, @intCast(h[i])) - @as(i128, @intCast(p[i]));
    for (0..4) |i| {
        if (diff[i] < 0) {
            diff[i] += @as(i128, 1) << 51;
            diff[i + 1] -= 1;
        }
    }
    if (diff[4] >= 0) {
        for (0..5) |i| h[i] = @intCast(diff[i]);
    }
    var acc: u128 = 0;
    var accbits: u32 = 0;
    var pos: usize = 0;
    for (0..5) |i| {
        acc |= @as(u128, h[i]) << @intCast(accbits);
        accbits += 51;
        while (accbits >= 8 and pos < 32) {
            out[pos] = @truncate(acc);
            acc >>= 8;
            accbits -= 8;
            pos += 1;
        }
    }
    while (pos < 32) {
        out[pos] = @truncate(acc);
        acc >>= 8;
        pos += 1;
    }
}
fn feAdd(a: Fe, b: Fe) Fe {
    var h: [5]i128 = undefined;
    for (0..5) |i| h[i] = @as(i128, @intCast(a[i])) + @as(i128, @intCast(b[i]));
    return feCarry(h);
}
fn feSub(a: Fe, b: Fe) Fe {
    const two_p: [5]i128 = .{ (@as(i128, 1) << 52) - 38, (@as(i128, 1) << 52) - 2, (@as(i128, 1) << 52) - 2, (@as(i128, 1) << 52) - 2, (@as(i128, 1) << 52) - 2 };
    var h: [5]i128 = undefined;
    for (0..5) |i| h[i] = @as(i128, @intCast(a[i])) + two_p[i] - @as(i128, @intCast(b[i]));
    return feCarry(h);
}
fn feMul(a: Fe, b: Fe) Fe {
    var s: [5]i128 = undefined;
    for (0..5) |i| {
        var sum: i128 = 0;
        for (0..5) |j| {
            const prod: i128 = @as(i128, @intCast(a[j])) * @as(i128, @intCast(b[(i + 5 - j) % 5]));
            if (j <= i) {
                sum += prod;
            } else {
                sum += prod * 19;
            }
        }
        s[i] = sum;
    }
    return feCarry(s);
}
fn feSqr(a: Fe) Fe {
    return feMul(a, a);
}
fn feMulSmall(a: Fe, m: u64) Fe {
    var h: [5]i128 = undefined;
    for (0..5) |i| h[i] = @as(i128, @intCast(a[i])) * @as(i128, @intCast(m));
    return feCarry(h);
}
fn feCswap(a: *Fe, b: *Fe, swap: u64) void {
    const mask = 0 -% swap;
    for (0..5) |i| {
        const t = mask & (a[i] ^ b[i]);
        a[i] ^= t;
        b[i] ^= t;
    }
}
fn feInvert(a: Fe) Fe {
    var result: Fe = .{ 1, 0, 0, 0, 0 };
    var i: usize = 255;
    while (i > 0) {
        i -= 1;
        result = feSqr(result);
        if (i >= 5 or i == 3 or i == 1 or i == 0) {
            result = feMul(result, a);
        }
    }
    return result;
}
pub fn x25519(scalar_in: [*]const u8, point: [*]const u8, out: [*]u8) bool {
    var k: [32]u8 = undefined;
    _ = c.memcpy(&k, scalar_in, 32);
    k[0] &= 248;
    k[31] &= 127;
    k[31] |= 64;
    const x1 = feFromBytes(point);
    var x2: Fe = .{ 1, 0, 0, 0, 0 };
    var z2: Fe = .{ 0, 0, 0, 0, 0 };
    var x3 = x1;
    var z3: Fe = .{ 1, 0, 0, 0, 0 };
    var swap: u64 = 0;
    var t: usize = 255;
    while (t > 0) {
        t -= 1;
        const bit: u64 = (k[t / 8] >> @intCast(t % 8)) & 1;
        swap ^= bit;
        feCswap(&x2, &x3, swap);
        feCswap(&z2, &z3, swap);
        swap = bit;
        const a = feAdd(x2, z2);
        const aa = feSqr(a);
        const b = feSub(x2, z2);
        const bb = feSqr(b);
        const e = feSub(aa, bb);
        const cc = feAdd(x3, z3);
        const d = feSub(x3, z3);
        const da = feMul(d, a);
        const cb = feMul(cc, b);
        x3 = feSqr(feAdd(da, cb));
        z3 = feMul(x1, feSqr(feSub(da, cb)));
        x2 = feMul(aa, bb);
        z2 = feMul(e, feAdd(aa, feMulSmall(e, 121665)));
    }
    feCswap(&x2, &x3, swap);
    feCswap(&z2, &z3, swap);
    const result = feMul(x2, feInvert(z2));
    feToBytes(result, out);
    secureZero(&k, 32);
    var acc: u8 = 0;
    for (0..32) |i| acc |= out[i];
    if (acc == 0) secureZero(out, 32);
    return acc != 0;
}
pub fn x25519Base(scalar: [*]const u8, out: [*]u8) bool {
    var base: [32]u8 = @splat(0);
    base[0] = 9;
    return x25519(scalar, &base, out);
}

pub const Curve = struct {
    id: u8,
    size: usize,
    p: Big,
    b: Big,
    gx: Big,
    gy: Big,
    n: Big,
};
pub fn getCurve(id: u8) ?Curve {
    return switch (id) {
        CURVE_P256 => .{
            .id = id,
            .size = 32,
            .p = Big.fromHex("ffffffff00000001000000000000000000000000ffffffffffffffffffffffff"),
            .b = Big.fromHex("5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b"),
            .gx = Big.fromHex("6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296"),
            .gy = Big.fromHex("4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5"),
            .n = Big.fromHex("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551"),
        },
        CURVE_P384 => .{
            .id = id,
            .size = 48,
            .p = Big.fromHex("fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff"),
            .b = Big.fromHex("b3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef"),
            .gx = Big.fromHex("aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7"),
            .gy = Big.fromHex("3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f"),
            .n = Big.fromHex("ffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973"),
        },
        CURVE_P521 => .{
            .id = id,
            .size = 66,
            .p = Big.fromHex("01ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"),
            .b = Big.fromHex("0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef451fd46b503f00"),
            .gx = Big.fromHex("00c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66"),
            .gy = Big.fromHex("011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088be94769fd16650"),
            .n = Big.fromHex("01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409"),
        },
        else => null,
    };
}
const JacPoint = struct {
    x: Big,
    y: Big,
    z: Big,
    inf: bool,
};
fn jacInf(ctx: *const MontCtx) JacPoint {
    var one = ctx.toMont(&Big.one());
    one.n = ctx.n;
    var zero = Big.zero();
    zero.n = ctx.n;
    return .{ .x = one, .y = one, .z = zero, .inf = true };
}
fn jacFromAffine(ctx: *const MontCtx, x: *const Big, y: *const Big) JacPoint {
    return .{ .x = ctx.toMont(x), .y = ctx.toMont(y), .z = ctx.toMont(&Big.one()), .inf = false };
}
fn jacDouble(ctx: *const MontCtx, p: JacPoint) JacPoint {
    const a = ctx.sqr(&p.x);
    const b = ctx.sqr(&p.y);
    const cc = ctx.sqr(&b);
    const xb = ctx.addMod(&p.x, &b);
    var d = ctx.subMod(&ctx.sqr(&xb), &a);
    d = ctx.subMod(&d, &cc);
    d = ctx.addMod(&d, &d);
    const zsq = ctx.sqr(&p.z);
    var e = ctx.subMod(&p.x, &zsq);
    const e2 = ctx.addMod(&p.x, &zsq);
    e = ctx.mul(&e, &e2);
    e = ctx.addMod(&ctx.addMod(&e, &e), &e);
    const f = ctx.sqr(&e);
    var x3 = ctx.subMod(&f, &ctx.addMod(&d, &d));
    var y3 = ctx.subMod(&d, &x3);
    y3 = ctx.mul(&e, &y3);
    var cc8 = cc;
    for (0..3) |_| cc8 = ctx.addMod(&cc8, &cc8);
    y3 = ctx.subMod(&y3, &cc8);
    var z3 = ctx.addMod(&p.y, &p.z);
    z3 = ctx.subMod(&ctx.sqr(&z3), &b);
    z3 = ctx.subMod(&z3, &zsq);
    const computed = JacPoint{ .x = x3, .y = y3, .z = z3, .inf = false };
    const inf_mask = Big.zeroMask(&p.y, ctx.n) | (0 -% @as(u64, @intFromBool(p.inf)));
    return jacSelect(inf_mask, jacInf(ctx), computed);
}
fn jacAdd(ctx: *const MontCtx, p: JacPoint, q: JacPoint) JacPoint {
    const z1z1 = ctx.sqr(&p.z);
    const z2z2 = ctx.sqr(&q.z);
    const uu1 = ctx.mul(&p.x, &z2z2);
    const uu2 = ctx.mul(&q.x, &z1z1);
    const s1 = ctx.mul(&p.y, &ctx.mul(&q.z, &z2z2));
    const s2 = ctx.mul(&q.y, &ctx.mul(&p.z, &z1z1));
    const uu_eq = Big.eqMask(&uu1, &uu2, ctx.n);
    const s_eq = Big.eqMask(&s1, &s2, ctx.n);
    const h = ctx.subMod(&uu2, &uu1);
    const two_h = ctx.addMod(&h, &h);
    const i = ctx.sqr(&two_h);
    const j = ctx.mul(&h, &i);
    var r = ctx.subMod(&s2, &s1);
    r = ctx.addMod(&r, &r);
    const v = ctx.mul(&uu1, &i);
    var x3 = ctx.sqr(&r);
    x3 = ctx.subMod(&x3, &j);
    x3 = ctx.subMod(&x3, &ctx.addMod(&v, &v));
    var y3 = ctx.subMod(&v, &x3);
    y3 = ctx.mul(&r, &y3);
    var s1j = ctx.mul(&s1, &j);
    s1j = ctx.addMod(&s1j, &s1j);
    y3 = ctx.subMod(&y3, &s1j);
    var z3 = ctx.addMod(&p.z, &q.z);
    z3 = ctx.subMod(&ctx.sqr(&z3), &z1z1);
    z3 = ctx.subMod(&z3, &z2z2);
    z3 = ctx.mul(&z3, &h);
    var result = JacPoint{ .x = x3, .y = y3, .z = z3, .inf = false };
    result = jacSelect(uu_eq & s_eq, jacDouble(ctx, p), result);
    result = jacSelect(uu_eq & ~s_eq, jacInf(ctx), result);
    result = jacSelect(0 -% @as(u64, @intFromBool(q.inf)), p, result);
    result = jacSelect(0 -% @as(u64, @intFromBool(p.inf)), q, result);
    return result;
}
fn jacSelect(mask: u64, x: JacPoint, y: JacPoint) JacPoint {
    const nlimbs = @max(x.x.n, y.x.n);
    return .{
        .x = Big.select(mask, &x.x, &y.x, nlimbs),
        .y = Big.select(mask, &x.y, &y.y, nlimbs),
        .z = Big.select(mask, &x.z, &y.z, nlimbs),
        .inf = ((@as(u8, @intFromBool(x.inf)) & @as(u8, @truncate(mask))) | (@as(u8, @intFromBool(y.inf)) & ~@as(u8, @truncate(mask)))) != 0,
    };
}
fn jacScalarMulBits(ctx: *const MontCtx, k: *const Big, bits_in: usize, p: JacPoint) JacPoint {
    var result = jacInf(ctx);
    var i = @min(bits_in, MAX_LIMBS * 64);
    while (i > 0) {
        i -= 1;
        result = jacDouble(ctx, result);
        const cand = jacAdd(ctx, result, p);
        const mask: u64 = 0 -% k.getBit(i);
        result = jacSelect(mask, cand, result);
    }
    return result;
}
fn jacScalarMul(ctx: *const MontCtx, k: *const Big, p: JacPoint) JacPoint {
    return jacScalarMulBits(ctx, k, k.bitLen(), p);
}
fn jacToAffine(ctx: *const MontCtx, p: JacPoint, out_x: *Big, out_y: *Big) bool {
    if (p.inf) return false;
    const zinv = ctx.invPrime(&p.z);
    const zinv2 = ctx.sqr(&zinv);
    const zinv3 = ctx.mul(&zinv2, &zinv);
    out_x.* = ctx.fromMont(&ctx.mul(&p.x, &zinv2));
    out_y.* = ctx.fromMont(&ctx.mul(&p.y, &zinv3));
    return true;
}
pub fn ecPointOnCurve(curve: *const Curve, x: *const Big, y: *const Big) bool {
    if (Big.cmp(x, &curve.p) >= 0 or Big.cmp(y, &curve.p) >= 0) return false;
    const ctx = MontCtx.init(curve.p) orelse return false;
    const xm = ctx.toMont(x);
    const ym = ctx.toMont(y);
    const lhs = ctx.sqr(&ym);
    var rhs = ctx.mul(&ctx.sqr(&xm), &xm);
    const three_x = ctx.addMod(&ctx.addMod(&xm, &xm), &xm);
    rhs = ctx.subMod(&rhs, &three_x);
    rhs = ctx.addMod(&rhs, &ctx.toMont(&curve.b));
    return Big.cmp(&lhs, &rhs) == 0;
}
pub fn ecParsePoint(curve: *const Curve, data: [*]const u8, len: usize, out_x: *Big, out_y: *Big) bool {
    const size = curve.size;
    if (len == 1 + 2 * size and data[0] == 4) {
        out_x.* = Big.fromBytes(data + 1, size) orelse return false;
        out_y.* = Big.fromBytes(data + 1 + size, size) orelse return false;
        return ecPointOnCurve(curve, out_x, out_y);
    }
    if (len == 1 + size and (data[0] == 2 or data[0] == 3)) {
        const x = Big.fromBytes(data + 1, size) orelse return false;
        if (Big.cmp(&x, &curve.p) >= 0) return false;
        const ctx = MontCtx.init(curve.p) orelse return false;
        const xm = ctx.toMont(&x);
        var rhs = ctx.mul(&ctx.sqr(&xm), &xm);
        const three_x = ctx.addMod(&ctx.addMod(&xm, &xm), &xm);
        rhs = ctx.subMod(&rhs, &three_x);
        rhs = ctx.addMod(&rhs, &ctx.toMont(&curve.b));
        var exp = Big.addRaw(&curve.p, &Big.one());
        var carry: u64 = 0;
        var idx = exp.n;
        while (idx > 0) {
            idx -= 1;
            const cur = exp.l[idx];
            exp.l[idx] = (cur >> 2) | (carry << 62);
            carry = cur & 3;
        }
        exp = exp.trimmed();
        const y_mont = ctx.powMontBits(&rhs, &exp, ctx.n * 64);
        var y = ctx.fromMont(&y_mont);
        const want_odd: u64 = if (data[0] == 3) 1 else 0;
        if ((y.l[0] & 1) != want_odd) {
            y = Big.subRaw(&curve.p, &y);
        }
        out_x.* = x;
        out_y.* = y;
        return ecPointOnCurve(curve, out_x, out_y);
    }
    return false;
}
pub fn ecScalarMulAffine(curve: *const Curve, k: *const Big, px: *const Big, py: *const Big, out_x: *Big, out_y: *Big) bool {
    if (!ecPointOnCurve(curve, px, py)) return false;
    const nlimbs = @max(curve.n.n, k.n);
    if (Big.zeroMask(k, nlimbs) != 0) return false;
    if (Big.geMask(k, &curve.n, nlimbs) != 0) return false;
    const ctx = MontCtx.init(curve.p) orelse return false;
    var blind_bytes: [8]u8 = undefined;
    if (!randomBytes(&blind_bytes, blind_bytes.len)) return false;
    const blind = load64le(&blind_bytes);
    secureZero(&blind_bytes, blind_bytes.len);
    const offset = Big.mulU64(&curve.n, blind);
    var blinded = Big.addRaw(k, &offset);
    defer secureZero(@ptrCast(&blinded), @sizeOf(Big));
    const p = jacFromAffine(&ctx, px, py);
    const r = jacScalarMulBits(&ctx, &blinded, curve.size * 8 + 64, p);
    return jacToAffine(&ctx, r, out_x, out_y);
}
pub fn ecdh(curve_id: u8, priv_bytes: [*]const u8, priv_len: usize, peer: [*]const u8, peer_len: usize, out: [*]u8) bool {
    const curve = getCurve(curve_id) orelse return false;
    var px: Big = undefined;
    var py: Big = undefined;
    if (!ecParsePoint(&curve, peer, peer_len, &px, &py)) { secureZero(out, curve.size); return false; }
    var k = Big.fromBytes(priv_bytes, priv_len) orelse { secureZero(out, curve.size); return false; };
    defer secureZero(@ptrCast(&k), @sizeOf(Big));
    if (k.isZero() or Big.cmp(&k, &curve.n) >= 0) { secureZero(out, curve.size); return false; }
    var rx: Big = undefined;
    var ry: Big = undefined;
    if (!ecScalarMulAffine(&curve, &k, &px, &py, &rx, &ry)) { secureZero(out, curve.size); return false; }
    if (!rx.toBytes(out, curve.size)) { secureZero(out, curve.size); return false; }
    return true;
}
fn randomScalarBytes(curve: *const Curve, out: [*]u8) bool {
    if (!randomBytes(out, curve.size)) return false;
    const excess = curve.size * 8 - curve.n.bitLen();
    if (excess > 0 and excess < 8) {
        out[0] &= @as(u8, 0xff) >> @intCast(excess);
    }
    return true;
}
pub fn ecGenerate(curve_id: u8, priv_out: [*]u8, pub_out: [*]u8) bool {
    const curve = getCurve(curve_id) orelse return false;
    var tries: usize = 0;
    while (tries < 128) : (tries += 1) {
        if (!randomScalarBytes(&curve, priv_out)) { secureZero(priv_out, curve.size); secureZero(pub_out, 1 + 2 * curve.size); return false; }
        var k = Big.fromBytes(priv_out, curve.size) orelse { secureZero(priv_out, curve.size); secureZero(pub_out, 1 + 2 * curve.size); return false; };
        defer secureZero(@ptrCast(&k), @sizeOf(Big));
        if (k.isZero() or Big.cmp(&k, &curve.n) >= 0) continue;
        var rx: Big = undefined;
        var ry: Big = undefined;
        if (!ecScalarMulAffine(&curve, &k, &curve.gx, &curve.gy, &rx, &ry)) { secureZero(priv_out, curve.size); secureZero(pub_out, 1 + 2 * curve.size); return false; }
        pub_out[0] = 4;
        if (!rx.toBytes(pub_out + 1, curve.size)) {
            secureZero(priv_out, curve.size);
            secureZero(pub_out, 1 + 2 * curve.size);
            return false;
        }
        if (!ry.toBytes(pub_out + 1 + curve.size, curve.size)) {
            secureZero(priv_out, curve.size);
            secureZero(pub_out, 1 + 2 * curve.size);
            return false;
        }
        return true;
    }
    secureZero(priv_out, curve.size);
    secureZero(pub_out, 1 + 2 * curve.size);
    return false;
}
pub fn ecdsaVerify(curve_id: u8, pubkey: [*]const u8, pubkey_len: usize, digest: [*]const u8, digest_len: usize, sig_r: *const Big, sig_s: *const Big) bool {
    const curve = getCurve(curve_id) orelse return false;
    if (sig_r.isZero() or sig_s.isZero()) return false;
    if (Big.cmp(sig_r, &curve.n) >= 0 or Big.cmp(sig_s, &curve.n) >= 0) return false;
    var qx: Big = undefined;
    var qy: Big = undefined;
    if (!ecParsePoint(&curve, pubkey, pubkey_len, &qx, &qy)) return false;
    var z = Big.fromBytes(digest, digest_len) orelse return false;
    const nbits = curve.n.bitLen();
    const dbits = digest_len * 8;
    if (dbits > nbits) {
        const shift = dbits - nbits;
        const zn = z.limbCount();
        var idx: usize = 0;
        while (idx < zn) : (idx += 1) {
            const src = idx + shift / 64;
            var v: u64 = 0;
            if (src < zn) {
                v = z.l[src] >> @intCast(shift % 64);
                if (shift % 64 != 0 and src + 1 < zn) v |= z.l[src + 1] << @intCast(64 - (shift % 64));
            }
            z.l[idx] = v;
        }
        z = z.trimmed();
    }
    const nctx = MontCtx.init(curve.n) orelse return false;
    var s_mod = sig_s.*;
    s_mod.n = nctx.n;
    const w_mont = nctx.invPrime(&nctx.toMont(&s_mod));
    const w = nctx.fromMont(&w_mont);
    var z_mod = z;
    if (Big.cmp(&z_mod, &curve.n) >= 0) {
        z_mod = Big.subRaw(&z_mod, &curve.n);
    }
    z_mod.n = nctx.n;
    var r_mod = sig_r.*;
    r_mod.n = nctx.n;
    const uu1 = nctx.fromMont(&nctx.mul(&nctx.toMont(&z_mod), &w_mont));
    const uu2 = nctx.fromMont(&nctx.mul(&nctx.toMont(&r_mod), &w_mont));
    _ = w;
    const pctx = MontCtx.init(curve.p) orelse return false;
    const g = jacFromAffine(&pctx, &curve.gx, &curve.gy);
    const q = jacFromAffine(&pctx, &qx, &qy);
    const point = jacAdd(&pctx, jacScalarMulBits(&pctx, &uu1, curve.n.bitLen(), g), jacScalarMulBits(&pctx, &uu2, curve.n.bitLen(), q));
    var rx: Big = undefined;
    var ry: Big = undefined;
    if (!jacToAffine(&pctx, point, &rx, &ry)) return false;
    var v = rx;
    while (Big.cmp(&v, &curve.n) >= 0) {
        v = Big.subRaw(&v, &curve.n);
    }
    return Big.cmp(&v, sig_r) == 0;
}
pub fn ecdsaVerifyDer(curve_id: u8, pubkey: [*]const u8, pubkey_len: usize, digest: [*]const u8, digest_len: usize, sig: [*]const u8, sig_len: usize) bool {
    var pos: usize = 0;
    if (sig_len < 8 or sig[pos] != 0x30) return false;
    pos += 1;
    var seq_len: usize = 0;
    if (!derReadLen(sig, sig_len, &pos, &seq_len)) return false;
    if (pos + seq_len != sig_len) return false;
    var r: Big = undefined;
    var s: Big = undefined;
    if (!derReadInt(sig, sig_len, &pos, &r)) return false;
    if (!derReadInt(sig, sig_len, &pos, &s)) return false;
    if (pos != sig_len) return false;
    return ecdsaVerify(curve_id, pubkey, pubkey_len, digest, digest_len, &r, &s);
}
fn rfc6979Init(curve: *const Curve, d: *const Big, z: *const Big, v_out: *[64]u8, k_out: *[64]u8, hlen_out: *usize) bool {
    const alg: u8 = switch (curve.id) {
        CURVE_P256 => HASH_SHA256,
        CURVE_P384 => HASH_SHA384,
        else => HASH_SHA512,
    };
    const hlen = hashLen(alg);
    hlen_out.* = hlen;
    var bx: [132]u8 = undefined;
    if (!d.toBytes(&bx, curve.size)) return false;
    if (!z.toBytes(bx[curve.size..].ptr, curve.size)) return false;
    for (0..hlen) |i| {
        v_out[i] = 1;
        k_out[i] = 0;
    }
    var msg: [64 + 1 + 132]u8 = undefined;
    var round: usize = 0;
    while (round < 2) : (round += 1) {
        _ = c.memcpy(&msg, v_out, hlen);
        msg[hlen] = @intCast(round);
        _ = c.memcpy(msg[hlen + 1 ..].ptr, &bx, curve.size * 2);
        hmacOnce(alg, k_out, hlen, &msg, hlen + 1 + curve.size * 2, k_out);
        hmacOnce(alg, k_out, hlen, v_out, hlen, v_out);
    }
    secureZero(&bx, bx.len);
    secureZero(&msg, msg.len);
    return true;
}
fn rfc6979Next(curve: *const Curve, v: *[64]u8, k_state: *[64]u8, hlen: usize, out_k: *Big) bool {
    const alg: u8 = switch (curve.id) {
        CURVE_P256 => HASH_SHA256,
        CURVE_P384 => HASH_SHA384,
        else => HASH_SHA512,
    };
    var t: [66]u8 = undefined;
    var tlen: usize = 0;
    while (tlen < curve.size) {
        hmacOnce(alg, k_state, hlen, v, hlen, v);
        const take = @min(hlen, curve.size - tlen);
        _ = c.memcpy(t[tlen..].ptr, v, take);
        tlen += take;
    }
    const excess = curve.size * 8 - curve.n.bitLen();
    if (excess > 0 and excess < 8) t[0] &= @as(u8, 0xff) >> @intCast(excess);
    const candidate = Big.fromBytes(&t, curve.size) orelse return false;
    secureZero(&t, t.len);
    out_k.* = candidate;
    return true;
}
fn rfc6979Retry(curve: *const Curve, v: *[64]u8, k_state: *[64]u8, hlen: usize) void {
    const alg: u8 = switch (curve.id) {
        CURVE_P256 => HASH_SHA256,
        CURVE_P384 => HASH_SHA384,
        else => HASH_SHA512,
    };
    var msg: [65]u8 = undefined;
    _ = c.memcpy(&msg, v, hlen);
    msg[hlen] = 0;
    hmacOnce(alg, k_state, hlen, &msg, hlen + 1, k_state);
    hmacOnce(alg, k_state, hlen, v, hlen, v);
    secureZero(&msg, msg.len);
}
pub fn ecdsaSignDer(curve_id: u8, priv_bytes: [*]const u8, priv_len: usize, digest: [*]const u8, digest_len: usize, out: [*]u8, out_cap: usize, out_len: *usize) bool {
    const curve = getCurve(curve_id) orelse return false;
    var d = Big.fromBytes(priv_bytes, priv_len) orelse return false;
    defer secureZero(@ptrCast(&d), @sizeOf(Big));
    if (d.isZero() or Big.cmp(&d, &curve.n) >= 0) return false;
    var z = Big.fromBytes(digest, digest_len) orelse return false;
    const nbits = curve.n.bitLen();
    if (digest_len * 8 > nbits) {
        const shift = digest_len * 8 - nbits;
        const zn = z.limbCount();
        var idx: usize = 0;
        while (idx < zn) : (idx += 1) {
            const src = idx + shift / 64;
            var v: u64 = 0;
            if (src < zn) {
                v = z.l[src] >> @intCast(shift % 64);
                if (shift % 64 != 0 and src + 1 < zn) v |= z.l[src + 1] << @intCast(64 - (shift % 64));
            }
            z.l[idx] = v;
        }
        z = z.trimmed();
    }
    while (Big.cmp(&z, &curve.n) >= 0) z = Big.subRaw(&z, &curve.n);
    const nctx = MontCtx.init(curve.n) orelse return false;
    var drbg_v: [64]u8 = undefined;
    var drbg_k: [64]u8 = undefined;
    var drbg_hlen: usize = 0;
    if (!rfc6979Init(&curve, &d, &z, &drbg_v, &drbg_k, &drbg_hlen)) return false;
    defer {
        secureZero(&drbg_v, drbg_v.len);
        secureZero(&drbg_k, drbg_k.len);
    }
    var tries: usize = 0;
    while (tries < 128) : (tries += 1) {
        var k: Big = undefined;
        defer secureZero(@ptrCast(&k), @sizeOf(Big));
        if (!rfc6979Next(&curve, &drbg_v, &drbg_k, drbg_hlen, &k)) return false;
        if (k.isZero() or Big.cmp(&k, &curve.n) >= 0) {
            rfc6979Retry(&curve, &drbg_v, &drbg_k, drbg_hlen);
            continue;
        }
        var rx: Big = undefined;
        var ry: Big = undefined;
        if (!ecScalarMulAffine(&curve, &k, &curve.gx, &curve.gy, &rx, &ry)) continue;
        var r = rx;
        while (Big.cmp(&r, &curve.n) >= 0) r = Big.subRaw(&r, &curve.n);
        if (r.isZero()) {
            rfc6979Retry(&curve, &drbg_v, &drbg_k, drbg_hlen);
            continue;
        }
        var k_mod = k;
        k_mod.n = nctx.n;
        const kinv = nctx.invPrime(&nctx.toMont(&k_mod));
        var z_mod = z;
        z_mod.n = nctx.n;
        var r_mod = r;
        r_mod.n = nctx.n;
        var d_mod = d;
        d_mod.n = nctx.n;
        const rd = nctx.mul(&nctx.toMont(&r_mod), &nctx.toMont(&d_mod));
        const sum = nctx.addMod(&nctx.toMont(&z_mod), &rd);
        var s_val = nctx.fromMont(&nctx.mul(&kinv, &sum));
        if (s_val.isZero()) {
            rfc6979Retry(&curve, &drbg_v, &drbg_k, drbg_hlen);
            continue;
        }
        var half_n = curve.n;
        {
            var carry: u64 = 0;
            var idx = half_n.n;
            while (idx > 0) {
                idx -= 1;
                const cur = half_n.l[idx];
                half_n.l[idx] = (cur >> 1) | (carry << 63);
                carry = cur & 1;
            }
            half_n = half_n.trimmed();
        }
        if (Big.cmp(&s_val, &half_n) > 0) {
            s_val = Big.subRaw(&curve.n, &s_val);
        }
        var r_bytes: [66]u8 = undefined;
        var s_bytes: [66]u8 = undefined;
        if (!r.toBytes(&r_bytes, curve.size)) return false;
        if (!s_val.toBytes(&s_bytes, curve.size)) return false;
        var r_start: usize = 0;
        while (r_start + 1 < curve.size and r_bytes[r_start] == 0) r_start += 1;
        var s_start: usize = 0;
        while (s_start + 1 < curve.size and s_bytes[s_start] == 0) s_start += 1;
        const r_len = curve.size - r_start + @as(usize, if (r_bytes[r_start] & 0x80 != 0) 1 else 0);
        const s_len = curve.size - s_start + @as(usize, if (s_bytes[s_start] & 0x80 != 0) 1 else 0);
        const total = 2 + 2 + r_len + 2 + s_len;
        if (total > out_cap or total > 127) return false;
        var pos: usize = 0;
        out[pos] = 0x30;
        pos += 1;
        out[pos] = @truncate(total - 2);
        pos += 1;
        out[pos] = 0x02;
        pos += 1;
        out[pos] = @truncate(r_len);
        pos += 1;
        if (r_bytes[r_start] & 0x80 != 0) {
            out[pos] = 0;
            pos += 1;
        }
        _ = c.memcpy(out + pos, r_bytes[r_start..].ptr, curve.size - r_start);
        pos += curve.size - r_start;
        out[pos] = 0x02;
        pos += 1;
        out[pos] = @truncate(s_len);
        pos += 1;
        if (s_bytes[s_start] & 0x80 != 0) {
            out[pos] = 0;
            pos += 1;
        }
        _ = c.memcpy(out + pos, s_bytes[s_start..].ptr, curve.size - s_start);
        pos += curve.size - s_start;
        out_len.* = pos;
        return true;
    }
    return false;
}
pub fn derReadLen(data: [*]const u8, len: usize, pos: *usize, out_len: *usize) bool {
    if (pos.* >= len) return false;
    const first = data[pos.*];
    pos.* += 1;
    if (first & 0x80 == 0) {
        out_len.* = first;
        return true;
    }
    const count = first & 0x7f;
    if (count == 0 or count > 4 or pos.* + count > len) return false;
    if (data[pos.*] == 0) return false;
    var v: usize = 0;
    for (0..count) |i| v = (v << 8) | data[pos.* + i];
    pos.* += count;
    if (v < 128) return false;
    out_len.* = v;
    return true;
}
pub fn derReadInt(data: [*]const u8, len: usize, pos: *usize, out: *Big) bool {
    if (pos.* >= len or data[pos.*] != 0x02) return false;
    pos.* += 1;
    var ilen: usize = 0;
    if (!derReadLen(data, len, pos, &ilen)) return false;
    if (ilen == 0 or pos.* + ilen > len) return false;
    if (data[pos.*] & 0x80 != 0) return false;
    var start = pos.*;
    var remaining = ilen;
    if (remaining > 1 and data[start] == 0) {
        if (data[start + 1] & 0x80 == 0) return false;
        start += 1;
        remaining -= 1;
    }
    out.* = Big.fromBytes(data + start, remaining) orelse return false;
    pos.* += ilen;
    return true;
}

pub fn rsaPublicOp(n_bytes: [*]const u8, n_len: usize, e_bytes: [*]const u8, e_len: usize, input: [*]const u8, input_len: usize, out: [*]u8) bool {
    if (n_len < 128 or n_len > 1024 or e_len == 0 or e_len > 64 or input_len != n_len) return false;
    if (n_bytes[0] == 0) return false;
    if (e_len > 1 and e_bytes[0] == 0) return false;
    const n = Big.fromBytes(n_bytes, n_len) orelse return false;
    const e = Big.fromBytes(e_bytes, e_len) orelse return false;
    const s = Big.fromBytes(input, input_len) orelse return false;
    if (n.isZero() or (n.l[0] & 1) == 0 or e.isZero() or (e.l[0] & 1) == 0 or (e.bitLen() == 1) or Big.cmp(&s, &n) >= 0) return false;
    const ctx = MontCtx.init(n) orelse return false;
    const r = ctx.powPlain(&s, &e);
    return r.toBytes(out, n_len);
}
fn digestInfoPrefix(alg: u8, out: [*]u8) usize {
    const prefixes = [3][]const u8{
        "\x30\x31\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x01\x05\x00\x04\x20",
        "\x30\x41\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x02\x05\x00\x04\x30",
        "\x30\x51\x30\x0d\x06\x09\x60\x86\x48\x01\x65\x03\x04\x02\x03\x05\x00\x04\x40",
    };
    if (alg > 2) return 0;
    const p = prefixes[alg];
    _ = c.memcpy(out, p.ptr, p.len);
    return p.len;
}
pub fn rsaPkcs1Verify(alg: u8, n_bytes: [*]const u8, n_len: usize, e_bytes: [*]const u8, e_len: usize, digest: [*]const u8, digest_len: usize, sig: [*]const u8, sig_len: usize) bool {
    if (digest_len != hashLen(alg) or sig_len != n_len or n_len > 1024) return false;
    var em: [1024]u8 = undefined;
    if (!rsaPublicOp(n_bytes, n_len, e_bytes, e_len, sig, sig_len, &em)) return false;
    var prefix: [19]u8 = undefined;
    const plen = digestInfoPrefix(alg, &prefix);
    if (plen == 0) return false;
    const tlen = plen + digest_len;
    if (n_len < tlen + 11) return false;
    var expected: [1024]u8 = undefined;
    expected[0] = 0;
    expected[1] = 1;
    const pslen = n_len - tlen - 3;
    for (0..pslen) |i| expected[2 + i] = 0xff;
    expected[2 + pslen] = 0;
    _ = c.memcpy((expected[3 + pslen..].ptr), &prefix, plen);
    _ = c.memcpy((expected[3 + pslen + plen..].ptr), digest, digest_len);
    return ctEqual(&em, &expected, n_len);
}
pub fn mgf1(alg: u8, seed: [*]const u8, seed_len: usize, out: [*]u8, out_len: usize) void {
    const hlen = hashLen(alg);
    if (hlen == 0 or out_len > 1024 * 1024) {
        if (out_len <= 1024 * 1024) secureZero(out, out_len);
        return;
    }
    var done: usize = 0;
    var counter: u32 = 0;
    while (done < out_len) {
        var ctx = HashCtx.init(alg);
        ctx.update(seed, seed_len);
        var cbuf: [4]u8 = undefined;
        store32be(&cbuf, counter);
        ctx.update(&cbuf, 4);
        var digest: [64]u8 = undefined;
        ctx.final(&digest);
        const take = @min(hlen, out_len - done);
        _ = c.memcpy(out + done, &digest, take);
        done += take;
        counter += 1;
    }
}
pub fn rsaPssVerify(alg: u8, mgf_alg: u8, salt_len_expected: i32, n_bytes: [*]const u8, n_len: usize, e_bytes: [*]const u8, e_len: usize, digest: [*]const u8, digest_len: usize, sig: [*]const u8, sig_len: usize) bool {
    const hlen = hashLen(alg);
    if (hlen == 0 or digest_len != hlen or sig_len != n_len or n_len > 1024) return false;
    const n = Big.fromBytes(n_bytes, n_len) orelse return false;
    const em_bits = n.bitLen() - 1;
    const em_len = (em_bits + 7) / 8;
    if (em_len < hlen + 2) return false;
    var em_full: [1024]u8 = undefined;
    if (!rsaPublicOp(n_bytes, n_len, e_bytes, e_len, sig, sig_len, &em_full)) return false;
    const lead = n_len - em_len;
    for (0..lead) |i| {
        if (em_full[i] != 0) return false;
    }
    const em: [*]u8 = em_full[lead..].ptr;
    if (em[em_len - 1] != 0xbc) return false;
    const db_len = em_len - hlen - 1;
    const h: [*]u8 = em + db_len;
    const top_bits = 8 * em_len - em_bits;
    if (top_bits > 0) {
        const mask: u8 = @truncate(@as(u16, 0xff) << @intCast(8 - top_bits));
        if (em[0] & mask != 0) return false;
    }
    var mask_buf: [1024]u8 = undefined;
    mgf1(mgf_alg, h, hlen, &mask_buf, db_len);
    var db: [1024]u8 = undefined;
    for (0..db_len) |i| db[i] = em[i] ^ mask_buf[i];
    if (top_bits > 0) {
        db[0] &= @truncate(@as(u16, 0xff) >> @intCast(top_bits));
    }
    var idx: usize = 0;
    while (idx < db_len and db[idx] == 0) idx += 1;
    if (idx >= db_len or db[idx] != 1) return false;
    const salt: [*]u8 = db[idx + 1 ..].ptr;
    const salt_len = db_len - idx - 1;
    if (salt_len_expected >= 0 and salt_len != @as(usize, @intCast(salt_len_expected))) return false;
    var ctx = HashCtx.init(alg);
    const zeros: [8]u8 = @splat(0);
    ctx.update(&zeros, 8);
    ctx.update(digest, digest_len);
    if (salt_len > 0) ctx.update(salt, salt_len);
    var h2: [64]u8 = undefined;
    ctx.final(&h2);
    return ctEqual(&h2, h, hlen);
}

fn slicePtr(p: ?[*]const u8, len: usize) ?[*]const u8 {
    if (len == 0) return @ptrCast(&[_]u8{0});
    return p;
}
fn hashOutLen(alg: c_int) ?usize {
    return switch (alg) {
        0 => 32,
        1 => 48,
        2 => 64,
        else => null,
    };
}
fn zeroOut(o: ?[*]u8, n: usize) void {
    if (o) |p| secureZero(p, @min(n, abi.max_alloc));
}
export fn if_sha256(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const d = slicePtr(data, len) orelse {
        secureZero(o, 32);
        return abi.ERR_INVALID;
    };
    hashOnce(HASH_SHA256, d, len, o);
    return abi.OK;
}
export fn if_sha384(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const d = slicePtr(data, len) orelse {
        secureZero(o, 48);
        return abi.ERR_INVALID;
    };
    hashOnce(HASH_SHA384, d, len, o);
    return abi.OK;
}
export fn if_sha512(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const d = slicePtr(data, len) orelse {
        secureZero(o, 64);
        return abi.ERR_INVALID;
    };
    hashOnce(HASH_SHA512, d, len, o);
    return abi.OK;
}
export fn if_hash(alg: c_int, data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const hlen = hashOutLen(alg) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const d = slicePtr(data, len) orelse {
        secureZero(o, hlen);
        return abi.ERR_INVALID;
    };
    hashOnce(@intCast(alg), d, len, o);
    return abi.OK;
}
export fn if_hmac(alg: c_int, key: ?[*]const u8, key_len: usize, data: ?[*]const u8, data_len: usize, out: ?[*]u8) callconv(.c) c_int {
    const hlen = hashOutLen(alg) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const k = slicePtr(key, key_len) orelse {
        secureZero(o, hlen);
        return abi.ERR_INVALID;
    };
    const d = slicePtr(data, data_len) orelse {
        secureZero(o, hlen);
        return abi.ERR_INVALID;
    };
    hmacOnce(@intCast(alg), k, key_len, d, data_len, o);
    return abi.OK;
}
export fn if_hkdf_extract(alg: c_int, salt: ?[*]const u8, salt_len: usize, ikm: ?[*]const u8, ikm_len: usize, out: ?[*]u8) callconv(.c) c_int {
    const hlen = hashOutLen(alg) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const s = slicePtr(salt, salt_len) orelse {
        secureZero(o, hlen);
        return abi.ERR_INVALID;
    };
    const i = slicePtr(ikm, ikm_len) orelse {
        secureZero(o, hlen);
        return abi.ERR_INVALID;
    };
    hkdfExtract(@intCast(alg), s, salt_len, i, ikm_len, o);
    return abi.OK;
}
export fn if_hkdf_expand(alg: c_int, prk: ?[*]const u8, info: ?[*]const u8, info_len: usize, out: ?[*]u8, out_len: usize) callconv(.c) c_int {
    const hl = hashOutLen(alg) orelse return abi.ERR_INVALID;
    if (out_len > 255 * hl) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const p = prk orelse {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    };
    const i = slicePtr(info, info_len) orelse {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    };
    if (!hkdfExpand(@intCast(alg), p, i, info_len, o, out_len)) {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    }
    return abi.OK;
}
export fn if_hkdf(alg: c_int, salt: ?[*]const u8, salt_len: usize, ikm: ?[*]const u8, ikm_len: usize, info: ?[*]const u8, info_len: usize, out: ?[*]u8, out_len: usize) callconv(.c) c_int {
    const hl = hashOutLen(alg) orelse return abi.ERR_INVALID;
    if (out_len > 255 * hl) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const s = slicePtr(salt, salt_len) orelse {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    };
    const i = slicePtr(ikm, ikm_len) orelse {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    };
    const inf = slicePtr(info, info_len) orelse {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    };
    if (!hkdf(@intCast(alg), s, salt_len, i, ikm_len, inf, info_len, o, out_len)) {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    }
    return abi.OK;
}
export fn if_chacha20_poly1305_seal(key: ?[*]const u8, nonce: ?[*]const u8, aad: ?[*]const u8, aad_len: usize, plain: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const n = nonce orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const a = slicePtr(aad, aad_len) orelse return abi.ERR_INVALID;
    const p = slicePtr(plain, len) orelse return abi.ERR_INVALID;
    if (len > max_aead_len or aad_len > max_aead_len) return abi.ERR_INVALID;
    chachaPolySeal(k, n, a, aad_len, p, len, o);
    return abi.OK;
}
export fn if_chacha20_poly1305_open(key: ?[*]const u8, nonce: ?[*]const u8, aad: ?[*]const u8, aad_len: usize, ct: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const n = nonce orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const a = slicePtr(aad, aad_len) orelse return abi.ERR_INVALID;
    const p = slicePtr(ct, len) orelse return abi.ERR_INVALID;
    if (!chachaPolyOpen(k, n, a, aad_len, p, len, o)) return ERR_CRYPTO;
    return abi.OK;
}
export fn if_aes_gcm_seal(key: ?[*]const u8, key_len: usize, nonce: ?[*]const u8, aad: ?[*]const u8, aad_len: usize, plain: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const n = nonce orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const a = slicePtr(aad, aad_len) orelse return abi.ERR_INVALID;
    const p = slicePtr(plain, len) orelse return abi.ERR_INVALID;
    if (!aesGcmSeal(k, key_len, n, a, aad_len, p, len, o)) return abi.ERR_INVALID;
    return abi.OK;
}
export fn if_aes_gcm_open(key: ?[*]const u8, key_len: usize, nonce: ?[*]const u8, aad: ?[*]const u8, aad_len: usize, ct: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const n = nonce orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const a = slicePtr(aad, aad_len) orelse return abi.ERR_INVALID;
    const p = slicePtr(ct, len) orelse return abi.ERR_INVALID;
    if (!aesGcmOpen(k, key_len, n, a, aad_len, p, len, o)) return ERR_CRYPTO;
    return abi.OK;
}
export fn if_x25519(priv: ?[*]const u8, pubkey: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    const p = priv orelse return abi.ERR_INVALID;
    const q = pubkey orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!x25519(p, q, o)) return ERR_CRYPTO;
    return abi.OK;
}
export fn if_x25519_base(priv: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    const p = priv orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    if (!x25519Base(p, o)) return ERR_CRYPTO;
    return abi.OK;
}
export fn if_ecdsa_verify(curve: c_int, pubkey: ?[*]const u8, pubkey_len: usize, digest: ?[*]const u8, digest_len: usize, sig_der: ?[*]const u8, sig_len: usize) callconv(.c) c_int {
    if (curve < 0 or curve > 2) return abi.ERR_INVALID;
    const p = pubkey orelse return abi.ERR_INVALID;
    const d = digest orelse return abi.ERR_INVALID;
    const s = sig_der orelse return abi.ERR_INVALID;
    if (!ecdsaVerifyDer(@intCast(curve), p, pubkey_len, d, digest_len, s, sig_len)) return ERR_CRYPTO;
    return abi.OK;
}
export fn if_ecdsa_p256_verify(pubkey: ?[*]const u8, pubkey_len: usize, digest: ?[*]const u8, digest_len: usize, sig_der: ?[*]const u8, sig_len: usize) callconv(.c) c_int {
    return if_ecdsa_verify(CURVE_P256, pubkey, pubkey_len, digest, digest_len, sig_der, sig_len);
}
export fn if_rsa_pkcs1_verify(alg: c_int, n: ?[*]const u8, n_len: usize, e: ?[*]const u8, e_len: usize, digest: ?[*]const u8, digest_len: usize, sig: ?[*]const u8, sig_len: usize) callconv(.c) c_int {
    if (alg < 0 or alg > 2) return abi.ERR_INVALID;
    const nn = n orelse return abi.ERR_INVALID;
    const ee = e orelse return abi.ERR_INVALID;
    const d = digest orelse return abi.ERR_INVALID;
    const s = sig orelse return abi.ERR_INVALID;
    if (!rsaPkcs1Verify(@intCast(alg), nn, n_len, ee, e_len, d, digest_len, s, sig_len)) return ERR_CRYPTO;
    return abi.OK;
}
export fn if_rsa_pss_verify(alg: c_int, mgf_alg: c_int, salt_len: c_int, n: ?[*]const u8, n_len: usize, e: ?[*]const u8, e_len: usize, digest: ?[*]const u8, digest_len: usize, sig: ?[*]const u8, sig_len: usize) callconv(.c) c_int {
    if (alg < 0 or alg > 2 or mgf_alg < 0 or mgf_alg > 2) return abi.ERR_INVALID;
    const nn = n orelse return abi.ERR_INVALID;
    const ee = e orelse return abi.ERR_INVALID;
    const d = digest orelse return abi.ERR_INVALID;
    const s = sig orelse return abi.ERR_INVALID;
    if (!rsaPssVerify(@intCast(alg), @intCast(mgf_alg), salt_len, nn, n_len, ee, e_len, d, digest_len, s, sig_len)) return ERR_CRYPTO;
    return abi.OK;
}
export fn if_ct_equal(a: ?[*]const u8, b: ?[*]const u8, len: usize) callconv(.c) bool {
    const x = slicePtr(a, len) orelse return false;
    const y = slicePtr(b, len) orelse return false;
    return ctEqual(x, y, len);
}
export fn if_random_bytes(out: ?[*]u8, len: usize) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (len > abi.max_alloc) {
        zeroOut(o, len);
        return abi.ERR_INVALID;
    }
    if (!randomBytes(o, len)) {
        secureZero(o, len);
        return abi.ERR_IO;
    }
    return abi.OK;
}
export fn if_secure_zero(p: ?[*]u8, len: usize) callconv(.c) void {
    const o = p orelse return;
    secureZero(o, len);
}

fn rotl32(x: u32, n: u5) u32 {
    return (x << n) | (x >> (0 -% n));
}
pub const Sha1 = struct {
    h: [5]u32,
    buf: [64]u8,
    buflen: usize,
    total: u64,
    pub fn init() Sha1 {
        return .{ .h = .{ 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0 }, .buf = @splat(0), .buflen = 0, .total = 0 };
    }
    fn compress(self: *Sha1, block: [*]const u8) void {
        var w: [80]u32 = undefined;
        for (0..16) |i| w[i] = load32be(block + i * 4);
        for (16..80) |i| w[i] = rotl32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
        var a = self.h[0];
        var b = self.h[1];
        var cc = self.h[2];
        var d = self.h[3];
        var e = self.h[4];
        for (0..80) |i| {
            var f: u32 = 0;
            var k: u32 = 0;
            if (i < 20) {
                f = (b & cc) | (~b & d);
                k = 0x5a827999;
            } else if (i < 40) {
                f = b ^ cc ^ d;
                k = 0x6ed9eba1;
            } else if (i < 60) {
                f = (b & cc) | (b & d) | (cc & d);
                k = 0x8f1bbcdc;
            } else {
                f = b ^ cc ^ d;
                k = 0xca62c1d6;
            }
            const tmp = rotl32(a, 5) +% f +% e +% k +% w[i];
            e = d;
            d = cc;
            cc = rotl32(b, 30);
            b = a;
            a = tmp;
        }
        self.h[0] +%= a;
        self.h[1] +%= b;
        self.h[2] +%= cc;
        self.h[3] +%= d;
        self.h[4] +%= e;
    }
    pub fn update(self: *Sha1, data: [*]const u8, len: usize) void {
        var p = data;
        var n = len;
        self.total +%= @intCast(len);
        if (self.buflen > 0) {
            const take = @min(64 - self.buflen, n);
            _ = c.memcpy(&self.buf[self.buflen], p, take);
            self.buflen += take;
            p += take;
            n -= take;
            if (self.buflen == 64) {
                self.compress(&self.buf);
                self.buflen = 0;
            }
        }
        while (n >= 64) {
            self.compress(p);
            p += 64;
            n -= 64;
        }
        if (n > 0) {
            _ = c.memcpy(&self.buf, p, n);
            self.buflen = n;
        }
    }
    pub fn final(self: *Sha1, out: [*]u8) void {
        const bits = self.total *% 8;
        var pad: [72]u8 = @splat(0);
        pad[0] = 0x80;
        const rem = self.total % 64;
        const padlen: usize = @intCast(if (rem < 56) 56 - rem else 120 - rem);
        self.update(&pad, padlen);
        var lenbuf: [8]u8 = undefined;
        store64be(&lenbuf, bits);
        self.update(&lenbuf, 8);
        for (0..5) |i| store32be(out + i * 4, self.h[i]);
    }
};
pub fn sha1(data: [*]const u8, len: usize, out: [*]u8) void {
    var ctx = Sha1.init();
    ctx.update(data, len);
    ctx.final(out);
}
const md5_k = [64]u32{
    0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
    0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
    0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
    0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
    0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
    0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
    0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
    0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
};
const md5_s = [64]u5{
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
};
pub const Md5 = struct {
    h: [4]u32,
    buf: [64]u8,
    buflen: usize,
    total: u64,
    pub fn init() Md5 {
        return .{ .h = .{ 0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476 }, .buf = @splat(0), .buflen = 0, .total = 0 };
    }
    fn compress(self: *Md5, block: [*]const u8) void {
        var m: [16]u32 = undefined;
        for (0..16) |i| m[i] = load32le(block + i * 4);
        var a = self.h[0];
        var b = self.h[1];
        var cc = self.h[2];
        var d = self.h[3];
        for (0..64) |i| {
            var f: u32 = 0;
            var g: usize = 0;
            if (i < 16) {
                f = (b & cc) | (~b & d);
                g = i;
            } else if (i < 32) {
                f = (d & b) | (~d & cc);
                g = (5 * i + 1) % 16;
            } else if (i < 48) {
                f = b ^ cc ^ d;
                g = (3 * i + 5) % 16;
            } else {
                f = cc ^ (b | ~d);
                g = (7 * i) % 16;
            }
            const tmp = d;
            d = cc;
            cc = b;
            b = b +% rotl32(a +% f +% md5_k[i] +% m[g], md5_s[i]);
            a = tmp;
        }
        self.h[0] +%= a;
        self.h[1] +%= b;
        self.h[2] +%= cc;
        self.h[3] +%= d;
    }
    pub fn update(self: *Md5, data: [*]const u8, len: usize) void {
        var p = data;
        var n = len;
        self.total +%= @intCast(len);
        if (self.buflen > 0) {
            const take = @min(64 - self.buflen, n);
            _ = c.memcpy(&self.buf[self.buflen], p, take);
            self.buflen += take;
            p += take;
            n -= take;
            if (self.buflen == 64) {
                self.compress(&self.buf);
                self.buflen = 0;
            }
        }
        while (n >= 64) {
            self.compress(p);
            p += 64;
            n -= 64;
        }
        if (n > 0) {
            _ = c.memcpy(&self.buf, p, n);
            self.buflen = n;
        }
    }
    pub fn final(self: *Md5, out: [*]u8) void {
        const bits = self.total *% 8;
        var pad: [72]u8 = @splat(0);
        pad[0] = 0x80;
        const rem = self.total % 64;
        const padlen: usize = @intCast(if (rem < 56) 56 - rem else 120 - rem);
        self.update(&pad, padlen);
        var lenbuf: [8]u8 = undefined;
        store64le(&lenbuf, bits);
        self.update(&lenbuf, 8);
        for (0..4) |i| store32le(out + i * 4, self.h[i]);
    }
};
pub fn md5(data: [*]const u8, len: usize, out: [*]u8) void {
    var ctx = Md5.init();
    ctx.update(data, len);
    ctx.final(out);
}
pub fn hmacSha1(key: [*]const u8, keylen: usize, data: [*]const u8, datalen: usize, out: [*]u8) void {
    var kblock: [64]u8 = @splat(0);
    if (keylen > 64) {
        sha1(key, keylen, &kblock);
    } else if (keylen > 0) {
        _ = c.memcpy(&kblock, key, keylen);
    }
    var pad: [64]u8 = undefined;
    for (0..64) |i| pad[i] = kblock[i] ^ 0x36;
    var inner = Sha1.init();
    inner.update(&pad, 64);
    inner.update(data, datalen);
    var tmp: [20]u8 = undefined;
    inner.final(&tmp);
    for (0..64) |i| pad[i] = kblock[i] ^ 0x5c;
    var outer = Sha1.init();
    outer.update(&pad, 64);
    outer.update(&tmp, 20);
    outer.final(out);
    secureZero(&kblock, 64);
}
pub fn aesDecryptBlock(key: [*]const u8, keylen: usize, input: [*]const u8, out: [*]u8) bool {
    var k = AesKey.init(key, keylen) orelse {
        secureZero(out, 16);
        return false;
    };
    defer secureZero(@ptrCast(&k), @sizeOf(AesKey));
    var s: [16]u8 = undefined;
    for (0..16) |i| s[i] = input[i] ^ k.rk[k.rounds * 16 + i];
    var round = k.rounds;
    while (round > 1) {
        round -= 1;
        var t: [16]u8 = undefined;
        for (0..4) |r| {
            for (0..4) |col| {
                const src_col = (col + 4 - r) % 4;
                t[r + 4 * col] = aesInvSboxCt(s[r + 4 * src_col]);
            }
        }
        for (0..16) |i| t[i] ^= k.rk[round * 16 + i];
        for (0..4) |col| {
            const a0 = t[4 * col];
            const a1 = t[4 * col + 1];
            const a2 = t[4 * col + 2];
            const a3 = t[4 * col + 3];
            s[4 * col] = gfMul8(a0, 14) ^ gfMul8(a1, 11) ^ gfMul8(a2, 13) ^ gfMul8(a3, 9);
            s[4 * col + 1] = gfMul8(a0, 9) ^ gfMul8(a1, 14) ^ gfMul8(a2, 11) ^ gfMul8(a3, 13);
            s[4 * col + 2] = gfMul8(a0, 13) ^ gfMul8(a1, 9) ^ gfMul8(a2, 14) ^ gfMul8(a3, 11);
            s[4 * col + 3] = gfMul8(a0, 11) ^ gfMul8(a1, 13) ^ gfMul8(a2, 9) ^ gfMul8(a3, 14);
        }
    }
    var t: [16]u8 = undefined;
    for (0..4) |r| {
        for (0..4) |col| {
            const src_col = (col + 4 - r) % 4;
            t[r + 4 * col] = aesInvSboxCt(s[r + 4 * src_col]);
        }
    }
    for (0..16) |i| out[i] = t[i] ^ k.rk[i];
    return true;
}
fn aesCbcEncryptInner(key: [*]const u8, keylen: usize, iv: [*]const u8, input: [*]const u8, out: [*]u8, len: usize) bool {
    if (len % 16 != 0 or len > max_aead_len) return false;
    var prev: [16]u8 = undefined;
    _ = c.memcpy(&prev, iv, 16);
    var done: usize = 0;
    while (done < len) : (done += 16) {
        var block: [16]u8 = undefined;
        for (0..16) |i| block[i] = input[done + i] ^ prev[i];
        if (!aesEncryptBlock(key, keylen, &block, out + done)) return false;
        _ = c.memcpy(&prev, out + done, 16);
    }
    return true;
}
pub fn aesCbcEncrypt(key: [*]const u8, keylen: usize, iv: [*]const u8, input: [*]const u8, out: [*]u8, len: usize) bool {
    if (aesCbcEncryptInner(key, keylen, iv, input, out, len)) return true;
    secureZero(out, @min(len, max_aead_len));
    return false;
}
fn aesCbcDecryptInner(key: [*]const u8, keylen: usize, iv: [*]const u8, input: [*]const u8, out: [*]u8, len: usize) bool {
    if (len % 16 != 0 or len > max_aead_len) return false;
    var prev: [16]u8 = undefined;
    _ = c.memcpy(&prev, iv, 16);
    var done: usize = 0;
    while (done < len) : (done += 16) {
        var block: [16]u8 = undefined;
        if (!aesDecryptBlock(key, keylen, input + done, &block)) return false;
        for (0..16) |i| out[done + i] = block[i] ^ prev[i];
        _ = c.memcpy(&prev, input + done, 16);
    }
    return true;
}
pub fn aesCbcDecrypt(key: [*]const u8, keylen: usize, iv: [*]const u8, input: [*]const u8, out: [*]u8, len: usize) bool {
    if (aesCbcDecryptInner(key, keylen, iv, input, out, len)) return true;
    secureZero(out, @min(len, max_aead_len));
    return false;
}
pub fn rsaPkcs1Encrypt(n_bytes: [*]const u8, n_len: usize, e_bytes: [*]const u8, e_len: usize, plain: [*]const u8, plain_len: usize, out: [*]u8) bool {
    if (n_len < 128 or n_len > 1024 or plain_len + 11 > n_len) return false;
    var em: [1024]u8 = undefined;
    em[0] = 0;
    em[1] = 2;
    const ps_len = n_len - plain_len - 3;
    if (!randomBytes(em[2..].ptr, ps_len)) return false;
    for (0..ps_len) |i| {
        var attempts: usize = 0;
        while (em[2 + i] == 0) {
            attempts += 1;
            if (attempts > 1024) {
                secureZero(&em, 1024);
                return false;
            }
            if (!randomBytes(em[2 + i ..].ptr, 1)) {
                secureZero(&em, 1024);
                return false;
            }
        }
    }
    em[2 + ps_len] = 0;
    _ = c.memcpy(em[3 + ps_len ..].ptr, plain, plain_len);
    const ok = rsaPublicOp(n_bytes, n_len, e_bytes, e_len, &em, n_len, out);
    secureZero(&em, 1024);
    return ok;
}
fn hpkeSuiteId(kem: bool, aead_id: u16, out: [*]u8) usize {
    if (kem) {
        _ = c.memcpy(out, "KEM", 3);
        out[3] = 0;
        out[4] = 0x20;
        return 5;
    }
    _ = c.memcpy(out, "HPKE", 4);
    out[4] = 0;
    out[5] = 0x20;
    out[6] = 0;
    out[7] = 1;
    out[8] = @truncate(aead_id >> 8);
    out[9] = @truncate(aead_id);
    return 10;
}
fn hpkeLabeledExtract(kem: bool, aead_id: u16, salt: ?[*]const u8, salt_len: usize, label: []const u8, ikm: [*]const u8, ikm_len: usize, out: [*]u8) bool {
    var buf: [7 + 10 + 64 + 4096]u8 = undefined;
    if (label.len > 64 or ikm_len > 4096) return false;
    var pos: usize = 0;
    _ = c.memcpy(&buf, "HPKE-v1", 7);
    pos += 7;
    pos += hpkeSuiteId(kem, aead_id, buf[pos..].ptr);
    _ = c.memcpy(buf[pos..].ptr, label.ptr, label.len);
    pos += label.len;
    if (ikm_len > 0) _ = c.memcpy(buf[pos..].ptr, ikm, ikm_len);
    pos += ikm_len;
    var zeros: [32]u8 = @splat(0);
    if (salt) |s| {
        hkdfExtract(HASH_SHA256, s, salt_len, &buf, pos, out);
    } else {
        hkdfExtract(HASH_SHA256, &zeros, 32, &buf, pos, out);
    }
    secureZero(&buf, pos);
    return true;
}
fn hpkeLabeledExpand(kem: bool, aead_id: u16, prk: [*]const u8, label: []const u8, info: [*]const u8, info_len: usize, out: [*]u8, out_len: usize) bool {
    var buf: [2 + 7 + 10 + 64 + 4096]u8 = undefined;
    if (label.len > 64 or info_len > 4096 or out_len > 0xffff) return false;
    buf[0] = @truncate(out_len >> 8);
    buf[1] = @truncate(out_len);
    var pos: usize = 2;
    _ = c.memcpy(buf[pos..].ptr, "HPKE-v1", 7);
    pos += 7;
    pos += hpkeSuiteId(kem, aead_id, buf[pos..].ptr);
    _ = c.memcpy(buf[pos..].ptr, label.ptr, label.len);
    pos += label.len;
    if (info_len > 0) _ = c.memcpy(buf[pos..].ptr, info, info_len);
    pos += info_len;
    return hkdfExpand(HASH_SHA256, prk, &buf, pos, out, out_len);
}
pub fn hpkeDeriveKeyPair(ikm: [*]const u8, ikm_len: usize, sk_out: [*]u8, pk_out: [*]u8) bool {
    if (ikm_len > 4096) {
        secureZero(sk_out, 32);
        secureZero(pk_out, 32);
        return false;
    }
    var prk: [32]u8 = undefined;
    if (!hpkeLabeledExtract(true, 0, null, 0, "dkp_prk", ikm, ikm_len, &prk)) {
        secureZero(sk_out, 32);
        secureZero(pk_out, 32);
        return false;
    }
    const ok = hpkeLabeledExpand(true, 0, &prk, "sk", @ptrCast(&[_]u8{0}), 0, sk_out, 32);
    secureZero(&prk, 32);
    if (!ok or !x25519Base(sk_out, pk_out)) {
        secureZero(sk_out, 32);
        secureZero(pk_out, 32);
        return false;
    }
    return true;
}
fn hpkeSharedSecret(aead_id: u16, dh: [*]const u8, enc: [*]const u8, pk_r: [*]const u8, out: [*]u8) bool {
    var prk: [32]u8 = undefined;
    if (!hpkeLabeledExtract(true, aead_id, null, 0, "eae_prk", dh, 32, &prk)) return false;
    var context: [64]u8 = undefined;
    _ = c.memcpy(&context, enc, 32);
    _ = c.memcpy(context[32..].ptr, pk_r, 32);
    const ok = hpkeLabeledExpand(true, aead_id, &prk, "shared_secret", &context, 64, out, 32);
    secureZero(&prk, 32);
    return ok;
}
fn hpkeKeySchedule(aead_id: u16, shared: [*]const u8, info: [*]const u8, info_len: usize, key_out: [*]u8, key_len: *usize, nonce_out: [*]u8) bool {
    const nk: usize = if (aead_id == 1) 16 else if (aead_id == 3) 32 else return false;
    var psk_id_hash: [32]u8 = undefined;
    var info_hash: [32]u8 = undefined;
    if (!hpkeLabeledExtract(false, aead_id, null, 0, "psk_id_hash", @ptrCast(&[_]u8{0}), 0, &psk_id_hash)) return false;
    if (!hpkeLabeledExtract(false, aead_id, null, 0, "info_hash", info, info_len, &info_hash)) return false;
    var context: [65]u8 = undefined;
    context[0] = 0;
    _ = c.memcpy(context[1..].ptr, &psk_id_hash, 32);
    _ = c.memcpy(context[33..].ptr, &info_hash, 32);
    var secret: [32]u8 = undefined;
    if (!hpkeLabeledExtract(false, aead_id, shared, 32, "secret", @ptrCast(&[_]u8{0}), 0, &secret)) return false;
    const ok_key = hpkeLabeledExpand(false, aead_id, &secret, "key", &context, 65, key_out, nk);
    const ok_nonce = hpkeLabeledExpand(false, aead_id, &secret, "base_nonce", &context, 65, nonce_out, 12);
    secureZero(&secret, 32);
    key_len.* = nk;
    return ok_key and ok_nonce;
}
pub fn hpkeSealBase(aead_id: u16, pk_r: [*]const u8, info: [*]const u8, info_len: usize, aad: [*]const u8, aad_len: usize, plain: [*]const u8, plain_len: usize, enc_out: [*]u8, ct_out: [*]u8) bool {
    var sk_e: [32]u8 = undefined;
    if (!randomBytes(&sk_e, 32)) return false;
    const ok = hpkeSealBaseWithKey(aead_id, pk_r, &sk_e, info, info_len, aad, aad_len, plain, plain_len, enc_out, ct_out);
    secureZero(&sk_e, 32);
    return ok;
}
pub fn hpkeSealBaseWithKey(aead_id: u16, pk_r: [*]const u8, sk_e: [*]const u8, info: [*]const u8, info_len: usize, aad: [*]const u8, aad_len: usize, plain: [*]const u8, plain_len: usize, enc_out: [*]u8, ct_out: [*]u8) bool {
    return hpkeSealBaseWithKeySeq(aead_id, pk_r, sk_e, 0, info, info_len, aad, aad_len, plain, plain_len, enc_out, ct_out);
}
pub fn hpkeSealBaseWithKeySeq(aead_id: u16, pk_r: [*]const u8, sk_e: [*]const u8, seq: u64, info: [*]const u8, info_len: usize, aad: [*]const u8, aad_len: usize, plain: [*]const u8, plain_len: usize, enc_out: [*]u8, ct_out: [*]u8) bool {
    if ((aead_id != 1 and aead_id != 3) or info_len > 4096 or aad_len > max_aead_len or plain_len > max_aead_len) {
        secureZero(enc_out, 32);
        if (plain_len <= max_aead_len) secureZero(ct_out, plain_len + 16);
        return false;
    }
    var enc_tmp: [32]u8 = undefined;
    if (!x25519Base(sk_e, &enc_tmp)) {
        secureZero(enc_out, 32);
        secureZero(ct_out, plain_len + 16);
        return false;
    }
    var dh: [32]u8 = undefined;
    if (!x25519(sk_e, pk_r, &dh)) {
        secureZero(enc_out, 32);
        secureZero(ct_out, plain_len + 16);
        return false;
    }
    var shared: [32]u8 = undefined;
    if (!hpkeSharedSecret(aead_id, &dh, &enc_tmp, pk_r, &shared)) {
        secureZero(&dh, 32);
        secureZero(enc_out, 32);
        secureZero(ct_out, plain_len + 16);
        return false;
    }
    secureZero(&dh, 32);
    var key: [32]u8 = undefined;
    var key_len: usize = 0;
    var nonce: [12]u8 = undefined;
    if (!hpkeKeySchedule(aead_id, &shared, info, info_len, &key, &key_len, &nonce)) {
        secureZero(&shared, 32);
        secureZero(enc_out, 32);
        secureZero(ct_out, plain_len + 16);
        return false;
    }
    secureZero(&shared, 32);
    for (0..8) |i| nonce[4 + i] ^= @truncate(seq >> @intCast((7 - i) * 8));
    const kind: u8 = if (aead_id == 1) AEAD_AES128_GCM else AEAD_CHACHA20_POLY1305;
    const ok = aeadSeal(kind, &key, &nonce, aad, aad_len, plain, plain_len, ct_out);
    secureZero(&key, 32);
    if (!ok) {
        secureZero(enc_out, 32);
        secureZero(ct_out, plain_len + 16);
        return false;
    }
    _ = c.memcpy(enc_out, &enc_tmp, 32);
    return true;
}
pub fn hpkeOpenBase(aead_id: u16, sk_r: [*]const u8, enc: [*]const u8, info: [*]const u8, info_len: usize, aad: [*]const u8, aad_len: usize, ct: [*]const u8, ct_len: usize, plain_out: [*]u8) bool {
    return hpkeOpenBaseSeq(aead_id, sk_r, enc, 0, info, info_len, aad, aad_len, ct, ct_len, plain_out);
}
pub fn hpkeOpenBaseSeq(aead_id: u16, sk_r: [*]const u8, enc: [*]const u8, seq: u64, info: [*]const u8, info_len: usize, aad: [*]const u8, aad_len: usize, ct: [*]const u8, ct_len: usize, plain_out: [*]u8) bool {
    if ((aead_id != 1 and aead_id != 3) or info_len > 4096 or aad_len > max_aead_len or ct_len < 16 or ct_len > max_aead_len + 16) {
        if (ct_len >= 16 and ct_len <= max_aead_len + 16) secureZero(plain_out, ct_len - 16);
        return false;
    }
    secureZero(plain_out, ct_len - 16);
    var pk_r: [32]u8 = undefined;
    if (!x25519Base(sk_r, &pk_r)) return false;
    var dh: [32]u8 = undefined;
    if (!x25519(sk_r, enc, &dh)) return false;
    var shared: [32]u8 = undefined;
    if (!hpkeSharedSecret(aead_id, &dh, enc, &pk_r, &shared)) return false;
    secureZero(&dh, 32);
    var key: [32]u8 = undefined;
    var key_len: usize = 0;
    var nonce: [12]u8 = undefined;
    if (!hpkeKeySchedule(aead_id, &shared, info, info_len, &key, &key_len, &nonce)) return false;
    secureZero(&shared, 32);
    for (0..8) |i| nonce[4 + i] ^= @truncate(seq >> @intCast((7 - i) * 8));
    const kind: u8 = if (aead_id == 1) AEAD_AES128_GCM else AEAD_CHACHA20_POLY1305;
    const ok = aeadOpen(kind, &key, &nonce, aad, aad_len, ct, ct_len, plain_out);
    secureZero(&key, 32);
    if (!ok) secureZero(plain_out, ct_len - 16);
    return ok;
}
export fn if_sha1(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const d = slicePtr(data, len) orelse return abi.ERR_INVALID;
    sha1(d, len, o);
    return abi.OK;
}
export fn if_md5(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const d = slicePtr(data, len) orelse return abi.ERR_INVALID;
    md5(d, len, o);
    return abi.OK;
}
export fn if_aes_decrypt_block(key: ?[*]const u8, key_len: usize, input: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const i = input orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return if (aesDecryptBlock(k, key_len, i, o)) abi.OK else abi.ERR_INVALID;
}
export fn if_aes_cbc_encrypt(key: ?[*]const u8, key_len: usize, iv: ?[*]const u8, input: ?[*]const u8, out: ?[*]u8, len: usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const v = iv orelse return abi.ERR_INVALID;
    const i = slicePtr(input, len) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return if (aesCbcEncrypt(k, key_len, v, i, o, len)) abi.OK else abi.ERR_INVALID;
}
export fn if_aes_cbc_decrypt(key: ?[*]const u8, key_len: usize, iv: ?[*]const u8, input: ?[*]const u8, out: ?[*]u8, len: usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const v = iv orelse return abi.ERR_INVALID;
    const i = slicePtr(input, len) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return if (aesCbcDecrypt(k, key_len, v, i, o, len)) abi.OK else abi.ERR_INVALID;
}
export fn if_hpke_seal_base(aead_id: c_int, pk_r: ?[*]const u8, info: ?[*]const u8, info_len: usize, aad: ?[*]const u8, aad_len: usize, plain: ?[*]const u8, plain_len: usize, enc_out: ?[*]u8, ct_out: ?[*]u8) callconv(.c) c_int {
    if (aead_id != 1 and aead_id != 3) return abi.ERR_INVALID;
    const pk = pk_r orelse return abi.ERR_INVALID;
    const inf = slicePtr(info, info_len) orelse return abi.ERR_INVALID;
    const ad = slicePtr(aad, aad_len) orelse return abi.ERR_INVALID;
    const pt = slicePtr(plain, plain_len) orelse return abi.ERR_INVALID;
    const enc = enc_out orelse return abi.ERR_INVALID;
    const ct = ct_out orelse return abi.ERR_INVALID;
    return if (hpkeSealBase(@intCast(aead_id), pk, inf, info_len, ad, aad_len, pt, plain_len, enc, ct)) abi.OK else ERR_CRYPTO;
}
export fn if_hpke_open_base(aead_id: c_int, sk_r: ?[*]const u8, enc: ?[*]const u8, info: ?[*]const u8, info_len: usize, aad: ?[*]const u8, aad_len: usize, ct: ?[*]const u8, ct_len: usize, plain_out: ?[*]u8) callconv(.c) c_int {
    if (aead_id != 1 and aead_id != 3) return abi.ERR_INVALID;
    const sk = sk_r orelse return abi.ERR_INVALID;
    const e = enc orelse return abi.ERR_INVALID;
    const inf = slicePtr(info, info_len) orelse return abi.ERR_INVALID;
    const ad = slicePtr(aad, aad_len) orelse return abi.ERR_INVALID;
    const ctext = ct orelse return abi.ERR_INVALID;
    const pt = plain_out orelse return abi.ERR_INVALID;
    return if (hpkeOpenBase(@intCast(aead_id), sk, e, inf, info_len, ad, aad_len, ctext, ct_len, pt)) abi.OK else ERR_CRYPTO;
}
export fn if_hpke_derive_key_pair(ikm: ?[*]const u8, ikm_len: usize, sk_out: ?[*]u8, pk_out: ?[*]u8) callconv(.c) c_int {
    const i = ikm orelse return abi.ERR_INVALID;
    const sk = sk_out orelse return abi.ERR_INVALID;
    const pk = pk_out orelse return abi.ERR_INVALID;
    return if (hpkeDeriveKeyPair(i, ikm_len, sk, pk)) abi.OK else ERR_CRYPTO;
}

fn feNeg(a: Fe) Fe {
    return feSub(.{ 0, 0, 0, 0, 0 }, a);
}
fn feIsZero(a: Fe) bool {
    var bytes: [32]u8 = undefined;
    feToBytes(a, &bytes);
    var acc: u8 = 0;
    for (0..32) |i| acc |= bytes[i];
    return acc == 0;
}
fn feEq(a: Fe, b: Fe) bool {
    return feIsZero(feSub(a, b));
}
fn fePow(a: Fe, exp: *const [32]u8) Fe {
    var result: Fe = .{ 1, 0, 0, 0, 0 };
    var i: usize = 256;
    while (i > 0) {
        i -= 1;
        result = feSqr(result);
        if ((exp[i / 8] >> @intCast(i % 8)) & 1 == 1) result = feMul(result, a);
    }
    return result;
}
const EdPoint = struct { x: Fe, y: Fe, z: Fe, t: Fe };
var ed_d: Fe = .{ 0, 0, 0, 0, 0 };
var ed_d2: Fe = .{ 0, 0, 0, 0, 0 };
var ed_i: Fe = .{ 0, 0, 0, 0, 0 };
var ed_ready: bool = false;
var ed_lock: abi.SpinLock = .{};
fn edInit() void {
    if (@atomicLoad(bool, &ed_ready, .acquire)) return;
    ed_lock.lock();
    defer ed_lock.unlock();
    if (ed_ready) return;
    const inv121666 = feInvert(.{ 121666, 0, 0, 0, 0 });
    ed_d = feNeg(feMul(.{ 121665, 0, 0, 0, 0 }, inv121666));
    ed_d2 = feAdd(ed_d, ed_d);
    var exp: [32]u8 = @splat(0xff);
    exp[0] = 0xfb;
    exp[31] = 0x1f;
    ed_i = fePow(.{ 2, 0, 0, 0, 0 }, &exp);
    @atomicStore(bool, &ed_ready, true, .release);
}
fn edIdentity() EdPoint {
    return .{ .x = .{ 0, 0, 0, 0, 0 }, .y = .{ 1, 0, 0, 0, 0 }, .z = .{ 1, 0, 0, 0, 0 }, .t = .{ 0, 0, 0, 0, 0 } };
}
fn edAdd(p: EdPoint, q: EdPoint) EdPoint {
    const a = feMul(feSub(p.y, p.x), feSub(q.y, q.x));
    const b = feMul(feAdd(p.y, p.x), feAdd(q.y, q.x));
    const cc = feMul(ed_d2, feMul(p.t, q.t));
    const d = feMulSmall(feMul(p.z, q.z), 2);
    const e = feSub(b, a);
    const f = feSub(d, cc);
    const g = feAdd(d, cc);
    const h = feAdd(b, a);
    return .{ .x = feMul(e, f), .y = feMul(g, h), .z = feMul(f, g), .t = feMul(e, h) };
}
fn edDouble(p: EdPoint) EdPoint {
    const a = feSqr(p.x);
    const b = feSqr(p.y);
    const cc = feMulSmall(feSqr(p.z), 2);
    const d = feNeg(a);
    const e = feSub(feSub(feSqr(feAdd(p.x, p.y)), a), b);
    const g = feAdd(d, b);
    const f = feSub(g, cc);
    const h = feSub(d, b);
    return .{ .x = feMul(e, f), .y = feMul(g, h), .z = feMul(f, g), .t = feMul(e, h) };
}
fn edCswap(p: *EdPoint, q: *EdPoint, swap: u64) void {
    feCswap(&p.x, &q.x, swap);
    feCswap(&p.y, &q.y, swap);
    feCswap(&p.z, &q.z, swap);
    feCswap(&p.t, &q.t, swap);
}
fn edScalarMul(p: EdPoint, scalar: *const [32]u8) EdPoint {
    var r = edIdentity();
    var i: usize = 256;
    while (i > 0) {
        i -= 1;
        r = edDouble(r);
        var s = edAdd(r, p);
        const bit: u64 = (scalar[i / 8] >> @intCast(i % 8)) & 1;
        edCswap(&r, &s, bit);
    }
    return r;
}
fn edEncode(p: EdPoint, out: [*]u8) void {
    const zinv = feInvert(p.z);
    const x = feMul(p.x, zinv);
    const y = feMul(p.y, zinv);
    feToBytes(y, out);
    var xbytes: [32]u8 = undefined;
    feToBytes(x, &xbytes);
    out[31] |= (xbytes[0] & 1) << 7;
}
fn edDecode(data: [*]const u8, out: *EdPoint) bool {
    edInit();
    var ybytes: [32]u8 = undefined;
    _ = c.memcpy(&ybytes, data, 32);
    const sign = ybytes[31] >> 7;
    ybytes[31] &= 0x7f;
    const y = feFromBytes(&ybytes);
    var check: [32]u8 = undefined;
    feToBytes(y, &check);
    if (c.memcmp(&check, &ybytes, 32) != 0) return false;
    const yy = feSqr(y);
    const u = feSub(yy, .{ 1, 0, 0, 0, 0 });
    const v = feAdd(feMul(ed_d, yy), .{ 1, 0, 0, 0, 0 });
    const v3 = feMul(feSqr(v), v);
    const v7 = feMul(feSqr(v3), v);
    var exp: [32]u8 = @splat(0xff);
    exp[0] = 0xfd;
    exp[31] = 0x0f;
    var x = feMul(feMul(u, v3), fePow(feMul(u, v7), &exp));
    const vx2 = feMul(v, feSqr(x));
    if (feEq(vx2, feNeg(u))) {
        x = feMul(x, ed_i);
    } else if (!feEq(vx2, u)) {
        return false;
    }
    if (feIsZero(x) and sign == 1) return false;
    var xbytes: [32]u8 = undefined;
    feToBytes(x, &xbytes);
    if ((xbytes[0] & 1) != sign) x = feNeg(x);
    out.* = .{ .x = x, .y = y, .z = .{ 1, 0, 0, 0, 0 }, .t = feMul(x, y) };
    return true;
}
fn edBasePoint() EdPoint {
    var enc: [32]u8 = @splat(0x66);
    enc[0] = 0x58;
    var p: EdPoint = undefined;
    _ = edDecode(&enc, &p);
    return p;
}
fn edIsSmallOrder(p: EdPoint) bool {
    const r = edDouble(edDouble(edDouble(p)));
    return feIsZero(r.x) and feEq(r.y, r.z);
}
fn edL() Big {
    return Big.fromHex("1000000000000000000000000000000014def9dea2f79cd65812631a5cf5d3ed");
}
fn bigModL(a_in: Big) Big {
    const l = edL();
    var r = Big.zero();
    r.n = 5;
    var i = a_in.bitLen();
    while (i > 0) {
        i -= 1;
        var carry: u64 = a_in.getBit(i);
        for (0..5) |j| {
            const next_carry = r.l[j] >> 63;
            r.l[j] = (r.l[j] << 1) | carry;
            carry = next_carry;
        }
        r.n = 5;
        if (Big.cmp(&r, &l) >= 0) {
            r = Big.subRaw(&r, &l);
            r.n = 5;
        }
    }
    return r.trimmed();
}
fn scalarFromLE(data: [*]const u8, len: usize) Big {
    var rev: [64]u8 = undefined;
    for (0..len) |i| rev[i] = data[len - 1 - i];
    return Big.fromBytes(&rev, len) orelse Big.zero();
}
fn scalarToLE(a: *const Big, out: [*]u8) void {
    var be: [32]u8 = @splat(0);
    _ = a.toBytes(&be, 32);
    for (0..32) |i| out[i] = be[31 - i];
}
fn scalarReduce64(data: [*]const u8, out: [*]u8) void {
    const r = bigModL(scalarFromLE(data, 64));
    scalarToLE(&r, out);
}
fn scalarMulAddModL(a_bytes: *const [32]u8, b_bytes: *const [32]u8, add_bytes: *const [32]u8, out: [*]u8) void {
    const a = scalarFromLE(a_bytes, 32);
    const b = scalarFromLE(b_bytes, 32);
    var prod = Big.zero();
    prod.n = 8;
    for (0..4) |i| {
        var carry: u128 = 0;
        for (0..4) |j| {
            const sum: u128 = @as(u128, prod.l[i + j]) + @as(u128, a.l[i]) * @as(u128, b.l[j]) + carry;
            prod.l[i + j] = @truncate(sum);
            carry = sum >> 64;
        }
        prod.l[i + 4] = @truncate(carry);
    }
    const add = scalarFromLE(add_bytes, 32);
    var total = Big.addRaw(&prod, &add);
    total.n = 8;
    const r = bigModL(total);
    scalarToLE(&r, out);
}
pub fn ed25519PublicFromSeed(seed: [*]const u8, pub_out: [*]u8) void {
    edInit();
    var h: [64]u8 = undefined;
    hashOnce(HASH_SHA512, seed, 32, &h);
    var a: [32]u8 = undefined;
    _ = c.memcpy(&a, &h, 32);
    a[0] &= 248;
    a[31] &= 63;
    a[31] |= 64;
    const p = edScalarMul(edBasePoint(), &a);
    edEncode(p, pub_out);
    secureZero(&h, 64);
    secureZero(&a, 32);
}
pub fn ed25519Sign(seed: [*]const u8, msg: [*]const u8, msg_len: usize, sig_out: [*]u8, pub_out: ?[*]u8) void {
    edInit();
    var h: [64]u8 = undefined;
    hashOnce(HASH_SHA512, seed, 32, &h);
    var a: [32]u8 = undefined;
    _ = c.memcpy(&a, &h, 32);
    a[0] &= 248;
    a[31] &= 63;
    a[31] |= 64;
    var pubkey: [32]u8 = undefined;
    edEncode(edScalarMul(edBasePoint(), &a), &pubkey);
    if (pub_out) |p| _ = c.memcpy(p, &pubkey, 32);
    var ctx = Sha512.init512();
    ctx.update(h[32..].ptr, 32);
    if (msg_len > 0) ctx.update(msg, msg_len);
    var r_hash: [64]u8 = undefined;
    ctx.final(&r_hash);
    var r: [32]u8 = undefined;
    scalarReduce64(&r_hash, &r);
    var r_enc: [32]u8 = undefined;
    edEncode(edScalarMul(edBasePoint(), &r), &r_enc);
    var kctx = Sha512.init512();
    kctx.update(&r_enc, 32);
    kctx.update(&pubkey, 32);
    if (msg_len > 0) kctx.update(msg, msg_len);
    var k_hash: [64]u8 = undefined;
    kctx.final(&k_hash);
    var k: [32]u8 = undefined;
    scalarReduce64(&k_hash, &k);
    _ = c.memcpy(sig_out, &r_enc, 32);
    scalarMulAddModL(&k, &a, &r, sig_out + 32);
    secureZero(&h, 64);
    secureZero(&a, 32);
    secureZero(&r, 32);
}
pub fn ed25519Verify(pubkey: [*]const u8, msg: [*]const u8, msg_len: usize, sig: [*]const u8) bool {
    edInit();
    const s = scalarFromLE(sig + 32, 32);
    const l = edL();
    if (Big.cmp(&s, &l) >= 0) return false;
    var a_point: EdPoint = undefined;
    if (!edDecode(pubkey, &a_point)) return false;
    var r_point: EdPoint = undefined;
    if (!edDecode(sig, &r_point)) return false;
    if (edIsSmallOrder(a_point) or edIsSmallOrder(r_point)) return false;
    var ctx = Sha512.init512();
    ctx.update(sig, 32);
    ctx.update(pubkey, 32);
    if (msg_len > 0) ctx.update(msg, msg_len);
    var k_hash: [64]u8 = undefined;
    ctx.final(&k_hash);
    var k: [32]u8 = undefined;
    scalarReduce64(&k_hash, &k);
    var s_bytes: [32]u8 = undefined;
    _ = c.memcpy(&s_bytes, sig + 32, 32);
    const lhs = edScalarMul(edBasePoint(), &s_bytes);
    const rhs = edAdd(r_point, edScalarMul(a_point, &k));
    var lhs_enc: [32]u8 = undefined;
    var rhs_enc: [32]u8 = undefined;
    edEncode(lhs, &lhs_enc);
    edEncode(rhs, &rhs_enc);
    return ctEqual(&lhs_enc, &rhs_enc, 32);
}
export fn if_ed25519_keypair(seed_out: ?[*]u8, pub_out: ?[*]u8) callconv(.c) c_int {
    const seed = seed_out orelse return abi.ERR_INVALID;
    const pubkey = pub_out orelse return abi.ERR_INVALID;
    if (!randomBytes(seed, 32)) {
        secureZero(pubkey, 32);
        return ERR_CRYPTO;
    }
    ed25519PublicFromSeed(seed, pubkey);
    return abi.OK;
}
export fn if_ed25519_public_from_seed(seed: ?[*]const u8, pub_out: ?[*]u8) callconv(.c) c_int {
    const s = seed orelse return abi.ERR_INVALID;
    const pubkey = pub_out orelse return abi.ERR_INVALID;
    ed25519PublicFromSeed(s, pubkey);
    return abi.OK;
}
export fn if_ed25519_sign(seed: ?[*]const u8, msg: ?[*]const u8, msg_len: usize, sig_out: ?[*]u8, pub_out: ?[*]u8) callconv(.c) c_int {
    const s = seed orelse return abi.ERR_INVALID;
    const m = slicePtr(msg, msg_len) orelse return abi.ERR_INVALID;
    const sig = sig_out orelse return abi.ERR_INVALID;
    ed25519Sign(s, m, msg_len, sig, pub_out);
    return abi.OK;
}
export fn if_ed25519_verify(pubkey: ?[*]const u8, msg: ?[*]const u8, msg_len: usize, sig: ?[*]const u8) callconv(.c) c_int {
    const pk = pubkey orelse return abi.ERR_INVALID;
    const m = slicePtr(msg, msg_len) orelse return abi.ERR_INVALID;
    const s = sig orelse return abi.ERR_INVALID;
    return if (ed25519Verify(pk, m, msg_len, s)) abi.OK else ERR_CRYPTO;
}

fn aesCtrCryptInner(key: [*]const u8, keylen: usize, counter_in: [*]const u8, counter_bits: usize, input: [*]const u8, out: [*]u8, len: usize) bool {
    if (counter_bits == 0 or counter_bits > 128) return false;
    if (len > max_aead_len) return false;
    if (counter_bits < 128) {
        var value: u128 = 0;
        for (0..16) |i| value = (value << 8) | counter_in[i];
        const mask: u128 = (@as(u128, 1) << @intCast(counter_bits)) - 1;
        value &= mask;
        const blocks: u128 = (len + 15) / 16;
        const remaining: u128 = (@as(u128, 1) << @intCast(counter_bits)) - value;
        if (blocks > remaining) return false;
    }
    var counter: [16]u8 = undefined;
    _ = c.memcpy(&counter, counter_in, 16);
    defer secureZero(&counter, 16);
    var pos: usize = 0;
    while (pos < len) {
        var keystream: [16]u8 = undefined;
        if (!aesEncryptBlock(key, keylen, &counter, &keystream)) return false;
        const take = @min(@as(usize, 16), len - pos);
        for (0..take) |i| out[pos + i] = input[pos + i] ^ keystream[i];
        secureZero(&keystream, 16);
        pos += take;
        var bit: usize = 0;
        while (bit < counter_bits) : (bit += 1) {
            const byte_index = 15 - bit / 8;
            const mask: u8 = @as(u8, 1) << @intCast(bit % 8);
            counter[byte_index] ^= mask;
            if (counter[byte_index] & mask != 0) break;
        }
    }
    return true;
}
pub fn aesCtrCrypt(key: [*]const u8, keylen: usize, counter_in: [*]const u8, counter_bits: usize, input: [*]const u8, out: [*]u8, len: usize) bool {
    if (aesCtrCryptInner(key, keylen, counter_in, counter_bits, input, out, len)) return true;
    secureZero(out, @min(len, max_aead_len));
    return false;
}
fn pbkdf2Inner(alg: u8, password: [*]const u8, password_len: usize, salt: [*]const u8, salt_len: usize, iterations: u32, out: [*]u8, out_len: usize) bool {
    if (iterations == 0 or iterations > max_pbkdf2_iterations or out_len > max_pbkdf2_out or hashLen(alg) == 0) return false;
    const hlen = hashLen(alg);
    var block_index: u32 = 1;
    var pos: usize = 0;
    while (pos < out_len) {
        var ctx = HmacCtx.init(alg, password, password_len);
        ctx.update(salt, salt_len);
        var index_bytes: [4]u8 = undefined;
        store32be(&index_bytes, block_index);
        ctx.update(&index_bytes, 4);
        var u: [64]u8 = undefined;
        ctx.final(&u);
        var t: [64]u8 = undefined;
        _ = c.memcpy(&t, &u, hlen);
        var round: u32 = 1;
        while (round < iterations) : (round += 1) {
            var round_ctx = HmacCtx.init(alg, password, password_len);
            round_ctx.update(&u, hlen);
            round_ctx.final(&u);
            for (0..hlen) |i| t[i] ^= u[i];
        }
        const take = @min(hlen, out_len - pos);
        _ = c.memcpy(out + pos, &t, take);
        pos += take;
        block_index += 1;
        secureZero(&u, 64);
        secureZero(&t, 64);
    }
    return true;
}
pub fn pbkdf2(alg: u8, password: [*]const u8, password_len: usize, salt: [*]const u8, salt_len: usize, iterations: u32, out: [*]u8, out_len: usize) bool {
    if (pbkdf2Inner(alg, password, password_len, salt, salt_len, iterations, out, out_len)) return true;
    secureZero(out, @min(out_len, max_pbkdf2_out));
    return false;
}
export fn if_aes_ctr_crypt(key: ?[*]const u8, key_len: usize, counter: ?[*]const u8, counter_bits: usize, input: ?[*]const u8, out: ?[*]u8, len: usize) callconv(.c) c_int {
    const k = key orelse return abi.ERR_INVALID;
    const ctr = counter orelse return abi.ERR_INVALID;
    const i = slicePtr(input, len) orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return if (aesCtrCrypt(k, key_len, ctr, counter_bits, i, o, len)) abi.OK else abi.ERR_INVALID;
}
export fn if_pbkdf2(alg: c_int, password: ?[*]const u8, password_len: usize, salt: ?[*]const u8, salt_len: usize, iterations: u32, out: ?[*]u8, out_len: usize) callconv(.c) c_int {
    if (hashOutLen(alg) == null) return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const pw = slicePtr(password, password_len) orelse {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    };
    const s = slicePtr(salt, salt_len) orelse {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    };
    if (!pbkdf2(@intCast(alg), pw, password_len, s, salt_len, iterations, o, out_len)) {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    }
    return abi.OK;
}
export fn if_ec_generate(curve_id: c_int, priv_out: ?[*]u8, pub_out: ?[*]u8) callconv(.c) c_int {
    if (curve_id < 0 or curve_id > 2) return abi.ERR_INVALID;
    const priv = priv_out orelse return abi.ERR_INVALID;
    const pubkey = pub_out orelse return abi.ERR_INVALID;
    return if (ecGenerate(@intCast(curve_id), priv, pubkey)) abi.OK else ERR_CRYPTO;
}
export fn if_ecdh(curve_id: c_int, priv_bytes: ?[*]const u8, priv_len: usize, peer: ?[*]const u8, peer_len: usize, out: ?[*]u8) callconv(.c) c_int {
    if (curve_id < 0 or curve_id > 2) return abi.ERR_INVALID;
    const priv = priv_bytes orelse return abi.ERR_INVALID;
    const peer_key = peer orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return if (ecdh(@intCast(curve_id), priv, priv_len, peer_key, peer_len, o)) abi.OK else ERR_CRYPTO;
}
export fn if_ecdsa_sign_der(curve_id: c_int, priv_bytes: ?[*]const u8, priv_len: usize, digest: ?[*]const u8, digest_len: usize, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int {
    if (out_len) |p| p.* = 0;
    if (out) |o| secureZero(o, @min(out_cap, 512));
    if (curve_id < 0 or curve_id > 2) return abi.ERR_INVALID;
    const priv = priv_bytes orelse return abi.ERR_INVALID;
    const d = digest orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var written: usize = 0;
    if (!ecdsaSignDer(@intCast(curve_id), priv, priv_len, d, digest_len, o, out_cap, &written)) {
        secureZero(o, @min(out_cap, 512));
        return ERR_CRYPTO;
    }
    if (out_len) |p| p.* = written;
    return abi.OK;
}

fn x448Ctx() ?MontCtx {
    var p = Big.zero();
    p.n = 7;
    for (0..7) |i| p.l[i] = 0xffffffffffffffff;
    p.l[3] = 0xfffffffeffffffff;
    p.l[0] = 0xffffffffffffffff;
    return MontCtx.init(p);
}
fn x448FromBytes(data: [*]const u8) Big {
    var rev: [56]u8 = undefined;
    for (0..56) |i| rev[i] = data[55 - i];
    rev[0] &= 0x7f;
    var r = Big.fromBytes(&rev, 56) orelse Big.zero();
    r.n = 7;
    return r;
}
fn x448ToBytes(a: *const Big, out: [*]u8) void {
    var be: [56]u8 = @splat(0);
    _ = a.toBytes(&be, 56);
    for (0..56) |i| out[i] = be[55 - i];
}
fn bigCswap(a: *Big, b: *Big, swap: u64) void {
    const mask = 0 -% (swap & 1);
    for (0..7) |i| {
        const t = mask & (a.l[i] ^ b.l[i]);
        a.l[i] ^= t;
        b.l[i] ^= t;
    }
    a.n = 7;
    b.n = 7;
}
pub fn x448(scalar_in: [*]const u8, point: [*]const u8, out: [*]u8) bool {
    const ctx = x448Ctx() orelse {
        secureZero(out, 56);
        return false;
    };
    var k: [56]u8 = undefined;
    _ = c.memcpy(&k, scalar_in, 56);
    k[0] &= 252;
    k[55] |= 128;
    const x1_plain = x448FromBytes(point);
    const x1 = ctx.toMont(&x1_plain);
    var x2 = ctx.toMont(&Big.one());
    var z2 = Big.zero();
    z2.n = 7;
    var x3 = x1;
    var z3 = ctx.toMont(&Big.one());
    const a24_plain = Big.fromU64(39081);
    const a24 = ctx.toMont(&a24_plain);
    var swap: u64 = 0;
    var t: usize = 448;
    while (t > 0) {
        t -= 1;
        const bit: u64 = (k[t / 8] >> @intCast(t % 8)) & 1;
        swap ^= bit;
        bigCswap(&x2, &x3, swap);
        bigCswap(&z2, &z3, swap);
        swap = bit;
        const a = ctx.addMod(&x2, &z2);
        const aa = ctx.sqr(&a);
        const b = ctx.subMod(&x2, &z2);
        const bb = ctx.sqr(&b);
        const e = ctx.subMod(&aa, &bb);
        const cc = ctx.addMod(&x3, &z3);
        const d = ctx.subMod(&x3, &z3);
        const da = ctx.mul(&d, &a);
        const cb = ctx.mul(&cc, &b);
        const da_plus_cb = ctx.addMod(&da, &cb);
        const da_minus_cb = ctx.subMod(&da, &cb);
        x3 = ctx.sqr(&da_plus_cb);
        z3 = ctx.mul(&x1, &ctx.sqr(&da_minus_cb));
        x2 = ctx.mul(&aa, &bb);
        const a24_e = ctx.mul(&a24, &e);
        const aa_plus = ctx.addMod(&aa, &a24_e);
        z2 = ctx.mul(&e, &aa_plus);
    }
    bigCswap(&x2, &x3, swap);
    bigCswap(&z2, &z3, swap);
    const z2_inv = ctx.invPrime(&z2);
    const result_mont = ctx.mul(&x2, &z2_inv);
    const result = ctx.fromMont(&result_mont);
    x448ToBytes(&result, out);
    secureZero(&k, 56);
    var acc: u8 = 0;
    for (0..56) |i| acc |= out[i];
    if (acc == 0) secureZero(out, 56);
    return acc != 0;
}
pub fn x448Base(scalar: [*]const u8, out: [*]u8) bool {
    var base: [56]u8 = @splat(0);
    base[0] = 5;
    return x448(scalar, &base, out);
}
export fn if_x448(scalar: ?[*]const u8, point: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    const s = scalar orelse return abi.ERR_INVALID;
    const p = point orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return if (x448(s, p, o)) abi.OK else ERR_CRYPTO;
}
export fn if_x448_base(scalar: ?[*]const u8, out: ?[*]u8) callconv(.c) c_int {
    const s = scalar orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    return if (x448Base(s, o)) abi.OK else ERR_CRYPTO;
}

const keccak_rc = [24]u64{
    0x0000000000000001, 0x0000000000008082, 0x800000000000808a, 0x8000000080008000,
    0x000000000000808b, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
    0x000000000000008a, 0x0000000000000088, 0x0000000080008009, 0x000000008000000a,
    0x000000008000808b, 0x800000000000008b, 0x8000000000008089, 0x8000000000008003,
    0x8000000000008002, 0x8000000000000080, 0x000000000000800a, 0x800000008000000a,
    0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008,
};
const keccak_rot = [25]u6{
    0, 1, 62, 28, 27,
    36, 44, 6, 55, 20,
    3, 10, 43, 25, 39,
    41, 45, 15, 21, 8,
    18, 2, 61, 56, 14,
};
fn keccakF1600(state: *[25]u64) void {
    for (0..24) |round| {
        var col: [5]u64 = @splat(0);
        for (0..5) |x| {
            col[x] = state[x] ^ state[x + 5] ^ state[x + 10] ^ state[x + 15] ^ state[x + 20];
        }
        for (0..5) |x| {
            const d = col[(x + 4) % 5] ^ ((col[(x + 1) % 5] << 1) | (col[(x + 1) % 5] >> 63));
            for (0..5) |y| state[x + 5 * y] ^= d;
        }
        var b: [25]u64 = @splat(0);
        for (0..5) |x| {
            for (0..5) |y| {
                const idx = x + 5 * y;
                const rot = keccak_rot[idx];
                const v = state[idx];
                const rotated = if (rot == 0) v else (v << rot) | (v >> @intCast(64 - @as(u32, rot)));
                b[y + 5 * ((2 * x + 3 * y) % 5)] = rotated;
            }
        }
        for (0..5) |x| {
            for (0..5) |y| {
                state[x + 5 * y] = b[x + 5 * y] ^ ((~b[(x + 1) % 5 + 5 * y]) & b[(x + 2) % 5 + 5 * y]);
            }
        }
        state[0] ^= keccak_rc[round];
    }
}
const Keccak = struct {
    state: [25]u64 = @splat(0),
    rate: usize,
    pos: usize = 0,
    squeezing: bool = false,
    fn init(rate: usize) Keccak {
        return .{ .rate = rate };
    }
    fn absorbByte(self: *Keccak, byte: u8) void {
        self.state[self.pos / 8] ^= @as(u64, byte) << @intCast((self.pos % 8) * 8);
        self.pos += 1;
        if (self.pos == self.rate) {
            keccakF1600(&self.state);
            self.pos = 0;
        }
    }
    fn absorb(self: *Keccak, data: [*]const u8, len: usize) void {
        var pos: usize = 0;
        while (pos < len) {
            if (self.pos % 8 == 0 and len - pos >= 8 and self.rate - self.pos >= 8) {
                self.state[self.pos / 8] ^= load64le(data + pos);
                self.pos += 8;
                pos += 8;
                if (self.pos == self.rate) {
                    keccakF1600(&self.state);
                    self.pos = 0;
                }
                continue;
            }
            const take = @min(@min(len - pos, self.rate - self.pos), 8 - (self.pos % 8));
            var lane: u64 = 0;
            for (0..take) |i| lane |= @as(u64, data[pos + i]) << @intCast(i * 8);
            self.state[self.pos / 8] ^= lane << @intCast((self.pos % 8) * 8);
            self.pos += take;
            pos += take;
            if (self.pos == self.rate) {
                keccakF1600(&self.state);
                self.pos = 0;
            }
        }
    }
    fn pad(self: *Keccak, suffix: u8) void {
        self.state[self.pos / 8] ^= @as(u64, suffix) << @intCast((self.pos % 8) * 8);
        self.state[(self.rate - 1) / 8] ^= @as(u64, 0x80) << @intCast(((self.rate - 1) % 8) * 8);
        keccakF1600(&self.state);
        self.pos = 0;
        self.squeezing = true;
    }
    fn squeezeByte(self: *Keccak) u8 {
        if (self.pos == self.rate) {
            keccakF1600(&self.state);
            self.pos = 0;
        }
        const byte: u8 = @truncate(self.state[self.pos / 8] >> @intCast((self.pos % 8) * 8));
        self.pos += 1;
        return byte;
    }
    fn squeeze(self: *Keccak, out: [*]u8, len: usize) void {
        var pos: usize = 0;
        while (pos < len) {
            if (self.pos == self.rate) {
                keccakF1600(&self.state);
                self.pos = 0;
            }
            if (self.pos % 8 == 0 and len - pos >= 8 and self.rate - self.pos >= 8) {
                store64le(out + pos, self.state[self.pos / 8]);
                self.pos += 8;
                pos += 8;
                continue;
            }
            const take = @min(@min(len - pos, self.rate - self.pos), 8 - (self.pos % 8));
            const lane = self.state[self.pos / 8] >> @intCast((self.pos % 8) * 8);
            for (0..take) |i| out[pos + i] = @truncate(lane >> @intCast(i * 8));
            self.pos += take;
            pos += take;
        }
    }
};
pub fn sha3_256(data: [*]const u8, len: usize, out: [*]u8) void {
    var k = Keccak.init(136);
    k.absorb(data, len);
    k.pad(0x06);
    k.squeeze(out, 32);
}
pub fn sha3_512(data: [*]const u8, len: usize, out: [*]u8) void {
    var k = Keccak.init(72);
    k.absorb(data, len);
    k.pad(0x06);
    k.squeeze(out, 64);
}
pub fn shake128(data: [*]const u8, len: usize, out: [*]u8, out_len: usize) void {
    var k = Keccak.init(168);
    k.absorb(data, len);
    k.pad(0x1f);
    k.squeeze(out, out_len);
}
pub fn shake256(data: [*]const u8, len: usize, out: [*]u8, out_len: usize) void {
    var k = Keccak.init(136);
    k.absorb(data, len);
    k.pad(0x1f);
    k.squeeze(out, out_len);
}
export fn if_sha3_256(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) {
        secureZero(o, 32);
        return abi.ERR_INVALID;
    }
    const d: [*]const u8 = if (data) |p| p else @ptrFromInt(0x1000);
    sha3_256(d, len, o);
    return abi.OK;
}
export fn if_sha3_512(data: ?[*]const u8, len: usize, out: ?[*]u8) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (len > 0 and data == null) {
        secureZero(o, 64);
        return abi.ERR_INVALID;
    }
    const d: [*]const u8 = if (data) |p| p else @ptrFromInt(0x1000);
    sha3_512(d, len, o);
    return abi.OK;
}
export fn if_shake128(data: ?[*]const u8, len: usize, out: ?[*]u8, out_len: usize) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (out_len > abi.max_alloc) {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    }
    if (len > 0 and data == null) {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    }
    const d: [*]const u8 = if (data) |p| p else @ptrFromInt(0x1000);
    shake128(d, len, o, out_len);
    return abi.OK;
}
export fn if_shake256(data: ?[*]const u8, len: usize, out: ?[*]u8, out_len: usize) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (out_len > abi.max_alloc) {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    }
    if (len > 0 and data == null) {
        zeroOut(o, out_len);
        return abi.ERR_INVALID;
    }
    const d: [*]const u8 = if (data) |p| p else @ptrFromInt(0x1000);
    shake256(d, len, o, out_len);
    return abi.OK;
}

pub const MLKEM768_EK_LEN: usize = 1184;
pub const MLKEM768_DK_LEN: usize = 2400;
pub const MLKEM768_CT_LEN: usize = 1088;
const mlkem_q: i32 = 3329;
const MlPoly = [256]i32;
const MlWork = struct {
    a: [9]MlPoly = @splat(@splat(0)),
    v1: [3]MlPoly = @splat(@splat(0)),
    v2: [3]MlPoly = @splat(@splat(0)),
    v3: [3]MlPoly = @splat(@splat(0)),
    p1: MlPoly = @splat(0),
    p2: MlPoly = @splat(0),
};
fn mlMod(x: i64) i32 {
    var r = @mod(x, @as(i64, mlkem_q));
    if (r < 0) r += mlkem_q;
    return @intCast(r);
}
fn mlBitRev7(x: u32) u32 {
    var v = x;
    var r: u32 = 0;
    for (0..7) |_| {
        r = (r << 1) | (v & 1);
        v >>= 1;
    }
    return r;
}
fn mlZeta(exp: u32) i32 {
    var result: i64 = 1;
    var base: i64 = 17;
    var e = exp;
    while (e > 0) {
        if (e & 1 != 0) result = @mod(result * base, mlkem_q);
        base = @mod(base * base, mlkem_q);
        e >>= 1;
    }
    return @intCast(result);
}
fn mlNtt(f: *MlPoly) void {
    var i: u32 = 1;
    var len: usize = 128;
    while (len >= 2) : (len /= 2) {
        var start: usize = 0;
        while (start < 256) : (start += 2 * len) {
            const zeta = mlZeta(mlBitRev7(i));
            i += 1;
            for (start..start + len) |j| {
                const t = mlMod(@as(i64, zeta) * f[j + len]);
                f[j + len] = mlMod(f[j] - t);
                f[j] = mlMod(f[j] + t);
            }
        }
    }
}
fn mlInvNtt(f: *MlPoly) void {
    var i: u32 = 127;
    var len: usize = 2;
    while (len <= 128) : (len *= 2) {
        var start: usize = 0;
        while (start < 256) : (start += 2 * len) {
            const zeta = mlZeta(mlBitRev7(i));
            i -= 1;
            for (start..start + len) |j| {
                const t = f[j];
                f[j] = mlMod(t + f[j + len]);
                f[j + len] = mlMod(@as(i64, zeta) * (f[j + len] - t));
            }
        }
    }
    for (0..256) |j| f[j] = mlMod(@as(i64, f[j]) * 3303);
}
fn mlMulNtt(a: *const MlPoly, b: *const MlPoly, out: *MlPoly) void {
    for (0..128) |i| {
        const gamma = mlZeta(2 * mlBitRev7(@intCast(i)) + 1);
        const a0: i64 = a[2 * i];
        const a1: i64 = a[2 * i + 1];
        const b0: i64 = b[2 * i];
        const b1: i64 = b[2 * i + 1];
        out[2 * i] = mlMod(a0 * b0 + a1 * b1 * gamma);
        out[2 * i + 1] = mlMod(a0 * b1 + a1 * b0);
    }
}
fn mlSampleNtt(seed: [*]const u8, out: *MlPoly) void {
    var k = Keccak.init(168);
    k.absorb(seed, 34);
    k.pad(0x1f);
    var j: usize = 0;
    while (j < 256) {
        const b0: u32 = k.squeezeByte();
        const b1: u32 = k.squeezeByte();
        const b2: u32 = k.squeezeByte();
        const d1 = b0 + 256 * (b1 & 0x0f);
        const d2 = (b1 >> 4) + 16 * b2;
        if (d1 < 3329) {
            out[j] = @intCast(d1);
            j += 1;
        }
        if (d2 < 3329 and j < 256) {
            out[j] = @intCast(d2);
            j += 1;
        }
    }
}
fn mlSampleCbd(eta: usize, seed: [*]const u8, nonce: u8, out: *MlPoly) void {
    var input: [33]u8 = undefined;
    _ = c.memcpy(&input, seed, 32);
    input[32] = nonce;
    var buf: [128]u8 = undefined;
    shake256(&input, 33, &buf, 64 * eta);
    for (0..256) |i| {
        var x: i32 = 0;
        var y: i32 = 0;
        for (0..eta) |t| {
            const bit_x = 2 * i * eta + t;
            const bit_y = 2 * i * eta + eta + t;
            x += @intCast((buf[bit_x / 8] >> @intCast(bit_x % 8)) & 1);
            y += @intCast((buf[bit_y / 8] >> @intCast(bit_y % 8)) & 1);
        }
        out[i] = mlMod(x - y);
    }
    secureZero(&buf, 128);
}
fn mlByteEncode(poly: *const MlPoly, d: u32, out: [*]u8) void {
    const out_len = 32 * d;
    for (0..out_len) |i| out[i] = 0;
    for (0..256) |i| {
        const value: u32 = @intCast(mlMod(poly[i]));
        for (0..d) |t| {
            const bit = i * d + t;
            if ((value >> @intCast(t)) & 1 != 0) {
                out[bit / 8] |= @as(u8, 1) << @intCast(bit % 8);
            }
        }
    }
}
fn mlByteDecode(data: [*]const u8, d: u32, out: *MlPoly) void {
    const mask: u32 = (@as(u32, 1) << @intCast(d)) - 1;
    for (0..256) |i| {
        var value: u32 = 0;
        for (0..d) |t| {
            const bit = i * d + t;
            if ((data[bit / 8] >> @intCast(bit % 8)) & 1 != 0) {
                value |= @as(u32, 1) << @intCast(t);
            }
        }
        out[i] = mlMod(value & mask);
    }
}
fn mlCompressPoly(poly: *MlPoly, d: u32) void {
    for (0..256) |i| {
        const x: u32 = @intCast(mlMod(poly[i]));
        const v = ((x << @intCast(d)) + 1664) / 3329;
        poly[i] = @intCast(v & ((@as(u32, 1) << @intCast(d)) - 1));
    }
}
fn mlDecompressPoly(poly: *MlPoly, d: u32) void {
    for (0..256) |i| {
        const y: u32 = @intCast(poly[i]);
        poly[i] = @intCast((3329 * y + (@as(u32, 1) << @intCast(d - 1))) >> @intCast(d));
    }
}
fn mlGenMatrix(rho: [*]const u8, a: *[9]MlPoly) void {
    for (0..3) |i| {
        for (0..3) |j| {
            var seed: [34]u8 = undefined;
            _ = c.memcpy(&seed, rho, 32);
            seed[32] = @intCast(j);
            seed[33] = @intCast(i);
            mlSampleNtt(&seed, &a[i * 3 + j]);
        }
    }
}
fn mlKpkeKeygen(d: [*]const u8, ek: [*]u8, dk: [*]u8, work: *MlWork) void {
    var input: [33]u8 = undefined;
    _ = c.memcpy(&input, d, 32);
    input[32] = 3;
    var g: [64]u8 = undefined;
    sha3_512(&input, 33, &g);
    const rho = g[0..32].ptr;
    const sigma = g[32..64].ptr;
    mlGenMatrix(rho, &work.a);
    var nonce: u8 = 0;
    for (0..3) |i| {
        mlSampleCbd(2, sigma, nonce, &work.v1[i]);
        nonce += 1;
    }
    for (0..3) |i| {
        mlSampleCbd(2, sigma, nonce, &work.v2[i]);
        nonce += 1;
    }
    for (0..3) |i| {
        mlNtt(&work.v1[i]);
        mlNtt(&work.v2[i]);
    }
    for (0..3) |i| {
        for (0..256) |t| work.v3[i][t] = work.v2[i][t];
        for (0..3) |j| {
            mlMulNtt(&work.a[i * 3 + j], &work.v1[j], &work.p1);
            for (0..256) |t| work.v3[i][t] = mlMod(work.v3[i][t] + work.p1[t]);
        }
    }
    for (0..3) |i| {
        mlByteEncode(&work.v3[i], 12, ek + i * 384);
        mlByteEncode(&work.v1[i], 12, dk + i * 384);
    }
    _ = c.memcpy(ek + 1152, rho, 32);
    secureZero(&g, 64);
}
fn mlKpkeEncrypt(ek: [*]const u8, m: [*]const u8, r: [*]const u8, ct: [*]u8, work: *MlWork) void {
    for (0..3) |i| mlByteDecode(ek + i * 384, 12, &work.v3[i]);
    mlGenMatrix(ek + 1152, &work.a);
    var nonce: u8 = 0;
    for (0..3) |i| {
        mlSampleCbd(2, r, nonce, &work.v1[i]);
        nonce += 1;
    }
    for (0..3) |i| {
        mlSampleCbd(2, r, nonce, &work.v2[i]);
        nonce += 1;
    }
    var e2: MlPoly = undefined;
    mlSampleCbd(2, r, nonce, &e2);
    for (0..3) |i| mlNtt(&work.v1[i]);
    for (0..3) |i| {
        for (0..256) |t| work.p2[t] = 0;
        for (0..3) |j| {
            mlMulNtt(&work.a[j * 3 + i], &work.v1[j], &work.p1);
            for (0..256) |t| work.p2[t] = mlMod(work.p2[t] + work.p1[t]);
        }
        mlInvNtt(&work.p2);
        for (0..256) |t| work.p2[t] = mlMod(work.p2[t] + work.v2[i][t]);
        mlCompressPoly(&work.p2, 10);
        mlByteEncode(&work.p2, 10, ct + i * 320);
    }
    for (0..256) |t| work.p2[t] = 0;
    for (0..3) |i| {
        mlMulNtt(&work.v3[i], &work.v1[i], &work.p1);
        for (0..256) |t| work.p2[t] = mlMod(work.p2[t] + work.p1[t]);
    }
    mlInvNtt(&work.p2);
    mlByteDecode(m, 1, &work.p1);
    mlDecompressPoly(&work.p1, 1);
    for (0..256) |t| work.p2[t] = mlMod(work.p2[t] + e2[t] + work.p1[t]);
    mlCompressPoly(&work.p2, 4);
    mlByteEncode(&work.p2, 4, ct + 960);
}
fn mlKpkeDecrypt(dk: [*]const u8, ct: [*]const u8, m: [*]u8, work: *MlWork) void {
    for (0..3) |i| {
        mlByteDecode(ct + i * 320, 10, &work.v1[i]);
        mlDecompressPoly(&work.v1[i], 10);
        mlNtt(&work.v1[i]);
        mlByteDecode(dk + i * 384, 12, &work.v2[i]);
    }
    mlByteDecode(ct + 960, 4, &work.p2);
    mlDecompressPoly(&work.p2, 4);
    for (0..256) |t| work.p1[t] = 0;
    for (0..3) |i| {
        var prod: MlPoly = undefined;
        mlMulNtt(&work.v2[i], &work.v1[i], &prod);
        for (0..256) |t| work.p1[t] = mlMod(work.p1[t] + prod[t]);
    }
    mlInvNtt(&work.p1);
    for (0..256) |t| work.p1[t] = mlMod(work.p2[t] - work.p1[t]);
    mlCompressPoly(&work.p1, 1);
    mlByteEncode(&work.p1, 1, m);
}
fn mlWorkAlloc() ?*MlWork {
    const raw = c.malloc(@sizeOf(MlWork)) orelse return null;
    const work: *MlWork = @ptrCast(@alignCast(raw));
    _ = c.memset(work, 0, @sizeOf(MlWork));
    return work;
}
pub fn mlkem768KeygenInternal(d: [*]const u8, z: [*]const u8, ek: [*]u8, dk: [*]u8) bool {
    const work = mlWorkAlloc() orelse {
        secureZero(ek, MLKEM768_EK_LEN);
        secureZero(dk, MLKEM768_DK_LEN);
        return false;
    };
    defer {
        secureZero(@ptrCast(work), @sizeOf(MlWork));
        c.free(work);
    }
    mlKpkeKeygen(d, ek, dk, work);
    _ = c.memcpy(dk + 1152, ek, MLKEM768_EK_LEN);
    sha3_256(ek, MLKEM768_EK_LEN, dk + 1152 + MLKEM768_EK_LEN);
    _ = c.memcpy(dk + MLKEM768_DK_LEN - 32, z, 32);
    return true;
}
pub fn mlkem768Keygen(ek: [*]u8, dk: [*]u8) bool {
    var d: [32]u8 = undefined;
    var z: [32]u8 = undefined;
    defer secureZero(&d, 32);
    defer secureZero(&z, 32);
    if (!randomBytes(&d, 32) or !randomBytes(&z, 32)) {
        secureZero(ek, MLKEM768_EK_LEN);
        secureZero(dk, MLKEM768_DK_LEN);
        return false;
    }
    return mlkem768KeygenInternal(&d, &z, ek, dk);
}
fn mlkemEkValid(ek: [*]const u8) bool {
    var poly: MlPoly = undefined;
    var encoded: [384]u8 = undefined;
    for (0..3) |i| {
        mlByteDecode(ek + i * 384, 12, &poly);
        mlByteEncode(&poly, 12, &encoded);
        if (c.memcmp(&encoded, ek + i * 384, 384) != 0) return false;
    }
    return true;
}
pub fn mlkem768EncapsInternal(ek: [*]const u8, m: [*]const u8, ct: [*]u8, ss: [*]u8) bool {
    if (!mlkemEkValid(ek)) {
        secureZero(ct, MLKEM768_CT_LEN);
        secureZero(ss, 32);
        return false;
    }
    var h: [32]u8 = undefined;
    sha3_256(ek, MLKEM768_EK_LEN, &h);
    var input: [64]u8 = undefined;
    _ = c.memcpy(&input, m, 32);
    _ = c.memcpy(input[32..].ptr, &h, 32);
    var g: [64]u8 = undefined;
    sha3_512(&input, 64, &g);
    const work = mlWorkAlloc() orelse {
        secureZero(ct, MLKEM768_CT_LEN);
        secureZero(ss, 32);
        secureZero(&g, 64);
        secureZero(&input, 64);
        secureZero(&h, 32);
        return false;
    };
    _ = c.memcpy(ss, &g, 32);
    defer {
        secureZero(@ptrCast(work), @sizeOf(MlWork));
        c.free(work);
    }
    mlKpkeEncrypt(ek, m, g[32..64].ptr, ct, work);
    secureZero(&g, 64);
    secureZero(&input, 64);
    secureZero(&h, 32);
    return true;
}
pub fn mlkem768Encaps(ek: [*]const u8, ct: [*]u8, ss: [*]u8) bool {
    var m: [32]u8 = undefined;
    defer secureZero(&m, 32);
    if (!randomBytes(&m, 32)) {
        secureZero(ct, MLKEM768_CT_LEN);
        secureZero(ss, 32);
        return false;
    }
    return mlkem768EncapsInternal(ek, &m, ct, ss);
}
pub fn mlkem768Decaps(dk: [*]const u8, ct: [*]const u8, ss: [*]u8) bool {
    const ek = dk + 1152;
    var h: [32]u8 = undefined;
    sha3_256(ek, MLKEM768_EK_LEN, &h);
    if (!ctEqual(&h, dk + 1152 + MLKEM768_EK_LEN, 32)) {
        secureZero(ss, 32);
        secureZero(&h, 32);
        return false;
    }
    const work = mlWorkAlloc() orelse {
        secureZero(ss, 32);
        secureZero(&h, 32);
        return false;
    };
    defer {
        secureZero(@ptrCast(work), @sizeOf(MlWork));
        c.free(work);
    }
    var m: [32]u8 = undefined;
    mlKpkeDecrypt(dk, ct, &m, work);
    var input: [64]u8 = undefined;
    _ = c.memcpy(&input, &m, 32);
    _ = c.memcpy(input[32..].ptr, &h, 32);
    var g: [64]u8 = undefined;
    sha3_512(&input, 64, &g);
    var ct2: [MLKEM768_CT_LEN]u8 = undefined;
    mlKpkeEncrypt(ek, &m, g[32..64].ptr, &ct2, work);
    var j_input: [32 + MLKEM768_CT_LEN]u8 = undefined;
    _ = c.memcpy(&j_input, dk + MLKEM768_DK_LEN - 32, 32);
    _ = c.memcpy(j_input[32..].ptr, ct, MLKEM768_CT_LEN);
    var kbar: [32]u8 = undefined;
    shake256(&j_input, j_input.len, &kbar, 32);
    const match = ctEqual(&ct2, ct, MLKEM768_CT_LEN);
    const mask: u8 = if (match) 0xff else 0;
    for (0..32) |i| {
        ss[i] = (g[i] & mask) | (kbar[i] & ~mask);
    }
    secureZero(&m, 32);
    secureZero(&g, 64);
    secureZero(&kbar, 32);
    secureZero(&input, 64);
    secureZero(&j_input, j_input.len);
    secureZero(&h, 32);
    secureZero(&ct2, MLKEM768_CT_LEN);
    return true;
}
export fn if_mlkem768_keygen(ek: ?[*]u8, dk: ?[*]u8) callconv(.c) c_int {
    const e = ek orelse return abi.ERR_INVALID;
    const d = dk orelse return abi.ERR_INVALID;
    return if (mlkem768Keygen(e, d)) abi.OK else ERR_CRYPTO;
}
export fn if_mlkem768_keygen_internal(d: ?[*]const u8, z: ?[*]const u8, ek: ?[*]u8, dk: ?[*]u8) callconv(.c) c_int {
    const dd = d orelse return abi.ERR_INVALID;
    const zz = z orelse return abi.ERR_INVALID;
    const e = ek orelse return abi.ERR_INVALID;
    const dk_out = dk orelse return abi.ERR_INVALID;
    return if (mlkem768KeygenInternal(dd, zz, e, dk_out)) abi.OK else ERR_CRYPTO;
}
export fn if_mlkem768_encaps(ek: ?[*]const u8, ct: ?[*]u8, ss: ?[*]u8) callconv(.c) c_int {
    const e = ek orelse return abi.ERR_INVALID;
    const c_out = ct orelse return abi.ERR_INVALID;
    const s = ss orelse return abi.ERR_INVALID;
    return if (mlkem768Encaps(e, c_out, s)) abi.OK else ERR_CRYPTO;
}
export fn if_mlkem768_encaps_internal(ek: ?[*]const u8, m: ?[*]const u8, ct: ?[*]u8, ss: ?[*]u8) callconv(.c) c_int {
    const e = ek orelse return abi.ERR_INVALID;
    const mm = m orelse return abi.ERR_INVALID;
    const c_out = ct orelse return abi.ERR_INVALID;
    const s = ss orelse return abi.ERR_INVALID;
    return if (mlkem768EncapsInternal(e, mm, c_out, s)) abi.OK else ERR_CRYPTO;
}
export fn if_mlkem768_decaps(dk: ?[*]const u8, ct: ?[*]const u8, ss: ?[*]u8) callconv(.c) c_int {
    const d = dk orelse return abi.ERR_INVALID;
    const c_in = ct orelse return abi.ERR_INVALID;
    const s = ss orelse return abi.ERR_INVALID;
    return if (mlkem768Decaps(d, c_in, s)) abi.OK else ERR_CRYPTO;
}
